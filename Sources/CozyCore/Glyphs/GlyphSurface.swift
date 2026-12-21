import Foundation

/// What a theme's tone cells are drawn in: a ramp of inks the tone runs along, and how a pixel picks between two of
/// them against a threshold fixed to the canvas. Its bounds are `GlyphCaps.toneRamp` and those beside it.
public struct GlyphSurface: Equatable, Sendable {
    /// The threshold a pixel's tone is held against: the 8 × 8 ordered matrix or 64 × 64 ranks of blue noise
    /// (`GlyphThreshold`).
    public enum Threshold: String, Sendable, CaseIterable { case bayer, blue }

    /// A shine on a cloud's points in tone: `strength × max(dot(n, h), 0)^tightness` added to a point's tone.
    public struct Gloss: Equatable, Sendable {
        public var strength: Double
        public var tightness: Double

        public init(strength: Double, tightness: Double) {
            self.strength = strength
            self.tightness = tightness
        }
    }

    /// The inks a tone runs through, from tone 0 to tone 1: 2 to 8 of the theme's inks.
    public var ramp: [Int]
    /// 0...1: 1 steps from one ink to the next where the threshold says, 0 blends them.
    public var dither: Double
    /// The threshold's texel in the theme's points: 0.5, 1 or 2.
    public var grain: Double
    public var threshold: Threshold
    /// 0...4: how much of the glow's light at a pixel adds to its tone.
    public var takes: Double
    /// The ramp a pixel takes where its tone is mostly the glow's, as many inks as `ramp`; nil for none.
    public var lit: [Int]?
    public var gloss: Gloss?
    /// How the surface's cells feed the glow: their tone times `strength` in its ramp's ink, to `reach`.
    public var emits: GlyphEmit?

    public init(
        ramp: [Int], dither: Double = 1, grain: Double = 1, threshold: Threshold = .bayer, takes: Double = 0,
        lit: [Int]? = nil, gloss: Gloss? = nil, emits: GlyphEmit? = nil
    ) {
        self.ramp = ramp
        self.dither = dither
        self.grain = grain
        self.threshold = threshold
        self.takes = takes
        self.lit = lit
        self.gloss = gloss
        self.emits = emits
    }
}

/// One tone cell of a tone layer, six bytes (R1). The 48 bits, little-endian, from the lowest: the column's low 11
/// (bits 0–10) and the row 13 (11–23), counted in the layer's own steps from the canvas's top-left in the density
/// drawn; the tone 8 (24–31), 0 to 255 for 0 to 1; the surface's low 5 (32–36), an index of the theme's surfaces; the
/// coverage 4 (37–40), 15 for a full cell and less for one that sinks into what lies under it; the surface's sixth bit
/// (41) and the column's high 3 (42–44), so that a cell names one of 64 surfaces and stands in one of 16 384 columns;
/// bits 45–47 clear. A cell of the first 32 surfaces and 2 048 columns has 41–44 clear and is written as before.
///
/// Its records are six bytes as a `GlyphCell`'s are, and are never read as one: whatever reads a layer's cells as
/// cells passes a layer with `tone` over.
public struct GlyphToneCell: Equatable, Sendable {
    public static let recordBytes = 6
    /// The coverage of a full cell.
    public static let full = 15

    public var column: Int, row: Int, tone: Int, surface: Int, coverage: Int
    /// Whether bits 45–47 were set: set only by `at`, for the reader to refuse.
    public private(set) var hasSpareBits = false

    public init(column: Int, row: Int, tone: Int, surface: Int, coverage: Int = full) {
        precondition((0...16_383).contains(column) && (0...8191).contains(row), "a tone cell's column or row out of range")
        precondition((0...255).contains(tone) && (0...63).contains(surface), "a tone cell's tone or surface out of range")
        precondition((0...15).contains(coverage), "a tone cell's coverage out of range")
        self.column = column
        self.row = row
        self.tone = tone
        self.surface = surface
        self.coverage = coverage
    }

    private init(raw: UInt64) {
        column = Int(raw & 0x7ff | (raw >> 42 & 0x7) << 11)
        row = Int(raw >> 11 & 0x1fff)
        tone = Int(raw >> 24 & 0xff)
        surface = Int(raw >> 32 & 0x1f | (raw >> 41 & 0x1) << 5)
        coverage = Int(raw >> 37 & 0xf)
        hasSpareBits = raw >> 45 != 0
    }

    /// The cell's 48 bits, each field held to its own.
    var raw: UInt64 {
        UInt64(column & 0x7ff) | UInt64(row & 0x1fff) << 11 | UInt64(tone & 0xff) << 24
            | UInt64(surface & 0x1f) << 32 | UInt64(coverage & 0xf) << 37
            | UInt64(surface >> 5 & 0x1) << 41 | UInt64(column >> 11 & 0x7) << 42
    }

    /// The tone cell at `index` of a tone layer's records. The caller keeps `index` inside `data.count / recordBytes`.
    public static func at(_ index: Int, in data: Data) -> GlyphToneCell {
        let start = data.startIndex + index * recordBytes
        var raw: UInt64 = 0
        for i in 0..<recordBytes { raw |= UInt64(data[start + i]) << (8 * i) }
        return GlyphToneCell(raw: raw)
    }

    /// Appends the cell's six bytes, lowest first.
    public func append(to data: inout Data) {
        let raw = raw
        for i in 0..<Self.recordBytes { data.append(UInt8(truncatingIfNeeded: raw >> (8 * i))) }
    }
}

/// What makes a layer a tone layer: its cells are `GlyphToneCell` records laid on the tone grid, `step` tone cells a
/// side each (1, 2 or 4), and with `lift` each adds its tone to what lies under it rather than laying a cell. Its
/// frames count its records as a free layer's count its marks (`GlyphFrame(first:, shades: 0, puts: n)`).
public struct GlyphToneLayer: Equatable, Sendable {
    public var step: Int
    public var lift: Bool

    public init(step: Int = 1, lift: Bool = false) {
        self.step = step
        self.lift = lift
    }
}
