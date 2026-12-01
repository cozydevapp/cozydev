import Foundation
import Testing
@testable import CozyCore

@Suite struct WalkerTests {
    // rocks = door (a door edge) - [hidden] - hatch - gallery, rocks - spot; "island" is on no edge
    static func places() -> [String: Anchor] {
        [
            "rocks": Anchor(x: 100, y: 0), "door": Anchor(x: 400, y: 60), "hatch": Anchor(x: 500, y: 60),
            "gallery": Anchor(x: 61, y: 100, fromRight: true), "spot": Anchor(x: 300, y: 41),
            "island": Anchor(x: 700, y: 20),
        ]
    }
    static let edges: [PathEdge] = [
        PathEdge(from: "rocks", to: "door", kind: .door, seconds: 3),
        PathEdge(from: "door", to: "hatch", kind: .hidden, seconds: 2),
        PathEdge(from: "hatch", to: "gallery", kind: .walk),
        PathEdge(from: "rocks", to: "spot", kind: .walk),
    ]
    static func graph(width: Int = 960, height: Int = 600) -> PlaceGraph {
        PlaceGraph(places: places(), edges: edges, width: width, height: height, horizonRow: 400, scriptSeconds: [:])
    }

    // One walk edge with a right-anchored end, so its two sizes really differ.
    static func shore(width: Int) -> PlaceGraph {
        PlaceGraph(
            places: ["left": Anchor(x: 100, y: 0), "right": Anchor(x: 101, y: 61, fromRight: true)],
            edges: [PathEdge(from: "left", to: "right", kind: .walk)], width: width, height: 600, horizonRow: 400, scriptSeconds: [:])
    }

    struct Rng {
        var s: UInt64
        mutating func next(_ n: Int) -> Int {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Int((s >> 33) % UInt64(n))
        }
    }

    /// His grid and his size in scene pixels.
    static let g = SceneGrid.manScale
    static let manWidth = ManSprites.pointSize.width * g, manHeight = ManSprites.pointSize.height * g

    static func onGrid(_ p: ManPlacement) -> Bool {
        p.x % g == 0 && (400 - p.feetRow) % g == 0
    }

    static func near(_ p: ManPlacement, _ q: ManPlacement) -> Bool {
        max(abs(p.x - q.x), abs(p.feetRow - q.feetRow)) <= g
    }

    @Test func neverMoreThanAPixelATick() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        var t = 0
        var prev = w.step(to: 0)
        for (dest, run) in [("gallery", false), ("spot", true), ("rocks", false)] {
            w.go(to: dest, run: run)
            while !w.arrived && t < 24 * 600 {
                t += 1
                let p = w.step(to: Double(t) / 24)
                if !p.hidden && !prev.hidden { #expect(Self.near(p, prev)) }
                prev = p
            }
            #expect(w.arrived)
        }
    }

    @Test func staysOnHisGrid() {
        for width in [960, 1501] {
            let g = Self.graph(width: width)
            for name in Self.places().keys {
                let pt = g.point(name)!
                #expect(pt.x % Self.g == 0 && (400 - pt.y) % Self.g == 0)
            }
            var w = Walker(graph: g, at: "rocks")
            w.go(to: "gallery", run: true)
            var t = 0
            while !w.arrived && t < 24 * 600 {
                t += 1
                #expect(Self.onGrid(w.step(to: Double(t) / 24)))
            }
        }
        // a resize to an odd width, with the right-anchored end moving
        var w = Walker(graph: Self.shore(width: 960), at: "left")
        w.go(to: "right", run: false)
        _ = w.step(to: 0)
        for t in 1...20 { _ = w.step(to: Double(t) / 24) }
        w.resize(Self.shore(width: 1501))
        for t in 21...80 { #expect(Self.onGrid(w.step(to: Double(t) / 24))) }
    }

    @Test func neverTeleports() {
        var g = Self.graph()
        var rng = Rng(s: 42)
        var w = Walker(graph: g, at: "rocks")
        let names = Array(Self.places().keys).sorted()
        var prev = w.step(to: 0)
        var lastVisible = prev
        var crossings = 0, resizes = 0
        func spot(_ name: String) -> [Int] { let p = g.point(name)!; return [p.x, p.y] }
        for t in 1...10_000 {
            if rng.next(40) == 0 { w.go(to: names[rng.next(names.count)], run: rng.next(2) == 0) }
            // a resize may move him along his edge, but never while he is out of sight
            var resized = false
            if !prev.hidden, rng.next(500) == 0 {
                g = Self.graph(width: [700, 960, 1201, 1501][rng.next(4)])
                w.resize(g)
                resized = true
                resizes += 1
            }
            let p = w.step(to: Double(t) / 24)
            if !p.hidden {
                if prev.hidden {
                    let spans: [([Int], [Int])] = [(spot("rocks"), spot("door")), (spot("door"), spot("hatch"))]
                    let a = [lastVisible.x, lastVisible.feetRow], b = [p.x, p.feetRow]
                    #expect(spans.contains { ($0 == a && $1 == b) || ($0 == b && $1 == a) })
                    crossings += 1
                } else if !resized {
                    #expect(Self.near(p, prev))
                }
                lastVisible = p
            }
            prev = p
        }
        #expect(crossings > 0 && resizes > 5)
    }

    @Test func resizeDuringAWalkBackDoesNotJump() {
        func shore(_ width: Int) -> PlaceGraph {
            PlaceGraph(
                places: ["left": Anchor(x: 100, y: 0), "right": Anchor(x: 101, y: 61, fromRight: true)],
                edges: [PathEdge(from: "left", to: "right", kind: .walk)], width: width, height: 600, horizonRow: 400, scriptSeconds: [:])
        }
        // Edges change under him mid-walk, so he strays and walks back to the nearest place.
        var w = Walker(graph: shore(960), at: "left")
        w.go(to: "right", run: true)
        _ = w.step(to: 0)
        for t in 1...40 { _ = w.step(to: Double(t) / 24) }
        let other = PlaceGraph(
            places: ["left": Anchor(x: 100, y: 0), "right": Anchor(x: 101, y: 61, fromRight: true)],
            edges: [PathEdge(from: "right", to: "left", kind: .walk)], width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        w.resize(other)
        var t = 41
        _ = w.step(to: Double(t) / 24)
        for _ in 0..<5 { t += 1; _ = w.step(to: Double(t) / 24) }
        // now the walk back is under way; resize to a width where the target moves
        let wide = PlaceGraph(
            places: ["left": Anchor(x: 100, y: 0), "right": Anchor(x: 101, y: 61, fromRight: true)],
            edges: [PathEdge(from: "right", to: "left", kind: .walk)], width: 1501, height: 600, horizonRow: 400, scriptSeconds: [:])
        w.resize(wide)
        t += 1
        var cur = w.step(to: Double(t) / 24)
        // he picks up from where he stands; later resizes during the walk are fine too
        var resizes = 0
        var last = wide
        while !w.arrived && t < 24 * 600 {
            t += 1
            if t % 3 == 0 && resizes < 4 {
                let g = PlaceGraph(
                    places: ["left": Anchor(x: 100, y: 0), "right": Anchor(x: 101, y: 61, fromRight: true)],
                    edges: [PathEdge(from: "right", to: "left", kind: .walk)], width: 1300 + 37 * resizes, height: 600,
                    horizonRow: 400, scriptSeconds: [:])
                w.resize(g)
                resizes += 1
                last = g
            }
            let n = w.step(to: Double(t) / 24)
            #expect(Self.near(n, cur))
            cur = n
        }
        #expect(w.arrived && resizes == 4)
        // every tick, resize ticks included, moved him at most a pixel, and he ends on a place of the last size
        let ends = ["left", "right"].map { last.point($0)! }
        #expect(ends.contains { $0.x == cur.x && $0.y == cur.feetRow })
    }

    @Test func reaimsMidWalk() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        w.go(to: "spot", run: true)
        var prev = w.step(to: 0)
        for t in 1...30 { prev = w.step(to: Double(t) / 24) }
        let away = prev
        #expect(away.pose == .run && away.facingRight)
        w.go(to: "rocks", run: true)
        // he turns where he is, with no jump, then walks back
        for t in 31...38 {
            let p = w.step(to: Double(t) / 24)
            #expect(p.pose == .turn)
            #expect(p.x == away.x && p.feetRow == away.feetRow)
        }
        var t = 39
        var last = w.step(to: Double(t) / 24)
        #expect(!last.facingRight)
        while !w.arrived && t < 400 {
            t += 1
            let p = w.step(to: Double(t) / 24)
            #expect(Self.near(p, last))
            last = p
        }
        let rocks = Self.graph().point("rocks")!
        #expect(w.arrived && last.x == rocks.x && last.feetRow == rocks.y)
    }

    @Test func doorAndHiddenEdges() {
        // the door edge (its door at rocks) hides him for its 3 s but the second he stands in the doorway going in
        // and the 0.4 s he stands there coming out; the hidden edge for its 2 s; each out at the far end
        for (from, to, ticks) in [("rocks", "door", 72 - 23), ("door", "hatch", 48), ("hatch", "door", 48), ("door", "rocks", 72 - 9)] {
            for run in [false, true] {
                var w = Walker(graph: Self.graph(), at: from)
                w.go(to: to, run: run)
                var last = w.step(to: 0)
                var hiddenTicks = 0
                var t = 0
                while !w.arrived && t < 24 * 30 {
                    t += 1
                    last = w.step(to: Double(t) / 24)
                    if last.hidden { hiddenTicks += 1 }
                }
                #expect(hiddenTicks == ticks)
                let far = Self.graph().point(to)!
                #expect(!last.hidden && last.x == far.x && last.feetRow == far.y)
            }
        }
    }

    /// The door swings as he goes through it, as fyr's does (routine.ts:29-35, 61-67; walk.ts:107): going in, it
    /// opens over 0.6 s while he stands in the doorway, he is gone at 1 s and it shuts from 1.4 to 2 s behind him;
    /// coming out, it opens over the 0.6 s before he steps into the doorway, 0.4 s before the edge ends, and shuts
    /// from 0.8 to 1.4 s after it, behind him. The door is at the edge's first place.
    @Test func theDoorSwingsAsHeGoesThrough() {
        func open(_ p: ManPlacement) -> Double { p.door?.place == "rocks" ? p.door!.open : 0 }
        let rocks = Self.graph().point("rocks")!, door = Self.graph().point("door")!
        var w = Walker(graph: Self.graph(), at: "rocks")
        w.go(to: "door", run: false)
        var p = w.step(to: 0)
        var opens: [Double] = [], shown: [Bool] = []
        for t in 1...73 {
            p = w.step(to: Double(t) / 24)
            opens.append(open(p))
            shown.append(!p.hidden)
            if !p.hidden && t < 73 { #expect(p.x == rocks.x && p.feetRow == rocks.y, "tick \(t)") }
        }
        // opening while he stands there, wide open, then shut behind him
        #expect(opens[0] > 0 && opens[0] < 0.1)
        #expect(opens[6] > 0.4 && opens[6] < 0.6)
        #expect(opens[14...32].allSatisfy { $0 == 1 })
        #expect(opens[33] < 1 && opens[47] == 0 && opens[48...].allSatisfy { $0 == 0 })
        #expect(zip(opens[0..<14], opens[1..<15]).allSatisfy { $0 <= $1 })
        #expect(shown[0..<23].allSatisfy { $0 } && shown[23..<72].allSatisfy { !$0 } && shown[72])
        #expect(p.x == door.x && p.feetRow == door.y)

        // and back out, through the door at rocks, then on to the spot
        w.go(to: "spot", run: false)
        opens = []
        shown = []
        var t = 73
        while t < 73 + 24 * 6 {
            t += 1
            p = w.step(to: Double(t) / 24)
            opens.append(open(p))
            shown.append(!p.hidden)
        }
        // shut until a second before the edge ends, open as he steps out 0.4 s before it, shut again behind him
        #expect(opens[0...48].allSatisfy { $0 == 0 })
        #expect(opens[49] > 0 && opens[63...91].allSatisfy { $0 == 1 })
        #expect(shown[0..<63].allSatisfy { !$0 } && shown[63...].allSatisfy { $0 })
        #expect(opens[92] < 1 && opens[106...].allSatisfy { $0 == 0 })
    }

    /// The walker names the place he has arrived at, and nothing while he is on his way. Of two places at one spot he
    /// is at the one he walked to.
    @Test func heIsAtThePlaceHeWalkedTo() {
        var places = Self.places()
        places["spotToo"] = places["spot"]
        let graph = PlaceGraph(
            places: places,
            edges: Self.edges + [PathEdge(from: "rocks", to: "spotToo", kind: .walk)],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        var w = Walker(graph: graph, at: "rocks")
        #expect(w.step(to: 0).place == "rocks")
        w.go(to: "spotToo", run: false)
        var t = 0
        var last = w.step(to: 0)
        while !w.arrived && t < 24 * 60 {
            t += 1
            last = w.step(to: Double(t) / 24)
            if !w.arrived { #expect(last.place == nil, "tick \(t)") }
        }
        #expect(last.place == "spotToo")
        // Going through a door he is at neither end.
        var d = Walker(graph: Self.graph(), at: "rocks")
        d.go(to: "door", run: false)
        let doorway = d.step(to: 1.0 / 24)
        #expect(!doorway.hidden && doorway.place == nil)
    }

    @Test func reachingForAnUnreachablePlace() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        let toIsland = w.go(to: "island", run: false)
        #expect(!toIsland)
        let toNowhere = w.go(to: "nowhere", run: false)
        #expect(!toNowhere)
        #expect(w.arrived)
        #expect(w.seconds(to: "island", run: false) == nil)
        #expect(w.seconds(to: "nowhere", run: true) == nil)
    }

    @Test func legsFollowTheClock() {
        for (run, perSecond) in [(false, 3), (true, 6)] {
            var w = Walker(graph: Self.graph(), at: "rocks")
            w.go(to: "spot", run: run)
            var prev = w.step(to: 0)
            var changes = 0
            for t in 1...48 {
                let p = w.step(to: Double(t) / 24)
                if p.pose == .turn { prev = p; continue }
                #expect(p.pose == (run ? .run : .walk))
                if t > 24 && p.frame != prev.frame { changes += 1 }
                prev = p
            }
            #expect(abs(changes - perSecond) <= 1)
        }
    }

    @Test func resizeKeepsHisSpot() {
        var w = Walker(graph: Self.shore(width: 960), at: "left")
        w.go(to: "right", run: true)
        var t = 0
        var p = w.step(to: 0)
        let a = Self.shore(width: 960).point("left")!, b = Self.shore(width: 960).point("right")!
        while t < 600 {
            t += 1
            p = w.step(to: Double(t) / 24)
            if abs(p.x - a.x) * 3 >= abs(b.x - a.x) { break }
        }
        let wide = Self.shore(width: 1501)
        let b2 = wide.point("right")!
        #expect(b2.x != b.x)
        w.resize(wide)
        let q = w.hold(to: Double(t) / 24)
        // as far from the end he walks to as before, which moved with the right edge
        #expect(q.x - b2.x == p.x - b.x && q.feetRow - b2.y == p.feetRow - b.y)
        // and he walks on to the far end of the new edge
        var last = q
        while !w.arrived && t < 24 * 600 {
            t += 1
            last = w.step(to: Double(t) / 24)
        }
        #expect(last.x == b2.x && last.feetRow == b2.y)
    }

    @Test func changedEdgesDropTheRoute() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        w.go(to: "gallery", run: false)
        var p = w.step(to: 0)
        for t in 1...60 { p = w.step(to: Double(t) / 24) }
        // fewer edges: the indices he was walking no longer mean the same
        let changed = PlaceGraph(
            places: Self.places(), edges: Array(Self.edges.reversed()), width: 960, height: 600,
            horizonRow: 400, scriptSeconds: [:])
        w.resize(changed)
        let q = w.step(to: 61.0 / 24)
        #expect(Self.onGrid(q))
        #expect(q.x >= 0 && q.x <= 960 - 48)
        // a way he can still take works, from wherever he stands, one pixel a tick
        let routed = w.go(to: "spot", run: true)
        #expect(routed)
        var last = q
        var t = 61
        while !w.arrived && t < 24 * 600 {
            t += 1
            let n = w.step(to: Double(t) / 24)
            if !n.hidden && !last.hidden { #expect(Self.near(n, last)) }
            last = n
        }
        let spot = changed.point("spot")!
        #expect(last.x == spot.x && last.feetRow == spot.y)
        #expect(p.x >= 0)
    }

    @Test func badTimesMoveNowhere() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        w.go(to: "spot", run: false)
        let start = w.step(to: 0)
        for t in [Double.nan, .infinity, -.infinity, -5, 0] {
            let p = w.step(to: t)
            #expect(p == start)
        }
        // a huge time is clamped: he arrives, and the call returns at once
        let end = w.step(to: 1e300)
        let spot = Self.graph().point("spot")!
        #expect(w.arrived && end.x == spot.x && end.feetRow == spot.y)
        let again = w.step(to: Double.greatestFiniteMagnitude)
        #expect(again == end)
    }

    @Test func tinyWindowClips() {
        let g = PlaceGraph(places: Self.places(), edges: Self.edges, width: 320, height: 200, horizonRow: 400, scriptSeconds: [:])
        for name in Self.places().keys {
            let pt = g.point(name)!
            #expect(pt.x >= 0 && pt.x <= 320 - Self.manWidth && pt.x % Self.g == 0)
            #expect(pt.y <= 200 && pt.y >= Self.manHeight && (400 - pt.y) % Self.g == 0)
        }
        var w = Walker(graph: g, at: "rocks")
        w.go(to: "gallery", run: true)
        for t in 0..<2000 { _ = w.step(to: Double(t) / 24) }
        #expect(w.arrived)
        #expect(g.point("nowhere") == nil)
    }

    @Test func secondsToAPlace() {
        for run in [false, true] {
            for dest in ["gallery", "spot", "door", "hatch"] {
                var w = Walker(graph: Self.graph(), at: "rocks")
                let predicted = w.seconds(to: dest, run: run)!
                w.go(to: dest, run: run)
                _ = w.step(to: 0)
                var k = 0
                while !w.arrived && k < 24 * 600 {
                    k += 1
                    _ = w.step(to: Double(k) / 24)
                }
                #expect(abs(Double(k) / 24 - predicted) <= 1.0 / 24 + 1e-9)
            }
        }
    }

    /// While the scene stands still he keeps his place, and when it moves again he takes his next step from
    /// there: minutes held add no ticks to catch up.
    @Test func holdingTheClockKeepsHimWhereHeStood() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        w.go(to: "spot", run: false)
        var last = w.step(to: 0)
        for k in 1...12 { last = w.step(to: Double(k) / 24) }
        let held = w.hold(to: 0.5 + 180)
        #expect(held == last)
        let resumed = w.step(to: 0.5 + 180 + 1.0 / 24)
        #expect(Self.near(resumed, held))
        #expect(!w.arrived)
    }

    // MARK: A still scene

    /// Steps him a tick at a time until he arrives or `limit` ticks pass, checking every tick: at most one of his
    /// pixels on each axis, and on his grid. Returns the placements, the first one included.
    static func walk(_ w: inout Walker, from t: inout Int, limit: Int = 24 * 600) -> [ManPlacement] {
        var seen = [w.step(to: Double(t) / 24)]
        while !w.arrived && t < limit {
            t += 1
            let p = w.step(to: Double(t) / 24)
            if !p.hidden && !seen.last!.hidden { #expect(near(p, seen.last!), "jumped at tick \(t)") }
            #expect(onGrid(p))
            seen.append(p)
        }
        return seen
    }

    /// For a still scene only, where nothing moves: he is shown at once where he is wanted.
    @Test func jumpOnlyMovesWhereNothingMoves() {
        let g = Self.graph()
        var w = Walker(graph: g, at: "rocks")
        w.go(to: "gallery", run: true)
        for k in 0...30 { _ = w.step(to: Double(k) / 24) }
        #expect(!w.arrived)
        let jumped = w.jump(to: "spot")
        #expect(jumped)
        let there = w.hold(to: 31.0 / 24)
        let spot = g.point("spot")!
        #expect(there.x == spot.x && there.feetRow == spot.y && there.place == "spot" && !there.hidden)
        #expect(w.arrived && !w.offGraph)
        let nowhere = w.jump(to: "nowhere")
        #expect(!nowhere)
        // and he walks on from there when the scene moves again
        w.go(to: "rocks", run: false)
        var t = 31
        let on = Self.walk(&w, from: &t)
        #expect(on.last!.place == "rocks")
    }

    /// A run cut short by being set down off the graph is no run any more: the walk back onto it ends no run, so the
    /// cap's settle never follows a plain walk.
    @Test func aRejoinAfterAStrandedRunEndsNoRun() {
        var w = Walker(graph: Self.graph(), at: "rocks")
        let going = w.go(to: "spot", run: true)
        #expect(going)
        _ = w.step(to: 1)
        #expect(!w.arrived)
        let here = w.step(to: 1)
        w.strand(atX: here.x, feetRow: here.feetRow + 3)
        var t = 1.0
        while !w.arrived, t < 30 {
            t += 1.0 / 24
            _ = w.step(to: t)
        }
        #expect(w.runEndTick == nil)
    }

    /// Set down 3 px from a place no edge touches and 20 px from his watch, he is stranded at the watch, the nearest
    /// place his paths reach, and walks from there to the lantern; never at the island, from which no way leads.
    @Test func aCutRideNearAPlaceWithoutPathsStrandsOnHisPaths() {
        let g = PlaceGraph(
            places: ["watch": Anchor(x: 600, y: 0), "lantern": Anchor(x: 700, y: 0), "buoy": Anchor(x: 623, y: 0)],
            edges: [PathEdge(from: "watch", to: "lantern", kind: .walk)], width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        var w = Walker(graph: g, at: "watch")
        _ = w.step(to: 0)
        w.strand(atX: 620, feetRow: 400)
        let set = w.step(to: 0)
        #expect(set.x == 620 && set.place == nil)
        let going = w.go(to: "lantern", run: true)
        #expect(going, "a way leads to the lantern from where he was set down")
        var t = 0.0, back = false
        var prev = set
        while !w.arrived, t < 30 {
            t += 1.0 / 24
            let p = w.step(to: t)
            #expect(Self.near(p, prev))
            back = back || p.x == 600
            prev = p
        }
        #expect(back, "back onto his paths at the watch")
        #expect(prev.place == "lantern")
    }

    /// Two places share the pixel a ride ends on, the gallery's end and his watch, and only the gallery's end is
    /// reached the long way round: set down there, he stands at the place the ride named and walks nowhere to it.
    @Test func aRideEndingWhereTwoPlacesMeetStandsAtTheOneItNamed() {
        let g = PlaceGraph(
            places: ["end": Anchor(x: 600, y: 0), "watch": Anchor(x: 600, y: 0), "hatch": Anchor(x: 500, y: 0)],
            edges: [PathEdge(from: "hatch", to: "end", kind: .walk), PathEdge(from: "hatch", to: "watch", kind: .walk)],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        for (preferring, at) in [([String](), "end"), (["watch"], "watch")] {
            var w = Walker(graph: g, at: "watch")
            _ = w.step(to: 0)
            w.strand(atX: 600, feetRow: 400, preferring: preferring)
            let going = w.go(to: "watch", run: false)
            #expect(going)
            var t = 0.0, left = false
            while !w.arrived, t < 30 {
                t += 1.0 / 24
                left = left || w.step(to: t).x < 600
            }
            // Without the ride's place he is at the first by name and walks round by the hatch to his watch.
            #expect(left == (at == "end"), "preferring \(preferring)")
            #expect(w.step(to: t + 1).place == "watch")
        }
    }

    // MARK: Keeping to walk edges

    /// a —walk 40 px— b, and a —hidden, 0.1 s— b. (`shortest` weighs a door edge as its length and its seconds, so a
    /// door between the same two places is never cheaper than the walk; a hidden edge of 0.1 s costs 1.2 px.)
    @Test func walkOnlyTakesTheWalkWhereAHiddenEdgeIsCheaper() {
        let g = PlaceGraph(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: 140, y: 0)],
            edges: [PathEdge(from: "a", to: "b", kind: .walk), PathEdge(from: "a", to: "b", kind: .hidden, seconds: 0.1)],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        func run(walkOnly: Bool) -> (inside: Bool, at: String?) {
            var w = Walker(graph: g, at: "a")
            _ = w.step(to: 0)
            let went = w.go(to: "b", run: false, walkOnly: walkOnly)
        #expect(went)
            var t = 0.0, saw = false
            var p = w.step(to: 0)
            while !w.arrived, t < 30 {
                t += 1.0 / 24
                p = w.step(to: t)
                saw = saw || p.inside || p.wasInside
            }
            return (saw, w.step(to: t + 1).place)
        }
        #expect(run(walkOnly: false).inside)
        let kept = run(walkOnly: true)
        #expect(!kept.inside)
        #expect(kept.at == "b")
    }

    @Test func aStepThatSpansAWholeHiddenEdgeSaysHeWasInside() {
        let g = PlaceGraph(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: 140, y: 0)],
            edges: [PathEdge(from: "a", to: "b", kind: .hidden, seconds: 0.5)],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        var w = Walker(graph: g, at: "a")
        _ = w.step(to: 0)
        let went = w.go(to: "b", run: false)
        #expect(went)
        let p = w.step(to: 5)
        #expect(p.place == "b")
        #expect(!p.inside)
        #expect(p.wasInside)
        #expect(!w.step(to: 6).wasInside)
    }

    @Test func walkOnlyWithNoWalkWayFailsAndChangesNothing() {
        let g = PlaceGraph(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: 400, y: 60)],
            edges: [PathEdge(from: "a", to: "b", kind: .door, seconds: 3)],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        var w = Walker(graph: g, at: "a")
        _ = w.step(to: 0)
        var untouched = w
        let went = w.go(to: "b", run: false, walkOnly: true)
        #expect(!went)
        #expect(w.step(to: 5) == untouched.step(to: 5))
        #expect(w.arrived)
    }

    @Test func walkOnlyMidWalkTurnsBackOverWalkEdges() {
        let g = PlaceGraph(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: 400, y: 0)],
            edges: [PathEdge(from: "a", to: "b", kind: .walk)], width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
        var w = Walker(graph: g, at: "a")
        _ = w.step(to: 0)
        let went = w.go(to: "b", run: false)
        #expect(went)
        _ = w.step(to: 2)
        #expect(!w.arrived)
        let back = w.go(to: "a", run: false, walkOnly: true)
        #expect(back)
        var t = 2.0, saw = false
        while !w.arrived, t < 60 {
            t += 1.0 / 24
            let p = w.step(to: t)
            saw = saw || p.inside || p.wasInside
        }
        #expect(!saw)
        #expect(w.step(to: t + 1).place == "a")
    }
}
