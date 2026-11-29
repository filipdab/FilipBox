import Foundation

/// Głos systemowy: na macOS AVSpeechSynthesizer, na Linuksie spd-say / espeak-ng.
protocol Speaker: AnyObject {
    /// Czy na tym komputerze jest dostępny syntezator mowy.
    var available: Bool { get }
    var isSpeaking: Bool { get }
    /// rate: 0,5–2 (1 = normalnie), volume: 0–1.
    func speak(_ text: String, rate: Double, volume: Double)
    func stop()
}

struct NarratorSettings: Codable, Equatable {
    var on = false
    var kinds: Set<Narr> = Set(Narr.allCases)
    var rate = 1.0
    var volume = 0.9
}

/// Narrator: kolejka komunikatów ze świata, najwyżej jeden naraz, stare i nadmiarowe są pomijane.
final class Narrator {
    let speaker: Speaker?
    private(set) var settings: NarratorSettings
    private var queue: [(kind: Narr, text: String, at: Double)] = []
    private var lastEnd = 0.0
    private static let key = "narrator"

    init(speaker: Speaker?) {
        self.speaker = speaker
        if let d = UserDefaults.standard.data(forKey: Narrator.key),
           let s = try? JSONDecoder().decode(NarratorSettings.self, from: d) { settings = s } else { settings = NarratorSettings() }
    }

    var available: Bool { speaker?.available ?? false }

    func update(_ change: (inout NarratorSettings) -> Void) {
        change(&settings)
        settings.rate = max(0.5, min(2, settings.rate))
        settings.volume = max(0.1, min(1, settings.volume))
        if let d = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(d, forKey: Narrator.key) }
        if !settings.on { queue.removeAll(); speaker?.stop() }
    }

    /// Nowe wiadomości ze świata. Przy dużej prędkości czasu mówi tylko o wojnach, królestwach i postaci.
    func push(_ items: [(Narr, String)], speed: Int) {
        guard settings.on, available else { return }
        let now = ProcessInfo.processInfo.systemUptime
        for (k, t) in items where settings.kinds.contains(k) {
            if speed >= 100 && k == .disasters { continue }
            if queue.contains(where: { $0.text == t }) { continue }
            queue.append((k, t, now))
        }
        if queue.count > 3 { queue.removeFirst(queue.count - 3) }     // zostają najświeższe
    }

    /// Wywoływane co klatkę: gdy głos milczy, mówi następny komunikat.
    func tick() {
        guard settings.on, let sp = speaker, sp.available else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if sp.isSpeaking { lastEnd = now; return }
        queue.removeAll { now - $0.at > 15 }                           // nieaktualne
        guard now - lastEnd > 0.4, !queue.isEmpty else { return }
        let item = queue.removeFirst()
        sp.speak(item.text, rate: settings.rate, volume: settings.volume)
        lastEnd = now
    }

    /// Przykładowe zdanie (przycisk „Sprawdź głos”).
    func test() {
        guard let sp = speaker, sp.available else { return }
        sp.stop()
        sp.speak("Królestwo Velania, czerwone, wypowiedziało wojnę królestwu Draor, niebieskiemu.", rate: settings.rate, volume: settings.volume)
    }
}
