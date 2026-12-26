import SwiftUI
import Foundation
import Dispatch

// MARK: - Цель листа профиля

/// Что показать в нативном листе «профиль / информация»:
/// человек или бот, канал либо группа. `id` используется вызывающим как
/// идентификатор элемента для `.sheet(item:)`.
enum PeerTarget: Identifiable, Hashable {
    case user(username: String, title: String)
    case channel(id: Int64, title: String)
    case group(id: Int64, title: String)

    var id: String {
        switch self {
        case .user(let username, _):
            return "u:" + username
        case .channel(let id, _):
            return "c:" + String(id)
        case .group(let id, _):
            return "g:" + String(id)
        }
    }
}

// MARK: - Лист профиля / информации

/// Нативный лист вместо старой веб-функции `openInfo`/`openProfile`:
/// профиль пользователя или бота, информация о канале или группе и действия
/// (написать, позвонить, подарить, заблокировать, звук, выйти и т.п.).
///
/// Вызывающий показывает его как `.sheet(item:)` и добавляет `.environmentObject(model)`.
/// Лист сам задаёт тёмный фон, стекло через хелперы Sandi, детенты и крестик закрытия.
struct PeerProfileView: View {
    let target: PeerTarget
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Загрузка
    @State private var loading = true
    @State private var errorText: String?
    @State private var notFound = false

    // Пользователь / бот
    @State private var userProfile: UserProfile?
    @State private var botProfile: BotPublic?
    @State private var blocked = false
    @State private var blockBusy = false

    // Канал
    @State private var channelInfo: ChannelInfo?
    @State private var muted = false
    @State private var muteBusy = false

    // Группа
    @State private var groupInfo: GroupInfo?
    @State private var leaveBusy = false

    // Ошибки действий и подтверждение выхода
    @State private var actionError: String?
    @State private var showLeaveConfirm = false
    @State private var showEditProfile = false
    @State private var showChannelComposer = false
    @State private var showcaseSelection: ShowcaseSelection?

    // MARK: - Производные значения

    private var myUsername: String { peerTrim(model.me?.username) }

    private var targetUsername: String {
        if case .user(let username, _) = target { return username }
        return ""
    }

    private var targetTitle: String {
        switch target {
        case .user(_, let title): return peerTrim(title)
        case .channel(_, let title): return peerTrim(title)
        case .group(_, let title): return peerTrim(title)
        }
    }

    private var isSelf: Bool { peerSameName(targetUsername, myUsername) }
    private var isBot: Bool { botProfile != nil }

    private var kindLabel: String {
        switch target {
        case .user: return "Профиль"
        case .channel: return "Канал"
        case .group: return "Группа"
        }
    }

    private var kindIcon: String {
        switch target {
        case .user: return "person.fill"
        case .channel: return "megaphone.fill"
        case .group: return "person.2.fill"
        }
    }

    private var loadingTitle: String {
        switch target {
        case .user:
            return isSelf ? "Загружаем «Избранное»…" : "Загружаем профиль…"
        case .channel:
            return "Загружаем канал…"
        case .group:
            return "Загружаем группу…"
        }
    }

    /// Ключ фазы для аккуратной смены состояний (загрузка → контент/ошибка).
    private var phase: String {
        if loading { return "loading" }
        if notFound { return "notFound" }
        if errorText != nil { return "error" }
        return "content"
    }

    /// Ключ чата этого же собеседника/канала/группы в `AppModel.path`.
    private var targetChatKey: String {
        switch target {
        case .user(let username, _): return "dm:" + username
        case .channel(let id, _): return "c:" + String(id)
        case .group(let id, _): return "g:" + String(id)
        }
    }

    // MARK: - Пользователь / бот: производные

    private var resolvedUserTitle: String {
        if let bot = botProfile {
            let t = peerTrim(bot.title)
            if !t.isEmpty { return t }
        }
        if isSelf {
            if targetTitle.isEmpty || peerSameName(targetTitle, targetUsername) || targetTitle == "Избранное" {
                return "Избранное"
            }
            return targetTitle
        }
        if !targetTitle.isEmpty { return targetTitle }
        return targetUsername.isEmpty ? "Профиль" : targetUsername
    }

    private var userHandle: String? {
        let name = peerTrim(targetUsername)
        return name.isEmpty ? nil : "@" + name
    }

    private var userSubtitle: String {
        if isBot { return "отвечает в чате" }
        if isSelf { return "Заметки и сохранённое" }
        return presenceText(online: userProfile?.online, lastSeen: userProfile?.lastSeen)
    }

    private var botEmoji: String {
        let value = peerTrim(botProfile?.emoji)
        return value.isEmpty ? "🤖" : value
    }

    private var userAvatarImageId: String? {
        if isBot { return nil }
        return AppModel.avatarImageId(userProfile?.avatar)
    }

    private var userAvatarEmoji: String? {
        if isBot { return botEmoji }
        if let emoji = AppModel.avatarEmoji(userProfile?.avatar) { return emoji }
        return isSelf ? "🔖" : nil
    }

    private var userBadge: (text: String, icon: String, tint: Color)? {
        if isBot { return ("бот", "cpu.fill", Sandi.accent3) }
        if isSelf {
            if model.infinite || model.isCreator(targetUsername) {
                return ("Создатель · Администратор", "checkmark.seal.fill", Sandi.gold)
            }
            return ("вы", "person.fill", Sandi.accent2)
        }
        if blocked { return ("заблокирован", "hand.raised.fill", Sandi.danger) }
        if let role = model.roleLabel(for: targetUsername) {
            return (role, "checkmark.seal.fill", Sandi.gold)
        }
        return nil
    }

    private var botDescription: String { peerTrim(botProfile?.description) }
    private var botWelcome: String { peerTrim(botProfile?.welcome) }

    private var botCommands: [BotCmd] {
        (botProfile?.commands ?? []).filter { !peerTrim($0.cmd).isEmpty || !peerTrim($0.desc).isEmpty }
    }

    // MARK: - Канал: производные

    private var channelChatEntry: ChatEntry? {
        guard case .channel(let id, _) = target else { return nil }
        return model.chats.first(where: { $0.target.channelID == id })
    }

    private var channelTitle: String {
        let t = peerTrim(channelInfo?.title)
        if !t.isEmpty { return t }
        return targetTitle.isEmpty ? "Канал" : targetTitle
    }

    private var channelHandle: String? {
        let name = peerTrim(channelInfo?.username)
        return name.isEmpty ? nil : "@" + name
    }

    private var channelSubtitle: String {
        if let subscribers = channelInfo?.subscribers {
            return peerCount(subscribers, one: "подписчик", few: "подписчика", many: "подписчиков")
        }
        return "канал"
    }

    private var channelBadge: (text: String, icon: String, tint: Color) {
        switch peerTrim(channelInfo?.role).lowercased() {
        case "owner":
            return ("владелец", "checkmark.seal.fill", Sandi.gold)
        case "admin":
            return ("админ", "shield.fill", Sandi.accent3)
        case "sub":
            return ("подписчик", "person.fill", Sandi.muted)
        default:
            return ("канал", "megaphone.fill", Sandi.accent2)
        }
    }

    private var channelAvatar: String? {
        let own = peerTrim(channelInfo?.avatar)
        if !own.isEmpty { return channelInfo?.avatar }
        return channelChatEntry?.avatar
    }

    private var channelAbout: String { peerTrim(channelInfo?.about) }
    private var channelOwner: String { peerTrim(channelInfo?.owner) }

    private var isChannelOwner: Bool {
        peerSameName(channelInfo?.owner, myUsername) || peerTrim(channelInfo?.role).lowercased() == "owner"
    }

    // MARK: - Группа: производные

    private var groupTitle: String {
        let t = peerTrim(groupInfo?.title)
        if !t.isEmpty { return t }
        return targetTitle.isEmpty ? "Группа" : targetTitle
    }

    private var groupOwner: String { peerTrim(groupInfo?.owner) }

    private var groupMembers: [GroupMember] { groupInfo?.members ?? [] }

    private var groupSubtitle: String {
        peerCount(groupMembers.count, one: "участник", few: "участника", many: "участников")
    }

    private var groupBadge: (text: String, icon: String, tint: Color) {
        if peerSameName(groupOwner, myUsername) {
            return ("владелец", "checkmark.seal.fill", Sandi.gold)
        }
        return ("группа", "person.2.fill", Sandi.accent2)
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    content
                        .animation(reduceMotion ? nil : Motion.appear, value: phase)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                topBar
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
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task(id: target.id) {
            await load()
        }
        .alert(leaveAlertTitle, isPresented: $showLeaveConfirm) {
            Button("Покинуть", role: .destructive) {
                Haptics.medium()
                Task { await leaveCurrent() }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text(leaveAlertMessage)
        }
        .sheet(isPresented: $showEditProfile) {
            EditProfileView().environmentObject(model)
        }
        .sheet(isPresented: $showChannelComposer) {
            channelComposerSheet
        }
        .sheet(item: $showcaseSelection) { sel in
            ShowcaseMenu(entries: peerShowcaseEntries, initialIndex: sel.index, ownerName: resolvedUserTitle)
                .environmentObject(model)
        }
    }

    @ViewBuilder
    private var channelComposerSheet: some View {
        if case .channel(let id, _) = target {
            ChannelPostComposer(channelId: id, channelTitle: channelTitle)
                .environmentObject(model)
        } else {
            EmptyView()
        }
    }

    // MARK: - Шапка листа (крестик закрытия)

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: kindIcon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text(kindLabel)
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
    }

    // MARK: - Состояния загрузки

    @ViewBuilder
    private var content: some View {
        if loading {
            loadingView
        } else if notFound {
            notFoundView
        } else if let errorText {
            errorView(errorText)
        } else {
            loadedContent
        }
    }

    private var loadingView: some View {
        VStack(spacing: 13) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.14))
                    .frame(width: 68, height: 68)
                ProgressView()
                    .tint(Sandi.accent)
            }
            Text(loadingTitle)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .padding(.bottom, 36)
    }

    private var notFoundView: some View {
        VStack(spacing: 13) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.16))
                    .frame(width: 76, height: 76)
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
            }
            Text("Пользователь не найден")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("@\(targetUsername) не зарегистрирован в Sandi или сменил юзернейм.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                Task { await load() }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 18)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 28)
    }

    private func errorView(_ text: String) -> some View {
        VStack(spacing: 14) {
            ErrorBanner(text: text)
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                Task { await load() }
            }
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Загруженный контент

    @ViewBuilder
    private var loadedContent: some View {
        switch target {
        case .user:
            userContent
        case .channel:
            channelContent
        case .group:
            groupContent
        }
    }

    // MARK: - Пользователь / бот

    @ViewBuilder
    private var userContent: some View {
        if botProfile != nil {
            VStack(alignment: .leading, spacing: 14) {
                userHeaderCard
                botActions
                botDetails
            }
        } else if let profile = userProfile {
            VStack(alignment: .leading, spacing: 14) {
                userHeaderCard
                userActions
                userGiftsSection(profile)
            }
        } else {
            errorView("Не удалось загрузить профиль")
        }
    }

    private var userHeaderCard: some View {
        PeerHeaderCard(
            title: resolvedUserTitle,
            handle: userHandle,
            subtitle: userSubtitle,
            imageId: userAvatarImageId,
            emoji: userAvatarEmoji,
            token: model.token,
            online: !isBot && !isSelf && userProfile?.online == true,
            badgeText: userBadge?.text,
            badgeIcon: userBadge?.icon,
            badgeTint: userBadge?.tint ?? Sandi.accent3
        )
    }

    @ViewBuilder
    private var userActions: some View {
        if isBot {
            botActions
        } else if isSelf {
            selfActions
        } else {
            otherUserActions
        }
    }

    private var botActions: some View {
        VStack(spacing: 10) {
            PrimaryButton(title: "Открыть чат", systemImage: "bubble.left.fill") {
                openChatWithPeer()
            }
            actionGrid {
                PeerActionButton(icon: "gift.fill", title: "Подарить", tint: Sandi.gold) {
                    openGift()
                }
                PeerActionButton(icon: "slider.horizontal.3", title: "Настроить бота", tint: Sandi.accent2) {
                    dismissThen { model.rootModal = .botStudio }
                }
            }
        }
    }

    private var selfActions: some View {
        VStack(spacing: 10) {
            PrimaryButton(title: "Написать", systemImage: "square.and.pencil") {
                openChatWithPeer()
            }
            actionGrid {
                PeerActionButton(icon: "person.crop.circle.fill", title: "Открыть профиль", tint: Sandi.accent2) {
                    openOwnProfile()
                }
                PeerActionButton(icon: "pencil", title: "Редактировать", tint: Sandi.accent3) {
                    showEditProfile = true
                }
            }
        }
    }

    private var otherUserActions: some View {
        VStack(spacing: 10) {
            actionErrorBanner
            PrimaryButton(title: "Написать", systemImage: "square.and.pencil") {
                openChatWithPeer()
            }
            actionGrid {
                PeerActionButton(icon: "phone.fill", title: "Позвонить", tint: Sandi.success) {
                    callUser(video: false)
                }
                PeerActionButton(icon: "video.fill", title: "Видеозвонок", tint: Sandi.accent3) {
                    callUser(video: true)
                }
                PeerActionButton(icon: "gift.fill", title: "Подарить", tint: Sandi.gold) {
                    openGift()
                }
            }
            if blocked {
                blockedNotice
            }
            PeerActionButton(
                icon: blocked ? "hand.raised.slash.fill" : "hand.raised.fill",
                title: blocked ? "Разблокировать" : "Заблокировать",
                tint: blocked ? Sandi.success : Sandi.danger,
                destructive: !blocked,
                loading: blockBusy
            ) {
                Task { await setBlocked(!blocked) }
            }
        }
    }

    private var blockedNotice: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Sandi.danger)
                .padding(.top, 1)
            Text("Пользователь заблокирован: он не сможет писать вам и звонить.")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Sandi.danger.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Sandi.danger.opacity(0.28), lineWidth: 0.8))
    }

    @ViewBuilder
    private var botDetails: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !botDescription.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    SectionHeader(title: "О боте", subtitle: "Что умеет этот бот")
                    Text(botDescription)
                        .font(.system(size: 14.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.text.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(13)
                        .sandiGlassCard(radius: 20)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(title: "Команды", subtitle: botCommands.isEmpty ? "Пока пусто" : "Отправьте команду в чат")
                if botCommands.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "terminal")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Sandi.faint)
                            .padding(.top, 1)
                        Text("Команд пока нет — бот отвечает на обычные сообщения.")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .sandiGlassCard(radius: 20)
                } else {
                    botCommandsCard
                }
            }

            if !botWelcome.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    SectionHeader(title: "Приветствие", subtitle: "Ответ на /start")
                    HStack(alignment: .top, spacing: 9) {
                        AvatarView(title: resolvedUserTitle, imageId: nil, token: model.token, size: 30, emoji: botEmoji)
                        Text(botWelcome)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.text.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .sandiGlassCard(radius: 20)
                }
            }
        }
    }

    private var botCommandsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(botCommands.enumerated()), id: \.offset) { pair in
                let command = peerTrim(pair.element.cmd)
                let description = peerTrim(pair.element.desc)
                PeerInfoRow(
                    icon: "terminal.fill",
                    title: command.isEmpty ? "—" : (command.hasPrefix("/") ? command : "/" + command),
                    subtitle: description.isEmpty ? "Команда бота" : description,
                    tint: Sandi.accent3,
                    titleColor: Sandi.accent3,
                    monospacedTitle: true
                )
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                if pair.offset < botCommands.count - 1 {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 0.7)
                        .padding(.leading, 52)
                }
            }
        }
        .padding(.vertical, 4)
        .sandiGlassCard(radius: 22)
    }

    @ViewBuilder
    private func userGiftsSection(_ profile: UserProfile) -> some View {
        if !showcaseIds(profile).isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(
                    title: "Подарки у ника",
                    subtitle: isSelf ? "Ваша витрина рядом с ником" : "Витрина рядом с ником"
                )
                PeerGiftsStrip(ids: showcaseIds(profile), emojis: showcaseEmojis(profile), catalog: model.gifts) { idx in
                    Haptics.light()
                    showcaseSelection = ShowcaseSelection(index: idx)
                }
            }
        }
    }

    private var peerShowcaseEntries: [ShowcaseEntry] {
        guard let profile = userProfile else { return [] }
        let ids = showcaseIds(profile)
        let chars = Array(showcaseEmojis(profile))
        return ids.enumerated().map { idx, gid in
            let def = model.gifts.first(where: { $0.id == gid })
            let emoji = idx < chars.count ? String(chars[idx]) : (def?.emoji ?? "🎁")
            let modelId = (def?.model.isEmpty == false) ? (def?.model ?? gid) : gid
            return ShowcaseEntry(
                id: gid + "#" + String(idx),
                giftId: gid,
                modelId: modelId,
                title: def?.title ?? emoji,
                emoji: emoji,
                rarity: def?.rarity ?? "",
                skinId: "classic",
                backdropId: "classic",
                num: nil
            )
        }
    }

    private func showcaseIds(_ profile: UserProfile) -> [String] {
        let ids = peerCSV(profile.displayGiftIds)
        if ids.isEmpty && isSelf { return model.displayGiftIds }
        return ids
    }

    private func showcaseEmojis(_ profile: UserProfile) -> String {
        let emojis = peerTrim(profile.displayGifts)
        if emojis.isEmpty && isSelf { return peerTrim(model.me?.displayGifts) }
        return emojis
    }

    // MARK: - Канал

    @ViewBuilder
    private var channelContent: some View {
        if let info = channelInfo {
            VStack(alignment: .leading, spacing: 14) {
                channelHeaderCard
                channelActions
                if !channelAbout.isEmpty {
                    channelAboutSection
                }
                if info.pinned != nil {
                    channelPinnedSection
                }
                if !channelOwner.isEmpty {
                    PeerInfoRow(icon: "checkmark.seal.fill", title: "@" + channelOwner, subtitle: "Владелец канала", tint: Sandi.gold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .sandiGlassCard(radius: 20)
                }
            }
        } else {
            errorView("Не удалось загрузить канал")
        }
    }

    private var channelHeaderCard: some View {
        PeerHeaderCard(
            title: channelTitle,
            handle: channelHandle,
            subtitle: channelSubtitle,
            imageId: AppModel.avatarImageId(channelAvatar),
            emoji: AppModel.avatarEmoji(channelAvatar) ?? "📢",
            token: model.token,
            online: false,
            badgeText: channelBadge.text,
            badgeIcon: channelBadge.icon,
            badgeTint: channelBadge.tint
        )
    }

    private var channelActions: some View {
        VStack(spacing: 10) {
            actionErrorBanner
            PrimaryButton(title: "Открыть чат", systemImage: "bubble.left.fill") {
                openChannelChat()
            }
            actionGrid {
                PeerActionButton(
                    icon: muted ? "bell.fill" : "bell.slash.fill",
                    title: muted ? "Включить звук" : "Выключить звук",
                    tint: muted ? Sandi.success : Sandi.accent3,
                    loading: muteBusy
                ) {
                    Task { await toggleMute() }
                }
                PeerActionButton(icon: "square.and.pencil", title: "Новый пост", tint: Sandi.accent2) {
                    showChannelComposer = true
                }
            }
            PeerActionButton(
                icon: "rectangle.portrait.and.arrow.right",
                title: "Покинуть канал",
                tint: Sandi.danger,
                destructive: true,
                loading: leaveBusy
            ) {
                Haptics.medium()
                showLeaveConfirm = true
            }
        }
    }

    private var channelAboutSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "О канале", subtitle: "Описание")
            Text(channelAbout)
                .font(.system(size: 14.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(13)
                .sandiGlassCard(radius: 20)
        }
    }

    @ViewBuilder
    private var channelPinnedSection: some View {
        if let post = channelInfo?.pinned {
            let preview = pinnedPreview(post)
            if !preview.isEmpty {
                let author = peerTrim(post.author)
                VStack(alignment: .leading, spacing: 9) {
                    SectionHeader(title: "Закреплённый пост", subtitle: "Вверху канала")
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Sandi.gold)
                            Text(author.isEmpty ? "Закреплено" : "@" + author)
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .foregroundStyle(author.isEmpty ? Sandi.gold : Sandi.accent3)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(Fmt.chatTime(post.sentAt))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Sandi.faint)
                        }
                        Text(preview)
                            .font(.system(size: 14.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.text.opacity(0.94))
                            .lineLimit(8)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sandiGlassCard(radius: 20)
                }
            }
        }
    }

    private func pinnedPreview(_ post: ChannelPostItem) -> String {
        let raw = peerTrim(post.text)
        if post.kind == "text" { return raw }
        let rendered = previewText(kind: post.kind, text: post.text)
        return rendered.isEmpty ? raw : rendered
    }

    // MARK: - Группа

    @ViewBuilder
    private var groupContent: some View {
        if let info = groupInfo {
            VStack(alignment: .leading, spacing: 14) {
                groupHeaderCard
                groupActions
                if !groupOwner.isEmpty {
                    PeerInfoRow(
                        icon: "checkmark.seal.fill",
                        title: "@" + groupOwner,
                        subtitle: peerSameName(groupOwner, myUsername) ? "Создатель группы · это вы" : "Создатель группы",
                        tint: Sandi.gold
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sandiGlassCard(radius: 20)
                }
                groupMembersSection(info)
            }
        } else {
            errorView("Не удалось загрузить группу")
        }
    }

    private var groupHeaderCard: some View {
        PeerHeaderCard(
            title: groupTitle,
            handle: nil,
            subtitle: groupSubtitle,
            imageId: nil,
            emoji: "👥",
            token: model.token,
            online: false,
            badgeText: groupBadge.text,
            badgeIcon: groupBadge.icon,
            badgeTint: groupBadge.tint
        )
    }

    private var groupActions: some View {
        VStack(spacing: 10) {
            actionErrorBanner
            PrimaryButton(title: "Открыть чат", systemImage: "bubble.left.fill") {
                openGroupChat()
            }
            PeerActionButton(
                icon: "rectangle.portrait.and.arrow.right",
                title: "Покинуть группу",
                tint: Sandi.danger,
                destructive: true,
                loading: leaveBusy
            ) {
                Haptics.medium()
                showLeaveConfirm = true
            }
        }
    }

    private func groupMembersSection(_ info: GroupInfo) -> some View {
        let members = info.members ?? []
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "Участники", subtitle: membersSubtitle(members))
            if members.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "person.2")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Sandi.faint)
                        .padding(.top, 1)
                    Text("Список участников пока недоступен.")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .sandiGlassCard(radius: 20)
            } else {
                PeerMembersList(
                    members: members,
                    owner: groupOwner.isEmpty ? nil : groupOwner,
                    myUsername: myUsername,
                    token: model.token
                )
            }
        }
    }

    private func membersSubtitle(_ members: [GroupMember]) -> String {
        guard !members.isEmpty else { return "Пока никого" }
        let online = members.filter { $0.online == true }.count
        return "В сети \(online) из \(members.count)"
    }

    // MARK: - Общие элементы действий

    @ViewBuilder
    private var actionErrorBanner: some View {
        if let actionError, !actionError.isEmpty {
            ErrorBanner(text: actionError)
        }
    }

    private func actionGrid<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ],
            spacing: 8
        ) {
            content()
        }
    }

    // MARK: - Текст подтверждения выхода

    private var leaveAlertTitle: String {
        switch target {
        case .channel: return "Покинуть канал?"
        case .group: return "Покинуть группу?"
        case .user: return "Закрыть профиль?"
        }
    }

    private var leaveAlertMessage: String {
        switch target {
        case .channel:
            if isChannelOwner {
                return "Вы владелец канала. После выхода владельцем станет следующий подписчик, а если подписчиков не останется — канал будет удалён."
            }
            return "Вы отпишетесь от канала «\(channelTitle)» и перестанете получать его посты."
        case .group:
            if peerSameName(groupOwner, myUsername) {
                return "Вы создатель группы. После выхода создателем станет следующий участник, а если участников не останется — группа будет удалена."
            }
            return "Вы выйдете из группы «\(groupTitle)» и перестанете получать сообщения."
        case .user:
            return ""
        }
    }

    // MARK: - Загрузка данных

    @MainActor
    private func load() async {
        loading = true
        errorText = nil
        notFound = false
        actionError = nil
        showLeaveConfirm = false

        switch target {
        case .user(let username, _):
            userProfile = nil
            botProfile = nil
            blocked = model.chats.first(where: { $0.target.dmUsername == username })?.badge == "заблокирован"
            await loadUser(username)
        case .channel(let id, _):
            channelInfo = nil
            muted = model.chats.first(where: { $0.target.channelID == id })?.muted ?? false
            await loadChannel(id)
        case .group(let id, _):
            groupInfo = nil
            await loadGroup(id)
        }
    }

    @MainActor
    private func loadUser(_ username: String) async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            errorText = "Нужно войти в Sandi, чтобы открыть профиль."
            return
        }
        let path = API.pathEncoded(username)

        // 1. Сначала проверяем, бот ли это: /bots/user/{username} отдаёт 404 для обычных людей.
        if let bot: BotPublic = try? await API.request("GET", "/bots/user/" + path, token: token), bot.isBot != false {
            guard !Task.isCancelled else { return }
            botProfile = bot
            userProfile = nil
            loading = false
            return
        }

        // 2. Обычный пользователь.
        do {
            let profile: UserProfile = try await API.request("GET", "/users/" + path, token: token)
            guard !Task.isCancelled else { return }
            userProfile = profile
            botProfile = nil
            loading = false

            // Точный статус блокировки: /blocked полезнее бейджа в списке чатов,
            // если переписки с человеком ещё нет.
            if let list: [PeerBlockedUser] = try? await API.request("GET", "/blocked", token: token) {
                guard !Task.isCancelled else { return }
                blocked = list.contains(where: { peerSameName($0.username, username) })
            }
        } catch let e as APIError {
            guard !Task.isCancelled else { return }
            loading = false
            if e.status == 404 {
                notFound = true
            } else {
                errorText = e.message
            }
        } catch {
            guard !Task.isCancelled else { return }
            loading = false
            errorText = "Не удалось загрузить профиль. Проверьте интернет и попробуйте ещё раз."
        }
    }

    @MainActor
    private func loadChannel(_ id: Int64) async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            errorText = "Нужно войти в Sandi, чтобы открыть канал."
            return
        }
        do {
            let info: ChannelInfo = try await API.request("GET", "/channels/\(id)", token: token)
            guard !Task.isCancelled else { return }
            channelInfo = info
            muted = info.muted ?? false
            loading = false
        } catch let e as APIError {
            guard !Task.isCancelled else { return }
            loading = false
            errorText = e.status == 404 ? "Канал не найден или вы не подписаны на него." : e.message
        } catch {
            guard !Task.isCancelled else { return }
            loading = false
            errorText = "Не удалось загрузить канал. Проверьте интернет и попробуйте ещё раз."
        }
    }

    @MainActor
    private func loadGroup(_ id: Int64) async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            errorText = "Нужно войти в Sandi, чтобы открыть группу."
            return
        }
        do {
            let info: GroupInfo = try await API.request("GET", "/groups/\(id)", token: token)
            guard !Task.isCancelled else { return }
            groupInfo = info
            loading = false
        } catch let e as APIError {
            guard !Task.isCancelled else { return }
            loading = false
            errorText = e.status == 404 ? "Группа не найдена или вы не состоите в ней." : e.message
        } catch {
            guard !Task.isCancelled else { return }
            loading = false
            errorText = "Не удалось загрузить группу. Проверьте интернет и попробуйте ещё раз."
        }
    }

    // MARK: - Действия с пользователем

    private func openChatWithPeer() {
        guard case .user(let username, _) = target else { return }
        let title: String
        let subtitle: String
        if isBot {
            title = resolvedUserTitle
            subtitle = "бот"
        } else if isSelf {
            title = "Избранное"
            subtitle = "Заметки и сохранённое"
        } else {
            title = resolvedUserTitle
            subtitle = "Sandi"
        }
        openChatIfNeeded(ChatTarget(kind: .dm(username), title: title, subtitle: subtitle))
    }

    private func openChannelChat() {
        guard case .channel(let id, _) = target else { return }
        openChatIfNeeded(ChatTarget(kind: .channel(id), title: channelTitle, subtitle: "канал"))
    }

    private func openGroupChat() {
        guard case .group(let id, _) = target else { return }
        openChatIfNeeded(ChatTarget(kind: .group(id), title: groupTitle, subtitle: "группа"))
    }

    /// Если лист открыт прямо из этого же чата — просто закрываем его,
    /// чтобы не класть в стек второй такой же экран. Иначе закрываем лист и открываем чат.
    private func openChatIfNeeded(_ chat: ChatTarget) {
        let m = model
        if let last = m.path.last, case .chat(let current, _) = last, current.key == chat.key {
            dismiss()
            return
        }
        dismissThen { m.openChat(chat) }
    }

    private func callUser(video: Bool) {
        guard case .user(let username, _) = target else { return }
        Haptics.medium()
        dismissThen {
            CallCenter.shared.startCall(to: username, video: video)
        }
    }

    private func openGift() {
        let user = targetUsername
        let m = model
        dismissThen {
            m.giftRecipientHint = user
            m.popToRoot()
            withAnimation(Motion.tab) { m.tab = .gifts }
        }
    }

    private func openOwnProfile() {
        let m = model
        let reduce = reduceMotion
        dismissThen {
            m.popToRoot()
            withAnimation(reduce ? nil : Motion.tab) { m.tab = .profile }
        }
    }

    // MARK: - Действия с каналом / группой

    @MainActor
    private func toggleMute() async {
        guard !muteBusy else { return }
        guard let token = model.token, !token.isEmpty else {
            actionError = "Нужно войти в Sandi."
            return
        }
        guard case .channel(let id, _) = target else { return }
        let next = !muted
        muteBusy = true
        actionError = nil
        defer { muteBusy = false }
        do {
            try await API.requestVoid("POST", "/channels/\(id)/mute", body: ["muted": next], token: token)
            if reduceMotion {
                muted = next
            } else {
                withAnimation(Motion.soft) { muted = next }
            }
            Haptics.success()
            model.showToast(
                next ? "Уведомления канала отключены" : "Уведомления канала включены",
                icon: next ? "bell.slash.fill" : "bell.fill",
                color: next ? Sandi.accent3 : Sandi.success
            )
            Task { await model.refreshChats() }
        } catch let e as APIError {
            Haptics.error()
            actionError = e.message
            model.showToast(e.message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        } catch {
            Haptics.error()
            let message = "Не удалось изменить звук канала. Попробуйте ещё раз."
            actionError = message
            model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    @MainActor
    private func leaveCurrent() async {
        guard !leaveBusy else { return }
        guard let token = model.token, !token.isEmpty else {
            actionError = "Нужно войти в Sandi."
            return
        }
        let path: String
        let successMessage: String
        switch target {
        case .channel(let id, _):
            path = "/channels/\(id)/leave"
            successMessage = "Вы покинули канал"
        case .group(let id, _):
            path = "/groups/\(id)/leave"
            successMessage = "Вы покинули группу"
        case .user:
            return
        }
        leaveBusy = true
        actionError = nil
        defer { leaveBusy = false }
        do {
            try await API.requestVoid("POST", path, token: token)
            Haptics.success()
            dismiss()
            model.showToast(successMessage, icon: "rectangle.portrait.and.arrow.right", color: Sandi.success)
            Task { await model.refreshChats() }
            // Если лист открыт из самого канала/группы — после выхода закрываем и этот чат
            // (как в веб-версии: closeChat()), иначе останется экран уже недоступного чата.
            popTargetChatIfNeeded(after: 0.4)
        } catch let e as APIError {
            Haptics.error()
            actionError = e.message
            model.showToast(e.message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        } catch {
            Haptics.error()
            let message = "Не удалось выйти. Проверьте интернет и попробуйте ещё раз."
            actionError = message
            model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    // MARK: - Действия с пользователем: блокировка

    @MainActor
    private func setBlocked(_ on: Bool) async {
        guard !blockBusy else { return }
        guard let token = model.token, !token.isEmpty else {
            actionError = "Нужно войти в Sandi."
            return
        }
        guard case .user(let username, _) = target else { return }
        blockBusy = true
        actionError = nil
        defer { blockBusy = false }
        do {
            try await API.requestVoid(
                "POST",
                "/users/" + API.pathEncoded(username) + "/block",
                body: ["on": on],
                token: token
            )
            blocked = on
            Haptics.success()
            model.showToast(
                on ? "Пользователь заблокирован" : "Пользователь разблокирован",
                icon: on ? "hand.raised.fill" : "hand.raised.slash.fill",
                color: on ? Sandi.danger : Sandi.success
            )
            Task { await model.refreshChats() }
        } catch let e as APIError {
            Haptics.error()
            actionError = e.message
            model.showToast(e.message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        } catch {
            Haptics.error()
            let message = "Не удалось изменить блокировку. Попробуйте ещё раз."
            actionError = message
            model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    // MARK: - Закрытие с задержкой (чтобы шторка успела уехать)

    /// Закрывает лист и выполняет действие через небольшую задержку: так навигация
    /// (чат, веб-режим, звонок) не спорит с анимацией закрытия `.sheet`.
    /// `MainActor.assumeIsolated` говорит компилятору, что `DispatchQueue.main` — это MainActor.
    private func dismissThen(_ delay: Double = 0.35, _ action: @escaping @MainActor () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                action()
            }
        }
    }

    /// Если лист открыт из чата этого же канала/группы, после выхода убираем и сам чат.
    /// Из списка чатов (`path` пуст) ничего не делаем.
    private func popTargetChatIfNeeded(after delay: Double) {
        let m = model
        let key = targetChatKey
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                guard let last = m.path.last, case .chat(let current, _) = last, current.key == key else { return }
                m.pop()
            }
        }
    }

    // MARK: - Время «был(а) в сети»

    private func presenceText(online: Bool?, lastSeen: String?) -> String {
        if online == true { return "в сети" }
        guard let date = Fmt.date(lastSeen) else { return "не в сети" }
        let minutes = Int(Date().timeIntervalSince(date) / 60)
        if minutes < 1 { return "был(а) только что" }
        if minutes < 60 { return "был(а) \(minutes) мин назад" }
        let time = Fmt.chatTime(lastSeen)
        if time.isEmpty { return "был(а) недавно" }
        return time.contains(":") ? "был(а) в \(time)" : "был(а) \(time)"
    }
}

// MARK: - Карточка-шапка (аватар, имя, статус, бейдж)

private struct PeerHeaderCard: View {
    let title: String
    var handle: String? = nil
    var subtitle: String? = nil
    var imageId: String? = nil
    var emoji: String? = nil
    var token: String? = nil
    var online: Bool = false
    var badgeText: String? = nil
    var badgeIcon: String? = nil
    var badgeTint: Color = Sandi.accent3

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Sandi.accent.opacity(0.65), Sandi.accent2.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 104, height: 104)
                        .blur(radius: 22)
                        .opacity(0.55)
                        .allowsHitTesting(false)

                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Sandi.accent, Sandi.accent2, Sandi.accent3],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                        .frame(width: 102, height: 102)

                    AvatarView(title: title, imageId: imageId, token: token, size: 88, emoji: emoji)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
                }
                .frame(width: 108, height: 108)

                if online {
                    Circle()
                        .fill(Sandi.success)
                        .frame(width: 19, height: 19)
                        .overlay(Circle().strokeBorder(Sandi.bg, lineWidth: 3))
                        .offset(x: -6, y: -6)
                        .accessibilityLabel("В сети")
                }
            }

            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 23, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)

                if let handle, !handle.isEmpty {
                    Text(handle)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                if let badgeText, !badgeText.isEmpty {
                    HStack(spacing: 5) {
                        if let badgeIcon, !badgeIcon.isEmpty {
                            Image(systemName: badgeIcon)
                                .font(.system(size: 9.5, weight: .bold))
                        }
                        Text(badgeText)
                            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(badgeTint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(badgeTint.opacity(0.15)))
                    .overlay(Capsule(style: .continuous).strokeBorder(badgeTint.opacity(0.38), lineWidth: 0.8))
                    .padding(.top, 1)
                }

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 30)
    }
}

// MARK: - Стеклянная кнопка действия

private struct PeerActionButton: View {
    let icon: String
    let title: String
    var tint: Color = Sandi.text
    var destructive: Bool = false
    var loading: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    private var color: Color { destructive ? Sandi.danger : tint }

    var body: some View {
        Button {
            guard enabled, !loading else { return }
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 8) {
                if loading {
                    ProgressView()
                        .tint(color)
                        .scaleEffect(0.68)
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 16, height: 16)
                }
                Text(title)
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
                Spacer(minLength: 0)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 13)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .disabled(!enabled || loading)
        .sandiGlassCapsule(tint: destructive ? Sandi.danger.opacity(0.14) : tint.opacity(0.14), interactive: true)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityLabel(Text(title))
    }
}

// MARK: - Витрина подарков у ника

private struct PeerGiftsStrip: View {
    let ids: [String]
    let emojis: String
    let catalog: [GiftDef]
    var onTap: (Int) -> Void = { _ in }

    private var shownIds: [String] { Array(ids.prefix(5)) }
    private var emojiChars: [Character] { Array(emojis) }

    private func fallbackEmoji(at index: Int) -> String {
        guard index >= 0, index < emojiChars.count else { return "🎁" }
        return String(emojiChars[index])
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(shownIds.enumerated()), id: \.offset) { pair in
                    let giftId = pair.element
                    let def = catalog.first(where: { $0.id == giftId })
                    let emoji = fallbackEmoji(at: pair.offset)
                    let rarityColor = Sandi.rarityColor(def?.rarity ?? "")
                    let giftTitle = def.map { $0.title.isEmpty ? "Подарок" : $0.title } ?? emoji

                    Button {
                        onTap(pair.offset)
                    } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(rarityColor.opacity(0.30))
                                .frame(width: 66, height: 66)
                                .blur(radius: 14)
                            if let def {
                                GiftImage(id: def.model.isEmpty ? def.id : def.model, size: 54)
                                    .shadow(color: rarityColor.opacity(0.45), radius: 10, x: 0, y: 4)
                            } else {
                                Text(emoji)
                                    .font(.system(size: 34))
                            }
                        }
                        .frame(width: 72, height: 72)

                        Text(giftTitle)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        if let def, !def.rarity.isEmpty {
                            RarityPill(rarity: def.rarity)
                        } else {
                            Text("Подарок")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Sandi.muted)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 104)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 7)
                    .sandiGlassCard(radius: 20)
                    .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.96))
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Список участников группы

private struct PeerMembersList: View {
    let members: [GroupMember]
    let owner: String?
    let myUsername: String
    let token: String?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(members.enumerated()), id: \.offset) { pair in
                memberRow(pair.element)
                if pair.offset < members.count - 1 {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 0.7)
                        .padding(.leading, 62)
                }
            }
        }
        .padding(.vertical, 4)
        .sandiGlassCard(radius: 24)
    }

    private func memberRow(_ member: GroupMember) -> some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                AvatarView(
                    title: member.username,
                    imageId: AppModel.avatarImageId(member.avatar),
                    token: token,
                    size: 40,
                    emoji: AppModel.avatarEmoji(member.avatar)
                )
                if member.online == true {
                    Circle()
                        .fill(Sandi.success)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(Sandi.bg, lineWidth: 2))
                        .offset(x: 1, y: 1)
                        .accessibilityLabel("В сети")
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(member.username)
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if peerSameName(member.username, myUsername) {
                        memberTag("вы", icon: nil, tint: Sandi.accent2)
                    }
                    if peerSameName(member.username, owner) {
                        memberTag("создатель", icon: "checkmark.seal.fill", tint: Sandi.gold)
                    }
                }
                Text(member.online == true ? "в сети" : "не в сети")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(member.online == true ? Sandi.success : Sandi.faint)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func memberTag(_ text: String, icon: String?, tint: Color) -> some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule(style: .continuous).fill(tint.opacity(0.14)))
        .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 0.7))
    }
}

// MARK: - Строка «иконка + заголовок + подпись»

private struct PeerInfoRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var tint: Color = Sandi.accent3
    var titleColor: Color = Sandi.text
    var monospacedTitle: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: monospacedTitle ? .monospaced : .rounded))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Локальные модели / утилиты

/// Ответ `GET /blocked`: нужен только ник, чтобы понять, заблокирован ли человек.
private struct PeerBlockedUser: Decodable {
    let username: String
}

private func peerTrim(_ value: String?) -> String {
    (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func peerSameName(_ a: String?, _ b: String?) -> Bool {
    let lhs = peerTrim(a)
    let rhs = peerTrim(b)
    return !lhs.isEmpty && !rhs.isEmpty && lhs.caseInsensitiveCompare(rhs) == .orderedSame
}

/// «1 подписчик», «2 подписчика», «5 подписчиков» с учётом правил русского языка.
private func peerCount(_ count: Int, one: String, few: String, many: String) -> String {
    let n = max(0, count)
    let mod100 = n % 100
    let mod10 = n % 10
    let word: String
    if mod100 >= 11 && mod100 <= 14 {
        word = many
    } else {
        switch mod10 {
        case 1: word = one
        case 2, 3, 4: word = few
        default: word = many
        }
    }
    return "\(Fmt.num(n)) \(word)"
}

/// CSV из `displayGiftIds` → массив id (пустые элементы отбрасываются).
private func peerCSV(_ raw: String?) -> [String] {
    peerTrim(raw)
        .split(separator: ",")
        .map { peerTrim(String($0)) }
        .filter { !$0.isEmpty }
}

/// Безопасный JS-литерал строки (двойные кавычки, JSON-экранирование).
private func peerJSQuoted(_ value: String) -> String {
    if let data = try? JSONSerialization.data(withJSONObject: [value]),
       let json = String(data: data, encoding: .utf8),
       json.count >= 2 {
        return String(json.dropFirst().dropLast())
    }
    let escaped = value
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
        .replacingOccurrences(of: "\r", with: "\\r")
    return "\"" + escaped + "\""
}
