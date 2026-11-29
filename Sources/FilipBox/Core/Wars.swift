import Foundation

/// Wojna między dwoma królestwami: kto ją wypowiedział (a), komu (d), od kiedy i ilu poległo.
struct War: Codable, Equatable {
    var a: Int, d: Int
    var since: Int
    var lossA = 0, lossD = 0

    func involves(_ x: Int) -> Bool { a == x || d == x }
    func pair(_ x: Int, _ y: Int) -> Bool { (a == x && d == y) || (a == y && d == x) }
}

/// Rodzaje wiadomości narratora (włączane osobno w ustawieniach).
enum Narr: Int, CaseIterable, Codable {
    case wars, kingdoms, disasters, hero

    var label: String { ["Wojny i pokój", "Nowe i upadłe królestwa", "Katastrofy i bomby", "Twoja postać"][rawValue] }
}

/// Polskie nazwy kolorów królestw: rodzaj nijaki, mianownik i celownik („czerwone”, „czerwonemu”).
private let colorNames: [UInt32: (String, String)] = [
    0xE53935: ("czerwone", "czerwonemu"), 0x1E88E5: ("niebieskie", "niebieskiemu"), 0xFDD835: ("żółte", "żółtemu"),
    0x8E24AA: ("fioletowe", "fioletowemu"), 0xFB8C00: ("pomarańczowe", "pomarańczowemu"), 0x00ACC1: ("turkusowe", "turkusowemu"),
    0xD81B60: ("różowe", "różowemu"), 0x7CB342: ("zielone", "zielonemu"), 0x5E35B1: ("granatowe", "granatowemu"),
    0xF4511E: ("ceglaste", "ceglastemu"), 0x00897B: ("morskie", "morskiemu"), 0xC0CA33: ("oliwkowe", "oliwkowemu"),
]

extension World {
    /// Nazwa koloru królestwa: (mianownik, celownik). Królestwa od 13. mają jaśniejsze odcienie.
    func colorName(_ civ: Civ) -> (String, String) {
        let base = civPalette[civ.id % civPalette.count]
        let n = colorNames[base] ?? ("kolorowe", "kolorowemu")
        return civ.id >= civPalette.count ? ("jasno" + n.0, "jasno" + n.1) : n
    }

    /// „Velania (czerwone)”.
    func civLabel(_ civ: Civ) -> String { "\(civ.name) (\(colorName(civ).0))" }

    func warIndex(_ x: Int, _ y: Int) -> Int? { wars.firstIndex { $0.pair(x, y) } }

    func atWar(_ x: Int, _ y: Int) -> Bool { x != y && x >= 0 && y >= 0 && warIndex(x, y) != nil }

    func startWar(_ a: Civ, _ d: Civ) {
        a.enemies.insert(d.id)
        d.enemies.insert(a.id)
        if warIndex(a.id, d.id) == nil { wars.append(War(a: a.id, d: d.id, since: tick)) }
        let (an, _) = colorName(a), (_, dd) = colorName(d)
        sfx(.war)
        log("⚔️ \(civLabel(a)) wypowiada wojnę królestwu \(d.name) (\(dd))!")
        narrate(.wars, "Królestwo \(a.name), \(an), wypowiedziało wojnę królestwu \(d.name), \(dd).")
    }

    func endWar(_ x: Int, _ y: Int, announce: Bool) {
        civs[x].enemies.remove(y)
        civs[y].enemies.remove(x)
        wars.removeAll { $0.pair(x, y) }
        guard announce else { return }
        sfx(.peace)
        log("🕊 Pokój między \(civLabel(civs[x])) a \(civLabel(civs[y]))")
        narrate(.wars, "Królestwa \(civs[x].name) i \(civs[y].name) zawarły pokój.")
    }

    /// Zabity w walce: liczy straty stron wojny.
    func countLoss(victim: Creature, killer: Creature?) {
        guard let k = killer, victim.civ >= 0, k.civ >= 0, let w = warIndex(victim.civ, k.civ) else { return }
        if wars[w].a == victim.civ { wars[w].lossA += 1 } else { wars[w].lossD += 1 }
    }

    /// Stolica królestwa: pierwsza żyjąca osada.
    func capital(_ civ: Int) -> Village? { villages.first { $0.alive && $0.civ == civ } }

    /// Osada obrońcy najbliższa stolicy napastnika — tam jest front.
    func frontTarget(_ w: War) -> (Village, Village)? {
        guard let ca = capital(w.a) else { return nil }
        var best: Village? = nil, bd = Int.max
        for v in villages where v.alive && v.civ == w.d {
            let d = (v.x - ca.x) * (v.x - ca.x) + (v.y - ca.y) * (v.y - ca.y)
            if d < bd { bd = d; best = v }
        }
        guard let b = best else { return nil }
        var from = ca, fd = Int.max
        for v in villages where v.alive && v.civ == w.a {
            let d = (v.x - b.x) * (v.x - b.x) + (v.y - b.y) * (v.y - b.y)
            if d < fd { fd = d; from = v }
        }
        return (from, b)
    }

    func narrate(_ kind: Narr, _ text: String) {
        if narration.count < 12 { narration.append((kind, text)) }
    }
}
