import Foundation

/// Test zapisu, wczytania i akcji postaci (bez okna). Zwraca kod wyjścia: 0 = wszystko OK.
func runSelfTest() -> Int32 {
    let w = World(width: 96, height: 64, seed: 42)
    for _ in 0..<400 {
        let x = w.rng.i(w.W), y = w.rng.i(w.H)
        if w.terrain[w.idx(x, y)] == .grass { for r in [Tool.human, .orc] { w.apply(r, x, y, 2, first: true) } }
    }
    for _ in 0..<1200 { w.step() }
    guard let hero = w.creatures.first(where: { !$0.race.isAnimal && $0.alive }) else { print("BŁĄD: brak ludzi"); return 1 }
    w.takeControl(hero)
    hero.name = "Testowy Bohater"; hero.strength = 17; hero.agility = 3; hero.toughness = 12
    hero.weapon = .hammer; hero.armor = .plate; hero.shield = true; hero.potions = 4; hero.wood = 9; hero.stone = 2; hero.immortal = true
    // Burzenie: postaw ludzika przy budynku, jeśli jakiś jest.
    var demolished = "brak budynków"
    if let b = (0..<(w.W * w.H)).first(where: { w.building[$0] != .none }) {
        hero.x = Double(b % w.W) + 0.5; hero.y = Double(b / w.W) + 0.5
        for _ in 0..<12 { hero.cd = 0; w.heroWork(hero) }
        demolished = w.building[b] == .none ? "zburzony" : "NIE zburzony"
    }
    // Lewy przycisk: kopanie terenu i cios w istotę pod kursorem.
    var clickTest: [String] = []
    let gx = min(w.W - 2, Int(hero.x) + 1), gy = Int(hero.y)
    let gi = w.idx(gx, gy)
    w.building[gi] = .none; w.terrain[gi] = .hills
    hero.cd = 0; w.rebuildGrid(); w.heroClick(hero, Double(gx) + 0.5, Double(gy) + 0.5)   // młot + duża siła: 1 uderzenie = 1 poziom
    clickTest.append(w.terrain[gi] == .grass ? "kopanie OK (piasek \(hero.sand))" : "kopanie BŁĄD (\(w.terrain[gi]))")
    w.terrain[w.idx(Int(hero.x), Int(hero.y))] = .grass
    if let sheep = w.spawn(.sheep, hero.x + 0.8, hero.y) {
        let before = sheep.hp
        hero.cd = 0; w.rebuildGrid()
        w.heroClick(hero, sheep.x, sheep.y)
        clickTest.append(sheep.hp < before || !sheep.alive ? "cios OK" : "cios BŁĄD")
        let farMsg = w.heroClick(hero, hero.x + 30 < Double(w.W) ? hero.x + 30 : hero.x - 30, hero.y)
        clickTest.append(farMsg != nil || hero.cd > 0 ? "za daleko OK" : "za daleko BŁĄD")
    }
    print("Akcje myszą: " + clickTest.joined(separator: ", "))
    if clickTest.contains(where: { $0.contains("BŁĄD") }) { print("BŁĄD: akcje myszą"); return 1 }
    // Wojny: napastnik, narrator z kolorami.
    let alive = w.civs.filter { $0.alive }
    guard alive.count >= 2 else { print("BŁĄD: za mało królestw do testu wojny"); return 1 }
    let (ca, cd) = (alive[0], alive[1])
    if w.atWar(ca.id, cd.id) { w.endWar(ca.id, cd.id, announce: false) }
    w.narration.removeAll()
    w.startWar(ca, cd)
    guard let wi = w.warIndex(ca.id, cd.id), w.wars[wi].a == ca.id, w.wars[wi].d == cd.id else { print("BŁĄD: wojna bez napastnika"); return 1 }
    guard let line = w.narration.last?.1, line.contains(ca.name), line.contains(cd.name), line.contains(w.colorName(cd).1) else {
        print("BŁĄD: narrator — \(w.narration)"); return 1
    }
    print("Narrator: \(line)")
    print("Wojny: \(w.wars.count), np. \(w.civLabel(ca)) → \(w.civLabel(cd))")
    let warsBefore = w.wars
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("filipbox-selftest.filipbox")
    do {
        try w.save(to: url)
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        let l = try World.load(from: url)
        var errs: [String] = []
        if l.terrain != w.terrain { errs.append("teren") }
        if l.building != w.building { errs.append("budynki") }
        if l.owner != w.owner || l.heat != w.heat || l.fire != w.fire { errs.append("mapy") }
        if l.creatures.count != w.creatures.filter({ $0.alive }).count { errs.append("istoty") }
        if l.civs.map({ $0.name }) != w.civs.map({ $0.name }) || l.civs.map({ $0.enemies }) != w.civs.map({ $0.enemies }) { errs.append("królestwa") }
        if l.villages.count != w.villages.count || l.tick != w.tick || l.rng.state != w.rng.state { errs.append("stan") }
        if l.wars != warsBefore && l.wars.map({ [$0.a, $0.d] }) != warsBefore.map({ [$0.a, $0.d] }) { errs.append("wojny") }
        if let h = l.controlled {
            if h.name != hero.name || h.strength != 17 || h.weapon != .hammer || h.armor != .plate || !h.shield
                || h.potions != 4 || h.wood != 9 || !h.immortal || abs(h.x - hero.x) > 1e-9 { errs.append("bohater") }
        } else { errs.append("brak sterowanej postaci") }
        for _ in 0..<200 { l.step() }
        print("Zapis: \(size / 1024) KB, istot: \(l.creatures.count), królestw: \(l.civs.count), budynek: \(demolished)")
        print(errs.isEmpty ? "OK: zapis i wczytanie zgodne" : "BŁĄD: " + errs.joined(separator: ", "))
        try? FileManager.default.removeItem(at: url)
        return errs.isEmpty ? 0 : 1
    } catch {
        print("BŁĄD: \(error.localizedDescription)")
        return 1
    }
}
