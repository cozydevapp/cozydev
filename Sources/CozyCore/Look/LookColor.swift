import Foundation

/// An 8-bit sRGB colour.
public struct RGB: Hashable, Sendable {
    public var r, g, b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r; self.g = g; self.b = b
    }

    /// Reads `#rrggbb` or `#rgb`, in any case, and nothing else.
    public init?(hex: String) {
        guard hex.hasPrefix("#") else { return nil }
        let digits = Array(hex.dropFirst().utf8)
        let values = digits.map { c -> UInt8? in
            switch c {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): return c - UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): return c - UInt8(ascii: "a") + 10
            case UInt8(ascii: "A")...UInt8(ascii: "F"): return c - UInt8(ascii: "A") + 10
            default: return nil
            }
        }
        guard !values.contains(where: { $0 == nil }) else { return nil }
        let v = values.map { $0! }
        switch v.count {
        case 3: self.init(r: v[0] * 17, g: v[1] * 17, b: v[2] * 17)
        case 6: self.init(r: v[0] << 4 | v[1], g: v[2] << 4 | v[3], b: v[4] << 4 | v[5])
        default: return nil
        }
    }

    /// Lower case with `#`.
    public var hex: String {
        String(format: "#%02x%02x%02x", r, g, b)
    }
}

/// WCAG 2's contrast ratio. (ThemeKit has a `Contrast` of its own, so the name is not reused.)
public enum ColorContrast {
    /// 1...21, the same whichever colour is given first.
    public static func ratio(_ a: RGB, _ b: RGB) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ c: RGB) -> Double {
        0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    static func linear(_ v: UInt8) -> Double {
        let s = Double(v) / 255
        return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
    }
}

extension RGB {
    /// A mix in sRGB: `t` of the way from this colour toward `other`, rounded to 8 bits.
    public func mixed(_ t: Double, toward other: RGB) -> RGB {
        func one(_ a: UInt8, _ b: UInt8) -> UInt8 {
            UInt8(max(0, min(255, (Double(a) + (Double(b) - Double(a)) * t).rounded())))
        }
        return RGB(r: one(r, other.r), g: one(g, other.g), b: one(b, other.b))
    }

    /// The colour with its OKLCH lightness moved by `delta` and held to 0...1; its chroma is lowered, keeping the hue,
    /// only as far as sRGB needs.
    public func lightness(shiftedBy delta: Double) -> RGB {
        let lab = Oklab(self)
        let l = max(0, min(1, lab.l + delta))
        let chroma = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        let hue = atan2(lab.b, lab.a)
        func at(_ c: Double) -> (Double, Double, Double) {
            Oklab.linearRGB(l: l, a: c * cos(hue), b: c * sin(hue))
        }
        func inGamut(_ v: (Double, Double, Double)) -> Bool {
            let eps = 1e-6
            return [v.0, v.1, v.2].allSatisfy { $0 >= -eps && $0 <= 1 + eps }
        }
        var c = chroma
        if !inGamut(at(chroma)) {
            var lo = 0.0, hi = chroma
            for _ in 0..<40 {
                let mid = (lo + hi) / 2
                if inGamut(at(mid)) { lo = mid } else { hi = mid }
            }
            c = lo
        }
        let v = at(c)
        return RGB(r: Oklab.encode(v.0), g: Oklab.encode(v.1), b: Oklab.encode(v.2))
    }
}

/// Björn Ottosson's Oklab (public domain, https://bottosson.github.io/posts/oklab/).
struct Oklab {
    var l, a, b: Double

    init(_ c: RGB) {
        let r = ColorContrast.linear(c.r), g = ColorContrast.linear(c.g), bl = ColorContrast.linear(c.b)
        let l_ = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * bl)
        let m_ = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * bl)
        let s_ = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * bl)
        l = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        a = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        b = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    }

    /// Linear sRGB, unclamped.
    static func linearRGB(l: Double, a: Double, b: Double) -> (Double, Double, Double) {
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let lc = l_ * l_ * l_, mc = m_ * m_ * m_, sc = s_ * s_ * s_
        return (
            4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
            -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
            -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc
        )
    }

    static func encode(_ v: Double) -> UInt8 {
        let x = max(0, min(1, v))
        let s = x <= 0.0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - 0.055
        return UInt8(max(0, min(255, (s * 255).rounded())))
    }
}

/// The gate a colour must pass to be read: the nearest colour that reaches the bar.
public enum LookGate {
    public static let bar = 4.9

    /// `color` itself when its measure reaches the bar; else the colour at the smallest change of lightness that does,
    /// searched both ways in steps of 0.005 with the 8-bit colour measured; when none does, the one with the greatest
    /// measure.
    public static func nearest(_ color: RGB, measure: (RGB) -> Double) -> RGB {
        let own = measure(color)
        if own >= bar { return color }
        var best = color, bestMeasure = own
        let l0 = Oklab(color).l
        var open = [1.0, -1.0]   // the directions still being searched
        var step = 1
        while !open.isEmpty {
            let delta = Double(step) * 0.005
            for sign in open {
                // Past 0 or 1 the shift is held to the end, which is measured once; then the direction is done.
                let target = l0 + sign * delta
                let atEnd = target <= 0 || target >= 1
                let d = (max(0, min(1, target)) - l0)
                let candidate = color.lightness(shiftedBy: d)
                let m = measure(candidate)
                if m >= bar { return candidate }
                if m > bestMeasure { best = candidate; bestMeasure = m }
                if atEnd { open.removeAll { $0 == sign } }
            }
            step += 1
        }
        return best
    }
}
