import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A light cell, drawn as the app draws it at 2 px/pt, 6 × 6 pixels a cell: it adds its ink to the ink and ground under
/// it and lets the mark stand, from a still's plate and from a loop's frame; and a shade pass leaves it alone. The
/// themes are GlyphSceneTests's 20 × 20 canvas anchored top at the window's right edge, so cell (19, 0) has its top-left
/// pixel at (1914, 0) in a 960 pt window.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphLightCellTests {
    typealias Scene = GlyphSceneTests

    static let darkRed = RGB(r: 120, g: 0, b: 0), blue = RGB(r: 0, g: 0, b: 255)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    func render(_ theme: GlyphTheme) throws -> RGBAImage {
        try OffscreenRender.render(
            glyphs: GlyphScene(theme: theme, world: { WorldInputs() }),
            frame: Scene.frame(960, 600, textRight: 720), scale: 2, renderer: renderer)
    }

    /// A layer of one frame, its shades and lights first and then its puts, as a frame keeps them.
    static func layer(_ name: String, _ kind: GlyphLayer.Kind, _ list: [GlyphCell]) -> GlyphEntry {
        let shades = list.filter(\.isShade)
        return .layer(GlyphLayer(
            name: name, kind: kind, every: 1,
            frames: [GlyphFrame(first: 0, shades: shades.count, puts: list.count - shades.count)],
            cells: Scene.cells(shades + list.filter { !$0.isShade })))
    }

    /// Inks black, dark red, blue, red; `entries` over the question's and urgency's stills, which lie far from row 0.
    static func theme(_ entries: [GlyphEntry]) -> GlyphTheme {
        Scene.theme(
            stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: [Scene.black, darkRed, blue, Scene.red])],
            stack: entries + [
                Scene.still("q", [Scene.dot(0, 19, ink: 3)], when: ["asking"]),
                Scene.still("alarm", [Scene.dot(1, 19, ink: 3)], when: ["urgent"]),
            ])
    }

    @Test(arguments: [GlyphLayer.Kind.still, .loop])
    func aLightAddsItsInkToWhatLiesUnderAndTheMarkStands(kind: GlyphLayer.Kind) throws {
        // A dark red dot whose ground is half its ink, and a blue light of full strength on its cell from a later layer.
        let dot = GlyphCell.put(column: 19, row: 0, mark: .dot, size: 63, ink: 1, through: 0, ground: 4)
        let light = GlyphCell.light(column: 19, row: 0, ink: 2, strength: 255, lays: true)
        let image = try render(Self.theme([Scene.still("dot", [dot]), Self.layer("lamp", kind, [light])]))
        let centre = Scene.middle(image, cellAt: 1914, 0)
        #expect(abs(Int(centre.r) - Int(Self.darkRed.r)) <= 1)
        #expect(centre.b > 200)
        // The cell's top-right pixel lies off the dot, and its ground is the cell's own: the canvas ends right and
        // above it.
        let corner = Scene.pixel(image, 1919, 0)
        #expect(corner.r < centre.r)
        #expect(corner.b > 200)
    }

    @Test(arguments: [GlyphLayer.Kind.still, .loop])
    func aLightIsNotReadAsAShade(kind: GlyphLayer.Kind) throws {
        // A red still, its ground its whole ink, under a layer that holds one blue light on its cell and nothing else.
        let red = Scene.still("red", [.put(column: 19, row: 0, mark: .none, size: 0, ink: 3, through: 0, ground: 7)])
        let light = GlyphCell.light(column: 19, row: 0, ink: 2, strength: 255, lays: true)
        let bare = Scene.middle(try render(Self.theme([red])), cellAt: 1914, 0)
        let lit = Scene.middle(try render(Self.theme([red, Self.layer("lamp", kind, [light])])), cellAt: 1914, 0)
        #expect(bare.r > 200)
        #expect(lit.r == bare.r)
    }
}
