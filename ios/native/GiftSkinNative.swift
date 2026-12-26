import SwiftUI
import UIKit
import CoreImage
import CoreGraphics
import Foundation

// MARK: - Нативные скины подарков
//
// 14 стилей (данные синхронизированы с webapp/gifts-data.js) и 20 фонов.
// Каждый скин по-своему перекрашивает любой из 208 PNG-подарков:
//   • дуотон/градиентная карта по яркости (from → to, многопаузные stops);
//   • hue ±12°, saturation / brightness / contrast — свои для каждого скина;
//   • металлический блик и свечение по силуэту (alpha-маска PNG);
//   • узор (rays / grid / dots / shards / petals / stars / aurora / embers /
//     sparkle / glow / galaxy) рисуется в alpha-канале арта;
//   • уникальность для каждого подарка: seed из giftId → сдвиг оттенка ±12°,
//     фаза узора, интенсивность и смешение from/to 70–100%.
//
// Публичный API:
//   GiftSkinEngine.skin(_:) / .backdrop(_:) / .image(giftId:model:skinId:backdropId:size:)
//   GiftSkinEngine.skins / .backdrops
//   GiftSkinArt(giftId:model:skinId:backdropId:size:showBackdrop:)
//   GiftSkinBackdropView(backdropId:) — фон-подложка с узором для карточки.

// MARK: - Спецификации

struct GiftSkinSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let rarity: String
    let from: String
    let to: String
    let pattern: String
    let glow: String
    let bonus: Double
    let tint: String
}

struct GiftBackdropSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let rarity: String
    let from: String
    let to: String
    let pattern: String
    let bonus: Double
}

// MARK: - Движок

enum GiftSkinEngine {

    // MARK: Данные (webapp/gifts-data.js)

    static let skins: [GiftSkinSpec] = [
        GiftSkinSpec(id: "classic", name: "Классика", rarity: "Обычный", from: "#94A3B8", to: "#E2E8F0", pattern: "glow", glow: "rgba(148,163,184,.5)", bonus: 0, tint: "#CBD5E1"),
        GiftSkinSpec(id: "gold", name: "Золото", rarity: "Редкий", from: "#FDE68A", to: "#D97706", pattern: "rays", glow: "rgba(253,230,138,.65)", bonus: 0.10, tint: "#F6C453"),
        GiftSkinSpec(id: "neon", name: "Неон", rarity: "Редкий", from: "#22D3EE", to: "#F472B6", pattern: "grid", glow: "rgba(34,211,238,.65)", bonus: 0.10, tint: "#22D3EE"),
        GiftSkinSpec(id: "ice", name: "Лёд", rarity: "Редкий", from: "#BAE6FD", to: "#60A5FA", pattern: "shards", glow: "rgba(186,230,253,.6)", bonus: 0.10, tint: "#BFE9FF"),
        GiftSkinSpec(id: "candy", name: "Карамель", rarity: "Редкий", from: "#FDA4AF", to: "#FDE047", pattern: "dots", glow: "rgba(253,164,175,.6)", bonus: 0.10, tint: "#FFB4D1"),
        GiftSkinSpec(id: "chrome", name: "Хром", rarity: "Эпический", from: "#E2E8F0", to: "#64748B", pattern: "rays", glow: "rgba(226,232,240,.65)", bonus: 0.25, tint: "#DFE7F2"),
        GiftSkinSpec(id: "sakura", name: "Сакура", rarity: "Эпический", from: "#FBCFE8", to: "#FB7185", pattern: "petals", glow: "rgba(251,113,133,.6)", bonus: 0.25, tint: "#FFC2DC"),
        GiftSkinSpec(id: "obsidian", name: "Обсидиан", rarity: "Эпический", from: "#1E293B", to: "#7C3AED", pattern: "stars", glow: "rgba(124,58,237,.6)", bonus: 0.25, tint: "#1B1630"),
        GiftSkinSpec(id: "toxic", name: "Токсик", rarity: "Эпический", from: "#A3E635", to: "#16A34A", pattern: "grid", glow: "rgba(163,230,53,.65)", bonus: 0.25, tint: "#9DFF3C"),
        GiftSkinSpec(id: "cosmic", name: "Космос", rarity: "Легендарный", from: "#312E81", to: "#7C3AED", pattern: "galaxy", glow: "rgba(124,58,237,.65)", bonus: 0.50, tint: "#4C2FD6"),
        GiftSkinSpec(id: "flame", name: "Пламя", rarity: "Легендарный", from: "#F97316", to: "#EF4444", pattern: "embers", glow: "rgba(249,115,22,.7)", bonus: 0.50, tint: "#FF8A3C"),
        GiftSkinSpec(id: "rainbow", name: "Радуга", rarity: "Легендарный", from: "#F472B6", to: "#38BDF8", pattern: "aurora", glow: "rgba(244,114,182,.65)", bonus: 0.50, tint: "#FF7AD9"),
        GiftSkinSpec(id: "aurora", name: "Сияние", rarity: "Легендарный", from: "#2DD4BF", to: "#A855F7", pattern: "aurora", glow: "rgba(45,212,191,.65)", bonus: 0.50, tint: "#3FE6CF"),
        GiftSkinSpec(id: "celestial", name: "Небесный", rarity: "Мифический", from: "#FEF3C7", to: "#FDE047", pattern: "sparkle", glow: "rgba(254,243,199,.7)", bonus: 1.00, tint: "#FFE9A8")
    ]

    static let backdrops: [GiftBackdropSpec] = [
        GiftBackdropSpec(id: "classic", name: "Классика", rarity: "Обычный", from: "#3F48CC", to: "#22B14C", pattern: "glow", bonus: 0),
        GiftBackdropSpec(id: "midnight", name: "Полночь", rarity: "Обычный", from: "#0F172A", to: "#334155", pattern: "stars", bonus: 0),
        GiftBackdropSpec(id: "dawn", name: "Рассвет", rarity: "Обычный", from: "#F97316", to: "#F43F5E", pattern: "glow", bonus: 0),
        GiftBackdropSpec(id: "mint", name: "Мята", rarity: "Обычный", from: "#10B981", to: "#A7F3D0", pattern: "dots", bonus: 0),
        GiftBackdropSpec(id: "ocean", name: "Океан", rarity: "Редкий", from: "#0EA5E9", to: "#1D4ED8", pattern: "waves", bonus: 0.10),
        GiftBackdropSpec(id: "sunset", name: "Закат", rarity: "Редкий", from: "#F59E0B", to: "#7C3AED", pattern: "glow", bonus: 0.10),
        GiftBackdropSpec(id: "forest", name: "Лес", rarity: "Редкий", from: "#16A34A", to: "#064E3B", pattern: "leaves", bonus: 0.10),
        GiftBackdropSpec(id: "neon", name: "Неон", rarity: "Редкий", from: "#EC4899", to: "#06B6D4", pattern: "grid", bonus: 0.10),
        GiftBackdropSpec(id: "storm", name: "Гроза", rarity: "Редкий", from: "#4F46E5", to: "#0EA5E9", pattern: "waves", bonus: 0.10),
        GiftBackdropSpec(id: "aurora", name: "Аврора", rarity: "Эпический", from: "#22D3EE", to: "#A855F7", pattern: "aurora", bonus: 0.25),
        GiftBackdropSpec(id: "sakura", name: "Сакура", rarity: "Эпический", from: "#F9A8D4", to: "#FB7185", pattern: "petals", bonus: 0.25),
        GiftBackdropSpec(id: "golden", name: "Золото", rarity: "Эпический", from: "#FDE68A", to: "#D97706", pattern: "rays", bonus: 0.25),
        GiftBackdropSpec(id: "frost", name: "Лёд", rarity: "Эпический", from: "#BAE6FD", to: "#3B82F6", pattern: "shards", bonus: 0.25),
        GiftBackdropSpec(id: "candy", name: "Карамель", rarity: "Эпический", from: "#FB7185", to: "#FDE047", pattern: "dots", bonus: 0.25),
        GiftBackdropSpec(id: "crimson", name: "Багрянец", rarity: "Легендарный", from: "#7F1D1D", to: "#EF4444", pattern: "embers", bonus: 0.60),
        GiftBackdropSpec(id: "emerald", name: "Изумруд", rarity: "Легендарный", from: "#065F46", to: "#34D399", pattern: "sparkle", bonus: 0.60),
        GiftBackdropSpec(id: "cosmic", name: "Космос", rarity: "Легендарный", from: "#1E1B4B", to: "#7C3AED", pattern: "galaxy", bonus: 0.60),
        GiftBackdropSpec(id: "abyss", name: "Бездна", rarity: "Легендарный", from: "#020617", to: "#0EA5E9", pattern: "stars", bonus: 0.60),
        GiftBackdropSpec(id: "mythic", name: "Миф", rarity: "Мифический", from: "#4A00E0", to: "#FFD400", pattern: "mythic", bonus: 1.50),
        GiftBackdropSpec(id: "celestial", name: "Небеса", rarity: "Мифический", from: "#FDE68A", to: "#A78BFA", pattern: "rays", bonus: 1.50)
    ]

    // MARK: Поиск

    static func skin(_ id: String) -> GiftSkinSpec {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return skins.first(where: { $0.id == key }) ?? skins[0]
    }

    static func backdrop(_ id: String) -> GiftBackdropSpec {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return backdrops.first(where: { $0.id == key }) ?? backdrops[0]
    }

    static func skinName(_ id: String) -> String { skin(id).name }
    static func backdropName(_ id: String) -> String { backdrop(id).name }

    // MARK: Цвета

    static func uiColor(hex: String, fallback: UIColor = .white) -> UIColor {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if h.count == 6, let value = UInt64(h, radix: 16) {
            return UIColor(
                red: CGFloat((value >> 16) & 0xFF) / 255.0,
                green: CGFloat((value >> 8) & 0xFF) / 255.0,
                blue: CGFloat(value & 0xFF) / 255.0,
                alpha: 1
            )
        }
        if h.count == 8, let value = UInt64(h, radix: 16) {
            return UIColor(
                red: CGFloat((value >> 24) & 0xFF) / 255.0,
                green: CGFloat((value >> 16) & 0xFF) / 255.0,
                blue: CGFloat((value >> 8) & 0xFF) / 255.0,
                alpha: CGFloat(value & 0xFF) / 255.0
            )
        }
        return fallback
    }

    private static func specColor(_ value: String, fallback: UIColor) -> UIColor {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("rgb") {
            let nums = trimmed.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double(String($0)) }
            if nums.count >= 3 {
                let r = CGFloat(nums[0] > 1 ? nums[0] / 255.0 : nums[0])
                let g = CGFloat(nums[1] > 1 ? nums[1] / 255.0 : nums[1])
                let b = CGFloat(nums[2] > 1 ? nums[2] / 255.0 : nums[2])
                let a = nums.count >= 4 ? CGFloat(nums[3] > 1 ? nums[3] / 255.0 : nums[3]) : 1
                return UIColor(red: min(1, max(0, r)), green: min(1, max(0, g)), blue: min(1, max(0, b)), alpha: min(1, max(0, a)))
            }
        }
        return uiColor(hex: trimmed, fallback: fallback)
    }

    static func skinGlowColor(_ id: String) -> UIColor {
        let s = skin(id)
        return specColor(s.glow, fallback: uiColor(hex: s.to))
    }

    static func backdropGlowColor(_ id: String) -> UIColor {
        let b = backdrop(id)
        return uiColor(hex: b.to, fallback: uiColor(hex: b.from))
    }

    static func skinTintColor(_ id: String) -> UIColor {
        let s = skin(id)
        return uiColor(hex: s.tint, fallback: uiColor(hex: s.to))
    }

    // MARK: Кэш

    private static let artCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    private static let backdropCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 48
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    private static let rawCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 260
        return cache
    }()

    private static let ciContext = CIContext(options: nil)

    // MARK: Публичное API изображений

    /// PNG из `Bundle.main.resourceURL/gifts/<model|giftId>.png` (или `gifts/<id>` в ассетах).
    static func rawImage(giftId: String, model: String? = nil) -> UIImage? {
        let dir = Bundle.main.resourceURL?.appendingPathComponent("gifts", isDirectory: true)
        for raw in [model ?? "", giftId] {
            let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { continue }
            let key = ("raw|" + id) as NSString
            if let cached = rawCache.object(forKey: key) { return cached }
            if let dir {
                let url = dir.appendingPathComponent(id + ".png")
                if let image = UIImage(contentsOfFile: url.path) {
                    rawCache.setObject(image, forKey: key)
                    return image
                }
            }
            if let image = UIImage(named: "gifts/" + id) {
                rawCache.setObject(image, forKey: key)
                return image
            }
        }
        return nil
    }

    /// Готовый арт подарка со скином (и опциональным свечением фона).
    /// Возвращает `nil`, если PNG подарка нет — вызывающий код показывает fallback.
    static func image(
        giftId: String,
        model: String? = nil,
        skinId: String = "classic",
        backdropId: String? = nil,
        size: CGFloat = 160
    ) -> UIImage? {
        let spec = skin(skinId)
        let backdropSpec = resolvedBackdrop(backdropId)
        let side = pixelSide(for: size)
        let key = "art|\(giftId)|\(model ?? "")|\(spec.id)|\(backdropSpec?.id ?? "-")|\(Int(side))" as NSString
        if let cached = artCache.object(forKey: key) { return cached }
        guard let raw = rawImage(giftId: giftId, model: model) else { return nil }
        let square = squareImage(raw, side: side)
        let rendered = renderArt(square: square, giftId: giftId, skin: spec, backdrop: backdropSpec, side: side)
        artCache.setObject(rendered, forKey: key, cost: Int(side * side * 4))
        return rendered
    }

    /// Квадратный фон-подложка с градиентом from→to и узором (для карточек/хиро).
    static func backdropImage(_ id: String, size: CGFloat = 160) -> UIImage {
        let spec = backdrop(id)
        let side = backdropSide(for: size)
        let key = "bd|\(spec.id)|\(Int(side))" as NSString
        if let cached = backdropCache.object(forKey: key) { return cached }
        let rendered = renderBackdrop(spec: spec, side: side)
        backdropCache.setObject(rendered, forKey: key, cost: Int(side * side * 4))
        return rendered
    }

    // MARK: Вспомогательные размеры

    private static func pixelSide(for size: CGFloat) -> CGFloat {
        let wanted = max(128, size) * 3
        let capped = min(1024, max(256, wanted))
        return (capped / 2).rounded(.down) * 2
    }

    private static func backdropSide(for size: CGFloat) -> CGFloat {
        let wanted = max(128, size) * 2.4
        let capped = min(896, max(256, wanted))
        return (capped / 2).rounded(.down) * 2
    }

    private static func resolvedBackdrop(_ id: String?) -> GiftBackdropSpec? {
        guard let raw = id?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let spec = backdrop(raw)
        return spec.id == "classic" ? nil : spec
    }

    private static func squareImage(_ image: UIImage, side: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: canvasFormat())
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.clear(CGRect(x: 0, y: 0, width: side, height: side))
            cg.interpolationQuality = .high
            let w = image.size.width
            let h = image.size.height
            guard w > 0, h > 0 else { return }
            let scale = min(side / w, side / h)
            let dw = w * scale
            let dh = h * scale
            image.draw(in: CGRect(x: (side - dw) / 2, y: (side - dh) / 2, width: dw, height: dh))
        }
    }

    private static func canvasFormat() -> UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        return format
    }

    // MARK: Пиксельная обработка

    private struct GiftRGB {
        var r: CGFloat
        var g: CGFloat
        var b: CGFloat

        init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) {
            self.r = r
            self.g = g
            self.b = b
        }
    }

    private struct GiftSkinLook {
        let stops: [(CGFloat, GiftRGB)]
        let saturation: CGFloat
        let brightness: CGFloat
        let contrast: CGFloat
        let metallic: CGFloat
        let pattern: CGFloat
        let glow: CGFloat
    }

    private static func rgb(_ hex: String, fallback: GiftRGB = GiftRGB(1, 1, 1)) -> GiftRGB {
        let color = uiColor(hex: hex)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        if color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return GiftRGB(r, g, b)
        }
        return fallback
    }

    private static func mixRGB(_ a: GiftRGB, _ b: GiftRGB, _ t: CGFloat) -> GiftRGB {
        let k = min(1, max(0, t))
        return GiftRGB(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k)
    }

    private static func darken(_ c: GiftRGB, _ k: CGFloat) -> GiftRGB {
        mixRGB(c, GiftRGB(0, 0, 0), k)
    }

    private static func lighten(_ c: GiftRGB, _ k: CGFloat) -> GiftRGB {
        mixRGB(c, GiftRGB(1, 1, 1), k)
    }

    /// Рецепт скина: stops градиентной карты + цветокоррекция + узор/свечение.
    private static func look(for skin: GiftSkinSpec) -> GiftSkinLook {
        let f = rgb(skin.from)
        let t = rgb(skin.to)
        let tint = rgb(skin.tint, fallback: t)

        switch skin.id {
        case "gold":
            return GiftSkinLook(
                stops: [
                    (0.00, darken(mixRGB(f, t, 0.55), 0.82)),
                    (0.26, darken(mixRGB(f, t, 0.50), 0.38)),
                    (0.52, f),
                    (0.78, tint),
                    (1.00, lighten(t, 0.86))
                ],
                saturation: 1.06, brightness: 0.02, contrast: 1.14, metallic: 0.96, pattern: 0.58, glow: 0.58
            )
        case "neon":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.02, 0.03, 0.10)),
                    (0.24, darken(f, 0.64)),
                    (0.50, f),
                    (0.72, t),
                    (0.88, lighten(t, 0.44)),
                    (1.00, lighten(t, 0.90))
                ],
                saturation: 1.42, brightness: 0.02, contrast: 1.12, metallic: 0.46, pattern: 0.86, glow: 0.96
            )
        case "ice":
            return GiftSkinLook(
                stops: [
                    (0.00, darken(t, 0.82)),
                    (0.26, darken(t, 0.38)),
                    (0.52, t),
                    (0.76, f),
                    (0.90, tint),
                    (1.00, GiftRGB(1, 1, 1))
                ],
                saturation: 0.94, brightness: 0.06, contrast: 1.00, metallic: 0.56, pattern: 0.68, glow: 0.72
            )
        case "candy":
            return GiftSkinLook(
                stops: [
                    (0.00, darken(f, 0.72)),
                    (0.26, f),
                    (0.50, tint),
                    (0.72, t),
                    (0.90, lighten(t, 0.55)),
                    (1.00, GiftRGB(1, 1, 1))
                ],
                saturation: 1.22, brightness: 0.04, contrast: 1.00, metallic: 0.30, pattern: 0.58, glow: 0.56
            )
        case "chrome":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.035, 0.045, 0.06)),
                    (0.22, darken(t, 0.36)),
                    (0.42, mixRGB(t, f, 0.40)),
                    (0.62, f),
                    (0.80, GiftRGB(1, 1, 1)),
                    (1.00, GiftRGB(0.92, 0.95, 0.99))
                ],
                saturation: 0.32, brightness: 0.03, contrast: 1.32, metallic: 1.00, pattern: 0.62, glow: 0.46
            )
        case "sakura":
            return GiftSkinLook(
                stops: [
                    (0.00, darken(f, 0.74)),
                    (0.26, f),
                    (0.52, tint),
                    (0.74, t),
                    (0.90, lighten(t, 0.60)),
                    (1.00, lighten(t, 0.92))
                ],
                saturation: 0.96, brightness: 0.05, contrast: 0.98, metallic: 0.25, pattern: 0.68, glow: 0.66
            )
        case "obsidian":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.012, 0.010, 0.028)),
                    (0.32, mixRGB(f, t, 0.18)),
                    (0.56, darken(t, 0.42)),
                    (0.78, t),
                    (0.92, lighten(t, 0.36)),
                    (1.00, lighten(t, 0.74))
                ],
                saturation: 1.06, brightness: -0.04, contrast: 1.30, metallic: 0.76, pattern: 0.86, glow: 0.64
            )
        case "toxic":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.010, 0.045, 0.018)),
                    (0.26, darken(t, 0.46)),
                    (0.50, t),
                    (0.72, f),
                    (0.88, tint),
                    (1.00, lighten(f, 0.66))
                ],
                saturation: 1.38, brightness: 0.02, contrast: 1.14, metallic: 0.40, pattern: 0.86, glow: 0.92
            )
        case "cosmic":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.018, 0.014, 0.065)),
                    (0.24, darken(f, 0.38)),
                    (0.46, f),
                    (0.66, tint),
                    (0.84, t),
                    (0.95, lighten(t, 0.48)),
                    (1.00, lighten(t, 0.84))
                ],
                saturation: 1.12, brightness: 0.00, contrast: 1.10, metallic: 0.62, pattern: 0.88, glow: 0.74
            )
        case "flame":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.060, 0.012, 0.008)),
                    (0.20, darken(t, 0.56)),
                    (0.42, t),
                    (0.62, f),
                    (0.80, GiftRGB(1.00, 0.86, 0.35)),
                    (0.93, lighten(f, 0.64)),
                    (1.00, GiftRGB(1.00, 0.96, 0.82))
                ],
                saturation: 1.18, brightness: 0.03, contrast: 1.16, metallic: 0.46, pattern: 0.86, glow: 0.96
            )
        case "rainbow":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.34, 0.10, 0.55)),
                    (0.16, GiftRGB(0.96, 0.45, 0.71)),
                    (0.36, GiftRGB(0.98, 0.55, 0.16)),
                    (0.52, GiftRGB(0.99, 0.86, 0.25)),
                    (0.68, GiftRGB(0.22, 0.83, 0.60)),
                    (0.84, GiftRGB(0.22, 0.74, 0.97)),
                    (1.00, GiftRGB(0.82, 0.72, 1.00))
                ],
                saturation: 1.38, brightness: 0.02, contrast: 1.06, metallic: 0.86, pattern: 0.80, glow: 0.84
            )
        case "aurora":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.014, 0.038, 0.085)),
                    (0.22, darken(f, 0.46)),
                    (0.44, f),
                    (0.62, GiftRGB(0.22, 0.74, 0.97)),
                    (0.80, t),
                    (0.93, lighten(t, 0.46)),
                    (1.00, GiftRGB(0.88, 0.95, 1.00))
                ],
                saturation: 1.16, brightness: 0.02, contrast: 1.02, metallic: 0.62, pattern: 0.86, glow: 0.90
            )
        case "celestial":
            return GiftSkinLook(
                stops: [
                    (0.00, GiftRGB(0.22, 0.13, 0.03)),
                    (0.24, darken(t, 0.34)),
                    (0.46, t),
                    (0.66, f),
                    (0.82, tint),
                    (0.93, lighten(f, 0.56)),
                    (1.00, GiftRGB(1, 1, 1))
                ],
                saturation: 1.08, brightness: 0.06, contrast: 1.10, metallic: 0.96, pattern: 0.92, glow: 1.00
            )
        default:
            return GiftSkinLook(
                stops: [
                    (0.00, darken(f, 0.66)),
                    (0.44, f),
                    (0.78, t),
                    (1.00, lighten(t, 0.72))
                ],
                saturation: 1.05, brightness: 0.02, contrast: 1.08, metallic: 0.50, pattern: 0.55, glow: 0.55
            )
        }
    }

    // MARK: LUT и цветокоррекция

    private static func makeLUT(stops: [(CGFloat, GiftRGB)], hueShift: CGFloat) -> [GiftRGB] {
        var lut: [GiftRGB] = []
        lut.reserveCapacity(256)
        for index in 0..<256 {
            let t = CGFloat(index) / 255.0
            let base = sampleRGB(stops: stops, t: t)
            lut.append(hueShifted(base, degrees: hueShift))
        }
        return lut
    }

    private static func sampleRGB(stops: [(CGFloat, GiftRGB)], t: CGFloat) -> GiftRGB {
        guard let first = stops.first else { return GiftRGB(1, 1, 1) }
        if t <= first.0 { return first.1 }
        var previous = first
        for index in 1..<stops.count {
            let current = stops[index]
            if t <= current.0 {
                let span = max(0.0001, current.0 - previous.0)
                return mixRGB(previous.1, current.1, (t - previous.0) / span)
            }
            previous = current
        }
        return stops[stops.count - 1].1
    }

    private static func hueShifted(_ c: GiftRGB, degrees: CGFloat) -> GiftRGB {
        let r = min(1, max(0, c.r))
        let g = min(1, max(0, c.g))
        let b = min(1, max(0, c.b))
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        var h: CGFloat = 0
        if delta > 0.00001 {
            if maxC == r {
                h = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            } else if maxC == g {
                h = (b - r) / delta + 2
            } else {
                h = (r - g) / delta + 4
            }
            h /= 6
        }
        var nh = h + degrees / 360.0
        nh = nh.truncatingRemainder(dividingBy: 1)
        if nh < 0 { nh += 1 }
        let s: CGFloat = maxC <= 0.00001 ? 0 : delta / maxC
        return hsbToRGB(h: nh, s: s, v: maxC)
    }

    private static func hsbToRGB(h: CGFloat, s: CGFloat, v: CGFloat) -> GiftRGB {
        if s <= 0.0001 { return GiftRGB(v, v, v) }
        let hh = h * 6
        let sector = Int(hh) % 6
        let f = hh - CGFloat(Int(hh))
        let p = v * (1 - s)
        let q = v * (1 - s * f)
        let t = v * (1 - s * (1 - f))
        switch sector {
        case 0: return GiftRGB(v, t, p)
        case 1: return GiftRGB(q, v, p)
        case 2: return GiftRGB(p, v, t)
        case 3: return GiftRGB(p, q, v)
        case 4: return GiftRGB(t, p, v)
        default: return GiftRGB(v, p, q)
        }
    }

    private static func readPixels(_ image: UIImage, side: Int) -> [UInt8]? {
        guard let cgImage = image.cgImage else { return nil }
        var data = [UInt8](repeating: 0, count: side * side * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        data.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            guard let ctx = CGContext(
                data: base,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: colorSpace,
                bitmapInfo: info
            ) else { return }
            ctx.interpolationQuality = .high
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return data
    }

    private static func imageFromPixels(_ data: [UInt8], side: Int) -> UIImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        guard let cgImage = CGImage(
            width: side,
            height: side,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: info),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        ) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private static func alphaMaskImage(from source: [UInt8], side: Int) -> UIImage? {
        var mask = [UInt8](repeating: 0, count: source.count)
        var index = 0
        while index + 3 < source.count {
            let alpha = source[index + 3]
            mask[index] = alpha
            mask[index + 1] = alpha
            mask[index + 2] = alpha
            mask[index + 3] = alpha
            index += 4
        }
        return imageFromPixels(mask, side: side)
    }

    private static func silhouetteImage(source: [UInt8], side: Int, color: UIColor, opacity: CGFloat) -> UIImage? {
        var cr: CGFloat = 1
        var cg: CGFloat = 1
        var cb: CGFloat = 1
        var ca: CGFloat = 1
        color.getRed(&cr, green: &cg, blue: &cb, alpha: &ca)
        let r = min(1, max(0, cr))
        let g = min(1, max(0, cg))
        let b = min(1, max(0, cb))
        var out = [UInt8](repeating: 0, count: source.count)
        var index = 0
        while index + 3 < source.count {
            let a = (CGFloat(source[index + 3]) / 255.0) * opacity
            out[index] = UInt8(min(255, max(0, r * a * 255.0 + 0.5)))
            out[index + 1] = UInt8(min(255, max(0, g * a * 255.0 + 0.5)))
            out[index + 2] = UInt8(min(255, max(0, b * a * 255.0 + 0.5)))
            out[index + 3] = UInt8(min(255, max(0, a * 255.0 + 0.5)))
            index += 4
        }
        return imageFromPixels(out, side: side)
    }

    /// Дуотон по яркости + смешение с оригиналом + насыщенность/контраст/яркость.
    private static func applyLook(source: [UInt8], side: Int, lut: [GiftRGB], mix: CGFloat, look: GiftSkinLook) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: source.count)
        let saturation = look.saturation
        let contrast = look.contrast
        let brightness = look.brightness
        let invMix = 1 - mix
        let pixelCount = side * side
        for pixel in 0..<pixelCount {
            let index = pixel * 4
            let alpha = CGFloat(source[index + 3]) / 255.0
            if alpha <= 0.001 { continue }
            let invAlpha = 1.0 / alpha
            let or = min(1, max(0, CGFloat(source[index]) * invAlpha / 255.0))
            let og = min(1, max(0, CGFloat(source[index + 1]) * invAlpha / 255.0))
            let ob = min(1, max(0, CGFloat(source[index + 2]) * invAlpha / 255.0))
            let luma = 0.2126 * or + 0.7152 * og + 0.0722 * ob
            let lutIndex = min(255, max(0, Int(luma * 255.0 + 0.5)))
            let mapped = lut[lutIndex]
            var r = mapped.r * mix + or * invMix
            var g = mapped.g * mix + og * invMix
            var b = mapped.b * mix + ob * invMix
            if saturation != 1 {
                let l = 0.2126 * r + 0.7152 * g + 0.0722 * b
                r = l + (r - l) * saturation
                g = l + (g - l) * saturation
                b = l + (b - l) * saturation
            }
            r = (r - 0.5) * contrast + 0.5 + brightness
            g = (g - 0.5) * contrast + 0.5 + brightness
            b = (b - 0.5) * contrast + 0.5 + brightness
            r = min(1, max(0, r))
            g = min(1, max(0, g))
            b = min(1, max(0, b))
            out[index] = UInt8(min(255, max(0, r * alpha * 255.0 + 0.5)))
            out[index + 1] = UInt8(min(255, max(0, g * alpha * 255.0 + 0.5)))
            out[index + 2] = UInt8(min(255, max(0, b * alpha * 255.0 + 0.5)))
            out[index + 3] = source[index + 3]
        }
        return out
    }

    // MARK: Сборка арта

    private static func renderArt(square: UIImage, giftId: String, skin: GiftSkinSpec, backdrop: GiftBackdropSpec?, side: CGFloat) -> UIImage {
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        // Классика — оригинальный PNG (без перекраски/узоров). Фон может добавить
        // только мягкое свечение позади арта.
        if skin.id == "classic" {
            guard let backdrop else { return square }
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: canvasFormat())
            return renderer.image { ctx in
                let cg = ctx.cgContext
                let bdFrom = uiColor(hex: backdrop.from)
                let bdTo = uiColor(hex: backdrop.to)
                drawGlow(
                    cg,
                    center: CGPoint(x: side * 0.5, y: side * 0.48),
                    radius: side * 0.60,
                    colors: [bdFrom.withAlphaComponent(0.40), bdTo.withAlphaComponent(0.20), bdTo.withAlphaComponent(0)],
                    locations: [0, 0.55, 1]
                )
                drawLinearGradient(
                    cg,
                    rect: rect,
                    colors: [bdFrom.withAlphaComponent(0.12), bdTo.withAlphaComponent(0.12)],
                    locations: [0, 1],
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: side, y: side)
                )
                square.draw(in: rect)
            }
        }

        let sideInt = max(1, Int(side))
        guard let source = readPixels(square, side: sideInt) else { return square }
        let seed = textSeed("gift|" + giftId)
        let hueShift = (unit(seed, 1) * 2 - 1) * 12
        let phase = unit(seed, 2)
        let intensity = 0.82 + unit(seed, 3) * 0.18
        let mix = 0.70 + unit(seed, 4) * 0.30
        let skinLook = look(for: skin)
        let lut = makeLUT(stops: skinLook.stops, hueShift: hueShift)
        let gradedData = applyLook(source: source, side: sideInt, lut: lut, mix: mix, look: skinLook)
        guard let graded = imageFromPixels(gradedData, side: sideInt) else { return square }
        guard let mask = alphaMaskImage(from: source, side: sideInt) else { return graded }

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: canvasFormat())
        return renderer.image { ctx in
            let cg = ctx.cgContext

            // 1. Мягкое свечение выбранного фона позади арта.
            if let backdrop {
                let bdFrom = uiColor(hex: backdrop.from)
                let bdTo = uiColor(hex: backdrop.to)
                drawGlow(
                    cg,
                    center: CGPoint(x: side * 0.5, y: side * 0.48),
                    radius: side * 0.60,
                    colors: [
                        bdFrom.withAlphaComponent(min(1, 0.42 * intensity)),
                        bdTo.withAlphaComponent(min(1, 0.22 * intensity)),
                        bdTo.withAlphaComponent(0)
                    ],
                    locations: [0, 0.55, 1]
                )
                drawLinearGradient(
                    cg,
                    rect: rect,
                    colors: [
                        bdFrom.withAlphaComponent(min(1, 0.14 * intensity)),
                        bdTo.withAlphaComponent(min(1, 0.14 * intensity))
                    ],
                    locations: [0, 1],
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: side, y: side)
                )
            }

            // 2. Внешнее свечение по силуэту (два радиуса).
            let glowColor = skinGlowColor(skin.id)
            let glowAlpha = min(1.0, skinLook.glow * intensity)
            if glowAlpha > 0.02,
               let silhouette = silhouetteImage(source: source, side: sideInt, color: glowColor, opacity: 1.0) {
                let passes: [(CGFloat, CGFloat)] = [(1.0, 0.050), (0.74, 0.020)]
                for pass in passes {
                    if let blurred = blurredImage(silhouette, radius: side * pass.1) {
                        cg.saveGState()
                        cg.setAlpha(min(1, glowAlpha * pass.0))
                        blurred.draw(in: rect)
                        cg.restoreGState()
                    }
                }
            }

            // 3. Основной арт (сохранённая alpha-форма PNG).
            graded.draw(in: rect)

            // 4. Узор в alpha-канале арта.
            let patternStrength = min(1.0, skinLook.pattern * intensity)
            if patternStrength > 0.02 {
                let pattern = patternLayer(
                    name: skin.pattern,
                    side: side,
                    colors: patternColors(skin: skin),
                    seed: seed,
                    phase: phase,
                    strength: patternStrength
                )
                if let maskedPattern = maskWithAlpha(pattern, alphaMask: mask) {
                    cg.saveGState()
                    cg.setBlendMode(.normal)
                    maskedPattern.draw(in: rect)
                    cg.restoreGState()
                }
            }

            // 5. Металлический блик (тоже по alpha-каналу арта).
            let metal = min(1.0, skinLook.metallic * intensity)
            if metal > 0.02 {
                let sheen = sheenLayer(side: side, strength: metal, seed: seed)
                if let maskedSheen = maskWithAlpha(sheen, alphaMask: mask) {
                    cg.saveGState()
                    cg.setBlendMode(.plusLighter)
                    maskedSheen.draw(in: rect)
                    cg.restoreGState()
                }
            }
        }
    }

    private static func patternColors(skin: GiftSkinSpec) -> [UIColor] {
        let accent = skinGlowColor(skin.id)
        let tint = uiColor(hex: skin.tint, fallback: accent)
        let from = uiColor(hex: skin.from)
        let to = uiColor(hex: skin.to)
        switch skin.id {
        case "flame":
            return [UIColor.white, UIColor(red: 1.0, green: 0.86, blue: 0.35, alpha: 1), UIColor(red: 1.0, green: 0.45, blue: 0.15, alpha: 1), to]
        case "gold":
            return [UIColor.white, tint, UIColor(red: 1.0, green: 0.92, blue: 0.62, alpha: 1), accent]
        case "celestial":
            return [UIColor.white, tint, accent, from]
        case "toxic":
            return [UIColor.white, UIColor(red: 0.75, green: 1.0, blue: 0.35, alpha: 1), from, accent]
        case "ice":
            return [UIColor.white, from, tint, accent]
        case "sakura":
            return [UIColor.white, from, tint, accent]
        case "neon":
            return [UIColor.white, from, accent, to]
        case "rainbow":
            return [UIColor.white, from, to, accent]
        case "aurora":
            return [UIColor.white, from, accent, to]
        default:
            return [UIColor.white, accent, tint, from]
        }
    }

    // MARK: Фон-подложка

    private static func renderBackdrop(spec: GiftBackdropSpec, side: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: canvasFormat())
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            let from = uiColor(hex: spec.from, fallback: UIColor(red: 0.25, green: 0.28, blue: 0.80, alpha: 1))
            let to = uiColor(hex: spec.to, fallback: from)
            let deep = UIColor(red: 0.025, green: 0.03, blue: 0.07, alpha: 1)

            cg.setFillColor(deep.cgColor)
            cg.fill(rect)

            drawLinearGradient(
                cg,
                rect: rect,
                colors: [blendColor(from, deep, 0.55), blendColor(from, deep, 0.38), blendColor(to, deep, 0.46)],
                locations: [0, 0.5, 1],
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: side, y: side)
            )
            drawGlow(
                cg,
                center: CGPoint(x: side * 0.5, y: side * 0.42),
                radius: side * 0.68,
                colors: [from.withAlphaComponent(0.56), to.withAlphaComponent(0.24), to.withAlphaComponent(0)],
                locations: [0, 0.55, 1]
            )

            let seed = textSeed("backdrop|" + spec.id)
            let colors = [UIColor.white, to, from, blendColor(from, to, 0.5)]
            drawPattern(
                name: spec.pattern,
                in: cg,
                side: side,
                colors: colors,
                seed: seed,
                phase: unit(seed, 5),
                strength: 0.92,
                center: CGPoint(x: side * 0.5, y: side * 0.45)
            )

            drawGlow(
                cg,
                center: CGPoint(x: side * 0.5, y: side * 0.48),
                radius: side * 0.82,
                colors: [UIColor.clear, UIColor.black.withAlphaComponent(0.36)],
                locations: [0.42, 1]
            )
            drawLinearGradient(
                cg,
                rect: rect,
                colors: [UIColor.white.withAlphaComponent(0.10), UIColor.white.withAlphaComponent(0)],
                locations: [0, 0.55],
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: side)
            )
        }
    }

    private static func blendColor(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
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

    private static func patternLayer(name: String, side: CGFloat, colors: [UIColor], seed: UInt64, phase: CGFloat, strength: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: canvasFormat())
        return renderer.image { ctx in
            drawPattern(
                name: name,
                in: ctx.cgContext,
                side: side,
                colors: colors,
                seed: seed,
                phase: phase,
                strength: strength,
                center: CGPoint(x: side * 0.5, y: side * 0.46)
            )
        }
    }

    private static func maskWithAlpha(_ image: UIImage, alphaMask: UIImage) -> UIImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let renderer = UIGraphicsImageRenderer(size: size, format: canvasFormat())
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            image.draw(in: rect)
            cg.setBlendMode(.destinationIn)
            alphaMask.draw(in: rect)
            cg.setBlendMode(.normal)
        }
    }

    private static func blurredImage(_ image: UIImage, radius: CGFloat) -> UIImage? {
        guard radius > 0.1, let cgImage = image.cgImage else { return nil }
        let input = CIImage(cgImage: cgImage)
        let extent = input.extent
        let blurred = input.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
        let cropped = blurred.cropped(to: extent)
        guard let out = ciContext.createCGImage(cropped, from: extent) else { return nil }
        return UIImage(cgImage: out)
    }

    private static func sheenLayer(side: CGFloat, strength: CGFloat, seed: UInt64) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: canvasFormat())
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let a = min(1, max(0, strength))

            // Диагональная полоса блика.
            cg.saveGState()
            cg.translateBy(x: side / 2, y: side / 2)
            cg.rotate(by: -0.62 + (unit(seed, 7) - 0.5) * 0.34)
            cg.translateBy(x: -side / 2, y: -side / 2)
            if let band = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    UIColor.white.withAlphaComponent(0).cgColor,
                    UIColor.white.withAlphaComponent(0.52 * a).cgColor,
                    UIColor.white.withAlphaComponent(0).cgColor
                ] as CFArray,
                locations: [0, 0.5, 1]
            ) {
                cg.drawLinearGradient(
                    band,
                    start: CGPoint(x: side * 0.16, y: 0),
                    end: CGPoint(x: side * 0.64, y: side),
                    options: []
                )
            }
            cg.restoreGState()

            // Мягкий верхний блик + отражённый свет снизу.
            drawGlow(
                cg,
                center: CGPoint(x: side * 0.28, y: side * 0.20),
                radius: side * 0.46,
                colors: [UIColor.white.withAlphaComponent(0.32 * a), UIColor.white.withAlphaComponent(0)],
                locations: [0, 1]
            )
            drawGlow(
                cg,
                center: CGPoint(x: side * 0.78, y: side * 0.84),
                radius: side * 0.34,
                colors: [UIColor.white.withAlphaComponent(0.16 * a), UIColor.white.withAlphaComponent(0)],
                locations: [0, 1]
            )

            // Второй тонкий блик.
            cg.saveGState()
            cg.translateBy(x: side / 2, y: side / 2)
            cg.rotate(by: 0.72)
            cg.translateBy(x: -side / 2, y: -side / 2)
            if let band2 = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    UIColor.white.withAlphaComponent(0).cgColor,
                    UIColor.white.withAlphaComponent(0.24 * a).cgColor,
                    UIColor.white.withAlphaComponent(0).cgColor
                ] as CFArray,
                locations: [0, 0.5, 1]
            ) {
                cg.drawLinearGradient(
                    band2,
                    start: CGPoint(x: side * 0.62, y: 0),
                    end: CGPoint(x: side * 0.88, y: side),
                    options: []
                )
            }
            cg.restoreGState()
        }
    }

    // MARK: Утилиты

    private static func textSeed(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }

    private static func unit(_ seed: UInt64, _ salt: UInt64) -> CGFloat {
        var x = seed &+ salt &* 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        x = x ^ (x >> 31)
        return CGFloat(Double(x & 0xFFFFFF)) / 16777215.0
    }

    private static func cgCos(_ value: CGFloat) -> CGFloat {
        CGFloat(cos(Double(value)))
    }

    private static func cgSin(_ value: CGFloat) -> CGFloat {
        CGFloat(sin(Double(value)))
    }

    private static func pickColor(_ colors: [UIColor], _ index: Int) -> UIColor {
        guard !colors.isEmpty else { return .white }
        let count = colors.count
        let safe = ((index % count) + count) % count
        return colors[safe]
    }

    private static func drawGlow(_ cg: CGContext, center: CGPoint, radius: CGFloat, colors: [UIColor], locations: [CGFloat]) {
        guard radius > 0.1, colors.count >= 2, colors.count == locations.count else { return }
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors.map { $0.cgColor } as CFArray,
            locations: locations
        ) else { return }
        cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    private static func drawLinearGradient(_ cg: CGContext, rect: CGRect, colors: [UIColor], locations: [CGFloat], start: CGPoint, end: CGPoint) {
        guard colors.count >= 2, colors.count == locations.count else { return }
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

    private static func starPath(center: CGPoint, radius: CGFloat, inner: CGFloat, points: Int, rotation: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        let safePoints = max(3, points)
        let total = safePoints * 2
        for index in 0..<total {
            let r = index % 2 == 0 ? radius : radius * inner
            let angle = rotation + CGFloat(index) * (CGFloat.pi / CGFloat(safePoints)) - CGFloat.pi / 2
            let point = CGPoint(x: center.x + cgCos(angle) * r, y: center.y + cgSin(angle) * r)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.close()
        return path
    }

    // MARK: Узоры

    private static func drawPattern(
        name: String,
        in cg: CGContext,
        side: CGFloat,
        colors: [UIColor],
        seed: UInt64,
        phase: CGFloat,
        strength: CGFloat,
        center: CGPoint
    ) {
        let s = min(1.25, max(0.05, strength))
        switch name.lowercased() {
        case "rays":
            let count = 20
            for i in 0..<count {
                let base = phase * 2 * CGFloat.pi + CGFloat(i) * (2 * CGFloat.pi / CGFloat(count))
                let jitter = (unit(seed, UInt64(3100 + i)) - 0.5) * 0.22
                let angle = base + jitter
                let half = (2 * CGFloat.pi / CGFloat(count)) * (0.16 + 0.14 * unit(seed, UInt64(3200 + i)))
                let radius = side * (0.70 + 0.35 * unit(seed, UInt64(3300 + i)))
                let p1 = CGPoint(x: center.x + cgCos(angle - half) * radius, y: center.y + cgSin(angle - half) * radius)
                let p2 = CGPoint(x: center.x + cgCos(angle + half) * radius, y: center.y + cgSin(angle + half) * radius)
                cg.setFillColor(pickColor(colors, i).withAlphaComponent((0.10 + 0.20 * unit(seed, UInt64(3400 + i))) * s).cgColor)
                cg.move(to: center)
                cg.addLine(to: p1)
                cg.addLine(to: p2)
                cg.closePath()
                cg.fillPath()
            }
            for i in 0..<10 {
                let angle = phase * 2 * CGFloat.pi + CGFloat(i) * (2 * CGFloat.pi / 10) + 0.11
                let r0 = side * 0.18
                let r1 = side * (0.62 + 0.28 * unit(seed, UInt64(3500 + i)))
                cg.setStrokeColor(UIColor.white.withAlphaComponent((0.18 + 0.25 * unit(seed, UInt64(3600 + i))) * s).cgColor)
                cg.setLineWidth(max(1, side * 0.004))
                cg.move(to: CGPoint(x: center.x + cgCos(angle) * r0, y: center.y + cgSin(angle) * r0))
                cg.addLine(to: CGPoint(x: center.x + cgCos(angle) * r1, y: center.y + cgSin(angle) * r1))
                cg.strokePath()
            }

        case "grid", "hex":
            let step = side / 8.0
            cg.saveGState()
            cg.translateBy(x: side / 2, y: side / 2)
            cg.rotate(by: (phase - 0.5) * 0.32)
            cg.translateBy(x: -side / 2, y: -side / 2)
            cg.setLineCap(.round)
            for i in -2...10 {
                let x = CGFloat(i) * step
                let alpha = (0.16 + 0.18 * (i % 2 == 0 ? 1.0 : 0.45)) * s
                cg.setStrokeColor(pickColor(colors, i).withAlphaComponent(min(0.85, alpha)).cgColor)
                cg.setLineWidth(max(1, side * 0.0045))
                cg.move(to: CGPoint(x: x, y: -side))
                cg.addLine(to: CGPoint(x: x, y: side * 2))
                cg.strokePath()
                cg.move(to: CGPoint(x: -side, y: x))
                cg.addLine(to: CGPoint(x: side * 2, y: x))
                cg.strokePath()
            }
            for i in 0...8 {
                for j in 0...8 {
                    if (i + j) % 3 == 0 {
                        let point = CGPoint(x: CGFloat(i) * step, y: CGFloat(j) * step)
                        let r = side * 0.009
                        drawGlow(
                            cg,
                            center: point,
                            radius: r * 6,
                            colors: [pickColor(colors, 1).withAlphaComponent(0.35 * s), pickColor(colors, 1).withAlphaComponent(0)],
                            locations: [0, 1]
                        )
                        cg.setFillColor(UIColor.white.withAlphaComponent(0.45 * s).cgColor)
                        cg.fillEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
                    }
                }
            }
            cg.restoreGState()

        case "dots":
            let cols = 9
            let step = side / CGFloat(cols)
            for row in 0..<cols {
                for column in 0..<cols {
                    let idx = row * cols + column
                    let jx = (unit(seed, UInt64(4000 + idx)) - 0.5) * step * 0.55
                    let jy = (unit(seed, UInt64(4100 + idx)) - 0.5) * step * 0.55
                    let point = CGPoint(x: (CGFloat(column) + 0.5) * step + jx, y: (CGFloat(row) + 0.5) * step + jy)
                    let r = side * (0.006 + 0.017 * unit(seed, UInt64(4200 + idx)))
                    let alpha = (0.22 + 0.50 * unit(seed, UInt64(4300 + idx))) * s
                    let color = pickColor(colors, idx)
                    if idx % 4 == 0 {
                        drawGlow(
                            cg,
                            center: point,
                            radius: r * 5.5,
                            colors: [color.withAlphaComponent(0.45 * s), color.withAlphaComponent(0)],
                            locations: [0, 1]
                        )
                        cg.setFillColor(UIColor.white.withAlphaComponent(min(0.9, alpha)).cgColor)
                    } else {
                        cg.setFillColor(color.withAlphaComponent(min(0.9, alpha)).cgColor)
                    }
                    cg.fillEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
                }
            }

        case "shards":
            let count = 26
            for i in 0..<count {
                let cx = unit(seed, UInt64(5000 + i)) * side
                let cy = unit(seed, UInt64(5100 + i)) * side
                let length = side * (0.09 + 0.24 * unit(seed, UInt64(5200 + i)))
                let width = side * (0.02 + 0.055 * unit(seed, UInt64(5300 + i)))
                let angle = phase * 2 * CGFloat.pi + unit(seed, UInt64(5400 + i)) * 2 * CGFloat.pi
                let tip = CGPoint(x: cx + cgCos(angle) * length, y: cy + cgSin(angle) * length)
                let tail = CGPoint(x: cx - cgCos(angle) * length * 0.45, y: cy - cgSin(angle) * length * 0.45)
                let sideA = CGPoint(x: cx + cgCos(angle + CGFloat.pi / 2) * width, y: cy + cgSin(angle + CGFloat.pi / 2) * width)
                let sideB = CGPoint(x: cx - cgCos(angle + CGFloat.pi / 2) * width, y: cy - cgSin(angle + CGFloat.pi / 2) * width)
                let color = pickColor(colors, i)
                let alpha = (0.06 + 0.18 * unit(seed, UInt64(5500 + i))) * s
                cg.setFillColor(color.withAlphaComponent(alpha).cgColor)
                cg.move(to: tip)
                cg.addLine(to: sideA)
                cg.addLine(to: tail)
                cg.addLine(to: sideB)
                cg.closePath()
                cg.fillPath()
                cg.setStrokeColor(UIColor.white.withAlphaComponent(min(0.7, alpha * 2.4)).cgColor)
                cg.setLineWidth(max(0.8, side * 0.0022))
                cg.move(to: tip)
                cg.addLine(to: sideA)
                cg.move(to: tail)
                cg.addLine(to: sideB)
                cg.move(to: tip)
                cg.addLine(to: tail)
                cg.strokePath()
            }
            for i in 0..<5 {
                let x = side * (0.12 + 0.18 * CGFloat(i)) + phase * side * 0.08
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.16 * s).cgColor)
                cg.setLineWidth(max(1, side * 0.003))
                cg.move(to: CGPoint(x: x, y: 0))
                cg.addLine(to: CGPoint(x: x - side * 0.25, y: side))
                cg.strokePath()
            }

        case "petals":
            for i in 0..<26 {
                let x = unit(seed, UInt64(6000 + i)) * side
                let y = unit(seed, UInt64(6100 + i)) * side
                let r = side * (0.024 + 0.036 * unit(seed, UInt64(6200 + i)))
                let rotation = phase * 2 * CGFloat.pi + unit(seed, UInt64(6300 + i)) * 2 * CGFloat.pi
                let alpha = (0.22 + 0.42 * unit(seed, UInt64(6400 + i))) * s
                let color = pickColor(colors, i)
                cg.saveGState()
                cg.translateBy(x: x, y: y)
                cg.rotate(by: rotation)
                cg.setFillColor(color.withAlphaComponent(min(0.88, alpha)).cgColor)
                cg.move(to: CGPoint(x: 0, y: -r))
                cg.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: r * 1.05, y: -r * 0.45), control2: CGPoint(x: r * 1.05, y: r * 0.45))
                cg.addCurve(to: CGPoint(x: 0, y: -r), control1: CGPoint(x: -r * 1.05, y: r * 0.45), control2: CGPoint(x: -r * 1.05, y: -r * 0.45))
                cg.closePath()
                cg.fillPath()
                cg.restoreGState()
            }
            for i in 0..<5 {
                let bx = side * (0.17 + 0.17 * CGFloat(i)) + (unit(seed, UInt64(6500 + i)) - 0.5) * side * 0.15
                let by = side * (0.20 + 0.16 * CGFloat(i % 3)) + (unit(seed, UInt64(6600 + i)) - 0.5) * side * 0.15
                let pr = side * (0.028 + 0.018 * unit(seed, UInt64(6700 + i)))
                cg.setFillColor(pickColor(colors, i).withAlphaComponent(0.38 * s).cgColor)
                for p in 0..<5 {
                    let angle = phase * 2 * CGFloat.pi + CGFloat(p) * (2 * CGFloat.pi / 5)
                    let px = bx + cgCos(angle) * pr * 0.75
                    let py = by + cgSin(angle) * pr * 0.75
                    cg.fillEllipse(in: CGRect(x: px - pr * 0.55, y: py - pr * 0.55, width: pr * 1.1, height: pr * 1.1))
                }
                cg.setFillColor(UIColor.white.withAlphaComponent(0.55 * s).cgColor)
                cg.fillEllipse(in: CGRect(x: bx - pr * 0.2, y: by - pr * 0.2, width: pr * 0.4, height: pr * 0.4))
            }

        case "stars":
            for i in 0..<64 {
                let x = unit(seed, UInt64(7000 + i)) * side
                let y = unit(seed, UInt64(7100 + i)) * side
                let r = side * (0.0018 + 0.0048 * unit(seed, UInt64(7200 + i)))
                let alpha = (0.18 + 0.62 * unit(seed, UInt64(7300 + i))) * s
                cg.setFillColor(pickColor(colors, i).withAlphaComponent(min(0.95, alpha)).cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
            for i in 0..<16 {
                let x = unit(seed, UInt64(7400 + i)) * side
                let y = unit(seed, UInt64(7500 + i)) * side
                let r = side * (0.014 + 0.032 * unit(seed, UInt64(7600 + i)))
                let alpha = (0.50 + 0.45 * unit(seed, UInt64(7700 + i))) * s
                let color = i % 2 == 0 ? UIColor.white : pickColor(colors, i)
                drawGlow(
                    cg,
                    center: CGPoint(x: x, y: y),
                    radius: r * 3.2,
                    colors: [color.withAlphaComponent(0.35 * s), color.withAlphaComponent(0)],
                    locations: [0, 1]
                )
                let path = starPath(center: CGPoint(x: x, y: y), radius: r, inner: 0.16, points: 4, rotation: phase * 2 * CGFloat.pi + CGFloat(i) * 0.4)
                cg.setFillColor(color.withAlphaComponent(min(0.95, alpha)).cgColor)
                cg.addPath(path.cgPath)
                cg.fillPath()
            }

        case "aurora":
            for band in 0..<4 {
                let baseY = side * (0.24 + 0.17 * CGFloat(band))
                let path = UIBezierPath()
                let steps = 36
                for stepIndex in 0...steps {
                    let t = CGFloat(stepIndex) / CGFloat(steps)
                    let x = t * side
                    let y = baseY
                        + cgSin(t * 2 * CGFloat.pi * 1.6 + phase * 2 * CGFloat.pi + CGFloat(band) * 1.2) * side * 0.065
                        + cgSin(t * 2 * CGFloat.pi * 3.1 + CGFloat(band)) * side * 0.025
                    if stepIndex == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                let color = pickColor(colors, band)
                cg.saveGState()
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.setStrokeColor(color.withAlphaComponent(0.20 * s).cgColor)
                cg.setLineWidth(side * 0.085)
                cg.addPath(path.cgPath)
                cg.strokePath()
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.18 * s).cgColor)
                cg.setLineWidth(max(1, side * 0.010))
                cg.addPath(path.cgPath)
                cg.strokePath()
                cg.restoreGState()
            }
            for i in 0..<3 {
                let point = CGPoint(x: side * (0.25 + 0.25 * CGFloat(i)), y: side * (0.30 + 0.12 * CGFloat(i)))
                drawGlow(
                    cg,
                    center: point,
                    radius: side * 0.30,
                    colors: [pickColor(colors, i).withAlphaComponent(0.22 * s), pickColor(colors, i).withAlphaComponent(0)],
                    locations: [0, 1]
                )
            }

        case "embers":
            for i in 0..<46 {
                let x = unit(seed, UInt64(8000 + i)) * side
                let y = side * (0.16 + 0.84 * unit(seed, UInt64(8100 + i)))
                let r = side * (0.0035 + 0.0105 * unit(seed, UInt64(8200 + i)))
                let color = pickColor(colors, i)
                let alpha = (0.35 + 0.55 * unit(seed, UInt64(8300 + i))) * s
                drawGlow(
                    cg,
                    center: CGPoint(x: x, y: y),
                    radius: r * 6.0,
                    colors: [color.withAlphaComponent(0.50 * s), color.withAlphaComponent(0)],
                    locations: [0, 1]
                )
                cg.setFillColor(UIColor.white.withAlphaComponent(min(0.95, alpha)).cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                if i % 3 == 0 {
                    let length = side * (0.02 + 0.035 * unit(seed, UInt64(8400 + i)))
                    cg.setStrokeColor(color.withAlphaComponent(0.45 * s).cgColor)
                    cg.setLineWidth(max(1, r * 0.7))
                    cg.setLineCap(.round)
                    cg.move(to: CGPoint(x: x, y: y))
                    cg.addLine(to: CGPoint(x: x + (unit(seed, UInt64(8500 + i)) - 0.5) * side * 0.02, y: y - length))
                    cg.strokePath()
                }
            }

        case "sparkle":
            for i in 0..<22 {
                let x = unit(seed, UInt64(9000 + i)) * side
                let y = unit(seed, UInt64(9100 + i)) * side
                let r = side * (0.012 + 0.034 * unit(seed, UInt64(9200 + i)))
                let color = i % 3 == 0 ? pickColor(colors, i) : UIColor.white
                let alpha = (0.55 + 0.42 * unit(seed, UInt64(9300 + i))) * s
                drawGlow(
                    cg,
                    center: CGPoint(x: x, y: y),
                    radius: r * 3.4,
                    colors: [color.withAlphaComponent(0.42 * s), color.withAlphaComponent(0)],
                    locations: [0, 1]
                )
                let path = starPath(center: CGPoint(x: x, y: y), radius: r, inner: 0.14, points: 4, rotation: phase * 2 * CGFloat.pi + CGFloat(i) * 0.35)
                cg.setFillColor(color.withAlphaComponent(min(0.95, alpha)).cgColor)
                cg.addPath(path.cgPath)
                cg.fillPath()
                cg.setStrokeColor(UIColor.white.withAlphaComponent(min(0.80, alpha * 0.7)).cgColor)
                cg.setLineWidth(max(0.8, side * 0.0018))
                cg.move(to: CGPoint(x: x - r * 1.7, y: y))
                cg.addLine(to: CGPoint(x: x + r * 1.7, y: y))
                cg.move(to: CGPoint(x: x, y: y - r * 1.7))
                cg.addLine(to: CGPoint(x: x, y: y + r * 1.7))
                cg.strokePath()
            }
            for i in 0..<40 {
                let x = unit(seed, UInt64(9400 + i)) * side
                let y = unit(seed, UInt64(9500 + i)) * side
                let r = side * (0.0018 + 0.0042 * unit(seed, UInt64(9600 + i)))
                cg.setFillColor(UIColor.white.withAlphaComponent((0.25 + 0.55 * unit(seed, UInt64(9700 + i))) * s).cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }

        case "galaxy":
            for i in 0..<3 {
                let point = CGPoint(
                    x: center.x + (unit(seed, UInt64(10000 + i)) - 0.5) * side * 0.5,
                    y: center.y + (unit(seed, UInt64(10100 + i)) - 0.5) * side * 0.35
                )
                let color = pickColor(colors, i)
                drawGlow(
                    cg,
                    center: point,
                    radius: side * (0.28 + 0.14 * unit(seed, UInt64(10200 + i))),
                    colors: [color.withAlphaComponent(0.26 * s), color.withAlphaComponent(0)],
                    locations: [0, 1]
                )
            }
            for arm in 0..<2 {
                for i in 0..<90 {
                    let t = CGFloat(i) / 90.0
                    let radius = side * (0.025 + 0.40 * t)
                    let angle = phase * 2 * CGFloat.pi + CGFloat(arm) * CGFloat.pi + t * 4.8
                    let x = center.x + cgCos(angle) * radius
                    let y = center.y + cgSin(angle) * radius * 0.68
                    let r = side * (0.003 + 0.008 * (1 - t) * (0.5 + 0.5 * unit(seed, UInt64(10300 + i + arm * 100))))
                    let alpha = (0.25 + 0.55 * unit(seed, UInt64(10400 + i + arm * 100))) * s
                    cg.setFillColor(pickColor(colors, i + arm).withAlphaComponent(min(0.9, alpha)).cgColor)
                    cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
            }
            for i in 0..<54 {
                let x = unit(seed, UInt64(10500 + i)) * side
                let y = unit(seed, UInt64(10600 + i)) * side
                let r = side * (0.0014 + 0.0042 * unit(seed, UInt64(10700 + i)))
                cg.setFillColor(UIColor.white.withAlphaComponent((0.20 + 0.65 * unit(seed, UInt64(10800 + i))) * s).cgColor)
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }

        case "waves":
            for band in 0..<5 {
                let baseY = side * (0.38 + 0.115 * CGFloat(band))
                let path = UIBezierPath()
                let steps = 40
                for stepIndex in 0...steps {
                    let t = CGFloat(stepIndex) / CGFloat(steps)
                    let x = t * side
                    let y = baseY + cgSin(t * 2 * CGFloat.pi * (1.2 + 0.28 * CGFloat(band)) + phase * 2 * CGFloat.pi + CGFloat(band) * 0.9) * side * 0.05
                    if stepIndex == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                let color = pickColor(colors, band)
                cg.saveGState()
                cg.setLineCap(.round)
                cg.setStrokeColor(color.withAlphaComponent(0.26 * s).cgColor)
                cg.setLineWidth(side * 0.075)
                cg.addPath(path.cgPath)
                cg.strokePath()
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.16 * s).cgColor)
                cg.setLineWidth(max(1, side * 0.009))
                cg.addPath(path.cgPath)
                cg.strokePath()
                cg.restoreGState()
            }

        case "leaves":
            for i in 0..<30 {
                let x = unit(seed, UInt64(11000 + i)) * side
                let y = unit(seed, UInt64(11100 + i)) * side
                let r = side * (0.022 + 0.038 * unit(seed, UInt64(11200 + i)))
                let rotation = phase * 2 * CGFloat.pi + unit(seed, UInt64(11300 + i)) * 2 * CGFloat.pi
                let alpha = (0.16 + 0.30 * unit(seed, UInt64(11400 + i))) * s
                let color = pickColor(colors, i)
                cg.saveGState()
                cg.translateBy(x: x, y: y)
                cg.rotate(by: rotation)
                cg.setFillColor(color.withAlphaComponent(min(0.8, alpha)).cgColor)
                cg.move(to: CGPoint(x: 0, y: -r))
                cg.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: r * 0.95, y: -r * 0.20), control2: CGPoint(x: r * 0.65, y: r * 0.55))
                cg.addCurve(to: CGPoint(x: 0, y: -r), control1: CGPoint(x: -r * 0.65, y: r * 0.55), control2: CGPoint(x: -r * 0.95, y: -r * 0.20))
                cg.closePath()
                cg.fillPath()
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.25 * s).cgColor)
                cg.setLineWidth(max(0.8, side * 0.0018))
                cg.move(to: CGPoint(x: 0, y: -r * 0.8))
                cg.addLine(to: CGPoint(x: 0, y: r * 0.8))
                cg.strokePath()
                cg.restoreGState()
            }
            for i in 0..<3 {
                let x = side * (0.20 + 0.30 * CGFloat(i))
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.08 * s).cgColor)
                cg.setLineWidth(side * 0.05)
                cg.move(to: CGPoint(x: x, y: 0))
                cg.addLine(to: CGPoint(x: x - side * 0.25, y: side))
                cg.strokePath()
            }

        case "mythic":
            drawPattern(name: "rays", in: cg, side: side, colors: colors, seed: seed &+ 11, phase: phase, strength: strength * 0.85, center: center)
            drawPattern(name: "stars", in: cg, side: side, colors: colors, seed: seed &+ 29, phase: phase, strength: strength * 0.90, center: center)
            drawGlow(
                cg,
                center: center,
                radius: side * 0.56,
                colors: [pickColor(colors, 1).withAlphaComponent(0.34 * s), pickColor(colors, 1).withAlphaComponent(0)],
                locations: [0, 1]
            )

        case "glow":
            drawGlow(
                cg,
                center: center,
                radius: side * 0.64,
                colors: [
                    pickColor(colors, 1).withAlphaComponent(0.36 * s),
                    pickColor(colors, 1).withAlphaComponent(0.12 * s),
                    pickColor(colors, 1).withAlphaComponent(0)
                ],
                locations: [0, 0.55, 1]
            )
            for i in 0..<8 {
                let point = CGPoint(
                    x: center.x + (unit(seed, UInt64(12000 + i)) - 0.5) * side * 0.62,
                    y: center.y + (unit(seed, UInt64(12100 + i)) - 0.5) * side * 0.62
                )
                let r = side * (0.006 + 0.02 * unit(seed, UInt64(12200 + i)))
                let color = pickColor(colors, i)
                drawGlow(
                    cg,
                    center: point,
                    radius: r * 3.2,
                    colors: [color.withAlphaComponent(0.42 * s), color.withAlphaComponent(0)],
                    locations: [0, 1]
                )
                cg.setFillColor(UIColor.white.withAlphaComponent(0.45 * s).cgColor)
                cg.fillEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
            }

        default:
            drawGlow(
                cg,
                center: center,
                radius: side * 0.6,
                colors: [pickColor(colors, 1).withAlphaComponent(0.30 * s), pickColor(colors, 1).withAlphaComponent(0)],
                locations: [0, 1]
            )
        }
    }
}

// MARK: - SwiftUI: арт подарка со скином

struct GiftSkinArt: View {
    let giftId: String
    var model: String? = nil
    var skinId: String = "classic"
    var backdropId: String? = nil
    var size: CGFloat = 160
    var showBackdrop: Bool = true

    @State private var art: UIImage? = nil
    @State private var artAttempted = false
    @State private var loadedKey = ""
    @State private var backgroundArt: UIImage? = nil

    private var loadKey: String {
        "\(giftId)|\(model ?? "")|\(skinId)|\(backdropId ?? "")|\(Int(size.rounded()))|\(showBackdrop ? 1 : 0)"
    }

    private var skinSpec: GiftSkinSpec { GiftSkinEngine.skin(skinId) }

    private var backdropSpec: GiftBackdropSpec? {
        guard let raw = backdropId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return GiftSkinEngine.backdrop(raw)
    }

    private var glowColor: Color? {
        if let bd = backdropSpec, bd.id != "classic" {
            return Color(uiColor: GiftSkinEngine.backdropGlowColor(bd.id))
        }
        if skinSpec.id != "classic" {
            return Color(uiColor: GiftSkinEngine.skinGlowColor(skinSpec.id))
        }
        return nil
    }

    var body: some View {
        ZStack {
            if showBackdrop { backdropLayer }
            glowLayer
            artLayer
        }
        .frame(width: size, height: size)
        .task(id: loadKey) {
            await load()
        }
    }

    // MARK: Слои

    @ViewBuilder
    private var backdropLayer: some View {
        let fallback = backdropSpec ?? GiftSkinEngine.backdrop("classic")
        let radius = max(8, size * 0.24)
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(uiColor: GiftSkinEngine.uiColor(hex: fallback.from)),
                            Color(uiColor: GiftSkinEngine.uiColor(hex: fallback.to))
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let backgroundArt {
                Image(uiImage: backgroundArt)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            }
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.black.opacity(0.08), Color.black.opacity(0.34)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
        }
    }

    @ViewBuilder
    private var glowLayer: some View {
        if let glowColor {
            ZStack {
                Circle()
                    .fill(glowColor.opacity(0.44))
                    .frame(width: size * 0.92, height: size * 0.92)
                    .blur(radius: size * 0.22)
                Circle()
                    .fill(glowColor.opacity(0.24))
                    .frame(width: size * 0.64, height: size * 0.64)
                    .blur(radius: size * 0.14)
                    .offset(y: -size * 0.05)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var artLayer: some View {
        if let art {
            Image(uiImage: art)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else if artAttempted && loadedKey == loadKey {
            fallbackArt
        } else {
            RoundedRectangle(cornerRadius: max(8, size * 0.22), style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(uiColor: GiftSkinEngine.uiColor(hex: skinSpec.from)),
                            Color(uiColor: GiftSkinEngine.uiColor(hex: skinSpec.to))
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.78, height: size * 0.78)
                .opacity(0.55)
        }
    }

    private var fallbackArt: some View {
        ZStack {
            RoundedRectangle(cornerRadius: max(8, size * 0.22), style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(uiColor: GiftSkinEngine.uiColor(hex: skinSpec.from)),
                            Color(uiColor: GiftSkinEngine.uiColor(hex: skinSpec.to))
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle()
                .fill(Color.white.opacity(0.16))
                .frame(width: size * 0.50, height: size * 0.50)
            Image(systemName: "gift.fill")
                .font(.system(size: size * 0.30, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.92))
        }
        .frame(width: size * 0.80, height: size * 0.80)
        .overlay {
            RoundedRectangle(cornerRadius: max(8, size * 0.22), style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.9)
        }
        .shadow(color: Color.black.opacity(0.30), radius: size * 0.08, x: 0, y: size * 0.04)
    }

    // MARK: Загрузка

    private func load() async {
        let key = loadKey
        let gid = giftId
        let mdl = model
        let skin = skinSpec.id
        let backdropRaw = backdropId
        let wantsBackdrop = showBackdrop
        let pixelBase = size
        let backdropKey: String = {
            guard let raw = backdropRaw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return "classic" }
            return GiftSkinEngine.backdrop(raw).id
        }()

        let rendered: (UIImage?, UIImage?) = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let art = GiftSkinEngine.image(giftId: gid, model: mdl, skinId: skin, backdropId: backdropRaw, size: pixelBase)
                let background: UIImage? = wantsBackdrop ? GiftSkinEngine.backdropImage(backdropKey, size: pixelBase) : nil
                continuation.resume(returning: (art, background))
            }
        }
        guard !Task.isCancelled else { return }

        Task { @MainActor in
            guard loadKey == key else { return }
            art = rendered.0
            artAttempted = true
            loadedKey = key
            if showBackdrop {
                backgroundArt = rendered.1
            }
        }
    }
}

// MARK: - SwiftUI: фон-подложка с узором (для хиро-карточки и других экранов)

struct GiftSkinBackdropView: View {
    let backdropId: String

    @State private var image: UIImage? = nil

    private var spec: GiftBackdropSpec { GiftSkinEngine.backdrop(backdropId) }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(uiColor: GiftSkinEngine.uiColor(hex: spec.from)),
                    Color(uiColor: GiftSkinEngine.uiColor(hex: spec.to))
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            LinearGradient(
                colors: [Color.black.opacity(0.10), Color.black.opacity(0.24), Color.black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .clipped()
        .task(id: spec.id) {
            await load()
        }
    }

    private func load() async {
        let id = spec.id
        let rendered: UIImage = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: GiftSkinEngine.backdropImage(id, size: 320))
            }
        }
        guard !Task.isCancelled else { return }
        Task { @MainActor in
            guard spec.id == id else { return }
            image = rendered
        }
    }
}
