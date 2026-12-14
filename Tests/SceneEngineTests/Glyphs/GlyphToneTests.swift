import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A still in tone drawn as ink a pixel (R3, R5, R6, R11): the share of a block's pixels that take the ramp's lighter
/// ink is its tone, a smooth surface blends, a rising tone only lights dots, the threshold's texel is the surface's
/// grain in whole pixels and is fixed to the canvas, the dots drop out toward the text, and a theme without tone pays
/// for none of it.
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
    static let black = 0, red = 1, whiteInk = 4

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

    static func toneStill(_ name: String, _ list: [GlyphToneCell], when: [String] = []) -> GlyphEntry {
        var data = Data()
        for cell in list { cell.append(to: &data) }
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: list.count)],
            cells: data, when: when, tone: GlyphToneLayer()))
    }

    /// The tone cells of a block `side` tone cells a side at tone cell (`column`, `row`) of the canvas.
    static func block(
        tone: Int, surface: Int = 0, column: Int = 128, row: Int = 128, side: Int = 64, rows: Int? = nil
    ) -> [GlyphToneCell] {
        (row..<row + (rows ?? side)).flatMap { r in
            (column..<column + side).map { c in GlyphToneCell(column: c, row: r, tone: tone, surface: surface) }
        }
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
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let image = try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(width, height, textRight: textRight), scale: scale, renderer: renderer)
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
}
