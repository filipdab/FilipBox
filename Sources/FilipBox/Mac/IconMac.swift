import AppKit

extension AppIcon {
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
