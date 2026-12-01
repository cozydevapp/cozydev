import Foundation

/// paint.ts:56-68, with JavaScript's ToInt32 and wrapping multiplies.
public enum SlotHash {
    public static func hash(_ n: Int64) -> UInt32 {
        var x = UInt32(bitPattern: Int32(truncatingIfNeeded: n)) &* 0x2c1b_3c6d
        x ^= x >> 12
        x = x &* 0x297a_2d39
        x ^= x >> 15
        return x
    }

    /// A repeatable number in [0, 1) for a seed.
    public static func rand(_ n: Int64) -> Double {
        Double(hash(n)) / 4_294_967_296
    }
}
