import AppKit
import UniformTypeIdentifiers

extension GameView {
    // MARK: Panel postaci (gdy sterujesz ludzikiem)

    func drawHeroPanel(_ c: Creature, x: CGFloat, top: CGFloat) {
        let w: CGFloat = 316, pad: CGFloat = 10
        let rows: [CGFloat] = [26, 22, 18, 24, 20, 18, 24, 24, 18, 24, 24, 18, 24, 18, 26, 18, 24, 24, 30]
        let h = rows.reduce(0, +) + pad * 2
        let panel = NSRect(x: x, y: top - h, width: w, height: h)
        heroPanelRect = panel
        NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.11, alpha: 0.88).setFill()
        NSBezierPath(roundedRect: panel, xRadius: 8, yRadius: 8).fill()
        NSColor(calibratedRed: 1, green: 0.82, blue: 0.2, alpha: 0.6).setStroke()
        let border = NSBezierPath(roundedRect: panel.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 1
        border.stroke()

        let L = x + pad, inner = w - 2 * pad
        var y = top - pad
        let gray = NSColor(calibratedWhite: 0.6, alpha: 1), light = NSColor(calibratedWhite: 0.85, alpha: 1)
        func header(_ s: String) { y -= 18; text(s, L, y + 2, size: 10, bold: true, color: gray) }

        // Imię, rasa, królestwo
        y -= 26
        var who = "🎮 \(c.name.isEmpty ? c.race.name : c.name) · \(c.race.name)"
        if c.civ >= 0 && c.civ < world.civs.count { who += " · \(world.civs[c.civ].name)" }
        text(who, L, y + 5, size: 13, bold: true)
        button("✎ Imię", NSRect(x: L + inner - 56, y: y + 3, width: 56, height: 20), .renameHero)

        // Zdrowie
        y -= 22
        let maxHp = c.maxHp, k = CGFloat(max(0, min(1, c.hp / maxHp)))
        let bar = NSRect(x: L, y: y + 6, width: inner - 130, height: 10)
        NSColor(calibratedWhite: 0.25, alpha: 1).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
        NSColor(calibratedRed: 0.85 - 0.6 * k, green: 0.25 + 0.55 * k, blue: 0.25, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: bar.minX, y: bar.minY, width: bar.width * k, height: bar.height), xRadius: 3, yRadius: 3).fill()
        text("❤️ \(Int(max(0, c.hp).rounded()))/\(Int(maxHp.rounded()))", bar.maxX + 6, y + 3, size: 11, color: light)
        button("Ulecz", NSRect(x: L + inner - 52, y: y + 2, width: 52, height: 18), .healHero)

        // Cechy
        header("CECHY (1–20) · wiek \(Int(c.age) / TICKS_PER_YEAR) lat")
        button(c.immortal ? "♾ Nieśmiertelny ✓" : "♾ Nieśmiertelny", NSRect(x: L + inner - 112, y: y, width: 112, height: 17),
               selected: c.immortal, .toggleImmortal)
        y -= 24
        let colW = inner / 3
        for (n, (name, v)) in [("Siła", c.strength), ("Zręcz.", c.agility), ("Wytrz.", c.toughness)].enumerated() {
            let cx = L + CGFloat(n) * colW
            text("\(name) \(v)", cx, y + 5, size: 11)
            button("−", NSRect(x: cx + colW - 42, y: y + 3, width: 18, height: 18), .stat(n, -1))
            button("+", NSRect(x: cx + colW - 22, y: y + 3, width: 18, height: 18), .stat(n, 1))
        }
        y -= 20
        let def = Int((c.defense * 100).rounded())
        text("⚔️ Atak \(Int(c.attackPower.rounded()))   🛡 Obrona \(def)%   👟 Szybkość \(String(format: "%.2f", c.speed / c.race.speed))×",
             L, y + 4, size: 11, color: light)

        // Broń
        header("BROŃ")
        let bw = (inner - 8) / 3
        for (k, wpn) in Weapon.allCases.enumerated() {
            if k % 3 == 0 { y -= 24 }
            button("\(wpn.icon) \(wpn.name)", NSRect(x: L + CGFloat(k % 3) * (bw + 4), y: y + 2, width: bw, height: 21),
                   selected: c.weapon == wpn, .weapon(wpn))
        }

        // Zbroja i tarcza
        header("ZBROJA")
        y -= 24
        let aw = (inner - 12) / 4
        for (k, a) in ArmorKind.allCases.enumerated() {
            button(a.name, NSRect(x: L + CGFloat(k) * (aw + 4), y: y + 2, width: aw, height: 21), selected: c.armor == a, .armor(a))
        }
        y -= 24
        button(c.shield ? "🛡 Tarcza ✓" : "🛡 Tarcza", NSRect(x: L, y: y + 2, width: 96, height: 21), selected: c.shield, .toggleShield)
        text("Drewno \(c.wood) · Kamień \(c.stone) · Piasek \(c.sand)", L + 104, y + 6, size: 10.5, color: light)

        // Plecak
        header("PLECAK")
        y -= 24
        text("🧪 Mikstury: \(c.potions)", L, y + 6, size: 11)
        button("+1 mikstura", NSRect(x: L + 104, y: y + 2, width: 86, height: 21), .potionAdd)
        button("Wypij (Q)", NSRect(x: L + 196, y: y + 2, width: inner - 196, height: 21), .potionDrink)

        // Akcje (lewy przycisk myszy robi to samo, celując w kursor)
        header("AKCJE · lewy przycisk myszy: cios / burzenie / kopanie")
        y -= 26
        let actW = (inner - 4) / 2
        button(c.weapon == .bow ? "🏹 Strzał w najbliższego (F)" : "⚔️ Atak najbliższego (F)", NSRect(x: L, y: y + 2, width: actW, height: 22), .heroAttack)
        button(c.weapon == .torch ? "🔥 Podpal obok (G)" : "⛏ Burz / ścinaj obok (G)", NSRect(x: L + actW + 4, y: y + 2, width: actW, height: 22), .heroWork)

        // Postać: puszczenie i przełączanie (tylko tutaj, nie kliknięciem w mapę)
        header("POSTAĆ")
        y -= 24
        let pw = (inner - 8) / 3
        button(pickMode ? "🎯 Kliknij istotę…" : "🔄 Wybierz inną", NSRect(x: L, y: y + 2, width: pw, height: 21), selected: pickMode, .pickMode)
        button("⏭ Najbliższa (Tab)", NSRect(x: L + pw + 4, y: y + 2, width: pw, height: 21), .nextHero)
        button("✋ Puść (Esc)", NSRect(x: L + 2 * (pw + 4), y: y + 2, width: pw, height: 21), .releaseControl)
        y -= 24
        let near = world.heroNeighbours(c, 3)
        for (k, o) in near.enumerated() {
            let d = Int(world.dist(c, o).rounded())
            let nm = o.name.isEmpty ? o.race.name : o.name
            button("\(nm) · \(d) m", NSRect(x: L + CGFloat(k) * (pw + 4), y: y + 2, width: pw, height: 21), .switchTo(o.id))
        }
        if near.isEmpty { text("Nikogo w pobliżu.", L, y + 6, size: 11, color: gray) }
        y -= 30
        let hint: String
        if pickMode { hint = "Kliknij na mapie istotę, którą chcesz sterować (Esc – anuluj)." }
        else {
            switch c.weapon {
            case .bow: hint = "Łuk: kliknij istotę w zasięgu 7 pól. Budynków nie zburzy."
            case .torch: hint = "Pochodnia: klik podpala cel, budynek, drzewo lub trawę."
            case .hammer: hint = "Młot: najszybciej burzy domy, ratusze i kopie teren."
            case .axe: hint = "Topór: ścina drzewo jednym uderzeniem."
            default: hint = "Klik: cios w istotę, burzenie, ścinanie, kopanie (obniża teren)."
            }
        }
        text(hint, L, y + 12, size: 10, color: gray)
        text("Ruch: WASD / strzałki · przytrzymaj przycisk, by powtarzać", L, y, size: 10, color: gray)
    }

    func heroAction(_ a: Action) {
        guard let c = world.controlled, c.alive else { return }
        switch a {
        case .stat(let which, let d):
            switch which {
            case 0: c.strength = max(1, min(20, c.strength + d))
            case 1: c.agility = max(1, min(20, c.agility + d))
            default:
                let before = c.maxHp
                c.toughness = max(1, min(20, c.toughness + d))
                c.hp = min(c.maxHp, c.hp * c.maxHp / before)
            }
        case .weapon(let w): c.weapon = w
        case .armor(let ar): c.armor = ar
        case .toggleShield: c.shield.toggle()
        case .toggleImmortal: c.immortal.toggle()
        case .potionAdd: c.potions = min(99, c.potions + 1)
        case .potionDrink: if !world.heroDrink(c) { NSSound.beep() }
        case .healHero: c.hp = c.maxHp; c.sick = 0; sound.play(.bless)
        case .heroAttack: world.controlAttack = true
        case .heroWork: world.controlWork = true
        case .renameHero: askHeroName(c)
        case .pickMode: pickMode.toggle()
        case .nextHero:
            pickMode = false
            if let o = world.heroNeighbours(c, 1).first { world.takeControl(o) } else { NSSound.beep() }
        case .switchTo(let id):
            pickMode = false
            if let o = world.creatures.first(where: { $0.id == id && $0.alive }) { world.takeControl(o) }
        default: break
        }
        needsDisplay = true
    }

    func askHeroName(_ c: Creature) {
        mouseIsDown = false
        keysDown.removeAll()
        let alert = NSAlert()
        alert.messageText = "Imię postaci"
        alert.informativeText = "Wpisz nowe imię dla: \(world.describe(c))."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = c.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Zmień")
        alert.addButton(withTitle: "Anuluj")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let name = String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
            if !name.isEmpty { c.name = name }
        }
        window?.makeFirstResponder(self)
    }

    // MARK: Zapis i wczytanie świata

    static var savesFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        let dir = base.appendingPathComponent("FilipBox/Zapisy", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var saveType: UTType { UTType(filenameExtension: "filipbox") ?? .data }

    func saveWorld() {
        mouseIsDown = false
        keysDown.removeAll()
        let wasPaused = paused
        paused = true
        defer { paused = wasPaused; window?.makeFirstResponder(self); needsDisplay = true }
        let panel = NSSavePanel()
        panel.title = "Zapisz świat"
        panel.prompt = "Zapisz"
        panel.directoryURL = GameView.savesFolder
        panel.nameFieldStringValue = "Świat – rok \(world.year).filipbox"
        panel.allowedContentTypes = [GameView.saveType]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try world.save(to: url)
            world.log("💾 Zapisano świat: \(url.deletingPathExtension().lastPathComponent)")
            sound.play(.save)
        } catch {
            showError("Nie udało się zapisać świata", error)
        }
    }

    func loadWorld() {
        mouseIsDown = false
        keysDown.removeAll()
        let wasPaused = paused
        paused = true
        defer { paused = wasPaused; window?.makeFirstResponder(self); needsDisplay = true }
        let panel = NSOpenPanel()
        panel.title = "Wczytaj świat"
        panel.prompt = "Wczytaj"
        panel.directoryURL = GameView.savesFolder
        panel.allowedContentTypes = [GameView.saveType]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            world = try World.load(from: url)
            drops.removeAll(); blastFx.removeAll()
            zoom = 1; clampCam()
            sound.play(.save)
        } catch {
            showError("Nie udało się wczytać świata", error)
        }
    }

    func showError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
