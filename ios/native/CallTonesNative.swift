import Foundation
import AVFoundation

/// Гудки и рингтон звонка.
///
/// Звуки генерируются в памяти (без файлов и без системных звуков), чтобы не зависеть от
/// рингтона/беззвучного режима и не подмешивать «SMS-звук» к звонку:
/// - `.ringback` — гудки исходящего вызова («туу… туу…»): 425 Гц, 1 с, пауза 2,2 с;
/// - `.ringtone` — рингтон входящего: три коротких сигнала 880/660 Гц + пауза.
///
/// Играет через `AVAudioPlayer` в категории `.playback` (слышно и при выключенном звонке),
/// с `.mixWithOthers`, чтобы не рушить фоновый keep-alive/медиа. Останавливается перед
/// началом медиа звонка (`CallCenter` вызывает `stop()` в `stopRingLoop`).
@MainActor
final class CallTonePlayer {
    static let shared = CallTonePlayer()

    enum Kind: Hashable {
        case ringback
        case ringtone
    }

    private var player: AVAudioPlayer?
    private var kind: Kind?
    private var cache: [Kind: Data] = [:]

    /// Запускает (или продолжает) нужный тон в цикле. Повторный вызов с тем же тоном ничего не делает.
    func start(_ kind: Kind) {
        if self.kind == kind, let player, player.isPlaying { return }
        stop()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(data: try data(for: kind))
            p.numberOfLoops = -1
            p.volume = 0.9
            p.prepareToPlay()
            p.play()
            player = p
            self.kind = kind
        } catch {
            // Звук не критичен для звонка: если аудиосессия занята/недоступна — просто молчим.
        }
    }

    /// Останавливает тон. Аудиосессию не деактивируем: её перенастроит `CallCenter`/`BackgroundKeepAlive`.
    func stop() {
        player?.stop()
        player = nil
        kind = nil
    }

    // MARK: - Генерация WAV

    private func data(for kind: Kind) throws -> Data {
        if let cached = cache[kind] { return cached }

        // (частота Гц, длительность с); 0 Гц — пауза.
        let notes: [(Double, Double)]
        switch kind {
        case .ringback:
            notes = [(425, 1.0), (0, 2.2)]
        case .ringtone:
            notes = [(880, 0.22), (0, 0.12), (660, 0.22), (0, 0.12), (880, 0.22), (0, 2.0)]
        }

        let sampleRate = 44_100.0
        let fadeFrames = max(1, Int(sampleRate * 0.015))
        let amp: Double = kind == .ringback ? 0.42 : 0.38
        var samples: [Int16] = []

        func appendTone(hz: Double, seconds: Double) {
            let count = Int(sampleRate * seconds)
            if hz <= 0 {
                samples.append(contentsOf: repeatElement(0, count: count))
                return
            }
            for i in 0..<count {
                let t = Double(i) / sampleRate
                var env = 1.0
                if i < fadeFrames { env = Double(i) / Double(fadeFrames) }
                if count - i < fadeFrames { env = min(env, Double(count - i) / Double(fadeFrames)) }
                let value = sin(2 * Double.pi * hz * t) * env * amp
                samples.append(Int16(max(-1, min(1, value)) * Double(Int16.max)))
            }
        }

        for note in notes { appendTone(hz: note.0, seconds: note.1) }

        var wav = Data()
        func put32(_ value: UInt32) {
            var x = value.littleEndian
            withUnsafeBytes(of: &x) { wav.append(contentsOf: $0) }
        }
        func put16(_ value: UInt16) {
            var x = value.littleEndian
            withUnsafeBytes(of: &x) { wav.append(contentsOf: $0) }
        }
        let dataBytes = UInt32(samples.count * 2)
        wav.append(contentsOf: "RIFF".utf8)
        put32(36 + dataBytes)
        wav.append(contentsOf: "WAVE".utf8)
        wav.append(contentsOf: "fmt ".utf8)
        put32(16)
        put16(1) // PCM
        put16(1) // mono
        put32(UInt32(sampleRate))
        put32(UInt32(sampleRate) * 2) // byte rate
        put16(2) // block align
        put16(16) // bits
        wav.append(contentsOf: "data".utf8)
        put32(dataBytes)
        for sample in samples {
            var x = sample.littleEndian
            withUnsafeBytes(of: &x) { wav.append(contentsOf: $0) }
        }

        cache[kind] = wav
        return wav
    }
}
