import SwiftUI
import UIKit

// MARK: - Корень приложения

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("sandi.snow") private var snowOn = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .top) {
            SandiBackground()
            // Снег как в старой версии: за контентом (виден в чатах и списке чатов), отключается в настройках.
            if snowOn {
                SnowOverlay()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            content
            ToastOverlay(toast: model.toast)
                .padding(.top, 6)
                .frame(maxHeight: .infinity, alignment: .top)
                .animation(Motion.appear, value: model.toast)
                .allowsHitTesting(false)
        }
        .overlay { CallOverlayHost() }
        .preferredColorScheme(.dark)
        .sheet(item: $model.rootModal) { modal in
            rootModalView(modal)
                .environmentObject(model)
        }
        .task {
            // Делегат уведомлений, запрос разрешения (один раз) и маршрут тапа, если приложение
            // запустили нажатием на уведомление (холодный старт).
            NotificationRuntime.shared.configure()
            let appModel = model
            NotificationRuntime.shared.onOpen = { [weak appModel] route in
                guard let appModel else { return }
                NotificationRuntime.shared.clearPendingRoute()
                RootView.apply(route, to: appModel)
            }
            if !model.bootstrapped { await model.bootstrap() }
            handlePendingRoute()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                // В фоне список чатов не опрашиваем: уведомления ведёт /alerts/wait + локальные пуши,
                // а тихий WAV не даёт iOS усыпить процесс (WS звонков и long-poll продолжают жить).
                model.stopChatPolling()
                if isSignedIn {
                    BackgroundKeepAlive.shared.start()
                }
            case .active:
                BackgroundKeepAlive.shared.stop()
                if isSignedIn {
                    model.startChatPolling()
                }
                // Немедленный опрос алертов/пропущенных звонков и обработка отложенного тапа.
                Task { await model.onAppForeground() }
                handlePendingRoute()
            default:
                break
            }
        }
    }

    /// Есть ли активная сессия с именем (тогда работают фоновые сервисы).
    private var isSignedIn: Bool {
        model.token != nil && model.me != nil && !model.needUsername
    }

    // MARK: - Маршрут тапа по уведомлению

    /// Забрать отложенный маршрут (если тап пришёл до готовности UI) и открыть нужный экран.
    @MainActor
    private func handlePendingRoute() {
        guard let route = NotificationRuntime.shared.consumePendingRoute() else { return }
        RootView.apply(route, to: model)
    }

    @MainActor
    private static func apply(_ route: NotificationRoute, to model: AppModel) {
        switch route {
        case .chat(let target):
            // Закрываем возможный модальный лист и открываем именно этот чат (без стопки старых чатов).
            model.rootModal = nil
            withAnimation(Motion.tab) { model.tab = .chats }
            if let last = model.path.last, case .chat(let current, _) = last, current.key == target.key { return }
            model.path = [.chat(target, zoom: false)]
        case .calls:
            // Вкладка «Звонки» видна только на корне NavigationStack.
            model.rootModal = nil
            model.path.removeAll()
            withAnimation(Motion.tab) { model.tab = .calls }
        case .notifications:
            model.rootModal = .notifications
        }
    }

    @ViewBuilder
    private func rootModalView(_ modal: RootModal) -> some View {
        switch modal {
        case .contacts: ContactsView()
        case .newChat: NewChatView()
        case .createGroup: CreateGroupView()
        case .createChannel: CreateChannelView()
        case .ai: AIAssistantView()
        case .notifications: NotificationsView()
        case .blocked: BlockedView()
        case .editProfile: EditProfileView()
        case .stories: StoriesView()
        case .calls: CallsHistoryView()
        case .channelSearch: ChannelSearchView()
        case .botStudio: BotStudioView()
        }
    }

    @ViewBuilder
    private var content: some View {
        if !model.bootstrapped {
            LoadingSplashView()
        } else if model.token == nil {
            LoginView()
        } else if model.me == nil {
            OfflineView()
        } else if model.needUsername {
            LoginView()
        } else {
            ShellView()
        }
    }
}

struct AppLogo: View {
    var size: CGFloat = 82
    var body: some View {
        Group {
            if let ui = UIImage(named: "icon") {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(Sandi.brandGradient)
                    GiftImage(id: "crown", size: size * 0.6)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        .shadow(color: Sandi.accent.opacity(0.45), radius: 26, x: 0, y: 12)
    }
}

struct LoadingSplashView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 18) {
            AppLogo(size: 88)
            Text("Sandi").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
            Text("мессенджер с ИИ-помощником").font(.system(size: 14, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
            ProgressView().tint(Sandi.accent).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct OfflineView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 18) {
            AppLogo(size: 84)
            Text("Нет связи с Sandi").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
            Text(model.offlineError ?? "Сервер Sandi сейчас не отвечает. Проверьте интернет и попробуйте ещё раз.")
                .font(.system(size: 14, weight: .medium)).foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
            VStack(spacing: 10) {
                PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                    Task { await model.retryBootstrap() }
                }
                SoftButton(title: "Выйти из аккаунта", systemImage: "rectangle.portrait.and.arrow.right", tint: Sandi.muted) {
                    model.logout()
                }
            }
            .padding(.horizontal, 26).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Оболочка с вкладками

struct ShellView: View {
    @EnvironmentObject var model: AppModel
    @Namespace private var zoomNS

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $model.path) {
                tabContent
                    .navigationDestination(for: Route.self) { route in
                        destination(route)
                    }
            }
            .tint(Sandi.accent)

            if model.path.isEmpty {
                GlassTabBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.appear, value: model.path.isEmpty)
        .onAppear { model.startChatPolling() }
        .onDisappear { model.stopChatPolling() }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch model.tab {
        case .chats:
            ChatListView(zoomNS: zoomNS)
        case .settings:
            SettingsView(asTab: true).environmentObject(model)
        case .calls:
            CallsHistoryView(isTab: true).environmentObject(model)
        case .gifts:
            GiftsView()
        case .bots:
            BotsView()
        case .profile:
            ProfileView()
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .chat(let target, _):
            // Обычный системный push/pop: zoom-переход в 2.6.0–2.6.1 иногда «отпрыгивал» при закрытии чата.
            ChatScreenView(target: target)
        case .gift(let id):
            GiftDetailView(giftId: id)
        }
    }
}

// MARK: - Стеклянный таб-бар (Liquid Glass + линза выбора, как в Telegram)

private struct TabItem: Identifiable {
    let id: AppTab
    let icon: String
    let title: String
}

private let tabItems: [TabItem] = [
    TabItem(id: .chats, icon: "bubble.left.and.bubble.right.fill", title: "Чаты"),
    TabItem(id: .settings, icon: "gearshape.fill", title: "Настройки"),
    TabItem(id: .calls, icon: "phone.fill", title: "Звонки")
]

struct GlassTabBar: View {
    @EnvironmentObject var model: AppModel
    @Namespace private var tabNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed: AppTab?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabItems) { item in
                let selected = model.tab == item.id
                Button {
                    select(item.id)
                } label: {
                    ZStack {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(Sandi.accent.opacity(0.26))
                                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                                .matchedGeometryEffect(id: "tabSel", in: tabNS)
                        }
                        VStack(spacing: 3) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 19, weight: selected ? .bold : .semibold))
                                    .foregroundStyle(selected ? Color.white : Sandi.muted)
                                    .symbolEffect(.bounce, value: selected)
                                if item.id == .chats && model.totalUnread > 0 {
                                    Text(model.totalUnread > 99 ? "99+" : "\(model.totalUnread)")
                                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                                        .background(Capsule().fill(Sandi.danger))
                                        .offset(x: 12, y: -8)
                                        .contentTransition(.numericText())
                                }
                            }
                            .frame(height: 24)
                            Text(item.title)
                                .font(.system(size: 10.5, weight: selected ? .bold : .semibold, design: .rounded))
                                .foregroundStyle(selected ? Color.white : Sandi.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                    }
                    // ВАЖНО: фиксируем размер ZStack, иначе Capsule внутри него растягивается
                    // на всю предложенную высоту (в ZStack у нижнего края экрана это весь экран).
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle(scale: 0.94))
                .accessibilityLabel(item.title)
            }
        }
        .padding(5)
        .sandiGlassCapsule()
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }

    private func select(_ tab: AppTab) {
        guard model.tab != tab else { return }
        Haptics.selection()
        withAnimation(Motion.tab) { model.tab = tab }
    }
}
