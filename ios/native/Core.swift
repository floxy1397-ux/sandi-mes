import SwiftUI
import UIKit
import Security

// MARK: - Конфигурация

enum SandiConfig {
    /// Публичный сервер Sandi (тот же, что у Windows-клиента и веб-версии).
    static let server = "https://entail-corned-sympathy.ngrok-free.dev"
    static let appVersion = "2.9.6"
    static let appBuild = "20"
}

// MARK: - Цвета Sandi

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        let r, g, b, a: Double
        switch h.count {
        case 8:
            r = Double((v >> 24) & 0xFF) / 255; g = Double((v >> 16) & 0xFF) / 255
            b = Double((v >> 8) & 0xFF) / 255; a = Double(v & 0xFF) / 255
        case 6:
            r = Double((v >> 16) & 0xFF) / 255; g = Double((v >> 8) & 0xFF) / 255
            b = Double(v & 0xFF) / 255; a = 1
        default:
            r = 1; g = 1; b = 1; a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

enum Sandi {
    static let bg = Color(hex: "070A16")
    static let bg2 = Color(hex: "0E132A")
    static let panel = Color(hex: "141A33")
    static let panel2 = Color(hex: "1A2140")
    static let stroke = Color.white.opacity(0.10)
    static let text = Color(hex: "F2F4FF")
    static let muted = Color(hex: "9AA3C7")
    static let faint = Color(hex: "6E77A0")
    // Цвета акцента теперь настраиваются в «Настройки → Оформление» (SandiLook).
    static var accent: Color { Color(hex: SandiLook.c1) }
    static var accent2: Color { Color(hex: SandiLook.c2) }
    static var accent3: Color { Color(hex: SandiLook.c3) }
    static let danger = Color(hex: "FF5C6C")
    static let success = Color(hex: "34D399")
    static let gold = Color(hex: "F7C948")

    static var accentGradient: LinearGradient { LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing) }
    static var bubbleOut: LinearGradient { LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing) }
    static var brandGradient: LinearGradient { LinearGradient(colors: [accent, accent2, Color(hex: "FF6BA8")], startPoint: .topLeading, endPoint: .bottomTrailing) }

    static func rarityColor(_ rarity: String) -> Color {
        let r = rarity.lowercased()
        if r.contains("миф") || r.contains("myth") { return Color(hex: "FF6BA8") }
        if r.contains("heirloom") || r.contains("наслед") { return Color(hex: "FF9F43") }
        if r.contains("легенд") || r.contains("legend") { return Color(hex: "FFD166") }
        if r.contains("эпич") || r.contains("epic") { return Color(hex: "B388FF") }
        if r.contains("редк") || r.contains("rare") { return Color(hex: "5CC8FF") }
        return Color(hex: "9AA3C7")
    }
}

// MARK: - Движение (константы Telegram iOS, см. docs/TELEGRAM-IOS-ANIMATIONS.md)

enum Motion {
    /// Tap push/pop: критически задемпфированная пружина, response 0.3–0.4 c.
    static let push = Animation.spring(response: 0.38, dampingFraction: 1.0)
    /// Отпускание свайпа/интерактивные продолжения.
    static let interactive = Animation.spring(response: 0.30, dampingFraction: 0.85)
    /// Следование за пальцем.
    static let tracking = Animation.spring(response: 0.08, dampingFraction: 0.85)
    /// Таб-бар / линза.
    static let tab = Animation.spring(response: 0.40, dampingFraction: 0.82)
    /// Навбар-капсулы/стекло: response 0.416, damping 0.25.
    static let glass = Animation.spring(response: 0.416, dampingFraction: 0.25)
    /// Появление/вставка сообщения/строки.
    static let appear = Animation.spring(response: 0.35, dampingFraction: 0.80)
    /// Отправка сообщения: быстрый подъём с мягким торможением (bezier ТГ ~0.3 c).
    static let send = Animation.spring(response: 0.34, dampingFraction: 0.72)
    /// Реакция/подарок.
    static let pop = Animation.spring(response: 0.32, dampingFraction: 0.62)
    /// Шторка/шит.
    static let sheet = Animation.spring(response: 0.38, dampingFraction: 0.88)
    /// Мягкое появление.
    static let soft = Animation.easeOut(duration: 0.24)
}

// MARK: - Тактильность

enum Haptics {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func rigid() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Keychain (токен)

enum Keychain {
    private static let service = "app.sandi.messenger.native"
    private static let account = "session-token"

    static func save(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Стекло (Liquid Glass на iOS 26+, аккуратный fallback для старых iOS)

extension View {
    /// Официальный Liquid Glass (iOS 26+) или мягкий material-fallback.
    @ViewBuilder
    func sandiGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: shape)
                } else {
                    self.glassEffect(.regular.tint(tint), in: shape)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: shape)
                } else {
                    self.glassEffect(.regular, in: shape)
                }
            }
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
                .shadow(color: Color.black.opacity(0.28), radius: 18, x: 0, y: 10)
        }
    }

    @ViewBuilder
    func sandiGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        self.sandiGlass(Capsule(style: .continuous), tint: tint, interactive: interactive)
    }

    @ViewBuilder
    func sandiGlassCard(radius: CGFloat = 26, tint: Color? = nil) -> some View {
        self.sandiGlass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: false)
    }

    /// Мягкая тень Sandi для карточек/кнопок.
    func sandiShadow(_ strength: Double = 1) -> some View {
        self.shadow(color: Color.black.opacity(0.35 * strength), radius: 22 * strength, x: 0, y: 12 * strength)
    }
}

/// Группа стеклянных элементов: на iOS 26 формы сливаются (UIGlassContainerEffect), на старых — просто HStack.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

// MARK: - Задний фон (градиент + мягкие цветные пятна, чтобы стекло «играло»)

struct SandiBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: [Sandi.bg, Sandi.bg2, Color(hex: "0B0F22")], startPoint: .top, endPoint: .bottom)
                Circle()
                    .fill(Sandi.accent.opacity(0.42))
                    .frame(width: w * 0.95, height: w * 0.95)
                    .blur(radius: 90)
                    .offset(x: -w * 0.25 + phase * 24, y: -h * 0.28 + phase * 18)
                Circle()
                    .fill(Sandi.accent2.opacity(0.34))
                    .frame(width: w * 0.85, height: w * 0.85)
                    .blur(radius: 100)
                    .offset(x: w * 0.35 - phase * 20, y: h * 0.10 - phase * 16)
                Circle()
                    .fill(Sandi.accent3.opacity(0.20))
                    .frame(width: w * 0.7, height: w * 0.7)
                    .blur(radius: 110)
                    .offset(x: -w * 0.1, y: h * 0.55 + phase * 14)
                LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
            }
            .frame(width: w, height: h)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { phase = 1 }
        }
    }
}

// MARK: - Кнопки/чипы/строки

struct GlassIconButton: View {
    let systemName: String
    var tint: Color = Sandi.text
    var size: CGFloat = 42
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .glassCapsuleShape(size: size)
    }
}

private extension View {
    @ViewBuilder
    func glassCapsuleShape(size: CGFloat) -> some View {
        self.sandiGlass(Circle(), interactive: true)
    }
}

/// Кнопка с лёгким «пружинным» нажатием (как в Telegram: press → 0.94, отпускание → 1).
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct GlassChip: View {
    let title: String
    var selected: Bool = false
    var color: Color = Sandi.accent
    var action: (() -> Void)? = nil

    var body: some View {
        let label = HStack(spacing: 5) {
            if selected {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
            }
            Text(title).font(.system(size: 13, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(selected ? Color.white : Sandi.text.opacity(0.9))
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background {
            if selected {
                Capsule().fill(color.opacity(0.82))
            } else {
                Capsule().fill(Color.white.opacity(0.07))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
            }
        }
        .contentShape(Capsule())

        if let action {
            Button { Haptics.selection(); action() } label: { label }
                .buttonStyle(PressScaleStyle(scale: 0.95))
        } else {
            label
        }
    }
}

struct RarityPill: View {
    let rarity: String
    var body: some View {
        let c = Sandi.rarityColor(rarity)
        HStack(spacing: 5) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text(rarity).font(.system(size: 11, weight: .bold, design: .rounded))
        }
        .foregroundStyle(c)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Capsule().fill(c.opacity(0.14)))
        .overlay(Capsule().strokeBorder(c.opacity(0.35), lineWidth: 0.8))
    }
}

/// Главная акцентная кнопка (стеклянная капсула с градиентом/бликом).
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var enabled: Bool = true
    var loading: Bool = false
    var action: () -> Void

    var body: some View {
        Button {
            guard enabled && !loading else { return }
            Haptics.medium()
            action()
        } label: {
            HStack(spacing: 8) {
                if loading {
                    ProgressView().tint(.white).scaleEffect(0.85)
                } else if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 15, weight: .bold))
                }
                Text(title).font(.system(size: 16, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background {
                Capsule(style: .continuous).fill(Sandi.accentGradient)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                    .overlay(alignment: .top) {
                        Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center))
                            .padding(.horizontal, 18).padding(.top, 1).frame(height: 22)
                    }
            }
            .opacity(enabled ? 1 : 0.45)
            .sandiShadow(0.7)
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .disabled(!enabled || loading)
    }
}

struct SoftButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Sandi.text
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 9) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 14, weight: .semibold)) }
                Text(title).font(.system(size: 15, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .sandiGlassCapsule(interactive: true)
    }
}

// MARK: - Аватары

struct AvatarView: View {
    let title: String
    var imageId: String? = nil
    var token: String? = nil
    var size: CGFloat = 52
    var emoji: String? = nil

    private var initials: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = t.split(separator: " ").prefix(2)
        let s = parts.map { String($0.prefix(1)) }.joined()
        return s.isEmpty ? "?" : s.uppercased()
    }

    private var seed: Int {
        var h: UInt64 = 5381
        for b in title.utf8 { h = (h &* 33) &+ UInt64(b) }
        return Int(h % 360)
    }

    private var colors: [Color] {
        let h = Double(seed) / 360.0
        return [Color(hue: h, saturation: 0.62, brightness: 0.92), Color(hue: (h + 0.10).truncatingRemainder(dividingBy: 1), saturation: 0.72, brightness: 0.66)]
    }

    var body: some View {
        ZStack {
            if let imageId, let token, !imageId.isEmpty, let url = AppModel.mediaURL(imageId) {
                AuthImage(url: url, token: token) {
                    fallback
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
    }

    private var fallback: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            if let emoji, !emoji.isEmpty {
                Text(emoji).font(.system(size: size * 0.48))
            } else {
                Text(initials).font(.system(size: size * 0.36, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
        }
        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
    }
}

/// Картинка с авторизацией (аватары/медиа с сервера Sandi).
struct AuthImage<Placeholder: View>: View {
    let url: URL
    let token: String
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                placeholder()
            }
        }
        .task(id: url.absoluteString) {
            if let cached = ImageCache.shared.get(url.absoluteString) { image = cached; return }
            var req = URLRequest(url: url)
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            req.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
            req.timeoutInterval = 20
            if let result = try? await URLSession.shared.data(for: req) {
                let data = result.0
                if let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode), let img = UIImage(data: data) {
                    ImageCache.shared.set(url.absoluteString, img)
                    await MainActor.run { self.image = img }
                }
            }
        }
    }
}

final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()
    func get(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func set(_ key: String, _ img: UIImage) { cache.setObject(img, forKey: key as NSString) }
}

/// PNG подарка из бандла (или запасной вариант).
struct GiftImage: View {
    let id: String
    var size: CGFloat = 96

    private static var bundleDir: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("gifts", isDirectory: true)
    }

    private static var cache = NSCache<NSString, UIImage>()

    private static func load(_ id: String) -> UIImage? {
        if let c = cache.object(forKey: id as NSString) { return c }
        guard let dir = bundleDir else { return nil }
        let url = dir.appendingPathComponent(id + ".png")
        if let img = UIImage(contentsOfFile: url.path) { cache.setObject(img, forKey: id as NSString); return img }
        return nil
    }

    var body: some View {
        Group {
            if let img = GiftImage.load(id) {
                Image(uiImage: img).resizable().scaledToFit()
            } else if let img = UIImage(named: "gifts/" + id) {
                Image(uiImage: img).resizable().scaledToFit()
            } else {
                Image(systemName: "gift.fill").font(.system(size: size * 0.42)).foregroundStyle(Sandi.gold)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Мелкие компоненты

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 21, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
            if let subtitle { Text(subtitle).font(.system(size: 13, weight: .medium)).foregroundStyle(Sandi.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ErrorBanner: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Sandi.danger)
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(Sandi.text).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Sandi.danger.opacity(0.16)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Sandi.danger.opacity(0.35), lineWidth: 0.8))
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 40, weight: .medium)).foregroundStyle(Sandi.muted.opacity(0.8))
            Text(title).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
            Text(subtitle).font(.system(size: 14, weight: .medium)).foregroundStyle(Sandi.muted).multilineTextAlignment(.center).padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

struct LoadingOrbsView: View {
    var body: some View {
        VStack(spacing: 16) {
            GiftImage(id: "crown", size: 84)
                .shadow(color: Sandi.gold.opacity(0.45), radius: 22)
            ProgressView().tint(Sandi.accent)
            Text("Sandi").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
        }
    }
}

// MARK: - Форматирование

enum Fmt {
    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()

    static func date(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        // Сервер отдаёт 7 знаков дробной части (DateTime "o"), ISO8601DateFormatter ждёт 3 — нормализуем.
        if let dot = s.firstIndex(of: "."), let z = s.lastIndex(of: "Z"), dot < z {
            let prefix = s[..<dot]
            let frac = s[s.index(after: dot)..<z]
            var milli = String(frac.prefix(3))
            while milli.count < 3 { milli += "0" }
            if let d = isoFrac.date(from: String(prefix) + "." + milli + "Z") { return d }
        }
        if let d = isoFrac.date(from: s) { return d }
        if let d = iso.date(from: s) { return d }
        // Офсет вида +00:00 с дробной частью
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSSSXXXXX"
        if let d = f.date(from: s) { return d }
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        return f.date(from: s)
    }

    /// «12:34» для сегодняшних, «вчера», «26.12» и т.п.
    static func shortTime(_ s: String?) -> String {
        guard let d = date(s) else { return "" }
        let cal = Calendar.current
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU")
        if cal.isDateInToday(d) { f.dateFormat = "HH:mm" }
        else if cal.isDateInYesterday(d) { return "вчера" }
        else if cal.isDate(d, equalTo: Date(), toGranularity: .year) { f.dateFormat = "dd.MM" }
        else { f.dateFormat = "dd.MM.yy" }
        return f.string(from: d)
    }

    static func chatTime(_ s: String?) -> String {
        guard let d = date(s) else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU")
        let cal = Calendar.current
        if cal.isDateInToday(d) { f.dateFormat = "HH:mm" }
        else if cal.isDateInYesterday(d) { f.dateFormat = "вчера" }
        else if cal.isDate(d, equalTo: Date(), toGranularity: .year) { f.dateFormat = "dd MMM" }
        else { f.dateFormat = "dd.MM.yy" }
        return f.string(from: d)
    }

    static func dayHeader(_ s: String?) -> String {
        guard let d = date(s) else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU")
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Сегодня" }
        if cal.isDateInYesterday(d) { return "Вчера" }
        f.dateFormat = "d MMMM"
        return f.string(from: d)
    }

    static func messageTime(_ s: String?) -> String {
        guard let d = date(s) else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    static func coins(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = " "; f.locale = Locale(identifier: "ru_RU")
        return (f.string(from: NSNumber(value: n)) ?? "\(n)") + " scoins"
    }

    static func num(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = " "; f.locale = Locale(identifier: "ru_RU")
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    static func compactCount(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        if n >= 10_000 { return String(format: "%.0fK", Double(n) / 1000) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1000) }
        return "\(n)"
    }
}

// MARK: - Toast

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var icon: String = "checkmark.circle.fill"
    var color: Color = Sandi.success
}

struct ToastOverlay: View {
    let toast: ToastMessage?
    var body: some View {
        if let toast {
            HStack(spacing: 9) {
                Image(systemName: toast.icon).foregroundStyle(toast.color)
                Text(toast.text).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.text)
                    .lineLimit(2)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .sandiGlassCapsule()
            .padding(.horizontal, 20)
            .transition(.move(edge: .top).combined(with: .opacity))
            .zIndex(100)
        }
    }
}
