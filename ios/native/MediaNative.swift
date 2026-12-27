import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation
import Foundation

// MARK: - Лимиты и разбор текста медиа-сообщений

/// Лимиты сервера Sandi (`POST /media`): фото — 20 МБ, файл — 100 МБ, голосовое — 20 МБ.
private enum NativeMediaLimits {
    static let photoBytes = 20 * 1024 * 1024
    static let fileBytes = 100 * 1024 * 1024
    static let voiceBytes = 20 * 1024 * 1024
    /// Сервер не сохраняет «пустые» голосовые короче 800 байт.
    static let voiceMinBytes = 800
    /// Максимум имени файла (в UTF-16-единицах — так же считает C# на сервере).
    static let maxNameCharacters = 120
}

/// Форматы медиа-сообщений (как в webapp/app.js):
/// - photo/file: `"<mediaId>|<имя файла>"`;
/// - voice: `"<mediaId>|<секунды>"`;
/// - sticker: `"<эмодзи>"`.
private enum NativeMediaText {
    static func split(_ text: String, maxParts: Int = 2) -> [String] {
        text.split(separator: "|", maxSplits: max(0, maxParts - 1), omittingEmptySubsequences: false).map(String.init)
    }

    static func mediaID(_ text: String) -> String {
        split(text, maxParts: 2).first ?? ""
    }

    static func fileName(_ text: String, fallback: String = "Файл") -> String {
        let parts = split(text, maxParts: 2)
        let raw = parts.count > 1 ? parts[1] : ""
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? fallback : name
    }

    static func voiceSeconds(_ text: String) -> Int {
        let parts = split(text, maxParts: 2)
        guard parts.count > 1 else { return 0 }
        let raw = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        return max(0, Int(raw) ?? 0)
    }

    /// «0:07» — компактная длительность в пузыре голосового.
    static func shortClock(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let minutes = total / 60
        let secs = total % 60
        return "\(minutes):" + (secs < 10 ? "0\(secs)" : "\(secs)")
    }

    /// «00:07» — таймер записи.
    static func timerClock(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let minutes = min(99, total / 60)
        let secs = total % 60
        let mm = minutes < 10 ? "0\(minutes)" : "\(minutes)"
        return mm + ":" + (secs < 10 ? "0\(secs)" : "\(secs)")
    }
}

// MARK: - Загрузка сырых данных на /media (private)

/// Загружает файл на `POST {server}/media?kind=...` сырым телом (не multipart).
/// Заголовки и формат ответа — как у приложении: `Authorization`, `ngrok-skip-browser-warning`,
/// `Content-Type`, `X-File-Name: <urlencoded>`, `X-File-Type: <mime>`; ответ `{ "id": "<hex>" }`.
private enum NativeMediaUploader {
    private struct UploadReply: Decodable {
        let id: String
    }

    private static let headerNameAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Убирает `|` (разделитель формата сообщения), переводы строк и путь; режет до 120 символов.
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
        if name.utf16.count > NativeMediaLimits.maxNameCharacters {
            var cut = ""
            for character in name {
                let candidate = cut + String(character)
                if candidate.utf16.count > NativeMediaLimits.maxNameCharacters { break }
                cut = candidate
            }
            name = cut.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name.isEmpty ? fallback : name
    }

    static func cleanMime(_ raw: String, fallback: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 120, !value.contains("\r"), !value.contains("\n") else { return fallback }
        if value.range(of: "^[a-zA-Z0-9!#$&^_.+-]+/[a-zA-Z0-9!#$&^_.+-]+$", options: .regularExpression) == nil {
            return fallback
        }
        return value
    }

    static func upload(data: Data, kind: String, filename: String, mime: String, token: String) async throws -> String {
        let limit: Int
        let limitMessage: String
        switch kind {
        case "photo":
            limit = NativeMediaLimits.photoBytes
            limitMessage = "Фото больше 20 МБ"
        case "voice":
            limit = NativeMediaLimits.voiceBytes
            limitMessage = "Голосовое больше 20 МБ"
        default:
            limit = NativeMediaLimits.fileBytes
            limitMessage = "Файл больше 100 МБ"
        }

        guard !data.isEmpty else {
            if kind == "voice" {
                throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Попробуйте ещё раз.", status: 400)
            }
            throw APIError(message: "Пустой файл", status: 400)
        }
        guard data.count <= limit else {
            throw APIError(message: limitMessage, status: 413)
        }
        if kind == "voice", data.count < NativeMediaLimits.voiceMinBytes {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Проверьте разрешение на микрофон и попробуйте снова.", status: 400)
        }

        let fallbackName: String
        let fallbackMime: String
        switch kind {
        case "photo":
            fallbackName = "photo.jpg"
            fallbackMime = "image/jpeg"
        case "voice":
            fallbackName = "voice.wav"
            fallbackMime = "audio/wav"
        default:
            fallbackName = "файл"
            fallbackMime = "application/octet-stream"
        }
        let safeName = cleanFileName(filename, fallback: fallbackName)
        let safeMime = cleanMime(mime, fallback: fallbackMime)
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

// MARK: - AppModel: отправка фото, файлов, голосовых и стикеров

extension AppModel {
    /// Фото: загрузка `POST /media?kind=photo` → сообщение `"<id>|<имя>"`, `kind: "photo"`.
    @MainActor
    func sendNativePhoto(data: Data, filename: String, mime: String, to target: ChatTarget) async throws -> ChatMessage {
        try nativeEnsureWritable(target)
        guard let token = nativeToken() else { throw APIError(message: "Нужно войти", status: 401) }
        let cleanName = NativeMediaUploader.cleanFileName(filename, fallback: "photo.jpg")
        let safeMime = NativeMediaUploader.cleanMime(mime, fallback: "image/jpeg")
        guard !data.isEmpty else { throw APIError(message: "Пустое фото — выберите другой файл", status: 400) }
        guard data.count <= NativeMediaLimits.photoBytes else { throw APIError(message: "Фото больше 20 МБ", status: 413) }
        let mediaID = try await NativeMediaUploader.upload(data: data, kind: "photo", filename: cleanName, mime: safeMime, token: token)
        return try await nativePostMessage(text: mediaID + "|" + cleanName, kind: "photo", token: token, target: target)
    }

    /// Файл: загрузка `POST /media?kind=file` → сообщение `"<id>|<имя>"`, `kind: "file"`.
    @MainActor
    func sendNativeFile(data: Data, filename: String, mime: String, to target: ChatTarget) async throws -> ChatMessage {
        try nativeEnsureWritable(target)
        guard let token = nativeToken() else { throw APIError(message: "Нужно войти", status: 401) }
        let cleanName = NativeMediaUploader.cleanFileName(filename, fallback: "файл")
        let safeMime = NativeMediaUploader.cleanMime(mime, fallback: "application/octet-stream")
        guard !data.isEmpty else { throw APIError(message: "Пустой файл", status: 400) }
        guard data.count <= NativeMediaLimits.fileBytes else { throw APIError(message: "Файл больше 100 МБ", status: 413) }
        let mediaID = try await NativeMediaUploader.upload(data: data, kind: "file", filename: cleanName, mime: safeMime, token: token)
        return try await nativePostMessage(text: mediaID + "|" + cleanName, kind: "file", token: token, target: target)
    }

    /// Голосовое: WAV 16 кГц загружается как `kind=voice` → сообщение `"<id>|<секунды>"`, `kind: "voice"`.
    @MainActor
    func sendNativeVoice(fileURL: URL, seconds: Int, to target: ChatTarget) async throws -> ChatMessage {
        try nativeEnsureWritable(target)
        guard let token = nativeToken() else { throw APIError(message: "Нужно войти", status: 401) }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw APIError(message: "Запись голосового не найдена — попробуйте записать ещё раз", status: 404)
        }
        guard seconds >= 1 else {
            throw APIError(message: "Слишком короткое голосовое сообщение", status: 400)
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileSize = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        guard fileSize > 0 else {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Попробуйте ещё раз.", status: 400)
        }
        guard fileSize <= NativeMediaLimits.voiceBytes else {
            throw APIError(message: "Голосовое больше 20 МБ", status: 413)
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw APIError(message: "Не удалось прочитать запись голосового", status: nil)
        }
        guard data.count >= NativeMediaLimits.voiceMinBytes else {
            throw APIError(message: "Запись получилась пустой — микрофон не передал звук. Проверьте разрешение на микрофон и попробуйте снова.", status: 400)
        }
        let safeSeconds = max(1, min(seconds, 9999))
        let cleanName = NativeMediaUploader.cleanFileName(fileURL.lastPathComponent, fallback: "voice.wav")
        let mediaID = try await NativeMediaUploader.upload(data: data, kind: "voice", filename: cleanName, mime: "audio/wav", token: token)
        return try await nativePostMessage(text: mediaID + "|" + String(safeSeconds), kind: "voice", token: token, target: target)
    }

    /// Стикер: без загрузки — `kind: "sticker"`, текст — сам эмодзи (сервер принимает до 16 UTF-16-единиц).
    @MainActor
    func sendNativeSticker(_ emoji: String, to target: ChatTarget) async throws -> ChatMessage {
        try nativeEnsureWritable(target)
        guard let token = nativeToken() else { throw APIError(message: "Нужно войти", status: 401) }
        let value = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw APIError(message: "Пустой стикер", status: 400) }
        guard value.utf16.count <= 16 else { throw APIError(message: "Слишком длинный стикер", status: 400) }
        return try await nativePostMessage(text: value, kind: "sticker", token: token, target: target)
    }

    // MARK: Приватные хелперы

    @MainActor
    private func nativeToken() -> String? {
        guard let token, !token.isEmpty else { return nil }
        return token
    }

    @MainActor
    private func nativeEnsureWritable(_ target: ChatTarget) throws {
        if case .channel = target.kind {
            throw APIError(message: "Публикация в канале — через «Написать пост»", status: nil)
        }
    }

    /// Отправляет сообщение в личку (`POST /messages`, `MsgItem`) или группу
    /// (`POST /groups/{id}/messages`, `GroupMsgItem`), маппит в `ChatMessage` и поднимает чат в списке.
    @MainActor
    private func nativePostMessage(text: String, kind: String, token: String, target: ChatTarget) async throws -> ChatMessage {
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
            // touchChat сам строит превью по kind («Вы: 📷 Фото», «📎 Файл», «Голосовое», «Стикер»).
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

// MARK: - Аудиосессия (запись и воспроизведение голосовых)

/// Одна точка управления `AVAudioSession`: запись и воспроизведение не перебивают друг друга.
/// - запись: `.playAndRecord` + `.defaultToSpeaker`, `setActive(true)`;
/// - воспроизведение: `.playback` + `.spokenAudio`, `setActive(true)`;
/// - перед стартом записи все плееры ставятся на паузу (уведомление), чтобы не писать свой же звук;
/// - сессия выключается только когда нет ни записи, ни активных плееров.
private enum NativeAudioSessionCoordinator {
    static let willStartRecording = Notification.Name("sandi.native.media.willStartRecording")

    private static var recording = false
    private static var playbackCount = 0

    static func beginPlayback() -> Bool {
        // Во время записи категорию не трогаем — иначе можно прервать запись.
        guard !recording else { return false }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
            try session.setActive(true)
            playbackCount += 1
            return true
        } catch {
            return false
        }
    }

    static func endPlayback() {
        playbackCount = max(0, playbackCount - 1)
        guard playbackCount == 0, !recording else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    static func beginRecording() -> Bool {
        recording = true
        // Ставим играющие голосовые на паузу до смены категории.
        NotificationCenter.default.post(name: willStartRecording, object: nil)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            return true
        } catch {
            // Сессию могли не отпустить прошлые гудки/плеер/keep-alive или прервать — пробуем ещё раз,
            // предварительно деактивировав её.
            try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            do {
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                try session.setActive(true)
                return true
            } catch {
                recording = false
                return false
            }
        }
    }

    static func endRecording() {
        recording = false
        guard playbackCount == 0 else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

// MARK: - Кэш скачанных голосовых

private enum NativeAudioCache {
    private static let cache = NSCache<NSString, NSData>()

    static func data(for id: String) -> Data? {
        guard let nsData = cache.object(forKey: id as NSString) else { return nil }
        return nsData as Data
    }

    static func store(_ data: Data, for id: String) {
        cache.setObject(data as NSData, forKey: id as NSString)
    }
}

// MARK: - Плеер голосового (private)

/// Скачивает `GET /media/{id}` с Bearer, играет через `AVAudioPlayer`, обновляет прогресс/время.
/// Прогресс и таймер сбрасываются по окончании; ошибка загрузки/декодирования → `failed`.
private final class VoicePlayerModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isLoading = false
    @Published private(set) var isPlaying = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var failed = false

    private let mediaID: String
    private let token: String?
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var loadTask: Task<Void, Never>?
    private var recordingObserver: NSObjectProtocol?
    private var sessionHeld = false
    private var loadGeneration = 0

    init(mediaID: String, token: String?) {
        self.mediaID = mediaID
        self.token = token
        super.init()
        recordingObserver = NotificationCenter.default.addObserver(
            forName: NativeAudioSessionCoordinator.willStartRecording,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pauseForRecording()
        }
    }

    deinit {
        if let recordingObserver {
            NotificationCenter.default.removeObserver(recordingObserver)
        }
        loadTask?.cancel()
        timer?.invalidate()
        player?.stop()
        if sessionHeld {
            sessionHeld = false
            if Thread.isMainThread {
                NativeAudioSessionCoordinator.endPlayback()
            } else {
                DispatchQueue.main.async {
                    NativeAudioSessionCoordinator.endPlayback()
                }
            }
        }
    }

    // MARK: Управление

    func toggle() {
        // Уже есть загруженный плеер: play/pause (с продолжением с текущей позиции).
        if let player {
            if player.isPlaying {
                player.pause()
                isPlaying = false
                stopTimer()
                releaseSession()
                return
            }
            // Переактивируем сессию с нуля: после паузы/прерывания категория могла сброситься.
            releaseSession()
            guard acquireSession() else {
                failed = true
                Haptics.error()
                return
            }
            let duration = player.duration
            if duration > 0, player.currentTime >= max(0, duration - 0.05) {
                player.currentTime = 0
            }
            if player.play() {
                isPlaying = true
                currentTime = player.currentTime
                startTimer()
                Haptics.light()
            } else {
                releaseSession()
                failed = true
                Haptics.error()
            }
            return
        }

        guard !isLoading else { return }
        isLoading = true
        failed = false
        loadGeneration += 1
        let generation = loadGeneration
        loadTask?.cancel()
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let data = await self.downloadData()
            guard !Task.isCancelled, self.loadGeneration == generation else { return }
            guard let data else {
                self.isLoading = false
                self.failed = true
                Haptics.error()
                return
            }
            do {
                let newPlayer = try AVAudioPlayer(data: data)
                newPlayer.delegate = self
                _ = newPlayer.prepareToPlay()
                self.player = newPlayer
                guard self.acquireSession() else {
                    self.player = nil
                    self.isLoading = false
                    self.failed = true
                    Haptics.error()
                    return
                }
                self.isLoading = false
                guard newPlayer.play() else {
                    self.releaseSession()
                    self.player = nil
                    self.failed = true
                    Haptics.error()
                    return
                }
                self.isPlaying = true
                self.progress = 0
                self.currentTime = 0
                self.startTimer()
                Haptics.light()
            } catch {
                self.isLoading = false
                self.failed = true
                Haptics.error()
            }
        }
    }

    /// Полный сброс: остановить загрузку/проигрывание, вернуть сессию.
    func stopPlayback() {
        loadGeneration += 1
        loadTask?.cancel()
        loadTask = nil
        stopTimer()
        player?.stop()
        player = nil
        isPlaying = false
        isLoading = false
        progress = 0
        currentTime = 0
        failed = false
        releaseSession()
    }

    /// Началась запись голосового — ставим воспроизведение на паузу (позиция сохраняется).
    private func pauseForRecording() {
        guard let player, player.isPlaying else { return }
        player.pause()
        isPlaying = false
        stopTimer()
        releaseSession()
    }

    // MARK: Сессия

    private func acquireSession() -> Bool {
        if sessionHeld { return true }
        guard NativeAudioSessionCoordinator.beginPlayback() else { return false }
        sessionHeld = true
        return true
    }

    private func releaseSession() {
        guard sessionHeld else { return }
        sessionHeld = false
        NativeAudioSessionCoordinator.endPlayback()
    }

    // MARK: Загрузка

    private func downloadData() async -> Data? {
        let id = mediaID
        guard !id.isEmpty else { return nil }
        if let cached = NativeAudioCache.data(for: id) { return cached }
        guard let url = URL(string: SandiConfig.server + "/media/" + id) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 40
        if let token, !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        request.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else {
                return nil
            }
            NativeAudioCache.store(data, for: id)
            return data
        } catch {
            return nil
        }
    }

    // MARK: Таймер и прогресс

    private func startTimer() {
        stopTimer()
        let newTimer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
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
        guard let player else {
            stopTimer()
            isPlaying = false
            return
        }
        let duration = player.duration
        if duration > 0 {
            progress = min(1, max(0, player.currentTime / duration))
        }
        currentTime = player.currentTime
        if !player.isPlaying {
            // Конец или системная пауза (например, звонок): прибираемся, позицию не теряем.
            stopTimer()
            isPlaying = false
            if duration > 0, player.currentTime >= max(0, duration - 0.1) {
                progress = 0
                currentTime = 0
                player.currentTime = 0
            }
            releaseSession()
        }
    }

    // MARK: AVAudioPlayerDelegate

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self, weak player] in
            guard let self, let player, self.player === player else { return }
            self.stopTimer()
            self.isPlaying = false
            self.progress = 0
            self.currentTime = 0
            player.currentTime = 0
            self.releaseSession()
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        DispatchQueue.main.async { [weak self, weak player] in
            guard let self, let player, self.player === player else { return }
            self.stopTimer()
            self.isPlaying = false
            self.progress = 0
            self.currentTime = 0
            self.player = nil
            self.failed = true
            self.releaseSession()
            Haptics.error()
        }
    }
}

// MARK: - Нативное отображение медиа-сообщений

/// Содержимое медиа-сообщения для переписки (вместо заглушек «открыть»):
/// фото, файл, голосовое, стикер; видео/кружок и неизвестные типы — карточка с переходом в веб.
struct NativeMediaContent: View {
    let kind: String
    let text: String
    let mine: Bool
    let token: String?
    var onOpenWeb: () -> Void = {}

    var body: some View {
        content
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case "photo":
            NativePhotoBubble(text: text, mine: mine, token: token, onOpenWeb: onOpenWeb)
        case "file":
            NativeFileBubble(text: text, mine: mine, onOpenWeb: onOpenWeb)
        case "voice":
            NativeVoiceBubble(text: text, mine: mine, token: token, onOpenWeb: onOpenWeb)
        case "sticker":
            NativeStickerBubble(text: text)
        case "video":
            NativeWebFallbackCard(icon: "video.fill", title: "Видео", subtitle: "Видео — откройте в приложении", mine: mine, onOpenWeb: onOpenWeb)
        case "circle":
            NativeWebFallbackCard(icon: "video.circle.fill", title: "Кружок", subtitle: "Кружок — откройте в приложении", mine: mine, onOpenWeb: onOpenWeb)
        default:
            NativeWebFallbackCard(icon: "square.dashed", title: previewText(kind: kind, text: text), subtitle: "Откройте в приложении", mine: mine, onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - Фото

private struct NativePhotoBubble: View {
    let text: String
    let mine: Bool
    let token: String?
    let onOpenWeb: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var mediaURL: URL? {
        let id = NativeMediaText.mediaID(text)
        guard !id.isEmpty else { return nil }
        return URL(string: SandiConfig.server + "/media/" + id)
    }

    var body: some View {
        Group {
            if let url = mediaURL {
                photo(url: url)
            } else {
                NativeWebFallbackCard(icon: "photo.fill", title: "Фото", subtitle: "Фото — откройте в приложении", mine: mine, onOpenWeb: onOpenWeb)
            }
        }
    }

    private func photo(url: URL) -> some View {
        AuthImage(url: url, token: token ?? "") {
            photoPlaceholder
        }
        .frame(width: 230, height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(mine ? Color.white.opacity(0.22) : Color.white.opacity(0.10), lineWidth: 0.8)
        )
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            Haptics.light()
            onOpenWeb()
        }
        .opacity(appeared ? 1 : 0)
        .scaleEffect(appeared ? 1 : 0.96, anchor: mine ? .bottomTrailing : .bottomLeading)
        .onAppear { reveal() }
        .accessibilityLabel("Фото")
    }

    private var photoPlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: [Color.white.opacity(0.11), Color.white.opacity(0.04), Sandi.bg2.opacity(0.7)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 7) {
                Image(systemName: "photo.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(mine ? Color.white.opacity(0.85) : Sandi.muted)
                Text("Фото")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(mine ? Color.white.opacity(0.72) : Sandi.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reveal() {
        guard !appeared else { return }
        if reduceMotion {
            appeared = true
        } else {
            withAnimation(.easeOut(duration: 0.24)) { appeared = true }
        }
    }
}

// MARK: - Файл

private struct NativeFileBubble: View {
    let text: String
    let mine: Bool
    let onOpenWeb: () -> Void

    private var name: String { NativeMediaText.fileName(text, fallback: "Файл") }

    var body: some View {
        Button {
            Haptics.light()
            onOpenWeb()
        } label: {
            HStack(spacing: 10) {
                fileIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(mine ? Color.white : Sandi.text)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                    Text("Файл")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(mine ? Color.white.opacity(0.72) : Sandi.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(mine ? Color.white.opacity(0.6) : Sandi.faint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: 280, alignment: .leading)
            .background { bubbleBackground }
            .overlay { bubbleStroke }
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .accessibilityLabel("Файл \(name). Открыть")
    }

    private var fileIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(mine ? Color.white.opacity(0.20) : Sandi.accent.opacity(0.18))
            Image(systemName: "doc.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(mine ? Color.white : Sandi.accent3)
        }
        .frame(width: 38, height: 38)
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.white.opacity(mine ? 0.22 : 0.10), lineWidth: 0.7)
        )
    }

    @ViewBuilder
    private var bubbleBackground: some View {
        if mine {
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Sandi.bubbleOut)
        } else {
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Color.white.opacity(0.082))
        }
    }

    private var bubbleStroke: some View {
        RoundedRectangle(cornerRadius: 17, style: .continuous)
            .strokeBorder(mine ? Color.white.opacity(0.18) : Color.white.opacity(0.09), lineWidth: 0.7)
    }
}

// MARK: - Голосовое

private struct NativeVoiceBubble: View {
    let text: String
    let mine: Bool
    let token: String?
    let onOpenWeb: () -> Void

    @StateObject private var voice: VoicePlayerModel

    init(text: String, mine: Bool, token: String?, onOpenWeb: @escaping () -> Void) {
        self.text = text
        self.mine = mine
        self.token = token
        self.onOpenWeb = onOpenWeb
        _voice = StateObject(wrappedValue: VoicePlayerModel(mediaID: NativeMediaText.mediaID(text), token: token))
    }

    private var mediaID: String { NativeMediaText.mediaID(text) }
    private var seconds: Int { NativeMediaText.voiceSeconds(text) }

    var body: some View {
        Group {
            if mediaID.isEmpty || voice.failed {
                failedRow
            } else {
                playerRow
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background {
            if mine {
                RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Sandi.bubbleOut)
            } else {
                RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Color.white.opacity(0.082))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(mine ? Color.white.opacity(0.18) : Color.white.opacity(0.09), lineWidth: 0.7)
        )
        .sandiShadow(0.28)
        .onDisappear { voice.stopPlayback() }
    }

    // MARK: Плеер

    private var playerRow: some View {
        HStack(spacing: 10) {
            playButton
            VStack(alignment: .leading, spacing: 6) {
                progressBar
                HStack(spacing: 5) {
                    Text(timeLabel)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(mine ? Color.white.opacity(0.82) : Sandi.muted)
                    Spacer(minLength: 0)
                    Image(systemName: "waveform")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(mine ? Color.white.opacity(voice.isPlaying ? 0.78 : 0.45) : Sandi.faint)
                }
            }
            .frame(width: 126, alignment: .leading)
        }
    }

    private var playButton: some View {
        Button {
            Haptics.light()
            voice.toggle()
        } label: {
            ZStack {
                Circle().fill(mine ? Color.white.opacity(0.22) : Sandi.accent.opacity(0.20))
                if voice.isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(mine ? Color.white : Sandi.accent3)
                        .scaleEffect(0.62)
                } else {
                    Image(systemName: voice.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(mine ? Color.white : Sandi.accent3)
                        .offset(x: voice.isPlaying ? 0 : 1)
                }
            }
            .frame(width: 38, height: 38)
            .overlay(Circle().strokeBorder(Color.white.opacity(mine ? 0.26 : 0.12), lineWidth: 0.7))
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
        .disabled(voice.isLoading)
        .accessibilityLabel(voice.isPlaying ? "Пауза" : "Воспроизвести голосовое")
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(mine ? Color.white.opacity(0.24) : Color.white.opacity(0.12))
                Capsule()
                    .fill(mine ? Color.white : Sandi.accent3)
                    .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, voice.progress)))))
            }
        }
        .frame(height: 4)
        .animation(.linear(duration: 0.08), value: voice.progress)
    }

    private var timeLabel: String {
        if voice.isPlaying || voice.currentTime > 0.05 {
            return NativeMediaText.shortClock(Int(voice.currentTime.rounded(.down)))
        }
        return NativeMediaText.shortClock(seconds)
    }

    // MARK: Ошибка загрузки/проигрывания

    private var failedRow: some View {
        Button {
            Haptics.light()
            onOpenWeb()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(mine ? Color.white : Sandi.accent3)
                Text("Голосовое недоступно")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(mine ? Color.white : Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Image(systemName: "safari")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(mine ? Color.white.opacity(0.72) : Sandi.accent3)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .accessibilityLabel("Голосовое сообщение. Открыть")
    }
}

// MARK: - Стикер

private struct NativeStickerBubble: View {
    let text: String

    private var value: String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "🙂" : trimmed
    }

    var body: some View {
        Text(value)
            .font(.system(size: 64))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .shadow(color: Color.black.opacity(0.32), radius: 8, x: 0, y: 5)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .accessibilityLabel("Стикер \(value)")
    }
}

// MARK: - Карточка-заглушка для видео/кружка/неизвестных типов

private struct NativeWebFallbackCard: View {
    let icon: String
    let title: String
    let subtitle: String
    let mine: Bool
    let onOpenWeb: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            onOpenWeb()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(mine ? Color.white.opacity(0.20) : Sandi.accent3.opacity(0.16))
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(mine ? Color.white : Sandi.accent3)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(mine ? Color.white : Sandi.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(mine ? Color.white.opacity(0.72) : Sandi.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "safari")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(mine ? Color.white.opacity(0.7) : Sandi.accent3)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: 280, alignment: .leading)
            .background {
                if mine {
                    RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Sandi.bubbleOut)
                } else {
                    RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Color.white.opacity(0.082))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(mine ? Color.white.opacity(0.18) : Color.white.opacity(0.09), lineWidth: 0.7)
            )
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
    }
}

// MARK: - Выбор фото (PHPicker)

/// Нативный выбор одного фото из галереи: `PHPickerConfiguration(photoLibrary: .shared())`,
/// filter `.images`, selectionLimit 1, `.current`; UIImage → JPEG 0.85 → `onPicked(data, "photo.jpg", "image/jpeg")`.
struct NativePhotoPicker: UIViewControllerRepresentable {
    var onPicked: (Data, String, String) -> Void
    var onCancel: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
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
        var parent: NativePhotoPicker

        init(_ parent: NativePhotoPicker) {
            self.parent = parent
        }

        nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            Task { @MainActor in
                picker.dismiss(animated: true)
                guard let provider = results.first?.itemProvider else {
                    self.parent.onCancel()
                    return
                }
                let onPicked = self.parent.onPicked
                let onCancel = self.parent.onCancel
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    let image = object as? UIImage
                    let data = image?.jpegData(compressionQuality: 0.85)
                    Task { @MainActor in
                        if let data {
                            onPicked(data, "photo.jpg", "image/jpeg")
                        } else {
                            onCancel()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Выбор файла (UIDocumentPicker)

/// Нативный выбор одного файла (копия, `asCopy: true`): читает `Data(contentsOf:)` до 100 МБ,
/// имя — `lastPathComponent`, MIME — `UTType(filenameExtension:)?.preferredMIMEType`.
/// `onError` необязателен: если не задан, ошибка чтения/размера приводит к `onCancel()`.
struct NativeFilePicker: UIViewControllerRepresentable {
    var onPicked: (Data, String, String) -> Void
    var onCancel: () -> Void = {}
    var onError: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        context.coordinator.parent = self
    }

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: NativeFilePicker

        init(_ parent: NativeFilePicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                parent.onCancel()
                return
            }
            controller.dismiss(animated: true)

            let name = url.lastPathComponent
            let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            let onPicked = parent.onPicked
            let onCancel = parent.onCancel
            let onError = parent.onError
            let fail: (String) -> Void = { message in
                DispatchQueue.main.async {
                    if let onError {
                        onError(message)
                    } else {
                        onCancel()
                    }
                }
            }

            DispatchQueue.global(qos: .userInitiated).async {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                if size > NativeMediaLimits.fileBytes {
                    fail("Файл больше 100 МБ")
                    return
                }
                let data: Data
                do {
                    data = try Data(contentsOf: url)
                } catch {
                    fail("Не удалось прочитать файл")
                    return
                }
                if data.isEmpty {
                    fail("Файл пустой")
                    return
                }
                if data.count > NativeMediaLimits.fileBytes {
                    fail("Файл больше 100 МБ")
                    return
                }
                DispatchQueue.main.async {
                    onPicked(data, name, mime)
                }
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            controller.dismiss(animated: true)
            parent.onCancel()
        }
    }
}

// MARK: - Запись голосового сообщения

/// Лист записи голосового: запись стартует автоматически, WAV 16 кГц / моно / 16 бит
/// (`voice-<uuid>.wav` в temporaryDirectory). «Отправить» активна после 1 секунды и
/// останавливает запись, отдавая `(url, seconds)`; «Отмена»/свайп удаляют файл.
struct VoiceRecorderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var onSend: (URL, Int) -> Void

    @State private var isStarting = true
    @State private var isRecording = false
    @State private var elapsed: TimeInterval = 0
    @State private var errorText: String?
    @State private var recorder: AVAudioRecorder?
    @State private var fileURL: URL?
    @State private var handedOff = false
    @State private var closed = false
    @State private var didAttemptStart = false
    @State private var sessionActive = false
    @State private var pulse = false

    private var canSend: Bool {
        isRecording && elapsed >= 1.0
    }

    /// Лист в «мёртвом» состоянии: не идёт подготовка, не идёт запись, ошибки нет
    /// (так выглядел экран, если SwiftUI переиспользовал состояние после отмены).
    private var isDead: Bool {
        !isStarting && !isRecording && errorText == nil && !handedOff
    }

    private var deadMessage: String {
        "Запись не запустилась. Нажмите «Повторить»; если не поможет — проверьте Настройки → Sandi → Микрофон и закройте другие приложения с микрофоном."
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
                } else if isDead {
                    Spacer(minLength: 8)
                    errorContent(deadMessage)
                    Spacer(minLength: 8)
                } else {
                    Spacer(minLength: 8)
                    recorderContent
                    Spacer(minLength: 8)
                    footer
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task {
            resetForAppearance()
            await startRecording()
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.05).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .onDisappear {
            cleanup()
        }
    }

    // MARK: UI

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.20))
                Image(systemName: "mic.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text("Голосовое сообщение")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Запись с микрофона")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }

    private var recorderContent: some View {
        VStack(spacing: 10) {
            indicator
            Text(NativeMediaText.timerClock(Int(elapsed.rounded(.down))))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Sandi.text)
                .contentTransition(.numericText())
                .animation(.linear(duration: 0.1), value: Int(elapsed.rounded(.down)))
            Text(statusHint)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 290)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
        )
    }

    private var indicator: some View {
        ZStack {
            if isRecording {
                Circle()
                    .fill(Sandi.danger.opacity(0.22))
                    .frame(width: 34, height: 34)
                    .scaleEffect(pulse ? 1.35 : 0.8)
                    .opacity(pulse ? 0.0 : 0.9)
                Circle()
                    .fill(Sandi.danger)
                    .frame(width: 12, height: 12)
                    .shadow(color: Sandi.danger.opacity(0.6), radius: 8)
            } else if isStarting {
                ProgressView()
                    .tint(Sandi.accent3)
                    .scaleEffect(0.85)
            } else {
                Image(systemName: "waveform")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
            }
        }
        .frame(width: 44, height: 44)
    }

    private var statusHint: String {
        if isStarting {
            return "Подготовка микрофона…"
        }
        if isRecording {
            return canSend
                ? "Идёт запись. Нажмите «Стоп и отправить» — запись остановится и отправится."
                : "Идёт запись… Отправка станет доступна после первой секунды."
        }
        return ""
    }

    private var footer: some View {
        HStack(spacing: 10) {
            SoftButton(title: "Отмена", systemImage: "xmark") {
                cancelRecording()
            }
            .frame(width: 120)
            PrimaryButton(title: "Стоп и отправить", systemImage: "paperplane.fill", enabled: canSend) {
                finishAndSend()
            }
        }
    }

    private func errorContent(_ message: String) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(Sandi.danger.opacity(0.16)).frame(width: 54, height: 54)
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Sandi.danger)
            }
            Text("Не удалось записать голосовое")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text(message)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                retryRecording()
            }
            .frame(maxWidth: 240)
            if message.contains("Настройк") {
                SoftButton(title: "Открыть Настройки", systemImage: "gear") {
                    openSystemSettings()
                }
                .frame(maxWidth: 240)
            }
            PrimaryButton(title: "Закрыть", systemImage: "xmark") {
                closeAfterError()
            }
            .frame(maxWidth: 220)
            .padding(.top, 2)
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: Запись

    /// Сброс состояния при появлении листа: SwiftUI может переиспользовать @State между
    /// показами, и тогда старый `closed`/`didAttemptStart` не даёт записи начаться.
    private func resetForAppearance() {
        if let rec = recorder, rec.isRecording { rec.stop() }
        recorder = nil
        closed = false
        didAttemptStart = false
        handedOff = false
        errorText = nil
        elapsed = 0
        isStarting = true
        isRecording = false
        sessionActive = false
        fileURL = nil
    }

    /// Ручной повтор из ошибки/«мёртвого» состояния.
    private func retryRecording() {
        if let rec = recorder, rec.isRecording { rec.stop() }
        recorder = nil
        endSession()
        closed = false
        didAttemptStart = false
        handedOff = false
        errorText = nil
        elapsed = 0
        isStarting = true
        isRecording = false
        sessionActive = false
        Task { await startRecording() }
    }

    /// Запрос доступа к микрофону с таймаутом: если системный запрос почему-то не показывается,
    /// не висим вечно в «Подготовке микрофона…», а показываем ошибку и кнопку «Открыть Настройки».
    private func requestMicPermission() async -> Bool {
        await withTaskGroup(of: Bool?.self) { group in
            group.addTask { await AVAudioApplication.requestRecordPermission() }
            group.addTask {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? false
        }
    }

    private func startRecording() async {
        guard !didAttemptStart, !closed else { return }
        didAttemptStart = true
        isStarting = true
        errorText = nil

        // Сначала смотрим статус: если доступ уже запрещён, не ждём системный запрос,
        // а сразу показываем понятную ошибку с кнопкой «Открыть Настройки».
        let micStatus = AVAudioApplication.shared.recordPermission
        if micStatus == .denied {
            fail("Микрофон запрещён. Включите доступ: Настройки → Sandi → Микрофон, затем вернитесь и попробуйте снова.")
            return
        }
        let granted: Bool
        if micStatus == .granted {
            granted = true
        } else {
            granted = await requestMicPermission()
        }
        guard !closed, !Task.isCancelled else { return }
        guard granted else {
            fail("Микрофон недоступен. Разрешите доступ в Настройках → Sandi → Микрофон и попробуйте снова.")
            return
        }
        // Гудки/рингтон (CallTonePlayer) могли держать аудиосессию — отпускаем её перед записью.
        CallTonePlayer.shared.stop()
        guard NativeAudioSessionCoordinator.beginRecording() else {
            fail("Не удалось включить микрофон. Проверьте, что он не занят другим приложением, и попробуйте ещё раз.")
            return
        }
        sessionActive = true

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        do {
            let rec = try AVAudioRecorder(url: url, settings: settings)
            _ = rec.prepareToRecord()
            guard rec.record() else {
                try? FileManager.default.removeItem(at: url)
                fail("Не удалось начать запись. Проверьте, что микрофон доступен, и попробуйте ещё раз.")
                return
            }
            recorder = rec
            fileURL = url
            elapsed = 0
            isRecording = true
            isStarting = false
            Haptics.medium()

            // Таймер: берём реальную длительность записи у AVAudioRecorder, а не время по часам.
            while !Task.isCancelled, rec.isRecording {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard !Task.isCancelled else { break }
                guard rec.isRecording else { break }
                elapsed = rec.currentTime
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            fail("Не удалось начать запись. Проверьте, что микрофон доступен, и попробуйте ещё раз.")
        }
    }

    private func finishAndSend() {
        guard isRecording, canSend, !handedOff, let rec = recorder, let url = fileURL else { return }
        let seconds = min(9999, max(1, Int(rec.currentTime.rounded())))
        rec.stop()
        recorder = nil
        isRecording = false
        endSession()

        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        guard bytes >= NativeMediaLimits.voiceMinBytes else {
            fail("Запись получилась пустой — микрофон не передал звук. Проверьте разрешение на микрофон и попробуйте снова.")
            return
        }

        // Файл передан родителю: onDisappear его уже не удаляет (родитель удалит после отправки).
        handedOff = true
        fileURL = nil
        Haptics.success()
        onSend(url, seconds)
        dismiss()
    }

    private func cancelRecording() {
        Haptics.light()
        cleanup()
        dismiss()
    }

    private func closeAfterError() {
        cleanup()
        dismiss()
    }

    // MARK: Очистка и ошибки

    private func endSession() {
        guard sessionActive else { return }
        sessionActive = false
        NativeAudioSessionCoordinator.endRecording()
    }

    private func fail(_ message: String) {
        if let rec = recorder, rec.isRecording {
            rec.stop()
        }
        recorder = nil
        isRecording = false
        isStarting = false
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
            fileURL = nil
        }
        endSession()
        errorText = message
        Haptics.error()
    }

    /// Останавливает запись/удаляет неотданный файл. Вызывается при отмене, ошибке и на исчезновении листа.
    private func cleanup() {
        closed = true
        if let rec = recorder, rec.isRecording {
            rec.stop()
        }
        recorder = nil
        isRecording = false
        isStarting = false
        if !handedOff, let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        fileURL = nil
        endSession()
    }
}

// MARK: - Выбор стикера (эмодзи)

/// Сетка популярных эмодзи; тап отдаёт эмодзи в `onPick` и закрывает лист.
struct StickerPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    var onPick: (String) -> Void

    private let stickers: [String] = [
        "🔥", "😂", "❤️", "👍", "😍", "🥰", "😎", "🤔", "😭", "🙏",
        "🎉", "💯", "✨", "😅", "😉", "🤗", "😢", "😡", "🤯", "🥳",
        "😴", "🤖", "👻", "💀", "🍀"
    ]

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        ZStack {
            SandiBackground()
            VStack(alignment: .leading, spacing: 12) {
                header
                LazyVGrid(columns: columns, spacing: 9) {
                    ForEach(stickers, id: \.self) { emoji in
                        stickerButton(emoji)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .presentationDetents([.height(420)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Стикеры")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Нажмите на эмодзи, чтобы отправить")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            Spacer(minLength: 0)
            Button {
                Haptics.light()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Sandi.text)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.92))
            .accessibilityLabel("Закрыть")
        }
        .padding(.top, 6)
    }

    private func stickerButton(_ emoji: String) -> some View {
        Button {
            Haptics.selection()
            onPick(emoji)
            dismiss()
        } label: {
            Text(emoji)
                .font(.system(size: 30))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.7)
                )
                .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
        .accessibilityLabel("Стикер \(emoji)")
    }
}
