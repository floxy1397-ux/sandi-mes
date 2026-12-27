import Foundation
import UIKit
import SwiftUI
import UserNotifications
import AVFoundation
import AudioToolbox

// MARK: - Фоновая доставка Sandi (без APNs / платного Apple Developer)
//
// Как это работает на бесплатной подписи:
//   • `BackgroundKeepAlive` играет в фоне тихий WAV (UIBackgroundModes: audio уже есть в Info.plist),
//     поэтому iOS не усыпляет процесс, пока приложение свёрнуто/экран выключен;
//   • `BackgroundAlertPoller` держит long-poll `GET /alerts/wait?after=` (сообщения, группы, каналы)
//     и раз в ~15 с опрашивает `GET /calls` (пропущенные звонки);
//   • `NotificationRuntime` показывает системные локальные уведомления (баннер + звук даже в foreground)
//     и роутит тап: чат / вкладка «Звонки» / список уведомлений;
//   • входящие звонки в фоне приходят по уже существующему WebSocket (`CallCenter`): он остаётся живым
//     благодаря keep-alive; если процесс был убит — звонок станет пропущенным и придёт из `/calls`.
//
// Публичные типы файла: `NotificationRuntime`, `NotificationRoute`, `BackgroundKeepAlive`,
// `BackgroundAlertPoller`, расширение `Notification.Name` (`sandiCallEnded`, `sandiWillStartRecording`).

extension Notification.Name {
    /// CallCenter сообщает, что звонок завершён/отменён/сорвался (для возобновления keep-alive).
    static let sandiCallEnded = Notification.Name("sandi.call.ended")
    /// То же имя, что у `NativeAudioSessionCoordinator` (MediaNative) и `CallMediaNotifications`:
    /// запись/звонок забирают аудиосессию — silent-player нужно отпустить.
    static let sandiWillStartRecording = Notification.Name("sandi.native.media.willStartRecording")
}

// MARK: - Маршрут открытия по тапу уведомления

enum NotificationRoute: Equatable {
    case chat(ChatTarget)
    case calls
    case notifications

    /// key из `/alerts/wait`: `#g<id>` — группа, `#c<id>` — канал, иначе username (личка).
    static func fromAlertKey(_ key: String, title: String?) -> NotificationRoute? {
        let cleanTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if key.hasPrefix("#g"), let id = Int64(key.dropFirst(2)) {
            return .chat(ChatTarget(kind: .group(id), title: cleanTitle.isEmpty ? "Группа" : cleanTitle, subtitle: "группа"))
        }
        if key.hasPrefix("#c"), let id = Int64(key.dropFirst(2)) {
            return .chat(ChatTarget(kind: .channel(id), title: cleanTitle.isEmpty ? "Канал" : cleanTitle, subtitle: "канал"))
        }
        var user = key
        if user.hasPrefix("@") { user.removeFirst() }
        guard !user.isEmpty else { return nil }
        return .chat(ChatTarget(kind: .dm(user), title: cleanTitle.isEmpty ? "@" + user : cleanTitle, subtitle: "Sandi"))
    }
}

// MARK: - Локальные уведомления и роутинг

/// Единственная точка локальных уведомлений: делегат `UNUserNotificationCenter`, отправка,
/// бейдж, разрешения и отложенный маршрут для тапа (в т.ч. при холодном старте).
@MainActor
final class NotificationRuntime: NSObject, UNUserNotificationCenterDelegate, ObservableObject {
    static let shared = NotificationRuntime()

    /// Разрешение на уведомления запрещено пользователем (показываем алерт в настройках).
    @Published private(set) var permissionDenied = false
    /// Текущий статус авторизации (для диагностики/настроек).
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    /// Вызывается при тапе по уведомлению (на главном потоке). RootView назначает обработчик,
    /// чтобы открыть чат / вкладку «Звонки» / список уведомлений.
    var onOpen: (@MainActor (NotificationRoute) -> Void)?

    /// Маршрут, сохранённый до того, как UI был готов его обработать (холодный старт).
    private(set) var pendingRoute: NotificationRoute?

    private var configured = false
    private var didKickOffAuth = false

    private enum Keys {
        static let authAsked = "sandi.notifAuthAsked"
        static let badge = "sandi.badgeCount"
    }

    private override init() {
        super.init()
    }

    // MARK: Конфигурация

    /// Настраивает делегат, категорию звонка и один раз запрашивает разрешение.
    /// Безопасно вызывать повторно (AppModel.init, RootView.task, старт фоновых сервисов).
    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        if !configured {
            configured = true
            center.setNotificationCategories([
                UNNotificationCategory(identifier: "SandiCall", actions: [], intentIdentifiers: [], options: [])
            ])
        }
        if !didKickOffAuth {
            didKickOffAuth = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.prepareAuthorization()
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.refreshStatus()
            }
        }
    }

    /// На симуляторе не показываем системный запрос при старте: он перекрыл бы QA-скриншоты
    /// (`ios-sim.yml`). Там разрешение запрашивается по кнопке «Проверить уведомление»
    /// (`ensureAuthorized`) или при `SANDI_QA_NOTIF=1`.
    private var shouldAutoRequestAuthorization: Bool {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SANDI_QA_NOTIF"] == "1"
        #else
        return true
        #endif
    }

    private func prepareAuthorization() async {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        if shouldAutoRequestAuthorization, settings.authorizationStatus == .notDetermined {
            let asked = UserDefaults.standard.bool(forKey: Keys.authAsked)
            if !asked {
                UserDefaults.standard.set(true, forKey: Keys.authAsked)
                _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
                settings = await center.notificationSettings()
            }
        }
        apply(settings)
    }

    private func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        apply(settings)
    }

    private func apply(_ settings: UNNotificationSettings) {
        authorizationStatus = settings.authorizationStatus
        permissionDenied = settings.authorizationStatus == .denied
    }

    /// Гарантирует, что разрешение есть (при `.notDetermined` покажет системный запрос).
    /// Возвращает `false`, если пользователь запретил уведомления — тогда показываем алерт с переходом в Настройки.
    @discardableResult
    func ensureAuthorized() async -> Bool {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            apply(settings)
            return true
        case .denied:
            apply(settings)
            return false
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            settings = await center.notificationSettings()
            apply(settings)
            return granted
        @unknown default:
            apply(settings)
            return true
        }
    }

    /// Открыть системные настройки приложения (уведомления).
    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: Отправка

    /// Локальное уведомление: баннер + звук (даже когда приложение открыто), `.timeSensitive`,
    /// группировка по чату/звонку. `userInfo`:
    ///   - сообщение: `["kind": "message", "key": <key из /alerts/wait>, "title": ...]`
    ///   - входящий звонок: `["kind": "call", "callId": <id>, ...]`
    ///   - пропущенный звонок: `["kind": "call", "username": <user>, ...]`
    ///   - проверка: `["kind": "notice"]`
    func send(title: String, subtitle: String? = nil, body: String, sound: Bool = true, userInfo: [AnyHashable: Any] = [:]) {
        let content = UNMutableNotificationContent()
        content.title = title
        if let subtitle, !subtitle.isEmpty { content.subtitle = subtitle }
        content.body = body
        content.sound = sound ? .default : nil
        content.interruptionLevel = .timeSensitive
        content.userInfo = userInfo

        let kind = (userInfo["kind"] as? String) ?? ""
        if kind == "call" {
            content.categoryIdentifier = "SandiCall"
            content.threadIdentifier = "sandi.calls"
        } else if let key = userInfo["key"] as? String, !key.isEmpty {
            content.threadIdentifier = "sandi." + key
        } else {
            content.threadIdentifier = "sandi.notifications"
        }

        let request = UNNotificationRequest(identifier: "sandi-" + UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    // MARK: Бейдж

    func setBadge(_ n: Int) {
        let value = max(0, n)
        UserDefaults.standard.set(value, forKey: Keys.badge)
        UNUserNotificationCenter.current().setBadgeCount(value) { _ in }
    }

    /// +1 к счётчику на иконке (фоновые сообщения/пропущенные звонки).
    func bumpBadge() {
        setBadge(UserDefaults.standard.integer(forKey: Keys.badge) + 1)
    }

    func clearBadge() {
        setBadge(0)
    }

    // MARK: Маршрут тапа

    func consumePendingRoute() -> NotificationRoute? {
        defer { pendingRoute = nil }
        return pendingRoute
    }

    func clearPendingRoute() {
        pendingRoute = nil
    }

    private func didReceiveTap(kind: String?, key: String?, username: String?, title: String?) {
        let route: NotificationRoute?
        if let username, !username.isEmpty {
            // Пропущенный звонок: открываем чат с этим человеком.
            var user = username
            if user.hasPrefix("@") { user.removeFirst() }
            let name = (title?.isEmpty == false) ? title! : "@" + user
            route = .chat(ChatTarget(kind: .dm(user), title: name, subtitle: "Sandi"))
        } else if kind == "message", let key, !key.isEmpty {
            route = NotificationRoute.fromAlertKey(key, title: title)
        } else if kind == "call" {
            // Входящий звонок: если он ещё идёт/идёт разговор — просто открываем приложение
            // (оверлей уже поверх). Если звонок уже завершился — открываем вкладку «Звонки».
            let center = CallCenter.shared
            route = (center.incoming || center.isActive || center.isBusy) ? nil : .calls
        } else if kind == "notice" {
            route = .notifications
        } else {
            route = nil
        }
        guard let route else { return }
        pendingRoute = route
        onOpen?(route)
    }

    // MARK: UNUserNotificationCenterDelegate
    // Реализуем completion-handler-варианты (они есть в любом SDK) и не изолируем их,
    // чтобы не зависеть от actor-аннотаций протокола; работа с состоянием — на MainActor.

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Баннер и звук даже в foreground — это нужно для проверки уведомлений/звонков.
        // UIKit требует вызывать completion-handler на главном потоке (иначе возможен краш
        // «Call must be made on main thread» при обновлении снапшота), поэтому подстраховываемся.
        let options: UNNotificationPresentationOptions = [.banner, .sound, .list]
        if Thread.isMainThread {
            completionHandler(options)
        } else {
            DispatchQueue.main.async { completionHandler(options) }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let kind = info["kind"] as? String
        let key = info["key"] as? String
        let username = info["username"] as? String
        let title = info["title"] as? String
        // completion-handler — на главном потоке; разбор тапа — на MainActor.
        if Thread.isMainThread {
            completionHandler()
        } else {
            DispatchQueue.main.async { completionHandler() }
        }
        Task { @MainActor in
            NotificationRuntime.shared.didReceiveTap(kind: kind, key: key, username: username, title: title)
        }
    }
}

// MARK: - Keep-alive: тихий WAV в фоне, чтобы iOS не усыплял процесс

/// Пока приложение свёрнуто/экран выключен, играет тихий зацикленный WAV (volume 0.001).
/// Благодаря `UIBackgroundModes: audio` процесс жив: WebSocket звонков (`CallCenter`) и long-poll
/// `/alerts/wait` продолжают работать, входящие звонки/сообщения приходят в фоне.
///
/// Аккуратность с чужой аудиосессией:
///   • не запускается во время звонка (`CallCenter.isBusy`) — звонок сам держит сессию;
///   • не меняет категорию `.playAndRecord` (идёт запись голосового) — играет под текущей категорией;
///   • `stop()` деактивирует сессию только если мы её держали, нет звонка и категория не `.playAndRecord`;
///   • на `sandi.call.ended` (если приложение в фоне) и на `sandi.native.media.willStartRecording`
///     корректно отпускает/возобновляет silent-player; раз в 2 с проверяет, что он ещё играет
///     (медиа-плееры и запись могут деактивировать сессию — тогда silent-player поднимается заново).
@MainActor
final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()

    private var player: AVAudioPlayer?
    private var desired = false
    private var ownsSession = false
    private var monitorTask: Task<Void, Never>?
    private var resumeTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var lastCallEndedAt: Date?
    /// Когда начиналась запись голосового (не звонок): пока она может идти, не меняем `.playAndRecord`.
    private var lastRecordingStartAt: Date?

    private init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .sandiCallEnded, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleCallEnded()
            }
        })
        observers.append(nc.addObserver(forName: .sandiWillStartRecording, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.releaseForMedia()
            }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            Task { @MainActor [weak self] in
                self?.handleInterruption(note)
            }
        })
    }

    // MARK: Публичное управление

    /// Вызывать при `scenePhase == .background` (или когда приложение уже не активно).
    func start() {
        desired = true
        startMonitor()
        ensurePlaying(forceCategory: false)
    }

    /// Вызывать при `scenePhase == .active` и при выходе из аккаунта.
    func stop() {
        desired = false
        resumeTask?.cancel()
        resumeTask = nil
        monitorTask?.cancel()
        monitorTask = nil
        stopPlayer(deactivate: true)
    }

    var isRunning: Bool { player?.isPlaying == true }

    // MARK: Наблюдатели

    private func handleCallEnded() {
        lastCallEndedAt = Date()
        guard desired else { return }
        resumeTask?.cancel()
        resumeTask = Task { @MainActor [weak self] in
            // Даём CallAudioEngine остановиться и деактивировать сессию.
            _ = try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled, let self, self.desired else { return }
            self.ensurePlaying(forceCategory: true)
        }
    }

    /// Звонок/запись забирает аудиосессию: останавливаем silent-player, но сессию не трогаем.
    private func releaseForMedia() {
        // Если это не звонок (нет активного разговора), значит началась запись голосового:
        // запоминаем время, чтобы не сменить категорию `.playAndRecord` посреди записи.
        if !isCallMediaBusy {
            lastRecordingStartAt = Date()
        }
        player?.stop()
        player = nil
        ownsSession = false
    }

    private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let raw = (info[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .ended {
            let optionsRaw = (info[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            if options.contains(.shouldResume), desired {
                ensurePlaying(forceCategory: false)
            }
        }
    }

    // MARK: Монитор и запуск/остановка плеера

    private func startMonitor() {
        monitorTask?.cancel()
        monitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                _ = try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.monitorTick()
            }
        }
    }

    /// Идёт ли сейчас разговор, который сам держит аудиосессию (микрофон/динамик).
    /// Длящийся дозвон (`.incoming`/`.outgoing`, медиа ещё не запущено) сюда не входит:
    /// в фоне silent-player как раз помогает дожить до ответа/таймаута.
    private var isCallMediaBusy: Bool {
        let center = CallCenter.shared
        return center.isActive && center.connectedAt != nil
    }

    private func monitorTick() {
        guard desired else { return }
        guard UIApplication.shared.applicationState != .active else { return }
        guard !isCallMediaBusy else { return }
        if let player, player.isPlaying { return }
        ensurePlaying(forceCategory: false)
    }

    /// Запускает/перезапускает тихий плеер, если приложение в фоне и идёт не разговор.
    private func ensurePlaying(forceCategory: Bool) {
        guard desired else { return }
        guard UIApplication.shared.applicationState != .active else { return }
        guard !isCallMediaBusy else { return }

        if let player {
            if player.isPlaying { return }
            player.stop()
            self.player = nil
        }

        let session = AVAudioSession.sharedInstance()
        let justEndedCall = lastCallEndedAt.map { Date().timeIntervalSince($0) < 20 } ?? false
        // `.playAndRecord` бывает от записи голосового или от только что завершённого звонка.
        // Меняем категорию, только если уверены, что запись не идёт (после звонка / по явному запросу);
        // иначе играем под текущей категорией — запись не прерывается.
        // Если категория уже `.playback` (например, играет голосовое), не трогаем её: смена options
        // может прервать воспроизведение; silent-player просто подключается к той же сессии.
        let canChangeCategory = forceCategory || justEndedCall || session.category != .playAndRecord
        // Запись голосового может идти до ~2 минут; в это время категорию не трогаем даже после звонка.
        let recordingRecently = lastRecordingStartAt.map { Date().timeIntervalSince($0) < 150 } ?? false
        let recordingInProgress = session.category == .playAndRecord && recordingRecently
        do {
            if canChangeCategory, session.category != .playback, !recordingInProgress {
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
            try session.setActive(true)
            let p = try makePlayer()
            p.numberOfLoops = -1
            p.volume = 0.001
            _ = p.prepareToPlay()
            _ = p.play()
            player = p
            ownsSession = true
        } catch {
            player = nil
        }
    }

    private func stopPlayer(deactivate: Bool) {
        let hadPlayer = player != nil || ownsSession
        player?.stop()
        player = nil
        ownsSession = false
        guard deactivate, hadPlayer else { return }
        let center = CallCenter.shared
        let session = AVAudioSession.sharedInstance()
        // Не деактивируем чужую сессию: звонок/запись могла уже забрать её себе.
        guard !center.isBusy, session.category != .playAndRecord else { return }
        try? session.setActive(false, options: [.notifyOthersOnDeactivation])
    }

    // MARK: WAV с нулями (1 секунда, 8 кГц, 16 бит, моно)

    private func makePlayer() throws -> AVAudioPlayer {
        let wav = makeSilentWAV()
        // Пишем в tmp (как просили), но при ошибке играем прямо из памяти — keep-alive важнее файла.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sandi-keepalive-silence.wav")
        if (try? wav.write(to: url, options: .atomic)) != nil, let p = try? AVAudioPlayer(contentsOf: url) {
            return p
        }
        return try AVAudioPlayer(data: wav)
    }

    private func makeSilentWAV(seconds: Double = 1.0, sampleRate: Int = 8000) -> Data {
        let frames = max(1, Int(Double(sampleRate) * seconds))
        let dataSize = frames * 2
        var data = Data(capacity: 44 + dataSize)
        func put(_ value: String) { data.append(contentsOf: Array(value.utf8)) }
        func put32(_ value: UInt32) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        func put16(_ value: UInt16) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        put("RIFF"); put32(UInt32(36 + dataSize)); put("WAVE")
        put("fmt "); put32(16); put16(1); put16(1)
        put32(UInt32(sampleRate)); put32(UInt32(sampleRate * 2)); put16(2); put16(16)
        put("data"); put32(UInt32(dataSize))
        data.append(Data(count: dataSize))
        return data
    }
}

// MARK: - Опрос алертов и пропущенных звонков

/// Два независимых цикла, пока пользователь вошёл:
///   1) long-poll `GET /alerts/wait?after=<last>` (до 25 с на сервере, таймаут 35 с) — сообщения/группы/каналы.
///      Звонковые алерты (`key` начинается с `call`) пропускаются: звонки идут через WS + `/calls`.
///      `last` хранится в `UserDefaults` (`sandi.alertLast`); при первом запуске/смене аккаунта
///      передаётся `after=0` — сервер возвращает только текущий номер, старые алерты не спамят.
///      Если пришло 50 (лимит сервера) — сразу добираем остальные, не теряя.
///   2) `GET /calls` каждые ~15 с — новые пропущенные входящие. `sandi.seenCallIds` помнит
///      обработанные id; первый опрос для аккаунта заполняет множество без уведомлений.
///      Звонки, которые уже обработал CallCenter по WS (`wasCallHandled`), не дублируются.
///
/// В фоне (приложение не активно) — системное локальное уведомление; в foreground — запись в список
/// уведомлений + звук/вибрация по настройкам, без дублей с поллингом списка чатов (`AppModel`).
@MainActor
final class BackgroundAlertPoller {
    static let shared = BackgroundAlertPoller()

    private enum Keys {
        static let alertLast = "sandi.alertLast"
        static let alertOwner = "sandi.alertLastOwner"
        static let seenCalls = "sandi.seenCallIds"
        static let seenCallsOwner = "sandi.seenCallIdsOwner"
    }

    private enum Timing {
        static let alertTimeout: TimeInterval = 35
        static let alertPause: TimeInterval = 3
        static let callsTimeout: TimeInterval = 20
        static let callsInterval: TimeInterval = 15
        static let callsPause: TimeInterval = 4
    }

    private weak var model: AppModel?
    private var started = false
    private var generation = 0
    private var alertLoop: Task<Void, Never>?
    private var callsLoop: Task<Void, Never>?
    private var alertFetch: Task<AlertWaitResponse, Error>?
    private var callsFetch: Task<[BackgroundCallEntry], Error>?
    private var alertSleep: Task<Void, Never>?
    private var callsSleep: Task<Void, Never>?
    private var alertWake = false
    private var callsWake = false

    var isRunning: Bool { started }

    private init() {}

    // MARK: Модели ответов сервера

    private struct AlertWaitResponse: Decodable, Sendable {
        let last: Int64
        let items: [AlertItem]
    }

    /// `Alerts.Item` (Program.cs:3971): id, key, title, text, seen.
    private struct AlertItem: Decodable, Sendable {
        let id: Int64
        let key: String
        let title: String
        let text: String
    }

    /// Ответ `GET /calls` (Program.cs:675–696).
    private struct BackgroundCallEntry: Decodable, Sendable {
        let id: String
        let video: Bool
        let startedAt: String
        let seconds: Int
        let status: String
        let username: String
        let avatar: String?
        let incoming: Bool
    }

    // MARK: Управление

    /// Запуск после входа/`loadAll` (когда есть token + username). Повторный вызов безопасен.
    func start(model: AppModel) {
        guard model.token != nil, !(model.me?.username ?? "").isEmpty else { return }
        self.model = model
        if started {
            pollNow()
            return
        }
        started = true
        generation += 1
        let gen = generation
        alertLoop = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.runAlerts(generation: gen)
        }
        callsLoop = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.runCalls(generation: gen)
        }
    }

    /// Остановка при выходе из аккаунта.
    func stop() {
        started = false
        generation += 1
        alertWake = false
        callsWake = false
        alertFetch?.cancel(); callsFetch?.cancel()
        alertSleep?.cancel(); callsSleep?.cancel()
        alertLoop?.cancel(); callsLoop?.cancel()
        alertFetch = nil; callsFetch = nil
        alertSleep = nil; callsSleep = nil
        alertLoop = nil; callsLoop = nil
        model = nil
    }

    /// Немедленный опрос (возврат в foreground): прерывает long-poll/сон и сразу делает запросы.
    func pollNow() {
        guard started else { return }
        alertWake = true
        callsWake = true
        alertFetch?.cancel()
        callsFetch?.cancel()
        alertSleep?.cancel()
        callsSleep?.cancel()
    }

    private func currentOwner() -> String {
        model?.me?.username ?? ""
    }

    // MARK: Цикл алертов

    private func runAlerts(generation gen: Int) async {
        let defaults = UserDefaults.standard
        let owner = currentOwner()
        var last: Int64 = 0
        // Тот же аккаунт — продолжаем с сохранённого номера (доставим то, что пришло, пока приложение было закрыто).
        // Другой аккаунт / первый запуск — after=0: сервер вернёт только текущий seq, старые не спамим.
        if defaults.string(forKey: Keys.alertOwner) == owner {
            last = Int64(defaults.integer(forKey: Keys.alertLast))
        }

        while !Task.isCancelled, gen == generation, started {
            guard let model = self.model, let token = model.token, !token.isEmpty else { break }
            guard currentOwner() == owner else { break }
            alertWake = false
            let after = last

            let fetch: Task<AlertWaitResponse, Error> = Task { @MainActor in
                try await BackgroundAlertPoller.fetchAlerts(after: after, token: token)
            }
            if gen == generation { alertFetch = fetch }
            let response: AlertWaitResponse
            do {
                response = try await fetch.value
                if gen == generation { alertFetch = nil }
            } catch {
                if gen == generation { alertFetch = nil }
                if Task.isCancelled || gen != generation || !started { break }
                if (error as? APIError)?.status == 401 { break }
                if alertWake { alertWake = false; continue }
                await pause(alert: true, generation: gen, seconds: Timing.alertPause)
                continue
            }
            guard gen == generation, started else { break }

            // Новый last. Если пришло 50 (лимит сервера) — останавливаемся на id последнего,
            // чтобы следующим запросом добрать остальные (seq может быть больше).
            let advanced: Int64
            if response.items.count >= 50, let lastItem = response.items.last {
                advanced = lastItem.id
            } else {
                advanced = max(response.last, response.items.last?.id ?? 0)
            }
            if advanced > 0 {
                last = advanced
                defaults.set(Int(last), forKey: Keys.alertLast)
                defaults.set(owner, forKey: Keys.alertOwner)
            } else {
                await pause(alert: true, generation: gen, seconds: 2)
                continue
            }

            for item in response.items {
                guard gen == generation, started, !Task.isCancelled else { break }
                handleAlert(item, model: model)
            }
            // Если пришло < 50 — сервер уже подержал long-poll; сразу идём в следующий запрос.
        }
    }

    private func handleAlert(_ item: AlertItem, model: AppModel) {
        let key = item.key.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Звонки обрабатываются отдельно (WS в CallCenter + опрос /calls): не дублируем.
        if key.hasPrefix("call") { return }
        guard !key.isEmpty else { return }

        if key.hasPrefix("#g"), let id = Int64(key.dropFirst(2)) {
            let name = title.isEmpty ? "Группа" : title
            let target = ChatTarget(kind: .group(id), title: name, subtitle: "группа")
            deliverAlert(title: name, subtitle: "Группа", body: text.isEmpty ? "Новое сообщение" : text, key: key, target: target, model: model)
        } else if key.hasPrefix("#c"), let id = Int64(key.dropFirst(2)) {
            let name = title.isEmpty ? "Канал" : title
            let target = ChatTarget(kind: .channel(id), title: name, subtitle: "канал")
            deliverAlert(title: name, subtitle: "Канал", body: text.isEmpty ? "Новый пост" : text, key: key, target: target, model: model)
        } else {
            var user = key
            if user.hasPrefix("@") { user.removeFirst() }
            guard !user.isEmpty, user.caseInsensitiveCompare(model.me?.username ?? "") != .orderedSame else { return }
            let name = title.isEmpty ? "@" + user : title
            let target = ChatTarget(kind: .dm(user), title: name, subtitle: "Sandi")
            deliverAlert(title: name, subtitle: "Sandi", body: text.isEmpty ? "Новое сообщение" : text, key: key, target: target, model: model)
        }
    }

    private func deliverAlert(title: String, subtitle: String, body: String, key: String, target: ChatTarget, model: AppModel) {
        let active = UIApplication.shared.applicationState == .active
        let snd = (UserDefaults.standard.object(forKey: "sandi.notifySound") as? Bool) ?? true
        let vib = (UserDefaults.standard.object(forKey: "sandi.notifyHaptics") as? Bool) ?? true
        if active {
            // Открытый чат: сообщение и так появится в нём (опрос ChatScreenView) — не шумим.
            if currentOpenChatKey(model) == target.key { return }
            // Список чатов уже показал уведомление по этому чату — не дублируем.
            if model.wasChatNoticedByChatPoll(target.key) { return }
            model.addNotice(title, body, target: target, source: .alertPoll)
            if snd { AudioServicesPlaySystemSound(1007) }
            if vib { Haptics.light() }
        } else {
            if !model.wasChatNoticedByChatPoll(target.key) {
                model.addNotice(title, body, target: target, source: .alertPoll)
            }
            NotificationRuntime.shared.send(
                title: title,
                subtitle: subtitle,
                body: body,
                sound: snd,
                userInfo: ["kind": "message", "key": key, "title": title]
            )
            NotificationRuntime.shared.bumpBadge()
        }
    }

    // MARK: Цикл пропущенных звонков

    private func runCalls(generation gen: Int) async {
        let defaults = UserDefaults.standard
        let owner = currentOwner()
        var seeded = (defaults.string(forKey: Keys.seenCallsOwner) == owner && defaults.object(forKey: Keys.seenCalls) != nil)
        var seen = Set(defaults.stringArray(forKey: Keys.seenCalls) ?? [])

        while !Task.isCancelled, gen == generation, started {
            guard let model = self.model, let token = model.token, !token.isEmpty else { break }
            guard currentOwner() == owner else { break }
            callsWake = false

            let fetch: Task<[BackgroundCallEntry], Error> = Task { @MainActor in
                try await BackgroundAlertPoller.fetchCalls(token: token)
            }
            if gen == generation { callsFetch = fetch }
            let rows: [BackgroundCallEntry]
            do {
                rows = try await fetch.value
                if gen == generation { callsFetch = nil }
            } catch {
                if gen == generation { callsFetch = nil }
                if Task.isCancelled || gen != generation || !started { break }
                if (error as? APIError)?.status == 401 { break }
                if callsWake { callsWake = false; continue }
                await pause(alert: false, generation: gen, seconds: Timing.callsPause)
                continue
            }
            guard gen == generation, started else { break }

            // «ringing» не запоминаем: если звонок станет пропущенным, его нужно обработать.
            let terminalRows = rows.filter { $0.status != "ringing" }
            let currentIds = Set(terminalRows.map { $0.id })

            if !seeded {
                // Первый опрос для этого аккаунта: запоминаем текущие звонки без уведомлений.
                seeded = true
                seen = currentIds
            } else {
                let fresh = terminalRows.filter { item in
                    !seen.contains(item.id)
                        && item.incoming
                        && BackgroundAlertPoller.isMissedIncoming(item)
                        && !CallCenter.shared.wasCallHandled(item.id)
                }
                // От старых к новым: addNotice вставляет в начало, поэтому в списке новые окажутся сверху.
                for item in fresh.reversed() {
                    guard gen == generation, started, !Task.isCancelled else { break }
                    handleMissedCall(item, model: model)
                }
                seen = currentIds
            }
            defaults.set(Array(seen), forKey: Keys.seenCalls)
            defaults.set(owner, forKey: Keys.seenCallsOwner)
            await pause(alert: false, generation: gen, seconds: Timing.callsInterval)
        }
    }

    /// Статусы из `EndCall` (Program.cs:4281–4287): answered / declined / busy / missed / canceled (+ ringing).
    /// Пропущенный входящий: missed (no-answer/offline) и canceled (звонящий отменил до ответа).
    /// «no-answer»/«ended» — на случай старых/будущих версий сервера.
    private static func isMissedIncoming(_ item: BackgroundCallEntry) -> Bool {
        guard item.incoming else { return false }
        switch item.status {
        case "missed", "canceled", "no-answer", "ended":
            return true
        default:
            return false
        }
    }

    private func handleMissedCall(_ item: BackgroundCallEntry, model: AppModel) {
        var user = item.username.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.hasPrefix("@") { user.removeFirst() }
        guard !user.isEmpty, user.caseInsensitiveCompare(model.me?.username ?? "") != .orderedSame else { return }
        let media = item.video ? "видео" : "аудио"
        let target = ChatTarget(kind: .dm(user), title: "@" + user, subtitle: "Sandi")
        let active = UIApplication.shared.applicationState == .active
        let snd = (UserDefaults.standard.object(forKey: "sandi.notifySound") as? Bool) ?? true
        let vib = (UserDefaults.standard.object(forKey: "sandi.notifyHaptics") as? Bool) ?? true

        if active {
            // Пропущенный звонок показываем всегда (даже если открыт чат с этим человеком):
            // в самом чате факт пропущенного звонка не виден.
            model.addNotice("Пропущенный звонок", "@\(user) · \(media)", target: target, source: .other)
            if snd { AudioServicesPlaySystemSound(1007) }
            if vib { Haptics.medium() }
        } else {
            model.addNotice("Пропущенный звонок", "@\(user) · \(media)", target: target, source: .other)
            NotificationRuntime.shared.send(
                title: "Пропущенный звонок",
                subtitle: "@" + user,
                body: "Sandi · нажмите, чтобы открыть чат",
                sound: true,
                userInfo: ["kind": "call", "username": user, "title": "@" + user, "callId": item.id]
            )
            NotificationRuntime.shared.bumpBadge()
        }
    }

    // MARK: Пауза с возможностью разбудить

    private func pause(alert: Bool, generation gen: Int, seconds: TimeInterval) async {
        let nanos = UInt64(max(0.2, seconds) * 1_000_000_000)
        let task = Task<Void, Never> {
            _ = try? await Task.sleep(nanoseconds: nanos)
        }
        if gen == generation {
            if alert { alertSleep = task } else { callsSleep = task }
        }
        await task.value
        if gen == generation {
            if alert { alertSleep = nil } else { callsSleep = nil }
        }
    }

    // MARK: Сеть

    private static func baseRequest(_ path: String, token: String, timeout: TimeInterval) -> URLRequest {
        var req = URLRequest(url: URL(string: SandiConfig.server + path)!)
        req.httpMethod = "GET"
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        req.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        return req
    }

    private static func fetchAlerts(after: Int64, token: String) async throws -> AlertWaitResponse {
        let req = baseRequest("/alerts/wait?after=\(after)", token: token, timeout: Timing.alertTimeout)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw error
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw APIError(message: status == 401 ? "Сессия истекла" : "Ошибка опроса уведомлений", status: status)
        }
        return try JSONDecoder().decode(AlertWaitResponse.self, from: data)
    }

    private static func fetchCalls(token: String) async throws -> [BackgroundCallEntry] {
        let req = baseRequest("/calls", token: token, timeout: Timing.callsTimeout)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw error
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw APIError(message: status == 401 ? "Сессия истекла" : "Ошибка опроса звонков", status: status)
        }
        return try JSONDecoder().decode([BackgroundCallEntry].self, from: data)
    }

    private func currentOpenChatKey(_ model: AppModel) -> String? {
        if let last = model.path.last, case .chat(let target, _) = last { return target.key }
        return nil
    }
}
