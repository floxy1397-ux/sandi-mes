import Foundation
import SwiftUI
import UIKit
import Speech
import AVFoundation

// MARK: - Набор голосом (нативный: Speech + AVAudioEngine)

/// Лист «Набор голосом»: русская речь → редактируемый текст → `onText` в композер.
///
/// Единственный публичный (internal) тип файла — `DictationSheet`.
/// Всё остальное (`DictationEngine`, `DictationSnapshot`, `DictationMicButton`,
/// `DictationWaveform`, `DictationLevelMeter`, `DictationLimits`, `DictationCopy`) — private.
///
/// Использование (из `ChatScreenView`):
/// ```swift
/// DictationSheet { text in
///     let addition = text.trimmingCharacters(in: .whitespacesAndNewlines)
///     guard !addition.isEmpty else { return }
///     self.text = self.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
///         ? addition
///         : self.text + " " + addition
/// }
/// ```
///
/// Требования к приложению:
/// - `NSSpeechRecognitionUsageDescription` в `Info.plist` (иначе запрос разрешения падает);
/// - `NSMicrophoneUsageDescription` в `Info.plist` (уже есть);
/// - `import Speech` + линковка Speech (обычно достаточно автолинковки Swift; надёжнее добавить
///   `-framework Speech` в `ios/build.sh`).
///
/// `@EnvironmentObject` не требуется: лист самодостаточен и отдаёт текст через `onText`.
/// Авто-старт: если оба разрешения (речь и микрофон) уже выданы — набор начинается сам через
/// ~0,35 с после появления листа. Иначе показывается кнопка «Начать говорить», чтобы
/// пользователь сам контролировал момент запроса разрешений.
struct DictationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let onText: (String) -> Void

    @State private var engine = DictationEngine()
    @State private var transcript = ""
    @State private var isRecording = false
    @State private var isStarting = false
    @State private var isFinalizing = false
    @State private var isFinal = false
    @State private var errorTitle: String?
    @State private var errorText: String?
    @State private var needsSettings = false
    @State private var didOpenSettings = false
    @State private var levels: [CGFloat] = Array(repeating: 0.06, count: 16)
    @FocusState private var editorFocused: Bool

    init(onText: @escaping (String) -> Void) {
        self.onText = onText
    }

    // MARK: - Вычисляемые значения

    private var trimmedTranscript: String {
        transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canInsert: Bool {
        !trimmedTranscript.isEmpty
    }

    private var isEditorLocked: Bool {
        isStarting || isRecording || isFinalizing
    }

    private var isAtLimit: Bool {
        transcript.count >= DictationLimits.maxCharacters
    }

    private var counterText: String {
        "\(transcript.count) / \(DictationLimits.maxCharacters)"
    }

    private var statusText: String {
        if isStarting {
            return "Подготовка микрофона…"
        }
        if isRecording {
            if isAtLimit {
                return "Достигнут лимит 4 000 знаков — нажмите «Остановить»"
            }
            return "Слушаю… Говорите — текст появится здесь"
        }
        if isFinalizing {
            return "Завершаем распознавание…"
        }
        if isFinal {
            return trimmedTranscript.isEmpty ? DictationCopy.noSpeech : "Готово — проверьте текст и вставьте в сообщение"
        }
        if !trimmedTranscript.isEmpty {
            return "Нажмите на микрофон, чтобы добавить ещё"
        }
        return "Нажмите на микрофон, чтобы начать"
    }

    private var errorIcon: String {
        needsSettings ? "mic.slash.fill" : "exclamationmark.triangle.fill"
    }

    private var errorPrimaryTitle: String {
        (needsSettings && !didOpenSettings) ? "Открыть настройки" : "Повторить"
    }

    private var errorPrimaryIcon: String {
        (needsSettings && !didOpenSettings) ? "gearshape.fill" : "arrow.clockwise"
    }

    /// TextEditor пишет и во View (мгновенно, с обрезкой по лимиту), и в движок — чтобы
    /// следующий сеанс приклеил partial к уже исправленному тексту. Обратные partial-обновления
    /// приходят через `apply(_:)`; во время записи поле заблокировано, поэтому они не затирают правки.
    private var editorBinding: Binding<String> {
        Binding(
            get: { transcript },
            set: { newValue in
                let clamped = String(newValue.prefix(DictationLimits.maxCharacters))
                if transcript != clamped {
                    transcript = clamped
                }
                engine.setEditorText(clamped)
            }
        )
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()
            VStack(spacing: 0) {
                header
                if let errorText {
                    errorPanel(errorText)
                } else {
                    // Пока пользователь правит текст (клавиатура открыта), прячем микрофон:
                    // карточка получает больше места, а кнопки внизу остаются над клавиатурой.
                    if !editorFocused {
                        micSection
                            .padding(.top, 2)
                    }
                    transcriptCard
                        .padding(.top, editorFocused ? 8 : 10)
                }
                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .onAppear {
            bindEngine()
            engine.prepare()
        }
        .onDisappear {
            engine.shutdown()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // Вернулись из Настроек после «Открыть настройки» — пробуем ещё раз автоматически.
                if didOpenSettings {
                    didOpenSettings = false
                    if errorText != nil { engine.start() }
                }
            case .background:
                // При уходе в фон корректно завершаем захват и отпускаем микрофон.
                if isRecording { engine.stop() }
            default:
                break
            }
        }
        .onChange(of: isRecording) { _, recording in
            if recording {
                levels = Array(repeating: 0.06, count: 16)
            }
        }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.20))
                Image(systemName: "mic.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Sandi.accent3)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 1) {
                Text("Набор голосом")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Скажите — Sandi запишет текстом")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }

            Spacer(minLength: 0)

            GlassIconButton(systemName: "xmark", size: 36) {
                close()
            }
            .accessibilityLabel("Закрыть")
        }
        .padding(.top, 4)
    }

    // MARK: - Микрофон

    private var micSection: some View {
        VStack(spacing: 5) {
            DictationMicButton(
                isRecording: isRecording,
                isStarting: isStarting,
                isFinalizing: isFinalizing,
                levels: levels
            ) {
                toggleRecording()
            }

            Text(statusText)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(2)
                .padding(.horizontal, 10)
                .frame(maxWidth: 330)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Карточка с распознанным текстом

    private var transcriptCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Распознанный текст")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)

                Spacer(minLength: 0)

                if editorFocused {
                    Button {
                        editorFocused = false
                        Haptics.light()
                    } label: {
                        Text("Готово")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.accent3)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.92))
                    .accessibilityLabel("Скрыть клавиатуру")
                }

                Text(counterText)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isAtLimit ? Sandi.gold : Sandi.faint)
            }

            ZStack(alignment: .topLeading) {
                if transcript.isEmpty {
                    Text("Говорите — текст появится здесь")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                TextEditor(text: editorBinding)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .tint(Sandi.accent3)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .focused($editorFocused)
                    .disabled(isEditorLocked)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityLabel("Распознанный текст")
                    .accessibilityHint(Text(isEditorLocked ? "Дождитесь окончания распознавания" : "Можно исправить перед вставкой"))
            }
            .frame(minHeight: 58, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(hex: "0B1024").opacity(0.55))
        )
        .sandiGlassCard(radius: 24)
    }

    // MARK: - Ошибка

    private func errorPanel(_ message: String) -> some View {
        VStack(spacing: 10) {
            Spacer(minLength: 8)

            ZStack {
                Circle().fill(Sandi.danger.opacity(0.14))
                Image(systemName: errorIcon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Sandi.danger)
            }
            .frame(width: 62, height: 62)

            Text(errorTitle ?? "Не получилось")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 310)

            Spacer(minLength: 6)

            PrimaryButton(title: errorPrimaryTitle, systemImage: errorPrimaryIcon) {
                primaryErrorAction()
            }
            .frame(maxWidth: 280)

            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 4)
        .padding(.top, 6)
    }

    // MARK: - Нижние кнопки

    private var footer: some View {
        HStack(spacing: 10) {
            SoftButton(title: errorText == nil ? "Отмена" : "Закрыть", systemImage: "xmark") {
                close()
            }
            .frame(width: 104)

            PrimaryButton(
                title: "Вставить в сообщение",
                systemImage: "arrow.down.to.line",
                enabled: canInsert
            ) {
                insert()
            }
        }
        .padding(.top, 10)
    }

    // MARK: - Связь с движком

    private func bindEngine() {
        engine.onSnapshot = { snapshot in
            apply(snapshot)
        }
        engine.onLevel = { level in
            guard levels.count > 1 else { return }
            levels.removeFirst()
            levels.append(max(0.06, min(1, level)))
        }
    }

    private func apply(_ snapshot: DictationSnapshot) {
        let flagsChanged = isRecording != snapshot.isRecording
            || isStarting != snapshot.isStarting
            || isFinalizing != snapshot.isFinalizing
            || isFinal != snapshot.isFinal
            || errorTitle != snapshot.errorTitle
            || errorText != snapshot.errorText
            || needsSettings != snapshot.needsSettings

        if flagsChanged && !reduceMotion {
            withAnimation(Motion.soft) {
                applyFlags(snapshot)
            }
        } else {
            applyFlags(snapshot)
        }

        if transcript != snapshot.transcript {
            transcript = snapshot.transcript
        }
        if snapshot.errorText == nil && didOpenSettings {
            didOpenSettings = false
        }
    }

    private func applyFlags(_ snapshot: DictationSnapshot) {
        isRecording = snapshot.isRecording
        isStarting = snapshot.isStarting
        isFinalizing = snapshot.isFinalizing
        isFinal = snapshot.isFinal
        errorTitle = snapshot.errorTitle
        errorText = snapshot.errorText
        needsSettings = snapshot.needsSettings
    }

    // MARK: - Действия

    private func toggleRecording() {
        editorFocused = false
        if isRecording {
            engine.stop()
        } else if !isStarting && !isFinalizing {
            engine.start()
        }
    }

    private func close() {
        editorFocused = false
        engine.shutdown()
        dismiss()
    }

    private func insert() {
        let value = trimmedTranscript
        guard !value.isEmpty else { return }
        editorFocused = false
        engine.shutdown()
        onText(value)
        dismiss()
    }

    private func primaryErrorAction() {
        if needsSettings && !didOpenSettings {
            openAppSettings()
        } else {
            didOpenSettings = false
            engine.start()
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        didOpenSettings = true
        UIApplication.shared.open(url)
    }
}

// MARK: - Ограничения и тексты (private)

private enum DictationLimits {
    /// Лимит распознанного текста: длиннее — обрезаем (и в движке, и в TextEditor).
    static let maxCharacters = 4000
    /// Сколько ждём финальный результат после «Остановить», прежде чем завершить сеанс сами.
    static let finalizeTimeout: UInt64 = 1_800_000_000
    static let localeIdentifier = "ru-RU"
    /// Размер буфера tap: ~21 мс при 48 кГц — достаточно мелко для плавного partial-текста.
    static let tapBufferSize: AVAudioFrameCount = 1024
}

private enum DictationCopy {
    static let permission = "Разрешите распознавание речи и микрофон в Настройках → Sandi, затем вернитесь и попробуйте снова."
    static let restricted = "Распознавание речи ограничено на этом устройстве. Проверьте ограничения экранного времени и попробуйте снова."
    static let unavailable = "Распознавание речи сейчас недоступно. Проверьте подключение к интернету и попробуйте ещё раз."
    static let localeUnsupported = "Распознавание русской речи не поддерживается на этом устройстве."
    static let micUnavailable = "Не удалось включить микрофон. Проверьте, что он не занят другим приложением, и попробуйте ещё раз."
    static let recognitionFailed = "Попробуйте ещё раз — говорите ближе к микрофону. Если не получается, проверьте подключение к интернету."
    static let noSpeech = "Речь не распознана. Нажмите на микрофон и попробуйте ещё раз."
}

// MARK: - Снимок состояния (private)

/// Полное состояние сеанса, которое движок отдаёт во View на главном потоке.
private struct DictationSnapshot {
    var transcript = ""
    var isRecording = false
    var isStarting = false
    var isFinalizing = false
    var isFinal = false
    var errorTitle: String?
    var errorText: String?
    var needsSettings = false
}

// MARK: - Движок распознавания (private)

/// Управляет разрешениями, `AVAudioSession`, `AVAudioEngine`, `SFSpeechRecognizer` и
/// `SFSpeechAudioBufferRecognitionRequest`. Не ObservableObject: состояние отдаётся
/// одним колбэком `onSnapshot` (всегда на главном потоке), уровни — `onLevel`.
///
/// Потоки:
/// - tap-колбэк `AVAudioEngine` вызывается НЕ на главном: он только добавляет буфер в request,
///   считает RMS и через `Task { @MainActor ... }` отправляет уровень;
/// - колбэк `recognitionTask` тоже переводится в MainActor через `Task { @MainActor ... }`;
/// - все изменения `snapshot` и работы с audio engine/session — на главном потоке.
private final class DictationEngine {
    var onSnapshot: ((DictationSnapshot) -> Void)?
    var onLevel: ((CGFloat) -> Void)?

    private var snapshot = DictationSnapshot()

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioEngine: AVAudioEngine?
    private var tapInstalled = false
    private var audioEnded = false
    private var sessionActive = false

    /// Поколение сеанса: растёт при старте/стопе/ошибке/закрытии. Колбэки со старым
    /// поколением игнорируются, поэтому «поздние» результаты не портят новый сеанс.
    private var sessionID = 0
    private var hasPrepared = false
    /// Текст, который уже был в поле до начала текущего сеанса (к нему приклеиваются partial).
    private var baseText = ""

    // MARK: Публичные точки входа (вызываются с главного потока из DictationSheet)

    /// Проверяет разрешения/доступность и, если оба разрешения уже выданы, запускает набор сам.
    func prepare() {
        Task { @MainActor [weak self] in
            self?.prepareOnMain()
        }
    }

    /// Начинает новый сеанс распознавания; при необходимости запрашивает разрешения.
    func start() {
        guard !snapshot.isStarting, !snapshot.isRecording, !snapshot.isFinalizing else { return }
        sessionID += 1
        let generation = sessionID
        tearDownAll()
        snapshot.errorTitle = nil
        snapshot.errorText = nil
        snapshot.needsSettings = false
        snapshot.isStarting = true
        snapshot.isRecording = false
        snapshot.isFinalizing = false
        snapshot.isFinal = false
        emit()
        Task { @MainActor [weak self] in
            await self?.beginStart(generation: generation)
        }
    }

    /// Останавливает захват звука; финальный результат (или таймаут) завершит сеанс.
    func stop() {
        Task { @MainActor [weak self] in
            self?.stopOnMain()
        }
    }

    /// Правка распознанного текста из TextEditor (лимит обрезается здесь же).
    func setEditorText(_ text: String) {
        let clamped = String(text.prefix(DictationLimits.maxCharacters))
        guard clamped != snapshot.transcript else { return }
        snapshot.transcript = clamped
        emit()
    }

    /// Отменяет всё и отпускает микрофон/аудиосессию. Вызывается при закрытии листа.
    func shutdown() {
        // Синхронно инвалидируем поколение и отвязываем колбэки: пока Task на главном акторе
        // не выполнил уборку, «поздние» partial/final/таймауты уже не должны ничего менять.
        sessionID += 1
        onSnapshot = nil
        onLevel = nil
        Task { @MainActor [weak self] in
            self?.shutdownOnMain()
        }
    }

    // MARK: Подготовка (главный поток)

    @MainActor
    private func prepareOnMain() {
        guard !hasPrepared else { return }
        hasPrepared = true

        let speech = SFSpeechRecognizer.authorizationStatus()
        let mic = AVAudioApplication.shared.recordPermission

        guard let recognizer = ensureRecognizer() else {
            fail(title: "Русский язык недоступен", message: DictationCopy.localeUnsupported, needsSettings: false, haptic: false)
            return
        }
        if speech == .restricted {
            fail(title: "Распознавание недоступно", message: DictationCopy.restricted, needsSettings: false, haptic: false)
            return
        }
        if speech == .denied || mic == .denied {
            fail(title: "Нужно разрешение", message: DictationCopy.permission, needsSettings: true, haptic: false)
            return
        }
        guard speech == .authorized && mic == .granted else {
            // Разрешения ещё не выданы — показываем кнопку «Начать говорить», чтобы пользователь сам решил,
            // когда запрашивать доступ. Запросы уйдут по нажатию.
            return
        }
        guard recognizer.isAvailable else {
            fail(title: "Распознавание недоступно", message: DictationCopy.unavailable, needsSettings: false, haptic: false)
            return
        }

        // Оба разрешения уже есть — авто-старт после короткой паузы, чтобы лист успел появиться.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self else { return }
            guard self.onSnapshot != nil, self.hasPrepared else { return }
            guard !self.snapshot.isStarting, !self.snapshot.isRecording, !self.snapshot.isFinalizing else { return }
            guard self.snapshot.errorText == nil else { return }
            self.start()
        }
    }

    // MARK: Старт (главный поток)

    @MainActor
    private func beginStart(generation: Int) async {
        guard generation == sessionID else { return }

        guard let recognizer = ensureRecognizer() else {
            fail(title: "Русский язык недоступен", message: DictationCopy.localeUnsupported, needsSettings: false)
            return
        }

        // 1. Разрешение на распознавание речи.
        var speech = SFSpeechRecognizer.authorizationStatus()
        if speech == .notDetermined {
            speech = await requestSpeechAuthorization()
            guard generation == sessionID else { return }
        }
        switch speech {
        case .authorized:
            break
        case .denied, .notDetermined:
            fail(title: "Нужно разрешение", message: DictationCopy.permission, needsSettings: true)
            return
        case .restricted:
            fail(title: "Распознавание недоступно", message: DictationCopy.restricted, needsSettings: false)
            return
        @unknown default:
            fail(title: "Нужно разрешение", message: DictationCopy.permission, needsSettings: true)
            return
        }

        // 2. Разрешение на микрофон (iOS 17+ API; deployment target 18).
        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard generation == sessionID else { return }
        guard micGranted else {
            fail(title: "Нужно разрешение", message: DictationCopy.permission, needsSettings: true)
            return
        }

        // 3. Сервис распознавания и аудиосессия.
        guard recognizer.isAvailable else {
            fail(title: "Распознавание недоступно", message: DictationCopy.unavailable, needsSettings: false)
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            sessionActive = true
        } catch {
            fail(title: "Не удалось включить микрофон", message: DictationCopy.micUnavailable, needsSettings: false)
            return
        }

        // 4. Запрос и аудиодвижок.
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.addsPunctuation = true
        request = req
        audioEnded = false
        baseText = snapshot.transcript

        let audio = AVAudioEngine()
        audioEngine = audio

        guard installCapture(on: audio, request: req, generation: generation) else {
            fail(title: "Микрофон недоступен", message: DictationCopy.micUnavailable, needsSettings: false)
            return
        }
        tapInstalled = true

        recognitionTask = startRecognition(with: recognizer, request: req, generation: generation)

        audio.prepare()
        do {
            try audio.start()
        } catch {
            fail(title: "Не удалось включить микрофон", message: DictationCopy.micUnavailable, needsSettings: false)
            return
        }

        guard generation == sessionID else {
            tearDownAll()
            return
        }

        snapshot.isStarting = false
        snapshot.isRecording = true
        snapshot.isFinalizing = false
        snapshot.isFinal = false
        emit()
    }

    /// Настраивает tap на input node. Вызывается с главного потока; сам tap-колбэк — на аудиопотоке.
    /// Возвращает `false`, если у микрофона нет валидного формата (например, симулятор без входа).
    private func installCapture(
        on audio: AVAudioEngine,
        request: SFSpeechAudioBufferRecognitionRequest,
        generation: Int
    ) -> Bool {
        let input = audio.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }

        let meter = DictationLevelMeter()
        input.installTap(onBus: 0, bufferSize: DictationLimits.tapBufferSize, format: format) { [weak self] buffer, _ in
            request.append(buffer)
            if let level = meter.consume(buffer) {
                Task { @MainActor [weak self] in
                    self?.pushLevel(level, generation: generation)
                }
            }
        }
        return true
    }

    /// Создаёт recognition task. Колбэк приходит не гарантированно на главном — переводим в MainActor.
    private func startRecognition(
        with recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        generation: Int
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                self?.handleRecognition(result, error: error, generation: generation)
            }
        }
    }

    // MARK: Обработка результатов (главный поток)

    @MainActor
    private func handleRecognition(_ result: SFSpeechRecognitionResult?, error: Error?, generation: Int) {
        guard generation == sessionID else { return }

        if let result {
            applyRecognitionText(result.bestTranscription.formattedString, isFinal: result.isFinal)
            if result.isFinal {
                finishRecognition(generation: generation)
                return
            }
        }

        if error != nil {
            if snapshot.isRecording {
                // Пока пишем: пустой текст — показываем понятную ошибку; уже есть текст — просто
                // завершаем сеанс и оставляем распознанное (не выбрасываем труд пользователя).
                if trimmedTranscriptForEngine().isEmpty {
                    fail(title: "Не удалось распознать речь", message: DictationCopy.recognitionFailed, needsSettings: false)
                } else {
                    finishRecognition(generation: generation)
                }
            } else {
                // Мы уже нажали «Остановить» и ждём final: ошибка (в т.ч. «нет речи») — штатное завершение.
                finishRecognition(generation: generation)
            }
        }
    }

    /// Приклеивает partial/final к тексту, который был до старта; ограничивает длину.
    @MainActor
    private func applyRecognitionText(_ raw: String, isFinal: Bool) {
        let part = isFinal ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : raw
        let combined: String
        if baseText.isEmpty {
            combined = part
        } else if part.isEmpty {
            combined = baseText
        } else if baseText.hasSuffix(" ") || baseText.hasSuffix("\n") || baseText.hasSuffix("\t")
                    || part.hasPrefix(" ") || part.hasPrefix("\n") || part.hasPrefix("\t") {
            combined = baseText + part
        } else {
            combined = baseText + " " + part
        }

        let clamped = String(combined.prefix(DictationLimits.maxCharacters))
        guard clamped != snapshot.transcript else { return }
        snapshot.transcript = clamped
        emit()
    }

    @MainActor
    private func pushLevel(_ level: CGFloat, generation: Int) {
        guard generation == sessionID, snapshot.isRecording else { return }
        onLevel?(level)
    }

    // MARK: Стоп / финализация (главный поток)

    @MainActor
    private func stopOnMain() {
        guard snapshot.isRecording else { return }
        stopCapture()
        snapshot.isRecording = false
        snapshot.isFinalizing = true
        emit()
        Haptics.light()

        // Даём recognizer шанс отдать final после endAudio(); если не успел — завершаем сами.
        let generation = sessionID
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: DictationLimits.finalizeTimeout)
            guard let self else { return }
            guard self.sessionID == generation, !self.snapshot.isFinal else { return }
            self.finishRecognition(generation: generation)
        }
    }

    @MainActor
    private func finishRecognition(generation: Int) {
        guard generation == sessionID else { return }
        stopCapture()
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        audioEnded = false
        snapshot.isStarting = false
        snapshot.isRecording = false
        snapshot.isFinalizing = false
        snapshot.isFinal = true
        // Инвалидируем всё, что могло прийти с опозданием (поздний final, таймаут, уровни).
        sessionID += 1
        emit()
    }

    // MARK: Ошибка / закрытие (главный поток)

    @MainActor
    private func fail(title: String, message: String, needsSettings: Bool, haptic: Bool = true) {
        sessionID += 1
        tearDownAll()
        snapshot.isStarting = false
        snapshot.isRecording = false
        snapshot.isFinalizing = false
        snapshot.isFinal = true
        snapshot.errorTitle = title
        snapshot.errorText = message
        snapshot.needsSettings = needsSettings
        emit()
        if haptic { Haptics.error() }
    }

    @MainActor
    private func shutdownOnMain() {
        sessionID += 1
        tearDownAll()
        hasPrepared = false
        snapshot.isStarting = false
        snapshot.isRecording = false
        snapshot.isFinalizing = false
        snapshot.isFinal = true
        // onSnapshot уже nil (shutdown() обнулил синхронно), поэтому emit не нужен.
    }

    // MARK: Аудио/сессия (только главный поток)

    /// Останавливает захват, но оставляет recognition task живым до final (после endAudio).
    private func stopCapture() {
        if tapInstalled, let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
        }
        tapInstalled = false
        if let engine = audioEngine, engine.isRunning {
            engine.stop()
        }
        audioEngine = nil
        if !audioEnded {
            audioEnded = true
            request?.endAudio()
        }
        deactivateSession()
    }

    /// Полный сброс: захват + task + request + сессия.
    private func tearDownAll() {
        stopCapture()
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        audioEnded = false
    }

    private func deactivateSession() {
        guard sessionActive else { return }
        sessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    // MARK: Вспомогательное

    private func ensureRecognizer() -> SFSpeechRecognizer? {
        if let recognizer { return recognizer }
        let created = SFSpeechRecognizer(locale: Locale(identifier: DictationLimits.localeIdentifier))
        recognizer = created
        return created
    }

    private func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private func trimmedTranscriptForEngine() -> String {
        snapshot.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Отдаёт снимок во View. Все штатные вызовы идут с главного потока; страховка на случай
    /// случайного вызова из фонового контекста.
    private func emit() {
        let current = snapshot
        if Thread.isMainThread {
            onSnapshot?(current)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.onSnapshot?(current)
            }
        }
    }
}

// MARK: - Уровень сигнала для волны (private)

/// Считает RMS из Float-буфера и отдаёт нормализованный уровень 0…1.
/// Живёт только на аудиопотоке (создаётся в `installCapture` и захватывается tap-колбэком).
private final class DictationLevelMeter {
    private var counter = 0

    /// Возвращает уровень не чаще каждого 4-го буфера (~12 обновлений/с при 48 кГц).
    func consume(_ buffer: AVAudioPCMBuffer) -> CGFloat? {
        counter += 1
        guard counter % 4 == 0 else { return nil }
        return Self.level(of: buffer)
    }

    private static func level(of buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }

        let step = max(1, frames / 256)
        var sum: Float = 0
        var count = 0
        var index = 0
        while index < frames {
            let sample = data[index]
            sum += sample * sample
            count += 1
            index += step
        }
        guard count > 0 else { return 0 }

        let rms = sqrt(sum / Float(count))
        let db = 20 * log10(max(rms, 0.00001))
        let normalized = (db + 50) / 42
        return CGFloat(max(0, min(1, normalized)))
    }
}

// MARK: - Кнопка микрофона (private)

/// Большая круглая кнопка «Начать говорить» / «Остановить» с пульсирующими кольцами,
/// встроенной волной (во время записи) и подписью-капсулой. При `reduceMotion` кольца не пульсируют.
private struct DictationMicButton: View {
    let isRecording: Bool
    let isStarting: Bool
    let isFinalizing: Bool
    let levels: [CGFloat]
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    init(isRecording: Bool, isStarting: Bool, isFinalizing: Bool, levels: [CGFloat], action: @escaping () -> Void) {
        self.isRecording = isRecording
        self.isStarting = isStarting
        self.isFinalizing = isFinalizing
        self.levels = levels
        self.action = action
    }

    private var isBusy: Bool { isStarting || isFinalizing }

    private var title: String {
        if isStarting { return "Подготовка…" }
        if isFinalizing { return "Обрабатываем…" }
        if isRecording { return "Остановить" }
        return "Начать говорить"
    }

    private var circleFill: LinearGradient {
        if isRecording {
            return LinearGradient(
                colors: [Color(hex: "FF5C6C"), Color(hex: "FF8A5C")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return Sandi.accentGradient
    }

    private var glow: Color {
        isRecording ? Sandi.danger : Sandi.accent
    }

    private var accessibilityText: String {
        if isStarting { return "Подготовка микрофона" }
        if isFinalizing { return "Завершаем распознавание" }
        if isRecording { return "Остановить набор голосом" }
        return "Начать говорить"
    }

    var body: some View {
        Button {
            guard !isBusy else { return }
            Haptics.medium()
            action()
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    if isRecording && !reduceMotion {
                        // Два «дышащих» кольца: расходятся и растворяются, затем возвращаются.
                        Circle()
                            .stroke(Sandi.danger.opacity(0.45), lineWidth: 2)
                            .frame(width: 66, height: 66)
                            .scaleEffect(pulse ? 1.46 : 1.0)
                            .opacity(pulse ? 0.0 : 0.65)
                        Circle()
                            .stroke(Sandi.accent3.opacity(0.38), lineWidth: 1.5)
                            .frame(width: 66, height: 66)
                            .scaleEffect(pulse ? 1.22 : 1.0)
                            .opacity(pulse ? 0.05 : 0.55)
                    }

                    Circle()
                        .fill(circleFill)
                        .frame(width: 68, height: 68)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.9))
                        .shadow(color: glow.opacity(0.55), radius: 20, x: 0, y: 10)

                    if isBusy {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.9)
                    } else {
                        Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 96, height: 96)

                HStack(spacing: 8) {
                    if isRecording {
                        DictationWaveform(levels: levels)
                    }
                    Text(title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .sandiGlassCapsule(tint: isRecording ? Sandi.danger.opacity(0.30) : nil, interactive: false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
        .disabled(isBusy)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(Text(isRecording ? "Остановит запись и оставит распознанный текст" : "Запустит распознавание русской речи"))
        .onAppear { syncPulse() }
        .onChange(of: isRecording) { _, _ in syncPulse() }
        .onChange(of: reduceMotion) { _, _ in syncPulse() }
    }

    private func syncPulse() {
        if isRecording && !reduceMotion {
            pulse = false
            withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                pulse = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                pulse = false
            }
        }
    }
}

// MARK: - Волна уровня (private)

/// 16 столбиков уровня сигнала. Обновления приходят ~12 раз/с; при `reduceMotion` — без анимации.
private struct DictationWaveform: View {
    let levels: [CGFloat]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(levels: [CGFloat]) {
        self.levels = levels
    }

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(Sandi.accent3.opacity(0.9))
                    .frame(width: 2.5, height: barHeight(levels[index]))
            }
        }
        .frame(height: 24)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: levels)
        .accessibilityHidden(true)
    }

    private func barHeight(_ value: CGFloat) -> CGFloat {
        let clamped = max(0.06, min(1, value))
        return 4 + clamped * 18
    }
}
