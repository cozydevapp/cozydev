import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A theme's cell of its own width and height, drawn as the app draws it at 2 px/pt in a 960 × 600 window with the text
/// to 720 (scale 1 for every cell here): a mark stands in the middle of its cell, the ground fills it, a field's
/// measures are as long on the screen in every cell, the glow reaches as far each way and is as bright, a tile's joint
/// is as wide, and a theme of fine cells is laid in its own. Every canvas is anchored top at the window's right edge,
/// so cell (c, r) of a canvas `columns` wide of cells `w × h` pt has its top-left pixel at (1920 − 2w (columns − c),
/// 2h r).
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphCellSizeTests {
    typealias Scene = GlyphSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(_ theme: GlyphTheme, tick: Int = 0) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: GlyphScene(theme: theme, world: { WorldInputs() }),
            frame: Scene.frame(960, 600, textRight: 720, tick: tick), scale: 2, renderer: renderer)
    }

    // MARK: Themes and pixels

    static let grey = RGB(r: 128, g: 128, b: 128)

    /// Ink 0 black, 1 red, 2 green, 3 grey.
    static let stops = [GlyphInks.Stop(elevation: 0, side: .both, colours: [Scene.black, Scene.red, Scene.green, grey])]

    static func cell(_ width: Int, _ height: Int) -> GlyphCellSize { GlyphCellSize(width: width, height: height) }

    /// A theme of `stack` on a canvas of `cell`s anchored top, `columns` × `rows` of them.
    static func theme(_ cell: GlyphCellSize, columns: Int, rows: Int, stack: [GlyphEntry], glow: GlyphGlow? = nil)
        -> GlyphTheme
    {
        var theme = Scene.theme(
            canvas: GlyphCanvas(columns: columns, rows: rows, anchor: .top, cell: cell), stops: stops, stack: stack)
        theme.glow = glow
        return theme
    }

    /// A theme of `stack` on a canvas of 240 × 600 pt in `cell`s.
    static func core(_ cell: GlyphCellSize, stack: [GlyphEntry], glow: GlyphGlow? = nil) -> GlyphTheme {
        theme(cell, columns: 240 / cell.width, rows: 600 / cell.height, stack: stack, glow: glow)
    }

    /// Cell (c, r)'s top-left pixel and its size in pixels, of a canvas `columns` wide.
    static func box(_ cell: GlyphCellSize, columns: Int, _ column: Int, _ row: Int) -> (x: Int, y: Int, w: Int, h: Int) {
        (1920 - 2 * cell.width * (columns - column), 2 * cell.height * row, 2 * cell.width, 2 * cell.height)
    }

    static func channel(_ image: RGBAImage, _ x: Int, _ y: Int, _ c: Int) -> Int {
        Int(image.pixels[(y * image.width + x) * 4 + c])
    }

    static func brightness(_ image: RGBAImage, _ x: Int, _ y: Int) -> Int {
        channel(image, x, y, 0) + channel(image, x, y, 1) + channel(image, x, y, 2)
    }

    /// The red-weighted centre of the pixels in the box, in pixels, and the box the red pixels lie in.
    static func red(_ image: RGBAImage, x: Range<Int>, y: Range<Int>)
        -> (centre: (x: Double, y: Double), span: (x: ClosedRange<Int>, y: ClosedRange<Int>))?
    {
        var sx = 0.0, sy = 0.0, sw = 0.0
        var xs: ClosedRange<Int>?, ys: ClosedRange<Int>?
        for yy in y.clamped(to: 0..<image.height) {
            for xx in x.clamped(to: 0..<image.width) {
                let w = Double(channel(image, xx, yy, 0))
                guard w > 0 else { continue }
                sx += w * (Double(xx) + 0.5)
                sy += w * (Double(yy) + 0.5)
                sw += w
                xs = xs.map { min($0.lowerBound, xx)...max($0.upperBound, xx) } ?? xx...xx
                ys = ys.map { min($0.lowerBound, yy)...max($0.upperBound, yy) } ?? yy...yy
            }
        }
        guard sw > 0, let xs, let ys else { return nil }
        return ((sx / sw, sy / sw), (xs, ys))
    }

    // MARK: A mark in its cell

    @Test(arguments: [cell(4, 6), cell(6, 4)], [GlyphMark.dot, .square, .ring])
    func aMarkStandsInTheMiddleOfACellThatIsNotSquare(_ cell: GlyphCellSize, _ mark: GlyphMark) throws {
        let columns = 40, rows = 40, at = (column: 30, row: 20)
        let b = Self.box(cell, columns: columns, at.column, at.row)
        let put = GlyphCell.put(column: at.column, row: at.row, mark: mark, size: 63, ink: 1, through: 0, ground: 0)
        let image = try render(Self.theme(cell, columns: columns, rows: rows, stack: [Scene.still("mark", [put])]))
        let drawn = try #require(
            Self.red(image, x: (b.x - b.w)..<(b.x + 2 * b.w), y: (b.y - b.h)..<(b.y + 2 * b.h)), "no mark drawn")
        let middle = (x: Double(b.x) + Double(b.w) / 2, y: Double(b.y) + Double(b.h) / 2)
        #expect(
            abs(drawn.centre.x - middle.x) <= 0.5 && abs(drawn.centre.y - middle.y) <= 0.5,
            "the mark's centre \(drawn.centre), the cell's \(middle)")
        let shorter = min(b.w, b.h)
        #expect(
            drawn.span.x.count <= shorter && drawn.span.y.count <= shorter,
            "the mark spans \(drawn.span.x.count) × \(drawn.span.y.count) px, the shorter side is \(shorter)")

        // The cell's ground alone, its whole ink: smooth between cells, it is over half its ink as far as the cell's
        // four edges and no further, along the rows and the columns through its middle.
        let ground = GlyphCell.put(column: at.column, row: at.row, mark: .none, size: 0, ink: 1, through: 0, ground: 7)
        let flat = try render(Self.theme(cell, columns: columns, rows: rows, stack: [Scene.still("ground", [ground])]))
        let across = ((b.x - b.w)..<(b.x + 2 * b.w)).filter { x in
            [b.y + b.h / 2 - 1, b.y + b.h / 2].allSatisfy { Self.channel(flat, x, $0, 0) > 127 }
        }
        let down = ((b.y - b.h)..<(b.y + 2 * b.h)).filter { y in
            [b.x + b.w / 2 - 1, b.x + b.w / 2].allSatisfy { Self.channel(flat, $0, y, 0) > 127 }
        }
        #expect(across.first == b.x && across.last == b.x + b.w - 1, "the ground across \(across), the cell's \(b)")
        #expect(down.first == b.y && down.last == b.y + b.h - 1, "the ground down \(down), the cell's \(b)")
    }

    // MARK: A field's measures

    enum Measured: CaseIterable {
        case tone, particle, ring
    }

    /// Where the field's measure lands on the screen, in points: for the tone where its ramp ends from the canvas's
    /// top and from its left; for the particle where it is; for the ring how far it reaches left, right, up and down
    /// of where it fell, by the cells it changes.
    func measure(_ measured: Measured, _ cell: GlyphCellSize) throws -> [Double] {
        switch measured {
        case .tone:
            return try [GlyphTone.From.top, .left].map { from in
                // Red from the start, green once the distance reaches 30 units, 90 pt.
                let tone = GlyphTone(from: from, length: 30, ramp: [
                    .init(at: 0, ink: 1, mark: .dot, size: 63), .init(at: 1, ink: 2, mark: .dot, size: 63),
                ])
                let image = try render(Self.core(cell, stack: [.field(name: "tone", .tone(tone), when: [], follows: [])]))
                // The first row (or column) of the canvas's pixels with more green than red.
                let lines = from == .top ? (0..<1200) : (1440..<1920)
                let across = from == .top ? (1440..<1920) : (0..<1200)
                let first = lines.first { line in
                    var red = 0, green = 0
                    for other in across {
                        let (x, y) = from == .top ? (other, line) : (line, other)
                        if Self.channel(image, x, y, 0) > 127 { red += 1 }
                        if Self.channel(image, x, y, 1) > 127 { green += 1 }
                    }
                    return green > red
                }
                let line = try #require(first, "the tone never turns green")
                return Double(from == .top ? line : line - 1440) / 2
            }
        case .particle:
            let field = GlyphParticles(
                count: 1, area: .init(column: 0, row: 0, columns: 240 / cell.width, rows: 600 / cell.height),
                velocity: [5, 10], spread: 0, life: 1000, mark: .dot, size: 63, ink: 1, over: false)
            let image = try render(
                Self.core(cell, stack: [.field(name: "rain", .particles(field), when: [], follows: [])]), tick: 48)
            let drawn = try #require(Self.red(image, x: 1440..<1920, y: 0..<1200), "no particle drawn")
            return [drawn.centre.x / 2, drawn.centre.y / 2]
        case .ring:
            let (tick, fell) = try #require(Self.lonelyRing, "no ring alone at half its life")
            func water(_ drops: GlyphWaves.Drops?) throws -> RGBAImage {
                var waves = Self.still
                waves.drops = drops
                return try render(
                    Self.core(cell, stack: [.field(name: "water", .waves(waves), when: [], follows: [])]), tick: tick)
            }
            let rain = try water(Self.drops), calm = try water(nil)
            // The cells within twice its reach of where it fell in which some pixel differs, by their centres in
            // points from where it fell; the farthest in each of the four sectors of 60 degrees about the axes.
            let w = 2 * cell.width, h = 2 * cell.height, reach = 2 * Self.reach * 3
            var far = [0.0, 0.0, 0.0, 0.0]
            for row in 0..<(1200 / h) {
                for column in 0..<(480 / w) {
                    let centre = (x: 720 + (Double(column) + 0.5) * Double(cell.width), y: (Double(row) + 0.5) * Double(cell.height))
                    let dx = centre.x - fell.x, dy = centre.y - fell.y
                    let distance = (dx * dx + dy * dy).squareRoot()
                    guard distance <= reach else { continue }
                    let differs = (0..<h).contains { y in
                        (0..<w).contains { x in
                            let i = ((row * h + y) * rain.width + 1440 + column * w + x) * 4
                            return (0..<3).contains { rain.pixels[i + $0] != calm.pixels[i + $0] }
                        }
                    }
                    guard differs else { continue }
                    let sector = abs(dy) <= abs(dx) * 0.577 ? (dx < 0 ? 0 : 1)
                        : abs(dx) <= abs(dy) * 0.577 ? (dy < 0 ? 2 : 3) : nil
                    if let sector { far[sector] = max(far[sector], distance) }
                }
            }
            return far
        }
    }

    @Test(arguments: Measured.allCases, [cell(2, 2), cell(4, 6)])
    func aFieldLooksTheSameWhateverTheCell(_ measured: Measured, _ cell: GlyphCellSize) throws {
        let standard = try measure(measured, .standard), own = try measure(measured, cell)
        let side = Double(max(cell.width, cell.height, 3))
        for (a, b) in zip(standard, own) {
            #expect(abs(a - b) <= side, "\(measured): \(own) pt in a \(cell.width) × \(cell.height) cell, \(standard) in a 3 × 3 one")
        }
        if measured == .ring, own.count == 4 {
            #expect(
                abs((own[0] + own[1]) - (own[2] + own[3])) <= side,
                "the ring reaches \(own[0] + own[1]) pt across and \(own[2] + own[3]) pt down")
        }
    }

    /// Still water with no slope of its own and a caustic that does not move, so a cell changes only where a ring
    /// passes.
    static let still = GlyphWaves(
        waves: [GlyphWaves.Wave(kx: 3, ky: 1, speed: 1, slope: 0, phase: 0)], caustic: [0, 0, 0, 0], live: 0.4,
        shallow: 1, middle: 2, deep: 3, glint: 2, spark: 0, dashBelow: 0.24)

    /// Rare drops whose rings grow 10 units a second for 2 s, a wavelength of 4 units: 14 units (42 pt) at half their
    /// life, in squares of 24 units.
    static let drops = GlyphWaves.Drops(rate: 0.5, life: 2, speed: 10, wavelength: 4, strength: 8)
    static let reach = 10.0 + 4

    /// The first tick at which a ring stands at half its life (within a tick) inside the core's water, right of the
    /// fade, with no other ring living within twice its reach and a half: the tick and where it fell, in points from
    /// the window's left and top. The shader's schedule of rings (`glyphRings`) worked out again, its squares and slots
    /// by the same hashes (a share is `glyphRand`, a hash's hash), in units from the strip's left edge (720 pt) and the canvas's top.
    static let lonelyRing: (tick: Int, at: (x: Double, y: Double))? = {
        let coarse = drops.coarse
        for tick in 0..<(24 * 600) {
            let (first, second) = GlyphFields.rings(drops, tick: tick)
            let slots = Int(first.x), period = Double(first.y), life = Double(first.z)
            let now = Double(second.z), cycle = UInt32(second.w)
            var living: [(x: Double, y: Double, age: Double)] = []
            for cy in -1...(Int(200 / coarse) + 1) {
                for cx in -1...(Int(80 / coarse) + 1) {
                    let place = UInt32(cx + 0x8000) &* 73_856_093 ^ UInt32(cy + 0x8000) &* 19_349_663
                    for s in 0..<slots {
                        let h = GlyphFields.hash(place ^ UInt32(s) &* 83_492_791)
                        var age = now - GlyphFields.unit(GlyphFields.hash(h)) * period
                        var born = cycle
                        if age < 0 {
                            age += period
                            born = (cycle &+ 0xFF_FFFF) & 0xFF_FFFF
                        }
                        guard age < life else { continue }
                        let h2 = GlyphFields.hash(h ^ (born &* 0x9E37_79B1))
                        living.append((
                            (Double(cx) + GlyphFields.unit(GlyphFields.hash(h2))) * coarse,
                            (Double(cy) + GlyphFields.unit(GlyphFields.hash(h2 &+ 1))) * coarse, age))
                    }
                }
            }
            for ring in living where abs(ring.age - life / 2) < 1.0 / 24 {
                let inside = ring.x - 2 * reach >= 0 && ring.x + 2 * reach <= 80 && ring.y - 2 * reach >= 0
                    && ring.y + 2 * reach <= 200
                let alone = living.allSatisfy { other in
                    (other.x == ring.x && other.y == ring.y)
                        || ((other.x - ring.x) * (other.x - ring.x) + (other.y - ring.y) * (other.y - ring.y))
                            .squareRoot() > 2.5 * reach
                }
                if inside && alone { return (tick, (720 + 3 * ring.x, 3 * ring.y)) }
            }
        }
        return nil
    }()

    @Test(arguments: [GlyphCanvas.Anchor.bottom, .middle])
    func theWaterKeepsToItsCanvasInACellThatIsNotSquare(_ anchor: GlyphCanvas.Anchor) throws {
        // A canvas of 240 × 300 pt, half the window's height, so it does not start at the grid's top. The water's
        // depth runs down from the canvas's top, so its colour changes down the window as it does in a 3 × 3 cell: each
        // band of 30 pt has the same share of the 3 × 3 band's brightness (less than all of it, as a mark covers less
        // of a cell that is not square).
        func water(_ cell: GlyphCellSize) throws -> RGBAImage {
            var theme = Self.theme(
                cell, columns: 240 / cell.width, rows: 300 / cell.height,
                stack: [.field(name: "water", .waves(Self.still), when: [], follows: [])])
            theme.canvas.anchor = anchor
            return try render(theme)
        }
        let standard = try water(.standard), own = try water(Self.cell(4, 6))
        func brightness(_ image: RGBAImage, band: Int) -> Double {
            var sum = 0
            for y in (band * 60)..<(band * 60 + 60) {
                for x in 1440..<1920 { sum += Self.brightness(image, x, y) }
            }
            return Double(sum)
        }
        let shares = (0..<20).map { brightness(own, band: $0) / max(brightness(standard, band: $0), 1) }
        let mean = shares.reduce(0, +) / Double(shares.count)
        let worst = shares.map { abs($0 - mean) }.max() ?? 0
        #expect(worst <= 0.04, "the bands' shares of the 3 × 3 water's brightness: \(shares)")
    }

    // MARK: The glow

    /// Grey ground, no mark, over the canvas's cells within `around` of (column, row).
    static func ground(_ column: Int, _ row: Int, around: Int) -> GlyphEntry {
        let cells = ((row - around)...(row + around)).flatMap { r in
            ((column - around)...(column + around)).map {
                GlyphCell.put(column: $0, row: r, mark: .none, size: 0, ink: 3, through: 0, ground: 7)
            }
        }
        return Scene.still("ground", cells)
    }

    @Test func aLightReachesAsFarEachWayInACellThatIsNotSquare() throws {
        // A lamp in cell (30, 50) of a 4 × 6 canvas, its centre at 842 × 303 pt, over grey ground.
        let cell = Self.cell(4, 6), at = (column: 30, row: 50)
        let lamp = GlyphCell.light(column: at.column, row: at.row, ink: 2, strength: 255, lays: false, feeds: .near)
        let lampLayer = GlyphEntry.layer(GlyphLayer(
            name: "lamp", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 1, puts: 0)],
            cells: Scene.cells([lamp])))
        let glow = GlyphGlow(near: .init(reach: 16, gain: 1.5), wide: nil, haze: 0)
        let ground = Self.ground(at.column, at.row, around: 12)
        let lit = try render(Self.core(cell, stack: [ground, lampLayer], glow: glow))
        let bare = try render(Self.core(cell, stack: [ground], glow: glow))
        let b = Self.box(cell, columns: 60, at.column, at.row)
        let cx = b.x + b.w / 2, cy = b.y + b.h / 2
        func excess(_ x: Int, _ y: Int) -> Int { Self.brightness(lit, x, y) - Self.brightness(bare, x, y) }
        let peak = excess(cx, cy)
        #expect(peak > 30, "the lamp's glow at its centre: \(peak)")
        // Points from the lamp's centre to the last pixel each way over a tenth of the peak.
        func reach(_ step: (Int) -> (Int, Int)) -> Double {
            let far = (0..<120).last { let (x, y) = step($0); return excess(x, y) * 10 > peak } ?? 0
            return Double(far) / 2
        }
        let across = (reach { (cx + $0, cy) } + reach { (cx - 1 - $0, cy) }) / 2
        let down = (reach { (cx, cy + $0) } + reach { (cx, cy - 1 - $0) }) / 2
        #expect(abs(across - down) <= Double(max(cell.width, cell.height)), "the glow reaches \(across) pt across, \(down) pt down")
    }

    @Test(arguments: [cell(2, 2), cell(4, 6)])
    func aShiningCloudPointsGlowIsAsBrightInEveryCell(_ cell: GlyphCellSize) throws {
        func peak(_ cell: GlyphCellSize) throws -> Int {
            // One shining point where the camera lands the origin, 182 × 153 pt, over grey ground: the middle of a
            // 2 × 2 and a 4 × 6 cell, and within half a cell of a 3 × 3 one's.
            let camera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [182, 153])
            let point = GlyphCloudSceneTests.point(0, 0, 0, light: 255, size: 1, ink: 2)
            let cloud = GlyphCloudSceneTests.cloud(
                [point], fog: GlyphCloudSceneTests.clear, camera: camera, emitters: 1,
                emit: GlyphEmit(strength: 1, reach: .near))
            let ground = Self.ground(182 / cell.width, 153 / cell.height, around: 30 / min(cell.width, cell.height))
            func image(gain: Double) throws -> RGBAImage {
                try render(Self.core(
                    cell, stack: [ground, cloud], glow: GlyphGlow(near: .init(reach: 16, gain: gain), wide: nil, haze: 0)))
            }
            // What the glow adds, the point's own light taken off: the same frame with the glow's gain 0.
            let lit = try image(gain: 1), unlit = try image(gain: 0)
            var most = 0
            for y in 200..<420 {
                for x in 1680..<1920 { most = max(most, Self.brightness(lit, x, y) - Self.brightness(unlit, x, y)) }
            }
            return most
        }
        let standard = try peak(.standard), own = try peak(cell)
        #expect(standard > 20, "the glow's peak in a 3 × 3 cell: \(standard)")
        #expect(
            abs(own - standard) * 10 <= standard,
            "the glow's peak \(own) in a \(cell.width) × \(cell.height) cell, \(standard) in a 3 × 3 one")
    }

    // MARK: The tile

    @Test(arguments: [cell(3, 3), cell(6, 6)])
    func aTilesJointIsAsWideWhateverTheCell(_ cell: GlyphCellSize) throws {
        let columns = 30, row = 10
        let tiles = [28, 29].map {
            GlyphCell.put(column: $0, row: row, mark: .none, size: 0, ink: 1, through: 0, ground: 7, tile: true)
        }
        let image = try render(Self.theme(cell, columns: columns, rows: 30, stack: [Scene.still("tiles", tiles)]))
        let a = Self.box(cell, columns: columns, 28, row), b = Self.box(cell, columns: columns, 29, row)
        let y = a.y + a.h / 2
        // Between the two tiles' middles, the pixels darker than the tile's own red.
        let dark = ((a.x + a.w / 2)..<(b.x + b.w / 2)).filter { Self.channel(image, $0, y, 0) < 230 }
        #expect(dark.count == 2, "the joint is \(dark.count) px wide: \(dark)")
    }

    // MARK: Fine cells

    @Test func aThemeOfFineCellsIsDrawnInItsOwnCells() throws {
        // 128 × 300 cells of 2 × 2 pt, 256 × 600 pt: its last cell at the window's right edge and 600 pt down.
        let put = GlyphCell.put(column: 127, row: 299, mark: .dot, size: 63, ink: 1, through: 0, ground: 0)
        let image = try render(Self.theme(Self.cell(2, 2), columns: 128, rows: 300, stack: [Scene.still("last", [put])]))
        let drawn = try #require(Self.red(image, x: 1800..<1920, y: 1100..<1200), "the last cell is not drawn")
        #expect(
            abs(drawn.centre.x - 1918) <= 0.5 && abs(drawn.centre.y - 1198) <= 0.5,
            "the last cell's mark at \(drawn.centre) px, its cell's middle at (1918, 1198)")
    }
}
