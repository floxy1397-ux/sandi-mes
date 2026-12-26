import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import Foundation

// StoriesNative.swift
// Нативные истории Sandi: лист «Истории», полноэкранный просмотр и лист «Новая история».
//
// Контракт сверен с SandiServer/Program.cs (раздел «истории», ~1280–1361) и webapp/app.js (~1684–1785):
//
//   GET  /stories                  → [ { id: Int64, username: String, avatar: String?,
//                                        kind: "text"|"photo"|"video", text: String,
//                                        mediaId: String?, createdAt: ISO-строка,
//                                        views: Int, seen: Bool } ]
//        Свои истории определяются по username == me.username (отдельного поля own нет).
//        Поле seen — просмотрел ли ТЕКУЩИЙ пользователь; expiresAt в ответе НЕТ
//        (сервер сам отдаёт только живые истории и удаляет просроченные при каждом запросе).
//        Лента: свои + авторы, с которыми есть переписка; порядок — по user_id, затем id.
//
//   POST /stories                  body { "kind": "text"|"photo"|"video", "text": String?, "mediaId": String? }
//                                  → 200 { "id": Int64 }
//        text ≤ 400 (C# string.Length == UTF-16), для kind == "text" текст обязателен;
//        для photo/video mediaId обязателен: 32 hex-символа, файл принадлежит автору и загружен
//        с тем же kind (photo → kind=photo, video → kind=video).
//
//   POST /stories/{id}/view       → 200 (идемпотентно; свою историю отмечать не нужно)
//   DELETE /stories/{id}          → 200 (только своя; иначе 404)
//
//   POST /media?kind=photo|video  сырым телом (НЕ multipart): Authorization: Bearer, ngrok-skip-browser-warning,
//                                  Content-Type, X-File-Name (urlencoded), X-File-Type; → 200 { "id": "<hex>", ... }
//        Лимиты сервера: photo — 20 МБ, video — 60 МБ (file — 100 МБ, но для историй не используется).
//        /media/{id} отдаёт файл с Bearer; истории видят те, с кем автор переписывается.
//
// Что делает файл:
//   • StoriesView   — лист «Истории»: лента кружков по авторам, «+ Добавить историю», обновление,
//                     ошибки, пустое состояние, подсказка «Истории исчезают через 24 часа».
//   • StoryViewer   — (private) полноэкранный просмотр: фото/видео/текст, прогресс-бары, тапы
//                     слева/справа, автопереход (5 с для фото/текста, конец видео), отметка просмотра,
//                     удаление своих, mute для видео. Закрывается крестиком, свайпом вниз или
//                     тапом «дальше» на последней истории.
//   • AddStoryView  — лист «Новая история»: сегменты «Текст» / «Фото» / «Видео», подпись,
//                     предпросмотр, загрузка /media и публикация /stories.
//
// Интеграция (лид):
//   .sheet(isPresented: $showStories) { StoriesView().environmentObject(model) }
//   AddStoryView открывается из StoriesView; при желании — отдельным листом:
//   .sheet(isPresented: $showAddStory) { AddStoryView().environmentObject(model) }
//
// Решения по реализации:
//   • Фото выбирается через SwiftUI PhotosPicker (.images), пережимается в JPEG 0.86 (как в чатах);
//     видео — через PhotosPicker (.videos): Data → временный файл → превью-кадр AVAssetImageGenerator.
//     Свои PHPicker-обёртки не нужны; NativePhotoPicker/NativeFilePicker не используются, т.к.
//     NativeMediaUploader в MediaNative.swift — private (лимит видео там не 60 МБ, а 100 МБ).
//   • Загрузка /media реализована здесь (StoryUploader) с теми же заголовками и разбором ошибок,
//     что и NativeMediaUploader, но с лимитами историй (20/60 МБ).
//   • Видео в просмотрщике скачивается с Bearer во временную папку и играет через AVPlayerLayer
//     (aspect fill). Звук включён по умолчанию (как в вебе: <video autoplay controls>), есть кнопка mute.
//     AVAudioSession не трогаем, чтобы не конфликтовать с голосовыми/звонками; в беззвучном режиме
//     iOS звук видео может быть выключен системой.
//   • Reduce Motion: смена историй без анимации, прогресс обновляется крупным шагом (0.2 с),
//     автопереход сохраняется. В листах анимации появления отключаются.
//   • Никаких навигационных стеков, форм, списков, прямых glass-эффектов, Observation и preview-макросов; только iOS 18+.

// MARK: - Правила и лимиты (зеркало проверок сервера)

private enum StoryRules {
    /// POST /stories: text.Length > 400 → 400. Считаем UTF-16, как C# и браузерный maxlength.
    static let maxText = 400
    /// POST /media?kind=photo: 20 МБ.
    static let photoMaxBytes = 20 * 1024 * 1024
    /// POST /media?kind=video: 60 МБ.
    static let videoMaxBytes = 60 * 1024 * 1024
    /// Сколько живёт история (сервер: expires_at = now + 24h).
    static let lifetimeHours = 24
    /// Автопереход для фото и текста (веб: прогресс-бар 6 с; здесь ~5 с по макету).
    static let photoSeconds: Double = 5
    static let textSeconds: Double = 5
}

// MARK: - Модели

/// История из `GET /stories`. `seen` — изменяемое: просмотрщик локально помечает просмотренное.
private struct StoryItem: Decodable, Identifiable, Equatable {
    let id: Int64
    let username: String
    let avatar: String?
    let kind: String
    let text: String
    let mediaId: String?
    let createdAt: String
    let views: Int
    var seen: Bool
}

/// Автор в ленте: все его истории по порядку публикации.
private struct StoryAuthor: Identifiable {
    let username: String
    let avatar: String?
    let items: [StoryItem]
    let isMine: Bool

    var id: String { username }
    var hasUnseen: Bool { !isMine && items.contains(where: { !$0.seen }) }
    var unseenCount: Int { isMine ? 0 : items.reduce(0) { $0 + ($1.seen ? 0 : 1) } }
    var latestDate: Date { items.compactMap { Fmt.date($0.createdAt) }.max() ?? .distantPast }
    var latestCreatedAt: String { items.max(by: { $0.id < $1.id })?.createdAt ?? "" }
}

/// Что показать в fullScreenCover: автор + снимок его историй + стартовый индекс.
private struct StoryViewerTarget: Identifiable {
    let id = UUID()
    let username: String
    let items: [StoryItem]
    let isMine: Bool
    let startIndex: Int
}

/// Сегменты листа добавления. rawValue совпадает с kind на сервере.
private enum StoryAddKind: String, CaseIterable, Identifiable {
    case text, photo, video

    var id: String { rawValue }

    var title: String {
        switch self {
        case .text: return "Текст"
        case .photo: return "Фото"
        case .video: return "Видео"
        }
    }

    var icon: String {
        switch self {
        case .text: return "text.alignleft"
        case .photo: return "photo.fill"
        case .video: return "video.fill"
        }
    }
}

// MARK: - Текстовые хелперы

/// «5 мин назад» / «только что» / «2 ч назад» — как storyAgo в webapp/app.js.
private func storyAgo(_ iso: String) -> String {
    guard let date = Fmt.date(iso) else { return "" }
    let minutes = max(0, Int(Date().timeIntervalSince(date) / 60))
    if minutes < 1 { return "только что" }
    if minutes < 60 { return "\(minutes) мин назад" }
    return "\(minutes / 60) ч назад"
}

/// Русская форма: 1 история, 2 истории, 5 историй.
private func storyCount(_ n: Int) -> String {
    let mod10 = abs(n) % 10
    let mod100 = abs(n) % 100
    if mod10 == 1 && mod100 != 11 { return "\(n) история" }
    if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(n) истории" }
    return "\(n) историй"
}

private func storyKindTitle(_ kind: String) -> String {
    switch kind {
    case "photo": return "Фото"
    case "video": return "Видео"
    default: return "Текст"
    }
}

private func storyFileSize(_ bytes: Int) -> String {
    if bytes >= 1024 * 1024 { return String(format: "%.1f МБ", Double(bytes) / 1_048_576.0) }
    return "\(max(1, bytes / 1024)) КБ"
}

private func storyVideoClock(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.rounded()))
    return String(format: "%d:%02d", total / 60, total % 60)
}

/// Обрезает текст до лимита в UTF-16-единицах, не разрывая графемы (эмодзи = 2 единицы).
private func storyClampText(_ raw: String, limit: Int = StoryRules.maxText) -> String {
    guard raw.utf16.count > limit else { return raw }
    var out = ""
    for character in raw {
        let candidate = out + String(character)
        if candidate.utf16.count > limit { break }
        out = candidate
    }
    return out
}

/// Группирует плоский ответ /stories по авторам: свои — первыми, затем непросмотренные,
/// затем по свежести. Внутри автора — по id (сервер вставляет истории по возрастанию id).
private func storyAuthors(from items: [StoryItem], myUsername: String) -> [StoryAuthor] {
    var order: [String] = []
    var buckets: [String: [StoryItem]] = [:]
    for item in items {
        if buckets[item.username] == nil { order.append(item.username) }
        buckets[item.username, default: []].append(item)
    }
    let mine = myUsername.trimmingCharacters(in: .whitespacesAndNewlines)
    var authors: [StoryAuthor] = order.compactMap { username in
        guard let list = buckets[username], !list.isEmpty else { return nil }
        let sorted = list.sorted { $0.id < $1.id }
        let isMine = !mine.isEmpty && username.caseInsensitiveCompare(mine) == .orderedSame
        return StoryAuthor(username: username, avatar: sorted.first?.avatar, items: sorted, isMine: isMine)
    }
    authors.sort { a, b in
        if a.isMine != b.isMine { return a.isMine }
        if a.hasUnseen != b.hasUnseen { return a.hasUnseen }
        if a.latestDate != b.latestDate { return a.latestDate > b.latestDate }
        return a.username.localizedCaseInsensitiveCompare(b.username) == .orderedAscending
    }
    return authors
}

// MARK: - API историй

private enum StoryAPI {
    /// Ответ POST /stories — сервер отдаёт { "id": <long> }.
    private struct Created: Decodable {
        let id: Int64
    }

    static func fetch(token: String) async throws -> [StoryItem] {
        try await API.request("GET", "/stories", token: token)
    }

    /// POST /stories: kind + text + mediaId (mediaId только для photo/video).
    static func publish(kind: String, text: String, mediaId: String?, token: String) async throws {
        var body: [String: Any] = ["kind": kind, "text": text]
        if let mediaId, !mediaId.isEmpty { body["mediaId"] = mediaId }
        let _: Created = try await API.request("POST", "/stories", body: body, token: token)
    }

    /// Отметка просмотра — best-effort, ошибки намеренно глотаем (как в вебе: .catch(() => {})).
    static func markViewed(id: Int64, token: String) async {
        try? await API.requestVoid("POST", "/stories/\(id)/view", token: token)
    }

    /// DELETE /stories/{id} — только своя история; сервер вернёт 404, если уже удалена.
    static func delete(id: Int64, token: String) async throws {
        try await API.requestVoid("DELETE", "/stories/\(id)", token: token)
    }
}

// MARK: - Загрузка сырого файла на /media (private)

/// Копия логики NativeMediaUploader (он private в MediaNative.swift), но с лимитами историй:
/// photo — 20 МБ, video — 60 МБ. Заголовки и формат ответа — как у веба и чатов.
private enum StoryUploader {
    private struct UploadReply: Decodable {
        let id: String
    }

    private static let headerNameAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func upload(data: Data, kind: String, filename: String, mime: String, token: String) async throws -> String {
        let isVideo = kind == "video"
        let limit = isVideo ? StoryRules.videoMaxBytes : StoryRules.photoMaxBytes
        let limitMessage = isVideo ? "Видео больше 60 МБ" : "Фото больше 20 МБ"
        let fallbackName = isVideo ? "story-video.mp4" : "photo.jpg"
        let fallbackMime = isVideo ? "video/mp4" : "image/jpeg"

        guard !data.isEmpty else {
            throw APIError(message: "Файл пустой", status: 400)
        }
        guard data.count <= limit else {
            throw APIError(message: limitMessage, status: 413)
        }

        let safeName = cleanFileName(filename, fallback: fallbackName)
        let safeMime = cleanMime(mime, fallback: fallbackMime)
        let encodedName = safeName.addingPercentEncoding(withAllowedCharacters: headerNameAllowed) ?? "story"

        var components = URLComponents(string: SandiConfig.server + "/media")
        components?.queryItems = [URLQueryItem(name: "kind", value: kind)]
        guard let url = components?.url else {
            throw APIError(message: "Не удалось собрать адрес загрузки", status: nil)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        request.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(safeMime, forHTTPHeaderField: "Content-Type")
        request.setValue(encodedName, forHTTPHeaderField: "X-File-Name")
        request.setValue(safeMime, forHTTPHeaderField: "X-File-Type")
        request.httpBody = data

        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw APIError(message: "Загрузка отменена", status: nil)
        } catch let error as URLError where error.code == .timedOut {
            throw APIError(message: "Сервер Sandi отвечает слишком долго. Попробуйте ещё раз.", status: nil)
        } catch {
            throw APIError(message: "Нет связи с сервером Sandi. Проверьте интернет и попробуйте ещё раз.", status: nil)
        }

        let body = result.0
        let http = result.1 as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        if let ngrok = http?.value(forHTTPHeaderField: "Ngrok-Error-Code"), !ngrok.isEmpty {
            throw APIError(message: "Сервер Sandi сейчас не в сети. Попробуйте позже.", status: 503)
        }
        guard (200..<300).contains(status) else {
            throw APIError(message: uploadErrorText(status: status, data: body, limitMessage: limitMessage), status: status)
        }

        do {
            let reply = try JSONDecoder().decode(UploadReply.self, from: body)
            let id = reply.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else {
                throw APIError(message: "Сервер не вернул идентификатор файла", status: status)
            }
            return id
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError(message: "Сервер вернул неожиданный ответ при загрузке файла (код \(status))", status: status)
        }
    }

    /// Убирает разделители/переводы строк; сервер сам чистит имя, но лучше не присылать мусор.
    private static func cleanFileName(_ raw: String, fallback: String) -> String {
        var name = raw
            .replacingOccurrences(of: "|", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\0", with: "")
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.utf16.count > 120 {
            var cut = ""
            for character in name {
                let candidate = cut + String(character)
                if candidate.utf16.count > 120 { break }
                cut = candidate
            }
            name = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name.isEmpty ? fallback : name
    }

    private static func cleanMime(_ raw: String, fallback: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 120, !value.contains("\r"), !value.contains("\n") else { return fallback }
        if value.range(of: "^[a-zA-Z0-9!#$&^_.+-]+/[a-zA-Z0-9!#$&^_.+-]+$", options: .regularExpression) == nil {
            return fallback
        }
        return value
    }

    private static func uploadErrorText(status: Int, data: Data, limitMessage: String) -> String {
        if let server = serverText(data) { return server }
        switch status {
        case 401: return "Сессия истекла — войдите снова"
        case 402: return "Не хватает scoins"
        case 403: return "Доступ запрещён"
        case 404: return "Не найдено"
        case 413: return limitMessage
        case 429: return "Слишком часто — попробуйте чуть позже"
        case 500...599: return "Сервер Sandi сейчас не в сети. Попробуйте позже."
        default: return "Не удалось загрузить файл (код \(status))"
        }
    }

    /// Сервер отвечает JSON-строкой (`"Файл слишком большой"`) или объектом с error/message/detail.
    private static func serverText(_ data: Data) -> String? {
        if let s = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String, !s.isEmpty {
            return s
        }
        if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["error", "message", "detail", "title"] {
                if let s = dict[key] as? String, !s.isEmpty { return s }
            }
        }
        if let s = String(data: data, encoding: .utf8) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, trimmed.count < 300, !trimmed.hasPrefix("<") { return trimmed }
        }
        return nil
    }
}

// MARK: - Загрузка видео истории для просмотра (Bearer → временный файл)

/// /media/{id} требует Authorization, поэтому видео скачивается во временную папку и играет
/// из локального файла (без приватных ключей AVURLAsset и без токена в URL).
/// Файл кэшируется по mediaId: медиа на сервере неизменяемо, повторный просмотр — без сети.
private enum StoryVideoLoader {
    private static let folderName = "sandi-story-videos"

    private static func safeID(_ raw: String) -> String? {
        let clean = raw.filter { $0.isLetter || $0.isNumber }
        return clean.isEmpty ? nil : clean
    }

    private static func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    private static func cachedURL(_ safe: String) -> URL? {
        let folder = directory()
        for ext in ["mp4", "mov", "m4v", "webm"] {
            let url = folder.appendingPathComponent(safe + "." + ext)
            if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? NSNumber, size.intValue > 0 {
                return url
            }
        }
        return nil
    }

    static func load(mediaId: String, token: String) async throws -> URL {
        guard let safe = safeID(mediaId) else {
            throw APIError(message: "Видео истории не найдено", status: nil)
        }
        if let cached = cachedURL(safe) { return cached }
        // URL собираем здесь, а не через AppModel.mediaURL: AppModel — @MainActor, а загрузчик
        // намеренно nonisolated (его можно звать из любого контекста).
        guard let url = URL(string: SandiConfig.server + "/media/" + safe) else {
            throw APIError(message: "Видео истории не найдено", status: nil)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 120
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        request.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")

        let result: (URL, URLResponse)
        do {
            result = try await URLSession.shared.download(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw APIError(message: "Загрузка отменена", status: nil)
        } catch let error as URLError where error.code == .timedOut {
            throw APIError(message: "Сервер Sandi отвечает слишком долго. Попробуйте ещё раз.", status: nil)
        } catch {
            throw APIError(message: "Нет связи с сервером Sandi. Проверьте интернет и попробуйте ещё раз.", status: nil)
        }

        let tempURL = result.0
        let response = result.1
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            try? FileManager.default.removeItem(at: tempURL)
            switch status {
            case 401: throw APIError(message: "Сессия истекла — войдите снова", status: 401)
            case 404: throw APIError(message: "Видео истории не найдено", status: 404)
            case 429: throw APIError(message: "Слишком часто — попробуйте чуть позже", status: 429)
            default: throw APIError(message: "Не удалось загрузить видео (код \(status))", status: status)
            }
        }

        // Расширение — по Content-Type ответа /media/{id} (Results.File отдаёт сохранённый тип).
        let mime = (response.mimeType ?? "").lowercased()
        let ext: String
        if mime.contains("quicktime") { ext = "mov" }
        else if mime.contains("webm") { ext = "webm" }
        else if mime.contains("m4v") { ext = "m4v" }
        else { ext = "mp4" }

        let folder = directory()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(safe + "." + ext)
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.moveItem(at: tempURL, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            throw APIError(message: "Не удалось сохранить видео для просмотра", status: nil)
        }
        return destination
    }
}

// MARK: - Просмотр истории (полноэкранно)

/// Полноэкранный просмотр историй одного автора.
/// Открывается из StoriesView через `.fullScreenCover(item:)`; закрывается `dismiss`.
/// Тап слева — назад (с первой истории — закрыть), тап справа — дальше (с последней — закрыть).
/// Фото/текст листаются сами через ~5 с; видео — по окончании воспроизведения.
private struct StoryViewer: View {
    let target: StoryViewerTarget

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var items: [StoryItem]
    @State private var index: Int
    @State private var progress: Double = 0
    @State private var retryToken = 0

    @State private var videoPlayer: AVPlayer?
    @State private var videoLoading = false
    @State private var videoError: String?
    @State private var videoDuration: Double = 0
    @State private var isMuted = false

    @State private var deleting = false
    @State private var showDeleteConfirm = false
    @State private var actionError: String?

    init(target: StoryViewerTarget) {
        self.target = target
        let safeIndex = target.items.isEmpty ? 0 : min(max(0, target.startIndex), target.items.count - 1)
        _items = State(initialValue: target.items)
        _index = State(initialValue: safeIndex)
    }

    // MARK: Производные значения

    private var current: StoryItem? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    /// Меняется при смене истории/списка/ретрая — перезапускает `.task(id:)`.
    private var taskKey: String {
        guard let story = current else { return "empty-\(items.count)-\(retryToken)" }
        return "\(story.id)-\(index)-\(items.count)-\(retryToken)"
    }

    private var myUsername: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var authToken: String {
        model.token ?? ""
    }

    private var photoUnavailable: Bool {
        guard let story = current, story.kind == "photo" else { return false }
        guard !authToken.isEmpty, AppModel.mediaURL(story.mediaId) != nil else { return true }
        return false
    }

    private var currentCaption: String {
        guard let story = current else { return "" }
        return storyCaption(story)
    }

    private func isOwn(_ story: StoryItem) -> Bool {
        if target.isMine { return true }
        let me = myUsername
        return !me.isEmpty && story.username.caseInsensitiveCompare(me) == .orderedSame
    }

    // MARK: Body

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Медиа/фон на весь экран (GeometryReader + ignoresSafeArea → честный full-bleed).
            GeometryReader { geo in
                mediaLayer
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            .ignoresSafeArea()

            scrims
            tapZones
            controls
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .task(id: taskKey) {
            await runCurrent()
        }
        .onDisappear {
            stopVideo()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                if current?.kind == "video", videoError == nil, !videoLoading {
                    videoPlayer?.play()
                }
            } else {
                videoPlayer?.pause()
            }
        }
        .confirmationDialog("Удалить историю?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                deleteCurrent()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("История исчезнет для всех и не сможет быть восстановлена.")
        }
        .simultaneousGesture(swipeDownToClose)
    }

    // MARK: Слои

    @ViewBuilder
    private var mediaLayer: some View {
        if let story = current {
            switch story.kind {
            case "photo":
                if let url = AppModel.mediaURL(story.mediaId), !authToken.isEmpty {
                    AuthImage(url: url, token: authToken) {
                        ZStack {
                            Color.black
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(1.15)
                        }
                    }
                    // .id — чтобы при смене истории не мелькал кадр предыдущей (AuthImage хранит image в @State).
                    .id(story.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                } else {
                    Color.black
                }
            case "video":
                if let player = videoPlayer {
                    StoryVideoSurface(player: player)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    Color.black
                }
            default:
                storyTextGradient(story.username)
            }
        } else {
            Color.black
        }
    }

    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Color.black.opacity(0.72), Color.black.opacity(0.0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 180)
            Spacer(minLength: 0)
            LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.80)], startPoint: .top, endPoint: .bottom)
                .frame(height: 210)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Тап-зоны: слева — назад, справа — вперёд. Кнопки шапки/футера лежат выше и получают тапы первыми.
    private var tapZones: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(Color.black.opacity(0.001))
                .contentShape(Rectangle())
                .onTapGesture { goPrevious() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(Text("Предыдущая история"))
                .accessibilityAddTraits(.isButton)
            Rectangle()
                .fill(Color.black.opacity(0.001))
                .contentShape(Rectangle())
                .onTapGesture { goNext() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(Text("Следующая история"))
                .accessibilityAddTraits(.isButton)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private var controls: some View {
        VStack(spacing: 0) {
            progressAndHeader
            bottomContent
                .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var progressAndHeader: some View {
        if let story = current {
            StoryProgressBar(items: items, index: index, progress: progress)
                .allowsHitTesting(false)
                .padding(.horizontal, 12)
                .padding(.top, 6)
            header(story)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            if let actionError {
                ErrorBanner(text: actionError)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
        }
    }

    /// Нижняя часть: контент по центру (текст/ошибка/загрузка), подпись и футер.
    /// Spacer'ы — прямые дети VStack, поэтому футер всегда прижат к низу, а сообщение — по центру.
    private var bottomContent: some View {
        VStack(spacing: 0) {
            if let story = current {
                if story.kind == "text" {
                    Spacer(minLength: 0)
                    textContent(story)
                    Spacer(minLength: 0)
                } else {
                    Spacer(minLength: 0)
                    if let videoError {
                        mediaMessage(icon: "video.slash.fill", text: videoError, showRetry: true)
                    } else if videoLoading {
                        loadingPill("Загружаем видео…")
                    } else if photoUnavailable {
                        mediaMessage(icon: "photo", text: "Фото истории недоступно", showRetry: false)
                    }
                    Spacer(minLength: 0)
                    if !currentCaption.isEmpty {
                        captionView(currentCaption)
                    }
                }
                footer(story)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Шапка / футер / контент

    private func header(_ story: StoryItem) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 9) {
                StoryAvatar(username: story.username, avatar: story.avatar, token: model.token, size: 38)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.9))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("@" + story.username)
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if isOwn(story) {
                            Text("вы")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.white.opacity(0.18)))
                        }
                    }
                    Text(storyKindTitle(story.kind) + " · " + storyAgo(story.createdAt))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }
            .allowsHitTesting(false)

            Spacer(minLength: 6)

            if story.kind == "video" {
                GlassIconButton(
                    systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    tint: .white,
                    size: 38
                ) {
                    isMuted.toggle()
                    videoPlayer?.isMuted = isMuted
                }
                .accessibilityLabel(Text(isMuted ? "Включить звук" : "Выключить звук"))
            }

            GlassIconButton(systemName: "xmark", tint: .white, size: 38) {
                close()
            }
            .accessibilityLabel(Text("Закрыть истории"))
        }
    }

    private func footer(_ story: StoryItem) -> some View {
        HStack(spacing: 10) {
            Text("Исчезнет через 24 часа")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.74))
                .allowsHitTesting(false)
            Spacer(minLength: 8)
            if isOwn(story) {
                if story.views > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "eye.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("\(story.views)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.white.opacity(0.78))
                    .allowsHitTesting(false)
                    .accessibilityLabel(Text("Просмотров: \(story.views)"))
                }
                Button {
                    Haptics.light()
                    showDeleteConfirm = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(deleting ? "Удаляю…" : "Удалить")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Sandi.danger)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Sandi.danger.opacity(0.16)))
                    .overlay(Capsule().strokeBorder(Sandi.danger.opacity(0.32), lineWidth: 0.7))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.94))
                .disabled(deleting)
                .opacity(deleting ? 0.55 : 1)
                .accessibilityLabel(Text("Удалить историю"))
            }
        }
    }

    private func textContent(_ story: StoryItem) -> some View {
        let value = story.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return Text(value)
            .font(.system(size: storyTextFontSize(value), weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineSpacing(5)
            .lineLimit(24)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 26)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .shadow(color: .black.opacity(0.38), radius: 14, x: 0, y: 5)
            .allowsHitTesting(false)
    }

    private func storyTextFontSize(_ text: String) -> CGFloat {
        let units = text.utf16.count
        if units <= 80 { return 34 }
        if units <= 160 { return 30 }
        if units <= 260 { return 26 }
        return 22
    }

    private func storyCaption(_ story: StoryItem) -> String {
        story.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func captionView(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .lineSpacing(3)
            .lineLimit(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.36))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7)
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            .allowsHitTesting(false)
    }

    private func loadingPill(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .tint(.white)
                .scaleEffect(0.85)
            Text(text)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .sandiGlassCapsule()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func mediaMessage(icon: String, text: String, showRetry: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white.opacity(0.82))
                .allowsHitTesting(false)
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .allowsHitTesting(false)
            if showRetry {
                SoftButton(title: "Повторить", systemImage: "arrow.clockwise", tint: .white) {
                    retryToken += 1
                }
                .frame(width: 180)
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 10)
    }

    /// Фон текстовой истории: детерминированный градиент по нику автора.
    private func storyTextGradient(_ seed: String) -> some View {
        var hash: UInt64 = 5381
        for byte in seed.utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        let base = Double(hash % 360) / 360.0
        let first = Color(hue: base, saturation: 0.64, brightness: 0.56)
        let second = Color(hue: (base + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.74, brightness: 0.40)
        let third = Color(hue: (base + 0.28).truncatingRemainder(dividingBy: 1), saturation: 0.62, brightness: 0.22)
        return LinearGradient(colors: [first, second, third], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: Жесты

    private var swipeDownToClose: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dy = value.translation.height
                let dx = value.translation.width
                if dy > 90 && abs(dx) < 140 {
                    close()
                }
            }
    }

    // MARK: Навигация

    private func goNext() {
        stopVideo()
        if index < items.count - 1 {
            index += 1
        } else {
            close()
        }
    }

    private func goPrevious() {
        stopVideo()
        if index > 0 {
            index -= 1
        } else {
            close()
        }
    }

    private func close() {
        stopVideo()
        dismiss()
    }

    private func stopVideo() {
        videoPlayer?.pause()
        videoPlayer = nil
        videoLoading = false
    }

    // MARK: Удаление своей истории

    private func deleteCurrent() {
        guard let story = current, let token = model.token, !token.isEmpty, !deleting else { return }
        deleting = true
        actionError = nil
        let storyID = story.id
        Task { @MainActor in
            do {
                try await StoryAPI.delete(id: storyID, token: token)
                deleting = false
                Haptics.success()
                stopVideo()
                withAnimation(reduceMotion ? nil : Motion.soft) {
                    items.removeAll { $0.id == storyID }
                }
                guard !items.isEmpty else {
                    close()
                    return
                }
                if index >= items.count { index = items.count - 1 }
                retryToken += 1
            } catch let error as APIError {
                deleting = false
                actionError = error.message
                Haptics.error()
            } catch {
                deleting = false
                actionError = "Не удалось удалить историю. Попробуйте ещё раз."
                Haptics.error()
            }
        }
    }

    // MARK: Запуск текущей истории

    @MainActor
    private func runCurrent() async {
        stopVideo()
        actionError = nil
        videoError = nil
        progress = 0
        guard !items.isEmpty else { return }
        guard items.indices.contains(index) else {
            // Индекс устарел (например, после удаления): чиним и выходим — .task(id:) перезапустится.
            index = max(0, items.count - 1)
            return
        }
        guard let story = current else { return }
        markViewed(story)
        if story.kind == "video" {
            await runVideo(story)
        } else {
            await runTimed(story)
        }
    }

    /// Отметка просмотра: локально + best-effort POST /stories/{id}/view (свои не отмечаем).
    private func markViewed(_ story: StoryItem) {
        guard !isOwn(story) else { return }
        if let i = items.firstIndex(where: { $0.id == story.id }), !items[i].seen {
            items[i].seen = true
        }
        guard let token = model.token, !token.isEmpty else { return }
        let storyID = story.id
        Task { await StoryAPI.markViewed(id: storyID, token: token) }
    }

    /// Фото и текст: прогресс по времени. Reduce Motion — крупный шаг обновления (0.2 с),
    /// но автопереход сохраняется (это функция просмотра, а не декоративная анимация).
    @MainActor
    private func runTimed(_ story: StoryItem) async {
        let total = story.kind == "text" ? StoryRules.textSeconds : StoryRules.photoSeconds
        let step = reduceMotion ? 0.2 : 0.05
        let started = Date()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
            if Task.isCancelled { return }
            let elapsed = Date().timeIntervalSince(started)
            let value = min(1, max(0, elapsed / total))
            progress = value
            if value >= 1 {
                if !Task.isCancelled { goNext() }
                return
            }
        }
    }

    /// Видео: скачать во временный файл, играть с авто-плеем, прогресс — по currentTime.
    /// По окончании (currentTime >= duration) — следующая история.
    @MainActor
    private func runVideo(_ story: StoryItem) async {
        guard let token = model.token, !token.isEmpty else {
            videoError = "Нужно войти в аккаунт"
            return
        }
        guard let mediaId = story.mediaId, !mediaId.isEmpty else {
            videoError = "Видео истории не найдено"
            return
        }

        videoLoading = true
        videoError = nil
        progress = 0

        let localURL: URL
        do {
            localURL = try await StoryVideoLoader.load(mediaId: mediaId, token: token)
        } catch {
            if Task.isCancelled { return }
            videoLoading = false
            videoError = (error as? APIError)?.message ?? "Не удалось загрузить видео"
            Haptics.error()
            return
        }
        if Task.isCancelled { return }

        let asset = AVURLAsset(url: localURL)
        let loadedSeconds = (try? await asset.load(.duration))?.seconds ?? 0
        if Task.isCancelled { return }

        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        player.isMuted = isMuted
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        videoDuration = (loadedSeconds.isFinite && loadedSeconds > 0) ? loadedSeconds : 0
        videoPlayer = player
        videoLoading = false
        progress = 0
        player.play()

        let step = reduceMotion ? 0.2 : 0.05
        var unknownDurationTicks = 0
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
            if Task.isCancelled { return }
            if let currentItem = player.currentItem, currentItem.status == .failed {
                stopVideo()
                videoError = "Не удалось воспроизвести видео"
                Haptics.error()
                return
            }
            let time = player.currentTime().seconds
            let itemDuration = player.currentItem?.duration.seconds ?? 0
            let duration = videoDuration > 0 ? videoDuration : itemDuration
            if duration.isFinite, duration > 0 {
                let value = min(1, max(0, time / duration))
                progress = value
                if time >= duration - 0.06 {
                    progress = 1
                    break
                }
            } else {
                unknownDurationTicks += 1
                // ~10 с не можем определить длительность — считаем видео битым, даём «Повторить».
                if unknownDurationTicks > Int(10.0 / step) {
                    stopVideo()
                    videoError = "Не удалось воспроизвести видео"
                    Haptics.error()
                    return
                }
            }
        }
        if Task.isCancelled { return }
        goNext()
    }
}

// MARK: - Прогресс-бары историй

/// Полоски прогресса: пройденные — белые, текущая — растёт по progress, будущие — полупрозрачные.
private struct StoryProgressBar: View {
    let items: [StoryItem]
    let index: Int
    let progress: Double

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { position in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.28))
                        Capsule().fill(Color.white)
                            .frame(width: max(0, geo.size.width * storyFill(position)))
                    }
                }
                .frame(height: 3.5)
                .clipShape(Capsule())
                .accessibilityHidden(true)
            }
        }
    }

    private func storyFill(_ position: Int) -> CGFloat {
        if position < index { return 1 }
        if position == index { return CGFloat(min(max(progress, 0), 1)) }
        return 0
    }
}

// MARK: - Видео-слой (AVPlayerLayer, aspect fill)

/// UIView с AVPlayerLayer в качестве layerClass: видео на весь экран, без элементов управления.
/// Тапы обрабатывают SwiftUI-слои выше (tapZones/controls), поэтому view не перехватывает касания.
private struct StoryVideoSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> StoryVideoContainerView {
        let view = StoryVideoContainerView()
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: StoryVideoContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = .resizeAspectFill
    }
}

private final class StoryVideoContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

// MARK: - Мелкие view: аватар, кружок автора, строка автора, сегменты

private struct StoryAvatar: View {
    let username: String
    let avatar: String?
    let token: String?
    var size: CGFloat = 52

    var body: some View {
        AvatarView(
            title: username,
            imageId: AppModel.avatarImageId(avatar),
            token: token,
            size: size,
            emoji: AppModel.avatarEmoji(avatar)
        )
    }
}

/// Кружок автора в горизонтальной ленте. Своя история — с бейджем «+» (открывает AddStoryView).
private struct StoryAuthorTile: View {
    let author: StoryAuthor
    let token: String?
    let onOpen: () -> Void
    var onAdd: (() -> Void)? = nil

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button {
                Haptics.light()
                onOpen()
            } label: {
                VStack(spacing: 6) {
                    ring
                    label
                }
                .frame(width: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.96))
            .accessibilityLabel(Text(author.isMine ? "Моя история" : "Истории @" + author.username))

            if author.isMine, let onAdd {
                Button {
                    Haptics.light()
                    onAdd()
                } label: {
                    plusBadge
                }
                .buttonStyle(PressScaleStyle(scale: 0.9))
                .offset(x: -1, y: 1)
                .accessibilityLabel(Text("Добавить историю"))
            }
        }
        .frame(width: 84)
    }

    /// Синее кольцо — есть непросмотренные (или это ваши истории); серое — всё просмотрено.
    private var ring: some View {
        ZStack {
            if author.hasUnseen || author.isMine {
                Circle()
                    .stroke(
                        LinearGradient(colors: [Sandi.accent, Sandi.accent3], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 2.6
                    )
                    .frame(width: 72, height: 72)
            } else {
                Circle()
                    .stroke(Color.white.opacity(0.16), lineWidth: 2)
                    .frame(width: 72, height: 72)
            }
            StoryAvatar(username: author.username, avatar: author.avatar, token: token, size: 62)
        }
        .frame(width: 72, height: 72)
    }

    @ViewBuilder
    private var label: some View {
        if author.isMine {
            Text("Вы")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(Sandi.accent.opacity(0.30)))
                .overlay(Capsule().strokeBorder(Sandi.accent.opacity(0.45), lineWidth: 0.7))
        } else {
            Text(author.username)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(author.hasUnseen ? Sandi.text : Sandi.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 82)
        }
    }

    private var plusBadge: some View {
        ZStack {
            Circle()
                .fill(Sandi.accentGradient)
                .frame(width: 26, height: 26)
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(.white)
        }
        .overlay(Circle().strokeBorder(Sandi.bg, lineWidth: 2.2))
        .contentShape(Circle())
    }
}

/// Кружок «Добавить» — когда своих историй ещё нет.
private struct StoryAddTile: View {
    let onAdd: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            onAdd()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.06))
                        .frame(width: 72, height: 72)
                    Circle()
                        .strokeBorder(Sandi.stroke, style: StrokeStyle(lineWidth: 1.4, dash: [6, 5]))
                        .frame(width: 72, height: 72)
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Sandi.accent3)
                }
                Text("Добавить")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
            }
            .frame(width: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .accessibilityLabel(Text("Добавить историю"))
    }
}

/// Строка автора в вертикальном списке «Все истории».
private struct StoryAuthorRow: View {
    let author: StoryAuthor
    let token: String?
    let onOpen: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            onOpen()
        } label: {
            HStack(spacing: 12) {
                avatarRing
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("@" + author.username)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if author.isMine {
                            Text("вы")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(Sandi.accent3)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Sandi.accent.opacity(0.20)))
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                if author.hasUnseen {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Sandi.accent3)
                            .frame(width: 6, height: 6)
                        Text("\(author.unseenCount)")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(Sandi.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Sandi.accent.opacity(0.24)))
                    .overlay(Capsule().strokeBorder(Sandi.accent.opacity(0.40), lineWidth: 0.7))
                    .accessibilityLabel(Text("Новых историй: \(author.unseenCount)"))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sandi.faint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Sandi.panel.opacity(0.50))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(author.hasUnseen ? Sandi.accent.opacity(0.30) : Sandi.stroke, lineWidth: 0.8)
            )
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .accessibilityLabel(Text((author.isMine ? "Ваши истории" : "Истории @" + author.username) + ", " + subtitle))
    }

    private var subtitle: String {
        var parts: [String] = [storyCount(author.items.count)]
        let ago = storyAgo(author.latestCreatedAt)
        if !ago.isEmpty { parts.append(ago) }
        if author.isMine {
            parts.append("это вы")
        } else if author.hasUnseen {
            parts.append("есть новые")
        } else {
            parts.append("просмотрено")
        }
        return parts.joined(separator: " · ")
    }

    private var avatarRing: some View {
        ZStack {
            if author.hasUnseen || author.isMine {
                Circle()
                    .stroke(
                        LinearGradient(colors: [Sandi.accent, Sandi.accent3], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 2.2
                    )
                    .frame(width: 56, height: 56)
            } else {
                Circle()
                    .stroke(Color.white.opacity(0.16), lineWidth: 1.8)
                    .frame(width: 56, height: 56)
            }
            StoryAvatar(username: author.username, avatar: author.avatar, token: token, size: 46)
        }
        .frame(width: 56, height: 56)
    }
}

/// Сегменты «Текст» / «Фото» / «Видео».
private struct StoryKindTabs: View {
    @Binding var selection: StoryAddKind
    var reduceMotion: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            ForEach(StoryAddKind.allCases) { kind in
                Button {
                    Haptics.selection()
                    selection = kind
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: kind.icon)
                            .font(.system(size: 13, weight: .bold))
                        Text(kind.title)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(selection == kind ? Color.white : Sandi.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background {
                        if selection == kind {
                            Capsule(style: .continuous).fill(Sandi.accentGradient)
                                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                        } else {
                            Capsule(style: .continuous).fill(Color.white.opacity(0.06))
                                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(PressScaleStyle(scale: 0.97))
                .accessibilityAddTraits(selection == kind ? [.isSelected] : [])
            }
        }
        .animation(reduceMotion ? nil : Motion.soft, value: selection)
    }
}

// MARK: - Лист «Истории»

/// Лист «Истории»: загрузка GET /stories, горизонтальная лента кружков и список авторов.
/// Тап по автору — полноэкранный StoryViewer; «+ Добавить историю» — AddStoryView.
/// Вызывающему достаточно: `.sheet(isPresented:) { StoriesView().environmentObject(model) }`.
/// Прямое открытие: `StoriesView(initialUsername: "username")` — после успешной загрузки
/// сразу откроет истории этого автора (если они есть), иначе останется на списке.
struct StoriesView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Необязательный автор, чьи истории открыть сразу после загрузки (из ленты чатов).
    /// `nil` — обычный список; `StoriesView()` работает как раньше.
    var initialUsername: String? = nil

    /// Явный init: сохраняет `StoriesView()` и добавляет `StoriesView(initialUsername:)`
    /// (у структуры есть private @State, поэтому синтезированный memberwise init недоступен извне).
    init(initialUsername: String? = nil) {
        self.initialUsername = initialUsername
    }

    @State private var items: [StoryItem] = []
    @State private var loading = true
    @State private var refreshing = false
    @State private var errorText: String?
    @State private var showAdd = false
    @State private var viewerTarget: StoryViewerTarget?
    /// Авто-открытие историй из `initialUsername` — один раз за показ листа.
    @State private var didAutoOpen = false
    @State private var localToast: ToastMessage?
    @State private var toastTask: Task<Void, Never>?

    // MARK: Производные значения

    private var myUsername: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var authors: [StoryAuthor] {
        storyAuthors(from: items, myUsername: myUsername)
    }

    private var otherAuthors: [StoryAuthor] {
        authors.filter { !$0.isMine }
    }

    // MARK: Body

    var body: some View {
        ZStack(alignment: .top) {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    addCard
                    content
                    hintCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .animation(reduceMotion ? nil : Motion.soft, value: authors.map { $0.id })
            }
            .refreshable {
                await load(silent: true)
            }

            // Корневой ToastOverlay лежит под шторкой, поэтому дублируем тост внутри листа.
            // ZStack — область контента под шапкой, так что тост появляется сразу под заголовком.
            ToastOverlay(toast: localToast)
                .padding(.top, 6)
                .animation(reduceMotion ? nil : Motion.appear, value: localToast)
                .allowsHitTesting(false)
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .sheet(isPresented: $showAdd) {
            AddStoryView(onPublished: {
                showLocalToast("История опубликована", icon: "sparkles", color: Sandi.accent2)
                Task { @MainActor in await load(silent: true) }
            })
            .environmentObject(model)
        }
        .fullScreenCover(item: $viewerTarget, onDismiss: {
            Task { @MainActor in await load(silent: true) }
        }) { target in
            StoryViewer(target: target)
                .environmentObject(model)
        }
        .task {
            await load()
        }
        .onDisappear {
            toastTask?.cancel()
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Sandi.accent2)
                    Text("Истории")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Text("Sandi · исчезают через 24 часа")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            SoftButton(title: "Закрыть", systemImage: "xmark", tint: Sandi.text) {
                dismiss()
            }
            .frame(width: 112)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.97), Sandi.bg.opacity(0.84), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    // MARK: Добавить историю

    private var addCard: some View {
        Button {
            Haptics.light()
            showAdd = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Sandi.accentGradient)
                        .frame(width: 46, height: 46)
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Добавить историю")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text("Текст, фото или видео · на 24 часа")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Sandi.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .sandiGlassCard(radius: 22)
        .accessibilityLabel(Text("Добавить историю"))
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        if loading && items.isEmpty {
            loadingView
        } else if authors.isEmpty {
            if let errorText {
                errorState(errorText)
            } else {
                EmptyStateView(
                    icon: "sparkles",
                    title: "Пока нет историй",
                    subtitle: "Добавьте первую — она исчезнет через 24 часа. Истории видят только те, с кем у вас есть переписка."
                )
                .padding(.top, 6)
            }
        } else {
            if let errorText {
                VStack(spacing: 8) {
                    ErrorBanner(text: errorText)
                    SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                        Task { await load(silent: true) }
                    }
                }
            }
            feedHeader
            authorsStrip
            SectionHeader(title: "Все истории", subtitle: "Нажмите на автора, чтобы смотреть")
                .padding(.top, 2)
            VStack(spacing: 8) {
                ForEach(authors) { author in
                    StoryAuthorRow(author: author, token: model.token) {
                        openViewer(author)
                    }
                }
            }
        }
    }

    private var feedHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            SectionHeader(title: "Лента", subtitle: "Синее кольцо — есть новые истории")
            Spacer(minLength: 6)
            Button {
                refreshManually()
            } label: {
                Group {
                    if refreshing {
                        ProgressView()
                            .tint(Sandi.accent3)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Sandi.text)
                    }
                }
                .frame(width: 36, height: 36)
                .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.92))
            .sandiGlass(Circle(), interactive: true)
            .disabled(refreshing)
            .accessibilityLabel(Text("Обновить истории"))
        }
    }

    private var authorsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                if let mine = authors.first(where: { $0.isMine }) {
                    StoryAuthorTile(
                        author: mine,
                        token: model.token,
                        onOpen: { openViewer(mine) },
                        onAdd: { showAdd = true }
                    )
                } else {
                    StoryAddTile {
                        showAdd = true
                    }
                }
                ForEach(otherAuthors) { author in
                    StoryAuthorTile(
                        author: author,
                        token: model.token,
                        onOpen: { openViewer(author) }
                    )
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -2)
    }

    private var hintCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Sandi.accent3)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("Истории исчезают через \(StoryRules.lifetimeHours) часа")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Их видят только вы и те, с кем у вас есть переписка.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Sandi.stroke, lineWidth: 0.8))
        .padding(.top, 4)
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(Sandi.accent)
            Text("Загружаем истории…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
        .padding(.bottom, 20)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 12) {
            ErrorBanner(text: message)
            SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                Task { await load() }
            }
        }
        .padding(.top, 10)
    }

    // MARK: Действия

    private func openViewer(_ author: StoryAuthor) {
        let list = author.items
        guard !list.isEmpty else { return }
        // Свои — с начала; у друзей — с первой непросмотренной (как в привычных историях).
        let start: Int
        if author.isMine {
            start = 0
        } else {
            start = list.firstIndex(where: { !$0.seen }) ?? 0
        }
        viewerTarget = StoryViewerTarget(
            username: author.username,
            items: list,
            isMine: author.isMine,
            startIndex: start
        )
    }

    private func refreshManually() {
        guard !refreshing else { return }
        Haptics.light()
        refreshing = true
        Task { @MainActor in
            await load(silent: true)
            refreshing = false
        }
    }

    private func showLocalToast(_ text: String, icon: String = "sparkles", color: Color = Sandi.accent2) {
        toastTask?.cancel()
        withAnimation(reduceMotion ? nil : Motion.appear) {
            localToast = ToastMessage(text: text, icon: icon, color: color)
        }
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                localToast = nil
            }
        }
    }

    // MARK: Загрузка

    @MainActor
    private func load(silent: Bool = false) async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            errorText = "Нужно войти в аккаунт"
            return
        }
        if !silent, items.isEmpty { loading = true }
        do {
            let list = try await StoryAPI.fetch(token: token)
            items = list
            errorText = nil
            loading = false
        } catch let error as APIError {
            loading = false
            errorText = error.message
        } catch {
            loading = false
            errorText = "Не удалось загрузить истории. Проверьте интернет и попробуйте ещё раз."
        }
    }
}

// MARK: - Лист «Новая история»

/// Лист добавления истории: сегменты «Текст» / «Фото» / «Видео», подпись, предпросмотр.
/// Публикация: (фото/видео → POST /media?kind=… сырым телом) → POST /stories { kind, text, mediaId }.
/// Успех: haptic, тост, `onPublished` (StoriesView перезагружает ленту и показывает тост), dismiss.
/// Вызывающему: `.sheet(isPresented:) { AddStoryView().environmentObject(model) }`
/// (из StoriesView — с `onPublished`, чтобы обновить список).
struct AddStoryView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Вызывается после успешной публикации (до dismiss): StoriesView по нему перезагружает ленту.
    var onPublished: (() -> Void)? = nil

    /// Явный init: гарантирует внутренний доступ `AddStoryView()` / `AddStoryView(onPublished:)`
    /// независимо от правил синтеза memberwise-инициализатора (все @State/@Environment — с дефолтами).
    init(onPublished: (() -> Void)? = nil) {
        self.onPublished = onPublished
    }

    @State private var kind: StoryAddKind = .text
    @State private var text = ""
    @State private var errorText: String?

    // Фото
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var loadingPhoto = false
    @State private var photoData: Data?
    @State private var photoBytes = 0

    // Видео
    @State private var videoItem: PhotosPickerItem?
    @State private var showVideoPicker = false
    @State private var loadingVideo = false
    @State private var videoData: Data?
    @State private var videoURL: URL?
    @State private var videoName = "story-video.mp4"
    @State private var videoMime = "video/mp4"
    @State private var videoBytes = 0
    @State private var videoDuration: Double = 0
    @State private var videoThumb: UIImage?

    // Публикация
    @State private var publishing = false
    @State private var uploading = false

    // MARK: Производные значения

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canPublish: Bool {
        switch kind {
        case .text:
            return !trimmedText.isEmpty && trimmedText.utf16.count <= StoryRules.maxText
        case .photo:
            return photoData != nil
        case .video:
            return videoData != nil && videoURL != nil
        }
    }

    private var publishTitle: String {
        if publishing {
            return uploading ? "Загружаю файл…" : "Публикую…"
        }
        return kind == .text ? "Опубликовать на 24 часа" : "Опубликовать"
    }

    private var footerHint: String? {
        if publishing {
            return uploading ? "Загружаю файл на сервер…" : "Публикую историю…"
        }
        switch kind {
        case .text:
            if trimmedText.isEmpty { return "Введите текст — его увидят друзья" }
            if trimmedText.utf16.count > StoryRules.maxText { return "Текст истории — до 400 символов" }
            return nil
        case .photo:
            return photoData == nil ? "Выберите фото — до 20 МБ" : nil
        case .video:
            return videoData == nil ? "Выберите видео — до 60 МБ" : nil
        }
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    StoryKindTabs(selection: $kind, reduceMotion: reduceMotion)
                    switch kind {
                    case .text:
                        textCard
                        textPreviewCard
                    case .photo:
                        photoSection
                        textCard
                    case .video:
                        videoSection
                        textCard
                    }
                    howItWorksCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .interactiveDismissDisabled(publishing)
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .photosPicker(isPresented: $showVideoPicker, selection: $videoItem, matching: .videos)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            handlePhotoItem(item)
        }
        .onChange(of: videoItem) { _, item in
            guard let item else { return }
            handleVideoItem(item)
        }
        .onChange(of: text) { _, newValue in
            let clamped = storyClampText(newValue)
            if clamped != newValue { text = clamped }
            if errorText != nil { errorText = nil }
        }
        .onChange(of: kind) { _, _ in
            errorText = nil
        }
        .onDisappear {
            // Черновик видео лежит в tmp; после закрытия листа он больше не нужен.
            // Публикация использует Data, поэтому даже если onDisappear сработает при показе
            // системного пикера, сам черновик и превью останутся в состоянии.
            cleanupDraftVideo()
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Sandi.accent2)
                    Text("Новая история")
                        .font(.system(size: 25, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Text("Sandi · исчезнет через 24 часа")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            SoftButton(title: "Закрыть", systemImage: "xmark", tint: Sandi.text) {
                close()
            }
            .frame(width: 112)
            .opacity(publishing ? 0.5 : 1)
            .disabled(publishing)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.97), Sandi.bg.opacity(0.84), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    // MARK: Нижняя панель

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let errorText {
                ErrorBanner(text: errorText)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if let footerHint {
                Text(footerHint)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
            PrimaryButton(
                title: publishTitle,
                systemImage: kind == .text ? "sparkles" : "paperplane.fill",
                enabled: canPublish && !publishing,
                loading: publishing
            ) {
                publish()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            LinearGradient(colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.92), Sandi.bg], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.appear, value: errorText)
        .animation(reduceMotion ? nil : Motion.appear, value: footerHint)
    }

    // MARK: Текст и подпись

    private var textCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: kind == .text ? "text.alignleft" : "text.bubble.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text(kind == .text ? "Текст истории" : "Подпись")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Spacer(minLength: 4)
                Text("\(text.utf16.count)/\(StoryRules.maxText)")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(text.utf16.count >= StoryRules.maxText ? Sandi.gold : Sandi.faint)
            }
            TextField(kind == .text ? "Что у вас нового?" : "Добавить подпись…", text: $text, axis: .vertical)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent)
                .lineLimit(kind == .text ? 5...10 : 2...5)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Sandi.panel.opacity(0.56)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Sandi.stroke, lineWidth: 0.8))
    }

    private var textPreviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Превью")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.faint)
            ZStack {
                LinearGradient(
                    colors: [Color(hex: "1E1B4B"), Color(hex: "3B1D6E"), Color(hex: "0B0F22")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Sandi.brandGradient
                    .opacity(0.22)
                Text(trimmedText.isEmpty ? "Ваш текст появится здесь" : trimmedText)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(trimmedText.isEmpty ? Color.white.opacity(0.45) : Color.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .lineLimit(9)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 20)
            }
            .frame(height: 240)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // MARK: Фото

    @ViewBuilder
    private var photoSection: some View {
        if let photoData, let image = UIImage(data: photoData) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    removeBadge(label: "Убрать фото") {
                        removePhoto()
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Sandi.success)
                    Text("Фото прикреплено · \(storyFileSize(photoBytes))")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 6)
                    replaceButton(title: "Заменить") {
                        if !loadingPhoto {
                            Haptics.light()
                            errorText = nil
                            showPhotoPicker = true
                        }
                    }
                }
            }
        } else {
            pickerCard(
                icon: "photo.on.rectangle.angled",
                title: loadingPhoto ? "Обрабатываю фото…" : "Выбрать фото",
                subtitle: loadingPhoto ? "Подождите немного" : "JPEG · до 20 МБ",
                loading: loadingPhoto,
                tint: Sandi.accent3
            ) {
                if !loadingPhoto {
                    Haptics.light()
                    errorText = nil
                    showPhotoPicker = true
                }
            }
        }
    }

    // MARK: Видео

    @ViewBuilder
    private var videoSection: some View {
        if videoData != nil, videoURL != nil {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    videoPreview(thumb: videoThumb)
                    removeBadge(label: "Убрать видео") {
                        removeVideo()
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Sandi.success)
                    Text(videoInfoLine)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer(minLength: 6)
                    replaceButton(title: "Заменить") {
                        if !loadingVideo {
                            Haptics.light()
                            errorText = nil
                            showVideoPicker = true
                        }
                    }
                }
            }
        } else {
            pickerCard(
                icon: "video.fill",
                title: loadingVideo ? "Готовлю видео…" : "Выбрать видео",
                subtitle: loadingVideo ? "Подождите немного" : "MP4 или MOV · до 60 МБ",
                loading: loadingVideo,
                tint: Sandi.accent2
            ) {
                if !loadingVideo {
                    Haptics.light()
                    errorText = nil
                    showVideoPicker = true
                }
            }
        }
    }

    private var videoInfoLine: String {
        var parts: [String] = []
        if videoDuration > 0 { parts.append(storyVideoClock(videoDuration)) }
        parts.append(storyFileSize(videoBytes))
        parts.append("прикреплено")
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func videoPreview(thumb: UIImage?) -> some View {
        ZStack {
            if let thumb {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Sandi.panel.opacity(0.72))
                    .frame(height: 300)
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "video.fill")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(Sandi.accent2)
                            Text("Видео прикреплено")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(Sandi.muted)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.46))
                    .frame(width: 58, height: 58)
                Image(systemName: "play.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: 2)
            }
            .allowsHitTesting(false)
        }
        .accessibilityHidden(true)
    }

    // MARK: Общие элементы выбора файла

    private func pickerCard(
        icon: String,
        title: String,
        subtitle: String,
        loading: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                if loading {
                    ProgressView()
                        .tint(tint)
                        .scaleEffect(1.05)
                } else {
                    ZStack {
                        Circle()
                            .fill(tint.opacity(0.16))
                            .frame(width: 54, height: 54)
                        Image(systemName: icon)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                }
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Sandi.panel.opacity(0.44)))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Sandi.stroke, style: StrokeStyle(lineWidth: 1.2, dash: [7, 6]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .disabled(loading)
        .accessibilityLabel(Text(title))
    }

    private func removeBadge(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.58))
                    .frame(width: 32, height: 32)
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(.white)
            }
            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.9))
        .padding(10)
        .accessibilityLabel(Text(label))
    }

    private func replaceButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.accent3)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Sandi.accent.opacity(0.16)))
                .overlay(Capsule().strokeBorder(Sandi.accent.opacity(0.32), lineWidth: 0.7))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.94))
        .accessibilityLabel(Text(title))
    }

    private var howItWorksCard: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Sandi.accent3)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("История исчезнет через 24 часа")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Её увидят только те, с кем у вас есть переписка. Фото — до 20 МБ, видео — до 60 МБ, текст — до 400 символов.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Sandi.stroke, lineWidth: 0.8))
    }

    // MARK: Действия с файлами

    private func removePhoto() {
        Haptics.light()
        photoData = nil
        photoBytes = 0
        errorText = nil
    }

    private func cleanupDraftVideo() {
        if let videoURL {
            try? FileManager.default.removeItem(at: videoURL)
        }
    }

    private func removeVideo() {
        Haptics.light()
        cleanupDraftVideo()
        videoData = nil
        videoURL = nil
        videoBytes = 0
        videoDuration = 0
        videoThumb = nil
        videoName = "story-video.mp4"
        videoMime = "video/mp4"
        errorText = nil
    }

    private func close() {
        guard !publishing else { return }
        dismiss()
    }

    private func handlePhotoItem(_ item: PhotosPickerItem) {
        Task { @MainActor in
            photoItem = nil
            guard !loadingPhoto, !publishing else { return }
            loadingPhoto = true
            errorText = nil
            defer { loadingPhoto = false }
            guard let raw = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: raw),
                  let jpeg = image.jpegData(compressionQuality: 0.86) else {
                errorText = "Не удалось прочитать фото. Выберите другое."
                Haptics.error()
                return
            }
            guard jpeg.count <= StoryRules.photoMaxBytes else {
                errorText = "Фото больше 20 МБ — выберите другое"
                Haptics.error()
                return
            }
            photoData = jpeg
            photoBytes = jpeg.count
            Haptics.light()
        }
    }

    private func handleVideoItem(_ item: PhotosPickerItem) {
        Task { @MainActor in
            videoItem = nil
            guard !loadingVideo, !publishing else { return }
            loadingVideo = true
            errorText = nil
            defer { loadingVideo = false }

            guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else {
                errorText = "Не удалось прочитать видео. Выберите другое."
                Haptics.error()
                return
            }
            guard data.count <= StoryRules.videoMaxBytes else {
                errorText = "Видео больше 60 МБ — выберите короче или в другом качестве"
                Haptics.error()
                return
            }

            let format = storyVideoFormat(for: data, item: item)
            guard format.ext == "mp4" || format.ext == "mov" else {
                errorText = "Этот формат видео не поддерживается — выберите MP4 или MOV"
                Haptics.error()
                return
            }

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("sandi-story-\(UUID().uuidString).\(format.ext)")
            do {
                try data.write(to: url, options: [.atomic])
            } catch {
                errorText = "Не удалось подготовить видео. Попробуйте ещё раз."
                Haptics.error()
                return
            }

            // Превью-кадр и длительность; если кадр не вышел — покажем карточку «Видео прикреплено».
            let asset = AVURLAsset(url: url)
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1080, height: 1080)
            let frameSeconds = (seconds.isFinite && seconds > 0.2) ? min(seconds * 0.25, 10) : 0.1
            var thumb: UIImage?
            if let result = try? await generator.image(at: CMTime(seconds: frameSeconds, preferredTimescale: 600)) {
                thumb = UIImage(cgImage: result.image)
            }

            if let old = videoURL {
                try? FileManager.default.removeItem(at: old)
            }
            videoData = data
            videoURL = url
            videoName = "story-video.\(format.ext)"
            videoMime = format.mime
            videoBytes = data.count
            videoDuration = (seconds.isFinite && seconds > 0) ? seconds : 0
            videoThumb = thumb
            errorText = nil
            Haptics.light()
        }
    }

    // MARK: Публикация

    private func publish() {
        guard !publishing, !uploading else { return }
        guard let token = model.token, !token.isEmpty else {
            errorText = "Нужно войти в аккаунт"
            Haptics.error()
            return
        }

        let caption = trimmedText
        guard caption.utf16.count <= StoryRules.maxText else {
            errorText = "Текст истории — до 400 символов"
            Haptics.error()
            return
        }
        switch kind {
        case .text:
            guard !caption.isEmpty else {
                errorText = "Введите текст истории"
                Haptics.error()
                return
            }
        case .photo:
            guard photoData != nil else {
                errorText = "Выберите фото"
                Haptics.error()
                return
            }
        case .video:
            guard videoData != nil, videoURL != nil else {
                errorText = "Выберите видео"
                Haptics.error()
                return
            }
        }

        errorText = nil
        publishing = true
        let chosenKind = kind

        Task { @MainActor in
            do {
                var mediaId: String?
                switch chosenKind {
                case .text:
                    break
                case .photo:
                    guard let data = photoData else {
                        throw APIError(message: "Выберите фото", status: nil)
                    }
                    uploading = true
                    mediaId = try await StoryUploader.upload(
                        data: data,
                        kind: "photo",
                        filename: "photo.jpg",
                        mime: "image/jpeg",
                        token: token
                    )
                case .video:
                    guard let data = videoData else {
                        throw APIError(message: "Выберите видео", status: nil)
                    }
                    uploading = true
                    mediaId = try await StoryUploader.upload(
                        data: data,
                        kind: "video",
                        filename: videoName,
                        mime: videoMime,
                        token: token
                    )
                }

                try await StoryAPI.publish(
                    kind: chosenKind.rawValue,
                    text: caption,
                    mediaId: mediaId,
                    token: token
                )

                uploading = false
                publishing = false
                if let videoURL {
                    try? FileManager.default.removeItem(at: videoURL)
                }
                Haptics.success()
                let message = "История опубликована"
                // Тост в модель — для отдельного показа AddStoryView; локальный тост в StoriesView
                // (через onPublished) виден поверх шторки, т.к. корневой ToastOverlay лежит под ней.
                model.showToast(message, icon: "sparkles", color: Sandi.accent2)
                onPublished?()
                dismiss()
            } catch {
                uploading = false
                publishing = false
                let message = (error as? APIError)?.message ?? "Не удалось опубликовать историю. Попробуйте ещё раз."
                errorText = message
                Haptics.error()
            }
        }
    }
}

// MARK: - Типы видео по содержимому (MP4 / MOV / WebM)

/// Определяет формат по первым байтам (ISO BMFF ftyp): QuickTime — brand "qt  ", остальные — mp4;
/// EBML — webm. Нужен, чтобы X-File-Type и расширение совпадали с реальным файлом из галереи
/// (PhotosPicker отдаёт Data без имени; supportedContentTypes может содержать несколько типов).
private func storyVideoFormat(for data: Data, item: PhotosPickerItem) -> (ext: String, mime: String) {
    let head = [UInt8](data.prefix(16))
    if head.count >= 12, String(bytes: head[4..<8], encoding: .ascii) == "ftyp" {
        let brand = (String(bytes: head[8..<12], encoding: .ascii) ?? "").lowercased()
        if brand.hasPrefix("qt") { return ("mov", "video/quicktime") }
        if brand.hasPrefix("3g") { return ("3gp", "video/3gpp") }
        return ("mp4", "video/mp4")
    }
    if head.count >= 4, head[0] == 0x1A, head[1] == 0x45, head[2] == 0xDF, head[3] == 0xA3 {
        return ("webm", "video/webm")
    }
    if let type = item.supportedContentTypes.first(where: { $0.conforms(to: .movie) || $0.conforms(to: .video) }) {
        return (type.preferredFilenameExtension ?? "mp4", type.preferredMIMEType ?? "video/mp4")
    }
    return ("mp4", "video/mp4")
}
