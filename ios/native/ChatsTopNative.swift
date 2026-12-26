import SwiftUI
import Foundation

// ChatsTopNative.swift
// Верхняя часть списка чатов Sandi: компактная лента историй и кнопка «ИИ-помощник».
//
// Публичные типы (для встраивания в ChatListView):
//
//   • ChatsStoriesStrip(onOpen:onAdd:refreshID:)
//       Горизонтальная лента историй над чатами. Сама грузит GET /stories (Bearer) и группирует
//       по авторам: сначала «＋ История», затем свои истории, затем чужие (непросмотренные выше).
//       onOpen(username) — открыть истории автора (StoriesView(initialUsername: username));
//       onOpen(nil)      — открыть полный список историй (StoriesView());
//       onAdd()          — добавить историю (AddStoryView(onPublished:));
//       refreshID        — НЕОБЯЗАТЕЛЬНЫЙ счётчик: увеличьте его после закрытия листа историй /
//                          добавления истории, и лента сразу перечитает GET /stories.
//                          Без него лента всё равно обновляется сама (см. ниже).
//
//   • ChatsAIButton(onTap:)
//       Компактная стеклянная капсула «ИИ-помощник» / «Спросить по переписке»; onTap() открывает
//       AIAssistantView (например, activeSheet = .ai). Высота 50 pt.
//
// Контракт GET /stories — ровно как в StoriesNative.swift (StoryItem/StoryAPI там private,
// поэтому здесь свой минимальный DTO и вызов API.request):
//   [ { id: Int64, username: String, avatar: String?, kind: "text"|"photo"|"video",
//       text: String, mediaId: String?, createdAt: ISO-строка, views: Int, seen: Bool } ]
//   seen — просмотрел ли ТЕКУЩИЙ пользователь; свои истории определяются по username == me.username.
//
// Интеграция (пример; сам ChatListView правит лид):
//
//   // Вверху ScrollView, внутри LazyVStack (у него уже .padding(.horizontal, 12)):
//   if !showSearch {
//       ChatsStoriesStrip(
//           onOpen: { username in
//               storiesInitial = username          // nil — полный список историй
//               storiesSheetPresented = true
//           },
//           onAdd: { showAddStory = true },
//           refreshID: storiesRefreshID            // опционально, см. onDismiss ниже
//       )
//       ChatsAIButton {
//           activeSheet = .ai
//       }
//   }
//
//   .sheet(isPresented: $storiesSheetPresented, onDismiss: { storiesRefreshID += 1 }) {
//       StoriesView(initialUsername: storiesInitial).environmentObject(model)
//   }
//   .sheet(isPresented: $showAddStory, onDismiss: { storiesRefreshID += 1 }) {
//       AddStoryView(onPublished: {
//           storiesRefreshID += 1                  // если AddStoryView открыт не из StoriesView
//       }).environmentObject(model)
//   }
//
//   ВАЖНО про отступы: полоса сама делает full-bleed — контент с отступом 12, а горизонтальный
//   ScrollView растянут на -12 по бокам. Поэтому вставляйте её внутрь LazyVStack (там уже padding 12)
//   или в контейнер с горизонтальным padding 12: заголовок и плитки встанут на линию контента
//   (x = 12), а лента будет прокручиваться до самых краёв экрана. Если поставить её в полноширинный
//   контейнер без padding, контент начнётся от самого края экрана.
//
// Обновление ленты:
//   • при появлении (`.task`), смене токена/пользователя, возврате приложения в active и смене
//     refreshID — перечитывает GET /stories;
//   • дальше — тихий опрос раз в 15 секунд, пока лента на экране;
//   • при ошибке ничего не показываем: остаётся только «＋ История» (кэш, если он есть, сохраняется).
//
// Без внешних зависимостей, #Preview, @Observable, NavigationStack/Form/List, .glassEffect;
// стекло — только через sandiGlass* из Core.swift. Только SwiftUI/Foundation.

// MARK: - Модели (зеркало полей GET /stories из StoriesNative.swift)

private struct ChatsStoryItem: Decodable, Identifiable, Equatable {
    let id: Int64
    let username: String
    let avatar: String?
    let kind: String
    let text: String
    let mediaId: String?
    let createdAt: String
    let views: Int
    var seen: Bool
}

/// Автор в ленте чатов: все его истории по порядку публикации.
private struct ChatsStoryAuthor: Identifiable {
    let username: String
    let avatar: String?
    let items: [ChatsStoryItem]
    let isMine: Bool

    var id: String { username }

    /// Свои истории и истории с непросмотренными — с сине-фиолетовым кольцом.
    var isNew: Bool { isMine || hasUnseen }

    /// Свои истории не считаем «новыми» по seen: сервер не отмечает их просмотренными.
    var hasUnseen: Bool { !isMine && items.contains(where: { !$0.seen }) }

    var latestDate: Date {
        items.compactMap { Fmt.date($0.createdAt) }.max() ?? .distantPast
    }
}

/// Группировка плоского ответа /stories: свои — первыми, затем непросмотренные, затем по свежести.
/// Внутри автора — по id (как в storyAuthors из StoriesNative.swift).
private func chatsStoryAuthors(from items: [ChatsStoryItem], myUsername: String) -> [ChatsStoryAuthor] {
    var order: [String] = []
    var buckets: [String: [ChatsStoryItem]] = [:]
    for item in items {
        if buckets[item.username] == nil { order.append(item.username) }
        buckets[item.username, default: []].append(item)
    }
    let mine = myUsername.trimmingCharacters(in: .whitespacesAndNewlines)
    let authors = order.compactMap { username -> ChatsStoryAuthor? in
        guard let list = buckets[username], !list.isEmpty else { return nil }
        let sorted = list.sorted { $0.id < $1.id }
        let isMine = !mine.isEmpty && username.caseInsensitiveCompare(mine) == .orderedSame
        return ChatsStoryAuthor(username: username, avatar: sorted.first?.avatar, items: sorted, isMine: isMine)
    }
    return authors.sorted { a, b in
        if a.isMine != b.isMine { return a.isMine }
        if a.hasUnseen != b.hasUnseen { return a.hasUnseen }
        if a.latestDate != b.latestDate { return a.latestDate > b.latestDate }
        return a.username.localizedCaseInsensitiveCompare(b.username) == .orderedAscending
    }
}

// MARK: - Лента историй над чатами

/// Компактная горизонтальная лента историй для верха списка чатов.
///
/// Первая плитка — «＋ История» (onAdd), далее авторы (onOpen(username)); «Все» → onOpen(nil).
/// Свои истории — первыми после «＋», на своей плитке есть бейдж «+» (тоже onAdd).
/// Пусто: только «＋ История» + подсказка «Добавьте первую историю». Ошибка: только «＋».
struct ChatsStoriesStrip: View {
    /// username автора для прямого открытия его историй; nil — открыть полный список историй.
    var onOpen: (String?) -> Void
    /// Добавить историю (AddStoryView).
    var onAdd: () -> Void
    /// Необязательный счётчик для мгновенного обновления после закрытия листа историй/добавления.
    var refreshID: Int = 0

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var items: [ChatsStoryItem] = []
    @State private var loading = true
    @State private var loadFailed = false
    @State private var hasAttempted = false

    init(onOpen: @escaping (String?) -> Void, onAdd: @escaping () -> Void, refreshID: Int = 0) {
        self.onOpen = onOpen
        self.onAdd = onAdd
        self.refreshID = refreshID
    }

    // MARK: Производные значения

    private var myUsername: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var authors: [ChatsStoryAuthor] {
        chatsStoryAuthors(from: items, myUsername: myUsername)
    }

    /// Заголовок «Истории / Все» — пока идёт первая загрузка или уже есть истории.
    /// В пустом и ошибочном состоянии — только «＋ История» (+ подсказка), без лишней высоты.
    private var showsHeader: Bool {
        loading || !authors.isEmpty
    }

    /// Ключ `.task(id:)`: перезапускает загрузку при смене токена/пользователя, возврате
    /// приложения в active и при изменении refreshID.
    private var taskKey: String {
        let token = model.token ?? ""
        let me = model.me?.username ?? ""
        let phase = scenePhase == .active ? "active" : "inactive"
        return token + "|" + me + "|" + phase + "|" + String(refreshID)
    }

    /// Ключ анимации появления: авторы, кольца и состояние загрузки.
    private var animationKey: String {
        let state = (loading ? "L" : "l") + (loadFailed ? "F" : "f")
        let list = authors.map { "\($0.id):\($0.isNew ? 1 : 0)" }.joined(separator: ",")
        return state + "#" + list
    }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if showsHeader {
                ChatsStoriesHeader {
                    onOpen(nil)
                }
                .transition(.opacity)
            }
            carousel
        }
        .animation(reduceMotion ? nil : Motion.appear, value: animationKey)
        .task(id: taskKey) {
            await runRefreshLoop()
        }
    }

    /// Горизонтальная лента. Отрицательный padding компенсирует внешний padding 12 у LazyVStack,
    /// чтобы лента прокручивалась до краёв экрана, а плитки оставались на линии контента.
    private var carousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 8) {
                ChatsStoryAddTile {
                    onAdd()
                }

                if loading && items.isEmpty {
                    ChatsStorySkeletonRow()
                        .transition(.opacity)
                } else if authors.isEmpty {
                    if !loadFailed {
                        ChatsStoryEmptyHint()
                            .transition(.opacity)
                    }
                } else {
                    ForEach(authors) { author in
                        ChatsStoryAuthorTile(
                            author: author,
                            token: model.token,
                            onOpen: { onOpen(author.username) },
                            onAdd: { onAdd() }
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.horizontal, -12)
    }

    // MARK: Загрузка

    /// Жизненный цикл ленты: загрузка при появлении/возврате в active + тихий опрос раз в 15 с.
    /// При уходе в фон `.task(id:)` перезапускается (scenePhase в taskKey) и выходит по guard.
    @MainActor
    private func runRefreshLoop() async {
        guard scenePhase == .active else { return }
        await load(silent: hasAttempted)
        guard !Task.isCancelled else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled else { break }
            await load(silent: true)
        }
    }

    /// GET /stories с Bearer. Ошибки намеренно не показываем: при пустом кэше остаётся только
    /// «＋ История», при непустом — сохраняем уже загруженные истории (как в refreshChats).
    @MainActor
    private func load(silent: Bool) async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            loadFailed = items.isEmpty
            hasAttempted = true
            return
        }
        if !silent, items.isEmpty { loading = true }
        do {
            let list: [ChatsStoryItem] = try await API.request("GET", "/stories", token: token)
            guard !Task.isCancelled else { return }
            if items != list { items = list }
            loadFailed = false
            loading = false
            hasAttempted = true
        } catch {
            guard !Task.isCancelled else { return }
            loading = false
            hasAttempted = true
            if items.isEmpty { loadFailed = true }
        }
    }
}

// MARK: - Хедер ленты

/// Компактная строка «Истории» слева + «Все» справа (onOpen(nil)).
private struct ChatsStoriesHeader: View {
    let onAll: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Истории")
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            Button {
                Haptics.light()
                onAll()
            } label: {
                HStack(spacing: 2) {
                    Text("Все")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .heavy))
                }
                .foregroundStyle(Sandi.accent3)
                .padding(.leading, 10)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.94))
            .accessibilityLabel(Text("Все истории"))
        }
    }
}

// MARK: - Плитки ленты

/// Кольцо вокруг аватара: сине-фиолетовое у своих/непросмотренных, серое у просмотренных.
/// Аватар — 56 pt, кольцо — 62 pt (внешний диаметр со stroke ≈ 65 pt).
private struct ChatsStoryRing: View {
    let username: String
    let avatar: String?
    let token: String?
    let isNew: Bool

    var body: some View {
        ZStack {
            if isNew {
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Sandi.accent, Sandi.accent2],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.6
                    )
                    .frame(width: 62, height: 62)
            } else {
                Circle()
                    .stroke(Color.white.opacity(0.16), lineWidth: 2)
                    .frame(width: 62, height: 62)
            }

            AvatarView(
                title: username,
                imageId: AppModel.avatarImageId(avatar),
                token: token,
                size: 56,
                emoji: AppModel.avatarEmoji(avatar)
            )
        }
        .frame(width: 62, height: 62)
    }
}

/// Первая плитка — «＋ История» (всегда, даже если своих историй нет).
private struct ChatsStoryAddTile: View {
    let onTap: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            onTap()
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.05))
                        .frame(width: 62, height: 62)
                    Circle()
                        .strokeBorder(Sandi.stroke, style: StrokeStyle(lineWidth: 1.4, dash: [6, 5]))
                        .frame(width: 62, height: 62)
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Sandi.accent3)
                }
                .frame(width: 62, height: 62)

                Text("История")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
            }
            .frame(width: 74)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .accessibilityLabel(Text("Добавить историю"))
    }
}

/// Плитка автора: кольцо + аватар + подпись (11 pt, «Вы» для себя).
/// На своей плите — бейдж «+» (открывает AddStoryView), тап по плитке — onOpen(username).
private struct ChatsStoryAuthorTile: View {
    let author: ChatsStoryAuthor
    let token: String?
    let onOpen: () -> Void
    let onAdd: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button {
                Haptics.light()
                onOpen()
            } label: {
                VStack(spacing: 3) {
                    ChatsStoryRing(
                        username: author.username,
                        avatar: author.avatar,
                        token: token,
                        isNew: author.isNew
                    )
                    label
                }
                .frame(width: 74)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.96))
            .accessibilityLabel(Text(accessibilityText))

            if author.isMine {
                Button {
                    Haptics.light()
                    onAdd()
                } label: {
                    plusBadge
                }
                .buttonStyle(PressScaleStyle(scale: 0.9))
                .accessibilityLabel(Text("Добавить историю"))
            }
        }
        .frame(width: 74)
    }

    private var label: some View {
        Group {
            if author.isMine {
                Text("Вы")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
            } else {
                Text(author.username)
                    .font(.system(size: 11, weight: author.hasUnseen ? .bold : .semibold, design: .rounded))
                    .foregroundStyle(author.hasUnseen ? Sandi.text : Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: 72)
    }

    private var plusBadge: some View {
        ZStack {
            Circle()
                .fill(Sandi.accentGradient)
                .frame(width: 22, height: 22)
            Image(systemName: "plus")
                .font(.system(size: 9.5, weight: .heavy))
                .foregroundStyle(.white)
        }
        .overlay(Circle().strokeBorder(Sandi.bg, lineWidth: 2))
        .contentShape(Circle())
    }

    private var accessibilityText: String {
        if author.isMine { return "Ваши истории" }
        if author.hasUnseen { return "Истории @" + author.username + ", есть новые" }
        return "Истории @" + author.username + ", все просмотрены"
    }
}

/// Лёгкий skeleton на время первой загрузки. При Reduce Motion — статичный, без пульсации.
private struct ChatsStorySkeletonRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(spacing: 3) {
                    Circle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 62, height: 62)
                    Capsule()
                        .fill(Color.white.opacity(0.06))
                        .frame(width: 40, height: 8)
                }
                .frame(width: 74)
            }
        }
        .opacity(dim ? 0.5 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                dim = true
            }
        }
        .accessibilityHidden(true)
    }
}

/// Пустое состояние: короткая подсказка рядом с «＋ История», без большой карточки.
private struct ChatsStoryEmptyHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Добавьте первую историю")
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Текст, фото или видео · 24 часа")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 196, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Sandi.stroke, lineWidth: 0.8)
        )
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Кнопка «ИИ-помощник»

/// Компактная стеклянная кнопка «ИИ-помощник» над списком чатов.
/// Тап → onTap() (лид открывает AIAssistantView, например через activeSheet = .ai).
struct ChatsAIButton: View {
    var onTap: () -> Void

    init(onTap: @escaping () -> Void) {
        self.onTap = onTap
    }

    var body: some View {
        Button {
            Haptics.light()
            onTap()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Sandi.accentGradient)
                        .frame(width: 32, height: 32)
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }
                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                .shadow(color: Sandi.accent.opacity(0.38), radius: 8, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 1) {
                    Text("ИИ-помощник")
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    Text("Спросить по переписке")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sandi.faint)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .sandiGlassCapsule(interactive: true)
        .accessibilityLabel(Text("ИИ-помощник. Спросить по переписке"))
        .accessibilityHint(Text("Открыть чат с ИИ-помощником"))
    }
}
