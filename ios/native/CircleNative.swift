import SwiftUI
import UIKit
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers
import Foundation

// MARK: - Кружки и видеосообщения (нативно)
//
// Один файл для нативных «кружков» (видеосообщений с камеры) и «видео» (роликов из галереи):
//   • `AppModel.sendNativeCircle(fileURL:seconds:to:)` — загрузка `POST /media?kind=circle` (до 25 МБ)
//     и сообщение `"<id>|<секунды>"`, `kind: "circle"`;
//   • `AppModel.sendNativeVideo(data:filename:mime:to:)` — загрузка `POST /media?kind=video` (до 60 МБ)
//     и сообщение `"<id>|<имя>"`, `kind: "video"`;
//   • `NativePlayableVideo` — пузырь сообщения: круглый кружок 190×190 (автоплей, loop, кольцо прогресса,
//     длительность, mute) и прямоугольное видео до 230×260 (кнопка play, тап play/pause, длительность);
//   • `CircleRecorderSheet` — лист записи кружка (фронтальная камера, `AVCaptureMovieFileOutput`, до 60 с);
//   • `NativeVideoPicker` — PHPicker для видео из галереи (одно видео, до 60 МБ).
//
// Форматы и лимиты сверены с `SandiServer/Program.cs` (`/media`, `ContentError`) и `webapp/extra.js` + `webapp/app.js`:
//   - сервер: `circle` — 25 МБ, `video` — 60 МБ; кружок короче 800 байт отклоняется;
//   - круглое видео в вебе пишется со звуком (`audio: { echoCancellation... }`) и играет не в mute → звук есть;
//   - `circle`: `"<hex id>|<1..4 цифры секунд>"`; `video`: `"<hex id>|<имя файла до 120 символов>"`.
//
// Внешних зависимостей нет; используются только SwiftUI, UIKit, AVFoundation (AVPlayerLayer/AVCapture*),
// PhotosUI и UniformTypeIdentifiers. AVKit намеренно не подключён (в `ios/build.sh` не линкуется `-framework AVKit`).

// MARK: - Лимиты и разбор текста

/// Лимиты сервера Sandi (`POST /media`), см. `Program.cs`: `"circle" => 25 << 20`, `"video" => 60 << 20`.
private enum CircleNativeLimits {
    static let circleBytes = 25 * 1024 * 1024
    static let videoBytes = 60 * 1024 * 1024
    /// Сервер не сохраняет «пустые» кружки короче 800 байт.
    static let minCircleBytes = 800
    /// Максимальная длительность кружка (как в вебе: авто-стоп на 60 секундах).
    static let maxCircleSeconds = 60
    /// Максимум имени файла в сообщении (в UTF-16-единицах; веб режет до 120).
    static let maxNameCharacters = 120
}

/// Вспомогательные функции для форматов кружка/видео и общие имена уведомлений.
private enum CircleNativeMedia {
    /// То же уведомление, что рассылает `NativeAudioSessionCoordinator.beginRecording()` в `MediaNative.swift`
    /// (там оно private, поэтому используем строковое имя): играющие голосовые и видео ставятся на паузу
    /// перед началом записи кружка, чтобы не писать собственный звук.
    static let willStartRecording = Notification.Name("sandi.native.media.willStartRecording")

    /// Делит текст медиа-сообщения на id и остаток (`"<id>|<секунды>"` / `"<id>|<имя>"`).
    static func parts(_ text: String) -> (id: String, rest: String) {
        let pieces = text.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return (pieces.first ?? "", pieces.count > 1 ? pieces[1] : "")
    }

    static func mediaID(_ text: String) -> String {
        parts(text).id.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Секунды кружка из формата `"<id>|<секунды>"` (0, если не распознано).
    static func circleSeconds(_ text: String) -> Int {
        let raw = parts(text).rest.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(raw) else { return 0 }
        return max(0, min(9999, value))
    }

    /// Имя файла из формата `"<id>|<имя>"` (для видео; кружку не нужно).
    static func videoFileName(_ text: String) -> String {
        let raw = parts(text).rest.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "Видео" : raw
    }

    /// «0:07» / «1:00» — компактная длительность для пузыря и таймера записи.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let minutes = total / 60
        let secs = total % 60
        return "\(minutes):" + (secs < 10 ? "0\(secs)" : "\(secs)")
    }

    /// Расширение видео из имени/URL; по умолчанию `mp4`.
    static func videoExtension(for raw: String) -> String {
        let ext = raw.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        switch ext {
        case "mp4", "mov", "m4v", "3gp": return ext
        default: return "mp4"
        }
    }

    static func videoMime(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        case "3gp": return "video/3gpp"
        default: return "video/mp4"
        }
    }

    /// Убирает `|` (разделитель формата сообщения), путь, переводы строк; режет до 120 UTF-16-единиц.
    static func cleanFileName(_ raw: String, fallback: String) -> String {
        var name = raw
            .replacingOccurrences(of: "|", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\0", with: "")
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.utf16.count > CircleNativeLimits.maxNameCharacters {
            var cut = ""
            for character in name {
                let candidate = cut + String(character)
                if candidate.utf16.count > CircleNativeLimits.maxNameCharacters { break }
                cut = candidate
            }
            name = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name.isEmpty ? fallback : name
    }

    /// Проверяет MIME по той же регулярке, что и сервер (`X-File-Type`).
    static func cleanMime(_ raw: String, fallback: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 120, !value.contains("\r"), !value.contains("\n") else { return fallback }
        if value.range(of: "^[a-zA-Z0-9!#$&^_.+-]+/[a-zA-Z0-9!#$&^_.+-]+$", options: .regularExpression) == nil {
            return fallback
        }
        return value
    }
}

// MARK: - Загрузка сырых данных на /media (private)

/// Зеркало `NativeMediaUploader` из `MediaNative.swift` для `kind=circle` и `kind=video`:
/// сырое тело запроса (не multipart), заголовки `Authorization`, `ngrok-skip-browser-warning`,
/// `Content-Type`, `X-File-Name` (URL-encoded), `X-File-Type`; ответ `{ "id": "<hex>" }`.
private enum CircleNativeUploader {
    private struct UploadReply: Decodable {
        let id: String
    }

    private static let headerNameAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func upload(data: Data, kind: String, filename: String, mime: String, token: String) async throws -> String {
        let limitMessage: String
        switch kind {
        case "circle": limitMessage = "Кружок больше 25 МБ — запишите покороче"
        case "video": limitMessage = "Видео больше 60 МБ"
        default: limitMessage = "Файл слишком большой"
        }

        guard !data.isEmpty else {
            if kind == "circle" {
                throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Попробуйте ещё раз.", status: 400)
            }
            throw APIError(message: "Пустой файл", status: 400)
        }
        if kind == "circle", data.count < CircleNativeLimits.minCircleBytes {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Проверьте разрешение на микрофон и попробуйте снова.", status: 400)
        }

        let safeName = CircleNativeMedia.cleanFileName(filename, fallback: kind == "circle" ? "circle.mp4" : "видео")
        let safeMime = CircleNativeMedia.cleanMime(mime, fallback: "video/mp4")
        let encodedName = safeName.addingPercentEncoding(withAllowedCharacters: headerNameAllowed) ?? "file"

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
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw APIError(message: "Загрузка отменена", status: nil)
        } catch let urlError as URLError where urlError.code == .timedOut {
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
            throw uploadError(status: status, data: body, limitMessage: limitMessage)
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

    private static func uploadError(status: Int, data: Data, limitMessage: String) -> APIError {
        switch status {
        case 401:
            return APIError(message: "Сессия истекла — войдите снова", status: 401)
        case 402:
            return APIError(message: "Не хватает scoins", status: 402)
        case 403:
            return APIError(message: serverText(data) ?? "Доступ запрещён", status: 403)
        case 404:
            return APIError(message: serverText(data) ?? "Не найдено", status: 404)
        case 413:
            return APIError(message: limitMessage, status: 413)
        case 400:
            return APIError(message: serverText(data) ?? "Не удалось загрузить файл: неверные данные", status: 400)
        case 429:
            return APIError(message: "Слишком часто — попробуйте чуть позже", status: 429)
        case 500...599:
            return APIError(message: serverText(data) ?? "Сервер Sandi сейчас не в сети. Попробуйте позже.", status: status)
        default:
            return APIError(message: serverText(data) ?? "Не удалось загрузить файл (код \(status))", status: status)
        }
    }

    /// Сервер отвечает строкой (`"Файл слишком большой"`) или `{ "error"/"message": ... }`.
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

// MARK: - AppModel: отправка кружка и видео

extension AppModel {
    /// Кружок: mp4/mov до 25 МБ → `POST /media?kind=circle` → сообщение `"<id>|<секунды>"`, `kind: "circle"`.
    /// Личка — `POST /messages` (`MsgItem`), группа — `POST /groups/{id}/messages` (`GroupMsgItem`); канал — ошибка.
    /// `fileURL` — временный файл записи; метод его НЕ удаляет (это делает вызывающий после отправки).
    @MainActor
    func sendNativeCircle(fileURL: URL, seconds: Int, to target: ChatTarget) async throws -> ChatMessage {
        try circleEnsureWritable(target)
        guard let token = circleToken() else { throw APIError(message: "Нужно войти", status: 401) }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw APIError(message: "Запись кружка не найдена — попробуйте записать ещё раз", status: 404)
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        guard fileSize > 0 else {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Попробуйте ещё раз.", status: 400)
        }
        guard fileSize <= CircleNativeLimits.circleBytes else {
            throw APIError(message: "Кружок больше 25 МБ — запишите покороче", status: 413)
        }
        guard fileSize >= CircleNativeLimits.minCircleBytes else {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Проверьте разрешение на микрофон и попробуйте снова.", status: 400)
        }

        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw APIError(message: "Не удалось прочитать запись кружка", status: nil)
        }
        guard data.count <= CircleNativeLimits.circleBytes else {
            throw APIError(message: "Кружок больше 25 МБ — запишите покороче", status: 413)
        }
        guard data.count >= CircleNativeLimits.minCircleBytes else {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Проверьте разрешение на микрофон и попробуйте снова.", status: 400)
        }

        let safeSeconds = max(1, min(9999, seconds))
        let ext = CircleNativeMedia.videoExtension(for: fileURL.pathExtension)
        let mime = CircleNativeMedia.videoMime(forExtension: ext)
        let mediaID = try await CircleNativeUploader.upload(
            data: data,
            kind: "circle",
            filename: "circle.mp4",
            mime: mime,
            token: token
        )
        return try await circlePostMessage(
            text: mediaID + "|" + String(safeSeconds),
            kind: "circle",
            token: token,
            target: target
        )
    }

    /// Видео из галереи: до 60 МБ → `POST /media?kind=video` → сообщение `"<id>|<имя>"`, `kind: "video"`.
    /// Личка — `POST /messages` (`MsgItem`), группа — `POST /groups/{id}/messages` (`GroupMsgItem`); канал — ошибка.
    @MainActor
    func sendNativeVideo(data: Data, filename: String, mime: String, to target: ChatTarget) async throws -> ChatMessage {
        try circleEnsureWritable(target)
        guard let token = circleToken() else { throw APIError(message: "Нужно войти", status: 401) }
        let cleanName = CircleNativeMedia.cleanFileName(filename, fallback: "video.mp4")
        let fallbackMime = CircleNativeMedia.videoMime(forExtension: (cleanName as NSString).pathExtension)
        let safeMime = CircleNativeMedia.cleanMime(mime, fallback: fallbackMime)
        guard !data.isEmpty else {
            throw APIError(message: "Видео пустое — выберите другой файл", status: 400)
        }
        guard data.count <= CircleNativeLimits.videoBytes else {
            throw APIError(message: "Видео больше 60 МБ", status: 413)
        }
        let mediaID = try await CircleNativeUploader.upload(
            data: data,
            kind: "video",
            filename: cleanName,
            mime: safeMime,
            token: token
        )
        return try await circlePostMessage(
            text: mediaID + "|" + cleanName,
            kind: "video",
            token: token,
            target: target
        )
    }

    // MARK: Приватные хелперы

    @MainActor
    private func circleToken() -> String? {
        guard let token, !token.isEmpty else { return nil }
        return token
    }

    @MainActor
    private func circleEnsureWritable(_ target: ChatTarget) throws {
        if case .channel = target.kind {
            throw APIError(message: "Публикация в канале — через «Написать пост»", status: nil)
        }
    }

    /// Отправляет сообщение в личку (`POST /messages`, `MsgItem`) или группу
    /// (`POST /groups/{id}/messages`, `GroupMsgItem`), маппит в `ChatMessage` и поднимает чат в списке.
    @MainActor
    private func circlePostMessage(text: String, kind: String, token: String, target: ChatTarget) async throws -> ChatMessage {
        let myName = me?.username ?? ""
        switch target.kind {
        case .dm(let username):
            let item: MsgItem = try await API.request("POST", "/messages", body: ["to": username, "text": text, "kind": kind], token: token)
            let message = ChatMessage(
                id: item.id,
                from: item.from,
                text: item.text,
                kind: item.kind,
                sentAt: item.sentAt,
                mine: item.from == myName,
                pending: false,
                read: item.read
            )
            touchChat(target, text: text, kind: kind, time: item.sentAt, fromMe: true)
            return message
        case .group(let id):
            let item: GroupMsgItem = try await API.request("POST", "/groups/\(id)/messages", body: ["text": text, "kind": kind], token: token)
            let message = ChatMessage(
                id: item.id,
                from: item.from,
                text: item.text,
                kind: item.kind,
                sentAt: item.sentAt,
                mine: item.from == myName,
                pending: false,
                read: nil
            )
            touchChat(target, text: text, kind: kind, time: item.sentAt, fromMe: true)
            return message
        case .channel:
            throw APIError(message: "Публикация в канале — через «Написать пост»", status: nil)
        }
    }
}

// MARK: - Кэш скачанных видео и кружков

/// Скачанные файлы лежат в `tmp/SandiNativeVideoCache/<id>.<ext>`; `NSCache` хранит путь и вытесняет старые
/// записи (файлы на диске перезаписываются при повторной загрузке, ОС чистит tmp сама).
private enum NativeVideoCache {
    private static let directoryName = "SandiNativeVideoCache"

    private static let cache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 32
        cache.totalCostLimit = 160 * 1024 * 1024
        return cache
    }()

    private static var directory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(directoryName, isDirectory: true)
    }

    static func cachedFile(for id: String) -> URL? {
        guard !id.isEmpty, let raw = cache.object(forKey: id as NSString) else { return nil }
        let path = raw as String
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func store(_ data: Data, for id: String, fileExtension: String) throws -> URL {
        let dir = directory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeID = id.filter { $0.isHexDigit || $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        let safeExt = fileExtension.lowercased().filter { $0.isLetter || $0.isNumber }
        let name = (safeID.isEmpty ? UUID().uuidString : safeID) + "." + (safeExt.isEmpty ? "mp4" : safeExt)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: [.atomic])
        cache.setObject(url.path as NSString, forKey: id as NSString, cost: data.count)
        return url
    }

    /// Удаляет файл из кэша (например, если он не декодируется) — следующий `retry()` скачает заново.
    static func remove(for id: String) {
        guard let raw = cache.object(forKey: id as NSString) else { return }
        let path = raw as String
        try? FileManager.default.removeItem(atPath: path)
        cache.removeObject(forKey: id as NSString)
    }
}

/// Результат подготовки видео: локальный файл, длительность и соотношение сторон кадра.
private struct CirclePreparedVideo {
    let url: URL
    let duration: TimeInterval
    let aspectRatio: CGFloat
}

private enum CircleVideoError: Error {
    case unavailable
}

// MARK: - Координатор воспроизведения

/// Одновременно играет только один кружок/видео: новый автоплей ставит предыдущий на паузу
/// (иначе несколько кружков в видимой области звучали бы хором). Все вызовы — с главного потока.
private enum CirclePlaybackCoordinator {
    private static weak var active: CircleVideoPlayerModel?
    /// Общий выбор mute для кружков (как в Telegram: звук кружков можно выключить один раз).
    static var circlesMuted = false

    static func activate(_ model: CircleVideoPlayerModel) {
        if let current = active, current !== model {
            current.pauseForCoordinator()
        }
        active = model
    }

    static func deactivate(_ model: CircleVideoPlayerModel) {
        if active === model { active = nil }
    }
}

// MARK: - Модель плеера кружка/видео (private)

/// Скачивает `GET /media/{id}` с Bearer (кэш в tmp/NSCache), готовит `AVPlayer` и публикует состояние:
/// загрузка/ошибка, play/pause, прогресс, длительность, mute, соотношение сторон.
/// Кружок: авто-плей при появлении, зациклен; видео: стартует по тапу, после конца — снова с начала.
/// Модель не изолирована актором (как `VoicePlayerModel` в `MediaNative.swift`); все мутации — на главном потоке:
/// таймер/наблюдатели `AVPlayer` приходят на main-очереди, загрузка завершается в `Task { @MainActor in ... }`.
private final class CircleVideoPlayerModel: NSObject, ObservableObject {
    @Published private(set) var isLoading = true
    @Published private(set) var failed = false
    @Published private(set) var isPlaying = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var isMuted = false
    @Published private(set) var aspectRatio: CGFloat = 0
    /// Готовый плеер (nil — ещё грузим или ошибка). Доступен только для чтения; владеет им модель.
    @Published private(set) var avPlayer: AVPlayer?

    private let mediaID: String
    private let isCircle: Bool
    private let token: String?
    private let expectedSeconds: Int
    private let fileExtension: String

    private var currentItem: AVPlayerItem?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var recordingObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?
    private var loadGeneration = 0
    private var visible = false
    private var configuredAudio = false

    init(kind: String, text: String, token: String?) {
        let circle = kind == "circle"
        let pieces = CircleNativeMedia.parts(text)
        let id = pieces.id.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawExt = (pieces.rest as NSString).pathExtension
        self.mediaID = id
        self.isCircle = circle
        self.token = token
        self.expectedSeconds = circle ? CircleNativeMedia.circleSeconds(text) : 0
        self.fileExtension = circle ? "mp4" : CircleNativeMedia.videoExtension(for: rawExt)
        super.init()
        isMuted = circle ? CirclePlaybackCoordinator.circlesMuted : false
        // Запись голосового или кружка ставит воспроизведение на паузу (то же уведомление, что у VoicePlayerModel).
        recordingObserver = NotificationCenter.default.addObserver(
            forName: CircleNativeMedia.willStartRecording,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pauseForExternalRecording()
        }
        // Входящий звонок/системное прерывание: audio-сессия сообщает о начале — ставим на паузу.
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw),
                  type == .began else { return }
            self?.pauseForExternalRecording()
        }
    }

    deinit {
        loadTask?.cancel()
        removeObservers()
        if let recordingObserver {
            NotificationCenter.default.removeObserver(recordingObserver)
        }
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        if let timeObserver, let avPlayer {
            avPlayer.removeTimeObserver(timeObserver)
        }
        avPlayer?.pause()
    }

    // MARK: Загрузка

    /// Идемпотентно запускает скачивание/подготовку (повторный вызов во время загрузки игнорируется).
    func load() {
        guard !mediaID.isEmpty else {
            isLoading = false
            failed = true
            return
        }
        guard loadTask == nil, avPlayer == nil, !failed else { return }
        isLoading = true
        failed = false
        let generation = loadGeneration
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let prepared = try await self.prepareVideo()
                guard !Task.isCancelled, self.loadGeneration == generation else { return }
                self.loadTask = nil
                self.install(prepared)
            } catch {
                guard !Task.isCancelled, self.loadGeneration == generation else { return }
                self.loadTask = nil
                self.isLoading = false
                self.failed = true
                self.progress = 0
                self.currentTime = 0
            }
        }
    }

    /// Повтор после ошибки: сбрасывает плеер, увеличивает поколение (старые ответы игнорируются) и грузит заново.
    func retry() {
        guard loadTask == nil else { return }
        loadGeneration += 1
        teardownPlayer()
        failed = false
        isLoading = true
        progress = 0
        currentTime = 0
        load()
    }

    /// Скачивание (если нет в кэше) + проверка `isPlayable`, длительности и размера кадра через async API AVFoundation.
    /// Если закэшированный файл не декодируется, сбрасываем его и качаем заново (чтобы «Повторить» работало).
    private func prepareVideo() async throws -> CirclePreparedVideo {
        let id = mediaID
        if let cached = NativeVideoCache.cachedFile(for: id) {
            do {
                return try await inspect(fileURL: cached)
            } catch {
                NativeVideoCache.remove(for: id)
            }
        }
        let data = try await download(id: id)
        let fileURL = try NativeVideoCache.store(data, for: id, fileExtension: fileExtension)
        do {
            return try await inspect(fileURL: fileURL)
        } catch {
            NativeVideoCache.remove(for: id)
            throw error
        }
    }

    /// Проверяет, что локальный файл — playable-видео, и достаёт длительность и соотношение сторон кадра.
    private func inspect(fileURL: URL) async throws -> CirclePreparedVideo {
        let asset = AVURLAsset(url: fileURL)
        let playable = try await asset.load(.isPlayable)
        guard playable else { throw CircleVideoError.unavailable }
        let cmDuration = try await asset.load(.duration)
        let seconds = CMTimeGetSeconds(cmDuration)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let track = tracks.first else { throw CircleVideoError.unavailable }
        let natural = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let rect = CGRect(origin: .zero, size: natural).applying(transform)
        let width = abs(rect.width)
        let height = abs(rect.height)
        let aspect = (width > 1 && height > 1) ? width / height : 0
        let resolvedDuration: TimeInterval
        if seconds.isFinite, seconds > 0 {
            resolvedDuration = seconds
        } else {
            resolvedDuration = Double(expectedSeconds)
        }
        return CirclePreparedVideo(url: fileURL, duration: resolvedDuration, aspectRatio: aspect)
    }

    private func download(id: String) async throws -> Data {
        guard let url = URL(string: SandiConfig.server + "/media/" + id) else {
            throw CircleVideoError.unavailable
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 60
        request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        request.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        if let token, !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: request)
        } catch {
            throw CircleVideoError.unavailable
        }
        let data = result.0
        let response = result.1
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else {
            throw CircleVideoError.unavailable
        }
        guard data.count <= CircleNativeLimits.videoBytes else {
            throw CircleVideoError.unavailable
        }
        return data
    }

    // MARK: Установка плеера

    private func install(_ prepared: CirclePreparedVideo) {
        let item = AVPlayerItem(url: prepared.url)
        let player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause
        player.isMuted = isMuted
        currentItem = item
        avPlayer = player
        duration = prepared.duration > 0 ? prepared.duration : Double(expectedSeconds)
        aspectRatio = prepared.aspectRatio
        currentTime = 0
        progress = 0
        isLoading = false
        failed = false
        addObservers(for: item, player: player)
        if isCircle, visible {
            play()
        }
    }

    private func addObservers(for item: AVPlayerItem, player: AVPlayer) {
        removeObservers()
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.handlePlaybackEnd()
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.failPlayback()
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            guard observed.status == .failed else { return }
            DispatchQueue.main.async { self?.failPlayback() }
        }
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            self?.handleTick(time)
        }
    }

    private func removeObservers() {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        if let failObserver {
            NotificationCenter.default.removeObserver(failObserver)
            self.failObserver = nil
        }
        statusObservation?.invalidate()
        statusObservation = nil
    }

    private func teardownPlayer() {
        removeObservers()
        if let player = avPlayer {
            player.pause()
            if let timeObserver {
                player.removeTimeObserver(timeObserver)
            }
        }
        timeObserver = nil
        avPlayer = nil
        currentItem = nil
        isPlaying = false
    }

    // MARK: Управление

    /// Тап по пузырю: play ↔ pause. Если плеера ещё нет и была ошибка — повторная загрузка.
    func toggle() {
        guard let player = avPlayer else {
            if failed { retry() }
            return
        }
        if player.timeControlStatus == .playing || player.rate > 0 {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard let player = avPlayer, !failed else { return }
        if duration > 0 {
            let end = CMTime(seconds: max(0, duration - 0.06), preferredTimescale: 600)
            if player.currentTime() >= end {
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                currentTime = 0
                progress = 0
            }
        }
        configureAudioIfNeeded()
        CirclePlaybackCoordinator.activate(self)
        player.play()
        isPlaying = true
    }

    func pause() {
        avPlayer?.pause()
        if isPlaying { isPlaying = false }
        CirclePlaybackCoordinator.deactivate(self)
    }

    /// Пауза по инициативе координатора (другой кружок/видео начал играть) — активного не сбрасываем.
    func pauseForCoordinator() {
        avPlayer?.pause()
        if isPlaying { isPlaying = false }
    }

    /// Началась запись голосового/кружка — пауза, чтобы не писать в микрофон собственный звук.
    func pauseForExternalRecording() {
        pause()
    }

    /// Приложение уходит в фон/неактивно — не продолжаем звук в фоне (`UIBackgroundModes: audio` в Info.plist).
    func pauseForBackground() {
        pause()
    }

    func toggleMute() {
        isMuted.toggle()
        avPlayer?.isMuted = isMuted
        if isCircle {
            CirclePlaybackCoordinator.circlesMuted = isMuted
        }
    }

    /// Вызывается из `.onAppear` пузыря. Кружок автоматически запускается при появлении.
    func viewDidAppear() {
        visible = true
        if isCircle, avPlayer != nil, !failed {
            play()
        }
    }

    /// Вызывается из `.onDisappear`: пауза (позиция сохраняется; кружок догрузится/продолжит при возврате).
    func viewDidDisappear() {
        visible = false
        pause()
    }

    // MARK: Воспроизведение

    private func handleTick(_ time: CMTime) {
        let seconds = CMTimeGetSeconds(time)
        guard seconds.isFinite, seconds >= 0 else { return }
        currentTime = seconds
        if duration > 0 {
            progress = min(1, max(0, seconds / duration))
        }
    }

    /// Конец файла: кружок перематывается и продолжает играть (loop), видео — пауза и сброс на начало.
    private func handlePlaybackEnd() {
        guard let player = avPlayer else { return }
        let shouldLoop = isCircle && isPlaying && visible
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = 0
        progress = 0
        if shouldLoop {
            player.play()
            isPlaying = true
        } else {
            player.pause()
            isPlaying = false
            CirclePlaybackCoordinator.deactivate(self)
        }
    }

    private func failPlayback() {
        teardownPlayer()
        isLoading = false
        failed = true
        progress = 0
        currentTime = 0
    }

    /// Для видео/кружков включаем категорию `.playback`: звук идёт в динамик и не режется переключателем «Без звука»
    /// (как у медиа в Telegram). Сессию не выключаем — её ведёт общий `NativeAudioSessionCoordinator` голосовых.
    private func configureAudioIfNeeded() {
        guard !configuredAudio else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
            configuredAudio = true
        } catch {
            // Не критично: видео проиграется и с текущей аудиосессией; попробуем при следующем play().
        }
    }
}

// MARK: - Слой AVPlayerLayer (private)

/// UIView, чей backing layer — `AVPlayerLayer`: не требует ручной раскладки и не использует AVKit.
private final class CirclePlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

private struct CirclePlayerView: UIViewRepresentable {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    /// Скругление задаём и на самом `AVPlayerLayer` (masksToBounds), чтобы маска не зависела только от SwiftUI.
    var cornerRadius: CGFloat = 0

    func makeUIView(context: Context) -> CirclePlayerLayerView {
        let view = CirclePlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        view.playerLayer.cornerRadius = cornerRadius
        view.playerLayer.masksToBounds = cornerRadius > 0
        return view
    }

    func updateUIView(_ uiView: CirclePlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = videoGravity
        uiView.playerLayer.cornerRadius = cornerRadius
        uiView.playerLayer.masksToBounds = cornerRadius > 0
    }
}

// MARK: - Нативный пузырь кружка/видео

/// Пузырь сообщения `circle` / `video` для переписки и постов канала.
///
/// - `circle`: круг 190×190 с круглой маской, автоплей при появлении и loop, кольцо прогресса (198×198),
///   длительность, кнопка mute (звук кружков по умолчанию включён — как в вебе, где запись идёт с `audio`);
/// - `video`: прямоугольник шириной 230 (высота по соотношению сторон, 150…260), кнопка play по центру,
///   тап play/pause, длительность; после конца — снова с начала.
///
/// Ошибка загрузки/декодирования → карточка «Видео недоступно» / «Кружок недоступен» с кнопкой «Повторить».
/// `onOpenWeb` оставлен для совместимости сигнатуры (веб-фолбэк не требуется); сейчас не вызывается.
struct NativePlayableVideo: View {
    let kind: String
    let text: String
    let mine: Bool
    let token: String?
    var onOpenWeb: () -> Void = {}

    @StateObject private var model: CircleVideoPlayerModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(kind: String, text: String, mine: Bool, token: String?, onOpenWeb: @escaping () -> Void = {}) {
        self.kind = kind
        self.text = text
        self.mine = mine
        self.token = token
        self.onOpenWeb = onOpenWeb
        _model = StateObject(wrappedValue: CircleVideoPlayerModel(kind: kind, text: text, token: token))
    }

    private var isCircle: Bool { kind == "circle" }
    private var expectedSeconds: Int { CircleNativeMedia.circleSeconds(text) }

    /// Длительность для подписи: из AVAsset, а до загрузки (и как запасной вариант) — секунды из текста сообщения.
    private var totalDuration: TimeInterval {
        model.duration > 0 ? model.duration : Double(expectedSeconds)
    }

    /// Высота прямоугольного видео: 230 по ширине, по соотношению сторон, в пределах 150…260.
    private var videoHeight: CGFloat {
        let aspect = model.aspectRatio
        guard aspect > 0.05 else { return 260 }
        return min(260, max(150, 230 / aspect))
    }

    var body: some View {
        Group {
            if isCircle {
                circleBubble
            } else {
                videoBubble
            }
        }
        .task(id: text) {
            model.load()
        }
        .onAppear {
            model.viewDidAppear()
        }
        .onDisappear {
            model.viewDidDisappear()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.pauseForBackground()
            }
        }
    }

    // MARK: Кружок

    private var circleBubble: some View {
        ZStack {
            if model.failed {
                errorCard(title: "Кружок недоступен", circular: true)
                    .frame(width: 190, height: 190)
            } else if let av = model.avPlayer {
                circlePlayer(av)
            } else {
                circlePlaceholder
            }
            if !model.failed {
                circleProgressRing
            }
        }
        .frame(width: 198, height: 198)
    }

    private func circlePlayer(_ av: AVPlayer) -> some View {
        CirclePlayerView(player: av, videoGravity: .resizeAspectFill, cornerRadius: 95)
            .frame(width: 190, height: 190)
            .background(Circle().fill(Color.black))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
            .sandiShadow(0.45)
            .contentShape(Circle())
            .onTapGesture {
                Haptics.light()
                model.toggle()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Кружок, \(CircleNativeMedia.clock(totalDuration))")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(model.isPlaying ? "Нажмите, чтобы поставить на паузу" : "Нажмите, чтобы воспроизвести")
            .overlay {
                // Кружок на паузе (тап, уход в фон, старт другого медиа) — показываем play по центру.
                if !model.isPlaying {
                    playBadge
                }
            }
            .overlay(alignment: .bottom) {
                circleBottomBar.padding(.bottom, 11)
            }
    }

    /// Нижняя плашка кружка: mute + длительность. Оба элемента внутри круга (по центру внизу), не перехватывают
    /// тап по самому видео, кроме кнопки mute.
    private var circleBottomBar: some View {
        HStack(spacing: 6) {
            Button {
                Haptics.selection()
                model.toggleMute()
            } label: {
                Image(systemName: model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.black.opacity(0.58)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.6))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.9))
            .accessibilityLabel(model.isMuted ? "Включить звук кружка" : "Выключить звук кружка")
            durationPill
        }
    }

    /// Кольцо прогресса вокруг круга (198×198): фоновая дорожка + дуга прогресса.
    private var circleProgressRing: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.16), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, model.progress))))
                .stroke(Color.white.opacity(0.92), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : Animation.linear(duration: 0.1), value: model.progress)
        }
        .frame(width: 198, height: 198)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var circlePlaceholder: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.10), Sandi.bg2.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            VStack(spacing: 8) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(0.85)
                Text("Кружок")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.72))
            }
        }
        .frame(width: 190, height: 190)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
        .accessibilityLabel("Кружок загружается")
    }

    // MARK: Видео

    private var videoBubble: some View {
        Group {
            if model.failed {
                errorCard(title: "Видео недоступно", circular: false)
                    .frame(width: 230, height: 190)
            } else if let av = model.avPlayer {
                videoPlayer(av)
            } else {
                videoPlaceholder
                    .frame(width: 230, height: 200)
            }
        }
    }

    private func videoPlayer(_ av: AVPlayer) -> some View {
        CirclePlayerView(player: av, videoGravity: .resizeAspect, cornerRadius: 16)
            .frame(width: 230, height: videoHeight)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(mine ? Color.white.opacity(0.22) : Color.white.opacity(0.10), lineWidth: 0.8)
            )
            .sandiShadow(0.35)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture {
                Haptics.light()
                model.toggle()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Видео, \(CircleNativeMedia.clock(totalDuration))")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(model.isPlaying ? "Нажмите, чтобы поставить на паузу" : "Нажмите, чтобы воспроизвести")
            .overlay {
                if !model.isPlaying {
                    playBadge
                }
            }
            .overlay(alignment: .bottomTrailing) {
                durationPill.padding(8)
            }
    }

    private var videoPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.10), Sandi.bg2.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            VStack(spacing: 8) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(0.9)
                Text("Видео")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.72))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
        )
        .accessibilityLabel("Видео загружается")
    }

    /// Большая кнопка play по центру видео (видна только на паузе; тап проходит на видео).
    private var playBadge: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.48))
            Circle()
                .strokeBorder(Color.white.opacity(0.34), lineWidth: 0.8)
            Image(systemName: "play.fill")
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(.white)
                .offset(x: 2)
        }
        .frame(width: 54, height: 54)
        .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Общие элементы

    private var durationPill: some View {
        Text(CircleNativeMedia.clock(totalDuration))
            .font(.system(size: 10.5, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.58)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Карточка ошибки: «Видео недоступно» / «Кружок недоступен» + «Повторить».
    private func errorCard(title: String, circular: Bool) -> some View {
        VStack(spacing: 7) {
            Image(systemName: "video.slash.fill")
                .font(.system(size: circular ? 24 : 26, weight: .semibold))
                .foregroundStyle(Sandi.muted)
            Text(title)
                .font(.system(size: circular ? 12.5 : 14, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .multilineTextAlignment(.center)
            Button {
                Haptics.light()
                model.retry()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .bold))
                    Text("Повторить")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.14)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle(scale: 0.94))
            .accessibilityLabel("Повторить загрузку")
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if circular {
                Circle().fill(Color.white.opacity(0.07))
            } else {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.07))
            }
        }
        .overlay {
            if circular {
                Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
            } else {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
            }
        }
    }
}

// MARK: - Запись кружка: контроллер (private)

private enum CircleRecorderPhase: Equatable {
    case preparing
    case ready
    case recording
    case finishing
    case failed(String)
}

/// Готовая запись, которую лист отдаёт родителю (`onSend`); файл уже не удаляется контроллером.
private struct CircleRecordingResult: Equatable {
    let url: URL
    let seconds: Int
}

/// Управляет `AVCaptureSession` (фронтальная камера + микрофон, `AVCaptureMovieFileOutput`):
/// разрешения → конфигурация → запись в `tmp/circle-<uuid>.mp4` (до 60 с) → `finished` с URL и секундами.
/// Ошибки разрешений/камеры → `phase = .failed(текст)`; слишком короткая запись → возврат в `.ready` с подсказкой.
/// Класс не изолирован актором; UI-методы вызываются с главного потока, работа с сессией — на `sessionQueue`,
/// делегат `AVCaptureFileOutputRecordingDelegate` приходит на внутреннюю очередь и перебрасывается на main.
private final class CircleRecorderController: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    let session = AVCaptureSession()
    private let movieOutput = AVCaptureMovieFileOutput()
    private let sessionQueue = DispatchQueue(label: "app.sandi.circle.capture", qos: .userInitiated)

    @Published private(set) var phase: CircleRecorderPhase = .preparing
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var cameraPosition: AVCaptureDevice.Position = .front
    @Published private(set) var canFlipCamera = false
    @Published private(set) var hint: String?
    @Published private(set) var finished: CircleRecordingResult?

    private var timer: Timer?
    private var startedAt: Date?
    private var recordingURL: URL?
    private var pendingStopElapsed: TimeInterval = 0
    private var didStartRecording = false
    private var isStopping = false
    private var started = false
    private var cancelled = false
    private var handedOff = false
    private var prepareTimeoutTask: Task<Void, Never>?

    deinit {
        timer?.invalidate()
        prepareTimeoutTask?.cancel()
    }

    // MARK: Запуск и разрешения

    @MainActor
    func start() async {
        if started {
            // Повторное появление листа/переиспользованное состояние: прошлая попытка уже не живёт,
            // сбрасываем её, иначе «Готовим камеру…» висит вечно.
            prepareTimeoutTask?.cancel()
            prepareTimeoutTask = nil
            stopTimer()
            stopSessionAndAudio()
            isStopping = false
            didStartRecording = false
            pendingStopElapsed = 0
            hint = nil
            cancelled = false
            started = false
        }
        guard !started else { return }
        started = true
        phase = .preparing
        hint = nil
        // Гудки/рингтон (CallTonePlayer) могли держать аудиосессию — отпускаем перед камерой.
        CallTonePlayer.shared.stop()
        // Страховка от вечного «Готовим камеру…»: если камера/разрешение не поднялись за 20 с,
        // показываем понятную ошибку с кнопкой «Открыть Настройки», а не крутим спиннер бесконечно.
        prepareTimeoutTask?.cancel()
        prepareTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled, let self, self.phase == .preparing else { return }
            self.cancelled = true
            self.fail("Камера не запустилась за 20 секунд. Проверьте доступ: Настройки → Sandi → Камера; закройте другие приложения с камерой и попробуйте снова.")
        }
        let cameraGranted = await Self.requestAccess(.video)
        guard !cancelled, !Task.isCancelled else { return }
        guard cameraGranted else {
            fail("Нет доступа к камере. Разрешите доступ в Настройках → Sandi → Камера и попробуйте снова.")
            return
        }
        // В вебе кружок пишется со звуком (`audio: { echoCancellation... }`) — запрашиваем и микрофон.
        let micGranted = await Self.requestAccess(.audio)
        guard !cancelled, !Task.isCancelled else { return }
        guard micGranted else {
            fail("Нет доступа к микрофону. Разрешите доступ в Настройках → Sandi → Микрофон и попробуйте снова.")
            return
        }
        configureSession()
    }

    private static func requestAccess(_ mediaType: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: mediaType) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                AVCaptureDevice.requestAccess(for: mediaType) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    /// Ищем широкоугольную камеру нужной позиции; на устройствах без неё — любую камеру (fallback в configureSession).
    private static func videoDevice(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera],
            mediaType: .video,
            position: position
        )
        if let device = discovery.devices.first { return device }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    // MARK: Конфигурация сессии

    private func configureSession() {
        // Ставим на паузу играющие голосовые/видео (то же уведомление, что у записи голосового).
        NotificationCenter.default.post(name: CircleNativeMedia.willStartRecording, object: nil)
        let session = self.session
        let output = self.movieOutput
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.cancelled { return }

            let audioSession = AVAudioSession.sharedInstance()
            // Отпускаем сессию от прошлых звуков (гудки/keep-alive/плеер), затем включаем запись;
            // при ошибке пробуем ещё раз после явной деактивации.
            try? audioSession.setActive(false, options: [.notifyOthersOnDeactivation])
            do {
                try audioSession.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
                try audioSession.setActive(true)
            } catch {
                try? audioSession.setActive(false, options: [.notifyOthersOnDeactivation])
                try? audioSession.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
                try? audioSession.setActive(true)
            }

            session.beginConfiguration()
            // .medium (480×360) — чтобы 60-секундный кружок гарантированно уложился в серверные 25 МБ
            // (веб пишет 480×480 при ~900 кбит/с; .high на iPhone легко даёт больше 25 МБ за минуту).
            if session.canSetSessionPreset(.medium) {
                session.sessionPreset = .medium
            }
            for input in session.inputs {
                session.removeInput(input)
            }

            // 1. Камера: фронтальная, при отсутствии — задняя, затем любая доступная.
            var position: AVCaptureDevice.Position = .front
            var device = Self.videoDevice(position: .front)
            if device == nil {
                position = .back
                device = Self.videoDevice(position: .back)
            }
            if device == nil {
                device = AVCaptureDevice.default(for: .video)
                if let fallback = device { position = fallback.position }
            }
            guard let camera = device else {
                session.commitConfiguration()
                self.failOnMain("Камера недоступна на этом устройстве. Попробуйте на iPhone или iPad.")
                return
            }
            do {
                let videoInput = try AVCaptureDeviceInput(device: camera)
                guard session.canAddInput(videoInput) else {
                    session.commitConfiguration()
                    self.failOnMain("Не удалось запустить камеру. Попробуйте ещё раз.")
                    return
                }
                session.addInput(videoInput)
            } catch {
                session.commitConfiguration()
                self.failOnMain("Не удалось запустить камеру. Возможно, она занята другим приложением.")
                return
            }

            // 2. Микрофон (если устройство есть; разрешение уже получено).
            if let audioDevice = AVCaptureDevice.default(for: .audio),
               let audioInput = try? AVCaptureDeviceInput(device: audioDevice),
               session.canAddInput(audioInput) {
                session.addInput(audioInput)
            }

            // 3. Выход в mp4-файл.
            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                self.failOnMain("Не удалось подготовить запись видео. Попробуйте ещё раз.")
                return
            }
            session.addOutput(output)
            output.maxRecordedDuration = CMTime(seconds: Double(CircleNativeLimits.maxCircleSeconds), preferredTimescale: 600)
            session.commitConfiguration()
            self.configureOutputConnection()
            session.startRunning()

            if self.cancelled {
                if session.isRunning { session.stopRunning() }
                try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
                return
            }

            let canFlip = Self.videoDevice(position: position == .front ? .back : .front) != nil
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.cancelled, !self.handedOff else { return }
                self.cameraPosition = position
                self.canFlipCamera = canFlip
                self.prepareTimeoutTask?.cancel()
                self.prepareTimeoutTask = nil
                if case .preparing = self.phase {
                    self.phase = .ready
                }
            }
        }
    }

    /// Портретная ориентация для записи: файл получается «вертикальным» (как в вебе и Telegram).
    /// Для выхода зеркалирование выключено (фронтальная камера пишется как есть; превью зеркалит отдельно).
    private func configureOutputConnection() {
        guard let connection = movieOutput.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    // MARK: Запись

    /// Старт записи (кнопка «Записать»). Время пишем в temp `circle-<uuid>.mp4`.
    func beginRecording() {
        guard phase == .ready, !cancelled, !isStopping, session.isRunning else {
            if phase == .ready, !cancelled {
                hint = "Камера недоступна. Попробуйте ещё раз."
            }
            return
        }
        hint = nil
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("circle-\(UUID().uuidString).mp4")
        recordingURL = url
        startedAt = Date()
        elapsed = 0
        pendingStopElapsed = 0
        didStartRecording = false
        isStopping = false
        phase = .recording
        startTimer()
        Haptics.medium()

        let output = self.movieOutput
        let captureSession = self.session
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let videoConnection = output.connection(with: .video)
            guard !self.cancelled,
                  captureSession.isRunning,
                  !output.isRecording,
                  let videoConnection,
                  videoConnection.isActive,
                  videoConnection.isEnabled else {
                DispatchQueue.main.async { [weak self] in
                    self?.handleStartFailure(url: url)
                }
                return
            }
            output.startRecording(to: url, recordingDelegate: self)
        }
    }

    /// Стоп по кнопке или по таймеру (60 с). Финализация — в `fileOutput(_:didFinishRecordingTo:...)`.
    func stopAndSend() {
        guard phase == .recording, !isStopping, !cancelled else { return }
        isStopping = true
        stopTimer()
        let now = Date()
        let measured = startedAt.map { max(elapsed, now.timeIntervalSince($0)) } ?? elapsed
        pendingStopElapsed = max(0, measured)
        elapsed = pendingStopElapsed
        phase = .finishing
        Haptics.light()

        let output = self.movieOutput
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if output.isRecording {
                output.stopRecording()
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.handleEmptyStop()
                }
            }
        }
    }

    /// Смена камеры (только в `.ready`, пока не идёт запись).
    func flipCamera() {
        guard phase == .ready, !cancelled, canFlipCamera else { return }
        hint = nil
        let target: AVCaptureDevice.Position = cameraPosition == .front ? .back : .front
        let captureSession = self.session
        sessionQueue.async { [weak self] in
            guard let self, !self.cancelled else { return }
            guard let device = Self.videoDevice(position: target) else {
                DispatchQueue.main.async { [weak self] in
                    self?.hint = "Вторая камера недоступна"
                }
                return
            }
            guard let newInput = try? AVCaptureDeviceInput(device: device) else {
                DispatchQueue.main.async { [weak self] in
                    self?.hint = "Не удалось переключить камеру"
                }
                return
            }
            let removed = captureSession.inputs.compactMap { $0 as? AVCaptureDeviceInput }.filter { $0.device.hasMediaType(.video) }
            captureSession.beginConfiguration()
            for input in removed {
                captureSession.removeInput(input)
            }
            if captureSession.canAddInput(newInput) {
                captureSession.addInput(newInput)
                captureSession.commitConfiguration()
                self.configureOutputConnection()
                let canFlip = Self.videoDevice(position: target == .front ? .back : .front) != nil
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.cancelled else { return }
                    self.cameraPosition = target
                    self.canFlipCamera = canFlip
                }
            } else {
                // Вернуть прежнюю камеру, чтобы превью не осталось чёрным.
                if let old = removed.first, captureSession.canAddInput(old) {
                    captureSession.addInput(old)
                }
                captureSession.commitConfiguration()
                DispatchQueue.main.async { [weak self] in
                    self?.hint = "Не удалось переключить камеру"
                }
            }
        }
    }

    // MARK: Таймер

    private func startTimer() {
        stopTimer()
        let newTimer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard phase == .recording, let startedAt else { return }
        let value = max(0, Date().timeIntervalSince(startedAt))
        elapsed = value
        if value >= Double(CircleNativeLimits.maxCircleSeconds) {
            stopAndSend()
        }
    }

    // MARK: AVCaptureFileOutputRecordingDelegate

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.cancelled, !self.handedOff, self.phase == .recording else { return }
            // Таймер стартует с реального начала записи (а не с нажатия кнопки).
            self.didStartRecording = true
            self.startedAt = Date()
            self.elapsed = 0
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async { [weak self] in
            self?.handleFinish(outputURL: outputFileURL, error: error)
        }
    }

    private func handleFinish(outputURL: URL, error: Error?) {
        stopTimer()
        isStopping = false
        didStartRecording = false
        // Запись могла остановиться сама (лимит 60 с или прерывание) без stopAndSend(): переводим в `.finishing`,
        // чтобы таймер/тик не продолжили «дописывать» состояние после финализации.
        if phase == .recording {
            phase = .finishing
        }

        // Ошибка с флагом AVErrorRecordingSuccessfullyFinishedKey = true (например, лимит 60 с) — файл валиден.
        let nsError = error as NSError?
        let finishedFlag = (nsError?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
        let hitMaxDuration = nsError?.code == AVError.Code.maximumDurationReached.rawValue
        // Прерывание (звонок/фон): файл финализируется; если он не пустой — отправим то, что успели записать.
        let interrupted = nsError?.code == AVError.Code.sessionWasInterrupted.rawValue
        let succeeded = error == nil || finishedFlag || hitMaxDuration || interrupted

        let pendingURL = recordingURL
        if handedOff {
            // Файл уже передан родителю (повторный/запоздавший колбэк) — не трогаем его.
            recordingURL = nil
            return
        }
        if cancelled {
            // Лист отменён/закрыт, пока запись финализировалась: удаляем всё, что успело записаться.
            if let pendingURL { try? FileManager.default.removeItem(at: pendingURL) }
            try? FileManager.default.removeItem(at: outputURL)
            recordingURL = nil
            return
        }
        guard phase == .finishing || phase == .recording else {
            try? FileManager.default.removeItem(at: outputURL)
            recordingURL = nil
            return
        }
        recordingURL = nil

        let automaticElapsed = hitMaxDuration ? max(elapsed, Double(CircleNativeLimits.maxCircleSeconds)) : elapsed
        let measured = pendingStopElapsed > 0 ? pendingStopElapsed : automaticElapsed
        let exists = FileManager.default.fileExists(atPath: outputURL.path)
        let size = ((try? FileManager.default.attributesOfItem(atPath: outputURL.path))?[.size] as? NSNumber)?.intValue ?? 0

        guard succeeded, exists, size >= CircleNativeLimits.minCircleBytes else {
            if exists { try? FileManager.default.removeItem(at: outputURL) }
            if let pendingURL, pendingURL != outputURL { try? FileManager.default.removeItem(at: pendingURL) }
            let tooShort = succeeded && exists && size < CircleNativeLimits.minCircleBytes
            resetAfterFailedAttempt(hint: tooShort ? "Слишком короткий кружок — запишите хотя бы секунду." : "Не удалось записать кружок. Попробуйте ещё раз.")
            return
        }
        if let pendingURL, pendingURL != outputURL {
            try? FileManager.default.removeItem(at: pendingURL)
        }
        let seconds = max(1, min(CircleNativeLimits.maxCircleSeconds, Int(measured.rounded())))
        elapsed = max(0, measured)
        pendingStopElapsed = 0
        // Файл передан родителю: контроллер его больше не удаляет (родитель удалит после отправки).
        handedOff = true
        stopSessionAndAudio()
        finished = CircleRecordingResult(url: outputURL, seconds: seconds)
    }

    /// Запись не стартовала / слишком короткая: при живой сессии возвращаемся в `.ready` с подсказкой,
    /// иначе показываем экран ошибки.
    private func resetAfterFailedAttempt(hint message: String) {
        pendingStopElapsed = 0
        elapsed = 0
        isStopping = false
        didStartRecording = false
        recordingURL = nil
        if cancelled { return }
        if session.isRunning {
            phase = .ready
            hint = message
            Haptics.error()
        } else {
            fail(message)
        }
    }

    private func handleStartFailure(url: URL) {
        guard phase == .recording, !cancelled else { return }
        stopTimer()
        isStopping = false
        didStartRecording = false
        if recordingURL == url { recordingURL = nil }
        try? FileManager.default.removeItem(at: url)
        pendingStopElapsed = 0
        elapsed = 0
        if session.isRunning {
            phase = .ready
            hint = "Не удалось начать запись. Попробуйте ещё раз."
            Haptics.error()
        } else {
            fail("Не удалось записать кружок. Попробуйте ещё раз.")
        }
    }

    private func handleEmptyStop() {
        guard phase == .finishing, !cancelled else { return }
        isStopping = false
        didStartRecording = false
        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
        pendingStopElapsed = 0
        elapsed = 0
        if session.isRunning {
            phase = .ready
            hint = "Не удалось начать запись. Попробуйте ещё раз."
            Haptics.error()
        } else {
            fail("Не удалось записать кружок. Попробуйте ещё раз.")
        }
    }

    // MARK: Ошибки и остановка

    private func failOnMain(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.fail(message)
        }
    }

    private func fail(_ message: String) {
        prepareTimeoutTask?.cancel()
        prepareTimeoutTask = nil
        stopTimer()
        isStopping = false
        didStartRecording = false
        pendingStopElapsed = 0
        hint = nil
        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
        phase = .failed(message)
        stopSessionAndAudio()
        Haptics.error()
    }

    /// Остановка записи/сессии и освобождение аудиосессии. Вызывается при отмене, ошибке, после успешной записи
    /// и из `onDisappear` листа. Идемпотентна; файл не трогает (его удалением занимаются `cancel()`/`handleFinish`).
    private func stopSessionAndAudio() {
        let captureSession = self.session
        let output = self.movieOutput
        sessionQueue.async {
            if output.isRecording { output.stopRecording() }
            if captureSession.isRunning { captureSession.stopRunning() }
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    /// Отмена/свайп/закрытие листа: остановить запись, удалить неотданный файл, погасить камеру.
    /// Если запись уже передана (`handedOff`), файл НЕ удаляется. Повторный вызов безопасен.
    func cancel() {
        guard !cancelled else { return }
        cancelled = true
        prepareTimeoutTask?.cancel()
        prepareTimeoutTask = nil
        stopTimer()
        isStopping = false
        didStartRecording = false
        pendingStopElapsed = 0
        if !handedOff, let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
        stopSessionAndAudio()
    }

    /// Ручной повтор из ошибки: сбрасывает прошлую попытку и запускает камеру заново.
    func retry() {
        prepareTimeoutTask?.cancel()
        prepareTimeoutTask = nil
        stopTimer()
        stopSessionAndAudio()
        isStopping = false
        didStartRecording = false
        pendingStopElapsed = 0
        hint = nil
        started = false
        cancelled = false
        phase = .preparing
        Task { @MainActor [weak self] in await self?.start() }
    }
}

// MARK: - Превью камеры (private)

/// UIView с backing layer `AVCaptureVideoPreviewLayer`: портретная ориентация и зеркалирование фронтальной камеры.
private final class CirclePreviewLayerView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    var mirrored = true

    func applyConnection() {
        guard let connection = previewLayer.connection else { return }
        if connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Круглая маска прямо на preview-слое (не полагаемся только на SwiftUI `.clipShape`).
        previewLayer.cornerRadius = min(bounds.width, bounds.height) / 2
        previewLayer.masksToBounds = true
        applyConnection()
    }
}

private struct CirclePreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let mirrored: Bool

    func makeUIView(context: Context) -> CirclePreviewLayerView {
        let view = CirclePreviewLayerView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.mirrored = mirrored
        view.applyConnection()
        return view
    }

    func updateUIView(_ uiView: CirclePreviewLayerView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
        uiView.previewLayer.videoGravity = .resizeAspectFill
        uiView.mirrored = mirrored
        uiView.applyConnection()
    }
}

// MARK: - Лист записи кружка

/// Лист записи кружка (видеосообщения с камеры): предпросмотр фронтальной камеры, «Записать» → «Стоп и отправить»,
/// авто-стоп на 60 секундах, смена камеры, отмена/свайп с удалением неотправленного файла.
///
/// `onSend(URL, Int)` вызывается после успешной остановки; файл НЕ удаляется — родитель удаляет его после отправки
/// (как у `VoiceRecorderSheet`). При отмене/свайпе/ошибке временный файл удаляется внутри листа.
/// Разрешения: камера + микрофон (кружок со звуком, как в вебе). Ошибки — понятный текст и кнопка «Закрыть».
struct CircleRecorderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var onSend: (URL, Int) -> Void

    @StateObject private var controller: CircleRecorderController
    @State private var handedOff = false
    @State private var pulse = false

    init(onSend: @escaping (URL, Int) -> Void) {
        self.onSend = onSend
        _controller = StateObject(wrappedValue: CircleRecorderController())
    }

    private var phase: CircleRecorderPhase { controller.phase }
    private var isPreparing: Bool { phase == .preparing }
    private var isRecording: Bool { phase == .recording }
    private var isFinishing: Bool { phase == .finishing }
    private var canStop: Bool { isRecording && controller.elapsed >= 0.8 }

    private var errorText: String? {
        if case .failed(let message) = phase { return message }
        return nil
    }

    var body: some View {
        ZStack {
            SandiBackground()
            VStack(spacing: 0) {
                header
                if let errorText {
                    Spacer(minLength: 8)
                    errorContent(errorText)
                    Spacer(minLength: 8)
                } else {
                    Spacer(minLength: 10)
                    previewSection
                    Spacer(minLength: 10)
                    statusSection
                    footer
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task {
            await controller.start()
        }
        .onChange(of: controller.finished) { _, result in
            guard let result, !handedOff else { return }
            handedOff = true
            Haptics.success()
            onSend(result.url, result.seconds)
            dismiss()
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .onDisappear {
            controller.cancel()
        }
    }

    // MARK: Шапка

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.20))
                Image(systemName: "video.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text("Кружок")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Видеосообщение с камеры · до 60 секунд")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
            if controller.canFlipCamera && phase == .ready {
                GlassIconButton(systemName: "camera.rotate.fill", size: 38) {
                    controller.flipCamera()
                }
                .accessibilityLabel("Сменить камеру")
            }
            GlassIconButton(systemName: "xmark", size: 38) {
                cancelAndClose()
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.top, 6)
    }

    // MARK: Превью + кольцо

    private var previewSection: some View {
        GeometryReader { geo in
            let side = min(max(geo.size.width - 64, 200), 300)
            ZStack {
                circleRing(size: side)
                previewContent(size: side)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 320)
    }

    /// Круглое превью камеры; во время подготовки — затемнение со спиннером.
    private func previewContent(size: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color.black)
            CirclePreviewView(session: controller.session, mirrored: controller.cameraPosition == .front)
                .frame(width: size, height: size)
                .clipShape(Circle())
            if isPreparing {
                ZStack {
                    Circle().fill(Color.black.opacity(0.74))
                    VStack(spacing: 8) {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.9)
                        Text("Готовим камеру…")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
        .sandiShadow(0.7)
    }

    /// Кольцо вокруг превью: дорожка + зелёная дуга прогресса записи (0…60 с).
    private func circleRing(size: CGFloat) -> some View {
        let progress = isRecording
            ? CGFloat(min(1, max(0, controller.elapsed / Double(CircleNativeLimits.maxCircleSeconds))))
            : 0
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.14), lineWidth: 3)
            if isRecording {
                Circle()
                    .trim(from: 0, to: max(0.002, progress))
                    .stroke(Sandi.success, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.1), value: progress)
            }
        }
        .frame(width: size + 14, height: size + 14)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Статус

    private var statusSection: some View {
        VStack(spacing: 8) {
            if isRecording {
                HStack(spacing: 7) {
                    Circle()
                        .fill(Sandi.danger)
                        .frame(width: 8, height: 8)
                        .scaleEffect(pulse ? 1.35 : 0.85)
                        .opacity(pulse ? 0.45 : 1)
                    Text("Идёт запись · \(CircleNativeMedia.clock(controller.elapsed)) / 1:00")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Sandi.text)
                }
                .accessibilityLabel("Идёт запись, \(CircleNativeMedia.clock(controller.elapsed)) из 1 минуты")
            } else if isFinishing {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(Sandi.accent3)
                        .scaleEffect(0.8)
                    Text("Сохраняем кружок…")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                }
            } else {
                Text(isPreparing ? "Подготовка камеры…" : "Нажмите «Записать» — кружок до 60 секунд")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .multilineTextAlignment(.center)
            }

            if isRecording {
                Text("Кружок отправится сразу после остановки. Запись остановится сама на 1:00.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300)
            } else if !isFinishing, let hint = controller.hint {
                Text(hint)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300)
                    .transition(.opacity)
            }
        }
        .frame(minHeight: 52)
        .animation(.easeOut(duration: 0.18), value: controller.hint)
        .animation(.easeOut(duration: 0.18), value: isRecording)
    }

    // MARK: Кнопки

    private var footer: some View {
        HStack(spacing: 10) {
            SoftButton(title: isRecording ? "Отменить" : "Отмена", systemImage: "xmark") {
                cancelAndClose()
            }
            .frame(width: 120)
            if isRecording || isFinishing {
                PrimaryButton(
                    title: isFinishing ? "Сохраняем…" : "Стоп и отправить",
                    systemImage: "paperplane.fill",
                    enabled: isFinishing || canStop,
                    loading: isFinishing
                ) {
                    controller.stopAndSend()
                }
            } else {
                PrimaryButton(
                    title: "Записать",
                    systemImage: "record.circle",
                    enabled: phase == .ready,
                    loading: isPreparing
                ) {
                    controller.beginRecording()
                }
                .accessibilityLabel("Записать кружок")
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
    }

    // MARK: Ошибка

    private func errorContent(_ message: String) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Sandi.danger.opacity(0.16)).frame(width: 58, height: 58)
                Image(systemName: "video.slash.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(Sandi.danger)
            }
            Text("Не удалось записать кружок")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text(message)
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                controller.retry()
            }
            .frame(maxWidth: 240)
            if message.contains("Настройк") {
                SoftButton(title: "Открыть Настройки", systemImage: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .frame(maxWidth: 240)
            }
            PrimaryButton(title: "Закрыть", systemImage: "xmark") {
                cancelAndClose()
            }
            .frame(maxWidth: 220)
            .padding(.top, 2)
        }
        .padding(.horizontal, 16)
    }

    /// Отмена/закрытие: остановить запись, удалить неотданный файл, закрыть лист.
    private func cancelAndClose() {
        controller.cancel()
        dismiss()
    }
}

// MARK: - Выбор видео из галереи (PHPicker)

/// Нативный выбор одного видео из галереи: `PHPickerConfiguration(photoLibrary: .shared())`, filter `.videos`,
/// selectionLimit 1, `.current` (оригинал, как в вебе). `loadFileRepresentation` → `Data` (лимит 60 МБ) + имя/тип
/// (`video/mp4` / `video/quicktime` / `video/x-m4v` / `video/3gpp`) → `onPicked(data, name, mime)`.
///
/// Показ: `.sheet(isPresented:)` или `.fullScreenCover(isPresented:)`; в `onPicked`/`onCancel`/`onError`
/// родитель должен сбросить binding в `false` (пикер также сам вызывает `dismiss(animated:)`).
/// `onError` необязателен: если не задан, ошибка чтения/размера просто игнорируется (лист закрывается).
struct NativeVideoPicker: UIViewControllerRepresentable {
    var onPicked: (Data, String, String) -> Void
    var onCancel: () -> Void = {}
    var onError: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .videos
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {
        context.coordinator.parent = self
    }

    @MainActor
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        var parent: NativeVideoPicker

        init(_ parent: NativeVideoPicker) {
            self.parent = parent
        }

        nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            Task { @MainActor in
                let onPicked = self.parent.onPicked
                let onCancel = self.parent.onCancel
                let onError = self.parent.onError
                guard let provider = results.first?.itemProvider else {
                    picker.dismiss(animated: true)
                    onCancel()
                    return
                }
                guard provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) else {
                    picker.dismiss(animated: true)
                    onError("Не удалось прочитать видео")
                    return
                }
                // Сначала закрываем пикер, затем читаем файл (до 60 МБ) в фоне; колбэк onPicked придёт на главный поток.
                picker.dismiss(animated: true)
                provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
                    let report: (String) -> Void = { message in
                        DispatchQueue.main.async { onError(message) }
                    }
                    guard error == nil, let url else {
                        report("Не удалось прочитать видео")
                        return
                    }
                    // URL временный: читаем данные синхронно внутри колбэка (после возврата файл удаляется).
                    let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                    if fileSize > CircleNativeLimits.videoBytes {
                        report("Видео больше 60 МБ")
                        return
                    }
                    let data: Data
                    do {
                        data = try Data(contentsOf: url)
                    } catch {
                        report("Не удалось прочитать видео")
                        return
                    }
                    guard !data.isEmpty else {
                        report("Видео пустое — выберите другой файл")
                        return
                    }
                    guard data.count <= CircleNativeLimits.videoBytes else {
                        report("Видео больше 60 МБ")
                        return
                    }

                    let ext = CircleNativeMedia.videoExtension(for: url.pathExtension)
                    let suggested = (provider.suggestedName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let stem = (suggested as NSString).deletingPathExtension
                    let fallback = stem.isEmpty ? "video" : stem
                    let name = CircleNativeMedia.cleanFileName(fallback + "." + ext, fallback: "video." + ext)
                    let mime = CircleNativeMedia.videoMime(forExtension: ext)
                    DispatchQueue.main.async { onPicked(data, name, mime) }
                }
            }
        }
    }
}

