import SwiftUI
import Foundation
import UIKit
import WebKit
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation

// MARK: - Веб-режим Sandi

/// Экран веб-режима: WKWebView + нативный стеклянный header.
/// Вызывается из Shell как destination для `Route.web(WebTarget)`; системный nav bar скрыт.
struct WebScreen: View {
    let target: WebTarget
    /// true — экран открыт как «полный режим» (корень приложения, как старая IPA).
    var isRoot: Bool = false

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("sandi.fullmode") private var fullMode = false

    @State private var isLoading = true
    @State private var progress: Double = 0
    @State private var errorText: String?
    @State private var reloadToken = 0

    private var isWebApp: Bool {
        WebScreenSupport.isWebAppURL(target.url)
    }

    var body: some View {
        ZStack {
            Sandi.bg
                .ignoresSafeArea()

            SandiWebView(
                urlString: target.url,
                token: model.token,
                triggerJS: target.js,
                reloadToken: reloadToken,
                isLoading: $isLoading,
                progress: $progress,
                errorText: $errorText
            )
            .ignoresSafeArea(edges: .bottom)

            if let errorText {
                errorOverlay(errorText)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .safeAreaInset(edge: .top, spacing: 0) {
            WebHeader(
                title: target.title,
                isWebApp: isWebApp,
                isLoading: isLoading,
                progress: progress,
                reduceMotion: reduceMotion,
                onBack: { if isRoot { fullMode = false } else { model.pop() } },
                onReload: { reload() },
                onClose: { if isRoot { fullMode = false } else { model.pop() } }
            )
        }
        .animation(reduceMotion ? nil : Motion.appear, value: errorText)
        .onAppear { WebAudio.activate() }
        .onDisappear { WebAudio.deactivate() }
    }

    // MARK: - Ошибка загрузки

    private func errorOverlay(_ text: String) -> some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 14) {
                ErrorBanner(text: text)
                PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                    reload()
                }
            }
            .padding(16)
            .sandiGlassCard(radius: 26)
            .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reload() {
        errorText = nil
        isLoading = true
        progress = 0.08
        reloadToken += 1
    }
}

// MARK: - WKWebView в SwiftUI

private struct SandiWebView: UIViewRepresentable {
    let urlString: String
    let token: String?
    let triggerJS: String?
    let reloadToken: Int
    @Binding var isLoading: Bool
    @Binding var progress: Double
    @Binding var errorText: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: configuration)
        // Своё имя браузера: бесплатный ngrok не показывает страницу-предупреждение.
        // Как в старой оболочке: UA с iPhone/iOS, чтобы веб включал iOS-режим (шрифты 16px, visualViewport, подсказки).
        webView.customUserAgent = "SandiIOS/\(SandiConfig.appVersion) (iPhone; iOS \(UIDevice.current.systemVersion))"
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = true
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator

        context.coordinator.attach(to: webView)
        context.coordinator.loadTarget(in: webView, urlString: urlString)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync(urlString: urlString, reloadToken: reloadToken, in: webView)
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, PHPickerViewControllerDelegate, UIDocumentPickerDelegate {
        var parent: SandiWebView
        private var pendingOpenPanel: (@MainActor @Sendable ([URL]?) -> Void)?

        private var progressObservation: NSKeyValueObservation?
        private var loadedURL: String?
        private var lastReloadToken: Int
        private var injected = false
        private var lastFailed = false
        private var jsDone = false

        init(parent: SandiWebView) {
            self.parent = parent
            self.lastReloadToken = parent.reloadToken
        }

        // MARK: Загрузка и синхронизация

        func attach(to webView: WKWebView) {
            progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, change in
                guard let value = change.newValue else { return }
                Task { @MainActor [weak self] in
                    guard let self, self.parent.isLoading, !self.lastFailed else { return }
                    let clamped = min(max(value, 0), 1)
                    if clamped > self.parent.progress {
                        self.parent.progress = clamped
                    }
                }
            }
        }

        func sync(urlString: String, reloadToken: Int, in webView: WKWebView) {
            if loadedURL != urlString {
                lastReloadToken = reloadToken
                loadTarget(in: webView, urlString: urlString)
                scheduleLoadingUI()
                return
            }
            if lastReloadToken != reloadToken {
                lastReloadToken = reloadToken
                reload(in: webView)
            }
        }

        func loadTarget(in webView: WKWebView, urlString: String) {
            loadedURL = urlString
            lastFailed = false
            injected = false
            jsDone = false
            guard let url = URL(string: urlString) else {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.parent.isLoading = false
                    self.parent.progress = 0
                    self.parent.errorText = "Некорректная ссылка на страницу"
                }
                return
            }
            var request = URLRequest(url: url)
            request.timeoutInterval = 30
            request.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
            webView.load(request)
        }

        /// Пользователь нажал «Обновить» или «Повторить»: WebScreen уже выставил isLoading/progress/errorText.
        func reload(in webView: WKWebView) {
            let wasFailed = lastFailed
            lastFailed = false
            injected = false
            jsDone = false
            if wasFailed || webView.url == nil {
                loadTarget(in: webView, urlString: parent.urlString)
            } else {
                webView.reload()
            }
        }

        /// Обновить состояние индикатора, когда экран переиспользован для другой ссылки.
        private func scheduleLoadingUI() {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.parent.errorText = nil
                self.parent.isLoading = true
                self.parent.progress = 0.08
            }
        }

        // MARK: Авторизация веб-приложения

        /// Один раз после загрузки /app/ кладём токен в localStorage и перезагружаем страницу.
        /// Флаг `injected` не даёт зациклить reload; токен не логируется.
        @discardableResult
        private func injectTokenIfNeeded(into webView: WKWebView) -> Bool {
            guard !injected else { return false }
            guard let token = parent.token, !token.isEmpty else { return false }
            let currentURL = webView.url?.absoluteString ?? ""
            let isApp = WebScreenSupport.isWebAppURL(currentURL) || WebScreenSupport.isWebAppURL(parent.urlString)
            guard isApp else { return false }
            injected = true
            let literal = WebScreenSupport.jsStringLiteral(token)
            let js = "localStorage.setItem('token', \(literal));localStorage.setItem('pushAsked','1');location.reload();"
            webView.evaluateJavaScript(js, completionHandler: nil)
            return true
        }

        /// Выполняет отложенную JS-команду (открыть настройки/звонок/вложение/истории и т.п.)
        /// один раз — после того, как страница загрузилась и токен уже подставлен.
        private func runTriggerJSIfNeeded(in webView: WKWebView) {
            guard let js = parent.triggerJS, !js.isEmpty, !jsDone else { return }
            let currentURL = webView.url?.absoluteString ?? ""
            let isApp = WebScreenSupport.isWebAppURL(currentURL) || WebScreenSupport.isWebAppURL(parent.urlString)
            guard isApp else { return }
            jsDone = true
            Task { @MainActor [weak self] in
                // Даём веб-приложению подняться (загрузка чатов/настроек) и выполнить команду.
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                guard let self, !Task.isCancelled else { return }
                webView.evaluateJavaScript(js, completionHandler: nil)
            }
        }

        // MARK: WKNavigationDelegate

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            parent.isLoading = true
            parent.errorText = nil
            lastFailed = false
            if parent.progress < 0.1 { parent.progress = 0.1 }
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            parent.isLoading = true
            if parent.progress < 0.45 { parent.progress = 0.45 }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            lastFailed = false
            parent.isLoading = false
            parent.progress = 1
            parent.errorText = nil
            let didInject = injectTokenIfNeeded(into: webView)
            if !didInject { runTriggerJSIfNeeded(in: webView) }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleFailure(error, webView: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleFailure(error, webView: webView)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            lastFailed = false
            injected = false
            jsDone = false
            loadTarget(in: webView, urlString: parent.urlString)
        }

        private func handleFailure(_ error: Error, webView: WKWebView) {
            let nsError = error as NSError
            let isCancelled = nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
            let isInterrupted = nsError.code == 102 && (nsError.domain == NSURLErrorDomain || nsError.domain == "WebKitErrorDomain")
            if isCancelled || isInterrupted {
                // Редирект/жест/скачивание — не ошибка. Если загрузка уже не идёт, гасим индикатор.
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard let self else { return }
                    if !webView.isLoading && !self.lastFailed {
                        self.parent.isLoading = false
                        self.parent.progress = 0
                    }
                }
                return
            }
            lastFailed = true
            injected = false
            parent.isLoading = false
            parent.progress = 0
            parent.errorText = WebScreenSupport.friendlyError(nsError)
        }

        // MARK: Внешние ссылки — в Safari (как в старой оболочке), чтобы не «застрять» в WebView

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
            let host = url.host ?? ""
            let serverHost = URL(string: SandiConfig.server)?.host ?? ""
            let isMain = navigationAction.targetFrame?.isMainFrame ?? true
            if isMain, (url.scheme == "http" || url.scheme == "https"), !host.isEmpty, host != serverHost {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        // MARK: WKUIDelegate — новые окна

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            // target="_blank" / window.open: грузим в этом же webview, а не зовём Safari.
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                let serverHost = URL(string: SandiConfig.server)?.host ?? ""
                if (url.scheme == "http" || url.scheme == "https"), url.host == serverHost {
                    webView.load(URLRequest(url: url))
                } else {
                    UIApplication.shared.open(url)
                }
            }
            return nil
        }

        // MARK: WKUIDelegate — JS alert / confirm / prompt

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable () -> Void
        ) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default) { _ in
                completionHandler()
            })
            if !presentAlert(alert) {
                completionHandler()
            }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
        ) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in
                completionHandler(false)
            })
            alert.addAction(UIAlertAction(title: "ОК", style: .default) { _ in
                completionHandler(true)
            })
            if !presentAlert(alert) {
                completionHandler(false)
            }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable (String?) -> Void
        ) {
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { field in
                field.text = defaultText
            }
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in
                completionHandler(nil)
            })
            alert.addAction(UIAlertAction(title: "ОК", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            if !presentAlert(alert) {
                completionHandler(nil)
            }
        }

        // MARK: WKUIDelegate — камера/микрофон для голосовых, кружков и звонков

        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
        ) {
            let serverHost = URL(string: SandiConfig.server)?.host
            if origin.host == serverHost {
                decisionHandler(.grant)
            } else {
                decisionHandler(.prompt)
            }
        }

        // MARK: WKUIDelegate — выбор файлов (фото/видео/файл) для вложений, аватарки, историй, обоев

        @available(iOS 18.4, *)
        func webView(
            _ webView: WKWebView,
            runOpenPanelWith parameters: WKOpenPanelParameters,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void
        ) {
            pendingOpenPanel = completionHandler
            let sheet = UIAlertController(title: "Прикрепить", message: "Фото, видео или файл", preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Фото или видео", style: .default) { [weak self] _ in
                self?.presentPhotoPicker()
            })
            sheet.addAction(UIAlertAction(title: "Файл", style: .default) { [weak self] _ in
                self?.presentDocumentPicker()
            })
            sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel) { [weak self] _ in
                self?.finishOpenPanel(nil)
            })
            if !presentAlert(sheet) { finishOpenPanel(nil) }
        }

        private func finishOpenPanel(_ urls: [URL]?) {
            let handler = pendingOpenPanel
            pendingOpenPanel = nil
            Task { @MainActor in handler?(urls) }
        }

        private func presentPhotoPicker() {
            var cfg = PHPickerConfiguration(photoLibrary: .shared())
            cfg.filter = .any(of: [.images, .videos])
            cfg.selectionLimit = 1
            cfg.preferredAssetRepresentationMode = .current
            let picker = PHPickerViewController(configuration: cfg)
            picker.delegate = self
            guard let top = topViewController() else { finishOpenPanel(nil); return }
            top.present(picker, animated: true)
        }

        nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            Task { @MainActor in
                picker.dismiss(animated: true)
                guard let provider = results.first?.itemProvider else {
                    self.finishOpenPanel(nil)
                    return
                }
                let typeId = provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) ? UTType.movie.identifier : UTType.image.identifier
                provider.loadFileRepresentation(forTypeIdentifier: typeId) { [weak self] url, _ in
                    guard let url else {
                        Task { @MainActor in self?.finishOpenPanel(nil) }
                        return
                    }
                    let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
                    let dst = FileManager.default.temporaryDirectory.appendingPathComponent("sandi-upload-\(UUID().uuidString).\(ext)")
                    do {
                        try FileManager.default.copyItem(at: url, to: dst)
                        Task { @MainActor in self?.finishOpenPanel([dst]) }
                    } catch {
                        Task { @MainActor in self?.finishOpenPanel(nil) }
                    }
                }
            }
        }

        private func presentDocumentPicker() {
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
            picker.allowsMultipleSelection = false
            picker.delegate = self
            guard let top = topViewController() else { finishOpenPanel(nil); return }
            top.present(picker, animated: true)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            finishOpenPanel(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            finishOpenPanel(nil)
        }

        // MARK: Алёрты

        @discardableResult
        private func presentAlert(_ alert: UIAlertController) -> Bool {
            guard let top = topViewController() else { return false }
            top.present(alert, animated: true)
            return true
        }

        private func topViewController() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let windows = scenes.flatMap { $0.windows }
            let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
            var top = window?.rootViewController
            while let presented = top?.presentedViewController {
                top = presented
            }
            if let navigation = top as? UINavigationController {
                top = navigation.visibleViewController ?? navigation
            }
            if let tab = top as? UITabBarController {
                top = tab.selectedViewController ?? tab
            }
            return top
        }
    }
}

// MARK: - Стеклянный header

private struct WebHeader: View {
    let title: String
    let isWebApp: Bool
    let isLoading: Bool
    let progress: Double
    let reduceMotion: Bool
    let onBack: () -> Void
    let onReload: () -> Void
    let onClose: () -> Void

    private var subtitle: String {
        isWebApp ? "Веб-режим Sandi" : "Sandi · веб-страница"
    }

    var body: some View {
        VStack(spacing: 6) {
            GlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    GlassIconButton(systemName: "chevron.left", size: 42, action: onBack)
                        .accessibilityLabel("Назад")
                    titleCapsule
                    GlassIconButton(systemName: "arrow.clockwise", size: 42, action: onReload)
                        .accessibilityLabel("Обновить страницу")
                    if isWebApp {
                        GlassIconButton(systemName: "xmark", size: 42, action: onClose)
                            .accessibilityLabel("Закрыть веб-режим")
                    }
                }
            }
            if isLoading {
                WebProgressBar(progress: progress, reduceMotion: reduceMotion)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(
            LinearGradient(
                colors: [Sandi.bg.opacity(0.94), Sandi.bg.opacity(0.82), Sandi.bg.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        )
        .animation(reduceMotion ? nil : Motion.appear, value: isLoading)
    }

    private var titleCapsule: some View {
        HStack(spacing: 8) {
            Image(systemName: isWebApp ? "safari.fill" : "globe")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sandi.accent3)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if isLoading {
                ProgressView()
                    .tint(Sandi.accent3)
                    .scaleEffect(0.72)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCapsule()
    }
}

// MARK: - Тонкая полоса загрузки

private struct WebProgressBar: View {
    let progress: Double
    let reduceMotion: Bool

    private var fraction: CGFloat {
        CGFloat(min(max(progress, 0), 1))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Sandi.accent, Sandi.accent2, Sandi.accent3],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(10, geometry.size.width * fraction))
                    .shadow(color: Sandi.accent.opacity(0.55), radius: 5, x: 0, y: 0)
            }
        }
        .frame(height: 3)
        .animation(reduceMotion ? nil : Animation.easeOut(duration: 0.22), value: progress)
        .accessibilityHidden(true)
    }
}

// MARK: - Вспомогательное (без приватных API)

private enum WebScreenSupport {
    /// Веб-приложение Sandi: /app/ (в т.ч. с хэшем/параметрами) или адрес из SandiConfig.webApp.
    static func isWebAppURL(_ urlString: String) -> Bool {
        guard !urlString.isEmpty else { return false }
        return urlString.hasPrefix(SandiConfig.webApp) || urlString.contains("/app/")
    }

    /// Безопасный JS-литерал строки: JSON-экранирование, токен не попадает в логи.
    static func jsStringLiteral(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value]),
           let json = String(data: data, encoding: .utf8),
           json.count >= 2 {
            return String(json.dropFirst().dropLast())
        }
        var escaped = value
        escaped = escaped.replacingOccurrences(of: "\\", with: "\\\\")
        escaped = escaped.replacingOccurrences(of: "\"", with: "\\\"")
        escaped = escaped.replacingOccurrences(of: "'", with: "\\'")
        escaped = escaped.replacingOccurrences(of: "\n", with: "\\n")
        escaped = escaped.replacingOccurrences(of: "\r", with: "\\r")
        escaped = escaped.replacingOccurrences(of: "\u{2028}", with: "\\u2028")
        escaped = escaped.replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return "\"" + escaped + "\""
    }

    static func friendlyError(_ error: NSError) -> String {
        guard error.domain == NSURLErrorDomain else {
            return "Не удалось загрузить страницу. Попробуйте ещё раз."
        }
        let code = error.code
        if code == NSURLErrorNotConnectedToInternet || code == NSURLErrorNetworkConnectionLost || code == NSURLErrorDataNotAllowed {
            return "Нет подключения к интернету. Проверьте сеть и попробуйте снова."
        }
        if code == NSURLErrorTimedOut {
            return "Сервер Sandi отвечает слишком долго. Попробуйте ещё раз."
        }
        if code == NSURLErrorCannotFindHost || code == NSURLErrorCannotConnectToHost || code == NSURLErrorDNSLookupFailed || code == NSURLErrorInternationalRoamingOff {
            return "Не удалось подключиться к серверу Sandi. Проверьте интернет и попробуйте ещё раз."
        }
        if code == NSURLErrorSecureConnectionFailed || code == NSURLErrorServerCertificateUntrusted || code == NSURLErrorServerCertificateHasBadDate || code == NSURLErrorServerCertificateNotYetValid || code == NSURLErrorServerCertificateHasUnknownRoot {
            return "Не удалось установить защищённое соединение с сервером Sandi."
        }
        return "Не удалось загрузить страницу. Проверьте интернет и попробуйте ещё раз."
    }
}


// MARK: - Аудиосессия для звонков/голосовых в веб-режиме (как в старой оболочке)

private enum WebAudio {
    static func activate() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try? s.setActive(true)
    }
    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
