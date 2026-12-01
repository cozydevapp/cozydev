import Foundation
import Testing
@testable import CozyCore

// A way is the short clipped movement at the end of a hidden or a door edge. Every test starts from the same scene,
// an edge "hatch" to "balcony" with a way at each end, and changes one thing in it, so each rule is seen failing
// alone. Each message names the edge.

/// A tick as a time, so a key lands on the clock's grid.
private func tick(_ k: Int) -> Double { Double(k) / 24 }

private func key(_ ticks: Int, _ dx: Int, _ dy: Int, open: Double = 0) -> String {
    "{\"t\": \(tick(ticks)), \"dx\": \(dx), \"dy\": \(dy), \"facingRight\": false, \"open\": \(open)}"
}

/// A way whose clip is 30 × 40 around the place's point, and whose out is a walk in from outside it.
private func way(out: [String]? = nil, into: [String]? = nil, clip: String = ##"{"x": -10, "y": -30, "width": 30, "height": 40}"##) -> String {
    let out = out ?? [key(0, 40, 0), key(4, 0, 0)]
    let into = into.map { ", \"into\": [" + $0.joined(separator: ", ") + "]" } ?? ""
    return "{\"out\": [" + out.joined(separator: ", ") + "]" + into + ", \"clip\": " + clip + "}"
}

private func edge(kind: String = "hidden", seconds: String = ", \"seconds\": 6", from: String? = nil, to: String? = nil) -> Doc {
    let from = from ?? way(), to = to ?? way()
    return changed {
        $0["places.hatch"] = j(##"{"x": 200, "y": 0}"##)
        $0["places.balcony"] = j(##"{"x": 300, "y": -30}"##)
        $0["paths"] = j(
            "[{\"from\": \"hatch\", \"to\": \"balcony\", \"kind\": \"\(kind)\"\(seconds), \"ways\": {\"from\": \(from), \"to\": \(to)}}]")
    }
}

/// The doc is refused, and the first message names the edge and says `says`.
private func expectRefused(_ doc: Doc, says: String, sourceLocation: SourceLocation = #_sourceLocation) {
    let errors = doc.errors
    #expect(!errors.isEmpty, "no error", sourceLocation: sourceLocation)
    guard let first = errors.first else { return }
    #expect(first.message.contains("hatch"), "\(errors)", sourceLocation: sourceLocation)
    #expect(first.message.contains("balcony"), "\(errors)", sourceLocation: sourceLocation)
    #expect(first.message.contains(says), "\(errors)", sourceLocation: sourceLocation)
}

struct WayTests {
    @Test func aWayDecodesToTheStructs() throws {
        let doc = try #require(edge().doc)
        let ways = try #require(doc.paths.first?.ways)
        let from = try #require(ways.from)
        #expect(from.out.count == 2)
        #expect(from.out[0] == WayKey(t: 0, dx: 40, dy: 0, pose: .walk, facingRight: false, open: 0))
        #expect(from.out[1].t == tick(4))
        #expect(from.into == nil)
        #expect(from.clip == WayClip(x: -10, y: -30, width: 30, height: 40))
        #expect(from.seconds == tick(4))
        #expect(from.secondsIn == tick(4))
    }

    @Test func intoHasItsOwnSeconds() throws {
        let into = [key(0, 0, 0), key(6, 40, 0)]
        let doc = try #require(edge(from: way(into: into)).doc)
        let from = try #require(doc.paths.first?.ways?.from)
        #expect(from.seconds == tick(4))
        #expect(from.secondsIn == tick(6))
    }

    @Test func aSceneWithoutWaysHasNone() throws {
        let doc = try #require(Doc().doc)
        #expect(doc.paths.isEmpty)
        let plain = try #require(
            changed {
                $0["places.hatch"] = j(##"{"x": 200, "y": 0}"##)
                $0["places.balcony"] = j(##"{"x": 300, "y": 0}"##)
                $0["paths"] = j(##"[{"from": "hatch", "to": "balcony", "kind": "hidden", "seconds": 3}]"##)
            }.doc)
        #expect(plain.paths[0].ways == nil)
        let text = String(decoding: try JSONEncoder().encode(plain.paths[0]), as: UTF8.self)
        #expect(!text.contains("ways"))
        let back = try JSONDecoder().decode(PathEdge.self, from: Data(text.utf8))
        #expect(back == plain.paths[0])
    }

    @Test func aWayEncodesAndDecodesBack() throws {
        let edge = try #require(edge().doc?.paths.first)
        let back = try JSONDecoder().decode(PathEdge.self, from: try JSONEncoder().encode(edge))
        #expect(back == edge)
    }

    @Test func aWayOnAWalkEdgeIsRefused() {
        expectRefused(edge(kind: "walk", seconds: ""), says: "walk edge")
    }

    @Test func aDoorEdgeCarriesWaysToo() {
        expectPasses(edge(kind: "door"))
    }

    @Test func outNeedsKeys() {
        expectRefused(edge(from: way(out: [])), says: "at least one key")
    }

    @Test func outEndsAtThePlacesPoint() {
        expectRefused(edge(from: way(out: [key(0, 40, 0), key(4, 2, 0)])), says: "dx 0 and dy 0")
        expectRefused(edge(from: way(out: [key(0, 40, 0), key(4, 0, 3)])), says: "dx 0 and dy 0")
    }

    @Test func intoStartsAtThePlacesPoint() {
        expectRefused(edge(from: way(into: [key(0, 3, 0), key(4, 40, 0)])), says: "dx 0 and dy 0")
    }

    @Test func keysRiseInT() {
        expectRefused(edge(from: way(out: [key(0, 40, 0), key(4, 20, 0), key(4, 0, 0)])), says: "keys go up in t")
        expectRefused(edge(from: way(out: [key(0, 40, 0), key(4, 20, 0), key(3, 0, 0)])), says: "keys go up in t")
    }

    @Test func theFirstKeyIsAtZero() {
        expectRefused(edge(from: way(out: [key(1, 40, 0), key(5, 0, 0)])), says: "first key of out is at t 0")
        expectRefused(edge(from: way(into: [key(1, 0, 0), key(5, 40, 0)])), says: "first key of into is at t 0")
    }

    @Test func aKeyIsOnAWholeNumberOfPoints() {
        let doc = edge(from: way(out: ["{\"t\": 0, \"dx\": 40.5, \"dy\": 0, \"facingRight\": false}", key(4, 0, 0)]))
        #expect(!doc.errors.isEmpty)
    }

    @Test func aKeyIsOnAWholeNumberOfTicks() {
        let off = "{\"t\": 0.05, \"dx\": 20, \"dy\": 0, \"facingRight\": false}"
        expectRefused(edge(from: way(out: [key(0, 40, 0), off, key(4, 0, 0)])), says: "whole number of ticks")
    }

    @Test func noKeyMovesMoreThanTwelvePointsATick() {
        // 40 points in one tick.
        expectRefused(edge(from: way(out: [key(0, 40, 0), key(1, 0, 0)])), says: "more than 12 pt a tick")
        // 3-4-5: 15 points in one tick is too many, 12 are not.
        expectRefused(edge(from: way(out: [key(0, 9, 12), key(1, 0, 0)])), says: "more than 12 pt a tick")
        expectPasses(edge(from: way(out: [key(0, 12, 0), key(1, 0, 0)], clip: ##"{"x": -10, "y": -30, "width": 20, "height": 40}"##)))
        // Twelve a tick over several ticks.
        expectPasses(edge(from: way(out: [key(0, 48, 0), key(4, 0, 0)])))
    }

    @Test func theFirstKeyIsOutsideTheClip() {
        // His box is 23 wide from dx: at dx 10 it is inside the clip, which ends at x 20.
        expectRefused(edge(from: way(out: [key(0, 10, 0), key(4, 0, 0)])), says: "inside the clip")
        // At dx 20 it begins where the clip ends.
        expectPasses(edge(from: way(out: [key(0, 20, 0), key(4, 0, 0)])))
    }

    @Test func theKlumpOnHisCapCountsAsInside() {
        // The clip holds only the rows 38 to 17 over his feet: his box (22 tall) is below it, the klump on his cap
        // (16 more) is not.
        let band = ##"{"x": -50, "y": -38, "width": 100, "height": 16}"##
        expectRefused(edge(from: way(out: [key(0, 0, 0), key(4, 0, 0)], clip: band)), says: "inside the clip")
        let high = ##"{"x": -50, "y": -60, "width": 100, "height": 21}"##
        expectPasses(edge(from: way(out: [key(0, 0, 0), key(4, 0, 0)], clip: high)))
    }

    @Test func intoEndsOutsideTheClip() {
        expectRefused(edge(from: way(into: [key(0, 0, 0), key(4, 10, 0)])), says: "inside the clip")
        expectPasses(edge(from: way(into: [key(0, 0, 0), key(4, 40, 0)])))
    }

    @Test func heIsOutOfSightHalfASecondAtLeast() {
        // from.into 0.1667 s + to.out 1 s must fit in the edge's seconds less 0.5.
        let long = [key(0, 40, 0), key(24, 0, 0)]
        let slow = way(out: long)
        expectRefused(edge(seconds: ", \"seconds\": 1.5", to: slow), says: "from hatch to balcony")
        expectPasses(edge(seconds: ", \"seconds\": 2", to: slow))
        // And the other way: to.into with from.out; the first case above said "from hatch to balcony".
        let back = way(out: [key(0, 40, 0), key(4, 0, 0)], into: [key(0, 0, 0), key(24, 40, 0)])
        expectRefused(edge(seconds: ", \"seconds\": 1.5", to: back), says: "from balcony to hatch")
    }

    @Test func aDoorEdgesDoorwayCountsAsInSight() {
        // A door edge whose first place has no way: he stands in its doorway the first second going in, and steps into
        // it for the last 0.4 s coming out, so a way at the other end shares the edge with those too.
        func door(_ seconds: Double) -> Doc {
            let to = way(out: [key(0, 40, 0), key(24, 0, 0)])
            return changed {
                $0["places.hatch"] = j(##"{"x": 200, "y": 0}"##)
                $0["places.balcony"] = j(##"{"x": 300, "y": -30}"##)
                $0["paths"] = j(
                    "[{\"from\": \"hatch\", \"to\": \"balcony\", \"kind\": \"door\", \"seconds\": \(seconds), \"ways\": {\"to\": \(to)}}]")
            }
        }
        // Going in: the doorway's 1 s and the way out's 1 s leave 0.4 s of 2.4, less than half a second.
        expectRefused(door(2.4), says: "from hatch to balcony")
        expectPasses(door(2.5))
    }

    @Test func aKeyIsWithinTheScenesReach() {
        // A key far off the scene is refused before its steps are reckoned, so no sum of squares overflows.
        expectRefused(edge(to: way(out: [key(0, 3_100_000_000, 0), key(24, 0, 0)])), says: "dx and dy are")
        expectRefused(edge(to: way(out: [key(0, 40, Int.min + 1), key(24, 0, 0)])), says: "dx and dy are")
        // A key whose time is refused is still held to the scene's reach.
        let late = "{\"t\": -1, \"dx\": 3100000000, \"dy\": 0, \"facingRight\": false}"
        #expect(edge(to: way(out: [late, key(4, 0, 0)])).errors.contains { $0.message.contains("dx and dy are") })
    }

    @Test func aWayHasAtMostFortyEightKeys() {
        var keys = [key(0, 96, 0)]
        for k in 1..<49 { keys.append(key(k, 96 - 2 * k, 0)) }
        keys.append(key(49, 0, 0))
        let errors = edge(from: way(out: keys, clip: ##"{"x": -10, "y": -30, "width": 20, "height": 40}"##)).errors
        #expect(errors.contains { $0.message.contains("at most 48") }, "\(errors)")
    }

    @Test func aWayTakesAtMostFourSeconds() {
        let slow = [key(0, 40, 0), key(97, 0, 0)]
        expectRefused(edge(seconds: ", \"seconds\": 10", from: way(out: slow)), says: "at most 4 s")
    }

    @Test func unknownKeysAreRefused() {
        let doc = edge(from: way().replacingOccurrences(of: "\"clip\"", with: "\"speed\": 1, \"clip\""))
        #expect(!doc.errors.isEmpty)
    }

    @Test func aDoorAtAHatchOpensWhereAWayDoes() {
        let opens = [key(0, 40, 0), key(2, 20, 0, open: 0.5), key(4, 0, 0)]
        func doorItem(_ doc: Doc) -> Doc {
            changed(doc) {
                $0["sprites.a"] = flipbook()
                $0["layers[4]"] = j(
                    ##"{"name": "doors", "kind": "sprites", "cadence": 1, "items": [{"id": "hatchDoor", "sprite": "a", "at": "hatch", "door": "hatch"}]}"##)
            }
        }
        // A way at hatch with a key that opens: accepted, on a hidden edge no door edge starts from.
        expectPasses(doorItem(edge(from: way(out: opens))))
        // Neither a door edge nor a way that opens.
        let refused = doorItem(edge())
        let errors = refused.errors
        #expect(errors.map(\.path) == ["layers[4].items[0].door"], "\(errors)")
        // A way at the other end of the edge opens the door at balcony, not at hatch.
        #expect(doorItem(edge(to: way(out: opens))).errors.map(\.path) == ["layers[4].items[0].door"])
        // A door edge from hatch has always been enough.
        expectPasses(doorItem(edge(kind: "door")))
    }

    /// A tucked way has the klump under his cap, so only his box must start outside the clip: a first key that clears
    /// the clip by his box but not by the 16 over it is refused untucked and read tucked.
    @Test func aTuckedWayNeedsNoRoomForTheKlump() throws {
        // The clip holds the rows 38 to 23 over his feet: his box (22 tall) is below it, the klump on his cap is not.
        let band = ##"{"x": -50, "y": -38, "width": 100, "height": 16}"##
        let keys = [key(0, 0, 0), key(4, 0, 0)]
        expectRefused(edge(from: way(out: keys, clip: band)), says: "inside the clip")
        let tucked = way(out: keys, clip: band).replacingOccurrences(of: "\"clip\"", with: "\"tucked\": true, \"clip\"")
        let doc = try #require(edge(from: tucked).doc)
        let from = try #require(doc.paths.first?.ways?.from)
        #expect(from.tucked)
        // The same holds at the end of `into`.
        let into = [key(0, 0, 0), key(4, 0, 0)]
        expectRefused(edge(from: way(out: [key(0, 60, 0), key(5, 0, 0)], into: into, clip: band)), says: "inside the clip")
        let tuckedInto = way(out: [key(0, 60, 0), key(5, 0, 0)], into: into, clip: band)
            .replacingOccurrences(of: "\"clip\"", with: "\"tucked\": true, \"clip\"")
        expectPasses(edge(from: tuckedInto))
        // His own box inside the clip is refused tucked too.
        let low = way(out: [key(0, 10, 0), key(4, 0, 0)]).replacingOccurrences(of: "\"clip\"", with: "\"tucked\": true, \"clip\"")
        expectRefused(edge(from: low), says: "inside the clip")
        // It encodes with the key and decodes back.
        let text = String(decoding: try JSONEncoder().encode(from), as: UTF8.self)
        #expect(text.contains("\"tucked\":true"), "\(text)")
        #expect(try JSONDecoder().decode(Way.self, from: Data(text.utf8)) == from)
    }

    // A way that stays in sight: the hidden edge's one way, lasting all its seconds, from the balcony's point (100 right
    // of the hatch and 30 under it) to the hatch's, seen through a clip that holds all of it.

    private static let wholeClip = ##"{"x": -10, "y": -40, "width": 140, "height": 80}"##

    private static func inSight(_ out: [String] = [key(0, 100, 30), key(24, 0, 0)], sight: Bool = true) -> String {
        way(out: out, clip: wholeClip).replacingOccurrences(of: "\"clip\"", with: "\"sight\": \(sight), \"clip\"")
    }

    private static func ladder(_ way: String, kind: String = "hidden", seconds: Double = 1, at end: String = "from") -> Doc {
        changed {
            $0["places.hatch"] = j(##"{"x": 200, "y": 0}"##)
            $0["places.balcony"] = j(##"{"x": 300, "y": -30}"##)
            $0["paths"] = j(
                "[{\"from\": \"hatch\", \"to\": \"balcony\", \"kind\": \"\(kind)\", \"seconds\": \(seconds), \"ways\": {\"\(end)\": \(way)}}]")
        }
    }

    /// A way in sight is seen all through: it needs no part of the edge out of sight, and its far key may lie inside its
    /// clip. The same way not in sight is refused for both. It is the edge's one way and lasts all its seconds, on a
    /// hidden edge.
    @Test func aWayInSightNeedsNoPartOutOfSight() throws {
        let doc = try #require(Self.ladder(Self.inSight()).doc)
        #expect(doc.paths.first?.ways?.from?.sight == true)
        expectPasses(Self.ladder(Self.inSight([key(0, -100, -30), key(24, 0, 0)]), at: "to"))
        let hidden = Self.ladder(Self.inSight(sight: false)).errors
        #expect(hidden.contains { $0.message.contains("out of sight at least") }, "\(hidden)")
        #expect(hidden.contains { $0.message.contains("inside the clip") }, "\(hidden)")
        // It lasts all the edge's seconds, both ways.
        expectRefused(Self.ladder(Self.inSight(), seconds: 1.5), says: "lasts all")
        let into = Self.inSight().replacingOccurrences(
            of: ", \"sight\"", with: ", \"into\": [\(key(0, 0, 0)), \(key(30, 100, 30))], \"sight\"")
        expectRefused(Self.ladder(into), says: "lasts all")
        // It is the edge's one way, and a door edge's doorway would hide him.
        let both = changed(Self.ladder(Self.inSight())) { $0["paths[0].ways.to"] = j(way()) }
        expectRefused(both, says: "one way")
        expectRefused(Self.ladder(Self.inSight(), kind: "door", seconds: 2), says: "hidden edge")
        // Anything but true or false is refused.
        #expect(!Self.ladder(Self.inSight().replacingOccurrences(of: "\"sight\": true", with: "\"sight\": 1")).errors.isEmpty)
        // It encodes with the key and decodes back; a way not in sight encodes as before.
        let from = try #require(doc.paths.first?.ways?.from)
        let text = String(decoding: try JSONEncoder().encode(from), as: UTF8.self)
        #expect(text.contains("\"sight\":true"), "\(text)")
        #expect(try JSONDecoder().decode(Way.self, from: Data(text.utf8)) == from)
        let plain = try #require(edge().doc?.paths.first?.ways?.from)
        #expect(!String(decoding: try JSONEncoder().encode(plain), as: UTF8.self).contains("sight"))
    }

    /// Its far key, where it leaves the place's point (the first of `out`, the last of `into`), lies on the other
    /// place's point, so he is never seen to jump at either end of the edge; two places anchored from different sides
    /// lie apart by the window's width, and a way in sight never joins them.
    @Test func aWayInSightEndsOnTheOtherPlace() {
        expectRefused(Self.ladder(Self.inSight([key(0, 98, 30), key(24, 0, 0)])), says: "other place")
        expectRefused(Self.ladder(Self.inSight([key(0, 100, 28), key(24, 0, 0)])), says: "other place")
        let into = Self.inSight().replacingOccurrences(
            of: ", \"sight\"", with: ", \"into\": [\(key(0, 0, 0)), \(key(24, 100, 32))], \"sight\"")
        expectRefused(Self.ladder(into), says: "other place")
        let rightAnchored = changed(Self.ladder(Self.inSight())) {
            $0["places.balcony"] = j(##"{"x": 300, "y": -30, "fromRight": true}"##)
        }
        expectRefused(rightAnchored, says: "same side")
    }

    /// A way that says nothing of tucking is untucked, encodes without the key as before, and still needs room for the
    /// klump on his cap.
    @Test func anUntuckedWayIsAsBefore() throws {
        let doc = try #require(edge().doc)
        let from = try #require(doc.paths.first?.ways?.from)
        #expect(!from.tucked)
        let text = String(decoding: try JSONEncoder().encode(from), as: UTF8.self)
        #expect(!text.contains("tucked"), "\(text)")
        #expect(try JSONDecoder().decode(Way.self, from: Data(text.utf8)) == from)
        let untucked = way().replacingOccurrences(of: "\"clip\"", with: "\"tucked\": false, \"clip\"")
        #expect(try #require(edge(from: untucked).doc).paths.first?.ways?.from?.tucked == false)
        // Something other than true or false is refused.
        #expect(!edge(from: way().replacingOccurrences(of: "\"clip\"", with: "\"tucked\": 1, \"clip\"")).errors.isEmpty)
    }
}

private func expectPasses(_ doc: Doc, sourceLocation: SourceLocation = #_sourceLocation) {
    let errors = doc.errors
    #expect(errors.isEmpty, "\(errors)", sourceLocation: sourceLocation)
}
