import Foundation
import Testing
@testable import CozyCore

/// The alarm plays a script of the theme's when the theme names one for the wait (`AlarmSpec.asking`, `done`): he
/// runs to its place, plays its steps there, the alarm's light comes on from the step marked `lit`, a question's round
/// starts over while it waits, and the step marked `held` holds when the wait no longer loops.
@Suite struct DirectorAlarmScriptTests {
    typealias Rig = DirectorTests.Rig

    /// The script the alarm plays at `place`: he readies the lantern, holds it, lights it, holds it lit, lets it go and
    /// looks after it, and his way back. A round is the steps before `back`, 10 s.
    static func launch(at place: String) -> SceneScript {
        SceneScript(steps: [
            ScriptStep(seconds: 1, place: place, pose: .light, show: ["prep"]),
            ScriptStep(seconds: 2, pose: .hold),
            ScriptStep(seconds: 1, pose: .lantern, alarm: .lit),
            ScriptStep(seconds: 4, pose: .lantern, show: ["full"], hide: ["prep"], alarm: .held),
            ScriptStep(seconds: 2, pose: .look, show: ["risen"], hide: ["prep", "full"]),
            ScriptStep(seconds: 1, pose: .light, alarm: .back),
        ])
    }

    /// `DirectorTests`' places and paths, his routine at the bench, and the alarm at the pier (at the lantern with
    /// `far`, a run longer than the lantern's deadline) playing `launch` for a question, and for done too with `done`.
    /// `risen` runs its course on `up` for `course` seconds once it is let go.
    static func doc(done: Bool = true, far: Bool = false, course: Double = 25, extra: [String: SceneScript] = [:])
        -> SceneDoc
    {
        let place = far ? "lantern" : "pier"
        var d = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths,
            routine: [RoutineEntry(name: "always", when: DirectorTests.cond("always"), place: "bench", pose: .stand)],
            alarmPlace: place,
            tracks: ["up": Track(loop: 600, keys: [TrackKey(t: 0, place: "pier"), TrackKey(t: course, place: "lantern")])],
            scripts: ["launch": launch(at: place)].merging(extra) { a, _ in a })
        d.alarm.asking = "launch"
        if done { d.alarm.done = "launch" }
        d.layers = [
            LayerDoc(name: "things", kind: .sprites, cadence: 1, items: [
                LayerItem(id: "prep", sprite: "prep", hidden: true),
                LayerItem(id: "full", sprite: "full", hidden: true),
                LayerItem(id: "risen", sprite: "risen", track: "up", hidden: true, runsItsCourse: true),
            ])
        ]
        return d
    }

    /// Ticks until he stands at rest at the alarm's place, and returns that time.
    static func arrive(_ r: inout Rig) -> Double {
        func there(_ o: DirectorOutput?) -> Bool {
            guard let o, o.routine == "alarm", !o.man.hidden, let place = o.man.place else { return false }
            return ["pier", "lantern"].contains(place) && ![.run, .walk, .turn].contains(o.man.pose)
        }
        while !there(r.last), r.t < 600 { _ = r.at(r.t + 1.0 / 24) }
        return r.t
    }

    static let tick = 1.0 / 24

    /// The question asked at 5 s, and the time he stands at its place.
    static func asked(_ r: inout Rig, _ w: SceneSignals.Waiting = .asking) -> Double {
        _ = r.at(5)
        r.ask(w)
        return arrive(&r)
    }

    @Test func heRunsToItsPlaceAndPlaysItsSteps() throws {
        var r = Rig(Self.doc())
        _ = r.at(5)
        r.ask(.asking)
        let first = r.at(r.t + Self.tick)
        #expect(first.routine == "alarm")
        #expect(first.script == "launch")
        let t0 = Self.arrive(&r)
        #expect(t0 < 20, "he is there before the lantern's deadline: \(t0)")
        // On his way nothing of the script's is shown and the light waits for him.
        var way = Rig(Self.doc())
        _ = way.at(5)
        way.ask(.asking)
        while way.t + Self.tick < t0 - Self.tick / 2 {
            let o = way.at(way.t + Self.tick)
            #expect(o.routine == "alarm" && o.script == "launch", "the script has him at \(way.t)")
            #expect(o.shown.isEmpty, "nothing shown on his way at \(way.t)")
            #expect(o.light == .off, "the light is off on his way at \(way.t)")
        }
        let readying = r.at(t0 + 0.5)
        #expect(readying.man.pose == .light)
        #expect(readying.shown.contains("prep"))
        #expect(r.at(t0 + 2).man.pose == .hold)
        #expect(r.at(t0 + 3.5).man.pose == .lantern)
    }

    /// What the second judge found: his cap's settle played over his arrival while the script's first step already
    /// moved the lantern, so it rose before his arms did. At the alarm's script he takes it up at once.
    @Test func atTheAlarmsScriptHisCapDoesNotSettle() {
        var r = Rig(Self.doc())
        r.everyday = true
        let t0 = Self.asked(&r)
        while r.t < t0 + 2 {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.moment?.moment != .settle, "no settle at \(r.t) while the script moves")
        }
    }

    @Test func theLightIsOnFromTheStepMarkedLit() {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        #expect(r.at(t0 + 3 - Self.tick).light == .off)
        #expect(r.at(t0 + 3 + Self.tick).light == .asking)
    }

    @Test func theRoundStartsOverWhileTheQuestionWaits() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 3)
        while r.t < t0 + 10.5 - Self.tick / 2 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light == .asking, "the light is on at \(r.t)")
        }
        let again = r.last!
        #expect(again.man.pose == .light)
        let since = try #require(again.shownSince["prep"], "prep is shown again")
        #expect(abs(since - (t0 + 10)) < 1e-6, "the new round began at \(since)")
    }

    @Test func doneHoldsItsLightUntilItIsSeen() {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r, .done)
        _ = r.at(t0 + 4.5)
        while r.t < t0 + 60 {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .lantern, "he holds the lantern at \(r.t)")
            #expect(o.shown.contains("full"), "the lantern is lit at \(r.t)")
            #expect(o.light == .done, "the light is done's at \(r.t)")
        }
    }

    @Test func afterFiveMinutesHeHoldsTheLight() {
        var r = Rig(Self.doc())
        _ = Self.asked(&r)
        var o = r.at(5 + Director.sweep + Self.tick)
        while !o.shown.contains("full"), r.t < 5 + Director.sweep + 30 { o = r.at(r.t + Self.tick) }
        let from = r.t
        #expect(o.shown.contains("full"), "the held step comes after the sweep")
        while r.t < from + 100 {
            o = r.at(r.t + Self.tick)
            #expect(o.shown.contains("full"), "the lantern is held at \(r.t)")
            #expect(o.man.pose == .lantern, "he holds it at \(r.t)")
            #expect(!o.lightSweeps, "the light no longer sweeps at \(r.t)")
        }
    }

    @Test func aCatchDuringTheRoundPlaysAfterTheAlarm() {
        var r = Rig(Self.doc(extra: ["catch": DirectorTests.catchScript]))
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 2)
        r.signals.lastTenthAt = DirectorTests.date(t0 + 2)
        while r.t < t0 + 20 {
            let o = r.at(r.t + Self.tick)
            #expect(o.shown.isDisjoint(with: ["fish", "splash"]), "nothing of the catch at \(r.t)")
            #expect(o.script == "launch", "the alarm's script has him at \(r.t)")
        }
        r.ask(.none)
        var sawFish = false, sawSplash = false
        while r.t < t0 + 80 {
            let o = r.at(r.t + Self.tick)
            if o.shown.contains("fish"), !sawFish {
                #expect(o.man.place == "bench", "it plays at his routine place, at \(o.man.place ?? "none")")
            }
            if o.shown.contains("fish") { sawFish = true }
            if o.shown.contains("splash") { sawSplash = true }
        }
        #expect(sawFish && sawSplash)
        #expect(r.last!.shown.isEmpty)
    }

    /// The bug the branch's review found: a tenth that came while the script played its end, the wait already over,
    /// was taken as seen and dropped. It waits for the end as it waits for the round.
    @Test func aCatchDuringTheEndPlaysAfterIt() {
        var r = Rig(Self.doc(extra: ["catch": DirectorTests.catchScript]))
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5)
        _ = r.at(t0 + 6)
        r.signals.lastTenthAt = DirectorTests.date(t0 + 6)
        var sawFish = false
        while r.t < t0 + 80 {
            let o = r.at(r.t + Self.tick)
            if o.shown.contains("fish") {
                #expect(o.script != "launch", "not while the end plays, at \(r.t)")
                sawFish = true
            }
        }
        #expect(sawFish, "the catch plays once the end is over")
    }

    /// Review Focus 5: a pause in the updates far longer than a round starts one round at the update's time.
    @Test func aLongGapStartsOneRound() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        let held = r.at(t0 + 5)
        #expect(held.shown.contains("full"), "in the round's held step")
        let later = t0 + 5 + 3600
        let o = r.director.update(world: DirectorTests.world(later), signals: r.signals, at: later)
        #expect(o.man.pose == .light)
        let since = try #require(o.shownSince["prep"], "prep is shown")
        #expect(abs(since - later) < 1e-6, "the round began at the update: \(since)")
        #expect(!o.shown.contains("risen"))
    }

    // MARK: The script's two ends

    /// The wait turned to `w` on the update at `time`: the updates before it see it as it was.
    static func answer(_ r: inout Rig, at time: Double, _ w: SceneSignals.Waiting = .none) {
        _ = r.at(time - tick)
        r.ask(w)
    }

    /// From `time` as the tests read it: one tick after.
    static func from(_ r: Rig, _ time: Double) -> Bool { r.t >= time + tick - 1e-6 }

    @Test func answeredBeforeTheLightHePutsItBack() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 1.5)
        var age = Double.infinity
        var sawMid = false
        while r.t < t0 + 3 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light == .off, "the light stays off at \(r.t)")
            #expect(o.shown.isDisjoint(with: ["risen", "full"]), "nothing past the lighting at \(r.t)")
            if let since = o.shownSince["prep"] {
                #expect(r.t - since <= age + 1e-9, "prep grows younger, never older, at \(r.t)")
                age = r.t - since
            }
            if abs(r.t - (t0 + 1.75)) < 1e-6 {
                sawMid = true
                #expect(o.script == "launch" && o.man.pose == .light, "he puts it back in the back step's pose")
                let since = try #require(o.shownSince["prep"], "prep is still on its way back")
                #expect(abs(r.t - since - 0.75) < 1e-6, "three times as fast: \(r.t - since) s old")
            }
            if Self.from(r, t0 + 2) {
                #expect(o.script == nil, "let go once it is back at \(r.t)")
                #expect(!o.shown.contains("prep"), "prep is gone at \(r.t)")
            }
        }
        #expect(sawMid)
    }

    @Test func answeredWithTheLightHeLetsItGo() {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5)
        let o = r.at(t0 + 5)
        #expect(o.man.pose == .look, "the held step is passed over")
        #expect(o.shown.contains("risen"), "and he lets it go")
        while r.t < t0 + 8 {
            let o = r.at(r.t + Self.tick)
            if r.t < t0 + 7 - 1e-6 { #expect(o.script == "launch", "he looks after it at \(r.t)") }
            if Self.from(r, t0 + 7) { #expect(o.script == nil, "and is let go at \(r.t)") }
        }
    }

    /// The bug the branch's review found: the `held` step passed over on the answer was skipped as if never played, so
    /// what it hid came back and what it showed went. A let-go step that hides nothing shows what `held` left.
    @Test func whatTheHeldStepDidStaysWhenTheEndPassesItOver() {
        var d = Self.doc()
        d.scripts["launch"]!.steps[4].hide = []
        var r = Rig(d)
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5)
        while r.t < t0 + 6.5 {
            let o = r.at(r.t + Self.tick)
            #expect(!o.shown.contains("prep"), "what held hid stays hidden at \(r.t)")
            #expect(o.shown.contains("full"), "what held showed stays at \(r.t)")
        }
    }

    @Test func answeredWhileLiftingHeFinishesAndLetsGo() {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 3.5)
        while r.t < t0 + 7 {
            let o = r.at(r.t + Self.tick)
            #expect(!o.shown.contains("full"), "the held step is never seen, at \(r.t)")
            if r.t < t0 + 4 - 1e-6 {
                #expect(o.man.pose == .lantern, "he finishes lifting it at \(r.t)")
            } else if r.t > t0 + 4 + 1e-6, r.t < t0 + 6 - 1e-6 {
                #expect(o.man.pose == .look && o.shown.contains("risen"), "then lets it go at \(r.t)")
            } else if Self.from(r, t0 + 6) {
                #expect(o.script == nil, "and is free at \(r.t)")
            }
        }
    }

    @Test func answeredBeforeHeIsThereHeTurnsBack() {
        var r = Rig(Self.doc())
        _ = r.at(5)
        r.ask(.asking)
        let running = r.at(5.5)
        #expect(running.script == "launch" && running.man.pose == .run, "he runs to the place")
        r.ask(.none)
        let o = r.at(r.t + Self.tick)
        #expect(o.script == nil)
        #expect(o.shown.isEmpty)
    }

    @Test func aBeckonEndsTheScriptAsAnAnswerDoes() {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 5 - Self.tick)
        r.signals.beckon = Beckon(x: 600, light: .asking, since: DirectorTests.date(r.t), moving: true)
        let o = r.at(t0 + 5)
        #expect(o.man.pose == .look && o.shown.contains("risen"), "he lets the lantern go")
        while r.t < t0 + 8 {
            let o = r.at(r.t + Self.tick)
            if Self.from(r, t0 + 7) { #expect(o.script == nil, "and is free at \(r.t)") }
        }
    }

    @Test func aQuestionThatBecomesDonePlaysItsEndThenDonesScript() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5, .done)
        var before: Int?
        while r.t < t0 + 9 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light == .done, "done's light at \(r.t)")
            if r.t < t0 + 7 - 1e-6 {
                #expect(o.man.pose == .look, "the question's end at \(r.t)")
                before = o.man.x
            }
            if Self.from(r, t0 + 7), r.t < t0 + 8 - 1e-6 {
                #expect(o.man.pose == .light, "done's script from its first step at \(r.t)")
                let since = try #require(o.shownSince["prep"], "prep is shown at \(r.t)")
                #expect(abs(since - (t0 + 7)) < 1e-6, "done's run began at \(since)")
                #expect(o.man.x == before, "he stands where the end left him")
            }
        }
    }

    /// Review Focus 4.
    @Test func aThemeWithAScriptForTheQuestionOnlyStandsInItsPoseWhenDone() {
        var r = Rig(Self.doc(done: false))
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5, .done)
        let ending = r.at(t0 + 5)
        #expect(ending.script == "launch" && ending.man.pose == .look, "the question's end plays first")
        let o = r.at(t0 + 8)
        #expect(o.script == nil)
        #expect(o.man.pose == .lantern)
        #expect(o.light == .done)
    }

    /// Review Focus 1.
    @Test func aSecondQuestionWaitsForTheEnd() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5)
        Self.answer(&r, at: t0 + 5.5, .asking)
        var sawNew = false
        while r.t < t0 + 10.5 {
            let o = r.at(r.t + Self.tick)
            if r.t < t0 + 7 - 1e-6 {
                #expect(o.man.pose == .look, "the end plays on at \(r.t)")
                #expect(!o.shown.contains("prep"), "nothing of a new round at \(r.t)")
            }
            if r.t < t0 + 10 - 1e-6 { #expect(o.light == .off, "unlit until the new run's lighting, at \(r.t)") }
            if Self.from(r, t0 + 10) { #expect(o.light == .asking, "lit by the new run at \(r.t)") }
            if Self.from(r, t0 + 7), r.t < t0 + 8 {
                sawNew = true
                #expect(o.man.pose == .light)
                let since = try #require(o.shownSince["prep"])
                #expect(abs(since - (t0 + 7)) < 1e-6, "the new run began at \(since)")
            }
        }
        #expect(sawNew)
    }

    @Test func aCompactionDuringTheScriptIsOwedUntilItsEnd() throws {
        var r = Rig(Self.doc(extra: ["grill": DirectorWaitsTests.grill]))
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 2 - Self.tick)
        r.signals.compactingSince = DirectorTests.date(t0 + 2)
        _ = r.at(t0 + 3 - Self.tick)
        r.signals.compactedAt = DirectorTests.date(t0 + 3)
        Self.answer(&r, at: t0 + 5)
        var coal: Double?
        while r.t < t0 + 12 {
            let o = r.at(r.t + Self.tick)
            if o.script == "launch" { #expect(!o.shown.contains("coal"), "the grill waits at \(r.t)") }
            if coal == nil, o.shown.contains("coal") { coal = r.t }
        }
        let first = try #require(coal, "the grill owed plays")
        #expect(first >= t0 + 7, "only after the end: \(first)")
    }

    @Test func theScriptTakesHimFromAGrillWhichPlaysAgain() throws {
        var r = Rig(Self.doc(extra: ["grill": DirectorWaitsTests.grill]))
        _ = r.at(2 - Self.tick)
        r.signals.compactingSince = DirectorTests.date(2)
        let grilling = r.at(5)
        #expect(grilling.script == "grill" && grilling.shown.contains("coal"), "the grill's second step has him")
        r.ask(.asking)
        #expect(r.at(r.t + Self.tick).script == "launch")
        let t0 = Self.arrive(&r)
        Self.answer(&r, at: t0 + 5)
        var start: Double?
        while r.t < t0 + 12 {
            let o = r.at(r.t + Self.tick)
            if start == nil, o.script == "grill" {
                start = r.t
                #expect(!o.shown.contains("coal"), "it begins at its first step")
            }
            if let s = start, r.t > s + 1 + 1e-6 {
                let since = try #require(o.shownSince["coal"])
                #expect(abs(since - (s + 1)) < 1e-6, "its second step follows its first: \(since)")
            }
        }
        let s = try #require(start, "the grill plays again")
        #expect(s >= t0 + 7 - 1e-6, "after the end: \(s)")
    }

    @Test func aTripOwedWaitsOutTheScriptAndItsEnd() throws {
        var r = Rig(Self.doc(extra: ["load": DirectorWaitsTests.load]))
        r.signals.contextTenths = 3
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 2 - Self.tick)
        r.signals.contextTenths = 4
        r.signals.lastTenthAt = DirectorTests.date(t0 + 2)
        Self.answer(&r, at: t0 + 5)
        var last = r.last!
        var trip: Double?
        while r.t < t0 + 12 {
            let o = r.at(r.t + Self.tick)
            if trip == nil, o.script == "load" {
                trip = r.t
                #expect(o.man.x == last.man.x && o.man.pose == .stand, "it begins where he stands")
            }
            last = o
        }
        let start = try #require(trip, "the trip owed plays")
        #expect(start >= t0 + 7 - 1e-6, "only once the end is over: \(start)")
    }

    /// An update gap that carries a lit end from before its `held` step to past it passes over that step as an update
    /// in it would: its seconds do not count, so the end is over by then.
    @Test func aGapAcrossTheHeldStepPassesItOver() {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 3.5)
        r.ask(.none)
        let ending = r.at(r.t + Self.tick)
        #expect(ending.script == "launch" && ending.man.pose == .lantern, "the end begins in the lit step")
        let later = r.t + 5
        let o = r.director.update(world: DirectorTests.world(later), signals: r.signals, at: later)
        #expect(o.script == nil, "the end without the held step is over, at \(o.man.pose)")
        #expect(!o.shown.contains("full"))
    }

    // MARK: The light that stands before him

    /// He took up the light where it stood on the update `ta` he arrived: the run went on from its `lit` step, so the
    /// steps before it are never seen in his pose, and what they showed kept its clock.
    static func tookItUp(_ r: inout Rig, at ta: Double) throws {
        let first = try #require(r.last)
        let since = try #require(first.shownSince["prep"], "prep stands as he arrives")
        #expect(abs(since - (ta - 3)) < 1e-6, "prep keeps the age it stood at: \(ta - since) s old")
        #expect(first.man.pose == .lantern, "he takes it up lit, not \(first.man.pose)")
        // Up to the round's end, 7 s after the lit step began.
        while r.t < ta + 7 - tick * 1.5 {
            let o = r.at(r.t + tick)
            #expect(![.light, .hold].contains(o.man.pose), "never readying it again at \(r.t): \(o.man.pose)")
            if let since = o.shownSince["prep"] { #expect(abs(since - (ta - 3)) < 1e-6, "prep's clock at \(r.t)") }
            if from(r, ta + 1), r.t < ta + 5 - 1e-6 {
                #expect(o.shown.contains("full"), "the held step from its time at \(r.t)")
            }
        }
    }

    /// The alarm's place as the output places a thing shown there.
    static func spot(_ doc: SceneDoc, _ place: String) throws -> ManSpot {
        let p = try #require(DirectorTests.graph(doc).point(place))
        return ManSpot(x: p.x, feetRow: p.y)
    }

    @Test func aQuestionAlreadyOldHasTheLightStandingBeforeHim() throws {
        let doc = Self.doc()
        var r = Rig(doc)
        _ = r.at(5)
        r.signals.waiting = .asking
        r.signals.waitingSince = DirectorTests.date(5 - 20)
        let o = r.at(r.t + Self.tick)
        #expect(o.light == .asking)
        let since = try #require(o.shownSince["prep"], "prep stands at the place")
        #expect(abs(r.t - since - 3) < 1e-6, "as old as at the lit step's start: \(r.t - since)")
        #expect(o.shownAt["prep"] == (try Self.spot(doc, "pier")))
        #expect(o.man.place != "pier", "he is not there yet")
        let ta = Self.arrive(&r)
        try Self.tookItUp(&r, at: ta)
    }

    @Test func aWayLongerThanTheDeadlineHasTheLightStandBeforeHim() throws {
        let doc = Self.doc(far: true)
        var r = Rig(doc)
        _ = r.at(5)
        r.ask(.asking)
        let deadline = 5 + Director.lightDeadline
        while r.t < deadline - Self.tick * 1.5 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light == .off, "unlit before the deadline at \(r.t)")
            #expect(o.shown.isEmpty, "nothing stands before the deadline at \(r.t)")
        }
        _ = r.at(deadline)
        var sawRun = false
        while r.last!.man.pose == .run {
            let o = r.at(r.t + Self.tick)
            guard o.man.pose == .run else { break }
            sawRun = true
            #expect(o.light == .asking)
            let since = try #require(o.shownSince["prep"], "prep stands while he runs, at \(r.t)")
            #expect(abs(r.t - since - 3) < 1e-6)
            #expect(o.shownAt["prep"] == (try Self.spot(doc, "lantern")))
        }
        #expect(sawRun, "he still runs after the deadline")
        let ta = Self.arrive(&r)
        try Self.tookItUp(&r, at: ta)
    }

    @Test func inAStillSceneTheLightStandsWithoutHim() throws {
        let doc = Self.doc()
        var r = Rig(doc)
        _ = r.at(5)
        let x = r.last!.man.x
        r.still = true
        r.ask(.asking)
        while r.t < 45 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light == .asking, "lit at once in a still scene, at \(r.t)")
            let since = try #require(o.shownSince["prep"], "prep stands at \(r.t)")
            #expect(abs(r.t - since - 3) < 1e-6)
            #expect(o.shownAt["prep"] == (try Self.spot(doc, "pier")))
            #expect(o.man.x == x, "he stands still at \(r.t)")
            #expect(o.man.place != "pier")
        }
        r.still = false
        let ta = Self.arrive(&r)
        try Self.tookItUp(&r, at: ta)
    }

    @Test func answeredWhileTheLightStandsBeforeHimItIsGone() {
        var r = Rig(Self.doc())
        _ = r.at(5)
        r.signals.waiting = .asking
        r.signals.waitingSince = DirectorTests.date(5 - 20)
        let o = r.at(5.5)
        #expect(o.man.pose == .run && o.shown.contains("prep"), "it stands there while he runs")
        r.ask(.none)
        let after = r.at(r.t + Self.tick)
        #expect(after.shown.isEmpty)
        #expect(after.script == nil)
    }

    @Test func aStateThatChangesBringsNoLightBeforeHim() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        Self.answer(&r, at: t0 + 5, .done)
        var began: Double?
        while r.t < t0 + 9 {
            let o = r.at(r.t + Self.tick)
            #expect(o.light != .off, "the light is on throughout, at \(r.t)")
            if began == nil, o.script == "launch", o.man.pose != .look, let since = o.shownSince["prep"] {
                began = r.t
                #expect(abs(since - r.t) < 1e-6, "the new run begins at its first step: \(r.t - since) s old")
            }
        }
        #expect(began != nil, "done's run plays")
    }

    /// Review Focus 2.
    @Test func aResizeKeepsTheRound() throws {
        let doc = Self.doc()
        var r = Rig(doc)
        let t0 = Self.asked(&r)
        let before = r.at(t0 + 5)
        let since = try #require(before.shownSince["full"])
        r.director.resize(DirectorTests.graph(doc, width: 700))
        let o = r.at(r.t + Self.tick)
        #expect(o.script == "launch")
        #expect(o.man.pose == .lantern)
        #expect(o.shown.contains("full"))
        #expect(o.shownSince["full"] == since)
    }

    /// Review Focus 3.
    @Test func theClockGoingBackStartsTheScriptOver() throws {
        var r = Rig(Self.doc())
        let t0 = Self.asked(&r)
        _ = r.at(t0 + 5)
        let o = r.director.update(world: DirectorTests.world(2), signals: r.signals, at: 2)
        #expect(!o.shown.contains("full"))
        #expect(o.script == "launch")
        let since = try #require(o.shownSince["prep"], "its first step begins where he stands")
        #expect(abs(since - 2) < 1e-6)
    }
}
