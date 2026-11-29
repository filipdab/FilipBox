import AVFoundation

/// Narrator na macOS: wbudowany syntezator mowy, polski głos (np. Zosia), gdy jest zainstalowany.
final class MacSpeaker: NSObject, Speaker {
    private let synth = AVSpeechSynthesizer()
    private let voice = AVSpeechSynthesisVoice(language: "pl-PL")

    var available: Bool { true }
    var isSpeaking: Bool { synth.isSpeaking }
    var hasPolishVoice: Bool { voice != nil }

    func speak(_ text: String, rate: Double, volume: Double) {
        let u = AVSpeechUtterance(string: text)
        u.voice = voice ?? AVSpeechSynthesisVoice(language: nil)
        let base = Double(AVSpeechUtteranceDefaultSpeechRate)
        u.rate = Float(max(Double(AVSpeechUtteranceMinimumSpeechRate), min(Double(AVSpeechUtteranceMaximumSpeechRate), base * rate)))
        u.volume = Float(volume)
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}
