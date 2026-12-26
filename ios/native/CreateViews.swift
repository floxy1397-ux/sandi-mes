import SwiftUI
import UIKit
import Foundation

// MARK: - Создание группы и канала (нативные листы Sandi)
//
// Два самостоятельных листа:
//   • CreateGroupView   — «Новая группа»: название + выбор участников из чатов;
//   • CreateChannelView — «Новый канал»: название, описание, публичность и @username.
//
// Контракт сверен с SandiServer/Program.cs (и веб-формой newGroup/newChannel в webapp/app.js):
//   POST /groups   body {"title": String, "members": [String]}                → 200 {"id": <long>}
//   POST /channels body {"title": String, "about": String, "isPublic": Bool,
//                        "username": String? , "members": []}                 → 200 {"id": <long>}
// Оба эндпоинта возвращают объект с полем id (не «голое» число). Создатель автоматически
// становится участником/владельцем: для группы сервер сам добавляет автора в members,
// поэтому 0 выбранных участников — валидный запрос; для канала автор получает роль owner.
//
// Ошибки сервера приходят строками (400/401/403/409 и т.п.); APIError.message уже
// разбирает и JSON-строку, и plain text, и {"error"/"message"/"detail"} — показываем его как есть.
//
// Вызывающий показывает лист как `.sheet` и передаёт модель:
//   CreateGroupView().environmentObject(model)
//   CreateChannelView().environmentObject(model)

// MARK: - Правила и лимиты (зеркало проверок сервера)

/// Ограничения форм. Сервер (C#) считает длину строки в UTF-16 (`string.Length`), а браузерный
/// `maxlength` — тоже в UTF-16; поэтому и здесь считаем `utf16.count`, чтобы клиент, веб и
/// сервер одинаково понимали лимиты (эмодзи занимает 2 единицы).
private enum CreateRules {
    /// GroupTitleError: 1…60.
    static let groupTitleMax = 60
    /// ChannelTitleError: 1…80 (в веб-форме maxlength="80").
    static let channelTitleMax = 80
    /// POST /channels: about.Length > 255 → 400.
    static let channelAboutMax = 255
    /// ChannelLinkError: ^[a-zA-Z][a-zA-Z0-9_]{4,31}$ → 5…32 символа.
    static let channelLinkMax = 32
    /// MaxGroupMembers = 50, создатель входит в это число.
    static let groupMembersMax = 50
    /// Сколько друзей можно выбрать: 50 − создатель.
    static let groupOthersMax = groupMembersMax - 1
    static let channelLinkPattern = "^[a-zA-Z][a-zA-Z0-9_]{4,31}$"
    static let allowedLinkCharacters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"

    static func units(_ text: String) -> Int { text.utf16.count }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Точная копия ChannelLinkError: 5–32 символа, латиница/цифры/_, первая — буква.
    static func isValidChannelLink(_ name: String) -> Bool {
        name.range(of: channelLinkPattern, options: .regularExpression) != nil
    }

    /// Оставляет в поле ссылки только допустимые символы и обрезает до 32.
    /// Собачка и пробелы убираются (префикс «@» уже нарисован перед полем), поэтому
    /// вставка «@my_channel» из буфера не даёт «@@my_channel».
    static func sanitizeChannelLink(_ raw: String) -> String {
        var out = ""
        for ch in raw where allowedLinkCharacters.contains(ch) {
            out.append(ch)
            if out.count >= channelLinkMax { break }
        }
        return out
    }
}

/// Ответ `POST /groups` и `POST /channels` — сервер отдаёт `{ "id": <long> }`.
private struct CreateIDResponse: Decodable {
    let id: Int64
}

/// Имя пользователя из строки чата: для выбора участников подходят только личные чаты (.dm).
private func createDmUsername(_ entry: ChatEntry) -> String {
    entry.target.dmUsername ?? ""
}

// MARK: - Новая группа

struct CreateGroupView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var title = ""
    @State private var search = ""
    @State private var selectedUsernames: Set<String> = []
    @State private var creating = false
    @State private var errorText: String?

    // MARK: Производные значения

    private var myUsername: String {
        CreateRules.trimmed(model.me?.username ?? "")
    }

    /// Личные чаты без себя (по @username и по бейджу «вы» — на случай, если me ещё не подгружен).
    private var contacts: [ChatEntry] {
        let myName = myUsername
        return model.chats.filter { entry in
            let name = createDmUsername(entry)
            guard !name.isEmpty else { return false }
            if entry.badge == "вы" { return false }
            if !myName.isEmpty, name.caseInsensitiveCompare(myName) == .orderedSame { return false }
            return true
        }
    }

    /// Локальный поиск по имени и @username; «@» в запросе допускается.
    private var filteredContacts: [ChatEntry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return contacts }
        let needle = query.hasPrefix("@") ? String(query.dropFirst()) : query
        return contacts.filter { entry in
            let name = createDmUsername(entry).lowercased()
            let display = entry.title.lowercased()
            if display.contains(query) { return true }
            if name.contains(needle) { return true }
            return ("@" + name).contains(query)
        }
    }

    private var selectedContacts: [ChatEntry] {
        contacts.filter { selectedUsernames.contains(createDmUsername($0)) }
    }

    private var titleHintText: String {
        if CreateRules.units(title) > CreateRules.groupTitleMax {
            return "Слишком длинное название — максимум 60 символов"
        }
        if !title.isEmpty, CreateRules.trimmed(title).isEmpty {
            return "Название не может состоять из одних пробелов"
        }
        return "Название увидят все участники группы"
    }

    private var titleHintIsError: Bool {
        CreateRules.units(title) > CreateRules.groupTitleMax
            || (!title.isEmpty && CreateRules.trimmed(title).isEmpty)
    }

    private var membersSubtitle: String {
        if selectedUsernames.isEmpty {
            return contacts.isEmpty
                ? "Можно создать группу и без участников"
                : "Можно без участников — вы будете в группе одни"
        }
        return "Выбрано: \(selectedUsernames.count) · вместе с вами — \(selectedUsernames.count + 1)"
    }

    private var canSubmit: Bool {
        let trimmedTitle = CreateRules.trimmed(title)
        return !trimmedTitle.isEmpty
            && CreateRules.units(title) <= CreateRules.groupTitleMax
            && selectedUsernames.count <= CreateRules.groupOthersMax
    }

    private var footerHint: String? {
        if CreateRules.trimmed(title).isEmpty { return "Введите название группы" }
        if CreateRules.units(title) > CreateRules.groupTitleMax { return "Название группы — не больше 60 символов" }
        if selectedUsernames.count > CreateRules.groupOthersMax { return "В группе может быть не больше 50 человек" }
        return nil
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    titleCard
                    membersSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 26)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .onChange(of: title) { _, _ in clearError() }
    }

    // MARK: Шапка

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Sandi.accent)
                        Text("Новая группа")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Text("Sandi · группа для друзей и команды")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                SoftButton(title: "Закрыть", systemImage: "xmark", tint: Sandi.text) {
                    dismiss()
                }
                .frame(width: 112)
            }
            if let message = errorText {
                errorRow(message)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.97), Sandi.bg.opacity(0.84), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.appear, value: errorText)
    }

    /// ErrorBanner + стеклянный крестик «скрыть»: баннер всегда виден под шапкой, даже если
    /// пользователь проскроллил форму вниз (тост из RootView закрыт листом).
    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            ErrorBanner(text: message)
            GlassIconButton(systemName: "xmark", size: 36) {
                clearError()
            }
            .accessibilityLabel("Скрыть ошибку")
        }
    }

    // MARK: Название

    private var titleCard: some View {
        CreateSectionCard(
            icon: "textformat",
            title: "Название",
            subtitle: "От 1 до 60 символов",
            tint: Sandi.accent
        ) {
            CreateField(
                icon: "pencil",
                placeholder: "Например, «Друзья»",
                text: $title
            )
            CreateFieldMeta(
                hint: titleHintText,
                counter: "\(CreateRules.units(title))/\(CreateRules.groupTitleMax)",
                isError: titleHintIsError
            )
        }
    }

    // MARK: Участники

    private var membersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Участники", subtitle: membersSubtitle)
                .padding(.top, 2)

            if !myUsername.isEmpty {
                selfLine
            }

            if contacts.isEmpty {
                CreateSectionCard(inset: 10) {
                    EmptyStateView(
                        icon: "person.2",
                        title: "Пока некого добавить",
                        subtitle: "Здесь появятся люди из ваших чатов. Можно создать группу и без участников — вы окажетесь в ней одни."
                    )
                }
            } else {
                searchRow

                if !selectedContacts.isEmpty {
                    selectedStrip
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if filteredContacts.isEmpty {
                    CreateSectionCard(inset: 10) {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "Никого не нашли",
                            subtitle: "Попробуйте другое имя или @username."
                        )
                    }
                } else {
                    memberListCard
                }
            }

            CreateNoteRow(
                icon: "person.2.fill",
                text: "В группе может быть до 50 человек вместе с вами."
            )
            .padding(.top, 2)
        }
        .animation(reduceMotion ? nil : Motion.appear, value: selectedUsernames)
        .animation(reduceMotion ? nil : Motion.appear, value: search)
    }

    /// Создатель всегда в группе — показываем его отдельной невыбираемой строкой.
    private var selfLine: some View {
        HStack(spacing: 8) {
            AvatarView(
                title: myUsername,
                imageId: AppModel.avatarImageId(model.me?.avatar),
                token: model.token,
                size: 26,
                emoji: AppModel.avatarEmoji(model.me?.avatar)
            )
            Text("Вы — @\(myUsername) · создатель группы")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Sandi.muted)
            TextField("Поиск по имени или @username", text: $search)
                .textFieldStyle(.plain)
                .font(.system(size: 14.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !search.isEmpty {
                Button {
                    withAnimation(reduceMotion ? nil : Motion.soft) { search = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Sandi.faint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 44)
        .sandiGlassCapsule()
    }

    /// Горизонтальная лента выбранных: видно, кого добавили, даже если поиск скрыл строку.
    private var selectedStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(selectedContacts) { entry in
                    Button {
                        toggleMember(createDmUsername(entry))
                    } label: {
                        HStack(spacing: 5) {
                            Text(entry.title)
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .heavy))
                        }
                        .foregroundStyle(Sandi.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Sandi.accent.opacity(0.24)))
                        .overlay(Capsule().strokeBorder(Sandi.accent.opacity(0.45), lineWidth: 0.8))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.95))
                    .accessibilityLabel("Убрать \(entry.title)")
                }
            }
            .padding(.horizontal, 1)
            .padding(.vertical, 1)
        }
    }

    private var memberListCard: some View {
        CreateSectionCard(inset: 8) {
            LazyVStack(spacing: 2) {
                ForEach(filteredContacts) { entry in
                    CreateMemberRow(
                        entry: entry,
                        token: model.token,
                        selected: selectedUsernames.contains(createDmUsername(entry)),
                        disabled: !selectedUsernames.contains(createDmUsername(entry))
                            && selectedUsernames.count >= CreateRules.groupOthersMax,
                        action: { toggleMember(createDmUsername(entry)) }
                    )
                }
            }
        }
    }

    // MARK: Нижняя панель

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if !creating {
                if let hint = footerHint {
                    Text(hint)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .transition(.opacity)
                }
            }
            PrimaryButton(
                title: "Создать группу",
                systemImage: "person.3.fill",
                enabled: canSubmit,
                loading: creating
            ) {
                submit()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.9), Sandi.bg],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.soft, value: footerHint)
    }

    // MARK: Действия

    private func clearError() {
        guard errorText != nil else { return }
        withAnimation(reduceMotion ? nil : Motion.soft) { errorText = nil }
    }

    private func showError(_ message: String) {
        withAnimation(reduceMotion ? nil : Motion.soft) { errorText = message }
        Haptics.error()
        model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
    }

    private func toggleMember(_ username: String) {
        guard !username.isEmpty else { return }
        if selectedUsernames.contains(username) {
            withAnimation(reduceMotion ? nil : Motion.soft) { _ = selectedUsernames.remove(username) }
            Haptics.selection()
            clearError()
            return
        }
        guard selectedUsernames.count < CreateRules.groupOthersMax else {
            showError("В группе может быть не больше 50 человек")
            return
        }
        withAnimation(reduceMotion ? nil : Motion.soft) { _ = selectedUsernames.insert(username) }
        Haptics.selection()
        clearError()
    }

    private func submit() {
        guard !creating else { return }
        let trimmedTitle = CreateRules.trimmed(title)
        guard !trimmedTitle.isEmpty, CreateRules.units(title) <= CreateRules.groupTitleMax else {
            showError(trimmedTitle.isEmpty ? "Введите название группы" : "Название группы: от 1 до 60 символов")
            return
        }
        guard selectedUsernames.count <= CreateRules.groupOthersMax else {
            showError("В группе может быть не больше 50 человек")
            return
        }
        guard let token = model.token, !token.isEmpty else {
            showError("Сессия истекла — войдите снова")
            return
        }

        // Сервер сам добавляет создателя в members, поэтому отправляем только выбранных.
        let members = selectedUsernames.sorted()
        errorText = nil
        creating = true

        Task { @MainActor in
            do {
                let body: [String: Any] = ["title": trimmedTitle, "members": members]
                let created: CreateIDResponse = try await API.request("POST", "/groups", body: body, token: token)
                await model.refreshChats()

                creating = false
                Haptics.success()
                model.showToast("Группа «\(trimmedTitle)» создана", icon: "person.3.fill")
                dismiss()
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                model.openChat(ChatTarget(kind: .group(created.id), title: trimmedTitle, subtitle: "группа"))
            } catch let apiError as APIError {
                creating = false
                showError(apiError.message)
            } catch {
                creating = false
                showError("Не удалось создать группу. Попробуйте ещё раз.")
            }
        }
    }
}

// MARK: - Новый канал

struct CreateChannelView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var title = ""
    @State private var about = ""
    @State private var isPublic = true
    @State private var username = ""
    @State private var creating = false
    @State private var errorText: String?

    // MARK: Производные значения

    /// 5–32 символа, латиница/цифры/_, первая — буква (как ChannelLinkError на сервере).
    private var linkIsValid: Bool {
        CreateRules.isValidChannelLink(username)
    }

    private var titleHintText: String {
        if CreateRules.units(title) > CreateRules.channelTitleMax {
            return "Слишком длинное название — максимум 80 символов"
        }
        if !title.isEmpty, CreateRules.trimmed(title).isEmpty {
            return "Название не может состоять из одних пробелов"
        }
        return "Так канал увидят в списке чатов"
    }

    private var titleHintIsError: Bool {
        CreateRules.units(title) > CreateRules.channelTitleMax
            || (!title.isEmpty && CreateRules.trimmed(title).isEmpty)
    }

    private var aboutHintText: String {
        if CreateRules.units(about) > CreateRules.channelAboutMax {
            return "Слишком длинное описание — максимум 255 символов"
        }
        if CreateRules.trimmed(about).isEmpty {
            return "Необязательно: коротко расскажите, о чём канал"
        }
        return "Описание увидят в информации о канале"
    }

    private var aboutHintIsError: Bool {
        CreateRules.units(about) > CreateRules.channelAboutMax
    }

    private var linkHintText: String {
        if linkIsValid { return "Публичная ссылка: @\(username)" }
        if username.isEmpty { return "5–32 символа: латиница, цифры и _, первая — буква" }
        return "Ссылка канала: 5–32 символа, латиница, цифры и _, первая — буква"
    }

    private var linkHintIsError: Bool {
        !username.isEmpty && !linkIsValid
    }

    private var canSubmit: Bool {
        let trimmedTitle = CreateRules.trimmed(title)
        guard !trimmedTitle.isEmpty, CreateRules.units(title) <= CreateRules.channelTitleMax else { return false }
        guard CreateRules.units(about) <= CreateRules.channelAboutMax else { return false }
        if isPublic { return linkIsValid }
        return true
    }

    private var footerHint: String? {
        if CreateRules.trimmed(title).isEmpty { return "Введите название канала" }
        if CreateRules.units(title) > CreateRules.channelTitleMax { return "Название канала — не больше 80 символов" }
        if CreateRules.units(about) > CreateRules.channelAboutMax { return "Описание — не больше 255 символов" }
        if isPublic && !linkIsValid { return "Укажите ссылку канала: 5–32 символа, первая — буква" }
        return nil
    }

    /// Тумблер публичности с тактильным отзывом и анимацией появления поля ссылки.
    private var publicBinding: Binding<Bool> {
        Binding(
            get: { isPublic },
            set: { newValue in
                guard newValue != isPublic else { return }
                Haptics.selection()
                withAnimation(reduceMotion ? nil : Motion.appear) { isPublic = newValue }
                clearError()
            }
        )
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    titleCard
                    aboutCard
                    accessSection
                    notes
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 26)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .onChange(of: title) { _, _ in clearError() }
        .onChange(of: about) { _, _ in clearError() }
        .onChange(of: username) { _, newValue in
            let cleaned = CreateRules.sanitizeChannelLink(newValue)
            if cleaned != newValue { username = cleaned }
            clearError()
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Image(systemName: "megaphone.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Sandi.accent2)
                        Text("Новый канал")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Text("Sandi · канал для публикаций")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                SoftButton(title: "Закрыть", systemImage: "xmark", tint: Sandi.text) {
                    dismiss()
                }
                .frame(width: 112)
            }
            if let message = errorText {
                errorRow(message)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.97), Sandi.bg.opacity(0.84), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.appear, value: errorText)
    }

    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            ErrorBanner(text: message)
            GlassIconButton(systemName: "xmark", size: 36) {
                clearError()
            }
            .accessibilityLabel("Скрыть ошибку")
        }
    }

    // MARK: Название и описание

    private var titleCard: some View {
        CreateSectionCard(
            icon: "textformat",
            title: "Название",
            subtitle: "От 1 до 80 символов",
            tint: Sandi.accent2
        ) {
            CreateField(
                icon: "pencil",
                placeholder: "Например, «Sandi News»",
                text: $title
            )
            CreateFieldMeta(
                hint: titleHintText,
                counter: "\(CreateRules.units(title))/\(CreateRules.channelTitleMax)",
                isError: titleHintIsError
            )
        }
    }

    private var aboutCard: some View {
        CreateSectionCard(
            icon: "text.alignleft",
            title: "Описание",
            subtitle: "Необязательно · до 255 символов",
            tint: Sandi.accent3
        ) {
            CreateField(
                icon: "text.alignleft",
                placeholder: "О чём канал? Например, новости Sandi и обновления",
                text: $about,
                multiline: true
            )
            CreateFieldMeta(
                hint: aboutHintText,
                counter: "\(CreateRules.units(about))/\(CreateRules.channelAboutMax)",
                isError: aboutHintIsError
            )
        }
    }

    // MARK: Доступ (публичный / приватный + @username)

    private var accessSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Доступ", subtitle: "Публичный канал или закрытое сообщество")
                .padding(.top, 2)

            CreateSectionCard(inset: 14) {
                Toggle(isOn: publicBinding) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill((isPublic ? Sandi.accent : Sandi.muted).opacity(0.16))
                                .frame(width: 36, height: 36)
                            Image(systemName: isPublic ? "globe" : "lock.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(isPublic ? Sandi.accent : Sandi.muted)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Публичный канал")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Sandi.text)
                            Text(isPublic ? "Виден в поиске Sandi и по ссылке @username" : "Вступить можно только по приглашению")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Sandi.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .tint(Sandi.accent)
                .accessibilityLabel("Публичный канал")
                .accessibilityValue(isPublic ? "Включён" : "Выключен")

                if isPublic {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Ссылка на канал")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                            .padding(.horizontal, 4)
                        CreateField(
                            icon: "at",
                            placeholder: "my_channel",
                            text: $username,
                            prefix: "@",
                            keyboard: .asciiCapable,
                            capitalization: .never,
                            autocorrect: false
                        )
                        CreateFieldMeta(
                            hint: linkHintText,
                            counter: "\(CreateRules.units(username))/\(CreateRules.channelLinkMax)",
                            isError: linkHintIsError
                        )
                    }
                    .padding(.top, 2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Sandi.accent3)
                            .frame(width: 18)
                            .padding(.top, 1)
                        Text("Приватный канал: вступить можно только по приглашению. Ссылка-приглашение создастся автоматически.")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(reduceMotion ? nil : Motion.appear, value: isPublic)
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 7) {
            CreateNoteRow(
                icon: "link",
                text: "В публичный канал можно вступить по ссылке; в приватный — только по приглашению."
            )
            CreateNoteRow(
                icon: "crown.fill",
                text: "Вы автоматически станете владельцем канала."
            )
        }
        .padding(.horizontal, 4)
    }

    // MARK: Нижняя панель

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if !creating {
                if let hint = footerHint {
                    Text(hint)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .transition(.opacity)
                }
            }
            PrimaryButton(
                title: "Создать канал",
                systemImage: "megaphone.fill",
                enabled: canSubmit,
                loading: creating
            ) {
                submit()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.9), Sandi.bg],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.soft, value: footerHint)
    }

    // MARK: Действия

    private func clearError() {
        guard errorText != nil else { return }
        withAnimation(reduceMotion ? nil : Motion.soft) { errorText = nil }
    }

    private func showError(_ message: String) {
        withAnimation(reduceMotion ? nil : Motion.soft) { errorText = message }
        Haptics.error()
        model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
    }

    private func submit() {
        guard !creating else { return }
        let trimmedTitle = CreateRules.trimmed(title)
        let trimmedAbout = CreateRules.trimmed(about)
        guard !trimmedTitle.isEmpty, CreateRules.units(title) <= CreateRules.channelTitleMax else {
            showError(trimmedTitle.isEmpty ? "Введите название канала" : "Название канала: от 1 до 80 символов")
            return
        }
        guard CreateRules.units(about) <= CreateRules.channelAboutMax else {
            showError("Описание канала: не больше 255 символов")
            return
        }
        if isPublic, !linkIsValid {
            showError("Ссылка канала: 5–32 символа, латиница, цифры и _, первая — буква")
            return
        }
        guard let token = model.token, !token.isEmpty else {
            showError("Сессия истекла — войдите снова")
            return
        }

        // Публичный канал без username сервер не примет (ChannelLinkError), приватный —
        // username игнорирует (в БД пишется NULL). members всегда пустой: создатель сам
        // становится owner, а подписчиков добавляют позже.
        let publicChannel = isPublic
        let link = username
        errorText = nil
        creating = true

        Task { @MainActor in
            do {
                var body: [String: Any] = [
                    "title": trimmedTitle,
                    "about": trimmedAbout,
                    "isPublic": publicChannel,
                    "members": [String]()
                ]
                if publicChannel {
                    body["username"] = link
                } else {
                    body["username"] = NSNull()
                }
                let created: CreateIDResponse = try await API.request("POST", "/channels", body: body, token: token)
                await model.refreshChats()

                creating = false
                Haptics.success()
                model.showToast("Канал «\(trimmedTitle)» создан", icon: "megaphone.fill")
                dismiss()
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                model.openChat(ChatTarget(kind: .channel(created.id), title: trimmedTitle, subtitle: "канал"))
            } catch let apiError as APIError {
                creating = false
                showError(apiError.message)
            } catch {
                creating = false
                showError("Не удалось создать канал. Попробуйте ещё раз.")
            }
        }
    }
}

// MARK: - Общие приватные компоненты листов

/// Поле ввода в стиле Sandi (как `GlassField` из LoginView), но с опциональным префиксом
/// («@» для ссылки канала) и многострочным режимом для описания.
private struct CreateField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var prefix: String? = nil
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization? = nil
    var autocorrect: Bool = true
    var multiline: Bool = false
    var submitLabel: SubmitLabel = .done

    var body: some View {
        HStack(alignment: multiline ? VerticalAlignment.top : VerticalAlignment.center, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.muted)
                .frame(width: 20)
                .padding(.top, multiline ? 2 : 0)
            if let prefix {
                Text(prefix)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            Group {
                if multiline {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(3...7)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 16, weight: .medium, design: .rounded))
            .foregroundStyle(Sandi.text)
            .tint(Sandi.accent3)
            .keyboardType(keyboard)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled(!autocorrect)
            .submitLabel(submitLabel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, multiline ? 12 : 0)
        .frame(minHeight: 52, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.065)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
    }
}

/// Подсказка под полем + счётчик символов; при ошибке оба окрашиваются в Sandi.danger.
private struct CreateFieldMeta: View {
    let hint: String
    let counter: String
    var isError: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(hint)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(isError ? Sandi.danger : Sandi.faint)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Text(counter)
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(isError ? Sandi.danger : Sandi.faint)
                .monospacedDigit()
        }
        .padding(.horizontal, 4)
    }
}

/// Стеклянная карточка секции с иконкой, заголовком и подзаголовком.
private struct CreateSectionCard<Content: View>: View {
    var icon: String? = nil
    var title: String? = nil
    var subtitle: String? = nil
    var tint: Color = Sandi.accent3
    var inset: CGFloat = 14
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let title {
                HStack(spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(tint)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(tint.opacity(0.14)))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                .foregroundStyle(Sandi.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            content()
        }
        .padding(inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
    }
}

/// Маленькая поясняющая строка под формой (иконка + серый текст).
private struct CreateNoteRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Sandi.faint)
                .frame(width: 16)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Строка участника: аватар, имя, @username, галочка выбора.
/// При достижении лимита (49 друзей + вы = 50) невыбранные строки приглушаются,
/// но остаются нажимаемыми — тап показывает понятную ошибку «не больше 50 человек».
private struct CreateMemberRow: View {
    let entry: ChatEntry
    let token: String?
    let selected: Bool
    let disabled: Bool
    let action: () -> Void

    private var username: String { createDmUsername(entry) }

    private var avatarEmoji: String? {
        if let emoji = AppModel.avatarEmoji(entry.avatar) { return emoji }
        return entry.isBot ? "🤖" : nil
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                AvatarView(
                    title: entry.title,
                    imageId: AppModel.avatarImageId(entry.avatar),
                    token: token,
                    size: 42,
                    emoji: avatarEmoji
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(entry.title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                        if entry.isBot {
                            Text("бот")
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(Sandi.accent3)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Sandi.accent3.opacity(0.14)))
                        }
                    }
                    Text("@\(username)")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                ZStack {
                    if selected {
                        Circle().fill(Sandi.accentGradient)
                    } else {
                        Circle().fill(Color.white.opacity(0.07))
                    }
                    Circle().strokeBorder(selected ? Color.white.opacity(0.42) : Color.white.opacity(0.16), lineWidth: 1)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 27, height: 27)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(selected ? Sandi.accent.opacity(0.14) : Color.clear)
            )
            .opacity(disabled ? 0.42 : 1)
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.title), @\(username)")
        .accessibilityValue(selected ? "Выбран" : (disabled ? "Недоступен: достигнут лимит участников" : "Не выбран"))
    }
}
