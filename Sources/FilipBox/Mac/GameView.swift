import AppKit

final class GameView: NSView {
    static let mapW = 192
    static let mapH = 120
    static let maxBrush = 30
    static let maxSpeed = 500
    static let maxZoom: CGFloat = 8
    let sidebarWidth: CGFloat = 280

    var world: World
    let renderer: Renderer
    var image: CGImage?
    var tool: Tool = .human
    var brush = 3
    var paused = false
    var speed = 1
    var frameCount = 0
    var holdFrames = 0
    var mouseIsDown = false
    var mouseTile: (Int, Int)? = nil
    var timer: Timer?
    var realSpeed = 1.0
    /// Bomby w trakcie spadania.
    var drops: [(tool: Tool, x: Int, y: Int, brush: Int, left: Int)] = []
    /// Animacje wybuchów.
    var blastFx: [(x: Double, y: Double, r: Double, nuke: Bool, age: Int)] = []

    // Przybliżenie mapy: współczynnik i środek widoku (w pikselach obrazu, y od góry).
    var zoom: CGFloat = 1
    var cam = CGPoint(x: CGFloat(GameView.mapW * Renderer.T) / 2, y: CGFloat(GameView.mapH * Renderer.T) / 2)
    var panning = false
    var lastPan = NSPoint.zero

    // Suwak szerokości pędzla.
    var sliderRect = NSRect.zero
    var draggingSlider = false
    // Suwak głośności.
    var volumeRect = NSRect.zero
    var draggingVolume = false
    let sound = SoundFX.shared
    let speaker = MacSpeaker()
    lazy var narrator = Narrator(speaker: speaker)
    /// Panel ustawień narratora (na mapie, po prawej).
    var showNarratorPanel = false
    var narratorPanelRect = NSRect.zero

    // Sterowanie ludzikiem: wciśnięte klawisze kierunku.
    var keysDown = Set<String>()
    /// Obszar panelu postaci na mapie (kliknięcia w nim nie trafiają w mapę).
    var heroPanelRect = NSRect.zero
    /// Tryb wyboru innej postaci kliknięciem (włączany w panelu postaci).
    var pickMode = false
    /// Kursor przytrzymanego lewego przycisku podczas sterowania (powtarzane ciosy).
    var heroCursor: NSPoint? = nil
    /// Krótka podpowiedź na mapie (tekst, pozostałe klatki).
    var heroHint: (String, Int)? = nil

    enum Action {
        case tool(Tool), pause, speed(Int), customSpeed, brushMinus, brushPlus, newWorld, about, website
        case renameCiv(Int), resetZoom, releaseControl, toggleSound
        case saveWorld, loadWorld
        case stat(Int, Int), weapon(Weapon), armor(ArmorKind), toggleShield, toggleImmortal
        case potionAdd, potionDrink, heroAttack, heroWork, renameHero, healHero
        case pickMode, nextHero, switchTo(Int)
        case narratorToggle, narratorPanel, narrKind(Narr), narrRate(Double), narrVolume(Double), narrTest, focusWar(Int)
    }
    var buttons: [(NSRect, Action)] = []

    override init(frame: NSRect) {
        world = World(width: GameView.mapW, height: GameView.mapH, seed: UInt64(Date().timeIntervalSince1970 * 1000))
        renderer = Renderer(width: GameView.mapW, height: GameView.mapH)
        super.init(frame: frame)
        let d = UserDefaults.standard
        sound.muted = d.bool(forKey: "muted")
        if d.object(forKey: "volume") != nil { sound.volume = max(0, min(1, d.float(forKey: "volume"))) }
        let t = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) nie jest obsługiwane") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Pętla gry

    @objc func tick() {
        frameCount += 1
        updateControl()
        if !paused {
            // Limit czasu na klatkę, żeby okno nie zamarzło przy dużym przyspieszeniu.
            let start = ProcessInfo.processInfo.systemUptime
            var done = 0
            while done < speed {
                world.step()
                done += 1
                if ProcessInfo.processInfo.systemUptime - start > 0.025 { break }
            }
            realSpeed = realSpeed * 0.9 + Double(done) * 0.1
        }
        if let c = world.controlled, !c.alive {
            world.controlled = nil
            world.log("💀 Twój ludzik zginął")
        }
        for k in drops.indices { drops[k].left -= 1 }
        for d in drops where d.left <= 0 { world.apply(d.tool, d.x, d.y, d.brush, first: true) }
        drops.removeAll { $0.left <= 0 }
        for b in world.blasts { blastFx.append((b.x, b.y, b.r, b.nuke, 0)) }
        if world.blasts.contains(where: { $0.nuke }) {
            sound.play(.nuke)
        } else if !world.blasts.isEmpty {
            sound.play(.boom, gain: min(1.3, 0.8 + 0.1 * Float(world.blasts.count)))
        }
        world.blasts.removeAll()
        for s in world.sounds { sound.play(s) }
        world.sounds.removeAll()
        narrator.push(world.narration, speed: paused ? 1 : speed)
        world.narration.removeAll()
        narrator.tick()
        for k in blastFx.indices { blastFx[k].age += 1 }
        blastFx.removeAll { $0.age > ($0.nuke ? 40 : 16) }
        for k in world.arrows.indices { world.arrows[k].age += 1 }
        world.arrows.removeAll { $0.age > 6 }
        world.swing.age += 1
        if let h = heroHint { heroHint = h.1 > 1 ? (h.0, h.1 - 1) : nil }
        if mouseIsDown, let p = heroCursor, world.controlled != nil { heroClick(at: p) }
        if mouseIsDown, heroCursor == nil, world.controlled == nil, let t = mouseTile, !tool.oneShot {
            holdFrames += 1
            let every = tool.race != nil ? 5 : ((tool == .raise || tool == .lower) ? 3 : 1)
            if holdFrames % every == 0 {
                world.apply(tool, t.0, t.1, brush, first: false)
                sound.play(tool.sound)
            }
        }
        image = renderer.cgImage(renderer.render(world, frame: frameCount))
        needsDisplay = true
    }

    /// Przekazuje do świata kierunek z klawiatury; przy przybliżeniu kamera podąża za ludzikiem.
    func updateControl() {
        guard let c = world.controlled, c.alive else { world.controlDX = 0; world.controlDY = 0; return }
        var dx = 0.0, dy = 0.0
        if keysDown.contains("left") { dx -= 1 }
        if keysDown.contains("right") { dx += 1 }
        if keysDown.contains("up") { dy -= 1 }
        if keysDown.contains("down") { dy += 1 }
        if dx != 0 && dy != 0 { dx *= 0.7071; dy *= 0.7071 }
        world.controlDX = dx; world.controlDY = dy
        if zoom > 1.01 && (dx != 0 || dy != 0 || world.controlTarget != nil) {
            let T = CGFloat(Renderer.T)
            cam.x += (CGFloat(c.x) * T - cam.x) * 0.15
            cam.y += (CGFloat(c.y) * T - cam.y) * 0.15
            clampCam()
        }
    }

    // MARK: Układ i przybliżenie

    /// Obszar okna przeznaczony na mapę.
    var mapArea: NSRect {
        NSRect(x: 8, y: 8, width: bounds.width - sidebarWidth - 16, height: bounds.height - 16)
    }

    var baseScale: CGFloat {
        let a = mapArea
        return max(0.1, min(a.width / CGFloat(renderer.pw), a.height / CGFloat(renderer.ph)))
    }

    var scale: CGFloat { baseScale * zoom }

    /// Prostokąt, w którym rysowany jest cały obraz mapy (przy przybliżeniu wychodzi poza obszar).
    var mapRect: NSRect {
        let a = mapArea, s = scale
        let iw = CGFloat(renderer.pw) * s, ih = CGFloat(renderer.ph) * s
        return NSRect(x: a.midX - cam.x * s, y: a.midY + cam.y * s - ih, width: iw, height: ih)
    }

    /// Widoczna część mapy (część wspólna obrazu i obszaru).
    var visibleMap: NSRect { mapRect.intersection(mapArea) }

    func clampCam() {
        let a = mapArea, s = scale
        let iw = CGFloat(renderer.pw), ih = CGFloat(renderer.ph)
        let halfW = a.width / 2 / s, halfH = a.height / 2 / s
        cam.x = halfW * 2 >= iw ? iw / 2 : min(max(cam.x, halfW), iw - halfW)
        cam.y = halfH * 2 >= ih ? ih / 2 : min(max(cam.y, halfH), ih - halfH)
    }

    /// Zmienia przybliżenie tak, żeby punkt pod kursorem został w miejscu.
    func zoom(by factor: CGFloat, at p: NSPoint) {
        let a = mapArea
        let anchor = a.contains(p) ? p : NSPoint(x: a.midX, y: a.midY)
        let r = mapRect, s = scale
        let u = (anchor.x - r.minX) / s, v = (r.maxY - anchor.y) / s
        zoom = min(GameView.maxZoom, max(1, zoom * factor))
        let ns = scale
        cam.x = u - (anchor.x - a.midX) / ns
        cam.y = v + (anchor.y - a.midY) / ns
        clampCam()
        mouseTile = tileAt(anchor)
        needsDisplay = true
    }

    func pan(dx: CGFloat, dy: CGFloat) {
        cam.x -= dx / scale
        cam.y += dy / scale
        clampCam()
        needsDisplay = true
    }

    func tileAt(_ p: NSPoint) -> (Int, Int)? {
        guard mapArea.contains(p) else { return nil }
        let r = mapRect
        guard r.contains(p) else { return nil }
        let x = Int((p.x - r.minX) / r.width * CGFloat(world.W))
        let y = Int((r.maxY - p.y) / r.height * CGFloat(world.H))
        guard world.inb(x, y) else { return nil }
        return (x, y)
    }

    // MARK: Rysowanie

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.12, alpha: 1).setFill()
        bounds.fill()
        clampCam()
        buttons.removeAll()

        let mr = mapRect
        let area = mapArea
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: area).addClip()
        if let img = image {
            ctx.interpolationQuality = .none
            ctx.draw(img, in: mr)
        }
        let ts = mr.width / CGFloat(world.W)

        // Pędzel
        if let t = mouseTile {
            let cx = mr.minX + (CGFloat(t.0) + 0.5) * ts
            let cy = mr.maxY - (CGFloat(t.1) + 0.5) * ts
            let r = CGFloat(tool.radius(brush: brush)) + 0.5
            let path = NSBezierPath(ovalIn: NSRect(x: cx - r * ts, y: cy - r * ts, width: 2 * r * ts, height: 2 * r * ts))
            path.lineWidth = 1.5
            NSColor(calibratedWhite: 1, alpha: 0.8).setStroke()
            path.stroke()
        }

        // Spadające bomby i wybuchy
        for d in drops {
            let cx = mr.minX + (CGFloat(d.x) + 0.5) * ts
            let cy = mr.maxY - (CGFloat(d.y) + 0.5) * ts
            let k = CGFloat(d.left) / 14
            let shadow = (4 + (1 - k) * 8) * max(1, zoom / 2)
            NSColor(calibratedWhite: 0, alpha: 0.35).setFill()
            NSBezierPath(ovalIn: NSRect(x: cx - shadow, y: cy - shadow / 2, width: 2 * shadow, height: shadow)).fill()
            let by = cy + k * 160
            let size: CGFloat = (d.tool == .nuke ? 9 : 6) * max(1, zoom / 2)
            (d.tool == .nuke ? NSColor(calibratedRed: 0.75, green: 0.9, blue: 0.2, alpha: 1)
                             : NSColor(calibratedWhite: 0.15, alpha: 1)).setFill()
            NSBezierPath(ovalIn: NSRect(x: cx - size / 2, y: by - size, width: size, height: size * 2)).fill()
        }
        for b in blastFx {
            let life: CGFloat = b.nuke ? 40 : 16
            let t = CGFloat(b.age) / life
            let cx = mr.minX + CGFloat(b.x) * ts
            let cy = mr.maxY - CGFloat(b.y) * ts
            let rr = CGFloat(b.r) * ts * (0.3 + 0.9 * t)
            let rect = NSRect(x: cx - rr, y: cy - rr, width: 2 * rr, height: 2 * rr)
            if b.nuke {
                if b.age < 6 {
                    NSColor(calibratedWhite: 1, alpha: 0.6 * (1 - CGFloat(b.age) / 6)).setFill()
                    area.fill(using: .sourceOver)
                }
                NSColor(calibratedRed: 1, green: 0.95, blue: 0.7, alpha: 0.8 * (1 - t)).setFill()
            } else {
                NSColor(calibratedRed: 1, green: 0.55, blue: 0.1, alpha: 0.85 * (1 - t)).setFill()
            }
            NSBezierPath(ovalIn: rect).fill()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: -rr * 0.15, dy: -rr * 0.15))
            ring.lineWidth = 2
            NSColor(calibratedRed: 1, green: 0.9, blue: 0.5, alpha: 0.7 * (1 - t)).setStroke()
            ring.stroke()
        }
        // Strzały z łuku
        for ar in world.arrows {
            let k = CGFloat(ar.age) / 6
            let x = ar.x0 + (ar.x1 - ar.x0) * Double(k), y = ar.y0 + (ar.y1 - ar.y0) * Double(k)
            let len = 0.9 / max(0.01, ((ar.x1 - ar.x0) * (ar.x1 - ar.x0) + (ar.y1 - ar.y0) * (ar.y1 - ar.y0)).squareRoot())
            let bx = x - (ar.x1 - ar.x0) * len, by = y - (ar.y1 - ar.y0) * len
            let path = NSBezierPath()
            path.move(to: NSPoint(x: mr.minX + CGFloat(bx) * ts, y: mr.maxY - CGFloat(by) * ts))
            path.line(to: NSPoint(x: mr.minX + CGFloat(x) * ts, y: mr.maxY - CGFloat(y) * ts))
            path.lineWidth = max(1, ts * 0.18)
            NSColor(calibratedRed: 0.95, green: 0.9, blue: 0.75, alpha: 0.95).setStroke()
            path.stroke()
        }
        // Zamach bronią
        if world.swing.age < 5, let c = world.controlled, c.alive {
            let sw = world.swing
            let ang = atan2(-(sw.ty - sw.y), sw.tx - sw.x)                 // w układzie okna oś y rośnie w górę
            let hx = mr.minX + CGFloat(c.x) * ts, hy = mr.maxY - CGFloat(c.y - 0.4) * ts
            let rad = ts * 1.3, t = CGFloat(sw.age) / 5
            let arc = NSBezierPath()
            let a0 = CGFloat(ang * 180 / .pi) + 70 - 140 * t
            arc.appendArc(withCenter: NSPoint(x: hx, y: hy), radius: rad, startAngle: a0, endAngle: a0 - 50, clockwise: true)
            arc.lineWidth = max(1.5, ts * 0.3)
            arc.lineCapStyle = .round
            NSColor(calibratedWhite: 1, alpha: 0.85 * (1 - t)).setStroke()
            arc.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()

        let vm = visibleMap
        NSColor(calibratedWhite: 1, alpha: 0.15).setStroke()
        NSBezierPath(rect: vm).stroke()

        // Informacja o kafelku
        if let t = mouseTile {
            let i = world.idx(t.0, t.1)
            var info = "\(world.terrain[i].name)"
            let o = Int(world.owner[i])
            if o >= 0 { info += " · \(world.civs[o].name) (\(world.civs[o].race.name))" }
            if world.fire[i] > 0 { info += " · 🔥" }
            label(info, at: NSPoint(x: vm.minX + 6, y: vm.minY + 6))
        }

        // Przybliżenie
        if zoom > 1.01 {
            let s = "🔍 \(String(format: "%.1f", Double(zoom)))× · 0 – cała mapa" as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]
            let w = s.size(withAttributes: attrs).width + 12
            let r = NSRect(x: vm.maxX - w - 6, y: vm.minY + 6, width: w, height: 20)
            NSColor(calibratedWhite: 0, alpha: 0.55).setFill()
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
            s.draw(at: NSPoint(x: r.minX + 6, y: r.minY + 3), withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium),
                                                                                  .foregroundColor: NSColor.white])
            buttons.append((r, .resetZoom))
        }

        var topY = vm.maxY - 30
        if paused {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 18), .foregroundColor: NSColor.white]
            ("⏸ PAUZA" as NSString).draw(at: NSPoint(x: vm.minX + 12, y: topY), withAttributes: attrs)
            topY -= 28
        }

        // Panel sterowanego ludzika
        heroPanelRect = .zero
        if let c = world.controlled, c.alive {
            drawHeroPanel(c, x: vm.minX + 8, top: topY + 22)
        } else if tool == .control {
            label("Kliknij istotę na mapie, żeby nią sterować", at: NSPoint(x: vm.minX + 10, y: topY), size: 12)
        } else if tool == .rename {
            label("Kliknij terytorium lub mieszkańca królestwa, żeby zmienić jego nazwę", at: NSPoint(x: vm.minX + 10, y: topY), size: 12)
        }

        if let h = heroHint, world.controlled != nil {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium)]
            let w = (h.0 as NSString).size(withAttributes: attrs).width + 12
            label(h.0, at: NSPoint(x: vm.midX - w / 2, y: vm.minY + 34), size: 13)
        }
        narratorPanelRect = .zero
        if showNarratorPanel { drawNarratorPanel(right: vm.maxX - 8, top: vm.maxY - 8) }
        if pickMode, world.controlled != nil {
            label("🎯 Kliknij istotę, którą chcesz sterować · Esc – anuluj", at: NSPoint(x: vm.midX - 170, y: vm.maxY - 34), size: 13)
        }

        drawSidebar()
    }

    /// Napis na półprzezroczystym tle (na mapie).
    func label(_ s: String, at p: NSPoint, size: CGFloat = 12) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: NSColor.white]
        let str = s as NSString
        let sz = str.size(withAttributes: attrs)
        let bg = NSRect(x: p.x, y: p.y, width: sz.width + 12, height: sz.height + 6)
        NSColor(calibratedWhite: 0, alpha: 0.55).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
        str.draw(at: NSPoint(x: bg.minX + 6, y: bg.minY + 3), withAttributes: attrs)
    }

    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 12, bold: Bool = false,
              color: NSColor = .white) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size),
            .foregroundColor: color,
        ]
        (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
    }

    func nsColor(_ c: UInt32) -> NSColor {
        NSColor(calibratedRed: CGFloat((c >> 16) & 255) / 255, green: CGFloat((c >> 8) & 255) / 255,
                blue: CGFloat(c & 255) / 255, alpha: 1)
    }

    func button(_ label: String, _ r: NSRect, selected: Bool = false, icon: Tool? = nil, _ action: Action) {
        let path = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        (selected ? NSColor(calibratedRed: 0.95, green: 0.62, blue: 0.18, alpha: 1)
                  : NSColor(calibratedWhite: 0.2, alpha: 1)).setFill()
        path.fill()
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: selected ? .bold : .regular),
            .foregroundColor: selected ? NSColor.black : NSColor.white,
        ]
        let s = label as NSString
        var size = s.size(withAttributes: attrs)
        let room = r.width - (icon != nil ? 36 : 8)
        if size.width > room {
            // Długi napis: mniejsza czcionka, żeby nie wychodził poza przycisk.
            attrs[.font] = NSFont.systemFont(ofSize: 11 * room / size.width, weight: selected ? .bold : .regular)
            size = s.size(withAttributes: attrs)
        }
        var tx = r.midX - size.width / 2
        if let t = icon, let img = ToolIcons.image(t), let ctx = NSGraphicsContext.current?.cgContext {
            // 16×16 pikseli rysowane jako 24×24 pt (na Retinie 3×3 piksele ekranu na piksel ikony).
            let sq = NSRect(x: r.minX + 3, y: r.midY - 12, width: 24, height: 24)
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.draw(img, in: sq)
            ctx.restoreGState()
            tx = sq.maxX + 5
        }
        s.draw(at: NSPoint(x: tx, y: r.midY - size.height / 2), withAttributes: attrs)
        buttons.append((r, action))
    }

    func drawSidebar() {
        let x0 = bounds.width - sidebarWidth
        NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.17, alpha: 1).setFill()
        NSRect(x: x0, y: 0, width: sidebarWidth, height: bounds.height).fill()

        let left = x0 + 12
        let inner = sidebarWidth - 24
        let colW = (inner - 6) / 2
        var y = bounds.height - 34

        text(About.gameName, left, y, size: 22, bold: true, color: NSColor(calibratedRed: 1, green: 0.75, blue: 0.3, alpha: 1))
        button("O grze", NSRect(x: x0 + sidebarWidth - 70, y: y + 2, width: 58, height: 22), .about)
        button("Nowy świat", NSRect(x: x0 + sidebarWidth - 156, y: y + 2, width: 80, height: 22), .newWorld)
        y -= 20
        let civsAlive = world.civs.filter { $0.alive }
        text("Rok \(world.year) · Ludność \(world.population) · Zwierzęta \(world.animals)", left, y, size: 11,
             color: NSColor(calibratedWhite: 0.8, alpha: 1))
        y -= 26
        button("💾 Zapisz świat (⌘S)", NSRect(x: left, y: y, width: colW, height: 22), .saveWorld)
        button("📂 Wczytaj (⌘O)", NSRect(x: left + colW + 6, y: y, width: colW, height: 22), .loadWorld)
        y -= 26

        // Sterowanie czasem
        var speedInfo = "Prędkość czasu: \(speed)×"
        if !paused && speed > 1 && realSpeed < Double(speed) * 0.9 {
            speedInfo += " (realnie ~\(Int(realSpeed.rounded()))×)"
        }
        text(speedInfo, left, y + 4, size: 11, color: NSColor(calibratedWhite: 0.8, alpha: 1))
        y -= 24
        let bw: CGFloat = (inner - 24) / 5
        button(paused ? "▶︎" : "⏸", NSRect(x: left, y: y, width: bw, height: 24), selected: paused, .pause)
        for (k, s) in [1, 10, 100].enumerated() {
            button("\(s)×", NSRect(x: left + CGFloat(k + 1) * (bw + 6), y: y, width: bw, height: 24),
                   selected: speed == s && !paused, .speed(s))
        }
        button("Wpisz", NSRect(x: left + 4 * (bw + 6), y: y, width: bw, height: 24),
               selected: ![1, 10, 100].contains(speed) && !paused, .customSpeed)

        // Szerokość pędzla: suwak + przyciski
        y -= 26
        text("Szerokość pędzla: \(brush)", left, y + 4, size: 11, color: NSColor(calibratedWhite: 0.8, alpha: 1))
        button("−", NSRect(x: left + inner - 58, y: y, width: 26, height: 20), .brushMinus)
        button("+", NSRect(x: left + inner - 26, y: y, width: 26, height: 20), .brushPlus)
        y -= 18
        sliderRect = drawSlider(NSRect(x: left, y: y, width: inner, height: 14),
                                CGFloat(brush - 1) / CGFloat(GameView.maxBrush - 1))

        // Dźwięk: wyciszenie + głośność
        y -= 26
        text("Dźwięk", left, y + 4, size: 11, color: NSColor(calibratedWhite: 0.8, alpha: 1))
        button(sound.muted ? "🔇 Wył. (M)" : "🔊 Wł. (M)", NSRect(x: left + 46, y: y, width: 78, height: 20),
               selected: sound.muted, .toggleSound)
        volumeRect = drawSlider(NSRect(x: left + 134, y: y + 3, width: inner - 134, height: 14),
                                CGFloat(sound.volume), dim: sound.muted)
        y -= 26
        text("Narrator", left, y + 4, size: 11, color: NSColor(calibratedWhite: 0.8, alpha: 1))
        button(narrator.settings.on ? "🗣 Wł." : "🗣 Wył.", NSRect(x: left + 58, y: y, width: 66, height: 20),
               selected: narrator.settings.on, .narratorToggle)
        button(showNarratorPanel ? "Ustawienia ✓" : "Ustawienia…", NSRect(x: left + 134, y: y, width: inner - 134, height: 20),
               selected: showNarratorPanel, .narratorPanel)
        y -= 2

        for g in ToolGroup.allCases {
            y -= 16
            text(g.rawValue.uppercased(), left, y, size: 10, bold: true, color: NSColor(calibratedWhite: 0.6, alpha: 1))
            let tools = Tool.allCases.filter { $0.group == g }
            for (k, t) in tools.enumerated() {
                if k % 2 == 0 { y -= 30 }
                let bx = left + CGFloat(k % 2) * (colW + 6)
                button(t.label, NSRect(x: bx, y: y, width: colW, height: 28), selected: tool == t, icon: t, .tool(t))
            }
        }

        // Cywilizacje (kliknięcie = zmiana nazwy)
        y -= 24
        text("KRÓLESTWA (\(civsAlive.count)) · kliknij, by zmienić nazwę", left, y, size: 10, bold: true,
             color: NSColor(calibratedWhite: 0.6, alpha: 1))
        // Tyle królestw, ile zmieści się nad stopką (najwyżej 5); miejsce zostaje też na listę wojen.
        let warRows = min(3, world.wars.count)
        let fit = max(2, min(5, Int((y - 50 - CGFloat(warRows > 0 ? 22 + warRows * 17 : 0)) / 17)))
        let top = civsAlive.sorted { $0.pop > $1.pop }.prefix(fit)
        if top.isEmpty {
            y -= 17
            text("Postaw ludzi, elfy, krasnoludy lub orków.", left, y, size: 11, color: NSColor(calibratedWhite: 0.7, alpha: 1))
        }
        for c in top {
            y -= 17
            nsColor(c.color).setFill()
            NSBezierPath(roundedRect: NSRect(x: left, y: y + 2, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
            let war = c.enemies.isEmpty ? "" : " ⚔️\(c.enemies.count)"
            text("\(c.name) · \(c.race.name) · 👥\(c.pop) 🏠\(c.houses)\(war)", left + 16, y, size: 11)
            text("✎", left + inner - 12, y, size: 11, color: NSColor(calibratedWhite: 0.6, alpha: 1))
            buttons.append((NSRect(x: left, y: y - 1, width: inner, height: 16), .renameCiv(c.id)))
        }

        // Wojny: kto komu wypowiedział (kliknięcie pokazuje front)
        if warRows > 0 {
            y -= 22
            text("WOJNY (\(world.wars.count)) · kliknij, by zobaczyć front", left, y, size: 10, bold: true,
                 color: NSColor(calibratedRed: 1, green: 0.45, blue: 0.4, alpha: 1))
            for (k, w) in world.wars.sorted(by: { $0.since > $1.since }).prefix(warRows).enumerated() {
                y -= 17
                let a = world.civs[w.a], d = world.civs[w.d]
                nsColor(a.color).setFill()
                NSBezierPath(roundedRect: NSRect(x: left, y: y + 2, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
                nsColor(d.color).setFill()
                NSBezierPath(roundedRect: NSRect(x: left + 12, y: y + 2, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
                let years = max(0, (world.tick - w.since) / TICKS_PER_YEAR)
                text("\(a.name) ⚔️→ \(d.name) · \(years) l. · polegli \(w.lossA):\(w.lossD)", left + 28, y, size: 11)
                _ = k
                if let i = world.wars.firstIndex(of: w) { buttons.append((NSRect(x: left, y: y - 1, width: inner, height: 16), .focusWar(i))) }
            }
        }

        // Kronika
        y -= 22
        if y > 84 {
            text("KRONIKA", left, y, size: 10, bold: true, color: NSColor(calibratedWhite: 0.6, alpha: 1))
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10),
                                                        .foregroundColor: NSColor(calibratedWhite: 0.85, alpha: 1)]
            for e in world.events.suffix(8).reversed() {
                if y < 70 { break }
                let r = NSRect(x: left, y: y - 28, width: inner, height: 26)
                (e as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
                let h = (e as NSString).boundingRect(with: NSSize(width: inner, height: 26),
                                                     options: [.usesLineFragmentOrigin], attributes: attrs).height
                y -= max(14, min(26, ceil(h))) + 2
            }
        }

        // Stopka z autorem
        let footer = "© \(About.year) \(About.author) · \(About.website.replacingOccurrences(of: "https://", with: ""))"
        button(footer, NSRect(x: left, y: 10, width: inner, height: 22), .website)
    }

    /// Rysuje suwak z wartością k (0…1); zwraca obszar do klikania.
    func drawSlider(_ r: NSRect, _ k: CGFloat, dim: Bool = false) -> NSRect {
        let track = NSRect(x: r.minX, y: r.midY - 2, width: r.width, height: 4)
        NSColor(calibratedWhite: 0.25, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let filled = NSRect(x: track.minX, y: track.minY, width: track.width * k, height: track.height)
        (dim ? NSColor(calibratedWhite: 0.45, alpha: 1)
             : NSColor(calibratedRed: 0.95, green: 0.62, blue: 0.18, alpha: 1)).setFill()
        NSBezierPath(roundedRect: filled, xRadius: 2, yRadius: 2).fill()
        let hx = track.minX + track.width * k
        let knob = NSRect(x: hx - 6, y: r.midY - 6, width: 12, height: 12)
        (dim ? NSColor(calibratedWhite: 0.7, alpha: 1) : NSColor.white).setFill()
        NSBezierPath(ovalIn: knob).fill()
        return r.insetBy(dx: -4, dy: -4)
    }

    func setVolume(fromSliderX x: CGFloat) {
        let r = volumeRect.insetBy(dx: 4, dy: 0)
        sound.volume = Float(max(0, min(1, (x - r.minX) / r.width)))
        UserDefaults.standard.set(sound.volume, forKey: "volume")
        needsDisplay = true
    }

    func toggleSound() {
        sound.muted.toggle()
        UserDefaults.standard.set(sound.muted, forKey: "muted")
        if !sound.muted { sound.play(.click) }
        needsDisplay = true
    }

    func setBrush(fromSliderX x: CGFloat) {
        let r = sliderRect.insetBy(dx: 4, dy: 0)
        let k = max(0, min(1, (x - r.minX) / r.width))
        brush = 1 + Int((k * CGFloat(GameView.maxBrush - 1)).rounded())
        needsDisplay = true
    }

    // MARK: Wejście

    func handle(_ a: Action) {
        switch a {
        case .tool(let t): tool = t
        case .pause: paused.toggle()
        case .speed(let s): speed = s; paused = false
        case .customSpeed: askSpeed()
        case .brushMinus: brush = max(1, brush - 1)
        case .brushPlus: brush = min(GameView.maxBrush, brush + 1)
        case .newWorld:
            world = World(width: GameView.mapW, height: GameView.mapH, seed: UInt64(Date().timeIntervalSince1970 * 1000))
            drops.removeAll(); blastFx.removeAll()
        case .about: showAbout()
        case .website:
            if let url = URL(string: About.website) { NSWorkspace.shared.open(url) }
        case .renameCiv(let id): askRename(id)
        case .resetZoom: zoom = 1; clampCam()
        case .releaseControl: releaseControl()
        case .toggleSound: toggleSound()
        case .narratorToggle: narrator.update { $0.on.toggle() }
        case .narratorPanel: showNarratorPanel.toggle()
        case .narrKind(let k): narrator.update { s in if s.kinds.contains(k) { s.kinds.remove(k) } else { s.kinds.insert(k) } }
        case .narrRate(let d): narrator.update { $0.rate += d }
        case .narrVolume(let d): narrator.update { $0.volume += d }
        case .narrTest: narrator.test()
        case .focusWar(let i): focusWar(i)
        case .saveWorld: saveWorld()
        case .loadWorld: loadWorld()
        case .stat, .weapon, .armor, .toggleShield, .toggleImmortal, .potionAdd, .potionDrink,
             .heroAttack, .heroWork, .renameHero, .healHero, .pickMode, .nextHero, .switchTo:
            heroAction(a)
        }
        needsDisplay = true
    }

    func releaseControl() {
        pickMode = false
        heroCursor = nil
        if world.controlled != nil {
            world.takeControl(nil)
            world.log("🎮 Puszczasz ludzika wolno")
        }
        keysDown.removeAll()
    }

    func askSpeed() {
        mouseIsDown = false
        keysDown.removeAll()
        let alert = NSAlert()
        alert.messageText = "Przyspieszenie czasu"
        alert.informativeText = "Wpisz, ile razy szybciej ma płynąć czas (od 1 do \(GameView.maxSpeed))."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = "\(speed)"
        field.placeholderString = "np. 250"
        alert.accessoryView = field
        alert.addButton(withTitle: "Ustaw")
        alert.addButton(withTitle: "Anuluj")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let txt = field.stringValue.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "×", with: "")
            if let v = Int(txt) {
                speed = max(1, min(GameView.maxSpeed, v))
                paused = false
            } else {
                NSSound.beep()
            }
        }
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    func askRename(_ id: Int) {
        guard id >= 0 && id < world.civs.count else { return }
        mouseIsDown = false
        keysDown.removeAll()
        let civ = world.civs[id]
        let alert = NSAlert()
        alert.messageText = "Zmień nazwę królestwa"
        alert.informativeText = "Królestwo: \(civ.name) (\(civ.race.name)). Wpisz nową nazwę."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = civ.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Zmień")
        alert.addButton(withTitle: "Anuluj")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let name = String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(28))
            if !name.isEmpty && name != civ.name { world.renameCiv(id, to: name) }
        }
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    func showAbout() {
        let alert = NSAlert()
        alert.messageText = "\(About.gameName) \(About.version)"
        var info = """
        Sandbox, w którym jesteś bogiem: kształtuj ląd, zasiedlaj świat i patrz, jak rosną cywilizacje.

        Autor: \(About.author)
        Strona: \(About.website)
        """
        if !About.email.isEmpty { info += "\nE-mail: \(About.email)" }
        info += "\n\n© \(About.year) \(About.author)"
        alert.informativeText = info
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Otwórz stronę")
        if !About.email.isEmpty { alert.addButton(withTitle: "Napisz e-mail") }
        if let icon = AppIcon.nsImage { alert.icon = icon }
        let r = alert.runModal()
        if r == .alertSecondButtonReturn, let url = URL(string: About.website) {
            NSWorkspace.shared.open(url)
        } else if r == .alertThirdButtonReturn, let url = URL(string: "mailto:\(About.email)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Kliknięcie mapą narzędziem „Steruj ludzikiem” lub „Zmień nazwę”.
    func clickSpecial(_ t: (Int, Int)) {
        world.rebuildGrid()
        let x = Double(t.0) + 0.5, y = Double(t.1) + 0.5
        switch tool {
        case .control:
            if let c = world.nearest(x, y, 2.5, { $0 !== self.world.controlled }) {
                world.takeControl(c)
            } else if world.controlled != nil {
                world.controlTarget = (x, y)
            }
        case .rename:
            var id = Int(world.owner[world.idx(t.0, t.1)])
            if id < 0, let c = world.nearest(x, y, 2.5, { $0.civ >= 0 }) { id = c.civ }
            if id >= 0 { askRename(id) } else { NSSound.beep() }
        default: break
        }
    }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if sliderRect.contains(p) {
            draggingSlider = true
            setBrush(fromSliderX: p.x)
            return
        }
        if volumeRect.contains(p) {
            draggingVolume = true
            setVolume(fromSliderX: p.x)
            return
        }
        for (r, a) in buttons.reversed() where r.contains(p) {
            if case .toggleSound = a {} else { sound.play(.click) }
            handle(a)
            return
        }
        if heroPanelRect.contains(p) || narratorPanelRect.contains(p) { return }
        // Sterowana postać: lewy przycisk to akcja postaci (albo wybór innej w trybie wyboru).
        if let c = world.controlled, c.alive {
            guard tileAt(p) != nil else { return }
            if pickMode {
                let r = mapRect
                let x = Double((p.x - r.minX) / r.width) * Double(world.W), y = Double((r.maxY - p.y) / r.height) * Double(world.H)
                world.rebuildGrid()
                if let o = world.nearest(x, y, 2.5, { $0 !== c }) { world.takeControl(o); pickMode = false; sound.play(.click) }
                else { NSSound.beep() }
                return
            }
            mouseIsDown = true
            heroCursor = p
            heroClick(at: p)
            return
        }
        if let t = tileAt(p) {
            mouseTile = t
            holdFrames = 0
            if tool == .control || tool == .rename {
                sound.play(.click)
                clickSpecial(t)
                return
            }
            mouseIsDown = true
            if tool.isBomb {
                drops.append((tool, t.0, t.1, brush, 14))
            } else {
                world.apply(tool, t.0, t.1, brush, first: true)
            }
            sound.play(tool.sound)
            if tool == .volcano { sound.play(.boom) }
        }
    }

    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if draggingSlider { setBrush(fromSliderX: p.x); return }
        if draggingVolume { setVolume(fromSliderX: p.x); return }
        if heroCursor != nil { heroCursor = p; mouseTile = tileAt(p); return }
        mouseTile = tileAt(p)
    }

    override func mouseUp(with e: NSEvent) {
        mouseIsDown = false
        draggingSlider = false
        draggingVolume = false
        heroCursor = nil
    }

    /// Akcja sterowanej postaci w stronę punktu okna (lewy przycisk myszy).
    func heroClick(at p: NSPoint) {
        guard let c = world.controlled, c.alive, tileAt(p) != nil else { return }
        let r = mapRect
        let x = Double((p.x - r.minX) / r.width) * Double(world.W), y = Double((r.maxY - p.y) / r.height) * Double(world.H)
        world.rebuildGrid()
        if let msg = world.heroClick(c, x, y), heroHint == nil || heroHint!.0 != msg { heroHint = (msg, 60) }
    }

    override func mouseMoved(with e: NSEvent) {
        mouseTile = tileAt(convert(e.locationInWindow, from: nil))
    }

    // Przesuwanie mapy prawym przyciskiem.
    override func rightMouseDown(with e: NSEvent) {
        panning = true
        lastPan = convert(e.locationInWindow, from: nil)
    }

    override func rightMouseDragged(with e: NSEvent) {
        guard panning else { return }
        let p = convert(e.locationInWindow, from: nil)
        pan(dx: p.x - lastPan.x, dy: p.y - lastPan.y)
        lastPan = p
        mouseTile = tileAt(p)
    }

    override func rightMouseUp(with e: NSEvent) { panning = false }

    override func scrollWheel(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if e.modifierFlags.contains(.option) {
            // ⌥ + kółko = szerokość pędzla
            if e.scrollingDeltaY > 0.5 { brush = min(GameView.maxBrush, brush + 1) }
            else if e.scrollingDeltaY < -0.5 { brush = max(1, brush - 1) }
            return
        }
        let dx = e.scrollingDeltaX, dy = e.scrollingDeltaY
        if e.modifierFlags.contains(.shift) || abs(dx) > abs(dy) {
            // Shift + przewijanie albo przewijanie w bok przesuwa mapę.
            let px = e.modifierFlags.contains(.shift) && dx == 0 ? dy : dx
            pan(dx: e.hasPreciseScrollingDeltas ? px : px * 10, dy: 0)
            return
        }
        guard dy != 0 else { return }
        if e.hasPreciseScrollingDeltas {
            // Gładzik / Magic Mouse: płynne przybliżanie w stronę kursora.
            zoom(by: exp(dy * 0.012), at: p)
        } else {
            // Kółko myszy: skok o 20% na „ząbek”.
            zoom(by: dy > 0 ? 1.2 : 1 / 1.2, at: p)
        }
    }

    // Gest szczypania na gładziku.
    override func magnify(with e: NSEvent) {
        zoom(by: 1 + e.magnification, at: convert(e.locationInWindow, from: nil))
    }

    func direction(_ e: NSEvent) -> String? {
        switch e.keyCode {
        case 123: return "left"
        case 124: return "right"
        case 125: return "down"
        case 126: return "up"
        default: break
        }
        guard world.controlled != nil else { return nil }
        switch (e.charactersIgnoringModifiers ?? "").lowercased() {
        case "w": return "up"
        case "a": return "left"
        case "s": return "down"
        case "d": return "right"
        default: return nil
        }
    }

    override func keyDown(with e: NSEvent) {
        if let d = direction(e) {
            if world.controlled != nil { keysDown.insert(d) }
            else {
                // Bez sterowanego ludzika strzałki przesuwają mapę.
                let step: CGFloat = 40
                switch d {
                case "left": pan(dx: step, dy: 0)
                case "right": pan(dx: -step, dy: 0)
                case "up": pan(dx: 0, dy: -step)
                default: pan(dx: 0, dy: step)
                }
            }
            return
        }
        if e.keyCode == 53 {                               // Esc
            if pickMode { pickMode = false } else { releaseControl() }
            return
        }
        if e.keyCode == 48, world.controlled != nil { heroAction(.nextHero); return }   // Tab
        let ch = e.charactersIgnoringModifiers ?? ""
        if world.controlled != nil && (ch == "f" || ch == "F" || ch == "e" || ch == "E") {
            world.controlAttack = true
            return
        }
        if world.controlled != nil && (ch == "g" || ch == "G") { world.controlWork = true; return }
        if world.controlled != nil && (ch == "q" || ch == "Q") { heroAction(.potionDrink); return }
        switch ch {
        case " ": paused.toggle()
        case "[", "-": brush = max(1, brush - 1)
        case "]", "=", "+": brush = min(GameView.maxBrush, brush + 1)
        case "1": speed = 1
        case "2": speed = 10
        case "3": speed = 100
        case "4": speed = GameView.maxSpeed
        case "0": handle(.resetZoom)
        case "s", "S": askSpeed()
        case "n", "N": handle(.newWorld)
        case "m", "M": toggleSound()
        default: super.keyDown(with: e)
        }
    }

    override func keyUp(with e: NSEvent) {
        switch e.keyCode {
        case 123: keysDown.remove("left")
        case 124: keysDown.remove("right")
        case 125: keysDown.remove("down")
        case 126: keysDown.remove("up")
        default:
            switch (e.charactersIgnoringModifiers ?? "").lowercased() {
            case "w": keysDown.remove("up")
            case "a": keysDown.remove("left")
            case "s": keysDown.remove("down")
            case "d": keysDown.remove("right")
            default: super.keyUp(with: e)
            }
        }
    }
}
