import Foundation
import SwiftUI
import UIKit
import AudioToolbox

enum AppTab: Hashable {
    case chats, settings, calls, gifts, bots, profile
}

@MainActor
final class AppModel: ObservableObject {
    // Авторизация
    @Published var token: String?
    @Published var me: Me?
    @Published var bootstrapped = false
    @Published var authBusy = false
    @Published var authError: String?
    @Published var needUsername = false
    @Published var pendingEmail = ""

    // Навигация
    @Published var tab: AppTab = .chats
    @Published var path: [Route] = []
    /// Тик смены оформления: @Published заставляет экраны с model перерисоваться
    /// и подхватить новые Sandi.accent/accent2/accent3 и обои чата.
    @Published var appearanceRevision = 0

    // Данные
    @Published var chats: [ChatEntry] = []
    @Published var chatsLoading = false
    @Published var chatsError: String?
    @Published var coins = 0
    @Published var infinite = false
    /// Адвент-календарь: статус с /advent (кнопка на чатах видна только когда active).
    @Published var advent: AdventSummary?
    @Published var commission = 20
    @Published var gifts: [GiftDef] = []
    @Published var backdrops: [BackdropDef] = []
    @Published var skins: [SkinDef] = []
    @Published var myGifts: [GiftItemDto] = []
    @Published var collection: CollectionInfo?
    @Published var giftsLoading = false
    @Published var giftsError: String?
    @Published var bots: [BotFull] = []
    @Published var botsLoading = false
    @Published var notices: [InAppNotice] = []
    @Published var rootModal: RootModal?
    @Published var badgeOwner: String?
    @Published var badgeDevelopers: [String] = []
    @Published var badgeManagers: [String] = []
    @Published var badgeChannels: [Int64] = []
    /// Подсказка, кому подарить подарок (из профиля собеседника).
    @Published var giftRecipientHint: String?

    @Published var toast: ToastMessage?
    @Published var offlineError: String?

    private var toastTask: Task<Void, Never>?
    private var chatPollTask: Task<Void, Never>?

    // MARK: Фоновые уведомления (см. BackgroundRuntimeNative.swift)

    /// Источник последнего уведомления по чату: чтобы фоновый опрос `/alerts/wait`
    /// и поллинг списка чатов не дублировали друг друга.
    enum NoticeSource: Equatable {
        case chatPoll
        case alertPoll
        case other
    }

    private var noticeSourceByKey: [String: (date: Date, source: NoticeSource)] = [:]

    init() {
        self.token = Keychain.load()
        // Делегат уведомлений ставим как можно раньше — чтобы тап по уведомлению при холодном старте не потерялся.
        NotificationRuntime.shared.configure()
        #if targetEnvironment(simulator)
        // QA-хуки только для симулятора (в устройстве не компилируются): авто-вход и стартовый экран.
        let qa = ProcessInfo.processInfo.environment
        if let t = qa["SANDI_QA_TOKEN"], !t.isEmpty {
            self.token = t
            Keychain.save(t)
        }
        if qa["SANDI_QA_LOGOUT"] == "1" {
            self.token = nil
            Keychain.clear()
        }
        #endif
    }

    #if targetEnvironment(simulator)
    /// Автоматический старт нужного экрана для скриншотов в симуляторе (см. .github/workflows/ios-sim.yml).
    private func applyQAHooks() {
        let env = ProcessInfo.processInfo.environment
        if let tab = env["SANDI_QA_TAB"] {
            switch tab {
            case "gifts": self.tab = .gifts
            case "bots": self.tab = .bots
            case "profile": self.tab = .profile
            case "settings": self.tab = .settings
            case "calls": self.tab = .calls
            default: self.tab = .chats
            }
        }
        if let gift = env["SANDI_QA_GIFT"], !gift.isEmpty {
            self.path = [.gift(gift)]
        } else if let chat = env["SANDI_QA_CHAT"], !chat.isEmpty {
            let isSelf = chat == me?.username
            let title = isSelf ? "Избранное" : chat
            self.path = [.chat(ChatTarget(kind: .dm(chat), title: title, subtitle: isSelf ? "Заметки и сохранённое" : "Sandi"), zoom: false)]
        }
    }
    #endif

    // MARK: - Аватар/медиа

    static func mediaURL(_ id: String?) -> URL? {
        guard let id, !id.isEmpty else { return nil }
        if id.hasPrefix("http") { return URL(string: id) }
        let clean = id.hasPrefix("img:") ? String(id.dropFirst(4)) : id
        return URL(string: SandiConfig.server + "/media/" + clean)
    }

    /// "img:<id>" — фото; "emoji:🦊:#a:#b" — эмодзи; иначе буква.
    static func avatarImageId(_ avatar: String?) -> String? {
        guard let a = avatar, !a.isEmpty else { return nil }
        if a.hasPrefix("img:") { return String(a.dropFirst(4)) }
        return nil
    }

    static func avatarEmoji(_ avatar: String?) -> String? {
        guard let a = avatar, a.hasPrefix("emoji:") else { return nil }
        let parts = a.split(separator: ":").map(String.init)
        return parts.count >= 2 ? parts[1] : nil
    }

    static func avatarColors(_ avatar: String?) -> [Color]? {
        guard let a = avatar, a.hasPrefix("emoji:") else { return nil }
        let parts = a.split(separator: ":").map(String.init)
        if parts.count >= 4, parts[2].hasPrefix("#"), parts[3].hasPrefix("#") {
            return [Color(hex: String(parts[2].dropFirst())), Color(hex: String(parts[3].dropFirst()))]
        }
        return nil
    }

    // MARK: - Тосты

    func showToast(_ text: String, icon: String = "checkmark.circle.fill", color: Color = Sandi.success) {
        toastTask?.cancel()
        withAnimation(Motion.appear) { toast = ToastMessage(text: text, icon: icon, color: color) }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { withAnimation(.easeOut(duration: 0.22)) { self?.toast = nil } }
        }
    }

    // MARK: - Навигация

    func push(_ route: Route) {
        path.append(route)
    }

    func pop() {
        if !path.isEmpty { path.removeLast() }
    }

    func popToRoot() {
        path.removeAll()
    }

    func openChat(_ target: ChatTarget) {
        push(.chat(target, zoom: false))
    }

    /// Промокод: нативно, без веба. Возвращает (успех, сообщение).
    func redeemPromo(_ code: String) async -> (Bool, String) {
        guard let token else { return (false, "Нужно войти") }
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.isEmpty else { return (false, "Введите код") }
        do {
            let r: PromoResponse = try await API.request("POST", "/coins/promo", body: ["code": c], token: token)
            coins = r.coins
            return (true, "Промокод активирован: +\(r.added) scoins. Баланс: \(Fmt.coins(r.coins)).")
        } catch let e as APIError {
            return (false, e.message)
        } catch {
            return (false, "Не удалось активировать промокод")
        }
    }

    // MARK: - Авторизация

    func bootstrap() async {
        NotificationRuntime.shared.configure()
        guard let t = token, !t.isEmpty else {
            stopBackgroundServices()
            BackgroundKeepAlive.shared.stop()
            CallCenter.shared.configure(token: nil, myUsername: nil)
            bootstrapped = true
            return
        }
        do {
            let m: Me = try await API.request("GET", "/me", token: t)
            me = m
            CallCenter.shared.configure(token: t, myUsername: m.username)
            await loadAll()
        } catch let e as APIError {
            if e.status == 401 {
                stopBackgroundServices()
                BackgroundKeepAlive.shared.stop()
                token = nil
                me = nil
                Keychain.clear()
            } else {
                offlineError = e.message
            }
        } catch {
            offlineError = "Не удалось подключиться к серверу Sandi"
        }
        #if targetEnvironment(simulator)
        applyQAHooks()
        #endif
        bootstrapped = true
    }

    func retryBootstrap() async {
        offlineError = nil
        await bootstrap()
    }

    private func acceptAuth(_ r: AuthResponse) async throws {
        token = r.token
        Keychain.save(r.token)
        let m: Me = try await API.request("GET", "/me", token: r.token)
        me = m
        needUsername = (m.username == nil || m.username == "")
        authError = nil
        CallCenter.shared.configure(token: r.token, myUsername: m.username)
        if !needUsername {
            await loadAll()
        } else {
            await loadBadges()
        }
    }

    func login(email: String, password: String) async {
        authBusy = true; authError = nil
        defer { authBusy = false }
        do {
            let r: AuthResponse = try await API.request("POST", "/auth/login", body: ["email": email.trimmingCharacters(in: .whitespacesAndNewlines), "password": password])
            try await acceptAuth(r)
        } catch let e as APIError {
            authError = e.message
        } catch {
            authError = "Не удалось войти. Проверьте интернет."
        }
    }

    func requestCode(email: String) async -> Bool {
        authBusy = true; authError = nil
        defer { authBusy = false }
        let em = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await API.requestVoid("POST", "/auth/request-code", body: ["email": em])
            pendingEmail = em
            return true
        } catch let e as APIError {
            authError = e.message
            return false
        } catch {
            authError = "Не удалось отправить код. Проверьте интернет."
            return false
        }
    }

    func verifyCode(email: String, code: String) async -> Bool {
        authBusy = true; authError = nil
        defer { authBusy = false }
        do {
            let r: AuthResponse = try await API.request("POST", "/auth/verify", body: ["email": email.trimmingCharacters(in: .whitespacesAndNewlines), "code": code.trimmingCharacters(in: .whitespacesAndNewlines)])
            try await acceptAuth(r)
            return true
        } catch let e as APIError {
            authError = e.message
            return false
        } catch {
            authError = "Не удалось проверить код."
            return false
        }
    }

    func setUsername(_ name: String) async -> Bool {
        authBusy = true; authError = nil
        defer { authBusy = false }
        do {
            try await API.requestVoid("POST", "/me/username", body: ["username": name.trimmingCharacters(in: .whitespacesAndNewlines)], token: token)
            needUsername = false
            let m: Me = try await API.request("GET", "/me", token: token)
            me = m
            await loadAll()
            return true
        } catch let e as APIError {
            authError = e.message
            return false
        } catch {
            authError = "Не удалось сохранить имя."
            return false
        }
    }

    func logout() {
        let t = token
        stopBackgroundServices()
        BackgroundKeepAlive.shared.stop()
        NotificationRuntime.shared.clearBadge()
        NotificationRuntime.shared.clearPendingRoute()
        noticeSourceByKey.removeAll()
        CallCenter.shared.disconnect()
        token = nil
        me = nil
        path.removeAll()
        tab = .chats
        chats = []; gifts = []; myGifts = []; backdrops = []; skins = []; bots = []; coins = 0; infinite = false; advent = nil
        badgeOwner = nil; badgeDevelopers = []; badgeManagers = []; badgeChannels = []
        needUsername = false; authError = nil; offlineError = nil
        Keychain.clear()
        if let t { Task { try? await API.requestVoid("POST", "/auth/logout", token: t) } }
    }

    // MARK: - Загрузка

    func loadAll() async {
        await loadBadges()
        await loadBots()
        await refreshChats()
        await loadCoins()
        await loadMyGifts()
        await loadAdvent()
        // После входа/загрузки данных запускаем фоновую доставку: /alerts/wait + опрос пропущенных /calls.
        startBackgroundServices()
    }

    // MARK: - Фоновые сервисы (уведомления и пропущенные звонки)

    /// Запуск long-poll `/alerts/wait` и опроса `/calls`. Безопасно вызывать повторно.
    /// Требует token + username; при свёрнутом приложении дополнительно поднимает keep-alive.
    func startBackgroundServices() {
        guard token != nil, !(me?.username ?? "").isEmpty else { return }
        NotificationRuntime.shared.configure()
        BackgroundAlertPoller.shared.start(model: self)
        if UIApplication.shared.applicationState != .active {
            // Вход/загрузка завершились, когда приложение уже в фоне, — сразу держим процесс живым.
            BackgroundKeepAlive.shared.start()
        } else {
            // Приложение открыто: счётчик на иконке больше не актуален.
            NotificationRuntime.shared.clearBadge()
        }
    }

    /// Остановка фоновых опросов (выход из аккаунта, 401).
    func stopBackgroundServices() {
        BackgroundAlertPoller.shared.stop()
    }

    /// Возврат приложения в активное состояние: сбрасываем бейдж и немедленно опрашиваем
    /// `/alerts/wait` и `/calls`, не дожидаясь long-poll/15-секундного таймера.
    func onAppForeground() async {
        NotificationRuntime.shared.clearBadge()
        guard token != nil, !(me?.username ?? "").isEmpty else { return }
        if !BackgroundAlertPoller.shared.isRunning {
            startBackgroundServices()
        }
        BackgroundAlertPoller.shared.pollNow()
        await loadAdvent()
    }

    // MARK: - Бейджи (владелец/администраторы)

    func loadBadges() async {
        guard let token else { return }
        if let b: BadgesResponse = try? await API.request("GET", "/badges", token: token) {
            badgeOwner = b.owner
            badgeDevelopers = b.developers
            badgeManagers = b.managers ?? []
            badgeChannels = b.channels
        }
    }

    /// Роль для ника: «Создатель · Администратор» у владельца, «Администратор» у команды.
    func roleLabel(for username: String?) -> String? {
        guard let raw = username?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let low = raw.lowercased()
        if let o = badgeOwner, o.lowercased() == low { return "Создатель · Администратор" }
        if badgeDevelopers.contains(where: { $0.lowercased() == low }) || badgeManagers.contains(where: { $0.lowercased() == low }) {
            return "Администратор"
        }
        return nil
    }

    func isCreator(_ username: String?) -> Bool {
        guard let raw = username?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return false }
        if let o = badgeOwner, o.lowercased() == raw.lowercased() { return true }
        return infinite && (me?.username ?? "").lowercased() == raw.lowercased()
    }

    func isStaff(_ username: String?) -> Bool {
        roleLabel(for: username) != nil
    }

    func loadBots() async {
        guard let token else { return }
        botsLoading = true
        defer { botsLoading = false }
        if let r: [BotFull] = try? await API.request("GET", "/bots", token: token) {
            bots = r
        }
    }

    func refreshChats() async {
        guard let token else { return }
        if chats.isEmpty { chatsLoading = true }
        chatsError = nil
        defer { chatsLoading = false }

        // Каждый источник грузим отдельно: если один запрос не прошёл (таймаут/429 ngrok),
        // не заменяем весь список чатов «огрызком» — старые записи этого типа сохраняем.
        var dmOK = false, grOK = false, chOK = false
        var dm: [ChatItem] = []
        var gr: [GroupItem] = []
        var ch: [ChannelItem] = []
        do { dm = try await API.request("GET", "/chats", token: token); dmOK = true } catch let e as APIError { if e.status == 401 { return } } catch {}
        do { gr = try await API.request("GET", "/groups", token: token); grOK = true } catch {}
        do { ch = try await API.request("GET", "/channels", token: token); chOK = true } catch {}

        let old = chats
        let myName = me?.username ?? ""
        if !dmOK && !grOK && !chOK {
            // Ничего не получилось: показываем ошибку только если список пуст; иначе оставляем как было.
            if old.isEmpty, let e = await checkChatsError() { chatsError = e }
            return
        }

        var out: [ChatEntry] = []
        for c in dm {
            let isSelf = c.username == myName
            let bot = bots.first(where: { $0.username == c.username })
            let title = isSelf ? "Избранное" : (c.isBot == true ? (bot?.title ?? c.username) : c.username)
            let prev = previewText(kind: c.lastKind, text: c.lastText)
            let prefix = (c.lastFromMe && !isSelf) ? "Вы: " : ""
            let avatar = c.avatar ?? (c.isBot == true ? "emoji:\(bot?.emoji ?? "🤖"):#5B6CFF:#9A6BFF" : nil)
            out.append(ChatEntry(
                id: "dm:" + c.username,
                target: ChatTarget(kind: .dm(c.username), title: title, subtitle: isSelf ? "Заметки и сохранённое" : (c.isBot == true ? "бот" : (c.online ? "в сети" : "был(а) недавно"))),
                title: title,
                preview: prefix + prev,
                time: c.lastAt,
                unread: c.unread,
                avatar: avatar,
                isBot: c.isBot ?? false,
                online: c.online,
                muted: false,
                badge: c.isBot == true ? "бот" : (isSelf ? "вы" : (c.blocked == true ? "заблокирован" : nil))
            ))
        }
        for g in gr {
            let prev = previewText(kind: g.lastKind ?? "text", text: g.lastText ?? "")
            let prefix = (g.lastFrom.map { $0 != myName && !$0.isEmpty } ?? false) ? (g.lastFrom ?? "") + ": " : ""
            out.append(ChatEntry(
                id: "g:" + String(g.id),
                target: ChatTarget(kind: .group(g.id), title: g.title, subtitle: "группа · \(g.members) участн."),
                title: g.title,
                preview: prefix + prev,
                time: g.lastAt,
                unread: g.unread,
                avatar: nil,
                isBot: false,
                online: false,
                muted: false,
                badge: "группа"
            ))
        }
        for c in ch {
            let prev = previewText(kind: c.lastKind ?? "text", text: c.lastText ?? "")
            out.append(ChatEntry(
                id: "c:" + String(c.id),
                target: ChatTarget(kind: .channel(c.id), title: c.title, subtitle: "канал · \(Fmt.compactCount(c.subscribers)) подписчиков"),
                title: c.title,
                preview: prev,
                time: c.lastAt,
                unread: c.unread,
                avatar: c.avatar,
                isBot: false,
                online: false,
                muted: c.muted,
                badge: c.role == "owner" ? "владелец" : (c.role == "admin" ? "админ" : nil)
            ))
        }
        // Источник не ответил — оставляем прежние записи этого типа, чтобы список не «схлопывался».
        if !dmOK {
            for e in old where e.id.hasPrefix("dm:") && !out.contains(where: { $0.id == e.id }) { out.append(e) }
        }
        if !grOK {
            for e in old where e.id.hasPrefix("g:") && !out.contains(where: { $0.id == e.id }) { out.append(e) }
        }
        if !chOK {
            for e in old where e.id.hasPrefix("c:") && !out.contains(where: { $0.id == e.id }) { out.append(e) }
        }

        // «Избранное» (чат с самим собой) есть всегда — как в вебе и Telegram.
        if !myName.isEmpty && !out.contains(where: { $0.id == "dm:" + myName }) {
            if let oldSelf = old.first(where: { $0.id == "dm:" + myName }) {
                out.append(oldSelf)
            } else {
                var prev = "Заметки и сохранённое"
                var tm = nowISO()
                if let rows: [MsgItem] = try? await API.request("GET", "/messages/" + API.pathEncoded(myName), token: token), let last = rows.last {
                    prev = previewText(kind: last.kind, text: last.text)
                    tm = last.sentAt
                }
                out.append(ChatEntry(
                    id: "dm:" + myName,
                    target: ChatTarget(kind: .dm(myName), title: "Избранное", subtitle: "Заметки и сохранённое"),
                    title: "Избранное",
                    preview: prev,
                    time: tm,
                    unread: 0,
                    avatar: "emoji:🔖:#3F48CC:#22B14C",
                    isBot: false,
                    online: false,
                    muted: false,
                    badge: "вы"
                ))
            }
        }

        var seen = Set<String>()
        var unique: [ChatEntry] = []
        for e in out where seen.insert(e.id).inserted { unique.append(e) }
        var sorted = unique.sorted { (Fmt.date($0.time) ?? .distantPast) > (Fmt.date($1.time) ?? .distantPast) }
        if !myName.isEmpty, let i = sorted.firstIndex(where: { $0.id == "dm:" + myName }) {
            let selfEntry = sorted.remove(at: i)
            sorted.insert(selfEntry, at: 0)
        }
        // Новые непрочитанные в закрытых чатах → уведомление в приложении (+ звук/вибрация по настройкам).
        if !old.isEmpty {
            let oldUnread = Dictionary(uniqueKeysWithValues: old.map { ($0.id, $0.unread) })
            let openKey: String? = {
                if let last = path.last, case .chat(let t, _) = last { return t.key }
                return nil
            }()
            var fresh = false
            for e in sorted {
                let prev = oldUnread[e.id] ?? 0
                if e.unread > prev && e.id != openKey {
                    // По этому чату уже показал уведомление фоновый опрос `/alerts/wait` — не дублируем.
                    if wasChatNoticedByAlert(e.id) { continue }
                    addNotice(e.title, e.preview, target: e.target, date: Fmt.date(e.time) ?? Date(), source: .chatPoll)
                    fresh = true
                }
            }
            if fresh {
                let snd = (UserDefaults.standard.object(forKey: "sandi.notifySound") as? Bool) ?? true
                let vib = (UserDefaults.standard.object(forKey: "sandi.notifyHaptics") as? Bool) ?? true
                if snd { AudioServicesPlaySystemSound(1007) }
                if vib { Haptics.light() }
            }
        }
        if chats != sorted { chats = sorted }
    }

    private func nowISO() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    private func checkChatsError() async -> String? {
        guard let token else { return nil }
        do {
            let _: [ChatItem] = try await API.request("GET", "/chats", token: token)
            return nil
        } catch let e as APIError {
            return e.message
        } catch {
            return "Не удалось загрузить чаты"
        }
    }

    func loadCoins() async {
        guard let token else { return }
        if gifts.isEmpty { giftsLoading = true }
        giftsError = nil
        defer { giftsLoading = false }
        do {
            let r: CoinsResponse = try await API.request("GET", "/coins", token: token)
            coins = r.coins
            infinite = r.infinite
            commission = r.commission
            gifts = r.gifts.sorted { $0.price < $1.price }
            backdrops = r.backdrops
            skins = r.skins
        } catch let e as APIError {
            giftsError = e.message
        } catch {
            giftsError = "Не удалось загрузить подарки"
        }
    }

    func loadMyGifts() async {
        guard let token else { return }
        do {
            let r: MineResponse = try await API.request("GET", "/gifts/mine", token: token)
            myGifts = r.items
            collection = r.collection
            commission = r.commission
        } catch { /* тихо: каталог важнее */ }
    }

    func refreshGiftData() async {
        await loadCoins()
        await loadMyGifts()
        if let t = token, let m: Me = try? await API.request("GET", "/me", token: t) { me = m }
        await refreshChats()
    }

    // MARK: - Адвент-календарь

    /// Статус адвент-календаря (кнопка на чатах + шит). Тихо: при ошибке просто не показываем кнопку.
    func loadAdvent() async {
        guard let token else { advent = nil; return }
        if let s: AdventSummary = try? await API.request("GET", "/advent", token: token) {
            advent = s
        }
    }

    // MARK: - Подарки

    func sendGift(to: String, gift: String, backdrop: String, skin: String) async throws -> SendGiftResponse {
        guard let token else { throw APIError(message: "Нужно войти", status: 401) }
        var body: [String: Any] = ["to": to, "gift": gift]
        if !backdrop.isEmpty { body["backdrop"] = backdrop }
        if !skin.isEmpty { body["skin"] = skin }
        let r: SendGiftResponse = try await API.request("POST", "/gifts/send", body: body, token: token)
        coins = r.coins
        if let inf = r.infinite { infinite = inf }
        await loadMyGifts()
        return r
    }

    func restyleGift(itemId: Int64, backdrop: String, skin: String) async throws -> RestyleResponse {
        guard let token else { throw APIError(message: "Нужно войти", status: 401) }
        let r: RestyleResponse = try await API.request("POST", "/gifts/restyle", body: ["itemId": itemId, "backdrop": backdrop, "skin": skin], token: token)
        coins = r.coins
        if let idx = myGifts.firstIndex(where: { $0.id == itemId }) { myGifts[idx] = r.item }
        return r
    }

    func sellGift(itemId: Int64) async throws -> SellResponse {
        guard let token else { throw APIError(message: "Нужно войти", status: 401) }
        let r: SellResponse = try await API.request("POST", "/gifts/sell", body: ["itemId": itemId], token: token)
        coins = r.coins
        await loadMyGifts()
        return r
    }

    // MARK: - Сообщения

    func loadMessages(_ target: ChatTarget) async throws -> [ChatMessage] {
        guard let token else { throw APIError(message: "Нужно войти", status: 401) }
        let myName = me?.username ?? ""
        switch target.kind {
        case .dm(let username):
            let rows: [MsgItem] = try await API.request("GET", "/messages/" + API.pathEncoded(username), token: token)
            return rows.map { ChatMessage(id: $0.id, from: $0.from, text: $0.text, kind: $0.kind, sentAt: $0.sentAt, mine: $0.from == myName, pending: false, read: $0.read) }
        case .group(let id):
            let rows: [GroupMsgItem] = try await API.request("GET", "/groups/\(id)/messages", token: token)
            return rows.map { ChatMessage(id: $0.id, from: $0.from, text: $0.text, kind: $0.kind, sentAt: $0.sentAt, mine: $0.from == myName, pending: false, read: nil) }
        case .channel(let id):
            let rows: [ChannelPostItem] = try await API.request("GET", "/channels/\(id)/posts", token: token)
            return rows.map { ChatMessage(id: $0.id, from: $0.author ?? target.title, text: $0.text, kind: $0.kind, sentAt: $0.sentAt, mine: ($0.mine ?? false), pending: false, read: nil) }
        }
    }

    func sendText(_ text: String, to target: ChatTarget) async throws -> ChatMessage {
        guard let token else { throw APIError(message: "Нужно войти", status: 401) }
        let myName = me?.username ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw APIError(message: "Пустое сообщение", status: nil) }
        switch target.kind {
        case .dm(let username):
            let m: MsgItem = try await API.request("POST", "/messages", body: ["to": username, "text": trimmed], token: token)
            let msg = ChatMessage(id: m.id, from: m.from, text: m.text, kind: m.kind, sentAt: m.sentAt, mine: m.from == myName, pending: false, read: m.read)
            touchChat(target, text: trimmed, kind: "text", time: m.sentAt, fromMe: true)
            return msg
        case .group(let id):
            let m: GroupMsgItem = try await API.request("POST", "/groups/\(id)/messages", body: ["text": trimmed, "kind": "text"], token: token)
            let msg = ChatMessage(id: m.id, from: m.from, text: m.text, kind: m.kind, sentAt: m.sentAt, mine: m.from == myName, pending: false, read: nil)
            touchChat(target, text: trimmed, kind: "text", time: m.sentAt, fromMe: true)
            return msg
        case .channel:
            throw APIError(message: "Публикация в канале — через «Написать пост»", status: nil)
        }
    }

    func markRead(_ target: ChatTarget) async {
        guard let token else { return }
        switch target.kind {
        case .dm(let u):
            try? await API.requestVoid("POST", "/messages/" + API.pathEncoded(u) + "/read", token: token)
        case .group(let id):
            try? await API.requestVoid("POST", "/groups/\(id)/read", token: token)
        case .channel(let id):
            try? await API.requestVoid("POST", "/channels/\(id)/read", token: token)
        }
        if let idx = chats.firstIndex(where: { $0.id == target.key }), chats[idx].unread > 0 {
            let c = chats[idx]
            chats[idx] = ChatEntry(id: c.id, target: c.target, title: c.title, preview: c.preview, time: c.time, unread: 0, avatar: c.avatar, isBot: c.isBot, online: c.online, muted: c.muted, badge: c.badge)
        }
    }

    /// Локально поднять чат наверх и обновить превью (как в Telegram после отправки/прихода).
    func touchChat(_ target: ChatTarget, text: String, kind: String, time: String, fromMe: Bool) {
        let prev = (fromMe && !target.isChannel ? "Вы: " : "") + previewText(kind: kind, text: text)
        if let idx = chats.firstIndex(where: { $0.id == target.key }) {
            var c = chats[idx]
            c = ChatEntry(id: c.id, target: c.target, title: c.title, preview: prev, time: time, unread: c.unread, avatar: c.avatar, isBot: c.isBot, online: c.online, muted: c.muted, badge: c.badge)
            chats.remove(at: idx)
            chats.insert(c, at: 0)
        }
    }

    /// Обработать входящие в открытом чате: обновить превью/непрочитанные (если чат открыт — 0).
    func noteIncoming(_ target: ChatTarget, text: String, kind: String, time: String) {
        touchChat(target, text: text, kind: kind, time: time, fromMe: false)
        if let idx = chats.firstIndex(where: { $0.id == target.key }) {
            let c = chats[idx]
            chats[idx] = ChatEntry(id: c.id, target: c.target, title: c.title, preview: c.preview, time: c.time, unread: 0, avatar: c.avatar, isBot: c.isBot, online: c.online, muted: c.muted, badge: c.badge)
        }
    }

    var totalUnread: Int {
        chats.reduce(0) { $0 + $1.unread }
    }

    func startChatPolling() {
        chatPollTask?.cancel()
        chatPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard !Task.isCancelled else { break }
                guard let self else { break }
                // Пока открыт чат/подарки/профиль — список не дёргаем (меньше запросов, нет лимитов ngrok).
                if self.path.isEmpty && self.tab == .chats { await self.refreshChats() }
            }
        }
    }

    func stopChatPolling() {
        chatPollTask?.cancel()
        chatPollTask = nil
    }

    // MARK: - Уведомления в приложении

    func addNotice(_ title: String, _ text: String, target: ChatTarget?, date: Date = Date(), source: NoticeSource = .other) {
        let preview = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !preview.isEmpty else { return }
        if notices.contains(where: { $0.title == title && $0.text == preview && abs($0.date.timeIntervalSince(date)) < 8 }) { return }
        notices.insert(InAppNotice(title: title, text: preview, date: date, target: target), at: 0)
        if notices.count > 120 { notices.removeLast(notices.count - 120) }
        // Запоминаем, какой источник показал уведомление по чату (для дедупликации с поллингом списка).
        // Если по чату уже уведомляет фоновый опрос, «прочие» уведомления (например, пропущенный звонок)
        // не перетирают этот признак — иначе поллинг списка продублировал бы сообщение.
        if let target {
            let existing = noticeSourceByKey[target.key]
            if !(source == .other && existing?.source == .alertPoll) {
                noticeSourceByKey[target.key] = (date, source)
            }
            if noticeSourceByKey.count > 200 {
                let cutoff = Date().addingTimeInterval(-90)
                noticeSourceByKey = noticeSourceByKey.filter { $0.value.date > cutoff }
            }
        }
    }

    /// Уведомление по чату уже показал фоновый опрос `/alerts/wait` — поллингу списка не нужно дублировать.
    func wasChatNoticedByAlert(_ key: String) -> Bool {
        noticeSourceByKey[key]?.source == .alertPoll
    }

    /// Уведомление по чату только что показал поллинг списка (`refreshChats`) — фоновому опросу не нужно дублировать.
    func wasChatNoticedByChatPoll(_ key: String, within seconds: TimeInterval = 10) -> Bool {
        guard let mark = noticeSourceByKey[key], mark.source == .chatPoll else { return false }
        return abs(Date().timeIntervalSince(mark.date)) < seconds
    }

    func clearNotices() {
        notices.removeAll()
    }

    /// Тест уведомлений: добавляет заметку в список и проигрывает звук/вибрацию по настройкам.
    func testNotification() {
        let snd = (UserDefaults.standard.object(forKey: "sandi.notifySound") as? Bool) ?? true
        let vib = (UserDefaults.standard.object(forKey: "sandi.notifyHaptics") as? Bool) ?? true
        if snd { AudioServicesPlaySystemSound(1007) }
        if vib { Haptics.medium() }
        let stamp = Fmt.messageTime(nowISO())
        notices.insert(InAppNotice(title: "Sandi", text: "Проверка уведомлений · \(stamp): звук, вибрация и список работают.", date: Date(), target: nil), at: 0)
        if notices.count > 120 { notices.removeLast(notices.count - 120) }
    }

    // MARK: - Хелперы подарков

    func backdrop(_ id: String?) -> BackdropDef? {
        guard let id else { return nil }
        return backdrops.first(where: { $0.id == id })
    }

    func skin(_ id: String?) -> SkinDef? {
        guard let id else { return nil }
        return skins.first(where: { $0.id == id })
    }

    func giftDef(_ id: String) -> GiftDef? {
        gifts.first(where: { $0.id == id })
    }

    /// Ценность = round(price × (1 + бонус фона) × (1 + бонус стиля)) — как в gifts-data.js и на сервере.
    func giftValue(price: Int, backdropId: String, skinId: String) -> Int {
        let b = backdrop(backdropId)?.bonus ?? 0
        let s = skin(skinId)?.bonus ?? 0
        return Int((Double(price) * (1.0 + b) * (1.0 + s)).rounded())
    }

    func sellPrice(value: Int) -> Int {
        Int((Double(value) * Double(100 - commission) / 100.0).rounded())
    }

    /// Список получателей для подарка: чаты (люди/боты/группы/каналы) + «Себе».
    func recipientTargets() -> [ChatEntry] {
        chats.filter { entry in
            if case .group = entry.target.kind { return false }
            if case .channel = entry.target.kind { return false }
            return true
        }
    }

    var displayGiftIds: [String] {
        (me?.displayGiftIds ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
