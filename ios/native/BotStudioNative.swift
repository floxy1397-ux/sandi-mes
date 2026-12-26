import SwiftUI
import UIKit
import Foundation

// MARK: - Боты: нативная студия и панель команд
//
// Один файл для двух публичных экранов:
//   • `BotStudioView`      — лист «Мои боты / редактор»: список, ИИ-мастер с планом,
//                            ручное создание, редактирование, удаление и токен.
//   • `BotCommandsSheet`   — лист команд бота в чате (GET /bots/user/{username}).
//
// Сверено с SandiServer/Program.cs (строки ~1077–1277 и ~2630–2659):
//   GET    /bots                    → [BotFullDto]            (только владелец, вместе с token)
//   POST   /bots                    → BotFullDto              (CreateBotReq; ai по умолчанию true;
//                                                              пустые commands → сервер добавит /start и /help)
//   PUT    /bots/{id}               → BotFullDto              (PutBotReq; можно менять username; 409 — имя занято)
//   DELETE /bots/{id}               → 200 пусто               (удаляет и аккаунт бота, и переписку)
//   GET    /bots/user/{username}    → BotPublicDto            (404 — это не бот)
//   POST   /bots/{id}/token         → { token }               (в UI не используется — см. примечание ниже)
//   POST   /bots/ai/plan            → BotPlanDto              (BotPlanReq: idea, username?, title?, emoji?, current?)
//   POST   /bots/ai/create          → BotFullDto              (AiBotCreateReq: idea, username?, title?, emoji?)
//
// Почему создание из плана идёт через POST /bots, а не /bots/ai/create:
//   `/bots/ai/create` не принимает `current`/правки и заново запускает генерацию (Program.cs:2652–2656).
//   Показанный пользователю план после этого мог бы отличаться от созданного бота (другие команды,
//   приветствие, описание), плюс это лишний вызов ИИ и лишний расход лимита 6 планов/мин.
//   Поэтому план → POST /bots ровно с полями плана (ai: true): что видно — то и создаётся.
//   `/bots/ai/create` используется в быстром пути «Создать сразу с ИИ» (без предпросмотра плана).
//
// Публичные типы (для интеграции): `BotStudioView`, `BotCommandsSheet`.
// Всё остальное — private и не конфликтует с Core/API/AppModel/BotsView/ChatScreenView.

// MARK: - Правила и нормализация (зеркало серверных проверок)

private enum BotStudioRules {
    static let titleMax = 60
    static let usernameMin = 3
    static let usernameMax = 20
    static let emojiMax = 16
    static let descriptionMax = 300
    static let commandsMax = 20
    static let commandNameMax = 20
    static let commandDescMax = 80
    static let welcomeMax = 600
    static let promptMax = 4000
    static let ideaMin = 5
    static let ideaMax = 1500
    /// Сервер в `/bots/ai/plan` и `/bots/ai/create` обрезает title до 40 символов (`BotOneLine(reqTitle, 40)`).
    static let aiTitleMax = 40

    static func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Как `BotOneLine` на сервере: схлопывает любые пробелы/переносы в один пробел и обрезает края.
    static func oneLine(_ s: String) -> String {
        s.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// `@name` / ` name ` → `name` (как `Trim().TrimStart('@')` на сервере).
    static func normalizedUsername(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasPrefix("@") { s.removeFirst() }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `^[a-zA-Z][a-zA-Z0-9_]{2,19}$` — ровно как в Program.cs:1082.
    static func usernameValid(_ s: String) -> Bool {
        s.range(of: "^[a-zA-Z][a-zA-Z0-9_]{2,19}$", options: .regularExpression) != nil
    }

    /// `/Plan` → `plan`; `Trim().TrimStart('/').Trim().ToLowerInvariant()`.
    static func normalizedCommand(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasPrefix("/") { s.removeFirst() }
        return s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// `^[a-z0-9_]{1,20}$` — ровно как в Program.cs:1176.
    static func commandValid(_ s: String) -> Bool {
        s.range(of: "^[a-z0-9_]{1,20}$", options: .regularExpression) != nil
    }

    /// Мягкая чистка прямо при вводе: убираем ведущие «/» и пробелы, чтобы поле `cmd`
    /// не показывало «//start». Остальное (регистр, хвостовые пробелы) нормализуется при сохранении.
    static func commandInput(_ raw: String) -> String {
        var s = raw
        while let first = s.first, first == "/" || first == " " { s.removeFirst() }
        return s
    }

    static func commandsLabel(_ n: Int) -> String {
        let mod10 = n % 10
        let mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "\(n) команда" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(n) команды" }
        return "\(n) команд"
    }

    static func botsWord(_ n: Int) -> String {
        let mod10 = n % 10
        let mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "бот" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "бота" }
        return "ботов"
    }

    /// Полная проверка перед POST/PUT. Возвращает текст первой проблемы или nil.
    /// Лимиты и правила совпадают с серверными (Program.cs:1082–1092, 1142–1198).
    static func validate(_ draft: BotDraft) -> String? {
        let title = oneLine(draft.title)
        if title.isEmpty { return "Введите название бота" }
        if title.count > titleMax { return "Название бота — не больше \(titleMax) символов" }

        let username = normalizedUsername(draft.username)
        if username.isEmpty { return "Введите @username бота" }
        if !usernameValid(username) {
            return "Имя бота: \(usernameMin)–\(usernameMax) символов, латиница, цифры и _; первая — буква"
        }

        let emoji = trimmed(draft.emoji)
        if emoji.isEmpty { return "Добавьте эмодзи-аватар" }
        if emoji.count > emojiMax { return "Эмодзи — не больше \(emojiMax) символов" }

        if oneLine(draft.description).count > descriptionMax { return "Описание — не больше \(descriptionMax) символов" }
        if trimmed(draft.welcome).count > welcomeMax { return "Приветствие — не больше \(welcomeMax) символов" }
        if trimmed(draft.prompt).count > promptMax { return "Промпт — не больше \(promptMax) символов" }

        var seen = Set<String>()
        for row in draft.commands {
            let cmd = normalizedCommand(row.cmd)
            let desc = oneLine(row.desc)
            if cmd.isEmpty && desc.isEmpty { continue }
            if cmd.isEmpty { return "У одной из команд не указано имя" }
            if !commandValid(cmd) { return "Команда /\(cmd): латиница, цифры и _, до \(commandNameMax) символов" }
            if desc.count > commandDescMax { return "Описание команды /\(cmd) — не больше \(commandDescMax) символов" }
            seen.insert(cmd)
        }
        if seen.count > commandsMax { return "Команд — не больше \(commandsMax)" }
        return nil
    }
}

// MARK: - Черновик бота

private struct BotCommandDraft: Identifiable, Equatable {
    let id: UUID
    var cmd: String
    var desc: String

    init(id: UUID = UUID(), cmd: String = "", desc: String = "") {
        self.id = id
        self.cmd = cmd
        self.desc = desc
    }
}

/// Единая модель для ручной формы, редактирования и правки плана ИИ.
private struct BotDraft: Equatable {
    var title: String = ""
    var username: String = ""
    var emoji: String = "🤖"
    var description: String = ""
    var commands: [BotCommandDraft] = []
    var welcome: String = ""
    var prompt: String = ""
    var ai: Bool = true

    init() {}

    init(bot: BotFull) {
        let e = BotStudioRules.trimmed(bot.emoji ?? "")
        title = bot.title
        username = bot.username
        emoji = e.isEmpty ? "🤖" : e
        description = bot.description ?? ""
        commands = (bot.commands ?? []).map { BotCommandDraft(cmd: $0.cmd ?? "", desc: $0.desc ?? "") }
        welcome = bot.welcome ?? ""
        prompt = bot.prompt ?? ""
        ai = bot.ai ?? true
    }

    static func defaultCommands() -> [BotCommandDraft] {
        [
            BotCommandDraft(cmd: "start", desc: "Запустить бота"),
            BotCommandDraft(cmd: "help", desc: "Список команд")
        ]
    }

    static func manualDefault() -> BotDraft {
        var draft = BotDraft()
        draft.commands = defaultCommands()
        return draft
    }

    /// Массив для JSON: `[["cmd": "...", "desc": "..."]]`, без пустых строк и дублей, максимум 20.
    var commandsPayload: [[String: String]] {
        var out: [[String: String]] = []
        var seen = Set<String>()
        for row in commands {
            let cmd = BotStudioRules.normalizedCommand(row.cmd)
            guard BotStudioRules.commandValid(cmd) else { continue }
            guard seen.insert(cmd).inserted else { continue }
            out.append(["cmd": cmd, "desc": BotStudioRules.oneLine(row.desc)])
            if out.count >= BotStudioRules.commandsMax { break }
        }
        return out
    }

    /// Тело POST /bots и PUT /bots/{id} (CreateBotReq / PutBotReq).
    var payload: [String: Any] {
        let e = BotStudioRules.trimmed(emoji)
        return [
            "title": BotStudioRules.oneLine(title),
            "username": BotStudioRules.normalizedUsername(username),
            "emoji": e.isEmpty ? "🤖" : e,
            "description": BotStudioRules.oneLine(description),
            "commands": commandsPayload,
            "welcome": BotStudioRules.trimmed(welcome),
            "prompt": BotStudioRules.trimmed(prompt),
            "ai": ai
        ]
    }

    /// `BotPlanCurrent` для повторной генерации плана (`POST /bots/ai/plan` → current).
    var currentPayload: [String: Any] {
        [
            "title": BotStudioRules.oneLine(title),
            "username": BotStudioRules.normalizedUsername(username),
            "emoji": BotStudioRules.trimmed(emoji),
            "description": BotStudioRules.oneLine(description),
            "commands": commandsPayload,
            "welcome": BotStudioRules.trimmed(welcome),
            "prompt": BotStudioRules.trimmed(prompt)
        ]
    }
}

// MARK: - Страницы студии

private enum BotStudioPage: Equatable {
    case list
    case ai
    case manual
    case edit
}

private enum BotEditorMode: Equatable {
    case plan
    case create
    case edit
}

// MARK: - Шапка листа (общая для студии, формы и команд)

private struct BotSheetHeader: View {
    let title: String
    let subtitle: String
    var showsBack: Bool = false
    var onBack: (() -> Void)? = nil
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if showsBack, let back = onBack {
                GlassIconButton(systemName: "chevron.left", size: 38) {
                    back()
                }
                .accessibilityLabel("Назад")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(subtitle)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            GlassIconButton(systemName: "xmark", size: 38) {
                onClose()
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.95), Sandi.bg.opacity(0.78), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
    }
}

// MARK: - Мелкие компоненты

/// Эмодзи-аватар бота (тот же градиент, что у карточек в BotsView).
private struct BotAvatarBubble: View {
    let emoji: String
    var size: CGFloat = 48
    var colors: [Color] = [Sandi.accent, Sandi.accent2]

    var body: some View {
        let e = BotStudioRules.trimmed(emoji)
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
            Text(e.isEmpty ? "🤖" : e)
                .font(.system(size: size * 0.46))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: size * 0.72, height: size * 0.72)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
        .shadow(color: (colors.first ?? Sandi.accent).opacity(0.38), radius: 10, x: 0, y: 5)
        .accessibilityHidden(true)
    }
}

private struct BotAIBadge: View {
    var body: some View {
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
}

private struct BotMetaChip: View {
    let icon: String
    let text: String
    var tint: Color = Sandi.muted

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
            Text(text)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        .fixedSize()
    }
}

/// Компактная кнопка-капсула для действий в карточке бота.
private struct BotSmallAction: View {
    let icon: String
    let title: String
    var tint: Color = Sandi.text
    var fill: Color = Color.white.opacity(0.07)
    var stroke: Color = Color.white.opacity(0.10)
    var loading: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            guard !loading else { return }
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 5) {
                if loading {
                    ProgressView()
                        .tint(tint)
                        .scaleEffect(0.65)
                        .frame(width: 13, height: 13)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(stroke, lineWidth: 0.7))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .disabled(loading)
        .accessibilityLabel(Text(title))
    }
}

// MARK: - Поля в стиле Sandi

/// Тёмное скруглённое поле (как `CreateField`/`GlassField`), с необязательным префиксом «@»
/// и многострочным режимом для описания, приветствия и промпта.
private struct BotStudioField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var prefix: String? = nil
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization? = nil
    var autocorrect: Bool = true
    var multiline: Bool = false
    var lineLimit: ClosedRange<Int> = 3...7
    var submitLabel: SubmitLabel = .done

    var body: some View {
        HStack(alignment: multiline ? VerticalAlignment.top : VerticalAlignment.center, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.muted)
                .frame(width: 20)
                .padding(.top, multiline ? 2 : 0)

            if let prefix {
                Text(prefix)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
            }

            Group {
                if multiline {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(lineLimit)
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
        .padding(.horizontal, 13)
        .padding(.vertical, multiline ? 11 : 0)
        .frame(minHeight: 50, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Color.white.opacity(0.065)))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
    }
}

/// Подсказка под полем + счётчик; при ошибке оба окрашиваются в `Sandi.danger`.
private struct BotStudioFieldMeta: View {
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
private struct BotSectionCard<Content: View>: View {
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
                                .fixedSize(horizontal: false, vertical: true)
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

/// Строка с тумблером (например, «Отвечает ИИ»).
private struct BotToggleRow: View {
    let icon: String
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.16)).frame(width: 34, height: 34)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle(isOn: $isOn) {
                Text(title)
            }
            .labelsHidden()
            .tint(Sandi.accent)
            .onChange(of: isOn) { _, _ in
                Haptics.selection()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 22)
    }
}

// MARK: - Строка редактора команды

private struct BotCommandEditorRow: View {
    let index: Int
    @Binding var command: BotCommandDraft
    let onDelete: () -> Void

    private var cmdName: String { BotStudioRules.normalizedCommand(command.cmd) }
    private var descText: String { BotStudioRules.oneLine(command.desc) }

    private var issue: String? {
        if cmdName.isEmpty && descText.isEmpty { return nil }
        if cmdName.isEmpty { return "Укажите команду — например, start" }
        if !BotStudioRules.commandValid(cmdName) {
            return "Команда: латиница, цифры и _, до \(BotStudioRules.commandNameMax) символов"
        }
        if descText.count > BotStudioRules.commandDescMax {
            return "Описание — не больше \(BotStudioRules.commandDescMax) символов"
        }
        return nil
    }

    var body: some View {
        let problem = issue
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("/")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(Sandi.accent3)
                TextField("команда", text: $command.cmd)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(Sandi.text)
                    .tint(Sandi.accent3)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .onChange(of: command.cmd) { _, newValue in
                        let cleaned = BotStudioRules.commandInput(newValue)
                        if cleaned != newValue { command.cmd = cleaned }
                    }
                Button {
                    Haptics.light()
                    onDelete()
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Sandi.danger.opacity(0.88))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Удалить команду \(index + 1)")
            }
            HStack(spacing: 6) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Sandi.faint)
                    .frame(width: 16)
                TextField("Что делает команда", text: $command.desc)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .tint(Sandi.accent3)
                    .submitLabel(.done)
            }
            if let problem {
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.top, 1)
                    Text(problem)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Sandi.danger)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(problem == nil ? Color.white.opacity(0.08) : Sandi.danger.opacity(0.42), lineWidth: 0.7)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Команда \(index + 1)")
    }
}

// MARK: - Редактор полей бота (используется в форме и в плане ИИ)

private struct BotFieldsEditor: View {
    @Binding var draft: BotDraft
    let mode: BotEditorMode

    // MARK: Производные значения

    private var titleText: String { BotStudioRules.oneLine(draft.title) }
    private var usernameText: String { BotStudioRules.normalizedUsername(draft.username) }
    private var emojiText: String { BotStudioRules.trimmed(draft.emoji) }
    private var descText: String { BotStudioRules.oneLine(draft.description) }
    private var welcomeText: String { BotStudioRules.trimmed(draft.welcome) }
    private var promptText: String { BotStudioRules.trimmed(draft.prompt) }
    private var usernameInvalid: Bool { !usernameText.isEmpty && !BotStudioRules.usernameValid(usernameText) }
    private var commandCount: Int {
        draft.commands.filter {
            !(BotStudioRules.normalizedCommand($0.cmd).isEmpty && BotStudioRules.oneLine($0.desc).isEmpty)
        }.count
    }
    private var canAddCommand: Bool { draft.commands.count < BotStudioRules.commandsMax }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            identityCard
            descriptionCard
            commandsCard
            welcomeCard
            promptCard
            if mode != .plan {
                BotToggleRow(
                    icon: "sparkles",
                    title: "Отвечает ИИ",
                    subtitle: "Включено — бот отвечает в чате по промпту и командам. Выключено — бот молчит в чате и отвечает только через свою программу по токену (POST /bot/send).",
                    isOn: $draft.ai
                )
            }
        }
    }

    // MARK: Имя и аватар

    private var identityCard: some View {
        BotSectionCard(
            icon: "person.crop.square.fill",
            title: "Имя и аватар",
            subtitle: mode == .edit
                ? "Смена @username изменит адрес бота — старые ссылки перестанут работать"
                : "Так бота увидят в поиске, чатах и карточках",
            tint: Sandi.accent
        ) {
            HStack(spacing: 11) {
                BotAvatarBubble(emoji: draft.emoji, size: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText.isEmpty ? "Без названия" : titleText)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    Text("@" + (usernameText.isEmpty ? "username" : usernameText))
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))

            BotStudioField(icon: "textformat", placeholder: "Например, «Помощник по учёбе»", text: $draft.title)
            BotStudioFieldMeta(
                hint: titleText.count > BotStudioRules.titleMax
                    ? "Название — не больше \(BotStudioRules.titleMax) символов"
                    : "Название видят в чатах и карточке бота",
                counter: "\(titleText.count)/\(BotStudioRules.titleMax)",
                isError: titleText.count > BotStudioRules.titleMax
            )

            BotStudioField(
                icon: "at",
                placeholder: "study_bot",
                text: $draft.username,
                prefix: "@",
                capitalization: .never,
                autocorrect: false
            )
            BotStudioFieldMeta(
                hint: usernameInvalid
                    ? "3–20 символов: латиница, цифры и _; первая — буква"
                    : (usernameText.isEmpty ? "Адрес бота: латиница, цифры и _; 3–20 символов" : "Адрес бота в чатах: @" + usernameText),
                counter: "\(usernameText.count)/\(BotStudioRules.usernameMax)",
                isError: usernameInvalid
            )

            BotStudioField(icon: "face.smiling", placeholder: "🤖", text: $draft.emoji)
            BotStudioFieldMeta(
                hint: emojiText.isEmpty
                    ? "Добавьте эмодзи-аватар"
                    : (emojiText.count > BotStudioRules.emojiMax
                        ? "Эмодзи — не больше \(BotStudioRules.emojiMax) символов"
                        : "Эмодзи-аватар — можно вставить любой эмодзи"),
                counter: "\(emojiText.count)/\(BotStudioRules.emojiMax)",
                isError: emojiText.isEmpty || emojiText.count > BotStudioRules.emojiMax
            )
        }
    }

    // MARK: Описание

    private var descriptionCard: some View {
        BotSectionCard(
            icon: "text.alignleft",
            title: "Описание",
            subtitle: "Показывается в шапке чата и в карточке бота",
            tint: Sandi.accent3
        ) {
            BotStudioField(
                icon: "pencil",
                placeholder: "Коротко: что умеет бот",
                text: $draft.description,
                multiline: true,
                lineLimit: 2...4
            )
            BotStudioFieldMeta(
                hint: descText.count > BotStudioRules.descriptionMax
                    ? "Описание — до \(BotStudioRules.descriptionMax) символов"
                    : "Можно оставить пустым",
                counter: "\(descText.count)/\(BotStudioRules.descriptionMax)",
                isError: descText.count > BotStudioRules.descriptionMax
            )
        }
    }

    // MARK: Команды

    private var commandsCard: some View {
        BotSectionCard(
            icon: "terminal.fill",
            title: "Команды",
            subtitle: "До \(BotStudioRules.commandsMax) команд: /команда — что делает",
            tint: Sandi.accent2
        ) {
            if draft.commands.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Sandi.faint)
                    Text("Команд пока нет")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 11)
                .frame(height: 44)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
            } else {
                VStack(spacing: 7) {
                    // `ForEach` по Binding-массиву: каждая строка получает Binding<BotCommandDraft>
                    // и сразу пишет в черновик. Удаление — по стабильному UUID.
                    ForEach($draft.commands) { row in
                        let rowID = row.wrappedValue.id
                        BotCommandEditorRow(
                            index: draft.commands.firstIndex(where: { $0.id == rowID }) ?? 0,
                            command: row,
                            onDelete: { removeCommand(id: rowID) }
                        )
                    }
                }
            }

            Button {
                addCommand()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text("Добавить команду")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .foregroundStyle(canAddCommand ? Sandi.accent3 : Sandi.faint)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Capsule().fill(Color.white.opacity(0.055)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle(scale: 0.97))
            .disabled(!canAddCommand)
            .accessibilityLabel("Добавить команду")

            BotStudioFieldMeta(
                hint: commandHint,
                counter: "\(commandCount)/\(BotStudioRules.commandsMax)",
                isError: commandCount > BotStudioRules.commandsMax
            )
        }
    }

    private var commandHint: String {
        if commandCount > BotStudioRules.commandsMax { return "Команд — не больше \(BotStudioRules.commandsMax)" }
        if mode == .edit { return "Если команд нет, бот отвечает только на обычные сообщения" }
        return "Если список пуст, Sandi добавит /start и /help"
    }

    private func addCommand() {
        guard draft.commands.count < BotStudioRules.commandsMax else { return }
        Haptics.light()
        withAnimation(Motion.soft) {
            draft.commands.append(BotCommandDraft())
        }
    }

    private func removeCommand(id: UUID) {
        Haptics.light()
        withAnimation(Motion.soft) {
            draft.commands.removeAll { $0.id == id }
        }
    }

    // MARK: Приветствие

    private var welcomeCard: some View {
        BotSectionCard(
            icon: "hand.wave.fill",
            title: "Приветствие",
            subtitle: "Ответ на команду /start в личном чате",
            tint: Sandi.gold
        ) {
            BotStudioField(
                icon: "text.bubble",
                placeholder: "Привет! Я помогу с учёбой…",
                text: $draft.welcome,
                multiline: true,
                lineLimit: 2...5
            )
            BotStudioFieldMeta(
                hint: welcomeText.count > BotStudioRules.welcomeMax
                    ? "Приветствие — до \(BotStudioRules.welcomeMax) символов"
                    : "Можно оставить пустым — Sandi придумает приветствие сам",
                counter: "\(welcomeText.count)/\(BotStudioRules.welcomeMax)",
                isError: welcomeText.count > BotStudioRules.welcomeMax
            )
        }
    }

    // MARK: Промпт

    private var promptCard: some View {
        BotSectionCard(
            icon: "sparkles",
            title: "Характер и промпт",
            subtitle: "Что бот умеет, как отвечает и чего не делает",
            tint: Sandi.accent3
        ) {
            BotStudioField(
                icon: "text.alignleft",
                placeholder: "Ты — добрый помощник по учёбе. Объясняй простыми словами, давай примеры…",
                text: $draft.prompt,
                multiline: true,
                lineLimit: 4...10
            )
            BotStudioFieldMeta(
                hint: promptText.count > BotStudioRules.promptMax
                    ? "Промпт — до \(BotStudioRules.promptMax) символов"
                    : "Используется, когда у бота включён ИИ",
                counter: "\(promptText.count)/\(BotStudioRules.promptMax)",
                isError: promptText.count > BotStudioRules.promptMax
            )
        }
    }
}

// MARK: - Карточка плана ИИ

private struct BotPlanCard: View {
    @Binding var draft: BotDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle().fill(Sandi.accent.opacity(0.18)).frame(width: 36, height: 36)
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Sandi.accent3)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("План готов")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text("Проверьте поля и поправьте — бот создастся ровно по этому плану.")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sandiGlassCard(radius: 22)

            BotFieldsEditor(draft: $draft, mode: .plan)
        }
    }
}

// MARK: - Форма ручного создания / редактирования

/// Ручное создание (`bot == nil`, POST /bots) и редактирование (PUT /bots/{id}).
/// Сама форма живёт внутри `BotStudioView`; после успеха сообщает `onSaved(saved, created)`.
private struct BotFormView: View {
    let bot: BotFull?
    let onBack: () -> Void
    let onClose: () -> Void
    let onSaved: (BotFull, Bool) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft: BotDraft
    @State private var errorText: String?
    @State private var saving = false

    init(
        bot: BotFull?,
        onBack: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onSaved: @escaping (BotFull, Bool) -> Void
    ) {
        self.bot = bot
        self.onBack = onBack
        self.onClose = onClose
        self.onSaved = onSaved
        _draft = State(initialValue: bot.map { BotDraft(bot: $0) } ?? BotDraft.manualDefault())
    }

    private var isNew: Bool { bot == nil }
    private var validationIssue: String? { BotStudioRules.validate(draft) }

    private var bottomHint: String {
        if let issue = validationIssue { return issue }
        return isNew ? "Бот появится в списке и в чатах Sandi" : "Изменения применятся сразу после сохранения"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                if isNew {
                    introNote
                }
                BotFieldsEditor(draft: $draft, mode: isNew ? .create : .edit)
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .onChange(of: draft) { _, _ in
            clearError()
        }
    }

    // MARK: Шапка

    private var topBar: some View {
        BotSheetHeader(
            title: isNew ? "Новый бот" : "Изменить бота",
            subtitle: isNew
                ? "Ручная настройка"
                : "@\(bot?.username ?? "") · \(bot?.ai == false ? "отвечает по токену" : "отвечает ИИ")",
            showsBack: true,
            onBack: onBack,
            onClose: onClose
        )
    }

    // MARK: Вводная подсказка

    private var introNote: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Sandi.accent3)
                .padding(.top, 1)
            Text("Заполните поля вручную. Если оставить список команд пустым, Sandi добавит /start и /help. Токен появится в карточке бота — по нему внешние программы смогут писать от его имени.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Sandi.accent.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Sandi.accent.opacity(0.16), lineWidth: 0.7))
    }

    // MARK: Нижняя панель

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let message = errorText {
                HStack(alignment: .center, spacing: 8) {
                    ErrorBanner(text: message)
                    GlassIconButton(systemName: "xmark", size: 34) {
                        clearError()
                    }
                    .accessibilityLabel("Скрыть ошибку")
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            Text(bottomHint)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(
                title: isNew ? "Создать бота" : "Сохранить",
                systemImage: isNew ? "plus" : "checkmark",
                enabled: validationIssue == nil && !saving,
                loading: saving
            ) {
                save()
            }
        }
        .padding(.horizontal, 14)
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
        .animation(reduceMotion ? nil : Motion.soft, value: errorText)
        .animation(reduceMotion ? nil : Motion.soft, value: validationIssue)
    }

    // MARK: Действия

    private func clearError() {
        guard errorText != nil else { return }
        withAnimation(reduceMotion ? nil : Motion.soft) { errorText = nil }
    }

    private func showError(_ message: String) {
        Haptics.error()
        withAnimation(reduceMotion ? nil : Motion.soft) { errorText = message }
    }

    private func save() {
        guard !saving else { return }
        if let issue = validationIssue {
            showError(issue)
            return
        }
        guard let token = model.token, !token.isEmpty else {
            showError("Сессия истекла — войдите снова")
            return
        }
        errorText = nil
        saving = true
        Haptics.light()
        let body = draft.payload
        let editing = bot
        Task { @MainActor in
            do {
                let saved: BotFull
                if let editing {
                    saved = try await API.request("PUT", "/bots/\(editing.id)", body: body, token: token)
                } else {
                    saved = try await API.request("POST", "/bots", body: body, token: token)
                }
                saving = false
                onSaved(saved, editing == nil)
            } catch let e as APIError {
                saving = false
                showError(e.message)
            } catch {
                saving = false
                showError("Не удалось сохранить бота. Проверьте интернет и попробуйте ещё раз.")
            }
        }
    }
}

// MARK: - Карточка бота в списке

private struct BotStudioCard: View {
    let bot: BotFull
    let isDeleting: Bool
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onCopied: () -> Void

    @State private var showToken = false

    private var isAI: Bool { bot.ai != false }

    private var commandCount: Int {
        (bot.commands ?? []).filter { !BotStudioRules.normalizedCommand($0.cmd ?? "").isEmpty }.count
    }

    private var descText: String? {
        let d = BotStudioRules.oneLine(bot.description ?? "")
        return d.isEmpty ? nil : d
    }

    private var tokenText: String? {
        let t = BotStudioRules.trimmed(bot.token ?? "")
        return t.isEmpty ? nil : t
    }

    private var avatarEmoji: String {
        let e = BotStudioRules.trimmed(bot.emoji ?? "")
        return e.isEmpty ? "🤖" : e
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            chipsRow
            if let tokenText {
                tokenSection(tokenText)
            }
            actions
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 11) {
            BotAvatarBubble(emoji: avatarEmoji, size: 50)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(bot.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    if isAI {
                        BotAIBadge()
                    }
                    Spacer(minLength: 4)
                }
                Text("@" + bot.username)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
                    .lineLimit(1)
                    .textSelection(.enabled)
                if let descText {
                    Text(descText)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var chipsRow: some View {
        HStack(spacing: 6) {
            if !isAI {
                BotMetaChip(icon: "key.fill", text: "по токену", tint: Sandi.gold)
            }
            BotMetaChip(icon: "terminal.fill", text: BotStudioRules.commandsLabel(commandCount))
            Spacer(minLength: 0)
        }
    }

    private func tokenSection(_ token: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "key.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Sandi.muted)
                Text("Токен бота")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                Spacer(minLength: 4)
                Button {
                    Haptics.light()
                    withAnimation(Motion.soft) { showToken.toggle() }
                } label: {
                    Text(showToken ? "Скрыть" : "Показать")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .padding(.horizontal, 7)
                        .frame(height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(showToken ? "Скрыть токен" : "Показать токен"))
            }
            HStack(alignment: .center, spacing: 8) {
                Text(showToken ? token : String(repeating: "•", count: 24))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(showToken ? Sandi.text.opacity(0.94) : Sandi.muted)
                    .lineLimit(showToken ? 2 : 1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(showToken ? "Токен бота" : "Токен скрыт")
                Button {
                    copyToken(token)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10, weight: .bold))
                        Text("Скопировать")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(Sandi.text)
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(Capsule().fill(Color.white.opacity(0.09)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.95))
                .accessibilityLabel("Скопировать токен")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
    }

    private func copyToken(_ token: String) {
        UIPasteboard.general.string = token
        Haptics.light()
        onCopied()
    }

    private var actions: some View {
        VStack(spacing: 7) {
            Button {
                Haptics.light()
                onOpen()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.left.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Открыть чат")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Capsule(style: .continuous).fill(Sandi.accentGradient))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle(scale: 0.97))
            .accessibilityLabel("Открыть чат с ботом @\(bot.username)")

            HStack(spacing: 7) {
                BotSmallAction(icon: "pencil", title: "Изменить") {
                    onEdit()
                }
                BotSmallAction(
                    icon: "trash.fill",
                    title: "Удалить",
                    tint: Sandi.danger,
                    fill: Sandi.danger.opacity(0.14),
                    stroke: Sandi.danger.opacity(0.30),
                    loading: isDeleting
                ) {
                    onDelete()
                }
            }
        }
    }
}

// MARK: - BotStudioView

/// Лист «Мои боты / редактор».
///
/// Использование:
/// ```swift
/// .sheet(isPresented: $showBotStudio) {
///     BotStudioView().environmentObject(model)
/// }
/// ```
/// Внутри — список ботов (`GET /bots`), ИИ-мастер (`/bots/ai/plan` + `/bots/ai/create`),
/// ручная форма (`POST /bots`), редактирование (`PUT /bots/{id}`), удаление (`DELETE /bots/{id}`).
/// «Открыть чат» закрывает лист и через 0.35 c пушит `ChatTarget(kind: .dm(username), subtitle: "бот")`.
struct BotStudioView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Страница и список
    @State private var page: BotStudioPage = .list
    @State private var bots: [BotFull] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var editingBot: BotFull?

    // Удаление
    @State private var deletingID: Int64?
    @State private var botToDelete: BotFull?
    @State private var showDeleteConfirm = false

    // ИИ-мастер
    @State private var idea = ""
    @State private var aiTitle = ""
    @State private var aiUsername = ""
    @State private var aiEmoji = ""
    @State private var planDraft = BotDraft()
    @State private var hasPlan = false
    @State private var planBusy = false
    @State private var quickBusy = false
    @State private var createBusy = false
    @State private var planError: String?
    @State private var planVersion = 0
    @State private var planGeneration = 0

    // Тост поверх листа (корневой ToastOverlay из ShellView лежит под шторкой)
    @State private var localToast: ToastMessage?
    @State private var toastTask: Task<Void, Never>?

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()
            pageContent
        }
        .overlay(alignment: .top) {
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
            await initialLoad()
        }
        .onDisappear {
            toastTask?.cancel()
        }
        .alert("Удалить бота?", isPresented: $showDeleteConfirm, presenting: botToDelete) { bot in
            Button("Удалить", role: .destructive) {
                deleteBot(bot)
            }
            Button("Отмена", role: .cancel) {}
        } message: { bot in
            Text("Бот @\(bot.username) и вся его переписка с ним будут удалены. Это действие нельзя отменить.")
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .list:
            listPage
        case .ai:
            aiPage
        case .manual:
            BotFormView(
                bot: nil,
                onBack: { backToList() },
                onClose: { closeStudio() },
                onSaved: { saved, created in handleSaved(saved, created: created) }
            )
            .id("bot-form-new")
        case .edit:
            if let bot = editingBot {
                BotFormView(
                    bot: bot,
                    onBack: { backToList() },
                    onClose: { closeStudio() },
                    onSaved: { saved, created in handleSaved(saved, created: created) }
                )
                .id("bot-form-edit-\(bot.id)")
            } else {
                listPage
            }
        }
    }

    // MARK: - Страница списка

    private var listPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                aiHeroCard

                if let message = loadError, !bots.isEmpty {
                    HStack(alignment: .center, spacing: 8) {
                        ErrorBanner(text: message)
                        GlassIconButton(systemName: "arrow.clockwise", size: 34) {
                            retryLoad()
                        }
                        .accessibilityLabel("Повторить загрузку")
                    }
                }

                listSection

                Text("Токен — «пароль» бота для внешних программ (POST /bot/send). Никому его не показывайте.")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await reload(showSpinner: false)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            BotSheetHeader(
                title: "Мои боты",
                subtitle: "ИИ-боты, команды и токены",
                showsBack: false,
                onBack: { backToList() },
                onClose: { closeStudio() }
            )
        }
    }

    private var aiHeroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle().fill(Sandi.accent.opacity(0.18)).frame(width: 38, height: 38)
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Sandi.accent3)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Создать бота с ИИ")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text("Опишите идею — Sandi придумает имя, команды, приветствие и характер.")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            PrimaryButton(title: "Создать с ИИ", systemImage: "sparkles") {
                startAIFlow()
            }
            SoftButton(title: "Создать вручную", systemImage: "square.and.pencil") {
                startManual()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
    }

    @ViewBuilder
    private var listSection: some View {
        if loading && bots.isEmpty {
            loadingCard
        } else if let message = loadError, bots.isEmpty {
            loadErrorCard(message)
        } else if bots.isEmpty {
            emptyCard
        } else {
            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(
                    title: "Ваши боты",
                    subtitle: "\(bots.count) \(BotStudioRules.botsWord(bots.count)) · нажмите на карточку, чтобы открыть чат"
                )
                .padding(.horizontal, 2)
                .padding(.top, 2)

                ForEach(bots) { bot in
                    BotStudioCard(
                        bot: bot,
                        isDeleting: deletingID == bot.id,
                        onOpen: { openChatFromStudio(bot) },
                        onEdit: { startEdit(bot) },
                        onDelete: {
                            guard deletingID == nil else { return }
                            botToDelete = bot
                            showDeleteConfirm = true
                        },
                        onCopied: {
                            notify("Токен скопирован", icon: "doc.on.doc", color: Sandi.accent3)
                        }
                    )
                }
            }
        }
    }

    private var loadingCard: some View {
        VStack(spacing: 11) {
            ProgressView()
                .tint(Sandi.accent)
            Text("Загружаем ботов…")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .sandiGlassCard(radius: 24)
    }

    private func loadErrorCard(_ message: String) -> some View {
        VStack(spacing: 11) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Sandi.muted.opacity(0.8))
            Text("Не удалось загрузить ботов")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                retryLoad()
            }
            .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 24)
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.14)).frame(width: 58, height: 58)
                Image(systemName: "cpu")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
            }
            Text("Пока нет ботов")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Создайте первого ИИ-бота — он появится здесь и в чатах Sandi.")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 14)
        .sandiGlassCard(radius: 24)
    }

    // MARK: - Страница ИИ-мастера

    private var aiPage: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    aiIdeaCard
                    aiHintsCard
                    if hasPlan {
                        BotPlanCard(draft: $planDraft)
                            .id("bot-plan-anchor")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: planVersion) { _, _ in
                guard hasPlan else { return }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 280_000_000)
                    withAnimation(Motion.soft) {
                        proxy.scrollTo("bot-plan-anchor", anchor: .top)
                    }
                }
            }
            .onChange(of: planDraft) { _, _ in clearPlanError() }
            .onChange(of: idea) { _, _ in clearPlanError() }
            .onChange(of: aiTitle) { _, _ in clearPlanError() }
            .onChange(of: aiUsername) { _, _ in clearPlanError() }
            .onChange(of: aiEmoji) { _, _ in clearPlanError() }
            .safeAreaInset(edge: .top, spacing: 0) {
                BotSheetHeader(
                    title: "Создать с ИИ",
                    subtitle: "Опишите идею — Sandi придумает бота",
                    showsBack: true,
                    onBack: { backToList() },
                    onClose: { closeStudio() }
                )
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                aiBottomBar
            }
        }
    }

    private var aiIdeaCard: some View {
        BotSectionCard(
            icon: "sparkles",
            title: "Опишите бота",
            subtitle: "Для чего он, что умеет, какие команды — от \(BotStudioRules.ideaMin) до \(BotStudioRules.ideaMax) символов",
            tint: Sandi.accent3
        ) {
            BotStudioField(
                icon: "text.alignleft",
                placeholder: "Например: помощник по учёбе — объясняет темы простыми словами, составляет план подготовки и помогает с домашними заданиями…",
                text: $idea,
                multiline: true,
                lineLimit: 4...8
            )
            BotStudioFieldMeta(
                hint: ideaMetaHint,
                counter: "\(aiIdeaText.count)/\(BotStudioRules.ideaMax)",
                isError: !aiIdeaText.isEmpty && (aiIdeaText.count < BotStudioRules.ideaMin || aiIdeaText.count > BotStudioRules.ideaMax)
            )
        }
    }

    private var aiHintsCard: some View {
        BotSectionCard(
            icon: "slider.horizontal.3",
            title: "Пожелания для ИИ",
            subtitle: "Необязательно — учтём при генерации плана",
            tint: Sandi.accent2
        ) {
            BotStudioField(icon: "textformat", placeholder: "Название (необязательно)", text: $aiTitle)
            BotStudioFieldMeta(
                hint: aiTitleIssue ?? "Если пусто — ИИ придумает название",
                counter: "\(BotStudioRules.oneLine(aiTitle).count)/\(BotStudioRules.aiTitleMax)",
                isError: aiTitleIssue != nil
            )
            BotStudioField(
                icon: "at",
                placeholder: "username (необязательно)",
                text: $aiUsername,
                prefix: "@",
                capitalization: .never,
                autocorrect: false
            )
            BotStudioFieldMeta(
                hint: aiUsernameIssue ?? "Если пусто — ИИ придумает свободный @username",
                counter: "\(BotStudioRules.normalizedUsername(aiUsername).count)/\(BotStudioRules.usernameMax)",
                isError: aiUsernameIssue != nil
            )
            BotStudioField(icon: "face.smiling", placeholder: "🤖 (необязательно)", text: $aiEmoji)
            BotStudioFieldMeta(
                hint: aiEmojiIssue ?? "Если пусто — ИИ подберёт эмодзи",
                counter: "\(BotStudioRules.trimmed(aiEmoji).count)/\(BotStudioRules.emojiMax)",
                isError: aiEmojiIssue != nil
            )
        }
    }

    private var aiBottomBar: some View {
        VStack(spacing: 8) {
            if let message = planError {
                HStack(alignment: .center, spacing: 8) {
                    ErrorBanner(text: message)
                    GlassIconButton(systemName: "xmark", size: 34) {
                        clearPlanError()
                    }
                    .accessibilityLabel("Скрыть ошибку")
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            Text(aiBottomHint)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)

            if hasPlan {
                PrimaryButton(
                    title: "Создать бота",
                    systemImage: "checkmark",
                    enabled: planValidationIssue == nil && !planBusy && !createBusy && !quickBusy,
                    loading: createBusy
                ) {
                    createFromPlan()
                }
                SoftButton(
                    title: planBusy ? "Придумываю…" : "Придумать другой план",
                    systemImage: "arrow.triangle.2.circlepath"
                ) {
                    regeneratePlan()
                }
                .disabled(planBusy || createBusy || quickBusy || aiIdeaIssue != nil)
                .opacity((planBusy || createBusy || quickBusy || aiIdeaIssue != nil) ? 0.55 : 1)
            } else {
                PrimaryButton(
                    title: planBusy ? "ИИ придумывает…" : "Придумать план",
                    systemImage: "sparkles",
                    enabled: aiIdeaIssue == nil && !planBusy && !quickBusy && !createBusy,
                    loading: planBusy
                ) {
                    generatePlan()
                }
                SoftButton(
                    title: quickBusy ? "Создаю…" : "Создать сразу с ИИ",
                    systemImage: "bolt.fill"
                ) {
                    quickCreateWithAI()
                }
                .disabled(planBusy || quickBusy || createBusy || aiIdeaIssue != nil)
                .opacity((planBusy || quickBusy || createBusy || aiIdeaIssue != nil) ? 0.55 : 1)
            }
        }
        .padding(.horizontal, 14)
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
        .animation(reduceMotion ? nil : Motion.soft, value: planError)
        .animation(reduceMotion ? nil : Motion.soft, value: hasPlan)
    }

    // MARK: - Тексты и проверки ИИ-мастера

    private var aiIdeaText: String { BotStudioRules.trimmed(idea) }

    private var aiTitleIssue: String? {
        BotStudioRules.oneLine(aiTitle).count > BotStudioRules.aiTitleMax
            ? "Название для ИИ — не больше \(BotStudioRules.aiTitleMax) символов"
            : nil
    }

    private var aiUsernameIssue: String? {
        let u = BotStudioRules.normalizedUsername(aiUsername)
        if u.isEmpty { return nil }
        return BotStudioRules.usernameValid(u)
            ? nil
            : "3–20 символов: латиница, цифры и _; первая — буква"
    }

    private var aiEmojiIssue: String? {
        BotStudioRules.trimmed(aiEmoji).count > BotStudioRules.emojiMax
            ? "Эмодзи — не больше \(BotStudioRules.emojiMax) символов"
            : nil
    }

    /// Первая причина, по которой нельзя запускать ИИ (идея/подсказки).
    private var aiIdeaIssue: String? {
        if aiIdeaText.isEmpty { return "Опишите идею бота — хотя бы \(BotStudioRules.ideaMin) символов" }
        if aiIdeaText.count < BotStudioRules.ideaMin { return "Опишите идею подробнее — хотя бы \(BotStudioRules.ideaMin) символов" }
        if aiIdeaText.count > BotStudioRules.ideaMax { return "Идея — не больше \(BotStudioRules.ideaMax) символов" }
        if let issue = aiTitleIssue { return issue }
        if let issue = aiUsernameIssue { return issue }
        if let issue = aiEmojiIssue { return issue }
        return nil
    }

    private var ideaMetaHint: String {
        if aiIdeaText.isEmpty { return "Опишите, для чего бот и что он умеет" }
        if aiIdeaText.count < BotStudioRules.ideaMin { return "Слишком коротко — хотя бы \(BotStudioRules.ideaMin) символов" }
        if aiIdeaText.count > BotStudioRules.ideaMax { return "Идея — не больше \(BotStudioRules.ideaMax) символов" }
        return "Чем подробнее идея, тем точнее бот"
    }

    private var planValidationIssue: String? { BotStudioRules.validate(planDraft) }

    private var aiBottomHint: String {
        if planBusy { return "ИИ придумывает бота… обычно это 10–25 секунд" }
        if quickBusy { return "ИИ создаёт бота… обычно это 10–25 секунд" }
        if createBusy { return "Создаём бота…" }
        if hasPlan {
            if let issue = planValidationIssue { return issue }
            if let issue = aiIdeaIssue { return "Для нового плана: " + issue }
            return "Бот создастся по полям плана — их можно поправить выше"
        }
        if let issue = aiIdeaIssue { return issue }
        return "«Придумать план» покажет черновик для правки. «Создать сразу» — без предпросмотра."
    }

    // MARK: - Загрузка списка

    private func initialLoad() async {
        if bots.isEmpty, !model.bots.isEmpty { bots = model.bots }
        await reload(showSpinner: bots.isEmpty)
    }

    private func retryLoad() {
        Task { @MainActor in
            await reload(showSpinner: bots.isEmpty)
        }
    }

    private func reload(showSpinner: Bool) async {
        guard let token = model.token, !token.isEmpty else {
            loading = false
            loadError = "Нужно войти в аккаунт Sandi"
            return
        }
        if showSpinner { loading = true }
        loadError = nil
        defer { loading = false }
        do {
            let list: [BotFull] = try await API.request("GET", "/bots", token: token)
            bots = list
            model.bots = list
        } catch let e as APIError {
            if Task.isCancelled { return }
            loadError = e.message
        } catch {
            if Task.isCancelled { return }
            loadError = "Не удалось загрузить ботов. Проверьте интернет и попробуйте ещё раз."
        }
    }

    // MARK: - Переходы

    private func closeStudio() {
        dismiss()
    }

    private func backToList() {
        planGeneration += 1
        editingBot = nil
        planError = nil
        page = .list
    }

    private func startAIFlow() {
        planGeneration += 1
        idea = ""
        aiTitle = ""
        aiUsername = ""
        aiEmoji = ""
        planDraft = BotDraft()
        hasPlan = false
        planBusy = false
        quickBusy = false
        createBusy = false
        planError = nil
        planVersion = 0
        page = .ai
    }

    private func startManual() {
        editingBot = nil
        page = .manual
    }

    private func startEdit(_ bot: BotFull) {
        guard deletingID == nil else { return }
        editingBot = bot
        page = .edit
    }

    private func openChatFromStudio(_ bot: BotFull) {
        guard deletingID == nil else { return }
        Haptics.light()
        // Если этот чат уже открыт под листом (студия из меню чата) — не кладём второй такой же.
        if chatIsOpen(with: bot.username) {
            dismiss()
            return
        }
        let m = model
        let target = ChatTarget(kind: .dm(bot.username), title: bot.title, subtitle: "бот")
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            MainActor.assumeIsolated {
                m.openChat(target)
            }
        }
    }

    // MARK: - Тост и синхронизация списка

    private func notify(_ text: String, icon: String = "checkmark.circle.fill", color: Color = Sandi.success) {
        model.showToast(text, icon: icon, color: color)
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

    private func merging(_ bot: BotFull, into list: [BotFull]) -> [BotFull] {
        if let idx = list.firstIndex(where: { $0.id == bot.id }) {
            var copy = list
            copy[idx] = bot
            return copy
        }
        return list + [bot]
    }

    /// После создания/сохранения: сразу обновляем локальный список и `model.bots`,
    /// затем перечитываем `/bots`, чтобы подтянуть серверную нормализацию полей.
    private func handleSaved(_ saved: BotFull, created: Bool) {
        let previous = editingBot
        let merged = merging(saved, into: bots)
        bots = merged
        model.bots = merged
        editingBot = nil
        // Если пользователь уже ушёл с формы (назад/в ИИ), не дёргаем его текущий экран.
        if page == .manual || page == .edit { page = .list }
        Haptics.success()
        notify(
            created ? "Бот @\(saved.username) создан" : "Бот @\(saved.username) сохранён",
            icon: created ? "sparkles" : "checkmark.circle.fill",
            color: Sandi.success
        )
        // Если у бота сменили @username, а его чат открыт под листом, обновляем адрес чата:
        // иначе ChatScreen остался бы со старым username и получал 404 при загрузке сообщений.
        // Делаем это сразу (до перечитывания /bots), чтобы не было окна, в котором чат ещё старый.
        if !created, let old = previous, old.username.caseInsensitiveCompare(saved.username) != .orderedSame,
           chatIsOpen(with: old.username) {
            let m = model
            let oldName = old.username
            let newTarget = ChatTarget(kind: .dm(saved.username), title: saved.title, subtitle: "бот")
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                MainActor.assumeIsolated {
                    guard let last = m.path.last, case .chat(let current, _) = last,
                          let dm = current.dmUsername,
                          dm.caseInsensitiveCompare(oldName) == .orderedSame else { return }
                    m.path[m.path.count - 1] = .chat(newTarget, zoom: false)
                }
            }
        }
        Task { @MainActor in
            await model.loadBots()
            bots = model.bots
        }
    }

    /// Открыт ли сейчас чат именно с этим @username (верх стека навигации).
    private func chatIsOpen(with username: String) -> Bool {
        guard let last = model.path.last, case .chat(let target, _) = last, let dm = target.dmUsername else { return false }
        return dm.caseInsensitiveCompare(username) == .orderedSame
    }

    private func handleCreated(_ created: BotFull, message: String, icon: String) {
        let merged = merging(created, into: bots)
        bots = merged
        model.bots = merged
        // Если пользователь уже ушёл с ИИ-мастера (назад, форма, список) — только обновляем
        // список и показываем тост, не переключая его текущий экран.
        if page == .ai {
            hasPlan = false
            planDraft = BotDraft()
            planError = nil
            page = .list
        }
        Haptics.success()
        notify(message, icon: icon, color: Sandi.success)
        Task { @MainActor in
            await model.loadBots()
            bots = model.bots
        }
    }

    // MARK: - Удаление

    private func deleteBot(_ bot: BotFull) {
        guard deletingID == nil else { return }
        botToDelete = nil
        guard let token = model.token, !token.isEmpty else {
            Haptics.error()
            notify("Сессия истекла — войдите снова", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            return
        }
        deletingID = bot.id
        Task { @MainActor in
            do {
                try await API.requestVoid("DELETE", "/bots/\(bot.id)", token: token)
                deletingID = nil
                let remaining = bots.filter { $0.id != bot.id }
                bots = remaining
                model.bots = remaining
                // Если чат удалённого бота открыт под листом — закрываем лист и убираем этот чат
                // из стека (сервер уже удалил и аккаунт бота, и переписку).
                let chatOpen = chatIsOpen(with: bot.username)
                Haptics.success()
                notify("Бот @\(bot.username) удалён", icon: "trash.fill", color: Sandi.success)
                if chatOpen {
                    let m = model
                    let deletedName = bot.username
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        MainActor.assumeIsolated {
                            if let last = m.path.last, case .chat(let current, _) = last,
                               let dm = current.dmUsername,
                               dm.caseInsensitiveCompare(deletedName) == .orderedSame {
                                m.pop()
                            }
                        }
                    }
                }
                await model.loadBots()
                bots = model.bots
            } catch let e as APIError {
                deletingID = nil
                Haptics.error()
                notify(e.message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            } catch {
                deletingID = nil
                Haptics.error()
                notify("Не удалось удалить бота. Попробуйте ещё раз.", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            }
        }
    }

    // MARK: - ИИ: план, создание, быстрый путь

    /// Тело `/bots/ai/plan` и `/bots/ai/create`: `{idea, username?, title?, emoji?}` (+ `current` для переделки).
    private func aiRequestBody(includeCurrent: Bool) -> [String: Any] {
        var body: [String: Any] = ["idea": aiIdeaText]
        let title = BotStudioRules.oneLine(aiTitle)
        if !title.isEmpty { body["title"] = title }
        var username = BotStudioRules.normalizedUsername(aiUsername)
        if username.isEmpty, includeCurrent {
            let currentName = BotStudioRules.normalizedUsername(planDraft.username)
            if BotStudioRules.usernameValid(currentName) { username = currentName }
        }
        if !username.isEmpty { body["username"] = username }
        let emoji = BotStudioRules.trimmed(aiEmoji)
        if !emoji.isEmpty { body["emoji"] = emoji }
        if includeCurrent {
            body["current"] = planDraft.currentPayload
        }
        return body
    }

    private func generatePlan() {
        requestPlan(reset: true)
    }

    private func regeneratePlan() {
        requestPlan(reset: false)
    }

    private func requestPlan(reset: Bool) {
        guard !planBusy, !quickBusy, !createBusy else { return }
        if let issue = aiIdeaIssue {
            Haptics.error()
            withAnimation(Motion.soft) { planError = issue }
            return
        }
        guard let token = model.token, !token.isEmpty else {
            Haptics.error()
            withAnimation(Motion.soft) { planError = "Сессия истекла — войдите снова" }
            return
        }
        planError = nil
        planBusy = true
        Haptics.light()
        planGeneration += 1
        let generation = planGeneration
        let includeCurrent = !reset && hasPlan
        let body = aiRequestBody(includeCurrent: includeCurrent)
        let fallbackTitle = BotStudioRules.oneLine(aiTitle)
        let fallbackUsername = BotStudioRules.normalizedUsername(aiUsername)
        let fallbackEmoji = BotStudioRules.trimmed(aiEmoji)
        let previous = planDraft

        Task { @MainActor in
            do {
                let plan: BotPlan = try await API.request("POST", "/bots/ai/plan", body: body, token: token)
                guard generation == planGeneration else { return }
                planBusy = false

                var next = BotDraft()
                let title = BotStudioRules.oneLine(plan.title ?? "")
                if !title.isEmpty {
                    next.title = title
                } else if !fallbackTitle.isEmpty {
                    next.title = fallbackTitle
                } else {
                    next.title = previous.title
                }
                let username = BotStudioRules.normalizedUsername(plan.username ?? "")
                if !username.isEmpty {
                    next.username = username
                } else if !fallbackUsername.isEmpty {
                    next.username = fallbackUsername
                } else {
                    next.username = previous.username
                }
                let emoji = BotStudioRules.trimmed(plan.emoji ?? "")
                if !emoji.isEmpty {
                    next.emoji = emoji
                } else if !fallbackEmoji.isEmpty {
                    next.emoji = fallbackEmoji
                } else if !previous.emoji.isEmpty {
                    next.emoji = previous.emoji
                } else {
                    next.emoji = "🤖"
                }
                next.description = BotStudioRules.oneLine(plan.description ?? "")
                next.commands = (plan.commands ?? []).compactMap { item in
                    let cmd = BotStudioRules.normalizedCommand(item.cmd ?? "")
                    guard !cmd.isEmpty else { return nil }
                    return BotCommandDraft(cmd: cmd, desc: BotStudioRules.oneLine(item.desc ?? ""))
                }
                if next.commands.isEmpty { next.commands = BotDraft.defaultCommands() }
                next.welcome = plan.welcome ?? ""
                next.prompt = plan.prompt ?? ""
                next.ai = true

                planDraft = next
                hasPlan = true
                planVersion += 1
                Haptics.success()
            } catch let e as APIError {
                guard generation == planGeneration else { return }
                planBusy = false
                Haptics.error()
                withAnimation(Motion.soft) { planError = e.message }
            } catch {
                guard generation == planGeneration else { return }
                planBusy = false
                Haptics.error()
                withAnimation(Motion.soft) { planError = "ИИ не смог придумать план. Попробуйте ещё раз." }
            }
        }
    }

    /// Создание ровно по полям плана (включая правки) — `POST /bots` с `ai: true`.
    private func createFromPlan() {
        guard !createBusy, !planBusy, !quickBusy else { return }
        if let issue = planValidationIssue {
            Haptics.error()
            withAnimation(Motion.soft) { planError = issue }
            return
        }
        guard let token = model.token, !token.isEmpty else {
            Haptics.error()
            withAnimation(Motion.soft) { planError = "Сессия истекла — войдите снова" }
            return
        }
        planError = nil
        createBusy = true
        Haptics.light()
        let body = planDraft.payload
        Task { @MainActor in
            do {
                let created: BotFull = try await API.request("POST", "/bots", body: body, token: token)
                createBusy = false
                handleCreated(created, message: "Бот @\(created.username) создан", icon: "sparkles")
            } catch let e as APIError {
                createBusy = false
                Haptics.error()
                withAnimation(Motion.soft) { planError = e.message }
            } catch {
                createBusy = false
                Haptics.error()
                withAnimation(Motion.soft) { planError = "Не удалось создать бота. Попробуйте ещё раз." }
            }
        }
    }

    /// Быстрый путь: `POST /bots/ai/create` — ИИ сам собирает и создаёт бота по идее (без плана).
    private func quickCreateWithAI() {
        guard !quickBusy, !planBusy, !createBusy else { return }
        if let issue = aiIdeaIssue {
            Haptics.error()
            withAnimation(Motion.soft) { planError = issue }
            return
        }
        guard let token = model.token, !token.isEmpty else {
            Haptics.error()
            withAnimation(Motion.soft) { planError = "Сессия истекла — войдите снова" }
            return
        }
        planError = nil
        quickBusy = true
        Haptics.light()
        let body = aiRequestBody(includeCurrent: false)
        Task { @MainActor in
            do {
                let created: BotFull = try await API.request("POST", "/bots/ai/create", body: body, token: token)
                quickBusy = false
                handleCreated(created, message: "Бот @\(created.username) создан", icon: "sparkles")
            } catch let e as APIError {
                quickBusy = false
                Haptics.error()
                withAnimation(Motion.soft) { planError = e.message }
            } catch {
                quickBusy = false
                Haptics.error()
                withAnimation(Motion.soft) { planError = "Не удалось создать бота. Попробуйте ещё раз." }
            }
        }
    }

    private func clearPlanError() {
        guard planError != nil else { return }
        withAnimation(Motion.soft) { planError = nil }
    }
}

// MARK: - BotCommandsSheet

/// Лист команд бота в чате: `GET /bots/user/{username}` → описание, приветствие и команды.
///
/// Использование в `ChatScreenView` (для личного чата с ботом, `target.subtitle == "бот"`):
/// ```swift
/// BotCommandsSheet(username: target.dmUsername ?? "", title: target.title) { command in
///     text = command      // например, "/start"
///     sendText()          // существующая отправка ChatScreenView
/// }
/// .environmentObject(model)
/// ```
/// `onSend` вызывается перед закрытием листа (лист сам делает `dismiss()`).
/// Если `onSend` не передан, лист сам отправит команду через `model.sendText` (`POST /messages`)
/// и закроется после успеха; ошибка покажется тостом внутри листа.
struct BotCommandsSheet: View {
    let username: String
    let title: String
    let onSend: ((String) -> Void)?

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var bot: BotPublic?
    @State private var loading = true
    @State private var loadError: String?
    @State private var sending = false
    @State private var localToast: ToastMessage?
    @State private var toastTask: Task<Void, Never>?

    init(username: String, title: String, onSend: ((String) -> Void)? = nil) {
        self.username = username
        self.title = title
        self.onSend = onSend
    }

    // MARK: Производные значения

    private var cleanUsername: String { BotStudioRules.normalizedUsername(username) }

    private var displayTitle: String {
        let t = BotStudioRules.trimmed(bot?.title ?? title)
        return t.isEmpty ? "@" + cleanUsername : t
    }

    private var displayEmoji: String {
        let e = BotStudioRules.trimmed(bot?.emoji ?? "")
        return e.isEmpty ? "🤖" : e
    }

    private var descriptionText: String? {
        let d = BotStudioRules.oneLine(bot?.description ?? "")
        return d.isEmpty ? nil : d
    }

    private var welcomeText: String? {
        let w = BotStudioRules.trimmed(bot?.welcome ?? "")
        return w.isEmpty ? nil : w
    }

    private var commands: [BotCmd] {
        (bot?.commands ?? []).filter { !BotStudioRules.normalizedCommand($0.cmd ?? "").isEmpty }
    }

    // MARK: Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if loading && bot == nil {
                        loadingCard
                    } else if let loadError, bot == nil {
                        loadErrorCard(loadError)
                    } else {
                        loadedContent
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await load(showSpinner: false)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                BotSheetHeader(
                    title: "Команды бота",
                    subtitle: "@" + cleanUsername,
                    onClose: { closeSheet() }
                )
            }
        }
        .overlay(alignment: .top) {
            ToastOverlay(toast: localToast)
                .padding(.top, 6)
                .animation(Motion.appear, value: localToast)
                .allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task {
            await load()
        }
        .onDisappear {
            toastTask?.cancel()
        }
    }

    @ViewBuilder
    private var loadedContent: some View {
        heroCard
        if let welcomeText {
            welcomeCard(welcomeText)
        }
        commandsSection
        Text("Команда отправится в чат с ботом. /start покажет приветствие, /help — список команд.")
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(Sandi.faint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 2)
    }

    private var heroCard: some View {
        HStack(alignment: .top, spacing: 11) {
            BotAvatarBubble(emoji: displayEmoji, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(displayTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    BotMetaChip(icon: "cpu", text: "бот")
                    Spacer(minLength: 0)
                }
                Text("@" + cleanUsername)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
                    .lineLimit(1)
                if let descriptionText {
                    Text(descriptionText)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !commands.isEmpty {
                    BotMetaChip(icon: "terminal.fill", text: BotStudioRules.commandsLabel(commands.count))
                        .padding(.top, 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 24)
    }

    private func welcomeCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(Sandi.accent2.opacity(0.18)).frame(width: 30, height: 30)
                    Image(systemName: "hand.wave.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Sandi.accent2)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Приветствие")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text("Ответ на /start")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                }
                Spacer(minLength: 0)
            }
            Text(text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            SoftButton(title: "Отправить /start", systemImage: "paperplane.fill") {
                send("/start")
            }
            .disabled(sending)
            .opacity(sending ? 0.55 : 1)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 22)
    }

    private var commandsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Команды")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                if !commands.isEmpty {
                    Text("\(commands.count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Sandi.accent3.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.24), lineWidth: 0.6))
                }
                Spacer(minLength: 0)
                if !commands.isEmpty {
                    Text("нажмите, чтобы отправить")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            if commands.isEmpty {
                emptyCommandsCard
            } else {
                VStack(spacing: 7) {
                    ForEach(Array(commands.enumerated()), id: \.offset) { pair in
                        commandRow(pair.element)
                    }
                }
            }
        }
    }

    private var emptyCommandsCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "terminal")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Sandi.muted.opacity(0.8))
            Text("Команд пока нет")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Просто напишите боту сообщение — он ответит.")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 12)
        .sandiGlassCard(radius: 22)
    }

    private func commandRow(_ item: BotCmd) -> some View {
        let name = BotStudioRules.normalizedCommand(item.cmd ?? "")
        let desc = BotStudioRules.oneLine(item.desc ?? "")
        return Button {
            send("/" + name)
        } label: {
            HStack(spacing: 10) {
                Text("/" + name)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Sandi.accent3)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Sandi.accent3.opacity(0.12)))
                    .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.22), lineWidth: 0.6))
                    .layoutPriority(1)
                Text(desc.isEmpty ? "Команда /" + name : desc)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Sandi.accent3.opacity(0.9))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Color.white.opacity(0.055)))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .disabled(sending)
        .opacity(sending ? 0.55 : 1)
        .accessibilityLabel("Отправить команду /" + name)
    }

    private var loadingCard: some View {
        VStack(spacing: 11) {
            ProgressView()
                .tint(Sandi.accent)
            Text("Загружаем команды…")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 38)
        .sandiGlassCard(radius: 24)
    }

    private func loadErrorCard(_ message: String) -> some View {
        VStack(spacing: 11) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Sandi.muted.opacity(0.8))
            Text("Не удалось загрузить команды")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            ErrorBanner(text: message)
            SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                Task { @MainActor in
                    await load(showSpinner: true)
                }
            }
            .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .sandiGlassCard(radius: 24)
    }

    // MARK: - Загрузка

    private func load(showSpinner: Bool = true) async {
        let name = cleanUsername
        guard !name.isEmpty else {
            loading = false
            loadError = "Не указан @username бота"
            return
        }
        guard let token = model.token, !token.isEmpty else {
            loading = false
            loadError = "Нужно войти в аккаунт Sandi"
            return
        }
        if showSpinner && bot == nil { loading = true }
        loadError = nil
        defer { loading = false }
        do {
            let info: BotPublic = try await API.request("GET", "/bots/user/" + API.pathEncoded(name), token: token)
            bot = info
        } catch let e as APIError {
            if Task.isCancelled { return }
            loadError = e.status == 404
                ? "Бот не найден — возможно, он удалён или сменил @username"
                : e.message
        } catch {
            if Task.isCancelled { return }
            loadError = "Не удалось загрузить команды бота. Проверьте интернет и попробуйте ещё раз."
        }
    }

    // MARK: - Отправка команды

    private func closeSheet() {
        dismiss()
    }

    private func send(_ raw: String) {
        guard !sending else { return }
        let name = cleanUsername
        guard !name.isEmpty else { return }
        let text = raw.hasPrefix("/") ? raw : "/" + raw

        // Основной путь: родитель (ChatScreenView) сам отправит команду своим sendCommand()
        // (там свой haptic) и сразу добавит сообщение в ленту. Лист только закрывается.
        if let onSend {
            Haptics.light()
            onSend(text)
            dismiss()
            return
        }

        // Запасной путь: отправить самим через POST /messages (model.sendText).
        guard model.token?.isEmpty == false else {
            Haptics.error()
            showToast("Нужно войти в аккаунт Sandi", error: true)
            return
        }
        Haptics.medium()
        sending = true
        Task { @MainActor in
            do {
                let target = ChatTarget(kind: .dm(name), title: displayTitle, subtitle: "бот")
                _ = try await model.sendText(text, to: target)
                sending = false
                Haptics.success()
                dismiss()
            } catch let e as APIError {
                sending = false
                Haptics.error()
                showToast(e.message, error: true)
            } catch {
                sending = false
                Haptics.error()
                showToast("Не удалось отправить команду. Попробуйте ещё раз.", error: true)
            }
        }
    }

    private func showToast(_ text: String, error: Bool) {
        toastTask?.cancel()
        withAnimation(Motion.appear) {
            localToast = ToastMessage(
                text: text,
                icon: error ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                color: error ? Sandi.danger : Sandi.success
            )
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
