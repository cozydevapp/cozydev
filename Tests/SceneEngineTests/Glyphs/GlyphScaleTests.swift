import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph scene drawn at its window's scale: a larger window shows the same picture larger, every kind of thing lies
/// over the cell it was laid on at every scale, the fade toward the text is 160 screen points wide and nothing is drawn
/// left of it, and a view whose size or screen crosses a step of the scale draws what a fresh scene draws. The themes
/// are made here and need no bake. `small` is 960 × 600 with the text to 720 (scale 1), `double` 1 920 × 1 200 with
/// it to 1 440 (scale 2).
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphScaleTests {
    typealias Scene = GlyphSceneTests
    typealias Free = GlyphFreeTests
    typealias Glow = GlyphGlowTests
    typealias Cloud = GlyphCloudSceneTests
    typealias Waves = GlyphWavesTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    struct Window {
        let width: Int, height: Int, textRight: Double

        init(_ width: Int, _ height: Int, _ textRight: Double) {
            self.width = width
            self.height = height
            self.textRight = textRight
        }

        /// In screen points: where the scene's area begins, and the fade 160 left of it, as the design lays them.
        func sceneLeft(scale: Double) -> Double {
            Double(width) - min(Double(width) - textRight, max(512, 240 * scale))
        }
    }

    static let small = Window(960, 600, 720), double = Window(1920, 1200, 1440)

    /// The scales the placement test draws at, each with a window whose fit it is.
    enum Scaled: CaseIterable, CustomTestStringConvertible {
        case fiveSixths, one, oneAndAHalf, two

        var scale: Double { [5.0 / 6, 1, 1.5, 2][index] }
        var window: Window {
            [Window(960, 510, 758), GlyphScaleTests.small, Window(1200, 910, 835), GlyphScaleTests.double][index]
        }
        private var index: Int { Self.allCases.firstIndex(of: self)! }
        var testDescription: String { "scale \(scale)" }
    }

    static func frame(
        _ window: Window, tick: Int = 0, still: Bool = false, signals: SceneSignals = SceneSignals(), view: Int = 1
    ) -> SceneFrame {
        Scene.frame(
            window.width, window.height, textRight: window.textRight, tick: tick, still: still, signals: signals,
            view: view)
    }

    func render(_ scene: GlyphScene, _ frame: SceneFrame, pixelsPerPoint: Int = 2) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: pixelsPerPoint, renderer: renderer)
    }

    func render(_ theme: GlyphTheme, _ window: Window, tick: Int = 0) throws -> RGBAImage {
        try render(GlyphScene(theme: theme, world: { WorldInputs() }), Self.frame(window, tick: tick))
    }

    static func channel(_ image: RGBAImage, _ x: Int, _ y: Int, _ c: Int) -> Int {
        Int(image.pixels[(y * image.width + x) * 4 + c])
    }

    // MARK: The same picture, larger

    /// A pond's water, under a still of dots on their ground and a loop of a dot going round, on an 80 × 200 canvas
    /// anchored top.
    static var pictured: GlyphTheme {
        var theme = Waves.theme()
        let still = (20..<60).flatMap { row in
            (10..<70).map { column in
                GlyphCell.put(column: column, row: row, mark: .dot, size: 40, ink: 4, through: 0, ground: 3)
            }
        }
        let loop = GlyphEntry.layer(GlyphLayer(
            name: "round", kind: .loop, every: 2, frames: (0..<8).map { GlyphFrame(first: $0, shades: 0, puts: 1) },
            cells: Scene.cells((0..<8).map { Scene.dot(40 + $0, 80 + $0 % 3, ink: 4) })))
        theme.stack += [Scene.still("ground", still), loop]
        return theme
    }

    @Test func aThemeInADoubleWindowIsTheSamePictureTwiceAsLarge() throws {
        let small = try render(Self.pictured, Self.small, tick: 30)
        let double = try render(Self.pictured, Self.double, tick: 30)
        // The core: 240 × 600 of the theme's points at the right edge and the top, 480 × 1 200 pixels in `small`.
        let a = small.pixels, b = double.pixels
        var sum = 0, far = 0, count = 0
        for y in 0..<1200 {
            for x in 0..<480 {
                var apart = 0
                for c in 0..<3 {
                    let i = (y * 1920 + 1440 + x) * 4 + c, j = (2 * y * 3840 + 2880 + 2 * x) * 4 + c
                    let four = Int(b[j]) + Int(b[j + 4]) + Int(b[j + 3840 * 4]) + Int(b[j + 3840 * 4 + 4])
                    let d = abs(Int(a[i]) * 4 - four)
                    sum += d
                    apart = max(apart, d)
                }
                if apart > 24 * 4 { far += 1 }
                count += 1
            }
        }
        let mean = Double(sum) / Double(count * 3 * 4)
        #expect(mean <= 6, "the mean differs by \(mean) levels")
        #expect(far * 50 <= count, "\(far) of \(count) pixels differ by more than 24 levels")
    }

    // MARK: Where a thing lies

    enum Thing: CaseIterable {
        case freeMark, cloudPoint, grain, light
    }

    /// The cell everything is laid on: (60, 50) of an 80 × 200 canvas, its centre 181.5 × 151.5 of the theme's points.
    static let cell = (column: 60, row: 50)
    static let centre = (x: 181.5, y: 151.5)

    /// A theme of the thing on its cell, and the same theme without it.
    static func themes(_ thing: Thing) -> (with: GlyphTheme, bare: GlyphTheme) {
        let canvas = Cloud.canvas
        func made(_ stack: [GlyphEntry], glow: GlyphGlow? = nil) -> GlyphTheme {
            var theme = Scene.theme(canvas: canvas, stack: stack)
            theme.glow = glow
            return theme
        }
        switch thing {
        case .freeMark:
            let mark = Free.mark(centre.x, centre.y, width: 240, size: 2, ink: 1)
            return (made([Free.free("motes", [mark])]), made([]))
        case .cloudPoint:
            // The camera lands the world's origin on the cell's centre.
            let camera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [centre.x, centre.y])
            return (made([Cloud.cloud([Cloud.point(0, 0, 0, size: 2)], fog: Cloud.clear, camera: camera)]), made([]))
        case .grain:
            let field = GlyphParticles(
                count: 1, area: .init(column: cell.column, row: cell.row, columns: 1, rows: 1), velocity: [0, 0],
                spread: 0, life: 1000, mark: .dot, size: 63, ink: 1, over: false, free: .init(size: 2))
            return (made([.field(name: "grains", .particles(field), when: [], follows: [])]), made([]))
        case .light:
            let glow = Glow.glow(near: 12)
            return (made([Glow.lamp(cell.column, cell.row)], glow: glow), made([], glow: glow))
        }
    }

    /// Where the thing was laid, in the theme's points from the canvas's top-left: the cell's centre, and for the grain
    /// its place in the cell, as the walk the shader repeats puts it.
    static func laid(_ thing: Thing, theme: GlyphTheme) -> (x: Double, y: Double) {
        guard thing == .grain, case .field(_, .particles(let field), _, _) = theme.stack[0] else { return centre }
        let grid = GlyphGrid(
            width: small.width, height: small.height, textRight: small.textRight, canvas: theme.canvas,
            pixelsPerPoint: 2)
        var at: (x: Double, y: Double) = (.nan, .nan)
        GlyphFields.walk(field, count: 1, speed: 1, salt: 0, tick: 0, grid: grid) {
            at = (($0.x - Double(grid.canvasColumn)) * 3, ($0.y - Double(grid.canvasRow)) * 3)
        }
        return at
    }

    /// The weighted centre of what `image` draws over `bare` within `reach` pixels of `near`, in pixels.
    static func centreDrawn(_ image: RGBAImage, over bare: RGBAImage, near: (x: Double, y: Double), reach: Int)
        -> (x: Double, y: Double)?
    {
        let a = image.pixels, b = bare.pixels
        var sx = 0.0, sy = 0.0, sw = 0.0
        let x0 = max(Int(near.x) - reach, 0), x1 = min(Int(near.x) + reach, image.width - 1)
        let y0 = max(Int(near.y) - reach, 0), y1 = min(Int(near.y) + reach, image.height - 1)
        for y in y0...y1 {
            for x in x0...x1 {
                let i = (y * image.width + x) * 4
                let w = max(Int(a[i]) - Int(b[i]), 0) + max(Int(a[i + 1]) - Int(b[i + 1]), 0)
                    + max(Int(a[i + 2]) - Int(b[i + 2]), 0)
                guard w > 0 else { continue }
                sx += Double(w) * (Double(x) + 0.5)
                sy += Double(w) * (Double(y) + 0.5)
                sw += Double(w)
            }
        }
        return sw > 0 ? (sx / sw, sy / sw) : nil
    }

    @Test(arguments: Thing.allCases, Scaled.allCases)
    func aFreeMarkACloudPointAGrainAndALightLieOverTheSameCellAtEveryScale(_ thing: Thing, _ scaled: Scaled) throws {
        let s = scaled.scale, window = scaled.window
        let themes = Self.themes(thing)
        let put = Scene.theme(canvas: Cloud.canvas, stack: [Scene.still("put", [Scene.dot(60, 50, ink: 1)])])
        let empty = Scene.theme(canvas: Cloud.canvas, stack: [])
        let scene = GlyphScene(theme: themes.with, world: { WorldInputs() })
        let image = try render(scene, Self.frame(window))
        #expect(scene.stats(view: 1)?.scale == s, "the window's fit")
        let bare = try render(themes.bare, window)
        let placed = try render(put, window), unplaced = try render(empty, window)

        // In the image's pixels: 2 a point, `s` points a theme point; the canvas's right edge is the window's.
        let canvasWidth = 240.0
        func pixel(_ at: (x: Double, y: Double)) -> (x: Double, y: Double) {
            (Double(image.width) - (canvasWidth - at.x) * s * 2, at.y * s * 2)
        }
        // Back to the theme's points times two, measured from the right edge and the top.
        func unscaled(_ p: (x: Double, y: Double)) -> (fromRight: Double, down: Double) {
            ((Double(image.width) - p.x) / s, p.y / s)
        }
        let laid = Self.laid(thing, theme: themes.with)
        let reach = Int(((thing == .light ? 40 : 10) * s * 2).rounded(.up))
        let drawn = try #require(Self.centreDrawn(image, over: bare, near: pixel(laid), reach: reach), "nothing drawn")
        let wanted = ((canvasWidth - laid.x) * 2, laid.y * 2)
        let got = unscaled(drawn)
        #expect(
            abs(got.fromRight - wanted.0) <= 0.5 && abs(got.down - wanted.1) <= 0.5,
            "\(thing) at \(got), laid at \(wanted)")

        let cellCentre = ((canvasWidth - Self.centre.x) * 2, Self.centre.y * 2)
        let putDrawn = try #require(
            Self.centreDrawn(placed, over: unplaced, near: pixel(Self.centre), reach: reach), "no put drawn")
        let putAt = unscaled(putDrawn)
        #expect(
            abs(putAt.fromRight - cellCentre.0) <= 0.5 && abs(putAt.down - cellCentre.1) <= 0.5,
            "the put at \(putAt), its cell's centre at \(cellCentre)")
    }

    // MARK: The fade

    /// Inks black, red, green and white: cells of dots all over a 128 × 200 canvas, free marks of 32 pt in five rows
    /// from its right edge to 511 pt left of it, two a point, grains all over the grid, a cloud whose points reach across the canvas, and
    /// a lamp whose glow lights them.
    static var crowded: GlyphTheme {
        let canvas = GlyphCanvas(columns: 128, rows: 200, anchor: .top)
        let cells = (0..<60).flatMap { row in (0..<128).map { Scene.dot($0, row, ink: 1) } }
        // Thick toward the fade: a mark kept there by its number reaches 16 pt toward the text.
        let marks = [100.0, 200, 300, 400, 500].flatMap { y in
            stride(from: 0.0, through: 511, by: 0.5).map {
                GlyphFreeMark(
                    fromRight: $0, y: y, size: 32, mark: .dot, angle: 0, ink: 3, alpha: 1, add: false, weight: 3)
            }
        }
        let grains = GlyphParticles(
            count: 300, area: nil, velocity: [0, 0], spread: 0, life: 1000, mark: .dot, size: 63, ink: 2, over: false,
            free: .init(size: 8))
        let camera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [192, 450])
        let points = stride(from: -6.4, through: 6.4, by: 0.1).map { Cloud.point($0, 0, 0, size: 4, ink: 1) }
        var theme = Scene.theme(
            canvas: canvas,
            stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: [Scene.black, Scene.red, Scene.green, .init(r: 255, g: 255, b: 255)])],
            stack: [
                Scene.still("dots", cells),
                .field(name: "grains", .particles(grains), when: [], follows: []),
                Free.free("motes", marks),
                Cloud.cloud(points, fog: Cloud.clear, camera: camera),
                Glow.lamp(100, 30),
            ])
        theme.glow = Glow.glow(near: 12)
        return theme
    }

    @Test(arguments: [(Window(960, 510, 758), 5.0 / 6), (Window(1200, 910, 835), 1.5), (Window(1600, 1430, 1030), 7.0 / 3)])
    func nothingIsDrawnLeftOfTheFadeInAScaledFrame(_ window: Window, _ scale: Double) throws {
        let scene = GlyphScene(theme: Self.crowded, world: { WorldInputs() })
        let image = try render(scene, Self.frame(window, tick: 12))
        #expect(scene.stats(view: 1)?.scale == scale, "the window's fit")
        let fadeStart = Int(((window.sceneLeft(scale: scale) - 160) * 2).rounded(.down))
        let pixels = image.pixels
        var drawn: (x: Int, y: Int)?
        for y in 0..<image.height where drawn == nil {
            let row = y * image.width * 4
            for x in 0..<fadeStart where pixels[row + 4 * x] | pixels[row + 4 * x + 1] | pixels[row + 4 * x + 2] != 0 {
                drawn = (x, y)
                break
            }
        }
        #expect(drawn == nil, "drawn at pixel \(drawn.map { "\($0)" } ?? ""), left of the fade at \(fadeStart)")
        // The theme draws right of it.
        let shown = (fadeStart..<image.width).contains { x in Self.channel(image, x, 100, 0) != 0 }
        #expect(shown, "nothing drawn right of the fade")
    }

    @Test func theFadeIsAsWideOnTheScreenAtEveryScale() throws {
        // Every cell of the canvas its ground in a grey and no mark, so a pixel is the fade's level of the grey.
        let grey = RGB(r: 100, g: 100, b: 100)
        let cells = (0..<200).flatMap { row in
            (0..<128).map {
                GlyphCell.put(column: $0, row: row, mark: .none, size: 0, ink: 1, through: 0, ground: 7)
            }
        }
        let theme = Scene.theme(
            canvas: GlyphCanvas(columns: 128, rows: 200, anchor: .top),
            stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: [Scene.black, grey])],
            stack: [Scene.still("flat", cells)])
        let small = try render(theme, Self.small), double = try render(theme, Self.double)
        // Leftward from the scene's left edge (720 and 1 440 pt), in screen points, on the row 50 pt down; the canvas
        // covers 144 pt of the fade in `small`.
        var worst = (point: 0.0, apart: 0)
        for step in 1..<280 {
            let k = Double(step) / 2
            let a = Self.channel(small, Int((720 - k) * 2), 100, 0), b = Self.channel(double, Int((1440 - k) * 2), 100, 0)
            if abs(a - b) > worst.apart { worst = (k, abs(a - b)) }
        }
        #expect(worst.apart <= 2, "\(worst.point) pt left of the scene the levels differ by \(worst.apart)")
    }

    // MARK: A view across a step

    @Test func aViewResizedAcrossAStepDrawsWhatAFreshSceneDraws() throws {
        let scene = GlyphScene(theme: Self.pictured, world: { WorldInputs() })
        for (i, window) in [Self.small, Self.double, Self.small].enumerated() {
            let drawn = try render(scene, Self.frame(window, tick: i))
            let fresh = try render(GlyphScene(theme: Self.pictured, world: { WorldInputs() }), Self.frame(window, tick: i))
            #expect(drawn == fresh, "frame \(i), \(window.width) × \(window.height)")
        }
    }

    @Test func aViewMovedToAScreenWithFewerPixelsDrawsWhatAFreshSceneDraws() throws {
        // 960 × 900 with the text to 680: 7/6 on a screen of 2 pixels a point, 1 on a screen of 1.
        let window = Window(960, 900, 680)
        let scene = GlyphScene(theme: Self.pictured, world: { WorldInputs() })
        _ = try render(scene, Self.frame(window), pixelsPerPoint: 2)
        #expect(scene.stats(view: 1)?.scale == 7.0 / 6)
        let moved = try render(scene, Self.frame(window, tick: 1), pixelsPerPoint: 1)
        #expect(scene.stats(view: 1)?.scale == 1)
        let fresh = try render(
            GlyphScene(theme: Self.pictured, world: { WorldInputs() }), Self.frame(window, tick: 1), pixelsPerPoint: 1)
        #expect(moved == fresh)
    }

    @Test func aStillSceneResizedAcrossAStepIsDrawnAtItsNewScale() throws {
        let scene = GlyphScene(theme: Scene.flat(), world: { WorldInputs() })
        let small = Self.frame(Self.small, still: true, signals: Scene.asking)
        let double = Self.frame(Self.double, still: true, signals: Scene.asking)
        let first = scene.revision(layer: 0, frame: small)
        _ = try render(scene, small)
        let second = scene.revision(layer: 0, frame: double)
        #expect(first != second, "a still frame's revision across a step")
        let still = try render(scene, double)
        let moving = try render(
            GlyphScene(theme: Scene.flat(), world: { WorldInputs() }), Self.frame(Self.double, signals: Scene.asking))
        // The question's dot, cell (19, 1): 12 pixels a cell at scale 2.
        let at = (x: 3840 - 6, y: 12 + 6)
        #expect(Scene.pixel(moving, at.x, at.y) == Scene.green, "the moving scene's question")
        #expect(Scene.pixel(still, at.x, at.y) == Scene.green, "the still scene's question")
    }

    @Test func theSceneSaysItsScale() throws {
        let scene = GlyphScene(theme: Scene.flat(), world: { WorldInputs() })
        _ = try render(scene, Self.frame(Self.double))
        let state = try #require(scene.state(view: 1))
        #expect(state.contains("scale 2"), "\(state)")
        #expect(state.contains("density 1"), "\(state)")
    }
}
