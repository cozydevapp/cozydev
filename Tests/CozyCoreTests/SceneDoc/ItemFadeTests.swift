import Foundation
import Testing
@testable import CozyCore

// A sprites item may fade toward the text's edge. The ramp follows the edge; a window with no strip right of the text
// has no ramp, so the item is drawn whole.

private func withFade(inLayer layer: Int, _ fade: String) -> Doc {
    var doc = withSprites()
    doc["layers[\(layer)].items[0].fade"] = j(fade)
    return doc
}

struct ItemFadeTests {
    @Test func theRampFollowsTheTextsEdge() throws {
        let fade = ItemFade(solid: 110, gone: 0.1)
        let small = try #require(fade.ramp(textRight: 720, width: 960))
        #expect(abs(small.gone - 648) < 1e-9 && abs(small.solid - 830) < 1e-9)
        let full = try #require(fade.ramp(textRight: 1010, width: 1512))
        #expect(abs(full.gone - 909) < 1e-9 && abs(full.solid - 1120) < 1e-9)
    }

    @Test func withoutAStripThereIsNoRamp() {
        let fade = ItemFade(solid: 110, gone: 0.1)
        #expect(fade.ramp(textRight: 960, width: 960) == nil)
        #expect(fade.ramp(textRight: 900, width: 960) == nil)
        #expect(fade.ramp(textRight: nil, width: 960) == nil)
    }

    @Test func aFadeIsASpritesItemsOnly() throws {
        let plate = withFade(inLayer: 2, ##"{"solid": 110, "gone": 0.1}"##)
        let first = try #require(plate.errors.first)
        #expect(first.path.hasPrefix("layers[2].items[0]"), "\(first)")
        #expect(first.message.contains("a sprites layer"), "\(first)")
        let sprites = withFade(inLayer: 4, ##"{"solid": 110, "gone": 0.1}"##)
        #expect(sprites.errors.isEmpty, "\(sprites.errors)")
        let read = try #require(sprites.doc)
        #expect(read.layers[4].items.first?.fade?.solid == 110)
    }

    @Test(arguments: [##"{"solid": 110, "gone": 0.6}"##, ##"{"solid": -1, "gone": 0.1}"##])
    func aFadeOutsideItsRangeIsRefused(_ fade: String) {
        let errors = withFade(inLayer: 4, fade).errors
        #expect(errors.contains { $0.path.hasSuffix("fade.solid") || $0.path.hasSuffix("fade.gone") }, "\(errors)")
    }
}
