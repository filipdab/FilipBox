import Foundation

@inline(__always) func rgb(_ r: Int, _ g: Int, _ b: Int) -> UInt32 {
    0xFF00_0000 | (UInt32(max(0, min(255, r))) << 16) | (UInt32(max(0, min(255, g))) << 8) | UInt32(max(0, min(255, b)))
}

@inline(__always) func shade(_ c: UInt32, _ n: Int) -> UInt32 {
    rgb(Int((c >> 16) & 255) + n, Int((c >> 8) & 255) + n, Int(c & 255) + n)
}

/// Pikselowy szablon zapisany jako tekst: każdy znak to rodzaj piksela, „.” = przezroczysty.
private struct Sprite {
    let w: Int, h: Int
    let data: [UInt8]
    init(_ rows: [String]) {
        h = rows.count
        w = rows.first?.count ?? 0
        data = rows.flatMap { Array($0.utf8) }
    }
    @inline(__always) func at(_ x: Int, _ y: Int) -> UInt8 { data[y * w + x] }
}

private let DOT = UInt8(ascii: ".")
private let cL = UInt8(ascii: "L"), cM = UInt8(ascii: "M"), cD = UInt8(ascii: "D"), cT = UInt8(ascii: "T")
private let cS = UInt8(ascii: "S"), cR = UInt8(ascii: "R"), cr = UInt8(ascii: "r"), cC = UInt8(ascii: "C")
private let cW = UInt8(ascii: "W"), cw = UInt8(ascii: "w"), cP = UInt8(ascii: "P"), cF = UInt8(ascii: "F")
private let cH = UInt8(ascii: "H"), cK = UInt8(ascii: "K"), cA = UInt8(ascii: "A"), cB = UInt8(ascii: "B")
private let cE = UInt8(ascii: "E"), cG = UInt8(ascii: "G")

// Kafelki 6×6
private let roundTree = Sprite([
    "..LM..",
    ".LLMM.",
    "LLMMMD",
    ".MMMD.",
    "..TT..",
    "..SS..",
])
private let pineTree = Sprite([
    "..LD..",
    ".LMMD.",
    "..MD..",
    ".LMMD.",
    "LMMMDD",
    "..TT..",
])
private let peak = Sprite([
    "..LD..",
    ".LLMD.",
    ".LMMD.",
    "LLMMDD",
    "LMMMDD",
    "MMMDDD",
])
private let hillBump = Sprite([
    "......",
    "......",
    "..LL..",
    ".LMMD.",
    "LMMMMD",
    "......",
])
private let house = Sprite([
    "..RR.C",
    ".RRRRC",
    "rrrrrr",
    ".WwWW.",
    ".WDWw.",
    ".WDWW.",
])
private let hallA = Sprite([
    ".PFF..",
    ".P....",
    "S.SS.S",
    "SSSSSS",
    "SwSSwS",
    "SSDDSS",
])
private let hallB = Sprite([
    ".PF...",
    ".PFF..",
    "S.SS.S",
    "SSSSSS",
    "SwSSwS",
    "SSDDSS",
])

// Istoty
private let personA = Sprite([".H.", ".K.", "ABA", ".B.", "L.L"])
private let personB = Sprite([".H.", ".K.", "ABA", ".B.", ".L."])
private let sheepA = Sprite([".WW.", "WWWK", ".L.L"])
private let sheepB = Sprite([".WW.", "WWWK", "L.L."])
private let wolfA = Sprite(["...E", "TGGE", ".L.L"])
private let wolfB = Sprite(["...E", "TGGE", "L.L."])
private let marker = Sprite(["YYY", ".Y."])

/// Rysuje świat do bufora pikseli (każdy kafelek = 6×6 pikseli, styl pixel-art).
final class Renderer {
    static let T = 6
    let pw: Int, ph: Int
    private var pixels: [UInt32]
    private let jitter: [UInt8]
    private let tileHash: [Int]

    init(width: Int, height: Int) {
        pw = width * Renderer.T
        ph = height * Renderer.T
        pixels = Array(repeating: 0, count: pw * ph)
        var j = [UInt8](repeating: 0, count: pw * ph)
        for p in 0..<(pw * ph) { j[p] = UInt8(hash2(p % pw, p / pw, 4242) * 255) }
        jitter = j
        var th = [Int](repeating: 0, count: width * height)
        for i in 0..<(width * height) { th[i] = Int(hash2(i % width, i / width, 77) * 65535) }
        tileHash = th
    }

    // MARK: Teren

    @inline(__always) private func water(_ deep: Bool, _ j: Int, _ gx: Int, _ gy: Int, _ frame: Int) -> UInt32 {
        let base = deep ? rgb(26, 56, 124) : rgb(46, 102, 182)
        let n = ((j & 15) - 8) / 3
        // Przesuwające się grzbiety fal.
        let k = (gx + gy * 3 + frame / 3) % (deep ? 47 : 31)
        if k == 0 || k == 1 { return shade(base, 26) }
        return shade(base, n)
    }

    private func terrainPixel(_ t: Terrain, _ j: Int, _ px: Int, _ py: Int, _ gx: Int, _ gy: Int,
                              _ h: Int, _ frame: Int) -> UInt32 {
        let n = (j & 15) - 8
        switch t {
        case .deepWater: return water(true, j, gx, gy, frame)
        case .water: return water(false, j, gx, gy, frame)
        case .sand:
            let c = shade(rgb(222, 204, 142), n / 2)
            return j > 238 ? shade(c, -30) : c
        case .grass:
            if j > 228 { return rgb(68, 134, 52) }
            if j < 4 { return h % 3 == 0 ? rgb(250, 226, 90) : rgb(240, 240, 248) }
            return shade(rgb(90, 162, 68), n / 2)
        case .forest:
            let ground = shade(rgb(70, 136, 56), n / 2)
            let pine = h % 3 == 0
            let ch = (pine ? pineTree : roundTree).at(px, py)
            switch ch {
            case cL: return pine ? rgb(62, 132, 72) : rgb(80, 158, 62)
            case cM: return pine ? rgb(36, 98, 54) : rgb(48, 120, 46)
            case cD: return pine ? rgb(22, 70, 40) : rgb(30, 88, 36)
            case cT: return rgb(98, 64, 34)
            case cS: return shade(ground, -24)
            default: return ground
            }
        case .hills:
            if h % 2 == 0 {
                switch hillBump.at(px, py) {
                case cL: return rgb(156, 166, 104)
                case cM: return rgb(134, 148, 90)
                case cD: return rgb(104, 116, 70)
                default: break
                }
            }
            return shade(rgb(128, 142, 86), n / 2)
        case .mountain, .snow:
            let snow = t == .snow
            switch peak.at(px, py) {
            case cL: return snow ? rgb(252, 252, 255) : (py == 0 ? rgb(236, 238, 244) : rgb(170, 166, 160))
            case cM: return snow ? rgb(226, 232, 242) : rgb(126, 122, 118)
            case cD: return snow ? rgb(182, 194, 216) : rgb(86, 82, 80)
            default: return snow ? shade(rgb(212, 220, 234), n / 3) : shade(rgb(98, 94, 92), n / 3)
            }
        case .lava:
            if j > 214 && (frame / 10 + h) % 3 != 0 { return rgb(110, 36, 22) }
            let k = (j + frame * 2 + px * 3) % 40
            return k < 6 ? rgb(255, 212, 80) : (k < 22 ? rgb(244, 116, 26) : rgb(198, 56, 20))
        case .ash:
            if j > 248 && (frame / 4 + h) % 5 == 0 { return rgb(226, 96, 32) }
            return shade(rgb(70, 66, 62), n)
        }
    }

    private func buildingPixel(_ b: Building, _ px: Int, _ py: Int, _ civColor: UInt32, _ frame: Int) -> UInt32? {
        let owned = civColor != 0
        switch b {
        case .none: return nil
        case .house:
            switch house.at(px, py) {
            case cR: return owned ? mixColor(civColor, 0xFFFFFF, 0.12) : rgb(168, 70, 56)
            case cr: return owned ? mixColor(civColor, 0x000000, 0.35) : rgb(120, 46, 38)
            case cC: return rgb(92, 82, 82)
            case cW: return px == 1 ? rgb(232, 204, 152) : rgb(212, 180, 130)
            case cw: return rgb(250, 214, 110)
            case cD: return rgb(98, 62, 30)
            default: return nil
            }
        case .hall:
            switch ((frame / 8) % 2 == 0 ? hallA : hallB).at(px, py) {
            case cP: return rgb(70, 50, 30)
            case cF: return owned ? civColor | 0xFF00_0000 : rgb(220, 220, 220)
            case cS: return py <= 2 ? rgb(196, 194, 188) : (px >= 4 ? rgb(146, 144, 138) : rgb(176, 174, 168))
            case cw: return rgb(48, 48, 60)
            case cD: return rgb(82, 52, 28)
            default: return nil
            }
        }
    }

    // MARK: Klatka

    /// Rysuje klatkę i zwraca piksele (ARGB, pw × ph).
    @discardableResult
    func render(_ w: World, frame: Int) -> [UInt32] {
        let T = Renderer.T
        var px = [UInt32]()
        swap(&px, &pixels)
        defer { swap(&px, &pixels) }
        let W = w.W, H = w.H
        // Pary królestw w stanie wojny (szybkie sprawdzanie granic frontu).
        let nc = w.civs.count
        var warPair = [Bool](repeating: false, count: nc * nc)
        for war in w.wars where war.a < nc && war.d < nc { warPair[war.a * nc + war.d] = true; warPair[war.d * nc + war.a] = true }
        @inline(__always) func front(_ a: Int16, _ b: Int16) -> Bool { a >= 0 && b >= 0 && a != b && warPair[Int(a) * nc + Int(b)] }

        for ty in 0..<H {
            for tx in 0..<W {
                let i = ty * W + tx
                let t = w.terrain[i]
                let lvl = t.level
                let isWater = t.isWater
                let h = tileHash[i]
                // Sąsiedzi – do cieniowania rzeźby i piany przy brzegu.
                let up = ty > 0 ? w.terrain[i - W] : t
                let down = ty < H - 1 ? w.terrain[i + W] : t
                let left = tx > 0 ? w.terrain[i - 1] : t
                let right = tx < W - 1 ? w.terrain[i + 1] : t
                let nearLand = !up.isWater || !down.isWater || !left.isWater || !right.isWater
                let o = w.owner[i]
                var oc: UInt32 = 0
                var bl = false, br = false, bu = false, bd = false
                var fl = false, fr = false, fu = false, fd = false
                if o >= 0 {
                    oc = w.civs[Int(o)].color
                    bl = tx == 0 || w.owner[i - 1] != o
                    br = tx == W - 1 || w.owner[i + 1] != o
                    bu = ty == 0 || w.owner[i - W] != o
                    bd = ty == H - 1 || w.owner[i + W] != o
                    if !w.wars.isEmpty {
                        fl = tx > 0 && front(o, w.owner[i - 1]); fr = tx < W - 1 && front(o, w.owner[i + 1])
                        fu = ty > 0 && front(o, w.owner[i - W]); fd = ty < H - 1 && front(o, w.owner[i + W])
                    }
                }
                let b = w.building[i]
                let f = Int(w.fire[i])
                for py in 0..<T {
                    let gy = ty * T + py
                    let row = gy * pw + tx * T
                    for pxx in 0..<T {
                        let p = row + pxx
                        let gx = tx * T + pxx
                        let j = Int(jitter[p])
                        var c = terrainPixel(t, j, pxx, py, gx, gy, h, frame)
                        if isWater {
                            if nearLand {
                                let shore = (py == 0 && !up.isWater) || (py == T - 1 && !down.isWater)
                                    || (pxx == 0 && !left.isWater) || (pxx == T - 1 && !right.isWater)
                                if shore {
                                    c = (frame / 6 + gx + gy) % 4 == 0 ? rgb(120, 170, 220) : rgb(186, 216, 240)
                                } else if t == .water {
                                    c = mixColor(c, 0x7AB8E6, 0.25)
                                }
                            }
                        } else {
                            // Proste cieniowanie rzeźby terenu (światło z lewej góry).
                            if py == T - 1 && down.level < lvl { c = shade(c, down.isWater ? -44 : -30) }
                            else if py == 0 && up.level < lvl { c = shade(c, 16) }
                            if pxx == T - 1 && right.level < lvl { c = shade(c, -16) }
                            else if pxx == 0 && left.level < lvl { c = shade(c, 10) }
                        }
                        if o >= 0 {
                            let edge = (pxx == 0 && bl) || (pxx == T - 1 && br) || (py == 0 && bu) || (py == T - 1 && bd)
                            c = mixColor(c, oc, edge ? ((gx + gy) % 2 == 0 ? 0.8 : 0.55) : 0.12)
                            // Linia frontu: migająca czerwona przerywana granica z wrogiem.
                            if (pxx == 0 && fl) || (pxx == T - 1 && fr) || (py == 0 && fu) || (py == T - 1 && fd) {
                                c = (gx + gy + frame / 3) % 4 < 2 ? rgb(255, 40, 40) : rgb(120, 0, 0)
                            }
                        }
                        if b != .none, let bc = buildingPixel(b, pxx, py, oc, frame) { c = bc }
                        if f > 0 {
                            let k = (j + frame * 5 + pxx * 3) % 9
                            if py >= 2 {
                                if k < 3 { c = rgb(255, 226, 92) } else if k < 6 { c = rgb(246, 124, 32) }
                                else if k < 7 { c = rgb(204, 42, 20) } else { c = shade(c, -40) }
                            } else if k < 2 {
                                c = rgb(246, 124, 32)
                            } else {
                                c = shade(c, -20)
                            }
                        }
                        px[p] = c
                    }
                }
            }
        }

        let pw = self.pw, ph = self.ph
        func put(_ x: Int, _ y: Int, _ c: UInt32) {
            if x >= 0 && y >= 0 && x < pw && y < ph { px[y * pw + x] = c }
        }
        func darken(_ x: Int, _ y: Int) {
            if x >= 0 && y >= 0 && x < pw && y < ph { px[y * pw + x] = shade(px[y * pw + x], -38) }
        }
        func draw(_ s: Sprite, _ x0: Int, _ y0: Int, flip: Bool, _ colors: (UInt8) -> UInt32) {
            for yy in 0..<s.h {
                for xx in 0..<s.w {
                    let ch = s.at(flip ? s.w - 1 - xx : xx, yy)
                    if ch != DOT { put(x0 + xx, y0 + yy, colors(ch)) }
                }
            }
        }

        for c in w.creatures where c.alive {
            let cx = Int(c.x * Double(T)), cy = Int(c.y * Double(T))
            let step = !c.arrived && ((frame / 4 + c.id) % 2 == 1)
            let flip = c.tx < c.x - 0.05
            switch c.race {
            case .sheep:
                for k in -2...1 { darken(cx + k, cy + 1) }
                draw(step ? sheepB : sheepA, cx - 2, cy - 2, flip: flip) { ch in
                    switch ch {
                    case cK: return rgb(50, 50, 50)
                    case cL: return rgb(64, 60, 58)
                    default: return c.sick > 0 ? rgb(200, 230, 150) : rgb(244, 244, 238)
                    }
                }
            case .wolf:
                for k in -2...1 { darken(cx + k, cy + 1) }
                draw(step ? wolfB : wolfA, cx - 2, cy - 2, flip: flip) { ch in
                    switch ch {
                    case cE: return rgb(76, 76, 88)
                    case cT: return rgb(150, 150, 160)
                    case cL: return rgb(64, 64, 72)
                    case cG: return rgb(112, 112, 124)
                    default: return rgb(112, 112, 124)
                    }
                }
            default:
                let skin: UInt32, hair: UInt32
                switch c.race {
                case .elf: skin = rgb(250, 232, 196); hair = rgb(244, 222, 120)
                case .dwarf: skin = rgb(232, 180, 140); hair = rgb(150, 86, 40)
                case .orc: skin = rgb(104, 170, 76); hair = rgb(52, 90, 40)
                default: skin = rgb(240, 200, 160); hair = rgb(92, 60, 32)
                }
                var body: UInt32 = c.civ >= 0 && c.civ < w.civs.count ? w.civs[c.civ].color | 0xFF00_0000 : rgb(150, 150, 150)
                if let t = c.armor.tint { body = mixColor(t | 0xFF00_0000, body, 0.25) }   // zbroja z odrobiną barw królestwa
                if c.sick > 0 { body = rgb(140, 200, 60) }
                let legs = mixColor(body, 0x000000, 0.5)
                for k in -1...1 { darken(cx + k, cy + 1) }
                draw(step ? personB : personA, cx - 1, cy - 4, flip: false) { ch in
                    switch ch {
                    case cH: return hair
                    case cK, cA: return skin
                    case cB: return body
                    default: return legs
                    }
                }
                if c.race == .dwarf { put(cx, cy - 2, hair) }   // broda
                if c.raiding {                                    // chorągiew królestwa nad najeźdźcą
                    let pole = rgb(90, 60, 30)
                    put(cx - 1, cy - 5, pole); put(cx - 1, cy - 6, pole); put(cx - 1, cy - 7, pole)
                    put(cx, cy - 7, body); put(cx + 1, cy - 7, body); put(cx, cy - 6, body)
                }
                if let f = c.foe, f.civ >= 0, c.civ >= 0, front(Int16(c.civ), Int16(f.civ)), (frame / 4 + c.id) % 3 != 0 {
                    let red = rgb(255, 60, 50)                    // skrzyżowane miecze nad walczącym
                    put(cx + 1, cy - 8, red); put(cx + 3, cy - 8, red); put(cx + 2, cy - 7, red)
                    put(cx + 1, cy - 6, red); put(cx + 3, cy - 6, red)
                }
                let sx = flip ? cx - 2 : cx + 2, ox = flip ? cx + 2 : cx - 2
                let wood = rgb(140, 92, 48), steel = rgb(210, 214, 222), shine = rgb(240, 242, 248)
                switch c.weapon {
                case .sword:
                    put(sx, cy - 2, wood); put(sx, cy - 3, steel); put(sx, cy - 4, steel); put(sx, cy - 5, shine)
                case .axe:
                    put(sx, cy - 2, wood); put(sx, cy - 3, wood); put(sx, cy - 4, wood)
                    put(sx + (flip ? -1 : 1), cy - 4, steel); put(sx + (flip ? -1 : 1), cy - 3, steel)
                case .hammer:
                    put(sx, cy - 2, wood); put(sx, cy - 3, wood)
                    put(sx - 1, cy - 4, rgb(96, 96, 104)); put(sx, cy - 4, rgb(120, 120, 128)); put(sx + 1, cy - 4, rgb(96, 96, 104))
                case .bow:
                    put(sx, cy - 2, wood); put(sx + (flip ? -1 : 1), cy - 3, wood); put(sx, cy - 4, wood)
                    put(sx, cy - 3, rgb(230, 230, 220))
                case .torch:
                    put(sx, cy - 2, wood); put(sx, cy - 3, wood)
                    put(sx, cy - 4, (frame / 3) % 2 == 0 ? rgb(255, 200, 60) : rgb(255, 120, 30))
                case .fists:
                    if c.foe != nil {
                        put(sx, cy - 3, steel); put(sx, cy - 4, shine)
                    }
                }
                if c.shield {
                    put(ox, cy - 2, rgb(150, 100, 50)); put(ox, cy - 3, rgb(200, 160, 60))
                }
            }
            if c === w.controlled {
                let bob = (frame / 6) % 2
                draw(marker, cx - 1, cy - 8 - bob, flip: false) { _ in rgb(255, 222, 40) }
            }
        }

        // Strzałki wojen: od osady napastnika do najbliższej osady obrońcy, w kolorze napastnika.
        for war in w.wars {
            guard let (from, to) = w.frontTarget(war), war.a < nc else { continue }
            let col = w.civs[war.a].color | 0xFF00_0000
            let x0 = from.x * T + T / 2, y0 = from.y * T + T / 2, x1 = to.x * T + T / 2, y1 = to.y * T + T / 2
            let dx = x1 - x0, dy = y1 - y0
            let len = max(1, Int((Double(dx * dx + dy * dy)).squareRoot()))
            for s in stride(from: T, through: max(T, len - T), by: 1) {
                let x = x0 + dx * s / len, y = y0 + dy * s / len
                let on = (s - frame) % 8 < 5                       // kreski płyną w stronę obrońcy
                if on {
                    put(x, y, col); put(x + 1, y, col); put(x, y + 1, rgb(20, 16, 24)); put(x + 1, y + 1, rgb(20, 16, 24))
                }
            }
            // grot strzałki
            let ux = Double(dx) / Double(len), uy = Double(dy) / Double(len)
            let tx = Double(x1) - ux * Double(T), ty = Double(y1) - uy * Double(T)
            for k in 0..<6 {
                let b = Double(k)
                for side in [-1.0, 1.0] {
                    let px2 = Int(tx - ux * b + -uy * side * b * 0.7), py2 = Int(ty - uy * b + ux * side * b * 0.7)
                    put(px2, py2, col); put(px2, py2 + 1, rgb(20, 16, 24))
                }
            }
            // skrzyżowane miecze na środku
            let mx = (x0 + x1) / 2, my = (y0 + y1) / 2
            for k in -3...3 {
                put(mx + k, my + k, rgb(240, 240, 244)); put(mx + k, my - k, rgb(240, 240, 244))
                put(mx + k + 1, my + k, rgb(30, 30, 36)); put(mx + k + 1, my - k, rgb(30, 30, 36))
            }
            put(mx - 3, my - 3, col); put(mx + 3, my - 3, col)
        }
        return px
    }
}
