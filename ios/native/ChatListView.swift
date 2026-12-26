import SwiftUI

struct ChatListView: View {
    let zoomNS: Namespace.ID
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var showSearch = false
    @State private var activeSheet: ListSheet?
    @FocusState private var searchFocused: Bool

    private var filtered: [ChatEntry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return model.chats }
        return model.chats.filter { $0.title.lowercased().contains(q) || $0.preview.lowercased().contains(q) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                if model.chatsLoading && model.chats.isEmpty {
                    skeletonList
                } else if let err = model.chatsError, model.chats.isEmpty {
                    VStack(spacing: 14) {
                        ErrorBanner(text: err)
                        PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                            Task { await model.refreshChats() }
                        }
                    }
                    .padding(.horizontal, 12).padding(.top, 24)
                } else if filtered.isEmpty {
                    EmptyStateView(
                        icon: search.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass",
                        title: search.isEmpty ? "Пока нет чатов" : "Ничего не найдено",
                        subtitle: search.isEmpty ? "Напишите кому-нибудь в веб-версии — или создайте бота во вкладке «Боты»." : "Попробуйте изменить запрос."
                    )
                    .padding(.top, 30)
                } else {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, entry in
                        ChatRow(entry: entry, token: model.token, reduceMotion: reduceMotion)
                            .onTapGesture {
                                Haptics.light()
                                model.push(.chat(entry.target, zoom: false))
                            }
                            .contextMenu {
                                Button {
                                    activeSheet = .profile(peerTarget(for: entry.target))
                                } label: { Label("Профиль", systemImage: "person.crop.circle") }
                                Button {
                                    model.push(.chat(entry.target, zoom: false))
                                } label: { Label("Открыть", systemImage: "bubble.left.fill") }
                                if entry.unread > 0 {
                                    Button {
                                        Task { await model.markRead(entry.target) }
                                    } label: { Label("Отметить прочитанным", systemImage: "checkmark.circle") }
                                }
                                Button {
                                    model.openWeb(entry.title)
                                } label: { Label("Открыть в веб-версии", systemImage: "safari") }
                            }
                            .opacity(reduceMotion ? 1 : 1)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                            .zIndex(Double(filtered.count - idx))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 104)
            .animation(Motion.soft, value: filtered.map { $0.id })
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.refreshChats() }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 8) {
                header
                if showSearch { searchBar.transition(.opacity.combined(with: .move(edge: .top))) }
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 8)
            .background(
                LinearGradient(colors: [Sandi.bg.opacity(0.82), Sandi.bg.opacity(0.55), Sandi.bg.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .top)
            )
        }
        .animation(Motion.appear, value: showSearch)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .settings:
                SettingsView().environmentObject(model)
            case .profile(let peer):
                PeerProfileView(target: peer).environmentObject(model)
            }
        }
        .task {
            if model.chats.isEmpty { await model.refreshChats() }
        }
        .onAppear {
            // Вернулись из чата/настроек — тихо обновляем список (в чате поллинг списка на паузе).
            if !model.chats.isEmpty { Task { await model.refreshChats() } }
        }
    }

    private func peerTarget(for target: ChatTarget) -> PeerTarget {
        switch target.kind {
        case .dm(let u): return .user(username: u, title: target.title)
        case .channel(let id): return .channel(id: id, title: target.title)
        case .group(let id): return .group(id: id, title: target.title)
        }
    }

    private var plusMenu: some View {
        Menu {
            Button { model.openWebFeature("Новый чат", js: "document.querySelector('#search')?.focus()") } label: { Label("Новый чат (поиск людей)", systemImage: "person.badge.plus") }
            Button { model.openWebFeature("Новая группа", js: "newGroup()") } label: { Label("Новая группа", systemImage: "person.3.fill") }
            Button { model.openWebFeature("Новый канал", js: "newChannel()") } label: { Label("Новый канал", systemImage: "megaphone.fill") }
            Button { model.openWebFeature("Боты", js: "openBots()") } label: { Label("Боты и создание", systemImage: "cpu") }
            Divider()
            Button { model.openWebFeature("Контакты (кто онлайн)", js: "document.querySelector('#storiesBtn')?.click()") } label: { Label("Контакты (кто онлайн)", systemImage: "circle.dashed") }
            Button { model.openWebFeature("Истории", js: "(async function(){ try { if (typeof loadStories === 'function') await loadStories(); await new Promise(function(r){ setTimeout(r, 400); }); if (Array.isArray(storyFeed) && storyFeed.length && typeof openStory === 'function') openStory(storyFeed, 0); else if (typeof addStory === 'function') addStory(); } catch(e) {} })()") } label: { Label("Истории", systemImage: "play.circle.fill") }
            Button { model.openWebFeature("Добавить историю", js: "addStory()") } label: { Label("Добавить историю", systemImage: "plus.circle.fill") }
            Button { model.openWebFeature("ИИ-помощник", js: "document.querySelector('#aiBtn')?.click()") } label: { Label("ИИ-помощник", systemImage: "sparkles") }
            Button { model.openWebFeature("Уведомления", js: "document.querySelector('#notifBtn')?.click()") } label: { Label("Уведомления", systemImage: "bell.fill") }
            Button { model.openWebFeature("Звонки", js: "document.querySelector('[data-tab=\"calls\"]')?.click()") } label: { Label("Звонки", systemImage: "phone.fill") }
            Divider()
            Button { activeSheet = .settings } label: { Label("Настройки", systemImage: "gearshape.fill") }
            Button { model.openWeb("Sandi · полная версия") } label: { Label("Полная версия (как раньше)", systemImage: "rectangle.stack.fill") }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Sandi.text)
                .frame(width: 42, height: 42)
                .contentShape(Circle())
                .sandiGlass(Circle(), interactive: true)
        }
        .accessibilityLabel("Создать и другие функции")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Чаты")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text(model.totalUnread > 0 ? "\(model.totalUnread) непрочитанных" : "Sandi · \(SandiConfig.appVersion)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(model.totalUnread > 0 ? Sandi.accent3 : Sandi.faint)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 6)
            plusMenu
            GlassIconButton(systemName: showSearch ? "xmark" : "magnifyingglass", size: 42) {
                withAnimation(Motion.tab) {
                    showSearch.toggle()
                    if showSearch { searchFocused = true }
                }
            }
            GlassIconButton(systemName: "arrow.clockwise", size: 42) {
                Task { await model.refreshChats() }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Sandi.muted)
            TextField("Поиск по чатам", text: $search)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { search = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Sandi.faint)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .sandiGlassCapsule()
    }

    private var skeletonList: some View {
        VStack(spacing: 10) {
            ForEach(0..<7, id: \.self) { i in
                HStack(spacing: 12) {
                    Circle().fill(Color.white.opacity(0.07)).frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)).frame(width: 130 + CGFloat((i * 23) % 70), height: 13)
                        RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.055)).frame(width: 200, height: 11)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8).padding(.vertical, 8)
            }
        }
        .redacted(reason: .placeholder)
        .padding(.top, 8)
    }
}

// MARK: - Строка чата

struct ChatRow: View {
    let entry: ChatEntry
    let token: String?
    var reduceMotion: Bool = false

    private var avatarEmoji: String? {
        if let e = AppModel.avatarEmoji(entry.avatar) { return e }
        if entry.isBot { return "🤖" }
        if case .channel = entry.target.kind { return "📢" }
        if entry.target.title == "Избранное" { return "🔖" }
        return nil
    }

    private var hasUnread: Bool { entry.unread > 0 }

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                AvatarView(
                    title: entry.title,
                    imageId: AppModel.avatarImageId(entry.avatar),
                    token: token,
                    size: 56,
                    emoji: avatarEmoji
                )
                if entry.online && !entry.isBot {
                    Circle()
                        .fill(Sandi.success)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Sandi.bg, lineWidth: 2.2))
                        .offset(x: 1, y: 1)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    if let badge = entry.badge {
                        Text(badge)
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(entry.isBot ? Sandi.accent3 : Sandi.muted)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill((entry.isBot ? Sandi.accent3 : Sandi.muted).opacity(0.14)))
                    }
                    Spacer(minLength: 4)
                    Text(Fmt.chatTime(entry.time))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(hasUnread ? Sandi.accent3 : Sandi.faint)
                }
                HStack(spacing: 6) {
                    Text(entry.preview)
                        .font(.system(size: 14, weight: hasUnread ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(hasUnread ? Sandi.text.opacity(0.92) : Sandi.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if entry.muted {
                        Image(systemName: "bell.slash.fill").font(.system(size: 11)).foregroundStyle(Sandi.faint)
                    }
                    if hasUnread {
                        Text(entry.unread > 99 ? "99+" : "\(entry.unread)")
                            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(entry.muted ? Sandi.faint : Sandi.accent))
                            .contentTransition(.numericText())
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.001))
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}


private enum ListSheet: Identifiable {
    case settings
    case profile(PeerTarget)

    var id: String {
        switch self {
        case .settings: return "settings"
        case .profile(let p): return "p:" + p.id
        }
    }
}
