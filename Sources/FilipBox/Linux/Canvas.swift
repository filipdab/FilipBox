import Foundation

/// Bufor obrazu okna (ARGB), w którym rysowany jest cały ekran gry na Linuksie.
final class Canvas {
    private(set) var w = 0, h = 0
    var px: [UInt32] = []

    func resize(_ nw: Int, _ nh: Int) {
        guard nw != w || nh != h else { return }
        w = max(1, nw); h = max(1, nh)
        px = [UInt32](repeating: 0xFF14_1820, count: w * h)
    }

    func clear(_ c: UInt32) { for i in 0..<px.count { px[i] = c } }

    @inline(__always) func set(_ x: Int, _ y: Int, _ c: UInt32) {
        if x >= 0 && y >= 0 && x < w && y < h { px[y * w + x] = c }
    }

    func fill(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        let x0 = max(0, x), y0 = max(0, y), x1 = min(w, x + rw), y1 = min(h, y + rh)
        guard x0 < x1 && y0 < y1 else { return }
        for yy in y0..<y1 { let row = yy * w; for xx in x0..<x1 { px[row + xx] = c } }
    }

    /// Wypełnienie półprzezroczyste (a: 0…255).
    func fillA(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32, _ a: Int) {
        let x0 = max(0, x), y0 = max(0, y), x1 = min(w, x + rw), y1 = min(h, y + rh)
        guard x0 < x1 && y0 < y1 else { return }
        let a = UInt32(max(0, min(255, a))), ia = 255 - a
        let cr = (c >> 16) & 255, cg = (c >> 8) & 255, cb = c & 255
        for yy in y0..<y1 {
            let row = yy * w
            for xx in x0..<x1 {
                let d = px[row + xx]
                let r = (((d >> 16) & 255) * ia + cr * a) / 255
                let g = (((d >> 8) & 255) * ia + cg * a) / 255
                let b = ((d & 255) * ia + cb * a) / 255
                px[row + xx] = 0xFF00_0000 | (r << 16) | (g << 8) | b
            }
        }
    }

    func frame(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        fill(x, y, rw, 1, c); fill(x, y + rh - 1, rw, 1, c); fill(x, y, 1, rh, c); fill(x + rw - 1, y, 1, rh, c)
    }

    /// Prostokąt z przyciętymi rogami (pikselowe „zaokrąglenie”).
    func box(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        fill(x + 1, y, rw - 2, rh, c); fill(x, y + 1, 1, rh - 2, c); fill(x + rw - 1, y + 1, 1, rh - 2, c)
    }

    func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: UInt32, thick: Int = 1) {
        var x = x0, y = y0
        let dx = abs(x1 - x0), dy = -abs(y1 - y0), sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        var guardN = 0
        while guardN < 100_000 {
            guardN += 1
            if thick <= 1 { set(x, y, c) } else { fill(x - thick / 2, y - thick / 2, thick, thick, c) }
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }

    func circle(_ cx: Int, _ cy: Int, _ r: Int, _ c: UInt32) {
        guard r > 0 else { set(cx, cy, c); return }
        let steps = max(16, r * 6)
        for k in 0..<steps {
            let a = Double(k) / Double(steps) * 2 * Double.pi
            set(cx + Int((cos(a) * Double(r)).rounded()), cy + Int((sin(a) * Double(r)).rounded()), c)
        }
    }

    func disc(_ cx: Int, _ cy: Int, _ r: Int, _ c: UInt32, _ a: Int) {
        guard r > 0 else { return }
        for yy in -r...r {
            let half = Int((Double(r * r - yy * yy)).squareRoot())
            fillA(cx - half, cy + yy, half * 2 + 1, 1, c, a)
        }
    }

    /// Obrazek z przezroczystością (0 = pusty piksel), powiększony całkowicie.
    func blit(_ src: [UInt32], _ sw: Int, _ sh: Int, _ x: Int, _ y: Int, scale: Int = 1) {
        for sy in 0..<sh {
            for sx in 0..<sw {
                let c = src[sy * sw + sx]
                if c >> 24 == 0 { continue }
                fill(x + sx * scale, y + sy * scale, scale, scale, c)
            }
        }
    }

    // MARK: Tekst (pikselowa czcionka 5×7)

    static let lineH = PixelFont.cellH

    @discardableResult
    func text(_ s: String, _ x: Int, _ y: Int, _ c: UInt32 = 0xFFF0_F0F0, scale: Int = 1, maxW: Int = .max) -> Int {
        var cx = x
        let adv = PixelFont.advance * scale
        var used = 0
        for ch in s {
            if used + adv > maxW {
                // „…” na końcu przyciętego napisu
                for k in 0..<3 { fill(cx + k * 2 * scale - adv, y + 8 * scale, scale, scale, c) }
                break
            }
            if ch != " " { PixelFont.draw(ch, into: self, x: cx, y: y, color: c, scale: scale) }
            cx += adv; used += adv
        }
        return cx - x
    }

    static func textW(_ s: String, scale: Int = 1) -> Int { s.count * PixelFont.advance * scale }
}
