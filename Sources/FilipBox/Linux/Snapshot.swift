import Foundation

/// Zapisuje bufor ekranu jako BMP (24 bity) — do zrzutów ekranu bez dodatkowych bibliotek.
func writeBMP(_ cv: Canvas, to path: String) -> Bool {
    let w = cv.w, h = cv.h
    let rowBytes = (w * 3 + 3) & ~3
    let size = 54 + rowBytes * h
    var d = [UInt8](repeating: 0, count: size)
    func put32(_ o: Int, _ v: Int) { for k in 0..<4 { d[o + k] = UInt8((v >> (8 * k)) & 255) } }
    func put16(_ o: Int, _ v: Int) { d[o] = UInt8(v & 255); d[o + 1] = UInt8((v >> 8) & 255) }
    d[0] = 0x42; d[1] = 0x4D
    put32(2, size); put32(10, 54); put32(14, 40); put32(18, w); put32(22, h); put16(26, 1); put16(28, 24); put32(34, rowBytes * h)
    for y in 0..<h {
        let row = 54 + (h - 1 - y) * rowBytes
        for x in 0..<w {
            let c = cv.px[y * w + x]
            d[row + x * 3] = UInt8(c & 255); d[row + x * 3 + 1] = UInt8((c >> 8) & 255); d[row + x * 3 + 2] = UInt8((c >> 16) & 255)
        }
    }
    return FileManager.default.createFile(atPath: path, contents: Data(d))
}

/// Zrzut ekranu gry bez okna (np. do sprawdzenia wyglądu): --snapshot plik.bmp [szer wys] [--hero] [--wars]
func linuxSnapshot(_ args: [String]) -> Int32 {
    guard let k = args.firstIndex(of: "--snapshot"), k + 1 < args.count else { return 1 }
    let g = LinuxGame()
    g.sound.muted = true
    let wd = k + 3 < args.count ? Int(args[k + 2]) ?? 1400 : 1400, ht = k + 3 < args.count ? Int(args[k + 3]) ?? 940 : 940
    g.cv.resize(wd, ht)
    let w = g.world
    var placed = 0
    for race in [Tool.human, .elf, .dwarf, .orc, .sheep, .wolf] {
        for _ in 0..<400 where placed < 4 {
            let x = w.rng.i(w.W), y = w.rng.i(w.H)
            if w.terrain[w.idx(x, y)] == .grass { for _ in 0..<3 { w.apply(race, x, y, 2, first: true) }; placed += 1 }
        }
        placed = 0
    }
    for _ in 0..<1500 { w.step() }
    if args.contains("--wars") {
        let alive = w.civs.filter { $0.alive }
        if alive.count >= 2 && !w.atWar(alive[0].id, alive[1].id) { w.startWar(alive[0], alive[1]) }
        for _ in 0..<200 { w.step() }
        g.showNarrator = true
    }
    if args.contains("--hero"), let h = w.creatures.first(where: { $0.race == .human && $0.alive }) {
        w.takeControl(h)
        h.weapon = .axe; h.armor = .chain; h.shield = true; h.potions = 2
        g.zoom = 4
        g.cam = (h.x * Double(Renderer.T), h.y * Double(Renderer.T))
    }
    g.draw()          // pierwszy przebieg ustala obszary interfejsu
    g.tick()
    g.draw()
    return writeBMP(g.cv, to: args[k + 1]) ? 0 : 1
}
