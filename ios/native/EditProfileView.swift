import SwiftUI
import UIKit
import PhotosUI
import Foundation

// MARK: - Фокус полей формы

private enum EditProfileFocus: Hashable {
    case username
    case password
    case confirm
}

// MARK: - Операция с аватаром

private enum EditAvatarOperation: Equatable {
    case upload
    case remove
}

// MARK: - Подготовка и загрузка фото

/// Готовит JPEG для `POST /media?kind=avatar`: сервер принимает не больше 2 МБ.
/// Сначала пробуем качество 0.85 (как просит сервер), затем снижаем качество и размер.
private enum EditAvatarImage {
    static let maxBytes = 2 * 1024 * 1024

    static func prepare(_ image: UIImage) -> Data? {
        let source = image.size
        guard source.width > 0, source.height > 0 else { return nil }

        let base = resized(image, maxSide: 1280)
        if let data = base.jpegData(compressionQuality: 0.85), data.count <= maxBytes {
            return data
        }

        let fallbackQualities: [CGFloat] = [0.75, 0.65, 0.55, 0.45, 0.35]
        var maxSide: CGFloat = 960
        while maxSide >= 480 {
            let candidate = resized(image, maxSide: maxSide)
            for quality in fallbackQualities {
                if let data = candidate.jpegData(compressionQuality: quality), data.count <= maxBytes {
                    return data
                }
            }
            maxSide -= 160
        }

        // Крайний случай: совсем маленький JPEG, лишь бы уложиться в лимит сервера.
        let tiny = resized(image, maxSide: 384)
        for quality in [CGFloat(0.3), 0.25, 0.2] {
            if let data = tiny.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return data
            }
        }
        return nil
    }

    /// Уменьшает картинку по длинной стороне и заодно нормализует ориентацию (рисуем в новый контекст).
    private static func resized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > 0 else { return image }
        let ratio = min(1, maxSide / longest)
        let target = CGSize(
            width: max(1, (size.width * ratio).rounded()),
            height: max(1, (size.height * ratio).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

private struct EditMediaUploadResponse: Decodable {
    let id: String
}

/// Загрузка сырого JPEG на `/media?kind=avatar` (API.request умеет только JSON-тело).
private func editUploadAvatarJPEG(_ data: Data, token: String) async throws -> String {
    guard let url = URL(string: SandiConfig.server + "/media?kind=avatar") else {
        throw APIError(message: "Неверный адрес сервера Sandi", status: nil)
    }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 60
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
    request.setValue("avatar.jpg", forHTTPHeaderField: "X-File-Name")
    request.setValue("image/jpeg", forHTTPHeaderField: "X-File-Type")
    request.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")
    request.httpBody = data

    let result: (Data, URLResponse)
    do {
        result = try await URLSession.shared.data(for: request)
    } catch {
        throw APIError(message: "Нет связи с сервером Sandi. Проверьте интернет и попробуйте ещё раз.", status: nil)
    }
    let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
        throw APIError(message: editUploadErrorMessage(result.0, status: status), status: status)
    }
    guard let decoded = try? JSONDecoder().decode(EditMediaUploadResponse.self, from: result.0), !decoded.id.isEmpty else {
        throw APIError(message: "Сервер не вернул идентификатор фото", status: status)
    }
    return decoded.id
}

/// Разбор ошибки не-JSON-запроса (сервер может вернуть строку, JSON-строку или `{error/message}`).
private func editUploadErrorMessage(_ data: Data, status: Int) -> String {
    if let s = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String, !s.isEmpty {
        return s
    }
    if let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        for key in ["error", "message", "detail", "title"] {
            if let s = d[key] as? String, !s.isEmpty { return s }
        }
    }
    if let s = String(data: data, encoding: .utf8), !s.isEmpty, s.count < 300, !s.hasPrefix("<") {
        return s
    }
    switch status {
    case 401: return "Сессия истекла — войдите снова"
    case 413: return "Фото слишком большое — выберите другое"
    case 429: return "Слишком часто — попробуйте чуть позже"
    default: return "Не удалось загрузить фото (код \(status))"
    }
}

// MARK: - Поле ввода в стиле Sandi

/// Тёмное скруглённое поле (как `GlassField` в LoginView) с необязательным префиксом `@`
/// и кнопкой показа/скрытия для пароля. Фокус пробрасывается наружу через `FocusState`.
private struct EditProfileField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    let prefix: String?
    let secure: Bool
    let contentType: UITextContentType?
    let focus: FocusState<EditProfileFocus?>.Binding
    let field: EditProfileFocus
    let submitLabel: SubmitLabel
    let onSubmit: () -> Void

    @State private var hidden = true

    init(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        prefix: String? = nil,
        secure: Bool = false,
        contentType: UITextContentType? = nil,
        focus: FocusState<EditProfileFocus?>.Binding,
        field: EditProfileFocus,
        submitLabel: SubmitLabel = .done,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.icon = icon
        self.placeholder = placeholder
        self._text = text
        self.prefix = prefix
        self.secure = secure
        self.contentType = contentType
        self.focus = focus
        self.field = field
        self.submitLabel = submitLabel
        self.onSubmit = onSubmit
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.muted)
                .frame(width: 20)

            if let prefix {
                Text(prefix)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
            }

            Group {
                if secure && hidden {
                    SecureField(placeholder, text: $text)
                        .textContentType(contentType)
                        .focused(focus, equals: field)
                        .submitLabel(submitLabel)
                        .onSubmit { onSubmit() }
                } else {
                    TextField(placeholder, text: $text)
                        .textContentType(contentType)
                        .focused(focus, equals: field)
                        .submitLabel(submitLabel)
                        .onSubmit { onSubmit() }
                }
            }
            .font(.system(size: 16, weight: .medium, design: .rounded))
            .foregroundStyle(Sandi.text)
            .tint(Sandi.accent3)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            if secure {
                Button {
                    Haptics.selection()
                    hidden.toggle()
                } label: {
                    Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Sandi.muted)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(hidden ? "Показать пароль" : "Скрыть пароль"))
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.065)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
    }
}

// MARK: - PHPicker (выбор фото для аватара)

/// Системный PHPicker с выбором одного изображения. Не вызываем `picker.dismiss` вручную:
/// закрытие делает SwiftUI, когда родитель переключает `showAvatarPicker` в `false`.
private struct EditAvatarPicker: UIViewControllerRepresentable {
    let onPicked: (UIImage) -> Void
    let onCancel: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked, onCancel: onCancel, onFailure: onFailure)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onPicked: (UIImage) -> Void
        private let onCancel: () -> Void
        private let onFailure: () -> Void

        init(
            onPicked: @escaping (UIImage) -> Void,
            onCancel: @escaping () -> Void,
            onFailure: @escaping () -> Void
        ) {
            self.onPicked = onPicked
            self.onCancel = onCancel
            self.onFailure = onFailure
        }

        nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            Task { @MainActor in
                guard let provider = results.first?.itemProvider else {
                    self.onCancel()
                    return
                }
                _ = provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
                    let image = object as? UIImage
                    Task { @MainActor in
                        guard let self else { return }
                        if let image {
                            self.onPicked(image)
                        } else {
                            self.onFailure()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Чип подарка в витрине

/// Одна строка списка «Витрина подарков»: картинка, название, редкость и отметка выбора.
/// Нажатие переключает выбор; ограничение «до трёх» и тактильность — на стороне EditProfileView.
private struct EditGiftChip: View {
    let item: GiftItemDto
    let selected: Bool
    let onToggle: () -> Void

    private var imageId: String {
        item.model.isEmpty ? item.gift : item.model
    }

    private var rarityColor: Color {
        Sandi.rarityColor(item.rarity)
    }

    var body: some View {
        Button {
            onToggle()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(rarityColor.opacity(0.14))
                    GiftImage(id: imageId, size: 52)
                }
                .frame(width: 58, height: 58)
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(rarityColor.opacity(0.30), lineWidth: 0.8)
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 6) {
                        if !item.rarity.isEmpty {
                            RarityPill(rarity: item.rarity)
                        }
                        if item.num > 0 {
                            Text("#\(item.num)")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Sandi.faint)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                ZStack {
                    Circle().fill(selected ? Sandi.accent : Color.white.opacity(0.06))
                    Image(systemName: selected ? "checkmark" : "plus")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(selected ? Color.white : Sandi.muted)
                }
                .frame(width: 26, height: 26)
                .overlay(
                    Circle().strokeBorder(
                        selected ? Color.white.opacity(0.28) : Color.white.opacity(0.10),
                        lineWidth: 0.8
                    )
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(selected ? Sandi.accent.opacity(0.14) : Color.white.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? Sandi.accent.opacity(0.55) : Color.white.opacity(0.08), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.975))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(item.title), \(item.rarity)"))
        .accessibilityValue(Text(selected ? "Выбран" : "Не выбран"))
        .accessibilityHint(Text(selected ? "Нажмите, чтобы убрать из витрины" : "Нажмите, чтобы добавить в витрину"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - Экран «Профиль и подарки»

/// Нативный лист редактирования профиля: аватар (PHPicker → `/media?kind=avatar` → `/me/avatar`),
/// `@username`, пароль и витрина подарков (до трёх, `/me/display-gifts`).
///
/// Вызывается как `.sheet`: `EditProfileView().environmentObject(model)`.
/// Все изменения уходят на сервер Sandi и сразу подтягиваются в `AppModel.me` / `myGifts`.
struct EditProfileView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Аватар
    @State private var avatarTask: EditAvatarOperation?
    @State private var avatarError: String?
    @State private var showAvatarPicker = false

    // Имя
    @State private var username = ""
    @State private var usernameError: String?
    @State private var usernameBusy = false

    // Пароль
    @State private var password = ""
    @State private var passwordConfirm = ""
    @State private var passwordError: String?
    @State private var passwordBusy = false

    // Витрина
    @State private var selectedGiftIds: [String] = []
    @State private var giftError: String?
    @State private var giftBusy = false

    // Общее
    @State private var didLoadInitialState = false
    @FocusState private var focus: EditProfileFocus?

    // MARK: - Производные значения

    private var trimmedUsername: String {
        (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Заголовок для AvatarView: username, иначе email, иначе «Sandi».
    private var avatarTitle: String {
        let name = trimmedUsername
        if !name.isEmpty { return name }
        let email = (model.me?.email ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return email.isEmpty ? "Sandi" : email
    }

    private var hasAvatar: Bool {
        let value = (model.me?.avatar ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty
    }

    private var hasAvatarPhoto: Bool {
        AppModel.avatarImageId(model.me?.avatar) != nil
    }

    private var avatarBusy: Bool { avatarTask != nil }

    private var avatarStatusText: String {
        if hasAvatarPhoto { return "Фото загружено на сервер Sandi" }
        if hasAvatar { return "Сейчас стоит эмодзи-аватар" }
        return "Сейчас стоит аватар по умолчанию"
    }

    private var canSaveUsername: Bool {
        !usernameBusy && !normalizedUsername(username).isEmpty
    }

    /// Уникальные подарки из `model.myGifts` (первый экземпляр каждого `gift`), как в вебе.
    private var uniqueGifts: [GiftItemDto] {
        var seen = Set<String>()
        var out: [GiftItemDto] = []
        for item in model.myGifts where seen.insert(item.gift).inserted {
            out.append(item)
        }
        return out
    }

    private var canSaveShowcase: Bool {
        !giftBusy && !uniqueGifts.isEmpty
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            SandiBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    avatarSection
                    usernameSection
                    passwordSection
                    showcaseSection
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 34)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top, spacing: 0) {
                topBar
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .sheet(isPresented: $showAvatarPicker) {
            EditAvatarPicker(
                onPicked: { image in
                    showAvatarPicker = false
                    startAvatarUpload(image)
                },
                onCancel: {
                    showAvatarPicker = false
                },
                onFailure: {
                    showAvatarPicker = false
                    failAvatar("Не удалось прочитать фото. Выберите другое изображение.")
                }
            )
            .ignoresSafeArea()
        }
        .onAppear {
            guard !didLoadInitialState else { return }
            didLoadInitialState = true
            username = trimmedUsername
            syncShowcaseSelection()
        }
        .onChange(of: model.me?.username) { _, newValue in
            guard !usernameBusy, focus != .username else { return }
            let next = (newValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if username != next { username = next }
        }
        .task {
            await loadGiftsIfNeeded()
        }
    }

    // MARK: - Шапка листа

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Профиль и подарки")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text("Аватар, имя, пароль и витрина")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button {
                Haptics.light()
                dismiss()
            } label: {
                Text("Готово")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .padding(.horizontal, 15)
                    .frame(height: 38)
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle(scale: 0.95))
            .sandiGlassCapsule(interactive: true)
            .accessibilityLabel(Text("Готово, закрыть редактирование профиля"))
        }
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

    // MARK: - 1. Аватар

    private var avatarSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Аватар", subtitle: "Фото профиля рядом с вашим именем")

            HStack(spacing: 14) {
                avatarPreview
                VStack(alignment: .leading, spacing: 5) {
                    Text(avatarTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    if let email = model.me?.email, !email.isEmpty {
                        Text(email)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Sandi.faint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    Text(avatarStatusText)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if let avatarError, !avatarError.isEmpty {
                ErrorBanner(text: avatarError)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            VStack(spacing: 8) {
                PrimaryButton(
                    title: avatarTask == .upload ? "Загружаем фото…" : "Сменить фото",
                    systemImage: "photo.on.rectangle.angled",
                    enabled: avatarTask == nil,
                    loading: avatarTask == .upload
                ) {
                    openAvatarPicker()
                }
                SoftButton(
                    title: avatarTask == .remove ? "Убираем фото…" : "Убрать фото",
                    systemImage: "trash",
                    tint: (hasAvatar && avatarTask == nil) ? Sandi.danger : Sandi.faint
                ) {
                    removeAvatar()
                }
                .disabled(!hasAvatar || avatarTask != nil)
                .opacity(hasAvatar ? 1 : 0.5)
            }

            Text("JPG или PNG до 2 МБ. Большое фото автоматически сожмётся, чтобы уложиться в лимит.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 28)
        .animation(reduceMotion ? nil : Motion.soft, value: avatarError)
    }

    private var avatarPreview: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Sandi.accent.opacity(0.55), Sandi.accent2.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 112, height: 112)
                .blur(radius: 20)
                .opacity(0.55)
                .allowsHitTesting(false)

            Circle()
                .strokeBorder(
                    LinearGradient(colors: [Sandi.accent, Sandi.accent2], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 2
                )
                .frame(width: 106, height: 106)

            AvatarView(
                title: avatarTitle,
                imageId: AppModel.avatarImageId(model.me?.avatar),
                token: model.token,
                size: 96,
                emoji: AppModel.avatarEmoji(model.me?.avatar)
            )
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))

            if avatarBusy {
                Circle()
                    .fill(Sandi.bg.opacity(0.62))
                    .frame(width: 96, height: 96)
                ProgressView()
                    .tint(.white)
            }
        }
        .frame(width: 112, height: 112)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Текущий аватар: \(avatarTitle)"))
    }

    // MARK: - 2. Имя (@username)

    private var usernameSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Имя (@username)", subtitle: "Как вас находят друзья и собеседники")

            EditProfileField(
                icon: "person.fill",
                placeholder: "username",
                text: $username,
                prefix: "@",
                contentType: .username,
                focus: $focus,
                field: .username,
                submitLabel: .done
            ) {
                saveUsername()
            }
            .disabled(usernameBusy)
            .opacity(usernameBusy ? 0.7 : 1)
            .onChange(of: username) { _, _ in
                if usernameError != nil { usernameError = nil }
            }

            Text("3–20 символов: латиница, цифры и _; первая — буква. Например: sandi_friend.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)

            if let usernameError, !usernameError.isEmpty {
                ErrorBanner(text: usernameError)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            PrimaryButton(
                title: "Сохранить имя",
                systemImage: "checkmark",
                enabled: canSaveUsername,
                loading: usernameBusy
            ) {
                saveUsername()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 28)
        .animation(reduceMotion ? nil : Motion.soft, value: usernameError)
    }

    // MARK: - 3. Пароль

    private var passwordSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Пароль", subtitle: "Вход по почте и паролю")

            if model.me?.hasPassword == false {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Sandi.accent3)
                        .padding(.top, 1)
                    Text("Пароль ещё не задан — задайте его, чтобы входить по почте и паролю.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7))
            }

            EditProfileField(
                icon: "lock.fill",
                placeholder: "Новый пароль",
                text: $password,
                secure: true,
                contentType: .newPassword,
                focus: $focus,
                field: .password,
                submitLabel: .next
            ) {
                focus = .confirm
            }
            .disabled(passwordBusy)
            .opacity(passwordBusy ? 0.7 : 1)
            .onChange(of: password) { _, _ in
                if passwordError != nil { passwordError = nil }
            }

            EditProfileField(
                icon: "key.fill",
                placeholder: "Повторите пароль",
                text: $passwordConfirm,
                secure: true,
                contentType: .newPassword,
                focus: $focus,
                field: .confirm
            ) {
                changePassword()
            }
            .disabled(passwordBusy)
            .opacity(passwordBusy ? 0.7 : 1)
            .onChange(of: passwordConfirm) { _, _ in
                if passwordError != nil { passwordError = nil }
            }

            Text("8–128 символов; должны быть буквы и цифры.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)

            if let passwordError, !passwordError.isEmpty {
                ErrorBanner(text: passwordError)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            PrimaryButton(
                title: "Сменить пароль",
                systemImage: "lock.fill",
                enabled: !password.isEmpty && !passwordConfirm.isEmpty && !passwordBusy,
                loading: passwordBusy
            ) {
                changePassword()
            }

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
                    .padding(.top, 1)
                Text("Остальные сеансы будут закрыты. На этом устройстве вы останетесь в аккаунте.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 28)
        .animation(reduceMotion ? nil : Motion.soft, value: passwordError)
    }

    // MARK: - 4. Витрина подарков

    private var showcaseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "Витрина подарков",
                subtitle: uniqueGifts.isEmpty
                    ? "До трёх подарков рядом с ником"
                    : "До трёх подарков рядом с ником · выбрано \(selectedGiftIds.count) из 3"
            )

            if uniqueGifts.isEmpty {
                emptyShowcaseHint
            } else {
                VStack(spacing: 8) {
                    ForEach(uniqueGifts) { item in
                        EditGiftChip(
                            item: item,
                            selected: selectedGiftIds.contains(item.gift)
                        ) {
                            toggleGift(item.gift)
                        }
                    }
                }

                if let giftError, !giftError.isEmpty {
                    ErrorBanner(text: giftError)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                PrimaryButton(
                    title: "Сохранить витрину",
                    systemImage: "gift.fill",
                    enabled: canSaveShowcase,
                    loading: giftBusy
                ) {
                    saveShowcase()
                }

                Text("Показывать можно только полученные подарки — до трёх. Проданные подарки в витрину не попадут.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 28)
        .animation(reduceMotion ? nil : Motion.soft, value: giftError)
    }

    private var emptyShowcaseHint: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(Sandi.accent.opacity(0.16))
                    .frame(width: 38, height: 38)
                Image(systemName: "gift")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Сначала получите подарок")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Когда вам подарят подарок, он появится здесь — можно будет выбрать до трёх для витрины у ника.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    // MARK: - 5. Низ листа

    private var footer: some View {
        VStack(spacing: 11) {
            PrimaryButton(title: "Готово", systemImage: "checkmark") {
                dismiss()
            }
            Text("Изменения сразу видны в чатах и профиле; переписка и подарки хранятся на сервере.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
        }
        .padding(.top, 4)
    }

    // MARK: - Загрузка данных

    @MainActor
    private func loadGiftsIfNeeded() async {
        guard model.myGifts.isEmpty else { return }
        await model.loadMyGifts()
        syncShowcaseSelection()
    }

    @MainActor
    private func syncShowcaseSelection() {
        let owned = Set(uniqueGifts.map { $0.gift })
        let next = Array(model.displayGiftIds.filter { owned.contains($0) }.prefix(3))
        guard selectedGiftIds != next else { return }
        withAnimation(reduceMotion ? nil : Motion.soft) {
            selectedGiftIds = next
        }
    }

    // MARK: - Сеть: /me

    @MainActor
    private func reloadMe() async throws -> Me {
        guard let token = model.token, !token.isEmpty else {
            throw APIError(message: "Нужно войти в Sandi.", status: 401)
        }
        let fetched: Me = try await API.request("GET", "/me", token: token)
        model.me = fetched
        return fetched
    }

    /// Обновляет `model.me` после смены аватара; если GET /me не прошёл, применяет значение локально.
    @MainActor
    private func applyAvatarLocally(_ avatar: String?) async {
        do {
            _ = try await reloadMe()
            return
        } catch {
            // GET /me не прошёл — ниже применим новое значение аватара локально.
        }
        guard let current = model.me else { return }
        model.me = Me(
            email: current.email,
            username: current.username,
            hasPassword: current.hasPassword,
            avatar: avatar,
            displayGifts: current.displayGifts,
            displayGiftIds: current.displayGiftIds
        )
    }

    /// Обновляет `model.me` после смены имени; возвращает актуальный username (сервер — истина).
    @MainActor
    private func applyUsernameLocally(_ name: String) async -> String {
        if let updated = try? await reloadMe(), let serverName = updated.username, !serverName.isEmpty {
            return serverName
        }
        if let current = model.me {
            model.me = Me(
                email: current.email,
                username: name,
                hasPassword: current.hasPassword,
                avatar: current.avatar,
                displayGifts: current.displayGifts,
                displayGiftIds: current.displayGiftIds
            )
        }
        return name
    }

    // MARK: - Действия: аватар

    private func openAvatarPicker() {
        guard avatarTask == nil else { return }
        focus = nil
        avatarError = nil
        showAvatarPicker = true
    }

    private func startAvatarUpload(_ image: UIImage) {
        guard avatarTask == nil else { return }
        avatarError = nil
        avatarTask = .upload
        Task { @MainActor in
            await performAvatarUpload(image)
        }
    }

    @MainActor
    private func performAvatarUpload(_ image: UIImage) async {
        defer { avatarTask = nil }
        guard let token = model.token, !token.isEmpty else {
            failAvatar("Нужно войти в Sandi.")
            return
        }
        guard let jpeg = EditAvatarImage.prepare(image) else {
            failAvatar("Не удалось подготовить фото. Выберите другое изображение.")
            return
        }
        do {
            let mediaId = try await editUploadAvatarJPEG(jpeg, token: token)
            let avatarValue = "img:" + mediaId
            try await API.requestVoid("POST", "/me/avatar", body: ["avatar": avatarValue], token: token)
            await applyAvatarLocally(avatarValue)
            avatarError = nil
            Haptics.success()
            model.showToast("Фото профиля обновлено", icon: "photo.fill", color: Sandi.success)
        } catch let e as APIError {
            failAvatar(e.message.isEmpty ? "Не удалось обновить фото" : e.message)
        } catch {
            failAvatar("Не удалось обновить фото. Проверьте интернет и попробуйте ещё раз.")
        }
    }

    private func removeAvatar() {
        guard avatarTask == nil, hasAvatar else { return }
        focus = nil
        avatarError = nil
        avatarTask = .remove
        Task { @MainActor in
            await performRemoveAvatar()
        }
    }

    @MainActor
    private func performRemoveAvatar() async {
        defer { avatarTask = nil }
        guard let token = model.token, !token.isEmpty else {
            failAvatar("Нужно войти в Sandi.")
            return
        }
        do {
            try await API.requestVoid("POST", "/me/avatar", body: ["avatar": ""], token: token)
            await applyAvatarLocally(nil)
            avatarError = nil
            Haptics.success()
            model.showToast("Фото профиля убрано", icon: "person.crop.circle", color: Sandi.success)
        } catch let e as APIError {
            failAvatar(e.message.isEmpty ? "Не удалось убрать фото" : e.message)
        } catch {
            failAvatar("Не удалось убрать фото. Проверьте интернет и попробуйте ещё раз.")
        }
    }

    @MainActor
    private func failAvatar(_ message: String) {
        Haptics.error()
        avatarError = message
        model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
    }

    // MARK: - Действия: имя

    private func normalizedUsername(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("@") { return String(trimmed.dropFirst()) }
        return trimmed
    }

    private func isValidUsername(_ name: String) -> Bool {
        name.range(of: "^[A-Za-z][A-Za-z0-9_]{2,19}$", options: .regularExpression) != nil
    }

    private func saveUsername() {
        guard !usernameBusy else { return }
        let name = normalizedUsername(username)
        guard !name.isEmpty else {
            setUsernameError("Введите имя", focusField: .username)
            return
        }
        guard name.count >= 3, name.count <= 20 else {
            setUsernameError("Имя: от 3 до 20 символов", focusField: .username)
            return
        }
        guard isValidUsername(name) else {
            setUsernameError("Имя: латиница, цифры и _; первая — буква", focusField: .username)
            return
        }
        focus = nil
        usernameError = nil
        usernameBusy = true
        Task { @MainActor in
            await performSaveUsername(name)
        }
    }

    @MainActor
    private func performSaveUsername(_ name: String) async {
        defer { usernameBusy = false }
        guard let token = model.token, !token.isEmpty else {
            setUsernameError("Нужно войти в Sandi.", toast: true)
            return
        }
        do {
            try await API.requestVoid("POST", "/me/username", body: ["username": name], token: token)
        } catch let e as APIError {
            let message: String
            if e.status == 409 {
                message = "Имя занято"
            } else if e.status == 400 {
                message = e.message.isEmpty ? "Недопустимое имя" : e.message
            } else {
                message = e.message.isEmpty ? "Не удалось сохранить имя" : e.message
            }
            setUsernameError(message, toast: true)
            return
        } catch {
            setUsernameError("Не удалось сохранить имя. Проверьте интернет и попробуйте ещё раз.", toast: true)
            return
        }

        // Имя на сервере уже изменено; подтягиваем актуальный профиль (GET /me).
        let savedName = await applyUsernameLocally(name)
        if username != savedName { username = savedName }
        usernameError = nil
        focus = nil
        Haptics.success()
        model.showToast("Имя изменено: @" + savedName, icon: "at", color: Sandi.accent3)
    }

    @MainActor
    private func setUsernameError(_ message: String, focusField: EditProfileFocus? = nil, toast: Bool = false) {
        Haptics.error()
        usernameError = message
        if let focusField { focus = focusField }
        if toast {
            model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    // MARK: - Действия: пароль

    private func changePassword() {
        guard !passwordBusy else { return }
        let newPassword = password
        let repeated = passwordConfirm
        guard !newPassword.isEmpty else {
            setPasswordError("Введите новый пароль", focusField: .password)
            return
        }
        guard newPassword.count >= 8, newPassword.count <= 128 else {
            setPasswordError("Пароль: от 8 до 128 символов", focusField: .password)
            return
        }
        guard newPassword.contains(where: { $0.isLetter }), newPassword.contains(where: { $0.isNumber }) else {
            setPasswordError("В пароле должны быть и буквы, и цифры", focusField: .password)
            return
        }
        guard newPassword == repeated else {
            setPasswordError("Пароли не совпадают", focusField: .confirm)
            return
        }
        focus = nil
        passwordError = nil
        passwordBusy = true
        Task { @MainActor in
            await performChangePassword(newPassword)
        }
    }

    @MainActor
    private func performChangePassword(_ newPassword: String) async {
        defer { passwordBusy = false }
        guard let token = model.token, !token.isEmpty else {
            setPasswordError("Нужно войти в Sandi.", toast: true)
            return
        }
        do {
            try await API.requestVoid("POST", "/me/password", body: ["password": newPassword], token: token)
            // Сервер не возвращает тело; локально отмечаем, что пароль теперь задан.
            if let current = model.me, current.hasPassword != true {
                model.me = Me(
                    email: current.email,
                    username: current.username,
                    hasPassword: true,
                    avatar: current.avatar,
                    displayGifts: current.displayGifts,
                    displayGiftIds: current.displayGiftIds
                )
            }
            password = ""
            passwordConfirm = ""
            passwordError = nil
            Haptics.success()
            model.showToast("Пароль изменён", icon: "lock.fill", color: Sandi.success)
        } catch let e as APIError {
            setPasswordError(e.message.isEmpty ? "Не удалось сменить пароль" : e.message, toast: true)
        } catch {
            setPasswordError("Не удалось сменить пароль. Проверьте интернет и попробуйте ещё раз.", toast: true)
        }
    }

    @MainActor
    private func setPasswordError(_ message: String, focusField: EditProfileFocus? = nil, toast: Bool = false) {
        Haptics.error()
        passwordError = message
        if let focusField { focus = focusField }
        if toast {
            model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    // MARK: - Действия: витрина

    private func toggleGift(_ id: String) {
        giftError = nil
        if let index = selectedGiftIds.firstIndex(of: id) {
            Haptics.selection()
            withAnimation(reduceMotion ? nil : Motion.soft) {
                selectedGiftIds.remove(at: index)
            }
            return
        }
        guard selectedGiftIds.count < 3 else {
            Haptics.error()
            model.showToast(
                "Можно показать только 3 подарка",
                icon: "exclamationmark.triangle.fill",
                color: Sandi.danger
            )
            return
        }
        Haptics.selection()
        withAnimation(reduceMotion ? nil : Motion.soft) {
            selectedGiftIds.append(id)
        }
    }

    private func saveShowcase() {
        guard !giftBusy, !uniqueGifts.isEmpty else { return }
        focus = nil
        giftError = nil
        giftBusy = true
        let wanted = selectedGiftIds
        Task { @MainActor in
            await performSaveShowcase(wanted)
        }
    }

    @MainActor
    private func performSaveShowcase(_ wanted: [String]) async {
        defer { giftBusy = false }
        guard let token = model.token, !token.isEmpty else {
            setGiftError("Нужно войти в Sandi.", toast: true)
            return
        }
        do {
            try await API.requestVoid("POST", "/me/display-gifts", body: ["gifts": wanted], token: token)
            // refreshGiftData обновит me (displayGiftIds), myGifts, монеты и чаты.
            await model.refreshGiftData()
            syncShowcaseSelection()
            giftError = nil
            Haptics.success()
            // Сервер мог отфильтровать проданные/неполученные подарки — ориентируемся на итог.
            let cleared = selectedGiftIds.isEmpty
            model.showToast(
                cleared ? "Витрина очищена" : "Витрина обновлена",
                icon: "gift.fill",
                color: Sandi.success
            )
        } catch let e as APIError {
            setGiftError(e.message.isEmpty ? "Не удалось сохранить витрину" : e.message, toast: true)
        } catch {
            setGiftError("Не удалось сохранить витрину. Проверьте интернет и попробуйте ещё раз.", toast: true)
        }
    }

    @MainActor
    private func setGiftError(_ message: String, toast: Bool = false) {
        Haptics.error()
        giftError = message
        if toast {
            model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }
}
