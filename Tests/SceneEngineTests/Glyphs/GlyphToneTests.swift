import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// Tone drawn as ink a pixel (R3, R4, R5, R6, R11): the share of a block's pixels that take the ramp's lighter ink is
/// its tone, a smooth surface blends, a rising tone only lights dots, the threshold's texel is the surface's grain in
/// whole pixels and is fixed to the canvas, the dots drop out toward the text, and a theme without tone pays for none
/// of it; a cell sinks into what lies under it by its coverage, a lift adds tone, loops play in tone, a coarse layer is
/// read soft, and a toned theme that does not fit is drawn without its faults.
///
/// The canvas is 120 × 300 cells of 2 × 2 pt with a tone of 2, anchored top at the window's right edge, so the tone
/// grid over it is 240 × 600 tone cells of 1 pt, a tone cell 2 × 2 pixels at 2 px/pt. A block is 64 × 64 tone cells
/// whose corner lies a multiple of 64 tone cells from the canvas's, so it holds the blue threshold once and Bayer's
/// 64 times. The inks are black, red, green, blue and white.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphToneTests {
    typealias Scene = GlyphSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    static let blue = RGB(r: 0, g: 0, b: 255), white = RGB(r: 255, g: 255, b: 255)
    /// Ink 0 black, 1 red, 2 green, 3 blue, 4 white.
    static let inks = [Scene.black, Scene.red, Scene.green, blue, white]
    static let black = 0, red = 1, greenInk = 2, blueInk = 3, whiteInk = 4

    /// The suites' common canvas, and the fade's: 110 × 150 cells of 4 × 4 pt with a tone of 4, which reaches across
    /// the fade.
    static let canvas = GlyphCanvas(
        columns: 120, rows: 300, anchor: .top, cell: GlyphCellSize(width: 2, height: 2), densities: [1], tone: 2)
    static let fadeCanvas = GlyphCanvas(
        columns: 110, rows: 150, anchor: .top, cell: GlyphCellSize(width: 4, height: 4), densities: [1], tone: 4)

    /// A surface of black and white.
    static func blackAndWhite(
        dither: Double = 1, grain: Double = 1, threshold: GlyphSurface.Threshold = .bayer
    ) -> GlyphSurface {
        GlyphSurface(ramp: [black, whiteInk], dither: dither, grain: grain, threshold: threshold)
    }

    static func toneStill(
        _ name: String, _ list: [GlyphToneCell], when: [String] = [], step: Int = 1, lift: Bool = false
    ) -> GlyphEntry {
        toneLayer(name, kind: .still, frames: [list], when: when, step: step, lift: lift)
    }

    /// A tone layer of `kind` whose frames hold `frames`' cells, one frame after another.
    static func toneLayer(
        _ name: String, kind: GlyphLayer.Kind, frames: [[GlyphToneCell]], when: [String] = [], step: Int = 1,
        lift: Bool = false
    ) -> GlyphEntry {
        var data = Data(), laid: [GlyphFrame] = []
        for list in frames {
            laid.append(GlyphFrame(first: data.count / GlyphToneCell.recordBytes, shades: 0, puts: list.count))
            for cell in list { cell.append(to: &data) }
        }
        return .layer(GlyphLayer(
            name: name, kind: kind, every: 1, frames: laid, cells: data, when: when,
            tone: GlyphToneLayer(step: step, lift: lift)))
    }

    /// The tone cells of a block `side` tone cells a side at tone cell (`column`, `row`) of the canvas.
    static func block(
        tone: Int, surface: Int = 0, column: Int = 128, row: Int = 128, side: Int = 64, rows: Int? = nil,
        coverage: Int = GlyphToneCell.full
    ) -> [GlyphToneCell] {
        (row..<row + (rows ?? side)).flatMap { r in
            (column..<column + side).map { c in
                GlyphToneCell(column: c, row: r, tone: tone, surface: surface, coverage: coverage)
            }
        }
    }

    /// A surface of one ink: a ramp of that ink twice.
    static func plain(_ ink: Int) -> GlyphSurface { GlyphSurface(ramp: [ink, ink]) }

    /// `count` inks, each its own colour, none of them the same as another's.
    static func ownInks(_ count: Int) -> [RGB] {
        (0..<count).map { k in RGB(r: UInt8(k * 4), g: UInt8(255 - k * 4), b: UInt8(k * 37 % 256)) }
    }

    /// A theme of `count` surfaces, surface k a ramp of ink k alone, in `ownInks(count)`.
    static func ownSurfaces(_ stack: [GlyphEntry], count: Int, canvas: GlyphCanvas = canvas) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: canvas, stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: ownInks(count))], stack: stack)
        theme.surfaces = (0..<count).map(plain)
        return theme
    }

    static func theme(_ stack: [GlyphEntry], surfaces: [GlyphSurface], canvas: GlyphCanvas = canvas) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: canvas, stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: inks)], stack: stack)
        theme.surfaces = surfaces
        return theme
    }

    /// `theme` in a window `width` × `height` with the text to `textRight`, at `scale` pixels a point.
    func render(
        _ theme: GlyphTheme, width: Int = 960, height: Int = 600, textRight: Double = 720, scale: Int = 2
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), width: width, height: height,
            textRight: textRight, scale: scale)
    }

    /// `scene`'s frame at `tick`.
    func render(
        _ scene: GlyphScene, tick: Int = 0, width: Int = 960, height: Int = 600, textRight: Double = 720,
        scale: Int = 2
    ) throws -> (image: RGBAImage, stats: GlyphFrameStats) {
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(width, height, textRight: textRight, tick: tick), scale: scale,
            renderer: renderer)
        return (image, try #require(scene.stats(view: 1)))
    }

    // MARK: Pixels

    /// The pixels of a region, row by row from its top-left.
    static func pixels(_ image: RGBAImage, x: Range<Int>, y: Range<Int>) -> [RGB] {
        y.flatMap { yy in x.map { xx in Scene.pixel(image, xx, yy) } }
    }

    /// The pixel region of a block of `side` tone cells at tone cell (`column`, `row`), on a canvas whose left edge is
    /// at pixel `left`, `pixels` a tone cell.
    static func region(
        left: Int, column: Int = 128, row: Int = 128, side: Int = 64, pixels: Int = 2
    ) -> (x: Range<Int>, y: Range<Int>) {
        let x = left + column * pixels, y = row * pixels
        return (x..<x + side * pixels, y..<y + side * pixels)
    }

    static func share(_ list: [RGB], _ test: (RGB) -> Bool) -> Double {
        Double(list.filter(test).count) / Double(max(list.count, 1))
    }

    static func isWhite(_ c: RGB) -> Bool { c == white }
    static func isPure(_ c: RGB) -> Bool { c == white || c == Scene.black }

    /// Whether every `side` × `side` square of the region, aligned to its top-left, is one colour.
    static func squaresAreOneColour(_ image: RGBAImage, x: Range<Int>, y: Range<Int>, side: Int) -> Bool {
        for top in stride(from: y.lowerBound, to: y.upperBound, by: side) {
            for left in stride(from: x.lowerBound, to: x.upperBound, by: side) {
                let first = Scene.pixel(image, left, top)
                for yy in top..<top + side {
                    for xx in left..<left + side where Scene.pixel(image, xx, yy) != first { return false }
                }
            }
        }
        return true
    }

    // MARK: Tests

    @Test(arguments: GlyphSurface.Threshold.allCases)
    func theShareOfLitPixelsFollowsTheTone(_ threshold: GlyphSurface.Threshold) throws {
        // Five blocks down the canvas, one a tone.
        let tones = [0, 64, 128, 191, 255]
        let cells = tones.enumerated().flatMap { k, tone in Self.block(tone: tone, row: 64 * k) }
        let (image, _) = try render(Self.theme(
            [Self.toneStill("tone", cells)], surfaces: [Self.blackAndWhite(threshold: threshold)]))
        for (k, tone) in tones.enumerated() {
            let region = Self.region(left: 1440, row: 64 * k)
            let share = Self.share(Self.pixels(image, x: region.x, y: region.y), Self.isWhite)
            switch tone {
            case 0: #expect(share == 0, "tone 0")
            case 255: #expect(share == 1, "tone 255")
            default: #expect(abs(share - Double(tone) / 255) <= 1.0 / 64, "tone \(tone): \(share)")
            }
        }
    }

    @Test func aSmoothSurfaceHasNoDots() throws {
        let (image, _) = try render(Self.theme(
            [Self.toneStill("tone", Self.block(tone: 128))], surfaces: [Self.blackAndWhite(dither: 0)]))
        let region = Self.region(left: 1440)
        let list = Self.pixels(image, x: region.x, y: region.y)
        #expect(Set(list).count == 1)
        let first = try #require(list.first)
        #expect([first.r, first.g, first.b].allSatisfy { abs(Int($0) - 128) <= 2 }, "\(first)")
    }

    @Test func aRisingToneLightsDotsAndPutsNoneOut() throws {
        let surface = GlyphSurface(ramp: [Self.black, Self.red, Self.whiteInk])
        let ramp = [Scene.black, Scene.red, Self.white]
        let region = Self.region(left: 1440)
        var before: [Int]?
        for tone in [40, 90, 140, 200] {
            let (image, _) = try render(Self.theme(
                [Self.toneStill("tone", Self.block(tone: tone))], surfaces: [surface]))
            let indices = Self.pixels(image, x: region.x, y: region.y).map { ramp.firstIndex(of: $0) ?? -1 }
            #expect(!indices.contains(-1), "tone \(tone) has a pixel of no ink of the ramp")
            if let before {
                let fell = zip(before, indices).filter { $1 < $0 }.count
                #expect(fell == 0, "tone \(tone): \(fell) pixels fell back along the ramp")
            }
            before = indices
        }
        // The ramp was climbed: at the last tone some pixel is white.
        #expect(before?.contains(2) == true)
    }

    @Test func aGrainOfHalfAPointIsOnePixelOnARetinaScreenAndOnePointOnAScreenOfOne() throws {
        let still = Self.toneStill("tone", Self.block(tone: 128))
        let region = Self.region(left: 1440)
        let (whole, _) = try render(Self.theme([still], surfaces: [Self.blackAndWhite(grain: 1)]))
        #expect(Self.squaresAreOneColour(whole, x: region.x, y: region.y, side: 2))
        let (half, _) = try render(Self.theme([still], surfaces: [Self.blackAndWhite(grain: 0.5)]))
        #expect(!Self.squaresAreOneColour(half, x: region.x, y: region.y, side: 2))

        // On a screen of one pixel a point the canvas begins at pixel 720 and a tone cell is one pixel.
        let (one, _) = try render(Self.theme([still], surfaces: [Self.blackAndWhite(grain: 0.5)]), scale: 1)
        let small = Self.region(left: 720, pixels: 1)
        #expect(Self.pixels(one, x: small.x, y: small.y).allSatisfy(Self.isPure))
        // A white pixel whose four neighbours are black: a dot of a single pixel.
        let single = small.y.dropFirst().dropLast().contains { y in
            small.x.dropFirst().dropLast().contains { x in
                Scene.pixel(one, x, y) == Self.white
                    && [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)].allSatisfy {
                        Scene.pixel(one, $0.0, $0.1) == Scene.black
                    }
            }
        }
        #expect(single)
    }

    @Test func theDotsKeepTheirPlacesOnTheCanvasWhenTheWindowGrows() throws {
        let theme = Self.theme(
            [Self.toneStill("tone", Self.block(tone: 100))], surfaces: [Self.blackAndWhite(threshold: .blue)])
        let (narrow, a) = try render(theme, width: 960)
        let (wide, b) = try render(theme, width: 1000)
        #expect(a.scale == b.scale)
        // The canvas's left edge is 240 pt from the window's right edge.
        let left = Self.region(left: 1440), right = Self.region(left: 1520)
        let seen = Self.pixels(narrow, x: left.x, y: left.y)
        #expect(seen.contains(Self.white) && seen.contains(Scene.black))
        #expect(seen == Self.pixels(wide, x: right.x, y: right.y))
    }

    @Test func theDotsThinTowardTheText() throws {
        // The fade's canvas: 440 × 600 pt from 520 pt, so the fade's 160 pt (560 to 720 pt, pixels 1 120 to 1 440)
        // lie on it; its tone cells are 1 pt.
        func render(tone: Int) throws -> RGBAImage {
            let cells = Self.block(tone: tone, column: 0, row: 0, side: 440, rows: 600)
            return try self.render(Self.theme(
                [Self.toneStill("tone", cells)], surfaces: [Self.blackAndWhite()], canvas: Self.fadeCanvas)).image
        }
        let rows = 0..<1200
        func share(_ image: RGBAImage, _ x: Range<Int>) -> Double {
            Self.share(Self.pixels(image, x: x, y: rows), Self.isWhite)
        }
        let full = try render(tone: 255)
        #expect(share(full, 1440..<1600) == 1, "right of the fade")
        #expect(share(full, 1120..<1121) == 0, "at the fade's left end")
        let bands = [1150..<1180, 1265..<1295, 1380..<1410].map { share(full, $0) }
        #expect(bands[0] < bands[1] && bands[1] < bands[2], "\(bands)")

        // R11: where the fade's weight is over a half the dark between the dots has gone first, and the dots stay.
        let half = try render(tone: 128)
        let beyond = share(half, 1440..<1568), within = share(half, 1312..<1440)
        #expect(beyond > 0.4)
        #expect(abs(within - beyond) <= 1.0 / 32, "\(within) against \(beyond)")
    }

    @Test func atAScaleOfOneAndAHalfTheDotsAreWholePixelsAndKeepToTheCanvas() throws {
        let still = Self.toneStill("tone", Self.block(tone: 128))
        // 1 440 × 900 with the text to 1 080: the canvas fills the 360 pt strip, from pixel 2 160, a tone cell 3 pixels.
        let region = Self.region(left: 2160, pixels: 3)
        let (whole, stats) = try render(
            Self.theme([still], surfaces: [Self.blackAndWhite(grain: 1)]), width: 1440, height: 900, textRight: 1080)
        #expect(stats.scale == 1.5)
        #expect(Self.squaresAreOneColour(whole, x: region.x, y: region.y, side: 3))

        let theme = Self.theme([still], surfaces: [Self.blackAndWhite(grain: 0.5, threshold: .blue)])
        let (half, _) = try render(theme, width: 1440, height: 900, textRight: 1080)
        let seen = Self.pixels(half, x: region.x, y: region.y)
        #expect(seen.allSatisfy(Self.isPure))
        #expect(seen.contains(Self.white) && seen.contains(Scene.black))
        let (wider, widerStats) = try render(theme, width: 1480, height: 900, textRight: 1080)
        #expect(widerStats.scale == 1.5)
        let moved = Self.region(left: 2240, pixels: 3)
        #expect(seen == Self.pixels(wider, x: moved.x, y: moved.y))
    }

    @Test func aWindowWithNoStripDrawsNoTone() throws {
        let theme = Self.theme([Self.toneStill("tone", Self.block(tone: 128))], surfaces: [Self.blackAndWhite()])
        let (_, stats) = try render(theme, textRight: 960)
        #expect(stats.tonePasses == 0)
    }

    @Test func aThemeWithoutToneMakesNoToneTextures() throws {
        let (_, plain) = try render(Scene.flat())
        #expect(plain.tonePasses == 0)
        #expect(!plain.toneTextures)

        let (_, toned) = try render(Self.theme(
            [Self.toneStill("tone", Self.block(tone: 128))], surfaces: [Self.blackAndWhite()]))
        #expect(toned.tonePasses == 1)
        #expect(toned.toneTextures)
        #expect(toned.cellsDrawn == 0 && toned.cellDraws == 0)
    }

    // MARK: Sinking in, lifts, loops and a layer's step

    @Test func aCellOfHalfCoverageShowsItselfInHalfItsPixelsAndWhatLayUnderInTheRest() throws {
        let region = Self.region(left: 1440)
        for coverage in [0, 8, 15] {
            let (image, _) = try render(Self.theme(
                [
                    Self.toneStill("under", Self.block(tone: 128, surface: 0)),
                    Self.toneStill("over", Self.block(tone: 128, surface: 1, coverage: coverage)),
                ], surfaces: [Self.plain(Self.red), Self.plain(Self.blueInk)]))
            let list = Self.pixels(image, x: region.x, y: region.y)
            let blue = Self.share(list, { $0 == Self.blue })
            #expect(list.allSatisfy { $0 == Self.blue || $0 == Scene.red }, "coverage \(coverage)")
            switch coverage {
            case 0: #expect(blue == 0)
            case 15: #expect(blue == 1)
            default: #expect(abs(blue - 8.0 / 15) <= 0.05, "\(blue)")
            }
        }
    }

    @Test func aSinkingCellKeepsItsOwnToneAndSoDoesWhatLiesUnder() throws {
        let region = Self.region(left: 1440)
        let (image, _) = try render(Self.theme(
            [
                Self.toneStill("under", Self.block(tone: 128, surface: 0)),
                Self.toneStill("over", Self.block(tone: 128, surface: 1, coverage: 8)),
            ],
            surfaces: [
                GlyphSurface(ramp: [Self.black, Self.red], threshold: .blue),
                Self.blackAndWhite(threshold: .blue),
            ]))
        let list = Self.pixels(image, x: region.x, y: region.y)
        let white = Self.share(list, Self.isWhite), red = Self.share(list, { $0 == Scene.red })
        #expect(abs(white - 8.0 / 15 * 128 / 255) <= 0.05, "white \(white)")
        #expect(abs(red - 7.0 / 15 * 128 / 255) <= 0.05, "red \(red)")
    }

    @Test func aSinkingCellOverASinkingCellShowsTheFullCellUnderBoth() throws {
        let region = Self.region(left: 1440)
        let (image, _) = try render(Self.theme(
            [
                Self.toneStill("red", Self.block(tone: 128, surface: 0)),
                Self.toneStill("green", Self.block(tone: 128, surface: 2, coverage: 8)),
                Self.toneStill("blue", Self.block(tone: 128, surface: 1, coverage: 8)),
            ], surfaces: [Self.plain(Self.red), Self.plain(Self.blueInk), Self.plain(Self.greenInk)]))
        let list = Self.pixels(image, x: region.x, y: region.y)
        #expect(!list.contains(Scene.green))
        let blue = Self.share(list, { $0 == Self.blue })
        #expect(abs(blue - 8.0 / 15) <= 0.05, "\(blue)")
    }

    @Test func aLiftRaisesTheToneOfWhatLiesUnderAndAFullCellLaidOverItTakesNone() throws {
        let still = Self.toneStill("still", Self.block(tone: 64))
        let lift = Self.toneStill("lift", Self.block(tone: 64, side: 32, rows: 64), lift: true)
        let left = Self.region(left: 1440, side: 32), right = Self.region(left: 1440, column: 160, side: 32)
        func shares(_ stack: [GlyphEntry]) throws -> (left: Double, right: Double) {
            let (image, _) = try render(Self.theme(stack, surfaces: [Self.blackAndWhite()]))
            return (
                Self.share(Self.pixels(image, x: left.x, y: left.y), Self.isWhite),
                Self.share(Self.pixels(image, x: right.x, y: right.y), Self.isWhite))
        }
        let lifted = try shares([still, lift])
        #expect(abs(lifted.left - 128.0 / 255) <= 1.0 / 32, "\(lifted)")
        #expect(abs(lifted.right - 64.0 / 255) <= 1.0 / 32, "\(lifted)")
        let covered = try shares([still, lift, Self.toneStill("again", Self.block(tone: 64))])
        #expect(abs(covered.left - 64.0 / 255) <= 1.0 / 32, "\(covered)")
        #expect(abs(covered.right - 64.0 / 255) <= 1.0 / 32, "\(covered)")
    }

    @Test func aLoopInToneShowsTheFrameOfItsTick() throws {
        let first = Self.block(tone: 255, row: 128, side: 16), second = Self.block(tone: 255, row: 200, side: 16)
        let scene = GlyphScene(
            theme: Self.theme(
                [Self.toneLayer("loop", kind: .loop, frames: [first, second])], surfaces: [Self.plain(Self.red)]),
            world: { WorldInputs() })
        let a = Self.region(left: 1440, row: 128, side: 16), b = Self.region(left: 1440, row: 200, side: 16)
        func lit(_ image: RGBAImage, _ region: (x: Range<Int>, y: Range<Int>)) -> Double {
            Self.share(Self.pixels(image, x: region.x, y: region.y), { $0 == Scene.red })
        }
        let zero = try render(scene, tick: 0)
        #expect(lit(zero.image, a) == 1 && lit(zero.image, b) == 0)
        #expect(zero.stats.toneCells == first.count)
        let one = try render(scene, tick: 1)
        #expect(lit(one.image, a) == 0 && lit(one.image, b) == 1)
        #expect(one.stats.toneCells == second.count)
    }

    @Test func everyPartOfATonePartsLayerIsLaidFromItsOwnPlate() throws {
        let first = Self.block(tone: 255, row: 128, side: 16), second = Self.block(tone: 255, row: 200, side: 16)
        let (image, stats) = try render(Self.theme(
            [Self.toneLayer("parts", kind: .parts, frames: [first, second])], surfaces: [Self.plain(Self.red)]))
        for row in [128, 200] {
            let region = Self.region(left: 1440, row: row, side: 16)
            #expect(Self.pixels(image, x: region.x, y: region.y).allSatisfy { $0 == Scene.red }, "part at row \(row)")
        }
        // Both parts drawn into their plates in the first frame.
        #expect(stats.toneCells == first.count + second.count)
    }

    /// A plate is the canvas's size, and a theme made by hand whose parts' plates pass the reader's cap
    /// (`GlyphCaps.tonePlateBytes`) is drawn without them rather than made to hold them; the rest of it is drawn.
    @Test func partsPastTheCapOnPlatesAreLeftOutAndTheRestIsDrawn() throws {
        let plate = 8 * Self.canvas.columns * 2 * Self.canvas.rows * 2
        let count = GlyphCaps.tonePlateBytes / plate + 1
        let part = Self.block(tone: 255, row: 128, side: 16), still = Self.block(tone: 255, row: 200, side: 16)
        let parts = Self.toneLayer("parts", kind: .parts, frames: [part] + Array(repeating: [], count: count - 1))
        let (image, stats) = try render(Self.theme(
            [parts, Self.toneStill("still", still)], surfaces: [Self.plain(Self.red)]))
        let laid = Self.region(left: 1440, row: 200, side: 16), left = Self.region(left: 1440, row: 128, side: 16)
        #expect(Self.pixels(image, x: laid.x, y: laid.y).allSatisfy { $0 == Scene.red })
        #expect(!Self.pixels(image, x: left.x, y: left.y).contains(Scene.red))
        #expect(stats.toneCells == still.count)
    }

    /// The pixel row through the middle of two neighbouring cells of step 4 at layer cell (40, 40) and (41, 40), from
    /// the first's left edge to the second's right edge: tone cells 160 to 168, pixels 1 760 to 1 776, on pixel row
    /// 324, the third of the blocks' four tone cells down.
    static let stepRow = (x: 1760..<1776, y: 324)

    static func greys(_ image: RGBAImage) -> [Int] {
        stepRow.x.map { Int(Scene.pixel(image, $0, stepRow.y).r) }
    }

    /// Whether `list` never falls.
    static func rises(_ list: [Int]) -> Bool { zip(list, list.dropFirst()).allSatisfy { $0 <= $1 } }

    @Test func aLayerOfStepFourIsSoftBetweenItsCellsAndHardAgainstAnotherSurface() throws {
        let smooth = Self.blackAndWhite(dither: 0)
        func pair(second surface: Int) -> GlyphEntry {
            Self.toneStill(
                "coarse",
                [
                    GlyphToneCell(column: 40, row: 40, tone: 0, surface: 0),
                    GlyphToneCell(column: 41, row: 40, tone: 255, surface: surface),
                ], step: 4)
        }
        // From the first's centre (pixel 1 764) to the second's (1 772).
        let (soft, _) = try render(Self.theme([pair(second: 0)], surfaces: [smooth, smooth]))
        let between = Array(Self.greys(soft)[4...12])
        #expect(Self.rises(between), "\(between)")
        #expect(Set(between).count >= 6, "\(between)")

        let (hard, _) = try render(Self.theme([pair(second: 1)], surfaces: [smooth, smooth]))
        let row = Self.greys(hard)
        #expect(row[..<8].allSatisfy { $0 == 0 } && row[8...].allSatisfy { $0 == 255 }, "\(row)")

        // A stem of step 1 at the middle of the second cell: the first cell's pixels are as they were.
        let stem = Self.toneStill("stem", [GlyphToneCell(column: 166, row: 162, tone: 128, surface: 0)])
        let (stemmed, _) = try render(Self.theme([pair(second: 0), stem], surfaces: [smooth, smooth]))
        #expect(Self.greys(stemmed)[..<8] == Self.greys(soft)[..<8], "\(Self.greys(stemmed))")
    }

    @Test func aLiftOfStepFourIsSoft() throws {
        let still = Self.toneStill("still", Self.block(tone: 64, column: 152, row: 152, side: 24))
        let lift = Self.toneStill(
            "lift",
            [
                GlyphToneCell(column: 40, row: 40, tone: 0, surface: 0),
                GlyphToneCell(column: 41, row: 40, tone: 128, surface: 0),
            ], step: 4, lift: true)
        let (image, _) = try render(Self.theme([still, lift], surfaces: [Self.blackAndWhite(dither: 0)]))
        let between = Array(Self.greys(image)[4...12])
        #expect(Self.rises(between), "\(between)")
        #expect(Set(between).count >= 4, "\(between)")
    }

    @Test func aHandMadeTonedThemeThatDoesNotFitIsDrawnWithoutItsFaults() throws {
        // Under everything a red block; over it a blue block that fits, and beside it blocks that do not.
        let under = Self.toneStill("under", Self.block(tone: 255, surface: 0, column: 0, row: 0, side: 240, rows: 400))
        let spots = [(column: 16, row: 16), (column: 64, row: 16), (column: 112, row: 16), (column: 160, row: 16),
            (column: 16, row: 64)]
        func at(_ k: Int, surface: Int) -> [GlyphToneCell] {
            Self.block(tone: 255, surface: surface, column: spots[k].column, row: spots[k].row, side: 16)
        }
        let surfaces = [
            Self.plain(Self.red), Self.plain(Self.blueInk), GlyphSurface(ramp: []), GlyphSurface(ramp: [99, 99]),
        ]
        var theme = Self.theme(
            [
                under,
                // A cell that fits, then cells of a surface the theme lacks, of an empty ramp and of an ink it lacks.
                Self.toneStill("over", at(0, surface: 1) + at(1, surface: 9) + at(2, surface: 2) + at(3, surface: 3)),
                // A layer of a step there is not.
                Self.toneStill("three", at(4, surface: 1), step: 3),
                // A cell far right of the grid: 1 250 cells of step 4 are 5 000 tone cells.
                Self.toneStill("far", [GlyphToneCell(column: 1250, row: 4, tone: 255, surface: 1)], step: 4),
            ], surfaces: surfaces)
        let (image, stats) = try render(theme)
        func colours(_ k: Int) -> Set<RGB> {
            let region = Self.region(left: 1440, column: spots[k].column, row: spots[k].row, side: 16)
            return Set(Self.pixels(image, x: region.x, y: region.y))
        }
        #expect(colours(0) == [Self.blue])
        for k in 1..<spots.count { #expect(colours(k) == [Scene.red], "spot \(k): \(colours(k))") }
        #expect(stats.tonePasses == 1)

        theme.canvas.tone = nil
        let (plain, plainStats) = try render(theme)
        let region = Self.region(left: 1440, column: 16, row: 16, side: 16)
        #expect(!Self.pixels(plain, x: region.x, y: region.y).contains { $0 == Scene.red || $0 == Self.blue })
        #expect(plainStats.tonePasses == 0)
    }

    /// A tone field that writes tone is laid over the whole tone grid, so it goes on left of the canvas as a field of
    /// marks does; it takes its place in the stack as any tone entry.
    @Test func aToneFieldInASurfaceGoesOnOutsideTheCanvas() throws {
        // From the top over the grid's 600 pt, which are 200 units of 3 pt, tone 0 at the top to 1 at the bottom.
        let field = GlyphEntry.field(
            name: "dusk",
            .tone(GlyphTone(
                from: .top, length: 200, ramp: [],
                toned: GlyphTone.Toned(surface: 0, steps: [.init(at: 0, tone: 0), .init(at: 1, tone: 1)]))),
            when: [], follows: [])
        // With the text to 400 pt the scene's area begins at 448 pt and the fade at 288 pt; the canvas begins at 720
        // pt (pixel 1 440). The block is 64 tone cells (128 pixels) wide, 192 tone cells left of the canvas, 528 to
        // 592 pt; its bands are 64 tone cells high around 150 pt and 450 pt down.
        let x = 1056..<1184
        func share(_ image: RGBAImage, middle: Int) -> Double {
            Self.share(Self.pixels(image, x: x, y: (middle - 64)..<(middle + 64)), Self.isWhite)
        }
        let (image, _) = try render(
            Self.theme([field], surfaces: [Self.blackAndWhite()]), textRight: 400)
        let quarter = share(image, middle: 300), threeQuarters = share(image, middle: 900)
        #expect(abs(quarter - 0.25) <= 1.0 / 16, "a quarter down: \(quarter)")
        #expect(abs(threeQuarters - 0.75) <= 1.0 / 16, "three quarters down: \(threeQuarters)")

        // A red still in the canvas: laid after the field it covers it, laid before it is covered by it.
        let still = Self.toneStill("still", Self.block(tone: 255, surface: 1))
        let region = Self.region(left: 1440)
        let surfaces = [Self.blackAndWhite(), Self.plain(Self.red)]
        let (after, _) = try render(Self.theme([field, still], surfaces: surfaces), textRight: 400)
        #expect(Self.pixels(after, x: region.x, y: region.y).allSatisfy { $0 == Scene.red })
        let (before, _) = try render(Self.theme([still, field], surfaces: surfaces), textRight: 400)
        #expect(Self.pixels(before, x: region.x, y: region.y).allSatisfy(Self.isPure))
    }

    @Test func aToneGridPassThatLaysNothingGivesNoTime() throws {
        // A loop whose showing frame holds no tone cell: the tone grid's pass is encoded and lays nothing, so its
        // samples say nothing; a loop whose frame holds cells is timed.
        func toneTimes(_ frame: [GlyphToneCell]) throws -> [LayerTimer.PassTime]? {
            let scene = GlyphScene(
                theme: Self.theme([Self.toneLayer("loop", kind: .loop, frames: [frame])], surfaces: [Self.blackAndWhite()]),
                world: { WorldInputs() })
            // A GPU that cannot sample at stage boundaries has no timer, and nothing here to time.
            guard let timer = LayerTimer(device: renderer.device, content: scene) else { return nil }
            let timing = try #require(timer.begin())
            _ = try OffscreenRender.render(
                glyphs: scene, frame: Scene.frame(960, 600, textRight: 720), scale: 2, renderer: renderer, timing: timing)
            #expect(scene.stats(view: 1)?.tonePasses == 1)
            return timer.finishPasses(timing).filter { $0.layer == LayerTimer.tone }
        }
        guard let empty = try toneTimes([]), let laid = try toneTimes(Self.block(tone: 128)) else { return }
        #expect(empty.count == 1 && empty.allSatisfy { !$0.drew && $0.spanMs == nil }, "\(empty)")
        #expect(laid.count == 1 && laid.allSatisfy { $0.drew && $0.spanMs != nil }, "\(laid)")
    }

    @Test func aToneCellInTheFortiethSurfaceTakesItsRamp() throws {
        // Surface 39's low five bits name surface 7: the two blocks must each show their own ink.
        let cells = Self.block(tone: 255, surface: 39, side: 16) + Self.block(tone: 255, surface: 7, row: 192, side: 16)
        let (image, _) = try render(Self.ownSurfaces([Self.toneStill("tone", cells)], count: 40))
        let inks = Self.ownInks(40)
        let fortieth = Self.region(left: 1440, side: 16), eighth = Self.region(left: 1440, row: 192, side: 16)
        let a = Set(Self.pixels(image, x: fortieth.x, y: fortieth.y))
        let b = Set(Self.pixels(image, x: eighth.x, y: eighth.y))
        #expect(a == [inks[39]], "\(a.prefix(4))")
        #expect(b == [inks[7]], "\(b.prefix(4))")
    }

    @Test func aCoarseStillInTheLastSurfaceShowsItsOwnInk() throws {
        // A still of step 2 in surface 63 of 64: eight × eight of its cells at its cell (64, 64), tone cells 128…143.
        let cells = (64..<72).flatMap { r in
            (64..<72).map { c in GlyphToneCell(column: c, row: r, tone: 255, surface: 63) }
        }
        let (image, _) = try render(Self.ownSurfaces([Self.toneStill("coarse", cells, step: 2)], count: 64))
        let region = Self.region(left: 1440, side: 16)
        let shown = Set(Self.pixels(image, x: region.x, y: region.y))
        #expect(shown == [Self.ownInks(64)[63]], "\(shown.prefix(4))")
    }
}
