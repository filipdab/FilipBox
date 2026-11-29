import Foundation
import CSDL2

// Stałe SDL bywają importowane jako liczby albo jako typy wyliczeniowe (zależnie od wersji SDL);
// te funkcje zamieniają oba przypadki na zwykłe liczby.
@inline(__always) func u32<T: BinaryInteger>(_ v: T) -> UInt32 { UInt32(truncatingIfNeeded: v) }
@inline(__always) func u32<T: RawRepresentable>(_ v: T) -> UInt32 where T.RawValue: BinaryInteger { UInt32(truncatingIfNeeded: v.rawValue) }
@inline(__always) func i32<T: BinaryInteger>(_ v: T) -> Int32 { Int32(truncatingIfNeeded: v) }
@inline(__always) func i32<T: RawRepresentable>(_ v: T) -> Int32 where T.RawValue: BinaryInteger { Int32(truncatingIfNeeded: v.rawValue) }

func sdlError() -> String { String(cString: SDL_GetError()) }

/// Efekty dźwiękowe przez SDL: własny mikser, próbki dokładane do kolejki urządzenia co klatkę.
final class SDLSound: SoundOutput {
    private var dev: SDL_AudioDeviceID = 0
    private var bank: [Sfx: [Float]] = [:]
    private var voices: [(buf: [Float], pos: Int, gain: Float)] = []
    private var lastPlayed: [Sfx: Double] = [:]
    var muted = false
    var volume: Float = 0.7

    init() {
        var want = SDL_AudioSpec()
        want.freq = 44100
        want.format = SDL_AudioFormat(0x8120)       // AUDIO_F32LSB
        want.channels = 1
        want.samples = 1024
        var have = SDL_AudioSpec()
        dev = SDL_OpenAudioDevice(nil, 0, &want, &have, 0)
        guard dev != 0 else { print("Dźwięk wyłączony: \(sdlError())"); return }
        let synth = SfxSynth()
        for s in Sfx.allCases { bank[s] = synth.synth(s) }
        SDL_PauseAudioDevice(dev, 0)
    }

    func play(_ s: Sfx, gain: Float) {
        guard dev != 0, !muted, let buf = bank[s] else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastPlayed[s], now - last < s.minInterval { return }
        lastPlayed[s] = now
        if voices.count >= 12 { voices.removeFirst() }
        voices.append((buf, 0, min(1, s.gain * gain)))
    }

    /// Dokłada zmiksowane próbki tak, żeby w kolejce było ok. 0,08 s dźwięku.
    func pump() {
        guard dev != 0 else { return }
        let target = 3528 * 4                                    // 0,08 s × 44,1 kHz × 4 bajty
        var guardN = 0
        while Int(SDL_GetQueuedAudioSize(dev)) < target && guardN < 8 {
            guardN += 1
            let n = 1024
            var mix = [Float](repeating: 0, count: n)
            if !voices.isEmpty {
                for k in voices.indices {
                    let v = voices[k]
                    let m = min(n, v.buf.count - v.pos)
                    if m > 0 { for i in 0..<m { mix[i] += v.buf[v.pos + i] * v.gain } }
                    voices[k].pos += n
                }
                voices.removeAll { $0.pos >= $0.buf.count }
                let vol = muted ? 0 : volume
                for i in 0..<n { mix[i] = max(-1, min(1, mix[i] * vol)) }
            }
            _ = mix.withUnsafeBytes { SDL_QueueAudio(dev, $0.baseAddress, UInt32($0.count)) }
        }
    }
}

/// Narrator na Linuksie: spd-say (speech-dispatcher) albo espeak-ng / espeak, jeśli są zainstalowane.
final class LinuxSpeaker: Speaker {
    private let tool: (name: String, path: String)?
    private var proc: Process?

    init() {
        let dirs = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin").split(separator: ":").map(String.init)
        var found: (String, String)? = nil
        for name in ["spd-say", "espeak-ng", "espeak"] {
            if let d = dirs.first(where: { FileManager.default.isExecutableFile(atPath: $0 + "/" + name) }) { found = (name, d + "/" + name); break }
        }
        tool = found
    }

    var available: Bool { tool != nil }
    var toolName: String { tool?.name ?? "" }
    var isSpeaking: Bool { proc?.isRunning ?? false }

    func speak(_ text: String, rate: Double, volume: Double) {
        guard let t = tool else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: t.path)
        if t.name == "spd-say" {
            // -w: proces trwa, dopóki mówi (dzięki temu nie nakładają się komunikaty)
            p.arguments = ["-w", "-l", "pl", "-r", String(Int((rate - 1) * 60)), "-i", String(Int(volume * 200 - 100)), text]
        } else {
            p.arguments = ["-v", "pl", "-s", String(Int(160 * rate)), "-a", String(Int(volume * 150)), text]
        }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); proc = p } catch { proc = nil }
    }

    func stop() { if let p = proc, p.isRunning { p.terminate() }; proc = nil }
}
