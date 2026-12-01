import Foundation
import Testing
@testable import CozyCore

/// A ride step that names several tracks plays the one its script's number picks: the slot of the event that started
/// the script, divided by the count of scripts that name its schedule. So scripts on one schedule take turns, and a
/// round's two rides vary apart from one round to the next.
@Suite struct DirectorRideTurnsTests {
    typealias Rig = DirectorTests.Rig

    /// A doc with the schedule `visit` and two scripts that name it: `a`, a look at the pier, and `b`, which rides from
    /// the pier to `far` on one of three tracks and back on one of four. With `busy`, a key of the routine's track
    /// starts `reel` at the pier, both scripts wait (`SceneScript.waits`), and the rig is returned with `reel` having
    /// him.
    static func turnsRig(busy: Bool = false) -> Rig {
        var places = DirectorTests.places
        places["far"] = Anchor(x: 310, y: 0)
        var paths = DirectorTests.paths
        paths.append(PathEdge(from: "pier", to: "far", kind: .walk))
        var tracks: [String: Track] = [
            "day": Track(loop: 60, keys: [TrackKey(t: 0, place: "pier", pose: .fish, walk: true, script: busy ? "reel" : nil)])
        ]
        for k in 0..<3 {
            tracks["r\(k)"] = Track(loop: 60, keys: [TrackKey(t: 0, place: "pier"), TrackKey(t: 1, place: "far")], rigid: true)
        }
        for k in 0..<4 {
            tracks["q\(k)"] = Track(loop: 60, keys: [TrackKey(t: 0, place: "far"), TrackKey(t: 1, place: "pier")], rigid: true)
        }
        var scripts: [String: SceneScript] = [
            "a": SceneScript(steps: [ScriptStep(seconds: 2, place: "pier", pose: .look)], schedules: ["visit"], waits: busy),
            "b": SceneScript(
                steps: [
                    ScriptStep(seconds: 4, place: "pier", pose: .stand),
                    ScriptStep(seconds: 1, pose: .surf, rides: ["r0", "r1", "r2"]),
                    ScriptStep(seconds: 1, pose: .surf, rides: ["q0", "q1", "q2", "q3"]),
                ], schedules: ["visit"], waits: busy),
        ]
        if busy { scripts["reel"] = SceneScript(steps: [ScriptStep(seconds: 2, place: "pier", pose: .fish)]) }
        let d = DirectorTests.doc(
            places: places, paths: paths,
            routine: [RoutineEntry(name: "day", when: DirectorTests.cond("always"), track: "day")],
            alarmPlace: "lantern", tracks: tracks, scripts: scripts,
            schedules: [SlotSchedule(kind: "visit", salt: 1, slotSeconds: 900, chance: 1, seconds: 60, when: EventCondition())])
        var r = Rig(d)
        if busy {
            var o = r.at(r.t + 1.0 / 24)
            while o.script != "reel", r.t < 10 { o = r.at(r.t + 1.0 / 24) }
        }
        return r
    }

    /// The visit's event in `slot`, begun now.
    static func visit(slot: Int) -> ActiveEvent {
        ActiveEvent(kind: "visit", seed: 1, age: 0, length: 60, slot: slot)
    }

    /// Runs the rig until `a` or `b` has had him and let him go: "a", or "b:" and the tracks he rode, in order.
    static func ridden(_ r: inout Rig) -> String {
        var script: String?
        var rides: [String] = []
        let end = r.t + 30
        while r.t < end {
            let o = r.at(r.t + 1.0 / 24)
            if let name = o.script, name == "a" || name == "b" {
                script = name
                if let ride = o.ride, rides.last != ride { rides.append(ride) }
            } else if script != nil {
                break
            }
        }
        guard let script else { return "none" }
        return script == "b" ? "b:" + rides.joined(separator: "+") : script
    }

    @Test func scriptsOnOneScheduleTakeTurnsAndARidesTracksTurnInsideTheirScript() {
        var played: [String] = []
        for slot in 0..<24 {
            var r = Self.turnsRig(); r.events = [Self.visit(slot: slot)]
            played.append(Self.ridden(&r))
        }
        #expect(played.enumerated().allSatisfy { $0.offset % 2 == 0 ? $0.element == "a" : $0.element.hasPrefix("b:") }, "\(played)")
        let pairs = played.filter { $0.hasPrefix("b:") }
        #expect(Set(pairs).count == 12, "\(pairs)")                   // three and four, picked apart
        #expect(zip(pairs, pairs.dropFirst()).allSatisfy { a, b in
            let (x, y) = (a.dropFirst(2).split(separator: "+"), b.dropFirst(2).split(separator: "+"))
            return x[0] != y[0] && x[1] != y[1]           // two rounds in a row never repeat either
        }, "\(pairs)")
    }

    @Test func theClockPicksTheRoundWhateverWasPlayedBefore() {
        var r = Self.turnsRig()
        r.events = [Self.visit(slot: 1)]; #expect(Self.ridden(&r) == "b:r0+q0")
        r.events = [Self.visit(slot: 7)]; #expect(Self.ridden(&r) == "b:r0+q3")     // 7 / 2 = 3: 3 mod 3 and 3 mod 4
    }

    @Test func aRoundThatHadToWaitIsStillItsSlots() {
        var r = Self.turnsRig(busy: true)                  // another script has him as the event begins
        r.events = [Self.visit(slot: 5)]                   // number 2
        #expect(Self.ridden(&r) == "b:r2+q2")
    }
}
