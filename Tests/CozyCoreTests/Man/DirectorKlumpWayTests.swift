import Foundation
import Testing
@testable import CozyCore

/// The klump goes in with him, under his cap: carried unseen while the walker hides him, clipped as he is on a way,
/// and never waited for before a way in, being under his cap already.
@Suite struct DirectorKlumpWayTests {
    static let tick = 1.0 / 24

    /// Up through the deck, as Lighthouse's launch: from 53 px under the upper place to it in 7 ticks, seen only over the
    /// deck's row.
    static let launch = Way(
        out: [
            WayKey(t: 0, dx: 0, dy: 53, pose: .stand, facingRight: true),
            WayKey(t: 7.0 / 24, dx: 0, dy: 0, pose: .stand, facingRight: true),
        ],
        clip: WayClip(x: -60, y: -200, width: 143, height: 200))

    /// Two levels: `low` on the ground and `high` 120 px over it, a door edge of 3 s between them whose upper end has
    /// the launch. By day he stands at `low`, after dark at `high`, the routine changing at most every
    /// `Director.dwell` seconds.
    ///
    /// `tucked` tucks the klump under his cap on the launch; `night` is where he stands after dark, `ledge` being a
    /// walk of 80 px right of `high`.
    static func doc(tucked: Bool = false, night: String = "high") -> SceneDoc {
        var way = launch
        way.tucked = tucked
        return DirectorTests.doc(
            places: ["low": Anchor(x: 300, y: 0), "high": Anchor(x: 500, y: 120), "ledge": Anchor(x: 580, y: 120)],
            paths: [
                PathEdge(from: "low", to: "high", kind: .door, seconds: 3, ways: PathWays(to: way)),
                PathEdge(from: "high", to: "ledge", kind: .walk),
            ],
            routine: [
                RoutineEntry(name: "night", when: DirectorTests.cond("dark"), place: night, pose: .stand),
                RoutineEntry(name: "day", when: DirectorTests.cond("day"), place: "low", pose: .stand),
            ], alarmPlace: "low")
    }

    /// A director stepped a tick at a time, every output kept. Unlike `DirectorTests.Rig` it does not hold the klump
    /// to 12 pt a tick while it is hidden: carried with him it is put where he is, unseen.
    struct Run {
        var director: Director
        var t = 0.0
        var dark = false, everyday = false, still = false
        var seen: [(t: Double, out: DirectorOutput)] = []

        init(doc: SceneDoc = DirectorKlumpWayTests.doc()) {
            director = Director(doc: doc, graph: DirectorTests.graph(doc))
        }

        mutating func step() -> DirectorOutput {
            t += DirectorKlumpWayTests.tick
            let out = director.update(
                world: DirectorTests.world(t, dark: dark), signals: SceneSignals(), at: t, still: still,
                everyday: everyday)
            seen.append((t, out))
            return out
        }

        mutating func run(_ seconds: Double) {
            let end = t + seconds
            while t < end - 1e-9 { _ = step() }
        }
    }

    /// The klump's feet from the top middle of his cap.
    static func fromCap(_ k: KlumpPlacement, _ m: ManPlacement) -> Double {
        let dx = Double(k.x) + ManSprites.klumpFeet.x - (Double(m.x) + Double(ManSprites.pointSize.width) / 2)
        let dy = Double(k.feetRow - (m.feetRow - ManSprites.pointSize.height))
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Up at dark and down at day, settling at each end: every output of the trip.
    static func trip(everyday: Bool, doc: SceneDoc = doc()) -> [(t: Double, out: DirectorOutput)] {
        var r = Run(doc: doc)
        r.everyday = everyday
        // The routine changes at most every `Director.dwell` seconds.
        r.run(11)
        r.dark = true
        r.run(11)
        #expect(r.seen.last!.out.man.place == (doc.routine.first?.place ?? "high"))
        r.dark = false
        r.run(11)
        #expect(r.seen.last!.out.man.place == "low")
        // He went through the way both times.
        #expect(r.seen.filter { $0.out.man.way != nil }.count >= 14)
        return r.seen
    }

    @Test(arguments: [false, true]) func theKlumpIsNeverInSightWhileTheWalkerHidesHim(everyday: Bool) {
        let seen = Self.trip(everyday: everyday)
        #expect(seen.contains { $0.out.man.hidden })
        for (t, o) in seen where o.man.hidden { #expect(o.klump.hidden, "at \(t): \(o.klump)") }
    }

    @Test(arguments: [false, true]) func theKlumpStaysWithinSixteenPointsOfTheCapOnAWay(everyday: Bool) {
        for (t, o) in Self.trip(everyday: everyday) where o.man.way != nil {
            #expect(Self.fromCap(o.klump, o.man) <= 16, "at \(t): \(Self.fromCap(o.klump, o.man))")
            #expect(o.klump.pose != .hop, "at \(t): \(o.klump)")
        }
    }

    @Test(arguments: [false, true]) func theKlumpIsClippedAsHeIs(everyday: Bool) {
        for (t, o) in Self.trip(everyday: everyday) {
            #expect(o.klump.way?.clip == o.man.way?.clip, "at \(t)")
            #expect((o.klump.way == nil) == (o.man.way == nil), "at \(t)")
        }
    }

    /// At rest up top he is aimed down: the klump is under his cap already, so the way in begins when his look
    /// round is over, 0.3 s after the aim, with no hop's 0.4 s to wait for. Tucked or not.
    @Test(arguments: [false, true]) func aWayInDoesNotWaitForTheKlump(tucked: Bool) {
        var r = Run(doc: Self.doc(tucked: tucked))
        r.everyday = true
        r.dark = true
        r.run(13)
        let rest = r.seen.last!.out
        #expect(rest.man.place == "high" && DirectorKlumpTests.underCap(rest.klump, rest.man), "\(rest.klump)")
        r.dark = false
        let aim = r.t + Self.tick
        var o = r.step()
        while o.man.way == nil && r.t < aim + 3 {
            #expect(DirectorKlumpTests.underCap(o.klump, o.man), "at \(r.t): \(o.klump)")
            o = r.step()
        }
        #expect(o.man.way != nil && o.klump.hidden)
        #expect(r.t - aim <= 0.3 + Self.tick + 1e-9, "the way began \(r.t - aim) s after the aim")
    }

    /// On a tucked way the klump is under his cap on every tick, up out of the door and down into it, whether he stood
    /// at the way's place or walked to it from the ledge; on the update before a way in begins it is already there.
    @Test(arguments: [false, true], ["high", "ledge"]) func onATuckedWayTheKlumpIsUnderHisCap(everyday: Bool, night: String) {
        let seen = Self.trip(everyday: everyday, doc: Self.doc(tucked: true, night: night))
        #expect(seen.filter { $0.out.man.way != nil }.count >= 14)
        for (i, (t, o)) in seen.enumerated() where o.man.way != nil {
            #expect(o.man.way?.tucked == true, "at \(t)")
            #expect(o.klump.hidden && Self.fromCap(o.klump, o.man) < 0.6, "at \(t): \(o.klump)")
            // A way in: on the update before, he stood in sight with the klump under his cap.
            if i > 0, seen[i - 1].out.man.way == nil, !seen[i - 1].out.man.hidden {
                let before = seen[i - 1].out
                #expect(before.klump.hidden && Self.fromCap(before.klump, before.man) < 0.6, "before \(t): \(before.klump)")
            }
        }
        for (t, o) in seen where o.man.hidden { #expect(o.klump.hidden, "at \(t)") }
    }

    /// On an untucked way it is under his cap too: nothing of it is seen on any tick of the trip.
    @Test(arguments: [false, true]) func anUntuckedWayKeepsTheKlumpUnderHisCap(everyday: Bool) {
        let seen = Self.trip(everyday: everyday)
        #expect(seen.contains { $0.out.man.way?.tucked == false })
        for (t, o) in seen { #expect(o.klump.hidden && o.klump.pose == .rest, "at \(t): \(o.klump)") }
    }

    /// A still scene during the hidden part shows neither him nor his klump.
    @Test func aStillSceneNeverShowsTheKlumpAlone() {
        var r = Run()
        r.run(11)
        r.dark = true
        var o = r.step()
        while !o.man.hidden, r.t < 20 { o = r.step() }
        #expect(o.man.hidden)
        r.run(0.5)
        r.still = true
        for _ in 0..<24 {
            let s = r.step()
            #expect(s.man.hidden && s.klump.hidden, "at \(r.t): \(s.klump)")
        }
        r.still = false
        r.run(8)
        #expect(r.seen.last!.out.man.place == "high")
        for (t, o) in r.seen where o.man.hidden { #expect(o.klump.hidden, "at \(t)") }
    }

    /// Up Lighthouse's UFO beam, out of sight on its hidden step and down again, he takes it along under his cap: hidden
    /// throughout, at his box's top where he stands.
    @Test func liftedHeTakesItAlongUnderHisCap() {
        let ufo = SceneScript(
            steps: [
                ScriptStep(seconds: 2, pose: .blown, lift: ScriptLift(from: 0, to: 40)),
                ScriptStep(seconds: 3, hidden: true),
                ScriptStep(seconds: 2, pose: .blown, lift: ScriptLift(from: 40, to: 0)),
                ScriptStep(seconds: 1, pose: .stand),
            ], schedules: ["visit"])
        var r = DirectorTests.Rig(DirectorTests.standard(scripts: ["visit": ufo]))
        r.dark = true
        let before = r.at(10)
        #expect(before.man.place == "bench" && !before.man.hidden)
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 8)]
        let start = r.t + Self.tick
        var hiddenTicks = 0, lifted = 0
        while r.t < start + 10 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            #expect(DirectorKlumpTests.underCap(o.klump, o.man), "at \(r.t): \(o.klump)")
            #expect(o.klump.way == nil)
            if o.man.hidden {
                hiddenTicks += 1
                #expect(!o.man.inside)
            }
            if o.man.lift > 0 { lifted += 1 }
        }
        #expect(hiddenTicks >= 24 * 3 - 3 && lifted >= 24 * 3)
    }

    /// Done surfing at the bench he looks toward the pier and turns to walk there: through the surf, the look and
    /// the turn it is under his cap.
    @Test func theKlumpKeepsUnderTheCapWhileHeLooksBeforeHeLeaves() {
        let surf = SceneScript(steps: [ScriptStep(seconds: 3, place: "bench", pose: .surf)], schedules: ["visit"])
        var r = DirectorTests.Rig(DirectorTests.standard(scripts: ["visit": surf]))
        r.everyday = true
        _ = r.at(30)
        #expect(r.last!.man.pose == .fish)
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 40)]
        var o = r.at(r.t + Self.tick)
        var poses: Set<ManPose> = []
        while !(poses.contains(.surf) && o.man.pose == .walk), r.t < 75 {
            poses.insert(o.man.pose)
            #expect(DirectorKlumpTests.underCap(o.klump, o.man), "\(o.man.pose): \(o.klump)")
            o = r.at(r.t + Self.tick)
        }
        #expect(poses.isSuperset(of: [.surf, .stand, .turn]), "\(poses)")
    }
}
