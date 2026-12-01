import Foundation
import Testing
@testable import CozyCore

/// A way at an end of a hidden or a door edge plays in sight inside the edge's own seconds: the way in at the edge's
/// start, from its first tick, and the way out at its end, over its last ticks, its last key being the tick he arrives.
@Suite struct WalkerWayTests {
    /// His box in scene pixels.
    static let manWidth = ManSprites.pointSize.width * SceneGrid.manScale
    static let manHeight = ManSprites.pointSize.height * SceneGrid.manScale

    /// From behind on his right, 23 px out, walking left to the place over a second; clipped to the left of the place.
    static func way(
        _ keys: [WayKey] = [WayKey(t: 0, dx: 23, dy: 0, facingRight: false), WayKey(t: 1, dx: 0, dy: 0, facingRight: false)],
        into: [WayKey]? = nil
    ) -> Way {
        Way(out: keys, into: into, clip: WayClip(x: -200, y: -40, width: 200, height: 80))
    }

    /// Two places 100 px apart on a layer 960 wide, a at 100 and b at 200 (b from the right, so on a wider layer it
    /// moves right), a hidden edge of 4 s from a to b with these ways, and walk edges from b to c on its right (260)
    /// and to d on its left (150).
    static func graph(
        _ ways: PathWays?, kind: EdgeKind = .hidden, seconds: Double = 4, width: Int = 960
    ) -> PlaceGraph {
        PlaceGraph(
            places: [
                "a": Anchor(x: 100, y: 0), "b": Anchor(x: 760, y: 0, fromRight: true),
                "c": Anchor(x: 700, y: 0, fromRight: true), "d": Anchor(x: 810, y: 0, fromRight: true),
            ],
            edges: [
                PathEdge(from: "a", to: "b", kind: kind, seconds: seconds, ways: ways),
                PathEdge(from: "b", to: "c", kind: .walk), PathEdge(from: "b", to: "d", kind: .walk),
            ],
            width: width, height: 600, horizonRow: 400, scriptSeconds: [:])
    }

    /// His placements on ticks `from + 1 ... to`.
    static func play(_ w: inout Walker, from: Int = 0, to: Int) -> [Int: ManPlacement] {
        var seen: [Int: ManPlacement] = [:]
        for t in (from + 1)...to { seen[t] = w.step(to: Double(t) / 24) }
        return seen
    }

    static func walker(_ ways: PathWays?, kind: EdgeKind = .hidden, seconds: Double = 4, run: Bool = false) -> Walker {
        var w = Walker(graph: graph(ways, kind: kind, seconds: seconds), at: "a")
        _ = w.step(to: 0)
        w.go(to: "b", run: run)
        return w
    }

    @Test func theWayOutPlaysInTheEdgesLastSecond() {
        var w = Self.walker(PathWays(to: Self.way()))
        let seen = Self.play(&w, to: 97)
        for t in 1...72 {
            #expect(seen[t]!.hidden && seen[t]!.inside && seen[t]!.way == nil, "tick \(t)")
        }
        for t in 73...96 {
            let p = seen[t]!
            #expect(!p.hidden && !p.inside && p.way != nil && p.pose == .walk && !p.facingRight, "tick \(t)")
            #expect(p.x == 200 + Int((23 * (1 - Double(t - 73) / 24)).rounded()) && p.feetRow == 400, "tick \(t)")
            #expect(abs(seen[t + 1]!.x - p.x) <= 1, "tick \(t)")
            #expect(p.place == nil)
        }
        #expect(seen[73]!.x == 223)
        // The edge still takes 4 × 24 + 1 ticks: he arrives on the tick of the way's last key.
        let end = seen[97]!
        #expect(end.way == nil && end.place == "b" && end.x == 200 && !end.hidden && !end.inside && w.arrived)
    }

    @Test func theWayInPlaysBeforeHeIsGone() {
        var w = Self.walker(PathWays(from: Self.way()))
        let seen = Self.play(&w, to: 97)
        for t in 1...24 {
            let p = seen[t]!
            #expect(!p.hidden && !p.inside && p.way?.place == "a", "tick \(t)")
        }
        for t in 25...96 { #expect(seen[t]!.hidden && seen[t]!.way == nil, "tick \(t)") }
        #expect(seen[97]!.place == "b" && seen[97]!.x == 200 && !seen[97]!.hidden)
    }

    @Test func aWayInPlaysBackwardsWhenTheWayHasNoInto() {
        var w = Self.walker(PathWays(from: Self.way()))
        let seen = Self.play(&w, to: 25)
        // Out walks in from dx 23 to the place; backwards it walks from the place out to dx 23, facing as its keys.
        for t in 1...24 {
            #expect(seen[t]!.x == 100 + Int((23 * Double(t) / 24).rounded()) && !seen[t]!.facingRight, "tick \(t)")
        }
        #expect(seen[24]!.x == 123 && seen[25]!.hidden)

        // With `into` given, its keys play, and how long they take is how long the way in is.
        let into = [
            WayKey(t: 0, dx: 0, dy: 0, pose: .turn, facingRight: true),
            WayKey(t: 6.0 / 24, dx: 0, dy: 0, pose: .walk, facingRight: false),
            WayKey(t: 18.0 / 24, dx: 0, dy: 64, pose: .stand, facingRight: false),
        ]
        var v = Self.walker(PathWays(from: Self.way(into: into)))
        let shown = Self.play(&v, to: 19)
        for t in 1...5 {
            #expect(shown[t]!.pose == .turn && shown[t]!.facingRight && shown[t]!.x == 100 && shown[t]!.feetRow == 400)
        }
        #expect(shown[6]!.pose == .walk && !shown[6]!.facingRight && shown[6]!.feetRow == 400)
        #expect(shown[12]!.feetRow == 432 && shown[12]!.x == 100)
        #expect(shown[18]!.feetRow == 464 && shown[18]!.pose == .stand && shown[18]!.way != nil)
        #expect(shown[19]!.hidden && shown[19]!.way == nil)
    }

    @Test func aWayPlayedBackwardsDrawsEachStretchAsItWasDrawnGoingOut() {
        // Out walks in from dx 23 and stands at the place: the stretch is drawn walking. Backwards the same stretch
        // is drawn walking too, not in the stand of the key it now starts at.
        let out = [
            WayKey(t: 0, dx: 23, dy: 0, pose: .walk, facingRight: false),
            WayKey(t: 1, dx: 0, dy: 0, pose: .stand, facingRight: true),
        ]
        var w = Self.walker(PathWays(from: Self.way(out)))
        let seen = Self.play(&w, to: 25)
        for t in 1...23 { #expect(seen[t]!.pose == .walk && !seen[t]!.facingRight, "tick \(t)") }
        #expect(seen[25]!.hidden)
    }

    @Test func theClipAndExtentAreAbsolute() {
        var w = Self.walker(PathWays(from: Self.way(), to: Self.way()))
        let seen = Self.play(&w, to: 97)
        // a's point is (100, 400), b's (200, 400); the clip is 200 × 80 from (−200, −40), his box 23 × 22 at dx 23
        // and at dx 0.
        let extentWidth = 23 + Self.manWidth
        #expect(seen[1]!.way == WayState(
            clip: SceneBox(x: -100, y: 360, width: 200, height: 80),
            extent: SceneBox(x: 100, y: 400 - Self.manHeight, width: extentWidth, height: Self.manHeight), place: "a"))
        #expect(seen[80]!.way == WayState(
            clip: SceneBox(x: 0, y: 360, width: 200, height: 80),
            extent: SceneBox(x: 200, y: 400 - Self.manHeight, width: extentWidth, height: Self.manHeight), place: "b"))

        // A way that rises: the extent reaches over his top at the highest key.
        let rise = Self.way([
            WayKey(t: 0, dx: 0, dy: 38, pose: .stand, facingRight: false),
            WayKey(t: 0.5, dx: -12, dy: -15, pose: .stand, facingRight: false),
            WayKey(t: 1, dx: 0, dy: 0, pose: .stand, facingRight: false),
        ])
        var r = Self.walker(PathWays(to: rise))
        let up = Self.play(&r, to: 80)
        #expect(up[80]!.way?.extent == SceneBox(
            x: 188, y: 400 - 15 - Self.manHeight, width: 12 + Self.manWidth, height: 38 + 15 + Self.manHeight))
    }

    @Test func anEdgeWithoutAWayIsAsBefore() {
        for ways in [nil, PathWays()] as [PathWays?] {
            // Going in through the door at a: in the doorway for a second, then gone.
            var w = Self.walker(ways, kind: .door, seconds: 3)
            let seen = Self.play(&w, to: 73)
            for t in 1...23 { #expect(!seen[t]!.hidden && seen[t]!.x == 100 && seen[t]!.way == nil, "tick \(t)") }
            for t in 24...72 { #expect(seen[t]!.hidden && seen[t]!.inside && seen[t]!.way == nil, "tick \(t)") }
            #expect(seen[73]!.place == "b")

            // Coming out of it: in the doorway 0.4 s before the edge ends.
            var back = Walker(graph: Self.graph(ways, kind: .door, seconds: 3), at: "b")
            _ = back.step(to: 0)
            back.go(to: "a", run: false)
            let out = Self.play(&back, to: 73)
            for t in 1...63 { #expect(out[t]!.hidden && out[t]!.way == nil, "tick \(t)") }
            for t in 64...72 { #expect(!out[t]!.hidden && !out[t]!.inside && out[t]!.x == 100, "tick \(t)") }
            #expect(out[73]!.place == "a")
            // and the door shuts behind him
            let after = Self.play(&back, from: 73, to: 73 + 24)
            #expect(after[73 + 1]!.door?.place == "a")
        }
    }

    @Test func aWayAtADoorEdgesFirstPlaceReplacesTheDoorway() {
        let keys = [
            WayKey(t: 0, dx: 24, dy: 0, facingRight: false), WayKey(t: 0.5, dx: 12, dy: 0, facingRight: false, open: 1),
            WayKey(t: 1, dx: 0, dy: 0, facingRight: false),
        ]
        var w = Self.walker(PathWays(from: Self.way(keys)), kind: .door, seconds: 3)
        let seen = Self.play(&w, to: 73 + 48)
        // No second standing in the doorway: the way moves him from the first tick, and the door is its keys' open.
        #expect(seen[1]!.x == 101)
        for t in 1...24 {
            let open = t <= 12 ? Double(t) / 12 : Double(24 - t) / 12
            #expect(!seen[t]!.hidden && seen[t]!.way != nil, "tick \(t)")
            #expect(seen[t]!.door?.place == "a" && abs(seen[t]!.door!.open - open) < 1e-9, "tick \(t)")
        }
        #expect(seen[12]!.door == DoorSwing(place: "a", open: 1))
        for t in 25...72 { #expect(seen[t]!.hidden && seen[t]!.door == nil, "tick \(t)") }
        #expect(seen[73]!.place == "b")
        for t in 73...(73 + 48) { #expect(seen[t]!.door == nil, "tick \(t)") }
    }

    @Test func theDoorFollowsTheKeys() {
        let keys = [
            WayKey(t: 0, dx: 24, dy: 0, facingRight: false), WayKey(t: 0.5, dx: 12, dy: 0, facingRight: false, open: 1),
            WayKey(t: 1, dx: 0, dy: 0, facingRight: false),
        ]
        var w = Self.walker(PathWays(to: Self.way(keys)))
        let seen = Self.play(&w, to: 97 + 24)
        for t in 1...72 { #expect(seen[t]!.door == nil, "tick \(t)") }
        for t in 73...96 {
            let j = t - 73
            let open = j <= 12 ? Double(j) / 12 : Double(24 - j) / 12
            #expect(seen[t]!.door?.place == "b" && abs(seen[t]!.door!.open - open) < 1e-9, "tick \(t)")
        }
        for t in 97...(97 + 24) { #expect(seen[t]!.door == nil, "tick \(t)") }

        // No key open, no door.
        var v = Self.walker(PathWays(to: Self.way()))
        let none = Self.play(&v, to: 97 + 24)
        #expect(none.values.allSatisfy { $0.door == nil })
    }

    /// Review focus 1: a new aim during a way waits for its end.
    @Test func aNewAimDuringAWayWaitsForItsEnd() {
        var w = Self.walker(PathWays(to: Self.way()))
        var seen = Self.play(&w, to: 84)
        #expect(seen[84]!.way != nil)
        let aimed = w.go(to: "a", run: false)
        #expect(aimed)
        seen = Self.play(&w, from: 84, to: 97 + 97)
        // He plays the way out to its end and reaches b at the edge's end, still on his way.
        for t in 85...96 { #expect(seen[t]!.way?.place == "b", "tick \(t)") }
        #expect(seen[97]!.x == 200 && seen[97]!.way == nil && !seen[97]!.hidden && seen[97]!.place == nil)
        // Then he takes the edge back, the way in at b first, never turning: the keys face him.
        #expect(seen[98]!.way?.place == "b" && seen[98]!.x == 201)
        for t in 85...(97 + 97) { #expect(seen[t]!.pose != .turn, "tick \(t)") }
        for t in 98...(97 + 24) { #expect(!seen[t]!.hidden && !seen[t]!.facingRight, "tick \(t)") }
        #expect(seen[97 + 25]!.hidden)
        #expect(seen[97 + 97]!.place == "a" && w.arrived)
    }

    @Test func heFacesAsTheLastKeyPlayed() {
        for facing in [false, true] {
            let keys = [
                WayKey(t: 0, dx: 23, dy: 0, facingRight: !facing), WayKey(t: 1, dx: 0, dy: 0, facingRight: facing),
            ]
            for (dest, right) in [("c", true), ("d", false)] {
                var w = Self.walker(PathWays(to: Self.way(keys)))
                let seen = Self.play(&w, to: 97)
                #expect(seen[97]!.place == "b" && seen[97]!.facingRight == facing)
                w.go(to: dest, run: false)
                let next = w.step(to: 98.0 / 24)
                #expect((next.pose == .turn) == (right != facing), "\(dest) facing right \(facing)")
            }
        }
    }

    @Test func noDoorSwingsBehindHimAfterAWay() {
        var w = Walker(graph: Self.graph(PathWays(from: Self.way()), kind: .door, seconds: 3), at: "b")
        _ = w.step(to: 0)
        w.go(to: "a", run: false)
        let seen = Self.play(&w, to: 73 + 48)
        #expect(seen[73]!.place == "a" && w.arrived)
        for t in 73...(73 + 48) { #expect(seen[t]!.door == nil, "tick \(t)") }
    }

    /// Review focus 2: holding the scene during a way finishes it.
    @Test func holdDuringAWayFinishesIt() {
        var w = Self.walker(PathWays(to: Self.way()))
        let seen = Self.play(&w, to: 80)
        #expect(seen[80]!.way != nil)
        let held = w.hold(to: 81.0 / 24)
        #expect(held.x == 200 && held.place == "b" && held.way == nil && !held.hidden && w.arrived)
        let after = Self.play(&w, from: 81, to: 81 + 30)
        #expect(after.values.allSatisfy { $0.way == nil && $0.x == 200 && $0.place == "b" })

        // During the way in the leg jumps to its hidden part.
        var v = Self.walker(PathWays(from: Self.way()))
        let going = Self.play(&v, to: 10)
        #expect(going[10]!.way != nil)
        let gone = v.hold(to: 11.0 / 24)
        #expect(gone.hidden && gone.inside && gone.way == nil && !v.arrived)
        let rest = Self.play(&v, from: 11, to: 11 + 72)
        #expect(rest.values.allSatisfy { $0.way == nil })
        #expect(v.arrived && rest[11 + 72]!.place == "b")
    }

    @Test func aWaysKeysFallOnTicks() {
        for keys in [
            [WayKey(t: 0, dx: 24, dy: 0, facingRight: false), WayKey(t: 5.0 / 24, dx: 12, dy: -6, facingRight: false),
             WayKey(t: 1, dx: 0, dy: 0, facingRight: false)],
            [WayKey(t: 0, dx: 12, dy: 0, facingRight: false), WayKey(t: 0.5, dx: 0, dy: 0, facingRight: false)],
        ] {
            let way = Self.way(keys)
            let outTicks = Int((way.seconds * 24).rounded())
            var w = Self.walker(PathWays(to: way))
            let seen = Self.play(&w, to: 97)
            #expect(seen.values.filter { $0.way != nil }.count == outTicks)
            for key in keys {
                let p = seen[97 - outTicks + Int((key.t * 24).rounded())]!
                #expect(p.x == 200 + key.dx && p.feetRow == 400 + key.dy, "key at \(key.t)")
            }
        }
    }

    /// Review focus 3: a resize during a way moves its clip with the place.
    @Test func aResizeDuringAWayMovesTheClipWithThePlace() {
        let ways = PathWays(to: Self.way())
        var w = Self.walker(ways)
        let seen = Self.play(&w, to: 80)
        #expect(seen[80]!.way?.clip.x == 0)
        w.resize(Self.graph(ways, width: 1000))
        let moved = w.step(to: 80.0 / 24)
        #expect(moved.way?.clip.x == 40 && moved.way?.extent.x == seen[80]!.way!.extent.x + 40)
        #expect(moved.x == seen[80]!.x + 40 && !moved.hidden)
        let on = w.step(to: 81.0 / 24)
        #expect(on.way != nil && on.x == 240 + Int((23 * (1 - 8.0 / 24)).rounded()))
    }

    @Test func heWaitsBeforeAWayWhileHeld() {
        var w = Self.walker(PathWays(from: Self.way()))
        w.holdsBeforeWay = true
        #expect(w.seconds(to: "b", run: false) == 97.0 / 24)
        let seen = Self.play(&w, to: 10)
        for t in 1...10 {
            let p = seen[t]!
            #expect(p.x == 100 && !p.hidden && !p.inside && p.way == nil && p.pose == .stand, "tick \(t)")
        }
        #expect(!w.arrived)
        w.holdsBeforeWay = false
        let next = w.step(to: 11.0 / 24)
        #expect(next.way?.place == "a" && next.x == 101)

        // A hiding edge whose start has no way is not held.
        var v = Self.walker(PathWays(to: Self.way()))
        v.holdsBeforeWay = true
        #expect(Self.play(&v, to: 1)[1]!.hidden)
    }

    // MARK: A way that stays in sight

    /// A ladder: "foot" at x 100 on the ground and "eave" 48 rows straight over it, joined by a hidden edge of 2 s whose
    /// one way, at the foot, lasts the edge and stays in sight; a walk edge from the foot to "c" at 300.
    static func ladderGraph() -> PlaceGraph {
        let ladder = Way(
            out: [
                WayKey(t: 0, dx: 0, dy: -48, pose: .ladder, facingRight: true),
                WayKey(t: 2, dx: 0, dy: 0, pose: .ladder, facingRight: true),
            ],
            clip: WayClip(x: -10, y: -90, width: 50, height: 100), sight: true)
        return PlaceGraph(
            places: ["foot": Anchor(x: 100, y: 0), "eave": Anchor(x: 100, y: 48), "c": Anchor(x: 300, y: 0)],
            edges: [
                PathEdge(from: "foot", to: "eave", kind: .hidden, seconds: 2, ways: PathWays(from: ladder)),
                PathEdge(from: "foot", to: "c", kind: .walk),
            ],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
    }

    /// Up the ladder and down again he is never out of sight: on every tick between the two places he is on the way's
    /// keys, a row a tick, in the way's pose with its frames cycling; and a scene held mid-way sets him at its end in
    /// sight, as it does a way out.
    @Test func aWayInSightIsWalkedInItsOwnPoseAndNeverHidesHim() {
        var w = Walker(graph: Self.ladderGraph(), at: "foot")
        _ = w.step(to: 0)
        w.go(to: "eave", run: false)
        let up = Self.play(&w, to: 49)
        for t in 1...48 {
            let p = up[t]!
            #expect(!p.hidden && !p.inside && p.pose == .ladder && p.way != nil, "tick \(t)")
            #expect(p.x == 100 && p.feetRow == 400 - t, "tick \(t): \(p.x), \(p.feetRow)")
        }
        #expect(Set((1...48).map { up[$0]!.frame }).count > 1, "the climb's frames cycle")
        #expect(up[49]!.place == "eave" && up[49]!.feetRow == 352 && !up[49]!.hidden && w.arrived)
        w.go(to: "foot", run: false)
        #expect(!w.routeHides(), "a way in sight does not take him out of sight")
        let down = Self.play(&w, from: 49, to: 49 + 49)
        for t in 50...97 {
            let p = down[t]!
            #expect(!p.hidden && !p.inside && p.pose == .ladder && p.x == 100, "tick \(t)")
            #expect(p.feetRow == 352 + (t - 49) - 1, "tick \(t): \(p.feetRow)")
        }
        #expect(down[98]!.place == "foot" && down[98]!.feetRow == 400)

        // Held half way up, he is at the top in sight, not left out of sight on the edge.
        var v = Walker(graph: Self.ladderGraph(), at: "foot")
        _ = v.step(to: 0)
        v.go(to: "eave", run: false)
        _ = Self.play(&v, to: 24)
        let held = v.hold(to: 25.0 / 24)
        #expect(!held.hidden && !held.inside && held.place == "eave" && held.feetRow == 352 && v.arrived)
    }

    /// Sent elsewhere half way up, he climbs to the top, then comes back down the ladder and walks on: never out of
    /// sight, never off the ladder's line between its two places, and never more than a pixel a tick.
    @Test func takenMidWayHeFinishesItAndComesBackDown() {
        var w = Walker(graph: Self.ladderGraph(), at: "foot")
        _ = w.step(to: 0)
        w.go(to: "eave", run: false)
        var seen = Self.play(&w, to: 24)
        #expect(seen[24]!.feetRow == 376)
        let aimed = w.go(to: "c", run: false)
        #expect(aimed)
        seen.merge(Self.play(&w, from: 24, to: 24 + 25 + 49 + 24 * 20)) { $1 }
        let ticks = seen.keys.sorted()
        let top = ticks.first { seen[$0]!.place == nil && seen[$0]!.feetRow == 352 }
        let bottom = ticks.first { t in top.map { t > $0 } == true && seen[t]!.feetRow == 400 }
        let there = ticks.first { seen[$0]!.place == "c" }
        #expect(top != nil && bottom != nil && there != nil && top! < bottom! && bottom! < there!)
        for t in ticks {
            let p = seen[t]!
            #expect(!p.hidden && !p.inside, "tick \(t)")
            if p.feetRow != 400 { #expect(p.x == 100 && (352...400).contains(p.feetRow), "tick \(t): \(p.x), \(p.feetRow)") }
            if let before = seen[t - 1] {
                #expect(abs(p.x - before.x) <= 1 && abs(p.feetRow - before.feetRow) <= 1, "tick \(t)")
            }
        }
    }

    @Test func runningDoesNotShortenAWay() {
        var w = Self.walker(PathWays(to: Self.way()), run: true)
        let seen = Self.play(&w, to: 97)
        #expect(seen.values.filter { $0.way != nil }.count == 24)
        #expect(seen[96]!.way != nil && seen[97]!.place == "b")
    }
}
