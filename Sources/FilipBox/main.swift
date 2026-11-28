import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "O grze \(About.gameName)", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Zakończ \(About.gameName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let gameItem = NSMenuItem()
        mainMenu.addItem(gameItem)
        let gameMenu = NSMenu(title: "Świat")
        gameMenu.addItem(withTitle: "Zapisz świat…", action: #selector(saveWorld), keyEquivalent: "s")
        gameMenu.addItem(withTitle: "Wczytaj świat…", action: #selector(loadWorld), keyEquivalent: "o")
        gameItem.submenu = gameMenu
        NSApp.mainMenu = mainMenu
        if let icon = AppIcon.nsImage { NSApp.applicationIconImage = icon }

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 880),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "\(About.gameName) – \(About.website.replacingOccurrences(of: "https://", with: ""))"
        window.minSize = NSSize(width: 900, height: 800)
        let view = GameView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.acceptsMouseMovedEvents = true
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func saveWorld() { (window.contentView as? GameView)?.saveWorld() }
    @objc func loadWorld() { (window.contentView as? GameView)?.loadWorld() }

    @objc func showAbout() {
        (window.contentView as? GameView)?.showAbout()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

// Tryb pomocniczy dla build_app.sh: zapisz ikonę i zakończ.
if let k = CommandLine.arguments.firstIndex(of: "--export-iconset"), k + 1 < CommandLine.arguments.count {
    exit(AppIcon.exportIconset(to: CommandLine.arguments[k + 1]) ? 0 : 1)
}

let app = NSApplication.shared

// Tryb pomocniczy: sprawdzenie zapisu i wczytania świata (wynik w terminalu, kod wyjścia 0 = OK).
if CommandLine.arguments.contains("--selftest") {
    SoundFX.shared.muted = true
    let w = World(width: 96, height: 64, seed: 42)
    for _ in 0..<400 {
        let x = w.rng.i(w.W), y = w.rng.i(w.H)
        if w.terrain[w.idx(x, y)] == .grass { for r in [Tool.human, .orc] { w.apply(r, x, y, 2, first: true) } }
    }
    for _ in 0..<1200 { w.step() }
    guard let hero = w.creatures.first(where: { !$0.race.isAnimal && $0.alive }) else { print("BŁĄD: brak ludzi"); exit(1) }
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
    if clickTest.contains(where: { $0.contains("BŁĄD") }) { print("BŁĄD: akcje myszą"); exit(1) }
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
        if let h = l.controlled {
            if h.name != hero.name || h.strength != 17 || h.weapon != .hammer || h.armor != .plate || !h.shield
                || h.potions != 4 || h.wood != 9 || !h.immortal || abs(h.x - hero.x) > 1e-9 { errs.append("bohater") }
        } else { errs.append("brak sterowanej postaci") }
        for _ in 0..<200 { l.step() }
        print("Zapis: \(size / 1024) KB, istot: \(l.creatures.count), królestw: \(l.civs.count), budynek: \(demolished)")
        print(errs.isEmpty ? "OK: zapis i wczytanie zgodne" : "BŁĄD: " + errs.joined(separator: ", "))
        try? FileManager.default.removeItem(at: url)
        exit(errs.isEmpty ? 0 : 1)
    } catch {
        print("BŁĄD: \(error.localizedDescription)")
        exit(1)
    }
}

// Tryb pomocniczy: zapisz zrzut okna gry (renderowany przez grę) do PNG i zakończ.
if let k = CommandLine.arguments.firstIndex(of: "--snapshot"), k + 1 < CommandLine.arguments.count {
    SoundFX.shared.muted = true
    let a = CommandLine.arguments
    let sw = k + 3 < a.count ? Double(a[k + 2]) ?? 1320 : 1320, sh = k + 3 < a.count ? Double(a[k + 3]) ?? 880 : 880
    let view = GameView(frame: NSRect(x: 0, y: 0, width: sw, height: sh))
    view.timer?.invalidate()
    let w = view.world
    var placed = 0
    for race in [Tool.human, .elf, .dwarf, .orc, .sheep, .wolf] {
        for _ in 0..<400 where placed < 4 {
            let x = Int(w.rng.i(w.W)), y = Int(w.rng.i(w.H))
            if w.terrain[w.idx(x, y)] == .grass { for _ in 0..<3 { w.apply(race, x, y, 2, first: true) }; placed += 1 }
        }
        placed = 0
    }
    for _ in 0..<1500 { w.step() }
    if CommandLine.arguments.contains("--hero"), let h = w.creatures.first(where: { $0.race == .human && $0.alive }) {
        w.takeControl(h)
        h.weapon = .axe; h.armor = .chain; h.shield = true; h.potions = 2; h.strength = 9; h.wood = 6
        view.zoom = 4
        view.cam = CGPoint(x: CGFloat(h.x) * CGFloat(Renderer.T), y: CGFloat(h.y) * CGFloat(Renderer.T))
        view.clampCam()
    }
    view.tick()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
    view.cacheDisplay(in: view.bounds, to: rep)
    let ok = (try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[k + 1]))) != nil
    exit(ok ? 0 : 1)
}

let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
