import SwiftUI
import Foundation

// MARK: - Снег (как в старой версии)

/// Снег как в старой версии Sandi (`webapp/more.js`): белые снежинки плавно падают,
/// слегка колышутся по горизонтали и мерцают. Рисуется в `Canvas` по `TimelineView` с
/// ограничением 30 fps; параметры каждой снежинки детерминированы (сид от индекса),
/// поэтому кадр не зависит от `random` и снежинки не «дёргаются» между перерисовками.
///
/// Слой декоративный: касания не перехватывает и VoiceOver не озвучивает. Если в
/// настройках выключить «Снег в чатах» (`@AppStorage("sandi.snow")`), не рисуется ничего.
/// При `accessibilityReduceMotion` анимация останавливается — рисуется статичная картинка.
struct SnowOverlay: View {
    @AppStorage("sandi.snow") private var snowOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    var body: some View {
        if snowOn {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                Canvas { context, size in
                    SnowOverlay.draw(
                        in: &context,
                        size: size,
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        reduceMotion: reduceMotion
                    )
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // MARK: - Рисование кадра

    /// Рисует один кадр. `time` — секунды от reference date; при Reduce Motion берётся 0,
    /// чтобы снежинки стояли на детерминированных местах.
    private static func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, reduceMotion: Bool) {
        let w = Double(size.width)
        let h = Double(size.height)
        guard w > 1, h > 1 else { return }

        let count = SnowField.count(width: w, height: h)
        let t = reduceMotion ? 0.0 : time
        let span = h + 12.0
        let wrapWidth = w + 16.0

        for index in 0..<count {
            let flake = SnowField.flake(index)

            // Падение сверху вниз с зацикливанием по высоте; старт детерминирован.
            var y = (flake.startY * span + t * flake.speed).truncatingRemainder(dividingBy: span)
            if y < 0 { y += span }
            y -= 6.0

            // Лёгкий постоянный снос + синусоидальное покачивание; по X заворачиваем.
            var x = flake.startX * w + flake.drift * t + sin(t * flake.swaySpeed + flake.phase) * flake.swayAmp
            x = x.truncatingRemainder(dividingBy: wrapWidth)
            if x < 0 { x += wrapWidth }
            x -= 8.0

            // Мерцание: 0.8…1.0 от базовой прозрачности (итог ~0.35…0.85).
            let twinkle = 0.90 + 0.10 * sin(t * 1.35 * flake.swaySpeed + flake.phase)
            let alpha = min(0.85, max(0.0, flake.alpha * twinkle))

            let r = flake.radius
            let rect = CGRect(
                x: CGFloat(x - r),
                y: CGFloat(y - r),
                width: CGFloat(r * 2.0),
                height: CGFloat(r * 2.0)
            )
            context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
        }
    }
}

// MARK: - Детерминированные параметры снежинок

private struct SnowParticle {
    let startX: Double      // 0…1 — доля ширины
    let startY: Double      // 0…1 — доля высоты
    let radius: Double      // 1.5…4.5 pt
    let speed: Double       // 35…70 pt/с
    let drift: Double       // −5…+5 pt/с
    let swaySpeed: Double   // 0.7…1.8 рад/с
    let swayAmp: Double     // 7…15 pt
    let phase: Double       // 0…2π
    let alpha: Double       // 0.44…0.85 (до мерцания)
}

private enum SnowField {
    /// 60–90 снежинок на экран: примерно 4200 pt² на снежинку, но не меньше 60 и не больше 90.
    /// Для iPhone 390×844 это ~78, для iPhone SE — 60, для iPad — 90.
    static func count(width: Double, height: Double) -> Int {
        let byArea = Int(width * height / 4200.0)
        return max(60, min(90, byArea))
    }

    static func flake(_ index: Int) -> SnowParticle {
        SnowParticle(
            startX: rnd(index, 1),
            startY: rnd(index, 2),
            radius: 1.5 + rnd(index, 3) * 3.0,
            speed: 35.0 + rnd(index, 4) * 35.0,
            drift: (rnd(index, 5) - 0.5) * 10.0,
            swaySpeed: 0.7 + rnd(index, 6) * 1.1,
            swayAmp: 7.0 + rnd(index, 7) * 8.0,
            phase: rnd(index, 8) * Double.pi * 2.0,
            alpha: 0.44 + rnd(index, 9) * 0.41
        )
    }

    /// Детерминированный «случай» 0…1: splitmix-подобный хэш от индекса и соли.
    /// Одинаков для всех кадров — не нужен `random`, позиции не мигают.
    private static func rnd(_ index: Int, _ salt: UInt64) -> Double {
        var x = UInt64(truncatingIfNeeded: index) &* 0x9E3779B97F4A7C15
        x = x &+ salt &* 0xBF58476D1CE4E5B9
        x ^= x >> 30
        x = x &* 0xBF58476D1CE4E5B9
        x ^= x >> 27
        x = x &* 0x94D049BB133111EB
        x ^= x >> 31
        return Double(x & 0xFFFFFF) / Double(0xFFFFFF)
    }
}
