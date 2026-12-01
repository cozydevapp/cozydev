import Foundation
import Testing
@testable import CozyCore

@Suite struct ManGazeTests {
    typealias I = ManSprites.Index

    /// A 7 × 5 frame: outline round a dark screen at x 1...4, y 1...2, a notch of screen at (5, 2), and a raised
    /// hand at (1, 2). Its face anchor is the screen's top left.
    static func frame() -> ManFrame {
        let o = I.outline, f = I.face, h = I.body
        let pixels: [UInt8] = [
            o, o, o, o, o, o, o,
            o, f, f, f, f, o, o,
            o, h, f, f, f, f, o,
            o, f, f, f, f, o, o,
            o, o, o, o, o, o, o,
        ]
        return ManFrame(sprite: IndexedSprite(width: 7, height: 5, pixels: pixels), face: (1, 1))
    }

    static func eyes(_ points: [(Int, Int)], width: Int = 4, height: Int = 2) -> IndexedSprite {
        var pixels = [UInt8](repeating: 0, count: width * height)
        for (x, y) in points { pixels[y * width + x] = I.eye }
        return IndexedSprite(width: width, height: height, pixels: pixels)
    }

    @Test func offsetStaysOnTheFace() {
        let frame = Self.frame()
        // An eye at the screen's top right: right meets the outline, so (1, 0) shows as (1, 1) where the notch is;
        // up meets it too and is left out; down and left have room.
        let right = [Self.eyes([(3, 0)])]
        #expect(ManGaze(dx: 1, dy: 0).shown(on: frame, faces: right) == ManGaze(dx: 1, dy: 1))
        #expect(ManGaze(dx: 0, dy: -1).shown(on: frame, faces: right) == ManGaze(dx: 0, dy: 0))
        #expect(ManGaze(dx: 0, dy: 1).shown(on: frame, faces: right) == ManGaze(dx: 0, dy: 1))
        #expect(ManGaze(dx: -1, dy: 0).shown(on: frame, faces: right) == ManGaze(dx: -1, dy: 0))
        // Up-ahead has room neither way round nor for either part alone: it is left out, never turned down.
        #expect(ManGaze(dx: 1, dy: -1).shown(on: frame, faces: right) == ManGaze(dx: 0, dy: 0))
        // An eye at the bottom right: no notch below, so right and down-right have no room; down drops too.
        let low = [Self.eyes([(3, 1)])]
        #expect(ManGaze(dx: 1, dy: 0).shown(on: frame, faces: low) == ManGaze(dx: 1, dy: 0), "the notch")
        #expect(ManGaze(dx: 1, dy: 1).shown(on: frame, faces: low) == ManGaze(dx: 1, dy: 0))
        let corner = [Self.eyes([(2, 2)], width: 4, height: 3)]
        #expect(ManGaze(dx: 1, dy: 1).shown(on: frame, faces: corner) == ManGaze(dx: 1, dy: 0))
        #expect(ManGaze(dx: 0, dy: 1).shown(on: frame, faces: corner) == ManGaze(dx: 0, dy: 0))
        // An eye the raised hand already hides is not asked about: the other eye decides.
        let handed = [Self.eyes([(0, 1), (2, 1)])]
        #expect(ManGaze(dx: 0, dy: 1).shown(on: frame, faces: handed) == ManGaze(dx: 0, dy: 1))
        #expect(ManGaze(dx: -1, dy: 0).shown(on: frame, faces: handed) == ManGaze(dx: -1, dy: 0))
        // Every frame of a face must have room, so a face that changes does not move its eyes back and forth.
        #expect(ManGaze(dx: 1, dy: 0).shown(on: frame, faces: [Self.eyes([(0, 0)]), Self.eyes([(3, 1)])])
            == ManGaze(dx: 1, dy: 0))
        #expect(ManGaze(dx: 0, dy: 1).shown(on: frame, faces: [Self.eyes([(0, 0)]), Self.eyes([(3, 1)])])
            == ManGaze(dx: 0, dy: 0))
        // A frame without a face anchor has no gaze.
        let lying = ManFrame(sprite: frame.sprite, face: nil)
        #expect(ManGaze(dx: 1, dy: 0).shown(on: lying, faces: right) == ManGaze(dx: 0, dy: 0))
    }

    /// The gaze is in his box facing right: facing left it is drawn mirrored with him.
    @Test func mirrorsWithHim() {
        #expect(ManGaze.ahead == ManGaze(dx: 1, dy: 0))
        #expect(ManGaze(dx: 1, dy: 1).onScreen(facingRight: true) == ManGaze(dx: 1, dy: 1))
        #expect(ManGaze(dx: 1, dy: 1).onScreen(facingRight: false) == ManGaze(dx: -1, dy: 1))
        #expect(ManGaze(dx: -1, dy: -1).onScreen(facingRight: false) == ManGaze(dx: 1, dy: -1))
        // Values outside −1...1 are held to it.
        #expect(ManGaze(dx: 3, dy: -7) == ManGaze(dx: 1, dy: -1))
    }
}
