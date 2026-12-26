import SwiftUI
import Foundation

// MARK: - Файл-приватные хелперы подарков

private let giftRarityOrder: [String] = ["Обычный", "Редкий", "Эпический", "Легендарный", "Heirloom", "Мифический"]

/// Русская плюрализация: giftPlural(2, "подарок", "подарка", "подарков") → "подарка".
private func giftPlural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let mod10 = abs(n) % 10
    let mod100 = abs(n) % 100
    if mod10 == 1 && mod100 != 11 { return one }
    if mod10 >= 2 && mod10 <= 4 && !(mod100 >= 12 && mod100 <= 14) { return few }
    return many
}

private func giftPct(_ bonus: Double) -> String {
    let n = Int((bonus * 100).rounded())
    return n <= 0 ? "0%" : "+\(n)%"
}

private func giftSigned(_ n: Int) -> String {
    return n > 0 ? "+\(Fmt.num(n))" : Fmt.num(n)
}

private func giftRarityBlurb(_ rarity: String) -> String {
    let r = rarity.lowercased()
    if r.contains("миф") || r.contains("myth") {
        return "Мифический подарок — вершина коллекции Sandi: его почти невозможно встретить, и он сразу становится центром внимания."
    }
    if r.contains("heirloom") || r.contains("наслед") {
        return "Heirloom — наследственный подарок с особым статусом: таких экземпляров выпущено совсем немного."
    }
    if r.contains("легенд") || r.contains("legend") {
        return "Легендарный подарок — редкость, которую замечают: он ярко светится в чате и коллекции."
    }
    if r.contains("эпич") || r.contains("epic") {
        return "Эпический подарок — смелый выбор для тех, кто любит выделяться."
    }
    if r.contains("редк") || r.contains("rare") {
        return "Редкий подарок — приятный знак внимания с характером."
    }
    return "Обычный подарок — тёплый знак внимания, с которого начинается коллекция."
}

private func giftCardDescription(_ gift: GiftDef) -> String {
    return giftRarityBlurb(gift.rarity) + " У подарка уникальный номер: после отправки он появится в чате и в коллекции получателя, а фон и стиль можно выбрать ниже — от них зависит ценность."
}

// MARK: - Корень вкладки «Подарки»

struct GiftsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tab: GiftTab = .showcase
    @State private var rarityFilter: String = "Все"
    @State private var bootLoading = false
    @State private var mineLoading = false
    @State private var refreshing = false
    @State private var quickGift: GiftDef? = nil
    @Namespace private var segmentNS

    private var giftGridColumns: [GridItem] {
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    }

    var body: some View {
        ZStack(alignment: .top) {
            SandiBackground()
            ScrollView {
                VStack(spacing: 14) {
                    GiftSegmentedControl(selection: $tab, namespace: segmentNS, mineCount: model.myGifts.count)
                        .padding(.horizontal, 18)
                    if tab == .showcase {
                        showcaseContent
                    } else {
                        MyGiftsView(loading: bootLoading || mineLoading, onShowcase: { selectTab(.showcase) })
                    }
                }
                .padding(.top, 86)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .refreshable { await model.refreshGiftData() }
            header
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await initialLoad() }
        .onChange(of: tab) { _, newTab in
            if newTab == .mine && model.myGifts.isEmpty && !bootLoading && !mineLoading {
                mineLoading = true
                Task {
                    await model.loadMyGifts()
                    mineLoading = false
                }
            }
        }
        .onChange(of: availableRarities) { _, newValue in
            if rarityFilter != "Все" && !newValue.contains(rarityFilter) {
                rarityFilter = "Все"
            }
        }
        .alert("Подарить себе?", isPresented: quickGiftAlertBinding, presenting: quickGift) { gift in
            Button {
                sendGiftToSelf(gift)
                quickGift = nil
            } label: {
                Text(model.infinite ? "Подарить" : "Подарить за \(Fmt.num(gift.price)) scoins")
            }
            Button("Отмена", role: .cancel) { quickGift = nil }
        } message: { gift in
            Text(model.infinite
                 ? "«\(gift.title)» появится в вашей коллекции и в «Избранном». Безлимит владельца: scoins не спишутся."
                 : "«\(gift.title)» появится в вашей коллекции и в «Избранном». Спишется \(Fmt.num(gift.price)) scoins — базовая цена, без фона и стиля.")
        }
    }

    // MARK: Заголовок

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Подарки")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            GlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    GiftBalanceCapsule(coins: model.coins, infinite: model.infinite)
                    GiftRefreshButton(busy: refreshing) { refreshAll() }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .background {
            LinearGradient(
                colors: [Sandi.bg.opacity(0.97), Sandi.bg.opacity(0.88), Sandi.bg.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        }
    }

    private var subtitle: String {
        guard !model.gifts.isEmpty else {
            return (bootLoading || model.giftsLoading) ? "Загружаем витрину…" : "Витрина подарков Sandi"
        }
        var parts: [String] = []
        parts.append("\(model.gifts.count) \(giftPlural(model.gifts.count, "подарок", "подарка", "подарков"))")
        if !model.backdrops.isEmpty {
            parts.append("\(model.backdrops.count) \(giftPlural(model.backdrops.count, "фон", "фона", "фонов"))")
        }
        if !model.skins.isEmpty {
            parts.append("\(model.skins.count) \(giftPlural(model.skins.count, "стиль", "стиля", "стилей"))")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Загрузка и обновление

    private func initialLoad() async {
        if model.gifts.isEmpty {
            bootLoading = true
            defer { bootLoading = false }
            await model.loadCoins()
            await model.loadMyGifts()
        } else {
            bootLoading = false
        }
    }

    private func refreshAll() {
        guard !refreshing else { return }
        refreshing = true
        Task {
            await model.refreshGiftData()
            refreshing = false
        }
    }

    // MARK: Витрина

    private var availableRarities: [String] {
        var present = Set(model.gifts.map { $0.rarity })
        var ordered: [String] = []
        for rarity in giftRarityOrder where present.contains(rarity) {
            ordered.append(rarity)
            present.remove(rarity)
        }
        ordered.append(contentsOf: present.sorted())
        return ordered
    }

    private var activeFilter: String {
        if rarityFilter == "Все" || availableRarities.contains(rarityFilter) { return rarityFilter }
        return "Все"
    }

    private var rarityCounts: [String: Int] {
        var out: [String: Int] = [:]
        for gift in model.gifts { out[gift.rarity, default: 0] += 1 }
        return out
    }

    private var catalogEntries: [GiftCatalogEntry] {
        let filtered: [GiftDef]
        if activeFilter == "Все" {
            filtered = model.gifts
        } else {
            filtered = model.gifts.filter { $0.rarity == activeFilter }
        }
        return filtered.enumerated().map { pair in
            GiftCatalogEntry(id: pair.element.id, index: pair.offset, gift: pair.element)
        }
    }

    @ViewBuilder private var showcaseContent: some View {
        if model.gifts.isEmpty {
            if bootLoading || model.giftsLoading {
                GiftCatalogSkeleton()
                    .padding(.horizontal, 18)
            } else if let err = model.giftsError {
                errorBlock(err)
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
            } else {
                EmptyStateView(
                    icon: "gift",
                    title: "Витрина пока пуста",
                    subtitle: "Подарки скоро появятся — загляните чуть позже или обновите экран."
                )
                .padding(.horizontal, 18)
            }
        } else {
            VStack(spacing: 12) {
                if let err = model.giftsError {
                    errorBlock(err)
                        .padding(.horizontal, 18)
                }
                GiftFilterBar(
                    rarities: availableRarities,
                    counts: rarityCounts,
                    total: model.gifts.count,
                    selection: $rarityFilter
                )
                if catalogEntries.isEmpty {
                    EmptyStateView(
                        icon: "sparkles",
                        title: "Нет подарков этой редкости",
                        subtitle: "Выберите другой фильтр — или посмотрите всю витрину."
                    )
                    .padding(.horizontal, 18)
                } else {
                    LazyVGrid(columns: giftGridColumns, spacing: 12) {
                        ForEach(catalogEntries) { entry in
                            GiftCardView(
                                gift: entry.gift,
                                index: entry.index,
                                selfGiftAvailable: hasSelfAccount,
                                canGiftSelf: canGiftSelf(entry.gift),
                                onOpen: { openGift(entry.gift) },
                                onGiftSelf: { quickGift = entry.gift }
                            )
                        }
                    }
                    .padding(.horizontal, 18)
                    .animation(reduceMotion ? nil : Motion.appear, value: activeFilter)
                }
            }
        }
    }

    @ViewBuilder private func errorBlock(_ message: String) -> some View {
        VStack(spacing: 8) {
            ErrorBanner(text: message)
            SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                refreshAll()
            }
        }
    }

    // MARK: Действия

    private var hasSelfAccount: Bool {
        if let name = model.me?.username, !name.isEmpty { return true }
        return false
    }

    private func canGiftSelf(_ gift: GiftDef) -> Bool {
        guard hasSelfAccount else { return false }
        return model.infinite || model.coins >= gift.price
    }

    private func openGift(_ gift: GiftDef) {
        Haptics.selection()
        model.push(.gift(gift.id))
    }

    private func selectTab(_ newTab: GiftTab) {
        guard tab != newTab else { return }
        Haptics.selection()
        withAnimation(reduceMotion ? nil : Motion.tab) { tab = newTab }
    }

    private var quickGiftAlertBinding: Binding<Bool> {
        Binding(get: { quickGift != nil }, set: { newValue in
            if !newValue { quickGift = nil }
        })
    }

    private func sendGiftToSelf(_ gift: GiftDef) {
        guard let myName = model.me?.username, !myName.isEmpty else { return }
        Task {
            do {
                let resp = try await model.sendGift(to: myName, gift: gift.id, backdrop: "classic", skin: "classic")
                Haptics.success()
                model.showToast("Подарок у вас · \(Fmt.num(resp.cost)) scoins", icon: "gift.fill", color: Sandi.gold)
                await model.loadCoins()
            } catch {
                Haptics.error()
                let message = (error as? APIError)?.message ?? "Не удалось подарить подарок"
                model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            }
        }
    }
}

// MARK: - Сегмент «Витрина / Мои подарки»

private enum GiftTab: String, CaseIterable, Hashable {
    case showcase
    case mine

    var title: String {
        switch self {
        case .showcase: return "Витрина"
        case .mine: return "Мои подарки"
        }
    }

    var icon: String {
        switch self {
        case .showcase: return "sparkles"
        case .mine: return "gift.fill"
        }
    }
}

private struct GiftSegmentedControl: View {
    @Binding var selection: GiftTab
    var namespace: Namespace.ID
    let mineCount: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            segment(.showcase)
            segment(.mine)
        }
        .padding(4)
        .sandiGlassCapsule()
        .animation(reduceMotion ? nil : Motion.tab, value: selection)
    }

    private func segment(_ tab: GiftTab) -> some View {
        Button {
            guard selection != tab else { return }
            Haptics.selection()
            withAnimation(reduceMotion ? nil : Motion.tab) { selection = tab }
        } label: {
            ZStack {
                if selection == tab {
                    Capsule(style: .continuous)
                        .fill(Sandi.accentGradient)
                        .matchedGeometryEffect(id: "giftSegmentPill", in: namespace)
                        .shadow(color: Sandi.accent.opacity(0.45), radius: 10, x: 0, y: 5)
                }
                HStack(spacing: 6) {
                    Image(systemName: tab.icon)
                        .font(.system(size: 12, weight: .bold))
                    Text(tab.title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    if tab == .mine && mineCount > 0 {
                        Text("\(mineCount)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(selection == tab ? Color.white.opacity(0.22) : Color.white.opacity(0.08)))
                    }
                }
                .foregroundStyle(selection == tab ? Color.white : Sandi.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .padding(.horizontal, 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
    }
}

// MARK: - Баланс, монетка, обновление

private struct GiftCoinIcon: View {
    var size: CGFloat = 14

    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [Sandi.gold, Color(hex: "FF9F43")], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6))
            .overlay(
                Text("S")
                    .font(.system(size: size * 0.62, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: "4A2B00"))
            )
            .accessibilityHidden(true)
    }
}

private struct GiftBalanceCapsule: View {
    let coins: Int
    let infinite: Bool

    var body: some View {
        HStack(spacing: 5) {
            GiftCoinIcon(size: 14)
            Text(infinite ? "∞" : Fmt.num(coins))
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
                .contentTransition(.numericText())
                .lineLimit(1)
            if !infinite {
                Text("scoins")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .sandiGlassCapsule()
        .animation(Motion.soft, value: coins)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(infinite ? "Безлимитный баланс" : "Баланс \(Fmt.num(coins)) scoins"))
    }
}

private struct GiftRefreshButton: View {
    let busy: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Group {
                if busy {
                    ProgressView()
                        .tint(Sandi.text)
                        .scaleEffect(0.72)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Sandi.text)
                }
            }
            .frame(width: 40, height: 40)
            .contentShape(Circle())
            .animation(Motion.soft, value: busy)
        }
        .buttonStyle(PressScaleStyle())
        .sandiGlass(Circle(), interactive: true)
        .disabled(busy)
    }
}

// MARK: - Чипы-фильтры редкости

private struct GiftFilterBar: View {
    let rarities: [String]
    let counts: [String: Int]
    let total: Int
    @Binding var selection: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    GiftFilterChip(
                        title: "Все",
                        count: total,
                        color: Sandi.accent,
                        selected: selection == "Все",
                        showsDot: false
                    ) {
                        choose("Все")
                    }
                    ForEach(rarities, id: \.self) { rarity in
                        GiftFilterChip(
                            title: rarity,
                            count: counts[rarity] ?? 0,
                            color: Sandi.rarityColor(rarity),
                            selected: selection == rarity,
                            showsDot: true
                        ) {
                            choose(rarity)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 3)
            }
        }
    }

    private func choose(_ value: String) {
        guard selection != value else { return }
        withAnimation(Motion.appear) { selection = value }
    }
}

private struct GiftFilterChip: View {
    let title: String
    let count: Int
    let color: Color
    let selected: Bool
    let showsDot: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            onTap()
        } label: {
            chipLabel
        }
        .buttonStyle(PressScaleStyle(scale: 0.95))
    }

    private var content: some View {
        HStack(spacing: 6) {
            if showsDot {
                Circle()
                    .fill(selected ? Color.white : color)
                    .frame(width: 6, height: 6)
            }
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .lineLimit(1)
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .opacity(0.72)
                .lineLimit(1)
        }
        .foregroundStyle(selected ? Color.white : Sandi.text.opacity(0.9))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var chipLabel: some View {
        if selected {
            content
                .background {
                    Capsule(style: .continuous)
                        .fill(LinearGradient(colors: [color, color.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                        .shadow(color: color.opacity(0.35), radius: 8, x: 0, y: 4)
                }
                .contentShape(Capsule())
        } else {
            content
                .sandiGlassCapsule(interactive: true)
                .contentShape(Capsule())
        }
    }
}

// MARK: - Скелетоны

private struct GiftCatalogSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var columns: [GridItem] {
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(0..<9, id: \.self) { index in
                VStack(spacing: 9) {
                    Circle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 82, height: 82)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 11)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                        .frame(width: 48, height: 9)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7)
                }
                .opacity(reduceMotion ? 0.75 : (pulse ? 0.55 : 1))
                .animation(
                    reduceMotion ? nil : Animation.easeInOut(duration: 0.9).repeatForever(autoreverses: true).delay(Double(index % 3) * 0.12),
                    value: pulse
                )
            }
        }
        .onAppear { pulse = true }
    }
}

private struct GiftMineSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 92, height: 92)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 110, height: 12)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                            .frame(width: 70, height: 10)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                            .frame(width: 130, height: 14)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7)
                }
                .opacity(reduceMotion ? 0.75 : (pulse ? 0.55 : 1))
                .animation(
                    reduceMotion ? nil : Animation.easeInOut(duration: 0.9).repeatForever(autoreverses: true).delay(Double(index) * 0.12),
                    value: pulse
                )
            }
        }
        .padding(.horizontal, 18)
        .onAppear { pulse = true }
    }
}

// MARK: - Карточка витрины

private struct GiftCatalogEntry: Identifiable {
    let id: String
    let index: Int
    let gift: GiftDef
}

private struct GiftCardView: View {
    let gift: GiftDef
    let index: Int
    let selfGiftAvailable: Bool
    let canGiftSelf: Bool
    let onOpen: () -> Void
    let onGiftSelf: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    private var rarityColor: Color { Sandi.rarityColor(gift.rarity) }

    var body: some View {
        Button {
            onOpen()
        } label: {
            cardLabel
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .contextMenu {
            Button {
                Haptics.selection()
                onOpen()
            } label: {
                Label("Открыть", systemImage: "eye.fill")
            }
            if selfGiftAvailable {
                Button {
                    Haptics.light()
                    onGiftSelf()
                } label: {
                    Label("Подарить себе", systemImage: "gift.fill")
                }
                .disabled(!canGiftSelf)
            }
            Button {
                Haptics.selection()
                onOpen()
            } label: {
                Label("Подарить…", systemImage: "paperplane.fill")
            }
        }
        .opacity(visible ? 1 : 0)
        .offset(y: visible ? 0 : 18)
        .scaleEffect(visible ? 1 : 0.94)
        .onAppear {
            guard !visible else { return }
            if reduceMotion {
                visible = true
            } else {
                withAnimation(Motion.appear.delay(min(Double(index) * 0.035, 0.45))) { visible = true }
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
    }

    private var art: some View {
        ZStack {
            RadialGradient(
                colors: [rarityColor.opacity(0.52), rarityColor.opacity(0.16), Color.clear],
                center: .center,
                startRadius: 4,
                endRadius: 74
            )
            Circle()
                .fill(rarityColor.opacity(0.30))
                .frame(width: 74, height: 74)
                .blur(radius: 22)
            GiftImage(id: gift.model, size: 86)
                .shadow(color: rarityColor.opacity(0.5), radius: 12, x: 0, y: 5)
        }
        .frame(height: 92)
        .frame(maxWidth: .infinity)
    }

    private var info: some View {
        VStack(spacing: 7) {
            Text(gift.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
                .frame(height: 30, alignment: .center)

            HStack(spacing: 4) {
                Circle().fill(rarityColor).frame(width: 6, height: 6)
                Text(gift.rarity)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(rarityColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(rarityColor.opacity(0.14)))
            .overlay(Capsule(style: .continuous).strokeBorder(rarityColor.opacity(0.34), lineWidth: 0.7))
            .frame(maxWidth: .infinity, alignment: .center)

            HStack(spacing: 3) {
                GiftCoinIcon(size: 11)
                Text(Fmt.num(gift.price))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            Text(gift.left > 0 ? "осталось \(Fmt.num(gift.left))" : "тираж закончился")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(gift.left > 0 ? Sandi.faint : Sandi.danger)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity)
    }

    private var cardLabel: some View {
        VStack(spacing: 8) {
            art
            info
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 11)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [rarityColor.opacity(0.16), Color.white.opacity(0.02)], startPoint: .top, endPoint: .bottom))
        }
        .sandiGlassCard(radius: 24)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(rarityColor.opacity(0.26), lineWidth: 0.8)
        }
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - «Мои подарки»

struct MyGiftsView: View {
    var loading: Bool = false
    var onShowcase: () -> Void = {}
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var restyleItem: GiftItemDto? = nil
    @State private var sellTarget: GiftItemDto? = nil
    @State private var sellingId: Int64? = nil

    private var totalValue: Int {
        return model.myGifts.reduce(0) { $0 + $1.value }
    }

    private var totalSell: Int {
        return model.sellPrice(value: totalValue)
    }

    private var uniqueCount: Int {
        return Set(model.myGifts.map { $0.gift }).count
    }

    private var salePercent: Int {
        return max(0, min(100, 100 - model.commission))
    }

    private var ownedEntries: [OwnedGiftEntry] {
        return model.myGifts.enumerated().map { pair in
            OwnedGiftEntry(id: pair.element.id, index: pair.offset, item: pair.element)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if model.myGifts.isEmpty {
                if loading {
                    GiftMineSkeleton()
                } else {
                    emptyState
                }
            } else {
                GiftCollectionSummary(
                    count: model.myGifts.count,
                    unique: uniqueCount,
                    value: totalValue,
                    sell: totalSell,
                    salePercent: salePercent
                )
                .padding(.horizontal, 18)

                LazyVStack(spacing: 12) {
                    ForEach(ownedEntries) { entry in
                        OwnedGiftCardView(
                            item: entry.item,
                            index: entry.index,
                            selling: sellingId == entry.item.id,
                            onRestyle: {
                                Haptics.light()
                                restyleItem = entry.item
                            },
                            onSell: {
                                Haptics.light()
                                sellTarget = entry.item
                            }
                        )
                    }
                }
                .padding(.horizontal, 18)
                .animation(reduceMotion ? nil : Motion.appear, value: model.myGifts)
            }
        }
        .sheet(item: $restyleItem) { item in
            GiftRestyleSheet(item: item) { _ in
                restyleItem = nil
            }
        }
        .alert("Продать подарок?", isPresented: sellAlertBinding, presenting: sellTarget) { item in
            Button("Продать за \(Fmt.num(item.sellPrice)) scoins", role: .destructive) {
                sell(item)
                sellTarget = nil
            }
            Button("Отмена", role: .cancel) { sellTarget = nil }
        } message: { item in
            Text("«\(item.title)» #\(item.num) исчезнет из коллекции. Вы получите \(Fmt.num(item.sellPrice)) scoins: ценность \(Fmt.num(item.value)) минус комиссия \(model.commission)%.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 2) {
            EmptyStateView(
                icon: "gift",
                title: "Подарков пока нет",
                subtitle: "Загляните в витрину: выберите подарок, оформите фон и стиль — и он появится в вашей коллекции."
            )
            SoftButton(title: "В витрину", systemImage: "sparkles") {
                onShowcase()
            }
            .padding(.horizontal, 44)
            .padding(.top, 6)
        }
        .padding(.top, 6)
        .padding(.horizontal, 18)
    }

    private var sellAlertBinding: Binding<Bool> {
        Binding(get: { sellTarget != nil }, set: { newValue in
            if !newValue { sellTarget = nil }
        })
    }

    private func sell(_ item: GiftItemDto) {
        guard sellingId == nil else { return }
        sellingId = item.id
        Task {
            do {
                let resp = try await model.sellGift(itemId: item.id)
                sellingId = nil
                Haptics.success()
                let payout = resp.payout ?? item.sellPrice
                model.showToast("Подарок продан · +\(Fmt.num(payout)) scoins", icon: "tag.fill", color: Sandi.success)
            } catch {
                sellingId = nil
                Haptics.error()
                let message = (error as? APIError)?.message ?? "Не удалось продать подарок"
                model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            }
        }
    }
}

// MARK: - Сводка коллекции

private struct OwnedGiftEntry: Identifiable {
    let id: Int64
    let index: Int
    let item: GiftItemDto
}

private struct GiftCollectionSummary: View {
    let count: Int
    let unique: Int
    let value: Int
    let sell: Int
    let salePercent: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("КОЛЛЕКЦИЯ")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .kerning(0.7)
                        .foregroundStyle(Sandi.text.opacity(0.72))
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("\(count)")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(Sandi.text)
                        Text(giftPlural(count, "подарок", "подарка", "подарков"))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Sandi.muted)
                    }
                    Text("Уникальных: \(unique)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Sandi.muted)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Sandi.gold.opacity(0.34), Sandi.accent2.opacity(0.26)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 56, height: 56)
                        .blur(radius: 10)
                    GiftImage(id: "crown", size: 48)
                        .shadow(color: Sandi.gold.opacity(0.45), radius: 10, x: 0, y: 4)
                }
            }
            HStack(spacing: 10) {
                GiftStatTile(title: "Ценность", value: value, icon: "sparkles", color: Sandi.gold)
                GiftStatTile(title: "Продажа \(salePercent)%", value: sell, icon: "tag.fill", color: Sandi.success)
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Sandi.accent.opacity(0.34), Sandi.accent2.opacity(0.20), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .sandiGlassCard(radius: 26, tint: Sandi.accent.opacity(0.22))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        }
    }
}

private struct GiftStatTile: View {
    let title: String
    let value: Int
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(color.opacity(0.16)).frame(width: 28, height: 28)
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 3) {
                    GiftCoinIcon(size: 10)
                    Text(Fmt.num(value))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.055))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
        }
    }
}

// MARK: - Карточка своего подарка

private struct GiftTraitChip: View {
    let label: String
    let name: String
    let from: String
    let to: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: from), Color(hex: to)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6))
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .lineLimit(1)
            Text(name)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Sandi.text.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }
}

private struct OwnedGiftCardView: View {
    let item: GiftItemDto
    let index: Int
    let selling: Bool
    let onRestyle: () -> Void
    let onSell: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    private var rarityColor: Color { Sandi.rarityColor(item.rarity) }
    private var skinFrom: String { model.skin(item.skin)?.from ?? item.colorFrom }
    private var skinTo: String { model.skin(item.skin)?.to ?? item.colorTo }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            topRow
            traitRow
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 0.7)
            actionsRow
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sandiGlassCard(radius: 26)
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(rarityColor.opacity(0.22), lineWidth: 0.8)
        }
        .opacity(visible ? 1 : 0)
        .offset(y: visible ? 0 : 16)
        .onAppear {
            guard !visible else { return }
            if reduceMotion {
                visible = true
            } else {
                withAnimation(Motion.appear.delay(min(Double(index) * 0.04, 0.4))) { visible = true }
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private var topRow: some View {
        HStack(alignment: .top, spacing: 12) {
            thumbnail
            infoColumn
        }
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: item.backdropFrom), Color(hex: item.backdropTo)], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(RadialGradient(colors: [Color.white.opacity(0.30), Color.clear], center: .topLeading, startRadius: 2, endRadius: 86))
            GiftImage(id: item.model, size: 76)
                .shadow(color: Color.black.opacity(0.38), radius: 10, x: 0, y: 6)
        }
        .frame(width: 92, height: 92)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
        }
    }

    private var infoColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Spacer(minLength: 0)
                Text("#\(item.num)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
            }
            HStack(spacing: 5) {
                Circle().fill(rarityColor).frame(width: 6, height: 6)
                Text(item.rarity)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(rarityColor)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Text("Ценность")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
                GiftCoinIcon(size: 12)
                Text(Fmt.num(item.value))
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
    }

    private var traitRow: some View {
        HStack(spacing: 6) {
            GiftTraitChip(label: "Фон", name: item.backdropName, from: item.backdropFrom, to: item.backdropTo)
            GiftTraitChip(label: "Стиль", name: item.skinName, from: skinFrom, to: skinTo)
            Spacer(minLength: 0)
        }
    }

    private var actionsRow: some View {
        GlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                SoftButton(title: "Стиль и фон", systemImage: "paintpalette.fill", tint: Sandi.text) {
                    onRestyle()
                }
                .disabled(selling)
                .opacity(selling ? 0.55 : 1)

                SoftButton(
                    title: selling ? "Продаём…" : "Продать за \(Fmt.num(item.sellPrice))",
                    systemImage: selling ? "hourglass" : "tag.fill",
                    tint: Sandi.gold
                ) {
                    onSell()
                }
                .disabled(selling)
                .opacity(selling ? 0.55 : 1)
            }
        }
    }
}

// MARK: - Экран подарка

struct GiftDetailView: View {
    let giftId: String
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @State private var selectedBackdropId: String = ""
    @State private var selectedSkinId: String = ""
    @State private var selectedRecipient: GiftRecipient? = nil
    @State private var pickerPresented = false
    @State private var sending = false
    @State private var sendError: String? = nil
    @State private var didAttempt = false
    @State private var showConfetti = false
    @State private var show3D = false

    var body: some View {
        ZStack(alignment: .top) {
            SandiBackground()
            detailBody
            if showConfetti {
                ConfettiBurst()
                    .transition(.opacity)
                    .zIndex(5)
            }
            detailHeader
                .zIndex(10)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await prepare() }
        .sheet(isPresented: $show3D) {
            Gift3DView(giftId: giftId, initialSkin: skinId, initialBackdrop: backdropId)
                .environmentObject(model)
        }
        .sheet(isPresented: $pickerPresented) {
            RecipientPickerSheet(
                recipients: recipients,
                selectedId: selectedRecipient?.id,
                token: model.token
            ) { recipient in
                selectedRecipient = recipient
            }
        }
    }

    @ViewBuilder private var detailBody: some View {
        if let gift = model.giftDef(giftId) {
            content(for: gift)
        } else if model.giftsLoading || !didAttempt {
            detailLoading
        } else if let err = model.giftsError {
            detailError(err)
        } else {
            detailNotFound
        }
    }

    // MARK: Выбор фона/стиля

    private var backdropId: String {
        if !selectedBackdropId.isEmpty, model.backdrops.contains(where: { $0.id == selectedBackdropId }) {
            return selectedBackdropId
        }
        if model.backdrops.contains(where: { $0.id == "classic" }) { return "classic" }
        return model.backdrops.first?.id ?? "classic"
    }

    private var skinId: String {
        if !selectedSkinId.isEmpty, model.skins.contains(where: { $0.id == selectedSkinId }) {
            return selectedSkinId
        }
        if model.skins.contains(where: { $0.id == "classic" }) { return "classic" }
        return model.skins.first?.id ?? "classic"
    }

    private func backdropOptions(for gift: GiftDef) -> [GiftTraitOption] {
        let currentSkin = skinId
        return model.backdrops.map { backdrop in
            GiftTraitOption(
                id: backdrop.id,
                name: backdrop.name,
                rarity: backdrop.rarity,
                from: backdrop.from,
                to: backdrop.to,
                bonus: backdrop.bonus,
                value: model.giftValue(price: gift.price, backdropId: backdrop.id, skinId: currentSkin)
            )
        }
    }

    private func skinOptions(for gift: GiftDef) -> [GiftTraitOption] {
        let currentBackdrop = backdropId
        return model.skins.map { skin in
            GiftTraitOption(
                id: skin.id,
                name: skin.name,
                rarity: skin.rarity,
                from: skin.from,
                to: skin.to,
                bonus: skin.bonus,
                value: model.giftValue(price: gift.price, backdropId: currentBackdrop, skinId: skin.id)
            )
        }
    }

    // MARK: Получатели

    private var recipients: [GiftRecipient] {
        var out: [GiftRecipient] = []
        let myName = (model.me?.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !myName.isEmpty {
            out.append(GiftRecipient(
                id: "self",
                username: myName,
                title: "Себе",
                subtitle: "Подарок останется у вас · «Избранное»",
                avatar: model.me?.avatar,
                isSelf: true
            ))
        }
        for entry in model.recipientTargets() {
            guard let username = entry.target.dmUsername, !username.isEmpty else { continue }
            if !myName.isEmpty && username.lowercased() == myName.lowercased() { continue }
            let status = entry.isBot ? "бот" : (entry.online ? "в сети" : "был(а) недавно")
            out.append(GiftRecipient(
                id: entry.id,
                username: username,
                title: entry.title,
                subtitle: status,
                avatar: entry.avatar,
                isSelf: false
            ))
        }
        return out
    }

    // MARK: Контент

    private func content(for gift: GiftDef) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                GiftHeroCard(gift: gift, skinId: skinId, backdropId: backdropId)
                    .padding(.horizontal, 18)
                Button {
                    Haptics.medium()
                    show3D = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "cube.transparent.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Sandi.accent3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("3D-просмотр").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                            Text("Поверните подарок пальцем — нативно, без веба").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Sandi.faint)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(PressScaleStyle(scale: 0.98))
                .sandiGlassCard(radius: 20)
                .padding(.horizontal, 18)
                valueSection(for: gift)
                recipientSection
                    .padding(.horizontal, 18)
                sendSection(for: gift)
                    .padding(.horizontal, 18)
            }
            .padding(.top, 82)
            .padding(.bottom, 44)
        }
        .scrollIndicators(.hidden)
    }

    private func valueSection(for gift: GiftDef) -> some View {
        let bd = model.backdrop(backdropId)
        let sk = model.skin(skinId)
        let bdName = bd?.name ?? "—"
        let skName = sk?.name ?? "—"
        let bdBonus = bd?.bonus ?? 0
        let skBonus = sk?.bonus ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ценность фонов и стилей")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                HStack(spacing: 6) {
                    Text("цена × (1 + фон) × (1 + стиль)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.accent3)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Sandi.accent3.opacity(0.12)))
                        .overlay(Capsule().strokeBorder(Sandi.accent3.opacity(0.28), lineWidth: 0.7))
                    Spacer(minLength: 0)
                }
                Text("Ценность = \(Fmt.num(gift.price)) × (1 + бонус фона) × (1 + бонус стиля). Сейчас: фон «\(bdName)» (\(giftPct(bdBonus))) и стиль «\(skName)» (\(giftPct(skBonus))).")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Sandi.muted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)

            GiftTraitPicker(
                title: "Фоны",
                subtitle: "\(model.backdrops.count) шт. · ценность с выбранным стилем",
                options: backdropOptions(for: gift),
                selectedId: backdropId
            ) { newId in
                withAnimation(reduceMotion ? nil : Motion.soft) { selectedBackdropId = newId }
            }

            GiftTraitPicker(
                title: "Стили",
                subtitle: "\(model.skins.count) шт. · ценность с выбранным фоном",
                options: skinOptions(for: gift),
                selectedId: skinId
            ) { newId in
                withAnimation(reduceMotion ? nil : Motion.soft) { selectedSkinId = newId }
            }

            valueSummary(for: gift)
                .padding(.horizontal, 18)
        }
    }

    private func valueSummary(for gift: GiftDef) -> some View {
        let bd = model.backdrop(backdropId)
        let sk = model.skin(skinId)
        let bdBonus = bd?.bonus ?? 0
        let skBonus = sk?.bonus ?? 0
        let afterBd = Int((Double(gift.price) * (1.0 + bdBonus)).rounded())
        let total = model.giftValue(price: gift.price, backdropId: backdropId, skinId: skinId)
        let sell = model.sellPrice(value: total)
        let addBd = afterBd - gift.price
        let addSk = total - afterBd
        return VStack(spacing: 0) {
            GiftSummaryRow(label: "Цена", value: "\(Fmt.num(gift.price)) scoins", accent: Sandi.text)
            GiftSummaryRow(label: "Фон «\(bd?.name ?? "—")»", value: giftSigned(addBd), detail: giftPct(bdBonus), accent: Sandi.text)
            GiftSummaryRow(label: "Стиль «\(sk?.name ?? "—")»", value: giftSigned(addSk), detail: giftPct(skBonus), accent: Sandi.text)
            Divider().overlay(Color.white.opacity(0.08)).padding(.vertical, 8)
            GiftSummaryRow(label: "Ценность подарка", value: "\(Fmt.num(total)) scoins", accent: Sandi.gold, bold: true)
            GiftSummaryRow(label: "Продажа", value: "\(Fmt.num(sell)) scoins", detail: "\(max(0, 100 - model.commission))%", accent: Sandi.success)
        }
        .padding(14)
        .sandiGlassCard(radius: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
        }
    }

    private var recipientSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Кому")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Spacer(minLength: 0)
                Text(selectedRecipient?.isSelf == true ? "В «Избранное»" : "В чат и коллекцию")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Sandi.faint)
            }
            Button {
                Haptics.selection()
                pickerPresented = true
            } label: {
                recipientRowLabel
            }
            .buttonStyle(PressScaleStyle(scale: 0.985))
        }
    }

    private var recipientRowLabel: some View {
        HStack(spacing: 12) {
            recipientAvatar
            VStack(alignment: .leading, spacing: 2) {
                Text(selectedRecipient?.title ?? "Выберите получателя")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(selectedRecipient?.subtitle ?? "Себе или друг из чатов")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Sandi.faint)
        }
        .padding(12)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .sandiGlassCard(radius: 20)
    }

    @ViewBuilder private var recipientAvatar: some View {
        if let recipient = selectedRecipient {
            AvatarView(
                title: recipient.title,
                imageId: AppModel.avatarImageId(recipient.avatar),
                token: model.token,
                size: 42,
                emoji: AppModel.avatarEmoji(recipient.avatar)
            )
        } else {
            ZStack {
                Circle().fill(Color.white.opacity(0.07))
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Sandi.muted)
            }
            .frame(width: 42, height: 42)
        }
    }

    private func sendSection(for gift: GiftDef) -> some View {
        let total = model.giftValue(price: gift.price, backdropId: backdropId, skinId: skinId)
        let sell = model.sellPrice(value: total)
        let affordable = model.infinite || model.coins >= total
        let ready = selectedRecipient != nil && affordable && !sending
        let buttonTitle = model.infinite ? "Подарить" : "Подарить за \(Fmt.num(total)) scoins"
        return VStack(spacing: 10) {
            if let sendError {
                ErrorBanner(text: sendError)
            }
            if let recipient = selectedRecipient {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Sandi.accent3)
                    Text(recipient.isSelf ? "Подарок останется у вас — в «Избранном» и коллекции" : "Подарок получит \(recipient.title)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            }
            PrimaryButton(title: buttonTitle, systemImage: "gift.fill", enabled: ready, loading: sending) {
                sendGift()
            }
            sendHint(total: total, affordable: affordable)
            Text("После отправки подарок можно продать за \(Fmt.num(sell)) scoins или сменить ему фон и стиль в «Моих подарках».")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Sandi.faint)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    @ViewBuilder private func sendHint(total: Int, affordable: Bool) -> some View {
        if selectedRecipient == nil {
            hintRow(
                icon: "person.crop.circle",
                text: "Выберите получателя, чтобы подарить подарок.",
                color: Sandi.muted
            )
        } else if !affordable && !model.infinite {
            hintRow(
                icon: "exclamationmark.circle.fill",
                text: "Не хватает \(Fmt.num(max(0, total - model.coins))) scoins — пополните баланс в профиле.",
                color: Sandi.danger
            )
        } else if model.infinite {
            hintRow(
                icon: "infinity",
                text: "Безлимит владельца: scoins не списываются, но тираж и номер расходуются.",
                color: Sandi.muted
            )
        } else {
            hintRow(
                icon: "checkmark.seal.fill",
                text: "Спишется \(Fmt.num(total)) scoins. Подарок появится в чате и в коллекции получателя.",
                color: Sandi.muted
            )
        }
    }

    private func hintRow(icon: String, text: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(color)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    // MARK: Заголовок и служебные состояния

    private var detailHeader: some View {
        HStack(spacing: 10) {
            GlassIconButton(systemName: "chevron.left", size: 42) {
                model.pop()
            }
            Text("Подарок")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.text)
            Spacer(minLength: 0)
            GiftBalanceCapsule(coins: model.coins, infinite: model.infinite)
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .background {
            LinearGradient(
                colors: [Sandi.bg.opacity(0.97), Sandi.bg.opacity(0.88), Sandi.bg.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        }
    }

    private var detailLoading: some View {
        VStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .frame(height: 300)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .frame(width: 180, height: 22)
            ProgressView().tint(Sandi.accent)
        }
        .padding(.horizontal, 18)
        .padding(.top, 104)
    }

    private func detailError(_ message: String) -> some View {
        VStack(spacing: 10) {
            ErrorBanner(text: message)
            SoftButton(title: "Повторить", systemImage: "arrow.clockwise") {
                retry()
            }
            SoftButton(title: "Назад", systemImage: "chevron.left") {
                model.pop()
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 104)
    }

    private var detailNotFound: some View {
        VStack(spacing: 8) {
            EmptyStateView(
                icon: "gift",
                title: "Подарок не найден",
                subtitle: "Возможно, витрина обновилась. Вернитесь к списку подарков и попробуйте снова."
            )
            SoftButton(title: "К витрине", systemImage: "chevron.left") {
                model.pop()
            }
            .padding(.horizontal, 48)
        }
        .padding(.top, 96)
    }

    // MARK: Действия

    private func prepare() async {
        if model.gifts.isEmpty {
            await model.loadCoins()
        }
        didAttempt = true
        if model.chats.isEmpty {
            await model.refreshChats()
        }
        if selectedRecipient == nil, let hint = model.giftRecipientHint, !hint.isEmpty {
            if let match = recipients.first(where: { $0.username.lowercased() == hint.lowercased() }) {
                selectedRecipient = match
            }
            model.giftRecipientHint = nil
        }
    }

    private func retry() {
        Task {
            didAttempt = false
            await model.refreshGiftData()
            didAttempt = true
        }
    }

    private func sendGift() {
        guard !sending, let recipient = selectedRecipient, let gift = model.giftDef(giftId) else { return }
        let bd = backdropId
        let sk = skinId
        sending = true
        sendError = nil
        Task {
            do {
                let resp = try await model.sendGift(to: recipient.username, gift: gift.id, backdrop: bd, skin: sk)
                sending = false
                Haptics.success()
                model.showToast("Подарок отправлен · \(Fmt.num(resp.cost)) scoins", icon: "gift.fill", color: Sandi.gold)
                withAnimation(reduceMotion ? nil : Motion.soft) { showConfetti = true }
                let delay: UInt64 = reduceMotion ? 700_000_000 : 1_050_000_000
                try? await Task.sleep(nanoseconds: delay)
                showConfetti = false
                finishAndPop()
            } catch {
                sending = false
                Haptics.error()
                let message = (error as? APIError)?.message ?? "Не удалось отправить подарок"
                sendError = message
            }
        }
    }

    private func finishAndPop() {
        if case .gift(let topId)? = model.path.last, topId == giftId {
            model.pop()
        } else if model.path.isEmpty {
            dismiss()
        }
    }
}

// MARK: - Большая карточка подарка на экране детали

private struct GiftHeroCard: View {
    let gift: GiftDef
    var skinId: String = "classic"
    var backdropId: String = "classic"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    private var rarityColor: Color { Sandi.rarityColor(gift.rarity) }
    private var skinSpec: GiftSkinSpec { GiftSkinEngine.skin(skinId) }
    private var backdropSpec: GiftBackdropSpec { GiftSkinEngine.backdrop(backdropId) }

    /// Свечение карточки: фон → скин → редкость (когда классика и там, и там).
    private var glowColor: Color {
        if backdropSpec.id != "classic" { return Color(uiColor: GiftSkinEngine.backdropGlowColor(backdropSpec.id)) }
        if skinSpec.id != "classic" { return Color(uiColor: GiftSkinEngine.skinGlowColor(skinSpec.id)) }
        return rarityColor
    }

    /// Цвет канта/обводки: tint выбранного скина (или редкость для классики).
    private var edgeColor: Color {
        if skinSpec.id == "classic" { return rarityColor }
        return Color(uiColor: GiftSkinEngine.uiColor(hex: skinSpec.tint, fallback: GiftSkinEngine.uiColor(hex: skinSpec.to)))
    }

    var body: some View {
        VStack(spacing: 0) {
            art
            info
        }
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "151B38"), Color(hex: "0B0F22")], startPoint: .top, endPoint: .bottom))
                GiftSkinBackdropView(backdropId: backdropId)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(0.94)
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: "0B0F22").opacity(0.0), location: 0.0),
                        .init(color: Color(hex: "0B0F22").opacity(0.10), location: 0.36),
                        .init(color: Color(hex: "0B0F22").opacity(0.88), location: 0.56),
                        .init(color: Color(hex: "0B0F22").opacity(1.0), location: 0.72),
                        .init(color: Color(hex: "0B0F22").opacity(1.0), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [edgeColor.opacity(0.58), glowColor.opacity(0.24), edgeColor.opacity(0.34)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .sandiShadow(1.0)
    }

    private var art: some View {
        ZStack {
            RadialGradient(
                colors: [glowColor.opacity(0.58), glowColor.opacity(0.16), Color.clear],
                center: .center,
                startRadius: 6,
                endRadius: 210
            )
            Circle()
                .fill(glowColor.opacity(0.42))
                .frame(width: 190, height: 190)
                .blur(radius: 54)
                .scaleEffect(breathe ? 1.16 : 0.86)
                .offset(y: breathe ? -12 : 14)
            Circle()
                .strokeBorder(glowColor.opacity(0.24), lineWidth: 1)
                .frame(width: 226, height: 226)
                .scaleEffect(breathe ? 1.05 : 0.95)
                .opacity(breathe ? 0.9 : 0.55)
            sparkles
            GiftSkinArt(
                giftId: gift.id,
                model: gift.model,
                skinId: skinId,
                backdropId: backdropId,
                size: 236,
                showBackdrop: false
            )
            .scaleEffect(breathe ? 1.035 : 0.975)
            .offset(y: breathe ? -5 : 5)
            .shadow(color: glowColor.opacity(0.62), radius: 28, x: 0, y: 12)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .clipped()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) { breathe = true }
        }
    }

    private var sparkles: some View {
        ZStack {
            sparkle(x: -112, y: -78, size: 7, baseOpacity: 0.9)
            sparkle(x: 116, y: -56, size: 5, baseOpacity: 0.75)
            sparkle(x: 98, y: 84, size: 6, baseOpacity: 0.65)
            sparkle(x: -98, y: 70, size: 4, baseOpacity: 0.7)
            sparkle(x: -60, y: -112, size: 4, baseOpacity: 0.55)
            sparkle(x: 64, y: 112, size: 5, baseOpacity: 0.6)
        }
    }

    private func sparkle(x: CGFloat, y: CGFloat, size: CGFloat, baseOpacity: Double) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: size, height: size)
            .shadow(color: glowColor, radius: 6)
            .opacity(breathe ? baseOpacity : baseOpacity * 0.35)
            .offset(x: x, y: y)
    }

    private var info: some View {
        VStack(spacing: 10) {
            Text(gift.title)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            HStack(spacing: 8) {
                RarityPill(rarity: gift.rarity)
                pricePill
            }

            factsRow

            Text(giftCardDescription(gift))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.leading)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.top, 2)
        .padding(.bottom, 18)
    }

    private var pricePill: some View {
        HStack(spacing: 5) {
            GiftCoinIcon(size: 13)
            Text("\(Fmt.num(gift.price)) scoins")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Sandi.gold)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Sandi.gold.opacity(0.13)))
        .overlay(Capsule().strokeBorder(Sandi.gold.opacity(0.32), lineWidth: 0.8))
    }

    private var factsRow: some View {
        HStack(spacing: 8) {
            fact(title: "Тираж", value: Fmt.num(gift.supply))
            fact(title: "Выпущено", value: Fmt.num(gift.issued))
            fact(
                title: "Осталось",
                value: Fmt.num(gift.left),
                accent: gift.left > 0 ? Sandi.success : Sandi.danger
            )
        }
    }

    private func fact(title: String, value: String, accent: Color = Sandi.text) -> some View {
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
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.05))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
        }
    }
}

// MARK: - Выбор фона/стиля (горизонтальные карточки)

private struct GiftTraitOption: Identifiable, Hashable {
    let id: String
    let name: String
    let rarity: String
    let from: String
    let to: String
    let bonus: Double
    let value: Int
}

private struct GiftTraitPicker: View {
    let title: String
    let subtitle: String
    let options: [GiftTraitOption]
    let selectedId: String
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Sandi.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)

            if options.isEmpty {
                Text("Нет доступных вариантов")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Sandi.muted)
                    .padding(.horizontal, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(options) { option in
                            GiftTraitOptionCard(option: option, selected: option.id == selectedId) {
                                Haptics.selection()
                                onSelect(option.id)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

private struct GiftTraitOptionCard: View {
    let option: GiftTraitOption
    let selected: Bool
    let onTap: () -> Void

    private var tint: Color { Sandi.rarityColor(option.rarity) }

    var body: some View {
        Button {
            onTap()
        } label: {
            optionLabel
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: option.from), Color(hex: option.to)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 17, height: 17)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6))
                Text(option.name)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            HStack(spacing: 5) {
                Text(giftPct(option.bonus))
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(selected ? Color.white : Sandi.gold)
                Text(option.rarity)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(selected ? Color.white.opacity(0.75) : Sandi.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            HStack(spacing: 4) {
                GiftCoinIcon(size: 11)
                Text(Fmt.num(option.value))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(selected ? Color.white : Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
        .frame(width: 112, alignment: .leading)
        .padding(10)
    }

    @ViewBuilder private var optionLabel: some View {
        if selected {
            content
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(0.62), tint.opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.36), lineWidth: 1.2)
                }
                .shadow(color: tint.opacity(0.42), radius: 10, x: 0, y: 5)
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            content
                .sandiGlassCard(radius: 18)
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7)
                }
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

// MARK: - Строка итогов

private struct GiftSummaryRow: View {
    let label: String
    let value: String
    var detail: String? = nil
    var accent: Color = Sandi.text
    var bold: Bool = false

    init(label: String, value: String, detail: String? = nil, accent: Color = Sandi.text, bold: Bool = false) {
        self.label = label
        self.value = value
        self.detail = detail
        self.accent = accent
        self.bold = bold
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: bold ? 14 : 13, weight: bold ? .bold : .medium, design: .rounded))
                .foregroundStyle(bold ? Sandi.text : Sandi.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 6)
            if let detail {
                Text(detail)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(accent.opacity(0.9))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(accent.opacity(0.14)))
            }
            Text(value)
                .font(.system(size: bold ? 16 : 13, weight: bold ? .heavy : .bold, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Получатель и шит выбора

private struct GiftRecipient: Identifiable, Hashable {
    let id: String
    let username: String
    let title: String
    let subtitle: String
    let avatar: String?
    let isSelf: Bool
}

private struct RecipientPickerSheet: View {
    let recipients: [GiftRecipient]
    let selectedId: String?
    let token: String?
    let onSelect: (GiftRecipient) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [GiftRecipient] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return recipients }
        return recipients.filter {
            $0.title.lowercased().contains(q) || $0.username.lowercased().contains(q)
        }
    }

    var body: some View {
        ZStack {
            SandiBackground()
            VStack(spacing: 12) {
                header
                searchField
                ScrollView {
                    if filtered.isEmpty {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "Никого не нашли",
                            subtitle: "Попробуйте изменить запрос или начните диалог в чатах."
                        )
                        .padding(.horizontal, 18)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(filtered) { recipient in
                                row(recipient)
                                if recipient.id != filtered.last?.id {
                                    Rectangle()
                                        .fill(Color.white.opacity(0.06))
                                        .frame(height: 0.7)
                                        .padding(.leading, 62)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .sandiGlassCard(radius: 24)
                        .overlay {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(.top, 18)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Кому подарить?")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Себе или друг из чатов")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Sandi.muted)
            }
            Spacer(minLength: 0)
            GlassIconButton(systemName: "xmark", size: 38) {
                dismiss()
            }
        }
        .padding(.horizontal, 18)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Sandi.muted)
            TextField("Поиск по имени", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Sandi.text)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Sandi.faint)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .sandiGlassCapsule()
        .padding(.horizontal, 18)
    }

    private func row(_ recipient: GiftRecipient) -> some View {
        Button {
            Haptics.selection()
            onSelect(recipient)
            dismiss()
        } label: {
            HStack(spacing: 11) {
                AvatarView(
                    title: recipient.title,
                    imageId: AppModel.avatarImageId(recipient.avatar),
                    token: token,
                    size: 42,
                    emoji: AppModel.avatarEmoji(recipient.avatar)
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(recipient.title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Sandi.text)
                            .lineLimit(1)
                        if recipient.isSelf {
                            Text("вы")
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(Sandi.accent3)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Sandi.accent3.opacity(0.16)))
                        }
                    }
                    Text(recipient.subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if selectedId == recipient.id {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Sandi.accent)
                } else {
                    Image(systemName: "circle")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(Sandi.faint.opacity(0.55))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.99))
    }
}

// MARK: - Конфетти/искры при отправке

private struct ConfettiBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    private static let palette: [Color] = [Sandi.gold, Sandi.accent, Sandi.accent2, Sandi.accent3, Sandi.success, Color(hex: "FF6BA8")]
    private static let count = 26

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<Self.count, id: \.self) { index in
                    particle(index)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .onAppear {
            if reduceMotion {
                progress = 0.62
            } else {
                withAnimation(.easeOut(duration: 0.92)) { progress = 1 }
            }
        }
    }

    private func particle(_ index: Int) -> some View {
        let angle = (Double(index) / Double(Self.count)) * Double.pi * 2.0
        let distance: CGFloat = 100 + CGFloat(index % 5) * 26
        let color: Color = Self.palette[index % Self.palette.count]
        let isLong = index % 3 == 0
        let rotation = Double(index * 37) + Double(progress) * 220
        let opacity: Double = reduceMotion ? 0.85 : Double(max(0, 1 - progress * 0.92))
        let scale: CGFloat = reduceMotion ? 1 : max(0.35, 1 - progress * 0.4)
        return RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(color)
            .frame(width: isLong ? 5 : 8, height: isLong ? 12 : 7)
            .rotationEffect(.degrees(rotation))
            .offset(
                x: CGFloat(cos(angle)) * distance * progress,
                y: CGFloat(sin(angle)) * distance * progress + 26 * progress
            )
            .opacity(opacity)
            .scaleEffect(scale)
            .shadow(color: color.opacity(0.55), radius: 5)
    }
}

// MARK: - Шит «Стиль и фон»

struct GiftRestyleSheet: View {
    let item: GiftItemDto
    var onDone: (GiftItemDto) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var backdropSelection: String? = nil
    @State private var skinSelection: String? = nil
    @State private var applying = false
    @State private var errorText: String? = nil

    private var backdropId: String {
        return backdropSelection ?? (item.backdrop.isEmpty ? "classic" : item.backdrop)
    }

    private var skinId: String {
        return skinSelection ?? (item.skin.isEmpty ? "classic" : item.skin)
    }

    private var newValue: Int {
        return model.giftValue(price: item.price, backdropId: backdropId, skinId: skinId)
    }

    private var changed: Bool {
        let originalBackdrop = item.backdrop.isEmpty ? "classic" : item.backdrop
        let originalSkin = item.skin.isEmpty ? "classic" : item.skin
        return backdropId != originalBackdrop || skinId != originalSkin
    }

    private var surcharge: Int {
        guard changed else { return 0 }
        return max(0, newValue - item.value) + 10
    }

    private var cost: Int {
        return model.infinite ? 0 : surcharge
    }

    private var canPay: Bool {
        return model.infinite || model.coins >= cost
    }

    private var ready: Bool {
        return changed && canPay && !applying
    }

    private var applyTitle: String {
        if !changed { return "Без изменений" }
        if cost <= 0 { return "Применить" }
        return "Применить за \(Fmt.num(cost)) scoins"
    }

    private var currentBackdropFrom: String {
        return model.backdrop(backdropId)?.from ?? item.backdropFrom
    }

    private var currentBackdropTo: String {
        return model.backdrop(backdropId)?.to ?? item.backdropTo
    }

    private var backdropOptions: [GiftTraitOption] {
        let currentSkin = skinId
        return model.backdrops.map { backdrop in
            GiftTraitOption(
                id: backdrop.id,
                name: backdrop.name,
                rarity: backdrop.rarity,
                from: backdrop.from,
                to: backdrop.to,
                bonus: backdrop.bonus,
                value: model.giftValue(price: item.price, backdropId: backdrop.id, skinId: currentSkin)
            )
        }
    }

    private var skinOptions: [GiftTraitOption] {
        let currentBackdrop = backdropId
        return model.skins.map { skin in
            GiftTraitOption(
                id: skin.id,
                name: skin.name,
                rarity: skin.rarity,
                from: skin.from,
                to: skin.to,
                bonus: skin.bonus,
                value: model.giftValue(price: item.price, backdropId: currentBackdrop, skinId: skin.id)
            )
        }
    }

    private var balanceText: String {
        if model.infinite { return "Безлимит владельца — списания нет" }
        if !canPay { return "Не хватает \(Fmt.num(max(0, cost - model.coins))) scoins · баланс \(Fmt.num(model.coins))" }
        if cost == 0 { return "Списания нет · баланс \(Fmt.num(model.coins)) scoins" }
        return "Баланс: \(Fmt.num(model.coins)) scoins · спишется \(Fmt.num(cost))"
    }

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sheetHeader
                    previewCard
                    GiftTraitPicker(
                        title: "Фон",
                        subtitle: "ценность с выбранным стилем",
                        options: backdropOptions,
                        selectedId: backdropId
                    ) { newId in
                        withAnimation(reduceMotion ? nil : Motion.soft) { backdropSelection = newId }
                    }
                    GiftTraitPicker(
                        title: "Стиль",
                        subtitle: "ценность с выбранным фоном",
                        options: skinOptions,
                        selectedId: skinId
                    ) { newId in
                        withAnimation(reduceMotion ? nil : Motion.soft) { skinSelection = newId }
                    }
                    summaryCard
                    if let errorText {
                        ErrorBanner(text: errorText)
                            .padding(.horizontal, 16)
                    }
                    PrimaryButton(title: applyTitle, systemImage: "paintpalette.fill", enabled: ready, loading: applying) {
                        apply()
                    }
                    .padding(.horizontal, 16)
                    notes
                }
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Sandi.bg)
    }

    private var sheetHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Стиль и фон")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Text("Ваш подарок «\(item.title)» #\(item.num)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Sandi.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            GlassIconButton(systemName: "xmark", size: 38) {
                dismiss()
            }
        }
        .padding(.horizontal, 16)
    }

    private var previewCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: currentBackdropFrom), Color(hex: currentBackdropTo)], startPoint: .topLeading, endPoint: .bottomTrailing))
                GiftImage(id: item.model, size: 62)
                    .shadow(color: Color.black.opacity(0.35), radius: 8, x: 0, y: 4)
            }
            .frame(width: 72, height: 72)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 5) {
                    Circle().fill(Sandi.rarityColor(item.rarity)).frame(width: 6, height: 6)
                    Text(item.rarity)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.rarityColor(item.rarity))
                        .lineLimit(1)
                    Text("· база \(Fmt.num(item.price))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                HStack(spacing: 5) {
                    Text("Сейчас")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.faint)
                    GiftCoinIcon(size: 11)
                    Text(Fmt.num(item.value))
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.gold)
                        .lineLimit(1)
                    Text("scoins")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .sandiGlassCard(radius: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
        }
        .padding(.horizontal, 16)
    }

    private var summaryCard: some View {
        let bd = model.backdrop(backdropId)
        let sk = model.skin(skinId)
        let bdBonus = bd?.bonus ?? 0
        let skBonus = sk?.bonus ?? 0
        let afterBd = Int((Double(item.price) * (1.0 + bdBonus)).rounded())
        let addBd = afterBd - item.price
        let addSk = newValue - afterBd
        let bdName = bd?.name ?? (item.backdropName.isEmpty ? "—" : item.backdropName)
        let skName = sk?.name ?? (item.skinName.isEmpty ? "—" : item.skinName)
        return VStack(spacing: 0) {
            GiftSummaryRow(label: "Сейчас", value: "\(Fmt.num(item.value)) scoins", accent: Sandi.muted)
            GiftSummaryRow(label: "Фон «\(bdName)»", value: giftSigned(addBd), detail: giftPct(bdBonus), accent: Sandi.text)
            GiftSummaryRow(label: "Стиль «\(skName)»", value: giftSigned(addSk), detail: giftPct(skBonus), accent: Sandi.text)
            Divider().overlay(Color.white.opacity(0.08)).padding(.vertical, 8)
            GiftSummaryRow(label: "Новая ценность", value: "\(Fmt.num(newValue)) scoins", accent: Sandi.gold, bold: true)
            GiftSummaryRow(
                label: "Доплата",
                value: changed ? (cost == 0 ? "Бесплатно" : "\(Fmt.num(cost)) scoins") : "—",
                accent: changed ? Sandi.accent3 : Sandi.muted
            )
            HStack(spacing: 6) {
                GiftCoinIcon(size: 12)
                Text(balanceText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(canPay ? Sandi.muted : Sandi.danger)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Spacer(minLength: 0)
            }
            .padding(.top, 6)
        }
        .padding(14)
        .sandiGlassCard(radius: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
        }
        .padding(.horizontal, 16)
    }

    private var notes: some View {
        VStack(spacing: 4) {
            Text("Доплата = разница ценности + 10 scoins. Сообщение-подарок в чате и в коллекции обновится автоматически.")
            Text("Ценность = цена × (1 + бонус фона) × (1 + бонус стиля).")
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Sandi.faint)
        .multilineTextAlignment(.center)
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
    }

    private func apply() {
        guard ready else { return }
        let newBd = backdropId
        let newSk = skinId
        applying = true
        errorText = nil
        Task {
            do {
                let resp = try await model.restyleGift(itemId: item.id, backdrop: newBd, skin: newSk)
                applying = false
                Haptics.success()
                let updated = resp.item
                model.showToast("Стиль и фон обновлены · \(Fmt.num(updated.value)) scoins", icon: "paintpalette.fill", color: Sandi.accent2)
                onDone(updated)
                dismiss()
            } catch {
                applying = false
                Haptics.error()
                let message = (error as? APIError)?.message ?? "Не удалось обновить оформление"
                errorText = message
            }
        }
    }
}
