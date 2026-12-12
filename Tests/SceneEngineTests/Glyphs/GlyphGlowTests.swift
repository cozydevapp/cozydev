import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph theme's glow, drawn as the app draws it at 2 px/pt, 6 × 6 pixels a cell: a light that feeds it warms the
/// cells around it and leaves their marks standing, the wide reach goes further than the near one, haze lights the
/// empty ground, the fade takes the glow with the cells, the water's sparks never feed it, and a frame in which nothing
/// feeds it pays nothing. The themes are a canvas anchored top at the window's right edge, so a canvas of `n` columns
/// has cell (c, r)'s top-left pixel at (1920 − 6 (n − c), 6 r) in a 960 pt window.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphGlowTests {
    typealias Scene = GlyphSceneTests

    /// Ink 0 a dark ground, then grey, white and red.
    static let dark = RGB(r: 16, g: 20, b: 24), grey = RGB(r: 128, g: 128, b: 128)
    static let white = RGB(r: 255, g: 255, b: 255), red = RGB(r: 255, g: 0, b: 0)
    static let inks = [GlyphInks.Stop(elevation: 0, side: .both, colours: [dark, grey, white, red])]

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(
        _ scene: GlyphScene, width: Int = 960, height: Int = 600, textRight: Double = 720, still: Bool = false,
        signals: SceneSignals = SceneSignals()
    ) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: scene,
            frame: Scene.frame(width, height, textRight: textRight, still: still, signals: signals), scale: 2,
            renderer: renderer)
    }

    func render(_ theme: GlyphTheme, textRight: Double = 720) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), textRight: textRight)
    }

    // MARK: Themes

    /// A grey dot of half a cell's size, its ground none of its ink, so the ground around it is dark.
    static func dot(_ column: Int, _ row: Int, ink: Int = 1, emits: Bool = false) -> GlyphCell {
        .put(column: column, row: row, mark: .dot, size: 40, ink: ink, through: 0, ground: 0, emits: emits)
    }

    /// Grey dots in every cell of rows `rows` but those of `skipping`.
    static func dots(columns: Int, rows: Range<Int>, skipping: Set<Int> = []) -> GlyphEntry {
        Scene.still("dots", rows.flatMap { r in (0..<columns).filter { !skipping.contains($0) }.map { dot($0, r) } })
    }

    /// A layer holding one white light at full strength that feeds `reach` and does not lay.
    static func lamp(_ column: Int, _ row: Int, reach: GlyphReach = .near, when: [String] = []) -> GlyphEntry {
        let light = GlyphCell.light(column: column, row: row, ink: 2, strength: 255, lays: false, feeds: reach)
        return .layer(GlyphLayer(
            name: "lamp", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 1, puts: 0)],
            cells: Scene.cells([light]), when: when))
    }

    static func glow(near: Double? = 12, wide: Double? = nil, gain: Double = 8, haze: Double = 0) -> GlyphGlow {
        GlyphGlow(
            near: near.map { .init(reach: $0, gain: gain) }, wide: wide.map { .init(reach: $0, gain: gain) }, haze: haze)
    }

    static func theme(columns: Int = 40, rows: Int = 30, stack: [GlyphEntry], glow: GlyphGlow?) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: GlyphCanvas(columns: columns, rows: rows, anchor: .top), stops: inks, stack: stack)
        theme.glow = glow
        return theme
    }

    /// The field of dots over the 40 × 30 canvas's rows 10 to 20, with the lamp at (20, 15).
    static func field(glow: GlyphGlow?, reach: GlyphReach = .near, skipping: Set<Int> = []) -> GlyphTheme {
        theme(stack: [dots(columns: 40, rows: 10..<21, skipping: skipping), lamp(20, 15, reach: reach)], glow: glow)
    }

    // MARK: Pixels

    /// Cell (c, r)'s top-left pixel in a 960 pt window, of a canvas `columns` wide.
    static func at(_ column: Int, _ row: Int, columns: Int = 40, width: Int = 1920) -> (x: Int, y: Int) {
        (width - 6 * (columns - column), 6 * row)
    }

    static func centre(_ image: RGBAImage, _ column: Int, _ row: Int, columns: Int = 40, width: Int = 1920) -> RGB {
        let p = at(column, row, columns: columns, width: width)
        return Scene.middle(image, cellAt: p.x, p.y)
    }

    static func brightness(_ c: RGB) -> Int { Int(c.r) + Int(c.g) + Int(c.b) }

    /// Every pixel of the cells in `columns` × `rows`, in order.
    static func pixels(_ image: RGBAImage, columns: Range<Int>, rows: Range<Int>, canvas: Int = 40) -> [RGB] {
        rows.flatMap { r in
            columns.flatMap { c -> [RGB] in
                let p = at(c, r, columns: canvas)
                return (0..<36).map { Scene.pixel(image, p.x + $0 % 6, p.y + $0 / 6) }
            }
        }
    }

    // MARK: Tests

    @Test func aLightWarmsTheCellsAroundItAndTheirMarksStand() throws {
        let bare = try render(Self.field(glow: nil))
        let lit = try render(Self.field(glow: Self.glow()))
        let near = Self.centre(lit, 23, 15), far = Self.centre(lit, 34, 15)
        #expect(Self.brightness(near) > Self.brightness(Self.centre(bare, 23, 15)))
        #expect(Self.brightness(near) > Self.brightness(far))
        let corner = Scene.pixel(lit, Self.at(23, 15).x, Self.at(23, 15).y)
        #expect(Self.brightness(near) > Self.brightness(corner))
    }

    @Test func aWideReachGoesFurtherThanANearOne() throws {
        let bare = Self.brightness(Self.centre(try render(Self.field(glow: nil)), 32, 15))
        let wide = try render(Self.field(glow: Self.glow(near: nil, wide: 60, gain: 16), reach: .wide))
        let near = try render(Self.field(glow: Self.glow(near: 12, gain: 16)))
        #expect(Self.brightness(Self.centre(wide, 32, 15)) > bare)
        #expect(Self.brightness(Self.centre(near, 32, 15)) == bare)
    }

    @Test func withHazeTheEmptyGroundAroundALightIsLit() throws {
        // Column 22 holds no dots, so its cells are the dark ground.
        let clear = try render(Self.field(glow: Self.glow(haze: 0), skipping: [22]))
        let hazy = try render(Self.field(glow: Self.glow(haze: 0.5), skipping: [22]))
        #expect(Self.brightness(Self.centre(hazy, 22, 15)) > Self.brightness(Self.centre(clear, 22, 15)))
    }

    @Test func theGlowFadesTowardTheTextWithTheCells() throws {
        // At scale 2, where a canvas can reach past the fade: in a 1 920 × 1 200 window with the text's edge at
        // 1 408 pt a 128-column canvas of 6 pt cells reaches from 1 152 pt and the fade runs from 1 248 to 1 408 pt,
        // so column 16 (1 248 pt) is taken whole, column 29 (1 326 pt) about halfway, column 43 (1 410 pt) not at all.
        func scene(_ lamp: GlyphEntry, glow: GlyphGlow?) throws -> RGBAImage {
            try render(
                GlyphScene(
                    theme: Self.theme(columns: 128, stack: [Self.dots(columns: 128, rows: 10..<21), lamp], glow: glow),
                    world: { WorldInputs() }),
                width: 1920, height: 1200, textRight: 1408)
        }
        // A cell's 12 × 12 pixels, its top-left at 1 152 pt + 6 pt a column.
        func cell(_ image: RGBAImage, _ column: Int, _ row: Int) -> [RGB] {
            (0..<144).map { Scene.pixel(image, 2304 + 12 * column + $0 % 12, 12 * row + $0 / 12) }
        }
        func centre(_ image: RGBAImage, _ column: Int, _ row: Int) -> RGB {
            Scene.pixel(image, 2304 + 12 * column + 6, 12 * row + 6)
        }
        // Column 16 is the grid's first; the left half of its pixels shows its own ink and ground alone, the right
        // half its ground smoothed into column 17's, which the fade has barely begun to let through.
        let edge = try scene(Self.lamp(18, 15), glow: Self.glow())
        let taken = (13..<18).flatMap { cell(edge, 16, $0).enumerated().filter { $0.offset % 12 < 6 } }
        #expect(taken.allSatisfy { $0.element == Self.dark })
        #expect(Self.brightness(centre(edge, 19, 15)) > Self.brightness(Self.dark))

        // A light on the wide reach at column 36, seven columns from each.
        let bare = try scene(Self.lamp(36, 15, reach: .wide), glow: nil)
        let lit = try scene(Self.lamp(36, 15, reach: .wide), glow: Self.glow(near: nil, wide: 60, gain: 16))
        func gain(_ column: Int) -> Int {
            Self.brightness(centre(lit, column, 15)) - Self.brightness(centre(bare, column, 15))
        }
        #expect(gain(29) < gain(43))
    }

    @Test func theWatersSparksDoNotFeedTheGlow() throws {
        func image(spark: Double) throws -> RGBAImage {
            // One wave whose slope faces the water's light, so half its cells are bright enough to spark, eight cells
            // long; the water grey and its glint white.
            let k = 2 * Double.pi / 0.1
            let waves = GlyphWaves(
                waves: [.init(kx: -0.6 * k, ky: -0.8 * k, speed: 0, slope: 2, phase: 0)], caustic: [0, 0, 0, 0],
                live: 0, shallow: 1, middle: 1, deep: 0, glint: 2, spark: spark, dashBelow: 0.24)
            // Dots on every other cell of rows 10 to 20, so water lies beside every dot.
            let dots = (10..<21).flatMap { r in (0..<40).filter { ($0 + r) % 2 == 0 }.map { Self.dot($0, r) } }
            let theme = Self.theme(
                stack: [
                    .field(name: "water", .waves(waves), when: [], follows: []), Scene.still("dots", dots),
                    Self.lamp(20, 15),
                ],
                glow: Self.glow())
            return try render(theme)
        }
        let calm = try image(spark: 0), sparkling = try image(spark: 1)
        // The two frames differ in the water, so the sparks are there to leak.
        #expect(Self.pixels(calm, columns: 0..<40, rows: 0..<10) != Self.pixels(sparkling, columns: 0..<40, rows: 0..<10))
        for r in 10..<21 {
            for c in 0..<40 where (c + r) % 2 == 0 {
                #expect(
                    Self.pixels(calm, columns: c..<(c + 1), rows: r..<(r + 1))
                        == Self.pixels(sparkling, columns: c..<(c + 1), rows: r..<(r + 1)),
                    "the dot at (\(c), \(r))")
            }
        }
    }

    @Test func aGlowWithNothingFeedingItCostsNoPass() throws {
        func theme(_ glow: GlyphGlow?) -> GlyphTheme {
            Self.theme(
                stack: [Self.dots(columns: 40, rows: 10..<21), Self.lamp(20, 15, when: ["asking"])], glow: glow)
        }
        let scene = GlyphScene(theme: theme(Self.glow()), world: { WorldInputs() })
        let image = try render(scene)
        #expect(scene.stats(view: 1)?.glowPasses == 0)
        #expect(scene.stats(view: 1)?.lightTextures == false)
        #expect(image.pixels == (try render(GlyphScene(theme: theme(nil), world: { WorldInputs() }))).pixels)
        _ = try render(scene, signals: Scene.asking)
        #expect((scene.stats(view: 1)?.glowPasses ?? 0) > 0)
    }

    @Test func aThemeWithoutAGlowMakesNoLightTexture() throws {
        let scene = GlyphScene(theme: Scene.flat(), world: { WorldInputs() })
        _ = try render(scene)
        _ = try render(scene)
        #expect(scene.stats(view: 1)?.lightTextures == false)
        #expect(scene.stats(view: 1)?.glowPasses == 0)
    }

    @Test func aResizedWindowKeepsItsGlow() throws {
        let bare = GlyphScene(theme: Self.field(glow: nil), world: { WorldInputs() })
        let scene = GlyphScene(theme: Self.field(glow: Self.glow()), world: { WorldInputs() })
        _ = try render(scene)
        let small = try render(scene, width: 700, height: 600, textRight: 460)
        let unlit = try render(bare, width: 700, height: 600, textRight: 460)
        #expect(
            Self.brightness(Self.centre(small, 22, 15, width: 1400))
                > Self.brightness(Self.centre(unlit, 22, 15, width: 1400)))
    }

    @Test func aStripThatGrowsKeepsItsGlow() throws {
        // At the same size the text's edge moves from 720 pt to 500 pt while the glow shows, so the grid gains columns
        // and the canvas lies further into it; the dot beside the light is still lit.
        let bare = GlyphScene(theme: Self.field(glow: nil), world: { WorldInputs() })
        let scene = GlyphScene(theme: Self.field(glow: Self.glow()), world: { WorldInputs() })
        _ = try render(scene, textRight: 720)
        #expect((scene.stats(view: 1)?.glowPasses ?? 0) > 0)
        let grown = try render(scene, textRight: 500)
        let unlit = try render(bare, textRight: 500)
        #expect(Self.brightness(Self.centre(grown, 22, 15)) > Self.brightness(Self.centre(unlit, 22, 15)))
    }

    @Test func aGlowingFramesPassesAreAllTimedWithTheScene() throws {
        // A GPU that cannot sample at stage boundaries has no timer, and nothing here to time.
        let scene = GlyphScene(theme: Self.field(glow: Self.glow(near: 12, wide: 60)), world: { WorldInputs() })
        guard let timer = LayerTimer(device: renderer.device, content: scene, stages: true) else { return }
        let timing = try #require(timer.begin())
        _ = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720), scale: 2, renderer: renderer, timing: timing)
        let passes = timer.finishPasses(timing)
        let glow = try #require(scene.stats(view: 1)?.glowPasses)
        #expect(glow > 0)
        // The scene's layer: the cells' pass and every pass of the glow, each with a time.
        let layer = passes.filter { $0.layer == 0 }
        #expect(layer.count == 1 + glow)
        #expect(layer.allSatisfy { $0.spanMs != nil })
        #expect(passes.contains { $0.layer == -1 })
    }

    @Test func aStillFrameShowsItsGlow() throws {
        let bare = try render(GlyphScene(theme: Self.field(glow: nil), world: { WorldInputs() }), still: true)
        let lit = try render(GlyphScene(theme: Self.field(glow: Self.glow()), world: { WorldInputs() }), still: true)
        #expect(Self.brightness(Self.centre(lit, 22, 15)) > Self.brightness(Self.centre(bare, 22, 15)))
    }

    @Test func anEmittingPutLightsItsNeighboursWithItsOwnInk() throws {
        func theme(_ glow: GlyphGlow?) -> GlyphTheme {
            let ember = GlyphEntry.layer(GlyphLayer(
                name: "ember", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)],
                cells: Scene.cells([Self.dot(20, 15, ink: 3, emits: true)]),
                emit: GlyphEmit(strength: 2, reach: .near)))
            return Self.theme(stack: [Self.dots(columns: 40, rows: 10..<21), ember], glow: glow)
        }
        let bare = Self.centre(try render(theme(nil)), 21, 15)
        let lit = Self.centre(try render(theme(Self.glow(gain: 2))), 21, 15)
        #expect(Int(lit.r) - Int(bare.r) > Int(lit.b) - Int(bare.b))
    }

    @Test func aGlowOfAReachThatIsNotANumberDrawsWithoutTrapping() throws {
        let image = try render(Self.field(glow: Self.glow(near: .nan, gain: .nan)))
        #expect(image.width == 1920)
    }
}
