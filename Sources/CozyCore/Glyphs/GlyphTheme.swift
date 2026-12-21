import Foundation

// A glyph theme: a grid of cells of 2 to 8 of the theme's points a side (3 × 3 unless it says), each holding one mark
// in one ink. Format 2 holds it (`GlyphFile`); only data,
// never code.

/// Which composition a canvas is: the strip's, right of a terminal's text, or the screen's, which covers a whole view.
public enum GlyphForm: String, Codable, Sendable, CaseIterable { case strip, screen }

/// Where a screen canvas's eye rests: a share 0...1 of the canvas's width from its left and of its height from its top.
public struct GlyphFocus: Equatable, Sendable, Codable {
    public var x: Double, y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// The canvas in cells, which form it is, and where it keeps to: a strip canvas to an edge of the window's height, a
/// screen canvas round its focus.
public struct GlyphCanvas: Equatable, Sendable, Codable {
    public enum Anchor: String, Codable, Sendable { case top, middle, bottom }
    /// How a cell's ground meets its neighbours': soft flows from cell to cell, hard keeps each cell's own colour from
    /// edge to edge.
    public enum Ground: String, Codable, Sendable { case soft, hard }
    /// Columns and rows in density 1's cells, and the edge a strip canvas keeps to. A screen canvas has no anchor in
    /// its file; read back it holds `.bottom`, which nothing reads.
    public var columns: Int, rows: Int, anchor: Anchor
    /// The strip's or the screen's.
    public var form: GlyphForm
    /// A screen canvas's focus; nil for a strip canvas, never nil for a screen canvas.
    public var focus: GlyphFocus?
    /// Density 1's cell in the theme's points, each side within `GlyphCaps.cellSide`.
    public var cell: GlyphCellSize
    /// The densities the theme is drawn in, rising from 1; a density *d*'s cell is the cell's sides over *d*.
    public var densities: [Double]
    /// How the cells' grounds meet; the same in every density.
    public var ground: Ground
    /// The tone cells a cell's side holds, 1, 2 or 4 (`GlyphCaps.tones`); nil for a theme without tone.
    public var tone: Int?

    public init(
        columns: Int, rows: Int, anchor: Anchor, cell: GlyphCellSize = .standard, densities: [Double] = [1],
        ground: Ground = .soft, tone: Int? = nil, form: GlyphForm = .strip, focus: GlyphFocus? = nil
    ) {
        self.columns = columns
        self.rows = rows
        self.anchor = anchor
        self.form = form
        self.focus = focus
        self.cell = cell
        self.densities = densities
        self.ground = ground
        self.tone = tone
    }

    /// The tone cell in the theme's points, density 1's cell's sides over `tone`; nil without a tone, and for a tone
    /// that is not one of `GlyphCaps.tones` or does not divide both of the cell's sides, which the engine draws as a
    /// canvas without tone. A tone cell's sides are whole points.
    public var toneCell: GlyphCellSize? {
        guard let tone, GlyphCaps.tones.contains(tone), cell.width % tone == 0, cell.height % tone == 0,
            cell.width > 0, cell.height > 0
        else { return nil }
        return GlyphCellSize(width: cell.width / tone, height: cell.height / tone)
    }

    /// The tone the engine draws the canvas in: `tone` where it has a tone cell, else 1.
    public var drawnTone: Int { toneCell == nil ? 1 : tone ?? 1 }

    /// The canvas's columns in a density's cells: density 1's count times the density, rounded.
    public func columns(at density: Double) -> Int { Self.count(columns, at: density) }
    /// The canvas's rows in a density's cells: density 1's count times the density, rounded.
    public func rows(at density: Double) -> Int { Self.count(rows, at: density) }

    private static func count(_ n: Int, at density: Double) -> Int {
        // Bounded in Double before it is made a whole number, so a hand-made canvas or density never traps.
        let d = density.isFinite ? min(max(density, GlyphFit.densities.lowerBound), GlyphFit.densities.upperBound) : 1
        return Int((Double(min(max(n, 0), 1 << 20)) * d).rounded())
    }
}

/// What a cell holds. The raw value is what a cell's bits and the file's head carry.
///
/// A lens is a fat short stroke that thins toward its ends; its `size` holds its angle in its low four bits (k × π/16,
/// counter-clockwise on screen from lying flat) and its weight 0...3 in its high two. A square is a rounded box and a
/// ring a hollow circle, both sized by `size` as a dot is. A character is one of the theme's characters (`GlyphChars`),
/// its `size` which of them, 0 to the set's count less one; it has no size, angle or weight of its own.
public enum GlyphMark: Int, Sendable, CaseIterable, Codable {
    case none = 0, dot, dash, bar, long, slash, backslash, lens, square, ring, char

    /// A lens's size for an angle in radians, counter-clockwise on screen from lying flat, and a weight 0...3: the
    /// angle to the nearest sixteenth of a half turn, since a lens turned by a half turn is the same lens. An angle
    /// that is not finite lies flat.
    public static func lensSize(angle: Double, weight: Int) -> Int {
        precondition((0...3).contains(weight), "a lens's weight out of range")
        // Within a half turn before it is made a whole number, so no angle is too large for one.
        let turned = angle.isFinite ? angle.truncatingRemainder(dividingBy: .pi) : 0
        let k = Int((turned / (.pi / 16)).rounded())
        return (k % 16 + 16) % 16 | weight << 4
    }
}

/// One cell of a layer, 6 bytes in memory. A put: column, row, mark, size 0...63, ink 0...4095, through 0...7
/// (how much of what lies under shows), ground 0...7 (the ground's share of the ink; 0 is no ground, and leaves the
/// ground under the put as it lies), whether it is a tile (its own ground, unblended with its neighbours', inside a
/// darker joint), and whether it emits (feeds the theme's glow with its own ink at its layer's `emit`). A shade: column, row, factor 0...255. A light: column, row, ink, strength
/// 0...255, whether it lays its ink times its strength onto the ink and ground of its own cell, leaving the mark as it
/// is, and which reach of the glow it feeds, if any. A light lays or feeds, or both.
///
/// The 48 bits, little-endian, from the lowest: column 7 (bits 0–6), row 9 (7–15), the shade flag 1 (16). A put then
/// has mark 5 (17–21), size 6 (22–27), ink 12 (28–39), through 3 (40–42), ground 3 (43–45), the tile 1 (46) and
/// emits 1 (47). A shade has factor 8 (17–24), and bits 25–47 spare. A light is a shade-kind cell with the light flag
/// (25): it lays 1 (17), feeds 1 (18), feeds the wide reach 1 (19, only with 18), then bits 20–24 spare, ink 12
/// (26–37), strength 8 (38–45), and bits 46–47 spare. Spare bits are always clear. In a frame a light is counted among
/// the shades.
public struct GlyphCell: Equatable, Sendable {
    /// The cell's 48 bits in the low end of the word; the top 16 are clear.
    public let raw: UInt64

    public static let bytes = 6

    /// The bits a put may set, and those a shade may set.
    static let putBits: UInt64 = (1 << 48) - 1
    static let shadeBits: UInt64 = (1 << 25) - 1
    /// The bits a light may set: all up to its strength's last but 20–24.
    static let lightBits: UInt64 = ((1 << 46) - 1) & ~(0x1f << 20)

    public init(raw: UInt64) { self.raw = raw }

    public static func put(
        column: Int, row: Int, mark: GlyphMark, size: Int, ink: Int, through: Int, ground: Int, tile: Bool = false,
        emits: Bool = false
    ) -> GlyphCell {
        precondition((0...127).contains(column) && (0...511).contains(row), "a cell's column or row out of range")
        precondition((0...63).contains(size) && (0...4095).contains(ink), "a put's size or ink out of range")
        precondition((0...7).contains(through) && (0...7).contains(ground), "a put's through or ground out of range")
        var raw = UInt64(column) | UInt64(row) << 7
        raw |= UInt64(mark.rawValue) << 17 | UInt64(size) << 22 | UInt64(ink) << 28
        raw |= UInt64(through) << 40 | UInt64(ground) << 43 | (tile ? 1 << 46 : 0) | (emits ? 1 << 47 : 0)
        return GlyphCell(raw: raw)
    }

    public static func shade(column: Int, row: Int, factor: Int) -> GlyphCell {
        precondition((0...127).contains(column) && (0...511).contains(row), "a cell's column or row out of range")
        precondition((0...255).contains(factor), "a shade's factor out of range")
        return GlyphCell(raw: UInt64(column) | UInt64(row) << 7 | 1 << 16 | UInt64(factor) << 17)
    }

    /// A light of `ink` at `strength` 0...255; `lays` puts its ink times its strength onto its own cell's ink and
    /// ground, `feeds` gives it to that reach of the theme's glow.
    public static func light(
        column: Int, row: Int, ink: Int, strength: Int, lays: Bool, feeds: GlyphReach? = nil
    ) -> GlyphCell {
        precondition((0...127).contains(column) && (0...511).contains(row), "a cell's column or row out of range")
        precondition((0...4095).contains(ink) && (0...255).contains(strength), "a light's ink or strength out of range")
        var raw = UInt64(column) | UInt64(row) << 7 | 1 << 16 | (lays ? 1 << 17 : 0) | 1 << 25
        if let feeds { raw |= 1 << 18 | (feeds == .wide ? 1 << 19 : 0) }
        raw |= UInt64(ink) << 26 | UInt64(strength) << 38
        return GlyphCell(raw: raw)
    }

    public var column: Int { Int(raw & 0x7f) }
    public var row: Int { Int(raw >> 7 & 0x1ff) }
    public var isShade: Bool { raw >> 16 & 1 == 1 }

    /// A put's mark; `.none` for a shade, or for a mark number the engine does not have (the reader refuses those).
    public var mark: GlyphMark { isShade ? .none : GlyphMark(rawValue: markNumber) ?? .none }
    /// The mark's number as the bits hold it, known or not.
    public var markNumber: Int { Int(raw >> 17 & 0x1f) }
    public var size: Int { isShade ? 0 : Int(raw >> 22 & 0x3f) }
    public var ink: Int { isShade ? 0 : Int(raw >> 28 & 0xfff) }
    public var through: Int { isShade ? 0 : Int(raw >> 40 & 0x7) }
    public var ground: Int { isShade ? 0 : Int(raw >> 43 & 0x7) }
    /// Whether a put is a tile; false for a shade.
    public var tile: Bool { !isShade && raw >> 46 & 1 == 1 }
    /// Whether a put feeds the glow with its own ink; false for a shade.
    public var emits: Bool { !isShade && raw >> 47 & 1 == 1 }
    /// A shade's factor; 0 for a put or a light.
    public var factor: Int { isShade && !isLight ? Int(raw >> 17 & 0xff) : 0 }
    /// Whether the cell is a light: a shade-kind cell with the light flag.
    public var isLight: Bool { isShade && raw >> 25 & 1 == 1 }
    /// A light's ink and strength; 0 for anything else.
    public var lightInk: Int { isLight ? Int(raw >> 26 & 0xfff) : 0 }
    public var strength: Int { isLight ? Int(raw >> 38 & 0xff) : 0 }
    /// Whether a light lays its ink on its own cell; false for anything else.
    public var lays: Bool { isLight && raw >> 17 & 1 == 1 }
    /// The reach of the glow a light feeds; nil for a light that does not, and for anything else.
    public var feeds: GlyphReach? {
        guard isLight, raw >> 18 & 1 == 1 else { return nil }
        return raw >> 19 & 1 == 1 ? .wide : .near
    }

    /// Whether any bit outside the cell's own fields is set: a light's wide bit without its feeds bit is one.
    public var hasSpareBits: Bool {
        if isLight, raw >> 19 & 1 == 1, raw >> 18 & 1 == 0 { return true }
        return raw & ~(isLight ? Self.lightBits : isShade ? Self.shadeBits : Self.putBits) != 0
    }

    /// The cell at `index` of a layer's cells. The caller keeps `index` inside `data.count / bytes`.
    public static func at(_ index: Int, in data: Data) -> GlyphCell {
        let start = data.startIndex + index * bytes
        var raw: UInt64 = 0
        for i in 0..<bytes { raw |= UInt64(data[start + i]) << (8 * i) }
        return GlyphCell(raw: raw)
    }

    /// Appends the cell's six bytes, lowest first.
    public func append(to data: inout Data) {
        for i in 0..<Self.bytes { data.append(UInt8(truncatingIfNeeded: raw >> (8 * i))) }
    }
}

/// One frame of a layer: `shades` cells from `first` in the layer's cells (its shades and its lights), then `puts`
/// more. In a density whose canvas is more than one tile (`GlyphTiles`), each run lies tile by tile and `tiles` holds
/// each tile's two counts, summing to `shades` and `puts`; in a density of one tile it is empty.
public struct GlyphFrame: Equatable, Sendable {
    /// One tile's part of a frame: its shades, then (after every tile's shades) its puts.
    public struct Tile: Equatable, Sendable {
        public var shades: Int, puts: Int

        public init(shades: Int, puts: Int) {
            self.shades = shades
            self.puts = puts
        }
    }

    public var first: Int, shades: Int, puts: Int
    public var tiles: [Tile]

    public init(first: Int, shades: Int, puts: Int, tiles: [Tile] = []) {
        self.first = first
        self.shades = shades
        self.puts = puts
        self.tiles = tiles
    }

    public var cells: Int { shades + puts }
}

/// A reach of the glow: the near one, a few cells, or the wide one, a few dozen.
public enum GlyphReach: String, Codable, Sendable { case near, wide }

/// The glow a theme's lights and emitting puts spread over the cells around them: each reach a Gaussian blur of what
/// feeds it, `reach` its three sigmas in points and `gain` how much of it lights a cell; `haze` 0...1 how much the
/// light lies on the empty ground too rather than on what is drawn. At least one of the two reaches.
public struct GlyphGlow: Equatable, Sendable {
    public struct Spread: Equatable, Sendable {
        public var reach: Double, gain: Double

        public init(reach: Double, gain: Double) {
            self.reach = reach
            self.gain = gain
        }
    }

    public var near: Spread?, wide: Spread?, haze: Double

    public init(near: Spread? = nil, wide: Spread? = nil, haze: Double = 0) {
        self.near = near
        self.wide = wide
        self.haze = haze
    }

    /// The spread of a reach, if the glow has it.
    public func spread(_ reach: GlyphReach) -> Spread? { reach == .near ? near : wide }
}

/// How a layer's emitting puts feed the glow: their ink times `strength` 0...4, to `reach`.
public struct GlyphEmit: Equatable, Sendable, Codable {
    public var strength: Double, reach: GlyphReach

    public init(strength: Double, reach: GlyphReach) {
        self.strength = strength
        self.reach = reach
    }
}

public struct GlyphLayer: Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case still, loop, clip, parts }
    public var name: String, kind: Kind
    /// Ticks a frame: 1, 2, 3 or 4.
    public var every: Int
    /// Laid end to end in `cells`, the first from 0.
    public var frames: [GlyphFrame]
    /// `GlyphCell.bytes` a cell, for a free layer `GlyphFreeMark.bytes(for:)` its form's a mark, for a cloud
    /// `GlyphCloudPoint.bytes` a point.
    public var cells: Data
    public var when: [String], enter: String?, exit: String?, on: String?, count: String?
    /// How the layer's emitting puts feed the glow; a layer with an emitting put has one.
    public var emit: GlyphEmit?
    /// A free layer: a still, a loop or a clip whose `cells` are `GlyphFreeMark` records, `GlyphFreeMark.bytes(for:)` each,
    /// and whose frames hold no shades, only marks (`GlyphFrame(first:, shades: 0, puts: n)`).
    public var free: Bool
    /// A cloud layer: a still of one frame, `GlyphFrame(first: 0, shades: 0, puts: n)`, whose `cells` are
    /// `GlyphCloudPoint` records, seen through the cloud's camera. Its `emit` is its shining points' strength and reach.
    public var cloud: GlyphCloud?
    /// A tone layer: a still, a loop or a clip whose `cells` are `GlyphToneCell` records, `GlyphToneCell.recordBytes`
    /// each, and whose frames count them as a free layer's count its marks (`GlyphFrame(first:, shades: 0, puts: n)`).
    /// Its records are never read as cells.
    public var tone: GlyphToneLayer?
    /// The group of layers that exclude each other this one belongs to, by the group's name (R16): of a group, which
    /// stands together in the stack, only the first member whose `when` holds shows, and a member without `when`, the
    /// group's last, always holds. Nil for a layer of no group.
    public var either: String?
    /// A clip on an event that, once begun, is played to its end: its `when` is tested only on the tick its event
    /// comes, and a clip whose `when` does not hold then does not begin at all.
    public var finishes: Bool
    /// What of the layer moves with a number, an event's pulse or a condition (R24), each target at most once; none
    /// for a layer that follows nothing.
    public var follows: [GlyphLayerFollow]

    public init(
        name: String, kind: Kind, every: Int, frames: [GlyphFrame], cells: Data, when: [String] = [],
        enter: String? = nil, exit: String? = nil, on: String? = nil, count: String? = nil, emit: GlyphEmit? = nil,
        free: Bool = false, cloud: GlyphCloud? = nil, tone: GlyphToneLayer? = nil, either: String? = nil,
        finishes: Bool = false, follows: [GlyphLayerFollow] = []
    ) {
        self.follows = follows
        self.name = name
        self.kind = kind
        self.every = every
        self.frames = frames
        self.cells = cells
        self.when = when
        self.enter = enter
        self.exit = exit
        self.on = on
        self.count = count
        self.emit = emit
        self.free = free
        self.cloud = cloud
        self.tone = tone
        self.either = either
        self.finishes = finishes
    }

    /// The bytes one of the layer's cells, free marks, cloud points or tone cells takes in a theme of `form`: only a
    /// free mark's record differs by form. A layer that says it is both free and in tone holds tone cells, which the
    /// reader refuses by name.
    public func recordBytes(for form: GlyphForm) -> Int {
        cloud != nil ? GlyphCloudPoint.bytes : tone != nil ? GlyphToneCell.recordBytes
            : free ? GlyphFreeMark.bytes(for: form) : GlyphCell.bytes
    }
}

/// One of a field's numbers moved by what it follows. Today's pair moves it linearly from `from` to `to` as the wind
/// (m/s) or the cover (0...1) goes from `low` to `high`, clamped; with `follow` it follows any source through a line
/// and with an inertia (R24), and the pair's numbers are not read.
///
/// Two are the same when they move the same number the same way: a `follow` of the wind or the cover in two points
/// without inertia is today's pair, and the file writes it so.
public struct GlyphFollows: Equatable, Sendable, Codable {
    public enum Of: String, Codable, Sendable { case wind, cover }
    public var of: Of, param: String, from: Double, to: Double, low: Double, high: Double
    /// The follow of any source; nil for today's pair.
    public var follow: GlyphFollow?

    public init(of: Of, param: String, from: Double, to: Double, low: Double, high: Double, follow: GlyphFollow? = nil) {
        self.of = of
        self.param = param
        self.from = from
        self.to = to
        self.low = low
        self.high = high
        self.follow = follow
    }

    /// A field's number that follows `follow`; the pair's numbers are left at the wind's nothing.
    public init(param: String, follow: GlyphFollow) {
        self.init(of: .wind, param: param, from: 0, to: 0, low: 0, high: 1, follow: follow)
    }

    /// The follow it is: its own, or today's pair as a line of two points without inertia.
    public var effective: GlyphFollow {
        follow ?? GlyphFollow(
            of: of == .wind ? .wind : .cover,
            line: [GlyphFollowPoint(at: low, value: from), GlyphFollowPoint(at: high, value: to)])
    }

    /// Today's pair that it is: for no `follow`, or one of the wind or the cover in two points that rise, without
    /// inertia; nil for a follow a pair cannot say.
    public var pair: GlyphFollows? {
        guard let follow else { return self }
        let source: Of
        switch follow.of {
        case .wind: source = .wind
        case .cover: source = .cover
        default: return nil
        }
        guard follow.inertia == 0, follow.line.count == 2, follow.line[0].at < follow.line[1].at else { return nil }
        return GlyphFollows(
            of: source, param: param, from: follow.line[0].value, to: follow.line[1].value, low: follow.line[0].at,
            high: follow.line[1].at)
    }

    public static func == (a: GlyphFollows, b: GlyphFollows) -> Bool {
        a.param == b.param && a.effective == b.effective
    }
}

/// `waves@1`: the light of travelling waves and a caustic, mixed between four inks; under `dashBelow` the mark is a
/// dash, over it a dot sized by the light.
public struct GlyphWaves: Equatable, Sendable, Codable {
    public struct Wave: Equatable, Sendable, Codable {
        /// `kx`, `ky`: radians a strip width; `speed`: radians a second at `live` 1; `slope`: its height's slope;
        /// `phase`: where it starts, in radians.
        public var kx, ky, speed, slope, phase: Double

        public init(kx: Double, ky: Double, speed: Double, slope: Double, phase: Double) {
            self.kx = kx
            self.ky = ky
            self.speed = speed
            self.slope = slope
            self.phase = phase
        }
    }

    /// At most 16.
    public var waves: [Wave]
    /// Exactly 4.
    public var caustic: [Double]
    /// 0...1; follows as "live".
    public var live: Double
    /// Inks.
    public var shallow, middle, deep, glint: Int
    /// The share of cells that may glint, 0...1.
    public var spark: Double
    /// Under this light the mark is a dash; over it a dot sized by the light. 0...1.
    public var dashBelow: Double
    /// The rings of falling drops, scattered over the water; nil is none.
    public var drops: Drops?

    /// Drops falling on the water, each a ring that grows from where it lands: `rate` drops a second over a patch of
    /// 100 × 100 units, `life` the seconds a ring lives, `speed` the units a second it grows, `wavelength` its wave
    /// train's in units, and `strength` how much its slope adds to the waves'. A rate or a strength of 0 is no rings.
    /// Their bounds are `GlyphCaps.dropRate` and the four beside it; a field may not ask for more than
    /// `GlyphCaps.ringsAPlace` rings at once in one place (`rings`).
    public struct Drops: Equatable, Sendable, Codable {
        public var rate, life, speed, wavelength, strength: Double

        public init(rate: Double, life: Double, speed: Double, wavelength: Double, strength: Double) {
            self.rate = rate
            self.life = life
            self.speed = speed
            self.wavelength = wavelength
            self.strength = strength
        }

        /// The side of the square of water, in units, that holds a ring's whole reach: the engine lays its drops a
        /// few to each such square, so a cell need only look at the squares around its own.
        public var coarse: Double { max(8, speed * life + wavelength) }

        /// The rings one square of `coarse` holds at once, its life over the seconds between two of its drops
        /// (`10 000 / (coarse² × rate)`). Over `GlyphCaps.ringsAPlace` a ring would be born again before it had lived.
        public var rings: Double { life * rate * coarse * coarse / 10_000 }
    }

    public init(
        waves: [Wave], caustic: [Double], live: Double, shallow: Int, middle: Int, deep: Int, glint: Int,
        spark: Double, dashBelow: Double, drops: Drops? = nil
    ) {
        self.waves = waves
        self.caustic = caustic
        self.live = live
        self.shallow = shallow
        self.middle = middle
        self.deep = deep
        self.glint = glint
        self.spark = spark
        self.dashBelow = dashBelow
        self.drops = drops
    }
}

/// `tone@1`: a ramp of ink, mark and size laid by the distance from an edge or a point, over `length` units, or with
/// `toned` a tone in a surface laid so. Its point is in the canvas's cells; a unit is `GlyphGrid.unit` of the theme's
/// points, a cell's side in a 3 × 3 cell.
public struct GlyphTone: Equatable, Sendable, Codable {
    public struct Step: Equatable, Sendable, Codable {
        public var at: Double, ink: Int, mark: GlyphMark, size: Int

        public init(at: Double, ink: Int, mark: GlyphMark, size: Int) {
            self.at = at
            self.ink = ink
            self.mark = mark
            self.size = size
        }
    }

    /// Coded as the head holds it: "top", "left", or `{"column": c, "row": r}`.
    public enum From: Equatable, Sendable, Codable {
        case top, left, point(column: Int, row: Int)

        private enum Keys: String, CodingKey { case column, row }

        public init(from decoder: Decoder) throws {
            if let word = try? decoder.singleValueContainer().decode(String.self) {
                switch word {
                case "top": self = .top
                case "left": self = .left
                default:
                    throw DecodingError.dataCorrupted(.init(
                        codingPath: decoder.codingPath, debugDescription: "a tone from \"\(word)\""))
                }
                return
            }
            let point = try decoder.container(keyedBy: Keys.self)
            self = .point(column: try point.decode(Int.self, forKey: .column), row: try point.decode(Int.self, forKey: .row))
        }

        public func encode(to encoder: Encoder) throws {
            switch self {
            case .top:
                var one = encoder.singleValueContainer()
                try one.encode("top")
            case .left:
                var one = encoder.singleValueContainer()
                try one.encode("left")
            case .point(let column, let row):
                var point = encoder.container(keyedBy: Keys.self)
                try point.encode(column, forKey: .column)
                try point.encode(row, forKey: .row)
            }
        }
    }

    /// A tone field that writes tone (R2): its tone cells in a surface, a tone by the distance along its line of steps,
    /// laid over the whole tone grid as full cells of step 1. `surface` is one of the theme's surfaces; `steps` are 2
    /// to `GlyphCaps.rampSteps`, `at` rising over 0...1 and `tone` 0...1, the tone held flat outside them and linear
    /// between.
    public struct Toned: Equatable, Sendable, Codable {
        public struct Step: Equatable, Sendable, Codable {
            public var at: Double, tone: Double

            public init(at: Double, tone: Double) {
                self.at = at
                self.tone = tone
            }
        }

        public var surface: Int
        public var steps: [Step]

        public init(surface: Int, steps: [Step]) {
            self.surface = surface
            self.steps = steps
        }
    }

    /// `ramp` has 1 to 8 steps, rising in `at`; it is empty in a field that writes tone.
    public var from: From, length: Double, ramp: [Step]
    /// Set for a field that writes tone in a surface rather than marks in cells; nil for a field of marks.
    public var toned: Toned?

    public init(from: From, length: Double, ramp: [Step], toned: Toned? = nil) {
        self.from = from
        self.length = length
        self.ramp = ramp
        self.toned = toned
    }
}

/// `particles@1`: marks that rise, fall or drift, each living `life` seconds.
public struct GlyphParticles: Equatable, Sendable, Codable {
    public struct Area: Equatable, Sendable, Codable {
        public var column, row, columns, rows: Int

        public init(column: Int, row: Int, columns: Int, rows: Int) {
            self.column = column
            self.row = row
            self.columns = columns
            self.rows = rows
        }
    }

    /// At most 512; follows as "count".
    public var count: Int
    /// In canvas cells; nil is the whole scene.
    public var area: Area?
    /// Units a second (`GlyphGrid.unit` of the theme's points), x and y; follows as "velocity", scaling both. `spread`
    /// is in units a second too.
    public var velocity: [Double]
    public var spread: Double, life: Double
    public var mark: GlyphMark, size: Int, ink: Int
    /// Drawn after the layers.
    public var over: Bool
    /// `[in, out]`: the shares of its life over which it grows in from nothing and fades out to nothing, each 0...1,
    /// summing to at most 1; nil is whole all its life.
    public var fade: [Double]?
    /// 1...4: its places at that many evenly spaced times within the tick, the latest at the tick and whole, the
    /// earliest at `1 / tail` of its strength; nil is one.
    public var tail: Int?
    /// Its mark, which must be a lens, turned along its path; the lens's weight is kept, its angle is the path's.
    public var along: Bool?
    /// A sway sideways to its path.
    public var sway: Sway?
    /// Grains that lie anywhere rather than in the cells, drawn over the marks as free marks are; nil is a field of the
    /// grid. With it the mark is a dot, a lens, a square or a ring, `count` is at most `GlyphCaps.grains`, `over` is
    /// false, and `along` turns the lens to its path's own angle.
    public var free: Free?

    /// How a free field's grains look: `size` in points over 0 to `GlyphCaps.freeMarkPoints`; `sizeSpread` 0...1, a
    /// grain's size `size × (1 − sizeSpread × its own number 0..<1)`; `add` its ink added to what lies under it, as a
    /// free mark's; `weight` 0...7 as a free mark's; `glow` how its grains feed the theme's glow, nil when they do not.
    public struct Free: Equatable, Sendable, Codable {
        public var size: Double, sizeSpread: Double
        public var add: Bool
        public var weight: Int
        public var glow: GlyphEmit?

        public init(size: Double, sizeSpread: Double = 0, add: Bool = false, weight: Int = 3, glow: GlyphEmit? = nil) {
            self.size = size
            self.sizeSpread = sizeSpread
            self.add = add
            self.weight = weight
            self.glow = glow
        }
    }

    /// A particle moves sideways to its path by `amount × sin(2π × age / period + its own phase)`: `amount` in units
    /// 0...16, `period` in seconds 0.5...120.
    public struct Sway: Equatable, Sendable, Codable {
        public var amount: Double, period: Double

        public init(amount: Double, period: Double) {
            self.amount = amount
            self.period = period
        }
    }

    public init(
        count: Int, area: Area?, velocity: [Double], spread: Double, life: Double, mark: GlyphMark, size: Int,
        ink: Int, over: Bool, fade: [Double]? = nil, tail: Int? = nil, along: Bool? = nil, sway: Sway? = nil,
        free: Free? = nil
    ) {
        self.count = count
        self.area = area
        self.velocity = velocity
        self.spread = spread
        self.life = life
        self.mark = mark
        self.size = size
        self.ink = ink
        self.over = over
        self.fade = fade
        self.tail = tail
        self.along = along
        self.sway = sway
        self.free = free
    }

    /// Whether it fades, trails, turns along its path or sways: drawn by the particles' second pipeline, whose points
    /// carry how much each shows and which way its lens lies. A free field is drawn by neither of the grid's.
    public var animated: Bool { free == nil && (fade != nil || tail != nil || along == true || sway != nil) }
}

public enum GlyphField: Equatable, Sendable { case waves(GlyphWaves), tone(GlyphTone), particles(GlyphParticles) }

/// One entry of the stack, drawn in order: a field the engine computes, or a layer of baked cells.
public enum GlyphEntry: Equatable, Sendable {
    case field(name: String, GlyphField, when: [String], follows: [GlyphFollows]), layer(GlyphLayer)

    public var name: String {
        switch self {
        case .field(let name, _, _, _): name
        case .layer(let layer): layer.name
        }
    }

    public var when: [String] {
        switch self {
        case .field(_, _, let when, _): when
        case .layer(let layer): layer.when
        }
    }

    /// The group of layers that exclude each other the entry belongs to; a field belongs to none (R16).
    public var either: String? {
        if case .layer(let layer) = self { layer.either } else { nil }
    }
}

/// The inks, by the sun: at each stop every ink's colour, the same count at every stop.
public struct GlyphInks: Equatable, Sendable {
    public enum Side: String, Codable, Sendable { case both, rising, setting }

    public struct Stop: Equatable, Sendable {
        public var elevation: Double, side: Side, colours: [RGB]

        public init(elevation: Double, side: Side, colours: [RGB]) {
            self.elevation = elevation
            self.side = side
            self.colours = colours
        }
    }

    /// Every stop has the same count of colours.
    public var stops: [Stop]

    public init(stops: [Stop]) { self.stops = stops }

    /// How many inks a cell or a field may name: the first stop's count of colours.
    public var count: Int { stops.first?.colours.count ?? 0 }
}

public struct GlyphTheme: Equatable, Sendable {
    public var name, title, author, license, version: String
    public var canvas: GlyphCanvas, rim: [RimStop], inks: GlyphInks, stack: [GlyphEntry]
    /// The glow the theme's feeding lights and emitting puts spread; nil for a theme without one.
    public var glow: GlyphGlow?
    /// The density its cell layers' cells are in, one of `canvas.densities`; its free layers, clouds and fields are
    /// the same in every density.
    public var density: Double
    /// The theme's characters, which its puts, tones' steps and grid particles fields of mark `char` name; nil for a
    /// theme without any. The same in every density: their images are drawn for density 1's cell.
    public var chars: GlyphChars?
    /// What the points of its clouds in characters are drawn in, each point naming one by its index; none for a theme
    /// without such a cloud. The same in every density.
    public var materials: [GlyphMaterial]
    /// What its tone cells and the points of its clouds in tone are drawn in, each naming one by its index; none for a
    /// theme without tone. The same in every density.
    public var surfaces: [GlyphSurface]
    /// The theme's own events, each come at moments the date alone settles (R23); none for a theme without.
    public var events: [GlyphTimedEvent]
    /// The share of the sky the theme sees, 0 to 1, which thins its meteors (R22); 1 for a theme that does not say.
    public var sky: Double

    public init(
        name: String, title: String, author: String, license: String, version: String, canvas: GlyphCanvas,
        rim: [RimStop], inks: GlyphInks, stack: [GlyphEntry], glow: GlyphGlow? = nil, density: Double = 1,
        chars: GlyphChars? = nil, materials: [GlyphMaterial] = [], surfaces: [GlyphSurface] = [],
        events: [GlyphTimedEvent] = [], sky: Double = 1
    ) {
        self.events = events
        self.sky = sky
        self.chars = chars
        self.materials = materials
        self.surfaces = surfaces
        self.name = name
        self.title = title
        self.author = author
        self.license = license
        self.version = version
        self.canvas = canvas
        self.rim = rim
        self.inks = inks
        self.stack = stack
        self.glow = glow
        self.density = density
    }

    /// The canvas's columns in the cells of the theme's density.
    public var columns: Int { canvas.columns(at: density) }
    /// The canvas's rows in the cells of the theme's density.
    public var rows: Int { canvas.rows(at: density) }

    /// The theme's layers, in stack order.
    public var layers: [GlyphLayer] {
        stack.compactMap { if case .layer(let layer) = $0 { layer } else { nil } }
    }

    /// The stack's places, each the range of its entries (R16): an entry of no group takes one place, and the members
    /// of a group that stand next to each other take one together. A group whose members stand apart takes a place
    /// for each run of them, which the reader refuses.
    public var places: [Range<Int>] { Self.places(of: stack.map(\.either)) }

    /// The places of a stack whose entries belong to the groups `eithers` names, nil for none.
    public static func places(of eithers: [String?]) -> [Range<Int>] {
        var places: [Range<Int>] = []
        for (i, either) in eithers.enumerated() {
            if let either, let last = places.last, last.upperBound == i, eithers[i - 1] == either {
                places[places.count - 1] = last.lowerBound..<i + 1
            } else {
                places.append(i..<i + 1)
            }
        }
        return places
    }
}

/// An event of a theme's own that comes after time (R23): slot *k* of `every` seconds holds one at
/// `k × every + hash × every / 2`, the hash salted by the name, so the date alone settles when, and two events of
/// different names do not come together.
public struct GlyphTimedEvent: Equatable, Sendable {
    public var name: String
    /// Seconds a slot, `GlyphCaps.eventEvery`.
    public var every: Double

    public init(name: String, every: Double) {
        self.name = name
        self.every = every
    }

    /// The latest moment the event came, not after `date`; nil only for an `every` that is not a positive number.
    public func stamp(at date: Date) -> Date? {
        guard every.isFinite, every > 0 else { return nil }
        let now = date.timeIntervalSince1970
        let slot = (now / every).rounded(.down)
        // This slot's moment, or the last one's when this one's is still to come.
        for k in [slot, slot - 1] {
            let at = k * every + offset(k) * every / 2
            if at <= now { return Date(timeIntervalSince1970: at) }
        }
        return nil
    }

    /// Every moment the event comes from `start` through `end`, in order: the slots' moments by the same hash `stamp`
    /// reads, so a list and a scene cannot disagree. Empty for an `every` that is not a positive number or a span
    /// that is not.
    public func comes(from start: Date, through end: Date) -> [Date] {
        guard every.isFinite, every > 0, start <= end else { return [] }
        let first = (start.timeIntervalSince1970 / every).rounded(.down) - 1
        let last = (end.timeIntervalSince1970 / every).rounded(.down)
        return stride(from: first, through: last, by: 1).compactMap { k in
            let at = Date(timeIntervalSince1970: k * every + offset(k) * every / 2)
            return at >= start && at <= end ? at : nil
        }
    }

    /// Slot `k`'s hash, 0 up to 1, salted by the name.
    private func offset(_ k: Double) -> Double {
        let n = Int64(max(min(k, 9e15), -9e15))
        return SlotHash.rand(Int64(salt ^ SlotHash.hash(n &* 7919 &+ 29)))
    }

    /// The name's FNV-1a hash: the same on every run, which Swift's own `Hasher` is not.
    private var salt: UInt32 {
        name.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
    }
}
