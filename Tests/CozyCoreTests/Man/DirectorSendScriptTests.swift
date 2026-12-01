import Foundation
import Testing
@testable import CozyCore

/// A theme may name a script for the sending (`SceneDoc.send`): when a swarm starts while he stands at rest at its
/// place in a pose the gesture has no drawing over, the script frees his hands within the lead and the gesture is
/// made over its step marked `send`.
extension DirectorTests {
    /// `standard()` with a routine place `rod`, reached from the pier, where he fishes by day; the sending's script
    /// `putBy` there (he sets the rod by, makes the gesture standing, and casts again); and a schedule's script `hold`
    /// of 8 s there, started by an event of kind `visit`.
    static func sendDoc(extra: [String: SceneScript] = [:]) -> SceneDoc {
        var places = DirectorTests.places
        places["rod"] = Anchor(x: 400, y: 0)
        let paths = DirectorTests.paths + [PathEdge(from: "pier", to: "rod", kind: .walk)]
        let routine = DirectorTests.routine.map { e -> RoutineEntry in
            var e = e
            if e.name == "day" { e.place = "rod" }
            return e
        }
        let putBy = SceneScript(steps: [
            ScriptStep(seconds: 10.0 / 24, place: "rod", pose: .fish, show: ["setBy"]),
            ScriptStep(seconds: length(.send), place: "rod", pose: .stand, send: true),
            ScriptStep(seconds: 0.5, place: "rod", pose: .cast),
        ])
        let hold = SceneScript(steps: [ScriptStep(seconds: 8, place: "rod", pose: .fish)], schedules: ["visit"])
        var d = doc(
            places: places, paths: paths, routine: routine, alarmPlace: "lantern",
            scripts: ["putBy": putBy, "hold": hold].merging(extra) { a, _ in a })
        d.send = "putBy"
        return d
    }

    /// A rig on `doc` run until he stands at rest at the rod in his fishing.
    static func fishing(doc: SceneDoc = sendDoc()) -> Rig {
        var r = Rig(doc)
        _ = r.at(10)
        while !(r.last!.man.place == "rod" && r.last!.man.pose == .fish), r.t < 120 { _ = r.at(r.t + tick) }
        return r
    }

    /// The things the output shows.
    static func shown(_ o: DirectorOutput) -> Set<String> { o.shown }

    @Test func aSwarmWhileHeFishesPlaysTheThemesScriptAndTheGestureOverItsStep() {
        var r = Self.fishing()
        #expect(r.last!.man.pose == .fish)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        let seen = r.t
        #expect(r.at(seen + 0.2).script == "putBy")
        #expect(r.last!.man.moment == nil)
        // The steps before the marked one are held to the lead: he has not straightened a tick before it is out.
        #expect(r.at(seen + LightTimeline.leadSeconds - 2 * Self.tick).man.pose == .fish)
        let lastBefore = r.at(seen + LightTimeline.leadSeconds - Self.tick)
        #expect(lastBefore.man.pose == .fish && lastBefore.man.moment == nil)
        let marked = r.at(seen + LightTimeline.leadSeconds + 2 * Self.tick)
        #expect(marked.man.pose == .stand && marked.man.moment?.moment == .send)
        // The rod stands by while he makes the gesture.
        #expect(Self.shown(marked).contains("setBy"))
        #expect(r.at(seen + LightTimeline.leadSeconds + Self.length(.send) + 0.5 + 3 * Self.tick).script != "putBy")
        #expect(r.last!.man.pose == .fish)
    }

    @Test func aSwarmGoneDuringTheLeadTakesTheGestureButLetsHimTakeHisRod() {
        // The tab is chosen before the fireflies leave: none fly, so he lifts his cap for nothing, and the script
        // still plays to its end so that the rod is back in his hands.
        var r = Self.fishing()
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        let seen = r.t
        _ = r.at(seen + LightTimeline.leadSeconds / 2)
        r.signals.beckon = nil
        let end = seen + LightTimeline.leadSeconds + Self.length(.send) + 0.5
        while r.t < end - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.script == "putBy")
            #expect(o.man.moment?.moment != .send)
        }
        #expect(r.at(end + 3 * Self.tick).script != "putBy")
        #expect(r.last!.man.pose == .fish)
    }

    @Test func aNewSwarmDuringAForgoneSendingsLeadHasItsGesture() {
        // The first swarm goes before its fireflies leave; a second comes while the script still holds its lead: its
        // fireflies fly, so he lifts his cap over the marked step. (A finding of the branch's second review.)
        var r = Self.fishing()
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        let seen = r.t
        _ = r.at(seen + 3 * Self.tick)
        r.signals.beckon = nil
        _ = r.at(seen + 5 * Self.tick)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t, tab: UUID())
        var gestured = false
        while r.t < seen + LightTimeline.leadSeconds + 0.5 {
            let o = r.at(r.t + Self.tick)
            #expect(o.script == "putBy")
            if o.man.moment?.moment == .send { gestured = true }
        }
        #expect(gestured)
    }

    @Test func aTenthDuringTheSendingIsCaughtWhenHeIsBackAtHisFishing() {
        // A catch that does not wait is not lost to the sending: it waits until the script has let him go.
        // (A finding of the branch's review.)
        var r = Self.fishing(doc: Self.sendDoc(extra: ["catch": DirectorTests.catchScript]))
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        let seen = r.t
        _ = r.at(seen + LightTimeline.leadSeconds + 0.5)
        r.signals.lastTenthAt = Self.date(r.t)
        let end = seen + LightTimeline.leadSeconds + Self.length(.send) + 0.5
        while r.t < end - 2 * Self.tick { #expect(r.at(r.t + Self.tick).script == "putBy") }
        var caught = false
        while r.t < end + 20, !caught { caught = r.at(r.t + Self.tick).script == "catch" }
        #expect(caught)
    }

    @Test func aSwarmWhileAnotherScriptHasHimStartsNothingAndCutsNothing() {
        var r = Self.fishing()
        r.events = [ActiveEvent(kind: "visit", seed: 0, age: 0, length: 8)]
        #expect(r.at(r.t + 2 * Self.tick).script == "hold")
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        for _ in 0..<72 {
            let o = r.at(r.t + Self.tick)
            #expect(o.script == "hold")
            #expect(o.man.moment?.moment != .send)
        }
    }

    @Test func aSecondSwarmDuringTheSendingDoesNotStartItOver() {
        var r = Self.fishing()
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        let seen = r.t
        _ = r.at(seen + LightTimeline.leadSeconds + 0.5)
        r.signals.beckon!.cue = Self.swarm(r.t, tab: UUID())
        let end = seen + LightTimeline.leadSeconds + Self.length(.send) + 0.5
        // Nor the gesture: its frames never go back while it plays.
        var frame = r.last!.man.moment?.frame ?? 0
        while r.t < end - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.script == "putBy")
            if let m = o.man.moment {
                #expect(m.frame >= frame, "the gesture started over at \(r.t)")
                frame = m.frame
            }
        }
        #expect(r.at(end + 3 * Self.tick).script != "putBy")
    }

    @Test func whenTheAlarmOutranksTheSwarmHeIsLetGoToIt() {
        var r = Self.fishing()
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + LightTimeline.leadSeconds + 0.5)
        #expect(r.last!.script == "putBy" && r.last!.man.moment?.moment == .send)
        r.signals.beckon = nil
        r.signals.waiting = .asking
        r.signals.waitingSince = Self.date(r.t)
        let o = r.at(r.t + 2 * Self.tick)
        #expect(o.script != "putBy" && o.man.moment == nil)
        #expect(o.routine == "alarm")
        // The script is let go, and what it set by goes back as with a fishing cut short.
        #expect(!Self.shown(o).contains("setBy"))
    }

    @Test func inASceneThatStandsStillNoScriptStarts() {
        var r = Self.fishing()
        r.still = true
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        for _ in 0..<48 { #expect(r.at(r.t + Self.tick).script != "putBy") }
    }

    @Test func aSendingLongerThanTheCuesOwnMotionKeepsTheSceneMovingToItsEnd() {
        // The cue keeps the scene moving through its flight; a script that outlasts that is kept moving by its own tail.
        var doc = Self.sendDoc()
        doc.scripts["putBy"]!.steps[2].seconds = 12
        var r = Self.fishing(doc: doc)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        let o = r.at(r.t + 8)
        #expect(o.script == "putBy")
        #expect((o.alarmTail ?? 0) > 0)
    }
}
