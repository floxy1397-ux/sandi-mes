import SwiftUI
import UIKit
import Foundation
import SceneKit
import QuartzCore
import CoreGraphics

// MARK: - Нативный 3D-просмотр подарка
//
// Полноэкранный лист: объёмная коллекционная карточка с PNG-артом подарка
// (SceneKit: SCNShape-«плита» с металлической окантовкой, SCNPlane-слои с
// текстурой/бликом/свечением, PBR-среда и три источника света, искры и
// параллакс). Вращение — UIPanGestureRecognizer с инерцией, автоповорот по Y
// (~14°/с) при бездействии, щипок — масштаб, двойное касание — сброс.
// Reduce Motion: без автоповорота/инерции/дыхания, рендер ставится на паузу,
// когда карточка в покое; вращение остаётся только ручным.
//
// Публичный API: `Gift3DView(giftId:)` (окружение — `AppModel` через
// `.environmentObject(model)`), например:
//     .sheet(item: $gift3D) { id in Gift3DView(giftId: id).environmentObject(model) }
//
// Скины и фоны: `Gift3DView(giftId:initialSkin:initialBackdrop:)`. Внутри —
// компактный выбор 14 скинов и 20 фонов; текстура карточки пересобирается
// через `GiftSkinEngine.image`, а кант/искры/свечение/фон — из `Gift3DTheme`.

struct Gift3DView: View {
    let giftId: String
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @State private var currentSkin: String
    @State private var currentBackdrop: String
    @State private var themeArt: UIImage? = nil
    @State private var themeArtKey: String = ""
    @State private var appeared = false
    @State private var autoRotate = true
    @State private var resetToken = 0
    @State private var hintVisible = true
    @State private var loadAttempted = false
    @State private var leavePending = false

    init(giftId: String, initialSkin: String = "classic", initialBackdrop: String = "") {
        self.giftId = giftId
        _currentSkin = State(initialValue: GiftSkinEngine.skin(initialSkin).id)
        _currentBackdrop = State(initialValue: initialBackdrop.isEmpty ? "classic" : GiftSkinEngine.backdrop(initialBackdrop).id)
    }

    // MARK: Body

    var body: some View {
        ZStack {
            Gift3DBackdrop(rarity: gift.map { Sandi.rarityColor($0.rarity) } ?? Sandi.muted, theme: backdropTheme)
                .ignoresSafeArea()
            mainContent
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .task { await loadGiftIfNeeded() }
        .onAppear {
            if reduceMotion { autoRotate = false }
            guard !appeared else { return }
            Haptics.light()
            withAnimation(reduceMotion ? nil : Motion.appear) { appeared = true }
        }
        .onChange(of: reduceMotion) { _, isReduced in
            if isReduced { autoRotate = false }
        }
    }

    // MARK: Производные значения

    private var gift: GiftDef? {
        if let found = model.giftDef(giftId) { return found }
        return model.gifts.first(where: { $0.id == giftId })
    }

    private var isLoadingGift: Bool {
        !loadAttempted || (model.gifts.isEmpty && model.giftsLoading)
    }

    private var topSubtitle: String {
        if let gift { return gift.title }
        return isLoadingGift ? "Загружаем подарок…" : "Подарок недоступен"
    }

    private var topTint: Color {
        if let gift { return Sandi.rarityColor(gift.rarity) }
        return isLoadingGift ? Sandi.accent3 : Sandi.danger
    }

    /// Тема сцены/фона для текущих скина и фона (даже пока подарок ещё грузится).
    private var backdropTheme: Gift3DTheme {
        Gift3DTheme.make(rarity: gift?.rarity ?? "", skinId: currentSkin, backdropId: currentBackdrop)
    }

    private func themeKey(for gift: GiftDef) -> String {
        "\(gift.id)|\(currentSkin)|\(currentBackdrop)"
    }

    @ViewBuilder
    private var mainContent: some View {
        if let gift {
            loaded(gift)
        } else if isLoadingGift {
            loadingView
        } else {
            missingView
        }
    }

    private var topBar: some View {
        Gift3DTopBar(
            title: "3D-просмотр",
            subtitle: topSubtitle,
            tint: topTint,
            onClose: { dismiss() }
        )
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(Gift3DTopScrim())
    }

    // MARK: Загруженный подарок

    private func loaded(_ gift: GiftDef) -> some View {
        let palette = Gift3DPalette(gift: gift)
        let theme = Gift3DTheme.make(rarity: gift.rarity, skinId: currentSkin, backdropId: currentBackdrop)
        let baseArt = Gift3DArt.artImage(for: gift, giftId: giftId, palette: palette)
        let art = themeArt ?? baseArt
        let rarity = Sandi.rarityColor(gift.rarity)
        let key = themeKey(for: gift)
        let artKey = themeArtKey == key ? "theme" : "base"
        return VStack(spacing: 0) {
            stage(gift: gift, art: art, palette: palette, rarity: rarity, theme: theme, artKey: artKey)
                .frame(maxWidth: 640, minHeight: 150, maxHeight: .infinity)
            infoPanel(gift: gift, rarity: rarity)
                .padding(.horizontal, 18)
                .padding(.top, 2)
                .padding(.bottom, 6)
                .frame(maxWidth: 560)
            Color.clear.frame(height: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(appeared ? 1 : 0)
        .scaleEffect(reduceMotion ? 1 : (appeared ? 1 : 0.965))
        .task(id: key) {
            await loadThemeArt(for: gift)
        }
    }

    private func stage(gift: GiftDef, art: UIImage, palette: Gift3DPalette, rarity: Color, theme: Gift3DTheme, artKey: String) -> some View {
        ZStack {
            Gift3DStageAura(rarity: theme.glowColor, reduceMotion: reduceMotion)
                .allowsHitTesting(false)
            GiftSceneKitView(
                gift: gift,
                texture: art,
                palette: palette,
                theme: theme,
                renderKey: theme.key + "|" + artKey,
                autoRotate: autoRotate && !reduceMotion,
                reduceMotion: reduceMotion,
                resetToken: resetToken,
                onInteract: { hintVisible = false }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("3D-модель подарка «\(gift.title)»"))
            .accessibilityHint(Text("Потяните, чтобы повернуть. Щипок — приблизить, двойное касание — сбросить."))
        }
        .overlay(alignment: .bottom) {
            if hintVisible {
                Gift3DHint()
                    .padding(.bottom, 4)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? nil : Motion.soft, value: hintVisible)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func infoPanel(gift: GiftDef, rarity: Color) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(gift.title)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.74)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 7) {
                        RarityPill(rarity: gift.rarity)
                        nativeTag
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Gift3DPricePill(price: gift.price)
                    .fixedSize(horizontal: true, vertical: false)
            }
            factsRow(gift: gift)
            themePicker(tint: rarity)
            controls(rarity: rarity)
            if reduceMotion {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.top, 1)
                    Text("Автоповорот выключен: в системе включено «Уменьшение движения». Вращайте подарок вручную.")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Sandi.faint)
                .padding(.horizontal, 2)
            }
        }
        .padding(16)
        .sandiGlassCard(radius: 28, tint: rarity.opacity(0.10))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [rarity.opacity(0.42), Color.white.opacity(0.08), rarity.opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
        .shadow(color: Color.black.opacity(0.32), radius: 20, x: 0, y: 10)
    }

    private var nativeTag: some View {
        HStack(spacing: 4) {
            Image(systemName: "cube.transparent.fill")
                .font(.system(size: 9, weight: .bold))
            Text("3D")
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .tracking(0.4)
        }
        .foregroundStyle(Sandi.accent3)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(Capsule().fill(Sandi.accent3.opacity(0.11)))
        .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.28), lineWidth: 0.7))
        .accessibilityLabel(Text("Нативный 3D-просмотр"))
    }

    private func factsRow(gift: GiftDef) -> some View {
        HStack(spacing: 8) {
            Gift3DFactTile(title: "Тираж", value: Fmt.num(gift.supply))
            Gift3DFactTile(title: "Выпущено", value: Fmt.num(gift.issued))
            Gift3DFactTile(
                title: "Осталось",
                value: Fmt.num(gift.left),
                accent: gift.left > 0 ? Sandi.success : Sandi.danger
            )
        }
    }

    private func controls(rarity: Color) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Gift3DPillButton(
                    icon: "arrow.triangle.2.circlepath",
                    title: "Автоповорот",
                    isOn: autoRotate && !reduceMotion,
                    tint: rarity,
                    enabled: !reduceMotion,
                    showsIndicator: true
                ) {
                    toggleAutoRotate()
                }
                Gift3DPillButton(
                    icon: "arrow.counterclockwise",
                    title: "Сбросить",
                    tint: rarity
                ) {
                    resetScene()
                }
            }
            PrimaryButton(title: "Подарить", systemImage: "gift.fill") {
                openGiftDetails()
            }
        }
    }

    // MARK: Скин и фон

    private func themePicker(tint: Color) -> some View {
        let skin = GiftSkinEngine.skin(currentSkin)
        let backdrop = GiftSkinEngine.backdrop(currentBackdrop)
        let skinChips = GiftSkinEngine.skins.map { Gift3DThemeChipItem(id: $0.id, name: $0.name, from: $0.from, to: $0.to, isSkin: true) }
        let backdropChips = GiftSkinEngine.backdrops.map { Gift3DThemeChipItem(id: $0.id, name: $0.name, from: $0.from, to: $0.to, isSkin: false) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(tint)
                Text("Скин: \(skin.name)")
                    .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                Text("· Фон: \(backdrop.name)")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            Gift3DThemeChips(title: "Скин", items: skinChips, selectedId: currentSkin, tint: tint) { id in
                selectSkin(id)
            }
            Gift3DThemeChips(title: "Фон", items: backdropChips, selectedId: currentBackdrop, tint: tint) { id in
                selectBackdrop(id)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func selectSkin(_ id: String) {
        let next = GiftSkinEngine.skin(id).id
        guard next != currentSkin else { return }
        withAnimation(reduceMotion ? nil : Motion.soft) { currentSkin = next }
    }

    private func selectBackdrop(_ id: String) {
        let next = GiftSkinEngine.backdrop(id).id
        guard next != currentBackdrop else { return }
        withAnimation(reduceMotion ? nil : Motion.soft) { currentBackdrop = next }
    }

    /// Пересобирает текстуру карточки под текущий скин/фон (в фоне), не блокируя UI.
    private func loadThemeArt(for gift: GiftDef) async {
        let key = themeKey(for: gift)
        if themeArtKey == key { return }
        let gid = gift.id
        let modelId = gift.model
        let skin = currentSkin
        let backdrop = currentBackdrop
        let rendered: UIImage? = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let image = GiftSkinEngine.image(giftId: gid, model: modelId, skinId: skin, backdropId: backdrop, size: 256)
                continuation.resume(returning: image)
            }
        }
        guard !Task.isCancelled else { return }
        Task { @MainActor in
            guard themeKey(for: gift) == key else { return }
            themeArt = rendered
            themeArtKey = key
        }
    }

    // MARK: Служебные состояния

    private var loadingView: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.14)).frame(width: 68, height: 68)
                ProgressView().tint(Sandi.accent)
            }
            Text("Собираем 3D-подарок…")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.muted)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var missingView: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 12) {
                ZStack {
                    Circle().fill(Sandi.danger.opacity(0.13)).frame(width: 64, height: 64)
                    Image(systemName: "cube.transparent")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Sandi.danger.opacity(0.9))
                }
                ErrorBanner(text: model.giftsError ?? "Подарок не найден. Возможно, витрина обновилась — закройте просмотр и откройте подарок из витрины.")
                SoftButton(title: "Закрыть", systemImage: "xmark") {
                    dismiss()
                }
            }
            .padding(16)
            .sandiGlassCard(radius: 28)
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: 520)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Действия

    private func loadGiftIfNeeded() async {
        if gift != nil {
            loadAttempted = true
            return
        }
        if model.giftsLoading {
            loadAttempted = true
            return
        }
        guard !loadAttempted else { return }
        loadAttempted = true
        await model.loadCoins()
    }

    private func toggleAutoRotate() {
        guard !reduceMotion else { return }
        autoRotate.toggle()
    }

    private func resetScene() {
        resetToken += 1
    }

    /// «Подарить»: закрываем лист и через 0.35 c открываем нативную карточку подарка
    /// (push из sheet невозможен). Если экран подарка уже открыт под листом — просто закрываемся.
    private func openGiftDetails() {
        guard !leavePending else { return }
        leavePending = true
        let target = giftId
        let appModel = model
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if case .gift(let topId)? = appModel.path.last, topId == target { return }
            guard appModel.giftDef(target) != nil else { return }
            appModel.push(.gift(target))
        }
    }
}

// MARK: - Фон листа и декоративные слои

/// Тёмный градиент Sandi + свечение редкости + цветовые пятна выбранных скина/фона.
private struct Gift3DBackdrop: View {
    let rarity: Color
    let theme: Gift3DTheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "050813"), Color(hex: "0A1024"), Color(hex: "070A16")],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [theme.glowColor.opacity(0.34), theme.glowColor.opacity(0.12), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.36),
                startRadius: 10,
                endRadius: 440
            )
            RadialGradient(
                colors: [Color(uiColor: theme.backdropFrom).opacity(0.38), Color.clear],
                center: UnitPoint(x: 0.02, y: 0.06),
                startRadius: 20,
                endRadius: 380
            )
            RadialGradient(
                colors: [Color(uiColor: theme.backdropTo).opacity(0.34), Color.clear],
                center: UnitPoint(x: 0.98, y: 0.82),
                startRadius: 20,
                endRadius: 400
            )
            RadialGradient(
                colors: [rarity.opacity(0.20), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.08),
                startRadius: 10,
                endRadius: 320
            )
            RadialGradient(
                colors: [Color.clear, Color.black.opacity(0.46)],
                center: .center,
                startRadius: 180,
                endRadius: 560
            )
        }
    }
}

/// Мягкая подложка под шапкой, чтобы заголовок читался на любом фоне.
private struct Gift3DTopScrim: View {
    var body: some View {
        LinearGradient(
            colors: [Sandi.bg.opacity(0.95), Sandi.bg.opacity(0.72), Sandi.bg.opacity(0.0)],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}

/// Свечение/кольца/«пол» под 3D-карточкой. Дышит, если Reduce Motion выключен.
private struct Gift3DStageAura: View {
    let rarity: Color
    let reduceMotion: Bool
    @State private var breathe = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                RadialGradient(
                    colors: [rarity.opacity(0.46), rarity.opacity(0.18), Color.clear],
                    center: .center,
                    startRadius: side * 0.03,
                    endRadius: side * 0.62
                )
                .frame(width: side * 1.12, height: side * 1.12)
                .scaleEffect(breathe ? 1.05 : 0.95)
                .opacity(breathe ? 1.0 : 0.82)

                Circle()
                    .strokeBorder(rarity.opacity(0.22), lineWidth: 1)
                    .frame(width: side * 0.72, height: side * 0.72)
                    .scaleEffect(breathe ? 1.04 : 0.97)
                    .opacity(breathe ? 0.9 : 0.55)

                Circle()
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                    .frame(width: side * 0.88, height: side * 0.88)
                    .scaleEffect(breathe ? 0.98 : 1.02)

                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [Color.black.opacity(0.55), Color.black.opacity(0.0)],
                            center: .center,
                            startRadius: 0,
                            endRadius: side * 0.26
                        )
                    )
                    .frame(width: side * 0.62, height: side * 0.15)
                    .offset(y: side * 0.34)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.6).repeatForever(autoreverses: true)) { breathe = true }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                breathe = false
            } else {
                withAnimation(.easeInOut(duration: 4.6).repeatForever(autoreverses: true)) { breathe = true }
            }
        }
    }
}

/// Подсказка поверх сцены: «Потяни, чтобы повернуть» + подсказка по жестам.
private struct Gift3DHint: View {
    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "hand.draw.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text("Потяни, чтобы повернуть")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Sandi.text.opacity(0.95))
            .padding(.horizontal, 13)
            .frame(height: 36)
            .sandiGlassCapsule()

            Text("Щипок — масштаб · двойное касание — сброс")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(Color.black.opacity(0.32)))
        }
    }
}

// MARK: - Шапка

private struct Gift3DTopBar: View {
    let title: String
    let subtitle: String
    let tint: Color
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.16))
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tint.opacity(0.38), lineWidth: 0.8)
                Image(systemName: "cube.transparent.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 36, height: 36)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            Spacer(minLength: 6)
            Gift3DCloseButton(action: onClose)
        }
    }
}

/// Стеклянная капсула «Закрыть» (haptic — как у GlassIconButton).
private struct Gift3DCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .bold))
                Text("Закрыть")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Sandi.text)
            .padding(.horizontal, 13)
            .frame(height: 38)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.94))
        .sandiGlassCapsule(interactive: true)
        .accessibilityLabel(Text("Закрыть 3D-просмотр"))
    }
}

// MARK: - Мелкие элементы панели

private struct Gift3DPricePill: View {
    let price: Int

    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Sandi.gold, Color(hex: "FF9F43")], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text("S")
                    .font(.system(size: 8, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: "4A2B00"))
            }
            .frame(width: 14, height: 14)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6))
            .accessibilityHidden(true)

            Text("\(Fmt.num(price)) scoins")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.gold)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Capsule(style: .continuous).fill(Sandi.gold.opacity(0.13)))
        .overlay(Capsule(style: .continuous).strokeBorder(Sandi.gold.opacity(0.32), lineWidth: 0.8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Цена \(Fmt.num(price)) scoins"))
    }
}

private struct Gift3DFactTile: View {
    let title: String
    let value: String
    var accent: Color = Sandi.text

    var body: some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Sandi.faint)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title): \(value)"))
    }
}

/// Стеклянная кнопка-пилюля: «Автоповорот» (с индикатором) и «Сбросить».
private struct Gift3DPillButton: View {
    let icon: String
    let title: String
    var isOn: Bool = false
    var tint: Color = Sandi.accent
    var enabled: Bool = true
    var showsIndicator: Bool = false
    let action: () -> Void

    var body: some View {
        if showsIndicator {
            button.accessibilityValue(Text(verbatim: isOn ? "включён" : "выключен"))
        } else {
            button
        }
    }

    private var button: some View {
        Button {
            guard enabled else { return }
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isOn ? tint : Sandi.text.opacity(0.92))
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.text.opacity(enabled ? 0.95 : 0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                if showsIndicator {
                    Circle()
                        .fill(isOn ? tint : Sandi.faint.opacity(0.55))
                        .frame(width: 6, height: 6)
                        .shadow(color: isOn ? tint.opacity(0.85) : Color.clear, radius: 4)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .sandiGlassCapsule(tint: isOn ? tint.opacity(0.30) : nil, interactive: enabled)
        .opacity(enabled ? 1 : 0.55)
        .disabled(!enabled)
        .accessibilityLabel(Text(title))
    }
}

// MARK: - Тема 3D-сцены: скин + фон

/// Цвета, которые скин/фон задают сцене: свечение (halo/aura/искры/фон),
/// кант карточки и оттенки задника. Текстура арта приходит отдельно.
private struct Gift3DTheme {
    let skinId: String
    let backdropId: String
    let glow: UIColor
    let rim: UIColor
    let backdropFrom: UIColor
    let backdropTo: UIColor

    var key: String { "\(skinId)|\(backdropId)" }
    var glowColor: Color { Color(uiColor: glow) }

    static func make(rarity: String, skinId: String, backdropId: String) -> Gift3DTheme {
        let skin = GiftSkinEngine.skin(skinId)
        let backdrop = GiftSkinEngine.backdrop(backdropId)
        let rarityColor = Gift3DPalette.rarityColor(rarity)
        let skinIsClassic = skin.id == "classic"
        let backdropIsClassic = backdrop.id == "classic"

        let skinFrom = Gift3DPalette.hexColor(skin.from, fallback: rarityColor)
        let skinTo = Gift3DPalette.hexColor(skin.to, fallback: rarityColor)
        let skinTint = GiftSkinEngine.skinTintColor(skin.id)
        let backdropFrom = Gift3DPalette.hexColor(backdrop.from, fallback: rarityColor)
        let backdropTo = Gift3DPalette.hexColor(backdrop.to, fallback: rarityColor)

        // Свечение: классика+классика — редкость подарка (как раньше);
        // иначе вклад дают скин и/или фон.
        let glow: UIColor
        if skinIsClassic && backdropIsClassic {
            glow = rarityColor
        } else if skinIsClassic {
            glow = backdropTo
        } else if backdropIsClassic {
            glow = GiftSkinEngine.skinGlowColor(skin.id)
        } else {
            glow = Gift3DPalette.mixColor(GiftSkinEngine.skinGlowColor(skin.id), backdropTo, 0.5)
        }

        // Кант: классический скин — золото (как в оригинале), иначе tint скина.
        let rim: UIColor = skinIsClassic ? Gift3DPalette.hexColor("F6C453", fallback: rarityColor) : skinTint

        // Оттенки задника: фон важнее, затем скин; классика+классика — цвета фона.
        let from: UIColor
        let to: UIColor
        if !backdropIsClassic {
            from = backdropFrom
            to = backdropTo
        } else if !skinIsClassic {
            from = skinFrom
            to = skinTo
        } else {
            from = backdropFrom
            to = backdropTo
        }

        return Gift3DTheme(
            skinId: skin.id,
            backdropId: backdrop.id,
            glow: glow,
            rim: rim,
            backdropFrom: from,
            backdropTo: to
        )
    }
}

/// Один чип выбора скина/фона (свотч-градиент).
private struct Gift3DThemeChipItem: Identifiable {
    let id: String
    let name: String
    let from: String
    let to: String
    let isSkin: Bool
}

/// Компактная горизонтальная лента чипов: 14 скинов (скруглённые квадраты)
/// или 20 фонов (кружки). Подпись выбранного — в `themePicker`.
private struct Gift3DThemeChips: View {
    let title: String
    let items: [Gift3DThemeChipItem]
    let selectedId: String
    let tint: Color
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .frame(width: 28, alignment: .leading)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(items) { item in
                            Button {
                                Haptics.selection()
                                onSelect(item.id)
                            } label: {
                                chip(item)
                            }
                            .buttonStyle(.plain)
                            .id(item.id)
                            .accessibilityLabel(Text("\(title): \(item.name)"))
                            .accessibilityAddTraits(item.id == selectedId ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.trailing, 4)
                }
                .onAppear {
                    proxy.scrollTo(selectedId, anchor: .center)
                }
                .onChange(of: selectedId) { _, newValue in
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        }
    }

    private func chip(_ item: Gift3DThemeChipItem) -> some View {
        let selected = item.id == selectedId
        let fromColor = Color(uiColor: GiftSkinEngine.uiColor(hex: item.from))
        let toColor = Color(uiColor: GiftSkinEngine.uiColor(hex: item.to))
        return ZStack {
            if item.isSkin {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [fromColor, toColor], startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                Circle()
                    .fill(LinearGradient(colors: [fromColor, toColor], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.65), radius: 2, x: 0, y: 1)
            }
        }
        .frame(width: 28, height: 28)
        .overlay {
            if item.isSkin {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Color.white : Color.white.opacity(0.18), lineWidth: selected ? 2 : 0.8)
            } else {
                Circle()
                    .strokeBorder(selected ? Color.white : Color.white.opacity(0.18), lineWidth: selected ? 2 : 0.8)
            }
        }
        .scaleEffect(selected ? 1.08 : 1)
        .opacity(selected ? 1 : 0.72)
        .shadow(color: selected ? tint.opacity(0.60) : Color.clear, radius: 5)
        .frame(width: 32, height: 32)
    }
}

// MARK: - SceneKit: UIViewRepresentable и координатор

private struct GiftSceneKitView: UIViewRepresentable {
    let gift: GiftDef
    let texture: UIImage
    let palette: Gift3DPalette
    let theme: Gift3DTheme
    let renderKey: String
    let autoRotate: Bool
    let reduceMotion: Bool
    let resetToken: Int
    let onInteract: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SCNView {
        context.coordinator.makeView()
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.sync(with: self)
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    /// Владеет сценой, жестами и покадровой анимацией. Все изменения SceneKit-графа —
    /// в `renderer(_:updateAtTime:)`; состояние SwiftUI трогаем только из жестов (main).
    final class Coordinator: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
        var parent: GiftSceneKitView

        private var view: SCNView?
        private var nodes: Gift3DSceneNodes?
        private var renderingActive = false
        private var pauseWorkItem: DispatchWorkItem?

        private var autoRotate: Bool
        private var reduceMotion: Bool
        private var lastResetToken: Int
        private var lastRenderKey: String

        private var yaw: Float = Gift3DTuning.homeYaw
        private var tilt: Float = 0
        private var yawVelocity: Float = 0
        private var tiltVelocity: Float = 0
        private var zoom: Float = 1
        private var zoomTarget: Float = 1
        private var autoCurrent: Float = 0

        private var lastUpdateTime: CFTimeInterval = 0
        private var lastInteractionTime: CFTimeInterval = 0
        private var hasStarted = false
        private var didInteract = false

        private var dragging = false
        private var pinching = false
        private var pinchStartZoom: Float = 1
        private var lastPanTranslation = CGPoint.zero

        private var resetting = false
        private var resetStartTime: CFTimeInterval = 0
        private var resetStartYaw: Float = 0
        private var resetTargetYaw: Float = 0
        private var resetStartTilt: Float = 0
        private var resetStartZoom: Float = 1

        init(parent: GiftSceneKitView) {
            self.parent = parent
            self.autoRotate = parent.autoRotate
            self.reduceMotion = parent.reduceMotion
            self.lastResetToken = parent.resetToken
            self.lastRenderKey = parent.renderKey
            super.init()
        }

        // MARK: Создание вью

        func makeView() -> SCNView {
            let scnView = SCNView(frame: .zero, options: nil)
            scnView.backgroundColor = .clear
            scnView.isOpaque = false
            scnView.allowsCameraControl = false
            scnView.autoenablesDefaultLighting = false
            scnView.showsStatistics = false
            scnView.antialiasingMode = .multisampling4X
            scnView.preferredFramesPerSecond = 120
            scnView.isPlaying = true
            scnView.loops = true
            scnView.rendersContinuously = true
            scnView.isUserInteractionEnabled = true
            scnView.isMultipleTouchEnabled = true

            let built = Gift3DSceneFactory.make(gift: parent.gift, texture: parent.texture, palette: parent.palette)
            nodes = built
            scnView.scene = built.scene
            scnView.pointOfView = built.cameraNode
            scnView.delegate = self
            view = scnView
            renderingActive = true
            applyAppearance(theme: parent.theme, texture: parent.texture)

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            pinch.delegate = self
            let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
            doubleTap.numberOfTapsRequired = 2
            let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
            singleTap.require(toFail: doubleTap)
            scnView.addGestureRecognizer(pan)
            scnView.addGestureRecognizer(pinch)
            scnView.addGestureRecognizer(doubleTap)
            scnView.addGestureRecognizer(singleTap)

            yaw = Gift3DTuning.homeYaw
            tilt = 0
            zoom = 1
            zoomTarget = 1
            let now = CACurrentMediaTime()
            lastUpdateTime = now
            lastInteractionTime = now
            hasStarted = true
            applyVisualState(at: now)
            if reduceMotion { schedulePauseIfNeeded() }
            return scnView
        }

        func sync(with newParent: GiftSceneKitView) {
            parent = newParent
            let newReduce = newParent.reduceMotion
            let newAuto = newParent.autoRotate

            if newReduce != reduceMotion {
                reduceMotion = newReduce
                if newReduce {
                    yawVelocity = 0
                    tiltVelocity = 0
                    autoCurrent = 0
                    zoom = zoomTarget
                    schedulePauseIfNeeded()
                } else {
                    pauseWorkItem?.cancel()
                    pauseWorkItem = nil
                    resumeRendering()
                    lastInteractionTime = CACurrentMediaTime()
                }
            }
            autoRotate = newAuto

            if newParent.resetToken != lastResetToken {
                lastResetToken = newParent.resetToken
                requestReset()
            }

            if newParent.renderKey != lastRenderKey {
                lastRenderKey = newParent.renderKey
                applyAppearance(theme: newParent.theme, texture: newParent.texture)
            }
        }

        /// Обновляет текстуру арта, кант, свечение (halo/aura) и искры под скин/фон.
        /// Вращение/масштаб/жесты при этом не сбрасываются.
        private func applyAppearance(theme: Gift3DTheme, texture: UIImage) {
            guard let nodes else { return }

            if let artMaterial = (nodes.artNode.geometry as? SCNPlane)?.materials.first {
                artMaterial.diffuse.contents = texture
            }
            nodes.bodyMaterial.diffuse.contents = theme.rim

            let glowImage = Gift3DArt.radialGlowImage(color: theme.glow, size: 256)
            if let haloMaterial = (nodes.haloNode.geometry as? SCNPlane)?.materials.first {
                haloMaterial.diffuse.contents = glowImage
            }
            if let auraMaterial = (nodes.auraNode.geometry as? SCNPlane)?.materials.first {
                auraMaterial.diffuse.contents = glowImage
            }

            let tintedSparkle = Gift3DArt.sparkleImage(color: theme.glow, size: 64)
            let whiteSparkle = Gift3DArt.sparkleImage(color: UIColor.white, size: 64)
            for (index, sparkle) in nodes.sparkles.enumerated() {
                if let material = (sparkle.node.geometry as? SCNPlane)?.materials.first {
                    material.diffuse.contents = index % 3 == 0 ? tintedSparkle : whiteSparkle
                }
            }

            // Reduce Motion: сцена на паузе — на время обновления текстур будим рендер,
            // чтобы новый скин/фон реально отрисовался, затем снова ставим на паузу.
            if reduceMotion {
                resumeRendering()
                schedulePauseIfNeeded()
            }
        }

        func teardown() {
            pauseWorkItem?.cancel()
            pauseWorkItem = nil
            dragging = false
            pinching = false
            resetting = false
            if let view {
                view.delegate = nil
                view.isPlaying = false
                view.rendersContinuously = false
                view.scene = nil
                view.pointOfView = nil
                if let gestures = view.gestureRecognizers {
                    for gesture in gestures { view.removeGestureRecognizer(gesture) }
                }
            }
            renderingActive = false
            view = nil
            nodes = nil
        }

        // MARK: Рендер-цикл

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            guard nodes != nil else { return }
            let now = CACurrentMediaTime()
            if !hasStarted {
                hasStarted = true
                lastUpdateTime = now
                lastInteractionTime = now
            }
            let dt = Float(min(max(now - lastUpdateTime, 0), 0.05))
            lastUpdateTime = now
            let idle = now - lastInteractionTime
            let interacting = dragging || pinching

            if resetting {
                let progress = min(max((now - resetStartTime) / Gift3DTuning.resetDuration, 0), 1)
                let eased = 1 - pow(1 - progress, 3)
                let f = Float(eased)
                yaw = resetStartYaw + (resetTargetYaw - resetStartYaw) * f
                tilt = resetStartTilt * (1 - f)
                zoom = resetStartZoom + (1 - resetStartZoom) * f
                zoomTarget = 1
                yawVelocity = 0
                tiltVelocity = 0
                autoCurrent = 0
                if progress >= 1 {
                    resetting = false
                    yaw = resetTargetYaw
                    tilt = 0
                    zoom = 1
                    zoomTarget = 1
                    lastInteractionTime = now
                }
            } else if reduceMotion {
                // Только ручное вращение: без инерции, автоповорота и «дыхания».
                yawVelocity = 0
                tiltVelocity = 0
                autoCurrent = 0
                zoom = zoomTarget
                tilt = clampTilt(tilt)
            } else {
                if !interacting {
                    // Инерция после броска.
                    yaw += yawVelocity * dt
                    tilt = clampTilt(tilt + tiltVelocity * dt)
                    let yawDecay = Float(exp(-Double(dt) * Double(Gift3DTuning.yawDecay)))
                    let tiltDecay = Float(exp(-Double(dt) * Double(Gift3DTuning.tiltDecay)))
                    yawVelocity *= yawDecay
                    tiltVelocity *= tiltDecay
                    if abs(yawVelocity) < 0.012 { yawVelocity = 0 }
                    if abs(tiltVelocity) < 0.012 { tiltVelocity = 0 }
                    // Когда бросок затих — мягко выравниваем наклон.
                    if abs(tiltVelocity) < 0.05, idle > Gift3DTuning.idleBeforeAuto {
                        let k = Float(min(1.0, Double(dt) * 1.7))
                        tilt += (0 - tilt) * k
                    }
                }
                tilt = clampTilt(tilt)

                // Медленный автоповорот по Y (~14.3°/с) после паузы бездействия.
                let wantsAuto = autoRotate && !interacting && idle > Gift3DTuning.idleBeforeAuto
                let targetAuto: Float = wantsAuto ? Gift3DTuning.autoSpeed : 0
                let blend = Float(min(1.0, Double(dt) * 2.6))
                autoCurrent += (targetAuto - autoCurrent) * blend
                if !interacting {
                    yaw += autoCurrent * dt
                }

                let zoomBlend = Float(min(1.0, Double(dt) * 11.0))
                zoom += (zoomTarget - zoom) * zoomBlend
            }

            applyVisualState(at: now)
        }

        /// Переносит состояние (yaw/tilt/zoom) в граф сцены + «дыхание», параллакс,
        /// пульсацию свечения, ход блика и орбиту искр. При Reduce Motion — статично.
        private func applyVisualState(at now: CFTimeInterval) {
            guard let nodes else { return }
            let t = reduceMotion ? 0.0 : now

            let breathTilt = Float(sin(t * 0.55)) * 0.018
            let breathRoll = Float(sin(t * 0.41)) * 0.022
            let floatY = Float(sin(t * 0.82)) * 0.045
            nodes.cardRoot.eulerAngles = SCNVector3(x: tilt + breathTilt, y: yaw, z: breathRoll)
            nodes.cardRoot.position = SCNVector3(x: 0, y: floatY, z: 0)
            nodes.cardRoot.scale = SCNVector3(x: zoom, y: zoom, z: zoom)

            // Лёгкий параллакс камеры: сцена «дышит» вокруг карточки, глубина играет.
            let swayX = Float(sin(t * 0.27)) * 0.08 + tilt * 0.05
            let swayY = Float(sin(t * 0.34)) * 0.05
            nodes.cameraRig.position = SCNVector3(x: swayX, y: swayY, z: 0)

            let auraPulse = Float(sin(t * 0.90))
            nodes.auraNode.opacity = CGFloat(0.62 + 0.16 * auraPulse)
            let haloPulse = Float(sin(t * 1.07 + 0.8))
            nodes.haloNode.opacity = CGFloat(0.62 + 0.24 * haloPulse)

            // Блик «пробегает» по стеклу карточки (сдвиг текстуры, а не геометрии).
            let sheenShift = Float(sin(t * 0.43 + 0.5)) * 0.34
            nodes.sheenMaterial.diffuse.contentsTransform = SCNMatrix4MakeTranslation(sheenShift, 0, 0)

            for sparkle in nodes.sparkles {
                if reduceMotion {
                    sparkle.node.position = SCNVector3(
                        x: Float(sparkle.startX),
                        y: Float(sparkle.baseY),
                        z: Float(sparkle.startZ)
                    )
                    sparkle.node.opacity = CGFloat(sparkle.baseOpacity)
                    let s = Float(sparkle.size)
                    sparkle.node.scale = SCNVector3(x: s, y: s, z: s)
                } else {
                    let angle = sparkle.phase + now * sparkle.speed
                    let x = cos(angle) * sparkle.radius
                    let z = sin(angle) * sparkle.radius * 0.72
                    let y = sparkle.baseY + sin(now * 0.70 + sparkle.phase) * 0.12
                    sparkle.node.position = SCNVector3(x: Float(x), y: Float(y), z: Float(z))
                    let twinkle = 0.5 + 0.5 * sin(now * sparkle.twinkleSpeed + sparkle.phase)
                    sparkle.node.opacity = CGFloat(sparkle.baseOpacity * (0.42 + 0.58 * twinkle))
                    let s = Float(sparkle.size * (0.82 + 0.36 * twinkle))
                    sparkle.node.scale = SCNVector3(x: s, y: s, z: s)
                }
            }
        }

        // MARK: Пауза рендера при Reduce Motion

        private func resumeRendering() {
            pauseWorkItem?.cancel()
            pauseWorkItem = nil
            guard let view else { return }
            if !renderingActive || !view.rendersContinuously || !view.isPlaying {
                renderingActive = true
                view.isPlaying = true
                view.rendersContinuously = true
                lastUpdateTime = CACurrentMediaTime()
            }
        }

        private func schedulePauseIfNeeded() {
            guard reduceMotion, view != nil else { return }
            pauseWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pauseWorkItem = nil
                guard self.reduceMotion else { return }
                if self.dragging || self.pinching || self.resetting {
                    self.schedulePauseIfNeeded()
                    return
                }
                self.pauseRendering()
            }
            pauseWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: item)
        }

        private func pauseRendering() {
            pauseWorkItem?.cancel()
            pauseWorkItem = nil
            guard let view, renderingActive else { return }
            view.rendersContinuously = false
            view.isPlaying = false
            renderingActive = false
        }

        // MARK: Сброс

        private func requestReset() {
            guard nodes != nil else { return }
            resumeRendering()
            dragging = false
            pinching = false
            yawVelocity = 0
            tiltVelocity = 0
            autoCurrent = 0
            let now = CACurrentMediaTime()
            lastInteractionTime = now

            if reduceMotion {
                yaw = Gift3DTuning.homeYaw
                tilt = 0
                zoom = 1
                zoomTarget = 1
                resetting = false
                schedulePauseIfNeeded()
                return
            }

            // Ближайший эквивалент homeYaw, чтобы не крутиться на несколько оборотов.
            let twoPi = Float.pi * 2
            let turns = ((yaw - Gift3DTuning.homeYaw) / twoPi).rounded()
            resetStartYaw = yaw
            resetTargetYaw = Gift3DTuning.homeYaw + turns * twoPi
            resetStartTilt = tilt
            resetStartZoom = zoom
            resetStartTime = now
            zoomTarget = 1
            resetting = true
        }

        // MARK: Жесты

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let target = gesture.view else { return }
            switch gesture.state {
            case .began:
                resumeRendering()
                dragging = true
                resetting = false
                yawVelocity = 0
                tiltVelocity = 0
                autoCurrent = 0
                lastPanTranslation = gesture.translation(in: target)
                lastInteractionTime = CACurrentMediaTime()
                notifyInteraction()
                Haptics.light()
            case .changed:
                let translation = gesture.translation(in: target)
                let dx = Float(translation.x - lastPanTranslation.x)
                let dy = Float(translation.y - lastPanTranslation.y)
                lastPanTranslation = translation
                yaw += dx * Gift3DTuning.yawSensitivity
                tilt = clampTilt(tilt + dy * Gift3DTuning.tiltSensitivity)
                lastInteractionTime = CACurrentMediaTime()
            case .ended, .cancelled, .failed:
                dragging = false
                lastInteractionTime = CACurrentMediaTime()
                let velocity = gesture.velocity(in: target)
                if reduceMotion {
                    yawVelocity = 0
                    tiltVelocity = 0
                    schedulePauseIfNeeded()
                } else {
                    // Инерция: скорость пальца → угловая скорость, затем затухание в рендер-цикле.
                    yawVelocity = min(max(Float(velocity.x) * Gift3DTuning.yawSensitivity * 0.62, -6.2), 6.2)
                    tiltVelocity = min(max(Float(velocity.y) * Gift3DTuning.tiltSensitivity * 0.55, -2.4), 2.4)
                }
            default:
                break
            }
        }

        @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began:
                resumeRendering()
                pinching = true
                resetting = false
                pinchStartZoom = zoomTarget
                lastInteractionTime = CACurrentMediaTime()
                notifyInteraction()
                Haptics.light()
            case .changed:
                let raw = pinchStartZoom * Float(gesture.scale)
                zoomTarget = min(max(raw, Gift3DTuning.minZoom), Gift3DTuning.maxZoom)
                lastInteractionTime = CACurrentMediaTime()
            case .ended, .cancelled, .failed:
                pinching = false
                lastInteractionTime = CACurrentMediaTime()
                if reduceMotion { schedulePauseIfNeeded() }
            default:
                break
            }
        }

        @objc private func handleSingleTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended else { return }
            notifyInteraction()
            Haptics.light()
        }

        @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended else { return }
            notifyInteraction()
            Haptics.medium()
            requestReset()
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            let hasPan = gestureRecognizer is UIPanGestureRecognizer || otherGestureRecognizer is UIPanGestureRecognizer
            let hasPinch = gestureRecognizer is UIPinchGestureRecognizer || otherGestureRecognizer is UIPinchGestureRecognizer
            return hasPan && hasPinch
        }

        // MARK: Вспомогательное

        private func notifyInteraction() {
            guard !didInteract else { return }
            didInteract = true
            parent.onInteract()
        }

        private func clampTilt(_ value: Float) -> Float {
            min(max(value, -Gift3DTuning.tiltLimit), Gift3DTuning.tiltLimit)
        }
    }
}

// MARK: - Константы сцены

private enum Gift3DTuning {
    static let homeYaw: Float = -0.34
    /// ~14.3°/с — медленное автовращение по Y.
    static let autoSpeed: Float = 0.25
    static let yawSensitivity: Float = 0.0105
    static let tiltSensitivity: Float = 0.0065
    static let tiltLimit: Float = 0.68
    static let minZoom: Float = 0.88
    static let maxZoom: Float = 1.15
    static let idleBeforeAuto: TimeInterval = 1.05
    static let yawDecay: Float = 2.5
    static let tiltDecay: Float = 3.3
    static let resetDuration: TimeInterval = 0.62

    static let cameraZ: Float = 6.2
    static let cameraFOV: CGFloat = 38

    static let cardSide: CGFloat = 2.9
    static let faceSide: CGFloat = 2.84
    static let artSide: CGFloat = 2.42
    static let cornerRadius: CGFloat = 0.44
    static let faceCornerRadius: CGFloat = 0.41
    static let bodyDepth: CGFloat = 0.20
    static let chamfer: CGFloat = 0.03

    static let faceZ: Float = 0.104
    static let backZ: Float = -0.104
    static let haloZ: Float = 0.126
    static let artZ: Float = 0.140
    static let sheenZ: Float = 0.152
}

// MARK: - Сборка сцены

private struct Gift3DSparkle {
    let node: SCNNode
    let radius: Double
    let phase: Double
    let speed: Double
    let baseY: Double
    let baseOpacity: Double
    let size: Double
    let twinkleSpeed: Double
    let startX: Double
    let startZ: Double
}

private struct Gift3DSceneNodes {
    let scene: SCNScene
    let cameraNode: SCNNode
    let cameraRig: SCNNode
    let cardRoot: SCNNode
    let auraNode: SCNNode
    let haloNode: SCNNode
    let artNode: SCNNode
    let bodyMaterial: SCNMaterial
    let sheenMaterial: SCNMaterial
    let sparkles: [Gift3DSparkle]
}

private enum Gift3DSceneFactory {
    static func make(gift: GiftDef, texture: UIImage, palette: Gift3DPalette) -> Gift3DSceneNodes {
        let scene = SCNScene()
        // SCNView прозрачный: под сценой — SwiftUI-фон с радиальным свечением редкости.
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = Gift3DArt.environmentImage(palette: palette)
        scene.lightingEnvironment.intensity = 1.25

        // Камера: перспектива, вертикальный FOV — размер карточки не зависит от ширины вью.
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = Gift3DTuning.cameraFOV
        camera.projectionDirection = .vertical
        camera.zNear = 0.1
        camera.zFar = 60
        camera.wantsHDR = false
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(x: 0, y: 0.02, z: Gift3DTuning.cameraZ)
        let cameraRig = SCNNode()
        cameraRig.addChildNode(cameraNode)
        scene.rootNode.addChildNode(cameraRig)
        cameraNode.look(at: SCNVector3(x: 0, y: 0, z: 0))

        // Свет: тёплый ключевой, холодный заполняющий, цветной контровой (редкость) + мягкий ambient.
        addLight(
            to: scene,
            type: .directional,
            color: UIColor(red: 1.0, green: 0.95, blue: 0.86, alpha: 1.0),
            intensity: 1000,
            position: SCNVector3(x: -2.6, y: 2.8, z: 4.4)
        )
        addLight(
            to: scene,
            type: .directional,
            color: UIColor(red: 0.62, green: 0.78, blue: 1.0, alpha: 1.0),
            intensity: 420,
            position: SCNVector3(x: 2.8, y: -1.0, z: 3.6)
        )
        addLight(
            to: scene,
            type: .directional,
            color: palette.rarity,
            intensity: 900,
            position: SCNVector3(x: 0.8, y: 1.6, z: -3.4)
        )
        addLight(
            to: scene,
            type: .ambient,
            color: UIColor(red: 0.42, green: 0.46, blue: 0.68, alpha: 1.0),
            intensity: 180,
            position: nil
        )

        let cardRoot = SCNNode()
        cardRoot.name = "gift3d.card"
        scene.rootNode.addChildNode(cardRoot)

        // Корпус: скруглённая «плита» с фаской — настоящая толщина и металлический торец.
        let shapePath = UIBezierPath(
            roundedRect: CGRect(
                x: -Gift3DTuning.cardSide / 2,
                y: -Gift3DTuning.cardSide / 2,
                width: Gift3DTuning.cardSide,
                height: Gift3DTuning.cardSide
            ),
            cornerRadius: Gift3DTuning.cornerRadius
        )
        let bodyGeometry = SCNShape(path: shapePath, extrusionDepth: Gift3DTuning.bodyDepth)
        bodyGeometry.chamferRadius = Gift3DTuning.chamfer
        let bodyMaterial = Gift3DArt.metalMaterial(palette: palette)
        bodyGeometry.materials = [bodyMaterial]
        let bodyNode = SCNNode(geometry: bodyGeometry)
        bodyNode.name = "gift3d.body"
        cardRoot.addChildNode(bodyNode)

        // Лицевая сторона: тёмный «голографический» фон с рамкой и звёздами.
        let faceNode = layerNode(
            image: Gift3DArt.faceImage(gift: gift, palette: palette),
            width: Gift3DTuning.faceSide,
            height: Gift3DTuning.faceSide,
            z: Gift3DTuning.faceZ,
            order: 10
        )
        faceNode.name = "gift3d.face"
        cardRoot.addChildNode(faceNode)

        // Оборот: эмблема, название, редкость, тираж — виден при полном обороте карточки.
        let backNode = layerNode(
            image: Gift3DArt.backImage(gift: gift, palette: palette),
            width: Gift3DTuning.faceSide,
            height: Gift3DTuning.faceSide,
            z: Gift3DTuning.backZ,
            order: 10
        )
        backNode.eulerAngles = SCNVector3(x: 0, y: Float.pi, z: 0)
        backNode.name = "gift3d.back"
        cardRoot.addChildNode(backNode)

        // Свечение редкости поверх лица (аддитивно, под артом).
        let haloNode = layerNode(
            image: Gift3DArt.radialGlowImage(color: palette.rarity, size: 256),
            width: Gift3DTuning.faceSide,
            height: Gift3DTuning.faceSide,
            z: Gift3DTuning.haloZ,
            order: 20,
            blendMode: .add
        )
        haloNode.name = "gift3d.halo"
        haloNode.opacity = 0.7
        cardRoot.addChildNode(haloNode)

        // PNG-арт подарка: прозрачная текстура, «парит» на 0.036 перед лицом.
        let artNode = layerNode(
            image: texture,
            width: Gift3DTuning.artSide,
            height: Gift3DTuning.artSide,
            z: Gift3DTuning.artZ,
            order: 30
        )
        artNode.name = "gift3d.art"
        cardRoot.addChildNode(artNode)

        // Стеклянный блик: аддитивный слой, текстура которого «едет» по карточке.
        let sheenMaterial = SCNMaterial()
        sheenMaterial.lightingModel = .constant
        sheenMaterial.diffuse.contents = Gift3DArt.sheenImage()
        sheenMaterial.diffuse.wrapS = .clamp
        sheenMaterial.diffuse.wrapT = .clamp
        sheenMaterial.diffuse.contentsTransform = SCNMatrix4MakeTranslation(0, 0, 0)
        sheenMaterial.transparencyMode = .aOne
        sheenMaterial.blendMode = .add
        sheenMaterial.isDoubleSided = false
        sheenMaterial.writesToDepthBuffer = false
        sheenMaterial.readsFromDepthBuffer = true
        let sheenPlane = SCNPlane(width: Gift3DTuning.faceSide, height: Gift3DTuning.faceSide)
        sheenPlane.materials = [sheenMaterial]
        let sheenNode = SCNNode(geometry: sheenPlane)
        sheenNode.position = SCNVector3(x: 0, y: 0, z: Gift3DTuning.sheenZ)
        sheenNode.renderingOrder = 40
        sheenNode.name = "gift3d.sheen"
        cardRoot.addChildNode(sheenNode)

        // Большое свечение позади карточки: страхует вид, даже если SCNView где-то
        // отрисуется непрозрачным, и добавляет глубины.
        let auraNode = layerNode(
            image: Gift3DArt.radialGlowImage(color: palette.rarity, size: 256),
            width: 6.6,
            height: 6.6,
            z: -1.3,
            order: -10
        )
        auraNode.name = "gift3d.aura"
        auraNode.opacity = 0.7
        scene.rootNode.addChildNode(auraNode)

        // Искры на разных глубинах: часть за карточкой (перекрывается depth-буфером),
        // часть перед — дают параллакс при вращении и наклоне.
        let whiteSparkle = Gift3DArt.sparkleImage(color: UIColor.white, size: 64)
        let tintedSparkle = Gift3DArt.sparkleImage(color: palette.rarity, size: 64)
        var sparkles: [Gift3DSparkle] = []
        for index in 0..<16 {
            let radius = 1.18 + Double(Gift3DArt.hash(index, 31)) * 0.34
            let phase = Double(index) * (2.0 * Double.pi / 16.0) + Double(Gift3DArt.hash(index, 32)) * 0.7
            let spin = (index % 2 == 0 ? 1.0 : -1.0) * 0.16
            let speed = spin * (0.70 + Double(Gift3DArt.hash(index, 33)) * 0.60)
            let baseY = -0.95 + Double(Gift3DArt.hash(index, 34)) * 1.90
            let size = 0.07 + Double(Gift3DArt.hash(index, 35)) * 0.12
            let baseOpacity = 0.36 + Double(Gift3DArt.hash(index, 36)) * 0.48
            let twinkleSpeed = 0.9 + Double(Gift3DArt.hash(index, 37)) * 1.3
            let startX = cos(phase) * radius
            let startZ = sin(phase) * radius * 0.72

            let node = layerNode(
                image: index % 3 == 0 ? tintedSparkle : whiteSparkle,
                width: 1,
                height: 1,
                z: 0,
                order: 60,
                doubleSided: true
            )
            node.name = "gift3d.sparkle.\(index)"
            node.position = SCNVector3(x: Float(startX), y: Float(baseY), z: Float(startZ))
            node.scale = SCNVector3(x: Float(size), y: Float(size), z: Float(size))
            node.opacity = CGFloat(baseOpacity)
            scene.rootNode.addChildNode(node)
            sparkles.append(
                Gift3DSparkle(
                    node: node,
                    radius: radius,
                    phase: phase,
                    speed: speed,
                    baseY: baseY,
                    baseOpacity: baseOpacity,
                    size: size,
                    twinkleSpeed: twinkleSpeed,
                    startX: startX,
                    startZ: startZ
                )
            )
        }

        return Gift3DSceneNodes(
            scene: scene,
            cameraNode: cameraNode,
            cameraRig: cameraRig,
            cardRoot: cardRoot,
            auraNode: auraNode,
            haloNode: haloNode,
            artNode: artNode,
            bodyMaterial: bodyMaterial,
            sheenMaterial: sheenMaterial,
            sparkles: sparkles
        )
    }

    // MARK: Слои и свет

    private static func layerNode(
        image: UIImage,
        width: CGFloat,
        height: CGFloat,
        z: Float,
        order: Int,
        blendMode: SCNBlendMode = .alpha,
        doubleSided: Bool = false
    ) -> SCNNode {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.diffuse.minificationFilter = .linear
        material.diffuse.magnificationFilter = .linear
        material.diffuse.mipFilter = .linear
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        material.transparencyMode = .aOne
        material.blendMode = blendMode
        material.isDoubleSided = doubleSided
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = true
        let plane = SCNPlane(width: width, height: height)
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.position = SCNVector3(x: 0, y: 0, z: z)
        node.renderingOrder = order
        return node
    }

    private static func addLight(
        to scene: SCNScene,
        type: SCNLight.LightType,
        color: UIColor,
        intensity: CGFloat,
        position: SCNVector3?
    ) {
        let node = SCNNode()
        let light = SCNLight()
        light.type = type
        light.color = color
        light.intensity = intensity
        node.light = light
        scene.rootNode.addChildNode(node)
        if let position {
            node.position = position
            node.look(at: SCNVector3(x: 0, y: 0, z: 0))
        }
    }
}

// MARK: - Палитра и генерация текстур

private struct Gift3DPalette {
    let rarity: UIColor
    let from: UIColor
    let to: UIColor
    let gold: UIColor
    let white: UIColor
    let deep: UIColor

    init(gift: GiftDef) {
        let r = Gift3DPalette.rarityColor(gift.rarity)
        rarity = r
        from = Gift3DPalette.hexColor(gift.colorFrom, fallback: r)
        to = Gift3DPalette.hexColor(gift.colorTo, fallback: r)
        gold = UIColor(red: 0.95, green: 0.80, blue: 0.47, alpha: 1)
        white = UIColor(red: 0.96, green: 0.97, blue: 1.0, alpha: 1)
        deep = UIColor(red: 0.03, green: 0.04, blue: 0.09, alpha: 1)
    }

    /// Те же цвета, что `Sandi.rarityColor` в Core (UIColor-версия для SceneKit/CoreGraphics).
    static func rarityColor(_ rarity: String) -> UIColor {
        let r = rarity.lowercased()
        if r.contains("миф") || r.contains("myth") { return UIColor(red: 1.00, green: 0.42, blue: 0.66, alpha: 1) } // FF6BA8
        if r.contains("heirloom") || r.contains("наслед") { return UIColor(red: 1.00, green: 0.62, blue: 0.26, alpha: 1) } // FF9F43
        if r.contains("легенд") || r.contains("legend") { return UIColor(red: 1.00, green: 0.82, blue: 0.40, alpha: 1) } // FFD166
        if r.contains("эпич") || r.contains("epic") { return UIColor(red: 0.70, green: 0.53, blue: 1.00, alpha: 1) } // B388FF
        if r.contains("редк") || r.contains("rare") { return UIColor(red: 0.36, green: 0.78, blue: 1.00, alpha: 1) } // 5CC8FF
        return UIColor(red: 0.60, green: 0.64, blue: 0.78, alpha: 1) // 9AA3C7
    }

    /// Линейное смешение двух UIColor (для темы: скин + фон).
    static func mixColor(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var ar: CGFloat = 0
        var ag: CGFloat = 0
        var ab: CGFloat = 0
        var aa: CGFloat = 0
        var br: CGFloat = 0
        var bg: CGFloat = 0
        var bb: CGFloat = 0
        var ba: CGFloat = 0
        guard a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa), b.getRed(&br, green: &bg, blue: &bb, alpha: &ba) else { return a }
        let k = min(1, max(0, t))
        return UIColor(
            red: min(1, max(0, ar + (br - ar) * k)),
            green: min(1, max(0, ag + (bg - ag) * k)),
            blue: min(1, max(0, ab + (bb - ab) * k)),
            alpha: min(1, max(0, aa + (ba - aa) * k))
        )
    }

    static func hexColor(_ hex: String, fallback: UIColor) -> UIColor {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard h.count == 6 || h.count == 8, let value = UInt64(h, radix: 16) else { return fallback }
        if h.count == 8 {
            return UIColor(
                red: CGFloat((value >> 24) & 0xFF) / 255,
                green: CGFloat((value >> 16) & 0xFF) / 255,
                blue: CGFloat((value >> 8) & 0xFF) / 255,
                alpha: CGFloat(value & 0xFF) / 255
            )
        }
        return UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Загрузка PNG из бандла + генерация всех текстур (лицо/оборот/среда/блик/свечение/искры).
private enum Gift3DArt {
    static let cache = NSCache<NSString, UIImage>()

    // MARK: PNG подарка

    /// PNG из `Bundle.main.resourceURL/gifts/<model|id>.png` (как `GiftImage`), с fallback
    /// на градиент с эмодзи/символом подарка, если файла нет.
    static func artImage(for gift: GiftDef, giftId: String, palette: Gift3DPalette) -> UIImage {
        let dir = Bundle.main.resourceURL?.appendingPathComponent("gifts", isDirectory: true)
        for raw in [gift.model, giftId] {
            let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { continue }
            let key = ("art:" + id) as NSString
            if let cached = cache.object(forKey: key) { return cached }
            if let dir {
                let url = dir.appendingPathComponent(id + ".png")
                if let image = UIImage(contentsOfFile: url.path) {
                    cache.setObject(image, forKey: key)
                    return image
                }
            }
            if let image = UIImage(named: "gifts/" + id) {
                cache.setObject(image, forKey: key)
                return image
            }
        }
        let key = ("fallback:" + gift.id) as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image = fallbackArtImage(gift: gift, palette: palette)
        cache.setObject(image, forKey: key)
        return image
    }

    private static func fallbackArtImage(gift: GiftDef, palette: Gift3DPalette) -> UIImage {
        let side: CGFloat = 448
        return makeImage(size: CGSize(width: side, height: side)) { cg, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            drawRadialGlow(
                in: cg,
                center: center,
                radius: size.width * 0.46,
                colors: [palette.rarity.withAlphaComponent(0.55), palette.rarity.withAlphaComponent(0.0)],
                locations: [0, 1]
            )
            drawRing(in: cg, center: center, radius: size.width * 0.33, lineWidth: 2, color: palette.gold.withAlphaComponent(0.55))
            if !gift.emoji.isEmpty {
                drawCenteredText(
                    gift.emoji,
                    in: CGRect(x: 0, y: size.height * 0.14, width: size.width, height: size.height * 0.72),
                    font: UIFont.systemFont(ofSize: size.width * 0.46),
                    color: .white,
                    tracking: 0,
                    lineSpacing: 0
                )
            } else if let symbol = UIImage(systemName: "gift.fill")?.withTintColor(palette.gold, renderingMode: .alwaysOriginal) {
                let s = size.width * 0.42
                symbol.draw(in: CGRect(x: center.x - s / 2, y: center.y - s / 2, width: s, height: s))
            }
        }
    }

    // MARK: Лицо карточки

    static func faceImage(gift: GiftDef, palette: Gift3DPalette) -> UIImage {
        let side: CGFloat = 768
        return makeImage(size: CGSize(width: side, height: side)) { cg, size in
            let rect = CGRect(origin: .zero, size: size)
            let radius = size.width * (Gift3DTuning.faceCornerRadius / Gift3DTuning.faceSide)
            cg.saveGState()
            cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: radius).cgPath)
            cg.clip()

            cg.setFillColor(palette.deep.cgColor)
            cg.fill(rect)
            drawLinearGradient(
                in: cg,
                rect: rect,
                colors: [
                    UIColor(red: 0.09, green: 0.11, blue: 0.22, alpha: 1),
                    UIColor(red: 0.025, green: 0.033, blue: 0.075, alpha: 1),
                    UIColor(red: 0.07, green: 0.085, blue: 0.17, alpha: 1)
                ],
                locations: [0, 0.55, 1],
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: size.width * 0.35, y: size.height)
            )

            // Цветные пятна: редкость в центре, цвета подарка — по углам.
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.55),
                radius: size.width * 0.62,
                colors: [palette.rarity.withAlphaComponent(0.55), palette.rarity.withAlphaComponent(0.18), palette.rarity.withAlphaComponent(0.0)],
                locations: [0, 0.45, 1]
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: size.width * 0.10, y: size.height * 0.12),
                radius: size.width * 0.55,
                colors: [palette.from.withAlphaComponent(0.42), palette.from.withAlphaComponent(0.0)],
                locations: [0, 1]
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: size.width * 0.92, y: size.height * 0.90),
                radius: size.width * 0.60,
                colors: [palette.to.withAlphaComponent(0.38), palette.to.withAlphaComponent(0.0)],
                locations: [0, 1]
            )

            // Тонкие кольца-орбиты.
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.55)
            drawRing(in: cg, center: center, radius: size.width * 0.27, lineWidth: 1.1, color: palette.rarity.withAlphaComponent(0.14))
            drawRing(in: cg, center: center, radius: size.width * 0.34, lineWidth: 1.6, color: palette.rarity.withAlphaComponent(0.20))
            drawRing(in: cg, center: center, radius: size.width * 0.41, lineWidth: 1.1, color: palette.rarity.withAlphaComponent(0.11))

            // Звёздная пыль (детерминированно, без random).
            for index in 0..<84 {
                let x = hash(index, 21) * size.width
                let y = hash(index, 22) * size.height
                let r = 0.7 + hash(index, 23) * 2.0
                let alpha = 0.10 + hash(index, 24) * 0.55
                let color = (index % 5 == 0 ? palette.rarity : UIColor.white).withAlphaComponent(alpha)
                cg.setFillColor(color.cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }

            // Двойная рамка: золотая + тонкая светлая.
            let goldPath = UIBezierPath(roundedRect: rect.insetBy(dx: 14, dy: 14), cornerRadius: max(0, radius - 14))
            cg.addPath(goldPath.cgPath)
            cg.setStrokeColor(palette.gold.withAlphaComponent(0.75).cgColor)
            cg.setLineWidth(2.4)
            cg.strokePath()
            let lightPath = UIBezierPath(roundedRect: rect.insetBy(dx: 23, dy: 23), cornerRadius: max(0, radius - 23))
            cg.addPath(lightPath.cgPath)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.12).cgColor)
            cg.setLineWidth(1.2)
            cg.strokePath()

            drawCenteredText(
                "SANDI",
                in: CGRect(x: 0, y: size.height * 0.052, width: size.width, height: 34),
                font: UIFont.systemFont(ofSize: 24, weight: .heavy),
                color: UIColor.white.withAlphaComponent(0.62),
                tracking: 9
            )
            drawCenteredText(
                "3D COLLECTION",
                in: CGRect(x: 0, y: size.height - 64, width: size.width, height: 26),
                font: UIFont.systemFont(ofSize: 13, weight: .bold),
                color: palette.gold.withAlphaComponent(0.55),
                tracking: 5
            )

            cg.restoreGState()
        }
    }

    // MARK: Оборот карточки

    static func backImage(gift: GiftDef, palette: Gift3DPalette) -> UIImage {
        let side: CGFloat = 768
        return makeImage(size: CGSize(width: side, height: side)) { cg, size in
            let rect = CGRect(origin: .zero, size: size)
            let radius = size.width * (Gift3DTuning.faceCornerRadius / Gift3DTuning.faceSide)
            cg.saveGState()
            cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: radius).cgPath)
            cg.clip()

            cg.setFillColor(palette.deep.cgColor)
            cg.fill(rect)
            drawLinearGradient(
                in: cg,
                rect: rect,
                colors: [
                    palette.from.withAlphaComponent(0.38),
                    UIColor(red: 0.035, green: 0.045, blue: 0.10, alpha: 1),
                    palette.to.withAlphaComponent(0.34)
                ],
                locations: [0, 0.52, 1],
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: size.width, y: size.height)
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.36),
                radius: size.width * 0.56,
                colors: [palette.rarity.withAlphaComponent(0.52), palette.rarity.withAlphaComponent(0.16), palette.rarity.withAlphaComponent(0.0)],
                locations: [0, 0.42, 1]
            )

            // Звёзды и орбиты.
            for index in 0..<64 {
                let x = hash(index, 41) * size.width
                let y = hash(index, 42) * size.height
                let r = 0.7 + hash(index, 43) * 2.0
                let alpha = 0.10 + hash(index, 44) * 0.50
                let color = (index % 4 == 0 ? palette.rarity : UIColor.white).withAlphaComponent(alpha)
                cg.setFillColor(color.cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
            let orbit = CGPoint(x: size.width * 0.5, y: size.height * 0.36)
            drawRing(in: cg, center: orbit, radius: size.width * 0.27, lineWidth: 1.2, color: palette.rarity.withAlphaComponent(0.18))
            drawRing(in: cg, center: orbit, radius: size.width * 0.31, lineWidth: 1.0, color: UIColor.white.withAlphaComponent(0.08))

            // Эмблема: тёмный медальон с эмодзи/символом.
            let emblemRadius = size.width * 0.175
            cg.setFillColor(UIColor(red: 0.02, green: 0.025, blue: 0.06, alpha: 0.78).cgColor)
            cg.fillEllipse(in: CGRect(x: orbit.x - emblemRadius, y: orbit.y - emblemRadius, width: emblemRadius * 2, height: emblemRadius * 2))
            drawRing(in: cg, center: orbit, radius: emblemRadius, lineWidth: 3, color: palette.gold.withAlphaComponent(0.85))
            drawRing(in: cg, center: orbit, radius: emblemRadius - 10, lineWidth: 1.2, color: palette.rarity.withAlphaComponent(0.6))
            drawRadialGlow(
                in: cg,
                center: orbit,
                radius: emblemRadius,
                colors: [palette.rarity.withAlphaComponent(0.36), palette.rarity.withAlphaComponent(0.0)],
                locations: [0, 1]
            )
            let emblemSide = emblemRadius * 1.34
            if !gift.emoji.isEmpty {
                drawCenteredText(
                    gift.emoji,
                    in: CGRect(x: orbit.x - emblemSide / 2, y: orbit.y - emblemSide / 2, width: emblemSide, height: emblemSide),
                    font: UIFont.systemFont(ofSize: emblemRadius * 1.20),
                    color: .white,
                    tracking: 0,
                    lineSpacing: 0
                )
            } else if let symbol = UIImage(systemName: "gift.fill")?.withTintColor(palette.gold, renderingMode: .alwaysOriginal) {
                let s = emblemRadius * 0.95
                symbol.draw(in: CGRect(x: orbit.x - s / 2, y: orbit.y - s / 2, width: s, height: s))
            }

            // Название (подбираем кегль под длину строки) + редкость.
            let titleSize: CGFloat
            let titleCount = gift.title.count
            if titleCount <= 11 {
                titleSize = 58
            } else if titleCount <= 18 {
                titleSize = 48
            } else if titleCount <= 26 {
                titleSize = 40
            } else {
                titleSize = 34
            }
            drawCenteredText(
                gift.title,
                in: CGRect(x: size.width * 0.12, y: size.height * 0.575, width: size.width * 0.76, height: size.height * 0.185),
                font: UIFont.systemFont(ofSize: titleSize, weight: .heavy),
                color: palette.white,
                tracking: 0,
                lineSpacing: 2
            )
            drawCenteredText(
                gift.rarity.uppercased(),
                in: CGRect(x: 0, y: size.height * 0.765, width: size.width, height: 36),
                font: UIFont.systemFont(ofSize: 21, weight: .heavy),
                color: palette.rarity,
                tracking: 4
            )
            drawCenteredText(
                "ТИРАЖ \(Fmt.num(gift.supply))  ·  ВЫПУЩЕНО \(Fmt.num(gift.issued))",
                in: CGRect(x: 0, y: size.height * 0.822, width: size.width, height: 30),
                font: UIFont.systemFont(ofSize: 14, weight: .bold),
                color: UIColor.white.withAlphaComponent(0.55),
                tracking: 1.2
            )

            // Разделитель и подпись коллекции.
            cg.setStrokeColor(palette.gold.withAlphaComponent(0.38).cgColor)
            cg.setLineWidth(1.2)
            cg.move(to: CGPoint(x: size.width * 0.34, y: size.height * 0.888))
            cg.addLine(to: CGPoint(x: size.width * 0.66, y: size.height * 0.888))
            cg.strokePath()
            drawCenteredText(
                "NATIVE 3D  ·  SANDI",
                in: CGRect(x: 0, y: size.height * 0.905, width: size.width, height: 28),
                font: UIFont.systemFont(ofSize: 12, weight: .heavy),
                color: palette.gold.withAlphaComponent(0.70),
                tracking: 4
            )

            // Рамка.
            cg.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 14, dy: 14), cornerRadius: max(0, radius - 14)).cgPath)
            cg.setStrokeColor(palette.gold.withAlphaComponent(0.75).cgColor)
            cg.setLineWidth(2.4)
            cg.strokePath()
            cg.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 23, dy: 23), cornerRadius: max(0, radius - 23)).cgPath)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.12).cgColor)
            cg.setLineWidth(1.2)
            cg.strokePath()

            cg.restoreGState()
        }
    }

    // MARK: Среда, свечение, искры, блик

    /// Equirectangular-карта для PBR-отражений: тёмная студия с тёплым ключевым,
    /// цветным контровым (редкость) и холодным заполняющим пятнами.
    static func environmentImage(palette: Gift3DPalette) -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return makeImage(size: size, opaque: true) { cg, s in
            let rect = CGRect(origin: .zero, size: s)
            cg.setFillColor(UIColor(red: 0.03, green: 0.035, blue: 0.075, alpha: 1).cgColor)
            cg.fill(rect)
            drawLinearGradient(
                in: cg,
                rect: rect,
                colors: [
                    UIColor(red: 0.10, green: 0.12, blue: 0.22, alpha: 1),
                    UIColor(red: 0.03, green: 0.04, blue: 0.09, alpha: 1),
                    UIColor(red: 0.015, green: 0.02, blue: 0.05, alpha: 1)
                ],
                locations: [0, 0.5, 1],
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: s.height)
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: s.width * 0.20, y: s.height * 0.30),
                radius: s.width * 0.20,
                colors: [
                    UIColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 0.95),
                    UIColor(red: 1.0, green: 0.93, blue: 0.80, alpha: 0.35),
                    UIColor(red: 1.0, green: 0.93, blue: 0.80, alpha: 0.0)
                ],
                locations: [0, 0.45, 1]
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: s.width * 0.72, y: s.height * 0.32),
                radius: s.width * 0.26,
                colors: [palette.rarity.withAlphaComponent(0.90), palette.rarity.withAlphaComponent(0.35), palette.rarity.withAlphaComponent(0.0)],
                locations: [0, 0.40, 1]
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: s.width * 0.52, y: s.height * 0.58),
                radius: s.width * 0.18,
                colors: [
                    UIColor(red: 0.30, green: 0.52, blue: 1.0, alpha: 0.65),
                    UIColor(red: 0.30, green: 0.52, blue: 1.0, alpha: 0.0)
                ],
                locations: [0, 1]
            )
            drawRadialGlow(
                in: cg,
                center: CGPoint(x: s.width * 0.92, y: s.height * 0.72),
                radius: s.width * 0.22,
                colors: [
                    UIColor(red: 1.0, green: 0.55, blue: 0.72, alpha: 0.55),
                    UIColor(red: 1.0, green: 0.55, blue: 0.72, alpha: 0.0)
                ],
                locations: [0, 1]
            )
        }
    }

    /// Мягкое радиальное свечение (для halo/aura/эмблемы).
    static func radialGlowImage(color: UIColor, size: CGFloat) -> UIImage {
        makeImage(size: CGSize(width: size, height: size)) { cg, s in
            let center = CGPoint(x: s.width / 2, y: s.height / 2)
            drawRadialGlow(
                in: cg,
                center: center,
                radius: s.width * 0.5,
                colors: [
                    color.withAlphaComponent(1.0),
                    color.withAlphaComponent(0.55),
                    color.withAlphaComponent(0.0)
                ],
                locations: [0, 0.42, 1]
            )
        }
    }

    /// Маленькая светящаяся искра (белое ядро + цветной ореол).
    static func sparkleImage(color: UIColor, size: CGFloat) -> UIImage {
        makeImage(size: CGSize(width: size, height: size)) { cg, s in
            let center = CGPoint(x: s.width / 2, y: s.height / 2)
            drawRadialGlow(
                in: cg,
                center: center,
                radius: s.width * 0.48,
                colors: [
                    UIColor.white.withAlphaComponent(0.95),
                    color.withAlphaComponent(0.75),
                    color.withAlphaComponent(0.0)
                ],
                locations: [0, 0.30, 1]
            )
        }
    }

    /// Диагональный блик для аддитивного слоя «стекла» (края прозрачные — можно двигать).
    static func sheenImage() -> UIImage {
        let side: CGFloat = 512
        return makeImage(size: CGSize(width: side, height: side)) { cg, size in
            let rect = CGRect(origin: .zero, size: size)
            cg.saveGState()
            cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: size.width * (Gift3DTuning.faceCornerRadius / Gift3DTuning.faceSide)).cgPath)
            cg.clip()

            let colors = [
                UIColor.white.withAlphaComponent(0.0),
                UIColor.white.withAlphaComponent(0.30),
                UIColor.white.withAlphaComponent(0.0)
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors.map { $0.cgColor } as CFArray,
                locations: [0, 0.5, 1]
            ) {
                cg.saveGState()
                cg.translateBy(x: size.width / 2, y: size.height / 2)
                cg.rotate(by: -0.52)
                cg.translateBy(x: -size.width / 2, y: -size.height / 2)
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: size.width * 0.22, y: 0),
                    end: CGPoint(x: size.width * 0.62, y: size.height),
                    options: []
                )
                cg.restoreGState()
            }

            drawRadialGlow(
                in: cg,
                center: CGPoint(x: size.width * 0.26, y: size.height * 0.14),
                radius: size.width * 0.55,
                colors: [UIColor.white.withAlphaComponent(0.14), UIColor.white.withAlphaComponent(0.0)],
                locations: [0, 1]
            )
            cg.restoreGState()
        }
    }

    static func metalMaterial(palette: Gift3DPalette) -> SCNMaterial {
        let material = SCNMaterial()
        material.name = "gift3d.metal"
        material.lightingModel = .physicallyBased
        material.diffuse.contents = palette.gold
        material.metalness.contents = NSNumber(value: 0.92)
        material.roughness.contents = NSNumber(value: 0.28)
        material.isDoubleSided = false
        return material
    }

    // MARK: Утилиты рисования

    static func hash(_ index: Int, _ salt: UInt64) -> CGFloat {
        var x = UInt64(truncatingIfNeeded: index) &* 0x9E3779B97F4A7C15
        x = x &+ salt &* 0xBF58476D1CE4E5B9
        x ^= x >> 30
        x = x &* 0xBF58476D1CE4E5B9
        x ^= x >> 27
        x = x &* 0x94D049BB133111EB
        x ^= x >> 31
        return CGFloat(x & 0xFFFFFF) / CGFloat(0xFFFFFF)
    }

    private static func makeImage(size: CGSize, opaque: Bool = false, draw: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            draw(ctx.cgContext, size)
        }
    }

    private static func drawLinearGradient(
        in cg: CGContext,
        rect: CGRect,
        colors: [UIColor],
        locations: [CGFloat],
        start: CGPoint,
        end: CGPoint
    ) {
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors.map { $0.cgColor } as CFArray,
            locations: locations
        ) else { return }
        cg.saveGState()
        cg.clip(to: rect)
        cg.drawLinearGradient(gradient, start: start, end: end, options: [])
        cg.restoreGState()
    }

    private static func drawRadialGlow(
        in cg: CGContext,
        center: CGPoint,
        radius: CGFloat,
        colors: [UIColor],
        locations: [CGFloat]
    ) {
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors.map { $0.cgColor } as CFArray,
            locations: locations
        ) else { return }
        cg.saveGState()
        cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        cg.restoreGState()
    }

    private static func drawRing(in cg: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat, color: UIColor) {
        cg.saveGState()
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(lineWidth)
        cg.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        cg.restoreGState()
    }

    private static func drawCenteredText(
        _ text: String,
        in rect: CGRect,
        font: UIFont,
        color: UIColor,
        tracking: CGFloat = 0,
        lineSpacing: CGFloat = 2
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        style.lineSpacing = lineSpacing
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
            .kern: tracking
        ]
        let ns = text as NSString
        let bounds = ns.boundingRect(
            with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        let height = ceil(bounds.height)
        let drawRect = CGRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height + 2)
        ns.draw(in: drawRect, withAttributes: attrs)
    }
}
