import CoreGraphics

extension Renderer {
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    /// Obraz CoreGraphics z bufora pikseli klatki.
    func cgImage(_ pixels: [UInt32]) -> CGImage? {
        var px = pixels
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let (w, h) = (pw, ph)
        return px.withUnsafeMutableBytes { buf -> CGImage? in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: Renderer.colorSpace, bitmapInfo: info) else { return nil }
            return ctx.makeImage()
        }
    }
}
