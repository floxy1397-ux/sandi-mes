import SwiftUI

// MARK: - Меню закреплённых подарков «у ника» (как в Telegram)

struct ShowcaseEntry: Identifiable {
    let id: String
    let giftId: String
    let modelId: String
    let title: String
    let emoji: String
    let rarity: String
    let skinId: String
    let backdropId: String
    let num: Int?
}

struct ShowcaseSelection: Identifiable {
    let id = UUID()
    let index: Int
}

private struct Showcase3DTarget: Identifiable {
    let id = UUID()
    let giftId: String
    let skinId: String
    let backdropId: String
}

/// Лист-меню закреплённых подарков: крупные подарки со скинами, свайп между ними,
/// «3D-просмотр» и (опционально) «Открыть подарок».
struct ShowcaseMenu: View {
    let entries: [ShowcaseEntry]
    let ownerName: String?
    var onOpenGift: ((String) -> Void)? = nil

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index: Int
    @State private var show3D: Showcase3DTarget?
    @State private var appeared = false

    init(entries: [ShowcaseEntry], initialIndex: Int, ownerName: String? = nil, onOpenGift: ((String) -> Void)? = nil) {
        self.entries = entries
        self.ownerName = ownerName
        self.onOpenGift = onOpenGift
        let safe = entries.isEmpty ? 0 : min(max(0, initialIndex), entries.count - 1)
        _index = State(initialValue: safe)
    }

    private var current: ShowcaseEntry? {
        guard index >= 0, index < entries.count else { return nil }
        return entries[index]
    }

    var body: some View {
        ZStack {
            SandiBackground()
            VStack(spacing: 0) {
                header
                if entries.isEmpty {
                    EmptyStateView(icon: "gift", title: "Витрина пуста", subtitle: "Закрепите подарки в профиле — они появятся здесь.")
                        .frame(maxHeight: .infinity)
                } else {
                    pager
                    dots
                    actions
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
        .sheet(item: $show3D) { target in
            Gift3DView(giftId: target.giftId, initialSkin: target.skinId, initialBackdrop: target.backdropId)
                .environmentObject(model)
        }
        .onAppear { appeared = true }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Подарки у ника").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
                Text(ownerName.map { "@" + $0 } ?? "Закреплённые подарки")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
            }
            Spacer(minLength: 6)
            if !entries.isEmpty {
                Text("\(index + 1) / \(entries.count)")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
            }
            GlassIconButton(systemName: "xmark", size: 40) { dismiss() }
                .accessibilityLabel("Закрыть")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }

    // MARK: - Карусель

    private var pager: some View {
        TabView(selection: $index) {
            ForEach(Array(entries.enumerated()), id: \.offset) { pair, entry in
                ShowcasePage(entry: entry, skinName: skinName(entry), backdropName: backdropName(entry), reduceMotion: reduceMotion)
                    .tag(pair)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<min(entries.count, 8), id: \.self) { i in
                Capsule()
                    .fill(i == index ? Sandi.gold : Color.white.opacity(0.22))
                    .frame(width: i == index ? 20 : 6, height: 6)
                    .animation(reduceMotion ? nil : Motion.soft, value: index)
            }
            if entries.count > 8 {
                Text("+\(entries.count - 8)")
                    .font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(Sandi.faint)
            }
        }
        .padding(.vertical, 8)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if let e = current {
                Button {
                    Haptics.medium()
                    show3D = Showcase3DTarget(giftId: e.giftId, skinId: e.skinId, backdropId: e.backdropId)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "cube.transparent.fill").font(.system(size: 14, weight: .bold))
                        Text("3D-просмотр").font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(Sandi.accentGradient))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.97))

                if let open = onOpenGift {
                    SoftButton(title: "Открыть подарок", systemImage: "gift.fill", tint: Sandi.text) {
                        Haptics.light()
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { open(e.giftId) }
                    }
                }
            }
            Button {
                Haptics.light()
                dismiss()
            } label: {
                Text("Закрыть")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.98))
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 12)
        .animation(reduceMotion ? nil : Motion.appear, value: appeared)
    }

    private func skinName(_ e: ShowcaseEntry) -> String? {
        model.skins.first(where: { $0.id == e.skinId })?.name
    }

    private func backdropName(_ e: ShowcaseEntry) -> String? {
        model.backdrops.first(where: { $0.id == e.backdropId })?.name
    }
}

// MARK: - Страница подарка

private struct ShowcasePage: View {
    let entry: ShowcaseEntry
    let skinName: String?
    let backdropName: String?
    let reduceMotion: Bool
    @EnvironmentObject private var model: AppModel
    @State private var breathe = false

    private var rarityColor: Color { Sandi.rarityColor(entry.rarity) }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(rarityColor.opacity(0.34))
                    .frame(width: 190, height: 190)
                    .blur(radius: 54)
                    .scaleEffect(breathe ? 1.12 : 0.9)
                Circle()
                    .strokeBorder(
                        LinearGradient(colors: [rarityColor.opacity(0.65), Color.white.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.2
                    )
                    .frame(width: 236, height: 236)
                    .scaleEffect(breathe ? 1.04 : 0.96)
                GiftSkinArt(
                    giftId: entry.giftId,
                    model: entry.modelId,
                    skinId: entry.skinId,
                    backdropId: entry.backdropId,
                    size: 232,
                    showBackdrop: false
                )
                .scaleEffect(breathe ? 1.025 : 0.985)
                .shadow(color: rarityColor.opacity(0.58), radius: 28, x: 0, y: 12)
            }
            .frame(height: 264)
            .frame(maxWidth: .infinity)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Text(entry.emoji).font(.system(size: 20))
                    Text(entry.title)
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                HStack(spacing: 6) {
                    if !entry.rarity.isEmpty { RarityPill(rarity: entry.rarity) }
                    if let num = entry.num, num > 0 {
                        Text("#\(num)")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.07)))
                    }
                }
                if let sk = skinName, entry.skinId != "classic" || true {
                    Text("Скин: \(sk)\(backdropName.map { " · Фон: \($0)" } ?? "")")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 18)

            Text("Нажмите «3D-просмотр», чтобы повертеть подарок, или листайте вбок — здесь все закреплённые подарки.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}
