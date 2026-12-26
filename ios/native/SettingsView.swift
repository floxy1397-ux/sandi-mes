import SwiftUI
import Foundation

// MARK: - Настройки Sandi

/// Шторка «Настройки»: нативные переключатели (полный режим, снег), нативный промокод,
/// быстрый доступ к старым функциям веб-версии (через `WebTarget.js`) и опасная зона.
///
/// Открывается как `.sheet` из чат-листа, чата и профиля; `AppModel` передаётся
/// вызывающим через `.environmentObject(model)`. `presentationDetents` задаются здесь,
/// поэтому вызывающему достаточно `SettingsView().environmentObject(model)`.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("sandi.snow") private var snowOn = true
    @AppStorage("sandi.fullmode") private var fullMode = false

    @State private var appeared = false
    @State private var showLogoutConfirm = false

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    profileCard
                        .settingsReveal(appeared, index: 0, reduceMotion: reduceMotion)
                    nativeSection
                        .settingsReveal(appeared, index: 1, reduceMotion: reduceMotion)
                    communicationSection
                        .settingsReveal(appeared, index: 2, reduceMotion: reduceMotion)
                    accountSection
                        .settingsReveal(appeared, index: 3, reduceMotion: reduceMotion)
                    documentsSection
                        .settingsReveal(appeared, index: 4, reduceMotion: reduceMotion)
                    aboutSection
                        .settingsReveal(appeared, index: 5, reduceMotion: reduceMotion)
                    dangerSection
                        .settingsReveal(appeared, index: 6, reduceMotion: reduceMotion)
                    footer
                        .settingsReveal(appeared, index: 7, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 38)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .confirmationDialog("Выйти из аккаунта?", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) {
                Haptics.medium()
                dismiss()
                // Сначала закрываем шторку, затем RootView показывает экран входа.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    model.logout()
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Вы сможете снова войти с тем же email. Аккаунт, переписка, подарки и боты останутся на сервере.")
        }
        .onAppear {
            if !appeared { appeared = true }
        }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Настройки")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Sandi \(SandiConfig.appVersion) · все функции")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
            }
            Spacer(minLength: 6)
            doneButton
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.90), Sandi.bg.opacity(0.64), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }

    private var doneButton: some View {
        Button {
            Haptics.light()
            dismiss()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                Text("Готово")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Sandi.text)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
        .sandiGlassCapsule(interactive: true)
        .accessibilityLabel("Готово — закрыть настройки")
    }

    // MARK: - Профиль (кратко)

    private var profileCard: some View {
        SettingsProfileCard {
            openProfileTab()
        }
    }

    // MARK: - Настройки (нативно)

    private var nativeSection: some View {
        SettingsSection(title: "Основное", subtitle: "нативно") {
            VStack(spacing: 10) {
                VStack(spacing: 0) {
                    SettingsToggleRow(
                        icon: "rectangle.stack.fill",
                        title: "Полный режим (как в старой версии)",
                        subtitle: "Всё веб-приложение Sandi на одном экране",
                        tint: Sandi.accent2,
                        isOn: fullModeBinding,
                        footnote: "Включите, если нужны все старые функции на одном экране; выйти обратно — кнопка «назад» в шапке веб-режима."
                    )
                    SettingsRowDivider()
                    SettingsToggleRow(
                        icon: "snowflake",
                        title: "Снег в чатах",
                        subtitle: "Белые снежинки на фоне — как в старой версии",
                        tint: Sandi.accent3,
                        isOn: snowBinding
                    )
                }
                .sandiGlassCard(radius: 24)

                SettingsPromoCard()
            }
        }
    }

    // MARK: - Старые функции: общение и контент

    private var communicationSection: some View {
        SettingsSection(title: "Старые функции", subtitle: "откроются в веб-режиме") {
            VStack(spacing: 0) {
                ForEach(Array(SettingsView.communicationItems.enumerated()), id: \.element.id) { pair in
                    webRow(pair.element)
                    if pair.offset < SettingsView.communicationItems.count - 1 {
                        SettingsRowDivider()
                    }
                }
            }
            .sandiGlassCard(radius: 24)
        }
    }

    // MARK: - Старые функции: оформление и аккаунт

    private var accountSection: some View {
        SettingsSection(title: "Оформление и аккаунт", subtitle: "откроются в веб-режиме") {
            VStack(spacing: 0) {
                ForEach(Array(SettingsView.accountItems.enumerated()), id: \.element.id) { pair in
                    webRow(pair.element)
                    SettingsRowDivider()
                }
                SettingsRow(
                    icon: "rectangle.stack.fill",
                    title: "Полная версия (веб)",
                    subtitle: "Всё веб-приложение Sandi в этом окне — с кнопкой «назад»",
                    tint: Sandi.accent2
                ) {
                    openFullWeb()
                }
            }
            .sandiGlassCard(radius: 24)
        }
    }

    private func webRow(_ item: SettingsWebItem) -> some View {
        SettingsRow(
            icon: item.icon,
            title: item.title,
            subtitle: item.subtitle,
            tint: item.tint,
            isDestructive: item.isDestructive
        ) {
            openFeature(item.title, item.js)
        }
    }

    // MARK: - Документы и сайт

    private var documentsSection: some View {
        SettingsSection(title: "Документы и сайт", subtitle: "откроются внутри приложения") {
            VStack(spacing: 0) {
                SettingsRow(
                    icon: "doc.text.fill",
                    title: "Правила использования",
                    subtitle: "Условия сервиса Sandi",
                    tint: Sandi.gold
                ) {
                    openLink("Правила использования", url: SandiConfig.server + "/terms.html")
                }
                SettingsRowDivider()
                SettingsRow(
                    icon: "lock.fill",
                    title: "Политика конфиденциальности",
                    subtitle: "Как обрабатываются ваши данные",
                    tint: Sandi.success
                ) {
                    openLink("Политика конфиденциальности", url: SandiConfig.server + "/privacy.html")
                }
                SettingsRowDivider()
                SettingsRow(
                    icon: "globe",
                    title: "Сайт Sandi",
                    subtitle: "Официальный сайт и загрузка приложения",
                    tint: Sandi.accent2
                ) {
                    openLink("Сайт Sandi", url: SandiConfig.server + "/")
                }
            }
            .sandiGlassCard(radius: 24)
        }
    }

    // MARK: - О приложении

    private var aboutSection: some View {
        SettingsSection(title: "О приложении") {
            aboutCard
        }
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AppLogo(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sandi")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text("мессенджер с ИИ-помощником")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                }
                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 0.7)

            VStack(spacing: 9) {
                SettingsInfoRow(title: "Версия", value: "\(SandiConfig.appVersion) (\(SandiConfig.appBuild))")
                SettingsInfoRow(title: "Сборка", value: "Xcode 27.1 / iOS 27.1")
                SettingsInfoRow(title: "Режим", value: "нативное приложение + веб-режим")
                SettingsInfoRow(title: "Сервер", value: serverHost)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
    }

    private var serverHost: String {
        URL(string: SandiConfig.server)?.host ?? SandiConfig.server
    }

    // MARK: - Опасная зона

    private var dangerSection: some View {
        SettingsSection(title: "Опасная зона") {
            SettingsRow(
                icon: "rectangle.portrait.and.arrow.right",
                title: "Выйти из аккаунта",
                subtitle: "Сеанс на этом устройстве · аккаунт и переписка останутся на сервере",
                tint: Sandi.danger,
                isDestructive: true,
                showChevron: false
            ) {
                showLogoutConfirm = true
            }
            .sandiGlassCard(radius: 24)
        }
    }

    // MARK: - Подвал

    private var footer: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "safari.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
                Text("Звонки, истории, кружки, голосовой ввод, вложения, создание ботов и часть настроек работают в веб-режиме — это те же функции, что были в старой версии; снег, промокоды, профиль и настройки уже нативные.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))

            Text("Sandi’ для iPhone · версия \(SandiConfig.appVersion) (\(SandiConfig.appBuild))")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .multilineTextAlignment(.center)
            Text("Сделано с заботой о вашей переписке")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint.opacity(0.72))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
    }

    // MARK: - Данные строк «старых функций»

    /// Команды — по списку из задачи. Для профиля, блокировок и удаления аккаунта
    /// используется `openSettings({ page: true })`: на странице настроек есть пункты
    /// «Профиль и подарки» и «Заблокированные» (подсказка — в подзаголовке строки).
    /// В веб-приложении есть и прямые функции `openProfile()` / `showBlockedList()`
    /// (docs/IOS-FEATURE-PARITY.md, §7 и §12) — при желании их можно подставить сюда.
    private static let communicationItems: [SettingsWebItem] = [
        SettingsWebItem(
            id: "new-chat",
            icon: "person.badge.plus",
            title: "Новый чат (поиск людей)",
            subtitle: "Поиск людей и публичных каналов",
            js: "document.querySelector('#search')?.focus()",
            tint: Sandi.accent3
        ),
        SettingsWebItem(
            id: "new-group",
            icon: "person.3.fill",
            title: "Новая группа",
            subtitle: "Название, участники и правила",
            js: "newGroup()",
            tint: Sandi.accent
        ),
        SettingsWebItem(
            id: "new-channel",
            icon: "megaphone.fill",
            title: "Новый канал",
            subtitle: "Публичный или частный канал",
            js: "newChannel()",
            tint: Sandi.accent2
        ),
        SettingsWebItem(
            id: "bots",
            icon: "cpu",
            title: "Мои боты / создать бота",
            subtitle: "ИИ-создание, токены и список ботов",
            js: "openBots()",
            tint: Sandi.accent2
        ),
        SettingsWebItem(
            id: "online",
            icon: "circle.dashed",
            title: "Контакты (кто онлайн)",
            subtitle: "Кто из ваших чатов сейчас в сети",
            js: "document.querySelector('#storiesBtn')?.click()",
            tint: Sandi.success
        ),
        SettingsWebItem(
            id: "stories",
            icon: "play.circle.fill",
            title: "Истории",
            subtitle: "Смотреть истории; если пусто — добавить свою",
            js: "(async function(){ try { if (typeof loadStories === 'function') await loadStories(); await new Promise(function(r){ setTimeout(r, 400); }); if (Array.isArray(storyFeed) && storyFeed.length && typeof openStory === 'function') openStory(storyFeed, 0); else if (typeof addStory === 'function') addStory(); } catch(e) {} })()",
            tint: Sandi.accent2
        ),
        SettingsWebItem(
            id: "add-story",
            icon: "plus.circle.fill",
            title: "Добавить историю",
            subtitle: "Текст или фото — на 24 часа",
            js: "addStory()",
            tint: Sandi.gold
        ),
        SettingsWebItem(
            id: "ai",
            icon: "sparkles",
            title: "ИИ-помощник",
            subtitle: "Вопросы, идеи и помощь Sandi",
            js: "document.querySelector('#aiBtn')?.click()",
            tint: Sandi.accent2
        ),
        SettingsWebItem(
            id: "calls",
            icon: "phone.fill",
            title: "Звонки (журнал)",
            subtitle: "Журнал аудио- и видеозвонков",
            js: "document.querySelector('[data-tab=\"calls\"]')?.click()",
            tint: Sandi.success
        ),
        SettingsWebItem(
            id: "notifications",
            icon: "bell.fill",
            title: "Уведомления (список)",
            subtitle: "Последние уведомления Sandi",
            js: "document.querySelector('#notifBtn')?.click()",
            tint: Sandi.accent3
        )
    ]

    private static let accountItems: [SettingsWebItem] = [
        SettingsWebItem(
            id: "look",
            icon: "paintbrush.fill",
            title: "Оформление, обои, тема, язык",
            subtitle: "Обои, тема, акценты, размер текста, RU/EN",
            js: "openSettings({ page: true })",
            tint: Sandi.accent2
        ),
        SettingsWebItem(
            id: "sound",
            icon: "speaker.wave.2.fill",
            title: "Настройки уведомлений / звук",
            subtitle: "Push, вибрация, звук и проверка уведомления",
            js: "openSettings({ page: true })",
            tint: Sandi.accent3
        ),
        SettingsWebItem(
            id: "promo-web",
            icon: "ticket.fill",
            title: "Промокоды (веб)",
            subtitle: "Веб-окно промокода — запасной вариант",
            js: "openPromo()",
            tint: Sandi.gold
        ),
        SettingsWebItem(
            id: "web-profile",
            icon: "person.crop.circle.fill",
            title: "Мой профиль в веб-версии",
            subtitle: "В настройках → «Профиль и подарки»: аватар, юзернейм, пароль",
            js: "openSettings({ page: true })",
            tint: Sandi.accent3
        ),
        SettingsWebItem(
            id: "blocked",
            icon: "hand.raised.fill",
            title: "Блокировки",
            subtitle: "В настройках → «Заблокированные»: список и разблокировка",
            js: "openSettings({ page: true })",
            tint: Sandi.accent2
        ),
        SettingsWebItem(
            id: "delete-account",
            icon: "trash.fill",
            title: "Удаление аккаунта",
            subtitle: "Настройки → «Профиль и подарки» → «Удалить аккаунт» (необратимо)",
            js: "openSettings({ page: true })",
            tint: Sandi.danger,
            isDestructive: true
        )
    ]

    // MARK: - Действия

    /// Полный режим: `RootView` сам переключается на веб-приложение Sandi, как в старой IPA.
    /// `fullMode = true` ставим сразу (тумблер остаётся включённым), а шторку закрываем
    /// чуть позже — на случай, если SwiftUI не успеет снять её сам при смене корня.
    private var fullModeBinding: Binding<Bool> {
        Binding(
            get: { fullMode },
            set: { newValue in
                guard newValue != fullMode else { return }
                Haptics.selection()
                if newValue {
                    fullMode = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        dismiss()
                    }
                } else {
                    fullMode = false
                }
            }
        )
    }

    private var snowBinding: Binding<Bool> {
        Binding(
            get: { snowOn },
            set: { newValue in
                guard newValue != snowOn else { return }
                Haptics.selection()
                snowOn = newValue
            }
        )
    }

    /// Открыть старую веб-функцию: закрываем настройки и через 0.35 с выполняем JS.
    /// `WebScreen` сам подставит токен и выполнит команду после загрузки веб-приложения
    /// (примерно через 1.1 с после `didFinish`).
    private func openFeature(_ title: String, _ js: String) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            model.openWeb(title, js: js)
        }
    }

    /// Открыть веб-страницу (правила, политика, сайт) внутри приложения — как в ProfileView.
    private func openLink(_ title: String, url: String) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            model.openWeb(title, url: url)
        }
    }

    /// «Полная версия (веб)»: веб-приложение открывается поверх нативного, с кнопкой «назад».
    private func openFullWeb() {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            model.openWeb("Sandi · полная версия")
        }
    }

    /// «Открыть профиль»: закрываем настройки и переходим на вкладку «Профиль».
    /// Если настройки открыты из чата (стек не пуст) — сначала возвращаемся к корню.
    private func openProfileTab() {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            model.popToRoot()
            withAnimation(Motion.tab) { model.tab = .profile }
        }
    }
}

// MARK: - Секция

/// Заголовок-капс + содержимое (обычно стеклянная карточка).
private struct SettingsSection<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title.uppercased())
                    .tracking(0.6)
                    .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                Spacer(minLength: 6)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint.opacity(0.82))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, 4)
            content()
        }
    }
}

// MARK: - Иконка в цветном кружке

private struct SettingsIconBadge: View {
    let icon: String
    var tint: Color = Sandi.accent3
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.16))
            Image(systemName: icon)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(tint.opacity(0.24), lineWidth: 0.7))
        .accessibilityHidden(true)
    }
}

// MARK: - Строка-действие

private struct SettingsRow: View {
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
                SettingsIconBadge(icon: icon, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(isDestructive ? Sandi.danger : Sandi.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .minimumScaleFactor(0.85)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 6)
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isDestructive ? Sandi.danger.opacity(0.65) : Sandi.faint)
                        .accessibilityHidden(true)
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

// MARK: - Строка с тумблером

private struct SettingsToggleRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var tint: Color = Sandi.accent3
    @Binding var isOn: Bool
    var footnote: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                SettingsIconBadge(icon: icon, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .minimumScaleFactor(0.85)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $isOn)
                    .labelsHidden()
                    .tint(tint)
                    .accessibilityLabel(title)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)

            if let footnote {
                Text(footnote)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .padding(.leading, 58)
                    .padding(.trailing, 13)
                    .padding(.bottom, 12)
            }
        }
    }
}

// MARK: - Разделитель строк

private struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 0.7)
            .padding(.leading, 58)
            .allowsHitTesting(false)
    }
}

// MARK: - Строка «параметр — значение» (О приложении)

private struct SettingsInfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Карточка профиля

private struct SettingsProfileCard: View {
    @EnvironmentObject private var model: AppModel
    let onOpenProfile: () -> Void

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

    private var balanceIcon: String {
        model.infinite ? "infinity" : "sparkles"
    }

    var body: some View {
        VStack(spacing: 0) {
            topRow
                .padding(.horizontal, 13)
                .padding(.top, 14)
                .padding(.bottom, 12)

            balanceRow
                .padding(.horizontal, 13)
                .padding(.bottom, 12)

            SettingsRowDivider()

            SettingsRow(
                icon: "person.crop.circle.fill",
                title: "Открыть профиль",
                subtitle: "Аватар, витрина подарков и коллекция",
                tint: Sandi.accent3
            ) {
                onOpenProfile()
            }
        }
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 26)
    }

    private var topRow: some View {
        HStack(spacing: 12) {
            AvatarView(
                title: displayName,
                imageId: AppModel.avatarImageId(model.me?.avatar),
                token: model.token,
                size: 58,
                emoji: AppModel.avatarEmoji(model.me?.avatar)
            )
            .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
            .shadow(color: Sandi.accent.opacity(0.30), radius: 14, x: 0, y: 6)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(displayName)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if model.infinite {
                        Text("👑")
                            .font(.system(size: 14))
                            .accessibilityHidden(true)
                    }
                }
                if let handle {
                    Text(handle)
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if let email = model.me?.email, !email.isEmpty {
                    Text(email)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }

            Spacer(minLength: 6)
        }
    }

    private var balanceRow: some View {
        HStack(spacing: 8) {
            Image(systemName: balanceIcon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(model.infinite ? Sandi.gold : Sandi.accent3)
                .accessibilityHidden(true)
            Text("Баланс")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
            Spacer(minLength: 8)
            Text(balanceText)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(model.infinite ? Sandi.gold : Sandi.text)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 0.7))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Промокод (нативно)

/// Нативная активация промокода: `POST /coins/promo` через `AppModel.redeemPromo(_:)`.
/// Баланс в карточке профиля обновляется сам (`model.coins` — `@Published`).
private struct SettingsPromoCard: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var code = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var successText: String?
    @FocusState private var focused: Bool

    private var trimmed: String {
        code.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// При вводе нового кода убираем прошлый результат (успех или ошибку).
    /// Если SwiftUI повторно пришлёт то же значение (например, после очистки поля
    /// программно), результат не трогаем.
    private var codeBinding: Binding<String> {
        Binding(
            get: { code },
            set: { newValue in
                let changed = newValue != code
                code = newValue
                guard changed else { return }
                if errorText != nil { errorText = nil }
                if successText != nil { successText = nil }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            field

            PrimaryButton(
                title: "Активировать",
                systemImage: "ticket.fill",
                enabled: !trimmed.isEmpty && !busy,
                loading: busy
            ) {
                activate()
            }

            result
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
        .animation(reduceMotion ? nil : Motion.appear, value: errorText)
        .animation(reduceMotion ? nil : Motion.appear, value: successText)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            SettingsIconBadge(icon: "ticket.fill", tint: Sandi.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text("Промокод")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Пополните баланс scoins — код активируется нативно, без веб-режима.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "ticket")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.gold)
                .accessibilityHidden(true)
            TextField("Код промокода", text: codeBinding)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focused)
                .onSubmit { activate() }
                .accessibilityLabel("Код промокода")
            if !code.isEmpty {
                Button {
                    code = ""
                    errorText = nil
                    successText = nil
                    Haptics.light()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Sandi.faint)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityLabel("Очистить поле промокода")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(focused ? Sandi.accent.opacity(0.75) : Color.white.opacity(0.10), lineWidth: focused ? 1.2 : 0.7)
        )
        .disabled(busy)
    }

    @ViewBuilder
    private var result: some View {
        if let errorText {
            ErrorBanner(text: errorText)
                .transition(.opacity.combined(with: .move(edge: .top)))
        } else if let successText {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Sandi.success)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
                Text(successText)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Sandi.success.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Sandi.success.opacity(0.35), lineWidth: 0.8))
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func activate() {
        guard !busy else { return }
        let value = trimmed
        guard !value.isEmpty else {
            successText = nil
            errorText = "Введите код промокода"
            Haptics.error()
            return
        }
        focused = false
        busy = true
        errorText = nil
        successText = nil
        Task { @MainActor in
            let (ok, message) = await model.redeemPromo(value)
            busy = false
            if ok {
                code = ""
                successText = message
                Haptics.success()
                model.showToast(message, icon: "ticket.fill", color: Sandi.success)
            } else {
                errorText = message
                Haptics.error()
            }
        }
    }
}

// MARK: - Элемент списка «старых функций»

/// Описание строки, открывающей веб-функцию: иконка, заголовок, пояснение, цвет
/// и JS-команда, которая выполнится в `WebScreen` после загрузки веб-приложения.
private struct SettingsWebItem: Identifiable {
    let id: String
    let icon: String
    let title: String
    let subtitle: String
    let js: String
    var tint: Color = Sandi.accent3
    var isDestructive: Bool = false
}

// MARK: - Появление секций (стаггер, с учётом Reduce Motion)

private struct SettingsReveal: ViewModifier {
    let appeared: Bool
    let index: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let anim: Animation? = reduceMotion ? nil : Motion.appear.delay(Double(index) * 0.045)
        return content
            .opacity(appeared ? 1 : 0)
            .offset(y: (appeared || reduceMotion) ? 0 : 16)
            .animation(anim, value: appeared)
    }
}

private extension View {
    func settingsReveal(_ appeared: Bool, index: Int, reduceMotion: Bool) -> some View {
        modifier(SettingsReveal(appeared: appeared, index: index, reduceMotion: reduceMotion))
    }
}
