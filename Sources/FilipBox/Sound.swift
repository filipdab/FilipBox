import AVFoundation

/// Efekty dźwiękowe gry. Wszystkie są syntezowane w kodzie przy starcie (szum, fale, obwiednie),
/// bez żadnych plików audio.
enum Sfx: Int, CaseIterable {
    case click, paint, water, lava, spawn, fire, lightning, meteor, boom, nuke, rumble, plague, bless, smite
    case whistle, civFounded, settlement, war, peace, collapse, ruin, hit
    case chop, crash, drink, arrow, save

    /// Najkrótszy odstęp między dwoma odtworzeniami (s), żeby przy szybkim czasie nie było kakofonii.
    var minInterval: Double {
        switch self {
        case .click: return 0.03
        case .paint, .water, .lava: return 0.11
        case .spawn: return 0.09
        case .fire: return 0.2
        case .boom: return 0.07
        case .hit, .chop, .arrow: return 0.08
        case .whistle: return 0.05
        case .settlement, .ruin: return 0.5
        case .civFounded, .peace: return 0.8
        case .war, .collapse: return 1.0
        case .nuke: return 0.4
        default: return 0.15
        }
    }

    /// Głośność względna.
    var gain: Float {
        switch self {
        case .click: return 0.35
        case .paint: return 0.3
        case .water, .lava: return 0.4
        case .settlement, .ruin, .peace: return 0.45
        default: return 0.7
        }
    }
}

final class SoundFX {
    static let shared = SoundFX()

    private let sr = 44100.0
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var buffers: [Sfx: AVAudioPCMBuffer] = [:]
    private var lastPlayed: [Sfx: Double] = [:]
    private var ok = false

    var muted = false
    /// Głośność ogólna 0…1.
    var volume: Float = 0.7 { didSet { engine.mainMixerNode.outputVolume = volume } }

    private init() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else { return }
        for s in Sfx.allCases {
            let data = synth(s)
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.count)) else { continue }
            buf.frameLength = AVAudioFrameCount(data.count)
            let ch = buf.floatChannelData![0]
            for i in 0..<data.count { ch[i] = data[i] }
            buffers[s] = buf
        }
        for _ in 0..<12 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = volume
        do {
            try engine.start()
            ok = true
        } catch {
            ok = false   // brak urządzenia audio – gra działa bez dźwięku
        }
    }

    func play(_ s: Sfx, gain: Float = 1) {
        guard ok, !muted, let buf = buffers[s] else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastPlayed[s], now - last < s.minInterval { return }
        lastPlayed[s] = now
        if !engine.isRunning { try? engine.start() }
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.stop()
        p.volume = min(1, s.gain * gain)
        p.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        p.play()
    }

    // MARK: Synteza

    private struct Noise {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        mutating func next() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float(Int64(bitPattern: state >> 11) & 0xFFFFF) / Float(0x7FFFF) - 1
        }
    }

    private func n(_ seconds: Double) -> Int { Int(seconds * sr) }

    /// Ton o zmiennej częstotliwości (przemiatanie), z wybranym kształtem fali.
    private func sweep(_ dur: Double, _ f0: Double, _ f1: Double, wave: Int = 0, attack: Double = 0.005,
                       decay: Double = 6, vibrato: Double = 0) -> [Float] {
        let count = n(dur)
        var out = [Float](repeating: 0, count: count)
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / sr, k = t / dur
            var f = f0 * pow(f1 / f0, k)
            if vibrato > 0 { f *= 1 + 0.012 * sin(2 * .pi * vibrato * t) }
            phase += f / sr
            let ph = phase - floor(phase)
            var v: Double
            switch wave {
            case 1: v = ph < 0.5 ? 1 : -1                       // prostokąt
            case 2: v = 2 * ph - 1                               // piła
            case 3: v = 1 - 4 * abs(ph - 0.5)                    // trójkąt
            default: v = sin(2 * .pi * ph)                       // sinus
            }
            let env = min(1, t / attack) * exp(-decay * k)
            out[i] = Float(v * env)
        }
        return out
    }

    /// Szum przepuszczony przez filtr dolnoprzepustowy (cutoff 0…1, mniejszy = głuchszy).
    private func noise(_ dur: Double, cutoff: Float, decay: Double, attack: Double = 0.003, seed: UInt64 = 1) -> [Float] {
        var g = Noise(state: seed &* 0x2545F4914F6CDD1D)
        let count = n(dur)
        var out = [Float](repeating: 0, count: count)
        var lp: Float = 0, lp2: Float = 0
        for i in 0..<count {
            let t = Double(i) / sr, k = t / dur
            lp += cutoff * (g.next() - lp)
            lp2 += cutoff * (lp - lp2)
            let env = min(1, t / attack) * exp(-decay * k)
            out[i] = lp2 * Float(env)
        }
        return normalized(out, 1)
    }

    private func mix(_ parts: [([Float], Float, Double)]) -> [Float] {
        let len = parts.map { $0.0.count + n($0.2) }.max() ?? 0
        var out = [Float](repeating: 0, count: len)
        for (p, g, delay) in parts {
            let off = n(delay)
            for i in 0..<p.count { out[off + i] += p[i] * g }
        }
        return out
    }

    private func normalized(_ x: [Float], _ peak: Float) -> [Float] {
        let m = x.reduce(0) { max($0, abs($1)) }
        guard m > 0 else { return x }
        return x.map { $0 / m * peak }
    }

    /// Nuty: (częstotliwość, początek, długość).
    private func melody(_ notes: [(Double, Double, Double)], wave: Int, decay: Double = 3, vibrato: Double = 0) -> [Float] {
        mix(notes.map { (sweep($0.2, $0.0, $0.0, wave: wave, attack: 0.01, decay: decay, vibrato: vibrato), 0.5, $0.1) })
    }

    private func synth(_ s: Sfx) -> [Float] {
        var out: [Float]
        switch s {
        case .click:
            out = sweep(0.03, 1500, 900, wave: 1, attack: 0.001, decay: 9)
        case .paint:
            out = noise(0.09, cutoff: 0.08, decay: 5, attack: 0.02, seed: 3)
        case .water:
            out = mix([(noise(0.14, cutoff: 0.05, decay: 4, attack: 0.02, seed: 4), 0.5, 0),
                       (sweep(0.07, 350, 900, attack: 0.005, decay: 3), 0.5, 0.02),
                       (sweep(0.05, 500, 1100, attack: 0.005, decay: 3), 0.35, 0.08)])
        case .lava:
            out = mix([(noise(0.2, cutoff: 0.03, decay: 3, attack: 0.02, seed: 5), 0.6, 0),
                       (sweep(0.09, 120, 260, attack: 0.005, decay: 4), 0.5, 0.03),
                       (sweep(0.08, 160, 300, attack: 0.005, decay: 4), 0.4, 0.11)])
        case .spawn:
            out = mix([(sweep(0.08, 900, 1700, wave: 3, attack: 0.004, decay: 3), 0.6, 0),
                       (sweep(0.07, 1200, 2100, wave: 3, attack: 0.004, decay: 3), 0.45, 0.07)])
        case .fire:
            var parts: [([Float], Float, Double)] = [(noise(0.4, cutoff: 0.12, decay: 3, attack: 0.03, seed: 6), 0.35, 0)]
            var g = Noise(state: 77)
            for k in 0..<9 {
                let d = 0.02 + Double(k) * 0.04 + Double(abs(g.next())) * 0.02
                parts.append((noise(0.012, cutoff: 0.6, decay: 8, attack: 0.0005, seed: UInt64(20 + k)), 0.5 + abs(g.next()) * 0.4, d))
            }
            out = mix(parts)
        case .lightning:
            out = mix([(noise(0.12, cutoff: 0.9, decay: 10, attack: 0.0005, seed: 7), 0.9, 0),
                       (noise(1.1, cutoff: 0.02, decay: 3, attack: 0.05, seed: 8), 1.0, 0.04),
                       (sweep(0.9, 70, 40, attack: 0.05, decay: 3), 0.4, 0.05)])
        case .meteor:
            out = mix([(noise(0.4, cutoff: 0.15, decay: 0.5, attack: 0.3, seed: 9), 0.4, 0),
                       (noise(0.9, cutoff: 0.04, decay: 4, attack: 0.002, seed: 10), 1.0, 0.38),
                       (sweep(0.8, 80, 35, attack: 0.002, decay: 4), 0.6, 0.38)])
        case .boom:
            out = mix([(noise(0.05, cutoff: 0.7, decay: 6, attack: 0.0005, seed: 11), 0.5, 0),
                       (noise(0.8, cutoff: 0.035, decay: 5, attack: 0.002, seed: 12), 1.0, 0),
                       (sweep(0.6, 90, 38, attack: 0.002, decay: 5), 0.7, 0)])
        case .nuke:
            out = mix([(noise(0.15, cutoff: 0.8, decay: 5, attack: 0.0005, seed: 13), 0.6, 0),
                       (noise(3.0, cutoff: 0.015, decay: 2.2, attack: 0.04, seed: 14), 1.0, 0),
                       (sweep(2.6, 55, 22, attack: 0.03, decay: 2.5), 0.9, 0),
                       (noise(2.0, cutoff: 0.05, decay: 3, attack: 0.4, seed: 15), 0.35, 0.3)])
        case .rumble:
            var x = mix([(noise(1.7, cutoff: 0.012, decay: 2, attack: 0.25, seed: 16), 1.0, 0),
                         (sweep(1.6, 38, 30, attack: 0.2, decay: 2), 0.6, 0)])
            for i in 0..<x.count { x[i] *= Float(0.65 + 0.35 * sin(2 * .pi * 7 * Double(i) / sr)) }
            out = x
        case .plague:
            out = mix([(sweep(0.7, 220, 150, wave: 1, attack: 0.05, decay: 3), 0.25, 0),
                       (sweep(0.7, 233, 158, wave: 1, attack: 0.05, decay: 3), 0.25, 0),
                       (noise(0.6, cutoff: 0.06, decay: 3, attack: 0.1, seed: 17), 0.25, 0)])
        case .bless:
            out = mix([(sweep(0.6, 1047, 1047, attack: 0.003, decay: 5), 0.4, 0),
                       (sweep(0.6, 1319, 1319, attack: 0.003, decay: 5), 0.4, 0.08),
                       (sweep(0.6, 1568, 1568, attack: 0.003, decay: 5), 0.4, 0.16),
                       (sweep(0.8, 2093, 2093, attack: 0.003, decay: 5), 0.4, 0.24),
                       (sweep(0.8, 3136, 3136, attack: 0.003, decay: 6), 0.15, 0.24)])
        case .smite:
            out = mix([(sweep(0.55, 700, 70, wave: 2, attack: 0.003, decay: 4), 0.5, 0),
                       (noise(0.5, cutoff: 0.2, decay: 5, attack: 0.002, seed: 18), 0.5, 0)])
        case .whistle:
            out = sweep(0.45, 1900, 650, attack: 0.05, decay: 1)
        case .civFounded:
            out = melody([(392, 0, 0.14), (523, 0.12, 0.14), (659, 0.24, 0.14), (784, 0.36, 0.45)], wave: 1, decay: 2.5)
        case .settlement:
            out = melody([(523, 0, 0.12), (784, 0.1, 0.25)], wave: 3, decay: 3)
        case .war:
            out = mix([(sweep(0.5, 147, 147, wave: 2, attack: 0.06, decay: 1.2, vibrato: 5), 0.5, 0),
                       (sweep(0.8, 220, 220, wave: 2, attack: 0.06, decay: 1.5, vibrato: 5), 0.5, 0.45),
                       (sweep(0.8, 110, 110, wave: 2, attack: 0.06, decay: 1.5, vibrato: 5), 0.3, 0.45)])
            out = lowpass(out, 0.08)
        case .peace:
            out = melody([(659, 0, 0.5), (988, 0.15, 0.6)], wave: 0, decay: 3.5)
        case .collapse:
            out = melody([(392, 0, 0.35), (311, 0.3, 0.35), (262, 0.6, 0.35), (196, 0.9, 0.9)], wave: 3, decay: 2)
        case .ruin:
            out = mix([(noise(0.3, cutoff: 0.06, decay: 5, attack: 0.002, seed: 19), 0.6, 0),
                       (sweep(0.3, 200, 90, wave: 3, attack: 0.002, decay: 4), 0.4, 0)])
        case .hit:
            out = mix([(noise(0.05, cutoff: 0.4, decay: 7, attack: 0.0005, seed: 21), 0.6, 0),
                       (sweep(0.08, 220, 110, attack: 0.001, decay: 6), 0.6, 0)])
        case .chop:
            out = mix([(noise(0.06, cutoff: 0.25, decay: 8, attack: 0.0005, seed: 22), 0.6, 0),
                       (sweep(0.12, 180, 140, wave: 3, attack: 0.001, decay: 7), 0.6, 0)])
        case .crash:
            out = mix([(noise(0.7, cutoff: 0.05, decay: 4, attack: 0.002, seed: 23), 1.0, 0),
                       (noise(0.08, cutoff: 0.5, decay: 6, attack: 0.0005, seed: 24), 0.5, 0.12),
                       (noise(0.08, cutoff: 0.5, decay: 6, attack: 0.0005, seed: 25), 0.4, 0.27),
                       (sweep(0.5, 110, 50, attack: 0.002, decay: 4), 0.5, 0)])
        case .drink:
            out = mix([(sweep(0.09, 300, 700, attack: 0.005, decay: 3), 0.5, 0),
                       (sweep(0.09, 350, 800, attack: 0.005, decay: 3), 0.5, 0.11),
                       (sweep(0.4, 1319, 1319, attack: 0.003, decay: 5), 0.3, 0.24),
                       (sweep(0.4, 1760, 1760, attack: 0.003, decay: 5), 0.3, 0.3)])
        case .arrow:
            out = mix([(sweep(0.12, 520, 300, wave: 3, attack: 0.001, decay: 6), 0.5, 0),
                       (noise(0.18, cutoff: 0.3, decay: 5, attack: 0.02, seed: 26), 0.3, 0.02)])
        case .save:
            out = melody([(659, 0, 0.1), (988, 0.08, 0.2)], wave: 3, decay: 4)
        }
        // Krótkie wyciszenie na końcu, żeby nie trzaskało.
        let fade = min(out.count, n(0.01))
        for k in 0..<fade { out[out.count - 1 - k] *= Float(k) / Float(fade) }
        return normalized(out, 0.9)
    }

    private func lowpass(_ x: [Float], _ a: Float) -> [Float] {
        var y = x, s: Float = 0
        for i in 0..<x.count { s += a * (x[i] - s); y[i] = s }
        return y
    }
}
