import Foundation

/// One mark of a free layer: a dot, a lens, a square or a ring lying anywhere over the cells, placed in quarter points
/// and drawn by its own shape over the marks (GlyphFree.metal). 8 bytes, little-endian.
///
/// The low word, from its lowest bit: x 11 (bits 0–10), quarter points leftward from the canvas's right edge, so a mark
/// keeps its distance to the edge the canvas is anchored to; y 13 (11–23), quarter points down from the canvas's top;
/// size 8 (24–31), `v`, the mark's size `32 × (v / 255)²` points, finer where marks are small. The high word: mark 4
/// (32–35, `GlyphMark`'s raw value), angle 8 (36–43, 1/256 of a turn, counter-clockwise on screen), ink 12 (44–55),
/// alpha 4 (56–59), add 1 (60: its ink is added to what lies under it and it covers nothing), weight 3 (61–63: a
/// lens's thickness 0...7; a dot of weight 4...7 has a soft edge up to half its size).
public struct GlyphFreeMark: Equatable, Sendable {
    public let raw: UInt64

    public static let bytes = 8
    /// The marks a free mark may be.
    public static let marks: [GlyphMark] = [.dot, .lens, .square, .ring]

    public init(raw: UInt64) { self.raw = raw }

    /// A mark at `fromRight` points left of the canvas's right edge and `y` points below its top, `size` points
    /// across, turned by `angle` radians, of `ink` at `alpha` 0...1. It rounds each to its bits; the ranges are the
    /// caller's to keep (the builder's and the tests'), as the reader refuses data outside them.
    public init(
        fromRight: Double, y: Double, size: Double, mark: GlyphMark, angle: Double, ink: Int, alpha: Double,
        add: Bool, weight: Int
    ) {
        precondition((0...2047.0 / 4).contains(fromRight) && (0...8191.0 / 4).contains(y), "a free mark's place out of range")
        precondition(size > 0 && size <= GlyphCaps.freeMarkPoints, "a free mark's size out of range")
        precondition(Self.marks.contains(mark), "a free mark is a dot, a lens, a square or a ring")
        precondition(angle.isFinite && (0...4095).contains(ink), "a free mark's angle or ink out of range")
        precondition((0...1).contains(alpha) && (0...7).contains(weight), "a free mark's alpha or weight out of range")
        let x = UInt64((fromRight * 4).rounded()), down = UInt64((y * 4).rounded())
        let v = UInt64(max(1, (255 * (size / GlyphCaps.freeMarkPoints).squareRoot()).rounded()))
        // Within a turn before it is made a whole number, so no angle is too large for one.
        let turns = angle.truncatingRemainder(dividingBy: 2 * .pi) / (2 * .pi)
        let steps = (Int((turns * 256).rounded()) % 256 + 256) % 256
        var raw = x | down << 11 | v << 24
        raw |= UInt64(mark.rawValue) << 32 | UInt64(steps) << 36 | UInt64(ink) << 44
        raw |= UInt64((alpha * 15).rounded()) << 56 | (add ? 1 << 60 : 0) | UInt64(weight) << 61
        self.raw = raw
    }

    /// Points left of the canvas's right edge.
    public var fromRight: Double { Double(raw & 0x7ff) / 4 }
    /// Points below the canvas's top.
    public var y: Double { Double(raw >> 11 & 0x1fff) / 4 }
    /// The size's step `v`, 0...255; the reader refuses 0.
    public var sizeStep: Int { Int(raw >> 24 & 0xff) }
    /// Points across.
    public var size: Double {
        let share = Double(sizeStep) / 255
        return GlyphCaps.freeMarkPoints * share * share
    }
    /// The mark's number as the bits hold it, known or not.
    public var markNumber: Int { Int(raw >> 32 & 0xf) }
    /// The mark; `.none` for a number the engine does not have (the reader refuses those and any that is no free mark).
    public var mark: GlyphMark { GlyphMark(rawValue: markNumber) ?? .none }
    /// Radians, counter-clockwise on screen, 0 up to a turn.
    public var angle: Double { Double(raw >> 36 & 0xff) / 256 * 2 * .pi }
    public var ink: Int { Int(raw >> 44 & 0xfff) }
    public var alpha: Double { Double(raw >> 56 & 0xf) / 15 }
    public var add: Bool { raw >> 60 & 1 == 1 }
    public var weight: Int { Int(raw >> 61 & 0x7) }
    /// What the mark covers at most, its size squared, in square points.
    public var area: Double { size * size }

    /// The mark at `index` of a free layer's records. The caller keeps `index` inside `data.count / bytes`.
    public static func at(_ index: Int, in data: Data) -> GlyphFreeMark {
        let start = data.startIndex + index * bytes
        var raw: UInt64 = 0
        for i in 0..<bytes { raw |= UInt64(data[start + i]) << (8 * i) }
        return GlyphFreeMark(raw: raw)
    }

    /// Appends the mark's eight bytes, lowest first.
    public func append(to data: inout Data) {
        for i in 0..<Self.bytes { data.append(UInt8(truncatingIfNeeded: raw >> (8 * i))) }
    }
}
