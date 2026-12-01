import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A sprites item that says so fades toward the text's edge (`LayerItem.fade`): each test renders a flat sky plate
/// and over it one sprites item, a box 200 scene pixels wide in one ink spanning x 640...840, at 960 × 600.
@Suite struct ItemFadeShaderTests {
    static let width = 960, height = 600
    /// The horizon is 0.3 of the height: row 600 − 180.
    static let horizonRow = 420
    static let sky = 0, sprites = 1
    /// The row through the middle of the box.
    static let row = 130
    /// Opaque 110 points right of the text, nought a tenth of the text's width left of it: at a text edge of 720
    /// the ramp runs from 648 to 830.
    static let fade = ItemFade(solid: 110, gone: 0.1)
    static let date = Date(timeIntervalSince1970: 1_792_400_000)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// Ink 1 red, the box's; ink 2 blue, the sky's: the ink's share of a pixel is its red over 255.
    static let palette = Palette(stops: [PaletteStop(elevation: 0, colors: ["#ff0000", "#0000ff"])])

    static func doc(fade: ItemFade?) -> SceneDoc {
        SceneDoc(
            name: "fade", title: "Fade", author: "cozydev", version: "1", license: "MIT", horizon: 0.3,
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 15, alpha: 0.9)], palettes: ["p": palette],
            plates: [
                "sky": Plate(
                    palette: "p", width: width, height: height,
                    shapes: [Shape(geometry: .box(x: 0, y: 0, w: Double(width), h: Double(height)), ink: 2)])
            ],
            sprites: [
                "box": Flipbook(
                    palette: "p", width: 200, height: 20,
                    frames: [[Shape(geometry: .box(x: 0, y: 0, w: 200, h: 20), ink: 1)]], fps: 1)
            ],
            places: ["home": Anchor(x: 20, y: 0)],
            alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(
                    name: "sky", kind: .plates, cadence: 0,
                    items: [LayerItem(id: "sky", plate: "sky", anchor: Anchor(x: 0, y: horizonRow))]),
                LayerDoc(
                    name: "sprites", kind: .sprites, cadence: 1,
                    items: [LayerItem(id: "box", sprite: "box", anchor: Anchor(x: 640, y: horizonRow - row + 10), fade: fade)]),
                LayerDoc(name: "man", kind: .man, cadence: 1),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
            ])
    }

    func render(fade: ItemFade?, textRight: Double?) throws -> RGBAImage {
        let data = try JSONEncoder().encode(Self.doc(fade: fade))
        let read = try SceneDocReader.read(data).get()
        let scene = DocScene(doc: read, world: { WorldInputs() }, pinnedDate: { Self.date })
        try scene.prepare(renderer)
        return OffscreenRender.render(
            scene, renderer: renderer, width: Self.width, height: Self.height,
            frame: { _ in
                SceneFrame(
                    width: Self.width, height: Self.height, time: 1, date: Self.date, still: false, light: false, view: 1,
                    textRight: textRight)
            },
            layers: [Self.sky, Self.sprites])
    }

    static func rgb(_ image: RGBAImage, _ x: Int, _ y: Int) -> SIMD3<Double> {
        let i = (y * image.width + x) * 4
        return SIMD3(Double(image.pixels[i]), Double(image.pixels[i + 1]), Double(image.pixels[i + 2])) / 255
    }

    /// The ink's share of a pixel between the sky (0) and the ink (1).
    static func share(_ image: RGBAImage, _ x: Int) -> Double { rgb(image, x, row).x }

    @Test func anItemFadesTowardTheTextsEdge() throws {
        let image = try render(fade: Self.fade, textRight: 720)
        let ink = SIMD3(1.0, 0, 0), sky = SIMD3(0.0, 0, 1)
        #expect(Self.rgb(image, 835, Self.row) == ink, "x 835 \(Self.rgb(image, 835, Self.row))")
        #expect(Self.rgb(image, 644, Self.row) == sky, "x 644 \(Self.rgb(image, 644, Self.row))")
        let half = Self.rgb(image, 739, Self.row)
        for channel in 0..<3 {
            #expect(abs(half[channel] - (ink[channel] + sky[channel]) / 2) <= 0.03, "x 739 \(half)")
        }
    }

    @Test func theNoseFadesBeforeTheTail() throws {
        let image = try render(fade: Self.fade, textRight: 720)
        for x in 641..<840 {
            #expect(Self.share(image, x - 1) <= Self.share(image, x), "x \(x - 1) has more ink than x \(x)")
        }
        #expect(Self.share(image, 820) - Self.share(image, 660) >= 0.5)
    }

    /// The window's own right edge as the text's, and no edge at all: no strip, so the item is drawn whole.
    @Test(arguments: [960.0, nil] as [Double?])
    func withoutAStripNothingFades(textRight: Double?) throws {
        #expect(try render(fade: Self.fade, textRight: textRight) == render(fade: nil, textRight: textRight))
    }

    /// A layer that holds a fading item is drawn again when its ramp moves with the text's edge, and only then: in a
    /// window without a strip the edge may move and nothing new is drawn.
    @Test func aFadingLayerIsRedrawnOnlyWhenItsRampMoves() throws {
        let data = try JSONEncoder().encode(Self.doc(fade: Self.fade))
        let scene = DocScene(doc: try SceneDocReader.read(data).get(), world: { WorldInputs() }, pinnedDate: { Self.date })
        func revision(_ textRight: Double?) -> Int? {
            scene.revision(
                layer: Self.sprites,
                frame: SceneFrame(
                    width: Self.width, height: Self.height, time: 1, date: Self.date, still: false, light: false, view: 1,
                    textRight: textRight))
        }
        #expect(revision(720) != revision(730), "the ramp moved and the layer would not be drawn again")
        #expect(revision(900) == revision(950), "no strip either way, and the layer would be drawn again for nothing")
        #expect(revision(900) == revision(nil), "no strip and no edge draw the same, and the layer would be drawn again")
    }

    @Test func anItemWithoutAFadeIsDrawnAsBefore() throws {
        #expect(try render(fade: nil, textRight: 720) == render(fade: nil, textRight: nil))
    }
}
