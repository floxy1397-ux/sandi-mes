import SwiftUI
import UIKit

private enum AuthMode: Hashable {
    case login, code
}

struct LoginView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var mode: AuthMode = .login
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var username = ""
    @FocusState private var focus: Field?

    private enum Field: Hashable { case email, password, code, username }

    var body: some View {
        Group {
            if model.needUsername {
                usernameStep
            } else {
                authForm
            }
        }
        .onAppear {
            if email.isEmpty, let m = model.me, !m.email.isEmpty { email = m.email }
            if email.isEmpty, !model.pendingEmail.isEmpty { email = model.pendingEmail }
        }
    }

    // MARK: - Вход / код

    private var authForm: some View {
        ScrollView {
            VStack(spacing: 0) {
                AppLogo(size: 86)
                    .padding(.top, 34)
                Text("Sandi").font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text).padding(.top, 14)
                Text("мессенджер с ИИ-помощником").font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted).padding(.top, 4)

                VStack(spacing: 14) {
                    modeSwitch
                    if mode == .login {
                        loginFields
                    } else {
                        codeFields
                    }
                    if let err = model.authError, !err.isEmpty {
                        ErrorBanner(text: err)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    actionButton
                    helperLinks
                }
                .padding(16)
                .sandiGlassCard(radius: 30)
                .padding(.horizontal, 16)
                .padding(.top, 26)

                VStack(spacing: 8) {
                    Text("Бесплатно · без рекламы · 208 3D-подарков")
                        .font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(Sandi.faint)
                    HStack(spacing: 14) {
                        Link("Политика", destination: URL(string: SandiConfig.server + "/privacy.html")!)
                        Link("Правила", destination: URL(string: SandiConfig.server + "/terms.html")!)
                        Link("Сайт", destination: URL(string: SandiConfig.server + "/")!)
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                }
                .padding(.top, 18)
                .padding(.bottom, 26)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(Motion.soft, value: mode)
        .animation(Motion.soft, value: codeSent)
        .animation(Motion.soft, value: model.authError)
    }

    private var modeSwitch: some View {
        HStack(spacing: 4) {
            modeButton(.login, title: "Вход по паролю", icon: "lock.fill")
            modeButton(.code, title: "По коду", icon: "envelope.fill")
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.7))
    }

    private func modeButton(_ m: AuthMode, title: String, icon: String) -> some View {
        let sel = mode == m
        return Button {
            guard mode != m else { return }
            Haptics.selection()
            withAnimation(Motion.tab) {
                mode = m
                codeSent = false
                code = ""
                model.authError = nil
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .bold))
                Text(title).font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .foregroundStyle(sel ? Color.white : Sandi.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background {
                if sel {
                    Capsule(style: .continuous).fill(Sandi.accent.opacity(0.34))
                        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7))
                        .matchedGeometryEffect(id: "authMode", in: modeNS)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
    }

    @Namespace private var modeNS

    private var loginFields: some View {
        VStack(spacing: 10) {
            GlassField(icon: "envelope.fill", placeholder: "Почта", text: $email, keyboard: .emailAddress, contentType: .emailAddress)
                .focused($focus, equals: .email)
                .submitLabel(.next)
                .onSubmit { focus = .password }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            GlassField(icon: "lock.fill", placeholder: "Пароль", text: $password, secure: true, contentType: .password)
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit { submitLogin() }
        }
    }

    private var codeFields: some View {
        VStack(spacing: 10) {
            GlassField(icon: "envelope.fill", placeholder: "Почта", text: $email, keyboard: .emailAddress, contentType: .emailAddress)
                .focused($focus, equals: .email)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(codeSent)
                .opacity(codeSent ? 0.6 : 1)
                .submitLabel(.send)
                .onSubmit { submitCodeRequest() }
            if codeSent {
                GlassField(icon: "key.fill", placeholder: "Код из письма", text: $code, keyboard: .numberPad, contentType: .oneTimeCode)
                    .focused($focus, equals: .code)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                Text("Код отправлен на \(email). Он действует 15 минут. Если письма нет — проверьте «Спам».")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                    .transition(.opacity)
            }
        }
    }

    private var actionButton: some View {
        Group {
            if mode == .login {
                PrimaryButton(title: "Войти", systemImage: "arrow.right", enabled: !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty, loading: model.authBusy) {
                    submitLogin()
                }
            } else if !codeSent {
                PrimaryButton(title: "Получить код", systemImage: "paperplane.fill", enabled: email.contains("@"), loading: model.authBusy) {
                    submitCodeRequest()
                }
            } else {
                PrimaryButton(title: "Войти", systemImage: "arrow.right", enabled: code.trimmingCharacters(in: .whitespaces).count >= 4, loading: model.authBusy) {
                    submitCodeVerify()
                }
            }
        }
        .padding(.top, 2)
    }

    private var helperLinks: some View {
        VStack(spacing: 8) {
            if mode == .login {
                HStack {
                    Button("Забыли пароль?") {
                        Haptics.light()
                        withAnimation(Motion.tab) {
                            mode = .code
                            codeSent = false
                            model.authError = nil
                        }
                    }
                    Spacer()
                    Button("Регистрация") {
                        Haptics.light()
                        withAnimation(Motion.tab) {
                            mode = .code
                            codeSent = false
                            model.authError = nil
                        }
                    }
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.accent3)
                .padding(.horizontal, 6)
                Text("Регистрация — по коду на почту: введите почту, получите код и задайте имя.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
            } else if codeSent {
                HStack {
                    Button("Изменить почту") {
                        Haptics.light()
                        withAnimation(Motion.soft) { codeSent = false; code = ""; model.authError = nil }
                    }
                    Spacer()
                    Button("Отправить код ещё раз") { submitCodeRequest() }
                        .disabled(model.authBusy)
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.accent3)
                .padding(.horizontal, 6)
            } else {
                Text("Новым пользователям код создаёт аккаунт. Если у вас уже есть пароль — войдите по паролю.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
            }
        }
    }

    private func submitLogin() {
        guard !model.authBusy else { return }
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.isEmpty, !password.isEmpty else { return }
        focus = nil
        Task { await model.login(email: e, password: password) }
    }

    private func submitCodeRequest() {
        guard !model.authBusy else { return }
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard e.contains("@") else { return }
        focus = nil
        Task {
            let ok = await model.requestCode(email: e)
            if ok {
                Haptics.success()
                withAnimation(Motion.appear) {
                    codeSent = true
                    focus = .code
                }
            }
        }
    }

    private func submitCodeVerify() {
        guard !model.authBusy else { return }
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard c.count >= 4 else { return }
        focus = nil
        Task { _ = await model.verifyCode(email: email, code: c) }
    }

    // MARK: - Выбор @username

    private var usernameStep: some View {
        ScrollView {
            VStack(spacing: 0) {
                AppLogo(size: 78).padding(.top, 36)
                Text("Придумайте имя").font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text).padding(.top, 16)
                Text("Это ваш @username в Sandi. Его увидят собеседники; позже его можно сменить в настройках профиля.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30).padding(.top, 8)

                VStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Text("@").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(Sandi.accent3)
                        TextField("username", text: $username)
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .username)
                            .submitLabel(.go)
                            .onSubmit { submitUsername() }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 56)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))

                    Text("3–20 символов: латиница, цифры и _; первая — буква.")
                        .font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)

                    if let err = model.authError, !err.isEmpty { ErrorBanner(text: err) }

                    PrimaryButton(title: "Продолжить", systemImage: "checkmark", enabled: username.trimmingCharacters(in: .whitespaces).count >= 3, loading: model.authBusy) {
                        submitUsername()
                    }
                    Button("Выйти и войти другим аккаунтом") {
                        model.logout()
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .padding(.top, 2)
                }
                .padding(16)
                .sandiGlassCard(radius: 28)
                .padding(.horizontal, 16)
                .padding(.top, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func submitUsername() {
        guard !model.authBusy else { return }
        let n = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard n.count >= 3 else { return }
        focus = nil
        Task {
            let ok = await model.setUsername(n)
            if ok { Haptics.success() }
        }
    }
}

// MARK: - Стеклянное поле ввода

struct GlassField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var secure: Bool = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil

    @State private var hidden = true

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.muted)
                .frame(width: 20)
            Group {
                if secure && hidden {
                    SecureField(placeholder, text: $text)
                        .textContentType(contentType)
                } else {
                    TextField(placeholder, text: $text)
                        .keyboardType(keyboard)
                        .textContentType(contentType)
                }
            }
            .font(.system(size: 16, weight: .medium, design: .rounded))
            .foregroundStyle(Sandi.text)
            .tint(Sandi.accent3)
            if secure {
                Button {
                    hidden.toggle()
                } label: {
                    Image(systemName: hidden ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Sandi.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.065)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
    }
}
