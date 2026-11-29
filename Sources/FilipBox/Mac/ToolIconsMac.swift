import AppKit

extension ToolIcons {
    private static var cache: [Tool: CGImage] = [:]

    static func image(_ t: Tool) -> CGImage? {
        if let c = cache[t] { return c }
        let n = size
        var px = pixels(t)
        let img = px.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8,
                                      bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return nil }
            return ctx.makeImage()
        }
        cache[t] = img
        return img
    }
}
