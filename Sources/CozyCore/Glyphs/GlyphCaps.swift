import Foundation

/// The caps a glyph theme is held to. The reader refuses a file past any of them; `use` says how near a theme stands.
public enum GlyphCaps {
    public static let fileBytes = 6 << 20
    public static let headBytes = 1 << 20
    /// The sum of every block's unpacked length.
    public static let decodedBytes = 16 << 20
    /// Cells and free marks drawn a frame: the sum of each loop's and clip's largest frame and of each free layer's
    /// largest frame, a free still's too.
    public static let cellsAFrame = 8000
    /// A strip canvas's columns and rows in density 1's cells; a screen canvas's are `canvas(for: .screen)`.
    public static let columns = 128
    public static let rows = 512
    /// A screen canvas's columns in density 1's cells; its rows are a strip's.
    public static let screenColumns = 768
    /// The cells of density 1 a screen canvas holds for each of its area factor: a canvas of 256 × 256.
    public static let cellsAnArea = 65_536
    /// A cell's side in the theme's points, across and down.
    public static let cellSide = 2...8
    public static let stack = 24
    public static let inks = 4096
    public static let inkStops = 8
    public static let ticksASecond = 24
    public static let loopTicks = 120 * ticksASecond
    /// The ticks a loop in a screen form may play: five minutes, a whole screen's slow motion.
    public static let screenLoopTicks = 300 * ticksASecond
    public static let clipTicks = 30 * ticksASecond
    /// A theme's own event's slot, in seconds (R23): from half a minute to a day.
    public static let eventEvery: ClosedRange<Double> = 30...86_400
    /// The share of the sky a theme sees, which thins its meteors (R22).
    public static let sky: ClosedRange<Double> = 0...1
    public static let waves = 16
    public static let particles = 512
    /// A grid particle's places a tick (its `tail`), its sway's reach in units of `GlyphGrid.unit` points and its
    /// sway's period in seconds.
    public static let tail = 4
    public static let swayAmount: ClosedRange<Double> = 0...16
    public static let swayPeriod: ClosedRange<Double> = 0.5...120
    /// A waves field's drops (`GlyphWaves.Drops`): drops a second over 100 × 100 units, a ring's life in seconds, its
    /// speed in units a second, its wavelength in units and its strength; and the most rings one of its squares may
    /// hold at once, past which a ring would be born again every tick. A unit is `GlyphGrid.unit` of the theme's
    /// points, a cell's side in a 3 × 3 cell.
    public static let dropRate: ClosedRange<Double> = 0...200
    public static let dropLife: ClosedRange<Double> = 0.2...4
    public static let dropSpeed: ClosedRange<Double> = 1...40
    public static let dropWavelength: ClosedRange<Double> = 1...12
    public static let dropStrength: ClosedRange<Double> = 0...8
    public static let ringsAPlace = 4
    public static let rampSteps = 8
    /// A theme's characters (`GlyphChars`), each distinct.
    public static let chars = 64
    /// A theme's materials, which the five bits of a point of a cloud in characters name.
    public static let materials = 32
    /// The grains a free particles field may have, its count as the world may move it too, and a theme's in all.
    public static let grains = 4096
    public static let grainsATheme = 8192
    /// What the free marks and grains may cover a frame, in square points: the sum over the free layers of the largest
    /// summed `GlyphFreeMark.area` of any of a layer's frames, and over the free fields of `grains × tail × size²`.
    /// Four times a strip of 240 × 600 pt.
    public static let freeArea = 576_000
    /// The largest a free mark may be, in points across.
    public static let freeMarkPoints: Double = 32
    /// Point clouds: the points of one cloud of dots and of a theme's clouds of dots together, the points of a theme's
    /// gathered clouds, in characters and in tone, together (one of them may hold them all; R15), the area they cover at their own size (each
    /// point of a cloud of dots and each shining point `(size / 8)²` pt², a shining one nine times that for its halo;
    /// a point gathered into the cells that does not shine covers nothing), and the most a drawn point may be
    /// magnified by its nearness. A cloud's shining points, in either kind, are at most `cloudPoints`.
    public static let cloudPoints = 32_768
    public static let cloudPointsATheme = 65_536
    public static let charCloudPoints = 524_288
    public static let cloudArea = 576_000.0
    public static let cloudScale = 4.0
    /// A point's step in world units, and the camera's bounds: every coordinate of `eye`, `look` and a turn's `pivot`
    /// within `±cloudReach`, the least distance from `eye` to `look`, the most of the view direction's `|y|` (a view
    /// straight down has no horizon to turn about), the field of view in degrees over the canvas's height.
    public static let cloudUnit: ClosedRange<Double> = (1.0 / 4096)...(1.0 / 64)
    public static let cloudReach = 512.0
    public static let cloudLookDistance = 0.25
    public static let cloudSteep = 0.98
    public static let cloudFov: ClosedRange<Double> = 10...100
    /// The calm's bounds, in ticks: a turn takes at least 30 s; a sway and a drift at least 12 s; a sway is at most
    /// `swayDegrees` to each side and a drift moves the camera at most `driftShare` of the distance to what it looks at.
    public static let turnTicks = 720...86_400
    public static let swingTicks = 288...86_400
    public static let swayDegrees = 8.0
    public static let driftShare = 0.1
    /// A cloud's `light`: each coordinate within `±cloudLightReach`, and a length of at least `cloudLightLength`.
    public static let cloudLightReach = 1000.0
    public static let cloudLightLength = 0.001
    /// A cloud's fog (where it starts and how long its fall takes, in world units) and its `sizeAt`.
    public static let cloudFogStart: ClosedRange<Double> = 0...1024
    public static let cloudFogLength: ClosedRange<Double> = 0.01...1024
    public static let cloudSizeAt: ClosedRange<Double> = 0.01...1024
    /// What a material multiplies its points' light by before it picks a character of its ramp.
    public static let cloudCharGain: ClosedRange<Double> = 0.01...64
    /// The glow's bounds: a near reach and a wide one in points, a reach's gain, the haze, and a layer's emit strength.
    public static let nearReach: ClosedRange<Double> = 3...16
    public static let wideReach: ClosedRange<Double> = 16...64
    public static let glowGain: ClosedRange<Double> = 0...16
    public static let haze: ClosedRange<Double> = 0...1
    public static let emitStrength: ClosedRange<Double> = 0...4
    /// Tone: the tone cells a canvas's cell side may hold, and a tone layer's step in tone cells.
    public static let tones = [1, 2, 4]
    public static let toneSteps = [1, 2, 4]
    /// A surface's bounds: the inks in its ramp (and in its `lit`, which has as many), its dither, its grain in the
    /// theme's points, how much of the glow it takes, and its gloss's strength and tightness.
    public static let toneRamp = 2...8
    public static let toneDither: ClosedRange<Double> = 0...1
    public static let toneGrains: [Double] = [0.5, 1, 2]
    public static let toneTakes: ClosedRange<Double> = 0...4
    public static let glossStrength: ClosedRange<Double> = 0...4
    public static let glossTightness: ClosedRange<Double> = 1...64
    /// A theme's surfaces, which the six bits of a tone cell and of a cloud point in tone name (R15, R9).
    public static let surfaces = 64
    /// Tone cells drawn a frame as points: the sum of each tone loop's and clip's largest frame, in density 1 (R15).
    /// A tone still and a tone part are laid from their plates and do not count.
    public static let toneCellsAFrame = 32_000
    /// The ticks a clip in tone plays (R15): longer than a clip of cells, whose cells are drawn every frame.
    public static let toneClipTicks = 60 * ticksASecond
    /// The tone layers a theme may move by a follow of `column` or `row` (R6, R24): the pixel shader holds their offsets.
    public static let movedToneLayers = 15
    /// A follow's line: 2 to 8 points (R24).
    public static let followPoints: ClosedRange<Int> = 2...8
    /// A follow's inertia, in seconds (R24): none to ten minutes.
    public static let followInertia: ClosedRange<Double> = 0...600
    /// The seconds a pulse falls over (R24).
    public static let pulseSeconds: ClosedRange<Double> = 0.1...600
    /// What the plates of a theme's tone stills and parts may take, in bytes in density 1: each frame of such a layer is
    /// a plate of eight bytes a tone cell of the canvas, made for every view. 64 MiB is eight plates of the largest
    /// canvas in tone 4.
    public static let tonePlateBytes = 64 << 20

    /// A theme's densities: at most four, the first 1, rising, none over `densest`.
    public static let densities = 4
    public static let densest = 4.0

    /// A density bounded to 1...`densest`, 1 when it is not finite, so no cap traps on a hand-made number.
    private static func bounded(_ density: Double) -> Double {
        density.isFinite ? min(max(density, 1), densest) : 1
    }

    private static func squares(_ densities: [Double]) -> Double {
        densities.prefix(Self.densities).reduce(0) { $0 + bounded($1) * bounded($1) }
    }

    /// The blocks a file may hold: the stack's cap a density, one more a density for each member of an `either` group
    /// past its first (`members`, which a group's place does not count, R16), and one more for the characters' images.
    /// The members are held only by the file's and the decoded bytes' caps.
    public static func blocks(for densities: [Double], members: Int = 0) -> Int {
        (stack + max(members, 0)) * min(max(densities.count, 1), Self.densities) + 1
    }

    /// The members of `theme`'s `either` groups past each group's first: the entries its places do not count.
    public static func members(of theme: GlyphTheme) -> Int { theme.stack.count - theme.places.count }

    /// A cap on what a frame draws, summed over `places` (R16): an entry of no group its own `value`, a group the
    /// largest of its members', since only one of them shows a frame.
    public static func largest<T: Comparable & AdditiveArithmetic>(_ places: [Range<Int>], _ value: (Int) -> T) -> T {
        places.reduce(.zero) { sum, place in sum + (place.map(value).max() ?? .zero) }
    }

    /// A form's canvas cap in density 1's cells: a strip's 128 × 512, a screen's 768 × 512.
    public static func canvas(for form: GlyphForm) -> (columns: Int, rows: Int) {
        form == .strip ? (columns, rows) : (screenColumns, rows)
    }

    /// The most a canvas's area factor may be: a screen canvas at its cap.
    public static let largestArea = Double(screenColumns * rows) / Double(cellsAnArea)

    /// What the caps that count cells are multiplied by for a canvas: a screen canvas's `max(1, columns × rows /
    /// cellsAnArea)` in density 1's cells, at most `largestArea`; a strip canvas's exactly 1.
    public static func area(of canvas: GlyphCanvas) -> Double {
        guard canvas.form == .screen else { return 1 }
        let columns = min(max(canvas.columns, 0), screenColumns), rows = min(max(canvas.rows, 0), Self.rows)
        return max(1, Double(columns * rows) / Double(cellsAnArea))
    }

    /// An area factor bounded to 1...`largestArea`, 1 when it is not finite, so no cap traps on a hand-made number.
    private static func bounded(area: Double) -> Double {
        area.isFinite ? min(max(area, 1), largestArea) : 1
    }

    /// The ticks a loop may play in a form: a strip's two minutes, a screen's five.
    public static func loopTicks(for form: GlyphForm) -> Int { form == .strip ? loopTicks : screenLoopTicks }

    /// Cells and free marks drawn a frame in density `density` on a canvas of area factor `area`: `cellsAFrame` × d² ×
    /// area, rounded down.
    public static func cellsAFrame(at density: Double, area: Double = 1) -> Int {
        Int(Double(cellsAFrame) * bounded(density) * bounded(density) * bounded(area: area))
    }

    /// Tone cells drawn a frame as points in density `density`: `toneCellsAFrame` × d², rounded down.
    public static func toneCellsAFrame(at density: Double) -> Int {
        Int(Double(toneCellsAFrame) * bounded(density) * bounded(density))
    }

    /// What the plates of the tone stills and parts may take in density `density`: `tonePlateBytes` × d², rounded down.
    public static func tonePlateBytes(at density: Double) -> Int {
        Int(Double(tonePlateBytes) * bounded(density) * bounded(density))
    }

    // The caps of tone, free marks and clouds on a canvas of area factor `area` (R12): today's times the area,
    // rounded down, as the cell caps are; a strip canvas's area is 1, and its caps are today's.

    /// Tone cells drawn a frame as points in density `density` on a canvas of area factor `area`.
    public static func toneCellsAFrame(at density: Double, area: Double) -> Int {
        Int(Double(toneCellsAFrame) * bounded(density) * bounded(density) * bounded(area: area))
    }

    /// What the plates of the tone stills and parts may take in density `density` on a canvas of area factor `area`.
    public static func tonePlateBytes(at density: Double, area: Double) -> Int {
        Int(Double(tonePlateBytes) * bounded(density) * bounded(density) * bounded(area: area))
    }

    /// What the free marks and grains may cover a frame on a canvas of area factor `area`, in square points.
    public static func freeArea(area: Double = 1) -> Int { Int(Double(freeArea) * bounded(area: area)) }

    /// The grains a free particles field may have on a canvas of area factor `area`.
    public static func grains(area: Double = 1) -> Int { Int(Double(grains) * bounded(area: area)) }

    /// The grains a theme's free particles fields may have together on a canvas of area factor `area`.
    public static func grainsATheme(area: Double = 1) -> Int { Int(Double(grainsATheme) * bounded(area: area)) }

    /// What a theme's clouds may cover on a canvas of area factor `area`, in square points.
    public static func cloudArea(area: Double = 1) -> Double { (cloudArea * bounded(area: area)).rounded(.down) }

    /// The ticks a clip may play: a clip in tone `toneClipTicks`, a clip of cells `clipTicks`.
    public static func clipTicks(tone: Bool) -> Int { tone ? toneClipTicks : clipTicks }

    /// What the plates of `theme`'s tone stills and parts take, in bytes: each such layer's frames (a still one plate)
    /// times eight bytes a tone cell of its canvas at its density in its tone. A theme without a tone cell has none.
    public static func tonePlates(of theme: GlyphTheme) -> Int {
        guard let tone = theme.canvas.tone, theme.canvas.toneCell != nil else { return 0 }
        let texels = theme.columns * tone * theme.rows * tone
        return theme.layers.reduce(0) { sum, layer in
            guard layer.tone != nil, layer.cloud == nil, !layer.free else { return sum }
            switch layer.kind {
            case .still: return sum + 8 * texels
            case .parts: return sum + 8 * texels * min(layer.frames.count, 1 << 20)
            case .loop, .clip: return sum
            }
        }
    }

    /// What density `density`'s blocks and the shared ones may unpack to on a canvas of area factor `area`:
    /// `decodedBytes` × d² × area, rounded down.
    public static func decodedBytes(at density: Double, area: Double = 1) -> Int {
        Int(Double(decodedBytes) * bounded(density) * bounded(density) * bounded(area: area))
    }

    /// A file of `densities` on a canvas of area factor `area`: `fileBytes` × the sum of d² over them × area, rounded
    /// down.
    public static func fileBytes(for densities: [Double], area: Double = 1) -> Int {
        Int(Double(fileBytes) * max(1, squares(densities)) * bounded(area: area))
    }

    /// A head of `densities` on a canvas of area factor `area`: `headBytes` a density × area, rounded down.
    public static func headBytes(for densities: [Double], area: Double = 1) -> Int {
        Int(Double(headBytes * min(max(densities.count, 1), Self.densities)) * bounded(area: area))
    }

    /// The largest head any canvas may have: four densities on a canvas of the largest area.
    public static var largestHeadBytes: Int {
        headBytes(for: Array(repeating: 1, count: densities), area: largestArea)
    }

    /// A grid particles field's count in density `density` on a canvas of area factor `area`: `particles` × d² × area,
    /// rounded down.
    public static func particles(at density: Double, area: Double = 1) -> Int {
        Int(Double(particles) * bounded(density) * bounded(density) * bounded(area: area))
    }

    /// A grid particle's places a tick in density `density`: ⌈`tail` × d⌉.
    public static func tail(at density: Double) -> Int { Int((Double(tail) * bounded(density)).rounded(.up)) }

    /// The bounds of a reach of the glow, in points.
    public static func reach(_ reach: GlyphReach) -> ClosedRange<Double> { reach == .near ? nearReach : wideReach }

    /// The most grains a free field may draw: its count, or more when what it follows moves its count (`follows`)
    /// higher, to its line's highest value (F8). Held to twice a theme's cap on a canvas of area factor `area`, which is
    /// past every cap there, so no count made by hand overflows a sum of them and none is counted short.
    public static func grains(_ particles: GlyphParticles, follows: [GlyphFollows], area: Double = 1) -> Int {
        let held = 2 * grainsATheme(area: area), most = Double(held)
        return follows.filter { $0.param == "count" }.reduce(min(max(particles.count, 0), held)) {
            let top = $1.effective.line.map(\.value).filter(\.isFinite).max() ?? 0
            return max($0, Int(min(max(top, 0), most).rounded(.up)))
        }
    }

    /// What a free field's grains may cover a frame, in square points: its most grains, each at every place of its
    /// tail, at its largest size, on a canvas of area factor `area`.
    public static func grainArea(_ particles: GlyphParticles, follows: [GlyphFollows], area: Double = 1) -> Double {
        guard let free = particles.free else { return 0 }
        let tail = min(max(particles.tail ?? 1, 1), Self.tail)
        return Double(grains(particles, follows: follows, area: area)) * Double(tail) * free.size * free.size
    }

    /// What a theme's free marks and grains may cover a frame, in square points: each free layer's largest summed area
    /// of a frame and each free field's `grainArea`, added up, a group's largest member's alone (R16). A frame reaching
    /// past its layer's records counts only those it holds.
    public static func freeArea(of theme: GlyphTheme) -> Double {
        let area = area(of: theme.canvas)
        return largest(theme.places) { i in freeArea(of: theme.stack[i], form: theme.canvas.form, area: area) }
    }

    /// What one entry's free marks or grains may cover a frame in `form`, whose records a free mark takes; nothing for
    /// an entry that draws neither.
    static func freeArea(of entry: GlyphEntry, form: GlyphForm, area: Double = 1) -> Double {
        switch entry {
        case .field(_, .particles(let particles), _, let follows): return grainArea(particles, follows: follows, area: area)
        case .field: return 0
        case .layer(let layer):
            guard layer.free else { return 0 }
            let held = layer.cells.count / GlyphFreeMark.bytes(for: form)
            return layer.frames.map { frame in
                let first = max(0, min(frame.first, held))
                return (first..<max(first, min(frame.first + frame.cells, held))).reduce(0) {
                    $0 + GlyphFreeMark.at($1, in: layer.cells, form: form).area
                }
            }.max() ?? 0
        }
    }

    /// What a theme's clouds cover, in square points at the points' own size: each point of a cloud of dots
    /// `(size / 8)²`, a shining one (the first `emitters` of its cloud, in any kind) nine times that; a point of a
    /// cloud in characters or in tone that does not shine is gathered and covers nothing (R9, F2). Points past the
    /// records the layer holds count for nothing. A group counts its largest member's cover (R16).
    public static func cloudCover(of theme: GlyphTheme) -> Double {
        largest(theme.places) { i in
            guard case .layer(let layer) = theme.stack[i], let cloud = layer.cloud else { return 0 }
            let held = layer.cells.count / GlyphCloudPoint.bytes
            let counted = cloud.chars || cloud.tone ? min(max(cloud.emitters, 0), held) : held
            return (0..<counted).reduce(0) { total, i in
                total + GlyphCloudPoint.at(i, in: layer.cells).area * (i < cloud.emitters ? 9 : 1)
            }
        }
    }

    /// What the theme uses of each counted cap, the whole scene's first: the file's caps for the densities its canvas
    /// lists, and the caps of its own density, those rows named with the density when it is not 1; each the cap of
    /// its canvas's own form and area.
    public static func use(of theme: GlyphTheme, fileBytes: Int) -> [CapUse] {
        let d = bounded(theme.density), densities = theme.canvas.densities
        let form = theme.canvas.form, area = area(of: theme.canvas), most = canvas(for: form)
        func dense(_ name: String) -> String { d == 1 ? name : "\(name) in density \(GlyphFile.word(d))" }
        func whole(_ name: String, _ used: Int, _ cap: Int) -> CapUse {
            CapUse(name: name, used: used, cap: cap, wholeScene: true)
        }
        var fullest: [String: (used: Int, holder: String?)] = [:]
        func see(_ cap: String, _ used: Int, _ holder: String) {
            if used > fullest[cap, default: (0, nil)].used { fullest[cap] = (used, holder) }
        }
        func held(_ name: String, _ cap: Int) -> CapUse {
            let seen = fullest[name] ?? (0, nil)
            return CapUse(name: name, used: seen.used, cap: cap, holder: seen.holder)
        }

        let layers = theme.layers, places = theme.places
        /// The layer at stack index `i`, nil for a field.
        func layer(_ i: Int) -> GlyphLayer? { if case .layer(let layer) = theme.stack[i] { layer } else { nil } }
        // Clouds of dots and gathered clouds, in characters or in tone, are counted apart (R9, R15); a group counts its
        // largest member of each kind (R16).
        func points(_ i: Int, gathered: Bool) -> Int {
            guard let layer = layer(i), let cloud = layer.cloud, (cloud.chars || cloud.tone) == gathered else { return 0 }
            return layer.cells.count / GlyphCloudPoint.bytes
        }
        for layer in layers {
            guard let cloud = layer.cloud, !cloud.chars, !cloud.tone else { continue }
            see("points in a cloud", layer.cells.count / GlyphCloudPoint.bytes, layer.name)
        }
        let cloudTotal = largest(places) { points($0, gathered: false) }
        let gatheredTotal = largest(places) { points($0, gathered: true) }
        // A tone layer's records are tone cells, not cells: none of them counts among the cells a frame. A frame's
        // count is each drawn layer's largest frame, a group's largest member's alone (R16).
        func cells(_ i: Int, tone: Bool) -> Int {
            guard let layer = layer(i), layer.cloud == nil, (layer.tone != nil) == tone,
                  tone ? !layer.free && (layer.kind == .loop || layer.kind == .clip)
                      : layer.free || layer.kind == .loop || layer.kind == .clip
            else { return 0 }
            return layer.frames.map(\.cells).max() ?? 0
        }
        for layer in layers {
            let ticks = layer.frames.count * layer.every
            if layer.kind == .loop { see("ticks a loop plays", ticks, layer.name) }
            if layer.kind == .clip { see(layer.tone == nil ? "ticks a clip plays" : "ticks a clip in tone plays", ticks, layer.name) }
        }
        // A tone loop's and clip's records are drawn as points a frame; a still's and a part's from their plates.
        var freeGrains = 0
        for entry in theme.stack {
            guard case .field(let name, let field, _, let follows) = entry else { continue }
            switch field {
            case .waves(let waves): see("waves in a field", waves.waves.count, name)
            case .tone(let tone): see("steps in a ramp", tone.toned?.steps.count ?? tone.ramp.count, name)
            case .particles(let particles) where particles.free != nil:
                let count = grains(particles, follows: follows, area: area)
                see("free grains in a field", count, name)
                freeGrains += count
            case .particles(let particles): see("particles in a field", particles.count, name)
            }
        }
        return [
            whole("file bytes", fileBytes, Self.fileBytes(for: densities, area: area)),
            whole("head bytes", GlyphFile.headBytes(of: theme), headBytes(for: densities, area: area)),
            whole(
                dense("decoded bytes"), layers.reduce(theme.chars?.images.count ?? 0) { $0 + $1.cells.count },
                decodedBytes(at: d, area: area)),
            whole(dense("cells a frame"), largest(places) { cells($0, tone: false) }, cellsAFrame(at: d, area: area)),
            whole(dense("tone cells a frame"), largest(places) { cells($0, tone: true) }, toneCellsAFrame(at: d, area: area)),
            whole(dense("tone plate bytes"), tonePlates(of: theme), tonePlateBytes(at: d, area: area)),
            whole("free marks' area a frame", Int(freeArea(of: theme).rounded(.up)), freeArea(area: area)),
            whole("free grains", freeGrains, grainsATheme(area: area)),
            whole("cloud points", cloudTotal, cloudPointsATheme),
            whole("points gathered", gatheredTotal, charCloudPoints),
            whole("cloud area", Int(cloudCover(of: theme).rounded(.up)), Int(cloudArea(area: area))),
            whole(dense("canvas columns"), theme.columns, Int(Double(most.columns) * d)),
            whole(dense("canvas rows"), theme.rows, Int(Double(most.rows) * d)),
            whole("stack entries", places.count, stack),
            whole("inks", theme.inks.count, inks),
            whole("ink stops", theme.inks.stops.count, inkStops),
            whole("characters", theme.chars?.count ?? 0, chars),
            whole("materials", theme.materials.count, materials),
            whole("surfaces", theme.surfaces.count, surfaces),
            held("ticks a loop plays", loopTicks(for: form)),
            held("ticks a clip plays", clipTicks),
            held("ticks a clip in tone plays", toneClipTicks),
            held("waves in a field", waves),
            held("steps in a ramp", rampSteps),
            held("particles in a field", Self.particles(at: 1, area: area)),
            held("free grains in a field", grains(area: area)),
            held("points in a cloud", Self.cloudPoints),
        ]
    }
}
