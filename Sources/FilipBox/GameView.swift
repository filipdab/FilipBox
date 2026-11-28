import AppKit

final class GameView: NSView {
    static let mapW = 192
    static let mapH = 120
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
    static let maxSpeed = 500
    var realSpeed = 1.0
    /// Bomby w trakcie spadania.
    var drops: [(tool: Tool, x: Int, y: Int, brush: Int, left: Int)] = []
    /// Animacje wybuchów.
    var blastFx: [(x: Double, y: Double, r: Double, nuke: Bool, age: Int)] = []

    enum Action {
        case tool(Tool), pause, speed(Int), customSpeed, brushMinus, brushPlus, newWorld, about, website
    }
    var buttons: [(NSRect, Action)] = []

    override init(frame: NSRect) {
        world = World(width: GameView.mapW, height: GameView.mapH, seed: UInt64(Date().timeIntervalSince1970 * 1000))
        renderer = Renderer(width: GameView.mapW, height: GameView.mapH)
        super.init(frame: frame)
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
        for k in drops.indices { drops[k].left -= 1 }
        for d in drops where d.left <= 0 { world.apply(d.tool, d.x, d.y, d.brush, first: true) }
        drops.removeAll { $0.left <= 0 }
        for b in world.blasts { blastFx.append((b.x, b.y, b.r, b.nuke, 0)) }
        world.blasts.removeAll()
        for k in blastFx.indices { blastFx[k].age += 1 }
        blastFx.removeAll { $0.age > ($0.nuke ? 40 : 16) }
        if mouseIsDown, let t = mouseTile, !tool.oneShot {
            holdFrames += 1
            let every = tool.race != nil ? 5 : ((tool == .raise || tool == .lower) ? 3 : 1)
            if holdFrames % every == 0 { world.apply(tool, t.0, t.1, brush, first: false) }
        }
        image = renderer.render(world, frame: frameCount)
        needsDisplay = true
    }

    // MARK: Układ

    var mapRect: NSRect {
        let area = NSRect(x: 8, y: 8, width: bounds.width - sidebarWidth - 16, height: bounds.height - 16)
        let iw = CGFloat(renderer.pw), ih = CGFloat(renderer.ph)
        let s = max(0.1, min(area.width / iw, area.height / ih))
        let w = iw * s, h = ih * s
        return NSRect(x: area.minX + (area.width - w) / 2, y: area.minY + (area.height - h) / 2, width: w, height: h)
    }

    func tileAt(_ p: NSPoint) -> (Int, Int)? {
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

        let mr = mapRect
        if let img = image {
            ctx.interpolationQuality = .none
            ctx.draw(img, in: mr)
        }
        NSColor(calibratedWhite: 1, alpha: 0.15).setStroke()
        NSBezierPath(rect: mr).stroke()

        // Pędzel
        if let t = mouseTile {
            let ts = mr.width / CGFloat(world.W)
            let cx = mr.minX + (CGFloat(t.0) + 0.5) * ts
            let cy = mr.maxY - (CGFloat(t.1) + 0.5) * ts
            let r = CGFloat(tool.radius(brush: brush)) + 0.5
            let path = NSBezierPath(ovalIn: NSRect(x: cx - r * ts, y: cy - r * ts, width: 2 * r * ts, height: 2 * r * ts))
            path.lineWidth = 1.5
            NSColor(calibratedWhite: 1, alpha: 0.8).setStroke()
            path.stroke()

            // Informacja o kafelku
            let i = world.idx(t.0, t.1)
            var info = "\(world.terrain[i].name)"
            let o = Int(world.owner[i])
            if o >= 0 { info += " · \(world.civs[o].name) (\(world.civs[o].race.name))" }
            if world.fire[i] > 0 { info += " · 🔥" }
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white]
            let s = info as NSString
            let size = s.size(withAttributes: attrs)
            let bg = NSRect(x: mr.minX + 6, y: mr.minY + 6, width: size.width + 12, height: size.height + 6)
            NSColor(calibratedWhite: 0, alpha: 0.55).setFill()
            NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
            s.draw(at: NSPoint(x: bg.minX + 6, y: bg.minY + 3), withAttributes: attrs)
        }

        // Spadające bomby i wybuchy
        let ts = mr.width / CGFloat(world.W)
        for d in drops {
            let cx = mr.minX + (CGFloat(d.x) + 0.5) * ts
            let cy = mr.maxY - (CGFloat(d.y) + 0.5) * ts
            let k = CGFloat(d.left) / 14
            let shadow = 4 + (1 - k) * 8
            NSColor(calibratedWhite: 0, alpha: 0.35).setFill()
            NSBezierPath(ovalIn: NSRect(x: cx - shadow, y: cy - shadow / 2, width: 2 * shadow, height: shadow)).fill()
            let by = cy + k * 160
            let size: CGFloat = d.tool == .nuke ? 9 : 6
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
                    mr.fill(using: .sourceOver)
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

        if paused {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 18), .foregroundColor: NSColor.white]
            ("⏸ PAUZA" as NSString).draw(at: NSPoint(x: mr.minX + 12, y: mr.maxY - 30), withAttributes: attrs)
        }

        drawSidebar()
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

    func button(_ label: String, _ r: NSRect, selected: Bool = false, swatch: UInt32? = nil, _ action: Action) {
        let path = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        (selected ? NSColor(calibratedRed: 0.95, green: 0.62, blue: 0.18, alpha: 1)
                  : NSColor(calibratedWhite: 0.2, alpha: 1)).setFill()
        path.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: selected ? .bold : .regular),
            .foregroundColor: selected ? NSColor.black : NSColor.white,
        ]
        let s = label as NSString
        let size = s.size(withAttributes: attrs)
        var tx = r.midX - size.width / 2
        if let sw = swatch {
            let sq = NSRect(x: r.minX + 6, y: r.midY - 5, width: 10, height: 10)
            nsColor(sw).setFill()
            NSBezierPath(roundedRect: sq, xRadius: 2, yRadius: 2).fill()
            tx = max(tx, sq.maxX + 5)
        }
        s.draw(at: NSPoint(x: tx, y: r.midY - size.height / 2), withAttributes: attrs)
        buttons.append((r, action))
    }

    func drawSidebar() {
        buttons.removeAll()
        let x0 = bounds.width - sidebarWidth
        NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.17, alpha: 1).setFill()
        NSRect(x: x0, y: 0, width: sidebarWidth, height: bounds.height).fill()

        let left = x0 + 12
        let colW = (sidebarWidth - 24 - 6) / 2
        var y = bounds.height - 34

        text(About.gameName, left, y, size: 22, bold: true, color: NSColor(calibratedRed: 1, green: 0.75, blue: 0.3, alpha: 1))
        button("O grze", NSRect(x: x0 + sidebarWidth - 76, y: y + 2, width: 64, height: 22), .about)
        y -= 20
        let civsAlive = world.civs.filter { $0.alive }
        text("Rok \(world.year) · Ludność \(world.population) · Zwierzęta \(world.animals)", left, y, size: 11,
             color: NSColor(calibratedWhite: 0.8, alpha: 1))
        y -= 32

        // Sterowanie czasem
        var speedInfo = "Prędkość czasu: \(speed)×"
        if !paused && speed > 1 && realSpeed < Double(speed) * 0.9 {
            speedInfo += " (realnie ~\(Int(realSpeed.rounded()))×)"
        }
        text(speedInfo, left, y + 4, size: 11, color: NSColor(calibratedWhite: 0.8, alpha: 1))
        y -= 24
        let bw: CGFloat = (sidebarWidth - 24 - 24) / 5
        button(paused ? "▶︎" : "⏸", NSRect(x: left, y: y, width: bw, height: 24), selected: paused, .pause)
        for (k, s) in [1, 10, 100].enumerated() {
            button("\(s)×", NSRect(x: left + CGFloat(k + 1) * (bw + 6), y: y, width: bw, height: 24),
                   selected: speed == s && !paused, .speed(s))
        }
        button("Wpisz", NSRect(x: left + 4 * (bw + 6), y: y, width: bw, height: 24),
               selected: ![1, 10, 100].contains(speed) && !paused, .customSpeed)
        y -= 30
        text("Pędzel: \(brush)", left, y + 5, size: 12)
        button("−", NSRect(x: left + 72, y: y, width: 28, height: 24), .brushMinus)
        button("+", NSRect(x: left + 104, y: y, width: 28, height: 24), .brushPlus)
        button("Nowy świat", NSRect(x: left + 140, y: y, width: sidebarWidth - 24 - 140, height: 24), .newWorld)
        y -= 8

        for g in ToolGroup.allCases {
            y -= 20
            text(g.rawValue.uppercased(), left, y, size: 10, bold: true, color: NSColor(calibratedWhite: 0.6, alpha: 1))
            let tools = Tool.allCases.filter { $0.group == g }
            for (k, t) in tools.enumerated() {
                if k % 2 == 0 { y -= 28 }
                let bx = left + CGFloat(k % 2) * (colW + 6)
                button(t.label, NSRect(x: bx, y: y, width: colW, height: 24), selected: tool == t, swatch: t.swatch, .tool(t))
            }
        }

        // Cywilizacje
        y -= 26
        text("CYWILIZACJE (\(civsAlive.count))", left, y, size: 10, bold: true, color: NSColor(calibratedWhite: 0.6, alpha: 1))
        let top = civsAlive.sorted { $0.pop > $1.pop }.prefix(5)
        if top.isEmpty {
            y -= 17
            text("Postaw ludzi, elfy, krasnoludy lub orków.", left, y, size: 11, color: NSColor(calibratedWhite: 0.7, alpha: 1))
        }
        for c in top {
            y -= 17
            nsColor(c.color).setFill()
            NSBezierPath(roundedRect: NSRect(x: left, y: y + 2, width: 10, height: 10), xRadius: 2, yRadius: 2).fill()
            let war = c.enemies.isEmpty ? "" : " ⚔️"
            text("\(c.name) · \(c.race.name) · 👥\(c.pop) 🏠\(c.houses)\(war)", left + 16, y, size: 11)
        }

        // Kronika
        y -= 24
        text("KRONIKA", left, y, size: 10, bold: true, color: NSColor(calibratedWhite: 0.6, alpha: 1))
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10),
                                                    .foregroundColor: NSColor(calibratedWhite: 0.85, alpha: 1)]
        for e in world.events.suffix(8).reversed() {
            if y < 44 { break }
            let r = NSRect(x: left, y: y - 28, width: sidebarWidth - 24, height: 26)
            (e as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
            let h = (e as NSString).boundingRect(with: NSSize(width: sidebarWidth - 24, height: 26),
                                                 options: [.usesLineFragmentOrigin], attributes: attrs).height
            y -= max(14, min(26, ceil(h))) + 2
            _ = r
        }

        // Stopka z autorem
        let footer = "© \(About.year) \(About.author) · \(About.website.replacingOccurrences(of: "https://", with: ""))"
        button(footer, NSRect(x: left, y: 10, width: sidebarWidth - 24, height: 22), .website)
    }

    // MARK: Wejście

    func handle(_ a: Action) {
        switch a {
        case .tool(let t): tool = t
        case .pause: paused.toggle()
        case .speed(let s): speed = s; paused = false
        case .customSpeed: askSpeed()
        case .brushMinus: brush = max(1, brush - 1)
        case .brushPlus: brush = min(12, brush + 1)
        case .newWorld:
            world = World(width: GameView.mapW, height: GameView.mapH, seed: UInt64(Date().timeIntervalSince1970 * 1000))
        case .about: showAbout()
        case .website:
            if let url = URL(string: About.website) { NSWorkspace.shared.open(url) }
        }
        needsDisplay = true
    }

    func askSpeed() {
        mouseIsDown = false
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
        let r = alert.runModal()
        if r == .alertSecondButtonReturn, let url = URL(string: About.website) {
            NSWorkspace.shared.open(url)
        } else if r == .alertThirdButtonReturn, let url = URL(string: "mailto:\(About.email)") {
            NSWorkspace.shared.open(url)
        }
    }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        for (r, a) in buttons where r.contains(p) { handle(a); return }
        if let t = tileAt(p) {
            mouseIsDown = true
            mouseTile = t
            holdFrames = 0
            if tool.isBomb {
                drops.append((tool, t.0, t.1, brush, 14))
            } else {
                world.apply(tool, t.0, t.1, brush, first: true)
            }
        }
    }

    override func mouseDragged(with e: NSEvent) {
        mouseTile = tileAt(convert(e.locationInWindow, from: nil))
    }

    override func mouseUp(with e: NSEvent) { mouseIsDown = false }

    override func mouseMoved(with e: NSEvent) {
        mouseTile = tileAt(convert(e.locationInWindow, from: nil))
    }

    override func scrollWheel(with e: NSEvent) {
        if e.scrollingDeltaY > 0.5 { brush = min(12, brush + 1) }
        else if e.scrollingDeltaY < -0.5 { brush = max(1, brush - 1) }
    }

    override func keyDown(with e: NSEvent) {
        switch e.charactersIgnoringModifiers ?? "" {
        case " ": paused.toggle()
        case "[", "-": brush = max(1, brush - 1)
        case "]", "=", "+": brush = min(12, brush + 1)
        case "1": speed = 1
        case "2": speed = 10
        case "3": speed = 100
        case "4": speed = GameView.maxSpeed
        case "s", "S": askSpeed()
        case "n", "N": handle(.newWorld)
        default: super.keyDown(with: e)
        }
    }
}
