import Foundation

/// What a theme's stack uses that the engine draws only for a theme that uses it, by stack index, so a theme that does
/// not use a capability pays nothing for it.
public struct GlyphTraits: Equatable, Sendable {
    /// The entries whose marks need the rich marks pass: a layer with a put that is a lens, a square or a ring or is
    /// tiled, a tone with one of the three marks in its ramp, a particles field of one of them.
    public var rich: Set<Int>
    /// The layers that hold a light that lays its ink on its cell.
    public var lights: Set<Int>
    /// Whether any layer holds a light at all, one that lays, feeds or both: the shades' pass then leaves lights alone.
    public var anyLight: Bool
    /// The entries that feed the glow: the layers holding a light that feeds or a put that emits, and the free
    /// particles fields with a `glow`.
    public var emitters: Set<Int>
    /// Whether any layer or particles field is free, drawn over the marks in the marks' pass: a free layer's marks by
    /// the free marks' pipeline from a buffer of their own, a free field's grains by the grains' pipeline.
    public var free: Bool
    /// The free particles fields, by stack index: their grains are placed by the grains' pipeline.
    public var grains: Set<Int>
    /// Whether any particles field fades, trails, turns along its path or sways, drawn by the particles' second
    /// pipeline.
    public var animatedParticles: Bool
    /// The entries that are clouds of points, by stack index. A cloud's bytes are points, read by nothing that reads
    /// cells: it sets none of `rich`, `lights`, `anyLight` or `free`, and a cloud with shining points is in `emitters`.
    public var clouds: Set<Int>
    /// The clouds drawn in characters (`GlyphCloud.chars`), by stack index: they stay in `clouds` and, with shining
    /// points, in `emitters`.
    public var charClouds: Set<Int>
    /// Whether the theme is drawn in tone: its canvas has a tone cell (`GlyphCanvas.toneCell`) and its stack a tone
    /// entry, a tone layer, a cloud in tone or a tone field that writes tone. Without it every trait of tone below is empty.
    public var tone: Bool
    /// The clouds in tone (`GlyphCloud.tone`), by stack index: they stay in `clouds` and, with shining points, in
    /// `emitters`.
    public var toneClouds: [Int]
    /// The tone fields that write tone (`GlyphTone.toned`), by stack index: each laid in the tone grid's pass at its
    /// place in the stack, and nothing of the cells' pass. A theme not drawn in tone draws them nowhere.
    public var tonedFields: [Int]
    /// The reaches of the glow fed from tone: by a surface that emits, or by the front of a cloud in tone.
    public var toneEmits: (near: Bool, wide: Bool) {
        get { (toneEmitsNear, toneEmitsWide) }
        set { (toneEmitsNear, toneEmitsWide) = newValue }
    }
    private var toneEmitsNear: Bool, toneEmitsWide: Bool
    /// Whether an entry that writes cells (a layer of cells, a field of marks, a cloud in characters) stands after the
    /// stack's first tone entry.
    public var cellsOverTone: Bool
    /// The thresholds the theme's surfaces name.
    public var thresholds: Set<GlyphSurface.Threshold>
    /// Whether any entry follows something in the new form (R24): a layer's follow, or a field's follow that is not
    /// today's pair on the wind or the cover (F13). A theme without keeps no follow state.
    public var follows: Bool
    /// The tone layers of step 1 that a `column` or `row` follow moves, by stack index, at most
    /// `GlyphCaps.movedToneLayers` of them (R6): the first is mover 1, and so on.
    public var movedToneLayers: [Int]

    public init(
        rich: Set<Int> = [], lights: Set<Int> = [], anyLight: Bool = false, emitters: Set<Int> = [], free: Bool = false,
        grains: Set<Int> = [], animatedParticles: Bool = false, clouds: Set<Int> = [], charClouds: Set<Int> = [],
        tone: Bool = false, toneClouds: [Int] = [], tonedFields: [Int] = [],
        toneEmits: (near: Bool, wide: Bool) = (false, false), cellsOverTone: Bool = false,
        thresholds: Set<GlyphSurface.Threshold> = [], follows: Bool = false, movedToneLayers: [Int] = []
    ) {
        self.follows = follows
        self.movedToneLayers = movedToneLayers
        self.tone = tone
        self.toneClouds = toneClouds
        self.tonedFields = tonedFields
        toneEmitsNear = toneEmits.near
        toneEmitsWide = toneEmits.wide
        self.cellsOverTone = cellsOverTone
        self.thresholds = thresholds
        self.rich = rich
        self.lights = lights
        self.anyLight = anyLight
        self.emitters = emitters
        self.free = free
        self.grains = grains
        self.animatedParticles = animatedParticles
        self.clouds = clouds
        self.charClouds = charClouds
    }

    /// The rich marks a mark number is: a lens, a square or a ring. A character is not one: it is drawn from the
    /// theme's images, not by the rich marks pass.
    static func isRich(_ mark: GlyphMark) -> Bool { mark == .lens || mark == .square || mark == .ring }

    public init(of theme: GlyphTheme) {
        var rich = Set<Int>(), lights = Set<Int>(), anyLight = false, emitters = Set<Int>(), free = false
        var animatedParticles = false, grains = Set<Int>(), clouds = Set<Int>(), charClouds = Set<Int>()
        var toneEntries: [Int] = [], toneClouds: [Int] = [], cellEntries: [Int] = [], fronts: [GlyphReach] = []
        var tonedFields: [Int] = []
        for (i, entry) in theme.stack.enumerated() {
            switch entry {
            case .layer(let layer) where layer.cloud?.tone == true && layer.cloud?.chars != true:
                // Gathered to tone: its records are points, and nothing of the cells' passes is read from them.
                clouds.insert(i)
                toneEntries.append(i)
                toneClouds.append(i)
                if (layer.cloud?.emitters ?? 0) > 0 { emitters.insert(i) }
                if let reach = layer.cloud?.front?.emit?.reach { fronts.append(reach) }
            case .layer(let layer) where layer.tone != nil && layer.cloud == nil && !layer.free:
                // Its records are tone cells: never read as cells, though they are six bytes as a cell's are.
                toneEntries.append(i)
            case .layer(let layer) where layer.cloud != nil:
                // Its records are points: nothing of the cells' passes is read from them.
                clouds.insert(i)
                if layer.cloud?.chars == true {
                    charClouds.insert(i)
                    cellEntries.append(i)
                }
                if (layer.cloud?.emitters ?? 0) > 0 { emitters.insert(i) }
            case .layer(let layer) where layer.free:
                // Its records are no cells: nothing of the cells' passes is read from them.
                free = true
            case .layer(let layer):
                cellEntries.append(i)
                if Self.hasRichPut(layer.cells) { rich.insert(i) }
                let found = Self.lights(layer.cells)
                if found.lays { lights.insert(i) }
                if found.any { anyLight = true }
                if found.feeds || Self.hasEmittingPut(layer.cells) { emitters.insert(i) }
            case .field(_, .tone(let tone), _, _) where tone.toned != nil:
                // It writes tone, not cells: a tone entry, laid in the tone grid's pass.
                toneEntries.append(i)
                tonedFields.append(i)
            case .field(_, .tone(let tone), _, _):
                cellEntries.append(i)
                if tone.ramp.contains(where: { Self.isRich($0.mark) }) { rich.insert(i) }
            case .field(_, .particles(let particles), _, _) where particles.free != nil:
                // Its grains are drawn by their own shapes over the marks, not in the cells.
                free = true
                grains.insert(i)
                if particles.free?.glow != nil { emitters.insert(i) }
            case .field(_, .particles(let particles), _, _):
                cellEntries.append(i)
                if Self.isRich(particles.mark) { rich.insert(i) }
                if particles.animated { animatedParticles = true }
            case .field(_, .waves, _, _):
                cellEntries.append(i)
            }
        }
        let tone = theme.canvas.toneCell != nil && !toneEntries.isEmpty
        let reaches = tone ? theme.surfaces.compactMap(\.emits?.reach) + fronts : []
        self.tone = tone
        self.toneClouds = tone ? toneClouds : []
        self.tonedFields = tone ? tonedFields : []
        toneEmitsNear = reaches.contains(.near)
        toneEmitsWide = reaches.contains(.wide)
        cellsOverTone = tone && cellEntries.contains { $0 > toneEntries[0] }
        thresholds = tone ? Set(theme.surfaces.map(\.threshold)) : []
        follows = theme.stack.contains { entry in
            switch entry {
            case .layer(let layer): !layer.follows.isEmpty
            case .field(_, _, _, let follows): follows.contains { $0.pair == nil }
            }
        }
        // A layer whose step is over 1 cannot be moved (R4), and the reader refuses it; a hand-made one is not moved.
        let moved = theme.stack.indices.filter { i in
            guard case .layer(let layer) = theme.stack[i], layer.cloud == nil, !layer.free, layer.tone?.step == 1
            else { return false }
            return layer.follows.contains { $0.what == .column || $0.what == .row }
        }
        movedToneLayers = tone ? Array(moved.prefix(GlyphCaps.movedToneLayers)) : []
        self.rich = rich
        self.lights = lights
        self.anyLight = anyLight
        self.emitters = emitters
        self.free = free
        self.grains = grains
        self.animatedParticles = animatedParticles
        self.clouds = clouds
        self.charClouds = charClouds
    }

    /// Whether any cell in a layer's cells is a light, whether any is one that lays, and whether any feeds the glow:
    /// read from the bytes, the shade flag, the lays bit and the feeds bit in the third (bits 16, 17 and 18 of the
    /// cell) and the light flag in the fourth (bit 25).
    private static func lights(_ cells: Data) -> (any: Bool, lays: Bool, feeds: Bool) {
        cells.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var any = false, lays = false, feeds = false, at = 0
            while at + GlyphCell.bytes <= bytes.count {
                let third = bytes[at + 2]
                if third & 1 == 1 && bytes[at + 3] & 0b10 != 0 {
                    any = true
                    if third & 0b10 != 0 { lays = true }
                    if third & 0b100 != 0 { feeds = true }
                    if lays && feeds { break }
                }
                at += GlyphCell.bytes
            }
            return (any, lays, feeds)
        }
    }

    /// Whether any put in a layer's cells emits: the shade flag clear in the third byte (bit 16) and the emit bit set
    /// in the sixth (bit 47).
    private static func hasEmittingPut(_ cells: Data) -> Bool {
        cells.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var at = 0
            while at + GlyphCell.bytes <= bytes.count {
                if bytes[at + 2] & 1 == 0 && bytes[at + 5] & 0x80 != 0 { return true }
                at += GlyphCell.bytes
            }
            return false
        }
    }

    /// Whether any put in a layer's cells is a lens, a square or a ring, or is tiled: read from the bytes, the shade
    /// flag and mark in the third (bits 16–21 of the cell) and the tile in the sixth (bit 46).
    private static func hasRichPut(_ cells: Data) -> Bool {
        let lens = UInt8(GlyphMark.lens.rawValue), ring = UInt8(GlyphMark.ring.rawValue)
        return cells.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var at = 0
            while at + GlyphCell.bytes <= bytes.count {
                let third = bytes[at + 2]
                if third & 1 == 0 {
                    let mark = third >> 1 & 0x1f
                    if (lens...ring).contains(mark) || bytes[at + 5] >> 6 & 1 == 1 { return true }
                }
                at += GlyphCell.bytes
            }
            return false
        }
    }
}
