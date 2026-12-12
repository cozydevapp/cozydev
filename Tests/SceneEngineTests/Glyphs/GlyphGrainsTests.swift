import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A free particles field's grains, drawn as the app draws them at 2 px/pt: they move between the cells without
/// jumping, as evenly days into a scene as at its start, keep to their area, fade over their lives, draw nothing where
/// the fade toward the text has taken the cells, light what they pass when they feed the glow, draw half of themselves
/// in light mode and stand where the tick puts them in a still frame; and a field made by hand of numbers past every
/// bound does not trap the engine. Most are drawn in a 480 × 600 pt window with the text's edge at 0, so the grid is
/// all scene and there is no fade: an 80 × 100 canvas anchored top lies at its right, from grid column 80.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphGrainsTests {
    typealias Scene = GlyphSceneTests
    typealias Glow = GlyphGlowTests

    static let black = RGB(r: 0, g: 0, b: 0), red = RGB(r: 255, g: 0, b: 0)
    static let canvas = GlyphCanvas(columns: 80, rows: 100, anchor: .top)
    static let grid = GlyphGrid(width: 480, height: 600, textRight: 0, canvas: canvas, fit: GlyphFit(desired: 1))

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    /// Red grains drifting right at 4 cells a second, a cell, 12 pt, a pixel a tick at 2 px a point, changed by
    /// `change`.
    static func grains(count: Int = 1, life: Double = 1000, _ change: (inout GlyphParticles) -> Void = { _ in })
        -> GlyphParticles
    {
        var field = GlyphParticles(
            count: count, area: nil, velocity: [4, 0], spread: 0, life: life, mark: .dot, size: 63, ink: 3, over: false,
            free: .init(size: 2))
        change(&field)
        return field
    }

    static func theme(
        _ field: GlyphParticles, canvas: GlyphCanvas = canvas, before: [GlyphEntry] = [], glow: GlyphGlow? = nil
    ) -> GlyphTheme {
        var theme = Scene.theme(
            canvas: canvas, stops: Glow.inks,
            stack: before + [.field(name: "grains", .particles(field), when: [], follows: [])])
        theme.glow = glow
        return theme
    }

    func render(
        _ theme: GlyphTheme, tick: Int, width: Int = 480, height: Int = 600, textRight: Double = 0, still: Bool = false,
        light: Bool = false
    ) throws -> RGBAImage {
        let frame = SceneFrame(
            width: width, height: height, time: Double(tick) / 24, date: Scene.noon, still: still, light: light,
            view: 1, signals: SceneSignals(), textRight: textRight)
        return try OffscreenRender.render(
            glyphs: GlyphScene(theme: theme, world: { WorldInputs() }), frame: frame, scale: 2, renderer: renderer)
    }

    // MARK: Pixels

    /// The inks are dark, grey, white and red (`GlyphGlowTests.inks`): the red a pixel has over the dark ground's.
    static func redness(_ c: RGB) -> Int { max(0, Int(c.r) - Int(c.g)) }

    /// Every pixel's redness summed.
    static func red(_ image: RGBAImage) -> Int {
        var sum = 0
        for y in 0..<image.height { for x in 0..<image.width { sum += redness(Scene.pixel(image, x, y)) } }
        return sum
    }

    /// The centre of the image's red in pixels, by its redness; nil when it has none.
    static func centre(_ image: RGBAImage) -> (x: Double, y: Double)? {
        var sum = 0.0, x = 0.0, y = 0.0
        for yy in 0..<image.height {
            for xx in 0..<image.width {
                let r = Double(redness(Scene.pixel(image, xx, yy)))
                sum += r
                x += r * Double(xx)
                y += r * Double(yy)
            }
        }
        return sum > 0 ? (x / sum, y / sum) : nil
    }

    /// One grain's steps in pixels from each tick to the next over `ticks`.
    func steps(_ theme: GlyphTheme, ticks: ClosedRange<Int>) throws -> [Double] {
        let centres = try ticks.map { try #require(Self.centre(render(theme, tick: $0)), "tick \($0) has no red") }
        return zip(centres, centres.dropFirst()).map { a, b in ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot() }
    }

    // MARK: Tests

    @Test func aGrainMovesBetweenTheCellsWithoutJumping() throws {
        let steps = try steps(Self.theme(Self.grains()), ticks: 30...42)
        #expect(steps.allSatisfy { (0.5...1.5).contains($0) }, "\(steps)")
        let twelve = steps.reduce(0, +)
        #expect((10...14).contains(twelve), "over twelve ticks: \(twelve)")
    }

    @Test func aSquareGrainStandsSquareToTheGrid() throws {
        // A bug that happened: a field's size byte is 63 beside `free`, and its low bits were read as a lens's angle,
        // so every square grain stood turned by eleven degrees. A still square of 4 pt, 8 pixels, in the middle of the
        // canvas fills nearly all of the box round its half-red pixels; turned by eleven degrees it fills 85 % of it.
        let theme = Self.theme(Self.grains {
            $0.velocity = [0, 0]
            $0.area = GlyphParticles.Area(column: 40, row: 50, columns: 1, rows: 1)
            $0.mark = .square
            $0.free = .init(size: 4)
        })
        let image = try render(theme, tick: 48)
        var peak = 0
        for y in 0..<image.height { for x in 0..<image.width { peak = max(peak, Self.redness(Scene.pixel(image, x, y))) } }
        #expect(peak > 0, "no red drawn")
        var xs: [Int] = [], ys: [Int] = []
        for y in 0..<image.height {
            for x in 0..<image.width where Self.redness(Scene.pixel(image, x, y)) * 2 >= peak {
                xs.append(x)
                ys.append(y)
            }
        }
        let box = (xs.max()! - xs.min()! + 1) * (ys.max()! - ys.min()! + 1)
        let fullness = Double(xs.count) / Double(box)
        #expect(fullness >= 0.95, "\(xs.count) of \(box) pixels in its box")
    }

    @Test func aGrainMovesAsEvenlyAfterDaysAsAtTheStart() throws {
        // A life of 100 s; a step past 10 pixels is a birth or a turn round the area's edge, and is left out. A week
        // in, a float of the scene's seconds holds them to a sixteenth of a second, so a grain placed from it steps
        // 0 or 1.5 pixels; three days in it holds them to a sixty-fourth, which still steps within the bounds.
        let theme = Self.theme(Self.grains(life: 100))
        let week = 7 * 24 * 3600 * 24
        for start in [100, week] {
            let steps = try steps(theme, ticks: start...(start + 12)).filter { $0 < 10 }
            #expect(steps.count >= 10, "tick \(start): \(steps)")
            #expect(steps.allSatisfy { (0.5...1.5).contains($0) }, "tick \(start): \(steps)")
        }
    }

    @Test func grainsStayInsideTheirArea() throws {
        // Canvas cells 10 to 30 across and 20 to 50 down, grains of 2 pt drifting and swaying through it.
        let area = GlyphParticles.Area(column: 10, row: 20, columns: 20, rows: 30)
        let theme = Self.theme(Self.grains(count: 200, life: 2) {
            $0.area = area
            $0.velocity = [3, 7]
            $0.spread = 2
            $0.sway = .init(amount: 1, period: 1)
        })
        let grid = Self.grid, size = 2.0 * 2
        func pixels(_ cell: Int, _ cells: Int, from: Double) -> Range<Int> {
            Int(((from + Double(cell) * 3) * 2 - size).rounded(.down))..<Int(((from + Double(cell + cells) * 3) * 2 + size).rounded(.up))
        }
        let xs = pixels(grid.canvasColumn + area.column, area.columns, from: grid.left)
        let ys = pixels(grid.canvasRow + area.row, area.rows, from: grid.top)
        var drawn = 0
        for tick in stride(from: 0, to: 48, by: 3) {
            let image = try render(theme, tick: tick)
            for y in 0..<image.height {
                for x in 0..<image.width where Self.redness(Scene.pixel(image, x, y)) > 0 {
                    #expect(xs.contains(x) && ys.contains(y), "tick \(tick): red at (\(x), \(y))")
                    drawn += 1
                }
            }
        }
        #expect(drawn > 0)
    }

    @Test func aFadingFieldIsFainterThanOneThatDoesNot() throws {
        // Small grains over the whole canvas, so few of them overlap.
        let whole = Self.grains(count: 400, life: 2) { $0.free?.size = 1 }
        var fading = whole
        fading.fade = [0.5, 0.5]
        let full = Self.red(try render(Self.theme(whole), tick: 50))
        let faint = Self.red(try render(Self.theme(fading), tick: 50))
        let share = Double(faint) / Double(full)
        #expect(full > 0 && (0.3...0.7).contains(share), "\(faint) of \(full)")
    }

    @Test func grainsDrawNothingWhereTheFadeHasTakenTheCells() throws {
        // A 128-column canvas in a 1 040 pt window with the text's edge at 800 pt: the grid reaches from where the fade
        // begins at 640 pt, pixel 1280, to 800 pt and on to the window's edge. Grains of 4 pt over the whole grid.
        let canvas = GlyphCanvas(columns: 128, rows: 100, anchor: .top)
        let theme = Self.theme(Self.grains(count: 2000, life: 3) { $0.free?.size = 4 }, canvas: canvas)
        for tick in [0, 17, 40] {
            let image = try render(theme, tick: tick, width: 1040, height: 600, textRight: 800)
            #expect(!Scene.any(image, x: 0..<1280, y: 0..<600) { Self.redness($0) > 0 }, "tick \(tick)")
            #expect(Scene.any(image, x: 1280..<1440, y: 0..<600) { Self.redness($0) > 0 }, "tick \(tick)")
        }
    }

    @Test func aGlowingGrainLightsTheDotsItPasses() throws {
        // On the glow tests' 40 × 30 canvas: a still white grain in cell (20, 15), and a grey dot two cells right.
        func theme(_ glow: GlyphEmit?) -> GlyphTheme {
            let grain = Self.grains {
                $0.area = .init(column: 20, row: 15, columns: 1, rows: 1)
                $0.velocity = [0, 0]
                $0.ink = 2
                $0.free?.glow = glow
            }
            return Self.theme(
                grain, canvas: GlyphCanvas(columns: 40, rows: 30, anchor: .top),
                before: [Scene.still("grey", [Glow.dot(22, 15)])], glow: Glow.glow())
        }
        func grey(_ theme: GlyphTheme) throws -> Int {
            Glow.brightness(Glow.centre(try render(theme, tick: 10, width: 960, height: 600, textRight: 720), 22, 15))
        }
        let bare = try grey(theme(nil))
        #expect(bare == Glow.brightness(Glow.grey))
        #expect(try grey(theme(GlyphEmit(strength: 4, reach: .near))) > bare + 30)
    }

    @Test func inLightModeAFieldDrawsHalfItsGrains() throws {
        let theme = Self.theme(Self.grains(count: 400, life: 2) { $0.free?.size = 1 })
        let full = Self.red(try render(theme, tick: 50))
        let light = Self.red(try render(theme, tick: 50, light: true))
        let share = Double(light) / Double(full)
        #expect(full > 0 && (0.4...0.6).contains(share), "\(light) of \(full)")
    }

    @Test func aStillFrameDrawsItsGrainsWhereTheTickPutsThem() throws {
        let theme = Self.theme(Self.grains(count: 300, life: 2) { $0.tail = 3 })
        let moving = try render(theme, tick: 50), still = try render(theme, tick: 50, still: true)
        #expect(Self.red(moving) > 0)
        #expect(still.pixels == moving.pixels)
    }

    @Test func aFieldWithExtremeNumbersDoesNotTrapTheEngine() throws {
        // A field no file can hold: a life far under a tick, a velocity past any float's place, more grains than an
        // integer of 32 bits.
        let field = GlyphParticles(
            count: .max, area: nil, velocity: [1e300, -1e300], spread: 1e300, life: 1e-300, mark: .dot, size: 63, ink: 3,
            over: false, free: .init(size: 2))
        let uniforms = GlyphFields.grains(
            field, count: .max, speed: 1, salt: 0, tick: 100, grid: Self.grid, light: false)
        #expect(uniforms.drawn == GlyphCaps.grains)
        _ = try render(Self.theme(field), tick: 100)
    }
}
