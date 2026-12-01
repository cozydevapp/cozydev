import Foundation

/// An opaque image in linear light, the top row first: what the perceptual measure compares.
public struct PerceptualImage: Equatable {
    public var width: Int
    public var height: Int
    public var linear: [SIMD3<Float>]

    /// sRGB's decoding, 0...255 to linear light.
    static let decode: [Float] = (0..<256).map { v in
        let c = Double(v) / 255
        return Float(c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
    }

    /// Opaque sRGB bytes, `channels` (3 or 4, the fourth left alone) a pixel.
    public init(width: Int, height: Int, srgb: [UInt8], channels: Int) {
        self.width = width
        self.height = height
        let count = min(width * height, srgb.count / max(channels, 1))
        linear = [SIMD3<Float>](repeating: .zero, count: width * height)
        for i in 0..<count {
            let p = i * channels
            linear[i] = SIMD3(Self.decode[Int(srgb[p])], Self.decode[Int(srgb[p + 1])], Self.decode[Int(srgb[p + 2])])
        }
    }

    /// A layer's premultiplied pixels laid over an opaque sRGB colour (`RGBAImage.opaque(over:)`).
    public init(_ image: RGBAImage, over background: (r: UInt8, g: UInt8, b: UInt8)) {
        self.init(width: image.width, height: image.height, srgb: image.opaque(over: background), channels: 3)
    }
}

extension RGBAImage {
    /// The pixels laid over an opaque sRGB colour, three bytes a pixel, in the encoded values as Core Graphics lays a
    /// shot's layers over the ink.
    public func opaque(over background: (r: UInt8, g: UInt8, b: UInt8)) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: width * height * 3)
        let under = [Int(background.r), Int(background.g), Int(background.b)]
        for i in 0..<(width * height) {
            let a = Int(pixels[4 * i + 3])
            for c in 0..<3 {
                out[3 * i + c] = UInt8(min(255, Int(pixels[4 * i + c]) + (under[c] * (255 - a) + 127) / 255))
            }
        }
        return out
    }
}

/// How far two images may differ and still be the same look: the mean ΔE over the frame, and the mean ΔE of the
/// worst tile (`Perceptual.tile` pixels a side).
public struct PerceptualTolerance: Equatable, Sendable {
    public var mean: Double
    public var tile: Double

    public init(mean: Double, tile: Double) {
        self.mean = mean
        self.tile = tile
    }

    /// The reference frames' tolerance (ruling R42), chosen from Lighthouse's renders (Themes/theme-tools.md has the table).
    /// A mean ΔE of 1 is about the least difference the eye sees between two flat colours side by side (CIE76's
    /// just-noticeable difference is 1 to 2.3), so a drift of the whole frame's colour shows there. A worst tile of
    /// 2.5 sits between what another GPU's rounding could do and the smallest part we lock: every channel off by a
    /// level here and there and one pixel in a hundred taking a neighbour's value gives a worst tile of at most 1.73
    /// (Lighthouse's day, where the sun's dots are the sharpest), while the man one pixel aside gives 10.2, the front plates
    /// left out 5.1 by day and Lighthouse's props left out 48. The storm's rain left out gives 2.0 and passes: in a still
    /// the faint streaks are about as much as the rounding.
    public static let standard = PerceptualTolerance(mean: 1, tile: 2.5)
}

/// What the measure found between two images.
public struct PerceptualDifference: Equatable, CustomStringConvertible {
    /// The mean ΔE over the frame; infinity when the sizes differ.
    public var mean: Double
    /// The worst tile's mean ΔE, and that tile's top left corner.
    public var worstTile: Double
    public var tileX: Int, tileY: Int
    /// The share of pixels over ΔE 10, a plain difference anyone sees, for the report.
    public var shareOver10: Double

    public func within(_ tolerance: PerceptualTolerance) -> Bool {
        mean <= tolerance.mean && worstTile <= tolerance.tile
    }

    public var description: String {
        guard mean.isFinite else { return "the sizes differ" }
        return String(
            format: "mean ΔE %.2f, worst tile ΔE %.2f at %d,%d, %.3f %% of pixels over ΔE 10", mean, worstTile, tileX,
            tileY, shareOver10 * 100)
    }
}

/// The difference the eye sees between two renders of a look, as the reference frames judge it (ruling R42).
///
/// Each image is blurred by a 3 × 3 binomial kernel in linear light, then taken to CIELAB (D65), and ΔE is CIE76's
/// distance a pixel. The blur is the eye's: a scene pixel is two device pixels on a Retina display, about
/// 1.5 minutes of arc at 50 cm, which is the eye's acuity, so what lies within a pixel or so is merged as the eye
/// merges it. That lets a dot's rim or a star off by a level of rounding, which is all another GPU changes, count for
/// little, while a colour that drifts, a part that moves and a part that goes missing still stand out: the first in
/// the mean over the frame, the others in the worst tile.
public enum Perceptual {
    /// A tile's side in pixels, about the man's own size: small enough that a part the size of him or his rod is a
    /// large share of one, large enough that a few flipped rims average out (at 8 they barely do, at 16 the man one
    /// pixel aside counts half as much).
    public static let tile = 12

    public static func compare(_ a: PerceptualImage, _ b: PerceptualImage) -> PerceptualDifference {
        guard a.width == b.width, a.height == b.height, a.width > 0, a.height > 0 else {
            return PerceptualDifference(mean: .infinity, worstTile: .infinity, tileX: 0, tileY: 0, shareOver10: 1)
        }
        let map = deltaE(a, b)
        let width = a.width, height = a.height
        var sum = 0.0, over = 0
        for e in map {
            sum += Double(e)
            if e > 10 { over += 1 }
        }
        var worst = 0.0, at = (0, 0)
        for ty in stride(from: 0, to: height, by: tile) {
            for tx in stride(from: 0, to: width, by: tile) {
                var tileSum = 0.0, n = 0
                for y in ty..<min(ty + tile, height) {
                    for x in tx..<min(tx + tile, width) {
                        tileSum += Double(map[y * width + x])
                        n += 1
                    }
                }
                let mean = tileSum / Double(n)
                if mean > worst {
                    worst = mean
                    at = (tx, ty)
                }
            }
        }
        let count = Double(width * height)
        return PerceptualDifference(
            mean: sum / count, worstTile: worst, tileX: at.0, tileY: at.1, shareOver10: Double(over) / count)
    }

    /// ΔE a pixel between the two images, each blurred first; the images are the same size.
    public static func deltaE(_ a: PerceptualImage, _ b: PerceptualImage) -> [Float] {
        let la = blurred(a).map(lab), lb = blurred(b).map(lab)
        return zip(la, lb).map { pair in
            let d = pair.0 - pair.1
            return (d * d).sum().squareRoot()
        }
    }

    /// The image under a 3 × 3 binomial kernel (1 2 1 by 1 2 1, over 16), its edges repeated.
    static func blurred(_ image: PerceptualImage) -> [SIMD3<Float>] {
        let w = image.width, h = image.height
        var across = [SIMD3<Float>](repeating: .zero, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let l = image.linear[y * w + max(x - 1, 0)], c = image.linear[y * w + x]
                let r = image.linear[y * w + min(x + 1, w - 1)]
                across[y * w + x] = (l + 2 * c + r) * 0.25
            }
        }
        var out = across
        for y in 0..<h {
            for x in 0..<w {
                let u = across[max(y - 1, 0) * w + x], c = across[y * w + x], d = across[min(y + 1, h - 1) * w + x]
                out[y * w + x] = (u + 2 * c + d) * 0.25
            }
        }
        return out
    }

    /// CIELAB (D65) of a colour in linear sRGB.
    public static func lab(_ l: SIMD3<Float>) -> SIMD3<Float> {
        let x = (0.4124564 * l.x + 0.3575761 * l.y + 0.1804375 * l.z) / 0.95047
        let y = 0.2126729 * l.x + 0.7151522 * l.y + 0.0721750 * l.z
        let z = (0.0193339 * l.x + 0.1191920 * l.y + 0.9503041 * l.z) / 1.08883
        func f(_ t: Float) -> Float { t > 216.0 / 24389 ? cbrt(t) : (24389.0 / 27 * t + 16) / 116 }
        let (fx, fy, fz) = (f(x), f(y), f(z))
        return SIMD3(116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }
}
