import Foundation
import Testing
@testable import CozyCore

/// The director plays the man's moments over the pose he stands in, and moves his gaze.
extension DirectorTests {
    static let tick = 1.0 / 24

    /// A swarm from the cap for the background tab, starting at scene time `t`.
    static func swarm(_ t: Double, still: Bool = false, tab: UUID = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!)
        -> LightCue
    {
        LightCue(tab: tab, kind: .swarm, start: date(t), light: .asking, still: still)
    }

    /// A night at the bench: he stands there at rest from about 5 s.
    static func nightRig(everyday: Bool = false, seed: UInt64 = 0, doc: SceneDoc = standard()) -> Rig {
        var r = Rig(doc, seed: seed)
        r.dark = true
        r.everyday = everyday
        _ = r.at(10)
        return r
    }

    /// Steps the rig over a new cue's first update and on to the update the lead is out on, where the gesture
    /// begins; the output of that update.
    static func untilTheLeadIsOut(_ r: inout Rig) -> DirectorOutput {
        _ = r.at(r.t + tick)
        return r.at(r.t + LightTimeline.leadSeconds)
    }

    /// The seconds a moment lasts, from its holds.
    static func length(_ m: ManMoment) -> Double { (ManSprites.momentHolds[m.rawValue] ?? []).reduce(0, +) }

    // MARK: The send gesture

    @Test func sendPlaysWithANewSwarmCue() {
        var r = Self.nightRig()
        #expect(r.last!.man.pose == .stand && r.last!.man.moment == nil)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        let first = Self.untilTheLeadIsOut(&r)
        let start = r.t
        #expect(first.man.moment == MomentFrame(moment: .send, frame: 0))
        // The holds are 0.2 s each for the lift, so the light leaves at 0.4 s with frame 2.
        #expect(r.at(start + 0.2 + Self.tick / 2).man.moment == MomentFrame(moment: .send, frame: 1))
        #expect(r.at(start + 0.4 + Self.tick / 2).man.moment == MomentFrame(moment: .send, frame: 2))
        #expect(r.at(start + Self.length(.send) - Self.tick / 2).man.moment?.moment == .send)
        #expect(r.at(start + Self.length(.send) + Self.tick).man.moment == nil)
        // The same cue on later updates does not start it again.
        for _ in 0..<48 { #expect(r.at(r.t + Self.tick).man.moment == nil) }
        // Nor does a still cue, however new.
        r.signals.beckon!.cue = Self.swarm(r.t, still: true)
        for _ in 0..<48 { #expect(r.at(r.t + Self.tick).man.moment == nil) }
        // A new moving one does.
        r.signals.beckon!.cue = Self.swarm(r.t)
        #expect(Self.untilTheLeadIsOut(&r).man.moment == MomentFrame(moment: .send, frame: 0))
    }

    /// A new swarm gives him the lead before the gesture: nothing plays over him until it is out, and the gesture
    /// begins on the first update after it.
    @Test func theGestureWaitsOutTheLead() {
        var r = Self.nightRig()
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        #expect(r.at(r.t + Self.tick).man.moment == nil)
        let seen = r.t
        #expect(r.at(seen + LightTimeline.leadSeconds - 2 * Self.tick).man.moment == nil)
        #expect(r.at(seen + LightTimeline.leadSeconds + Self.tick).man.moment?.moment == .send)
    }

    /// A cue that turns still while he waits out the lead has no swarm to send: he makes no gesture for it.
    @Test func aCueThatTurnsStillDuringTheLeadStartsNoGesture() {
        var r = Self.nightRig()
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        _ = r.at(r.t + Self.tick)
        r.signals.beckon!.cue!.still = true
        for _ in 0..<48 { #expect(r.at(r.t + Self.tick).man.moment == nil) }
    }

    /// The gesture has one chance, when the lead is out: he walks then, and stands again later, and the swarm has long
    /// gone without him, so he does not lift his cap for it after all.
    @Test func aGestureThatCouldNotPlayAtTheLeadIsNotPlayedLater() {
        var r = Self.nightRig()
        let cueAt = r.t
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        // By day the routine sends him off from the bench; a second later night brings him back, at the end of his leg,
        // to stand there.
        r.dark = false
        var walked = false, stoodAgain = false
        for _ in 0..<(24 * 30) {
            if r.t > cueAt + 1 { r.dark = true }
            let o = r.at(r.t + Self.tick)
            if abs(r.t - (cueAt + LightTimeline.leadSeconds)) < 2 * Self.tick, o.man.pose == .walk { walked = true }
            if r.t > cueAt + 2, o.man.pose == .stand { stoodAgain = true }
            #expect(o.man.moment?.moment != .send || r.t < cueAt + LightTimeline.leadSeconds + 0.2, "at \(r.t)")
        }
        #expect(walked, "he walks when the lead is out")
        #expect(stoodAgain, "he stands at rest again, where the gesture could play")
    }

    /// Behind, or in the saver modes, the scene is not in everyday motion, but the fireflies fly: so does the gesture.
    @Test func sendPlaysBehindToo() {
        var r = Self.nightRig(everyday: false)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        #expect(Self.untilTheLeadIsOut(&r).man.moment == MomentFrame(moment: .send, frame: 0))
    }

    /// A moment plays only at rest, in sight, awake and over its own poses.
    @Test func noMomentOutsideItsPoseOrSight() {
        // Fishing by day, and at the lantern.
        var day = Rig(Self.standard())
        _ = day.at(10)
        #expect(day.last!.man.pose == .fish)
        day.signals.beckon = Self.beckon(600, at: day.t)
        day.signals.beckon!.cue = Self.swarm(day.t)
        for _ in 0..<24 { #expect(day.at(day.t + Self.tick).man.moment == nil) }

        // Asleep (03–06) in the hammock, lying: no gesture; the cue is the swarm's still, and he is in sight with his cap.
        var asleep = Self.nightRig()
        asleep.asleep = true
        _ = asleep.at(asleep.t + 30)
        #expect(asleep.last!.man.pose == .lie)
        asleep.signals.beckon = Self.beckon(600, at: asleep.t)
        asleep.signals.beckon!.cue = Self.swarm(asleep.t)
        for _ in 0..<24 {
            let o = asleep.at(asleep.t + Self.tick)
            #expect(o.man.moment == nil && !o.man.hidden)
        }
        #expect(asleep.signals.beckon?.cue?.kind == .swarm)

        // On a walk leg: the cue comes as he sets off from the bench by day.
        var walking = Self.nightRig()
        walking.dark = false
        var o = walking.at(walking.t + Self.tick)
        while !(o.man.pose == .walk) { o = walking.at(walking.t + Self.tick) }
        walking.signals.beckon = Self.beckon(600, at: walking.t)
        walking.signals.beckon!.cue = Self.swarm(walking.t)
        for _ in 0..<24 {
            let o = walking.at(walking.t + Self.tick)
            #expect(o.man.moment == nil)
            #expect(o.man.pose == .walk, "it never freezes him")
        }

        // On a hidden step.
        let hide = SceneScript(
            steps: [ScriptStep(seconds: 5, hidden: true), ScriptStep(seconds: 1, pose: .stand)], schedules: ["visit"])
        var hidden = Self.nightRig(doc: Self.standard(scripts: ["visit": hide]))
        hidden.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 6)]
        _ = hidden.at(hidden.t + 0.5)
        #expect(hidden.last!.man.hidden)
        hidden.signals.beckon = Self.beckon(600, at: hidden.t)
        hidden.signals.beckon!.cue = Self.swarm(hidden.t)
        for _ in 0..<24 { #expect(hidden.at(hidden.t + Self.tick).man.moment == nil) }
    }

    /// The standard doc with the night's routine pose at the bench put to `pose`, and, asleep, `asleepPose` there.
    static func nightIn(_ pose: ManPose, asleepPose: ManPose = .lie) -> SceneDoc {
        let routine = DirectorTests.routine.map { e -> RoutineEntry in
            var e = e
            if e.name == "night" { e.pose = pose }
            if e.name == "hammock" { e.pose = asleepPose }
            return e
        }
        return DirectorTests.doc(places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern")
    }

    /// Over a pose the gesture has no drawing over, at rest and in sight, a new cue plays nothing and leaves him in it:
    /// the lantern, the gaze up at the stars from a railing, lying, fishing.
    @Test(arguments: [ManPose.lantern, .gaze, .lie, .fish])
    func noGestureOverAPoseWithoutItsDrawing(_ pose: ManPose) {
        var r = Self.nightRig(everyday: true, doc: Self.nightIn(pose))
        #expect(r.last!.man.pose == pose)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        for _ in 0..<24 {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.moment == nil && o.man.pose == pose)
        }
    }

    /// Asleep he makes no gesture even standing, where the pose alone would let it play.
    @Test func noGestureAsleepStanding() {
        var r = Self.nightRig(doc: Self.nightIn(.stand, asleepPose: .stand))
        r.asleep = true
        _ = r.at(r.t + 5)
        #expect(r.last!.man.pose == .stand && !r.last!.man.hidden)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        for _ in 0..<24 { #expect(r.at(r.t + Self.tick).man.moment == nil) }
    }

    /// A lift cut short by the alarm brings him down where he is at about 40 pt a second, never in one frame, and he
    /// walks to the lantern only once he is down.
    @Test func aCutLiftComesDown() {
        let lift = SceneScript(
            steps: [ScriptStep(seconds: 12, pose: .stand, lift: ScriptLift(from: 0, to: 30))], schedules: ["visit"])
        var r = Self.nightRig(everyday: true, doc: Self.standard(scripts: ["visit": lift]))
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 12)]
        _ = r.at(r.t + 8)
        let up = r.last!.man
        #expect(up.lift > 20)
        r.ask(.asking)
        var previous = up
        var ticks = 0
        while r.last!.man.lift > 0 {
            let o = r.at(r.t + Self.tick)
            ticks += 1
            #expect(previous.lift - o.man.lift <= 3, "falls at most 40 pt/s")
            if o.man.lift > 0 {
                #expect(o.man.x == up.x && o.man.feetRow == up.feetRow, "held where he is while he comes down")
            }
            previous = o.man
            if ticks > 48 { break }
        }
        #expect(r.last!.man.lift == 0)
        #expect(ticks >= Int(Double(up.lift) / Director.descentSpeed * 24) - 1)
        _ = r.at(r.t + 2)
        #expect(r.last!.man.x != up.x, "then he goes to the lantern")
    }

    /// A lift script that ends with him in the air at his own place brings him down standing: the routine's pose, here
    /// the rod, waits until he is on the ground.
    @Test func noRoutinePoseInTheAir() {
        let lift = SceneScript(
            steps: [ScriptStep(seconds: 3, pose: .blown, lift: ScriptLift(from: 0, to: 30))], schedules: ["visit"])
        var r = Rig(Self.standard(scripts: ["visit": lift]))
        _ = r.at(30)
        #expect(r.last!.man.pose == .fish)
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 3)]
        _ = r.at(r.t + 3 + Self.tick)
        #expect(r.last!.man.lift > 20, "the script is over with him in the air")
        var n = 0
        while r.last!.man.lift > 0, n < 48 {
            let o = r.at(r.t + Self.tick)
            if o.man.lift > 0 { #expect(o.man.pose == .stand, "standing, no rod in the air: \(o.man.pose)") }
            n += 1
        }
        #expect(r.last!.man.lift == 0)
        _ = r.at(r.t + 1)
        #expect(r.last!.man.pose == .fish)
    }

    /// A hidden step after a lift takes him up where the lift left him, at once, as Lighthouse's UFO does: no descent in
    /// sight first, and the visit keeps its time.
    @Test func aHiddenStepAfterALiftTakesHimUpThere() {
        let ufo = SceneScript(
            steps: [
                ScriptStep(seconds: 2, pose: .blown, lift: ScriptLift(from: 0, to: 40)),
                ScriptStep(seconds: 3, hidden: true),
                ScriptStep(seconds: 2, pose: .blown, lift: ScriptLift(from: 40, to: 0)),
                ScriptStep(seconds: 1, pose: .stand),
            ], schedules: ["visit"])
        var r = Self.nightRig(everyday: true, doc: Self.standard(scripts: ["visit": ufo]))
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 8)]
        let start = r.t + Self.tick
        let up = r.at(start + 2 - Self.tick)
        #expect(up.man.lift >= 38 && !up.man.hidden)
        for k in 1..<(24 * 3 - 2) {
            let o = r.at(start + 2 + Double(k) * Self.tick)
            #expect(o.man.hidden, "out of sight up there at \(k)")
        }
        let back = r.at(start + 5 + 2 * Self.tick)
        #expect(!back.man.hidden && back.man.lift >= 38, "he comes out where the lift left him: \(back.man.lift)")
    }

    /// A pose a script gave him leaves with the script: looking toward where he goes next he stands, never surfs on
    /// without his board.
    @Test func theLookAheadAfterAScriptStands() {
        let surf = SceneScript(steps: [ScriptStep(seconds: 3, place: "bench", pose: .surf)], schedules: ["visit"])
        var r = Self.nightRig(everyday: true, doc: Self.standard(scripts: ["visit": surf]))
        r.dark = false
        _ = r.at(r.t + 30)
        #expect(r.last!.man.pose == .fish)
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 40)]
        var o = r.at(r.t + Self.tick)
        var n = 0
        while o.man.pose != .surf, n < 24 * 30 { o = r.at(r.t + Self.tick); n += 1 }
        #expect(o.man.pose == .surf)
        n = 0
        while o.man.pose == .surf, n < 24 * 10 { o = r.at(r.t + Self.tick); n += 1 }
        // The first update after the script: he stands at the bench, looking toward the pier, before setting off.
        #expect(o.man.pose == .stand)
        #expect(r.at(r.t + Self.tick).man.pose == .stand)
    }

    /// Lifted he is not at rest on the ground: no moment plays over him, not the send gesture nor a breath, though he
    /// stands in `stand` for the whole lift, and he looks up at the visitor, not aside.
    @Test func noMomentWhileLifted() {
        let lift = SceneScript(
            steps: [ScriptStep(seconds: 12, pose: .stand, lift: ScriptLift(from: 0, to: 30))], schedules: ["visit"])
        var r = Self.nightRig(everyday: true, doc: Self.standard(scripts: ["visit": lift]))
        r.events = [ActiveEvent(kind: "visit", seed: 1, age: 0, length: 12)]
        for _ in 0..<(24 * 3) {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.moment == nil && o.man.gaze == .up)
        }
        #expect(r.last!.man.lift > 0)
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        for _ in 0..<(24 * 8) {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.moment == nil)
            #expect(o.man.gaze == .up)
        }
    }

    // MARK: The greeting

    /// You go to the tab that waited and it asks: he greets you where he stands, and only then runs to the lantern,
    /// which still lights by its deadline.
    @Test func greetThenRunToTheLantern() {
        var r = Self.nightRig(everyday: true)
        let since = r.t
        r.signals.beckon = Self.beckon(600, at: since)
        _ = r.at(r.t + 5)
        let x = r.last!.man.x
        r.signals.beckon = nil
        r.ask(.asking)
        r.signals.waitingSince = Self.date(since)
        let first = r.at(r.t + Self.tick)
        let start = r.t
        #expect(first.man.moment == MomentFrame(moment: .greet, frame: 0))
        #expect(first.face == .happy)
        let greet = Self.length(.greet)
        while r.t < start + greet - Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.x == x && o.man.pose == .stand, "at \(r.t - start)")
            #expect(o.man.moment?.moment == .greet, "at \(r.t - start)")
        }
        _ = r.at(start + greet + 0.2)
        #expect(r.last!.man.pose == .run && r.last!.man.moment == nil)
        // The lantern's 15 s run from the question, which the tab asked while it beckoned, not from the run; he is
        // still on his way then.
        _ = r.at(since + Director.lightDeadline - 0.1)
        #expect(r.last!.light == .off)
        _ = r.at(since + Director.lightDeadline + 0.1)
        #expect(r.last!.light == .asking && r.last!.man.pose == .run)
    }

    /// Without everyday motion there is no greeting, and he runs at once.
    @Test func noGreetingBehind() {
        var r = Self.nightRig(everyday: false)
        r.signals.beckon = Self.beckon(600, at: r.t)
        _ = r.at(r.t + 5)
        r.signals.beckon = nil
        r.ask(.asking)
        r.signals.waitingSince = Self.date(10)
        #expect(r.at(r.t + Self.tick).man.moment == nil)
        #expect(r.at(r.t + 0.2).man.pose == .run)
    }

    // MARK: The cap's settle and the breath

    /// A doc whose alarm has him stand at the pier: the run there ends at rest in `stand`.
    static func standingAlarm() -> SceneDoc {
        let d = standard()
        return SceneDoc(
            name: d.name, title: d.title, author: d.author, version: d.version, license: d.license,
            horizon: d.horizon, rim: [], palettes: [:], places: d.places, paths: d.paths, tracks: [:],
            schedules: [], routine: d.routine, alarm: AlarmSpec(place: "pier", pose: .stand, beamLayer: "beam"),
            scripts: [:], layers: [])
    }

    @Test func settleAfterARun() {
        var r = Self.nightRig(everyday: true, doc: Self.standingAlarm())
        r.ask(.asking)
        var o = r.at(r.t + Self.tick)
        var ran = false
        while o.man.place != "pier" {
            if o.man.pose == .run { ran = true }
            #expect(o.man.moment?.moment != .settle)
            o = r.at(r.t + Self.tick)
        }
        #expect(ran)
        #expect(o.man.pose == .stand && o.man.moment == MomentFrame(moment: .settle, frame: 0))
        // The alarm ends: he walks back to the bench, and a walk's end settles nothing.
        r.ask(.none)
        o = r.at(r.t + 1)
        while o.man.place != "bench" {
            o = r.at(r.t + Self.tick)
        }
        #expect(o.man.moment?.moment != .settle)
        for _ in 0..<48 { #expect(r.at(r.t + Self.tick).man.moment?.moment != .settle) }

        // Ruling R11: a run that ends at the lantern settles his cap there first, then he holds the lantern, which
        // lights by its deadline as ever.
        var lantern = Self.nightRig(everyday: true)
        lantern.ask(.asking)
        let asked = lantern.t
        o = lantern.at(lantern.t + Self.tick)
        while o.man.place != "lantern" { o = lantern.at(lantern.t + Self.tick) }
        #expect(o.man.pose == .lantern && o.man.moment == MomentFrame(moment: .settle, frame: 0))
        let end = lantern.t
        #expect(lantern.at(end + Self.length(.settle) - Self.tick).man.moment?.moment == .settle)
        let after = lantern.at(end + Self.length(.settle) + Self.tick)
        #expect(after.man.moment == nil && after.man.pose == .lantern)
        #expect(after.light == .asking)
        #expect(end - asked > Director.lightDeadline, "the lantern lit before he got there")

        // Outside everyday motion (the saver modes, a still scene, Reduce Motion) the run's end settles nothing.
        var behind = Self.nightRig(everyday: false)
        behind.ask(.asking)
        o = behind.at(behind.t + Self.tick)
        while o.man.place != "lantern" {
            #expect(o.man.moment == nil)
            o = behind.at(behind.t + Self.tick)
        }
        for _ in 0..<24 { #expect(behind.at(behind.t + Self.tick).man.moment == nil) }
    }

    /// The breaths' starts in `seconds` at rest at the bench.
    static func breaths(everyday: Bool, still: Bool = false, seed: UInt64, seconds: Double = 60) -> [Double] {
        var r = nightRig(everyday: everyday, seed: seed)
        r.still = still
        var starts: [Double] = []
        var before = r.last!.man.moment
        let end = r.t + seconds
        while r.t < end {
            let now = r.at(r.t + tick).man.moment
            let first = MomentFrame(moment: .breathe, frame: 0)
            if now == first, before != first { starts.append(r.t) }
            before = now
        }
        return starts
    }

    @Test func breathesOnlyInEverydayMotion() {
        let a = Self.breaths(everyday: true, seed: 1)
        #expect(a.count >= 10, "\(a.count)")
        let gaps = zip(a.dropFirst(), a).map { $0 - $1 }
        #expect(gaps.allSatisfy { $0 >= 4 - 1e-6 && $0 <= 5 + Self.tick + 1e-6 }, "\(gaps)")
        #expect(Set(gaps.map { ($0 * 24).rounded() }).count > 1, "the gaps vary")
        #expect(Self.breaths(everyday: true, seed: 1) == a, "seeded")
        #expect(Self.breaths(everyday: true, seed: 2) != a)
        #expect(Self.breaths(everyday: false, seed: 1).isEmpty)
        #expect(Self.breaths(everyday: true, still: true, seed: 1).isEmpty)
    }

    // MARK: His gaze

    /// Before the run to a lantern above him he looks up for 0.3 s, standing where he is; on the run, ahead.
    @Test func looksAheadWalkingAndBeforeSettingOff() {
        let d = Self.doc(places: Self.places, paths: Self.paths, routine: Self.routine, alarmPlace: "top")
        var r = Self.nightRig(everyday: true, doc: d)
        let x = r.last!.man.x
        r.ask(.asking)
        let first = r.at(r.t + Self.tick)
        let start = r.t
        #expect(first.man.gaze == ManGaze(dx: 0, dy: -1))
        #expect(first.man.x == x && first.man.pose == .stand)
        let held = r.at(start + 0.25)
        #expect(held.man.gaze == ManGaze(dx: 0, dy: -1) && held.man.x == x && held.man.pose == .stand)
        let off = r.at(start + 0.3 + 2 * Self.tick)
        #expect(off.man.pose == .run)
        #expect(off.man.gaze == .ahead)
        let on = r.at(start + 2)
        #expect(on.man.pose == .run && on.man.gaze == .ahead)

        // Without everyday motion he sets off at once and the gaze holds still.
        var plain = Self.nightRig(everyday: false, doc: d)
        plain.ask(.asking)
        let now = plain.at(plain.t + 2 * Self.tick)
        #expect(now.man.pose == .run || now.man.pose == .turn)
        #expect(plain.at(plain.t + 2).man.gaze != .ahead)
    }

    /// He looks up at the swarm leaving his cap. The alarm that sends him off gives him nothing to look up at: the
    /// klump is under his cap and hops nowhere.
    @Test func looksAtTheSwarm() {
        var r = Self.nightRig()
        #expect(r.last!.man.gaze == ManGaze(dx: 0, dy: 0))
        r.signals.beckon = Self.beckon(600, at: r.t)
        r.signals.beckon!.cue = Self.swarm(r.t)
        let up = Self.untilTheLeadIsOut(&r)
        #expect(up.man.moment?.moment == .send && up.man.gaze == ManGaze(dx: 0, dy: -1))
        _ = r.at(r.t + Self.length(.send) + 0.1)
        #expect(r.last!.man.gaze == ManGaze(dx: 0, dy: 0))

        r.signals.beckon = nil
        r.ask(.asking)
        for _ in 0..<48 {
            let o = r.at(r.t + Self.tick)
            #expect(o.klump.hidden && o.klump.pose == .rest)
            #expect(o.man.gaze == ManGaze(dx: 0, dy: 0), "at \(r.t)")
        }
    }

    /// The glances' starts and lengths in 400 s at rest at the bench.
    static func sideGlances(everyday: Bool, seed: UInt64) -> [(start: Double, ticks: Int, dx: Int)] {
        var r = nightRig(everyday: everyday, seed: seed)
        var found: [(start: Double, ticks: Int, dx: Int)] = []
        var looking = false
        let end = r.t + 400
        while r.t < end {
            let gaze = r.at(r.t + tick).man.gaze
            let side = gaze.dy == 0 && gaze.dx != 0
            if side && !looking { found.append((r.t, 0, gaze.dx)) }
            if side { found[found.count - 1].ticks += 1 }
            looking = side
        }
        return found
    }

    @Test func glancesAtRestOnlyInEverydayMotion() {
        let a = Self.sideGlances(everyday: true, seed: 3)
        #expect((5...10).contains(a.count), "\(a.count)")
        #expect(a.allSatisfy { abs($0.ticks - 36) <= 1 }, "\(a.map(\.ticks))")
        let gaps = zip(a.dropFirst(), a).map { $0.start - $1.start }
        #expect(gaps.allSatisfy { $0 >= 20 && $0 <= 100 }, "\(gaps)")
        #expect(Set(a.map(\.dx)).count == 2, "both ways")
        #expect(Self.sideGlances(everyday: true, seed: 3).map(\.start) == a.map(\.start))
        #expect(Self.sideGlances(everyday: false, seed: 3).isEmpty)
    }

    /// What he does: down-ahead at his line.
    @Test func looksAtWhatHeDoes() {
        var r = Rig(Self.standard())
        let o = r.at(10)
        #expect(o.man.pose == .fish && o.man.gaze == ManGaze(dx: 1, dy: 1))
    }
}
