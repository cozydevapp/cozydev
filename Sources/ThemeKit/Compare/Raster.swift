import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A rectangle of pixels, x and y from the top left.
public struct PixelRect: Equatable, Codable, CustomStringConvertible {
    public var x, y, w, h: Int
    public init(x: Int, y: Int, w: Int, h: Int) {
        (self.x, self.y, self.w, self.h) = (x, y, w, h)
    }

    /// The far edges, held at Int's ends rather than overflowing, so a box near them is clipped or refused, never a trap.
    public var maxX: Int { Self.edge(x, w) }
    public var maxY: Int { Self.edge(y, h) }
    static func edge(_ start: Int, _ length: Int) -> Int {
        let (sum, over) = start.addingReportingOverflow(length)
        return over ? (length > 0 ? Int.max : Int.min) : sum
    }
    public var isEmpty: Bool { w <= 0 || h <= 0 }
    public var description: String { "\(x),\(y) \(w)×\(h)" }

    /// The part of the rect inside a width × height image.
    public func clipped(_ width: Int, _ height: Int) -> PixelRect {
        let x0 = min(max(x, 0), width), y0 = min(max(y, 0), height)
        let x1 = min(max(maxX, 0), width), y1 = min(max(maxY, 0), height)
        return PixelRect(x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }

    public func union(_ other: PixelRect) -> PixelRect {
        let x0 = min(x, other.x), y0 = min(y, other.y)
        return PixelRect(x: x0, y: y0, w: max(maxX, other.maxX) - x0, h: max(maxY, other.maxY) - y0)
    }

    public func grown(_ by: Int) -> PixelRect { PixelRect(x: x - by, y: y - by, w: w + 2 * by, h: h + 2 * by) }
}

/// Which pixels a measurement leaves out: solar-clawd's stand-in terminal and the shade round it.
public struct PixelMask: Equatable {
    public var width, height: Int
    public var bits: [Bool]

    public init(width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        bits = [Bool](repeating: false, count: width * height)
    }

    public subscript(x: Int, y: Int) -> Bool {
        get { bits[y * width + x] }
        set { bits[y * width + x] = newValue }
    }

    /// The mask grown by `by` pixels every way.
    public func dilated(_ by: Int) -> PixelMask {
        guard by > 0 else { return self }
        var rows = PixelMask(width: width, height: height)
        for y in 0..<height {
            var last = -1_000_000
            for x in 0..<width {
                if self[x, y] { last = x }
                if x - last <= by { rows[x, y] = true }
            }
            last = 1_000_000
            for x in stride(from: width - 1, through: 0, by: -1) {
                if self[x, y] { last = x }
                if last - x <= by { rows[x, y] = true }
            }
        }
        var out = PixelMask(width: width, height: height)
        for x in 0..<width {
            var last = -1_000_000
            for y in 0..<height {
                if rows[x, y] { last = y }
                if y - last <= by { out[x, y] = true }
            }
            last = 1_000_000
            for y in stride(from: height - 1, through: 0, by: -1) {
                if rows[x, y] { last = y }
                if last - y <= by { out[x, y] = true }
            }
        }
        return out
    }

    public func cropped(_ r: PixelRect) -> PixelMask {
        var out = PixelMask(width: r.w, height: r.h)
        for y in 0..<r.h { for x in 0..<r.w { out[x, y] = self[r.x + x, r.y + y] } }
        return out
    }

    public var count: Int { bits.reduce(0) { $0 + ($1 ? 1 : 0) } }
}

/// An opaque sRGB image, 8 bits a channel, the top row first: what both renderers' PNGs hold.
public struct Raster: Equatable {
    public var width, height: Int
    /// Three bytes a pixel.
    public var rgb: [UInt8]

    public init(width: Int, height: Int, fill: SIMD3<Double> = .zero) {
        (self.width, self.height) = (width, height)
        let c = Self.bytes(fill)
        rgb = [UInt8](repeating: 0, count: width * height * 3)
        for i in 0..<(width * height) {
            rgb[3 * i] = c.0
            rgb[3 * i + 1] = c.1
            rgb[3 * i + 2] = c.2
        }
    }

    static func bytes(_ c: SIMD3<Double>) -> (UInt8, UInt8, UInt8) {
        func b(_ v: Double) -> UInt8 { UInt8(min(max(v.rounded(), 0), 255)) }
        return (b(c.x), b(c.y), b(c.z))
    }

    /// A pixel as 0...255 a channel; set rounds and clamps.
    public subscript(x: Int, y: Int) -> SIMD3<Double> {
        get {
            let i = 3 * (y * width + x)
            return SIMD3(Double(rgb[i]), Double(rgb[i + 1]), Double(rgb[i + 2]))
        }
        set {
            let i = 3 * (y * width + x)
            let c = Self.bytes(newValue)
            rgb[i] = c.0
            rgb[i + 1] = c.1
            rgb[i + 2] = c.2
        }
    }

    /// A PNG's pixels as they are stored, no colour conversion: solar-clawd's screenshots carry no profile and
    /// cozydev's are sRGB, and both are compared as the sRGB values they hold.
    /// With `toSRGB`, an image in another space (the app's window, which macOS captures in the display's
    /// Display P3) is converted into sRGB first, so it compares with the renders as the colours it shows.
    public static func load(_ url: URL, toSRGB: Bool = false) throws -> Raster {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw CompareError("cannot read \(url.path)") }
        return try Raster(image, toSRGB: toSRGB)
    }

    public init(_ image: CGImage, toSRGB: Bool = false) throws {
        width = image.width
        height = image.height
        rgb = [UInt8](repeating: 0, count: width * height * 3)
        let info = image.bitmapInfo
        let convert = toSRGB && image.colorSpace?.name != CGColorSpace.sRGB && image.colorSpace != nil
        let alpha = image.alphaInfo
        let littleEndian = info.contains(.byteOrder32Little)
        if !convert, image.bitsPerComponent == 8, image.bitsPerPixel == 24 || image.bitsPerPixel == 32,
            !littleEndian || image.bitsPerPixel == 32, let data = image.dataProvider?.data
        {
            let bytes = CFDataGetBytePtr(data)!
            let stride = image.bytesPerRow
            let step = image.bitsPerPixel / 8
            // Where red, green and blue sit in a pixel's bytes.
            var order = [0, 1, 2]
            if step == 4 {
                let first = alpha == .first || alpha == .premultipliedFirst || alpha == .noneSkipFirst
                order = first ? [1, 2, 3] : [0, 1, 2]
                if littleEndian { order = first ? [2, 1, 0] : [3, 2, 1] }
            }
            let premultiplied = alpha == .premultipliedLast || alpha == .premultipliedFirst
            let alphaAt = step == 4 ? ((alpha == .first || alpha == .premultipliedFirst) ? (littleEndian ? 3 : 0) : (littleEndian ? 0 : 3)) : -1
            for y in 0..<height {
                for x in 0..<width {
                    let p = bytes + y * stride + x * step
                    let o = 3 * (y * width + x)
                    for c in 0..<3 {
                        var v = Int(p[order[c]])
                        if premultiplied, alphaAt >= 0, p[alphaAt] > 0, p[alphaAt] < 255 {
                            v = min(255, v * 255 / Int(p[alphaAt]))
                        }
                        rgb[o + c] = UInt8(v)
                    }
                }
            }
            return
        }
        // Anything else is drawn into sRGB.
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw CompareError("no \(width) × \(height) context") }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        for i in 0..<(width * height) {
            rgb[3 * i] = bytes[4 * i]
            rgb[3 * i + 1] = bytes[4 * i + 1]
            rgb[3 * i + 2] = bytes[4 * i + 2]
        }
    }

    public func cgImage() -> CGImage {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for i in 0..<(width * height) {
            rgba[4 * i] = rgb[3 * i]
            rgba[4 * i + 1] = rgb[3 * i + 1]
            rgba[4 * i + 2] = rgb[3 * i + 2]
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let provider = CGDataProvider(data: Data(rgba) as CFData)!
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    public func png() throws -> Data { try Shot.encode(cgImage()) }

    public func write(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png().write(to: url, options: .atomic)
    }

    /// The part inside `r` (clipped to the image).
    public func cropped(_ r: PixelRect) -> Raster {
        let c = r.clipped(width, height)
        var out = Raster(width: c.w, height: c.h)
        for y in 0..<c.h {
            let from = 3 * ((c.y + y) * width + c.x), to = 3 * (y * c.w)
            out.rgb.replaceSubrange(to..<(to + 3 * c.w), with: rgb[from..<(from + 3 * c.w)])
        }
        return out
    }

    /// Each pixel a k × k block.
    public func magnified(_ k: Int) -> Raster {
        guard k > 1 else { return self }
        var out = Raster(width: width * k, height: height * k)
        for y in 0..<out.height {
            for x in 0..<out.width {
                let from = 3 * ((y / k) * width + x / k), to = 3 * (y * out.width + x)
                out.rgb[to] = rgb[from]
                out.rgb[to + 1] = rgb[from + 1]
                out.rgb[to + 2] = rgb[from + 2]
            }
        }
        return out
    }

    /// One pixel of each k × k block, its top left: exact for an image that was magnified nearest.
    public func sampled(_ k: Int) -> Raster {
        guard k > 1 else { return self }
        var out = Raster(width: width / k, height: height / k)
        for y in 0..<out.height { for x in 0..<out.width { out[x, y] = self[x * k, y * k] } }
        return out
    }

    /// The mean of each k × k block, for thumbnails.
    public func shrunk(_ k: Int) -> Raster {
        guard k > 1 else { return self }
        var out = Raster(width: max(1, width / k), height: max(1, height / k))
        for y in 0..<out.height {
            for x in 0..<out.width {
                var sum = SIMD3<Double>.zero
                var n = 0.0
                for dy in 0..<k where y * k + dy < height {
                    for dx in 0..<k where x * k + dx < width {
                        sum += self[x * k + dx, y * k + dy]
                        n += 1
                    }
                }
                out[x, y] = sum / max(n, 1)
            }
        }
        return out
    }

    /// `other` laid over this at (x, y).
    public mutating func paste(_ other: Raster, x: Int, y: Int) {
        for oy in 0..<other.height where y + oy >= 0 && y + oy < height {
            for ox in 0..<other.width where x + ox >= 0 && x + ox < width {
                self[x + ox, y + oy] = other[ox, oy]
            }
        }
    }
}

/// Colour as the eye compares it: CIELAB (D65) from sRGB, and ΔE as CIE76's distance in it.
public enum Colour {
    /// sRGB's decoding, 0...255 to linear light.
    static let linear: [Double] = (0..<256).map { v in
        let c = Double(v) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    static func decode(_ v: Double) -> Double {
        let c = min(max(v, 0), 255) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    /// CIELAB of an sRGB colour, 0...255 a channel.
    public static func lab(_ c: SIMD3<Double>) -> SIMD3<Double> {
        lab(linear: SIMD3(decode(c.x), decode(c.y), decode(c.z)))
    }

    static func lab(linear l: SIMD3<Double>) -> SIMD3<Double> {
        let x = (0.4124564 * l.x + 0.3575761 * l.y + 0.1804375 * l.z) / 0.95047
        let y = 0.2126729 * l.x + 0.7151522 * l.y + 0.0721750 * l.z
        let z = (0.0193339 * l.x + 0.1191920 * l.y + 0.9503041 * l.z) / 1.08883
        func f(_ t: Double) -> Double { t > 216.0 / 24389 ? cbrt(t) : (24389.0 / 27 * t + 16) / 116 }
        let (fx, fy, fz) = (f(x), f(y), f(z))
        return SIMD3(116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    /// CIE76 ΔE between two sRGB colours.
    public static func deltaE(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        let d = lab(a) - lab(b)
        return (d * d).sum().squareRoot()
    }

    public static func hex(_ c: SIMD3<Double>) -> String {
        let b = Raster.bytes(c)
        return String(format: "#%02x%02x%02x", b.0, b.1, b.2)
    }

    /// A heat map's colour for a ΔE: black at 0, through red and yellow to white at `top` and over.
    public static func heat(_ e: Double, top: Double = 20) -> SIMD3<Double> {
        let t = min(max(e / top, 0), 1)
        if t < 1.0 / 3 { return SIMD3(255 * t * 3, 0, 0) }
        if t < 2.0 / 3 { return SIMD3(255, 255 * (t - 1.0 / 3) * 3, 0) }
        return SIMD3(255, 255, 255 * (t - 2.0 / 3) * 3)
    }
}

/// An image's pixels in CIELAB, worked out once for the measurements that compare colours.
public struct LabImage {
    public var width, height: Int
    public var lab: [SIMD3<Float>]

    public init(_ raster: Raster) {
        width = raster.width
        height = raster.height
        lab = [SIMD3<Float>](repeating: .zero, count: width * height)
        let table = Colour.linear
        for i in 0..<(width * height) {
            let l = SIMD3(table[Int(raster.rgb[3 * i])], table[Int(raster.rgb[3 * i + 1])], table[Int(raster.rgb[3 * i + 2])])
            let c = Colour.lab(linear: l)
            lab[i] = SIMD3(Float(c.x), Float(c.y), Float(c.z))
        }
    }

    @inline(__always) public subscript(x: Int, y: Int) -> SIMD3<Float> { lab[y * width + x] }

    @inline(__always) static func distance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        let d = a - b
        return (d * d).sum().squareRoot()
    }
}
