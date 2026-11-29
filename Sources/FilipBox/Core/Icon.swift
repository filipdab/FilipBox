import Foundation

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
}
