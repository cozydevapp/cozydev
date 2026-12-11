import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// The tone and the particles: a tone runs from its ramp's first step to its last along its direction, and particles
/// are a pure function of their number and the scene's tick, keep to their area and show only while their condition
/// holds.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFieldsTests {
    static let black = RGB(r: 0, g: 0, b: 0), red = RGB(r: 255, g: 0, b: 0), green = RGB(r: 0, g: 255, b: 0)
    static let white = RGB(r: 255, g: 255, b: 255)
    /// 2026-12-12 at noon in Stockholm (CET), where the default world stands.
    static let noon = Date(timeIntervalSince1970: 1_797_073_200)
    static let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: .top)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// A theme of the given stack on an 80 × 200 canvas anchored top; ink 0 is black, then red, green and white.
    static func theme(_ stack: [GlyphEntry]) -> GlyphTheme {
        GlyphTheme(
            name: "fields", title: "Fields", author: "test", license: "MIT", version: "1", canvas: canvas,
            rim: [RimStop(elevation: 0, alpha: 0.5)],
            inks: GlyphInks(stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: [black, red, green, white])]),
            stack: stack)
    }

    /// White dots falling and drifting, in the whole scene or in `area`.
    static func particles(
        area: GlyphParticles.Area? = nil, count: Int = 300, when: [String] = []
    ) -> GlyphEntry {
        .field(
            name: "drops",
            .particles(GlyphParticles(
                count: count, area: area, velocity: [3, 20], spread: 4, life: 1.5, mark: .dot, size: 63, ink: 3,
                over: true)),
            when: when, follows: [])
    }

    static func frame(tick: Int, width: Int = 960, height: Int = 600, textRight: Double = 720) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: Double(tick) / 24, date: noon, still: false, light: false, view: 1,
            signals: SceneSignals(), textRight: textRight)
    }

    func render(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
    }

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> RGB {
        let i = (y * image.width + x) * 4
        return RGB(r: image.pixels[i], g: image.pixels[i + 1], b: image.pixels[i + 2])
    }

    /// The pixels that are not ink 0, inside the box (in pixels) and outside it.
    static func lit(_ image: RGBAImage, box: (x: Range<Int>, y: Range<Int>) = (0..<0, 0..<0)) -> (inside: Int, outside: Int) {
        var inside = 0, outside = 0
        image.pixels.withUnsafeBytes { raw in
            // A pixel's four bytes as one word: ink 0 is black, so a lit pixel has a colour byte set.
            let words = raw.bindMemory(to: UInt32.self)
            for i in words.indices where words[i].littleEndian & 0x00ff_ffff != 0 {
                let x = i % image.width, y = i / image.width
                if box.x.contains(x) && box.y.contains(y) { inside += 1 } else { outside += 1 }
            }
        }
        return (inside, outside)
    }

    /// The pixels that are not ink 0.
    static func lit(_ image: RGBAImage) -> Int { lit(image, box: (0..<0, 0..<0)).outside }

    static func world(code: Int) -> WorldInputs {
        var inputs = WorldInputs()
        inputs.weather = Weather(temperature: 8, code: code, cloudCover: 80, wind: 3)
        inputs.weatherAt = noon
        return inputs
    }

    // MARK: Particles

    @Test func aParticleIsWhereItWasWhenTheSameTickIsDrawnAgain() throws {
        let fresh = GlyphScene(theme: Self.theme([Self.particles()]), world: { WorldInputs() })
        let first = try render(fresh, Self.frame(tick: 100))
        try #require(Self.lit(first) > 0, "no particle was drawn")
        // A scene that has drawn other ticks first, one later and one earlier, keeps nothing of them.
        let used = GlyphScene(theme: Self.theme([Self.particles()]), world: { WorldInputs() })
        _ = try render(used, Self.frame(tick: 260))
        _ = try render(used, Self.frame(tick: 37))
        let again = try render(used, Self.frame(tick: 100))
        let same = first.pixels == again.pixels
        #expect(same)
    }

    @Test func rainFallsOnlyWhileItRains() throws {
        let theme = Self.theme([Self.particles(when: ["rain"])])
        let clear = try render(GlyphScene(theme: theme, world: { Self.world(code: 0) }), Self.frame(tick: 30))
        #expect(Self.lit(clear) == 0)
        let rain = try render(GlyphScene(theme: theme, world: { Self.world(code: 61) }), Self.frame(tick: 30))
        #expect(Self.lit(rain) > 0)
    }

    @Test func particlesKeepToTheirArea() throws {
        let area = GlyphParticles.Area(column: 60, row: 50, columns: 10, rows: 10)
        let scene = GlyphScene(theme: Self.theme([Self.particles(area: area, count: 40)]), world: { WorldInputs() })
        // A small window, the grid all scene and no fade, so 48 frames are drawn quickly.
        let grid = GlyphGrid(width: 480, height: 300, textRight: 0, canvas: Self.canvas)
        // The area's box in pixels at 2 px/pt.
        let x0 = Int((grid.left + Double(grid.canvasColumn + area.column) * GlyphGrid.cell) * 2)
        let y0 = Int((grid.top + Double(grid.canvasRow + area.row) * GlyphGrid.cell) * 2)
        let box = (x: x0..<(x0 + area.columns * 6), y: y0..<(y0 + area.rows * 6))
        var inside = 0
        for tick in 0..<48 {
            let lit = Self.lit(try render(scene, Self.frame(tick: tick, width: 480, height: 300, textRight: 0)), box: box)
            inside += lit.inside
            #expect(lit.outside == 0, "tick \(tick): \(lit.outside) pixels of the particles outside their area")
        }
        #expect(inside > 0)
    }

    @Test func aLifeTooShortForTheReaderStillDoesNotStopTheEngine() {
        // A bug a review found: a tiny life counted more lives than a number holds, and the conversion trapped.
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Self.canvas)
        var places: [UInt32] = []
        for life in [1e-300, 1e-15] {
            let field = GlyphParticles(
                count: 16, area: nil, velocity: [0, 1], spread: 0, life: life, mark: .dot, size: 63, ink: 3, over: false)
            // Three hours of the scene's seconds.
            GlyphFields.particles(field, count: 16, speed: 1, salt: 0, tick: 24 * 3 * 3600, grid: grid, into: &places)
            #expect(places.count <= 16)
        }
    }

    // MARK: Tone

    @Test func aToneRunsFromItsFirstInkToItsLast() throws {
        let tone = GlyphTone(
            from: .top, length: Double(Self.canvas.rows),
            ramp: [.init(at: 0, ink: 1, mark: .dot, size: 63), .init(at: 0.5, ink: 2, mark: .dot, size: 63)])
        let scene = GlyphScene(
            theme: Self.theme([.field(name: "sky", .tone(tone), when: [], follows: [])]), world: { WorldInputs() })
        let image = try render(scene, Self.frame(tick: 0))
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Self.canvas)
        // The middle pixel of each canvas column's cell in the top row and in the last, right of the fade.
        var tops: [RGB] = [], lasts: [RGB] = []
        for column in 0..<Self.canvas.columns {
            let x = Int((grid.left + Double(grid.canvasColumn + column) * GlyphGrid.cell) * 2) + 3
            tops.append(Self.pixel(image, x, Int(grid.top * 2) + 3))
            lasts.append(Self.pixel(image, x, Int((grid.top + Double(Self.canvas.rows - 1) * GlyphGrid.cell) * 2) + 3))
        }
        #expect(tops.allSatisfy { $0 == Self.red }, "the top row: \(Set(tops.map { "\($0)" }))")
        #expect(lasts.allSatisfy { $0 == Self.green }, "the last row: \(Set(lasts.map { "\($0)" }))")
    }
}
