/// The three colours of each alarm light, as 0xRRGGBB, and the mixing that
/// walks along them.
public enum LightColors {
    public static func colors(_ light: AlarmLight) -> [UInt32] {
        switch light {
        case .off: return []
        case .asking: return [0xffcf6b, 0xff8fa3, 0xc79bff]
        case .done: return [0x5dffb0, 0x3fd6c9, 0xa87bff]
        // Each channel is the mean of asking's and #f2352a, halves rounded up.
        case .urgent: return [0xf9824b, 0xf96267, 0xdd6895]
        }
    }

    /// A colour along the three: f wraps to 0..<1, the first half mixes a to b,
    /// the second b to c.
    public static func hue(_ colors: [UInt32], _ f: Double) -> UInt32 {
        guard colors.count == 3 else { return colors.first ?? 0 }
        var w = f - f.rounded(.down)
        if w >= 1 { w = 0 }
        return w < 0.5
            ? mix(colors[0], colors[1], w * 2)
            : mix(colors[1], colors[2], (w - 0.5) * 2)
    }

    /// Channel-wise linear mix, rounded to the nearest value.
    public static func mix(_ a: UInt32, _ b: UInt32, _ f: Double) -> UInt32 {
        var out: UInt32 = 0
        for shift in [16, 8, 0] as [UInt32] {
            let x = Double(a >> shift & 0xFF), y = Double(b >> shift & 0xFF)
            let v = min(255, max(0, (x + (y - x) * f).rounded()))
            out |= UInt32(v) << shift
        }
        return out
    }
}
