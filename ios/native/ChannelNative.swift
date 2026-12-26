import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import Foundation

// MARK: - Нативные функции каналов
//
// Один файл: публикация постов, экран поста (реакции, комментарии, удаление,
// редактирование) и поиск/вступление в каналы. Эндпоинты сверены с
// `SandiServer/Program.cs` (раздел «каналы», строки ~2930–3547) и `webapp/app.js`:
//
//   GET    /channels/{id}                                  → ChannelInfo (роль, comments, ...)
//   GET    /channels/{id}/posts[?before=]                  → [ChannelPostItem] (свежие 50)
//   POST   /channels/{id}/posts {text, kind}               → ChannelPostItem (только owner/admin)
//   POST   /channels/{id}/posts/{post}/edit {text}         → пусто (только admin, только kind=text)
//   POST   /channels/{id}/posts/{post}/delete              → пусто (только admin)
//   POST   /channels/{id}/posts/{post}/react {emoji}       → ChannelPostItem (одна реакция на человека)
//   POST   /channels/{id}/view {ids:[...]}                 → пусто (просмотры)
//   GET    /channels/{id}/posts/{post}/comments            → [ChannelCommentItem]
//   POST   /channels/{id}/posts/{post}/comments {text}     → пусто (нужна подписка и comments=true)
//   GET    /channels/search?q=                             → [ChannelFound] (публичные, q ≥ 2)
//   GET    /channels/invite/{code}                         → ChannelFound (частный канал по приглашению)
//   POST   /channels/{id}/join                             → пусто (публичный канал)
//   POST   /channels/invite/{code}/join                    → {id}
//   POST   /media?kind=photo (сырое тело)                  → {id, name, size}
//
// Публичные View (все требуют `.environmentObject(model)`):
//   ChannelPostComposer(channelId:channelTitle:)
//   ChannelPostDetailView(channelId:postId:channelTitle:)
//   ChannelSearchView()

// MARK: - Ограничения и общие хелперы

private enum ChannelNativeLimits {
    static let postTextLimit = 4000
    static let commentTextLimit = 2000
    static let photoMaxBytes = 20 * 1024 * 1024
    static let postsPerPage = 50
    static let postPagesToScan = 5
    static let searchMinLength = 2
    static let inviteCodeMinLength = 4
    static let searchDebounceNanos: UInt64 = 320_000_000
}

/// Допустимые реакции сервера (`string[] Reactions` в Program.cs). Порядок и
/// кодовые точки совпадают один в один (❤️ — U+2764 U+FE0F).
private let channelReactionEmojis: [String] = ["👍", "❤️", "🔥", "😂", "😮", "😢", "🎉", "👎"]

/// Символы, которые не нужно percent-кодировать в заголовке `X-File-Name`
/// (сервер делает `Uri.UnescapeDataString`).
private let channelHeaderNameAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

private func channelTrim(_ raw: String?) -> String {
    guard let raw else { return "" }
    return raw.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func channelOptionalText(_ raw: String?) -> String? {
    let value = channelTrim(raw)
    return value.isEmpty ? nil : value
}

private func channelIsAdminRole(_ role: String?) -> Bool {
    role == "owner" || role == "admin"
}

private func channelRoleTitle(_ role: String?) -> String {
    switch role ?? "" {
    case "owner": return "владелец"
    case "admin": return "админ"
    case "sub": return "подписчик"
    default: return "гость"
    }
}

private func channelMediaId(_ text: String) -> String? {
    let raw = text.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
    let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return id.isEmpty ? nil : id
}

private func channelErrorMessage(_ error: Error, fallback: String) -> String {
    if let api = error as? APIError, !api.message.isEmpty { return api.message }
    return fallback
}

/// Обрезает строку так, чтобы она занимала не больше `limit` UTF-16-единиц:
/// сервер считает `string.Length` (UTF-16), а не количество Character.
private func channelClampUTF16(_ value: String, limit: Int) -> String {
    guard value.utf16.count > limit else { return value }
    var out = ""
    var used = 0
    for ch in value {
        let n = String(ch).utf16.count
        if used + n > limit { break }
        out.append(ch)
        used += n
    }
    return out
}

private func channelFileSizeText(_ bytes: Int) -> String {
    if bytes >= 1024 * 1024 { return String(format: "%.1f МБ", Double(bytes) / 1_048_576.0) }
    return String(format: "%.0f КБ", Double(bytes) / 1024.0)
}

/// «Сегодня в 14:05», «26 декабря в 14:05» — для карточки поста.
private func channelPostDate(_ post: ChannelPostItem) -> String {
    let day = Fmt.dayHeader(post.sentAt)
    let time = Fmt.messageTime(post.sentAt)
    if day.isEmpty && time.isEmpty { return "" }
    if time.isEmpty { return day }
    if day.isEmpty { return time }
    return day + " в " + time
}

private func channelSubscribersWord(_ count: Int) -> String {
    let mod10 = count % 10
    let mod100 = count % 100
    if mod10 == 1 && mod100 != 11 { return "подписчик" }
    if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "подписчика" }
    return "подписчиков"
}

private func channelMediaTitle(_ kind: String) -> String {
    switch kind {
    case "photo": return "Фото"
    case "video": return "Видео"
    case "circle": return "Кружок"
    case "voice": return "Голосовое сообщение"
    case "file": return "Файл"
    case "gift": return "Подарок"
    case "sticker": return "Стикер"
    default: return "Вложение"
    }
}

private func channelMediaIcon(_ kind: String) -> String {
    switch kind {
    case "photo": return "photo.fill"
    case "video": return "play.rectangle.fill"
    case "circle": return "play.circle.fill"
    case "voice": return "waveform"
    case "file": return "paperclip"
    case "gift": return "gift.fill"
    case "sticker": return "face.smiling.fill"
    default: return "square.dashed"
    }
}

private func channelMediaStubNote(_ kind: String) -> String {
    switch kind {
    case "video": return "Видео можно посмотреть в веб-версии Sandi"
    case "circle": return "Кружок можно посмотреть в веб-версии Sandi"
    case "voice": return "Голосовое можно прослушать в веб-версии Sandi"
    case "file": return "Файл можно скачать в веб-версии Sandi"
    case "gift": return "Подарок можно открыть в веб-версии Sandi"
    default: return "Открыть в веб-версии Sandi"
    }
}

// MARK: - Локальные Codable-модели (сверены с Program.cs)

/// Элемент `GET /channels/search?q=` и `GET /channels/invite/{code}`:
/// `ChannelFound(long Id, string Title, string? Username, string? Avatar, int Subscribers, string About)`.
private struct ChannelFoundItem: Decodable, Identifiable {
    let id: Int64
    let title: String
    let username: String?
    let avatar: String?
    let subscribers: Int
    let about: String?
}

/// Строка результатов поиска: канал + код приглашения, если канал найден по `+коду`.
private struct ChannelSearchRow: Identifiable {
    let channel: ChannelFoundItem
    let inviteCode: String?
    var id: Int64 { channel.id }
}

/// `ChannelComment(long Id, string From, string? Avatar, string Text, string SentAt)`.
private struct ChannelCommentItem: Decodable, Identifiable {
    let id: Int64
    let from: String
    let avatar: String?
    let text: String
    let sentAt: String
}

/// Ответ `POST /media?kind=photo`: `{id, name, size}` (декодируем обязательный `id`).
private struct ChannelUploadReply: Decodable {
    let id: String
    let name: String?
    let size: Int?
}

/// Ответы вида `{ "id": ... }`: `POST /channels/invite/{code}/join` (и `POST /channels`).
private struct ChannelIDResponse: Decodable {
    let id: Int64
}

/// Выбранное, но ещё не загруженное фото поста.
private struct ChannelPickedPhoto {
    let data: Data
    let name: String
    let mime: String
    let image: UIImage
}

// MARK: - Сеть каналов

private enum ChannelNativeAPI {
    // MARK: Информация, поиск, вступление

    static func info(channelId: Int64, token: String) async throws -> ChannelInfo {
        try await API.request("GET", "/channels/\(channelId)", token: token)
    }

    static func search(_ query: String, token: String) async throws -> [ChannelFoundItem] {
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        let queryString = components.percentEncodedQuery ?? ""
        let path = "/channels/search" + (queryString.isEmpty ? "" : "?" + queryString)
        return try await API.request("GET", path, token: token)
    }

    static func inviteInfo(code: String, token: String) async throws -> ChannelFoundItem {
        try await API.request("GET", "/channels/invite/" + API.pathEncoded(code), token: token)
    }

    static func join(channelId: Int64, token: String) async throws {
        try await API.requestVoid("POST", "/channels/\(channelId)/join", token: token)
    }

    static func joinInvite(code: String, token: String) async throws -> ChannelIDResponse {
        try await API.request("POST", "/channels/invite/" + API.pathEncoded(code) + "/join", token: token)
    }

    // MARK: Посты

    static func posts(channelId: Int64, before: Int64? = nil, token: String) async throws -> [ChannelPostItem] {
        var path = "/channels/\(channelId)/posts"
        if let before { path += "?before=\(before)" }
        return try await API.request("GET", path, token: token)
    }

    /// Ищет пост по id: сначала свежие 50, затем листает `?before=` (до 5 страниц).
    /// Сервер отдаёт страницу в порядке возрастания id, поэтому «старейший» — `page.first`.
    static func findPost(channelId: Int64, postId: Int64, token: String) async throws -> ChannelPostItem? {
        var before: Int64?
        for _ in 0..<ChannelNativeLimits.postPagesToScan {
            let page = try await posts(channelId: channelId, before: before, token: token)
            if let found = page.first(where: { $0.id == postId }) { return found }
            guard page.count >= ChannelNativeLimits.postsPerPage, let oldest = page.first?.id else { return nil }
            before = oldest
        }
        return nil
    }

    static func createPost(channelId: Int64, text: String, kind: String, token: String) async throws -> ChannelPostItem {
        try await API.request("POST", "/channels/\(channelId)/posts", body: ["text": text, "kind": kind], token: token)
    }

    /// Сервер: `POST /channels/{id}/posts/{post}/edit {text}` (PUT/DELETE-маршрутов нет).
    static func editPost(channelId: Int64, postId: Int64, text: String, token: String) async throws {
        try await API.requestVoid("POST", "/channels/\(channelId)/posts/\(postId)/edit", body: ["text": text], token: token)
    }

    /// Сервер: `POST /channels/{id}/posts/{post}/delete` (только owner/admin).
    static func deletePost(channelId: Int64, postId: Int64, token: String) async throws {
        try await API.requestVoid("POST", "/channels/\(channelId)/posts/\(postId)/delete", token: token)
    }

    static func react(channelId: Int64, postId: Int64, emoji: String, token: String) async throws -> ChannelPostItem {
        try await API.request("POST", "/channels/\(channelId)/posts/\(postId)/react", body: ["emoji": emoji], token: token)
    }

    /// Отметить пост просмотренным (ошибки не критичны — просто не учитываем просмотр).
    static func markViewed(channelId: Int64, postIds: [Int64], token: String) async {
        guard !postIds.isEmpty else { return }
        try? await API.requestVoid("POST", "/channels/\(channelId)/view", body: ["ids": postIds], token: token)
    }

    // MARK: Комментарии

    static func comments(channelId: Int64, postId: Int64, token: String) async throws -> [ChannelCommentItem] {
        try await API.request("GET", "/channels/\(channelId)/posts/\(postId)/comments", token: token)
    }

    static func addComment(channelId: Int64, postId: Int64, text: String, token: String) async throws {
        try await API.requestVoid("POST", "/channels/\(channelId)/posts/\(postId)/comments", body: ["text": text], token: token)
    }

    // MARK: Загрузка фото поста

    /// `POST /media?kind=photo` сырым телом (не multipart), как в веб-версии и `MediaNative.swift`.
    /// `NativeMediaUploader` в MediaNative.swift приватный, поэтому здесь свой минимальный загрузчик.
    static func uploadPhoto(data: Data, filename: String, mime: String, token: String) async throws -> String {
        guard !data.isEmpty else {
            throw APIError(message: "Пустое фото — выберите другое", status: 400)
        }
        guard data.count <= ChannelNativeLimits.photoMaxBytes else {
            throw APIError(message: "Фото больше 20 МБ", status: 413)
        }
        let safeName = channelCleanFileName(filename, fallback: "photo.jpg")
        let safeMime = channelCleanMime(mime, fallback: "image/jpeg")
        let encodedName = safeName.addingPercentEncoding(withAllowedCharacters: channelHeaderNameAllowed) ?? "photo.jpg"

        var components = URLComponents(string: SandiConfig.server + "/media")
        components?.queryItems = [URLQueryItem(name: "kind", value: "photo")]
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
            throw channelUploadError(status: status, data: body)
        }
        do {
            let reply = try JSONDecoder().decode(ChannelUploadReply.self, from: body)
            let id = reply.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else {
                throw APIError(message: "Сервер не вернул идентификатор файла", status: status)
            }
            return id
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError(message: "Сервер вернул неожиданный ответ при загрузке фото (код \(status))", status: status)
        }
    }
}

// MARK: - Загрузка фото: служебные хелперы

private func channelCleanFileName(_ raw: String, fallback: String) -> String {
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
        for ch in name {
            let candidate = cut + String(ch)
            if candidate.utf16.count > 120 { break }
            cut = candidate
        }
        name = cut.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return name.isEmpty ? fallback : name
}

private func channelCleanMime(_ raw: String, fallback: String) -> String {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty, value.count <= 120, !value.contains("\r"), !value.contains("\n") else { return fallback }
    if value.range(of: "^[a-zA-Z0-9!#$&^_.+-]+/[a-zA-Z0-9!#$&^_.+-]+$", options: .regularExpression) == nil {
        return fallback
    }
    return value
}

private func channelServerText(_ data: Data) -> String? {
    if let text = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String, !text.isEmpty {
        return text
    }
    if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        for key in ["error", "message", "detail", "title"] {
            if let text = dict[key] as? String, !text.isEmpty { return text }
        }
    }
    if let text = String(data: data, encoding: .utf8) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed.count < 300, !trimmed.hasPrefix("<") { return trimmed }
    }
    return nil
}

private func channelUploadError(status: Int, data: Data) -> APIError {
    switch status {
    case 401: return APIError(message: "Сессия истекла — войдите снова", status: 401)
    case 403: return APIError(message: channelServerText(data) ?? "Доступ запрещён", status: 403)
    case 404: return APIError(message: channelServerText(data) ?? "Не найдено", status: 404)
    case 413: return APIError(message: "Фото больше 20 МБ", status: 413)
    case 400: return APIError(message: channelServerText(data) ?? "Не удалось загрузить фото: неверные данные", status: 400)
    case 429: return APIError(message: "Слишком часто — попробуйте чуть позже", status: 429)
    case 500...599: return APIError(message: channelServerText(data) ?? "Сервер Sandi сейчас не в сети. Попробуйте позже.", status: status)
    default: return APIError(message: channelServerText(data) ?? "Не удалось загрузить фото (код \(status))", status: status)
    }
}

// MARK: - 1. Новый пост

/// Лист «Новый пост». Публиковать могут только `owner`/`admin` (сервер проверяет сам,
/// здесь — предварительная проверка роли через `GET /channels/{id}`).
///
/// Использование:
/// ```swift
/// .sheet(isPresented: $showComposer) {
///     ChannelPostComposer(channelId: id, channelTitle: title).environmentObject(model)
/// }
/// ```
struct ChannelPostComposer: View {
    let channelId: Int64
    let channelTitle: String

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var loading = true
    @State private var loadError: String?
    @State private var info: ChannelInfo?
    @State private var text = ""
    @State private var pickedPhoto: ChannelPickedPhoto?
    @State private var showPhotoPicker = false
    @State private var busy = false
    @State private var errorText: String?
    @FocusState private var textFocused: Bool

    // MARK: Производные

    private var role: String? { info?.role }
    private var isAdmin: Bool { channelIsAdminRole(role) }
    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var currentToken: String? {
        guard let token = model.token, !token.isEmpty else { return nil }
        return token
    }
    private var showsComposer: Bool {
        !loading && loadError == nil && info != nil && isAdmin
    }
    private var canPublish: Bool {
        guard !busy, showsComposer else { return false }
        if pickedPhoto != nil { return true }
        return !trimmedText.isEmpty && trimmedText.utf16.count <= ChannelNativeLimits.postTextLimit
    }
    private var notAdminSubtitle: String {
        if role == "sub" {
            return "Вы подписаны на канал, но ваша роль — «подписчик». Посты публикуют только владелец и админы."
        }
        if channelIsAdminRole(role) {
            return ""
        }
        return "Вы не подписаны на канал. Вступите в канал или попросите админа назначить вас редактором."
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    content
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showsComposer { bottomBar }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task(id: channelId) {
            await loadInfo()
        }
        .sheet(isPresented: $showPhotoPicker) {
            photoPickerSheet
        }
    }

    // MARK: Шапка и заголовок

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text("Канал")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .sandiGlassCapsule()

            Spacer(minLength: 0)

            GlassIconButton(systemName: "xmark", size: 38) {
                Haptics.light()
                dismiss()
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.94), Sandi.bg.opacity(0.74), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Новый пост")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Канал «\(channelTitle)»")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    // MARK: Контент

    @ViewBuilder
    private var content: some View {
        if loading {
            loadingView
        } else if let loadError {
            errorView(loadError)
        } else if info == nil {
            errorView("Не удалось загрузить канал")
        } else if !isAdmin {
            notAdminView
        } else {
            composerForm
        }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.14))
                    .frame(width: 64, height: 64)
                ProgressView()
                    .tint(Sandi.accent)
            }
            Text("Проверяем права на публикацию…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 46)
        .padding(.bottom, 30)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            ErrorBanner(text: message)
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                Task { await loadInfo() }
            }
            SoftButton(title: "Закрыть", tint: Sandi.muted) {
                dismiss()
            }
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity)
    }

    private var notAdminView: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.16))
                    .frame(width: 72, height: 72)
                Image(systemName: "lock.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
            }
            Text("Публиковать посты могут только админы канала")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !notAdminSubtitle.isEmpty {
                Text(notAdminSubtitle)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PrimaryButton(title: "Закрыть") {
                dismiss()
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 26)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 28)
        .padding(.top, 10)
    }

    // MARK: Форма

    private var composerForm: some View {
        VStack(alignment: .leading, spacing: 13) {
            channelBanner
            if let photo = pickedPhoto {
                photoEditor(photo)
            } else {
                textEditor
            }
            publishHint
        }
    }

    private var channelBanner: some View {
        HStack(spacing: 10) {
            AvatarView(
                title: channelTitle,
                imageId: AppModel.avatarImageId(info?.avatar),
                token: model.token,
                size: 38,
                emoji: AppModel.avatarEmoji(info?.avatar) ?? "📢"
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(channelTitle)
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                Text("Публикация от имени канала · вы \(channelRoleTitle(role))")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Sandi.accent3)
                .accessibilityLabel("Права на публикацию подтверждены")
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    private var textEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Что нового в канале?", text: $text, axis: .vertical)
                .lineLimit(7...14)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .regular, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .focused($textFocused)
                .padding(.horizontal, 13)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.055)))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(textFocused ? Sandi.accent.opacity(0.55) : Color.white.opacity(0.09), lineWidth: 0.9)
                )
                .onChange(of: text) { _, newValue in
                    let clamped = channelClampUTF16(newValue, limit: ChannelNativeLimits.postTextLimit)
                    if clamped != newValue { text = clamped }
                    if errorText != nil { errorText = nil }
                }

            HStack(spacing: 8) {
                Text("\(text.utf16.count) / \(ChannelNativeLimits.postTextLimit)")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(text.utf16.count > 3700 ? Sandi.gold : Sandi.faint)
                    .monospacedDigit()
                Spacer(minLength: 0)
                Button {
                    Haptics.light()
                    textFocused = false
                    showPhotoPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Добавить фото")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Sandi.accent3)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Sandi.accent3.opacity(0.12)))
                    .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.28), lineWidth: 0.8))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.95))
                .disabled(busy)
                .accessibilityLabel("Добавить фото")
            }
        }
    }

    private func photoEditor(_ photo: ChannelPickedPhoto) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topTrailing) {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 230)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
                    )
                Button {
                    Haptics.light()
                    withAnimation(reduceMotion ? nil : Motion.appear) { pickedPhoto = nil }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                        .contentShape(Circle())
                }
                .buttonStyle(PressScaleStyle(scale: 0.9))
                .disabled(busy)
                .padding(9)
                .accessibilityLabel("Убрать фото")
            }

            HStack(spacing: 8) {
                Image(systemName: "photo.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
                Text("Фото · \(channelFileSizeText(photo.data.count))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                Spacer(minLength: 0)
                Button {
                    Haptics.light()
                    showPhotoPicker = true
                } label: {
                    Text("Заменить")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Sandi.accent3.opacity(0.12)))
                        .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.28), lineWidth: 0.8))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.95))
                .disabled(busy)
            }

            Text("Фото публикуется отдельным постом, без подписи. Текст к фото не добавляется.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)
        }
    }

    private var publishHint: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "megaphone.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Sandi.faint)
                .padding(.top, 1)
            Text(pickedPhoto == nil
                 ? "Пост появится в канале и у подписчиков. Текст можно будет изменить или удалить в любой момент."
                 : "Фото появится в канале и у подписчиков отдельным постом. Удалить его можно в любой момент.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
    }

    // MARK: Нижняя панель

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let errorText, !errorText.isEmpty {
                ErrorBanner(text: errorText)
                    .transition(.opacity)
            }
            PrimaryButton(
                title: "Опубликовать",
                systemImage: pickedPhoto == nil ? "paperplane.fill" : "photo.fill",
                enabled: canPublish,
                loading: busy
            ) {
                publish()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.88), Sandi.bg.opacity(0.98)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.appear, value: errorText)
    }

    // MARK: Выбор фото

    @ViewBuilder
    private var photoPickerSheet: some View {
        NativePhotoPicker(
            onPicked: { data, name, mime in
                showPhotoPicker = false
                handlePickedPhoto(data: data, name: name, mime: mime)
            },
            onCancel: {
                showPhotoPicker = false
            }
        )
        .ignoresSafeArea()
    }

    private func handlePickedPhoto(data: Data, name: String, mime: String) {
        guard let image = UIImage(data: data) else {
            errorText = "Не удалось прочитать фото — выберите другое"
            Haptics.error()
            return
        }
        var payload = data
        if payload.count > ChannelNativeLimits.photoMaxBytes {
            // PHPicker уже жмёт в JPEG 0.85; если всё равно больше 20 МБ — дожимаем.
            for quality in [0.72, 0.58, 0.45, 0.35] {
                if let compressed = image.jpegData(compressionQuality: CGFloat(quality)),
                   compressed.count <= ChannelNativeLimits.photoMaxBytes {
                    payload = compressed
                    break
                }
            }
        }
        guard payload.count <= ChannelNativeLimits.photoMaxBytes else {
            errorText = "Фото больше 20 МБ — выберите другое"
            Haptics.error()
            return
        }
        let cleanName = channelCleanFileName(name.isEmpty ? "photo.jpg" : name, fallback: "photo.jpg")
        let safeMime = channelCleanMime(mime, fallback: "image/jpeg")
        let previewImage = UIImage(data: payload) ?? image
        if !trimmedText.isEmpty {
            // Сервер не поддерживает подпись к фото: текст поста — только "<id>|<имя>".
            text = ""
            model.showToast("Фото публикуется без подписи — текст очищен", icon: "photo.fill", color: Sandi.accent3)
        }
        errorText = nil
        withAnimation(reduceMotion ? nil : Motion.appear) {
            pickedPhoto = ChannelPickedPhoto(data: payload, name: cleanName, mime: safeMime, image: previewImage)
        }
    }

    // MARK: Загрузка и публикация

    private func loadInfo() async {
        loading = true
        loadError = nil
        errorText = nil
        guard let token = currentToken else {
            loading = false
            loadError = "Нужно войти в аккаунт Sandi"
            return
        }
        do {
            let loaded: ChannelInfo = try await ChannelNativeAPI.info(channelId: channelId, token: token)
            info = loaded
            loading = false
            loadError = nil
        } catch let apiError as APIError {
            info = nil
            loading = false
            loadError = apiError.message
        } catch {
            info = nil
            loading = false
            loadError = "Не удалось загрузить канал"
        }
    }

    private func publish() {
        guard !busy else { return }
        guard let token = currentToken else {
            errorText = "Нужно войти в аккаунт Sandi"
            Haptics.error()
            return
        }
        guard showsComposer, isAdmin else {
            errorText = "Публиковать посты могут только админы канала"
            Haptics.error()
            return
        }
        let cleanText = trimmedText
        let photo = pickedPhoto
        if photo == nil {
            guard !cleanText.isEmpty else {
                errorText = "Напишите текст поста"
                Haptics.error()
                return
            }
            guard cleanText.utf16.count <= ChannelNativeLimits.postTextLimit else {
                errorText = "Текст поста — не больше 4000 символов"
                Haptics.error()
                return
            }
        }
        errorText = nil
        busy = true
        Haptics.medium()

        Task { @MainActor in
            do {
                if let photo {
                    let mediaId = try await ChannelNativeAPI.uploadPhoto(
                        data: photo.data,
                        filename: photo.name,
                        mime: photo.mime,
                        token: token
                    )
                    let cleanName = channelCleanFileName(photo.name, fallback: "photo.jpg")
                    let postText = mediaId + "|" + cleanName
                    _ = try await ChannelNativeAPI.createPost(
                        channelId: channelId,
                        text: postText,
                        kind: "photo",
                        token: token
                    )
                } else {
                    _ = try await ChannelNativeAPI.createPost(
                        channelId: channelId,
                        text: cleanText,
                        kind: "text",
                        token: token
                    )
                }
                Haptics.success()
                model.showToast(photo == nil ? "Пост опубликован" : "Фото опубликовано")
                await model.refreshChats()
                busy = false
                dismiss()
            } catch {
                busy = false
                errorText = channelErrorMessage(error, fallback: "Не удалось опубликовать пост")
                Haptics.error()
            }
        }
    }
}

// MARK: - 2. Карточка поста, реакции, комментарии, поле

/// Карточка поста в листе «Пост»: автор (если включены подписи), текст/фото/заглушка,
/// дата, «изменён» и просмотры.
private struct ChannelPostCard: View {
    let post: ChannelPostItem
    let token: String?

    private var author: String? { channelOptionalText(post.author) }
    private var viewsCount: Int { post.views ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let author {
                HStack(spacing: 6) {
                    Image(systemName: "person.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Sandi.accent3)
                    Text("@" + author)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }

            postBody

            footer
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.052)))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.085), lineWidth: 0.8)
        )
        .sandiShadow(0.3)
    }

    @ViewBuilder
    private var postBody: some View {
        if post.kind == "text" {
            Text(post.text)
                .font(.system(size: 16.5, weight: .regular, design: .rounded))
                .foregroundStyle(Sandi.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if post.kind == "sticker" {
            Text(post.text)
                .font(.system(size: 52))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 6)
        } else if post.kind == "photo" {
            photoBody
        } else {
            mediaStub(kind: post.kind)
        }
    }

    @ViewBuilder
    private var photoBody: some View {
        if let mediaId = channelMediaId(post.text), let url = AppModel.mediaURL(mediaId), let token, !token.isEmpty {
            AuthImage(url: url, token: token) {
                photoPlaceholder
            }
            .frame(maxWidth: .infinity)
            .frame(height: 250)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            )
        } else {
            mediaStub(kind: "photo")
        }
    }

    private var photoPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.055))
            VStack(spacing: 8) {
                ProgressView().tint(Sandi.accent3)
                Text("Загружаем фото…")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func mediaStub(kind: String) -> some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: channelMediaIcon(kind))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(channelMediaTitle(kind))
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(2)
                Text(channelMediaStubNote(kind))
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
        )
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Text(channelPostDate(post))
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .lineLimit(1)
            if post.editedAt != nil {
                Text("·")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                Text("изменён")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            HStack(spacing: 4) {
                Image(systemName: "eye.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Sandi.faint)
                Text(Fmt.compactCount(viewsCount))
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Просмотров: \(viewsCount)")
        }
    }
}

/// Ряд реакций: все 8 допустимых эмодзи с серверными счётчиками.
/// Сетка 4×2, чтобы все кнопки были видны на iPhone без горизонтальной прокрутки.
private struct ChannelReactionBar: View {
    let reactions: [ReactionCount]
    let myReaction: String?
    let busy: Bool
    let onTap: (String) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    private func count(for emoji: String) -> Int {
        reactions.first(where: { $0.emoji == emoji })?.count ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Реакции")
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .padding(.leading, 2)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(channelReactionEmojis, id: \.self) { emoji in
                    reactionButton(emoji)
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.075), lineWidth: 0.7)
        )
        .animation(.easeOut(duration: 0.18), value: myReaction)
        .animation(.easeOut(duration: 0.18), value: reactions)
    }

    private func reactionButton(_ emoji: String) -> some View {
        let selected = myReaction == emoji
        let n = count(for: emoji)
        return Button {
            Haptics.light()
            onTap(emoji)
        } label: {
            HStack(spacing: 4) {
                Text(emoji)
                    .font(.system(size: 16))
                Text("\(n)")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(selected ? Color.white : Sandi.muted)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .opacity(n == 0 ? 0.55 : 1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background {
                if selected {
                    Capsule().fill(Sandi.accent.opacity(0.86))
                } else {
                    Capsule().fill(Color.white.opacity(0.055))
                }
            }
            .overlay(
                Capsule().strokeBorder(
                    selected ? Color.white.opacity(0.24) : Color.white.opacity(0.10),
                    lineWidth: 0.8
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.93))
        .disabled(busy)
        .opacity(busy ? 0.7 : 1)
        .accessibilityLabel("\(emoji), \(n)")
    }
}

/// Строка комментария: аватар, @автор, время, текст.
private struct ChannelCommentRow: View {
    let comment: ChannelCommentItem
    let token: String?

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            AvatarView(
                title: comment.from,
                imageId: AppModel.avatarImageId(comment.avatar),
                token: token,
                size: 34,
                emoji: AppModel.avatarEmoji(comment.avatar)
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("@" + comment.from)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .lineLimit(1)
                    Text(Fmt.chatTime(comment.sentAt))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                    Spacer(minLength: 0)
                }
                Text(comment.text)
                    .font(.system(size: 14.5, weight: .regular, design: .rounded))
                    .foregroundStyle(Sandi.text.opacity(0.94))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
        )
    }
}

/// Стеклянное поле ввода Sandi (иконка + многострочный TextField).
private struct ChannelField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var lineLimit: ClosedRange<Int> = 1...5

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.muted)
                .frame(width: 18)
                .padding(.top, 2)
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(lineLimit)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.065)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8)
        )
    }
}

// MARK: - 3. Пост (реакции, комментарии, удаление, редактирование)

/// Лист «Пост»: сам пост, реакции, комментарии, удаление/редактирование для админов.
///
/// Использование:
/// ```swift
/// .sheet(item: $postSheet) { item in
///     ChannelPostDetailView(channelId: id, postId: item.id, channelTitle: title)
///         .environmentObject(model)
/// }
/// ```
struct ChannelPostDetailView: View {
    let channelId: Int64
    let postId: Int64
    let channelTitle: String

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var loading = true
    @State private var loadError: String?
    @State private var notFound = false
    @State private var info: ChannelInfo?
    @State private var post: ChannelPostItem?

    @State private var comments: [ChannelCommentItem] = []
    @State private var commentsLoading = true
    @State private var commentsError: String?

    @State private var refreshing = false
    @State private var reacting = false
    @State private var reactionError: String?
    @State private var actionError: String?

    @State private var commentText = ""
    @State private var sendingComment = false
    @State private var commentError: String?
    @State private var joining = false

    @State private var deleting = false
    @State private var showDeleteConfirm = false

    @State private var editing = false
    @State private var editText = ""
    @State private var editError: String?
    @State private var savingEdit = false

    // MARK: Производные

    private var currentToken: String? {
        guard let token = model.token, !token.isEmpty else { return nil }
        return token
    }
    private var isAdmin: Bool { channelIsAdminRole(info?.role) }
    /// Удалять/редактировать может админ (сервер проверяет роль). Если `GET /channels/{id}`
    /// не ответил, но пост помечен `mine` — показываем действия, сервер вынесет решение.
    private var canManagePost: Bool {
        guard let post else { return false }
        if isAdmin { return true }
        if info == nil { return post.mine == true }
        return false
    }
    private var canEditPost: Bool { canManagePost && post?.kind == "text" }
    private var commentsDisabled: Bool { info?.comments == false }
    private var needsSubscription: Bool {
        guard let info else { return false }
        return info.role == nil
    }
    private var canComment: Bool { !commentsDisabled && !needsSubscription }
    private var trimmedCommentText: String { commentText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSendComment: Bool {
        guard !sendingComment else { return false }
        let clean = trimmedCommentText
        return !clean.isEmpty && clean.utf16.count <= ChannelNativeLimits.commentTextLimit
    }
    private var trimmedEditText: String { editText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSaveEdit: Bool {
        guard !savingEdit else { return false }
        let clean = trimmedEditText
        return !clean.isEmpty && clean.utf16.count <= ChannelNativeLimits.postTextLimit
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    content
                        .animation(reduceMotion ? nil : Motion.appear, value: editing)
                        .animation(reduceMotion ? nil : Motion.appear, value: notFound)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 34)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task(id: "\(channelId):\(postId)") {
            await loadPost(initial: true)
        }
        .onChange(of: commentText) { _, newValue in
            let clamped = channelClampUTF16(newValue, limit: ChannelNativeLimits.commentTextLimit)
            if clamped != newValue { commentText = clamped }
            if commentError != nil { commentError = nil }
        }
        .alert("Удалить пост?", isPresented: $showDeleteConfirm) {
            Button("Удалить", role: .destructive) {
                Haptics.medium()
                Task { await deletePost() }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Пост и все комментарии к нему исчезнут у подписчиков. Отменить это действие нельзя.")
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text("Пост")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .sandiGlassCapsule()

            Text(channelTitle)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .lineLimit(1)
                .padding(.horizontal, 2)

            Spacer(minLength: 0)

            if refreshing {
                ProgressView()
                    .tint(Sandi.text)
                    .scaleEffect(0.8)
                    .frame(width: 38, height: 38)
                    .sandiGlass(Circle())
                    .accessibilityLabel("Обновляем пост")
            } else {
                GlassIconButton(systemName: "arrow.clockwise", size: 38) {
                    Task { await loadPost(initial: false) }
                }
                .disabled(deleting)
                .accessibilityLabel("Обновить")
            }

            GlassIconButton(systemName: "xmark", size: 38) {
                Haptics.light()
                dismiss()
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.94), Sandi.bg.opacity(0.74), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    // MARK: Контент

    @ViewBuilder
    private var content: some View {
        if editing, let post {
            editCard(post)
        } else if loading && post == nil {
            loadingView
        } else if let loadError, post == nil {
            errorView(loadError)
        } else if notFound && post == nil {
            notFoundView
        } else if let post {
            ChannelPostCard(post: post, token: model.token)

            ChannelReactionBar(
                reactions: post.reactions ?? [],
                myReaction: post.myReaction,
                busy: reacting,
                onTap: { emoji in toggleReaction(emoji) }
            )

            if let reactionError, !reactionError.isEmpty {
                ErrorBanner(text: reactionError)
                    .transition(.opacity)
            }

            actionRow(post)

            if deleting {
                HStack(spacing: 8) {
                    ProgressView().tint(Sandi.accent).scaleEffect(0.8)
                    Text("Удаляем пост…")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            }

            if let actionError, !actionError.isEmpty {
                ErrorBanner(text: actionError)
                    .transition(.opacity)
            }

            commentsSection
        } else {
            loadingView
        }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.14))
                    .frame(width: 64, height: 64)
                ProgressView()
                    .tint(Sandi.accent)
            }
            Text("Загружаем пост…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 50)
        .padding(.bottom, 30)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 13) {
            ErrorBanner(text: message)
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                Task { await loadPost(initial: true) }
            }
            SoftButton(title: "Закрыть", tint: Sandi.muted) {
                dismiss()
            }
        }
        .padding(.top, 10)
        .frame(maxWidth: .infinity)
    }

    private var notFoundView: some View {
        VStack(spacing: 13) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.16))
                    .frame(width: 74, height: 74)
                Image(systemName: "doc.text")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
            }
            Text("Пост не найден")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Возможно, его удалили или канал стал недоступен. Обновите пост или закройте окно.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: "Обновить", systemImage: "arrow.clockwise") {
                Task { await loadPost(initial: true) }
            }
            SoftButton(title: "Закрыть", tint: Sandi.muted) {
                dismiss()
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 26)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 28)
        .padding(.top, 12)
    }

    // MARK: Действия с постом

    private func actionRow(_ post: ChannelPostItem) -> some View {
        HStack(spacing: 8) {
            SoftButton(title: "Обновить", systemImage: "arrow.clockwise") {
                Task { await loadPost(initial: false) }
            }
            if canEditPost {
                SoftButton(title: "Изменить", systemImage: "pencil") {
                    beginEdit(post)
                }
            }
            if canManagePost {
                SoftButton(title: "Удалить", systemImage: "trash.fill", tint: Sandi.danger) {
                    Haptics.medium()
                    showDeleteConfirm = true
                }
            }
        }
        .disabled(deleting)
        .opacity(deleting ? 0.55 : 1)
    }

    private func toggleReaction(_ emoji: String) {
        guard !reacting, let token = currentToken, let current = post else { return }
        guard channelReactionEmojis.contains(emoji) else { return }
        if let info, info.role == nil {
            reactionError = "Подпишитесь на канал, чтобы ставить реакции"
            Haptics.error()
            return
        }
        reacting = true
        reactionError = nil
        Haptics.light()
        // Сервер: одна реакция на человека; повторная та же или пустая строка — снять.
        // Уже выбранный эмодзи отправляем как пустую строку (снятие), новый — как есть.
        let targetEmoji = current.myReaction == emoji ? "" : emoji
        Task { @MainActor in
            do {
                let updated = try await ChannelNativeAPI.react(
                    channelId: channelId,
                    postId: postId,
                    emoji: targetEmoji,
                    token: token
                )
                reacting = false
                if reduceMotion {
                    post = updated
                } else {
                    withAnimation(Motion.pop) { post = updated }
                }
                Haptics.selection()
            } catch {
                reacting = false
                reactionError = channelErrorMessage(error, fallback: "Не удалось поставить реакцию")
                Haptics.error()
            }
        }
    }

    private func beginEdit(_ post: ChannelPostItem) {
        guard canEditPost else { return }
        Haptics.light()
        editText = post.text
        editError = nil
        actionError = nil
        reactionError = nil
        withAnimation(reduceMotion ? nil : Motion.appear) {
            editing = true
        }
    }

    private func cancelEdit() {
        guard !savingEdit else { return }
        Haptics.light()
        editError = nil
        withAnimation(reduceMotion ? nil : Motion.appear) {
            editing = false
        }
    }

    private func editCard(_ post: ChannelPostItem) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text("Редактирование поста")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Spacer(minLength: 0)
                Text("\(editText.utf16.count)/\(ChannelNativeLimits.postTextLimit)")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(editText.utf16.count > ChannelNativeLimits.postTextLimit ? Sandi.danger : Sandi.faint)
                    .monospacedDigit()
            }

            TextField("Текст поста…", text: $editText, axis: .vertical)
                .lineLimit(6...14)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .regular, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .padding(13)
                .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.065)))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Sandi.accent.opacity(0.45), lineWidth: 0.9)
                )
                .onChange(of: editText) { _, newValue in
                    let clamped = channelClampUTF16(newValue, limit: ChannelNativeLimits.postTextLimit)
                    if clamped != newValue { editText = clamped }
                    if editError != nil { editError = nil }
                }

            if let editError, !editError.isEmpty {
                ErrorBanner(text: editError)
            }

            HStack(spacing: 8) {
                SoftButton(title: "Отмена", systemImage: "xmark") {
                    cancelEdit()
                }
                PrimaryButton(
                    title: "Сохранить",
                    systemImage: "checkmark",
                    enabled: canSaveEdit,
                    loading: savingEdit
                ) {
                    saveEdit()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
    }

    private func saveEdit() {
        guard !savingEdit, let token = currentToken, let current = post else { return }
        let clean = trimmedEditText
        guard !clean.isEmpty else {
            editError = "Текст поста не может быть пустым"
            Haptics.error()
            return
        }
        guard clean.utf16.count <= ChannelNativeLimits.postTextLimit else {
            editError = "Текст поста — не больше 4000 символов"
            Haptics.error()
            return
        }
        if clean == current.text {
            editError = nil
            withAnimation(reduceMotion ? nil : Motion.appear) { editing = false }
            return
        }
        savingEdit = true
        editError = nil
        Haptics.medium()
        Task { @MainActor in
            do {
                try await ChannelNativeAPI.editPost(
                    channelId: channelId,
                    postId: postId,
                    text: clean,
                    token: token
                )
                savingEdit = false
                Haptics.success()
                withAnimation(reduceMotion ? nil : Motion.appear) { editing = false }
                model.showToast("Пост изменён")
                await loadPost(initial: false)
                await model.refreshChats()
            } catch {
                savingEdit = false
                editError = channelErrorMessage(error, fallback: "Не удалось сохранить изменения")
                Haptics.error()
            }
        }
    }

    private func deletePost() async {
        guard !deleting, let token = currentToken else { return }
        deleting = true
        actionError = nil
        Haptics.medium()
        do {
            try await ChannelNativeAPI.deletePost(channelId: channelId, postId: postId, token: token)
            deleting = false
            Haptics.success()
            model.showToast("Пост удалён", icon: "trash.fill", color: Sandi.success)
            await model.refreshChats()
            dismiss()
        } catch {
            deleting = false
            actionError = channelErrorMessage(error, fallback: "Не удалось удалить пост")
            Haptics.error()
        }
    }

    // MARK: Комментарии

    @ViewBuilder
    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            commentsHeader

            // Ошибка подписки/отправки, когда поле ввода скрыто (нет подписки).
            if let commentError, !commentError.isEmpty, !canComment {
                ErrorBanner(text: commentError)
                    .transition(.opacity)
            }

            if commentsDisabled {
                commentNotice(
                    icon: "bubble.left.and.bubble.right",
                    text: "Комментарии в этом канале выключены. Админ может включить их в управлении каналом."
                )
            }

            if needsSubscription {
                VStack(alignment: .leading, spacing: 9) {
                    commentNotice(
                        icon: "bell.badge",
                        text: "Подпишитесь на канал, чтобы комментировать и ставить реакции."
                    )
                    SoftButton(
                        title: joining ? "Подписываемся…" : "Подписаться",
                        systemImage: "plus.circle.fill",
                        tint: Sandi.accent3
                    ) {
                        joinChannel()
                    }
                    .disabled(joining)
                    .opacity(joining ? 0.6 : 1)
                }
            }

            commentsList

            if canComment {
                commentComposer
            }
        }
        .padding(.top, 2)
    }

    private var commentsHeader: some View {
        HStack(spacing: 7) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Sandi.accent3)
            Text("Комментарии")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            if let count = post?.comments, count > 0 {
                Text("\(count)")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            Spacer(minLength: 0)
            if commentsLoading {
                ProgressView()
                    .tint(Sandi.accent3)
                    .scaleEffect(0.7)
                    .frame(width: 30, height: 28)
            } else {
                Button {
                    Haptics.light()
                    Task { await loadComments(showSpinner: true) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("Обновить")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Sandi.accent3)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Sandi.accent3.opacity(0.10)))
                    .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.22), lineWidth: 0.7))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.95))
                .accessibilityLabel("Обновить комментарии")
            }
        }
    }

    private func commentNotice(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Sandi.muted)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
        )
    }

    @ViewBuilder
    private var commentsList: some View {
        if commentsLoading && comments.isEmpty {
            HStack(spacing: 9) {
                ProgressView().tint(Sandi.accent).scaleEffect(0.82)
                Text("Загружаем комментарии…")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                Spacer(minLength: 0)
            }
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.035)))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7)
            )
        } else if let commentsError, comments.isEmpty {
            VStack(spacing: 9) {
                ErrorBanner(text: commentsError)
                SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                    Task { await loadComments(showSpinner: true) }
                }
            }
        } else if comments.isEmpty {
            commentNotice(icon: "bubble.left", text: "Пока нет комментариев — напишите первым.")
        } else {
            if let commentsError, !commentsError.isEmpty {
                ErrorBanner(text: commentsError)
            }
            VStack(spacing: 7) {
                ForEach(comments) { item in
                    ChannelCommentRow(comment: item, token: model.token)
                }
            }
        }
    }

    private var commentComposer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let commentError, !commentError.isEmpty {
                ErrorBanner(text: commentError)
                    .transition(.opacity)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ChannelField(
                    icon: "bubble.left",
                    placeholder: "Комментарий…",
                    text: $commentText,
                    lineLimit: 1...4
                )
                Button {
                    sendComment()
                } label: {
                    HStack(spacing: 6) {
                        if sendingComment {
                            ProgressView().tint(.white).scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 13, weight: .heavy))
                        }
                        Text("Отправить")
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 44)
                    .background {
                        if canSendComment {
                            Capsule().fill(Sandi.accentGradient)
                        } else {
                            Capsule().fill(Color.white.opacity(0.14))
                        }
                    }
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                    .contentShape(Capsule())
                    .opacity(canSendComment ? 1 : 0.6)
                }
                .buttonStyle(PressScaleStyle(scale: 0.95))
                .disabled(!canSendComment)
                .accessibilityLabel("Отправить комментарий")
            }
            HStack(spacing: 6) {
                Text("До 2000 символов")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                Spacer(minLength: 0)
                if !commentText.isEmpty {
                    Text("\(commentText.utf16.count) / \(ChannelNativeLimits.commentTextLimit)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(commentText.utf16.count > 1800 ? Sandi.gold : Sandi.faint)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 4)
        }
        .animation(reduceMotion ? nil : Motion.appear, value: commentError)
    }

    private func joinChannel() {
        guard !joining else { return }
        guard let token = currentToken else {
            commentError = "Нужно войти в аккаунт Sandi"
            Haptics.error()
            return
        }
        joining = true
        commentError = nil
        Haptics.medium()
        Task { @MainActor in
            do {
                try await ChannelNativeAPI.join(channelId: channelId, token: token)
                Haptics.success()
                model.showToast("Вы подписались на канал")
                await model.refreshChats()
                await loadPost(initial: false)
                joining = false
            } catch {
                joining = false
                commentError = channelErrorMessage(error, fallback: "Не удалось подписаться на канал")
                Haptics.error()
            }
        }
    }

    private func sendComment() {
        guard !sendingComment else { return }
        let clean = trimmedCommentText
        guard !clean.isEmpty else {
            commentError = "Напишите комментарий"
            Haptics.error()
            return
        }
        guard clean.utf16.count <= ChannelNativeLimits.commentTextLimit else {
            commentError = "Комментарий — не больше 2000 символов"
            Haptics.error()
            return
        }
        guard !commentsDisabled else {
            commentError = "Комментарии в этом канале выключены"
            Haptics.error()
            return
        }
        guard let token = currentToken else {
            commentError = "Нужно войти в аккаунт Sandi"
            Haptics.error()
            return
        }
        sendingComment = true
        commentError = nil
        Haptics.light()
        Task { @MainActor in
            do {
                try await ChannelNativeAPI.addComment(
                    channelId: channelId,
                    postId: postId,
                    text: clean,
                    token: token
                )
                commentText = ""
                sendingComment = false
                Haptics.success()
                await loadComments(showSpinner: false)
                if let fresh = try? await ChannelNativeAPI.findPost(channelId: channelId, postId: postId, token: token) {
                    if reduceMotion {
                        post = fresh
                    } else {
                        withAnimation(Motion.pop) { post = fresh }
                    }
                }
            } catch {
                sendingComment = false
                commentError = channelErrorMessage(error, fallback: "Не удалось отправить комментарий")
                Haptics.error()
            }
        }
    }

    // MARK: Загрузка

    private func loadPost(initial: Bool) async {
        guard let token = currentToken else {
            loading = false
            if post == nil {
                loadError = "Нужно войти в аккаунт Sandi"
            } else {
                actionError = "Нужно войти в аккаунт Sandi"
            }
            return
        }
        if initial {
            loading = post == nil
            loadError = nil
            notFound = false
            actionError = nil
            reactionError = nil
            commentError = nil
            commentsError = nil
            comments = []
            commentsLoading = true
            editing = false
            editError = nil
            commentText = ""
        } else {
            guard !refreshing else { return }
            refreshing = true
            actionError = nil
            reactionError = nil
            commentError = nil
        }

        // Информация о канале (роль, comments) идёт параллельно; её сбой не должен
        // ломать показ поста — просто не будет админ-кнопок и подсказок.
        let infoTask = Task { try? await ChannelNativeAPI.info(channelId: channelId, token: token) }
        await ChannelNativeAPI.markViewed(channelId: channelId, postIds: [postId], token: token)

        do {
            let found = try await ChannelNativeAPI.findPost(channelId: channelId, postId: postId, token: token)
            let loadedInfo = await infoTask.value
            if let loadedInfo { info = loadedInfo }
            if let found {
                if reduceMotion || post == nil {
                    post = found
                } else {
                    withAnimation(Motion.appear) { post = found }
                }
                notFound = false
                loadError = nil
                loading = false
                await loadComments(showSpinner: initial || comments.isEmpty)
            } else {
                post = nil
                comments = []
                commentsLoading = false
                commentsError = nil
                notFound = true
                loadError = nil
                loading = false
            }
        } catch {
            _ = await infoTask.value
            loading = false
            commentsLoading = false
            if post == nil {
                loadError = channelErrorMessage(error, fallback: "Не удалось загрузить пост")
                notFound = false
            } else {
                actionError = channelErrorMessage(error, fallback: "Не удалось обновить пост")
                if !initial { Haptics.error() }
            }
        }
        refreshing = false
    }

    private func loadComments(showSpinner: Bool) async {
        guard let token = currentToken else { return }
        if showSpinner { commentsLoading = true }
        do {
            let rows = try await ChannelNativeAPI.comments(channelId: channelId, postId: postId, token: token)
            if reduceMotion {
                comments = rows
            } else {
                withAnimation(Motion.appear) { comments = rows }
            }
            commentsError = nil
        } catch {
            commentsError = channelErrorMessage(error, fallback: "Не удалось загрузить комментарии")
        }
        commentsLoading = false
    }
}

// MARK: - 4. Поиск и вступление в каналы

/// Лист «Найти канал»: поиск публичных каналов (`GET /channels/search?q=`, минимум 2 символа,
/// дебаунс) и вступление по ссылке-приглашению (`+код` → `GET /channels/invite/{code}`).
///
/// Использование: `ChannelSearchView().environmentObject(model)` в `.sheet`.
struct ChannelSearchView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var query = ""
    @State private var searchTick = 0
    @State private var results: [ChannelSearchRow] = []
    @State private var searching = false
    @State private var hasSearched = false
    @State private var errorText: String?
    @State private var actionError: String?
    @State private var joiningId: Int64?
    @FocusState private var searchFocused: Bool

    // MARK: Производные

    private var rawQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isInviteInput: Bool { rawQuery.hasPrefix("+") }
    private var inviteCodeInput: String {
        guard isInviteInput else { return "" }
        return String(rawQuery.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var normalizedQuery: String {
        guard rawQuery.hasPrefix("@") else { return rawQuery }
        return String(rawQuery.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var searchTaskKey: String { "\(rawQuery)#\(searchTick)" }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 13) {
                    header
                    searchField
                    searchHint

                    if let errorText, !errorText.isEmpty {
                        VStack(spacing: 9) {
                            ErrorBanner(text: errorText)
                                .transition(.opacity)
                            SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                                searchTick += 1
                            }
                        }
                    }

                    if let actionError, !actionError.isEmpty {
                        ErrorBanner(text: actionError)
                            .transition(.opacity)
                    }

                    resultsArea
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 34)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task(id: searchTaskKey) {
            await runSearch()
        }
        .task {
            // Автофокус после появления шторки (клавиатура не должна дёргать анимацию).
            try? await Task.sleep(nanoseconds: 430_000_000)
            guard !Task.isCancelled else { return }
            searchFocused = true
        }
    }

    // MARK: Шапка и поле

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text("Поиск каналов")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .sandiGlassCapsule()

            Spacer(minLength: 0)

            GlassIconButton(systemName: "xmark", size: 38) {
                Haptics.light()
                dismiss()
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.94), Sandi.bg.opacity(0.74), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Найти канал")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Публичные каналы Sandi — по названию или @ссылке")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(searchFocused ? Sandi.accent3 : Sandi.muted)
            TextField("Название или @ссылка на канал", text: $query)
                .font(.system(size: 15.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    Haptics.light()
                    searchTick += 1
                }
            if searching {
                ProgressView()
                    .tint(Sandi.accent3)
                    .scaleEffect(0.72)
            } else if !query.isEmpty {
                Button {
                    Haptics.light()
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Sandi.faint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.07)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(searchFocused ? Sandi.accent.opacity(0.55) : Color.white.opacity(0.11), lineWidth: 0.9)
        )
    }

    private var searchHint: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Sandi.faint)
                .padding(.top, 1)
            Text("Поиск по публичным каналам: минимум 2 символа. Частный канал можно найти по ссылке-приглашению вида +код — её даёт админ канала.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
    }

    // MARK: Результаты

    @ViewBuilder
    private var resultsArea: some View {
        if results.isEmpty {
            if searching {
                searchingView
            } else if errorText != nil {
                EmptyView()
            } else if rawQuery.isEmpty {
                promptView(
                    icon: "magnifyingglass",
                    title: "Найдите канал",
                    subtitle: "Введите название или @ссылку — минимум 2 символа. Для частного канала введите ссылку-приглашение вида +код."
                )
            } else if isInviteInput {
                if inviteCodeInput.count < ChannelNativeLimits.inviteCodeMinLength {
                    promptView(
                        icon: "link",
                        title: "Введите код приглашения",
                        subtitle: "Ссылка-приглашение выглядит как +код — её даёт админ частного канала."
                    )
                } else {
                    promptView(
                        icon: "magnifyingglass",
                        title: "Проверяем приглашение…",
                        subtitle: "Ищем канал по ссылке-приглашению."
                    )
                }
            } else if normalizedQuery.utf16.count < ChannelNativeLimits.searchMinLength {
                promptView(
                    icon: "character.cursor.ibeam",
                    title: "Ещё пара символов",
                    subtitle: "Введите минимум 2 символа названия или @ссылки, чтобы начать поиск."
                )
            } else if hasSearched {
                promptView(
                    icon: "megaphone",
                    title: "Каналы не найдены",
                    subtitle: "Попробуйте другое название или @ссылку. Частные каналы в поиске не видны — вступить в них можно по ссылке-приглашению."
                )
            } else {
                EmptyView()
            }
        } else {
            resultsList
        }
    }

    private var searchingView: some View {
        VStack(spacing: 11) {
            ProgressView().tint(Sandi.accent)
            Text("Ищем каналы…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 38)
        .padding(.bottom, 30)
    }

    private func promptView(icon: String, title: String, subtitle: String) -> some View {
        EmptyStateView(icon: icon, title: title, subtitle: subtitle)
            .sandiGlassCard(radius: 26)
    }

    private var resultsList: some View {
        VStack(alignment: .leading, spacing: 9) {
            let isInviteResult = results.contains(where: { $0.inviteCode != nil })
            HStack(spacing: 6) {
                Image(systemName: isInviteResult ? "link" : "megaphone.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text(isInviteResult ? "Приглашение в канал" : "Найдено: \(results.count)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                Spacer(minLength: 0)
            }
            .padding(.leading, 3)

            ForEach(results) { row in
                ChannelFoundRow(
                    channel: row.channel,
                    token: model.token,
                    subscribed: isSubscribed(row.channel),
                    inviteOnly: row.inviteCode != nil,
                    joining: joiningId == row.channel.id,
                    actionsDisabled: joiningId != nil,
                    onOpen: { openChannel(row.channel) },
                    onJoin: { join(row) }
                )
            }
        }
    }

    private func isSubscribed(_ channel: ChannelFoundItem) -> Bool {
        model.chats.contains(where: { $0.target.channelID == channel.id })
    }

    // MARK: Поиск

    private func runSearch() async {
        let raw = rawQuery
        errorText = nil
        actionError = nil
        let invite = raw.hasPrefix("+")
        let code = inviteCodeInput
        let q = normalizedQuery

        if invite {
            guard code.count >= ChannelNativeLimits.inviteCodeMinLength else {
                results = []
                hasSearched = false
                searching = false
                return
            }
        } else {
            guard q.utf16.count >= ChannelNativeLimits.searchMinLength else {
                results = []
                hasSearched = false
                searching = false
                return
            }
        }

        searching = true
        do {
            try await Task.sleep(nanoseconds: ChannelNativeLimits.searchDebounceNanos)
        } catch {
            return // отмена: пользователь продолжает печатать
        }
        guard !Task.isCancelled else { return }
        guard let token = model.token, !token.isEmpty else {
            searching = false
            hasSearched = true
            results = []
            errorText = "Нужно войти в аккаунт Sandi"
            return
        }

        do {
            if invite {
                let found: ChannelFoundItem = try await ChannelNativeAPI.inviteInfo(code: code, token: token)
                guard !Task.isCancelled else { return }
                let rows = [ChannelSearchRow(channel: found, inviteCode: code)]
                if reduceMotion {
                    results = rows
                } else {
                    withAnimation(Motion.appear) { results = rows }
                }
            } else {
                let found: [ChannelFoundItem] = try await ChannelNativeAPI.search(q, token: token)
                guard !Task.isCancelled else { return }
                let rows = found.map { ChannelSearchRow(channel: $0, inviteCode: nil) }
                if reduceMotion {
                    results = rows
                } else {
                    withAnimation(Motion.appear) { results = rows }
                }
            }
            searching = false
            hasSearched = true
            errorText = nil
        } catch let apiError as APIError {
            guard !Task.isCancelled else { return }
            searching = false
            hasSearched = true
            results = []
            errorText = apiError.message
        } catch {
            guard !Task.isCancelled else { return }
            searching = false
            hasSearched = true
            results = []
            errorText = "Не удалось выполнить поиск. Проверьте интернет и попробуйте ещё раз."
        }
    }

    // MARK: Открытие и вступление

    private func join(_ row: ChannelSearchRow) {
        guard joiningId == nil else { return }
        guard let token = model.token, !token.isEmpty else {
            actionError = "Нужно войти в аккаунт Sandi"
            Haptics.error()
            return
        }
        actionError = nil
        joiningId = row.channel.id
        Haptics.medium()
        let channel = row.channel
        let inviteCode = row.inviteCode

        Task { @MainActor in
            do {
                if let inviteCode {
                    // Частный канал: вступление только по ссылке-приглашению.
                    let joined: ChannelIDResponse = try await ChannelNativeAPI.joinInvite(code: inviteCode, token: token)
                    _ = joined
                } else {
                    try await ChannelNativeAPI.join(channelId: channel.id, token: token)
                }
                Haptics.success()
                model.showToast("Вы подписались на канал «\(channel.title)»")
                await model.refreshChats()
                joiningId = nil
                openChannel(channel)
            } catch {
                joiningId = nil
                actionError = channelErrorMessage(error, fallback: "Не удалось вступить в канал")
                Haptics.error()
            }
        }
    }

    private func openChannel(_ channel: ChannelFoundItem) {
        let appModel = model
        Haptics.light()
        dismissThen {
            appModel.openChat(ChatTarget(kind: .channel(channel.id), title: channel.title, subtitle: "канал"))
        }
    }

    /// Закрывает лист и выполняет действие после анимации закрытия `.sheet`
    /// (тот же приём, что в `PeerProfileView.dismissThen`).
    private func dismissThen(_ delay: Double = 0.35, _ action: @escaping @MainActor () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                action()
            }
        }
    }
}

/// Карточка найденного канала: аватар, название, @username, подписчики, описание
/// и кнопки «Открыть» / «Вступить».
private struct ChannelFoundRow: View {
    let channel: ChannelFoundItem
    let token: String?
    let subscribed: Bool
    let inviteOnly: Bool
    let joining: Bool
    let actionsDisabled: Bool
    let onOpen: () -> Void
    let onJoin: () -> Void

    /// «Открыть» доступно подписчикам (любой канал) и всем для публичного канала.
    /// Для частного канала по приглашению без подписки — только «Вступить».
    private var showOpen: Bool { subscribed || !inviteOnly }
    private var showJoin: Bool { !subscribed }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                AvatarView(
                    title: channel.title,
                    imageId: AppModel.avatarImageId(channel.avatar),
                    token: token,
                    size: 50,
                    emoji: AppModel.avatarEmoji(channel.avatar) ?? "📢"
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(channel.title)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        if subscribed {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Sandi.success)
                                .accessibilityLabel("Вы подписаны")
                        }
                    }
                    if let username = channelOptionalText(channel.username) {
                        Text("@" + username)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Sandi.accent3)
                            .lineLimit(1)
                    }
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Sandi.muted)
                        Text("\(Fmt.compactCount(channel.subscribers)) \(channelSubscribersWord(channel.subscribers))")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                    }
                    .padding(.top, 1)
                }
                Spacer(minLength: 0)
            }

            if let about = channelOptionalText(channel.about) {
                Text(about)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.text.opacity(0.86))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                if showOpen { openButton }
                if showJoin { joinButton }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
        )
    }

    private var openButton: some View {
        Button {
            Haptics.light()
            onOpen()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.right.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                Text("Открыть")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
            }
            .foregroundStyle(subscribed ? Color.white : Sandi.text)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background {
                if subscribed {
                    Capsule().fill(Sandi.accentGradient)
                } else {
                    Capsule().fill(Color.white.opacity(0.08))
                }
            }
            .overlay(
                Capsule().strokeBorder(
                    subscribed ? Color.white.opacity(0.20) : Color.white.opacity(0.14),
                    lineWidth: 0.8
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .disabled(actionsDisabled)
        .opacity(actionsDisabled ? 0.55 : 1)
    }

    private var joinButton: some View {
        Button {
            Haptics.light()
            onJoin()
        } label: {
            HStack(spacing: 6) {
                if joining {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                }
                Text(joining ? "Вступаем…" : "Вступить")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(Capsule().fill(Sandi.accentGradient))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .disabled(actionsDisabled)
        .opacity(actionsDisabled && !joining ? 0.55 : 1)
    }
}
