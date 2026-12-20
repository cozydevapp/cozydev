import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// The wave field, `waves@1`: water that fills the scene's area of a window of any size and stops at the fade, moves
/// on the scene's clock and nothing else, shows only while its condition holds, and whose liveliness can follow the
/// wind within the bounds the theme gives.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphWavesTests {
    static let black = RGB(r: 0, g: 0, b: 0)
    /// 2026-12-12 at noon in Stockholm (CET), where the default world stands.
    static let noon = Date(timeIntervalSince1970: 1_797_073_200)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// A pond's twelve waves, three long and nine short, as the probe laid them out.
    static let waves: GlyphWaves = {
        let waves = (0..<12).map { i -> GlyphWaves.Wave in
            let length = i < 3 ? [0.62, 0.45, 0.34][i] : 0.05 + 0.012 * Double(i)
            let direction = i < 3 ? [0.35, 1.31, 2.44][i] : 1.4 + 0.2 * Double(i)
            let k = 2 * Double.pi / length
            return GlyphWaves.Wave(
                kx: cos(direction) * k, ky: sin(direction) * k, speed: 0.42 * k.squareRoot(), slope: i < 3 ? 0.3 : 0.16,
                phase: 0.7 * Double(i))
        }
        return GlyphWaves(
            waves: waves, caustic: [0.5, 0.45, 0.9, 1.3], live: 0.4, shallow: 1, middle: 2, deep: 3, glint: 4,
            spark: 0.1, dashBelow: 0.24)
    }()

    /// A theme of one waves field; ink 0 is black, the water's four inks are not.
    static func theme(when: [String] = [], waves: GlyphWaves = waves) -> GlyphTheme {
        let colours = [
            black, RGB(r: 70, g: 186, b: 156), RGB(r: 22, g: 112, b: 98), RGB(r: 8, g: 56, b: 62),
            RGB(r: 236, g: 255, b: 236),
        ]
        return GlyphTheme(
            name: "water", title: "Water", author: "test", license: "MIT", version: "1",
            canvas: GlyphCanvas(columns: 80, rows: 200, anchor: .top), rim: [RimStop(elevation: 0, alpha: 0.5)],
            inks: GlyphInks(stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: colours)]),
            stack: [.field(name: "water", .waves(waves), when: when, follows: [])])
    }

    static func frame(_ width: Int, _ height: Int, textRight: Double, tick: Int = 0) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: Double(tick) / 24, date: noon, still: false, light: false, view: 1,
            signals: SceneSignals(), textRight: textRight)
    }

    func render(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
    }

    static func isInk0(_ image: RGBAImage, _ x: Int, _ y: Int) -> Bool {
        let i = (y * image.width + x) * 4
        return image.pixels[i] == 0 && image.pixels[i + 1] == 0 && image.pixels[i + 2] == 0
    }

    /// Whether some pixel in the box (in pixels, clipped to the image) is not ink 0.
    static func lit(_ image: RGBAImage, x: Range<Int>, y: Range<Int>) -> Bool {
        let xs = x.clamped(to: 0..<image.width), ys = y.clamped(to: 0..<image.height)
        return ys.contains { yy in xs.contains { xx in !isInk0(image, xx, yy) } }
    }

    static func world(code: Int) -> WorldInputs {
        var inputs = WorldInputs()
        inputs.weather = Weather(temperature: 8, code: code, cloudCover: 80, wind: 3)
        inputs.weatherAt = noon
        return inputs
    }

    /// Still water: one wave of no slope and a caustic that does not move, no sparks; so a cell changes only where a
    /// ring passes. With `drops`, rings of a wavelength of 3 cells growing 8 cells a second for a second and a half.
    static func rainy(rate: Double? = nil, _ change: (inout GlyphWaves.Drops) -> Void = { _ in }) -> GlyphWaves {
        var drops = rate.map { GlyphWaves.Drops(rate: $0, life: 1.5, speed: 8, wavelength: 3, strength: 2) }
        if drops != nil { change(&drops!) }
        return GlyphWaves(
            waves: [GlyphWaves.Wave(kx: 3, ky: 1, speed: 1, slope: 0, phase: 0)], caustic: [0, 0, 0, 0], live: 0.4,
            shallow: 1, middle: 2, deep: 3, glint: 4, spark: 0, dashBelow: 0.24, drops: drops)
    }

    func water(_ waves: GlyphWaves, tick: Int) throws -> RGBAImage {
        try render(GlyphScene(theme: Self.theme(waves: waves), world: { WorldInputs() }),
                   Self.frame(960, 600, textRight: 720, tick: tick))
    }

    /// The cells of the 960 × 600 window's grid in which some pixel of `a` and `b` differs.
    static func differingCells(_ a: RGBAImage, _ b: RGBAImage) -> Int {
        let grid = GlyphGrid(
            width: 960, height: 600, textRight: 720, canvas: theme().canvas, fit: GlyphFit(desired: 1))
        let side = Int(grid.cellWidth) * 2, left = Int((grid.left * 2).rounded()), top = Int((grid.top * 2).rounded())
        var cells = 0
        for row in 0..<grid.rows {
            for column in 0..<grid.columns {
                let x0 = left + column * side, y0 = top + row * side
                let differs = (y0..<min(y0 + side, a.height)).contains { y in
                    (max(x0, 0)..<min(x0 + side, a.width)).contains { x in
                        let i = (y * a.width + x) * 4
                        return a.pixels[i] != b.pixels[i] || a.pixels[i + 1] != b.pixels[i + 1]
                            || a.pixels[i + 2] != b.pixels[i + 2]
                    }
                }
                if differs { cells += 1 }
            }
        }
        return cells
    }

    /// The row, in strip widths from the canvas's top, where the water the uniforms `u` describe is deepest: where
    /// `glyphWaterDepth` (Glyphs.metal) reaches 1, its ripple left out. Infinite for water that never deepens.
    static func deepestAt(_ u: [SIMD4<Float>]) -> Double {
        let slope = Double(u[2 * GlyphCaps.waves + 6].z)
        return (1 - 0.12) / (0.36 * slope)
    }

    /// The pond's screen canvas, 1 728 × 1 128 pt, with `rows` rows of 3 pt.
    static func screenCanvas(rows: Int = 376) -> GlyphCanvas {
        GlyphCanvas(
            columns: 576, rows: rows, anchor: .top, densities: [1, 1.5], form: .screen,
            focus: GlyphFocus(x: 0.5, y: 0.45))
    }

    static func uniforms(_ canvas: GlyphCanvas, _ width: Int, _ height: Int, inStrip: Bool = false)
        -> (u: [SIMD4<Float>], density: Double)
    {
        let grid = GlyphGrid(
            width: width, height: height, textRight: inStrip ? 720 : nil, inStrip: inStrip, canvas: canvas,
            pixelsPerPoint: 2)
        var u = [SIMD4<Float>](repeating: .zero, count: GlyphFields.wavesUniforms)
        GlyphFields.waves(waves, flow: 0, tick: 0, grid: grid, canvas: canvas, into: &u)
        return (u, grid.fit.density)
    }

    // MARK: Tests

    /// Before 2026-12-20 the water was deepest 2.44 strip widths down the canvas in every form, so on the pond's screen
    /// canvas, 4.7 strip widths high, the light ended in a line at the lotus. On a screen canvas the water now deepens
    /// over the canvas's whole height, at every density the canvas is drawn in.
    @Test func theScreensWaterReachesItsDeepestOnlyAtTheCanvassBottom() {
        var densities = Set<Double>()
        for (w, h) in [(1512, 982), (2560, 1440)] {
            let (u, density) = Self.uniforms(Self.screenCanvas(), w, h)
            densities.insert(density)
            #expect(abs(Self.deepestAt(u) - 4.7) < 0.01, "\(w) × \(h) at density \(density): \(Self.deepestAt(u))")
        }
        #expect(densities == [1, 1.5])
    }

    /// The mean of red, green and blue over the rows `rows` (shares of the image's height) of `image`.
    static func meanLight(_ image: RGBAImage, rows: ClosedRange<Double>) -> Double {
        let y0 = Int(rows.lowerBound * Double(image.height)), y1 = Int(rows.upperBound * Double(image.height))
        var sum = 0.0
        for y in y0..<y1 {
            for x in 0..<image.width {
                let i = (y * image.width + x) * 4
                sum += Double(image.pixels[i]) + Double(image.pixels[i + 1]) + Double(image.pixels[i + 2])
            }
        }
        return sum / Double(3 * (y1 - y0) * image.width)
    }

    /// The same as `theScreensWaterReachesItsDeepestOnlyAtTheCanvassBottom`, in the water the shader draws: on a
    /// screen canvas 1 200 pt high, filling its window, the water two thirds of the way down is still lighter than at
    /// the bottom. Before 2026-12-20 both lay past the depth's end, 590 pt down, and were equally deep and dark.
    @Test func theScreensDrawnWaterStillLightensTwoThirdsDownTheCanvas() throws {
        let canvas = GlyphCanvas(columns: 160, rows: 400, anchor: .top, form: .screen, focus: GlyphFocus(x: 0.5, y: 0.5))
        var theme = Self.theme()
        theme.canvas = canvas
        let frame = SceneFrame(
            width: 480, height: 1200, time: 0, date: Self.noon, still: false, light: false, view: 1, textRight: nil,
            inStrip: false)
        let image = try render(GlyphScene(theme: theme, world: { WorldInputs() }), frame)
        let twoThirds = Self.meanLight(image, rows: 0.6...0.7), bottom = Self.meanLight(image, rows: 0.88...0.98)
        #expect(twoThirds > bottom * 1.1, "two thirds down \(twoThirds), at the bottom \(bottom)")
    }

    /// A screen canvas without rows has no height to deepen over; its water deepens as a strip's does.
    @Test func aScreenCanvasWithoutRowsKeepsTodaysWater() {
        let (u, _) = Self.uniforms(Self.screenCanvas(rows: 0), 1512, 982)
        #expect(abs(Self.deepestAt(u) - 0.88 / 0.36) < 1e-6)
    }

    @Test func moreWindGivesLivelierWaterWithinTheThemesBounds() {
        let f = [GlyphFollows(of: .wind, param: "live", from: 0.4, to: 0.6, low: 2, high: 12)]
        #expect(GlyphFields.followed(f, wind: 0, cover: 0)["live"] == 0.4)
        #expect(GlyphFields.followed(f, wind: 7, cover: 0)["live"] == 0.5)
        #expect(GlyphFields.followed(f, wind: 30, cover: 0)["live"] == 0.6)
    }

    @Test func theWaterFillsAWindowOfAnySizeAndStopsAtTheFade() throws {
        for (width, height, textRight) in [(960, 600, 720.0), (1512, 982, 1000.0)] {
            let scene = GlyphScene(theme: Self.theme(), world: { WorldInputs() })
            let image = try render(scene, Self.frame(width, height, textRight: textRight))
            // Every 60 × 60 pt square of the scene's area, at 2 px/pt.
            var squares = 0, dry: [String] = []
            for top in stride(from: 0, to: height, by: 60) {
                for left in stride(from: Int(textRight), to: width, by: 60) {
                    squares += 1
                    if !Self.lit(image, x: left * 2..<(left + 60) * 2, y: top * 2..<(top + 60) * 2) {
                        dry.append("(\(left), \(top))")
                    }
                }
            }
            #expect(squares > 0)
            #expect(dry.isEmpty, "\(width) × \(height): no water in \(dry.count) squares, from \(dry.first ?? "")")
            // Left of the fade, which begins 160 pt left of the scene's area, every pixel is ink 0.
            let fade = (Int(textRight) - 160) * 2
            let beyond = Self.lit(image, x: 0..<fade, y: 0..<image.height)
            #expect(!beyond, "\(width) × \(height): water left of the fade")
        }
    }

    @Test func theWaterMovesBetweenTwoTicksAndIsTheSameOnTheSameTick() throws {
        let scene = GlyphScene(theme: Self.theme(), world: { WorldInputs() })
        let first = try render(scene, Self.frame(960, 600, textRight: 720, tick: 0))
        let again = try render(scene, Self.frame(960, 600, textRight: 720, tick: 0))
        let later = try render(scene, Self.frame(960, 600, textRight: 720, tick: 24))
        let same = first.pixels == again.pixels, moved = first.pixels != later.pixels
        #expect(same)
        #expect(moved)
    }

    @Test func aWavesPhaseIsWhereItStarts() throws {
        var shifted = Self.waves
        shifted.waves[0].phase += 2
        let a = try render(GlyphScene(theme: Self.theme(), world: { WorldInputs() }), Self.frame(960, 600, textRight: 720))
        let b = try render(
            GlyphScene(theme: Self.theme(waves: shifted), world: { WorldInputs() }), Self.frame(960, 600, textRight: 720))
        let differ = a.pixels != b.pixels
        #expect(differ)
    }

    @Test func aFieldShowsOnlyWhileItsConditionHolds() throws {
        let clear = GlyphScene(theme: Self.theme(when: ["rain"]), world: { Self.world(code: 0) })
        let dry = try render(clear, Self.frame(960, 600, textRight: 720))
        let anyDry = Self.lit(dry, x: 0..<dry.width, y: 0..<dry.height)
        #expect(!anyDry)
        let rain = GlyphScene(theme: Self.theme(when: ["rain"]), world: { Self.world(code: 61) })
        let wet = try render(rain, Self.frame(960, 600, textRight: 720))
        let anyWet = Self.lit(wet, x: 1440..<1920, y: 0..<1200)
        #expect(anyWet)
    }

    // MARK: Rings

    @Test func moreRainMakesMoreOfTheWaterDifferFromStillWater() throws {
        let still = try water(Self.rainy(), tick: 200)
        let light = Self.differingCells(still, try water(Self.rainy(rate: 10), tick: 200))
        let heavy = Self.differingCells(still, try water(Self.rainy(rate: 100), tick: 200))
        #expect(light > 0)
        #expect(heavy > light, "rate 10: \(light) cells, rate 100: \(heavy)")
    }

    @Test func ringsMove() throws {
        let now = try water(Self.rainy(rate: 40), tick: 200), later = try water(Self.rainy(rate: 40), tick: 203)
        #expect(Self.differingCells(now, later) > 0)
    }

    @Test func ringsAreTheSameOnTheSameTick() throws {
        let one = try water(Self.rainy(rate: 40), tick: 200), other = try water(Self.rainy(rate: 40), tick: 200)
        #expect(one.pixels == other.pixels)
        #expect(Self.differingCells(try water(Self.rainy(), tick: 200), one) > 0)
    }

    @Test func ringsDoNotStartOverTogether() throws {
        // The probe kept its seconds mod 3 600, so at the hour every ring began again in a new place at once.
        let hour = 3600 * GlyphCaps.ticksASecond
        let rain = Self.rainy(rate: 20)
        let across = Self.differingCells(try water(rain, tick: hour - 1), try water(rain, tick: hour))
        var elsewhere = 0
        for tick in [600, 1900, 50_000] {
            let apart = Self.differingCells(try water(rain, tick: tick), try water(rain, tick: tick + 1))
            elsewhere = max(elsewhere, apart)
        }
        #expect(elsewhere > 0)
        #expect(across <= elsewhere, "across the hour \(across) cells, a tick apart elsewhere at most \(elsewhere)")
    }

    @Test func aRingFieldWithExtremeNumbersDoesNotTrapTheEngine() {
        let grid = GlyphGrid(
            width: 960, height: 600, textRight: 720, canvas: Self.theme().canvas, fit: GlyphFit(desired: 1))
        for rate in [1e-300, 1e308] {
            let field = Self.rainy(rate: rate) { $0.life = 1e308 }
            var u = [SIMD4<Float>](repeating: .zero, count: GlyphFields.wavesUniforms)
            GlyphFields.waves(field, flow: 0, tick: 200, grid: grid, into: &u)
            let finite = u.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite }
            #expect(finite, "rate \(rate)")
        }
    }

    @Test func aRingLivesItsWholeLifeHoweverHardItRains() throws {
        // Past the reader's refusal: a square of this water would hold thousands of rings at once.
        func flicker(_ rate: Double) throws -> Int {
            let field = Self.rainy(rate: rate) {
                $0.life = 4
                $0.speed = 40
            }
            return Self.differingCells(try water(field, tick: 200), try water(field, tick: 201))
        }
        let hard = GlyphWaves.Drops(rate: 200, life: 4, speed: 40, wavelength: 3, strength: 2)
        #expect(hard.rings > Double(GlyphCaps.ringsAPlace))
        let taken = 0.3
        #expect(GlyphWaves.Drops(rate: taken, life: 4, speed: 40, wavelength: 3, strength: 2).rings
            <= Double(GlyphCaps.ringsAPlace))
        // Rings that lived their whole lives, four to a square, move as the most rain the reader takes does. Born
        // again every tick they would be only splashes where they fell (cut short), or noise (born too often).
        let pouring = try flicker(hard.rate), steady = try flicker(taken)
        #expect(
            pouring > steady / 2 && pouring < steady * 2, "rate 200: \(pouring) cells a tick, rate \(taken): \(steady)")
    }
}
