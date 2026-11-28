import AppKit

/// Ikona aplikacji: pikselowa kula ziemska (32×32 piksele, powiększana bez wygładzania).
enum AppIcon {
    static let grid = 32

    /// Piksele globusa (ARGB, 0 = przezroczysty).
    static func pixels() -> [UInt32] {
        let n = grid
        var px = [UInt32](repeating: 0, count: n * n)
        let c = Double(n - 1) / 2, R = 13.6
        for y in 0..<n {
            for x in 0..<n {
                let dx = Double(x) - c, dy = Double(y) - c
                let d = (dx * dx + dy * dy).squareRoot()
                if d > R + 1.0 { continue }
                if d > R { px[y * n + x] = rgb(14, 22, 44); continue }   // obrys
                // Współrzędne na sferze, żeby ląd „zawijał się” przy krawędziach.
                let nx = dx / R, ny = dy / R
                let nz = max(0, 1 - nx * nx - ny * ny).squareRoot()
                let lon = atan2(nx, nz) * 2.2, lat = asin(max(-1, min(1, ny))) * 2.2
                let h = fbm(lon * 0.85 + 3, lat * 0.85 + 5, 2026, 3)
                // Światło z lewej góry.
                let light = max(0, -0.55 * nx - 0.6 * ny + 0.6 * nz)
                let s = Int((light - 0.45) * 70)
                var col: UInt32
                if abs(ny) > 0.86 {
                    col = rgb(236, 242, 250)                             // czapy lodowe
                } else if h > 0.56 {
                    col = h > 0.66 ? rgb(136, 128, 92) : rgb(86, 168, 70) // góry / ląd
                } else if h > 0.53 {
                    col = rgb(224, 206, 140)                             // plaża
                } else {
                    col = h > 0.47 ? rgb(52, 112, 196) : rgb(32, 74, 160) // płycizna / ocean
                }
                // Chmury.
                let cl = fbm(lon * 1.6 + 40, lat * 2.6 + 9, 77, 2)
                if cl > 0.7 { col = rgb(246, 248, 252) }
                col = shade(col, s)
                if d > R - 1.2 { col = shade(col, -26) }                  // ciemniejszy brzeg
                px[y * n + x] = col
            }
        }
        // Mały pikselowy odblask.
        for (x, y) in [(10, 8), (11, 8), (9, 9), (10, 9)] { px[y * n + x] = rgb(255, 255, 255) }
        return px
    }

    static func cgImage(size: Int) -> CGImage? {
        let n = grid
        var src = pixels()
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let small = src.withUnsafeMutableBytes({ buf -> CGImage? in
            CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                      space: cs, bitmapInfo: info)?.makeImage()
        }) else { return nil }
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: cs, bitmapInfo: info) else { return nil }
        ctx.interpolationQuality = .none
        // Ikona macOS ma margines ok. 10%.
        let m = CGFloat(size) * 0.08
        ctx.draw(small, in: CGRect(x: m, y: m, width: CGFloat(size) - 2 * m, height: CGFloat(size) - 2 * m))
        return ctx.makeImage()
    }

    static var nsImage: NSImage? {
        guard let cg = cgImage(size: 512) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: 512, height: 512))
    }

    /// Zapisuje komplet PNG do katalogu .iconset (używane przez build_app.sh).
    static func exportIconset(to dir: String) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let size = base * scale
                guard let img = cgImage(size: size) else { return false }
                let rep = NSBitmapImageRep(cgImage: img)
                guard let data = rep.representation(using: .png, properties: [:]) else { return false }
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                do { try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name)) } catch { return false }
            }
        }
        return true
    }
}
