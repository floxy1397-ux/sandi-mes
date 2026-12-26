import SwiftUI

// MARK: - Настройки (нативные; веб — только для ещё не портированных функций)

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("sandi.snow") private var snowOn = true
    @AppStorage("sandi.fullmode") private var fullMode = false
    @AppStorage("sandi.notifySound") private var notifySound = true
    @AppStorage("sandi.notifyHaptics") private var notifyHaptics = true

    @State private var sheet: SettingsSheet?
    @State private var promoText = ""
    @State private var promoBusy = false
    @State private var promoMessage: String?
    @State private var promoOK = false
    @State private var showLogout = false
    @State private var appeared = false

    private var username: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var displayName: String {
        username.isEmpty ? "Без имени" : username
    }
    private var balanceText: String {
        model.infinite ? "∞ scoins" : Fmt.coins(model.coins)
    }

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    profileCard
                        .settingsReveal(appeared, index: 0, reduceMotion: reduceMotion)

                    section("Общение", subtitle: "Контакты, новые чаты, ИИ и уведомления") {
                        SettingsActionRow(icon: "person.2.fill", title: "Контакты (кто онлайн)", subtitle: "Люди из ваших чатов и их статус", tint: Sandi.success) { sheet = .contacts }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "person.badge.plus", title: "Новый чат", subtitle: "Поиск людей по @username", tint: Sandi.accent3) { sheet = .newChat }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "person.3.fill", title: "Новая группа", subtitle: "Название и участники", tint: Sandi.accent) { sheet = .createGroup }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "megaphone.fill", title: "Новый канал", subtitle: "Публичный или приватный", tint: Sandi.accent2) { sheet = .createChannel }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "sparkles", title: "ИИ-помощник", subtitle: "Ответит по вашей переписке", tint: Sandi.accent2) { sheet = .ai }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "bell.fill", title: "Уведомления", subtitle: model.notices.isEmpty ? "Пока пусто" : "\(model.notices.count) новых", tint: Sandi.gold, badge: model.notices.isEmpty ? nil : "\(model.notices.count)") { sheet = .notifications }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "hand.raised.fill", title: "Заблокированные", subtitle: "Кого вы заблокировали", tint: Sandi.danger) { sheet = .blocked }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "person.crop.circle", title: "Редактировать профиль", subtitle: "Аватар, @username, пароль, витрина", tint: Sandi.accent3) { sheet = .editProfile }
                    }

                    section("Внешний вид и уведомления", subtitle: "Нативные настройки приложения") {
                        SettingsToggleRow(icon: "snowflake", title: "Снег в чатах", subtitle: "Как в старой версии Sandi", tint: Sandi.accent3, isOn: $snowOn)
                        SettingsRowDivider()
                        SettingsToggleRow(icon: "speaker.wave.2.fill", title: "Звук новых сообщений", subtitle: "Короткий сигнал при входящем", tint: Sandi.accent, isOn: $notifySound)
                        SettingsRowDivider()
                        SettingsToggleRow(icon: "iphone.radiowaves.left.and.right", title: "Вибрация", subtitle: "Лёгкая отдача при входящем", tint: Sandi.accent2, isOn: $notifyHaptics)
                    }

                    promoCard
                        .settingsReveal(appeared, index: 1, reduceMotion: reduceMotion)

                    section("Полный режим", subtitle: "Как старая IPA — всё на одном экране") {
                        SettingsToggleRow(icon: "rectangle.stack.fill", title: "Полный режим (старая веб-версия)", subtitle: "Все веб-функции на одном экране; выйти — «назад» в шапке", tint: Sandi.accent2, isOn: fullModeBinding)
                        SettingsRowDivider()
                        SettingsActionRow(icon: "safari.fill", title: "Полная версия (веб)", subtitle: "Открыть всё веб-приложение Sandi", tint: Sandi.accent3) {
                            openWeb("Sandi · полная версия", js: nil)
                        }
                    }

                    section("Веб-функции (пока не нативно)", subtitle: "Работают на веб-движке, как в старой версии — открываются сразу на нужном экране") {
                        SettingsActionRow(icon: "phone.fill", title: "Звонки (журнал)", subtitle: "Аудио- и видеозвонки — из шапки чата", tint: Sandi.success) {
                            openWeb("Звонки", js: "document.querySelector('[data-tab=\"calls\"]')?.click()")
                        }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "play.circle.fill", title: "Истории", subtitle: "Смотреть и добавлять истории", tint: Sandi.accent2) {
                            openWeb("Истории", js: "(async function(){ try { if (typeof loadStories === 'function') await loadStories(); await new Promise(function(r){ setTimeout(r, 400); }); if (Array.isArray(storyFeed) && storyFeed.length && typeof openStory === 'function') openStory(storyFeed, 0); else if (typeof addStory === 'function') addStory(); } catch(e) {} })()")
                        }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "paintbrush.fill", title: "Обои, тема, язык, размер текста", subtitle: "Оформление веб-версии", tint: Sandi.gold) {
                            openWeb("Оформление", js: "openSettings({ page: true })")
                        }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "cpu", title: "Редактор ботов", subtitle: "Создание и настройка ИИ-ботов", tint: Sandi.accent3) {
                            openWeb("Боты", js: "openBots()")
                        }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "cube.fill", title: "3D-подарки", subtitle: "3D-просмотр — в веб-версии", tint: Sandi.accent) {
                            openWeb("Подарки 3D", js: nil)
                        }
                        Text("Всё остальное уже нативно: чаты и текст, подарки, фото/файлы/голосовые/стикеры, контакты, новый чат, группы и каналы, профиль, блокировки, ИИ-помощник, уведомления, снег, промокоды. Звонки (WebRTC), кружки (камера), истории, 3D и редактор ботов — следующие на очереди.")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }

                    section("О приложении", subtitle: "Sandi для iPhone") {
                        HStack(spacing: 12) {
                            AppLogo(size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Sandi \(SandiConfig.appVersion) (\(SandiConfig.appBuild))")
                                    .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                                Text("нативное приложение + веб-функции")
                                    .font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        SettingsRowDivider()
                        SettingsActionRow(icon: "doc.text.fill", title: "Правила использования", tint: Sandi.gold) {
                            openWeb("Правила", js: nil, url: SandiConfig.server + "/terms.html")
                        }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "hand.raised.fill", title: "Политика конфиденциальности", tint: Sandi.success) {
                            openWeb("Политика", js: nil, url: SandiConfig.server + "/privacy.html")
                        }
                        SettingsRowDivider()
                        SettingsActionRow(icon: "globe", title: "Сайт Sandi", tint: Sandi.accent2) {
                            openWeb("Сайт Sandi", js: nil, url: SandiConfig.server + "/")
                        }
                    }

                    Button {
                        Haptics.medium()
                        showLogout = true
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                            Text("Выйти из аккаунта").font(.system(size: 15, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(Sandi.danger)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.97))
                    .sandiGlassCapsule()
                    .padding(.top, 2)

                    Text("Sandi · \(SandiConfig.appVersion) · сборка Xcode 27.1 / iOS 27.1 · аккаунт и переписка на сервере")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.bottom, 14)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .preferredColorScheme(.dark)
        .tint(Sandi.accent3)
        .sheet(item: $sheet) { which in
            switch which {
            case .contacts: ContactsView().environmentObject(model)
            case .newChat: NewChatView().environmentObject(model)
            case .createGroup: CreateGroupView().environmentObject(model)
            case .createChannel: CreateChannelView().environmentObject(model)
            case .ai: AIAssistantView().environmentObject(model)
            case .notifications: NotificationsView().environmentObject(model)
            case .blocked: BlockedView().environmentObject(model)
            case .editProfile: EditProfileView().environmentObject(model)
            }
        }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $showLogout, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) {
                Haptics.medium()
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { model.logout() }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Вы сможете снова войти с тем же email. Переписка, подарки и боты останутся на сервере.")
        }
        .onAppear { appeared = true }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Настройки").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
                Text("Sandi \(SandiConfig.appVersion) · всё под рукой").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.faint)
            }
            Spacer(minLength: 6)
            SoftButton(title: "Готово", systemImage: "checkmark", tint: Sandi.text) { dismiss() }
                .frame(width: 118)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .background(
            LinearGradient(colors: [Sandi.bg.opacity(0.9), Sandi.bg.opacity(0.62), Sandi.bg.opacity(0)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: - Карточка профиля

    private var profileCard: some View {
        HStack(spacing: 13) {
            AvatarView(
                title: displayName,
                imageId: AppModel.avatarImageId(model.me?.avatar),
                token: model.token,
                size: 62,
                emoji: AppModel.avatarEmoji(model.me?.avatar)
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(displayName).font(.system(size: 19, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text).lineLimit(1)
                Text(username.isEmpty ? "Без @username" : "@" + username)
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
                HStack(spacing: 6) {
                    Image(systemName: model.infinite ? "infinity" : "circle.hexagongrid.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(balanceText).font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .foregroundStyle(model.infinite ? Sandi.gold : Sandi.accent3)
            }
            Spacer(minLength: 0)
            GlassIconButton(systemName: "pencil", size: 40) { sheet = .editProfile }
                .accessibilityLabel("Редактировать профиль")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 26)
    }

    // MARK: - Промокод

    private var promoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Промокод", subtitle: "Пополняет баланс scoins — нативно, без веба")
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "ticket.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Sandi.gold)
                    TextField("Код, например SANDI100", text: $promoText)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .tint(Sandi.accent3)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { redeem() }
                }
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.7))
                Button {
                    redeem()
                } label: {
                    if promoBusy {
                        ProgressView().tint(.white).scaleEffect(0.8).frame(width: 46, height: 46)
                    } else {
                        Image(systemName: "arrow.right").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white).frame(width: 46, height: 46)
                    }
                }
                .background(Circle().fill(Sandi.accentGradient))
                .buttonStyle(PressScaleStyle(scale: 0.92))
                .disabled(promoBusy || promoText.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(promoText.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
            }
            if let msg = promoMessage, !msg.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: promoOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    Text(msg).font(.system(size: 12.5, weight: .semibold, design: .rounded)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(promoOK ? Sandi.success : Sandi.danger)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill((promoOK ? Sandi.success : Sandi.danger).opacity(0.12)))
                .transition(.opacity)
            }
        }
        .padding(14)
        .sandiGlassCard(radius: 24)
    }

    private func redeem() {
        let code = promoText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, !promoBusy else { return }
        promoBusy = true
        promoMessage = nil
        Task { @MainActor in
            let (ok, msg) = await model.redeemPromo(code)
            promoBusy = false
            promoOK = ok
            withAnimation(Motion.appear) { promoMessage = msg }
            if ok {
                Haptics.success()
                promoText = ""
                model.showToast(msg, icon: "ticket.fill", color: Sandi.gold)
            } else {
                Haptics.error()
            }
        }
    }

    // MARK: - Хелперы

    private var fullModeBinding: Binding<Bool> {
        Binding(
            get: { fullMode },
            set: { newValue in
                guard newValue != fullMode else { return }
                Haptics.selection()
                fullMode = newValue
                if newValue {
                    // RootView переключится на полный веб-режим; закрываем лист.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { dismiss() }
                }
            }
        )
    }

    private func openWeb(_ title: String, js: String?, url: String? = nil) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            model.openWeb(title, url: url, js: js)
        }
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: title, subtitle: subtitle)
            VStack(spacing: 0) { content() }
                .sandiGlassCard(radius: 24)
        }
    }
}

// MARK: - Вспомогательные строки

private struct SettingsActionRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var tint: Color = Sandi.accent3
    var badge: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(tint.opacity(0.16)).frame(width: 36, height: 36)
                    Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                    if let subtitle {
                        Text(subtitle).font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let badge {
                    Text(badge).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Sandi.accent))
                }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Sandi.faint)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
    }
}

private struct SettingsToggleRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var tint: Color = Sandi.accent3
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle().fill(tint.opacity(0.16)).frame(width: 36, height: 36)
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Sandi.accent)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }
}

private struct SettingsRowDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.7).padding(.leading, 59)
    }
}

// MARK: - Модели

private enum SettingsSheet: Identifiable {
    case contacts, newChat, createGroup, createChannel, ai, notifications, blocked, editProfile

    var id: String {
        switch self {
        case .contacts: return "contacts"
        case .newChat: return "newChat"
        case .createGroup: return "createGroup"
        case .createChannel: return "createChannel"
        case .ai: return "ai"
        case .notifications: return "notifications"
        case .blocked: return "blocked"
        case .editProfile: return "editProfile"
        }
    }
}

private extension View {
    @ViewBuilder
    func settingsReveal(_ appeared: Bool, index: Int, reduceMotion: Bool) -> some View {
        self
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 14)
            .animation(reduceMotion ? nil : Motion.appear.delay(Double(index) * 0.04), value: appeared)
    }
}
