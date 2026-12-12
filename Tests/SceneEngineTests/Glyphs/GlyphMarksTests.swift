import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// The rich marks a glyph theme may put in a cell, a lens, a square and a ring, and a tiled cell, drawn as the app
/// draws them at 2 px/pt, 6 × 6 pixels a cell; and a frame in which none of them shows drawn by today's marks pass.
/// The themes are GlyphSceneTests's: a 20 × 20 canvas anchored top at the window's right edge, ink 0 black, 1 red, 2
/// green, so cell (19, 0) has its top-left pixel at (1914, 0) in a 960 pt window.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphMarksTests {
    typealias Scene = GlyphSceneTests

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(_ scene: GlyphScene, signals: SceneSignals = SceneSignals()) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: scene, frame: Scene.frame(960, 600, textRight: 720, signals: signals), scale: 2,
            renderer: renderer)
    }

    /// A theme of the stills `marks` and the question's and urgency's own, which lie in rows far from row 0.
    static func theme(_ marks: [GlyphEntry]) -> GlyphTheme {
        Scene.theme(stack: marks + [
            Scene.still("q", [Scene.dot(0, 19, ink: 2)], when: ["asking"]),
            Scene.still("alarm", [Scene.dot(1, 19, ink: 2)], when: ["urgent"]),
        ])
    }

    static func put(_ column: Int, _ mark: GlyphMark, size: Int, ink: Int, ground: Int = 0, tile: Bool = false)
        -> GlyphCell
    {
        .put(column: column, row: 0, mark: mark, size: size, ink: ink, through: 0, ground: ground, tile: tile)
    }

    static func isRed(_ c: RGB) -> Bool { c.r > 200 && c.g < 40 && c.b < 40 }
    static func brightness(_ c: RGB) -> Int { Int(c.r) + Int(c.g) + Int(c.b) }

    @Test func aLensLiesAlongItsAngle() throws {
        // The cell's centre is the point (1917, 3), a corner between pixels; "right" is the pixel just above the
        // centre's row whose right edge lies 2 px right of it, "above" the one just right of its column whose top edge
        // lies 2 px above it.
        func image(angle: Double) throws -> RGBAImage {
            let lens = Self.put(19, .lens, size: GlyphMark.lensSize(angle: angle, weight: 3), ink: 1)
            return try render(GlyphScene(theme: Self.theme([Scene.still("lens", [lens])]), world: { WorldInputs() }))
        }
        let flat = try image(angle: 0)
        #expect(Self.isRed(Scene.pixel(flat, 1918, 2)))
        #expect(!Self.isRed(Scene.pixel(flat, 1917, 1)))
        let upright = try image(angle: .pi / 2)
        #expect(!Self.isRed(Scene.pixel(upright, 1918, 2)))
        #expect(Self.isRed(Scene.pixel(upright, 1917, 1)))
    }

    @Test func aTileKeepsItsOwnGroundAndItsJointIsDarker() throws {
        // A red tile at column 18 and a green one at 19, their grounds their whole ink, no mark.
        let tiles = [
            Self.put(18, .none, size: 0, ink: 1, ground: 7, tile: true),
            Self.put(19, .none, size: 0, ink: 2, ground: 7, tile: true),
        ]
        let image = try render(GlyphScene(theme: Self.theme([Scene.still("tiles", tiles)]), world: { WorldInputs() }))
        let red = Scene.middle(image, cellAt: 1908, 0), green = Scene.middle(image, cellAt: 1914, 0)
        #expect(red == Scene.red)
        #expect(green == Scene.green)
        // The last pixel of the red tile, on the edge it shares with the green one.
        let joint = Scene.pixel(image, 1913, 3)
        #expect(Self.brightness(joint) < Self.brightness(Scene.red))
        #expect(Self.brightness(joint) < Self.brightness(Scene.green))
    }

    @Test func aRingIsHollowAndASquareIsFilled() throws {
        let marks = [Self.put(17, .ring, size: 63, ink: 1), Self.put(19, .square, size: 63, ink: 1)]
        let image = try render(GlyphScene(theme: Self.theme([Scene.still("marks", marks)]), world: { WorldInputs() }))
        #expect(Scene.middle(image, cellAt: 1902, 0) == Scene.black)
        #expect(Scene.middle(image, cellAt: 1914, 0) == Scene.red)
        // The ring itself is drawn: its stroke lies half a cell's radius out from its centre.
        #expect(Self.isRed(Scene.pixel(image, 1902 + 5, 3)))
    }

    @Test func aFrameWhereNoNewMarkShowsIsDrawnByTodaysMarksPass() throws {
        let lens = Self.put(19, .lens, size: GlyphMark.lensSize(angle: 0, weight: 1), ink: 1)
        let theme = Scene.theme(stack: [
            Scene.still("mark", [Scene.dot(18, 0, ink: 1)]),
            Scene.still("q", [lens], when: ["asking"]),
            Scene.still("alarm", [Scene.dot(1, 19, ink: 2)], when: ["urgent"]),
        ])
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        _ = try render(scene)
        #expect(scene.stats(view: 1)?.richMarks == false)
        _ = try render(scene, signals: Scene.asking)
        #expect(scene.stats(view: 1)?.richMarks == true)
    }

    @Test func aFrameWhereALensParticleShowsIsDrawnByTheRichMarksPass() throws {
        let rain = GlyphParticles(
            count: 40, area: nil, velocity: [0, 6], spread: 0, life: 2, mark: .lens,
            size: GlyphMark.lensSize(angle: 0, weight: 1), ink: 1, over: true)
        let scene = GlyphScene(
            theme: Self.theme([Scene.still("mark", [Scene.dot(18, 0, ink: 1)]),
                               .field(name: "drops", .particles(rain), when: ["asking"], follows: [])]),
            world: { WorldInputs() })
        _ = try render(scene)
        #expect(scene.stats(view: 1)?.richMarks == false)
        _ = try render(scene, signals: Scene.asking)
        #expect(scene.stats(view: 1)?.richMarks == true)
    }
}
