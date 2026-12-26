import SwiftUI

// MARK: - Боты

/// Корень вкладки «Боты»: все свои боты из `/bots`. Создание и настройка — нативно в `BotStudioView`.
/// NavigationStack живёт в Shell; фон `SandiBackground()` рисуем сами (как в GiftsView).
struct BotsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Сколько строк уже «раскрыто» — даёт лёгкий стаггер при загрузке и дозагрузке.
    @State private var revealedCount = 0
    @State private var showStudio = false

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if model.botsLoading && model.bots.isEmpty {
                        loadingState
                    } else if model.bots.isEmpty {
                        emptyState
                    } else {
                        botList
                        createHint
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 118)
                .frame(maxWidth: .infinity)
            }
            .refreshable {
                await model.loadBots()
                revealAll()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await model.loadBots()
            revealAll()
        }
        .onAppear {
            if !model.bots.isEmpty { revealAll() }
        }
        .onChange(of: model.bots.count) { _, _ in
            revealAll()
        }
        .sheet(isPresented: $showStudio) {
            BotStudioView().environmentObject(model)
        }
    }

    // MARK: - Заголовок

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Боты")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("ИИ-боты Sandi")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
            }
            Spacer(minLength: 6)
            if model.botsLoading && !model.bots.isEmpty {
                ProgressView()
                    .tint(Sandi.accent3)
                    .scaleEffect(0.75)
                    .accessibilityHidden(true)
            }
            GlassIconButton(systemName: "plus", size: 42) {
                createBot()
            }
            .accessibilityLabel("Создать бота")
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

    // MARK: - Состояния

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(Sandi.accent)
            Text("Загружаем ботов…")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
        .padding(.bottom, 40)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            EmptyStateView(
                icon: "cpu",
                title: "Пока нет ботов",
                subtitle: "Создайте первого ИИ-бота Sandi — он появится здесь и в чатах."
            )
            VStack(spacing: 8) {
                PrimaryButton(title: "Создать бота", systemImage: "plus") {
                    createBot()
                }
                Text("ИИ-конструктор или ручная настройка — прямо в приложении")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .sandiGlassCard(radius: 30)
    }

    // MARK: - Список

    private var botList: some View {
        LazyVStack(spacing: 11) {
            ForEach(Array(model.bots.enumerated()), id: \.element.id) { pair in
                let revealed = pair.offset < revealedCount
                BotCard(
                    bot: pair.element,
                    onOpen: { openChat(pair.element) },
                    onEdit: { showStudio = true }
                )
                .opacity(revealed ? 1 : 0)
                .offset(y: revealed ? 0 : 16)
                .animation(revealAnimation(for: pair.offset), value: revealed)
            }
        }
    }

    /// Подсказка под списком: новый бот создаётся в нативном редакторе.
    private var createHint: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle().fill(Sandi.accent.opacity(0.18)).frame(width: 36, height: 36)
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Sandi.accent3)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Новый бот — в редакторе Sandi")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text("Опишите характер и команды — Sandi соберёт ИИ-бота за вас.")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            SoftButton(title: "Создать бота", systemImage: "plus") {
                createBot()
            }
        }
        .padding(14)
        .sandiGlassCard(radius: 24)
        .padding(.top, 2)
    }

    // MARK: - Действия

    private func createBot() {
        Haptics.light()
        showStudio = true
    }

    private func openChat(_ bot: BotFull) {
        Haptics.light()
        model.openChat(ChatTarget(kind: .dm(bot.username), title: bot.title, subtitle: "бот"))
    }

    private func revealAll() {
        let count = model.bots.count
        if count == 0 {
            if revealedCount != 0 { revealedCount = 0 }
            return
        }
        if revealedCount != count { revealedCount = count }
    }

    private func revealAnimation(for index: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        let delay = min(Double(index) * 0.05, 0.36)
        return Motion.appear.delay(delay)
    }
}

// MARK: - Карточка бота

private struct BotCard: View {
    let bot: BotFull
    let onOpen: () -> Void
    let onEdit: () -> Void

    private var isAI: Bool { bot.ai == true }

    private var commandCount: Int { bot.commands?.count ?? 0 }

    private var trimmedDescription: String? {
        guard let d = bot.description else { return nil }
        let t = d.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// Тот же формат аватара, что у ботов в чатах: `emoji:<эмодзи>:#5B6CFF:#9A6BFF`.
    private var avatarString: String {
        "emoji:\(bot.emoji ?? "🤖"):#5B6CFF:#9A6BFF"
    }

    private var avatarEmoji: String {
        let e = AppModel.avatarEmoji(avatarString) ?? "🤖"
        return e.isEmpty ? "🤖" : e
    }

    private var avatarColors: [Color] {
        AppModel.avatarColors(avatarString) ?? [Sandi.accent, Sandi.accent2]
    }

    var body: some View {
        Button {
            onOpen()
        } label: {
            cardBody
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .contextMenu {
            Button {
                onOpen()
            } label: {
                Label("Открыть чат", systemImage: "bubble.left.fill")
            }
            Button {
                onEdit()
            } label: {
                Label("Редактировать бота", systemImage: "slider.horizontal.3")
            }
        }
    }

    private var cardBody: some View {
        HStack(alignment: .top, spacing: 12) {
            BotAvatarView(emoji: avatarEmoji, colors: avatarColors, size: 54)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(bot.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    if isAI {
                        aiBadge
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Sandi.faint)
                        .accessibilityHidden(true)
                }
                Text("@" + bot.username)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
                    .lineLimit(1)
                if let description = trimmedDescription {
                    Text(description)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if commandCount > 0 {
                    commandsChip
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var aiBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
                .font(.system(size: 8.5, weight: .heavy))
            Text("ИИ")
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(Sandi.accent3)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(Sandi.accent3.opacity(0.14)))
        .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.30), lineWidth: 0.6))
        .fixedSize()
        .accessibilityLabel("ИИ-бот")
    }

    private var commandsChip: some View {
        HStack(spacing: 5) {
            Image(systemName: "terminal.fill")
                .font(.system(size: 9.5, weight: .bold))
            Text(commandsLabel(commandCount))
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(Sandi.muted)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        .padding(.top, 1)
    }

    private func commandsLabel(_ n: Int) -> String {
        let mod10 = n % 10
        let mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "\(n) команда" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(n) команды" }
        return "\(n) команд"
    }
}

// MARK: - Аватар бота

private struct BotAvatarView: View {
    let emoji: String
    let colors: [Color]
    var size: CGFloat = 54

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0)],
                        startPoint: .topLeading,
                        endPoint: .center
                    )
                )
            Text(emoji)
                .font(.system(size: size * 0.48))
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
        .shadow(color: (colors.first ?? Sandi.accent).opacity(0.38), radius: 10, x: 0, y: 5)
        .accessibilityHidden(true)
    }
}
