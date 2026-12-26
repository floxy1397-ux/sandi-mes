import SwiftUI
import Foundation
import Dispatch

// PeopleViews.swift
// Нативные листы Sandi: «Контакты (кто онлайн)», «Новый чат», «Заблокированные»,
// «ИИ-помощник» и «Уведомления».
//
// Каждый экран — самостоятельный `.sheet`-лист: тёмное стекло Sandi, `.presentationDetents([.large])`,
// `.presentationDragIndicator(.visible)`, `.presentationBackground(Sandi.bg)` и собственный заголовок
// с крестиком «Закрыть». Никаких NavigationStack/Form/List и прямых `.glassEffect` — только
// `ScrollView`/`VStack`/`LazyVStack` и хелперы из Core.swift.
//
// Вызывающему достаточно:
//   .sheet(isPresented: $showContacts) { ContactsView().environmentObject(model) }
//   .sheet(isPresented: $showNewChat)  { NewChatView().environmentObject(model) }
//   .sheet(isPresented: $showBlocked)  { BlockedView().environmentObject(model) }
//   .sheet(isPresented: $showAI)       { AIAssistantView().environmentObject(model) }
//   .sheet(isPresented: $showNotices)  { NotificationsView().environmentObject(model) }
// либо `.sheet(item:)` с собственным Identifiable-состоянием.

// MARK: - Общие хелперы файла

/// Русская форма числительного: 1 контакт, 2 контакта, 5 контактов.
private func peopleCount(_ n: Int, one: String, few: String, many: String) -> String {
    let mod10 = abs(n) % 10
    let mod100 = abs(n) % 100
    if mod10 == 1 && mod100 != 11 { return "\(n) \(one)" }
    if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(n) \(few)" }
    return "\(n) \(many)"
}

/// Закрывает лист и выполняет действие через задержку: навигация не спорит с анимацией `.sheet`.
/// `MainActor.assumeIsolated` говорит компилятору, что `DispatchQueue.main` — это MainActor
/// (тот же приём, что в `PeerProfileView.dismissThen`).
@MainActor
private func peopleDismissThen(
    _ dismiss: DismissAction,
    delay: Double = 0.35,
    perform action: @escaping @MainActor () -> Void
) {
    dismiss()
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
        MainActor.assumeIsolated {
            action()
        }
    }
}

// MARK: - 1. Контакты (кто онлайн)

/// Лист «Контакты (кто онлайн)»: люди и боты из `model.chats` (только личные диалоги).
/// Сначала те, кто `online == true`, затем остальные; поиск локальный — по имени и `@username`.
/// Тап по строке открывает чат (сначала лист закрывается), кнопка/контекстное меню «Профиль»
/// показывает вложенный `PeerProfileView`.
struct ContactsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var search = ""
    @State private var profileTarget: PeerTarget?

    // MARK: Производные значения

    private var myUsername: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Только личные диалоги, без «Избранного» (чат с самим собой).
    private var contacts: [ChatEntry] {
        model.chats.filter { entry in
            guard case .dm(let username) = entry.target.kind else { return false }
            if !myUsername.isEmpty, username.caseInsensitiveCompare(myUsername) == .orderedSame { return false }
            if entry.title == "Избранное" || entry.target.title == "Избранное" { return false }
            if entry.badge == "вы" { return false }
            return true
        }
    }

    private var query: String {
        var q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while q.hasPrefix("@") { q.removeFirst() }
        return q
    }

    /// Локальный фильтр по имени/нику, затем сортировка: онлайн → свежие → по алфавиту.
    private var visibleContacts: [ChatEntry] {
        let q = query
        let matched: [ChatEntry]
        if q.isEmpty {
            matched = contacts
        } else {
            matched = contacts.filter { entry in
                let title = entry.title.lowercased()
                let handle = (entry.target.dmUsername ?? "").lowercased()
                return title.contains(q) || handle.contains(q)
            }
        }
        return matched.sorted { a, b in
            if a.online != b.online { return a.online }
            let ta = Fmt.date(a.time) ?? .distantPast
            let tb = Fmt.date(b.time) ?? .distantPast
            if ta != tb { return ta > tb }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }

    private var onlineContacts: [ChatEntry] { visibleContacts.filter { $0.online } }
    private var offlineContacts: [ChatEntry] { visibleContacts.filter { !$0.online } }
    private var onlineTotal: Int { contacts.filter { $0.online }.count }

    private var headerSubtitle: String {
        guard !contacts.isEmpty else { return "Кто сейчас онлайн" }
        if onlineTotal == 0 { return "Кто сейчас онлайн" }
        return "Кто сейчас онлайн · \(onlineTotal) в сети"
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 7) {
                    content
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .animation(reduceMotion ? nil : Motion.soft, value: visibleContacts.map { $0.id })
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await model.refreshChats() }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .sheet(item: $profileTarget) { peer in
            PeerProfileView(target: peer).environmentObject(model)
        }
        .task {
            if model.chats.isEmpty { await model.refreshChats() }
        }
    }

    // MARK: Шапка и поиск

    private var topBar: some View {
        VStack(spacing: 8) {
            PeopleHeader(title: "Контакты", subtitle: headerSubtitle, onClose: { dismiss() })
            PeopleSearchField(placeholder: "Поиск по имени или @username", text: $search)
                .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
        .background(PeopleTopBackground())
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        if model.chatsLoading && contacts.isEmpty {
            loadingView
        } else if contacts.isEmpty {
            EmptyStateView(
                icon: "person.2",
                title: "Пока нет контактов",
                subtitle: "Напишите кому-нибудь — и человек появится здесь."
            )
            .padding(.top, 26)
            footnote
        } else if visibleContacts.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "Никого не нашли",
                subtitle: "Попробуйте изменить имя или @username."
            )
            .padding(.top, 26)
            footnote
        } else {
            if !onlineContacts.isEmpty {
                PeopleSectionLabel(title: "В сети", count: onlineContacts.count, tint: Sandi.success)
                ForEach(onlineContacts) { entry in
                    contactRow(entry)
                }
            }
            if !offlineContacts.isEmpty {
                PeopleSectionLabel(title: "Не в сети", count: offlineContacts.count, tint: Sandi.faint)
                    .padding(.top, onlineContacts.isEmpty ? 0 : 4)
                ForEach(offlineContacts) { entry in
                    contactRow(entry)
                }
            }
            footnote
                .padding(.top, 6)
        }
    }

    private var footnote: some View {
        PeopleFootnote(icon: "info.circle", text: "Контакты — это люди, с которыми у вас есть переписка")
            .padding(.top, 4)
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(Sandi.accent)
            Text("Загружаем контакты…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 44)
        .padding(.bottom, 20)
    }

    private func contactRow(_ entry: ChatEntry) -> some View {
        PeopleContactRow(
            entry: entry,
            token: model.token,
            onOpen: { openContact(entry) },
            onProfile: { openProfile(entry) }
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: Действия

    private func openContact(_ entry: ChatEntry) {
        guard entry.target.dmUsername != nil else { return }
        Haptics.light()
        let target = entry.target
        peopleDismissThen(dismiss) {
            model.openChat(target)
        }
    }

    private func openProfile(_ entry: ChatEntry) {
        let username = entry.target.dmUsername ?? entry.title
        Haptics.light()
        profileTarget = .user(username: username, title: entry.title)
    }
}

// MARK: - 2. Новый чат (поиск людей и ботов)

/// Фазы экрана «Новый чат» (для аккуратной смены состояний и анимации).
private enum PeopleNewChatPhase: Equatable {
    case prompt
    case cyrillic
    case invalid
    case loading
    case failed
    case empty
    case results
}

/// Лист «Новый чат»: поиск по `GET /users/search?q=…` (минимум 2 латинских символа,
/// дебаунс 0.35 с с отменой предыдущего запроса). Тап по результату закрывает лист и
/// открывает будущий чат; сам чат создастся на сервере при первом сообщении.
struct NewChatView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var query = ""
    @State private var results: [String] = []
    @State private var loading = false
    @State private var didSearch = false
    @State private var errorText: String?
    @State private var searchTask: Task<Void, Never>?

    // MARK: Производные значения

    private var rawQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Запрос без ведущих `@` и пробелов — в таком виде он уходит на сервер.
    private var normalizedQuery: String {
        Self.normalized(rawQuery)
    }

    private var phase: PeopleNewChatPhase {
        if Self.containsCyrillic(rawQuery) { return .cyrillic }
        let q = normalizedQuery
        if q.count < 2 { return .prompt }
        if !Self.isAllowedQuery(q) { return .invalid }
        if loading { return .loading }
        if errorText != nil { return .failed }
        if !results.isEmpty { return .results }
        return didSearch ? .empty : .loading
    }

    /// Подсказка под полем поиска: показывается для пустого/короткого запроса,
    /// кириллицы и недопустимых символов.
    private var queryHint: (icon: String, text: String, tint: Color)? {
        if Self.containsCyrillic(rawQuery) {
            return ("character.book.closed", "Поиск работает по латинским @username", Sandi.gold)
        }
        let q = normalizedQuery
        if q.count < 2 {
            return ("keyboard", "Введите минимум 2 латинских символа — например, MarkLevin", Sandi.muted)
        }
        if !Self.isAllowedQuery(q) {
            return ("exclamationmark.circle", "Только латиница, цифры и _", Sandi.gold)
        }
        return nil
    }

    // MARK: Нормализация запроса

    private static func normalized(_ raw: String) -> String {
        var q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while q.hasPrefix("@") { q.removeFirst() }
        return q
    }

    /// Кириллица (основной блок и дополнение) — ищем только по латинице.
    private static func containsCyrillic(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (v >= 0x0400 && v <= 0x04FF) || (v >= 0x0500 && v <= 0x052F)
        }
    }

    /// Минимум 2 символа; только латиница, цифры и `_` (как на сервере).
    private static func isAllowedQuery(_ value: String) -> Bool {
        guard value.count >= 2 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || v == 95
        }
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    content
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .animation(reduceMotion ? nil : Motion.soft, value: phase)
                .animation(reduceMotion ? nil : Motion.appear, value: results)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .onChange(of: query) { _, newValue in
            scheduleSearch(newValue)
        }
        .onDisappear {
            searchTask?.cancel()
        }
        .task {
            if model.bots.isEmpty { await model.loadBots() }
        }
    }

    // MARK: Шапка, поиск и подсказка

    private var topBar: some View {
        VStack(spacing: 8) {
            PeopleHeader(title: "Новый чат", subtitle: "Поиск людей и ботов по @username", onClose: { dismiss() })
            PeopleSearchField(
                placeholder: "Поиск по @username",
                text: $query,
                autoFocus: true,
                onSubmit: { scheduleSearch(query, debounce: false) }
            )
            .padding(.horizontal, 16)
            if let hint = queryHint {
                PeopleInlineHint(icon: hint.icon, text: hint.text, tint: hint.tint)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
        }
        .padding(.bottom, 8)
        .background(PeopleTopBackground())
        .animation(reduceMotion ? nil : Motion.soft, value: queryHint?.text)
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .prompt:
            EmptyStateView(
                icon: "person.badge.plus",
                title: "Найдите собеседника",
                subtitle: "Начните вводить @username — поиск идёт по началу ника. Новый чат появится в списке после первого сообщения."
            )
            .padding(.top, 18)
        case .cyrillic:
            EmptyStateView(
                icon: "character.book.closed",
                title: "Кириллица не подойдёт",
                subtitle: "Ники в Sandi — только латиница, цифры и _. Например: MarkLevin или sandi_ai."
            )
            .padding(.top, 18)
        case .invalid:
            EmptyStateView(
                icon: "magnifyingglass",
                title: "Неподходящий запрос",
                subtitle: "В @username можно использовать только латиницу, цифры и _. Например: MarkLevin."
            )
            .padding(.top, 18)
        case .loading:
            loadingView
        case .failed:
            failedView
        case .empty:
            EmptyStateView(
                icon: "person.fill.xmark",
                title: "Никого не нашли",
                subtitle: "Проверьте @username — поиск идёт по началу ника. Например, MarkLevin."
            )
            .padding(.top, 18)
        case .results:
            resultsList
        }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(Sandi.accent)
            Text("Ищем пользователей…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 44)
        .padding(.bottom, 20)
    }

    private var failedView: some View {
        VStack(spacing: 12) {
            ErrorBanner(text: errorText ?? "Не удалось выполнить поиск")
            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                scheduleSearch(query, debounce: false)
            }
        }
        .padding(.top, 18)
    }

    private var resultsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text("Найдено: \(results.count)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.top, 2)

            ForEach(results, id: \.self) { username in
                PeopleResultRow(
                    username: username,
                    bot: botProfile(for: username),
                    token: model.token,
                    onOpen: { openResult(username) }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            PeopleFootnote(icon: "info.circle", text: "Новый чат появится в списке после первого сообщения")
                .padding(.top, 4)
        }
    }

    private func botProfile(for username: String) -> BotFull? {
        model.bots.first { $0.username.caseInsensitiveCompare(username) == .orderedSame }
    }

    // MARK: Поиск (дебаунс + отмена)

    private func scheduleSearch(_ raw: String, debounce: Bool = true) {
        searchTask?.cancel()
        searchTask = nil
        let q = Self.normalized(raw)
        errorText = nil
        results = []
        didSearch = false
        guard Self.isAllowedQuery(q) else {
            loading = false
            return
        }
        loading = true
        searchTask = Task { @MainActor in
            if debounce {
                // Дебаунс: пока пользователь печатает, предыдущая задача отменяется,
                // а запрос уходит только через 0.35 с после последнего символа.
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
            guard !Task.isCancelled else { return }
            await fetchResults(for: q)
        }
    }

    @MainActor
    private func fetchResults(for q: String) async {
        guard let token = model.token, !token.isEmpty else {
            guard !Task.isCancelled else { return }
            loading = false
            errorText = "Нужно войти в аккаунт"
            return
        }
        do {
            let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
            let found: [String] = try await API.request("GET", "/users/search?q=" + encoded, token: token)
            // Пока запрос летел, пользователь мог изменить строку — старый ответ не применяем.
            guard !Task.isCancelled, Self.normalized(query) == q else { return }
            results = found
            loading = false
            didSearch = true
            errorText = nil
        } catch let e as APIError {
            guard !Task.isCancelled, Self.normalized(query) == q else { return }
            loading = false
            errorText = e.message
        } catch {
            guard !Task.isCancelled, Self.normalized(query) == q else { return }
            loading = false
            errorText = "Не удалось выполнить поиск. Попробуйте ещё раз."
        }
    }

    // MARK: Действия

    private func openResult(_ username: String) {
        let bot = botProfile(for: username)
        let target = ChatTarget(
            kind: .dm(username),
            title: bot?.title ?? username,
            subtitle: bot != nil ? "бот" : "Sandi"
        )
        searchTask?.cancel()
        Haptics.light()
        peopleDismissThen(dismiss) {
            model.openChat(target)
        }
    }
}

// MARK: - 3. Заблокированные

/// Локальная модель ответа `GET /blocked`: `[{ "username": String, "avatar": String? }]`.
private struct BlockedUserRow: Codable, Identifiable {
    let username: String
    let avatar: String?
    var id: String { username }
}

/// Лист «Заблокированные»: список из `GET /blocked`, разблокировка через
/// `POST /users/{username}/block` с телом `{"on": false}` (без подтверждения).
struct BlockedView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var rows: [BlockedUserRow] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var unblocking: Set<String> = []
    @State private var actionError: String?
    @State private var failedUnblock: BlockedUserRow?
    @State private var localToast: ToastMessage?
    @State private var toastTask: Task<Void, Never>?

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if let actionError {
                        actionErrorView(actionError)
                    }
                    content
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .animation(reduceMotion ? nil : Motion.soft, value: rows.map { $0.id })
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await load() }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .overlay(alignment: .top) {
            // Корневой ToastOverlay из RootView остаётся под шторкой, поэтому дублируем
            // тост внутри листа — иначе подтверждение разблокировки не видно.
            ToastOverlay(toast: localToast)
                .padding(.top, 6)
                .animation(Motion.appear, value: localToast)
                .allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task {
            await load()
        }
        .onDisappear {
            toastTask?.cancel()
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        PeopleHeader(
            title: "Заблокированные",
            subtitle: rows.isEmpty
                ? "Список блокировок"
                : "\(peopleCount(rows.count, one: "человек", few: "человека", many: "человек")) в списке",
            onClose: { dismiss() }
        )
        .padding(.bottom, 8)
        .background(PeopleTopBackground())
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        if loading && rows.isEmpty {
            loadingView
        } else if let err = errorText, rows.isEmpty {
            VStack(spacing: 12) {
                ErrorBanner(text: err)
                PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise", loading: loading) {
                    Task { await load() }
                }
            }
            .padding(.top, 18)
        } else if rows.isEmpty {
            EmptyStateView(
                icon: "hand.raised.slash",
                title: "Никто не заблокирован",
                subtitle: "Заблокированные не смогут писать вам и звонить. Заблокировать человека можно из его профиля."
            )
            .padding(.top, 18)
            footnote
                .padding(.top, 4)
        } else {
            if let err = errorText {
                VStack(spacing: 10) {
                    ErrorBanner(text: err)
                    SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                        Task { await load() }
                    }
                }
                .padding(.bottom, 2)
            }
            ForEach(rows) { row in
                PeopleBlockedRow(
                    user: row,
                    token: model.token,
                    isUnblocking: unblocking.contains(row.username),
                    onUnblock: { unblock(row) }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            footnote
                .padding(.top, 6)
        }
    }

    private var footnote: some View {
        PeopleFootnote(icon: "info.circle", text: "Разблокированный пользователь снова сможет писать вам и звонить.")
            .padding(.top, 4)
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(Sandi.accent)
            Text("Загружаем список…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 44)
        .padding(.bottom, 20)
    }

    private func actionErrorView(_ message: String) -> some View {
        VStack(spacing: 10) {
            ErrorBanner(text: message)
            if let failed = failedUnblock {
                SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                    unblock(failed)
                }
            }
        }
        .padding(.bottom, 2)
    }

    // MARK: Загрузка и разблокировка

    @MainActor
    private func load() async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            errorText = "Нужно войти в аккаунт"
            return
        }
        loading = true
        errorText = nil
        do {
            let list: [BlockedUserRow] = try await API.request("GET", "/blocked", token: token)
            rows = list
            loading = false
        } catch let e as APIError {
            loading = false
            errorText = e.message
        } catch {
            loading = false
            errorText = "Не удалось загрузить список. Попробуйте ещё раз."
        }
    }

    private func unblock(_ row: BlockedUserRow) {
        guard !unblocking.contains(row.username) else { return }
        guard let token = model.token, !token.isEmpty else {
            actionError = "Нужно войти в аккаунт"
            failedUnblock = nil
            Haptics.error()
            return
        }
        actionError = nil
        failedUnblock = nil
        unblocking.insert(row.username)
        Haptics.light()
        Task { @MainActor in
            do {
                try await API.requestVoid(
                    "POST",
                    "/users/" + API.pathEncoded(row.username) + "/block",
                    body: ["on": false],
                    token: token
                )
                withAnimation(reduceMotion ? nil : Motion.appear) {
                    rows.removeAll { $0.username == row.username }
                }
                unblocking.remove(row.username)
                Haptics.success()
                let message = "Пользователь разблокирован"
                // Тост в модели — по общему правилу Sandi; локальный — чтобы он был виден
                // поверх шторки (корневой ToastOverlay лежит под ней).
                model.showToast(message, icon: "hand.raised.slash.fill", color: Sandi.success)
                showLocalToast(message, icon: "hand.raised.slash.fill", color: Sandi.success)
            } catch let e as APIError {
                unblocking.remove(row.username)
                Haptics.error()
                actionError = e.message
                failedUnblock = row
            } catch {
                unblocking.remove(row.username)
                Haptics.error()
                actionError = "Не удалось разблокировать. Попробуйте ещё раз."
                failedUnblock = row
            }
        }
    }

    private func showLocalToast(_ text: String, icon: String, color: Color) {
        toastTask?.cancel()
        withAnimation(Motion.appear) {
            localToast = ToastMessage(text: text, icon: icon, color: color)
        }
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                localToast = nil
            }
        }
    }
}

// MARK: - 4. ИИ-помощник

/// Одно сообщение локальной переписки с ИИ (в памяти экрана, без сохранения).
private struct AIMessage: Identifiable, Equatable {
    enum Role: Equatable {
        case user
        case assistant
    }

    let id = UUID()
    let role: Role
    let text: String
    var tokens: Int? = nil
}

/// Ответ `POST /ai/ask`: `{ "answer": String, "tokens": Int? }`.
private struct AIAskResponse: Decodable {
    let answer: String
    let tokens: Int?
}

/// Нативный «ИИ-помощник»: переписка с ответами по вашей переписке.
/// Вопрос уходит на `POST /ai/ask`; 503 и 429 переводятся в понятные подсказки.
struct AIAssistantView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var messages: [AIMessage] = [AIMessage(role: .assistant, text: AIAssistantView.greeting)]
    @State private var draft = ""
    @State private var isSending = false
    @State private var errorText: String?
    @State private var aiTask: Task<Void, Never>?
    @FocusState private var inputFocused: Bool

    private static let greeting = "Спросите что угодно — отвечу по вашей переписке"
    private static let suggestions: [String] = [
        "Что нового в Sandi?",
        "Помоги ответить собеседнику",
        "Придумай идею подарка",
        "Кратко перескажи переписку"
    ]
    private let bottomAnchor = "people.ai.bottom"

    // MARK: Производные значения

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        !trimmedDraft.isEmpty && !isSending
    }

    private var canClear: Bool {
        messages.count > 1 || isSending || errorText != nil
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()
            conversation
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { composerBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        PeopleHeader(
            title: "ИИ-помощник",
            subtitle: "Отвечает по вашей переписке",
            actionTitle: "Очистить",
            actionIcon: "trash",
            actionEnabled: canClear,
            onClose: { dismiss() }
        ) {
            clearConversation()
        }
        .padding(.bottom, 8)
        .background(PeopleTopBackground())
    }

    // MARK: Переписка

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(messages) { message in
                        PeopleAIBubble(message: message)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if messages.count <= 1 && !isSending {
                        suggestionStrip
                            .padding(.top, 2)
                            .transition(.opacity)
                    }
                    if isSending {
                        thinkingRow
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(bottomAnchor)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            // Не используем `.defaultScrollAnchor(.bottom)`: приветствие и чипы должны быть
            // сверху, а к низу прокручиваем сами при появлении сообщений/«Думаю…».
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                scrollToBottom(proxy, animated: !reduceMotion)
            }
            .onChange(of: isSending) { _, _ in
                scrollToBottom(proxy, animated: !reduceMotion)
            }
            .onChange(of: inputFocused) { _, focused in
                guard focused else { return }
                // Клавиатура меняет высоту ScrollView с анимацией — догоняем низ чуть позже.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                    proxy.scrollTo(bottomAnchor, anchor: .bottom)
                }
            }
            .onAppear {
                scrollToBottom(proxy, animated: false)
            }
        }
    }

    private var suggestionStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.suggestions, id: \.self) { suggestion in
                    PeopleSuggestionChip(title: suggestion, enabled: !isSending) {
                        ask(suggestion)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var thinkingRow: some View {
        HStack(spacing: 8) {
            ProgressView()
                .tint(Sandi.accent3)
                .scaleEffect(0.72)
            Text("Думаю…")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .sandiGlassCard(radius: 20)
        .accessibilityLabel("ИИ-помощник думает")
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        if animated {
            withAnimation(Motion.appear) {
                proxy.scrollTo(bottomAnchor, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(bottomAnchor, anchor: .bottom)
        }
    }

    // MARK: Поле ввода (не перекрывается клавиатурой: safeAreaInset)

    private var composerBar: some View {
        VStack(spacing: 8) {
            if let errorText {
                ErrorBanner(text: errorText)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            composer
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.82), Sandi.bg.opacity(0.96)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.soft, value: errorText)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 6) {
            TextField("Спросите что-нибудь…", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 16, weight: .regular, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .focused($inputFocused)
                .padding(.leading, 14)
                .padding(.vertical, 10)
                .padding(.trailing, 2)
            sendButton
                .padding(5)
        }
        .sandiGlassCapsule()
    }

    private var sendButton: some View {
        Button {
            sendDraft()
        } label: {
            ZStack {
                if canSend {
                    Circle().fill(Sandi.accentGradient)
                } else {
                    Circle().fill(Color.white.opacity(0.13))
                }
                if isSending {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.62)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(canSend ? Color.white : Sandi.muted)
                }
            }
            .frame(width: 38, height: 38)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.9))
        .disabled(!canSend)
        .accessibilityLabel(isSending ? "ИИ-помощник думает" : "Отправить вопрос")
    }

    // MARK: Отправка и очистка

    private func sendDraft() {
        let q = trimmedDraft
        guard !q.isEmpty, !isSending else { return }
        ask(q, clearDraft: true)
    }

    private func ask(_ raw: String, clearDraft: Bool = false) {
        guard !isSending else { return }
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        guard q.count <= 1000 else {
            errorText = "Слишком длинный вопрос — до 1000 символов"
            Haptics.error()
            return
        }
        guard let token = model.token, !token.isEmpty else {
            errorText = "Нужно войти в аккаунт"
            Haptics.error()
            return
        }
        Haptics.light()
        if clearDraft { draft = "" }
        errorText = nil
        withAnimation(reduceMotion ? nil : Motion.appear) {
            messages.append(AIMessage(role: .user, text: q))
        }
        isSending = true
        aiTask?.cancel()
        aiTask = Task { @MainActor in
            do {
                let response: AIAskResponse = try await API.request(
                    "POST",
                    "/ai/ask",
                    body: ["question": q],
                    token: token
                )
                guard !Task.isCancelled else { return }
                let answer = response.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                let text = answer.isEmpty ? "Не получил ответ — попробуйте спросить иначе." : answer
                withAnimation(reduceMotion ? nil : Motion.appear) {
                    messages.append(AIMessage(role: .assistant, text: text, tokens: response.tokens))
                    isSending = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : Motion.soft) {
                    isSending = false
                    errorText = aiErrorMessage(error)
                }
                Haptics.error()
            }
        }
    }

    private func clearConversation() {
        guard canClear else { return }
        aiTask?.cancel()
        aiTask = nil
        withAnimation(reduceMotion ? nil : Motion.soft) {
            isSending = false
            errorText = nil
            draft = ""
            messages = [AIMessage(role: .assistant, text: Self.greeting)]
        }
        Haptics.medium()
    }

    /// 503 — ИИ не настроен на сервере; 429 — слишком частые вопросы; иначе — текст ошибки.
    private func aiErrorMessage(_ error: Error) -> String {
        if let api = error as? APIError {
            if api.status == 503 { return "ИИ-помощник не настроен на сервере" }
            if api.status == 429 { return "Не так быстро — подождите пару секунд" }
            return api.message
        }
        return "Не удалось получить ответ. Попробуйте ещё раз."
    }
}

// MARK: - 5. Уведомления

/// Лист «Уведомления»: локальные уведомления приложения (`model.notices`).
/// Тап по уведомлению с `target` закрывает лист и открывает чат; «Очистить» очищает список.
struct NotificationsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    content
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 30)
                .animation(reduceMotion ? nil : Motion.soft, value: model.notices)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
    }

    // MARK: Шапка

    private var topBar: some View {
        PeopleHeader(
            title: "Уведомления",
            subtitle: "Пока приложение открыто",
            actionTitle: "Очистить",
            actionIcon: "trash",
            actionEnabled: !model.notices.isEmpty,
            onClose: { dismiss() }
        ) {
            clearAll()
        }
        .padding(.bottom, 8)
        .background(PeopleTopBackground())
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        if model.notices.isEmpty {
            EmptyStateView(
                icon: "bell.slash",
                title: "Пока нет уведомлений",
                subtitle: "Они появятся, когда придут новые сообщения в другие чаты"
            )
            .padding(.top, 22)
            footnote
                .padding(.top, 4)
        } else {
            ForEach(model.notices) { notice in
                noticeRow(notice)
            }
            footnote
                .padding(.top, 6)
        }
    }

    private var footnote: some View {
        PeopleFootnote(
            icon: "info.circle",
            text: "Уведомления работают, пока приложение открыто; фоновые пуши без Apple Developer недоступны"
        )
    }

    @ViewBuilder
    private func noticeRow(_ notice: InAppNotice) -> some View {
        let visual = noticeVisual(for: notice)
        let timeText = noticeTime(notice.date)
        if let target = notice.target {
            Button {
                openNotice(target)
            } label: {
                PeopleNoticeRow(
                    title: notice.title,
                    text: notice.text,
                    timeText: timeText,
                    icon: visual.icon,
                    tint: visual.tint,
                    showsOpenHint: true
                )
            }
            .buttonStyle(PressScaleStyle(scale: 0.985))
            .contextMenu {
                Button {
                    openNotice(target)
                } label: {
                    Label("Открыть чат", systemImage: "bubble.left.fill")
                }
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else {
            PeopleNoticeRow(
                title: notice.title,
                text: notice.text,
                timeText: timeText,
                icon: visual.icon,
                tint: visual.tint,
                showsOpenHint: false
            )
        }
    }

    // MARK: Действия

    private func openNotice(_ target: ChatTarget) {
        Haptics.light()
        peopleDismissThen(dismiss) {
            model.openChat(target)
        }
    }

    private func clearAll() {
        guard !model.notices.isEmpty else { return }
        withAnimation(reduceMotion ? nil : Motion.appear) {
            model.clearNotices()
        }
        Haptics.success()
    }

    // MARK: Оформление уведомления

    private func noticeVisual(for notice: InAppNotice) -> (icon: String, tint: Color) {
        guard let target = notice.target else { return ("bell.fill", Sandi.accent3) }
        switch target.kind {
        case .dm(let username):
            if model.bots.contains(where: { $0.username.caseInsensitiveCompare(username) == .orderedSame }) {
                return ("cpu", Sandi.accent2)
            }
            return ("bubble.left.fill", Sandi.accent3)
        case .group:
            return ("person.3.fill", Sandi.accent2)
        case .channel:
            return ("megaphone.fill", Sandi.gold)
        }
    }

    /// Время уведомления: сегодня — `Fmt.messageTime` (ЧЧ:мм), иначе `Fmt.chatTime`
    /// («вчера», «26 дек», «26.12.25»). `InAppNotice.date` — это `Date`, поэтому
    /// переводим его в ISO-строку, которую понимают хелперы `Fmt`.
    private func noticeTime(_ date: Date) -> String {
        let iso = Self.isoFormatter.string(from: date)
        if Calendar.current.isDateInToday(date) {
            return Fmt.messageTime(iso)
        }
        return Fmt.chatTime(iso)
    }
}

// MARK: - Общие приватные компоненты

/// Мягкая тёмная подложка под шапкой листа (чтобы контент не «наезжал» на заголовок).
private struct PeopleTopBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Sandi.bg.opacity(0.94), Sandi.bg.opacity(0.74), Sandi.bg.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}

/// Шапка листа: крупный заголовок, подзаголовок, опциональная кнопка-пилюля
/// («Очистить») и стеклянный крестик «Закрыть» (закрывает лист через `dismiss`).
private struct PeopleHeader: View {
    let title: String
    var subtitle: String = ""
    var actionTitle: String? = nil
    var actionIcon: String = "trash"
    var actionEnabled: Bool = true
    /// Закрытие листа. Экраны передают сюда свой `dismiss`; fallback — environment.
    var onClose: (() -> Void)? = nil
    var action: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
            }
            Spacer(minLength: 6)
            if let actionTitle {
                PeoplePillButton(title: actionTitle, systemImage: actionIcon, enabled: actionEnabled, action: action)
            }
            // GlassIconButton сам даёт лёгкий haptic — здесь только закрываем лист.
            GlassIconButton(systemName: "xmark", size: 38) {
                if let onClose {
                    onClose()
                } else {
                    dismiss()
                }
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

/// Небольшая стеклянная кнопка-пилюля для шапки (например, «Очистить»).
private struct PeoplePillButton: View {
    let title: String
    var systemImage: String? = nil
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button {
            guard enabled else { return }
            action()
        } label: {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11.5, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(Sandi.text.opacity(enabled ? 1 : 0.42))
            .padding(.horizontal, 12)
            .frame(height: 38)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
        .sandiGlassCapsule(interactive: true)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

/// Стеклянное поле поиска в стиле `GlassField`/поиска из ChatListView.
/// Используется в «Контактах» (локальный фильтр) и «Новом чате» (`/users/search`).
private struct PeopleSearchField: View {
    let placeholder: String
    @Binding var text: String
    var autoFocus: Bool = false
    var onSubmit: (() -> Void)? = nil
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.muted)
            TextField(placeholder, text: $text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.text)
                .tint(Sandi.accent3)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { onSubmit?() }
                .accessibilityLabel(placeholder)
            if !text.isEmpty {
                Button {
                    Haptics.selection()
                    withAnimation(.easeOut(duration: 0.15)) { text = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Sandi.faint)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .sandiGlassCapsule()
        .task {
            guard autoFocus else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            focused = true
        }
    }
}

/// Мелкая подсказка под поиском (например, про латиницу или минимум 2 символа).
private struct PeopleInlineHint: View {
    let icon: String
    let text: String
    var tint: Color = Sandi.muted

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }
}

/// Сноска внизу листа (пояснение/подсказка).
private struct PeopleFootnote: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Sandi.faint)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }
}

/// Заголовок группы контактов: «В сети · 3» / «Не в сети · 5».
private struct PeopleSectionLabel: View {
    let title: String
    let count: Int
    var tint: Color = Sandi.muted

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.muted)
            Text("\(count)")
                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule(style: .continuous).fill(tint.opacity(0.14)))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.top, 8)
        .padding(.bottom, 1)
    }
}

/// Строка контакта: аватар с зелёной точкой онлайна, имя, `@username`, статус,
/// кнопка «Профиль» и контекстное меню. Тап по основной части открывает чат.
private struct PeopleContactRow: View {
    let entry: ChatEntry
    let token: String?
    let onOpen: () -> Void
    let onProfile: () -> Void

    private var username: String {
        entry.target.dmUsername ?? ""
    }

    private var handle: String {
        username.isEmpty ? "" : "@" + username
    }

    private var avatarEmoji: String? {
        AppModel.avatarEmoji(entry.avatar) ?? (entry.isBot ? "🤖" : nil)
    }

    private var statusText: String {
        if entry.isBot { return "бот" }
        return entry.online ? "в сети" : "был(а) недавно"
    }

    private var statusTint: Color {
        if entry.isBot { return Sandi.accent3 }
        return entry.online ? Sandi.success : Sandi.faint
    }

    private var accessibilityText: String {
        [entry.title, handle, statusText].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                onOpen()
            } label: {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        AvatarView(
                            title: entry.title,
                            imageId: AppModel.avatarImageId(entry.avatar),
                            token: token,
                            size: 48,
                            emoji: avatarEmoji
                        )
                        if entry.online {
                            Circle()
                                .fill(Sandi.success)
                                .frame(width: 12, height: 12)
                                .overlay(Circle().strokeBorder(Sandi.bg, lineWidth: 2.2))
                                .offset(x: 1, y: 1)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title)
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                        if !handle.isEmpty {
                            Text(handle)
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Sandi.accent3.opacity(0.92))
                                .lineLimit(1)
                        }
                        HStack(spacing: 5) {
                            if entry.online && !entry.isBot {
                                Circle()
                                    .fill(Sandi.success)
                                    .frame(width: 5, height: 5)
                            }
                            Text(statusText)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(statusTint)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .padding(.leading, 10)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.985))
            .accessibilityLabel(accessibilityText)

            Button {
                onProfile()
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.9))
            .padding(.trailing, 6)
            .accessibilityLabel("Профиль \(entry.title)")
        }
        .sandiGlassCard(radius: 20)
        .contextMenu {
            Button {
                onProfile()
            } label: {
                Label("Профиль", systemImage: "person.crop.circle")
            }
            Button {
                onOpen()
            } label: {
                Label("Открыть чат", systemImage: "bubble.left.fill")
            }
        }
    }
}

/// Строка результата поиска в «Новом чате»: `@username`, бейдж «бот» (если ник есть
/// в `model.bots`), title/emoji бота и аватар. Тап открывает будущий чат.
private struct PeopleResultRow: View {
    let username: String
    let bot: BotFull?
    let token: String?
    let onOpen: () -> Void

    private var displayTitle: String {
        bot?.title ?? username
    }

    private var handle: String {
        "@" + username
    }

    private var avatarEmoji: String? {
        guard bot != nil else { return nil }
        let emoji = (bot?.emoji ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return emoji.isEmpty ? "🤖" : emoji
    }

    private var secondaryText: String {
        guard let bot else { return "Пользователь Sandi" }
        let title = bot.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty || title.caseInsensitiveCompare(username) == .orderedSame {
            return "Бот Sandi · отвечает в чате"
        }
        return title
    }

    var body: some View {
        Button {
            onOpen()
        } label: {
            HStack(spacing: 12) {
                AvatarView(
                    title: displayTitle,
                    imageId: nil,
                    token: token,
                    size: 48,
                    emoji: avatarEmoji
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(handle)
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                        if bot != nil {
                            Text("бот")
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(Sandi.accent3)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule(style: .continuous).fill(Sandi.accent3.opacity(0.14)))
                        }
                        Spacer(minLength: 4)
                    }
                    HStack(spacing: 5) {
                        if bot != nil {
                            Image(systemName: "cpu")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Sandi.faint)
                        }
                        Text(secondaryText)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                            .lineLimit(1)
                    }
                }
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Sandi.accent.opacity(0.16)))
                    .overlay(Circle().strokeBorder(Sandi.accent.opacity(0.32), lineWidth: 0.7))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.985))
        .sandiGlassCard(radius: 20)
        .accessibilityLabel("\(handle), \(secondaryText)")
    }
}

/// Строка заблокированного пользователя с компактной кнопкой «Разблокировать».
private struct PeopleBlockedRow: View {
    let user: BlockedUserRow
    let token: String?
    let isUnblocking: Bool
    let onUnblock: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(
                title: user.username,
                imageId: AppModel.avatarImageId(user.avatar),
                token: token,
                size: 48,
                emoji: AppModel.avatarEmoji(user.avatar)
            )
            VStack(alignment: .leading, spacing: 3) {
                Text("@\(user.username)")
                    .font(.system(size: 15.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("Не может писать вам и звонить")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 6)
            Button {
                guard !isUnblocking else { return }
                onUnblock()
            } label: {
                HStack(spacing: 5) {
                    if isUnblocking {
                        ProgressView()
                            .tint(Sandi.text)
                            .scaleEffect(0.6)
                    } else {
                        Image(systemName: "hand.raised.slash.fill")
                            .font(.system(size: 11, weight: .bold))
                    }
                    Text("Разблокировать")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(Sandi.text)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(Capsule(style: .continuous).fill(Sandi.accent.opacity(0.24)))
                .overlay(Capsule(style: .continuous).strokeBorder(Sandi.accent.opacity(0.55), lineWidth: 0.8))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle(scale: 0.94))
            .disabled(isUnblocking)
            .accessibilityLabel("Разблокировать \(user.username)")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .sandiGlassCard(radius: 20)
    }
}

/// Строка уведомления: иконка, заголовок, текст в 2 строки, время и подсказка «Открыть чат».
private struct PeopleNoticeRow: View {
    let title: String
    let text: String
    let timeText: String
    let icon: String
    let tint: Color
    var showsOpenHint: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.16))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(timeText)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .lineLimit(1)
                }
                Text(text)
                    .font(.system(size: 13.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if showsOpenHint {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .heavy))
                        Text("Открыть чат")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Sandi.accent3)
                    .padding(.top, 1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 20)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Чип-подсказка в «ИИ-помощнике».
private struct PeopleSuggestionChip: View {
    let title: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button {
            guard enabled else { return }
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.text.opacity(0.92))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
            .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityLabel("Спросить: \(title)")
    }
}

/// Пузырь переписки с ИИ: вопрос пользователя — акцентный градиент справа,
/// ответ помощника — тёмная стеклянная карточка слева (с меткой и числом токенов).
private struct PeopleAIBubble: View {
    let message: AIMessage

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if isUser { Spacer(minLength: 46) }
            VStack(alignment: isUser ? .trailing : .leading, spacing: 5) {
                if !isUser { assistantLabel }
                bubble
            }
            if !isUser { Spacer(minLength: 46) }
        }
    }

    private var assistantLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Sandi.accent2)
            Text("ИИ-помощник")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .padding(.leading, 4)
    }

    @ViewBuilder
    private var bubble: some View {
        if isUser {
            messageContent
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Sandi.bubbleOut)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                )
                .sandiShadow(0.45)
        } else {
            messageContent
                .sandiGlassCard(radius: 20)
        }
    }

    private var messageContent: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
            Text(message.text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(isUser ? Color.white : Sandi.text)
                .multilineTextAlignment(isUser ? .trailing : .leading)
                .lineSpacing(2)
                .textSelection(.enabled)
            if !isUser, let tokens = message.tokens, tokens > 0 {
                Text(peopleCount(tokens, one: "токен", few: "токена", many: "токенов"))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
