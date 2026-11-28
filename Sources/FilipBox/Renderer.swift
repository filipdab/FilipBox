import CoreGraphics

@inline(__always) func rgb(_ r: Int, _ g: Int, _ b: Int) -> UInt32 {
    0xFF00_0000 | (UInt32(max(0, min(255, r))) << 16) | (UInt32(max(0, min(255, g))) << 8) | UInt32(max(0, min(255, b)))
}

@inline(__always) func shade(_ c: UInt32, _ n: Int) -> UInt32 {
    rgb(Int((c >> 16) & 255) + n, Int((c >> 8) & 255) + n, Int(c & 255) + n)
}

/// Rysuje świat do bufora pikseli (każdy kafelek = 4×4 piksele).
final class Renderer {
    static let T = 4
    let pw: Int, ph: Int
    private var pixels: [UInt32]
    private let jitter: [UInt8]
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

    init(width: Int, height: Int) {
        pw = width * Renderer.T
        ph = height * Renderer.T
        pixels = Array(repeating: 0, count: pw * ph)
        var j = [UInt8](repeating: 0, count: pw * ph)
        for p in 0..<(pw * ph) { j[p] = UInt8(hash2(p % pw, p / pw, 4242) * 255) }
        jitter = j
    }

    private func terrainColor(_ t: Terrain, _ j: Int, _ px: Int, _ py: Int, _ tx: Int, _ frame: Int) -> UInt32 {
        let n = (j & 15) - 8
        switch t {
        case .deepWater, .water:
            let base = t == .deepWater ? rgb(26, 58, 128) : rgb(46, 100, 176)
            let k = (j + frame / 3 + tx * 7) % 97
            return k < 3 ? shade(base, 40) : shade(base, n / 3)
        case .sand: return shade(rgb(220, 202, 140), n)
        case .grass: return shade(rgb(92, 164, 70), n)
        case .forest:
            if j > 200 { return rgb(26, 82, 36) }
            if j > 140 { return shade(rgb(36, 106, 44), n / 2) }
            return shade(rgb(74, 138, 58), n)
        case .hills:
            return px + py < 2 ? shade(rgb(150, 156, 100), n) : shade(rgb(124, 134, 84), n)
        case .mountain:
            return px + py < 3 ? shade(rgb(152, 148, 142), n / 2) : shade(rgb(106, 102, 98), n / 2)
        case .snow:
            return px + py >= 5 ? rgb(205, 214, 228) : shade(rgb(236, 240, 246), n / 2)
        case .lava:
            let k = (j + frame * 2) % 40
            return k < 6 ? rgb(255, 205, 70) : (k < 22 ? rgb(240, 110, 24) : rgb(196, 56, 20))
        case .ash: return shade(rgb(72, 68, 62), n)
        }
    }

    private func buildingPixel(_ b: Building, _ px: Int, _ py: Int, _ civColor: UInt32) -> UInt32? {
        let roof = civColor == 0 ? rgb(150, 60, 50) : mixColor(civColor, 0x000000, 0.25)
        switch b {
        case .none: return nil
        case .house:
            switch py {
            case 0: return (px == 1 || px == 2) ? roof : nil
            case 1: return roof
            default: return px == 1 ? rgb(90, 58, 30) : rgb(204, 172, 122)
            }
        case .hall:
            switch py {
            case 0: return px == 0 ? rgb(60, 40, 20) : (px == 1 ? mixColor(civColor, 0xFFFFFF, 0.2) : nil)
            case 1: return rgb(110, 84, 60)
            default: return (px == 1 || px == 2) && py == 3 ? rgb(70, 46, 24) : rgb(178, 176, 170)
            }
        }
    }

    func render(_ w: World, frame: Int) -> CGImage? {
        let T = Renderer.T
        var px = [UInt32]()
        swap(&px, &pixels)
        defer { swap(&px, &pixels) }

        for ty in 0..<w.H {
            for tx in 0..<w.W {
                let i = ty * w.W + tx
                let t = w.terrain[i]
                let o = w.owner[i]
                var oc: UInt32 = 0
                var bl = false, br = false, bu = false, bd = false
                if o >= 0 {
                    oc = w.civs[Int(o)].color
                    bl = tx == 0 || w.owner[i - 1] != o
                    br = tx == w.W - 1 || w.owner[i + 1] != o
                    bu = ty == 0 || w.owner[i - w.W] != o
                    bd = ty == w.H - 1 || w.owner[i + w.W] != o
                }
                let b = w.building[i]
                let f = Int(w.fire[i])
                for py in 0..<T {
                    let row = (ty * T + py) * pw + tx * T
                    for pxx in 0..<T {
                        let p = row + pxx
                        let j = Int(jitter[p])
                        var c = terrainColor(t, j, pxx, py, tx, frame)
                        if o >= 0 {
                            let edge = (pxx == 0 && bl) || (pxx == T - 1 && br) || (py == 0 && bu) || (py == T - 1 && bd)
                            c = mixColor(c, oc, edge ? 0.7 : 0.14)
                        }
                        if b != .none, let bc = buildingPixel(b, pxx, py, oc) { c = bc }
                        if f > 0 {
                            let k = (j + frame * 5) % 7
                            if k < 2 { c = rgb(255, 224, 90) } else if k < 4 { c = rgb(244, 120, 30) } else if k == 4 { c = rgb(200, 40, 20) }
                        }
                        px[p] = c
                    }
                }
            }
        }

        func put(_ x: Int, _ y: Int, _ c: UInt32) {
            if x >= 0 && y >= 0 && x < pw && y < ph { px[y * pw + x] = c }
        }

        for c in w.creatures where c.alive {
            let x0 = Int(c.x * Double(T)) - 1
            let y0 = Int(c.y * Double(T)) - 2
            switch c.race {
            case .sheep:
                put(x0, y0 + 1, rgb(244, 244, 244)); put(x0 + 1, y0 + 1, rgb(244, 244, 244))
                put(x0, y0 + 2, rgb(224, 224, 224)); put(x0 + 1, y0 + 2, rgb(224, 224, 224))
                put(x0 + 2, y0 + 1, rgb(50, 50, 50))
            case .wolf:
                put(x0, y0 + 1, rgb(112, 112, 122)); put(x0 + 1, y0 + 1, rgb(112, 112, 122))
                put(x0, y0 + 2, rgb(90, 90, 100)); put(x0 + 1, y0 + 2, rgb(90, 90, 100))
                put(x0 + 2, y0 + 1, rgb(70, 70, 80))
            default:
                let skin: UInt32
                switch c.race {
                case .elf: skin = rgb(250, 232, 190)
                case .dwarf: skin = rgb(160, 96, 50)   // broda
                case .orc: skin = rgb(100, 168, 74)
                default: skin = rgb(240, 200, 160)
                }
                var body: UInt32 = c.civ >= 0 ? w.civs[c.civ].color | 0xFF00_0000 : rgb(150, 150, 150)
                if c.sick > 0 { body = rgb(140, 200, 60) }
                let legs = mixColor(body, 0x000000, 0.45)
                put(x0, y0, skin); put(x0 + 1, y0, skin)
                put(x0, y0 + 1, body); put(x0 + 1, y0 + 1, body)
                put(x0, y0 + 2, legs); put(x0 + 1, y0 + 2, legs)
            }
        }

        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let imgW = self.pw, imgH = self.ph, cs = colorSpace
        return px.withUnsafeMutableBytes { buf -> CGImage? in
            guard let ctx = CGContext(data: buf.baseAddress, width: imgW, height: imgH, bitsPerComponent: 8,
                                      bytesPerRow: imgW * 4, space: cs, bitmapInfo: info) else { return nil }
            return ctx.makeImage()
        }
    }
}
