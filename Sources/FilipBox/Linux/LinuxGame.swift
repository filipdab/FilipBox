import Foundation

/// Wersja na Linuksa: stan gry, rysowanie ekranu do bufora i obsługa myszy oraz klawiatury.
/// Ta sama symulacja co na macOS (World, Renderer, zapis), interfejs w pikselowej czcionce.
final class LinuxGame {
    static let mapW = 192, mapH = 120, maxBrush = 30, maxSpeed = 500
    static let maxZoom = 8.0
    let sidebarW = 380
    let S = 2                                       // powiększenie czcionki

    var world: World
    let renderer: Renderer
    var frame: [UInt32] = []
    let cv = Canvas()
    let sound = SDLSound()
    let speaker = LinuxSpeaker()
    lazy var narrator = Narrator(speaker: speaker)

    var tool: Tool = .human
    var brush = 3
    var paused = false
    var speed = 1
    var realSpeed = 1.0
    var frameCount = 0
    var holdFrames = 0
    var drops: [(tool: Tool, x: Int, y: Int, brush: Int, left: Int)] = []
    var blastFx: [(x: Double, y: Double, r: Double, nuke: Bool, age: Int)] = []

    // Widok mapy
    var zoom = 1.0
    var cam = (x: Double(LinuxGame.mapW * Renderer.T) / 2, y: Double(LinuxGame.mapH * Renderer.T) / 2)

    // Wejście
    var mouse = (x: 0, y: 0)
    var leftDown = false, pressOnMap = false
    var rightDown = false, lastPan = (x: 0, y: 0)
    var click: (x: Int, y: Int)? = nil
    var clickUsed = false
    var uiRects: [(x: Int, y: Int, w: Int, h: Int)] = []
    var keysDown = Set<String>()
    var heroCursor: (x: Int, y: Int)? = nil
    var heroHint: (String, Int)? = nil
    var pickMode = false
    var draggingSlider = false
    var sliderRect = (x: 0, y: 0, w: 0, h: 0)
    var quit = false

    // Nakładki
    var showNarrator = false
    var showAbout = false
    var loadList: [URL]? = nil
    var prompt: (title: String, text: String, apply: (String) -> Void)? = nil
    var toast: (String, Int)? = nil

    init() {
        world = World(width: LinuxGame.mapW, height: LinuxGame.mapH, seed: UInt64(Date().timeIntervalSince1970 * 1000))
        renderer = Renderer(width: LinuxGame.mapW, height: LinuxGame.mapH)
        let d = UserDefaults.standard
        sound.muted = d.bool(forKey: "muted")
        if d.object(forKey: "volume") != nil { sound.volume = max(0, min(1, d.float(forKey: "volume"))) }
    }

    // MARK: Pętla gry

    func tick() {
        frameCount += 1
        updateControl()
        if !paused {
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
        if world.blasts.contains(where: { $0.nuke }) { sound.play(.nuke) }
        else if !world.blasts.isEmpty { sound.play(.boom, gain: min(1.3, 0.8 + 0.1 * Float(world.blasts.count))) }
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
        if let t = toast { toast = t.1 > 1 ? (t.0, t.1 - 1) : nil }
        if leftDown, pressOnMap, let p = heroCursor, world.controlled != nil { heroClick(p) }
        if leftDown, pressOnMap, heroCursor == nil, world.controlled == nil, let t = tileAt(mouse.x, mouse.y), !tool.oneShot {
            holdFrames += 1
            let every = tool.race != nil ? 5 : ((tool == .raise || tool == .lower) ? 3 : 1)
            if holdFrames % every == 0 { world.apply(tool, t.0, t.1, brush, first: false); sound.play(tool.sound) }
        }
        frame = renderer.render(world, frame: frameCount)
        sound.pump()
    }

    func updateControl() {
        guard let c = world.controlled, c.alive else { world.controlDX = 0; world.controlDY = 0; return }
        var dx = 0.0, dy = 0.0
        if keysDown.contains("left") { dx -= 1 }
        if keysDown.contains("right") { dx += 1 }
        if keysDown.contains("up") { dy -= 1 }
        if keysDown.contains("down") { dy += 1 }
        if dx != 0 && dy != 0 { dx *= 0.7071; dy *= 0.7071 }
        world.controlDX = dx; world.controlDY = dy
        if zoom > 1.01 && (dx != 0 || dy != 0) {
            let T = Double(Renderer.T)
            cam.x += (c.x * T - cam.x) * 0.15
            cam.y += (c.y * T - cam.y) * 0.15
            clampCam()
        }
    }

    // MARK: Mapa: układ i przeliczenia

    var area: (x: Int, y: Int, w: Int, h: Int) { (8, 8, max(50, cv.w - sidebarW - 16), max(50, cv.h - 16)) }
    var baseScale: Double { let a = area; return max(0.1, min(Double(a.w) / Double(renderer.pw), Double(a.h) / Double(renderer.ph))) }
    var scale: Double { baseScale * zoom }
    var origin: (x: Double, y: Double) {
        let a = area
        return (Double(a.x) + Double(a.w) / 2 - cam.x * scale, Double(a.y) + Double(a.h) / 2 - cam.y * scale)
    }

    func clampCam() {
        let a = area, s = scale
        let iw = Double(renderer.pw), ih = Double(renderer.ph)
        let hw = Double(a.w) / 2 / s, hh = Double(a.h) / 2 / s
        cam.x = hw * 2 >= iw ? iw / 2 : min(max(cam.x, hw), iw - hw)
        cam.y = hh * 2 >= ih ? ih / 2 : min(max(cam.y, hh), ih - hh)
    }

    func inArea(_ x: Int, _ y: Int) -> Bool { let a = area; return x >= a.x && y >= a.y && x < a.x + a.w && y < a.y + a.h }

    /// Punkt ekranu → współrzędne mapy w kafelkach (ułamkowe).
    func mapPoint(_ x: Int, _ y: Int) -> (Double, Double) {
        let o = origin, T = Double(Renderer.T)
        return ((Double(x) - o.x) / scale / T, (Double(y) - o.y) / scale / T)
    }

    func tileAt(_ x: Int, _ y: Int) -> (Int, Int)? {
        guard inArea(x, y) else { return nil }
        let (mx, my) = mapPoint(x, y)
        let tx = Int(floor(mx)), ty = Int(floor(my))
        return world.inb(tx, ty) ? (tx, ty) : nil
    }

    func screen(_ mx: Double, _ my: Double) -> (Int, Int) {
        let o = origin, T = Double(Renderer.T)
        return (Int(o.x + mx * T * scale), Int(o.y + my * T * scale))
    }

    func zoomBy(_ f: Double, at p: (x: Int, y: Int)) {
        let a = area
        let anchor = inArea(p.x, p.y) ? p : (a.x + a.w / 2, a.y + a.h / 2)
        let o = origin, s = scale
        let u = (Double(anchor.0) - o.x) / s, v = (Double(anchor.1) - o.y) / s
        zoom = min(LinuxGame.maxZoom, max(1, zoom * f))
        let ns = scale
        cam.x = u - (Double(anchor.0) - Double(a.x) - Double(a.w) / 2) / ns
        cam.y = v - (Double(anchor.1) - Double(a.y) - Double(a.h) / 2) / ns
        clampCam()
    }

    func pan(_ dx: Int, _ dy: Int) {
        cam.x -= Double(dx) / scale
        cam.y -= Double(dy) / scale
        clampCam()
    }

    // MARK: Rysowanie

    func draw() {
        cv.clear(0xFF14_171F)
        clampCam()
        uiRects.removeAll()
        drawMap()
        drawMapOverlays()
        drawSidebar()
        if let c = world.controlled, c.alive { drawHeroPanel(c) }
        if showNarrator { drawNarratorPanel() }
        if showAbout { drawAbout() }
        if loadList != nil { drawLoadList() }
        if prompt != nil { drawPrompt() }
        click = nil
        clickUsed = false
    }

    func drawMap() {
        let a = area, o = origin, s = scale
        let pw = renderer.pw, ph = renderer.ph
        guard frame.count == pw * ph else { return }
        let x0 = max(a.x, Int(o.x.rounded(.up))), x1 = min(a.x + a.w, Int(o.x + Double(pw) * s))
        let y0 = max(a.y, Int(o.y.rounded(.up))), y1 = min(a.y + a.h, Int(o.y + Double(ph) * s))
        guard x0 < x1, y0 < y1 else { return }
        var cols = [Int](repeating: 0, count: x1 - x0)
        for x in x0..<x1 { cols[x - x0] = min(pw - 1, max(0, Int((Double(x) - o.x) / s))) }
        for y in y0..<y1 {
            let sy = min(ph - 1, max(0, Int((Double(y) - o.y) / s)))
            let srow = sy * pw, drow = y * cv.w
            for x in x0..<x1 { cv.px[drow + x] = frame[srow + cols[x - x0]] | 0xFF00_0000 }
        }
        cv.frame(a.x - 1, a.y - 1, a.w + 2, a.h + 2, 0xFF2A_303C)
    }

    func drawMapOverlays() {
        let a = area
        let ts = scale * Double(Renderer.T)
        // pędzel
        if world.controlled == nil, inArea(mouse.x, mouse.y), let t = tileAt(mouse.x, mouse.y), loadList == nil, prompt == nil {
            let (cx, cy) = screen(Double(t.0) + 0.5, Double(t.1) + 0.5)
            cv.circle(cx, cy, Int((Double(tool.radius(brush: brush)) + 0.5) * ts), 0xFFFF_FFFF)
        }
        for d in drops {
            let (cx, cy) = screen(Double(d.x) + 0.5, Double(d.y) + 0.5)
            let k = Double(d.left) / 14
            let sh = Int((4 + (1 - k) * 8) * max(1, zoom / 2))
            cv.disc(cx, cy, sh / 2, 0xFF00_0000, 90)
            let by = cy - Int(k * 160)
            let size = Int(Double(d.tool == .nuke ? 9 : 6) * max(1, zoom / 2))
            cv.fill(cx - size / 2, by - size, size, size * 2, d.tool == .nuke ? 0xFFBF_E633 : 0xFF26_2626)
        }
        for b in blastFx {
            let life = b.nuke ? 40.0 : 16.0, t = Double(b.age) / life
            let (cx, cy) = screen(b.x, b.y)
            let r = Int(b.r * ts * (0.3 + 0.9 * t))
            if b.nuke && b.age < 6 { cv.fillA(a.x, a.y, a.w, a.h, 0xFFFF_FFFF, Int(150 * (1 - Double(b.age) / 6))) }
            cv.disc(cx, cy, r, b.nuke ? 0xFFFF_F2B3 : 0xFFFF_8C1A, Int(210 * (1 - t)))
        }
        for ar in world.arrows {
            let k = Double(ar.age) / 6
            let x = ar.x0 + (ar.x1 - ar.x0) * k, y = ar.y0 + (ar.y1 - ar.y0) * k
            let len = max(0.01, ((ar.x1 - ar.x0) * (ar.x1 - ar.x0) + (ar.y1 - ar.y0) * (ar.y1 - ar.y0)).squareRoot())
            let (sx, sy) = screen(x - (ar.x1 - ar.x0) / len * 0.9, y - (ar.y1 - ar.y0) / len * 0.9)
            let (ex, ey) = screen(x, y)
            cv.line(sx, sy, ex, ey, 0xFFF2_E6BF, thick: max(1, Int(ts * 0.18)))
        }
        if world.swing.age < 5, let c = world.controlled, c.alive {
            let sw = world.swing
            let ang = atan2(sw.ty - sw.y, sw.tx - sw.x)
            let (hx, hy) = screen(c.x, c.y - 0.4)
            let r = ts * 1.3, t = Double(sw.age) / 5
            for k in 0..<10 {
                let aa = ang - 1.2 + 2.4 * t + Double(k) * 0.08
                cv.fill(hx + Int(cos(aa) * r), hy + Int(sin(aa) * r), 2, 2, 0xFFFF_FFFF)
            }
        }
        // informacja o kafelku i przybliżeniu
        if let t = tileAt(mouse.x, mouse.y) {
            let i = world.idx(t.0, t.1)
            var info = world.terrain[i].name
            let o = Int(world.owner[i])
            if o >= 0 { info += " · " + world.civLabel(world.civs[o]) }
            label(info, a.x + 6, a.y + a.h - 28)
        }
        if zoom > 1.01 {
            let s = String(format: "%.1f× · 0 – cała mapa", zoom)
            label(s, a.x + a.w - Canvas.textW(s, scale: S) - 18, a.y + a.h - 28)
        }
        var topY = a.y + 6
        if paused { label("PAUZA (spacja)", a.x + 8, topY); topY += 30 }
        if world.controlled == nil {
            if tool == .control { label("Kliknij istotę na mapie, żeby nią sterować", a.x + 8, topY) }
            else if tool == .rename { label("Kliknij terytorium królestwa, żeby zmienić nazwę", a.x + 8, topY) }
        }
        if let h = heroHint, world.controlled != nil { label(h.0, a.x + a.w / 2 - Canvas.textW(h.0, scale: S) / 2, a.y + a.h - 62) }
        if pickMode, world.controlled != nil {
            let s = "Kliknij istotę, którą chcesz sterować · Esc – anuluj"
            label(s, a.x + a.w / 2 - Canvas.textW(s, scale: S) / 2, a.y + 40)
        }
        if let t = toast { label(t.0, a.x + a.w / 2 - Canvas.textW(t.0, scale: S) / 2, a.y + 8) }
    }

    func label(_ s: String, _ x: Int, _ y: Int) {
        let w = Canvas.textW(s, scale: S) + 12
        cv.fillA(x, y, w, 24, 0xFF00_0000, 150)
        cv.text(s, x + 6, y + 1, 0xFFFF_FFFF, scale: S)
    }

    // MARK: Elementy interfejsu (rysowanie i kliknięcie w jednym przebiegu)

    func hit(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> Bool {
        guard let c = click, !clickUsed, c.x >= x, c.y >= y, c.x < x + w, c.y < y + h else { return false }
        clickUsed = true
        return true
    }

    @discardableResult
    func button(_ s: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, sel: Bool = false, icon: Tool? = nil, small: Bool = false) -> Bool {
        let hover = mouse.x >= x && mouse.y >= y && mouse.x < x + w && mouse.y < y + h
        cv.box(x, y, w, h, sel ? 0xFFF2_9E2E : (hover ? 0xFF3A_3F4C : 0xFF2C_303A))
        var tx = x + 6
        if let t = icon {
            cv.blit(ToolIcons.pixels(t), ToolIcons.size, ToolIcons.size, x + 4, y + (h - 16) / 2)
            tx = x + 24
        }
        let sc = small ? 1 : S
        let tw = Canvas.textW(s, scale: sc)
        if icon == nil { tx = max(x + 4, x + (w - tw) / 2) }
        cv.text(s, tx, y + (h - 14 * sc / 2) / 2 - 2 * sc, sel ? 0xFF10_1010 : 0xFFF0_F0F0, scale: sc, maxW: x + w - 4 - tx)
        return hit(x, y, w, h)
    }

    func header(_ s: String, _ x: Int, _ y: Int, _ c: UInt32 = 0xFF99_A0AA) { cv.text(s, x, y, c, scale: S) }

    /// Usuwa znaki, których czcionka nie zna (np. emoji w kronice).
    func clean(_ s: String) -> String {
        String(s.unicodeScalars.filter { $0.value < 0x2190 || [0x2190, 0x2192, 0x2026, 0x2713, 0x2694, 0x201E, 0x201D, 0x2013, 0x2014].contains($0.value) }
            .map(Character.init).filter { !($0.unicodeScalars.first.map { $0.value == 0xFE0F } ?? false) })
            .trimmingCharacters(in: .whitespaces)
    }

    func drawSidebar() {
        let x0 = cv.w - sidebarW
        cv.fill(x0, 0, sidebarW, cv.h, 0xFF1F_212B)
        uiRects.append((x0, 0, sidebarW, cv.h))
        let L = x0 + 12, inner = sidebarW - 24, colW = (inner - 6) / 2
        var y = 10
        cv.text(About.gameName, L, y + 2, 0xFFFF_BF4D, scale: S)
        if button("Nowy świat", x0 + sidebarW - 232, y, 136, 26) { newWorld() }
        if button("O grze", x0 + sidebarW - 92, y, 80, 26) { showAbout.toggle() }
        y += 36
        cv.text("Rok \(world.year) · \(world.population) os. · \(world.animals) zw.", L, y, 0xFFCC_CCCC, scale: S, maxW: inner)
        y += 26
        if button("Zapisz świat", L, y, colW, 26) { saveWorld() }
        if button("Wczytaj", L + colW + 6, y, colW, 26) { openLoadList() }
        y += 34
        var info = "Czas: \(speed)×"
        if !paused && speed > 1 && realSpeed < Double(speed) * 0.9 { info += " (realnie ~\(Int(realSpeed.rounded()))×)" }
        cv.text(info, L, y, 0xFFCC_CCCC, scale: S, maxW: inner)
        y += 24
        let bw = (inner - 24) / 5
        if button(paused ? ">" : "II", L, y, bw, 26, sel: paused) { paused.toggle() }
        for (k, s) in [1, 10, 100].enumerated() where button("\(s)×", L + (k + 1) * (bw + 6), y, bw, 26, sel: speed == s && !paused) {
            speed = s; paused = false
        }
        if button("Wpisz", L + 4 * (bw + 6), y, bw, 26, sel: ![1, 10, 100].contains(speed) && !paused) { askSpeed() }
        y += 34
        cv.text("Pędzel: \(brush)", L, y + 4, 0xFFCC_CCCC, scale: S)
        // suwak pędzla
        let sx = L + 130, swd = inner - 130 - 64
        sliderRect = (sx, y, swd, 26)
        cv.fill(sx, y + 11, swd, 4, 0xFF40_4040)
        let k = Double(brush - 1) / Double(LinuxGame.maxBrush - 1)
        cv.fill(sx, y + 11, Int(Double(swd) * k), 4, 0xFFF2_9E2E)
        cv.fill(sx + Int(Double(swd) * k) - 5, y + 6, 10, 14, 0xFFFF_FFFF)
        if button("-", L + inner - 58, y, 26, 26) { brush = max(1, brush - 1) }
        if button("+", L + inner - 28, y, 26, 26) { brush = min(LinuxGame.maxBrush, brush + 1) }
        y += 34
        if button(sound.muted ? "Dźwięk: wył. (M)" : "Dźwięk: wł. (M)", L, y, colW + 30, 26, sel: sound.muted) { toggleSound() }
        cv.text("\(Int((sound.volume * 100).rounded()))%", L + colW + 40, y + 4, 0xFFCC_CCCC, scale: S)
        if button("-", L + inner - 58, y, 26, 26) { setVolume(sound.volume - 0.1) }
        if button("+", L + inner - 28, y, 26, 26) { setVolume(sound.volume + 0.1) }
        y += 34
        if button(narrator.settings.on ? "Narrator: wł." : "Narrator: wył.", L, y, colW, 26, sel: narrator.settings.on) {
            narrator.update { $0.on.toggle() }
        }
        if button(showNarrator ? "Ustawienia ✓" : "Ustawienia", L + colW + 6, y, colW, 26, sel: showNarrator) { showNarrator.toggle() }
        y += 32

        for g in ToolGroup.allCases {
            header(g.rawValue.uppercased(), L, y)
            y += 22
            let tools = Tool.allCases.filter { $0.group == g }
            for (k, t) in tools.enumerated() {
                if k % 2 == 0 && k > 0 { y += 28 }
                if button(shortLabel(t), L + (k % 2) * (colW + 6), y, colW, 26, sel: tool == t, icon: t) { tool = t }
            }
            y += 32
        }

        // Królestwa i wojny
        let alive = world.civs.filter { $0.alive }
        let avail = cv.h - 44 - y
        var warRows = min(3, world.wars.count)
        while warRows > 0 && avail < 48 + 26 + warRows * 24 { warRows -= 1 }
        let fit = max(0, min(5, (avail - 24 - (warRows > 0 ? 26 + warRows * 24 : 0)) / 24))
        if fit > 0 || alive.isEmpty { header("KRÓLESTWA (\(alive.count))", L, y) }
        y += 24
        if fit > 0 || alive.isEmpty { y += 0 } else { y -= 24 }
        if alive.isEmpty { cv.text("Postaw ludzi, elfy...", L, y, 0xFFAA_AAAA, scale: S); y += 24 }
        for c in alive.sorted(by: { $0.pop > $1.pop }).prefix(fit) {
            cv.box(L, y + 4, 12, 12, c.color | 0xFF00_0000)
            let war = c.enemies.isEmpty ? "" : " ⚔\(c.enemies.count)"
            cv.text("\(c.name) \(c.pop) os.\(war)", L + 18, y, 0xFFEE_EEEE, scale: S, maxW: inner - 18)
            if hit(L, y, inner, 22) { askRename(c.id) }
            y += 24
        }
        if warRows > 0 {
            y += 2
            header("WOJNY (\(world.wars.count)) · klik: front", L, y, 0xFFFF_7366)
            y += 24
            for w in world.wars.sorted(by: { $0.since > $1.since }).prefix(warRows) {
                let a = world.civs[w.a], d = world.civs[w.d]
                cv.box(L, y + 4, 12, 12, a.color | 0xFF00_0000)
                cv.box(L + 14, y + 4, 12, 12, d.color | 0xFF00_0000)
                cv.text("\(a.name)→\(d.name) \(w.lossA):\(w.lossD)", L + 32, y, 0xFFEE_EEEE, scale: S, maxW: inner - 32)
                if hit(L, y, inner, 22), let i = world.wars.firstIndex(of: w) { focusWar(i) }
                y += 24
            }
        }
        // Kronika (ile się zmieści)
        if cv.h - 44 - y > 50 {
            y += 4
            header("KRONIKA", L, y)
            y += 24
            for e in world.events.reversed() {
                if y > cv.h - 64 { break }
                cv.text(clean(e), L, y, 0xFFD0_D0D0, scale: 1, maxW: inner)
                y += 14
            }
        }
        let footer = "© \(About.year) \(About.author) · " + About.website.replacingOccurrences(of: "https://", with: "")
        button(footer, L, cv.h - 34, inner, 26)
    }

    func shortLabel(_ t: Tool) -> String {
        switch t {
        case .bless: return "Błogosław."
        case .control: return "Steruj"
        case .rename: return "Nazwa"
        case .cluster: return "Kasetowa"
        case .nuke: return "Atomowa"
        case .earthquake: return "Trzęsienie"
        case .raise: return "Podnieś ląd"
        default: return t.label
        }
    }

    // MARK: Panel postaci

    func drawHeroPanel(_ c: Creature) {
        let a = area
        let w = min(500, a.w - 16), x = a.x + 8, top = a.y + (paused ? 40 : 8)
        let h = 476
        uiRects.append((x, top, w, h))
        cv.fillA(x, top, w, h, 0xFF12_141C, 225)
        cv.frame(x, top, w, h, 0xFFFF_D133)
        let L = x + 10, inner = w - 20
        var y = top + 8
        let gray: UInt32 = 0xFF99_A0AA
        var who = (c.name.isEmpty ? c.race.name : c.name) + " · " + c.race.name
        if c.civ >= 0 && c.civ < world.civs.count { who += " · " + world.civs[c.civ].name }
        cv.text(who, L, y, 0xFFFF_FFFF, scale: S, maxW: inner - 90)
        if button("Imię", L + inner - 80, y, 80, 24) { askHeroName(c) }
        y += 30
        let k = max(0, min(1, c.hp / c.maxHp))
        cv.fill(L, y + 6, inner - 220, 10, 0xFF40_4040)
        cv.fill(L, y + 6, Int(Double(inner - 220) * k), 10, k > 0.5 ? 0xFF4C_C060 : 0xFFD0_4040)
        cv.text("♥ \(Int(max(0, c.hp)))/\(Int(c.maxHp))", L + inner - 210, y, 0xFFEE_EEEE, scale: S)
        if button("Ulecz", L + inner - 80, y, 80, 24) { c.hp = c.maxHp; c.sick = 0; sound.play(.bless) }
        y += 30
        header("CECHY · wiek \(Int(c.age) / TICKS_PER_YEAR) lat", L, y, gray)
        if button(c.immortal ? "Nieśmiert. ✓" : "Nieśmiert.", L + inner - 160, y - 2, 160, 24, sel: c.immortal) { c.immortal.toggle() }
        y += 28
        let cw = inner / 3
        for (n, (name, v)) in [("Siła", c.strength), ("Zręcz.", c.agility), ("Wytrz.", c.toughness)].enumerated() {
            let cx = L + n * cw
            cv.text("\(name) \(v)", cx, y, 0xFFEE_EEEE, scale: S)
            if button("-", cx + cw - 52, y - 2, 22, 24) { stat(c, n, -1) }
            if button("+", cx + cw - 28, y - 2, 22, 24) { stat(c, n, 1) }
        }
        y += 28
        cv.text("Atak \(Int(c.attackPower)) · Obrona \(Int(c.defense * 100))% · Szybk. " + String(format: "%.2f", c.speed / c.race.speed),
                L, y, 0xFFCC_CCCC, scale: S, maxW: inner)
        y += 28
        header("BROŃ", L, y, gray); y += 24
        let bw = (inner - 8) / 3
        for (n, wpn) in Weapon.allCases.enumerated() {
            if n == 3 { y += 28 }
            if button(wpn.name, L + (n % 3) * (bw + 4), y, bw, 26, sel: c.weapon == wpn) { c.weapon = wpn }
        }
        y += 32
        header("ZBROJA", L, y, gray); y += 24
        let aw = (inner - 12) / 4
        for (n, ar) in ArmorKind.allCases.enumerated() where button(ar.name, L + n * (aw + 4), y, aw, 26, sel: c.armor == ar) { c.armor = ar }
        y += 30
        if button(c.shield ? "Tarcza ✓" : "Tarcza", L, y, 120, 26, sel: c.shield) { c.shield.toggle() }
        cv.text("Drewno \(c.wood) Kamień \(c.stone) Piasek \(c.sand)", L + 128, y + 4, 0xFFCC_CCCC, scale: 1, maxW: inner - 128)
        y += 32
        cv.text("Mikstury: \(c.potions)", L, y + 2, 0xFFEE_EEEE, scale: S)
        if button("+1", L + 170, y, 50, 26) { c.potions = min(99, c.potions + 1) }
        if button("Wypij (Q)", L + 228, y, inner - 228, 26) { if !world.heroDrink(c) { toastMsg("Brak mikstur") } }
        y += 32
        let hw = (inner - 4) / 2
        if button(c.weapon == .bow ? "Strzał (F)" : "Atak (F)", L, y, hw, 26) { world.controlAttack = true }
        if button(c.weapon == .torch ? "Podpal (G)" : "Burz/ścinaj (G)", L + hw + 4, y, hw, 26) { world.controlWork = true }
        y += 32
        let pw = (inner - 8) / 3
        if button(pickMode ? "Kliknij…" : "Wybierz inną", L, y, pw, 26, sel: pickMode) { pickMode.toggle() }
        if button("Najbliższa", L + pw + 4, y, pw, 26) { nextHero() }
        if button("Puść (Esc)", L + 2 * (pw + 4), y, pw, 26) { releaseControl() }
        y += 30
        for (n, o) in world.heroNeighbours(c, 3).enumerated() {
            let nm = o.name.isEmpty ? o.race.name : o.name
            if button("\(nm) \(Int(world.dist(c, o).rounded()))m", L + n * (pw + 4), y, pw, 26) { pickMode = false; world.takeControl(o) }
        }
        y += 32
        cv.text("Lewy przycisk: cios / burzenie / kopanie · WASD: ruch", L, y, gray, scale: 1, maxW: inner)
    }

    func stat(_ c: Creature, _ which: Int, _ d: Int) {
        switch which {
        case 0: c.strength = max(1, min(20, c.strength + d))
        case 1: c.agility = max(1, min(20, c.agility + d))
        default:
            let before = c.maxHp
            c.toughness = max(1, min(20, c.toughness + d))
            c.hp = min(c.maxHp, c.hp * c.maxHp / before)
        }
    }

    // MARK: Narrator

    func drawNarratorPanel() {
        let a = area
        let w = 420, x = a.x + a.w - w - 8, top = a.y + 8
        let h = 310
        uiRects.append((x, top, w, h))
        cv.fillA(x, top, w, h, 0xFF12_141C, 230)
        cv.frame(x, top, w, h, 0xFF80_C0FF)
        let L = x + 10, inner = w - 20
        let n = narrator.settings
        var y = top + 8
        cv.text("Narrator", L, y, 0xFFFF_FFFF, scale: S)
        if button(n.on ? "Włączony" : "Wyłączony", L + inner - 220, y - 2, 120, 26, sel: n.on) { narrator.update { $0.on.toggle() } }
        if button("Zamknij", L + inner - 92, y - 2, 92, 26) { showNarrator = false }
        y += 34
        for k in Narr.allCases {
            let on = n.kinds.contains(k)
            if button((on ? "[x] " : "[ ] ") + k.label, L, y, inner, 26, sel: on) {
                narrator.update { s in if s.kinds.contains(k) { s.kinds.remove(k) } else { s.kinds.insert(k) } }
            }
            y += 30
        }
        cv.text("Tempo " + String(format: "%.1f", n.rate) + "×", L, y + 4, 0xFFEE_EEEE, scale: S)
        if button("-", L + 140, y, 26, 26) { narrator.update { $0.rate -= 0.1 } }
        if button("+", L + 170, y, 26, 26) { narrator.update { $0.rate += 0.1 } }
        y += 30
        cv.text("Głośność \(Int((n.volume * 100).rounded()))%", L, y + 4, 0xFFEE_EEEE, scale: S)
        if button("-", L + 200, y, 26, 26) { narrator.update { $0.volume -= 0.1 } }
        if button("+", L + 230, y, 26, 26) { narrator.update { $0.volume += 0.1 } }
        y += 32
        if button("Sprawdź głos", L, y, 170, 26) { narrator.test() }
        y += 34
        let note = narrator.available ? "Głos: \(speaker.toolName)" : "Brak syntezatora: zainstaluj speech-dispatcher lub espeak-ng"
        cv.text(note, L, y, 0xFF99_A0AA, scale: 1, maxW: inner)
    }

    func focusWar(_ i: Int) {
        guard i >= 0 && i < world.wars.count, let (a, b) = world.frontTarget(world.wars[i]) else { return }
        let T = Double(Renderer.T)
        zoom = max(zoom, 3)
        cam = (Double(a.x + b.x) / 2 * T + T / 2, Double(a.y + b.y) / 2 * T + T / 2)
        clampCam()
    }

    // MARK: Okna: o grze, wczytywanie, pole tekstowe

    func overlayBox(_ w: Int, _ h: Int) -> (Int, Int) {
        let x = (cv.w - sidebarW) / 2 - w / 2, y = cv.h / 2 - h / 2
        uiRects.append((0, 0, cv.w, cv.h))                 // okno modalne łapie wszystkie kliknięcia
        cv.fillA(0, 0, cv.w, cv.h, 0xFF00_0000, 120)
        cv.fill(x, y, w, h, 0xFF1C_1F29)
        cv.frame(x, y, w, h, 0xFFFF_BF4D)
        return (x, y)
    }

    func drawAbout() {
        let (x, y) = overlayBox(560, 220)
        cv.text("\(About.gameName) \(About.version)", x + 16, y + 14, 0xFFFF_BF4D, scale: 3)
        cv.text("Sandbox, w którym jesteś bogiem.", x + 16, y + 60, 0xFFEE_EEEE, scale: S)
        cv.text("Autor: \(About.author) · \(About.website)", x + 16, y + 90, 0xFFEE_EEEE, scale: S)
        cv.text("© \(About.year) \(About.author)", x + 16, y + 120, 0xFFAA_AAAA, scale: S)
        if button("OK", x + 560 - 110, y + 220 - 44, 94, 30) { showAbout = false }
    }

    func drawLoadList() {
        guard let list = loadList else { return }
        let h = 110 + max(1, min(10, list.count)) * 32
        let (x, y) = overlayBox(620, h)
        cv.text("Wczytaj świat", x + 16, y + 14, 0xFFFF_BF4D, scale: S)
        cv.text(LinuxGame.savesFolder.path, x + 16, y + 42, 0xFF99_A0AA, scale: 1, maxW: 590)
        var yy = y + 62
        if list.isEmpty { cv.text("Nie ma jeszcze zapisów.", x + 16, yy, 0xFFEE_EEEE, scale: S) }
        for u in list.prefix(10) {
            if button(u.deletingPathExtension().lastPathComponent, x + 16, yy, 588, 28) { loadWorld(u) }
            yy += 32
        }
        if button("Anuluj", x + 620 - 120, y + h - 42, 104, 30) { loadList = nil }
    }

    func drawPrompt() {
        guard let p = prompt else { return }
        let (x, y) = overlayBox(560, 170)
        cv.text(p.title, x + 16, y + 14, 0xFFFF_BF4D, scale: S, maxW: 528)
        cv.fill(x + 16, y + 52, 528, 34, 0xFF0E_1016)
        cv.frame(x + 16, y + 52, 528, 34, 0xFF60_6470)
        let caret = (frameCount / 15) % 2 == 0 ? "_" : ""
        cv.text(p.text + caret, x + 24, y + 58, 0xFFFF_FFFF, scale: S, maxW: 512)
        if button("OK (Enter)", x + 300, y + 112, 120, 32) { finishPrompt(true) }
        if button("Anuluj", x + 428, y + 112, 116, 32) { finishPrompt(false) }
    }

    func finishPrompt(_ ok: Bool) {
        guard let p = prompt else { return }
        prompt = nil
        if ok { p.apply(p.text) }
    }

    func askSpeed() {
        prompt = ("Przyspieszenie czasu (1–\(LinuxGame.maxSpeed))", "\(speed)", { [weak self] t in
            guard let self = self, let v = Int(t.trimmingCharacters(in: .whitespaces)) else { return }
            self.speed = max(1, min(LinuxGame.maxSpeed, v)); self.paused = false
        })
    }

    func askRename(_ id: Int) {
        guard id >= 0 && id < world.civs.count else { return }
        prompt = ("Nowa nazwa królestwa \(world.civs[id].name)", world.civs[id].name, { [weak self] t in
            let name = String(t.trimmingCharacters(in: .whitespaces).prefix(28))
            if !name.isEmpty { self?.world.renameCiv(id, to: name) }
        })
    }

    func askHeroName(_ c: Creature) {
        prompt = ("Imię postaci", c.name, { t in
            let name = String(t.trimmingCharacters(in: .whitespaces).prefix(24))
            if !name.isEmpty { c.name = name }
        })
    }

    func toastMsg(_ s: String) { toast = (s, 90) }

    // MARK: Akcje

    func newWorld() {
        world = World(width: LinuxGame.mapW, height: LinuxGame.mapH, seed: UInt64(Date().timeIntervalSince1970 * 1000))
        drops.removeAll(); blastFx.removeAll(); pickMode = false
    }

    func toggleSound() {
        sound.muted.toggle()
        UserDefaults.standard.set(sound.muted, forKey: "muted")
        if !sound.muted { sound.play(.click) }
    }

    func setVolume(_ v: Float) {
        sound.volume = max(0, min(1, (v * 10).rounded() / 10))
        UserDefaults.standard.set(sound.volume, forKey: "volume")
    }

    static var savesFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".local/share")
        let dir = base.appendingPathComponent("FilipBox/Zapisy", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func saveWorld() {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = LinuxGame.savesFolder.appendingPathComponent("Świat rok \(world.year) – \(f.string(from: Date())).filipbox")
        do {
            try world.save(to: url)
            world.log("💾 Zapisano świat")
            sound.play(.save)
            toastMsg("Zapisano: \(url.deletingPathExtension().lastPathComponent)")
        } catch {
            toastMsg("Nie udało się zapisać: \(error.localizedDescription)")
        }
    }

    func openLoadList() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: LinuxGame.savesFolder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        loadList = files.filter { $0.pathExtension == "filipbox" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
    }

    func loadWorld(_ url: URL) {
        loadList = nil
        do {
            world = try World.load(from: url)
            drops.removeAll(); blastFx.removeAll(); zoom = 1; clampCam(); pickMode = false
            sound.play(.save)
        } catch {
            toastMsg("Nie udało się wczytać: \(error.localizedDescription)")
        }
    }

    func releaseControl() {
        pickMode = false
        heroCursor = nil
        if world.controlled != nil { world.takeControl(nil); world.log("🎮 Puszczasz ludzika wolno") }
        keysDown.removeAll()
    }

    func nextHero() {
        pickMode = false
        guard let c = world.controlled, let o = world.heroNeighbours(c, 1).first else { return }
        world.takeControl(o)
    }

    func heroClick(_ p: (x: Int, y: Int)) {
        guard let c = world.controlled, c.alive, tileAt(p.x, p.y) != nil else { return }
        let (mx, my) = mapPoint(p.x, p.y)
        world.rebuildGrid()
        if let msg = world.heroClick(c, mx, my), heroHint == nil || heroHint!.0 != msg { heroHint = (msg, 60) }
    }

    // MARK: Wejście (wywoływane z pętli SDL)

    func mouseDown(_ x: Int, _ y: Int, button b: Int) {
        mouse = (x, y)
        if b == 3 { rightDown = true; lastPan = (x, y); return }
        guard b == 1 else { return }
        leftDown = true
        pressOnMap = false
        let inUI = uiRects.contains { x >= $0.x && y >= $0.y && x < $0.x + $0.w && y < $0.y + $0.h }
        if !inUI || prompt != nil || loadList != nil || showAbout {
            if prompt == nil && loadList == nil && !showAbout { mapPress(x, y) } else { click = (x, y) }
            return
        }
        let sr = sliderRect
        if x >= sr.x && x < sr.x + sr.w && y >= sr.y && y < sr.y + sr.h { draggingSlider = true; setBrush(x); return }
        click = (x, y)
    }

    func setBrush(_ x: Int) {
        let k = max(0, min(1, Double(x - sliderRect.x) / Double(max(1, sliderRect.w))))
        brush = 1 + Int((k * Double(LinuxGame.maxBrush - 1)).rounded())
    }

    func mapPress(_ x: Int, _ y: Int) {
        guard let t = tileAt(x, y) else { return }
        pressOnMap = true
        holdFrames = 0
        if let c = world.controlled, c.alive {
            if pickMode {
                let (mx, my) = mapPoint(x, y)
                world.rebuildGrid()
                if let o = world.nearest(mx, my, 2.5, { $0 !== c }) { world.takeControl(o); pickMode = false; sound.play(.click) }
                pressOnMap = false
                return
            }
            heroCursor = (x, y)
            heroClick((x, y))
            return
        }
        if tool == .control || tool == .rename {
            pressOnMap = false
            sound.play(.click)
            world.rebuildGrid()
            let mx = Double(t.0) + 0.5, my = Double(t.1) + 0.5
            if tool == .control {
                if let c = world.nearest(mx, my, 2.5, { _ in true }) { world.takeControl(c) }
            } else {
                var id = Int(world.owner[world.idx(t.0, t.1)])
                if id < 0, let c = world.nearest(mx, my, 2.5, { $0.civ >= 0 }) { id = c.civ }
                if id >= 0 { askRename(id) }
            }
            return
        }
        if tool.isBomb { drops.append((tool, t.0, t.1, brush, 14)) } else { world.apply(tool, t.0, t.1, brush, first: true) }
        sound.play(tool.sound)
        if tool == .volcano { sound.play(.boom) }
    }

    func mouseUp(button b: Int) {
        if b == 3 { rightDown = false; return }
        if b == 1 { leftDown = false; pressOnMap = false; heroCursor = nil; draggingSlider = false }
    }

    func mouseMove(_ x: Int, _ y: Int) {
        if rightDown { pan(x - lastPan.x, y - lastPan.y); lastPan = (x, y) }
        if draggingSlider { setBrush(x) }
        if heroCursor != nil { heroCursor = (x, y) }
        mouse = (x, y)
    }

    func wheel(_ dx: Int, _ dy: Int, shift: Bool, alt: Bool) {
        if alt { brush = max(1, min(LinuxGame.maxBrush, brush + (dy > 0 ? 1 : -1))); return }
        if shift || dx != 0 { pan((shift ? dy : dx) * 40, 0); return }
        if dy != 0 { zoomBy(dy > 0 ? 1.2 : 1 / 1.2, at: mouse) }
    }

    func textInput(_ s: String) {
        guard prompt != nil else { return }
        if prompt!.text.count < 40 { prompt!.text += s }
    }

    /// Klawisz (nazwa jak w SDL: „a”, „Space”, „Left”, „Escape”, „Return”, „Tab”…).
    func keyDown(_ key: String, ctrl: Bool) {
        if prompt != nil {
            switch key {
            case "Return", "Keypad Enter": finishPrompt(true)
            case "Escape": finishPrompt(false)
            case "Backspace": if !prompt!.text.isEmpty { prompt!.text.removeLast() }
            default: break
            }
            return
        }
        if loadList != nil || showAbout { if key == "Escape" { loadList = nil; showAbout = false }; return }
        if ctrl {
            if key == "S" { saveWorld() } else if key == "O" { openLoadList() } else if key == "Q" { quit = true }
            return
        }
        let controlled = world.controlled != nil
        let dirs: [String: String] = ["Left": "left", "Right": "right", "Up": "up", "Down": "down"]
        let wasd: [String: String] = ["W": "up", "A": "left", "S": "down", "D": "right"]
        if let d = dirs[key] ?? (controlled ? wasd[key] : nil) {
            if controlled { keysDown.insert(d) }
            else {
                switch d {
                case "left": pan(40, 0)
                case "right": pan(-40, 0)
                case "up": pan(0, 40)
                default: pan(0, -40)
                }
            }
            return
        }
        if key == "Escape" { if pickMode { pickMode = false } else { releaseControl() }; return }
        if controlled {
            switch key {
            case "F", "E": world.controlAttack = true; return
            case "G": world.controlWork = true; return
            case "Q": if let c = world.controlled, !world.heroDrink(c) { toastMsg("Brak mikstur") }; return
            case "Tab": nextHero(); return
            default: break
            }
        }
        switch key {
        case "Space": paused.toggle()
        case "[", "-": brush = max(1, brush - 1)
        case "]", "=": brush = min(LinuxGame.maxBrush, brush + 1)
        case "1": speed = 1
        case "2": speed = 10
        case "3": speed = 100
        case "4": speed = LinuxGame.maxSpeed
        case "0": zoom = 1; clampCam()
        case "S": askSpeed()
        case "N": newWorld()
        case "M": toggleSound()
        default: break
        }
    }

    func keyUp(_ key: String) {
        let m: [String: String] = ["Left": "left", "Right": "right", "Up": "up", "Down": "down", "W": "up", "A": "left", "S": "down", "D": "right"]
        if let d = m[key] { keysDown.remove(d) }
    }
}
