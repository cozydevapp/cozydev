import Foundation
import Testing
@testable import CozyCore

/// The director on a script edge: he is drawn as the step of the passage's script in charge has him, what it shows
/// is shown, the passage stands in for his look ahead, and nothing of what else has him is drawn on him.
@Suite struct DirectorPassageTests {
    typealias Rig = DirectorTests.Rig

    static let tick = 1.0 / 24

    /// `far` on the left, `foot` and `nest` sharing a pixel at 300, the lantern at 700; a walk from `far` to `foot` and
    /// on to the lantern, and a passage from `foot` into `nest`.
    static let places: [String: Anchor] = [
        "far": Anchor(x: 100, y: 0), "foot": Anchor(x: 300, y: 0), "nest": Anchor(x: 300, y: 0),
        "lantern": Anchor(x: 700, y: 0),
    ]
    static let walks: [PathEdge] = [
        PathEdge(from: "far", to: "foot", kind: .walk), PathEdge(from: "foot", to: "lantern", kind: .walk),
    ]
    static let passage = PathEdge(
        from: "foot", to: "nest", kind: .script, scripts: PathScripts(into: "in", out: "out", outQuick: "outQuick"))
    static let scripts: [String: SceneScript] = [
        "in": SceneScript(steps: [
            ScriptStep(seconds: 0.25, pose: .sit, show: ["cloth"]), ScriptStep(seconds: 0.25, pose: .lie),
        ]),
        "out": SceneScript(steps: [
            ScriptStep(seconds: 0.5, show: ["cloth"]), ScriptStep(seconds: 0.25, pose: .sit),
            ScriptStep(seconds: 0.25, pose: .stand),
        ]),
        "outQuick": SceneScript(steps: [
            ScriptStep(seconds: 0.125, show: ["cloth"]), ScriptStep(seconds: 0.125, pose: .stand),
        ]),
    ]
    static let routine: [RoutineEntry] = [
        RoutineEntry(name: "rain", when: DirectorTests.cond("wet"), place: "far", pose: .stand),
        RoutineEntry(name: "night", when: DirectorTests.cond("asleep"), place: "nest", pose: .sleep),
        RoutineEntry(name: "rest", when: DirectorTests.cond("always"), place: "nest", pose: .lie),
    ]

    static func doc(
        routine: [RoutineEntry] = routine, tracks: [String: Track] = [:], extra: [String: SceneScript] = [:],
        withPassage: Bool = true
    ) -> SceneDoc {
        DirectorTests.doc(
            places: places, paths: walks + (withPassage ? [passage] : []), routine: routine, alarmPlace: "lantern",
            tracks: tracks, scripts: scripts.merging(extra) { $1 })
    }

    /// A rig at rest in the nest at 5 s.
    static func resting(everyday: Bool = false, asleep: Bool = false, _ d: SceneDoc = doc()) -> Rig {
        var r = Rig(d)
        r.everyday = everyday
        r.asleep = asleep
        let o = r.at(5)
        #expect(o.man.place == "nest" && o.man.pose == (asleep ? .sleep : .lie))
        return r
    }

    /// Every update a tick apart for `seconds`.
    static func run(_ r: inout Rig, seconds: Double) -> [DirectorOutput] {
        let end = r.t + seconds
        var out: [DirectorOutput] = []
        while r.t < end - 1e-9 { out.append(r.at(r.t + tick)) }
        return out
    }

    /// The step of a passage's script in charge on its tick `n`, from 1: the one a hair past (n − 1) / 24 seconds in.
    static func step(of script: String, tick n: Int) -> Int {
        let steps = scripts[script]!.steps
        let into = Double(n - 1) / 24 + 1e-9
        var end = 0.0
        for (i, s) in steps.enumerated() {
            end += s.seconds
            if into < end { return i }
        }
        return steps.count - 1
    }

    /// The pose he is drawn in on a passage's tick `n`: the step's, or the nearest earlier step's that names one, or
    /// the pose he rested in.
    static func pose(of script: String, tick n: Int, rested: ManPose) -> ManPose {
        scripts[script]!.steps[...step(of: script, tick: n)].reversed().lazy.compactMap(\.pose).first ?? rested
    }

    /// The scripts of the outputs, runs of one collapsed into one.
    static func sequence(_ seen: [DirectorOutput]) -> [String?] {
        var out: [String?] = []
        for o in seen where out.last != .some(o.script) { out.append(o.script) }
        return out
    }

    @Test func theAlarmPlaysTheQuickWayOutBeforeHeLeavesTheNest() {
        var r = Self.resting(everyday: true)
        r.ask(.asking)
        let seen = Self.run(&r, seconds: 4)
        #expect(seen.first?.script == "outQuick", "the first update after the question plays the way out")
        let ticks = seen.first?.man.passage?.ticks ?? 0
        #expect(ticks > 1)
        let quick = Array(seen.prefix { $0.script == "outQuick" })
        #expect(quick.count == ticks && seen.filter { $0.script == "outQuick" }.count == ticks, "in a row")
        for (i, o) in quick.enumerated() {
            let n = i + 1
            #expect(o.man.passage?.tick == n)
            #expect(o.man.pose == Self.pose(of: "outQuick", tick: n, rested: .lie), "tick \(n): \(o.man.pose)")
            #expect(o.man.pose != .run && o.man.pose != .turn)
            if Self.step(of: "outQuick", tick: n) == 0 { #expect(o.shown.contains("cloth"), "tick \(n)") }
        }
        guard seen.count > ticks + 1 else {
            Issue.record("the run ended on the way out")
            return
        }
        let after = seen[ticks]
        #expect(after.script == nil && after.man.passage == nil)
        #expect(after.man.pose == .stand && after.man.x == 300, "standing at the foot: \(after.man.pose) at \(after.man.x)")
        #expect(seen[(ticks + 1)...].contains { $0.man.pose == .run || $0.man.pose == .turn }, "he then runs")
    }

    @Test func theWayOutStandsInForHisLookAhead() throws {
        let d = Self.doc()
        var r = Self.resting(everyday: true, d)
        let scratch = Walker(graph: DirectorTests.graph(d), at: "nest")
        let seconds = try #require(scratch.seconds(to: "lantern", run: true))
        let asked = r.t
        r.ask(.asking)
        let seen = Self.run(&r, seconds: seconds + 2)
        let there = try #require(seen.firstIndex { $0.man.place == "lantern" })
        let at = asked + Double(there + 1) * Self.tick
        #expect(abs(at - asked - seconds) <= Self.tick + 1e-6, "at the lantern \(at - asked) s after the question")
    }

    @Test func rainPlaysTheCalmWayOut() {
        var r = Self.resting(everyday: true)
        r.wet = true
        let seen = Self.run(&r, seconds: 30)
        let outs = seen.indices.filter { seen[$0].script == "out" }
        guard let first = outs.first, let last = outs.last else {
            Issue.record("the way out never played")
            return
        }
        #expect(5 + Double(first + 1) * Self.tick >= Director.dwell, "not before the routine's dwell is over")
        #expect(outs.count == last - first + 1, "in a row")
        #expect(outs.count == seen[first].man.passage?.ticks)
        #expect(!seen[..<first].contains { $0.man.pose == .walk }, "no walk before the way out")
        #expect(seen[(last + 1)...].contains { $0.man.pose == .walk })
        #expect(seen.last?.man.place == "far")
    }

    @Test func sentToTheNestHePlaysTheWayIn() {
        var r = Rig(Self.doc())
        r.wet = true
        #expect(r.at(5).man.place == "far")
        r.wet = false
        let seen = Self.run(&r, seconds: 25)
        let ins = seen.indices.filter { seen[$0].script == "in" }
        guard let first = ins.first, let last = ins.last, last + 1 < seen.count else {
            Issue.record("the way in never played")
            return
        }
        #expect(ins.count == last - first + 1 && ins.count == seen[first].man.passage?.ticks, "in a row, every tick")
        #expect(seen[..<first].contains { $0.man.pose == .walk }, "he walked to its foot first")
        #expect(seen[last + 1].man.place == "nest" && seen[last + 1].man.pose == .lie)
        #expect(seen.last?.man.place == "nest" && seen.last?.man.pose == .lie)
    }

    @Test func theAlarmDuringTheWayInLetsItFinish() {
        var r = Rig(Self.doc())
        r.wet = true
        _ = r.at(5)
        r.wet = false
        // Up to the way in's first update.
        while r.t < 30, r.at(r.t + Self.tick).man.passage == nil {}
        let second = r.at(r.t + Self.tick)
        #expect(second.script == "in" && second.man.passage?.tick == 2)
        r.ask(.asking)
        let seen = Self.run(&r, seconds: 4)
        guard let switched = seen.firstIndex(where: { $0.script != "in" }), switched > 0 else {
            Issue.record("the way in never ended, or ended at once")
            return
        }
        #expect(seen[switched - 1].man.passage?.tick == second.man.passage?.ticks, "it ran to its end")
        let next = seen[switched]
        #expect(next.script == "outQuick" && next.man.passage?.tick == 1, "the way out follows at once")
        #expect(next.man.pose == .lie, "in the pose the way in left him in: \(next.man.pose)")
    }

    @Test func aStepWithoutAPoseKeepsThePoseHeRestedIn() {
        var r = Self.resting(asleep: true)
        r.ask(.asking)
        let first = r.at(r.t + Self.tick)
        #expect(first.script == "outQuick" && first.man.passage?.tick == 1)
        #expect(first.man.pose == .sleep, "\(first.man.pose)")
    }

    @Test func aKeyHasHimInTheNestOnItsTime() {
        let day = Track(
            loop: 120,
            keys: [
                TrackKey(t: 0, place: "far", pose: .stand, walk: true),
                TrackKey(t: 30, place: "nest", pose: .lie, walk: true),
            ])
        let routine = [RoutineEntry(name: "day", when: DirectorTests.cond("always"), track: "day")]
        var r = Rig(Self.doc(routine: routine, tracks: ["day": day]))
        #expect(r.at(5).man.place == "far")
        #expect(r.at(30 - 0.25).script == "in", "on the way in a quarter second before the key")
        let at = r.at(30)
        #expect(at.man.place == "nest" && at.man.pose == .lie, "\(String(describing: at.man.place)) in \(at.man.pose)")
    }

    @Test func inAStillSceneNoPassageBegins() {
        var r = Self.resting(everyday: true)
        r.still = true
        r.ask(.asking)
        let held = Self.run(&r, seconds: 2)
        #expect(held.allSatisfy { $0.script == nil && $0.man.passage == nil })
        r.still = false
        let moving = r.at(r.t + Self.tick)
        #expect(moving.script == "outQuick" && moving.man.passage?.tick == 1, "none of it went by unseen")
    }

    @Test func aNestIsNoDoorForTheSmallKlumps() {
        var r = Rig(Self.doc())
        var plain = Rig(Self.doc(withPassage: false))
        for i in [0, 1] {
            var rig = i == 0 ? r : plain
            rig.everyday = true
            rig.wet = true
            #expect(rig.at(5).man.place == "far")
            rig.signals.agents = 2
            if i == 0 { r = rig } else { plain = rig }
        }
        var any = false
        while r.t < 11 - 1e-9 {
            let o = r.at(r.t + Self.tick)
            let p = plain.at(r.t)
            #expect(o.smalls == p.smalls, "at \(r.t)")
            any = any || !o.smalls.isEmpty
        }
        #expect(any, "they went out")
    }

    @Test func onAPassageNothingOfAWaitingScriptIsInHisHands() {
        let fetch = SceneScript(steps: [
            ScriptStep(seconds: 1, place: "far", carry: .things(["box"])), ScriptStep(seconds: 1, place: "far"),
        ])
        var d = Self.doc(extra: ["catch": fetch])
        d.carried = DirectorCarryTests.things
        var r = Self.resting(d)
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        let seen = Self.run(&r, seconds: 6)
        let outs = seen.filter { $0.man.passage?.script == "out" }
        #expect(!outs.isEmpty, "he went out by the way out")
        for o in outs {
            let n = o.man.passage!.tick
            #expect(o.script == "out")
            #expect(o.carried == nil, "tick \(n): \(String(describing: o.carried))")
            #expect(o.man.pose == Self.pose(of: "out", tick: n, rested: .lie), "tick \(n): \(o.man.pose)")
        }
        #expect(seen.contains { $0.carried?.id == "box" }, "he carries it once off the passage")
    }

    @Test func anAlarmThatEndsOnTheWayOutSendsHimBackInByTheWayIn() {
        var r = Self.resting()
        r.ask(.asking)
        let first = r.at(r.t + Self.tick)
        #expect(first.script == "outQuick" && first.man.passage?.tick == 1)
        r.ask(.none)
        let seen = [first] + Self.run(&r, seconds: 4)
        #expect(Self.sequence(seen) == ["outQuick", "in", nil], "\(Self.sequence(seen))")
        #expect(seen.filter { $0.script == "outQuick" }.count == first.man.passage?.ticks, "it played to its end")
        #expect(seen.last?.man.place == "nest" && seen.last?.man.pose == .lie)
    }

    /// The app's updates come off the tick grid, early or late by part of a tick: what a step shows is shown since the
    /// same time on each update its step is in charge.
    @Test func whatAStepShowsKeepsItsTimeOffTheTickGrid() {
        var r = Self.resting()
        r.ask(.asking)
        r.t += 0.01
        let first = r.at(r.t + Self.tick)
        r.t += 0.02
        let second = r.at(r.t + Self.tick)
        #expect(first.man.passage?.tick == 1 && second.man.passage?.tick == 2)
        #expect(Self.step(of: "outQuick", tick: 2) == 0)
        #expect(first.shownSince["cloth"] != nil)
        #expect(first.shownSince["cloth"] == second.shownSince["cloth"])
    }

    /// A passage whose first steps name no pose, begun while he carried a thing to the nest: he is drawn standing,
    /// not in the carrying pose with empty arms.
    @Test func aCarryingPoseIsNotKeptOnAPassage() {
        let bare = SceneScript(steps: [ScriptStep(seconds: 0.25, show: ["cloth"]), ScriptStep(seconds: 0.25, pose: .lie)])
        let fetch = SceneScript(steps: [ScriptStep(seconds: 10, place: "nest", carry: .things(["box"]))])
        var d = Self.doc(extra: ["in": bare, "catch": fetch])
        d.carried = DirectorCarryTests.things
        var r = Rig(d)
        r.wet = true
        #expect(r.at(5).man.place == "far")
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        let seen = Self.run(&r, seconds: 20)
        let before = seen.firstIndex { $0.man.passage?.script == "in" }
        guard let i = before, i > 0 else {
            Issue.record("the way in never played")
            return
        }
        #expect(seen[i - 1].man.pose == .hold, "he carried the box to the foot: \(seen[i - 1].man.pose)")
        for o in seen where o.man.passage?.script == "in" && o.man.passage!.tick <= 6 {
            #expect(o.man.pose == .stand && o.man.frame == 0, "tick \(o.man.passage!.tick): \(o.man.pose) \(o.man.frame)")
            #expect(o.carried == nil)
        }
    }

    /// A passage that faces him the other way leaves him facing so: the tick after it neither flips him nor turns him
    /// from the side he walked in on. (A bug the branch's review found.)
    @Test func heLeavesAPassageFacingAsItDrewHim() {
        let left = SceneScript(steps: [
            ScriptStep(seconds: 0.25, pose: .sit, facingRight: false), ScriptStep(seconds: 0.25, pose: .lie),
        ])
        var r = Rig(Self.doc(extra: ["in": left]))
        r.wet = true
        #expect(r.at(5).man.place == "far")
        r.wet = false
        let seen = Self.run(&r, seconds: 25)
        guard let end = seen.lastIndex(where: { $0.script == "in" }), end + 1 < seen.count else {
            Issue.record("the way in never ended")
            return
        }
        #expect(seen[end].man.facingRight == false)
        #expect(seen[end + 1].man.facingRight == false, "the tick after the way in flips him")
    }

    /// While a still scene holds him on a passage's tick, what its steps show keeps the time it was shown since, and
    /// keeps it when the scene moves again. (A bug the branch's review found.)
    @Test func aStillSceneKeepsWhatAPassageShowsOnItsTime() {
        var r = Self.resting()
        r.ask(.asking)
        let first = r.at(r.t + Self.tick)
        let since = first.shownSince["cloth"]
        #expect(first.script == "outQuick" && since != nil)
        r.still = true
        let held = Self.run(&r, seconds: 1)
        #expect(held.allSatisfy { $0.man.passage?.tick == 1 })
        #expect(held.allSatisfy { $0.shownSince["cloth"] == since }, "\(held.map { $0.shownSince["cloth"] })")
        r.still = false
        let moving = r.at(r.t + Self.tick)
        #expect(moving.man.passage?.tick == 2 && moving.shownSince["cloth"] == since)
    }

    @Test func aPauseLongerThanThePassageLeavesNothingOfItShown() {
        var r = Self.resting()
        r.ask(.asking)
        let first = r.at(r.t + Self.tick)
        #expect(first.shown.contains("cloth"))
        // One update five seconds on: he has gone by far more than a tick, so the rig does not check his step.
        r.cuts = true
        r.t += 5 - Self.tick
        let later = r.at(r.t + Self.tick)
        #expect(!later.shown.contains("cloth"))
        #expect(later.script.map { Self.doc().passageScripts.contains($0) } != true, "\(String(describing: later.script))")
    }
}
