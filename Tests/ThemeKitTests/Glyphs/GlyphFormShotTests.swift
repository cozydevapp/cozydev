import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// The engine draws a theme's screen form over the whole view: the bench `Samples/forms` (a strip of 128 × 400 cells
/// and a screen of 576 × 376 resting on [0.5, 0.45], densities 1 and 1.5 in each) shot as the studio shoots it, which
/// draws the form the window shows, and a scene made here for a view that waits for its denser density.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFormShotTests {
    static let bench = GlyphFormBakeTests.bench
    /// The bench's screen canvas in the theme's points, and where its eye rests.
    static let canvas = (width: 576.0 * 3, height: 376.0 * 3)
    static let focus = (x: 0.5, y: 0.45)
    /// The bench's inks at the moments' summer noon: the small disc's, the question's and the still discs'.
    static let moving: [UInt8] = [0xff, 0xff, 0xff], lamp: [UInt8] = [0xff, 0xb4, 0x5a], stone: [UInt8] = [0x8a, 0x8a, 0x80]

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// A window of `width` × `height` with no text at the moments' summer noon, at `seconds`.
    static func options(_ width: Int, _ height: Int, seconds: Double = 20, form: GlyphForm? = nil) -> ShotOptions {
        var options = ShotOptions(at: ShotOptions.date("2026-06-21T13:00", in: ShotOptions.stockholmZone))
        (options.width, options.height) = (width, height)
        options.noText = true
        options.seconds = seconds
        options.form = form
        return options
    }

    /// The shot of the bench for `options`, with the scene that drew it and the view.
    func shot(_ options: ShotOptions, signals: String = "") throws -> (image: RGBAImage, scene: GlyphScene, view: Int) {
        var options = options
        options.signals = signals
        let tick = GlyphShot.tick(of: options.seconds)
        let (theme, windowed, _) = try GlyphShot.baked(folder: Self.bench, options: options, loopTicks: tick...tick)
        return try GlyphShot.shot(theme: theme, options: windowed, signalsAt: 0, renderer: renderer)
    }

    /// Ink 0's colour on `scene`'s tick `tick`: a view whose text reaches its right edge has no strip, and draws ink 0
    /// over the whole of it.
    func ink0(_ scene: GlyphScene, tick: Int, at: Date) throws -> [UInt8] {
        let frame = SceneFrame(
            width: 8, height: 8, time: Double(tick) / 24, date: at, still: false, light: false, view: 99, textRight: 8)
        let image = try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
        return Array(image.pixels[0..<3])
    }

    static func colour(_ image: RGBAImage, _ x: Int, _ y: Int) -> ArraySlice<UInt8> {
        let i = 4 * (y * image.width + x)
        return image.pixels[i..<(i + 3)]
    }

    /// The share of the pixels in columns `columns` that are not `colour`.
    static func shareNot(_ colour: [UInt8], in image: RGBAImage, columns: Range<Int>) -> Double {
        var differ = 0
        for y in 0..<image.height {
            for x in columns where Self.colour(image, x, y) != colour[...] { differ += 1 }
        }
        return Double(differ) / Double(columns.count * image.height)
    }

    /// The centre, in the image's pixels, of the pixels of `colour` within `radius` pixels of `near`, and how many.
    static func centre(of colour: [UInt8], in image: RGBAImage, near: (x: Double, y: Double), radius: Double)
        -> (x: Double, y: Double, count: Int)
    {
        var sum = (x: 0.0, y: 0.0), count = 0
        let x0 = max(0, Int(near.x - radius)), x1 = min(image.width - 1, Int(near.x + radius))
        let y0 = max(0, Int(near.y - radius)), y1 = min(image.height - 1, Int(near.y + radius))
        guard x0 <= x1, y0 <= y1 else { return (0, 0, 0) }
        for y in y0...y1 {
            for x in x0...x1 where Self.colour(image, x, y) == colour[...] {
                sum.x += Double(x) + 0.5
                sum.y += Double(y) + 0.5
                count += 1
            }
        }
        return count == 0 ? (0, 0, 0) : (sum.x / Double(count), sum.y / Double(count), count)
    }

    /// Where the screen canvas's top-left lies in a view `width` × `height` points drawn at `scale` on a screen of 2
    /// pixels a point, in the view's points: the canvas's surplus over the view cut by the focus, on a whole pixel.
    static func canvasOrigin(width: Int, height: Int, scale: Double) -> (x: Double, y: Double) {
        let surplus = (x: (canvas.width * scale - Double(width)) * 2, y: (canvas.height * scale - Double(height)) * 2)
        return (-(focus.x * surplus.x).rounded() / 2, -(focus.y * surplus.y).rounded() / 2)
    }

    @Test func theScreenFormFillsAWholeScreen() throws {
        let screen = try shot(Self.options(1512, 982))
        let strip = try shot(Self.options(1512, 982, form: .strip))
        let tick = GlyphShot.tick(of: 20)
        let ink0 = try self.ink0(strip.scene, tick: tick, at: Self.options(1512, 982).at)
        let third = 0..<(screen.image.width / 3)
        // The strip keeps to the right: its left third is ink 0 alone. The screen's is its water and its discs.
        #expect(Self.shareNot(ink0, in: strip.image, columns: third) == 0)
        #expect(Self.shareNot(ink0, in: screen.image, columns: third) > 0.5)
    }

    @Test func theLoopIsDrawnInEveryTileItPasses() throws {
        // At 2560 × 1440 the screen form is drawn in density 1.5, seven tiles of 128 columns across, the canvas 2592 pt
        // wide; the small disc goes round 3 % in from the canvas's edge, its left side in the leftmost tile and its
        // right side in the rightmost.
        let (width, height) = (2560, 1440)
        let canvas = try GlyphBake.theme(folder: Self.bench, loopTicks: 0...0, form: .screen).canvas
        let cover = GlyphFit.cover(width: Double(width), height: Double(height), canvas: canvas, pixelsPerPoint: 2)
        #expect(cover.density == 1.5)
        let origin = Self.canvasOrigin(width: width, height: height, scale: cover.scale)
        let (left, top) = (0.03 * Self.canvas.width, 0.03 * Self.canvas.height)
        let across = Self.canvas.width - 2 * left, down = Self.canvas.height - 2 * top
        let round = 2 * (across + down)
        // Halfway down the right side, and halfway up the left.
        for (way, side) in [(across + down / 2, "right"), (2 * across + down + down / 2, "left")] {
            let seconds = (way / round * 40 * 24).rounded(.down) / 24
            let shot = try shot(Self.options(width, height, seconds: seconds))
            let t = seconds, u = t / 40, along = u * round
            let place = along < across + down
                ? (x: Self.canvas.width - left, y: top + along - across)
                : (x: left, y: Self.canvas.height - top - (along - 2 * across - down))
            let expected = (
                x: 2 * (origin.x + place.x * cover.scale), y: 2 * (origin.y + place.y * cover.scale))
            let found = Self.centre(of: Self.moving, in: shot.image, near: expected, radius: 2 * 12 * cover.scale)
            // A cell of density 1.5 is 2 of the theme's points.
            let cell = 2 * 2 * cover.scale
            #expect(found.count > 0, "no disc on the \(side) side at \(seconds) s")
            #expect(
                abs(found.x - expected.x) <= cell && abs(found.y - expected.y) <= cell,
                "the \(side) side at \(seconds) s: found \(found), the path gives \(expected)")
        }
    }

    @Test func theStillLiesWhereItsFocusPutsItInAWiderView() throws {
        let (width, height) = (1920, 1080)
        let shot = try shot(Self.options(width, height, seconds: 2), signals: "asking")
        let expected = (x: 2 * 0.5 * Double(width), y: 2 * 0.45 * Double(height))
        let found = Self.centre(of: Self.lamp, in: shot.image, near: expected, radius: 2 * 60)
        #expect(found.count > 0)
        #expect(abs(found.x - expected.x) <= 4 && abs(found.y - expected.y) <= 4, "found \(found), expected \(expected)")
    }

    @Test func theRainIsNotThinnedToAStripsCap() throws {
        let dry = Self.options(1512, 982, seconds: 2)
        var wet = dry
        wet.weather = try ShotOptions.parse(["--weather", "63,10,4,100"]).weather
        let shot = try shot(wet)
        let stats = try #require(shot.scene.stats(view: shot.view))
        #expect(stats.density == 1)
        #expect(stats.particles == 1015)
        // The drops are what the rain adds to the same tick without it, in the left third and in the right.
        let image = shot.image, without = try self.shot(dry).image, third = image.width / 3
        func drops(_ columns: Range<Int>) -> Int {
            var n = 0
            for y in 0..<image.height {
                for x in columns where Self.colour(image, x, y) != Self.colour(without, x, y) { n += 1 }
            }
            return n
        }
        #expect(drops(0..<third) > 0, "no drop in the left third")
        #expect(drops((image.width - third)..<image.width) > 0, "no drop in the right third")
    }

    @Test func aViewWaitingForItsDenserDensityStillCovers() throws {
        let theme = try GlyphBake.theme(folder: Self.bench, loopTicks: 48...48, wanted: 1, form: .screen)
        #expect(theme.density == 1)
        // The denser density is asked for and never lands while the frame is drawn.
        let held = DispatchSemaphore(value: 0)
        defer { held.signal() }
        let options = Self.options(2560, 1440, seconds: 2)
        let world = WorldInputs()
        let scene = GlyphScene(theme: theme, world: { world }, pinnedDate: { options.at }) { _ in
            held.wait()
            throw GlyphFileError("not read in this test")
        }
        try scene.prepare(renderer)
        func frame(_ tick: Int) -> SceneFrame {
            SceneFrame(
                width: 2560, height: 1440, time: Double(tick) / 24, date: options.at, still: false, light: false,
                view: 1, inStrip: false)
        }
        for tick in 0..<48 { _ = scene.revision(layer: 0, frame: frame(tick)) }
        _ = scene.revision(layer: 0, frame: frame(48))
        let image = try OffscreenRender.render(glyphs: scene, frame: frame(48), scale: 2, renderer: renderer)
        let stats = try #require(scene.stats(view: 1))
        #expect(scene.state(view: 1)?.contains("reading 1.5") == true)
        // Density 1's steps are sixths of a point at 2 pixels a point: 1.5 is the least that covers 2560 × 1440.
        #expect(stats.density == 1 && stats.scale == 1.5)
        let ink0 = try self.ink0(scene, tick: 48, at: options.at)
        #expect(Self.shareNot(ink0, in: image, columns: 0..<image.width) == 1, "a pixel is left uncovered")
    }

    @Test func theWaterKeepsToTheMotifsHoweverWideTheView() throws {
        // 1512 and 1312 points wide, both drawn at scale 1 in density 1: the canvas is cut 100 pt further left in the
        // narrower view, and the water, its sparks and the discs go with it. Every pixel of the narrower view is the
        // pixel of the wider at the same place on the canvas, within the one step a channel the water's arithmetic
        // may round differently from another column 0.
        let (wide, narrow) = (try shot(Self.options(1512, 982)), try shot(Self.options(1312, 982)))
        for shot in [wide, narrow] {
            let stats = try #require(shot.scene.stats(view: shot.view))
            #expect(stats.scale == 1 && stats.density == 1)
        }
        let a = Self.canvasOrigin(width: 1512, height: 982, scale: 1), b = Self.canvasOrigin(width: 1312, height: 982, scale: 1)
        let dx = Int(2 * (a.x - b.x)), dy = Int(2 * (a.y - b.y))
        #expect(dx == 200 && dy == 0)
        var differ = 0, discs = 0
        for y in 0..<narrow.image.height {
            for x in 0..<narrow.image.width {
                let here = Self.colour(narrow.image, x, y)
                let there = Self.colour(wide.image, x + dx, y + dy)
                if zip(here, there).contains(where: { abs(Int($0) - Int($1)) > 1 }) { differ += 1 }
                if here == Self.stone[...] { discs += 1 }
            }
        }
        #expect(discs > 0, "no still disc in the view")
        #expect(differ == 0, "\(differ) pixels differ at the same place on the canvas")
    }

    @Test func theStripFormOfTheSameThemeIsDrawnInATerminalWindow() throws {
        var terminal = Self.options(960, 600)
        terminal.noText = false
        terminal.textRight = 720
        var strip = terminal
        strip.form = .strip
        #expect(try shot(terminal).image == (try shot(strip).image))
    }
}
