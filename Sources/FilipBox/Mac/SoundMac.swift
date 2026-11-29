import AVFoundation

final class SoundFX: SoundOutput {
    static let shared = SoundFX()

    private let sr = 44100.0
    private let synth = SfxSynth()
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
            let data = synth.synth(s)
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

    func play(_ s: Sfx, gain: Float) {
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
}
