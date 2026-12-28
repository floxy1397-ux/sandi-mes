import SwiftUI

// MARK: - Адвент-календарь (28.12.2026 – 01.01.2027, МСК)
// Кнопка на экране чатов + шит с 5 дверями. Приз считает сервер: 40% подарок (≤400 scoins,
// включая владельца) / 60% коины 20–100. Каждая дверь открывается один раз; неоткрытые
// прошлые двери доступны до 1 января включительно.

struct AdventGift: Codable, Equatable {
    let id: String
    let emoji: String
    let title: String
    let price: Int
    let value: Int
    let num: Int
    let backdrop: String
    let skin: String
    let rarity: String
}

struct AdventReward: Codable, Equatable {
    let kind: String
    let coins: Int?
    let gift: AdventGift?
}

struct AdventDoor: Codable, Equatable, Identifiable {
    let day: String
    let label: String
    let state: String
    let reward: AdventReward?
    var id: String { day }
}

struct AdventSummary: Codable, Equatable {
    let active: Bool
    let today: String
    let unopened: Int
    let doors: [AdventDoor]
}

struct AdventOpenResponse: Codable {
    let ok: Bool?
    let day: String?
    let reward: AdventReward?
    let coins: Int
    let infinite: Bool
}

private struct AdventAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

// MARK: - Кнопка на экране чатов

struct AdventBannerButton: View {
    let unopened: Int
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(hex: "B91C1C"), Color(hex: "F59E0B")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "gift.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("🎄 Адвент-календарь")
                        .font(.system(size: 15.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                    Text(unopened > 0 ? "Открой дверь — внутри подарок или коины" : "Все двери открыты — с Новым годом!")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if unopened > 0 {
                    Text("\(unopened)")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "DC2626")))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sandi.faint)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Sandi.panel.opacity(0.92))
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "B91C1C").opacity(0.30), Color(hex: "F59E0B").opacity(0.16)], startPoint: .leading, endPoint: .trailing))
                }
            )
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(hex: "F7C948").opacity(0.38), lineWidth: 0.9))
            .shadow(color: Color(hex: "F59E0B").opacity(0.15), radius: 12, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Адвент-календарь, открыть")
    }
}

// MARK: - Экран адвент-календаря

struct AdventView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var summary: AdventSummary?
    @State private var loading = true
    @State private var loadError: String?
    @State private var openingDay: String?
    @State private var alert: AdventAlert?
    @State private var appeared = false

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    hero
                    if loading && summary == nil {
                        VStack(spacing: 10) {
                            ProgressView().tint(Sandi.accent3)
                            Text("Загружаем двери…").font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 36)
                    } else if let err = loadError, summary == nil {
                        VStack(spacing: 12) {
                            ErrorBanner(text: err)
                            PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                                Task { await load() }
                            }
                        }
                        .padding(.top, 16)
                    } else if let s = summary {
                        if s.active {
                            doorsGrid(s)
                        } else {
                            closedCard
                        }
                    }
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
        .task { await load() }
        .alert(item: $alert) { a in
            Alert(title: Text(a.title), message: Text(a.message), dismissButton: .default(Text("Класс!")))
        }
        .onAppear { appeared = true }
    }

    // MARK: Шапка

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: "B91C1C"), Color(hex: "F59E0B")], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text("🎄").font(.system(size: 19))
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text("Адвент-календарь").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
                Text("До Нового года · 28 дек — 1 янв").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
            }
            Spacer(minLength: 0)
            SoftButton(title: "Готово", systemImage: "checkmark", tint: Sandi.text) { dismiss() }
                .frame(width: 112)
        }
        .padding(.top, 4)
    }

    // MARK: Вступление

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("🎁").font(.system(size: 20))
                Text(heroTitle)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(Sandi.text)
                Spacer(minLength: 0)
            }
            Text("Открывай по одной двери в день (28, 29, 30, 31 декабря и 1 января). Внутри — случайный подарок ценностью не выше 400 scoins или 20–100 scoins. Пропущенные двери можно открыть позже — до 1 января включительно.")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Sandi.panel.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(hex: "F7C948").opacity(0.22), lineWidth: 0.8))
    }

    private var heroTitle: String {
        guard let s = summary else { return "Скоро Новый год!" }
        if s.unopened > 0 { return "Тебе доступно дверей: \(s.unopened)" }
        return "Все доступные двери открыты!"
    }

    // MARK: Двери

    private func doorsGrid(_ s: AdventSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(s.doors) { door in
                    doorCard(door, today: s.today)
                }
            }
            if s.unopened > 0 {
                Text("Нажми на дверь с подарком, чтобы открыть. Сегодня — \(todayLabel(s.today)).")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Sandi.faint)
            }
            if s.doors.allSatisfy({ $0.state == "opened" }) {
                HStack(spacing: 8) {
                    Text("🎉").font(.system(size: 20))
                    Text("Все двери открыты! С наступающим Новым годом!")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.gold)
                }
                .padding(.top, 2)
            }
        }
    }

    private func todayLabel(_ day: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: day) else { return day }
        f.dateFormat = "d MMMM"
        return f.string(from: d)
    }

    @ViewBuilder
    private func doorCard(_ door: AdventDoor, today: String) -> some View {
        let isToday = door.day == today
        let available = door.state == "available"
        let opened = door.state == "opened"
        Button {
            guard available, openingDay == nil else { return }
            Task { await open(door.day) }
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Text(door.label)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(opened ? Sandi.text : (available ? .white : Sandi.muted))
                        Spacer(minLength: 0)
                        if opened {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Sandi.success)
                        } else if available {
                            Text(isToday ? "Сегодня" : "Открыть")
                                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(Color.white.opacity(0.18)))
                        } else {
                            Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Sandi.faint)
                        }
                    }
                    Spacer(minLength: 2)
                    doorBody(door, available: available, opened: opened)
                }
                .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
                .padding(12)
                .background(cardBackground(door, available: available, opened: opened, isToday: isToday))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(cardBorder(door, available: available, opened: opened, isToday: isToday), lineWidth: available ? 1.2 : 0.8)
                )
                .overlay(alignment: .center) {
                    if openingDay == door.day {
                        ZStack {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black.opacity(0.55))
                            ProgressView().tint(.white)
                        }
                    }
                }
                .shadow(color: available ? Color(hex: "F59E0B").opacity(0.22) : .clear, radius: 12, x: 0, y: 5)
            }
        }
        .buttonStyle(.plain)
        .disabled(!available || openingDay != nil)
        .accessibilityLabel("Дверь \(door.label): \(accessibilityState(door))")
    }

    @ViewBuilder
    private func doorBody(_ door: AdventDoor, available: Bool, opened: Bool) -> some View {
        if opened, let r = door.reward {
            if r.kind == "gift", let g = r.gift {
                VStack(alignment: .leading, spacing: 3) {
                    Text(g.emoji).font(.system(size: 34))
                    Text(g.title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text("\(g.rarity) · \(g.value) scoins")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.gold)
                        .lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text("🪙").font(.system(size: 34))
                    Text("+\(r.coins ?? 0) scoins")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.gold)
                    Text("на баланс")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                }
            }
        } else if available {
            VStack(alignment: .leading, spacing: 3) {
                Text("🎁").font(.system(size: 34))
                Text("Открыть дверь")
                    .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Подарок или коины")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.82))
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("🔒").font(.system(size: 30)).opacity(0.7)
                Text("Скоро")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.muted)
                Text("Откроется \(door.label)")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Sandi.faint)
            }
        }
    }

    private func cardBackground(_ door: AdventDoor, available: Bool, opened: Bool, isToday: Bool) -> some View {
        Group {
            if available {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "9F1239"), Color(hex: "B45309"), Color(hex: "D97706")], startPoint: .topLeading, endPoint: .bottomTrailing))
            } else if opened {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [Sandi.panel.opacity(0.95), Sandi.panel2.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.035))
            }
        }
    }

    private func cardBorder(_ door: AdventDoor, available: Bool, opened: Bool, isToday: Bool) -> Color {
        if available { return Color(hex: "F7C948").opacity(isToday ? 0.95 : 0.65) }
        if opened { return Sandi.success.opacity(0.30) }
        return Color.white.opacity(0.08)
    }

    private func accessibilityState(_ door: AdventDoor) -> String {
        switch door.state {
        case "opened":
            if let r = door.reward, r.kind == "gift", let g = r.gift { return "открыта, подарок \(g.title)" }
            return "открыта, коины"
        case "available": return "можно открыть"
        default: return "ещё закрыта"
        }
    }

    private var closedCard: some View {
        VStack(spacing: 10) {
            Text("🎄").font(.system(size: 40))
            Text("Адвент-календарь сейчас не активен")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("Он работает с 28 декабря по 1 января. Загляни в эти дни!")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Sandi.panel.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
        .padding(.top, 16)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Как это работает")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(Sandi.text)
            Text("• Приз выпадает случайно на сервере: 40% — подарок, 60% — коины 20–100 scoins.\n• Подарок — не дороже 400 scoins (ценность с фоном и стилем тоже ≤400); лимит действует для всех, включая создателя.\n• Подарок сразу появляется в «Моих подарках» — его можно подарить, продать или поставить «у ника».\n• Каждая дверь открывается один раз; неоткрытые прошлые двери доступны до 1 января включительно (МСК).")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7))
        .padding(.top, 4)
    }

    // MARK: API

    @MainActor
    private func load() async {
        loading = true
        loadError = nil
        defer { loading = false }
        guard let token = model.token else {
            loadError = "Нужно войти в аккаунт"
            return
        }
        do {
            let s: AdventSummary = try await API.request("GET", "/advent", token: token)
            summary = s
            model.advent = s
        } catch let e as APIError {
            loadError = e.message
        } catch {
            loadError = "Не удалось загрузить адвент-календарь"
        }
    }

    @MainActor
    private func open(_ day: String) async {
        guard openingDay == nil, let token = model.token else { return }
        openingDay = day
        Haptics.light()
        defer { openingDay = nil }
        do {
            let r: AdventOpenResponse = try await API.request("POST", "/advent/open", body: ["day": day], token: token)
            model.coins = r.coins
            model.infinite = r.infinite
            if let reward = r.reward {
                if reward.kind == "gift", let g = reward.gift {
                    alert = AdventAlert(title: "🎁 Тебе выпал подарок!",
                                        message: "\(g.emoji) \(g.title) — \(g.rarity), ценность \(g.value) scoins.\nПодарок уже в «Моих подарках».")
                } else {
                    alert = AdventAlert(title: "🪙 Тебе выпали коины!",
                                        message: "+\(reward.coins ?? 0) scoins зачислено на баланс.")
                }
                Haptics.success()
                await model.loadMyGifts()
            }
            await load()
        } catch let e as APIError {
            alert = AdventAlert(title: "Не получилось открыть дверь", message: e.message)
        } catch {
            alert = AdventAlert(title: "Не получилось открыть дверь", message: "Проверь интернет и попробуй ещё раз.")
        }
    }
}
