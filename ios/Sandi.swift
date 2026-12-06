// Sandi для iPhone и iPad: окно на весь экран с мобильной версией Sandi (её отдаёт сервер по адресу /app/).
// Приложение добавляет то, чего нет у сайта: системные уведомления, вибрацию, микрофон и камеру,
// проверку новых сообщений в фоне. Собирается без Xcode-проекта: build.sh (на Mac или в облаке Codemagic).
import UIKit
import WebKit
import UserNotifications
import BackgroundTasks
import AVFoundation

let SERVER = "https://entail-corned-sympathy.ngrok-free.dev"
let APP_URL = URL(string: SERVER + "/app/")!
let VERSION = "2.1.6"
let REFRESH_ID = "app.sandi.messenger.refresh"
let BG = UIColor(red: 14 / 255, green: 18 / 255, blue: 38 / 255, alpha: 1)

func jsString(_ s: String) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: [s]), let json = String(data: data, encoding: .utf8) else { return "\"\"" }
    return String(json.dropFirst().dropLast())
}

// MARK: - Звук
// Без этого звонок в WKWebView на iPhone получается «немым»: iOS не даёт ни записывать, ни проигрывать
// звук, пока приложение не переведёт аудиосессию в режим разговора (.playAndRecord + .voiceChat).
enum Audio {
    /// Обычный режим: играем звук, но не трогаем микрофон.
    static func prepare() {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try s.setActive(true, options: [])
        } catch { NSLog("Sandi audio prepare: \(error.localizedDescription)") }
    }

    /// Запись голосового или кружка: без режима .playAndRecord iPhone пишет тишину (файл получается пустой).
    static func record(_ on: Bool) {
        let s = AVAudioSession.sharedInstance()
        do {
            if on {
                try s.setCategory(.playAndRecord, mode: .default,
                                  options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
            } else {
                try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
            try s.setActive(true, options: [])
        } catch { NSLog("Sandi audio record(\(on)): \(error.localizedDescription)") }
    }

    /// Режим звонка: микрофон + громкая связь (иначе звук уходит в слуховой динамик и почти не слышен).
    static func call(_ on: Bool) {
        let s = AVAudioSession.sharedInstance()
        do {
            if on {
                try s.setCategory(.playAndRecord, mode: .voiceChat,
                                  options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP, .mixWithOthers])
                try s.setActive(true, options: [])
            } else {
                try s.setActive(false, options: [.notifyOthersOnDeactivation])
                try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
        } catch { NSLog("Sandi audio call(\(on)): \(error.localizedDescription)") }
    }
}

// MARK: - Приложение

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Audio.prepare()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: REFRESH_ID, using: nil) { task in
            if let t = task as? BGAppRefreshTask { Background.handle(t) } else { task.setTaskCompleted(success: false) }
        }
        return true
    }

    // iOS 27 требует жизненный цикл сцен: окно создаёт SceneDelegate, иначе система закрывает приложение при запуске.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        Background.schedule()
        Background.watchShortly()
        // Держимся в фоне и продолжаем слушать сервер: так уведомления приходят, даже когда Sandi свёрнут.
        if UserDefaults.standard.string(forKey: "token")?.isEmpty == false {
            KeepAlive.start()
            Background.watchAlways()
        }
    }

    // нажали на уведомление — открываем этот чат
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let key = response.notification.request.content.userInfo["key"] as? String, !key.isEmpty {
            WebController.current?.openChat(key)
        }
        completionHandler()
    }

    // пока Sandi открыт, сообщения показывает сам Sandi — системное уведомление не нужно
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        w.backgroundColor = BG
        w.rootViewController = WebController()
        w.makeKeyAndVisible()
        window = w
    }

    /// Вернулись в Sandi: показываем то, что пришло, пока телефон спал.
    func sceneDidBecomeActive(_ scene: UIScene) {
        Background.catchUp()
    }

    /// Свернули Sandi: держимся в фоне и продолжаем слушать сервер.
    func sceneDidEnterBackground(_ scene: UIScene) {
        Background.schedule()
        Background.watchShortly()
        if UserDefaults.standard.string(forKey: "token")?.isEmpty == false {
            KeepAlive.start()
            Background.watchAlways()
        }
    }
}

// MARK: - Живость в фоне
// iOS редко будит приложения, поэтому для фоновых уведомлений держим активную аудиосессию
// (режим «audio» уже включён в Info.plist) и слушаем сервер непрерывно — как звонковые приложения.
enum KeepAlive {
    static var player: AVAudioPlayer?
    static var running = false

    static var observingInterruptions = false

    static func start() {
        guard !running else { return }
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try s.setActive(true, options: [])
        } catch { NSLog("Sandi keepalive session: \(error.localizedDescription)") }
        guard let p = try? AVAudioPlayer(data: silence()) else { return }
        p.numberOfLoops = -1
        p.volume = 0.001
        p.play()
        player = p
        running = true
        observeInterruptions()
    }

    /// Прерывания аудиосессии (звонок, будильник, другое приложение) — после них снова включаем тишину.
    static func observeInterruptions() {
        guard !observingInterruptions else { return }
        observingInterruptions = true
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { n in
            guard running, let info = n.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            try? AVAudioSession.sharedInstance().setActive(true, options: [])
            player?.play()
        }
    }

    static func stop() {
        player?.stop()
        player = nil
        running = false
    }

    /// Одна секунда тишины в WAV — проигрывается по кругу.
    static func silence() -> Data {
        let rate: UInt32 = 8000
        let dataSize: UInt32 = rate * 2
        var d = Data()
        func put(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func le32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        put("RIFF"); le32(36 + dataSize); put("WAVEfmt "); le32(16)
        le16(1); le16(1); le32(rate); le32(rate * 2); le16(2); le16(16)
        put("data"); le32(dataSize)
        d.append(Data(count: Int(dataSize)))
        return d
    }
}

// MARK: - Уведомления
enum Notifier {
    static var enabled: Bool { UserDefaults.standard.object(forKey: "notifications") as? Bool ?? true }

    static func ask() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

'    /// Пробное уведомление (кнопка «Проверить уведомление»): показываем системный баннер сразу.
    static func test() {
        ask()
        let c = UNMutableNotificationContent()
        c.title = "Sandi"
        c.body = "Так будут выглядеть уведомления о новых сообщениях."
        c.sound = .default
        c.userInfo = ["key": ""]
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: UUID().uuidString,
            content: c,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.4, repeats: false)))
    }

    static func show(title: String, text: String, key: String?) {'
        guard enabled else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = text
        c.sound = .default
        c.userInfo = ["key": key ?? ""]
        c.threadIdentifier = (key?.isEmpty == false) ? key! : "sandi"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}

// MARK: - Новые сообщения в фоне
// iPhone не даёт приложениям работать в фоне постоянно, поэтому Sandi проверяет сообщения
// ~30 секунд после сворачивания и потом время от времени (когда разрешит iOS).

enum Background {
    static var watching = false

    static var session: (token: String, server: String)? {
        let d = UserDefaults.standard
        guard let t = d.string(forKey: "token"), !t.isEmpty else { return nil }
        return (t, d.string(forKey: "server") ?? SERVER)
    }

    static func schedule() {
        guard session != nil else { return }
        let r = BGAppRefreshTaskRequest(identifier: REFRESH_ID)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let job = poll(wait: true) { task.setTaskCompleted(success: true) }
        task.expirationHandler = { job?.cancel() }
    }

    /// Догоняющие уведомления: забираем накопившееся на сервере и показываем после пробуждения.
    static var lastCatchUp = Date.distantPast
    static func catchUp() {
        guard let s = session else { return }
        guard Date().timeIntervalSince(lastCatchUp) > 8 else { return }
        lastCatchUp = Date()
        let d = UserDefaults.standard
        let after = (d.object(forKey: "after") as? NSNumber)?.int64Value ?? 0
        guard after > 0 else { return } // первый запуск: старую историю не показываем
        guard let url = URL(string: "\(s.server)/alerts/wait?after=\(after)") else { return }
        var rq = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        rq.setValue("Bearer \(s.token)", forHTTPHeaderField: "Authorization")
        rq.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        rq.setValue("SandiIOS/\(VERSION)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: rq) { data, response, _ in
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let data,
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
            let last = (obj["last"] as? NSNumber)?.int64Value ?? after
            let items = (obj["items"] as? [[String: Any]]) ?? []
            if items.isEmpty {
                if after < last { d.set(NSNumber(value: last), forKey: "after") }
                return
            }
            var next = after
            for it in items { next = max(next, (it["id"] as? NSNumber)?.int64Value ?? 0) }
            DispatchQueue.main.async {
                if items.count == 1, let it = items.first {
                    Notifier.show(title: it["title"] as? String ?? "Sandi",
                                  text: it["text"] as? String ?? "",
                                  key: it["key"] as? String)
                } else {
                    let chats = Set(items.compactMap { $0["title"] as? String }).count
                    Notifier.show(title: "Sandi",
                                  text: "\(items.count) новых сообщений" + (chats > 1 ? " в \(chats) чатах" : ""),
                                  key: nil)
                }
            }
            d.set(NSNumber(value: items.count < 50 ? max(next, last) : next), forKey: "after")
        }.resume()
    }

    static func watchShortly() {
        guard session != nil, !watching else { return }
        let app = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        func finish() {
            watching = false
            if id != .invalid { app.endBackgroundTask(id); id = .invalid }
        }
        id = app.beginBackgroundTask(withName: "sandi-wait") { finish() }
        watching = true
        func loop() {
            poll(wait: true) {
                if id != .invalid && app.applicationState != .active && app.backgroundTimeRemaining > 28 { loop() } else { finish() }
            }
        }
        loop()
    }

    /// Непрерывный опрос, пока приложение живо в фоне (живость держит аудиосессия KeepAlive).
    static func watchAlways() {
        guard session != nil, !watching else { return }
        watching = true
        func loop() {
            guard session != nil else { watching = false; return }
            poll(wait: true) {
                // небольшая пауза между опросами: при обрыве сети не крутим цикл вхолостую
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { loop() }
            }
        }
        loop()
    }

    /// Запрос /alerts/wait: сервер держит его до 25 секунд и отвечает, как только придёт сообщение.
    @discardableResult
    static func poll(wait: Bool, done: @escaping () -> Void) -> URLSessionDataTask? {
        guard let s = session else { done(); return nil }
        let d = UserDefaults.standard
        let after = (d.object(forKey: "after") as? NSNumber)?.int64Value ?? 0
        guard let url = URL(string: "\(s.server)/alerts/wait?after=\(after)") else { done(); return nil }
        var rq = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
        rq.setValue("Bearer \(s.token)", forHTTPHeaderField: "Authorization")
        rq.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        rq.setValue("SandiIOS/\(VERSION)", forHTTPHeaderField: "User-Agent")
        let task = URLSession.shared.dataTask(with: rq) { data, response, _ in
            defer { DispatchQueue.main.async(execute: done) }
            guard let http = response as? HTTPURLResponse else { return }
            if http.statusCode == 401 { d.removeObject(forKey: "token"); KeepAlive.stop(); return } // вход больше не действует
            guard http.statusCode == 200, http.value(forHTTPHeaderField: "Ngrok-Error-Code") == nil, let data = data,
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
            let last = (obj["last"] as? NSNumber)?.int64Value ?? 0
            var next = after
            if after > 0, let items = obj["items"] as? [[String: Any]] {
                for it in items {
                    next = max(next, (it["id"] as? NSNumber)?.int64Value ?? 0)
                    Notifier.show(title: it["title"] as? String ?? "Sandi", text: it["text"] as? String ?? "", key: it["key"] as? String)
                }
            }
            if after <= 0 || next == after || next > last { next = last }
            d.set(NSNumber(value: next), forKey: "after")
        }
        task.resume()
        return task
    }
}

// MARK: - Окно с Sandi

class WebController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    var web: WKWebView!
    var splash: UIView!
    static weak var current: WebController?
    var pendingChat: String?
    var showingOffline = false

    // window.SandiIOS — тот же набор функций, что у приложения для Android (window.SandiAndroid)
    static let bridgeJS = """
    (function () {
      if (window.SandiIOS) return;
      var post = function (m, a) { try { window.webkit.messageHandlers.sandi.postMessage({ m: m, a: a || [] }); } catch (e) {} };
      window.__sandiOpen = window.__sandiOpen || null;
      window.SandiIOS = {
        notify: function (t, x, k) { post("notify", [String(t || ""), String(x || ""), String(k || "")]); },
        testNotify: function () { post("testNotify", []); },
        vibrate: function (ms) { post("vibrate", [ms | 0]); },
        takeOpenChat: function () { var k = window.__sandiOpen; window.__sandiOpen = null; return k; },
        setNotifications: function (on) { post("setNotifications", [!!on]); },
        retry: function () { post("retry"); },
        version: function () { return "\(VERSION)"; },
        openUrl: function (u) { post("openUrl", [String(u)]); },
        keepScreenOn: function (on) { post("keepScreenOn", [!!on]); },
        callSession: function (on) { post("callSession", [!!on]); },
        setSession: function (t, s) { post("setSession", [String(t || ""), String(s || "")]); }
      };
    })();
    """

    static let offlineHTML = """
    <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
    <style>html,body{height:100%;margin:0;background:#0E1226;color:#F2F5FF;font:17px -apple-system,system-ui,sans-serif}
    body{display:flex;align-items:center;justify-content:center;text-align:center;padding:24px;box-sizing:border-box}
    h1{font-size:34px;letter-spacing:3px;margin:0 0 6px}h1 b{color:#22B14C}p{color:#9AA3C0;line-height:1.45}
    button{margin-top:18px;border:0;border-radius:14px;padding:14px 28px;font:600 17px -apple-system,system-ui;color:#fff;background:linear-gradient(110deg,#3F48CC,#22B14C)}</style></head>
    <body><div><h1>SAND<b>I</b></h1><p>Сервер Sandi сейчас не в сети<br>или нет интернета.</p><p>Sandi сам попробует снова через несколько секунд.</p>
    <button onclick="window.SandiIOS && SandiIOS.retry()">Попробовать снова</button></div></body></html>
    """

    override func loadView() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        let uc = WKUserContentController()
        uc.add(self, name: "sandi")
        uc.addUserScript(WKUserScript(source: WebController.bridgeJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController = uc

        web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.isOpaque = false
        web.backgroundColor = BG
        web.scrollView.backgroundColor = BG
        web.scrollView.contentInsetAdjustmentBehavior = .never // отступы под «чёлку» делает сама страница
        web.scrollView.bounces = false
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        // своё имя браузера: так бесплатный ngrok не показывает страницу-предупреждение
        web.customUserAgent = "SandiIOS/\(VERSION) (\(device); iOS \(UIDevice.current.systemVersion))"

        let root = UIView()
        root.backgroundColor = BG
        web.frame = root.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        root.addSubview(web)

        // заставка, пока Sandi загружается
        let sp = UIView()
        sp.backgroundColor = BG
        sp.frame = root.bounds
        sp.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let title = UILabel()
        let text = NSMutableAttributedString(string: "SAND", attributes: [.foregroundColor: UIColor(red: 0.55, green: 0.58, blue: 1, alpha: 1)])
        text.append(NSAttributedString(string: "I", attributes: [.foregroundColor: UIColor(red: 0.13, green: 0.69, blue: 0.30, alpha: 1)]))
        title.attributedText = text
        title.font = UIFont.systemFont(ofSize: 44, weight: .heavy)
        title.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = .white
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false
        sp.addSubview(title)
        sp.addSubview(spinner)
        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: sp.centerXAnchor),
            title.centerYAnchor.constraint(equalTo: sp.centerYAnchor, constant: -20),
            spinner.centerXAnchor.constraint(equalTo: sp.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 18),
        ])
        root.addSubview(sp)
        splash = sp
        view = root
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(resignedActive), name: UIApplication.willResignActiveNotification, object: nil)
        WebController.current = self
        load()
    }

    @objc func becameActive() {
        // вернулись в Sandi: уведомления больше не нужны, а фоновая проверка начнёт с новых сообщений
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UIApplication.shared.applicationIconBadgeNumber = 0
        UserDefaults.standard.set(NSNumber(value: Int64(0)), forKey: "after")
        web.evaluateJavaScript("window.sandiVisible && sandiVisible(true)", completionHandler: nil)
        if showingOffline { load() }
    }

    @objc func resignedActive() {
        web.evaluateJavaScript("window.sandiVisible && sandiVisible(false)", completionHandler: nil)
    }

    func load() {
        showingOffline = false
        var rq = URLRequest(url: APP_URL)
        rq.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        web.load(rq)
    }

    func showOffline() {
        if showingOffline { return }
        showingOffline = true
        web.loadHTMLString(WebController.offlineHTML, baseURL: nil)
        hideSplash()
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            if self?.showingOffline == true { self?.load() }
        }
    }

    func hideSplash() {
        guard let sp = splash, !sp.isHidden else { return }
        UIView.animate(withDuration: 0.25, animations: { sp.alpha = 0 }, completion: { _ in sp.isHidden = true })
    }

    func openChat(_ key: String) {
        pendingChat = key
        let k = jsString(key)
        web.evaluateJavaScript("window.__sandiOpen = \(k); window.sandiOpenChat && sandiOpenChat(\(k))", completionHandler: nil)
    }

    // MARK: мост из JavaScript

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let m = body["m"] as? String else { return }
        let a = body["a"] as? [Any] ?? []
        func str(_ i: Int) -> String { i < a.count ? (a[i] as? String ?? "") : "" }
        func flag(_ i: Int) -> Bool { i < a.count ? ((a[i] as? NSNumber)?.boolValue ?? false) : false }
        let d = UserDefaults.standard
        switch m {
        case "notify":
            // Sandi свёрнут: показываем уведомление (если фоновая проверка уже не показала его сама)
            if UIApplication.shared.applicationState != .active && !Background.watching {
                Notifier.show(title: str(0), text: str(1), key: str(2))
            }
        case "testNotify":
            Notifier.test()
        case "vibrate":
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case "setNotifications":
            d.set(flag(0), forKey: "notifications")
        case "retry":
            load()
        case "openUrl":
            if let u = URL(string: str(0)) { UIApplication.shared.open(u) }
        case "keepScreenOn":
            UIApplication.shared.isIdleTimerDisabled = flag(0)
        case "recordStart": Audio.record(true)
        case "recordStop": Audio.record(false)
        case "callSession":
            // звоним или принимаем звонок — включаем микрофон и громкую связь
            Audio.call(flag(0))
            // на время разговора выключаем «тишину», которая держит приложение в фоне
            if flag(0) { KeepAlive.stop() } else { KeepAlive.start(); Background.watchAlways() }
        case "setSession":
            d.set(str(0), forKey: "token")
            d.set(str(1).isEmpty ? SERVER : str(1), forKey: "server")
            if !str(0).isEmpty {
                Notifier.ask()
                KeepAlive.start()
                Background.watchAlways()
            } else {
                KeepAlive.stop()
            }
        default:
            break
        }
    }

    // MARK: страницы

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let s = url.absoluteString
        if s.hasPrefix(SERVER) || s.hasPrefix("about:") || s.hasPrefix("blob:") || s.hasPrefix("data:") || navigationAction.targetFrame?.isMainFrame == false {
            decisionHandler(.allow)
            return
        }
        // чужие ссылки — в Safari
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame, let r = navigationResponse.response as? HTTPURLResponse,
           r.statusCode >= 500 || r.value(forHTTPHeaderField: "Ngrok-Error-Code") != nil {
            decisionHandler(.cancel)
            showOffline() // компьютер с сервером выключен
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hideSplash()
        if let k = pendingChat, !showingOffline {
            pendingChat = nil
            openChat(k)
            pendingChat = nil
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { showOffline() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { showOffline() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { load() }

    // ссылки «в новом окне» — в Safari
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = navigationAction.request.url { UIApplication.shared.open(u) }
        return nil
    }

    // микрофон и камера (голосовые, кружки, звонки) — разрешение спрашивает сама iOS
    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.grant)
    }

    // окна alert / confirm / prompt (например, «Выйти из аккаунта?»)
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
        present(a, animated: true)
    }
}
