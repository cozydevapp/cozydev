import Foundation
import Testing
@testable import CozyCore

/// He stops on the pixel of a walk edge he is on and stands at rest there, walks back to that point from either side
/// and goes on from it the way his route wants: where the alarm finds him he sets a carried thing down, and fetches
/// it afterwards.
@Suite struct WalkerStopTests {
    /// a (x 100), b (x 300) and c (x 500) on the horizon, walked a–b and b–c, and a hidden edge from c in.
    static func graph(b: Int = 300, c: Int = 500) -> PlaceGraph {
        PlaceGraph(
            places: [
                "a": Anchor(x: 100, y: 0), "b": Anchor(x: b, y: 0), "c": Anchor(x: c, y: 0),
                "in": Anchor(x: c + 200, y: 60),
            ],
            edges: [
                PathEdge(from: "a", to: "b", kind: .walk), PathEdge(from: "b", to: "c", kind: .walk),
                PathEdge(from: "c", to: "in", kind: .hidden, seconds: 1),
            ],
            width: 960, height: 600, horizonRow: 400, scriptSeconds: [:])
    }

    /// A walker on its own clock, a tick at a time.
    struct Clock {
        var w: Walker
        var t = 0

        init(at place: String) {
            w = Walker(graph: WalkerStopTests.graph(), at: place)
            _ = w.step(to: 0)
        }

        mutating func tick() -> ManPlacement {
            t += 1
            return w.step(to: Double(t) / 24)
        }

        /// Ticks until he has arrived, at most a minute, and every placement on the way.
        mutating func walk() -> [ManPlacement] {
            var seen: [ManPlacement] = []
            while !w.arrived && seen.count < 24 * 60 { seen.append(tick()) }
            return seen
        }

        /// Ticks until his x is the one asked for.
        mutating func walk(untilX x: Int) {
            var n = 0
            while w.spot.x != x && n < 24 * 60 {
                _ = tick()
                n += 1
            }
        }

        /// Where he is now, the clock not moved.
        var now: ManPlacement {
            var still = w
            return still.step(to: Double(t) / 24)
        }
    }

    /// From a toward c, halted a quarter along a–b, at x 150.
    static func halted() -> Clock {
        var c = Clock(at: "a")
        c.w.go(to: "c", run: false)
        c.walk(untilX: 150)
        c.w.halt()
        return c
    }

    /// How many turns he starts on the way.
    static func turns(_ seen: [ManPlacement]) -> Int {
        zip([nil] + seen.map(\.pose), seen.map(\.pose)).filter { $0.0 != .turn && $0.1 == .turn }.count
    }

    @Test func haltedOnAnEdgeHeIsAtRestOnIt() {
        var c = Clock(at: "a")
        c.w.go(to: "c", run: false)
        for _ in 0..<40 { _ = c.tick() }
        c.w.halt()
        let p = c.now
        #expect(c.w.arrived && !c.w.offGraph)
        #expect(p.place == nil && c.w.restingAt == nil)
        #expect(c.w.stop == Walker.Stop(from: "a", to: "b", steps: p.x - 100, of: 200))
        #expect(p.x > 100)
        for _ in 0..<24 { #expect(c.tick().x == p.x) }
        #expect(c.w.stop?.steps == p.x - 100)
    }

    @Test func fromAPointHeGoesOnTheWayTheRouteWants() {
        var on = Self.halted()
        // He stands a second at the point first, so he sets out from it at rest.
        for _ in 0..<24 { _ = on.tick() }
        #expect(on.w.arrived && on.now.x == 150)
        on.w.go(to: "c", run: false)
        let ahead = on.walk()
        #expect(on.now.place == "c")
        #expect(Self.turns(ahead) == 0)
        #expect(zip([150] + ahead.map(\.x), ahead.map(\.x)).allSatisfy { $0.0 <= $0.1 })

        var back = Self.halted()
        for _ in 0..<24 { _ = back.tick() }
        back.w.go(to: "a", run: false)
        let behind = back.walk()
        #expect(back.now.place == "a")
        #expect(Self.turns(behind) == 1)
        #expect(zip([150] + behind.map(\.x), behind.map(\.x)).allSatisfy { $0.0 >= $0.1 })
    }

    @Test func heWalksBackToAPointFromEitherSide() throws {
        let halted = Self.halted()
        let stop = try #require(halted.w.stop)
        let here = halted.now
        for side in ["c", "a"] {
            var c = halted
            c.w.go(to: side, run: false)
            _ = c.walk()
            #expect(c.now.place == side)
            let aimed = c.w.go(to: stop, run: false)
            #expect(aimed, "from \(side)")
            _ = c.walk()
            let p = c.now
            #expect(c.w.arrived, "from \(side)")
            #expect(p.x == here.x && p.feetRow == here.feetRow, "from \(side)")
            #expect(c.w.stop == stop, "from \(side)")
        }
    }

    @Test func onTheStopsOwnEdgeHeGoesStraightBackToIt() throws {
        var c = Self.halted()
        let stop = try #require(c.w.stop)
        c.w.go(to: "b", run: false)
        c.walk(untilX: 250)
        c.w.go(to: stop, run: false)
        let seen = c.walk()
        #expect(Self.turns(seen) == 1)
        #expect(zip([250] + seen.map(\.x), seen.map(\.x)).allSatisfy { $0.0 >= $0.1 })
        #expect(seen.allSatisfy { $0.x != 100 && $0.x != 300 && $0.place == nil })
        #expect(c.now.x == 150 && c.w.stop == stop)
    }

    @Test func theSecondsFromAPointAreWhatWasLeftOfTheWay() throws {
        var c = Clock(at: "a")
        let whole = try #require(c.w.seconds(to: "c", run: false))
        c.w.go(to: "c", run: false)
        for _ in 0..<40 { _ = c.tick() }
        c.w.halt()
        // He stands there a second first: the count is from the point, not from where a walk would have him.
        for _ in 0..<24 { _ = c.tick() }
        let left = try #require(c.w.seconds(to: "c", run: false))
        #expect(abs(whole - 40.0 / 24 - left) <= 1.0 / 24 + 1e-9, "\(whole) at a, \(left) at the point")
    }

    @Test func haltedOnAHiddenEdgeHeComesOutFirst() {
        var c = Clock(at: "in")
        c.w.go(to: "a", run: false)
        for _ in 0..<3 { _ = c.tick() }
        #expect(c.now.hidden)
        c.w.halt()
        #expect(!c.w.arrived)
        let seen = c.walk()
        // The hidden edge's second, and the tick on which he stands at its far end.
        #expect(seen.count >= 24 - 3)
        #expect(c.w.arrived && c.now.place == "c")
        let p = c.now
        for _ in 0..<24 { #expect(c.tick().x == p.x) }
        #expect(c.w.restingAt == "c")
    }

    @Test func aResizeKeepsHimAtHisPoint() {
        var c = Self.halted()
        c.w.resize(Self.graph(b: 500, c: 700))
        let p = c.w.hold(to: Double(c.t) / 24)
        #expect(c.w.arrived && !c.w.offGraph)
        #expect(c.w.stop?.from == "a" && c.w.stop?.to == "b")
        // A quarter along the 400-pixel edge.
        #expect(p.x == 200)
    }

    /// On his way back to the point from c, the window grows under him on the stop's own edge: he still stops as far
    /// along it, not at its end.
    @Test func aResizeOnTheWayToAPointKeepsItAsFarAlong() throws {
        var c = Self.halted()
        let stop = try #require(c.w.stop)
        c.w.go(to: "c", run: false)
        _ = c.walk()
        c.w.go(to: stop, run: false)
        c.walk(untilX: 250)
        c.w.resize(Self.graph(b: 500, c: 700))
        _ = c.walk()
        #expect(c.w.arrived && c.now.x == 200)
        #expect(c.w.stop?.from == "a" && c.w.stop?.to == "b")
    }

    /// Aimed at a stop a pixel from an end, the edge shrinks before he sets off and the stop rounds onto that end: he
    /// stays at the place there, and never springs to the edge's far end.
    @Test func aStopAResizeRoundsOntoAnEndLeavesHimAtThatPlace() {
        for (from, steps) in [("a", 1), ("b", 199)] {
            var c = Clock(at: from)
            c.w.go(to: Walker.Stop(from: "a", to: "b", steps: steps, of: 200), run: false)
            c.w.resize(Self.graph(b: 150))
            let seen = c.walk()
            let x = from == "a" ? 100 : 150
            #expect(c.w.restingAt == from && c.now.x == x, "from \(from)")
            #expect(seen.allSatisfy { $0.x == x }, "from \(from)")
        }
    }

    /// Two places on one pixel, walked between as a ride's start is: he ends at the one he went to, not the edge's
    /// first (a bug of this pass, which left every ride waiting for him).
    @Test func onAnEdgeOfNoLengthHeEndsAtThePlaceHeWentTo() {
        let g = PlaceGraph(
            places: ["pier": Anchor(x: 300, y: 0), "r0": Anchor(x: 300, y: 0)],
            edges: [PathEdge(from: "pier", to: "r0", kind: .walk)], width: 960, height: 600, horizonRow: 400,
            scriptSeconds: [:])
        for (from, to) in [("pier", "r0"), ("r0", "pier")] {
            var w = Walker(graph: g, at: from)
            _ = w.step(to: 0)
            w.go(to: to, run: false)
            let p = w.step(to: 1)
            #expect(w.restingAt == to && p.place == to, "\(from) to \(to)")
        }
    }

    @Test func betweenSaysTheEdgeHeIsOn() {
        var c = Clock(at: "a")
        c.w.go(to: "b", run: false)
        let there = c.walk()
        #expect(there.dropLast().allSatisfy { $0.between == Between(from: "a", to: "b") })
        #expect(c.now.between == nil && c.now.place == "b")
        c.w.go(to: "a", run: false)
        let back = c.walk()
        #expect(back.dropLast().allSatisfy { $0.between == Between(from: "b", to: "a") })
        #expect(c.now.between == nil)

        let halted = Self.halted()
        #expect(halted.now.between == Between(from: "a", to: "b"))
    }
}
