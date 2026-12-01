import Foundation
import Testing
@testable import CozyCore

/// A script that waits (`SceneScript.waits`) never cuts in on the script that has him, and starts where its event's
/// clock stands once he is free.
@Suite struct DirectorWaitsTests {
    typealias Rig = DirectorTests.Rig

    /// The schedule of the train, whose events start `greet`.
    static let train = SlotSchedule(kind: "train", salt: 1, slotSeconds: 900, chance: 1, seconds: 30, when: EventCondition())

    /// A doc whose routine plays only the track "day": to the pier at the start of the loop, where a key starts
    /// `keyed` when it names one; `scripts` are the theme's, and `train` the one schedule.
    static func doc(keyed: String? = nil, scripts: [String: SceneScript]) -> SceneDoc {
        DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths,
            routine: [RoutineEntry(name: "day", when: DirectorTests.cond("always"), track: "day")],
            alarmPlace: "lantern",
            tracks: ["day": Track(loop: 60, keys: [TrackKey(t: 0, place: "pier", pose: .fish, walk: true, script: keyed)])],
            scripts: scripts, schedules: [train])
    }

    /// The train's greeting, `seconds` long, which shows the flag from its first step.
    static func greet(seconds: Double, waits: Bool = true) -> SceneScript {
        SceneScript(steps: [ScriptStep(seconds: seconds, show: ["flag"])], schedules: ["train"], waits: waits)
    }

    /// A script of 8 s that shows the fish: started by the routine's key, or, with `schedules`, by their events.
    static func reel(schedules: [String] = []) -> SceneScript {
        SceneScript(steps: [ScriptStep(seconds: 8, show: ["fish"])], schedules: schedules)
    }

    /// One update a tick later, with each schedule's event active from its start for the schedule's seconds: the
    /// train's from `trainAt`, and any of `also`'s from theirs.
    static func tick(_ r: inout Rig, trainAt: Double, also: [(SlotSchedule, Double)] = []) -> DirectorOutput {
        let next = r.t + 1.0 / 24
        r.events = ([(train, trainAt)] + also).enumerated().compactMap { n, started in
            let (schedule, start) = started
            let age = next - start
            guard age >= 0, age < schedule.seconds else { return nil }
            return ActiveEvent(kind: schedule.kind, seed: n + 1, age: age, length: schedule.seconds)
        }
        return r.at(next)
    }

    @Test func aWaitingScheduledScriptLetsTheKeyedScriptFinish() throws {
        var r = Rig(Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "greet": Self.greet(seconds: 20)]))
        // The first update puts him at the pier; the key starts the reel on the next.
        _ = Self.tick(&r, trainAt: 3)
        var o = Self.tick(&r, trainAt: 3)
        #expect(o.script == "reel")
        while r.t < 7.9 {
            o = Self.tick(&r, trainAt: 3)
            #expect(o.script == "reel" && o.shown.contains("fish"), "the reel has him at \(r.t)")
        }
        while o.script == "reel" { o = Self.tick(&r, trainAt: 3) }
        #expect(o.script == "greet", "the greeting starts on the update the reel ends, at \(r.t)")
        let since = try #require(o.shownSince["flag"])
        #expect(abs(since - 3) < 1e-6, "it plays from the event's start: \(since)")
    }

    @Test func aWaitingScriptThatCanNoLongerFitIsNotPlayed() {
        var r = Rig(Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "greet": Self.greet(seconds: 4)]))
        while r.t < 30 {
            let o = Self.tick(&r, trainAt: 3)
            #expect(!o.shown.contains("flag"), "the greeting is past its end once he is free: \(r.t)")
        }
    }

    @Test func aWaitingScriptIsRememberedDuringAThemeScriptToo() throws {
        // A schedule of the theme's starts "load" at 1 s; the train's event begins at 3 s, while it has him.
        let quay = SlotSchedule(kind: "quay", salt: 2, slotSeconds: 900, chance: 1, seconds: 10, when: EventCondition())
        var d = Self.doc(scripts: ["load": Self.reel(schedules: ["quay"]), "greet": Self.greet(seconds: 20)])
        d.schedules.append(quay)
        var r = Rig(d)
        var o = Self.tick(&r, trainAt: 3, also: [(quay, 1)])
        func quayed(_ r: inout Rig) -> DirectorOutput { Self.tick(&r, trainAt: 3, also: [(quay, 1)]) }
        while r.t < 1.5 { o = quayed(&r) }
        #expect(o.script == "load", "the theme's script has him at \(r.t)")
        while o.script == "load" { o = quayed(&r) }
        #expect(o.script == "greet", "the greeting starts on the update the load ends, at \(r.t)")
        let since = try #require(o.shownSince["flag"])
        #expect(abs(since - 3) < 1e-6, "it plays from the event's start: \(since)")
    }

    @Test func aScriptWithoutWaitsStillCutsIn() {
        var r = Rig(
            Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "greet": Self.greet(seconds: 20, waits: false)]))
        var o = Self.tick(&r, trainAt: 3)
        while r.t < 3.1 { o = Self.tick(&r, trainAt: 3) }
        #expect(o.script == "greet", "the greeting cuts in on the reel")
        #expect(!o.shown.contains("fish"), "the reel's fish went back")
    }
}

extension DirectorWaitsTests {
    @Test func aWaitingScriptDoesNotOutliveItsEvent() {
        // A train that stands 6 s from 1 s, over before the reel (8 s) lets him go; the greeting is 20 s long.
        let short = SlotSchedule(kind: "train", salt: 1, slotSeconds: 900, chance: 1, seconds: 6, when: EventCondition())
        var r = Rig(Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "greet": Self.greet(seconds: 20)]))
        var o = Self.tick(&r, trainAt: 1e6, also: [(short, 1)])
        while r.t < 1 { o = Self.tick(&r, trainAt: 1e6, also: [(short, 1)]) }
        #expect(o.script == "reel", "the reel has him as the train comes in")
        while r.t < 30 {
            o = Self.tick(&r, trainAt: 1e6, also: [(short, 1)])
            #expect(!o.shown.contains("flag"), "the train left before he was free: \(r.t)")
        }
    }

    // MARK: The laid tenths

    /// The tenth's script that waits and carries one thing out: a walk of 6 s, the set-down that shows it (2 s), and
    /// a look at the pile (2 s).
    static let load = SceneScript(
        steps: [
            ScriptStep(seconds: 6, pose: .stand), ScriptStep(seconds: 2, pose: .light, show: ["set"]),
            ScriptStep(seconds: 2, pose: .look),
        ],
        starts: SceneScript.startsOnATenth, waits: true)

    static func loadDoc(keyed: String? = nil) -> SceneDoc {
        doc(keyed: keyed, scripts: ["load": load, "reel": reel()])
    }

    /// One update a tick later.
    static func next(_ r: inout Rig) -> DirectorOutput { r.at(r.t + 1.0 / 24) }

    /// The context at `tenths`, a new tenth seen `age` seconds before now when `age` is given.
    static func context(_ r: inout Rig, _ tenths: Int, tenthAge age: Double? = nil) {
        r.signals.contextTenths = tenths
        if let age { r.signals.lastTenthAt = DirectorTests.date(r.t - age) }
    }

    /// The times each trip began: the updates `load` took him on, or started over on (what it set down no longer
    /// shown by it), as the next trip does on the update the last one ends.
    static func tripStarts(_ outputs: [(t: Double, o: DirectorOutput)]) -> [Double] {
        var starts: [Double] = []
        var before: DirectorOutput?
        for (t, o) in outputs {
            let over = before?.shown.contains("set") == true && !o.shown.contains("set")
            if o.script == "load", before?.script != "load" || over { starts.append(t) }
            before = o
        }
        return starts
    }

    @Test func aContextHeHasNotSeenRiseIsLaidAtOnce() {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 6)
        var o = Self.next(&r)
        #expect(o.laid == 6 && o.script == nil, "what the context held when he first saw it is laid")
        while r.t < 5 { o = Self.next(&r) }
        Self.context(&r, 8, tenthAge: 120)
        while r.t < 30 {
            o = Self.next(&r)
            #expect(o.laid == 8, "a rise with no fresh tenth is laid at once: \(o.laid) at \(r.t)")
            #expect(o.script != "load", "and carried by no trip: \(r.t)")
        }
    }

    @Test func aFreshTenthIsLaidAsHeSetsItDown() throws {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 3)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 4, tenthAge: 0)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 25 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        let start = try #require(Self.tripStarts(seen).first)
        #expect(start < 10.1, "the trip starts on the fresh tenth: \(start)")
        let setDown = try #require(seen.first { $0.o.laid == 4 }?.t)
        #expect(abs(setDown - (start + 6)) < 1.0 / 24 + 1e-6, "laid as step 1 begins: \(setDown), trip from \(start)")
        for (t, o) in seen where t < setDown { #expect(o.laid == 3, "not before he sets it down: \(t)") }
        for (t, o) in seen where t >= setDown { #expect(o.laid == 4, "and from then on: \(t)") }
    }

    @Test func aJumpOfSeveralTenthsIsOneTrip() throws {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 0)
        while r.t < 5 { _ = Self.next(&r) }
        Self.context(&r, 7, tenthAge: 0)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 60 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        #expect(seen.first?.o.laid == 6, "all but the newest is laid at once: \(String(describing: seen.first?.o.laid))")
        let starts = Self.tripStarts(seen)
        #expect(starts.count == 1, "one trip: \(starts)")
        let setDown = try #require(seen.first { $0.o.laid == 7 }?.t)
        #expect(abs(setDown - (starts[0] + 6)) < 1.0 / 24 + 1e-6, "the newest laid as he sets it down: \(setDown)")
    }

    @Test func twoTenthsCloseTogetherAreTwoTrips() throws {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 3)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 4, tenthAge: 0)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 14 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        Self.context(&r, 5, tenthAge: 0)
        while r.t < 50 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        let starts = Self.tripStarts(seen)
        #expect(starts.count == 2, "a trip for each tenth: \(starts)")
        let first = try #require(starts.first), second = try #require(starts.last)
        for (t, o) in seen where t >= first && t < first + 10 - 1e-6 {
            #expect(o.script == "load", "the first trip runs unrestarted: \(t)")
        }
        #expect(second >= first + 10, "the second trip starts after the first: \(second)")
        let four = try #require(seen.first { $0.o.laid == 4 }?.t)
        #expect(abs(four - (first + 6)) < 1.0 / 24 + 1e-6, "the fourth laid as the first trip sets it down: \(four)")
        let five = try #require(seen.first { $0.o.laid == 5 }?.t)
        #expect(abs(five - (second + 6)) < 1.0 / 24 + 1e-6, "the fifth as the second does: \(five)")
    }

    @Test func aTripWaitsForTheScriptThatHasHimAndHoldsItsThingBack() {
        var r = Rig(Self.loadDoc(keyed: "reel"))
        Self.context(&r, 3)
        var o = Self.next(&r)
        while r.t < 2 { o = Self.next(&r) }
        #expect(o.script == "reel")
        Self.context(&r, 4, tenthAge: 0)
        while r.t < 7.9 {
            o = Self.next(&r)
            #expect(o.script == "reel", "the reel keeps him: \(r.t)")
            #expect(o.withheld.contains("set"), "the thing is held back while the trip is owed: \(r.t)")
            #expect(o.laid == 3, "nothing is laid before the trip: \(r.t)")
        }
        while r.t < 9 && o.script != "load" { o = Self.next(&r) }
        #expect(o.script == "load", "the trip follows the reel: \(r.t)")
    }

    @Test func aTripNoLongerNeededEnds() {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 3)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 4, tenthAge: 0)
        var o = Self.next(&r)
        while r.t < 13 { o = Self.next(&r) }
        #expect(o.script == "load")
        // The tab changes to an agent with fewer tenths.
        Self.context(&r, 2)
        o = Self.next(&r)
        #expect(o.script != "load", "the trip ends on the update the context falls")
        #expect(o.laid == 2)
        while r.t < 40 {
            o = Self.next(&r)
            #expect(o.script != "load" && !o.withheld.contains("set"), "no trip is owed: \(r.t)")
        }
    }

    @Test func anAlarmAfterTheSetDownKeepsTheThing() {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 3)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 4, tenthAge: 0)
        var o = Self.next(&r)
        while r.t < 17 { o = Self.next(&r) }
        #expect(o.laid == 4 && o.shown.contains("set"), "set down by 7 s into the trip")
        r.ask(.asking)
        while r.t < 25 {
            o = Self.next(&r)
            #expect(o.laid == 4, "the alarm leaves it on the deck: \(r.t)")
        }
        r.ask(.none)
        while r.t < 60 {
            o = Self.next(&r)
            #expect(o.laid == 4 && o.script != "load" && !o.withheld.contains("set"), "no trip owed after: \(r.t)")
        }
    }
}

extension DirectorWaitsTests {
    @Test func anAlarmBeforeTheSetDownLeavesTheTripOwed() throws {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 3)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 4, tenthAge: 0)
        var o = Self.next(&r)
        while r.t < 13 { o = Self.next(&r) }
        #expect(o.script == "load" && o.laid == 3, "3 s into the trip, before its set-down")
        r.ask(.asking)
        while r.t < 25 {
            o = Self.next(&r)
            #expect(o.script != "load", "the alarm ends the trip: \(r.t)")
            #expect(o.laid == 3, "nothing is laid by a trip the alarm ended: \(r.t)")
            #expect(o.withheld.contains("set"), "its thing is held back while it is owed: \(r.t)")
        }
        r.ask(.none)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 80 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        let again = try #require(Self.tripStarts(seen).first, "a new trip after the alarm")
        let setDown = try #require(seen.first { $0.o.laid == 4 }?.t)
        #expect(abs(setDown - (again + 6)) < 1.0 / 24 + 1e-6, "it runs from step 0: set down \(setDown), from \(again)")
    }

    /// A judged bug (Sea Railway, two-tenths-close): with a second trip owed he walked back to his rod after the first,
    /// took it up and walked back for the second. A trip that carries him to the bench starts the next on the update
    /// it ends, from the bench, and he never stands at his routine's key (the pier, fishing) between them.
    @Test func aSecondTripStartsWhereTheFirstLeftHim() throws {
        let away = SceneScript(
            steps: [
                ScriptStep(seconds: 6, place: "bench", pose: .stand),
                ScriptStep(seconds: 2, pose: .light, show: ["set"]), ScriptStep(seconds: 2, pose: .look),
            ],
            starts: SceneScript.startsOnATenth, waits: true)
        var r = Rig(Self.doc(scripts: ["load": away]))
        Self.context(&r, 3)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 4, tenthAge: 0)
        _ = Self.next(&r)
        Self.context(&r, 5, tenthAge: 0)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 60 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        let starts = Self.tripStarts(seen)
        #expect(starts.count == 2, "a trip for each tenth: \(starts)")
        #expect(seen.contains { $0.o.laid == 5 }, "the second sets the fifth down")
        let first = try #require(starts.first), second = try #require(starts.last)
        for (t, o) in seen where t >= first && t < second {
            #expect(o.script == "load", "no update between the trips is without one: \(t)")
            #expect(o.man.pose != .fish, "he does not go back to the routine's key between: \(t)")
        }
    }

    // MARK: The grill

    /// A grill of a look of 1 s and then 30 s at the coals, which shows them.
    static let grill = SceneScript(steps: [
        ScriptStep(seconds: 1, pose: .stand), ScriptStep(seconds: 30, pose: .grill, show: ["coal"]),
    ])

    /// One update a tick later, with a compaction on from `since` and over at `until`.
    static func compacted(_ r: inout Rig, from since: Double, to until: Double) -> DirectorOutput {
        let next = r.t + 1.0 / 24
        r.signals.compactingSince = next >= since ? DirectorTests.date(since) : nil
        r.signals.compactedAt = next >= until ? DirectorTests.date(until) : nil
        return r.at(next)
    }

    @Test func grillWaitsForTheScriptThatHasHim() throws {
        var r = Rig(Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "grill": Self.grill]))
        _ = Self.compacted(&r, from: 2, to: 60)
        var o = Self.compacted(&r, from: 2, to: 60)
        while r.t < 7.9 {
            o = Self.compacted(&r, from: 2, to: 60)
            #expect(o.script == "reel", "the reel keeps him through the compaction's start: \(r.t)")
        }
        while o.script == "reel" { o = Self.compacted(&r, from: 2, to: 60) }
        #expect(o.script == "grill", "the grill starts on the update the reel ends, at \(r.t)")
        let start = r.t
        while r.t < start + 2 { o = Self.compacted(&r, from: 2, to: 60) }
        let since = try #require(o.shownSince["coal"])
        #expect(abs(since - (start + 1)) < 1e-6, "it plays from its first step: coals from \(since), grill from \(start)")
    }

    @Test func aShortCompactionDuringAScriptStillGetsItsGrill() {
        var r = Rig(Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "grill": Self.grill]))
        _ = Self.compacted(&r, from: 2, to: 4)
        var o = Self.compacted(&r, from: 2, to: 4)
        while r.t < 7.9 {
            o = Self.compacted(&r, from: 2, to: 4)
            #expect(o.script == "reel", "the reel keeps him: \(r.t)")
        }
        while o.script == "reel" { o = Self.compacted(&r, from: 2, to: 4) }
        #expect(o.script == "grill", "the grill owed starts on the update the reel ends, at \(r.t)")
        let start = r.t
        var coals = false
        while r.t < start + 31 - 0.1 {
            o = Self.compacted(&r, from: 2, to: 4)
            #expect(o.script == "grill", "it runs all its steps: \(r.t)")
            if o.shown.contains("coal") { coals = true }
        }
        #expect(coals, "its coals were shown")
        while r.t < start + 31 + 0.1 { o = Self.compacted(&r, from: 2, to: 4) }
        #expect(o.script != "grill", "and is let go when they have gone: \(r.t)")
    }

    @Test func aCatchDoesNotStartOverAheadOfTheGrillItOwes() throws {
        var r = Rig(Self.doc(scripts: ["catch": Self.reel(), "grill": Self.grill]))
        while r.t < 1 { _ = Self.compacted(&r, from: 2, to: 60) }
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        var o = Self.compacted(&r, from: 2, to: 60)
        #expect(o.script == "catch")
        let caught = try #require(o.shownSince["fish"])
        while r.t < 5 { o = Self.compacted(&r, from: 2, to: 60) }
        // A tenth during the catch, after the compaction began.
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        while o.script == "catch" {
            #expect(o.shownSince["fish"] == caught, "the catch is not started over: \(r.t)")
            o = Self.compacted(&r, from: 2, to: 60)
        }
        #expect(abs(r.t - (caught + 8)) < 1.0 / 24 + 1e-6, "it runs out once: \(r.t)")
        #expect(o.script == "grill", "and the grill follows it: \(r.t)")
    }

    @Test func aShortCompactionLetsTheGrillRunItsSteps() {
        let long = SceneScript(steps: [
            ScriptStep(seconds: 8, pose: .stand), ScriptStep(seconds: 8, pose: .grill),
            ScriptStep(seconds: 14, pose: .look, show: ["train"]), ScriptStep(seconds: 10, pose: .stand, hide: ["train"]),
        ])
        var r = Rig(Self.doc(scripts: ["grill": long]))
        var o = Self.compacted(&r, from: 0, to: 10)
        var trainSeen = false
        while r.t < 39.9 {
            o = Self.compacted(&r, from: 0, to: 10)
            #expect(o.script == "grill", "the grill has him through its steps: \(r.t)")
            if abs(r.t - 20) < 1.0 / 48 {
                trainSeen = true
                #expect(o.shown.contains("train"), "its train stands at 20 s")
            }
        }
        #expect(trainSeen, "an update came at 20 s")
        while r.t < 40.1 { o = Self.compacted(&r, from: 0, to: 10) }
        #expect(o.script != "grill", "let go once its steps have gone: \(r.t)")
    }

    @Test func aGrillStepTheAlarmKeptWaitingPlaysAfterTheAlarm() throws {
        // The grill at the bench, 200 pt from his pier: lighting, then the fire.
        let atBench = SceneScript(steps: [
            ScriptStep(seconds: 2, place: "bench", pose: .light, show: ["stones"]),
            ScriptStep(seconds: 8, place: "bench", pose: .grill, show: ["fire"]),
        ])
        var r = Rig(Self.doc(scripts: ["grill": atBench]))
        while r.t < 5 { _ = Self.next(&r) }
        // The compaction from 5 to 15; the alarm has him from 5.5 to 30, before he is at the bench, so the
        // compaction and its embers are over while the grill's first step waits for him.
        var o = Self.compacted(&r, from: 5, to: 15)
        while r.t < 5.5 { o = Self.compacted(&r, from: 5, to: 15) }
        r.ask(.asking)
        while r.t < 30 {
            o = Self.compacted(&r, from: 5, to: 15)
            #expect(!o.shown.contains("stones"), "nothing of the grill plays at the lantern: \(r.t)")
        }
        r.ask(.none)
        var stones: Double?, fire: Double?
        // From the lantern to the bench is a walk of some fifty seconds.
        while r.t < 120, o.script == "grill" || fire == nil {
            o = Self.compacted(&r, from: 5, to: 15)
            if o.shown.contains("stones"), stones == nil { stones = r.t }
            if o.shown.contains("fire"), fire == nil { fire = r.t }
        }
        let lit = try #require(stones, "the grill's first step plays once he is at the bench after the alarm")
        let burning = try #require(fire, "and its second after it")
        #expect(abs(burning - (lit + 2)) < 1.0 / 24 + 1e-6, "each step its own seconds: \(lit), \(burning)")
        #expect(o.script != "grill" && r.t - burning >= 8 - 1e-6, "let go once its last step has gone: \(r.t)")
    }

    @Test func whatIsLaidStaysForTheTrainThatTakesIt() throws {
        var r = Rig(Self.doc(scripts: ["load": Self.load, "grill": Self.grill]))
        Self.context(&r, 4)
        while r.t < 10 { _ = Self.compacted(&r, from: 17, to: 19) }
        Self.context(&r, 5, tenthAge: 0)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 70 {
            // The compaction leaves the context empty.
            if r.t >= 19 { Self.context(&r, 0) }
            seen.append((r.t + 1.0 / 24, Self.compacted(&r, from: 17, to: 19)))
        }
        let laid = try #require(seen.first { $0.o.laid == 5 }?.t)
        #expect(laid < 17, "the trip set its thing down before the compaction: \(laid)")
        for (t, o) in seen where t >= 17 && t < 20 { #expect(o.script == "load", "the trip keeps him: \(t)") }
        let grill = try #require(seen.first { $0.o.script == "grill" }?.t)
        let over = try #require(seen.first { $0.t > grill && $0.o.script != "grill" }?.t)
        for (t, o) in seen where t >= laid && t < over {
            #expect(o.laid == 5, "what is laid stays until the grill has ended: \(t)")
        }
        for (t, o) in seen where t >= over { #expect(o.laid == 0, "and falls with the context after: \(t)") }
    }
}

extension DirectorWaitsTests {
    // MARK: What plays out

    /// The reel of 15 s that the routine's key starts: the gull flies off (`gullFly` shown, `gull` on the post hidden)
    /// and the fish comes up on its first 5 s; 5 s on, the gull comes back to the post. The gull's two items play out,
    /// the fish in his hands does not.
    static let gullReel = SceneScript(steps: [
        ScriptStep(seconds: 5, pose: .fish, show: ["gullFly", "fish"], hide: ["gull"]),
        ScriptStep(seconds: 5, pose: .fish),
        ScriptStep(seconds: 5, pose: .fish, show: ["gull"], hide: ["gullFly"]),
    ])

    static func gullDoc(also: [String: SceneScript] = [:]) -> SceneDoc {
        var d = doc(keyed: "reel", scripts: ["reel": gullReel].merging(also) { a, _ in a })
        d.layers = [
            LayerDoc(name: "things", kind: .sprites, cadence: 1, items: [
                LayerItem(id: "gullFly", sprite: "gullFly", at: "pier", hidden: true, playsOut: true),
                LayerItem(id: "gull", sprite: "gull", at: "pier", playsOut: true),
                LayerItem(id: "fish", sprite: "fish", at: "pier", hidden: true),
            ])
        ]
        return d
    }

    @Test func aMarkedThingPlaysOutTheScriptAfterTheAlarm() throws {
        var r = Rig(Self.gullDoc())
        var o = Self.next(&r)
        while r.t < 2.9 { o = Self.next(&r) }
        #expect(o.script == "reel" && o.shown.contains("fish"), "the reel has him before the alarm")
        let flown = try #require(o.shownSince["gullFly"])
        r.ask(.asking)
        while r.t < 3.05 { o = Self.next(&r) }
        #expect(o.script == nil, "the alarm let the reel go")
        #expect(!o.shown.contains("fish"), "what he held goes back at once")
        #expect(o.shown.contains("gullFly"), "the gull flies on")
        #expect(o.shownSince["gullFly"] == flown, "from where its flight was: \(String(describing: o.shownSince["gullFly"]))")
        #expect(o.hiddenItems.contains("gull"), "and is not back on its post")
        while r.t < 12 { o = Self.next(&r) }
        #expect(!o.shown.contains("gullFly"), "its flight is over at the step that ends it")
        #expect(!o.hiddenItems.contains("gull"), "and it is back on its post")
        while r.t < 16 { o = Self.next(&r) }
        let reels = Set(["gullFly", "gull", "fish"])
        #expect(o.shown.isDisjoint(with: reels) && o.hiddenItems.isDisjoint(with: reels), "nothing of the reel's at 16 s")
    }

    /// A catch the alarm defers is played again in full once the alarm is over, so it does not also play out under
    /// the alarm: its marked gull would fly off twice.
    @Test func aDeferredCatchDoesNotAlsoPlayOut() {
        var d = Self.gullDoc()
        d.scripts = ["catch": Self.gullReel]
        d.tracks["day"]?.keys[0].script = nil
        var r = Rig(d)
        var o = Self.next(&r)
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        while r.t < 3 { o = Self.next(&r) }
        #expect(o.script == "catch" && o.shown.contains("gullFly"), "the catch has him before the alarm")
        r.ask(.asking)
        while r.t < 6 {
            o = Self.next(&r)
            #expect(!o.shown.contains("gullFly") && !o.hiddenItems.contains("gull"), "the deferred catch plays out at \(r.t)")
        }
    }

    @Test func aNewScriptWinsOverWhatPlaysOut() {
        let perch = SceneScript(steps: [ScriptStep(seconds: 10, show: ["gull"])], schedules: ["train"])
        var r = Rig(Self.gullDoc(also: ["perch": perch]))
        var o = Self.tick(&r, trainAt: 5)
        while r.t < 3 { o = Self.tick(&r, trainAt: 5) }
        r.ask(.asking)
        while r.t < 4 { o = Self.tick(&r, trainAt: 5) }
        #expect(o.hiddenItems.contains("gull"), "the gull plays out its flight under the alarm")
        r.ask(.none)
        while r.t < 5.1 { o = Self.tick(&r, trainAt: 5) }
        #expect(o.script == "perch", "the train's script has him")
        #expect(o.shown.contains("gull") && !o.hiddenItems.contains("gull"), "and its gull is on the post")
    }

    @Test func whatPlaysOutMovesWithAResize() throws {
        // The same reel, let go by the alarm in one scene and running on in the other; the window grows at 6 s.
        var played = Rig(Self.gullDoc()), running = Rig(Self.gullDoc())
        while played.t < 3 { _ = Self.next(&played) }
        played.ask(.asking)
        while played.t < 6 { _ = Self.next(&played) }
        while running.t < 6 { _ = Self.next(&running) }
        let before = try #require(played.last?.shownAt["gullFly"])
        let d = Self.gullDoc()
        played.director.resize(DirectorTests.taller(d))
        running.director.resize(DirectorTests.taller(d))
        played.last = nil
        running.last = nil
        let after = try #require(Self.next(&played).shownAt["gullFly"])
        let moved = try #require(Self.next(&running).shownAt["gullFly"])
        #expect(after != before, "the window moved the pier: \(before) to \(after)")
        #expect(after == moved, "as it moves a running script's: \(after), \(moved)")
    }
}

extension DirectorWaitsTests {
    // MARK: The final review's fixes

    /// The train's grill takes what was laid out, so every tenth the context has after it is carried out again, one
    /// trip each: nothing stands on the empty deck without him setting it down [code review, round 1].
    @Test func afterTheGrillEveryTenthIsCarriedOut() throws {
        var r = Rig(Self.doc(scripts: ["load": Self.load, "grill": Self.grill]))
        Self.context(&r, 4)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 120 {
            // The compaction leaves two tenths.
            if r.t >= 19 { Self.context(&r, 2) }
            seen.append((r.t + 1.0 / 24, Self.compacted(&r, from: 17, to: 19)))
        }
        let grill = try #require(seen.first { $0.o.script == "grill" }?.t)
        let over = try #require(seen.first { $0.t > grill && $0.o.script != "grill" }?.t)
        #expect(seen.first { $0.t >= over }?.o.laid == 0, "nothing stands once the train has taken it")
        var before = 0
        for (t, o) in seen where t >= over {
            #expect(o.laid <= before + 1, "one thing at a time, at \(t): \(before) → \(o.laid)")
            before = o.laid
        }
        #expect(before == 2, "both tenths carried out: \(before)")
        #expect(Self.tripStarts(seen.filter { $0.t >= over }).count == 2, "in two trips")
    }

    /// A grill seen only in its embers (the scene starting just after a compaction) took nothing: what is laid stays
    /// laid when it is let go, and is not carried out again [code review, round 2].
    @Test func aGrillSeenOnlyInItsEmbersLeavesWhatIsLaid() {
        var r = Rig(Self.doc(scripts: ["load": Self.load, "grill": Self.grill]))
        Self.context(&r, 3)
        r.signals.compactingSince = DirectorTests.date(-60)
        r.signals.compactedAt = DirectorTests.date(-1)
        var o = Self.next(&r)
        #expect(o.script == "grill" && o.laid == 3, "the embers' grill, with the context laid")
        while r.t < 30 {
            o = Self.next(&r)
            #expect(o.laid == 3, "what is laid stays at \(r.t)")
            #expect(o.script != "load", "and no trip carries it again at \(r.t)")
        }
    }

    /// A jump of the context while a trip carries a thing lays nothing out under him: the thing in his arms never
    /// stands on the deck before he sets it down, and every new tenth is a trip of its own [code review, round 1].
    @Test func aJumpDuringATripIsCarriedThingByThing() throws {
        var r = Rig(Self.loadDoc())
        Self.context(&r, 2)
        while r.t < 10 { _ = Self.next(&r) }
        Self.context(&r, 3, tenthAge: 0)
        var seen: [(t: Double, o: DirectorOutput)] = []
        while r.t < 12 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        Self.context(&r, 6, tenthAge: 0)
        while r.t < 80 { seen.append((r.t + 1.0 / 24, Self.next(&r))) }
        let first = try #require(Self.tripStarts(seen).first)
        for (t, o) in seen where t < first + 6 - 1e-6 { #expect(o.laid == 2, "nothing laid before his set-down: \(t)") }
        var before = 2
        for (t, o) in seen {
            #expect(o.laid <= before + 1, "one thing at a time, at \(t): \(before) → \(o.laid)")
            before = o.laid
        }
        #expect(before == 6 && Self.tripStarts(seen).count == 4, "four trips to six: \(before), \(Self.tripStarts(seen))")
    }

    /// An activity's event waited for is passed by if he has gone to sleep by the time he is free, as one first seen
    /// then is [code review, round 1].
    @Test func aWaitedActivityIsPassedByInHisSleep() {
        var train = Self.train
        train.activity = true
        var d = Self.doc(keyed: "reel", scripts: ["reel": Self.reel(), "greet": Self.greet(seconds: 20)])
        d.schedules = [train]
        var r = Rig(d)
        var o = Self.tick(&r, trainAt: 3)
        while r.t < 6 { o = Self.tick(&r, trainAt: 3) }
        r.asleep = true
        while r.t < 25 {
            o = Self.tick(&r, trainAt: 3)
            #expect(!o.shown.contains("flag"), "the waited activity started in his sleep at \(r.t)")
        }
    }
}
