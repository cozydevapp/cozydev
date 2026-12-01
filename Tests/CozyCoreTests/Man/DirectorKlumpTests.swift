import Foundation
import Testing
@testable import CozyCore

/// The director with the klump: it is under his cap through all he does (it comes out only while he conjures,
/// `ConjuringTests`), and a background tab's wait has his face glance up at the tab.
@Suite struct DirectorKlumpTests {
    typealias Rig = DirectorTests.Rig

    static let tick = 1.0 / 24

    static func beckon(_ x: Double, at t: Double, moving: Bool = true, top: Double = Beckon.tabBottom) -> Beckon {
        DirectorTests.beckon(x, at: t, moving: moving, top: top)
    }

    /// Wholly under his cap: hidden at rest at the cap's spot, at full depth.
    static func underCap(_ k: KlumpPlacement, _ m: ManPlacement) -> Bool {
        k.hidden && k.pose == .rest && k.depth == Klump.sunk && onCap(k, m)
    }

    /// Ticks the rig to `end` and expects the klump under his cap on every tick.
    static func hiddenThroughout(_ r: inout Rig, until end: Double, _ what: String = "") {
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            #expect(underCap(o.klump, o.man), "\(what) at \(r.t) in \(o.man.pose): \(o.klump)")
        }
    }

    /// Its feet on the cap's top row, centred on him, as high as he is lifted.
    static func onCap(_ k: KlumpPlacement, _ m: ManPlacement) -> Bool {
        k.feetRow == m.feetRow - ManSprites.pointSize.height - max(m.lift, 0)
            && abs(Double(k.x) + ManSprites.klumpFeet.x - (Double(m.x) + Double(ManSprites.pointSize.width) / 2)) <= 0.5
    }

    // MARK: The beckon

    @Test func beckonLeavesHimOnTheGraph() {
        var plain = Rig(DirectorTests.standard())
        var called = Rig(DirectorTests.standard())
        _ = plain.at(10)
        _ = called.at(10)
        called.signals.beckon = Self.beckon(600, at: 10)
        while called.t < 30 - 1e-9 {
            let o = called.at(called.t + Self.tick)
            let p = plain.at(called.t)
            #expect(o.man == p.man, "at \(called.t)")
            #expect(o.routine == "beckon")
        }
        #expect(called.last!.man.place == "pier" && called.last!.man.pose == .fish)
    }

    /// The klump goes nowhere for a beckon: it is under his cap, as with none, tick by tick.
    @Test func beckonLeavesTheKlumpUnderHisCap() {
        var plain = Rig(DirectorTests.standard())
        var called = Rig(DirectorTests.standard())
        _ = plain.at(10)
        _ = called.at(10)
        called.signals.beckon = Self.beckon(600, at: 10)
        while called.t < 40 - 1e-9 {
            let o = called.at(called.t + Self.tick)
            let p = plain.at(called.t)
            #expect(o.klump == p.klump, "at \(called.t)")
            #expect(Self.underCap(o.klump, o.man), "at \(called.t)")
        }
    }

    @Test func stillKeepsTheKlumpUnderHisCap() {
        let d = DirectorTests.standard()
        var director = Director(doc: d, graph: DirectorTests.graph(d))
        var signals = SceneSignals()
        let fishing = director.update(world: DirectorTests.world(5), signals: signals, at: 5)
        #expect(Self.underCap(fishing.klump, fishing.man))
        signals.beckon = Self.beckon(400, at: 6)
        let up = director.update(world: DirectorTests.world(6), signals: signals, at: 6, still: true)
        #expect(Self.underCap(up.klump, up.man) && up.routine == "beckon")
        // a still image holds no glance, which it would show long after its second
        #expect(up.face != .lookUp)
        #expect(up.man.x == 300 && up.man.pose == .fish)
        signals.beckon = nil
        let down = director.update(world: DirectorTests.world(8), signals: signals, at: 8, still: true)
        #expect(Self.underCap(down.klump, down.man))
        #expect(down.face != .happy)
    }

    // MARK: His face

    @Test func glanceOnStart() {
        var r = Rig(DirectorTests.standard())
        #expect(r.at(10).face != .lookUp)
        r.signals.beckon = Self.beckon(600, at: 10)
        // the beckon is first seen at the next tick, and he looks up from then for a second
        let start = 10 + Self.tick
        while r.t < 12 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            // a tick that falls on the glance's end, as the clock's sums round, may show either
            guard abs(r.t - (start + 1)) > 1e-6 else { continue }
            #expect((o.face == .lookUp) == (r.t < start + 1), "at \(r.t): \(o.face)")
        }
    }

    /// The glances' starts after the first in 120 s of beckon, and each one's length in ticks.
    static func glances(seed: UInt64) -> [(start: Double, ticks: Int)] {
        var r = Rig(DirectorTests.standard(), seed: seed)
        _ = r.at(10)
        r.signals.beckon = Self.beckon(600, at: 10)
        var found: [(start: Double, ticks: Int)] = []
        var looking = false
        while r.t < 130 - 1e-9 {
            let up = r.at(r.t + Self.tick).face == .lookUp
            if up && !looking { found.append((r.t, 0)) }
            if up { found[found.count - 1].ticks += 1 }
            looking = up
        }
        return Array(found.dropFirst())
    }

    @Test func glancesNowAndThen() {
        let a = Self.glances(seed: 1)
        #expect((2...6).contains(a.count), "\(a.count)")
        #expect(a.allSatisfy { abs($0.ticks - 24) <= 1 }, "\(a.map(\.ticks))")
        // seeded: the same seed glances at the same times, another seed at others
        #expect(Self.glances(seed: 1).map(\.start) == a.map(\.start))
        #expect(Self.glances(seed: 2).map(\.start) != a.map(\.start))
    }

    /// You go to the waiting tab: it becomes the selected one, its own wait (the same one, from the same moment) is
    /// the lantern's now, and his face is happy for 2 s from that update, ahead of the question.
    @Test func happyAtOnceWhenYouGoToTheTab() {
        var r = Rig(DirectorTests.standard())
        _ = r.at(10)
        r.signals.beckon = Self.beckon(600, at: 10)
        _ = r.at(30)
        r.signals.beckon = nil
        r.signals.waiting = .asking
        r.signals.waitingSince = DirectorTests.date(10)
        let first = r.at(30 + Self.tick)
        let start = r.t
        #expect(first.face == .happy)
        #expect(r.at(start + 1.9).face == .happy)
        #expect(r.at(start + 2.1).face == .asking)
    }

    /// The selected tab's own wait outranks the beckon: no happy face, and his face asks.
    @Test func noHappyWhenOutranked() {
        var r = Rig(DirectorTests.standard())
        _ = r.at(10)
        r.signals.beckon = Self.beckon(600, at: 10)
        _ = r.at(30)
        r.signals.beckon = nil
        r.signals.waiting = .asking
        r.signals.waitingSince = DirectorTests.date(29)
        while r.t < 45 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            #expect(o.face != .happy, "at \(r.t)")
            if r.t > 32 { #expect(o.face == .asking, "at \(r.t): \(o.face)") }
        }
    }

    /// The beckon just ends (its 30 minutes are up, or the tab closed) with no wait of the selected tab to match it:
    /// no happy face.
    @Test func noHappyFaceWhenTheBeckonJustEnds() {
        var r = Rig(DirectorTests.standard())
        _ = r.at(10)
        r.signals.beckon = Self.beckon(600, at: 10)
        _ = r.at(30)
        r.signals.beckon = nil
        r.signals.waiting = .none
        while r.t < 45 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            #expect(o.face != .happy, "at \(r.t)")
        }
    }

    // MARK: One alarm at a time

    @Test func lanternStaysOut() {
        var r = Rig(DirectorTests.standard())
        _ = r.at(5)
        r.ask(.done)
        r.signals.beckon = Self.beckon(400, at: 5)
        while r.t < 60 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light == .off && !o.lightSweeps)
            #expect(o.routine == "beckon")
        }
        #expect(r.last!.man.place == "pier")
    }

    @Test func selectedOutranks() {
        var r = Rig(DirectorTests.standard())
        _ = r.at(10)
        r.signals.beckon = Self.beckon(600, at: 10)
        _ = r.at(20)
        r.signals.beckon = nil
        r.ask(.asking)
        #expect(r.at(20 + Self.tick).routine == "alarm")
        let there = r.at(60)
        #expect(there.man.place == "lantern" && there.man.pose == .lantern && there.light == .asking)
        #expect(Self.underCap(there.klump, there.man))
    }

    // MARK: Under his cap

    /// Through his day it is under his cap on every tick: while he fishes, runs to the lantern and back, sleeps,
    /// stands in the dark, in the rain, through the storm and the door, through a beckon and in a still scene.
    @Test func theKlumpIsUnderHisCapThroughHisDay() {
        var r = Rig(DirectorTests.standard())
        r.everyday = true
        Self.hiddenThroughout(&r, until: 10, "fishing")
        #expect(r.last!.man.pose == .fish)
        r.ask(.asking)
        Self.hiddenThroughout(&r, until: r.t + 30, "to the lantern")
        #expect(r.last!.man.pose == .lantern)
        r.ask(.none)
        Self.hiddenThroughout(&r, until: r.t + 60, "back")
        #expect(r.last!.man.pose == .fish)
        r.signals.beckon = Self.beckon(600, at: r.t)
        Self.hiddenThroughout(&r, until: r.t + 10, "a beckon")
        r.signals.beckon = nil
        r.wet = true
        Self.hiddenThroughout(&r, until: r.t + 5, "rain")
        r.wet = false
        r.dark = true
        Self.hiddenThroughout(&r, until: r.t + 40, "the dark")
        #expect(r.last!.man.place == "bench" && r.last!.man.pose == .stand)
        r.asleep = true
        Self.hiddenThroughout(&r, until: r.t + 20, "asleep")
        #expect(r.last!.man.pose == .lie)
        r.asleep = false
        r.dark = false
        r.storm = true
        Self.hiddenThroughout(&r, until: r.t + 60, "the storm")
        #expect(r.last!.man.pose == .brace && r.last!.man.place == "top")
        r.storm = false
        Self.hiddenThroughout(&r, until: r.t + 60, "after the storm")
        #expect(r.last!.man.pose == .fish)
        r.still = true
        r.last = nil  // a still scene puts him where he is wanted at once
        r.dark = true
        Self.hiddenThroughout(&r, until: r.t + 2, "a still scene")
        #expect(r.largestKlumpStep == 0, "it was never in sight")
    }

    /// Under the stars, at the grill and where he fishes facing either way: under his cap.
    @Test func theKlumpIsUnderHisCapUnderTheStarsAndAtTheGrill() {
        for pose in [ManPose.gaze, .light, .grill, .fish, .look] {
            for facing in [true, false] {
                let routine = [
                    RoutineEntry(
                        name: "day", when: DirectorTests.cond("always"), place: "pier", pose: pose, facingRight: facing)
                ]
                var r = Rig(DirectorTests.doc(
                    places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern"))
                r.everyday = true
                Self.hiddenThroughout(&r, until: 12, "\(pose)")
                #expect(r.last!.man.pose == pose && r.last!.man.facingRight == facing)
            }
        }
    }

    /// Through a theme's surf, a gust's poses, his cast and his strike: under his cap, and no start when he strikes.
    @Test func theKlumpIsUnderHisCapThroughAThemesScripts() {
        #expect(Director.sheltering == [.brace, .slip, .tumble, .blown, .flail, .climb, .roll])
        let surf = SceneScript(
            steps: [
                ScriptStep(seconds: 3, place: "pier", pose: .paddle, facingRight: false),
                ScriptStep(seconds: 3, pose: .surf, facingRight: true),
                ScriptStep(seconds: 1, pose: .stand),
            ], schedules: ["gust-9"])
        let poses: [ManPose] = [.slip, .tumble, .blown, .flail, .climb, .roll, .cast, .land]
        let visit = DirectorTests.visit(
            poses.map { ScriptStep(seconds: 1.5, pose: $0) } + [
                ScriptStep(seconds: 1, pose: .bite, frame: 0), ScriptStep(seconds: 2, pose: .bite, frame: 1),
            ])
        for (name, script, seconds) in [("surf", surf, 9.0), ("visit", visit, 17.0)] {
            var r = Rig(DirectorTests.standard(scripts: [name: script]))
            r.everyday = true
            Self.hiddenThroughout(&r, until: 5)
            r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
            var seen: Set<ManPose> = []
            let end = r.t + seconds
            while r.t < end {
                let o = r.at(r.t + Self.tick)
                seen.insert(o.man.pose)
                #expect(Self.underCap(o.klump, o.man), "\(name) at \(r.t) in \(o.man.pose): \(o.klump)")
            }
            #expect(seen.isSuperset(of: name == "surf" ? [.paddle, .surf] : Set(poses + [.bite])), "\(seen)")
        }
    }

    /// At his tea it is under his cap: seated at the table, and through the pour, each rail spot and the mug set
    /// down.
    @Test func theKlumpIsUnderHisCapAtHisTea() throws {
        var r = DirectorOwnTests.working()
        _ = try #require(DirectorOwnTests.sits(&r, by: 210))
        #expect(r.last!.man.pose == .sit && r.last!.man.place == "tea")
        Self.hiddenThroughout(&r, until: r.t + 170, "the seated tea")
        #expect(r.last!.man.place == "pier")
        #expect(r.largestKlumpStep == 0)

        let pause = try DirectorOwnTests.railPause()
        var poses: Set<ManPose> = [], places: Set<String> = []
        for o in pause.before + pause.during {
            #expect(Self.underCap(o.klump, o.man), "\(o.man.pose) at \(o.man.place ?? "-"): \(o.klump)")
            poses.insert(o.man.pose)
            if let place = o.man.place, o.man.pose == .cup || o.man.pose == .sip { places.insert(place) }
        }
        #expect(poses.isSuperset(of: [.pour, .cup, .sip, .carry]), "\(poses)")
        #expect(places.count >= 2, "\(places)")
    }

    /// A resize moves it with him, under his cap still.
    @Test func aResizeKeepsItUnderHisCap() {
        let doc = DirectorTests.standard()
        var r = Rig(doc)
        r.everyday = true
        Self.hiddenThroughout(&r, until: 10)
        r.director.resize(DirectorTests.graph(doc, width: 700))
        r.last = nil
        Self.hiddenThroughout(&r, until: 40, "resized")
    }

    // MARK: The small klumps

    /// Where each small klump was first and last in sight, by the brood's number for it.
    typealias Trips = [Int: (from: SmallKlump, to: SmallKlump)]

    /// Steps the rig a tick at a time for `seconds` and notes each small klump's trip; the rig fails the test when
    /// one moves more than 12 pt in a tick or there are more than seven.
    static func trips(_ r: inout Rig, seconds: Double) -> Trips {
        var trips: Trips = [:]
        let end = r.t + seconds
        while r.t < end - 1e-9 {
            let out = r.at(r.t + Self.tick)
            for (id, small) in zip(r.director.brood.ids, out.smalls) { trips[id] = (trips[id]?.from ?? small, small) }
        }
        return trips
    }

    /// How far a small klump's foot is from a point.
    static func away(_ small: SmallKlump, from point: (x: Double, y: Double)) -> Double {
        let dx = Double(small.x) + Double(ThingSprites.smallKlumpSize.width) / 2 - point.x
        let dy = Double(small.feetRow) - point.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// The top middle of his cap, and the middle of his feet were he at a place of the rig's.
    static func cap(_ m: ManPlacement) -> (x: Double, y: Double) {
        (Double(m.x) + Double(ManSprites.pointSize.width) / 2, Double(m.feetRow - ManSprites.pointSize.height))
    }
    static func feet(atX x: Int, row: Int = 400) -> (x: Double, y: Double) {
        (Double(x) + Double(ManSprites.pointSize.width) / 2, Double(row))
    }

    /// The rig's door is between the lantern and the top. From the pier the lantern's end is the nearer, 400 pt along
    /// the ground: three subagents are three small klumps out of his cap and away by it, and home by it when they are
    /// done. Neither he nor the klump does anything he would not have done with none.
    @Test func smallKlumpsLeaveByTheNearestDoor() {
        var r = Rig(DirectorTests.standard())
        var plain = Rig(DirectorTests.standard())
        r.everyday = true
        plain.everyday = true
        let fishing = r.at(5)
        _ = plain.at(5)
        #expect(fishing.man.place == "pier" && fishing.smalls.isEmpty)
        let cap = Self.cap(fishing.man), door = Self.feet(atX: 700)
        r.signals.agents = 3
        var out: Trips = [:]
        while r.t < 11 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            let p = plain.at(r.t)
            #expect(o.man == p.man && o.klump == p.klump && o.routine == p.routine, "at \(r.t)")
            for (id, small) in zip(r.director.brood.ids, o.smalls) { out[id] = (out[id]?.from ?? small, small) }
        }
        #expect(out.count == 3)
        for trip in out.values {
            #expect(Self.away(trip.from, from: cap) <= 1, "out of his cap: \(trip.from)")
            #expect(Self.away(trip.to, from: door) <= 12, "gone by the door: \(trip.to)")
        }
        #expect(r.last!.smalls.isEmpty && r.director.brood.out == 3)
        r.signals.agents = 0
        let home = Self.trips(&r, seconds: 6)
        #expect(home.count == 3)
        for trip in home.values {
            #expect(Self.away(trip.from, from: door) <= 1, "in by the door: \(trip.from)")
            #expect(Self.away(trip.to, from: cap) <= 12, "up into his cap: \(trip.to)")
        }
        #expect(r.last!.smalls.isEmpty && r.director.brood.out == 0)
        #expect(r.largestSmallStep > 6 && r.largestSmallStep <= 12, "\(r.largestSmallStep)")

        // By night he stands at the bench, where the door's lantern end is still the nearer.
        var night = Rig(DirectorTests.standard())
        night.everyday = true
        night.dark = true
        let standing = night.at(5)
        #expect(standing.man.place == "bench")
        night.signals.agents = 1
        let late = Self.trips(&night, seconds: 6)
        #expect(late.count == 1 && late.values.allSatisfy { Self.away($0.to, from: door) <= 12 })

        // At the top the door's other end is under his feet: one hop from his cap down into it.
        let above = [RoutineEntry(name: "day", when: DirectorTests.cond("day"), place: "top", pose: .look)]
        var up = Rig(DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: above, alarmPlace: "lantern"))
        up.everyday = true
        let looking = up.at(5)
        #expect(looking.man.place == "top" && looking.man.pose == .look)
        up.signals.agents = 2
        let short = Self.trips(&up, seconds: 3)
        #expect(short.count == 2)
        #expect(short.values.allSatisfy { Self.away($0.to, from: Self.feet(atX: 760, row: 320)) <= 12 })
    }

    /// A theme with no door and no hidden way: they run out by the side of the scene he is nearer, on his ground.
    @Test func withoutADoorTheyLeaveByTheNearerSide() {
        let routine = [RoutineEntry(name: "day", when: DirectorTests.cond("day"), place: "pier", pose: .fish)]
        let walks = [
            PathEdge(from: "bench", to: "pier", kind: .walk), PathEdge(from: "pier", to: "lantern", kind: .walk),
        ]
        let d = DirectorTests.doc(places: DirectorTests.places, paths: walks, routine: routine, alarmPlace: "lantern")
        // At x 300 he is left of the middle of a layer 960 wide, and right of it in one 500 wide.
        for (width, side) in [(960, -8.0), (500, 508.0)] {
            var r = Rig(d, width: width)
            r.everyday = true
            let fishing = r.at(5)
            #expect(fishing.man.x == 300)
            r.signals.agents = 2
            let out = Self.trips(&r, seconds: 6)
            #expect(out.count == 2, "\(width)")
            for trip in out.values {
                #expect(Self.away(trip.from, from: Self.cap(fishing.man)) <= 1, "\(width): \(trip.from)")
                #expect(Self.away(trip.to, from: (side, 400)) <= 12, "\(width): \(trip.to)")
            }
            r.signals.agents = 0
            let home = Self.trips(&r, seconds: 6)
            #expect(home.count == 2 && home.values.allSatisfy { Self.away($0.from, from: (side, 400)) <= 1 }, "\(width)")
            #expect(r.last!.smalls.isEmpty)
        }
    }

    /// A way that stays in sight is no door: in a theme whose only hidden edge is a ladder from the lantern up to the
    /// top, which he climbs in sight, they run out by the side of the scene as in a theme with none.
    @Test func theSmallOnesDoNotLeaveByAWayInSight() {
        let routine = [RoutineEntry(name: "day", when: DirectorTests.cond("day"), place: "pier", pose: .fish)]
        // From the top, 60 right of the lantern and 80 over it, to the lantern, in 2 s.
        let ladder = Way(
            out: [
                WayKey(t: 0, dx: 60, dy: -80, pose: .ladder, facingRight: false),
                WayKey(t: 2, dx: 0, dy: 0, pose: .ladder, facingRight: false),
            ],
            clip: WayClip(x: -20, y: -120, width: 120, height: 130), sight: true)
        let paths = [
            PathEdge(from: "bench", to: "pier", kind: .walk), PathEdge(from: "pier", to: "lantern", kind: .walk),
            PathEdge(from: "lantern", to: "top", kind: .hidden, seconds: 2, ways: PathWays(from: ladder)),
        ]
        let d = DirectorTests.doc(places: DirectorTests.places, paths: paths, routine: routine, alarmPlace: "lantern")
        var r = Rig(d)
        r.everyday = true
        let fishing = r.at(5)
        #expect(fishing.man.x == 300)
        r.signals.agents = 2
        let out = Self.trips(&r, seconds: 6)
        #expect(out.count == 2)
        for trip in out.values {
            #expect(Self.away(trip.to, from: (-8, 400)) <= 12, "by the side, not the ladder's foot: \(trip.to)")
        }
    }

    /// The trips are shown only while he stands at rest, in sight and awake, in everyday motion. Asleep, on his way,
    /// in the saver modes and in a still scene the count changes with no trip, and there is no parade afterwards for
    /// a count already taken. One that was on its way when he set off goes on to the door.
    @Test func noTripsWhileHeSleepsOrWalks() {
        var sleeping = Rig(DirectorTests.standard())
        sleeping.everyday = true
        sleeping.asleep = true
        #expect(sleeping.at(30).man.pose == .lie)
        sleeping.signals.agents = 3
        #expect(Self.trips(&sleeping, seconds: 3).isEmpty && sleeping.director.brood.out == 3)
        // He wakes and goes to his rod: they are away already.
        sleeping.asleep = false
        #expect(Self.trips(&sleeping, seconds: 40).isEmpty && sleeping.last!.man.place == "pier")

        var r = Rig(DirectorTests.standard())
        r.everyday = true
        _ = r.at(5)
        r.signals.agents = 1
        var seen = Self.trips(&r, seconds: 0.5)
        #expect(seen.count == 1 && r.last!.smalls.count == 1)
        r.ask(.asking)
        for (id, trip) in Self.trips(&r, seconds: 1.5) { seen[id] = (seen[id]?.from ?? trip.from, trip.to) }
        #expect([.run, .turn].contains(r.last!.man.pose), "\(r.last!.man.pose)")
        r.signals.agents = 4
        for (id, trip) in Self.trips(&r, seconds: 30) { seen[id] = (seen[id]?.from ?? trip.from, trip.to) }
        #expect(r.last!.man.place == "lantern" && r.last!.man.pose == .lantern)
        #expect(seen.count == 1, "nobody set out while he ran, nor once he stood at the lantern")
        #expect(seen.values.allSatisfy { Self.away($0.to, from: Self.feet(atX: 700)) <= 12 })
        #expect(r.director.brood.out == 4 && r.last!.smalls.isEmpty)

        // Without everyday motion, and in a scene that stands still.
        for still in [false, true] {
            var saver = Rig(DirectorTests.standard())
            saver.everyday = still
            saver.still = still
            _ = saver.at(5)
            saver.signals.agents = 4
            #expect(Self.trips(&saver, seconds: 3).isEmpty && saver.director.brood.out == 4)
            saver.signals.agents = 1
            #expect(Self.trips(&saver, seconds: 3).isEmpty && saver.director.brood.out == 1)
        }

        // You change tabs, to one with five subagents: no parade. In the tab you are in, one that is done comes home.
        var tabs = Rig(DirectorTests.standard())
        tabs.everyday = true
        tabs.signals.selected = UUID()
        _ = tabs.at(5)
        tabs.signals.selected = UUID()
        tabs.signals.agents = 5
        #expect(Self.trips(&tabs, seconds: 3).isEmpty && tabs.director.brood.out == 5)
        tabs.signals.agents = 4
        #expect(Self.trips(&tabs, seconds: 3).count == 1 && tabs.director.brood.out == 4)

        // He goes out of sight where he stands while one is on its way home: it turns back and leaves by the door.
        let taken = SceneScript(
            steps: [ScriptStep(seconds: 0.2), ScriptStep(seconds: 20, hidden: true)], schedules: ["gust-9"])
        var hidden = Rig(DirectorTests.standard(scripts: ["abduction": taken]))
        hidden.asleep = true
        _ = hidden.at(5)
        hidden.signals.agents = 1
        _ = hidden.at(6)
        #expect(hidden.director.brood.out == 1)
        hidden.asleep = false
        hidden.everyday = true
        _ = hidden.at(40)
        #expect(hidden.last!.man.place == "pier" && hidden.last!.smalls.isEmpty)
        hidden.signals.agents = 0
        var back = Self.trips(&hidden, seconds: 1)
        #expect(back.count == 1 && hidden.last!.smalls.count == 1)
        hidden.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 30)]
        for (id, trip) in Self.trips(&hidden, seconds: 8) { back[id] = (back[id]?.from ?? trip.from, trip.to) }
        #expect(hidden.last!.man.hidden && hidden.last!.smalls.isEmpty && back.count == 1)
        #expect(back.values.allSatisfy { Self.away($0.to, from: Self.feet(atX: 700)) <= 12 })
        #expect(hidden.director.brood.out == 0)
    }

    /// He sends and receives them only while he stands or sits calmly: in `stand`, `look`, `gaze`, `fish` or `sit`.
    /// A script that holds him at rest in any other pose, as Lighthouse's surf has him paddling on the water, gives him no
    /// cap: the count is taken with nobody in sight, and there is no parade when he stands calmly again. At his tea,
    /// where he sits two minutes, they leave as ever.
    @Test func theyComeAndGoOnlyWhileHeStandsOrSitsCalmly() throws {
        #expect(Director.calm == [.stand, .look, .gaze, .fish])
        let surf = SceneScript(
            steps: [ScriptStep(seconds: 6, place: "pier", pose: .paddle, facingRight: false)], schedules: ["gust-9"])
        var r = Rig(DirectorTests.standard(scripts: ["surf": surf]))
        r.everyday = true
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 10)]
        let paddling = r.at(6)
        #expect(paddling.man.pose == .paddle && paddling.man.place == "pier")
        r.signals.agents = 3
        var seen = Self.trips(&r, seconds: 4)
        #expect(r.last!.man.pose == .paddle)
        #expect(seen.isEmpty && r.director.brood.out == 3, "\(seen.count) set out from a paddling man")
        // The surf over, he fishes again: they are away already. One that is done then comes home.
        seen = Self.trips(&r, seconds: 6)
        #expect(r.last!.man.pose == .fish && seen.isEmpty)
        r.signals.agents = 2
        #expect(Self.trips(&r, seconds: 3).count == 1 && r.director.brood.out == 2)

        // One on its way home when the script takes him turns back to the door.
        var taken = Rig(DirectorTests.standard(scripts: ["surf": surf]))
        taken.everyday = true
        taken.signals.selected = UUID()
        taken.signals.agents = 1
        _ = taken.at(5)
        #expect(taken.director.brood.out == 1)
        taken.signals.agents = 0
        var back = Self.trips(&taken, seconds: 1)
        #expect(back.count == 1 && taken.last!.smalls.count == 1)
        taken.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 10)]
        for (id, trip) in Self.trips(&taken, seconds: 5) { back[id] = (back[id]?.from ?? trip.from, trip.to) }
        #expect(taken.last!.man.pose == .paddle && taken.last!.smalls.isEmpty && back.count == 1)
        #expect(back.values.allSatisfy { Self.away($0.to, from: Self.feet(atX: 700)) <= 12 })

        // At his tea he sits, and the count rises: they leave his cap.
        var tea = DirectorOwnTests.working()
        _ = try #require(DirectorOwnTests.sits(&tea, by: 210))
        let sitting = tea.at(tea.t + 3)
        #expect(sitting.man.pose == .sit && sitting.man.place == "tea" && sitting.smalls.isEmpty)
        tea.signals.agents = 2
        let out = Self.trips(&tea, seconds: 4)
        #expect(tea.last!.man.pose == .sit)
        #expect(out.count == 2 && tea.director.brood.out == 2)
        #expect(out.values.allSatisfy { Self.away($0.from, from: Self.cap(sitting.man)) <= 1 })
    }

    /// The window grows 200 rows taller under two on their way: they move down with him and his ground on that
    /// frame, and go on to the door where it lies now.
    @Test func aResizeMovesThemWithTheWindow() {
        let d = DirectorTests.standard()
        var r = Rig(d)
        r.everyday = true
        _ = r.at(5)
        r.signals.agents = 2
        let before = r.at(6)
        let ids = r.director.brood.ids
        #expect(before.smalls.count == 2)
        r.director.resize(DirectorTests.taller(d))
        r.last = nil  // the window moved under them; that is not a step of theirs
        let after = r.at(6 + Self.tick)
        #expect(after.man.x == before.man.x && after.man.feetRow == before.man.feetRow + 200)
        #expect(r.director.brood.ids == ids && after.smalls.count == 2)
        for (was, small) in zip(before.smalls, after.smalls) {
            let dx = Double(small.x - was.x), dy = Double(small.feetRow - 200 - was.feetRow)
            #expect((dx * dx + dy * dy).squareRoot() <= 12, "\(was) to \(small)")
        }
        let on = Self.trips(&r, seconds: 6)
        #expect(on.count == 2 && r.last!.smalls.isEmpty)
        #expect(on.values.allSatisfy { Self.away($0.to, from: Self.feet(atX: 700, row: 600)) <= 12 })
    }
}
