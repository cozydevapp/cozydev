import Testing
@testable import CozyCore

@Suite struct ThingSpritesTests {
    /// How many columns of a sprite have a pixel that is not transparent, from the first to the last.
    static func width(_ sprite: IndexedSprite) -> Int {
        let lit = (0..<sprite.width).filter { x in
            (0..<sprite.height).contains { sprite.pixels[$0 * sprite.width + x] != 0 }
        }
        return lit.isEmpty ? 0 : lit.last! - lit.first! + 1
    }

    static var all: [(name: String, frames: [ManFrame])] {
        [("small", ThingSprites.smallKlump)] + MushroomSize.allCases.map { ("mushroom-\($0.name)", ThingSprites.mushroom($0)) }
    }

    @Test func everyThingFitsAnOverlay() {
        // A thing is drawn in an overlay of its own, whose sprite is at most 64 px a side.
        #expect(ThingSprites.maxSide == 64)
        for (name, frames) in Self.all {
            for (i, frame) in frames.enumerated() {
                #expect(frame.sprite.width <= 64 && frame.sprite.height <= 64, "\(name) \(i)")
                #expect(frame.sprite.pixels.contains { $0 != 0 }, "\(name) \(i) is drawn")
            }
            // The frames of one thing share a box, so a frame takes the place of the one before it.
            #expect(Set(frames.map { [$0.sprite.width, $0.sprite.height] }).count == 1, "\(name)")
        }
    }

    @Test func aMushroomHasItsSproutThenItself() {
        // Three frames a size, the last the mushroom grown: about 3, 5 and 7 pt wide.
        for (size, wide) in zip(MushroomSize.allCases, [3, 5, 7]) {
            let frames = ThingSprites.mushroom(size)
            #expect(frames.count == 3, "\(size)")
            guard let grown = frames.last else { continue }
            #expect(abs(Self.width(grown.sprite) - wide) <= 1, "\(size): \(Self.width(grown.sprite))")
            // Only the garden's indices, and the cap among them for the garden to recolour.
            #expect(grown.sprite.pixels.allSatisfy { $0 <= ThingSprites.Index.cap }, "\(size)")
            #expect(grown.sprite.pixels.contains(ThingSprites.Index.cap), "\(size)")
            #expect(grown.sprite.pixels.contains(ThingSprites.Index.stem), "\(size)")
            // The sprout is smaller than the mushroom it becomes.
            let drawn = frames.map { $0.sprite.pixels.filter { $0 != 0 }.count }
            #expect(drawn[0] < drawn[1] && drawn[1] < drawn[2], "\(size): \(drawn)")
        }
        #expect(ThingSprites.capColours == 4)
    }

    @Test func theSparkHasTheIndexAfterTheCaps() {
        // The garden's ninth entry, after the four caps, and no mushroom's frame is drawn in it.
        #expect(ThingSprites.Index.spark == 8)
        #expect(Int(ThingSprites.Index.spark) == Int(ThingSprites.Index.cap) + ThingSprites.capColours)
        for size in MushroomSize.allCases {
            for frame in ThingSprites.mushroom(size) {
                #expect(frame.sprite.pixels.allSatisfy { $0 < ThingSprites.Index.spark }, "\(size)")
            }
        }
    }

    @Test func theSmallKlumpHasTwoFrames() {
        // Squashed and stretched, as the klump's hop, in the klump's indices; about 6 × 6 pt with its outline.
        let frames = ThingSprites.smallKlump
        #expect(frames.count == 2)
        guard frames.count == 2 else { return }
        func height(_ s: IndexedSprite) -> Int {
            (0..<s.height).filter { y in (0..<s.width).contains { s.pixels[y * s.width + $0] != 0 } }.count
        }
        #expect(height(frames[0].sprite) < height(frames[1].sprite))
        for frame in frames {
            #expect((5...8).contains(Self.width(frame.sprite)) && (5...8).contains(height(frame.sprite)))
            #expect(frame.sprite.pixels.allSatisfy { $0 <= ManSprites.Index.Klump.glow })
            #expect(frame.sprite.pixels.contains(ManSprites.Index.Klump.body))
            #expect(frame.sprite.pixels.contains(ManSprites.Index.Klump.eye))
        }
    }
}
