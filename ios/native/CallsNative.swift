import SwiftUI
import UIKit
import AudioToolbox
@preconcurrency import AVFoundation

// MARK: - Нативные звонки Sandi (SignalR-релей, без WebRTC)
//
// Как это работает (см. webapp/extra.js:1–267 и SandiServer/Program.cs:4190–4280):
//   • сигналинг и медиа идут через ASP.NET Core SignalR `/hub` (JSON-протокол) поверх WebSocket;
//   • звук — PCM 16 кГц моно Int16, куски по 40 мс = 640 сэмплов (1280 байт), base64 в `CallAudio`;
//   • видео — JPEG до 320 px по длинной стороне (quality ≈ 0.6), ~12 кадров/с, base64 в `CallVideo`;
//   • сервер только соединяет двоих и пересылает кадры: `CallStart`, `CallAccept`, `CallEnd`,
//     `CallAudio`, `CallVideo`; события — `callIncoming`, `callAccepted`, `callAudio`, `callVideo`, `callEnded`.
//
// Публичные типы файла: `CallCenter`, `CallOverlayHost`, `CallsHistoryView`, `CallPhase`, `SignalRClient`.
// Интеграция: `CallCenter.shared.configure(token:myUsername:)` в AppModel, `CallCenter.shared.startCall(...)`
// из кнопок чата/профиля, `.overlay { CallOverlayHost() }` в RootView, `CallsHistoryView()` как лист
// с `.environmentObject(model)`.

// MARK: - Фаза звонка

enum CallPhase: Equatable {
    case idle
    case outgoing
    case incoming
    case active
}

// MARK: - Форматирование длительности

private enum CallFormat {
    /// «00:07», «01:23», «1:02:03».
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
        return String(format: "%02d:%02d", minutes, secs)
    }
}

// MARK: - Внутренние ошибки и уведомления

private enum SignalRError: Error {
    case notConnected
    case disconnected
    case timeout
    case badURL
    case encoding
    case server(String)
}

private enum CallMediaError: Error {
    case audioUnavailable
    case microphoneUnavailable
    case cameraUnavailable
}

private enum CallMediaNotifications {
    /// То же имя, что у `NativeAudioSessionCoordinator` (MediaNative) и `CircleNativeMedia`:
    /// играющие голосовые/видео ставятся на паузу перед записью/звонком.
    static let willStartRecording = Notification.Name("sandi.native.media.willStartRecording")
}

// MARK: - SignalR-клиент (JSON-протокол поверх WebSocket)

/// Минимальный клиент ASP.NET Core SignalR: handshake `{"protocol":"json","version":1}\u{1e}`,
/// вызовы методов хаба с ожиданием completion, fire-and-forget `send`, ответы на ping (type 6),
/// приём событий (type 1) и авто-reconnect с backoff 1/2/4 с, пока есть токен.
/// Токен передаётся в query `access_token` и заголовке `Authorization`, но нигде не логируется.
@MainActor
final class SignalRClient {
    // MARK: Публичное для CallCenter

    private(set) var token: String?
    private(set) var isConnected = false

    /// Событие сервера: `target` + `arguments` (type 1).
    var onEvent: ((String, [Any]) -> Void)?
    /// Соединение установлено/потеряно (в т.ч. при штатном disconnect).
    var onStateChange: ((Bool) -> Void)?
    /// Неожиданный обрыв уже установленного соединения (не при штатном disconnect).
    var onConnectionLost: (() -> Void)?

    // MARK: Состояние

    private var shouldRun = false
    private var runTask: Task<Void, Never>?
    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var receiveTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var generation = 0
    private var nextInvocation = 0
    private var pending: [String: CheckedContinuation<Any?, Error>] = [:]
    private var outbound: [String] = []
    private var sending = false
    private var reconnectAttempt = 0

    /// Максимум кадров в очереди отправки: при заторе сети старые аудио/видео-кадры отбрасываются,
    /// чтобы не копить задержку (вызовы хаба при этом почти всегда уходят первыми).
    private let outboundLimit = 160
    private let stableConnectionSeconds: TimeInterval = 12

    // MARK: Управление соединением

    /// Подключает WS к `/hub` с токеном. Повторный вызов с тем же токеном ничего не делает
    /// (не создаёт второй сокет); с другим токеном — переподключает.
    func connect(token newToken: String) {
        let clean = newToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { disconnect(); return }
        if shouldRun, token == clean { return }
        disconnect()
        token = clean
        shouldRun = true
        reconnectAttempt = 0
        startRunLoop()
    }

    /// Штатное отключение: без onConnectionLost и без переподключений до следующего `connect`.
    func disconnect() {
        let wasConnected = isConnected
        shouldRun = false
        token = nil
        runTask?.cancel()
        runTask = nil
        generation += 1
        teardownSocket()
        if wasConnected { onStateChange?(false) }
    }

    private func startRunLoop() {
        runTask?.cancel()
        runTask = Task { @MainActor [weak self] in
            await self?.run()
        }
    }

    /// Цикл жизни соединения: открыть → ждать обрыва → backoff → открыть заново.
    private func run() async {
        while shouldRun, !Task.isCancelled {
            generation += 1
            let gen = generation
            let startedAt = Date()
            do {
                try await openSocket(generation: gen)
            } catch {
                if !shouldRun || Task.isCancelled { break }
                teardownSocket()
                onStateChange?(false)
                reconnectAttempt += 1
                await sleepBackoff()
                continue
            }

            isConnected = true
            onStateChange?(true)
            startPing()

            await receiveTask?.value

            // Сюда попадаем, когда сокет закрылся или receive-loop завершился.
            if !shouldRun || Task.isCancelled { break }
            let wasConnected = isConnected
            let current = (generation == gen)
            teardownSocket()
            if current {
                onStateChange?(false)
                if wasConnected { onConnectionLost?() }
            }
            // Стабильное соединение сбрасывает backoff; мгновенные обрывы (например, плохой токен)
            // продолжают увеличивать паузу: 1 → 2 → 4 с.
            if Date().timeIntervalSince(startedAt) > stableConnectionSeconds { reconnectAttempt = 0 }
            reconnectAttempt += 1
            await sleepBackoff()
        }
    }

    private func openSocket(generation gen: Int) async throws {
        guard let token, let url = Self.hubURL(token: token) else { throw SignalRError.badURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 20
        let newSession = URLSession(configuration: configuration)
        let newSocket = newSession.webSocketTask(with: request)

        session = newSession
        socket = newSocket
        outbound.removeAll()
        sending = false
        newSocket.resume()

        receiveTask = Task { @MainActor [weak self] in
            await self?.receiveLoop(socket: newSocket, generation: gen)
        }

        // SignalR handshake — первым кадром, до любых вызовов. Ждём фактической отправки:
        // так ошибка подключения (нет сети/сервер недоступен) всплывает сразу, а не через таймаут invoke.
        try await newSocket.send(.string("{\"protocol\":\"json\",\"version\":1}\u{1e}"))

        guard shouldRun, generation == gen, socket === newSocket else { throw SignalRError.disconnected }
        pumpOutbound()
    }

    private func teardownSocket() {
        pingTask?.cancel()
        pingTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        outbound.removeAll()
        sending = false
        isConnected = false
        failAllPending(SignalRError.disconnected)
    }

    private func sleepBackoff() async {
        let shift = min(max(reconnectAttempt - 1, 0), 2)
        let seconds = 1 << shift // 1, 2, 4, 4, ...
        try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
    }

    private func startPing() {
        pingTask?.cancel()
        pingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled, let self, self.isConnected else { break }
                self.enqueue("{\"type\":6}\u{1e}")
            }
        }
    }

    private static func hubURL(token: String) -> URL? {
        guard var components = URLComponents(string: SandiConfig.server + "/hub") else { return nil }
        components.scheme = (components.scheme == "https") ? "wss" : "ws"
        components.queryItems = [URLQueryItem(name: "access_token", value: token)]
        return components.url
    }

    // MARK: Вызовы и отправка

    /// Вызов метода хаба с ожиданием completion (type 3). Возвращает `result` (может быть nil).
    func invoke(target: String, arguments: [Any], timeout: TimeInterval = 15) async throws -> Any? {
        guard isConnected, socket != nil else { throw SignalRError.notConnected }
        nextInvocation += 1
        let invocationId = String(nextInvocation)
        let frame: String
        do {
            let object: [String: Any] = [
                "type": 1,
                "invocationId": invocationId,
                "target": target,
                "arguments": arguments
            ]
            let data = try JSONSerialization.data(withJSONObject: object, options: [])
            frame = String(decoding: data, as: UTF8.self) + "\u{1e}"
        } catch {
            throw SignalRError.encoding
        }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Any?, Error>) in
            pending[invocationId] = continuation
            enqueue(frame)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(1, timeout) * 1_000_000_000))
                self?.failInvocation(invocationId, error: SignalRError.timeout)
            }
        }
    }

    /// Fire-and-forget вызов без invocationId (как `hub.send` в вебе): аудио, видео, CallEnd.
    func send(target: String, arguments: [Any]) {
        guard isConnected, socket != nil else { return }
        let object: [String: Any] = ["type": 1, "target": target, "arguments": arguments]
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: []) else { return }
        enqueue(String(decoding: data, as: UTF8.self) + "\u{1e}")
    }

    private func enqueue(_ frame: String) {
        guard shouldRun, socket != nil else { return }
        outbound.append(frame)
        if outbound.count > outboundLimit {
            outbound.removeFirst(outbound.count - outboundLimit)
        }
        pumpOutbound()
    }

    /// Единая последовательная очередь отправки: `URLSessionWebSocketTask.send` вызывается
    /// только из одной задачи за раз, поэтому кадры не обгоняют друг друга и не перемешиваются.
    private func pumpOutbound() {
        guard !sending, let socket, shouldRun, !outbound.isEmpty else { return }
        let frame = outbound.removeFirst()
        sending = true
        let gen = generation
        Task { @MainActor [weak self] in
            do {
                try await socket.send(.string(frame))
                guard let self, self.generation == gen else { return }
                self.sending = false
                self.pumpOutbound()
            } catch {
                guard let self, self.generation == gen else { return }
                self.sending = false
                // Сокет сломан: receive-loop завершится, и цикл переподключится.
                self.socket?.cancel(with: .goingAway, reason: nil)
            }
        }
    }

    // MARK: Приём кадров

    private func receiveLoop(socket: URLSessionWebSocketTask, generation gen: Int) async {
        var buffer = ""
        while !Task.isCancelled, shouldRun, generation == gen {
            let message: URLSessionWebSocketTask.Message
            do {
                message = try await socket.receive()
            } catch {
                break
            }
            let chunk: String
            switch message {
            case .string(let text):
                chunk = text
            case .data(let data):
                chunk = String(decoding: data, as: UTF8.self)
            @unknown default:
                // Будущие виды сообщений URLSessionWebSocketTask игнорируем.
                continue
            }
            buffer.append(chunk)
            // Один WS-фрейм может содержать несколько кадров SignalR и/или часть кадра — режем по 0x1E.
            while let separator = buffer.firstIndex(of: "\u{1e}") {
                let frame = String(buffer[..<separator])
                buffer = String(buffer[buffer.index(after: separator)...])
                if frame.isEmpty || frame == "{}" { continue }
                handleFrame(frame, generation: gen)
            }
        }
        if generation == gen {
            failAllPending(SignalRError.disconnected)
        }
    }

    private func handleFrame(_ frame: String, generation gen: Int) {
        guard generation == gen, let data = frame.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any],
              let type = dictionary["type"] as? Int else { return }

        switch type {
        case 1: // invocation сервер → клиент
            if let target = dictionary["target"] as? String, let arguments = dictionary["arguments"] as? [Any] {
                onEvent?(target, arguments)
            }
        case 3: // completion для нашего invoke
            guard let invocationId = dictionary["invocationId"] as? String,
                  let continuation = pending.removeValue(forKey: invocationId) else { return }
            if let errorText = dictionary["error"] as? String, !errorText.isEmpty {
                continuation.resume(throwing: SignalRError.server(errorText))
            } else {
                continuation.resume(returning: dictionary["result"])
            }
        case 6: // ping сервера — отвечаем своим ping
            enqueue("{\"type\":6}\u{1e}")
        default:
            break
        }
    }

    private func failInvocation(_ invocationId: String, error: Error) {
        if let continuation = pending.removeValue(forKey: invocationId) {
            continuation.resume(throwing: error)
        }
    }

    private func failAllPending(_ error: Error) {
        let waiting = pending
        pending.removeAll()
        for (_, continuation) in waiting {
            continuation.resume(throwing: error)
        }
    }
}

// MARK: - Аудио: захват 16 кГц моно Int16 (40 мс) и воспроизведение

/// Вход: `AVAudioEngine` + tap на input node → `AVAudioConverter` → 16 кГц моно Int16 → куски по 640
/// сэмплов (40 мс) → `onPCM` (вызывается на аудиопотоке).
/// Выход: `play(pcm:)` → Int16 16 кГц → `AVAudioConverter` → формат выхода → `AVAudioPlayerNode`.
/// Сессия: `.playAndRecord` + `.voiceChat` + `[.defaultToSpeaker, .allowBluetoothHFP]` (как в вебе);
/// если микрофон недоступен — только воспроизведение (`.playback`), звонок не падает.
private final class CallAudioEngine {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()

    private var captureFormat: AVAudioFormat?
    private var playbackFormat: AVAudioFormat?
    private var captureConverter: AVAudioConverter?
    private var playbackConverter: AVAudioConverter?

    private var pendingSamples: [Int16] = []
    private var tapInstalled = false
    private var graphBuilt = false
    private var running = false
    private var captureEnabled = false
    private var sessionActive = false

    // Глубина очереди воспроизведения (только главный поток): сколько 40-мс буферов
    // поставлено в плеер и ещё не проиграно. Позволяет не копить задержку при пачках из сети.
    private var pendingPlaybackBuffers = 0
    private var playbackGeneration = 0

    /// Готовый кадр: 640 сэмплов Int16 little-endian, 16 кГц моно (1280 байт).
    var onPCM: ((Data) -> Void)?

    // MARK: Запуск и остановка

    /// - Parameters:
    ///   - speaker: громкая связь (иначе разговорный динамик).
    ///   - capture: ставить ли tap на микрофон (`false` — только приём и воспроизведение).
    func start(speaker: Bool, capture: Bool) throws {
        guard !running else { return }
        captureEnabled = capture
        let session = AVAudioSession.sharedInstance()
        if capture {
            let options: AVAudioSession.CategoryOptions = speaker
                ? [.defaultToSpeaker, .allowBluetoothHFP]
                : [.allowBluetoothHFP]
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: options)
            try? session.overrideOutputAudioPort(speaker ? .speaker : .none)
        } else {
            try session.setCategory(.playback, mode: .default, options: [])
        }
        try? session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true)
        sessionActive = true

        do {
            try buildGraph(capture: capture)
            engine.prepare()
            try engine.start()
            player.play()
            running = true
        } catch {
            teardownGraph()
            if sessionActive {
                sessionActive = false
                try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            }
            throw error
        }
    }

    func stop() {
        running = false
        teardownGraph()
        pendingSamples.removeAll(keepingCapacity: false)
        captureEnabled = false
        if sessionActive {
            sessionActive = false
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    private func buildGraph(capture: Bool) throws {
        guard let captureFmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true) else {
            throw CallMediaError.audioUnavailable
        }
        let hardwareOutput = engine.outputNode.outputFormat(forBus: 0)
        let outputRate = hardwareOutput.sampleRate > 0 ? hardwareOutput.sampleRate : 48000
        guard let connectionFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: outputRate, channels: 2, interleaved: false) else {
            throw CallMediaError.audioUnavailable
        }

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: connectionFormat)
        graphBuilt = true

        // Буферы, которые мы ставим в плеер, обязаны совпадать с его фактическим выходным форматом.
        // Обычно это connectionFormat; если движок выбрал другой — берём его.
        let playerFormat = player.outputFormat(forBus: 0)
        let playFmt: AVAudioFormat
        if playerFormat.sampleRate > 0, playerFormat.channelCount > 0 {
            playFmt = playerFormat
        } else {
            playFmt = connectionFormat
        }
        guard let playConverter = AVAudioConverter(from: captureFmt, to: playFmt) else {
            throw CallMediaError.audioUnavailable
        }
        captureFormat = captureFmt
        playbackFormat = playFmt
        playbackConverter = playConverter

        guard capture else { return }

        let input = engine.inputNode
        let hardwareInput = input.outputFormat(forBus: 0)
        guard hardwareInput.sampleRate > 0, hardwareInput.channelCount > 0,
              let captureConv = AVAudioConverter(from: hardwareInput, to: captureFmt) else {
            throw CallMediaError.microphoneUnavailable
        }
        captureConverter = captureConv
        input.installTap(onBus: 0, bufferSize: 1024, format: hardwareInput) { [weak self] buffer, _ in
            self?.processCapture(buffer)
        }
        tapInstalled = true
    }

    private func teardownGraph() {
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if graphBuilt {
            // Сначала останавливаем плеер/движок, только потом отцепляем узел.
            player.stop()
            if engine.isRunning { engine.stop() }
            engine.disconnectNodeOutput(player)
            engine.detach(player)
            graphBuilt = false
        } else if engine.isRunning {
            engine.stop()
        }
        captureConverter = nil
        playbackConverter = nil
        playbackFormat = nil
        captureFormat = nil
        playbackGeneration += 1
        pendingPlaybackBuffers = 0
    }

    /// Переключение «громкая связь ↔ разговорный динамик» на лету.
    /// С `.defaultToSpeaker` один только `overrideOutputAudioPort(.none)` не возвращает наушник,
    /// поэтому при выключении громкой связи опция категории убирается.
    func setSpeaker(_ on: Bool) {
        guard running, captureEnabled else { return }
        let session = AVAudioSession.sharedInstance()
        let options: AVAudioSession.CategoryOptions = on
            ? [.defaultToSpeaker, .allowBluetoothHFP]
            : [.allowBluetoothHFP]
        do {
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: options)
            try session.overrideOutputAudioPort(on ? .speaker : .none)
            try session.setActive(true)
        } catch {
            // Маршрут не переключился — звонок продолжается на текущем.
        }
        // Смена категории может остановить движок — поднимаем его обратно, чтобы звук не пропал.
        if running, !engine.isRunning {
            try? engine.start()
            if !player.isPlaying { player.play() }
        }
        playbackGeneration += 1
        pendingPlaybackBuffers = 0
    }

    // MARK: Захват (аудиопоток)

    /// Конвертация входного буфера в 16 кГц моно Int16 и нарезка на куски по 640 сэмплов.
    /// Вызывается на аудиопотоке; `captureConverter` и `pendingSamples` трогает только он.
    private func processCapture(_ buffer: AVAudioPCMBuffer) {
        guard running, captureEnabled, let converter = captureConverter, let target = captureFormat else { return }
        let ratio = target.sampleRate / max(1, buffer.format.sampleRate)
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard capacity > 0, let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }

        let inputBox = ConverterInputBox(buffer: buffer)
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
            if let next = inputBox.take() {
                inputStatus.pointee = .haveData
                return next
            }
            inputStatus.pointee = .noDataNow
            return nil
        }
        guard status != .error, output.frameLength > 0, let samples = output.int16ChannelData?[0] else { return }

        let count = Int(output.frameLength)
        pendingSamples.append(contentsOf: UnsafeBufferPointer(start: samples, count: count))

        while pendingSamples.count >= 640 {
            let chunk = Array(pendingSamples.prefix(640))
            pendingSamples.removeFirst(640)
            let data = chunk.withUnsafeBufferPointer { Data(buffer: $0) }
            onPCM?(data)
        }
    }

    // MARK: Воспроизведение (главный поток)

    /// Принимает 16 кГц моно Int16 (base64 уже декодирован), ресемплит в формат выхода и ставит в очередь.
    func play(pcm: Data) {
        guard running, let playFmt = playbackFormat, let converter = playbackConverter, let captureFmt = captureFormat else { return }
        let sampleCount = pcm.count / MemoryLayout<Int16>.size
        guard sampleCount > 0, let input = AVAudioPCMBuffer(pcmFormat: captureFmt, frameCapacity: AVAudioFrameCount(sampleCount)) else { return }
        input.frameLength = AVAudioFrameCount(sampleCount)
        guard let destination = input.int16ChannelData?[0] else { return }
        pcm.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: Int16.self) else { return }
            destination.update(from: base, count: sampleCount)
        }

        let ratio = playFmt.sampleRate / captureFmt.sampleRate
        let capacity = AVAudioFrameCount(Double(sampleCount) * ratio) + 512
        guard let output = AVAudioPCMBuffer(pcmFormat: playFmt, frameCapacity: capacity) else { return }
        let inputBox = ConverterInputBox(buffer: input)
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
            if let next = inputBox.take() {
                inputStatus.pointee = .haveData
                return next
            }
            inputStatus.pointee = .noDataNow
            return nil
        }
        guard status != .error, output.frameLength > 0 else { return }

        // Если сеть «догнала» пачкой и в очереди уже больше ~0.6 с звука (15 буферов по 40 мс),
        // сбрасываем очередь: иначе задержка будет только расти. Счётчик уменьшается по completion
        // каждого реально проигранного буфера; generation отсекает «хвосты» от сброшенных буферов.
        if pendingPlaybackBuffers >= 15 {
            playbackGeneration += 1
            pendingPlaybackBuffers = 0
            player.stop()
            player.play()
        }
        let gen = playbackGeneration
        pendingPlaybackBuffers += 1
        player.scheduleBuffer(output, at: nil, options: []) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.playbackGeneration == gen else { return }
                self.pendingPlaybackBuffers = max(0, self.pendingPlaybackBuffers - 1)
            }
        }
        if !player.isPlaying { player.play() }
    }
}

/// Одноразовая «коробка» для входного буфера конвертера. Нужна, чтобы не мутировать
/// захваченную локальную переменную внутри `@Sendable`-замыкания `AVAudioConverterInputBlock`.
private final class ConverterInputBox: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func take() -> AVAudioPCMBuffer? {
        let current = buffer
        buffer = nil
        return current
    }
}

// MARK: - Видео: камера → JPEG до 320 px (~12 fps)

/// Захват фронтальной камеры через `AVCaptureSession` + `AVCaptureVideoDataOutput`.
/// Каждый кадр (не чаще 12 раз в секунду) уменьшается до 320 px по длинной стороне и кодируется
/// в JPEG quality 0.6; готовый `Data` уходит в `onFrame` (вызывается на фоновой очереди).
/// Ориентация буферов — портрет (90°); для iPad в ландшафте угол берётся из ориентации окна.
/// `@unchecked Sendable`: все операции с `AVCaptureSession` сериализованы на `sessionQueue`,
/// кадры обрабатываются на `frameQueue`; флаги `running`/`position` меняются только на `sessionQueue`.
private final class CallVideoEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "app.sandi.calls.video.session", qos: .userInitiated)
    private let frameQueue = DispatchQueue(label: "app.sandi.calls.video.frames", qos: .userInteractive)
    private let output = AVCaptureVideoDataOutput()

    private var position: AVCaptureDevice.Position = .front
    private var rotationAngle: CGFloat = 90
    private var running = false
    private var lastFrameAt: TimeInterval = 0
    private let frameInterval: TimeInterval = 1.0 / 12.0
    private let maxSide: CGFloat = 320
    private let jpegQuality: CGFloat = 0.6

    var onFrame: ((Data) -> Void)?

    // MARK: Запуск и остановка

    /// Запускает камеру. `rotationAngle` — 0/90/180/270 (см. `CallCenter.captureRotationAngle`).
    func start(rotationAngle: CGFloat) async throws {
        self.rotationAngle = rotationAngle
        guard let device = Self.cameraDevice(position: .front) else { throw CallMediaError.cameraUnavailable }
        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            throw CallMediaError.cameraUnavailable
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CallMediaError.cameraUnavailable)
                    return
                }
                do {
                    try self.configureAndStart(input: input)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Останавливает сессию и снимает input/output. Все операции с сессией — на `sessionQueue`.
    func stop() {
        sessionQueue.async { [weak self] in
            self?.removeEverythingLocked()
        }
    }

    /// Переключает фронтальную/заднюю камеру. Возвращает `true`, если теперь фронтальная;
    /// `nil` — переключить не удалось.
    func flip() async -> Bool? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool?, Never>) in
            sessionQueue.async { [weak self] in
                guard let self, self.running else {
                    continuation.resume(returning: nil)
                    return
                }
                let next: AVCaptureDevice.Position = (self.position == .front) ? .back : .front
                guard let device = Self.cameraDevice(position: next),
                      let newInput = try? AVCaptureDeviceInput(device: device) else {
                    continuation.resume(returning: nil)
                    return
                }
                let oldInputs = self.session.inputs
                self.session.beginConfiguration()
                for old in oldInputs { self.session.removeInput(old) }
                if self.session.canAddInput(newInput) {
                    self.session.addInput(newInput)
                    self.session.commitConfiguration()
                    self.configureOutputConnection()
                    self.position = next
                    continuation.resume(returning: next == .front)
                } else {
                    for old in oldInputs where self.session.canAddInput(old) {
                        self.session.addInput(old)
                    }
                    self.session.commitConfiguration()
                    self.configureOutputConnection()
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: Конфигурация (sessionQueue)

    private func configureAndStart(input: AVCaptureDeviceInput) throws {
        if running || session.isRunning || !session.inputs.isEmpty || !session.outputs.isEmpty {
            removeEverythingLocked()
        }
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            throw CallMediaError.cameraUnavailable
        }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            removeEverythingLocked()
            throw CallMediaError.cameraUnavailable
        }
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frameQueue)
        session.addOutput(output)
        session.commitConfiguration()
        // Угол и зеркалирование задаём после commitConfiguration и до startRunning:
        // так соединение выхода уже существует, а пайплайн ещё не запущен.
        configureOutputConnection()
        position = .front
        running = true
        session.startRunning()
        guard session.isRunning else {
            // Камера не запустилась (занята другим приложением и т.п.) — сообщаем наверх.
            removeEverythingLocked()
            throw CallMediaError.cameraUnavailable
        }
    }

    /// Портретный угол (или угол под ориентацию окна) и отключённое зеркалирование:
    /// удалённая сторона видит «как есть», локальное превью зеркалится в UI.
    private func configureOutputConnection() {
        guard let connection = output.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(rotationAngle) {
            connection.videoRotationAngle = rotationAngle
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    /// Вызывается только на `sessionQueue`.
    private func removeEverythingLocked() {
        running = false
        output.setSampleBufferDelegate(nil, queue: nil)
        if session.isRunning { session.stopRunning() }
        session.beginConfiguration()
        for old in session.inputs { session.removeInput(old) }
        for old in session.outputs { session.removeOutput(old) }
        session.commitConfiguration()
    }

    private static func cameraDevice(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    // MARK: Кадры (frameQueue)

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard running else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastFrameAt < frameInterval { return }
        lastFrameAt = now
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        guard let jpeg = Self.makeJPEG(from: pixelBuffer, maxSide: maxSide, quality: jpegQuality) else { return }
        onFrame?(jpeg)
    }

    /// BGRA CVPixelBuffer → уменьшенный JPEG (без CoreImage: только CoreGraphics/UIKit).
    private static func makeJPEG(from pixelBuffer: CVPixelBuffer, maxSide: CGFloat, quality: CGFloat) -> Data? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let sourceWidth = CVPixelBufferGetWidth(pixelBuffer)
        let sourceHeight = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard sourceWidth > 0, sourceHeight > 0, bytesPerRow > 0,
              let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }

        let longest = CGFloat(max(sourceWidth, sourceHeight))
        let scale = min(1, maxSide / longest)
        let targetWidth = max(1, Int((CGFloat(sourceWidth) * scale).rounded()))
        let targetHeight = max(1, Int((CGFloat(sourceHeight) * scale).rounded()))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        // 32BGRA: noneSkipFirst + byteOrder32Little — стандартное представление для kCVPixelFormatType_32BGRA.
        let sourceBitmapInfo = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        // Для контекста отрисовки — самый совместимый 32-битный BGRA-формат.
        let contextBitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

        let sourceData = Data(bytesNoCopy: baseAddress, count: bytesPerRow * sourceHeight, deallocator: .none)
        guard let provider = CGDataProvider(data: sourceData as CFData),
              let sourceImage = CGImage(
                  width: sourceWidth,
                  height: sourceHeight,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: bytesPerRow,
                  space: colorSpace,
                  bitmapInfo: CGBitmapInfo(rawValue: sourceBitmapInfo),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              ),
              let context = CGContext(
                  data: nil,
                  width: targetWidth,
                  height: targetHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: contextBitmapInfo
              ) else { return nil }

        context.interpolationQuality = .medium
        context.draw(sourceImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let scaled = context.makeImage() else { return nil }
        return UIImage(cgImage: scaled).jpegData(compressionQuality: quality)
    }
}

// MARK: - Центр звонков

/// Единственный владелец состояния звонка: сигналинг (SignalR), аудио, видео, таймеры и ошибки.
/// UI читает `@Published`-поля и вызывает `startCall` / `accept` / `decline` / `end` и переключатели.
/// Все методы — на главном акторе; аудио/видео-колбэки приходят с фоновых потоков и сами
/// перепрыгивают в MainActor через `Task { @MainActor in ... }`.
@MainActor
final class CallCenter: ObservableObject {
    static let shared = CallCenter()

    // MARK: Состояние для UI

    @Published var phase: CallPhase = .idle
    @Published var peer: String = ""
    @Published var video: Bool = false
    @Published var incomingVideo: Bool = false
    @Published var statusText: String = ""
    @Published var connectedAt: Date?
    @Published var muted: Bool = false
    @Published var speaker: Bool = true
    @Published var remoteFrame: UIImage?
    @Published var localFrame: UIImage?
    @Published var errorText: String?
    @Published var callId: String?
    /// Проверочный (тестовый) звонок: полностью локальный, без сервера и без микрофона/камеры.
    @Published var isTest: Bool = false

    /// Есть ли сейчас живое WS-соединение с `/hub` (для подсказок/кнопок).
    @Published var connected: Bool = false
    /// Аватар собеседника (`GET /users/{username}` → `avatar`), если удалось получить.
    @Published var peerAvatar: String?
    /// Фронтальная ли сейчас камера (для зеркалирования локального превью).
    @Published var cameraFront: Bool = true

    // MARK: Служебное

    /// Токен для запроса аватара; читается оверлеем для `AvatarView`. Нигде не логируется.
    private(set) var authToken: String?
    private var myUsername: String?

    private let signal = SignalRClient()
    private let audioEngine = CallAudioEngine()
    private let videoEngine = CallVideoEngine()

    private var callTimeoutTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var avatarTask: Task<Void, Never>?
    /// Рингтон/вибрация входящего (цикл ~2 с), пока `phase == .incoming`.
    private var ringTask: Task<Void, Never>?
    /// Отложенный запуск проверочного входящего (через ~1 с после нажатия в настройках).
    private var testCallTask: Task<Void, Never>?
    /// id входящих, которые это устройство уже обработало (WS/локальное уведомление):
    /// опрос `/calls` не присылает по ним «Пропущенный звонок» повторно.
    private var handledIncomingIds: [String] = []
    /// `sandi.call.ended` уже отправлен для текущего звонка (чтобы не дублировать при сбросе).
    private var callEndedPosted = false
    /// Номер попытки звонка: защищает от гонки, если пользователь завершил и мгновенно перезвонил,
    /// пока предыдущий `CallStart` ещё не вернул результат.
    private var callAttempt = 0
    /// События `callAccepted` / `callEnded`, пришедшие раньше completion `CallStart` (когда id звонка
    /// ещё не известен): придерживаем их и применяем сразу после получения id.
    private var earlyAcceptedId: String?
    private var earlyEndedId: String?
    private var earlyEndedReason = "ended"

    static let ringTimeout: TimeInterval = 45
    static let noticeDurationNanos: UInt64 = 2_400_000_000

    private init() {
        signal.onEvent = { [weak self] target, arguments in
            self?.handleEvent(target, arguments)
        }
        signal.onStateChange = { [weak self] isUp in
            self?.handleConnectionState(isUp)
        }
        signal.onConnectionLost = { [weak self] in
            self?.handleConnectionLost()
        }
        wireMediaCallbacks()
    }

    // MARK: - Публичные свойства для UI

    var isActive: Bool { phase == .active }
    var incoming: Bool { phase == .incoming }

    /// Идёт ли сейчас настоящий звонок (или попытка дозвона). Уведомление «Звонок завершён»
    /// уже не считается занятостью: можно сразу позвонить снова.
    var isBusy: Bool {
        guard phase != .idle else { return false }
        if callId != nil || connectedAt != nil { return true }
        if phase == .outgoing || phase == .incoming { return errorText == nil }
        return false
    }

    /// Показывать ли видеораскладку: видео-звонок (наша камера или входящий видео-флаг).
    var showsVideo: Bool { video || incomingVideo }

    /// Таймер разговора: «00:12» / «1:02:03»; пусто, пока соединение не установлено.
    var durationText: String {
        guard phase == .active, let connectedAt else { return "" }
        return CallFormat.clock(Date().timeIntervalSince(connectedAt))
    }

    // MARK: - Проверочный звонок и дедупликация пропущенных

    /// Был ли входящий звонок с этим id уже обработан на этом устройстве (WS/локальное уведомление).
    /// Используется опросом `/calls`, чтобы не присылать «Пропущенный звонок» повторно.
    func wasCallHandled(_ id: String) -> Bool {
        handledIncomingIds.contains(id)
    }

    /// Проверочный входящий звонок: полностью локальный (без сервера, без медиа).
    /// Через ~1 с после вызова: экран входящего, рингтон/вибрация; если приложение в фоне —
    /// ещё и системное локальное уведомление «Входящий звонок» (так можно проверить фоновый режим:
    /// нажмите «Проверить звонок» и сразу сверните приложение).
    /// - Returns: `false`, если уже идёт звонок/дозвон (тогда вызывающий показывает тост).
    @discardableResult
    func simulateTestCall(video: Bool = false) -> Bool {
        guard phase == .idle, !isBusy else { return false }
        testCallTask?.cancel()
        testCallTask = Task { @MainActor [weak self] in
            _ = try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.testCallTask = nil
            // Пока ждали, мог начаться настоящий звонок или пользователь уже в звонке — отменяем тест.
            guard self.phase == .idle, !self.isBusy else { return }
            self.beginTestIncoming(video: video)
        }
        return true
    }

    private func beginTestIncoming(video: Bool) {
        prepareCall(peer: "Sandi Тест", video: video, incomingVideo: video, newPhase: .incoming)
        isTest = true
        let id = "test-" + UUID().uuidString
        callId = id
        statusText = "Проверочный звонок"
        UIApplication.shared.isIdleTimerDisabled = true
        Haptics.medium()
        startRingLoop()
        scheduleCallTimeout(seconds: Self.ringTimeout)
        // Если в момент срабатывания приложение свёрнуто — показываем системное уведомление
        // (в foreground достаточно экрана входящего поверх приложения).
        if UIApplication.shared.applicationState != .active {
            NotificationRuntime.shared.send(
                title: "Входящий звонок",
                subtitle: "@Sandi Тест",
                body: "Проверочный звонок · нажмите, чтобы ответить",
                sound: true,
                userInfo: ["kind": "call", "callId": id, "peer": "Sandi Тест", "title": "@Sandi Тест"]
            )
        }
    }

    /// Рингтон входящего: сгенерированный тон (`CallTonePlayer`) + вибрация каждые ~2 с,
    /// пока `phase == .incoming`.
    private func startRingLoop() {
        stopRingLoop()
        CallTonePlayer.shared.start(.ringtone)
        ringTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.phase == .incoming else { break }
                Haptics.medium()
                _ = try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    /// Гудки исходящего вызова («туу… туу…»), пока ждём ответа (`phase == .outgoing`).
    private func startRingbackLoop() {
        stopRingLoop()
        CallTonePlayer.shared.start(.ringback)
    }

    /// Останавливает рингтон и гудки. Вызывается при принятии, отмене, ошибке, таймауте и сбросе.
    private func stopRingLoop() {
        ringTask?.cancel()
        ringTask = nil
        CallTonePlayer.shared.stop()
    }

    private func rememberHandledCall(_ id: String) {
        guard !isTest, !id.isEmpty else { return }
        guard !handledIncomingIds.contains(id) else { return }
        handledIncomingIds.append(id)
        if handledIncomingIds.count > 120 { handledIncomingIds.removeFirst(handledIncomingIds.count - 120) }
    }

    /// Сообщаем `BackgroundKeepAlive`, что звонок завершён (он возобновит тихий плеер в фоне).
    private func postCallEndedIfNeeded() {
        guard !callEndedPosted, phase != .idle else { return }
        callEndedPosted = true
        NotificationCenter.default.post(name: .sandiCallEnded, object: nil)
    }

    // MARK: - Конфигурация

    /// Сохраняет токен/имя и поднимает WS (при токене) либо отключает его (при nil).
    /// Безопасно вызывать повторно (bootstrap / login / logout): один и тот же токен не создаёт
    /// второй сокет; смена токена переподключает и завершает старый звонок.
    func configure(token: String?, myUsername: String?) {
        let cleanToken = token?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.myUsername = myUsername?.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleanToken.isEmpty {
            authToken = nil
            if phase != .idle { end() }
            testCallTask?.cancel()
            testCallTask = nil
            signal.disconnect()
            connected = false
            return
        }

        let tokenChanged = (authToken != cleanToken)
        authToken = cleanToken
        if tokenChanged {
            if phase != .idle { end() }
            // Отложенный проверочный звонок не должен сработать уже под другим аккаунтом.
            testCallTask?.cancel()
            testCallTask = nil
        }
        signal.connect(token: cleanToken)
    }

    /// Штатное отключение (выход из аккаунта, истечение сессии).
    func disconnect() {
        testCallTask?.cancel()
        testCallTask = nil
        if phase != .idle { end() }
        signal.disconnect()
        connected = false
    }

    private func handleConnectionState(_ isUp: Bool) {
        if connected != isUp { connected = isUp }
    }

    /// WS оборвался не по нашей воле. Если в этот момент шёл звонок — сервер уже завершил его
    /// (OnDisconnectedAsync → EndCall "offline"), поэтому локально показываем итог и освобождаем медиа.
    private func handleConnectionLost() {
        connected = false
        guard phase != .idle else { return }
        // Проверочный звонок локальный — обрыв WS его не завершает.
        if isTest { return }
        // Уже показываем уведомление о завершении/ошибке — не перетираем его.
        if errorText != nil, callId == nil, connectedAt == nil { return }
        finishWithNotice("Связь с сервером потеряна")
    }

    // MARK: - Исходящий звонок

    /// Запуск исходящего звонка. Синхронный (удобно вызывать из кнопки): сразу переводит оверлей
    /// в `.outgoing`, а `CallStart` отправляет в фоне. Если WS нет или сервер вернул `error:...`,
    /// оверлей покажет ошибку и кнопку «Закрыть».
    func startCall(to username: String, video: Bool) {
        let target = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !target.isEmpty, !isBusy else { return }

        Haptics.light()
        prepareCall(peer: target, video: video, incomingVideo: video, newPhase: .outgoing)
        // Гудки «туу… туу…», пока собеседник не ответит; остановятся в accept/handleAccepted/
        // failBeforeStart/finishWithNotice/resetCall (все они зовут cancelTimers → stopRingLoop).
        startRingbackLoop()
        let attempt = callAttempt
        guard connected, signal.isConnected else {
            failBeforeStart("Нет связи с сервером Sandi. Попробуйте ещё раз.")
            return
        }
        if let me = myUsername, me.caseInsensitiveCompare(target) == .orderedSame {
            failBeforeStart("Нельзя позвонить самому себе")
            return
        }

        statusText = video ? "Видеозвонок… ждём ответа" : "Звоним… ждём ответа"
        UIApplication.shared.isIdleTimerDisabled = true
        loadPeerAvatar(target)

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.signal.invoke(target: "CallStart", arguments: [target, video])
                let raw = (result as? String) ?? ""

                // Пока ждали ответ, пользователь мог нажать «Завершить» (или перезвонить) —
                // тогда гасим этот звонок на сервере, а результат не применяем к новому состоянию.
                guard self.callAttempt == attempt, self.phase == .outgoing, self.peer == target, self.callId == nil else {
                    if !raw.isEmpty, !raw.hasPrefix("error:") {
                        self.signal.send(target: "CallEnd", arguments: [raw, "ended"])
                    }
                    return
                }
                if raw.hasPrefix("error:") {
                    let message = String(raw.dropFirst("error:".count))
                    self.failBeforeStart(message.isEmpty ? "Не удалось позвонить" : message)
                    return
                }
                guard !raw.isEmpty else {
                    self.failBeforeStart("Не удалось позвонить")
                    return
                }
                self.callId = raw
                // События, пришедшие раньше completion CallStart, применяем сейчас.
                if self.earlyEndedId == raw {
                    self.finishWithNotice(self.endReasonText(self.earlyEndedReason))
                    return
                }
                if self.earlyAcceptedId == raw {
                    self.handleAccepted(id: raw)
                    return
                }
                self.statusText = video ? "Видеозвонок… ждём ответа" : "Звоним… ждём ответа"
                self.scheduleCallTimeout(seconds: Self.ringTimeout)
            } catch {
                guard self.phase == .outgoing, self.callId == nil, self.errorText == nil else { return }
                self.failBeforeStart("Не удалось позвонить. Проверьте связь.")
            }
        }
    }

    /// Ошибка до установления звонка (нет связи, сервер вернул `error:...`, нельзя позвонить себе).
    /// Фаза остаётся `.outgoing`, чтобы оверлей показал текст ошибки и «Закрыть».
    private func failBeforeStart(_ message: String) {
        cancelTimers()
        callId = nil
        connectedAt = nil
        remoteFrame = nil
        localFrame = nil
        errorText = message
        statusText = message
        UIApplication.shared.isIdleTimerDisabled = false
        Haptics.error()
    }

    // MARK: - Входящий звонок

    private func handleIncoming(id: String, from: String, video wantsVideo: Bool) {
        if callId == id, phase != .idle { return } // дубль того же входящего
        if isBusy {
            signal.send(target: "CallEnd", arguments: [id, "busy"])
            return
        }

        Haptics.medium()
        prepareCall(peer: from, video: wantsVideo, incomingVideo: wantsVideo, newPhase: .incoming)
        // Запоминаем id: опрос /calls не пришлёт по нему «Пропущенный звонок» повторно.
        rememberHandledCall(id)
        callId = id
        statusText = wantsVideo ? "Входящий видеозвонок" : "Входящий звонок"
        UIApplication.shared.isIdleTimerDisabled = true
        loadPeerAvatar(from)
        scheduleCallTimeout(seconds: Self.ringTimeout)
        startRingLoop()
        // Приложение свёрнуто/экран выключен — системное уведомление (звук разбудит, тап откроет оверлей).
        // В foreground входящий и так показывается экраном поверх приложения.
        if UIApplication.shared.applicationState != .active {
            NotificationRuntime.shared.send(
                title: "Входящий звонок",
                subtitle: "@" + from,
                body: wantsVideo ? "Видеозвонок · нажмите, чтобы ответить" : "Аудиозвонок · нажмите, чтобы ответить",
                sound: true,
                userInfo: ["kind": "call", "callId": id, "peer": from, "title": "@" + from]
            )
        }
    }

    /// Принять входящий. `video == true` — «Принять с видео» (включаем камеру); `false` — только звук.
    /// Для входящего видеозвонка, принятого без камеры, видео собеседника всё равно показывается.
    func accept(video: Bool) {
        guard phase == .incoming, let id = callId else { return }
        cancelCallTimeout()
        stopRingLoop()
        self.video = video
        errorText = nil
        statusText = "Соединяем…"
        connectedAt = Date()
        phase = .active
        UIApplication.shared.isIdleTimerDisabled = true
        Haptics.success()

        // Проверочный звонок: ничего не отправляем на сервер и не запускаем микрофон/камеру.
        // Таймер идёт, кнопки «Микрофон/Динамик/Завершить» работают локально.
        if isTest {
            statusText = "Проверочный звонок"
            return
        }

        let wantsVideo = video
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                _ = try await self.signal.invoke(target: "CallAccept", arguments: [id])
            } catch {
                guard self.phase == .active, self.callId == id else { return }
                self.finishWithNotice("Не удалось принять звонок")
                return
            }
            guard self.phase == .active, self.callId == id else { return }
            await self.startMedia(video: wantsVideo)
        }
    }

    /// Отклонить входящий звонок (`CallEnd(id, "declined")`).
    func decline() {
        guard phase == .incoming else { return }
        end()
    }

    /// Завершить текущий звонок / закрыть уведомление о завершении.
    func end() {
        guard phase != .idle else { return }
        let id = callId
        let reason: String = (phase == .incoming) ? "declined" : "ended"
        if let id, !isTest {
            signal.send(target: "CallEnd", arguments: [id, reason])
        }
        finishLocalEnd()
    }

    private func finishLocalEnd() {
        Haptics.light()
        resetCall()
    }

    // MARK: - События сервера

    private func handleEvent(_ target: String, _ arguments: [Any]) {
        switch target {
        case "callIncoming":
            guard arguments.count >= 3,
                  let id = arguments[0] as? String,
                  let from = arguments[1] as? String else { return }
            let wantsVideo = (arguments[2] as? Bool) ?? false
            handleIncoming(id: id, from: from, video: wantsVideo)

        case "callAccepted":
            guard let id = arguments.first as? String else { return }
            handleAccepted(id: id)

        case "callEnded":
            guard let id = arguments.first as? String else { return }
            var reason = "ended"
            if arguments.count > 1, let value = arguments[1] as? String { reason = value }
            handleEnded(id: id, reason: reason)

        case "callAudio":
            guard phase == .active, connectedAt != nil,
                  let base64 = arguments.first as? String,
                  let pcm = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
                  !pcm.isEmpty else { return }
            audioEngine.play(pcm: pcm)

        case "callVideo":
            guard phase == .active, connectedAt != nil, video || incomingVideo else { return }
            guard let base64 = arguments.first as? String,
                  let jpeg = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
                  let image = UIImage(data: jpeg) else { return }
            remoteFrame = image

        default:
            break
        }
    }

    private func handleAccepted(id: String) {
        // CallStart ещё не вернул id — придержим событие до его completion.
        if callId == nil, phase == .outgoing, errorText == nil {
            earlyAcceptedId = id
            return
        }
        guard phase == .outgoing, callId == id, connectedAt == nil else { return }
        cancelCallTimeout()
        stopRingLoop() // собеседник ответил — гудки долой, дальше медиа
        phase = .active
        connectedAt = Date()
        errorText = nil
        statusText = ""
        UIApplication.shared.isIdleTimerDisabled = true
        Haptics.success()

        let wantsVideo = video
        Task { @MainActor [weak self] in
            guard let self, self.phase == .active, self.callId == id else { return }
            await self.startMedia(video: wantsVideo)
        }
    }

    private func handleEnded(id: String, reason: String) {
        guard phase != .idle else { return }
        // CallStart ещё не вернул id — придержим событие до его completion.
        if callId == nil, phase == .outgoing, errorText == nil {
            earlyEndedId = id
            earlyEndedReason = reason
            return
        }
        guard callId == id else { return }
        finishWithNotice(endReasonText(reason))
    }

    private func endReasonText(_ reason: String) -> String {
        switch reason {
        case "declined":
            return phase == .incoming ? "Пропущенный звонок" : "Звонок отклонён"
        case "busy":
            return "Собеседник занят"
        case "offline":
            return phase == .incoming ? "Звонок отменён" : "Собеседник пропал из сети"
        case "answered-elsewhere":
            return "Ответили на другом устройстве"
        case "no-answer":
            return phase == .incoming ? "Пропущенный звонок" : "Нет ответа"
        default:
            if phase == .incoming { return "Пропущенный звонок" }
            if phase == .outgoing { return "Звонок отменён" }
            return "Звонок завершён"
        }
    }

    // MARK: - Завершение и сброс

    /// Показывает итог звонка (собеседник отклонил/занят/пропал/завершил, нет ответа, обрыв WS):
    /// медиа сразу освобождается, оверлей показывает сообщение и «Закрыть»; через ~2.4 с закрывается сам.
    private func finishWithNotice(_ message: String) {
        // Сначала сообщаем keep-alive, что звонок закончился (фаза ещё не idle), затем гасим медиа.
        postCallEndedIfNeeded()
        cancelTimers()
        stopMedia()
        callId = nil
        connectedAt = nil
        remoteFrame = nil
        localFrame = nil
        muted = false
        statusText = message
        errorText = message
        UIApplication.shared.isIdleTimerDisabled = false
        Haptics.error()
        scheduleNoticeDismiss()
    }

    /// Кнопка «Закрыть» у ошибки/итога. Во время живого звонка (на случай нефатальной ошибки)
    /// только прячет текст; в остальных случаях завершает/сбрасывает звонок.
    func dismissError() {
        guard errorText != nil else { return }
        if phase == .active, connectedAt != nil {
            errorText = nil
            return
        }
        if let id = callId, !isTest {
            let reason: String = (phase == .incoming) ? "declined" : "ended"
            signal.send(target: "CallEnd", arguments: [id, reason])
        }
        Haptics.light()
        resetCall()
    }

    private func scheduleNoticeDismiss() {
        noticeTask?.cancel()
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.noticeDurationNanos)
            guard !Task.isCancelled, let self else { return }
            guard self.errorText != nil, self.callId == nil, self.connectedAt == nil else { return }
            self.resetCall()
        }
    }

    private func cancelTimers() {
        callTimeoutTask?.cancel()
        callTimeoutTask = nil
        noticeTask?.cancel()
        noticeTask = nil
        stopRingLoop()
    }

    private func cancelCallTimeout() {
        callTimeoutTask?.cancel()
        callTimeoutTask = nil
    }

    /// Полный сброс в `.idle`: останавливает медиа, таймеры, отпускает экран и очищает поля.
    private func resetCall() {
        // Любой сброс из активной/входящей фазы = звонок закончился (end/decline/таймаут/ошибка/обрыв).
        postCallEndedIfNeeded()
        callAttempt += 1
        earlyAcceptedId = nil
        earlyEndedId = nil
        earlyEndedReason = "ended"
        cancelTimers()
        testCallTask?.cancel()
        testCallTask = nil
        avatarTask?.cancel()
        avatarTask = nil
        stopMedia()
        phase = .idle
        callId = nil
        connectedAt = nil
        peer = ""
        video = false
        incomingVideo = false
        statusText = ""
        errorText = nil
        muted = false
        speaker = true
        remoteFrame = nil
        localFrame = nil
        peerAvatar = nil
        cameraFront = true
        isTest = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Сброс полей перед новым звонком; `newPhase` — `.outgoing` или `.incoming`.
    private func prepareCall(peer: String, video: Bool, incomingVideo: Bool, newPhase: CallPhase) {
        callAttempt += 1
        callEndedPosted = false
        earlyAcceptedId = nil
        earlyEndedId = nil
        earlyEndedReason = "ended"
        cancelTimers()
        testCallTask?.cancel()
        testCallTask = nil
        avatarTask?.cancel()
        avatarTask = nil
        stopMedia()
        isTest = false
        self.peer = peer
        self.video = video
        self.incomingVideo = incomingVideo
        callId = nil
        connectedAt = nil
        muted = false
        speaker = true
        remoteFrame = nil
        localFrame = nil
        errorText = nil
        peerAvatar = nil
        cameraFront = true
        statusText = ""
        phase = newPhase
    }

    // MARK: - Таймаут 45 с

    private func scheduleCallTimeout(seconds: TimeInterval) {
        callTimeoutTask?.cancel()
        let expectedId = callId
        callTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(1, seconds) * 1_000_000_000))
            guard !Task.isCancelled, let self, let expectedId, self.callId == expectedId else { return }

            if self.phase == .incoming {
                // Не ответили: сообщаем серверу «no-answer» и тихо убираем входящий.
                // Проверочный звонок локальный — серверу ничего не шлём.
                if !self.isTest {
                    self.signal.send(target: "CallEnd", arguments: [expectedId, "no-answer"])
                }
                self.resetCall()
            } else if self.phase == .outgoing, self.connectedAt == nil {
                if !self.isTest {
                    self.signal.send(target: "CallEnd", arguments: [expectedId, "no-answer"])
                }
                self.finishWithNotice("Нет ответа")
            }
        }
    }

    // MARK: - Медиа: запуск

    private func wireMediaCallbacks() {
        audioEngine.onPCM = { [weak self] pcm in
            // Аудиопоток: base64 считаем здесь же, в MainActor отправляем только готовую строку.
            let base64 = pcm.base64EncodedString()
            Task { @MainActor [weak self] in
                self?.sendAudioFrame(base64)
            }
        }
        videoEngine.onFrame = { [weak self] jpeg in
            let base64 = jpeg.base64EncodedString()
            Task { @MainActor [weak self] in
                self?.sendVideoFrame(jpeg, base64: base64)
            }
        }
    }

    private func sendAudioFrame(_ base64: String) {
        guard phase == .active, connectedAt != nil, !muted, let id = callId, signal.isConnected else { return }
        signal.send(target: "CallAudio", arguments: [id, base64])
    }

    private func sendVideoFrame(_ jpeg: Data, base64: String) {
        guard phase == .active, connectedAt != nil, video, let id = callId, signal.isConnected else { return }
        localFrame = UIImage(data: jpeg)
        signal.send(target: "CallVideo", arguments: [id, base64])
    }

    /// Запуск медиа после установления звонка (после `CallAccept` у входящего или `callAccepted` у исходящего).
    /// Аудио и видео запускаются независимо: отказ камеры переводит звонок в аудио-режим, отказ микрофона
    /// оставляет приём звука; звонок при этом не обрывается.
    private func startMedia(video wantsVideo: Bool) async {
        guard phase == .active, connectedAt != nil else { return }
        let activeCallId = callId

        // 1. Микрофон. Просим разрешение (iOS 17+ API); при отказе запускаем только воспроизведение.
        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard phase == .active, callId == activeCallId, connectedAt != nil else { return }

        NotificationCenter.default.post(name: CallMediaNotifications.willStartRecording, object: nil)
        do {
            try audioEngine.start(speaker: speaker, capture: micGranted)
            if !micGranted {
                statusText = "Нет доступа к микрофону — вас не слышно"
                Haptics.error()
            }
        } catch {
            statusText = "Не удалось запустить звук звонка"
            Haptics.error()
        }

        // 2. Камера — только если звонок видео и пользователь выбрал видео.
        guard wantsVideo, phase == .active, callId == activeCallId, connectedAt != nil else { return }
        let cameraGranted = await requestCameraAccess()
        guard phase == .active, callId == activeCallId, connectedAt != nil else { return }

        if cameraGranted {
            do {
                try await videoEngine.start(rotationAngle: captureRotationAngle())
                guard phase == .active, callId == activeCallId else {
                    videoEngine.stop()
                    return
                }
                cameraFront = true
            } catch {
                // Пока запускали камеру, звонок могли завершить — не трогаем уже сброшенное состояние.
                guard phase == .active, callId == activeCallId else { return }
                video = false
                statusText = "Камера недоступна — звонок идёт без видео"
                Haptics.error()
            }
        } else {
            guard phase == .active, callId == activeCallId else { return }
            video = false
            statusText = "Нет доступа к камере — звонок идёт без видео"
            Haptics.error()
        }
    }

    private func stopMedia() {
        audioEngine.stop()
        videoEngine.stop()
    }

    private func requestCameraAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    /// Угол поворота буферов камеры под текущую ориентацию интерфейса.
    /// 90° — портрет (iPhone), 0/180 — ландшафт, 270° — портрет вверх ногами (iPad).
    private func captureRotationAngle() -> CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        switch active?.interfaceOrientation {
        case .landscapeLeft:
            return 180
        case .landscapeRight:
            return 0
        case .portraitUpsideDown:
            return 270
        default:
            return 90
        }
    }

    // MARK: - Управление во время звонка

    func toggleMute() {
        guard phase != .idle else { return }
        muted.toggle()
        Haptics.selection()
    }

    func toggleSpeaker() {
        guard phase != .idle else { return }
        speaker.toggle()
        Haptics.selection()
        audioEngine.setSpeaker(speaker)
    }

    func flipCamera() {
        guard phase == .active, video else { return }
        // Проверочный звонок: камеры нет — кнопка не должна ругаться «Не удалось переключить камеру».
        if isTest { return }
        Haptics.selection()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let front = await self.videoEngine.flip()
            guard self.phase == .active, self.video else { return }
            if let front {
                self.cameraFront = front
            } else {
                self.statusText = "Не удалось переключить камеру"
                Haptics.error()
            }
        }
    }

    // MARK: - Аватар собеседника

    /// Тихо подтягивает аватар по `GET /users/{username}` (как в чате). Ошибку игнорируем:
    /// звонок важнее картинки, при отсутствии аватара показываются инициалы.
    private func loadPeerAvatar(_ username: String) {
        peerAvatar = nil
        avatarTask?.cancel()
        avatarTask = nil
        guard let token = authToken, !token.isEmpty else { return }
        let path = "/users/" + API.pathEncoded(username)
        let expected = username
        avatarTask = Task { @MainActor [weak self] in
            guard let self else { return }
            guard let profile: UserProfile = try? await API.request("GET", path, token: token) else { return }
            guard self.phase != .idle, self.peer == expected else { return }
            self.peerAvatar = profile.avatar
        }
    }
}

// MARK: - UI: глобальный оверлей звонка

/// Глобальный оверлей: входящий вызов или экран звонка. Подключается один раз в RootView:
/// `.overlay { CallOverlayHost() }`. Сам читает `CallCenter.shared` и ничего не требует из окружения.
struct CallOverlayHost: View {
    @ObservedObject private var center = CallCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if center.phase == .incoming {
                CallIncomingView(center: center)
                    .transition(.opacity)
            } else if center.phase == .outgoing || center.phase == .active {
                CallScreenView(center: center)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : Motion.appear, value: center.phase)
        .allowsHitTesting(center.phase != .idle)
    }
}

// MARK: - Входящий вызов

private struct CallIncomingView: View {
    @ObservedObject var center: CallCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            SandiBackground()
            Color.black.opacity(0.28).ignoresSafeArea()

            VStack(spacing: 14) {
                Spacer(minLength: 8)

                VStack(spacing: 5) {
                    Text("Sandi")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(1.8)
                        .foregroundStyle(Sandi.muted)
                    Text(center.isTest ? "Проверочный звонок" : (center.incomingVideo ? "Входящий видеозвонок" : "Входящий звонок"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(center.isTest ? Sandi.gold : Sandi.text.opacity(0.92))
                }

                CallAvatarView(
                    title: center.peer,
                    imageId: AppModel.avatarImageId(center.peerAvatar),
                    token: center.authToken,
                    emoji: AppModel.avatarEmoji(center.peerAvatar),
                    size: 132,
                    pulsing: !reduceMotion
                )

                VStack(spacing: 6) {
                    Text("@" + center.peer)
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text(center.isTest
                         ? "Проверочный звонок · примите или отклоните — это тест уведомлений и звонков"
                         : (center.incomingVideo
                            ? "Видеозвонок · нажмите «Принять с видео», чтобы включить камеру"
                            : "Аудиозвонок · Sandi"))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                }

                Spacer(minLength: 8)

                VStack(spacing: 12) {
                    if center.incomingVideo {
                        PrimaryButton(title: "Принять с видео", systemImage: "video.fill") {
                            center.accept(video: true)
                        }
                        .accessibilityLabel("Принять видеозвонок")
                    }

                    HStack(spacing: 8) {
                        CallControlButton(
                            systemName: "phone.down.fill",
                            title: "Отклонить",
                            tint: .white,
                            destructive: true,
                            size: 64
                        ) {
                            center.decline()
                        }
                        CallControlButton(
                            systemName: "phone.fill",
                            title: "Принять",
                            tint: .white,
                            active: true,
                            activeTint: Sandi.success,
                            size: 64
                        ) {
                            center.accept(video: false)
                        }
                    }

                    if center.incomingVideo {
                        Text("«Принять» — только звук, без вашей камеры")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.bottom, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Экран звонка (исходящий / активный)

private struct CallScreenView: View {
    @ObservedObject var center: CallCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if center.showsVideo {
                CallVideoView(center: center)
            } else {
                ZStack {
                    SandiBackground()
                    Color.black.opacity(0.2)
                }
                .ignoresSafeArea()
            }

            VStack(spacing: 12) {
                if center.showsVideo {
                    videoHeader
                }
                Spacer(minLength: 0)
                if !center.showsVideo {
                    audioIdentity
                }
                Spacer(minLength: 0)
                footer
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Видео-шапка (имя + таймер + локальное PiP)

    private var videoHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("@" + center.peer)
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                statusBlock(centered: false)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .sandiGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))

            Spacer(minLength: 0)

            // Локальное превью показываем только в активном звонке: пока идёт дозвон,
            // камера ещё не запущена (и появляется после ответа).
            if center.video, center.phase == .active {
                localPreview
            }
        }
    }

    private var localPreview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.08))
            if let frame = center.localFrame {
                Image(uiImage: frame)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 104, height: 140)
                    .scaleEffect(x: center.cameraFront ? -1 : 1, y: 1)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                Image(systemName: "camera.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
            }
        }
        .frame(width: 104, height: 140)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.42), radius: 14, x: 0, y: 8)
        .accessibilityHidden(true)
    }

    // MARK: Аудио-центр (аватар + имя + таймер)

    private var audioIdentity: some View {
        VStack(spacing: 12) {
            CallAvatarView(
                title: center.peer,
                imageId: AppModel.avatarImageId(center.peerAvatar),
                token: center.authToken,
                emoji: AppModel.avatarEmoji(center.peerAvatar),
                size: 132,
                pulsing: center.phase == .outgoing && !reduceMotion
            )
            VStack(spacing: 5) {
                Text("@" + center.peer)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                statusBlock(centered: true)
            }
        }
    }

    /// Таймер (если соединение установлено) и/или статус. Ошибки/итоги показываются отдельной
    /// карточкой внизу, поэтому при `errorText != nil` статус здесь не дублируется.
    @ViewBuilder
    private func statusBlock(centered: Bool) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            if center.phase == .active, center.connectedAt != nil {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(center.durationText)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Sandi.text)
                        .contentTransition(.numericText())
                }
                if !center.statusText.isEmpty {
                    Text(center.statusText)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.gold)
                        .multilineTextAlignment(centered ? .center : .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if center.errorText == nil, !center.statusText.isEmpty {
                Text(center.statusText)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(centered ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Низ: ошибка/итог или кнопки управления

    @ViewBuilder
    private var footer: some View {
        if let message = center.errorText {
            VStack(spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Sandi.danger)
                    Text(message)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .sandiGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))

                SoftButton(title: "Закрыть", systemImage: "xmark") {
                    center.dismissError()
                }
            }
            .padding(.horizontal, 4)
        } else {
            controls
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            CallControlButton(
                systemName: center.muted ? "mic.slash.fill" : "mic.fill",
                title: "Микрофон",
                tint: center.muted ? .white : Sandi.text,
                active: center.muted,
                activeTint: Sandi.danger,
                size: 58
            ) {
                center.toggleMute()
            }

            CallControlButton(
                systemName: center.speaker ? "speaker.wave.2.fill" : "speaker.fill",
                title: "Динамик",
                tint: center.speaker ? .white : Sandi.text,
                active: center.speaker,
                activeTint: Sandi.accent,
                size: 58
            ) {
                center.toggleSpeaker()
            }

            // В проверочном звонке камеры нет — кнопку не показываем.
            if center.video, !center.isTest {
                CallControlButton(
                    systemName: "arrow.triangle.2.circlepath.camera",
                    title: "Камера",
                    tint: Sandi.text,
                    size: 58
                ) {
                    center.flipCamera()
                }
            }

            CallControlButton(
                systemName: "phone.down.fill",
                title: "Завершить",
                tint: .white,
                destructive: true,
                size: 62
            ) {
                center.end()
            }
        }
        .padding(.horizontal, 2)
    }
}

// MARK: - Видео-слой звонка (remote full-screen + заглушка, пока кадров нет)

private struct CallVideoView: View {
    @ObservedObject var center: CallCenter

    var body: some View {
        ZStack {
            Color.black
            if let frame = center.remoteFrame {
                Image(uiImage: frame)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .transition(.opacity)
            } else {
                placeholder
            }
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: center.remoteFrame != nil)
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Sandi.bg2, Sandi.bg], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 14) {
                CallAvatarView(
                    title: center.peer,
                    imageId: AppModel.avatarImageId(center.peerAvatar),
                    token: center.authToken,
                    emoji: AppModel.avatarEmoji(center.peerAvatar),
                    size: 108,
                    pulsing: center.phase == .outgoing
                )
                HStack(spacing: 6) {
                    Image(systemName: center.errorText != nil ? "exclamationmark.triangle.fill" : "video.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(placeholderText)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(center.errorText != nil ? Sandi.danger : Sandi.muted)
            }
        }
        .ignoresSafeArea()
    }

    private var placeholderText: String {
        if center.errorText != nil {
            return center.phase == .outgoing ? "Звонок не состоялся" : "Звонок завершён"
        }
        // Проверочный звонок локальный: удалённого видео не будет — не пишем «Ожидаем видео…».
        if center.isTest { return "Проверочный звонок" }
        if center.phase == .outgoing { return "Ждём ответа…" }
        return "Ожидаем видео…"
    }
}

// MARK: - Аватар звонка с «волнами» (как у входящего/исходящего вызова)

private struct CallAvatarView: View {
    let title: String
    var imageId: String? = nil
    var token: String? = nil
    var emoji: String? = nil
    var size: CGFloat = 132
    var pulsing: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        ZStack {
            if pulsing, !reduceMotion {
                Circle()
                    .stroke(Sandi.accent.opacity(0.38), lineWidth: 1.5)
                    .frame(width: size * 1.1, height: size * 1.1)
                    .scaleEffect(pulse ? 1.38 : 0.94)
                    .opacity(pulse ? 0 : 0.7)
                Circle()
                    .stroke(Sandi.accent2.opacity(0.28), lineWidth: 1.5)
                    .frame(width: size * 1.1, height: size * 1.1)
                    .scaleEffect(pulse ? 1.62 : 0.94)
                    .opacity(pulse ? 0 : 0.5)
            }
            AvatarView(title: title, imageId: imageId, token: token, size: size, emoji: emoji)
                .shadow(color: Sandi.accent.opacity(0.4), radius: 28, x: 0, y: 14)
        }
        .frame(width: size * 1.7, height: size * 1.7)
        .onAppear { updatePulse() }
        .onChange(of: pulsing) { _, _ in updatePulse() }
        .onChange(of: reduceMotion) { _, _ in updatePulse() }
        .accessibilityHidden(true)
    }

    private func updatePulse() {
        if pulsing, !reduceMotion {
            pulse = false
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                pulse = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) { pulse = false }
        }
    }
}

// MARK: - Круглая кнопка управления звонком

private struct CallControlButton: View {
    let systemName: String
    let title: String
    var tint: Color = Sandi.text
    var active: Bool = false
    var activeTint: Color = Sandi.accent
    var destructive: Bool = false
    var size: CGFloat = 58
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    buttonBackground
                    Image(systemName: systemName)
                        .font(.system(size: size * 0.38, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: size, height: size)
                .contentShape(Circle())
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var buttonBackground: some View {
        if destructive {
            Circle()
                .fill(Sandi.danger)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                .shadow(color: Sandi.danger.opacity(0.5), radius: 16, x: 0, y: 8)
        } else if active {
            Circle()
                .fill(activeTint.opacity(0.92))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
        } else {
            Color.clear
                .sandiGlass(Circle(), interactive: true)
        }
    }
}

// MARK: - История звонков

/// Ответ `GET /calls` (Program.cs:672–693): последние 100 звонков пользователя.
private struct CallHistoryEntry: Decodable, Identifiable {
    let id: String
    let video: Bool
    let startedAt: String
    let seconds: Int
    let status: String
    let username: String
    let avatar: String?
    let incoming: Bool
}

/// Лист «Звонки»: история из `GET /calls`, тап по строке открывает чат,
/// кнопка в строке — позвонить (лист закрывается, звонок стартует через 0.35 с).
struct CallsHistoryView: View {
    var isTab: Bool = false
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var items: [CallHistoryEntry] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 8) {
                    content
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .animation(reduceMotion ? nil : Motion.soft, value: items.map { $0.id })
            }
            .refreshable { await load() }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        // Если лист открыт поверх RootView, входящий звонок должен быть виден и здесь,
        // а не только под шторкой: глобальный оверлей RootView остаётся нижним слоем.
        .overlay { CallOverlayHost() }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task { await load() }
    }

    // MARK: Шапка

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Звонки")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("История аудио- и видеозвонков")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
            }
            Spacer(minLength: 6)
            GlassIconButton(systemName: "arrow.clockwise", size: 42) {
                Task { await load() }
            }
            .accessibilityLabel("Обновить историю звонков")
            if !isTab {
                GlassIconButton(systemName: "xmark", size: 42) {
                    dismiss()
                }
                .accessibilityLabel("Закрыть")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.92), Sandi.bg.opacity(0.72), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        if loading && items.isEmpty {
            VStack(spacing: 12) {
                ProgressView().tint(Sandi.accent)
                Text("Загружаем звонки…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 34)
        } else if let message = errorText, items.isEmpty {
            VStack(spacing: 12) {
                ErrorBanner(text: message)
                PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise", loading: loading) {
                    Task { await load() }
                }
            }
            .padding(.top, 18)
        } else if items.isEmpty {
            EmptyStateView(
                icon: "phone",
                title: "Пока нет звонков",
                subtitle: "Позвоните из любого чата — история появится здесь."
            )
            .padding(.top, 26)
        } else {
            if let message = errorText {
                VStack(spacing: 10) {
                    ErrorBanner(text: message)
                    SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                        Task { await load() }
                    }
                }
                .padding(.bottom, 2)
            }
            ForEach(items) { item in
                CallHistoryRow(
                    item: item,
                    token: model.token,
                    onOpen: { openChat(item) },
                    onCall: { call(item) }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: Загрузка

    private func load() async {
        guard let token = model.token, !token.isEmpty else {
            errorText = "Нужно войти в аккаунт"
            loading = false
            return
        }
        if items.isEmpty { loading = true }
        errorText = nil
        do {
            let rows: [CallHistoryEntry] = try await API.request("GET", "/calls", token: token)
            items = rows
        } catch let error as APIError {
            errorText = error.message
        } catch {
            errorText = "Не удалось загрузить историю звонков"
        }
        loading = false
    }

    // MARK: Действия

    /// Тап по строке: закрыть лист, через 0.35 с открыть чат с этим пользователем.
    private func openChat(_ item: CallHistoryEntry) {
        Haptics.light()
        let target = ChatTarget(kind: .dm(item.username), title: item.username, subtitle: "Sandi")
        let appModel = model
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            appModel.openChat(target)
        }
    }

    /// «Позвонить» из строки: закрыть лист, через 0.35 с запустить звонок того же типа (аудио/видео).
    private func call(_ item: CallHistoryEntry) {
        guard !CallCenter.shared.isBusy else {
            Haptics.error()
            model.showToast("Уже идёт звонок", icon: "phone.fill", color: Sandi.gold)
            return
        }
        Haptics.medium()
        let username = item.username
        let wantsVideo = item.video
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            CallCenter.shared.startCall(to: username, video: wantsVideo)
        }
    }
}

// MARK: - Строка истории звонков

private struct CallHistoryRow: View {
    let item: CallHistoryEntry
    let token: String?
    let onOpen: () -> Void
    let onCall: () -> Void

    private var isMissedIncoming: Bool {
        item.incoming && (item.status == "missed" || item.status == "canceled" || item.status == "declined")
    }

    private var isMissedOutgoing: Bool {
        !item.incoming && (item.status == "missed" || item.status == "no-answer")
    }

    private var isMissed: Bool { isMissedIncoming || isMissedOutgoing }

    private var directionIcon: String {
        if isMissedIncoming { return "phone.down.fill" }
        return item.incoming ? "phone.arrow.down.left" : "phone.arrow.up.right"
    }

    private var directionColor: Color {
        if isMissed { return Sandi.danger }
        return item.incoming ? Sandi.success : Sandi.accent3
    }

    private var directionLabel: String {
        if isMissedIncoming { return "Пропущенный" }
        if isMissedOutgoing { return "Без ответа" }
        return item.incoming ? "Входящий" : "Исходящий"
    }

    private var outcomeText: String {
        switch item.status {
        case "answered":
            return CallFormat.clock(Double(item.seconds))
        case "missed":
            return item.incoming ? "Пропущен" : "Нет ответа"
        case "declined":
            return "Отклонён"
        case "busy":
            return "Занято"
        case "canceled":
            return item.incoming ? "Пропущен" : "Отменён"
        case "ringing":
            return "Звонок…"
        default:
            return "Завершён"
        }
    }

    private var outcomeColor: Color {
        if isMissed { return Sandi.danger }
        if item.status == "answered" { return Sandi.muted }
        return Sandi.faint
    }

    private var mediaLabel: String {
        item.video ? "видео" : "аудио"
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onOpen) {
                HStack(spacing: 11) {
                    avatar
                    VStack(alignment: .leading, spacing: 3) {
                        Text("@" + item.username)
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Image(systemName: item.video ? "video.fill" : "phone.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("\(directionLabel) · \(mediaLabel)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isMissed ? Sandi.danger.opacity(0.9) : Sandi.muted)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(Fmt.shortTime(item.startedAt))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                        Text(outcomeText)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(outcomeColor)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 9)
                .padding(.leading, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.985))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(item.username), \(directionLabel), \(item.video ? "видеозвонок" : "аудиозвонок"), \(outcomeText), \(Fmt.shortTime(item.startedAt))")

            Button(action: onCall) {
                Image(systemName: item.video ? "video.fill" : "phone.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Sandi.success)
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
                    .sandiGlass(Circle(), interactive: true)
            }
            .buttonStyle(PressScaleStyle(scale: 0.92))
            .padding(.trailing, 7)
            .accessibilityLabel(item.video ? "Видеозвонок" : "Позвонить")
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.075), lineWidth: 0.7)
        )
    }

    private var avatar: some View {
        ZStack(alignment: .bottomTrailing) {
            AvatarView(
                title: item.username,
                imageId: AppModel.avatarImageId(item.avatar),
                token: token,
                size: 46,
                emoji: AppModel.avatarEmoji(item.avatar)
            )
            ZStack {
                Circle().fill(Sandi.bg2)
                Image(systemName: directionIcon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(directionColor)
            }
            .frame(width: 20, height: 20)
            .overlay(Circle().strokeBorder(Sandi.bg, lineWidth: 2))
            .offset(x: 3, y: 3)
        }
        .frame(width: 52, height: 52)
    }
}
