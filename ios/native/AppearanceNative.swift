import SwiftUI
import UIKit
import PhotosUI
import Foundation

// MARK: - Оформление (цвета акцента + обои чата) — как в веб-версии, но нативное

/// Хранилище оформления: UserDefaults + своё фото обоев в Application Support.
/// Цвета читаются динамически из `Sandi.accent/accent2/accent3` — смена темы сразу
/// подхватывается после перерисовки (AppModel.appearanceRevision).
enum SandiLook {
    struct Palette: Identifiable {
        let id: String
        let name: String
        let c1: String
        let c2: String
        let c3: String
    }

    struct WallPreset: Identifiable {
        let id: String
        let name: String
        let colors: [Color]
        let light: Bool
    }

    static let defaults = UserDefaults.standard
    static let defaultC1 = "#5B6CFF"
    static let defaultC2 = "#9A6BFF"
    static let defaultC3 = "#38BDF8"
    static let keyC1 = "sandi.look.c1"
    static let keyC2 = "sandi.look.c2"
    static let keyC3 = "sandi.look.c3"
    static let keyWall = "sandi.look.wall"
    static let keyRev = "sandi.look.rev"

    static let palettes: [Palette] = [
        Palette(id: "classic", name: "Классика", c1: "#5B6CFF", c2: "#9A6BFF", c3: "#38BDF8"),
        Palette(id: "ocean", name: "Океан", c1: "#0EA5E9", c2: "#2563EB", c3: "#22D3EE"),
        Palette(id: "emerald", name: "Изумруд", c1: "#10B981", c2: "#14B8A6", c3: "#5EEAD4"),
        Palette(id: "sunset", name: "Закат", c1: "#F97316", c2: "#F43F5E", c3: "#FDBA74"),
        Palette(id: "rose", name: "Роза", c1: "#EC4899", c2: "#A855F7", c3: "#F0ABFC"),
        Palette(id: "gold", name: "Золото", c1: "#F59E0B", c2: "#EA580C", c3: "#FCD34D"),
        Palette(id: "neon", name: "Неон", c1: "#22D3EE", c2: "#A855F7", c3: "#67E8F9"),
        Palette(id: "forest", name: "Лес", c1: "#22C55E", c2: "#84CC16", c3: "#BEF264"),
        Palette(id: "crimson", name: "Красный", c1: "#EF4444", c2: "#F97316", c3: "#FCA5A5"),
        Palette(id: "graphite", name: "Графит", c1: "#64748B", c2: "#334155", c3: "#94A3B8"),
    ]

    static let wallpapers: [WallPreset] = [
        WallPreset(id: "night", name: "Ночное небо", colors: [Color(hex: "0B1230"), Color(hex: "123A2C")], light: false),
        WallPreset(id: "sunset", name: "Закат", colors: [Color(hex: "2A1040"), Color(hex: "5A1F2C")], light: false),
        WallPreset(id: "ocean", name: "Океан", colors: [Color(hex: "04263F"), Color(hex: "0A5257")], light: false),
        WallPreset(id: "light", name: "Светлые", colors: [Color(hex: "EEF2FA"), Color(hex: "DFE9F5")], light: true),
    ]

    static var c1: String { defaults.string(forKey: keyC1) ?? defaultC1 }
    static var c2: String { defaults.string(forKey: keyC2) ?? defaultC2 }
    static var c3: String { defaults.string(forKey: keyC3) ?? defaultC3 }
    static var wall: String { defaults.string(forKey: keyWall) ?? "" }

    static func bump() {
        defaults.set(defaults.integer(forKey: keyRev) + 1, forKey: keyRev)
    }

    static func setColors(c1: String, c2: String, c3: String? = nil) {
        defaults.set(c1, forKey: keyC1)
        defaults.set(c2, forKey: keyC2)
        defaults.set(c3 ?? lighten(c2, 0.30), forKey: keyC3)
        bump()
    }

    static func applyPalette(_ p: Palette) {
        defaults.set(p.c1, forKey: keyC1)
        defaults.set(p.c2, forKey: keyC2)
        defaults.set(p.c3, forKey: keyC3)
        bump()
    }

    static func setWall(_ id: String) {
        if id.isEmpty {
            defaults.removeObject(forKey: keyWall)
        } else {
            defaults.set(id, forKey: keyWall)
        }
        bump()
    }

    static func reset() {
        defaults.removeObject(forKey: keyC1)
        defaults.removeObject(forKey: keyC2)
        defaults.removeObject(forKey: keyC3)
        defaults.removeObject(forKey: keyWall)
        try? FileManager.default.removeItem(at: customWallURL)
        bump()
    }

    // MARK: Свои обои

    static var customWallURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent("Sandi", isDirectory: true).appendingPathComponent("wallpaper.jpg")
    }

    static func loadCustomWallpaper() -> UIImage? {
        UIImage(contentsOfFile: customWallURL.path)
    }

    /// Уменьшает фото до 1600 px по длинной стороне и сохраняет JPEG.
    static func saveCustomWallpaper(_ image: UIImage) -> Bool {
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let data = resized.jpegData(compressionQuality: 0.82) else { return false }
        do {
            try FileManager.default.createDirectory(at: customWallURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: customWallURL, options: .atomic)
            defaults.set("custom", forKey: keyWall)
            bump()
            return true
        } catch {
            return false
        }
    }

    static func lighten(_ hex: String, _ k: Double) -> String {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard let v = UInt64(h, radix: 16), h.count >= 6 else { return hex }
        let r = Double((v >> 16) & 0xFF), g = Double((v >> 8) & 0xFF), b = Double(v & 0xFF)
        func mix(_ x: Double) -> Int { Int(max(0, min(255, (x + (255 - x) * k).rounded()))) }
        return String(format: "#%02X%02X%02X", mix(r), mix(g), mix(b))
    }
}

extension Color {
    /// HEX-строка sRGB для сохранения выбранного в ColorPicker цвета.
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
        }
        return SandiLook.defaultC1
    }
}

// MARK: - Обои чата (фон в ChatScreenView)

/// Слой обоев под сообщениями чата: пресет-градиент или своё фото + затемнение для читаемости.
struct ChatWallpaperView: View {
    @AppStorage("sandi.look.wall") private var wall = ""
    @AppStorage("sandi.look.rev") private var rev = 0

    var body: some View {
        ZStack {
            if wall == "custom", let image = SandiLook.loadCustomWallpaper() {
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                LinearGradient(colors: [Color(hex: "0B0F20").opacity(0.56), Color(hex: "0B0F20").opacity(0.38), Color(hex: "0B0F20").opacity(0.58)],
                               startPoint: .top, endPoint: .bottom)
            } else if wall == "custom" {
                // Файл ещё не сохранён/удалён — просто показываем фон приложения.
                Color.clear
            } else if let preset = SandiLook.wallpapers.first(where: { $0.id == wall }) {
                LinearGradient(colors: preset.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                LinearGradient(colors: [Color(hex: "0B0F20").opacity(preset.light ? 0.58 : 0.26),
                                        Color(hex: "0B0F20").opacity(preset.light ? 0.68 : 0.44)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.25), value: wall)
    }
}

// MARK: - Экран «Оформление»

struct AppearanceView: View {
    /// Явный биндинг закрытия: после PhotosPicker `@Environment(\.dismiss)` иногда «залипает»
    /// на пикере и не закрывает лист «Оформление» — поэтому родитель передаёт свой флаг.
    @Binding var isPresented: Bool
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("sandi.look.rev") private var lookRev = 0
    @AppStorage("sandi.look.wall") private var wall = ""

    @State private var c1 = Color(hex: SandiLook.c1)
    @State private var c2 = Color(hex: SandiLook.c2)
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var savingPhoto = false

    private var selectedPalette: String? {
        SandiLook.palettes.first(where: { $0.c1.caseInsensitiveCompare(SandiLook.c1) == .orderedSame && $0.c2.caseInsensitiveCompare(SandiLook.c2) == .orderedSame })?.id
    }

    var body: some View {
        ZStack {
            SandiBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    previewCard
                    colorsSection
                    wallsSection
                    footerNote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                savingPhoto = true
                defer { savingPhoto = false }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    model.showToast("Не удалось открыть фото", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                    return
                }
                if SandiLook.saveCustomWallpaper(image) {
                    wall = "custom"
                    model.appearanceRevision += 1
                    Haptics.success()
                    model.showToast("Свои обои установлены", icon: "photo.fill")
                } else {
                    model.showToast("Не удалось сохранить обои", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                }
                photoItem = nil
                showPhotoPicker = false
            }
        }
        .onAppear {
            c1 = Color(hex: SandiLook.c1)
            c2 = Color(hex: SandiLook.c2)
        }
    }

    // MARK: Шапка

    /// Закрыть «Оформление»: и через биндинг родителя, и через dismiss (что сработает).
    private func close() {
        Haptics.light()
        showPhotoPicker = false
        photoItem = nil
        isPresented = false
        dismiss()
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Sandi.accent.opacity(0.20))
                Image(systemName: "paintpalette.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Sandi.accent3)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Оформление").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
                Text("Цвета и обои чата").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
            }
            Spacer(minLength: 0)
            SoftButton(title: "Готово", systemImage: "checkmark", tint: Sandi.text) { close() }
                .frame(width: 112)
        }
        .padding(.top, 4)
    }

    // MARK: Превью

    private var previewCard: some View {
        ZStack(alignment: .bottomLeading) {
            if wall == "custom", let image = SandiLook.loadCustomWallpaper() {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let preset = SandiLook.wallpapers.first(where: { $0.id == wall }) {
                LinearGradient(colors: preset.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                LinearGradient(colors: [Sandi.bg2, Sandi.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [Color.black.opacity(0.10), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                HStack { Spacer()
                    Text("Привет! Как тебе оформление?")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(Sandi.accentGradient))
                }
                HStack {
                    Text("Отлично, ярко 😎")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                    Spacer()
                }
            }
            .padding(14)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
    }

    // MARK: Цвета

    private var colorsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Цвета", subtitle: "Акцент кнопок, пузырей и иконок")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], spacing: 10) {
                ForEach(SandiLook.palettes) { p in
                    Button {
                        Haptics.selection()
                        c1 = Color(hex: p.c1); c2 = Color(hex: p.c2)
                        SandiLook.applyPalette(p)
                        model.appearanceRevision += 1
                    } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                Circle().fill(LinearGradient(colors: [Color(hex: p.c1), Color(hex: p.c2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                if selectedPalette == p.id {
                                    Circle().strokeBorder(Color.white.opacity(0.95), lineWidth: 2.5)
                                    Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
                                }
                            }
                            .frame(width: 46, height: 46)
                            Text(p.name).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(selectedPalette == p.id ? Sandi.text : Sandi.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(selectedPalette == p.id ? 0.09 : 0.035)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(selectedPalette == p.id ? 0.28 : 0.07), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 10) {
                colorPickerRow(title: "Свой цвет 1", selection: Binding(
                    get: { c1 },
                    set: { new in
                        c1 = new
                        SandiLook.setColors(c1: new.hexString, c2: c2.hexString)
                        model.appearanceRevision += 1
                    }
                ))
                colorPickerRow(title: "Свой цвет 2", selection: Binding(
                    get: { c2 },
                    set: { new in
                        c2 = new
                        SandiLook.setColors(c1: c1.hexString, c2: new.hexString)
                        model.appearanceRevision += 1
                    }
                ))
            }
        }
    }

    private func colorPickerRow(title: String, selection: Binding<Color>) -> some View {
        HStack(spacing: 8) {
            ColorPicker("", selection: selection, supportsOpacity: false)
                .labelsHidden()
                .frame(width: 34, height: 34)
            Text(title).font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.text)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
    }

    // MARK: Обои

    private var wallsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Обои чата", subtitle: "4 готовых фона или своё фото из галереи")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(SandiLook.wallpapers) { w in
                    Button {
                        Haptics.selection()
                        wall = w.id
                        SandiLook.setWall(w.id)
                        model.appearanceRevision += 1
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            LinearGradient(colors: w.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                            LinearGradient(colors: [Color.black.opacity(0.05), Color.black.opacity(0.38)], startPoint: .top, endPoint: .bottom)
                            HStack(spacing: 5) {
                                Image(systemName: wall == w.id ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(wall == w.id ? Sandi.success : Color.white.opacity(0.75))
                                Text(w.name).font(.system(size: 12.5, weight: .bold, design: .rounded)).foregroundStyle(.white)
                            }
                            .padding(10)
                        }
                        .frame(height: 82)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(wall == w.id ? Sandi.success.opacity(0.9) : Color.white.opacity(0.10), lineWidth: wall == w.id ? 2 : 0.7))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 10) {
                Button {
                    Haptics.selection()
                    wall = ""
                    SandiLook.setWall("")
                    model.appearanceRevision += 1
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: wall.isEmpty ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(wall.isEmpty ? Sandi.success : Sandi.muted)
                        Text("Без обоев").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(wall.isEmpty ? Sandi.success.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                Button {
                    Haptics.selection()
                    showPhotoPicker = true
                } label: {
                    HStack(spacing: 7) {
                        if savingPhoto {
                            ProgressView().scaleEffect(0.75).tint(Sandi.accent3)
                        } else {
                            Image(systemName: wall == "custom" ? "checkmark.circle.fill" : "photo.on.rectangle.angled")
                                .foregroundStyle(wall == "custom" ? Sandi.success : Sandi.accent3)
                        }
                        Text(savingPhoto ? "Сохраняем…" : "Свои обои").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(wall == "custom" ? Sandi.success.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .disabled(savingPhoto)
            }
            if wall == "custom", let image = SandiLook.loadCustomWallpaper() {
                HStack(spacing: 10) {
                    Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Text("Установлено своё фото — оно видно в чатах на этом устройстве.").font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
            }
        }
    }

    private var footerNote: some View {
        VStack(alignment: .leading, spacing: 10) {
            PrimaryButton(title: "Готово", systemImage: "checkmark") {
                close()
            }
            Button {
                Haptics.medium()
                SandiLook.reset()
                c1 = Color(hex: SandiLook.defaultC1); c2 = Color(hex: SandiLook.defaultC2)
                wall = ""
                model.appearanceRevision += 1
                model.showToast("Оформление сброшено", icon: "arrow.counterclockwise")
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .bold))
                    Text("Сбросить оформление").font(.system(size: 13.5, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Sandi.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            Text("Цвета и обои чата хранятся на этом устройстве (как в веб-версии). Светлая тема, стекло, анимации и размер текста — в веб-версии; в iPhone — тёмная тема и нативные цвета.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
            Text(subtitle).font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
        }
        .padding(.top, 4)
    }
}
