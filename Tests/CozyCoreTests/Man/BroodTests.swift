import Foundation
import Testing
@testable import CozyCore

/// The small klumps, one for each subagent: out of his cap and away by the exit, and home again.
@Suite struct BroodTests {
    typealias Spot = (x: Double, y: Double)

    /// He stands with his feet on row 400, the top of his cap 22 pt over them.
    static let ground = 400.0
    static let cap: Spot = (500, 378)

    /// An exit on his ground, `away` points right of him, or left of him when it is under 0.
    static func exit(_ away: Double) -> Spot { (cap.x + away, ground) }

    /// The middle of a small klump's foot, as its box has it.
    static func foot(_ small: SmallKlump) -> Spot {
        (Double(small.x) + Double(ThingSprites.smallKlumpSize.width) / 2, Double(small.feetRow))
    }

    static func distance(_ a: Spot, _ b: Spot) -> Double {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    /// One small klump's trip as it was seen: the ticks it was first and last in sight, and where.
    struct Trip {
        var first: Int
        var last: Int
        var from: SmallKlump
        var to: SmallKlump
    }

    /// A brood asked once a tick, 24 a second, which notes each small klump it shows by the brood's own number
    /// for it: its trip, the largest step any took between two ticks as drawn, and the most in sight at once.
    struct Run {
        var brood = Brood()
        var tick = 0
        var agents = 0
        var tab: UUID?
        var cap: Spot? = BroodTests.cap
        var ground = BroodTests.ground
        var exit: Spot = BroodTests.exit(60)
        var still = false
        var trips: [Int: Trip] = [:]
        var shown: [SmallKlump] = []
        var most = 0
        var largestStep = 0.0
        /// Whether a tick that only took small klumps away left every other one at its index.
        var othersKeptTheirPlace = true
        var removals = 0
        private var before: [Int] = []
        private var placed: [Int: SmallKlump] = [:]

        @discardableResult mutating func step() -> [SmallKlump] {
            shown = brood.update(
                agents: agents, tab: tab, cap: cap, ground: ground, exit: exit, at: Double(tick) / 24, still: still)
            let ids = brood.ids
            #expect(ids.count == shown.count)
            var now: [Int: SmallKlump] = [:]
            for (id, small) in zip(ids, shown) {
                if let was = placed[id] {
                    let dx = Double(small.x - was.x), dy = Double(small.feetRow - was.feetRow)
                    largestStep = max(largestStep, (dx * dx + dy * dy).squareRoot())
                }
                now[id] = small
                if trips[id] == nil { trips[id] = Trip(first: tick, last: tick, from: small, to: small) }
                trips[id]?.last = tick
                trips[id]?.to = small
            }
            if ids.count < before.count, Set(ids).isSubset(of: before) {
                removals += before.count - ids.count
                if ids != Array(before.prefix(ids.count)) { othersKeptTheirPlace = false }
            }
            before = ids
            placed = now
            most = max(most, shown.count)
            tick += 1
            return shown
        }

        mutating func run(seconds: Double) {
            for _ in 0..<Int((seconds * 24).rounded()) { step() }
        }

        /// The trips in the order they began.
        var inOrder: [Trip] { trips.values.sorted { $0.first < $1.first } }
    }

    /// A run in which `count` are out already, taken at once while he had no cap to send them from.
    static func away(_ count: Int) -> Run {
        var run = Run()
        run.agents = count
        run.cap = nil
        run.step()
        run.cap = cap
        return run
    }

    @Test func threeLeaveOneAfterAnother() {
        var run = Run()
        run.step()
        let start = run.tick
        run.agents = 3
        run.run(seconds: 8)
        let trips = run.inOrder
        #expect(trips.count == 3)
        guard trips.count == 3 else { return }
        // One every 0.3 s: at once, then on the first tick 0.3 s and 0.6 s on.
        #expect(trips[0].first == start)
        #expect((7...8).contains(trips[1].first - start), "\(trips[1].first - start)")
        #expect((14...15).contains(trips[2].first - start), "\(trips[2].first - start)")
        for trip in trips {
            // Out of the top of his cap, and gone by the exit within 3 s.
            #expect(Self.distance(Self.foot(trip.from), Self.cap) <= 1, "\(trip.from)")
            #expect(Self.distance(Self.foot(trip.to), Self.exit(60)) <= 12, "\(trip.to)")
            #expect(Double(trip.last - trip.first + 1) / 24 <= Brood.longestTrip, "\(trip.last - trip.first)")
        }
        #expect(run.shown.isEmpty && run.brood.out == 3)
        #expect(run.largestStep <= 12, "\(run.largestStep)")
        #expect(Brood.gap == 0.3 && Brood.longestTrip == 3)
    }

    @Test func theyComeBackOneAtATime() {
        var run = Self.away(3)
        #expect(run.shown.isEmpty && run.brood.out == 3)
        run.step()
        #expect(run.shown.isEmpty, "they are away, and nothing calls them home")
        let start = run.tick
        run.agents = 0
        run.run(seconds: 8)
        let trips = run.inOrder
        #expect(trips.count == 3)
        guard trips.count == 3 else { return }
        #expect(trips[0].first == start)
        #expect((7...8).contains(trips[1].first - start), "\(trips[1].first - start)")
        #expect((14...15).contains(trips[2].first - start), "\(trips[2].first - start)")
        for trip in trips {
            // In by the exit, and up into his cap.
            #expect(Self.distance(Self.foot(trip.from), Self.exit(60)) <= 1, "\(trip.from)")
            #expect(Self.distance(Self.foot(trip.to), Self.cap) <= 12, "\(trip.to)")
            #expect(Double(trip.last - trip.first + 1) / 24 <= Brood.longestTrip)
        }
        #expect(run.shown.isEmpty && run.brood.out == 0)
        #expect(run.largestStep <= 12, "\(run.largestStep)")
    }

    /// An exit at his feet, one as far as 3 s reach and one further than that: no tick moves a small klump more than
    /// 12 pt as drawn, out or home, on either side of him. The furthest takes longer than 3 s, and still ends.
    @Test func aTripNeverExceedsTwelvePointsATick() {
        for away in [5.0, -5, 600, -600, 1400, -1400] {
            var run = Run()
            run.exit = Self.exit(away)
            run.step()
            run.agents = 1
            run.run(seconds: 12)
            run.agents = 0
            run.run(seconds: 12)
            let trips = run.inOrder
            #expect(trips.count == 2, "\(away)")
            #expect(run.largestStep <= 12, "\(away): \(run.largestStep)")
            #expect(run.shown.isEmpty && run.brood.out == 0, "\(away)")
            for trip in trips {
                let seconds = Double(trip.last - trip.first + 1) / 24
                if abs(away) > 1000 {
                    #expect(seconds > Brood.longestTrip && seconds < 8, "\(away): \(seconds)")
                } else {
                    #expect(seconds <= Brood.longestTrip, "\(away): \(seconds)")
                }
            }
            guard trips.count == 2 else { continue }
            #expect(Self.distance(Self.foot(trips[0].to), Self.exit(away)) <= 12, "\(away): \(trips[0].to)")
            #expect(Self.distance(Self.foot(trips[1].to), Self.cap) <= 12, "\(away): \(trips[1].to)")
        }
    }

    @Test func atMostSeven() {
        var run = Run()
        run.step()
        run.agents = 12
        run.run(seconds: 10)
        #expect(run.trips.count == 7)
        #expect(run.most <= 7 && run.brood.out == 7 && run.shown.isEmpty)
        // And a count under none is none.
        run.agents = -3
        run.run(seconds: 10)
        #expect(run.trips.count == 14 && run.most <= 7 && run.brood.out == 0 && run.shown.isEmpty)
    }

    /// Seven are asked for and none a second later, with an exit so far off that every trip takes its 3 s: those
    /// that had left by then come home, and there are never more than seven in sight.
    @Test func zeroToSevenToZeroWithinASecond() {
        for away in [60.0, 600] {
            var run = Run()
            run.exit = Self.exit(away)
            run.step()
            run.agents = 7
            run.run(seconds: 1)
            let left = run.trips.count
            #expect(left == 4, "one at once and one each 0.3 s: \(left)")
            run.agents = 0
            run.run(seconds: 7)
            #expect(run.most <= 7, "\(run.most)")
            #expect(run.trips.count == 2 * left, "\(run.trips.count)")
            let home = run.trips.values.filter { Self.distance(Self.foot($0.to), Self.cap) <= 12 }.count
            #expect(home == left, "\(home) came home of \(left)")
            #expect(run.shown.isEmpty, "none in sight 8 s on")
            #expect(run.brood.out == 0)
            #expect(run.largestStep <= 12)
        }
        // With all seven on their way, the first home waits for a place among them.
        var run = Run()
        run.exit = Self.exit(600)
        run.step()
        run.agents = 7
        run.run(seconds: 2)
        #expect(run.shown.count == 7)
        run.agents = 0
        run.run(seconds: 12)
        #expect(run.most == 7 && run.trips.count == 14 && run.shown.isEmpty && run.brood.out == 0)
    }

    /// An overlay is its draw's place in the list: through two that leave and one that comes home, whichever ends
    /// is the last of the list, so taking it away moves none of the others to another overlay.
    @Test func theOneThatEndsFirstIsLast() {
        var run = Run()
        run.step()
        run.agents = 2
        run.run(seconds: 0.5)
        #expect(run.shown.count == 2)
        run.agents = 1
        run.run(seconds: 0.5)
        #expect(run.shown.count == 3, "two on their way out and one on its way home")
        run.run(seconds: 6)
        #expect(run.removals == 3 && run.shown.isEmpty)
        #expect(run.othersKeptTheirPlace)
    }

    /// You change tabs: the count is the new tab's at once and nobody sets out, though one that was on its way
    /// goes on to the exit.
    @Test func aTabChangeTakesTheCountAtOnce() {
        var run = Run()
        run.tab = UUID()
        run.step()
        run.agents = 1
        run.run(seconds: 0.5)
        #expect(run.shown.count == 1 && run.brood.out == 1)
        run.tab = UUID()
        run.agents = 5
        run.step()
        #expect(run.brood.out == 5)
        run.run(seconds: 5)
        #expect(run.trips.count == 1, "no parade for the tab")
        let trip = run.inOrder[0]
        #expect(Self.distance(Self.foot(trip.to), Self.exit(60)) <= 12)
        #expect(Double(trip.last - trip.first + 1) / 24 <= Brood.longestTrip)
        // Back to a tab with none: home at once, unseen. In the tab you stay in, a change is a trip again.
        run.tab = UUID()
        run.agents = 0
        run.run(seconds: 2)
        #expect(run.trips.count == 1 && run.brood.out == 0 && run.shown.isEmpty)
        run.agents = 1
        run.run(seconds: 0.2)
        #expect(run.trips.count == 2 && run.brood.out == 1)
        #expect(run.largestStep <= 12)
    }

    @Test func withoutACapTheCountIsTakenAtOnce() {
        var run = Run()
        run.step()
        run.cap = nil
        run.agents = 4
        run.run(seconds: 2)
        #expect(run.trips.isEmpty && run.brood.out == 4)
        // He has his cap again: they are away, and nobody leaves for a count already taken.
        run.cap = Self.cap
        run.run(seconds: 2)
        #expect(run.trips.isEmpty && run.brood.out == 4)
        run.cap = nil
        run.agents = 0
        run.run(seconds: 2)
        run.cap = Self.cap
        run.run(seconds: 2)
        #expect(run.trips.isEmpty && run.brood.out == 0)
    }

    /// His cap moves a point a tick away from the exit for 3 s, as he walks: the one on its way home aims at the
    /// cap where it is each hop, and hops into it where he stops. (The director gives a walking man no cap; it is
    /// the cap that moves under a small klump here, whatever moves it.)
    @Test func aReturningOneFollowsHimWhileHeWalks() {
        var run = Self.away(1)
        run.agents = 0
        run.step()
        #expect(run.shown.count == 1)
        for _ in 0..<72 {
            run.cap = (run.cap!.x - 1, run.cap!.y)
            run.step()
        }
        #expect(run.shown.count == 1, "still after him")
        run.run(seconds: 10)
        #expect(run.shown.isEmpty && run.brood.out == 0 && run.trips.count == 1)
        let trip = run.inOrder[0]
        #expect(Self.distance(Self.foot(trip.to), (Self.cap.x - 72, Self.cap.y)) <= 12, "\(trip.to)")
        #expect(run.largestStep <= 12, "\(run.largestStep)")
    }

    /// He goes inside while one is on its way home: it has no cap to come home to, and goes back out by the exit.
    /// One already in the air for his cap comes down where it leapt from first.
    @Test func turnsBackWhenHeGoesInside() {
        // On the ground, halfway.
        var run = Self.away(1)
        run.agents = 0
        run.run(seconds: 1)
        #expect(run.shown.count == 1)
        run.cap = nil
        run.run(seconds: 6)
        #expect(run.shown.isEmpty && run.brood.out == 0 && run.trips.count == 1)
        #expect(Self.distance(Self.foot(run.inOrder[0].to), Self.exit(60)) <= 12, "\(run.inOrder[0].to)")
        #expect(run.largestStep <= 12)

        // In the air, on its last hop up.
        var late = Self.away(1)
        late.agents = 0
        var up = false
        for _ in 0..<72 where !up {
            late.step()
            up = late.shown.first.map { Double($0.feetRow) < Self.ground - 10 } ?? false
        }
        #expect(up, "it leapt for his cap")
        late.cap = nil
        late.run(seconds: 8)
        #expect(late.shown.isEmpty && late.brood.out == 0 && late.trips.count == 1)
        #expect(Self.distance(Self.foot(late.inOrder[0].to), Self.exit(60)) <= 12, "\(late.inOrder[0].to)")
        #expect(late.largestStep <= 12, "\(late.largestStep)")

        // And he comes out again before it is gone: it turns for his cap once more.
        var again = Self.away(1)
        again.agents = 0
        again.run(seconds: 1)
        again.cap = nil
        again.run(seconds: 0.5)
        again.cap = Self.cap
        again.run(seconds: 6)
        #expect(again.shown.isEmpty && again.trips.count == 1)
        #expect(Self.distance(Self.foot(again.inOrder[0].to), Self.cap) <= 12, "\(again.inOrder[0].to)")
        #expect(again.largestStep <= 12)
    }

    /// A scene that stands still shows none on its way: each is where it belongs, away or home, and the count is
    /// taken as it is. When the scene moves again nobody is left standing in it.
    @Test func aStillSceneShowsNone() {
        var run = Run()
        run.step()
        run.agents = 3
        run.run(seconds: 0.5)
        #expect(run.shown.count == 2)
        run.still = true
        run.step()
        #expect(run.shown.isEmpty && run.brood.out == 3)
        run.agents = 6
        run.run(seconds: 1)
        #expect(run.shown.isEmpty && run.brood.out == 6)
        run.still = false
        run.run(seconds: 3)
        #expect(run.shown.isEmpty && run.brood.out == 6 && run.trips.count == 2)
    }

    /// The window changes size and he moves with his place: those on their way move as he did, and end at the exit
    /// as it lies in the new window.
    @Test func aResizeMovesThoseOnTheirWay() {
        var run = Run()
        run.step()
        run.agents = 1
        run.run(seconds: 1)
        let before = run.shown
        #expect(before.count == 1)
        run.brood.resize(moved: (x: 40, y: 200))
        run.cap = (Self.cap.x + 40, Self.cap.y + 200)
        run.ground += 200
        run.exit = (Self.exit(60).x + 40, Self.ground + 200)
        let after = run.brood.update(
            agents: 1, tab: nil, cap: run.cap, ground: run.ground, exit: run.exit, at: Double(run.tick - 1) / 24,
            still: false)
        #expect(after.map(\.x) == before.map { $0.x + 40 } && after.map(\.feetRow) == before.map { $0.feetRow + 200 })
        var last = after
        for _ in 0..<72 {
            let shown = run.brood.update(
                agents: 1, tab: nil, cap: run.cap, ground: run.ground, exit: run.exit, at: Double(run.tick) / 24,
                still: false)
            run.tick += 1
            if shown.isEmpty { break }
            last = shown
        }
        #expect(Self.distance(Self.foot(last[0]), run.exit) <= 12, "\(last)")
    }

    /// A time that is not a number moves nobody, and a pause of the updates longer than a trip ends every trip.
    @Test func oddTimes() {
        var run = Run()
        run.step()
        run.agents = 2
        run.run(seconds: 0.5)
        let shown = run.shown
        let same = run.brood.update(
            agents: 2, tab: nil, cap: Self.cap, ground: Self.ground, exit: Self.exit(60), at: .nan, still: false)
        #expect(same == shown)
        let later = run.brood.update(
            agents: 2, tab: nil, cap: Self.cap, ground: Self.ground, exit: Self.exit(60), at: 3600, still: false)
        #expect(later.isEmpty && run.brood.out == 2)
    }
}
