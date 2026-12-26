import SwiftUI
import UIKit

// MARK: - Профиль

/// Корень вкладки «Профиль». NavigationStack живёт в Shell; фон `SandiBackground()` рисуем сами
/// (как в GiftsView), чтобы вкладка была самодостаточной и стекло играло на своих пятнах.
struct ProfileView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var appeared = false
    @State private var refreshing = false
    @State private var glow = false
    @State private var showLogoutConfirm = false
    @State private var showEditProfile = false
    @State private var showcaseSelection: ShowcaseSelection?
    @State private var showDeleteConfirm = false
    @State private var deleteWord = ""
    @State private var deleteBusy = false

    // MARK: - Производные значения

    private var username: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayName: String {
        username.isEmpty ? "Без имени" : username
    }

    private var handle: String? {
        username.isEmpty ? nil : "@" + username
    }

    private var balanceText: String {
        model.infinite ? "∞" : Fmt.coins(model.coins)
    }

    private var collectionCount: Int {
        if let c = model.collection { return c.count }
        return model.myGifts.count
    }

    private var collectionUnique: Int {
        if let c = model.collection { return c.unique }
        return Set(model.myGifts.map { $0.gift }).count
    }

    private var collectionValue: Int {
        if let c = model.collection { return c.value }
        return model.myGifts.reduce(0) { $0 + $1.value }
    }

    /// Подарки «у ника»: `displayGiftIds` (до трёх id каталога), затем ищем их в моих подарках
    /// (там есть rarity/title) или в каталоге. Если ничего не нашли — рисуем заглушку.
    private var showcaseItems: [ProfileShowcaseItem] {
        model.displayGiftIds.prefix(3).map { id in
            if let item = model.myGifts.first(where: { $0.gift == id || $0.model == id }) {
                let imageId = !item.gift.isEmpty ? item.gift : (!item.model.isEmpty ? item.model : id)
                return ProfileShowcaseItem(id: id, imageId: imageId, title: item.title, emoji: item.emoji, rarity: item.rarity, skinId: item.skin, backdropId: item.backdrop, modelId: item.model.isEmpty ? id : item.model, num: item.num)
            }
            if let def = model.gifts.first(where: { $0.id == id }) {
                return ProfileShowcaseItem(id: id, imageId: def.id, title: def.title, emoji: def.emoji, rarity: def.rarity, skinId: "classic", backdropId: "classic", modelId: def.model.isEmpty ? def.id : def.model, num: nil)
            }
            return ProfileShowcaseItem(id: id, imageId: id, title: "Подарок", emoji: "🎁", rarity: "", skinId: "classic", backdropId: "classic", modelId: id, num: nil)
        }
    }

    private var avatarRingColors: [Color] {
        if model.infinite {
            return [Sandi.gold, Color(hex: "FF9F43"), Color(hex: "FFD166")]
        }
        return [Sandi.accent, Sandi.accent2]
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    profileCard
                        .profileReveal(appeared, index: 0, reduceMotion: reduceMotion)
                    showcaseSection
                        .profileReveal(appeared, index: 1, reduceMotion: reduceMotion)
                    collectionSection
                        .profileReveal(appeared, index: 2, reduceMotion: reduceMotion)
                    actionsSection
                        .profileReveal(appeared, index: 3, reduceMotion: reduceMotion)
                    logoutCard
                        .profileReveal(appeared, index: 4, reduceMotion: reduceMotion)
                    footer
                        .profileReveal(appeared, index: 5, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 118)
            }
            .refreshable {
                await model.refreshGiftData()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Выйти из аккаунта?", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) {
                Haptics.medium()
                model.logout()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Вы сможете снова войти с тем же email. Переписка, подарки и боты останутся на сервере.")
        }
        .sheet(isPresented: $showEditProfile) {
            EditProfileView().environmentObject(model)
        }
        .sheet(item: $showcaseSelection) { sel in
            ShowcaseMenu(entries: showcaseEntries, initialIndex: sel.index, ownerName: username, onOpenGift: { giftId in
                model.push(.gift(giftId))
            })
            .environmentObject(model)
        }
        .alert("Удалить аккаунт?", isPresented: $showDeleteConfirm) {
            TextField("Введите УДАЛИТЬ", text: $deleteWord)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Удалить навсегда", role: .destructive) {
                Task { await deleteAccount() }
            }
            Button("Отмена", role: .cancel) { deleteWord = "" }
        } message: {
            Text("Аккаунт, переписка, подарки и боты будут удалены безвозвратно. Для подтверждения введите слово УДАЛИТЬ.")
        }
        .onAppear {
            if !appeared { appeared = true }
            startGlow()
        }
    }

    // MARK: - Заголовок

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Профиль")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text(model.infinite ? "Создатель · Администратор" : "Аккаунт и настройки")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(model.infinite ? Sandi.gold : Sandi.faint)
            }
            Spacer(minLength: 6)
            GlassIconButton(systemName: "gearshape.fill", size: 42) {
                Haptics.light()
                model.popToRoot()
                withAnimation(Motion.tab) { model.tab = .settings }
            }
            .accessibilityLabel("Настройки")
            refreshButton
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.88), Sandi.bg.opacity(0.62), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private var refreshButton: some View {
        if refreshing {
            ProgressView()
                .tint(Sandi.text)
                .scaleEffect(0.8)
                .frame(width: 42, height: 42)
                .sandiGlassCapsule()
                .accessibilityLabel("Обновляем профиль")
        } else {
            GlassIconButton(systemName: "arrow.clockwise", size: 42) {
                refresh()
            }
            .accessibilityLabel("Обновить профиль")
        }
    }

    private func refresh() {
        guard !refreshing else { return }
        refreshing = true
        Task { @MainActor in
            // refreshGiftData сам перезапрашивает /me, /coins, /gifts/mine и чаты.
            await model.refreshGiftData()
            refreshing = false
            Haptics.success()
            model.showToast("Профиль обновлён", icon: "arrow.clockwise", color: Sandi.accent3)
        }
    }

    private func startGlow() {
        guard !reduceMotion, !glow else { return }
        withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) {
            glow = true
        }
    }

    // MARK: - Карточка профиля

    private var profileCard: some View {
        VStack(spacing: 14) {
            avatarBlock
            nameBlock
            if model.infinite {
                infiniteBadge
            }
            balanceChip
            if handle == nil {
                usernameHint
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 30)
    }

    private var avatarBlock: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: avatarRingColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 116, height: 116)
                .blur(radius: 24)
                .opacity(glow ? 0.62 : 0.32)
                .allowsHitTesting(false)

            Circle()
                .strokeBorder(
                    LinearGradient(colors: avatarRingColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 2.2
                )
                .frame(width: 106, height: 106)

            Circle()
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                .frame(width: 100, height: 100)

            AvatarView(
                title: displayName,
                imageId: AppModel.avatarImageId(model.me?.avatar),
                token: model.token,
                size: 92,
                emoji: AppModel.avatarEmoji(model.me?.avatar)
            )
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))

        }
        .frame(width: 124, height: 124)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Аватар: \(displayName)")
    }

    private var nameBlock: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text(displayName)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if model.infinite || model.isCreator(model.me?.username) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Sandi.gold)
                        .shadow(color: Sandi.gold.opacity(0.55), radius: 8, x: 0, y: 2)
                        .accessibilityLabel("Создатель · Администратор")
                }
            }

            if let handle {
                Text(handle)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
                    .lineLimit(1)
            }

            if let email = model.me?.email, !email.isEmpty {
                Text(email)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var infiniteBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Sandi.gold)
            Text("Создатель · Администратор")
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(Sandi.gold)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule(style: .continuous).fill(Sandi.gold.opacity(0.14)))
        .overlay(Capsule(style: .continuous).strokeBorder(Sandi.gold.opacity(0.42), lineWidth: 0.8))
        .shadow(color: Sandi.gold.opacity(0.28), radius: 10, x: 0, y: 4)
    }

    private var balanceChip: some View {
        HStack(spacing: 8) {
            Image(systemName: model.infinite ? "infinity" : "sparkles")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(model.infinite ? Sandi.gold : Sandi.accent3)
            Text("Баланс")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
            Spacer(minLength: 8)
            Text(balanceText)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(model.infinite ? Sandi.gold : Sandi.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
        .accessibilityElement(children: .combine)
    }

    private var usernameHint: some View {
        VStack(spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "at")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                    .padding(.top, 1)
                Text("Юзернейм не задан. Придумайте его в настройках профиля — по нему вас будут находить друзья.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            SoftButton(title: "Придумать юзернейм", systemImage: "at") {
                showEditProfile = true
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    // MARK: - Витрина «у ника»

    private var showcaseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "Подарки у ника",
                subtitle: model.displayGiftIds.isEmpty ? "Витрина рядом с вашим именем" : "Нажмите на подарок — откроется витрина"
            )
            if showcaseItems.isEmpty {
                emptyShowcase
            } else {
                ProfileGiftsStrip(items: showcaseItems) { idx in
                    Haptics.light()
                    showcaseSelection = ShowcaseSelection(index: idx)
                }
            }
        }
    }

    private var showcaseEntries: [ShowcaseEntry] {
        showcaseItems.enumerated().map { idx, item in
            ShowcaseEntry(
                id: "\(item.id)#\(idx)",
                giftId: item.id,
                modelId: item.modelId,
                title: item.title,
                emoji: item.emoji,
                rarity: item.rarity,
                skinId: item.skinId.isEmpty ? "classic" : item.skinId,
                backdropId: item.backdropId.isEmpty ? "classic" : item.backdropId,
                num: item.num
            )
        }
    }

    private var emptyShowcase: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.16)).frame(width: 38, height: 38)
                Image(systemName: "gift")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Витрина пока пуста")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Выберите подарки в «Моих подарках» — они появятся рядом с ником.")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                goToGifts()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sandi.faint)
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.9))
            .accessibilityLabel("Открыть «Мои подарки»")
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 20)
    }

    // MARK: - Коллекция

    private var collectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Коллекция", subtitle: "Подарки, которые вы собрали")
            HStack(spacing: 9) {
                ProfileStatTile(icon: "gift.fill", value: Fmt.num(collectionCount), title: "Всего подарков", tint: Sandi.accent3)
                ProfileStatTile(icon: "sparkles", value: Fmt.num(collectionUnique), title: "Уникальных", tint: Sandi.accent2)
                ProfileStatTile(icon: "star.circle.fill", value: Fmt.num(collectionValue), title: "Ценность, scoins", tint: Sandi.gold)
            }
            quickLinks
        }
    }

    private var quickLinks: some View {
        VStack(spacing: 0) {
            ProfileActionRow(
                icon: "person.crop.circle",
                title: "Редактировать профиль",
                subtitle: "Аватар, @username, пароль, витрина",
                tint: Sandi.accent3
            ) {
                showEditProfile = true
            }
            ProfileRowDivider()
            ProfileActionRow(
                icon: "gearshape.fill",
                title: "Настройки и все функции",
                subtitle: "Снег, промокод, звук, оформление",
                tint: Sandi.accent3
            ) {
                Haptics.selection()
                model.popToRoot()
                withAnimation(Motion.tab) { model.tab = .settings }
            }
            ProfileRowDivider()
            ProfileActionRow(
                icon: "gift.fill",
                title: "Мои подарки",
                subtitle: "Коллекция, витрина и продажа",
                tint: Sandi.gold
            ) {
                goToGifts()
            }
            ProfileRowDivider()
            ProfileActionRow(
                icon: "cpu",
                title: "Боты",
                subtitle: "ИИ-боты Sandi",
                tint: Sandi.accent3
            ) {
                goToBots()
            }
        }
        .sandiGlassCard(radius: 22)
    }

    // MARK: - Сервисы и документы

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Сервисы и документы", subtitle: "Звонки, истории и правовая информация")
            VStack(spacing: 0) {
                ProfileActionRow(icon: "phone.fill", title: "Звонки", subtitle: "Журнал аудио- и видеозвонков", tint: Sandi.success) {
                    model.rootModal = .calls
                }
                ProfileRowDivider()
                ProfileActionRow(icon: "play.circle.fill", title: "Истории", subtitle: "Смотреть и добавлять", tint: Sandi.accent2) {
                    model.rootModal = .stories
                }
                ProfileRowDivider()
                ProfileActionRow(icon: "magnifyingglass", title: "Найти канал", subtitle: "Поиск публичных каналов", tint: Sandi.accent3) {
                    model.rootModal = .channelSearch
                }
                ProfileRowDivider()
                ProfileActionRow(icon: "hand.raised.fill", title: "Политика конфиденциальности", subtitle: "Откроется в Safari", tint: Sandi.success) {
                    openExternal(SandiConfig.server + "/privacy.html")
                }
                ProfileRowDivider()
                ProfileActionRow(icon: "doc.text.fill", title: "Правила использования", subtitle: "Откроется в Safari", tint: Sandi.gold) {
                    openExternal(SandiConfig.server + "/terms.html")
                }
                ProfileRowDivider()
                ProfileActionRow(icon: "trash.fill", title: "Удаление аккаунта", tint: Sandi.danger, isDestructive: true) {
                    deleteWord = ""
                    showDeleteConfirm = true
                }
            }
            .sandiGlassCard(radius: 24)
        }
    }

    private func openExternal(_ raw: String) {
        guard let url = URL(string: raw) else { return }
        Haptics.light()
        UIApplication.shared.open(url)
    }

    @MainActor
    private func deleteAccount() async {
        guard !deleteBusy else { return }
        guard let token = model.token else { return }
        let word = deleteWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard word.uppercased() == "УДАЛИТЬ" else {
            model.showToast("Введите слово УДАЛИТЬ", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            return
        }
        deleteBusy = true
        defer { deleteBusy = false }
        do {
            try await API.requestVoid("POST", "/me/delete", body: ["confirm": word], token: token)
            Haptics.success()
            model.showToast("Аккаунт удалён", icon: "trash.fill", color: Sandi.danger)
            deleteWord = ""
            try? await Task.sleep(nanoseconds: 500_000_000)
            model.logout()
        } catch let e as APIError {
            Haptics.error()
            model.showToast(e.message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        } catch {
            Haptics.error()
            model.showToast("Не удалось удалить аккаунт", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    private var logoutCard: some View {
        ProfileActionRow(
            icon: "rectangle.portrait.and.arrow.right",
            title: "Выйти",
            subtitle: "Завершить сеанс на этом устройстве",
            tint: Sandi.danger,
            isDestructive: true,
            showChevron: false
        ) {
            showLogoutConfirm = true
        }
        .sandiGlassCard(radius: 22)
    }

    // MARK: - Подвал

    private var footer: some View {
        VStack(spacing: 5) {
            Text("Sandi’ для iPhone · версия \(SandiConfig.appVersion) (\(SandiConfig.appBuild)) · нативное приложение")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Сделано с заботой о вашей переписке")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint.opacity(0.72))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
    }

    // MARK: - Действия

    private func goToGifts() {
        guard model.tab != .gifts else { return }
        Haptics.selection()
        withAnimation(Motion.tab) { model.tab = .gifts }
    }

    private func goToBots() {
        guard model.tab != .bots else { return }
        Haptics.selection()
        withAnimation(Motion.tab) { model.tab = .bots }
    }
}

// MARK: - Плитка статистики

private struct ProfileStatTile: View {
    let icon: String
    let value: String
    let title: String
    let tint: Color

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().fill(tint.opacity(0.16)).frame(width: 34, height: 34)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
            }
            Text(value)
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .padding(.horizontal, 6)
        .sandiGlassCard(radius: 20)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Строка действия

private struct ProfileActionRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var tint: Color = Sandi.accent3
    var isDestructive: Bool = false
    var showChevron: Bool = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(isDestructive ? Sandi.danger : Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Sandi.faint)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
    }
}

private struct ProfileRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 0.7)
            .padding(.leading, 58)
            .allowsHitTesting(false)
    }
}

// MARK: - Витрина «у ника»

private struct ProfileShowcaseItem {
    let id: String
    let imageId: String
    let title: String
    let emoji: String
    let rarity: String
    let skinId: String
    let backdropId: String
    let modelId: String
    let num: Int?
}

private struct ProfileGiftsStrip: View {
    let items: [ProfileShowcaseItem]
    var onTap: (Int) -> Void = { _ in }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { pair in
                    Button {
                        onTap(pair.offset)
                    } label: {
                        ProfileShowcaseCard(item: pair.element)
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.96))
                }
            }
            .padding(.horizontal, 1)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

private struct ProfileShowcaseCard: View {
    let item: ProfileShowcaseItem

    private var rarityColor: Color {
        Sandi.rarityColor(item.rarity)
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(rarityColor.opacity(0.30))
                    .frame(width: 70, height: 70)
                    .blur(radius: 16)
                GiftSkinArt(giftId: item.id, model: item.modelId, skinId: item.skinId, backdropId: item.backdropId, size: 68, showBackdrop: false)
            }
            .frame(width: 76, height: 76)

            Text(item.title)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if item.rarity.isEmpty {
                Text(item.emoji + " подарок")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
            } else {
                RarityPill(rarity: item.rarity)
            }
        }
        .frame(width: 106)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .sandiGlassCard(radius: 22)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Sandi.faint)
                .padding(8)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Открыть витрину подарков")
    }
}

// MARK: - Появление секций (стаггер, с учётом Reduce Motion)

private struct ProfileReveal: ViewModifier {
    let appeared: Bool
    let index: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let anim: Animation? = reduceMotion ? nil : Motion.appear.delay(Double(index) * 0.055)
        return content
            .opacity(appeared ? 1 : 0)
            .offset(y: (appeared || reduceMotion) ? 0 : 18)
            .animation(anim, value: appeared)
    }
}

private extension View {
    func profileReveal(_ appeared: Bool, index: Int, reduceMotion: Bool) -> some View {
        modifier(ProfileReveal(appeared: appeared, index: index, reduceMotion: reduceMotion))
    }
}
