import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph theme drawn in a denser density: the same motif on the same place in the theme's points with cells as many
/// pixels as density 1's, a canvas of several tiles drawn whole and an empty tile not at all, fields that look the same
/// to the eye, a grid field's grains as dense on the screen and its streaks unbroken, a glow that reaches as far and is
/// as bright, each view blurring with its own kernel, and a hand-made theme no file could hold drawn at its bounds. The
/// themes are made here and need no bake: a density's cells are laid in its whole canvas and cut into tiles as R1 says.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphDensityTests {
    typealias Scene = GlyphSceneTests
    typealias Cloud = GlyphCloudSceneTests
    typealias Waves = GlyphWavesTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    static let black = RGB(r: 0, g: 0, b: 0), red = RGB(r: 255, g: 0, b: 0), green = RGB(r: 0, g: 255, b: 0)
    static let grey = RGB(r: 128, g: 128, b: 128), white = RGB(r: 255, g: 255, b: 255)
    static let inks = [GlyphInks.Stop(elevation: 0, side: .both, colours: [black, red, green, grey, white])]

    /// A cell at its place in a density's whole canvas, made at its place within its tile.
    struct Laid {
        let column: Int, row: Int
        let make: (Int, Int) -> GlyphCell
    }

    /// A ground of `ink` filling the cell, no mark.
    static func fill(_ column: Int, _ row: Int, ink: Int = 1) -> Laid {
        Laid(column: column, row: row) { .put(column: $0, row: $1, mark: .none, size: 0, ink: ink, through: 0, ground: 7) }
    }

    /// A layer of a density's canvas of `columns` × `rows`, each frame's cells given at their places in the whole
    /// canvas: every tile's shades, then every tile's puts, each cell placed within its tile.
    static func layer(
        _ name: String, kind: GlyphLayer.Kind = .still, frames: [[Laid]], columns: Int, rows: Int
    ) -> GlyphEntry {
        let across = GlyphTiles.across(columns), count = GlyphTiles.count(columns: columns, rows: rows)
        var data = Data(), out: [GlyphFrame] = [], first = 0
        for laid in frames {
            var shades = [[GlyphCell]](repeating: [], count: count), puts = shades
            for cell in laid {
                let t = cell.row / GlyphTiles.rows * across + cell.column / GlyphTiles.columns
                let made = cell.make(cell.column % GlyphTiles.columns, cell.row % GlyphTiles.rows)
                if made.isShade { shades[t].append(made) } else { puts[t].append(made) }
            }
            for cell in shades.joined() { cell.append(to: &data) }
            for cell in puts.joined() { cell.append(to: &data) }
            let s = shades.reduce(0) { $0 + $1.count }, p = puts.reduce(0) { $0 + $1.count }
            out.append(GlyphFrame(
                first: first, shades: s, puts: p,
                tiles: count > 1 ? zip(shades, puts).map { GlyphFrame.Tile(shades: $0.count, puts: $1.count) } : []))
            first += s + p
        }
        return .layer(GlyphLayer(name: name, kind: kind, every: 1, frames: out, cells: data))
    }

    /// A theme of `stack` on a canvas of `columns` × `rows` in density 1, holding densities 1 and `d`, at `d`.
    static func theme(
        _ columns: Int, _ rows: Int, at d: Double, stack: [GlyphEntry], glow: GlyphGlow? = nil,
        stops: [GlyphInks.Stop] = inks
    ) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: GlyphCanvas(columns: columns, rows: rows, anchor: .top, densities: d == 1 ? [1] : [1, d]),
            stops: stops, stack: stack)
        theme.glow = glow
        theme.density = d
        return theme
    }

    // MARK: Drawing

    /// A window of 960 × `height` points with the text to 720, `d` times larger.
    static func frame(_ d: Double, height: Int = 600, tick: Int = 0, view: Int = 1) -> SceneFrame {
        Scene.frame(
            Int((960 * d).rounded()), Int((Double(height) * d).rounded()), textRight: 720 * d, tick: tick, view: view)
    }

    /// The screen's pixels a point a density is drawn at: 1 for a density of 4, so its picture stays small, 2 else.
    static func pixels(_ d: Double) -> Int { d == 4 ? 1 : 2 }

    struct Pair {
        let one, dense: RGBAImage
        let oneStats, denseStats: GlyphFrameStats?
        /// The screen's pixels a point both were drawn at.
        let pixels: Int
    }

    /// The theme `make` gives at density 1 in 960 × `height` with the text at 720, and at density `d` in that window
    /// times `d`, both at the dense one's pixels a point.
    func drawnTwice(at d: Double, height: Int = 600, tick: Int = 0, _ make: (Double) -> GlyphTheme) throws -> Pair {
        let p = Self.pixels(d)
        let one = GlyphScene(theme: make(1), world: { WorldInputs() })
        let dense = GlyphScene(theme: make(d), world: { WorldInputs() })
        let a = try OffscreenRender.render(
            glyphs: one, frame: Self.frame(1, height: height, tick: tick), scale: p, renderer: renderer)
        let b = try OffscreenRender.render(
            glyphs: dense, frame: Self.frame(d, height: height, tick: tick), scale: p, renderer: renderer)
        return Pair(one: a, dense: b, oneStats: one.stats(view: 1), denseStats: dense.stats(view: 1), pixels: p)
    }

    static func level(_ image: RGBAImage, _ x: Int, _ y: Int) -> Int {
        let i = (y * image.width + x) * 4
        return Int(image.pixels[i]) + Int(image.pixels[i + 1]) + Int(image.pixels[i + 2])
    }

    // MARK: The same motif

    /// Where the red within `box` lies: its weighted centre in pixels, and the pixels that are more than half red.
    static func redIn(_ image: RGBAImage, x: Range<Int>, y: Range<Int>) -> (x: Double, y: Double, count: Int)? {
        var sx = 0.0, sy = 0.0, sw = 0.0, count = 0
        for yy in max(y.lowerBound, 0)..<min(y.upperBound, image.height) {
            for xx in max(x.lowerBound, 0)..<min(x.upperBound, image.width) {
                let r = Double(image.pixels[(yy * image.width + xx) * 4])
                guard r > 0 else { continue }
                sx += r * (Double(xx) + 0.5)
                sy += r * (Double(yy) + 0.5)
                sw += r
                if r > 127 { count += 1 }
            }
        }
        return sw > 0 ? (sx / sw, sy / sw, count) : nil
    }

    @Test(arguments: [1.5, 2.0, 4.0])
    func aMotifLiesOnTheSamePlaceInThemePointsInEveryDensity(_ d: Double) throws {
        // Blocks of 4 × 4 of density 1's cells at each corner of an 80 × 200 canvas and in its middle.
        let blocks = [(0, 0), (76, 0), (0, 196), (76, 196), (38, 98)]
        func make(_ d: Double) -> GlyphTheme {
            let n = Int(4 * d)
            let laid = blocks.flatMap { block in
                (0..<n).flatMap { y in
                    (0..<n).map { x in Self.fill(Int(Double(block.0) * d) + x, Int(Double(block.1) * d) + y) }
                }
            }
            let columns = Int(80 * d), rows = Int(200 * d)
            return Self.theme(80, 200, at: d, stack: [Self.layer("blocks", frames: [laid], columns: columns, rows: rows)])
        }
        let pair = try drawnTwice(at: d, make)
        #expect(pair.denseStats?.density == d, "the density drawn")
        let p = pair.pixels, cell = 3 * p
        for block in blocks {
            // In density 1's picture: the block's cells, and a cell around them.
            let x0 = pair.one.width - (80 - block.0) * cell, y0 = block.1 * cell
            let one = try #require(
                Self.redIn(pair.one, x: (x0 - cell)..<(x0 + 5 * cell), y: (y0 - cell)..<(y0 + 5 * cell)), "\(block)")
            func scaled(_ from: Int, _ to: Int) -> Range<Int> { Int(d * Double(from))..<(Int(d * Double(to)) + 1) }
            let dense = try #require(
                Self.redIn(
                    pair.dense, x: scaled(x0 - cell, x0 + 5 * cell), y: scaled(y0 - cell, y0 + 5 * cell)),
                "\(block) in density \(d)")
            // Back in density 1's pixels, counted from the right edge and the top.
            let fromRight = (Double(pair.dense.width) - dense.x) / d, down = dense.y / d
            #expect(
                abs(fromRight - (Double(pair.one.width) - one.x)) <= 0.5 && abs(down - one.y) <= 0.5,
                "block \(block): at \(fromRight), \(down) in density \(d), at \(Double(pair.one.width) - one.x), \(one.y) in 1")
            // The block's side: 4 cells in density 1, 4d cells in density d, each as many pixels.
            let sideOne = Double(one.count).squareRoot(), sideDense = Double(dense.count).squareRoot()
            #expect(
                abs(sideDense / (4 * d) - sideOne / 4) <= 0.25,
                "block \(block): a cell \(sideDense / (4 * d)) pixels in density \(d), \(sideOne / 4) in 1")
        }
    }

    // MARK: Tiles

    @Test(arguments: [2.0, 4.0], [GlyphLayer.Kind.loop, .still])
    func aDensityOfSeveralTilesIsDrawnWhole(_ d: Double, _ kind: GlyphLayer.Kind) throws {
        // An 80 × 400 canvas, the core's width and twice its height, in a window 1 200 pt tall: every tile is in the
        // scene's area. Each tile has a put in its first and its last cell, a shade over a grey ground in the cell
        // right of its first, and a light that lays below its first.
        let columns = Int(80 * d), rows = Int(400 * d)
        let tiles = GlyphTiles.count(columns: columns, rows: rows), across = GlyphTiles.across(columns)
        var under: [Laid] = [], tested: [Laid] = []
        var wanted: [(column: Int, row: Int, what: String)] = []
        for t in 0..<tiles {
            let origin = GlyphTiles.origin(t, across: across), size = GlyphTiles.size(t, columns: columns, rows: rows)
            let (c, r) = (origin.column, origin.row)
            under.append(Self.fill(c + 1, r, ink: 3))
            tested.append(Self.fill(c, r))
            tested.append(Self.fill(c + size.columns - 1, r + size.rows - 1))
            tested.append(Laid(column: c + 1, row: r) { .shade(column: $0, row: $1, factor: 64) })
            tested.append(Laid(column: c, row: r + 1) { .light(column: $0, row: $1, ink: 2, strength: 255, lays: true) })
            wanted += [
                (c, r, "first"), (c + size.columns - 1, r + size.rows - 1, "last"), (c + 1, r, "shade"),
                (c, r + 1, "light"),
            ]
        }
        let theme = Self.theme(80, 400, at: d, stack: [
            Self.layer("under", frames: [under], columns: columns, rows: rows),
            Self.layer("tested", kind: kind, frames: [tested], columns: columns, rows: rows),
        ])
        let p = Self.pixels(d)
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Self.frame(d, height: 1200), scale: p, renderer: renderer)
        #expect(scene.stats(view: 1)?.scale == d, "the window's fit")
        let cell = 3 * p
        for (column, row, what) in wanted {
            let x = image.width - (columns - column) * cell + cell / 2, y = row * cell + cell / 2
            let c = Scene.pixel(image, x, y)
            let tile = row / GlyphTiles.rows * across + column / GlyphTiles.columns
            switch what {
            case "shade": #expect(c.g > 8 && c.g < 80, "tile \(tile)'s shade at \(column), \(row): \(c)")
            case "light": #expect(c.g > 200 && c.r < 60, "tile \(tile)'s light at \(column), \(row): \(c)")
            default: #expect(c.r > 200 && c.g < 60, "tile \(tile)'s \(what) put at \(column), \(row): \(c)")
            }
        }
    }

    @Test func aTileWithNoCellsCostsNoDraw() throws {
        // An 80 × 400 canvas: in density 2 four tiles, the frame's cells all in the last.
        func make(_ d: Double) -> GlyphTheme {
            let k = Int(d)
            let laid = (0..<k).flatMap { y in
                (0..<k).flatMap { x in
                    [
                        Laid(column: 70 * k + x, row: 300 * k + y) { .shade(column: $0, row: $1, factor: 64) },
                        Self.fill(71 * k + x, 300 * k + y),
                    ]
                }
            }
            return Self.theme(80, 400, at: d, stack: [
                Self.layer("loop", kind: .loop, frames: [laid, laid], columns: 80 * k, rows: 400 * k),
            ])
        }
        let pair = try drawnTwice(at: 2, make)
        let one = try #require(pair.oneStats), dense = try #require(pair.denseStats)
        #expect(dense.density == 2)
        #expect(dense.cellDraws == one.cellDraws, "\(dense.cellDraws) draws in density 2, \(one.cellDraws) in 1")
        #expect(dense.cellsDrawn == 4 * one.cellsDrawn)
    }

    // MARK: Fields

    enum Field: CaseIterable {
        case tone, waves, particles
    }

    /// The core's mean level in blocks of 60 × 60 of the theme's points: 4 across, 10 down, from the canvas's
    /// top-left, the right edge's 240 pt and the top. `scale` is the image's pixels a theme point.
    static func blockMeans(_ image: RGBAImage, scale: Double) -> [Double] {
        let left = Double(image.width) - 240 * scale
        var means: [Double] = []
        for by in 0..<10 {
            for bx in 0..<4 {
                let x0 = Int(left + Double(bx) * 60 * scale), y0 = Int(Double(by) * 60 * scale)
                let side = Int(60 * scale)
                var sum = 0
                for y in y0..<(y0 + side) { for x in x0..<(x0 + side) { sum += level(image, x, y) } }
                means.append(Double(sum) / Double(side * side * 3))
            }
        }
        return means
    }

    @Test(arguments: Field.allCases, [1.5, 2.0, 4.0])
    func aFieldLooksTheSameInEveryDensity(_ field: Field, _ d: Double) throws {
        func make(_ d: Double) -> GlyphTheme {
            switch field {
            case .tone:
                let tone = GlyphTone(from: .point(column: 60, row: 150), length: 60, ramp: [
                    .init(at: 0, ink: 4, mark: .dot, size: 63),
                    .init(at: 0.4, ink: 1, mark: .dot, size: 40),
                    .init(at: 0.8, ink: 0, mark: .none, size: 0),
                ])
                return Self.theme(80, 200, at: d, stack: [.field(name: "tone", .tone(tone), when: [], follows: [])])
            case .waves:
                var theme = Waves.theme()
                theme.canvas.densities = d == 1 ? [1] : [1, d]
                theme.density = d
                return theme
            case .particles:
                let particles = GlyphParticles(
                    count: 400, area: .init(column: 20, row: 60, columns: 20, rows: 20), velocity: [0, 0], spread: 0,
                    life: 1000, mark: .dot, size: 63, ink: 4, over: false)
                return Self.theme(
                    80, 200, at: d, stack: [.field(name: "rain", .particles(particles), when: [], follows: [])])
            }
        }
        let pair = try drawnTwice(at: d, tick: 30, make)
        let scale = Double(pair.pixels)
        let one = Self.blockMeans(pair.one, scale: scale), dense = Self.blockMeans(pair.dense, scale: scale * d)
        let worst = zip(one, dense).enumerated().max { abs($0.1.0 - $0.1.1) < abs($1.1.0 - $1.1.1) }!
        #expect(
            abs(worst.element.0 - worst.element.1) <= 8,
            "\(field) in density \(d): block \(worst.offset) at \(worst.element.1), \(worst.element.0) in density 1")
        // The field drew something.
        #expect(one.contains { $0 > 4 }, "\(field) drew nothing")
    }

    @Test func aDenseFieldsPlacesGoThroughABufferKeptBetweenFrames() throws {
        // 512 particles with a tail of 4, as a trailing rain: in density 4, 8 192 of them at 16 places, past 4 KiB.
        let rain = GlyphParticles(
            count: 512, area: nil, velocity: [0, 48], spread: 0, life: 2, mark: .dot, size: 63, ink: 4, over: false,
            tail: 4)
        let scene = GlyphScene(
            theme: Self.theme(80, 200, at: 4, stack: [.field(name: "rain", .particles(rain), when: [], follows: [])]),
            world: { WorldInputs() })
        for tick in 0..<6 {
            _ = try OffscreenRender.render(glyphs: scene, frame: Self.frame(4, tick: tick), scale: 1, renderer: renderer)
        }
        #expect(scene.placeBuffers.made == 1, "\(scene.placeBuffers.made) buffers made over six frames")
    }

    /// The grid of a window of 960 × 600 with the text at 720, `d` times larger, on an 80 × 200 canvas at `d`.
    static func grid(_ d: Double) -> GlyphGrid {
        let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: .top, densities: d == 1 ? [1] : [1, d])
        return GlyphGrid(
            width: Int(960 * d), height: Int(600 * d), textRight: 720 * d, canvas: canvas, pixelsPerPoint: 2, drawn: d)
    }

    @Test(arguments: [1.5, 2.0])
    func aGridFieldsGrainsAreAsDenseOnTheScreenInADenserDensity(_ d: Double) {
        let field = GlyphParticles(
            count: 100, area: .init(column: 10, row: 20, columns: 30, rows: 40), velocity: [1, 2], spread: 1,
            life: 3, mark: .dot, size: 63, ink: 1, over: false)
        func places(_ d: Double) -> (count: Int, outside: Int) {
            let grid = Self.grid(d)
            var count = 0, outside = 0
            GlyphFields.walk(field, count: field.count, speed: 1, salt: 3, tick: 50, grid: grid) { p in
                count += 1
                // Back in density 1's cells of the canvas.
                let x = (p.x - Double(grid.canvasColumn)) / d, y = (p.y - Double(grid.canvasRow)) / d
                if !(x >= 10 && x < 40 && y >= 20 && y < 60) { outside += 1 }
            }
            return (count, outside)
        }
        let one = places(1), dense = places(d)
        #expect(abs(Double(dense.count) - d * d * Double(one.count)) <= 1, "\(dense.count) grains, \(one.count) in 1")
        #expect(dense.outside == 0 && one.outside == 0, "grains outside the area")
    }

    @Test(arguments: [1.5, 2.0, 4.0])
    func aGridFieldsStreakHoldsTogetherInADenserDensity(_ d: Double) {
        // Falling 48 units a second: two of density 1's cells a tick.
        let field = GlyphParticles(
            count: 50, area: .init(column: 10, row: 20, columns: 30, rows: 150), velocity: [0, 48], spread: 0,
            life: 1000, mark: .dot, size: 63, ink: 1, over: false, tail: 2)
        var grain: [(column: Int, row: Int)] = [], broken: [String] = [], grains = 0
        GlyphFields.walk(field, count: field.count, speed: 1, salt: 1, tick: 100, grid: Self.grid(d)) { p in
            grain.append((Int(p.x.rounded(.down)), Int(p.y.rounded(.down))))
            guard p.shown >= 1 - 1e-9 else { return }
            // The grain's last place: each of its places a neighbour of the next, but where it wraps to the top.
            for (a, b) in zip(grain, grain.dropFirst()) where b.row >= a.row {
                if b.column != a.column || b.row - a.row > 1 { broken.append("\(a) to \(b)") }
            }
            grain = []
            grains += 1
        }
        #expect(grains == Int((50 * d * d).rounded()), "\(grains) grains")
        #expect(broken.isEmpty, "density \(d): \(broken.count) gaps, the first \(broken.first ?? "")")
    }

    // MARK: The glow

    enum Lit: CaseIterable {
        case light, cloudPoint, grain
    }

    /// The glow's near reach, its haze lighting the empty ground, on a dark ink 0.
    static let glow = GlyphGlow(near: .init(reach: 12, gain: 1), haze: 1)
    static let darkInks = [GlyphInks.Stop(elevation: 0, side: .both, colours: [RGB(r: 8, g: 8, b: 8), white])]

    /// A theme at `d` whose one emitter lies at density 1's cell (60, 50) of an 80 × 200 canvas, with the glow or
    /// without it.
    static func lit(_ thing: Lit, at d: Double, glow: GlyphGlow?) -> GlyphTheme {
        let entry: GlyphEntry
        switch thing {
        case .light:
            // Two of density 1's cells a side: 2d of density d's.
            let n = Int(2 * d), c = Int(60 * d), r = Int(50 * d)
            let laid = (0..<n).flatMap { y in
                (0..<n).map { x in
                    Laid(column: c + x, row: r + y) {
                        .light(column: $0, row: $1, ink: 1, strength: 255, lays: false, feeds: .near)
                    }
                }
            }
            entry = layer("lamp", frames: [laid], columns: Int(80 * d), rows: Int(200 * d))
        case .cloudPoint:
            // The camera lands the world's origin on (180, 150) pt, a corner of a cell in density 1, 1.5 and 2 alike,
            // so its light falls on the cells around it the same way in each; the point is an eighth of a point
            // across, so only its light shows.
            let camera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [180, 150])
            entry = Cloud.cloud(
                [Cloud.point(0, 0, 0, size: 0.125)], fog: Cloud.clear, camera: camera, emitters: 1,
                emit: GlyphEmit(strength: 1, reach: .near))
        case .grain:
            let field = GlyphParticles(
                count: 1, area: .init(column: 60, row: 50, columns: 2, rows: 2), velocity: [0, 0], spread: 0,
                life: 1000, mark: .dot, size: 63, ink: 1, over: false,
                free: .init(size: 0, glow: GlyphEmit(strength: 1, reach: .near)))
            entry = .field(name: "grain", .particles(field), when: [], follows: [])
        }
        return theme(80, 200, at: d, stack: [entry], glow: glow, stops: darkInks)
    }

    /// The glow in `image` over `bare`: its brightest pixel's level and place, and how far right of it, in pixels, its
    /// level is still over 6.
    static func spread(_ image: RGBAImage, over bare: RGBAImage) -> (peak: Int, reach: Int) {
        var peak = (level: 0, x: 0, y: 0)
        for y in 0..<image.height {
            for x in (image.width / 2)..<image.width {
                let l = level(image, x, y) - level(bare, x, y)
                if l > peak.level { peak = (l, x, y) }
            }
        }
        var reach = 0
        while peak.x + reach + 1 < image.width,
            level(image, peak.x + reach + 1, peak.y) - level(bare, peak.x + reach + 1, peak.y) > 6
        {
            reach += 1
        }
        return (peak.level, reach)
    }

    @Test(arguments: Lit.allCases, [1.5, 2.0])
    func aLightReachesAsFarAndIsAsBrightInEveryDensity(_ thing: Lit, _ d: Double) throws {
        let lit = try drawnTwice(at: d) { Self.lit(thing, at: $0, glow: Self.glow) }
        let bare = try drawnTwice(at: d) { Self.lit(thing, at: $0, glow: nil) }
        let one = Self.spread(lit.one, over: bare.one), dense = Self.spread(lit.dense, over: bare.dense)
        #expect(one.peak > 30, "\(thing): the glow's peak in density 1 is \(one.peak)")
        #expect(
            abs(Double(dense.peak) - Double(one.peak)) <= 0.1 * Double(one.peak),
            "\(thing) in density \(d): its peak \(dense.peak), \(one.peak) in density 1")
        // In screen points over d against density 1's, within one of density 1's cells: 3 pt.
        let p = Double(lit.pixels)
        let reachOne = Double(one.reach) / p, reachDense = Double(dense.reach) / p / d
        #expect(
            abs(reachDense - reachOne) <= 3,
            "\(thing) in density \(d): it reaches \(reachDense) pt, \(reachOne) pt in density 1")
    }

    @Test func twoViewsOfDifferentGridsEachBlurWithTheirOwnKernel() throws {
        let theme = Self.lit(.light, at: 2, glow: Self.glow)
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let small = Scene.frame(960, 600, textRight: 720, view: 1)
        let double = Scene.frame(1920, 1200, textRight: 1440, view: 2)
        for (i, frame) in [small, double, small].enumerated() {
            let drawn = try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
            let alone = try OffscreenRender.render(
                glyphs: GlyphScene(theme: theme, world: { WorldInputs() }), frame: frame, scale: 2, renderer: renderer)
            #expect(drawn == alone, "frame \(i), view \(frame.view)")
        }
    }

    // MARK: A theme no file could hold

    enum Hostile: CaseIterable {
        case densityNaN, densityZero, density40, cellZero, noDensities, tileCountsPastTheCells, aTileTheCanvasLacks
    }

    @Test(arguments: Hostile.allCases)
    func aThemeNoFileCouldHoldIsDrawnAtItsBounds(_ hostile: Hostile) throws {
        // An 80 × 300 canvas at 2: four tiles. A still in every tile, a loop of eight cells in tile 0.
        let columns = 160, rows = 600
        let still = (0..<4).map { t -> Laid in
            let origin = GlyphTiles.origin(t, across: 2)
            return Self.fill(origin.column + 3, origin.row + 3)
        }
        let loopCells = (0..<8).map { Self.fill(10 + $0, 10) }
        var theme = Self.theme(80, 300, at: 2, stack: [
            Self.layer("still", frames: [still], columns: columns, rows: rows),
            Self.layer("loop", kind: .loop, frames: [loopCells], columns: columns, rows: rows),
        ])
        func loop(_ change: (inout GlyphFrame) -> Void) {
            guard case .layer(var layer) = theme.stack[1] else { return }
            change(&layer.frames[0])
            theme.stack[1] = .layer(layer)
        }
        switch hostile {
        case .densityNaN: theme.density = .nan
        case .densityZero: theme.density = 0
        case .density40: theme.density = 40
        case .cellZero: theme.canvas.cell = GlyphCellSize(width: 0, height: 0)
        case .noDensities: theme.canvas.densities = []
        case .tileCountsPastTheCells:
            loop {
                $0.tiles = [.init(shades: 3, puts: 50), .init(shades: 0, puts: 40), .init(shades: 2, puts: 0), .init(shades: 0, puts: 9)]
                $0.shades = 5
                $0.puts = 99
            }
        case .aTileTheCanvasLacks:
            loop {
                $0.tiles = [.init(shades: 0, puts: 4), .init(shades: 0, puts: 0), .init(shades: 0, puts: 0), .init(shades: 0, puts: 0), .init(shades: 0, puts: 30)]
                $0.puts = 34
            }
        }
        let held = theme.layers.reduce(0) { $0 + $1.cells.count / GlyphCell.bytes }
        for d in [1.0, 2.0] {
            let scene = GlyphScene(theme: theme, world: { WorldInputs() })
            _ = try OffscreenRender.render(glyphs: scene, frame: Self.frame(d), scale: 2, renderer: renderer)
            let stats = try #require(scene.stats(view: 1), "\(hostile): no frame drawn")
            #expect(stats.cellsDrawn <= held, "\(hostile): \(stats.cellsDrawn) cells drawn of the \(held) held")
            #expect(stats.cellsDrawn > 0, "\(hostile): nothing drawn")
        }
    }

    // MARK: The scene chooses its density

    /// The densities the motif's file lists.
    static let listed = [1.0, 1.5, 2.0]

    /// A block of `side` × `side` of density 1's cells at density 1's (column, row), laid in density `d`.
    static func block(_ column: Int, _ row: Int, side: Int = 2, ink: Int = 1, at d: Double) -> [Laid] {
        let n = Int(Double(side) * d), c = Int(Double(column) * d), r = Int(Double(row) * d)
        return (0..<n).flatMap { y in (0..<n).map { x in Self.fill(c + x, r + y, ink: ink) } }
    }

    /// An 80 × 200 canvas listing 1, 1.5 and 2, at `d`: a still of blocks at its corners and middle, a loop of eight
    /// frames walking a block across, a still for a question that enters a clip of twenty frames, and one for urgency,
    /// so that a file holds it.
    static func motif(_ d: Double) -> GlyphTheme {
        let columns = Int(80 * d), rows = Int(200 * d)
        let ground = [(0, 0), (76, 0), (0, 196), (76, 196), (38, 98)].flatMap { block($0.0, $0.1, side: 4, at: d) }
        func shown(_ entry: GlyphEntry, when: String, enter: String? = nil) -> GlyphEntry {
            guard case .layer(var layer) = entry else { return entry }
            layer.when = [when]
            layer.enter = enter
            return .layer(layer)
        }
        let question = shown(
            layer("q", frames: [block(70, 10, ink: 3, at: d)], columns: columns, rows: rows), when: "asking",
            enter: "opens")
        let alarm = shown(layer("alarm", frames: [block(74, 10, ink: 1, at: d)], columns: columns, rows: rows), when: "urgent")
        var theme = Scene.theme(
            canvas: GlyphCanvas(columns: 80, rows: 200, anchor: .top, densities: listed), stops: inks,
            stack: [
                layer("ground", frames: [ground], columns: columns, rows: rows),
                layer("walk", kind: .loop, frames: (0..<8).map { block(20 + 4 * $0, 30, ink: 2, at: d) },
                      columns: columns, rows: rows),
                question,
                alarm,
                layer("opens", kind: .clip, frames: (0..<20).map { block(10 + 3 * $0, 60, ink: 4, at: d) },
                      columns: columns, rows: rows),
            ])
        theme.density = d
        return theme
    }

    /// A reader of `make`'s densities that a test can hold back and let go, and that throws for `fails`; it keeps
    /// every density it was asked for.
    final class Reader: @unchecked Sendable {
        private let lock = NSLock()
        private let gate = DispatchSemaphore(value: 0)
        private var heldBack = false, waiting = 0, asked: [Double] = []
        let fails: Set<Double>
        let make: @Sendable (Double) -> GlyphTheme

        init(fails: Set<Double> = [], make: @escaping @Sendable (Double) -> GlyphTheme = GlyphDensityTests.motif) {
            self.fails = fails
            self.make = make
        }

        var calls: [Double] { lock.withLock { asked } }

        func holdBack() { lock.withLock { heldBack = true } }

        func letGo() {
            let waiters = lock.withLock {
                heldBack = false
                defer { waiting = 0 }
                return waiting
            }
            for _ in 0..<waiters { gate.signal() }
        }

        func read(_ density: Double) throws -> GlyphTheme {
            let wait = lock.withLock {
                asked.append(density)
                if heldBack { waiting += 1 }
                return heldBack
            }
            if wait { gate.wait() }
            if fails.contains(density) { throw GlyphFileError("layer walk names ink 9, which the theme lacks") }
            return make(density)
        }
    }

    /// A scene given `reader`'s density `given`, reading the others through it.
    static func scene(given: Double = 1, reader: Reader?) -> GlyphScene {
        let make = reader?.make ?? motif
        return GlyphScene(
            theme: make(given), world: { WorldInputs() }, denser: reader.map { reader in { try reader.read($0) } })
    }

    func draw(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
    }

    /// Waits for the reads begun, and draws a frame, whose top takes what they made.
    func settle(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        scene.densities.settle()
        return try draw(scene, frame)
    }

    /// The frame a scene given density `d` alone draws, without a reader.
    func alone(_ d: Double, _ frame: SceneFrame, make: (Double) -> GlyphTheme = GlyphDensityTests.motif) throws
        -> RGBAImage
    {
        try draw(GlyphScene(theme: make(d), world: { WorldInputs() }), frame)
    }

    @Test(arguments: [0.8, 1.0, 1.4, 1.5, 2.2])
    func theSceneShowsTheDensestDensityNotOverItsScale(_ desired: Double) throws {
        let scene = Self.scene(reader: Reader())
        let frame = Self.frame(desired)
        _ = try draw(scene, frame)
        let image = try settle(scene, frame)
        let named = GlyphFit.density(desired: desired, of: Self.listed)
        #expect(scene.stats(view: 1)?.density == named, "at \(desired)")
        #expect(image == (try alone(named, frame)), "at \(desired): not the frame of a scene given \(named)")
    }

    @Test func theOldDensityIsDrawnUntilTheNewOneIsRead() throws {
        let reader = Reader()
        reader.holdBack()
        let scene = Self.scene(reader: reader)
        let large = Self.frame(1.5)
        _ = try draw(scene, large)
        let waiting = try draw(scene, Self.frame(1.5, tick: 1))
        #expect(scene.stats(view: 1)?.density == 1)
        #expect(waiting == (try alone(1, Self.frame(1.5, tick: 1))), "density 1 magnified while 1.5 is read")
        #expect(scene.state(view: 1)?.contains("reading 1.5") == true)
        reader.letGo()
        let landed = try settle(scene, Self.frame(1.5, tick: 2))
        #expect(scene.stats(view: 1)?.density == 1.5)
        #expect(landed == (try alone(1.5, Self.frame(1.5, tick: 2))), "the next frame is density 1.5's")
    }

    @Test func aLoopStandsOnTheSameFrameAfterASwitch() throws {
        let reader = Reader()
        reader.holdBack()
        let scene = Self.scene(reader: reader)
        let always = GlyphScene(theme: Self.motif(1.5), world: { WorldInputs() })
        // The question comes at tick 90, and its clip begins before the switch at tick 99.
        func frame(_ tick: Int) -> SceneFrame {
            Scene.frame(
                1440, 900, textRight: 1080, tick: tick, signals: tick >= 90 ? Scene.asking : SceneSignals())
        }
        for tick in 85...98 {
            _ = try draw(scene, frame(tick))
            _ = try draw(always, frame(tick))
        }
        #expect(scene.playing(view: 1) == ["opens"], "the clip begun before the switch")
        reader.letGo()
        scene.densities.settle()
        _ = try draw(scene, frame(99))
        _ = try draw(always, frame(99))
        #expect(scene.stats(view: 1)?.density == 1.5, "switched at tick 99")
        let after = try draw(scene, frame(100))
        #expect(after == (try draw(always, frame(100))), "tick 100 after the switch")
        #expect(scene.playing(view: 1) == always.playing(view: 1))
    }

    @Test func aDensityIsReadOnceHoweverManyFramesAskForIt() throws {
        let reader = Reader()
        reader.holdBack()
        let scene = Self.scene(reader: reader)
        for tick in 0..<30 { _ = try draw(scene, Self.frame(1.5, tick: tick)) }
        // Every read begun while it was held back is let through.
        reader.letGo()
        scene.densities.settle()
        #expect(reader.calls == [1.5])
    }

    @Test func aDensityThatCannotBeReadIsGivenUpOnce() throws {
        let reader = Reader(fails: [1.5])
        let scene = Self.scene(reader: reader)
        for tick in 0..<60 { _ = try settle(scene, Self.frame(1.5, tick: tick)) }
        #expect(reader.calls == [1.5])
        #expect(scene.stats(view: 1)?.density == 1)
        let state = try #require(scene.state(view: 1))
        #expect(state.contains("density 1") && !state.contains { $0.hasPrefix("reading") }, "\(state)")
    }

    @Test func twoViewsAtDifferentScalesEachDrawTheirOwnDensity() throws {
        let scene = Self.scene(reader: Reader())
        let small = Self.frame(1, view: 1), larger = Self.frame(1.5, view: 2)
        _ = try draw(scene, small)
        _ = try draw(scene, larger)
        scene.densities.settle()
        for tick in 1...2 {
            let one = Self.frame(1, tick: tick, view: 1), two = Self.frame(1.5, tick: tick, view: 2)
            #expect(try draw(scene, one) == (try alone(1, one)), "view 1 at tick \(tick)")
            #expect(scene.stats(view: 1)?.density == 1)
            #expect(try draw(scene, two) == (try alone(1.5, two)), "view 2 at tick \(tick)")
            #expect(scene.stats(view: 2)?.density == 1.5)
        }
    }

    @Test func aDensityNobodyDrawsIsLetGo() throws {
        let scene = Self.scene(reader: Reader())
        _ = try draw(scene, Self.frame(1.5))
        _ = try settle(scene, Self.frame(1.5, tick: 1))
        #expect(scene.stats(view: 1)?.density == 1.5)
        _ = try draw(scene, Self.frame(1, tick: 2))
        _ = try settle(scene, Self.frame(1, tick: 3))
        #expect(Array(scene.densities.loaded.keys) == [1], "the densities held: \(scene.densities.loaded.keys)")
    }

    @Test func aViewClosedWhileItsDensityIsReadLeavesNothingBehind() throws {
        let reader = Reader()
        reader.holdBack()
        let scene = Self.scene(reader: reader)
        _ = try draw(scene, Self.frame(1.5, view: 1))
        scene.viewClosed(1)
        reader.letGo()
        _ = try settle(scene, Self.frame(1, view: 2))
        #expect(reader.calls == [1.5])
        #expect(Array(scene.densities.loaded.keys) == [1], "the densities held: \(scene.densities.loaded.keys)")
    }

    enum OnlyDense: CaseIterable {
        case lens, light
    }

    @Test(arguments: OnlyDense.allCases)
    func aDensityWithAMarkTheFirstDoesNotHaveIsDrawn(_ only: OnlyDense) throws {
        // Density 1 holds a red block; the 1.5 also a lens, or a light that lays and feeds the glow.
        @Sendable func make(_ d: Double) -> GlyphTheme {
            let columns = Int(80 * d), rows = Int(200 * d)
            var cells = Self.block(60, 20, at: d)
            if d > 1 {
                switch only {
                case .lens:
                    cells.append(Laid(column: 90, row: 75) {
                        .put(column: $0, row: $1, mark: .lens, size: 63, ink: 2, through: 0, ground: 0)
                    })
                case .light:
                    cells.append(Laid(column: 90, row: 75) {
                        .light(column: $0, row: $1, ink: 4, strength: 255, lays: true, feeds: .near)
                    })
                }
            }
            var theme = Scene.theme(
                canvas: GlyphCanvas(columns: 80, rows: 200, anchor: .top, densities: [1, 1.5]), stops: Self.inks,
                stack: [Self.layer("marks", frames: [cells], columns: columns, rows: rows)])
            theme.glow = only == .light ? Self.glow : nil
            theme.density = d
            return theme
        }
        let scene = Self.scene(reader: Reader(make: make))
        let frame = Self.frame(1.5)
        _ = try draw(scene, frame)
        let image = try settle(scene, frame)
        #expect(scene.stats(view: 1)?.density == 1.5)
        #expect(image == (try alone(1.5, frame, make: make)), "\(only): not as a scene given the 1.5 draws it")
    }

    /// What the scene's redraw was called with: how often, and whether each call was on the main thread.
    final class Redraws: @unchecked Sendable {
        private let lock = NSLock()
        private var calls: [Bool] = []
        func called() { lock.withLock { calls.append(Thread.isMainThread) } }
        var onMain: [Bool] { lock.withLock { calls } }
    }

    @Test func aStillSceneIsDrawnAgainWhenItsDensityLands() async throws {
        let reader = Reader()
        reader.holdBack()
        let scene = Self.scene(reader: reader)
        let redraws = Redraws()
        scene.whenChanged { redraws.called() }
        _ = try draw(scene, Self.frame(1.5))
        let still = Scene.frame(1440, 900, textRight: 1080, tick: 1, still: true)
        let before = scene.revision(layer: 0, frame: still)
        #expect(scene.revision(layer: 0, frame: still) == before, "nothing has changed yet")
        reader.letGo()
        scene.densities.settle()
        // The read's nudge was sent to the main queue before the read's block ended: anything sent there after it
        // runs after it.
        await MainActor.run {}
        #expect(redraws.onMain == [true], "the windows asked to draw again once, on the main thread, with no frame drawn")
        #expect(scene.revision(layer: 0, frame: still) != before)
    }

    @Test func aSceneWithoutAReaderDrawsWhatItWasGivenAtEveryScale() throws {
        let scene = GlyphScene(theme: Self.motif(1.5), world: { WorldInputs() })
        _ = try draw(scene, Self.frame(1))
        let stats = try #require(scene.stats(view: 1))
        #expect(stats.density == 1.5)
        #expect(stats.scale == GlyphFit(desired: 1, density: 1.5, pixelsPerPoint: 2).scale)
        #expect(scene.densities.reading.isEmpty && Array(scene.densities.loaded.keys) == [1.5], "nothing asked for")
    }

    @Test func aLaunchedFileReadsItsDenserDensitiesFromItsBytes() throws {
        let bench = try GlyphLaunchTests.Bench(
            try GlyphFile.write(Self.motif(1), denser: [Self.motif(1.5), Self.motif(2)]))
        defer { bench.cleanUp() }
        let launch = SceneFile.launch(
            environment: ["COZYDEV_THEME": bench.file.path, "COZYDEV_DEV": "1"], resources: nil,
            catalog: ThemeCatalog(folder: nil), chosen: nil, own: nil, preview: nil, waitsForDoc: false,
            make: { DocScene(doc: $0, world: { WorldInputs() }) },
            makeGlyphs: { GlyphScene(theme: $0, world: { WorldInputs() }, denser: $1) }, log: { _ in })
        let scene = try #require(launch.content as? GlyphScene)
        #expect(scene.density == 1, "the launch reads density 1")
        let frame = Self.frame(2)
        _ = try draw(scene, frame)
        let image = try settle(scene, frame)
        #expect(scene.stats(view: 1)?.density == 2)
        #expect(image == (try alone(2, frame)))
    }
}
