import Foundation
import Testing
@testable import CozyCore

/// A script step that carries one of the theme's things (`ScriptStep.carry`, `SceneDoc.carried`): he walks, turns and
/// stands with it in `hold` or `lead`, and the engine lays it at his hand (`DirectorOutput.carried`).
@Suite struct DirectorCarryTests {
    typealias Rig = DirectorTests.Rig

    /// A box in his arms, and a bicycle he leads.
    static let things: [String: CarriedThing] = [
        "box": CarriedThing(plate: "box", held: .arms, grip: [9, 8]),
        "bike": CarriedThing(plate: "bike", held: .led, grip: [12, 2]),
    ]

    /// The standard doc (bench – pier – lantern, a door from the lantern up to the top) with `catch` as the tenth's
    /// script and the theme's things.
    static func doc(_ steps: [ScriptStep], things: [String: CarriedThing] = things) -> SceneDoc {
        var d = DirectorTests.standard(scripts: ["catch": SceneScript(steps: steps)])
        d.carried = things
        return d
    }

    /// A rig at the pier at 10 s, with a tenth seen then that starts the catch.
    static func started(_ d: SceneDoc) -> Rig {
        var r = Rig(d)
        _ = r.at(10)
        r.signals.lastTenthAt = DirectorTests.date(10)
        return r
    }

    /// Every update a tick apart until `end`, or until `stop` holds.
    static func run(_ r: inout Rig, to end: Double, until stop: (DirectorOutput) -> Bool = { _ in false })
        -> [DirectorOutput]
    {
        var out: [DirectorOutput] = []
        while r.t < end {
            let o = r.at(r.t + 1.0 / 24)
            out.append(o)
            if stop(o) { break }
        }
        return out
    }

    /// The updates on which he moved on his way, not the one he arrived on.
    static func moving(_ outputs: [DirectorOutput]) -> [DirectorOutput] {
        zip(outputs.dropFirst(), outputs).compactMap { o, before in
            o.man.place == nil && (o.man.x != before.man.x || o.man.feetRow != before.man.feetRow) ? o : nil
        }
    }

    @Test func aStepThatCarriesAThingHasHimWalkWithIt() throws {
        var r = Self.started(Self.doc([
            ScriptStep(seconds: 2, place: "bench", carry: .things(["box"])), ScriptStep(seconds: 2, place: "pier"),
        ]))
        let there = Self.run(&r, to: 40) { $0.man.place == "bench" }
        let walked = Self.moving(there)
        #expect(walked.count > 24, "he walked \(walked.count) ticks")
        for o in walked {
            #expect(o.man.pose == .hold && o.man.frame < ManHold.stand, "\(o.man.pose) \(o.man.frame) on his way")
            #expect(o.carried == CarriedDraw(id: "box", held: .arms), "\(String(describing: o.carried)) on his way")
        }
        let standing = r.at(r.t + 1)
        #expect(standing.man.pose == .hold && standing.man.frame == ManHold.stand, "\(standing.man.pose) \(standing.man.frame)")
        #expect(standing.carried?.id == "box")
        let back = Self.moving(Self.run(&r, to: r.t + 40) { $0.man.place == "pier" })
        #expect(back.count > 24, "he walked back \(back.count) ticks")
        for o in back {
            #expect(o.man.pose == .walk && o.carried == nil, "\(o.man.pose) \(String(describing: o.carried)) on his way back")
        }
    }

    @Test func theThingIsChosenWhenTheStepBegins() {
        var r = Rig(Self.doc(
            [ScriptStep(seconds: 6, place: "bench", carry: .things(["a", "b"]))],
            things: [
                "a": CarriedThing(plate: "a", held: .arms, grip: [0, 0], when: StateCondition(all: ["laid:3"])),
                "b": CarriedThing(plate: "b", held: .led, grip: [0, 0], when: StateCondition(all: ["laid:4"])),
            ]))
        r.signals.contextTenths = 4
        _ = r.at(10)
        r.signals.lastTenthAt = DirectorTests.date(10)
        let early = Self.run(&r, to: 13)
        #expect(early.last?.carried?.id == "b", "laid 4 as the step begins: \(String(describing: early.last?.carried))")
        r.signals.contextTenths = 3
        for o in Self.moving(Self.run(&r, to: 40) { $0.man.place == "bench" }) {
            #expect(o.carried?.id == "b" && o.man.pose == .lead, "\(String(describing: o.carried)) once laid is 3")
        }
    }

    /// A step that names the place `carried` walks to the set-down place of the thing the run carries, the one chosen
    /// as the step that carries began, and keeps it for the run though another thing's `when` holds by then.
    @Test func aStepGoesToWhereTheCarriedThingIsSetDown() throws {
        var r = Rig(Self.doc(
            [
                ScriptStep(seconds: 2, place: "lantern", carry: .things(["a", "b"])),
                ScriptStep(seconds: 4, place: ScriptStep.carriedPlace, pose: .light),
            ],
            things: [
                "a": CarriedThing(plate: "a", held: .arms, grip: [0, 0], when: StateCondition(all: ["laid:3"]), setDown: "top"),
                "b": CarriedThing(plate: "b", held: .arms, grip: [0, 0], when: StateCondition(all: ["laid:4"]), setDown: "bench"),
            ]))
        r.signals.contextTenths = 4
        _ = r.at(10)
        r.signals.lastTenthAt = DirectorTests.date(10)
        let carrying = Self.run(&r, to: 40) { $0.man.place == "lantern" }
        #expect(carrying.last?.carried?.id == "b", "laid 4 as the carrying step begins: \(String(describing: carrying.last?.carried))")
        r.signals.contextTenths = 3
        let after = Self.run(&r, to: 120) { $0.man.place == "bench" && $0.man.pose == .light }
        let last = try #require(after.last)
        #expect(last.man.place == "bench" && last.man.pose == .light, "he set it down at \(String(describing: last.man.place)) in \(last.man.pose)")
        #expect(!after.contains { $0.man.place == "top" }, "he went to the other thing's place")
    }

    /// The run's thing, whose set-down place a step that names `carried` goes to, is the first carrying step's though
    /// the scene stood still past it: an update that finds a later carrying step in charge does not choose by that one.
    @Test func afterAPauseTheRunsThingIsStillItsFirstCarryingSteps() throws {
        var r = Self.started(Self.doc(
            [
                ScriptStep(seconds: 1), ScriptStep(seconds: 1, carry: .things(["box"])),
                ScriptStep(seconds: 1, carry: .things(["bike"])),
                ScriptStep(seconds: 60, place: ScriptStep.carriedPlace, pose: .light),
            ],
            things: [
                "box": CarriedThing(plate: "box", held: .arms, grip: [9, 8], setDown: "bench"),
                "bike": CarriedThing(plate: "bike", held: .led, grip: [12, 2], setDown: "lantern"),
            ]))
        let start = r.at(r.t + 1.0 / 24)
        #expect(start.script == "catch", "the script did not start: \(String(describing: start.script))")
        // The next update 30 s on, with no tick between, as after the scene stood still.
        r.t += 30
        r.last = r.director.update(world: DirectorTests.world(r.t), signals: r.signals, at: r.t)
        let there = Self.run(&r, to: r.t + 60) { $0.man.place == "bench" || $0.man.place == "lantern" }
        let last = try #require(there.last)
        #expect(last.man.place == "bench", "he went to \(String(describing: last.man.place)), not box's set-down place")
    }

    @Test func heComesOutOfTheDoorWithIt() throws {
        var r = Self.started(Self.doc([ScriptStep(seconds: 4, place: "top", carry: .things(["box"]))]))
        let outputs = Self.run(&r, to: 60) { $0.man.place == "top" }
        let inside = try #require(outputs.firstIndex { $0.man.inside }, "he never went through the door")
        #expect(Self.moving(Array(outputs[..<inside])).count > 24, "he walked to the door")
        for o in outputs[..<inside] {
            #expect(o.carried == nil, "\(String(describing: o.carried)) before the door, at \(o.man.x)")
        }
        let out = try #require(outputs[inside...].first { !$0.man.hidden }, "he never came out")
        #expect(out.carried?.id == "box" && out.man.pose == .hold, "\(out.man.pose) \(String(describing: out.carried))")
        let standing = r.at(r.t + 1)
        #expect(standing.carried?.id == "box" && standing.man.pose == .hold)
    }

    @Test func aStepsOwnPoseLaysItDown() throws {
        var r = Self.started(Self.doc([ScriptStep(seconds: 4, place: "bench", pose: .light, carry: .things(["box"]))]))
        let walked = Self.moving(Self.run(&r, to: 40) { $0.man.place == "bench" })
        #expect(!walked.isEmpty && walked.allSatisfy { $0.man.pose == .hold && $0.carried?.id == "box" })
        let lighting = r.at(r.t + 1)
        #expect(lighting.man.pose == .light && lighting.carried == nil, "\(lighting.man.pose) \(String(describing: lighting.carried))")
    }

    @Test func aCarriedThingIsOnlyWithHisCarryingPose() {
        var r = Self.started(Self.doc([
            ScriptStep(seconds: 2, place: "bench", carry: .things(["bike"])), ScriptStep(seconds: 2, place: "top", carry: .things(["box"])),
            ScriptStep(seconds: 3, place: "top", pose: .light, carry: .things(["box"])),
        ]))
        var seen = 0, lit = false
        while r.t < 150 {
            // A saver's still updates now and then, mid-walk too.
            r.still = Int(r.t * 24) % 50 < 6
            let o = r.at(r.t + 1.0 / 24)
            if o.carried != nil { seen += 1 }
            if o.man.pose == .light { lit = true }
            if ![ManPose.hold, .lead].contains(o.man.pose) || o.man.hidden {
                #expect(o.carried == nil, "\(String(describing: o.carried)) in \(o.man.pose) at \(r.t)")
            } else if let c = o.carried {
                #expect(c.held.pose == o.man.pose, "\(c.held) in \(o.man.pose) at \(r.t)")
            }
        }
        #expect(seen > 24, "he carried for \(seen) ticks")
        #expect(lit, "he never stood in the last step's own pose")
    }
}

/// Only the alarm takes him from a thing of the theme's in his hands: a tenth's script and a schedule's that would cut
/// in on the routine key's script that has him carrying wait until he is free: only the alarm takes him from what he carries.
extension DirectorCarryTests {
    /// The routine key's script: a look at the pier with empty hands (1 s), the box carried to the bench (6 s), and
    /// the set-down that shows `set` (1 s).
    static let fetch = SceneScript(steps: [
        ScriptStep(seconds: 1, place: "pier", pose: .look),
        ScriptStep(seconds: 6, place: "bench", carry: .things(["box"])),
        ScriptStep(seconds: 1, pose: .light, show: ["set"]),
    ])
    /// The tenth's script, which does not wait.
    static let catchScript = SceneScript(steps: [ScriptStep(seconds: 3, show: ["fish"])])

    /// A rig whose routine key starts `fetch`, with the theme's things and `scripts` besides.
    static func fetchRig(_ scripts: [String: SceneScript]) -> Rig {
        var d = DirectorWaitsTests.doc(keyed: "fetch", scripts: scripts.merging(["fetch": fetch]) { a, _ in a })
        d.carried = things
        return Rig(d)
    }

    @Test func aTenthWaitsWhileHeCarries() throws {
        var r = Self.fetchRig(["catch": Self.catchScript])
        let before = Self.run(&r, to: 30) { $0.carried?.id == "box" }
        #expect(before.last?.carried?.id == "box", "he never carried the box")
        _ = Self.run(&r, to: r.t + 2)
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        let carrying = Self.run(&r, to: r.t + 40) { $0.shown.contains("set") }
        #expect(carrying.last?.shown.contains("set") == true, "he never set it down")
        let taken = carrying.first { $0.script != "fetch" }
        #expect(taken == nil, "\(String(describing: taken?.script)) took him from the box")
        let after = Self.run(&r, to: r.t + 40) { $0.script == "catch" && $0.shown.contains("fish") }
        #expect(after.last?.script == "catch", "the catch never played after the set-down")
    }

    @Test func aSchedulesScriptWaitsWhileHeCarries() throws {
        var r = Self.fetchRig(["greet": DirectorWaitsTests.greet(seconds: 30, waits: false)])
        var o = DirectorWaitsTests.tick(&r, trainAt: 1e6)
        while o.carried?.id != "box", r.t < 30 { o = DirectorWaitsTests.tick(&r, trainAt: 1e6) }
        #expect(o.carried?.id == "box", "he never carried the box")
        let trainAt = r.t + 2
        while r.t < trainAt { o = DirectorWaitsTests.tick(&r, trainAt: trainAt) }
        var taken: (script: String?, t: Double)?
        while !o.shown.contains("set"), r.t < trainAt + 40 {
            o = DirectorWaitsTests.tick(&r, trainAt: trainAt)
            if o.script != "fetch", taken == nil { taken = (o.script, r.t) }
        }
        #expect(taken == nil, "\(String(describing: taken?.script)) took him from the box at \(String(describing: taken?.t))")
        #expect(o.shown.contains("set"), "he never set it down")
        while o.script == "fetch" { o = DirectorWaitsTests.tick(&r, trainAt: trainAt) }
        #expect(o.script == "greet", "the greeting starts on the update fetch ends: \(String(describing: o.script)) at \(r.t), train at \(trainAt)")
        let since = try #require(o.shownSince["flag"])
        #expect(abs(since - trainAt) < 1e-6, "it plays from the event's start: \(since)")
    }

    @Test func withEmptyHandsATenthStillCutsIn() {
        var r = Self.fetchRig(["catch": Self.catchScript])
        let started = Self.run(&r, to: 10) { $0.script == "fetch" }
        #expect(started.last?.script == "fetch" && started.last?.carried == nil, "fetch never started")
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        let o = r.at(r.t + 1.0 / 24)
        #expect(o.script == "catch", "the catch waited for empty hands: \(String(describing: o.script))")
    }
}
