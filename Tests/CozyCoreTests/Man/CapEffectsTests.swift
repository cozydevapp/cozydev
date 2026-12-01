import Foundation
import Testing
@testable import CozyCore

@Suite struct CapEffectsTests {
    /// Every frame he is drawn with: each pose's and each moment's, named for a failure's message.
    static let frames: [(name: String, frame: ManFrame)] =
        ManPose.allCases.flatMap { pose in
            ManSprites.frames(pose).enumerated().map { ("\(pose.rawValue) \($0.offset)", $0.element) }
        }
        + ManMoment.allCases.flatMap { moment in
            ManSprites.moment(moment).enumerated().map { ("moment-\(moment.rawValue) \($0.offset)", $0.element) }
        }

    static let seed: UInt64 = 7

    static func apply(
        _ frame: ManFrame, rain: Double = 0, sky: CapSky = .none, tick: Int = 0
    ) -> (sprite: IndexedSprite, origin: (x: Int, y: Int)) {
        CapEffects.apply(to: frame.sprite, origin: frame.origin, rain: rain, sky: sky, tick: tick, seed: seed)
    }

    /// The pixel of a sprite that starts at `origin` at a place in his box, 0 outside it.
    static func pixel(_ sprite: IndexedSprite, _ origin: (x: Int, y: Int), _ x: Int, _ y: Int) -> UInt8 {
        let sx = x - origin.x, sy = y - origin.y
        guard sx >= 0, sx < sprite.width, sy >= 0, sy < sprite.height else { return 0 }
        return sprite.pixels[sy * sprite.width + sx]
    }

    /// The places in his box where the frame with an effect on it differs from the frame as it is, with what was
    /// there and what is.
    static func changes(
        _ frame: ManFrame, _ shown: (sprite: IndexedSprite, origin: (x: Int, y: Int))
    ) -> [(x: Int, y: Int, was: UInt8, now: UInt8)] {
        let x0 = min(frame.origin.x, shown.origin.x), y0 = min(frame.origin.y, shown.origin.y)
        let x1 = max(frame.origin.x + frame.sprite.width, shown.origin.x + shown.sprite.width)
        let y1 = max(frame.origin.y + frame.sprite.height, shown.origin.y + shown.sprite.height)
        var out: [(x: Int, y: Int, was: UInt8, now: UInt8)] = []
        for y in y0..<y1 {
            for x in x0..<x1 {
                let was = pixel(frame.sprite, frame.origin, x, y), now = pixel(shown.sprite, shown.origin, x, y)
                if was != now { out.append((x, y, was, now)) }
            }
        }
        return out
    }

    @Test func nothingChangesWithoutRainOrSky() {
        #expect(Self.frames.count > 60)
        for (name, frame) in Self.frames {
            for tick in [0, 7, 1000, -3] {
                let shown = Self.apply(frame, tick: tick)
                #expect(shown.sprite == frame.sprite && shown.origin == frame.origin, "\(name)")
            }
            // An aurora too faint to count and a rain that is not a number are nothing either.
            let faint = Self.apply(frame, rain: .nan, sky: CapSky(star: nil, aurora: 0, comet: nil), tick: 5)
            #expect(faint.sprite == frame.sprite && faint.origin == frame.origin, "\(name)")
        }
    }

    @Test func rainTouchesOnlyTheRowsOverTheCap() {
        for (name, frame) in Self.frames {
            var changed = 0, dry = 0
            for tick in 0..<48 {
                let shown = Self.apply(frame, rain: 0.04, tick: tick)
                let changes = Self.changes(frame, shown)
                if changes.isEmpty {
                    dry += 1
                    #expect(shown.sprite == frame.sprite && shown.origin == frame.origin, "\(name) tick \(tick)")
                }
                for change in changes {
                    #expect(change.was == 0, "\(name) tick \(tick): (\(change.x), \(change.y)) was \(change.was)")
                    #expect(change.now == CapEffects.Ink.drop || change.now == CapEffects.Ink.dropFading, "\(name)")
                    // A cap pixel at most two columns to either side and at most two rows under it.
                    let near = (0...2).contains { dy in
                        (-2...2).contains { dx in
                            CapEffects.cap.contains(Self.pixel(frame.sprite, frame.origin, change.x + dx, change.y + dy))
                        }
                    }
                    #expect(near, "\(name) tick \(tick): (\(change.x), \(change.y)) is not over the cap")
                }
                changed += changes.count
            }
            if name == "stand 0" {
                #expect(changed > 0, "it splashes off his cap as he stands")
                #expect(dry > 0, "and not on every tick")
            }
        }
    }

    /// The drops are the tick's and the seed's: the same again, and others for another seed.
    @Test func theDropsAreTheTicksAndTheSeeds() {
        let stand = ManSprites.frames(.stand)[0]
        var differs = false
        for tick in 0..<48 {
            let a = Self.apply(stand, rain: 0.04, tick: tick), b = Self.apply(stand, rain: 0.04, tick: tick)
            #expect(a.sprite == b.sprite && a.origin == b.origin)
            let other = CapEffects.apply(
                to: stand.sprite, origin: stand.origin, rain: 0.04, sky: .none, tick: tick, seed: Self.seed + 1)
            if other.sprite != a.sprite { differs = true }
        }
        #expect(differs)
    }

    @Test func theSkyTouchesOnlyCapPixels() {
        let skies: [(String, CapSky)] =
            [0, 0.25, 0.5, 0.75, 0.99].map { ("star \($0)", CapSky(star: $0, aurora: 0, comet: nil)) }
            + [("aurora", CapSky(star: nil, aurora: 1, comet: nil))]
            + [0, 0.5, 0.99].map { ("comet \($0)", CapSky(star: nil, aurora: 0, comet: $0)) }
        for (name, frame) in Self.frames {
            for (what, sky) in skies {
                for tick in [0, 12, 30] {
                    let shown = Self.apply(frame, sky: sky, tick: tick)
                    #expect(shown.origin == frame.origin, "\(name) \(what)")
                    #expect(shown.sprite.width == frame.sprite.width && shown.sprite.height == frame.sprite.height)
                    for change in Self.changes(frame, shown) {
                        #expect(
                            CapEffects.cap.contains(change.was),
                            "\(name) \(what) tick \(tick): (\(change.x), \(change.y)) was \(change.was)")
                    }
                }
            }
        }
        // Each of the three shows on him standing.
        let stand = ManSprites.frames(.stand)[0]
        for sky in [CapSky(star: 0.5, aurora: 0, comet: nil), CapSky(star: nil, aurora: 1, comet: nil),
            CapSky(star: nil, aurora: 0, comet: 0.5)]
        {
            #expect(Self.apply(stand, sky: sky).sprite != stand.sprite, "\(sky)")
        }
    }

    @Test func everyFrameStaysUnderTheOverlaysBytes() {
        var largest = 0
        for (name, frame) in Self.frames {
            for tick in 0..<48 {
                let sky = CapSky(star: Double(tick % 10) / 10, aurora: 1, comet: Double(tick) / 48)
                let shown = Self.apply(frame, rain: 1, sky: sky, tick: tick)
                let sprite = shown.sprite
                #expect(sprite.pixels.count == sprite.width * sprite.height, "\(name)")
                #expect(sprite.width * sprite.height <= 4096, "\(name): \(sprite.width) × \(sprite.height)")
                #expect(sprite.width <= 64 && sprite.height <= 64, "\(name): \(sprite.width) × \(sprite.height)")
                // It grows by the drops' two rows and two columns at most.
                #expect(sprite.width <= frame.sprite.width + 4 && sprite.height <= frame.sprite.height + 2, "\(name)")
                largest = max(largest, sprite.width * sprite.height)
            }
        }
        #expect(largest > 0)
    }

    @Test func theAuroraStepsAtMostTwiceASecond() {
        let stand = ManSprites.frames(.stand)[0]
        let sky = CapSky(star: nil, aurora: 1, comet: nil)
        var sprites: [IndexedSprite] = []
        for tick in 0..<48 {
            let sprite = Self.apply(stand, sky: sky, tick: tick).sprite
            if !sprites.contains(sprite) { sprites.append(sprite) }
        }
        #expect(sprites.count <= 4, "\(sprites.count) sprites in two seconds")
        #expect(sprites.count >= 2, "it moves")
    }

    @Test func theStarCrossesOnce() {
        let stand = ManSprites.frames(.stand)[0]
        var last = -Double.infinity
        for star in stride(from: 0.1, through: 0.9, by: 0.1) {
            let shown = Self.apply(stand, sky: CapSky(star: star, aurora: 0, comet: nil))
            let lit = Self.changes(stand, shown)
            #expect(!lit.isEmpty && lit.count <= 3, "star \(star): \(lit.count) pixels")
            #expect(lit.allSatisfy { $0.now == CapEffects.Ink.star })
            let mean = Double(lit.map(\.x).reduce(0, +)) / Double(max(lit.count, 1))
            #expect(mean > last, "star \(star): \(mean) after \(last)")
            last = mean
        }
    }

    @Test func aCapOnItsSideIsStillACap() {
        let sky = CapSky(star: nil, aurora: 1, comet: nil)
        for pose in [ManPose.lie, .tumble] {
            for (i, frame) in ManSprites.frames(pose).enumerated() {
                let changes = Self.changes(frame, Self.apply(frame, sky: sky))
                #expect(!changes.isEmpty, "\(pose) \(i)")
                #expect(changes.allSatisfy { $0.now == CapEffects.Ink.aurora }, "\(pose) \(i)")
            }
        }
    }

    @Test func theInksAreFiveAndGoDarkWithTheSun() {
        let day = CapEffects.inks(elevation: 30), night = CapEffects.inks(elevation: -20)
        #expect(day.count == 5 && night.count == 5)
        #expect(day != night)
        // The drops are partly clear, and fainter by night; the sky's inks cover the cap.
        let drop = Int(CapEffects.Ink.drop) - 16, fading = Int(CapEffects.Ink.dropFading) - 16
        #expect(day[fading] & 0xFF < day[drop] & 0xFF && day[drop] & 0xFF < 0xFF)
        #expect(night[drop] & 0xFF < day[drop] & 0xFF)
        for ink in [CapEffects.Ink.star, CapEffects.Ink.aurora, CapEffects.Ink.comet] {
            #expect(day[Int(ink) - 16] & 0xFF == 0xFF && night[Int(ink) - 16] & 0xFF == 0xFF)
        }
        #expect(CapEffects.inks(elevation: -12) == night && CapEffects.inks(elevation: 10) == day)
    }
}
