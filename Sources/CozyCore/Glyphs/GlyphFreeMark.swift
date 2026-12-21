import Foundation

/// One mark of a free layer: a dot, a lens, a square or a ring lying anywhere over the cells, placed in quarter points
/// and drawn by its own shape over the marks (GlyphFree.metal). 8 bytes in a strip's file, 12 in a screen's (R11),
/// little-endian.
///
/// The low word, from its lowest bit: x 11 (bits 0–10), quarter points leftward from the canvas's right edge, so a mark
/// keeps its distance to the edge the canvas is anchored to; y 13 (11–23), quarter points down from the canvas's top;
/// size 8 (24–31), `v`, the mark's size `32 × (v / 255)²` points, finer where marks are small. The high word: mark 4
/// (32–35, `GlyphMark`'s raw value), angle 8 (36–43, 1/256 of a turn, counter-clockwise on screen), ink 12 (44–55),
/// alpha 4 (56–59), add 1 (60: its ink is added to what lies under it and it covers nothing), weight 3 (61–63: a
/// lens's thickness 0...7; a dot of weight 4...7 has a soft edge up to half its size).
///
/// A screen's mark has a third word, `high`: bits 0–15 the high bits of x (27 bits of quarter points in all) and bits
/// 16–18 the high bits of y (16 in all, since a canvas of 512 rows of 8 pt is 4 096 pt tall); its other bits are clear
/// and the reader refuses them. A strip's mark has no third word, and its `high` is 0.
public struct GlyphFreeMark: Equatable, Sendable {
    public let raw: UInt64
    /// The third word of a screen's mark; 0 for a mark whose place fits a strip's bits.
    public let high: UInt32

    /// A strip's record; a screen's is `bytes(for: .screen)`.
    public static let bytes = 8

    /// The bytes a free mark takes in a form's file: a strip's eight, a screen's twelve.
    public static func bytes(for form: GlyphForm) -> Int { form == .strip ? 8 : 12 }
    /// The marks a free mark may be.
    public static let marks: [GlyphMark] = [.dot, .lens, .square, .ring]

    public init(raw: UInt64, high: UInt32 = 0) {
        self.raw = raw
        self.high = high
    }

    /// A mark at `fromRight` points left of the canvas's right edge and `y` points below its top, `size` points
    /// across, turned by `angle` radians, of `ink` at `alpha` 0...1. It rounds each to its bits; the ranges are the
    /// caller's to keep (the builder's and the tests'), as the reader refuses data outside them.
    public init(
        fromRight: Double, y: Double, size: Double, mark: GlyphMark, angle: Double, ink: Int, alpha: Double,
        add: Bool, weight: Int
    ) {
        precondition(
            (0...134_217_727.0 / 4).contains(fromRight) && (0...65_535.0 / 4).contains(y), "a free mark's place out of range")
        precondition(size > 0 && size <= GlyphCaps.freeMarkPoints, "a free mark's size out of range")
        precondition(Self.marks.contains(mark), "a free mark is a dot, a lens, a square or a ring")
        precondition(angle.isFinite && (0...4095).contains(ink), "a free mark's angle or ink out of range")
        precondition((0...1).contains(alpha) && (0...7).contains(weight), "a free mark's alpha or weight out of range")
        let x = UInt64((fromRight * 4).rounded()), down = UInt64((y * 4).rounded())
        let v = UInt64(max(1, (255 * (size / GlyphCaps.freeMarkPoints).squareRoot()).rounded()))
        // Within a turn before it is made a whole number, so no angle is too large for one.
        let turns = angle.truncatingRemainder(dividingBy: 2 * .pi) / (2 * .pi)
        let steps = (Int((turns * 256).rounded()) % 256 + 256) % 256
        var raw = x & 0x7ff | (down & 0x1fff) << 11 | v << 24
        raw |= UInt64(mark.rawValue) << 32 | UInt64(steps) << 36 | UInt64(ink) << 44
        raw |= UInt64((alpha * 15).rounded()) << 56 | (add ? 1 << 60 : 0) | UInt64(weight) << 61
        self.raw = raw
        high = UInt32(x >> 11) | UInt32(down >> 13) << 16
    }

    /// Points left of the canvas's right edge.
    public var fromRight: Double { Double(raw & 0x7ff | UInt64(high & 0xffff) << 11) / 4 }
    /// Points below the canvas's top.
    public var y: Double { Double(raw >> 11 & 0x1fff | UInt64(high >> 16 & 0x7) << 13) / 4 }
    /// Whether the third word has a bit set past x's and y's: set only by a record, for the reader to refuse.
    public var hasSparePlaceBits: Bool { high >> 19 != 0 }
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

    /// The mark at `index` of a strip's free layer's records. The caller keeps `index` inside `data.count / bytes`.
    public static func at(_ index: Int, in data: Data) -> GlyphFreeMark { at(index, in: data, form: .strip) }

    /// The mark at `index` of a free layer's records in `form`. The caller keeps `index` inside `data.count /
    /// bytes(for: form)`.
    public static func at(_ index: Int, in data: Data, form: GlyphForm) -> GlyphFreeMark {
        let size = bytes(for: form)
        return GlyphFreeMark(record: data[(data.startIndex + index * size)...], form: form)
    }

    /// The mark whose record in `form` begins `record`, which holds at least `bytes(for: form)` bytes.
    public init(record: Data, form: GlyphForm) {
        let start = record.startIndex
        var raw: UInt64 = 0, high: UInt32 = 0
        for i in 0..<8 { raw |= UInt64(record[start + i]) << (8 * i) }
        if form == .screen { for i in 0..<4 { high |= UInt32(record[start + 8 + i]) << (8 * i) } }
        self.init(raw: raw, high: high)
    }

    /// Appends the mark's eight bytes, lowest first: a strip's record.
    public func append(to data: inout Data) { append(to: &data, form: .strip) }

    /// Appends the mark's record in `form`, lowest byte first: a strip's eight bytes, a screen's twelve. A strip's
    /// record has no room for a place past its bits, which the builder and the tests keep to.
    public func append(to data: inout Data, form: GlyphForm) {
        precondition(form == .screen || high == 0, "a free mark's place past what a strip's record holds")
        for i in 0..<8 { data.append(UInt8(truncatingIfNeeded: raw >> (8 * i))) }
        if form == .screen { for i in 0..<4 { data.append(UInt8(truncatingIfNeeded: high >> (8 * i))) } }
    }
}
