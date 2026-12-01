import Foundation
import Testing
@testable import CozyCore

/// The alarm finds him carrying a thing of the theme's: the script is set aside, not let go, he stops, and the thing
/// stands on the ground where he stopped (`DirectorOutput.down`) while the alarm has him.
@Suite struct DirectorSetDownTests {
    typealias Rig = DirectorTests.Rig

    /// The waiting tenth's script: a look in `light` at the pier with empty hands (0.5 s), the box taken up there,
    /// which hides its resting place (0.4 s), carried to the bench (0.6 s), set down there, which shows it (1 s), and
    /// a look (1 s).
    static let load = trip(carrying: "box")

    /// `load` with `thing` in his hands in place of the box.
    static func trip(carrying thing: String) -> SceneScript {
        SceneScript(
            steps: [
                ScriptStep(seconds: 0.5, place: "pier", pose: .light),
                ScriptStep(seconds: 0.4, place: "pier", hide: ["rest"], carry: .things([thing])),
                ScriptStep(seconds: 0.6, place: "bench", carry: .things([thing])),
                ScriptStep(seconds: 1, place: "bench", pose: .light, show: ["set"]),
                ScriptStep(seconds: 1, pose: .look),
            ],
            starts: SceneScript.startsOnATenth, waits: true)
    }

    /// The set-down's ticks of a thing held in his arms, and their seconds.
    static let setDownTicks = Director.setDownTicks.hold + Director.setDownTicks.bend + Director.setDownTicks.rise
    static let tick = 1.0 / 24

    /// The same trip out through the door: a look at the lantern (0.5 s), then the box carried up to the top.
    static let outThroughTheDoor = SceneScript(
        steps: [
            ScriptStep(seconds: 0.5, place: "lantern", pose: .light),
            ScriptStep(seconds: 6, place: "top", carry: .things(["box"])),
        ],
        starts: SceneScript.startsOnATenth, waits: true)

    /// `DirectorWaitsTests.doc` with the theme's things, a layer with the box's resting place and where it is set,
    /// `trip` as the waiting tenth's script and `also` besides; the bench anchored as `bench` says when given.
    static func doc(trip: SceneScript = load, also: [String: SceneScript] = [:], bench: Anchor? = nil) -> SceneDoc {
        var d = DirectorWaitsTests.doc(scripts: ["load": trip].merging(also) { a, _ in a })
        d.carried = DirectorCarryTests.things
        d.layers = [
            LayerDoc(name: "things", kind: .sprites, cadence: 1, items: [
                LayerItem(id: "rest", sprite: "rest"), LayerItem(id: "set", sprite: "set", hidden: true),
            ])
        ]
        if let bench { d.places["bench"] = bench }
        return d
    }

    static func run(_ r: inout Rig, to end: Double, until stop: (DirectorOutput) -> Bool = { _ in false })
        -> [DirectorOutput]
    {
        DirectorCarryTests.run(&r, to: end, until: stop)
    }

    /// A rig whose context rises to 4 with a fresh tenth at 10 s, starting the trip; in everyday motion with
    /// `everyday`.
    static func tripped(_ d: SceneDoc, everyday: Bool = false) -> Rig {
        var r = Rig(d)
        r.everyday = everyday
        DirectorWaitsTests.context(&r, 3)
        _ = run(&r, to: 10)
        DirectorWaitsTests.context(&r, 4, tenthAge: 0)
        return r
    }

    /// The trip under way until he walks with `thing` part way to the bench, then the question.
    static func askedMidWalk(_ d: SceneDoc, thing: String = "box", everyday: Bool = false) throws -> Rig {
        var r = tripped(d, everyday: everyday)
        let pier = try #require(DirectorTests.graph(d).point("pier")).x
        let walking = run(&r, to: 60) { $0.carried?.id == thing && $0.man.place == nil && $0.man.x < pier - 40 }
        try #require(walking.last?.carried?.id == thing && walking.last?.man.place == nil, "he never walked with it")
        r.ask(.asking)
        return r
    }

    /// His poses one after the other, each once however many updates it lasted.
    static func poses(_ outputs: some Sequence<DirectorOutput>) -> [ManPose] {
        outputs.reduce(into: []) { if $0.last != $1.man.pose { $0.append($1.man.pose) } }
    }

    /// On from a question asked mid-walk until the thing stands on the ground.
    static func downMidWalk(_ d: SceneDoc) throws -> (Rig, SetDown) {
        var r = try askedMidWalk(d)
        let down = try #require(run(&r, to: r.t + 20) { $0.down != nil }.last?.down, "the thing was never set down")
        return (r, down)
    }

    @Test func underTheAlarmTheThingIsInHisHandsOrOnTheGround() throws {
        var r = try Self.askedMidWalk(Self.doc())
        var spot: SetDown?
        for o in Self.run(&r, to: r.t + 20) where !o.man.hidden {
            let inHands = o.carried?.id == "box", onGround = o.down?.id == "box"
            #expect(inHands != onGround, "in his hands \(inHands), on the ground \(onGround) at \(r.t)")
            guard let down = o.down else { continue }
            if let spot { #expect(down == spot, "it moved from \(spot) to \(down)") } else { spot = down }
        }
        #expect(spot != nil, "the thing was never set down")
    }

    @Test func whatTheScriptHidStaysHiddenWhileItStands() throws {
        var r = try Self.askedMidWalk(Self.doc())
        let asked = r.t
        for o in Self.run(&r, to: asked + 20) {
            #expect(o.hiddenItems.contains("rest"), "its resting place shows at \(r.t)")
        }
    }

    @Test func aCompactionWhileItStandsIsOwed() throws {
        var (r, _) = try Self.downMidWalk(Self.doc(also: ["grill": DirectorWaitsTests.grill]))
        _ = Self.run(&r, to: r.t + 2)
        let since = r.t
        var standing = 0
        while r.t < since + 20 {
            let o = DirectorWaitsTests.compacted(&r, from: since, to: 1e6)
            guard o.down != nil else { continue }
            standing += 1
            // Under the alarm `script` names no script of the theme's, so the grill is seen by its coal too.
            #expect(o.script != "grill" && !o.shown.contains("coal"), "the grill runs while the thing stands, at \(r.t)")
        }
        #expect(standing > 24, "it stood \(standing) updates under the compaction")
    }

    @Test func insideADoorHeComesOutBeforeItIsDown() throws {
        var r = Self.tripped(Self.doc(trip: Self.outThroughTheDoor))
        let into = Self.run(&r, to: 120) { $0.man.inside }
        try #require(into.last?.man.inside == true, "he never went through the door")
        var still = r
        r.ask(.asking)
        let out = Self.run(&r, to: r.t + 30) { $0.down != nil }
        let first = try #require(out.last?.down != nil ? out.last : nil, "the thing was never set down")
        #expect(out.dropLast().contains { $0.man.hidden }, "he was out of sight after the question")
        #expect(!first.man.hidden && first.man.place == "top", "first down at \(String(describing: first.man.place))")

        // A still scene, where he cannot come out: nothing is down while he is inside.
        still.ask(.asking)
        still.still = true
        for o in Self.run(&still, to: still.t + 10) {
            #expect(o.man.hidden, "he came out in a still scene at \(still.t)")
            #expect(o.down == nil, "down while he is inside at \(still.t)")
        }
    }

    @Test func inAStillSceneItStandsAtOnceAndStays() throws {
        var r = try Self.askedMidWalk(Self.doc())
        r.still = true
        let first = r.at(r.t + 1.0 / 24)
        let down = try #require(first.down, "not down on the update of the question")
        #expect(down.id == "box")
        for o in Self.run(&r, to: r.t + 60) { #expect(o.down == down, "\(String(describing: o.down)) at \(r.t)") }
    }

    @Test func aResizeKeepsTheThingOnItsEdge() throws {
        let d = Self.doc(bench: Anchor(x: 860, y: 0, fromRight: true))
        var (r, before) = try Self.downMidWalk(d)
        let old = DirectorTests.graph(d), wide = DirectorTests.graph(d, width: 1920)
        r.director.resize(wide)
        r.last = nil
        let after = try #require(r.at(r.t + 1.0 / 24).down, "the resize took the thing off the ground")
        #expect(after.x != before.x, "the edge stretched, and the thing stayed at \(after.x)")
        func along(_ x: Int, on g: PlaceGraph) throws -> Double {
            let bench = try #require(g.point("bench")).x, pier = try #require(g.point("pier")).x
            return Double(x - bench) / Double(pier - bench)
        }
        let bench = try #require(wide.point("bench")).x, pier = try #require(wide.point("pier")).x
        let share = try along(before.x, on: old)
        let expected = Double(bench) + share * Double(pier - bench)
        #expect(abs(Double(after.x) - expected) <= Double(SceneGrid.manScale), "at \(after.x), \(expected) as far along")
        #expect(after.feetRow == before.feetRow)
    }

    @Test func aTripNoLongerNeededTakesItsThingWithIt() throws {
        var (r, _) = try Self.downMidWalk(Self.doc())
        DirectorWaitsTests.context(&r, 0)
        let o = r.at(r.t + 1.0 / 24)
        #expect(o.down == nil, "the thing still stands")
        #expect(!o.hiddenItems.contains("rest"), "its resting place is still hidden")
        _ = Self.run(&r, to: r.t + 5)
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 60)
        #expect(!after.contains { $0.script == "load" }, "the trip went on after the alarm")
        #expect(after.last?.routine == "day" && after.last?.script == nil, "\(String(describing: after.last?.routine))")
    }

    @Test func aClockGoneBackPastTheScriptsStartDropsTheThing() throws {
        var (r, _) = try Self.downMidWalk(Self.doc())
        r.t = 5
        r.last = nil
        let o = r.at(r.t + 1.0 / 24)
        #expect(o.down == nil, "the thing still stands")
        #expect(!o.hiddenItems.contains("rest"), "its resting place is still hidden")
        for o in Self.run(&r, to: 15) { #expect(o.down == nil, "down again at \(r.t)") }
    }

    @Test func withEmptyHandsTheAlarmLetsTheScriptGoAsBefore() throws {
        var r = Self.tripped(Self.doc())
        let started = Self.run(&r, to: 20) { $0.script == "load" }
        try #require(started.last?.script == "load", "the trip never started")
        let looking = Self.run(&r, to: r.t + 0.2)
        try #require(looking.last?.carried == nil && looking.last?.script == "load", "not in its first step")
        r.ask(.asking)
        for o in Self.run(&r, to: r.t + 20) { #expect(o.down == nil, "down with empty hands at \(r.t)") }
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 60)
        let again = try #require(after.first { $0.script == "load" }, "the trip never came back")
        #expect(!again.hiddenItems.contains("rest"), "it went on from the step that hid the resting place")
        #expect(after.contains { $0.laid == 4 }, "and never set the box down")
    }

    // MARK: He sets it down

    @Test func heBendsToSetItDownWhereHeStands() throws {
        var r = try Self.askedMidWalk(Self.doc())
        // The first is the update of the question.
        let seen = Self.run(&r, to: r.t + 3)
        let x = seen[0].man.x, facing = seen[0].man.facingRight
        for o in seen.prefix(Self.setDownTicks) {
            #expect(o.man.x == x && o.man.facingRight == facing, "he moved or turned while he set it down, at \(o.man.x)")
        }
        let first = try #require(seen.firstIndex { $0.down != nil }, "the thing was never set down")
        try #require(first > 0, "down on the update of the question")
        #expect(seen[first].man.pose == .light && seen[first - 1].man.pose == .hold)
        #expect(Double(first) * Self.tick <= Director.setDownSeconds, "down \(Double(first) * Self.tick) s after the question")
        let poses = Self.poses(seen)
        try #require(poses.count > 3, "\(poses)")
        #expect(Array(poses.prefix(3)) == [.hold, .light, .stand], "\(poses)")
        #expect(poses[3] == .run || poses[3] == .turn, "after standing he \(poses[3])")
    }

    @Test func withAThingHeIsAtTheLanternAfterTheSetDownAndTheRun() throws {
        let d = Self.doc()
        var r = try Self.askedMidWalk(d, everyday: true)
        let asked = r.t
        let seen = Self.run(&r, to: asked + 30) { $0.man.place == "lantern" }
        let there = try #require(seen.firstIndex { $0.man.place == "lantern" }, "he never came to the lantern")
        // A scratch walker halted where he stopped, on his way from the pier to the bench, runs to the lantern.
        let x = seen[0].man.x
        var w = Walker(graph: DirectorTests.graph(d), at: "pier")
        _ = w.step(to: 0)
        w.go(to: "bench", run: false)
        var n = 0
        while w.step(to: Double(n) * Self.tick).x != x, n < 24 * 60 { n += 1 }
        w.halt()
        let run = try #require(w.seconds(to: "lantern", run: true))
        let setDown = Double(Self.setDownTicks) * Self.tick
        #expect(setDown <= Director.setDownSeconds + 1e-9, "the set-down takes \(setDown) s")
        let at = Double(there + 1) * Self.tick
        #expect(abs(at - setDown - run) <= Self.tick + 1e-6, "at the lantern \(at) s after the question, \(run) s run")
    }

    @Test func aLedThingStandsWhereItStoodAndHeDoesNotBend() throws {
        var r = try Self.askedMidWalk(Self.doc(trip: Self.trip(carrying: "bike")), thing: "bike")
        let seen = Self.run(&r, to: r.t + 3)
        #expect(seen[0].down?.id == "bike", "not down on the update of the question")
        let off = try #require(seen.firstIndex { $0.man.pose == .run || $0.man.pose == .turn }, "he never ran")
        #expect(!seen[..<off].contains { $0.man.pose == .light }, "he bent to it")
        #expect(seen[..<off].allSatisfy { $0.man.pose == .stand && $0.down?.id == "bike" && $0.carried == nil })
        #expect(off >= Director.ledTicks, "he set off \(off) ticks after the question")
    }

    @Test func aPauseLongerThanTheSetDownLeavesItStanding() throws {
        var r = try Self.askedMidWalk(Self.doc())
        let asked = r.at(r.t + Self.tick)
        try #require(asked.down == nil && asked.carried?.id == "box", "not in his hands as the question came")
        r.t += 5 - Self.tick
        // Sent off on it, he is moved as far as the walker's clock has come since: no step of his is judged here.
        r.cuts = true
        let o = r.at(r.t + Self.tick)
        #expect(o.down?.id == "box" && o.carried == nil, "down \(String(describing: o.down)), carried \(String(describing: o.carried))")
    }

    @Test func anAlarmsScriptWaitsForHimWhileHeSetsItDown() throws {
        var d = DirectorAlarmScriptTests.doc(extra: ["load": Self.load])
        d.carried = DirectorCarryTests.things
        var r = try Self.askedMidWalk(d)
        let seen = Self.run(&r, to: r.t + 30) { $0.man.place == "pier" }
        let there = try #require(seen.firstIndex { $0.man.place == "pier" }, "he never came to the alarm's place")
        #expect(there >= Self.setDownTicks, "at the pier \(there) ticks after the question")
        let shows: Set<String> = ["prep", "full", "risen"]
        for o in seen[..<there] {
            #expect(o.shown.isDisjoint(with: shows) && o.light == .off, "the alarm's script shows \(o.shown), \(o.light)")
        }
        let first = try #require(seen.firstIndex { $0.down != nil }, "the thing was never set down")
        #expect(first == Director.setDownTicks.hold && seen[first].man.pose == .light, "down at \(first)")
        #expect(seen[first...].allSatisfy { $0.down?.id == "box" }, "it left the ground")
    }

    /// The way out of the door at `top`: he walks out from 20 px on its left over half a second, then stands as it
    /// shuts for another half.
    static let wayOut = Way(
        out: [
            WayKey(t: 0, dx: -20, dy: 0, facingRight: true), WayKey(t: 0.5, dx: 0, dy: 0, facingRight: true),
            WayKey(t: 1, dx: 0, dy: 0, pose: .stand, facingRight: true),
        ],
        clip: WayClip(x: -40, y: -40, width: 80, height: 80))

    /// The box carried back down through the door: a look at the top (0.5 s), then the box carried to the lantern, out
    /// of the door's own doorway there.
    static let downThroughTheDoor = SceneScript(
        steps: [
            ScriptStep(seconds: 0.5, place: "top", pose: .light),
            ScriptStep(seconds: 6, place: "lantern", carry: .things(["box"])),
        ],
        starts: SceneScript.startsOnATenth, waits: true)

    /// Asked as he comes out of a door with the thing, he finishes coming out, but begins to set it down on the first
    /// tick he stands still in sight, not once the edge's last ticks, the door shutting behind him, are over
    /// (Lagoon's `asked-with-the-bundle`: five still ticks on the doorstep before it). Out of a way at the edge's
    /// end, and out of the door's own doorway.
    @Test(arguments: [true, false]) func outOfADoorHeSetsItDownOnHisFirstStillTick(way: Bool) throws {
        var d = Self.doc(trip: way ? Self.outThroughTheDoor : Self.downThroughTheDoor)
        if way { d.paths[2].ways = PathWays(to: Self.wayOut) }
        var r = Self.tripped(d)
        // The first tick he is in sight with it after a tick out of sight: coming out of the door.
        var wasHidden = false
        let out = Self.run(&r, to: 150) { o in
            defer { wasHidden = o.man.hidden }
            return wasHidden && !o.man.hidden && o.carried?.id == "box"
        }
        let first = try #require(out.last.flatMap { $0.man.hidden ? nil : $0 }, "he never came out with it")
        try #require(first.down == nil && first.script == "load")
        r.ask(.asking)
        let seen = [first] + Self.run(&r, to: r.t + 2)
        let still = try #require(
            seen.indices.dropFirst().first { (i: Int) -> Bool in
                let a = seen[i - 1].man, b = seen[i].man
                return !a.hidden && a.x == b.x && a.feetRow == b.feetRow
            }, "he never stood still")
        let down = try #require(seen.firstIndex { $0.down != nil }, "the thing was never set down")
        #expect(
            down - still == Director.setDownTicks.hold,
            "first still \(still) ticks after he came out, the thing down \(down - still) ticks after that")
        #expect(seen[down].man.pose == .light)
    }

    /// A bug the branch's review found: on a way's tick, where the frame draws nothing in his hands, the alarm let
    /// the script go and the box vanished. A trip's first carrying step that finds him resting in a nest has the box
    /// from the way out on (the reader refuses one that carries into a nest): asked on the way out, he plays it to
    /// the foot and sets the box down there.
    @Test func onAWayOutWithItTheAlarmSetsItDownAtTheFoot() throws {
        var d = DirectorPassageTests.doc(extra: [
            "load": SceneScript(
                steps: [
                    ScriptStep(seconds: 0.5, place: "far", carry: .things(["box"])),
                    ScriptStep(seconds: 1, place: "far", pose: .light),
                ],
                starts: SceneScript.startsOnATenth, waits: true)
        ])
        d.carried = DirectorCarryTests.things
        var r = Self.tripped(d)
        let onTheWay = Self.run(&r, to: 150) { $0.man.passage != nil && $0.script == "out" }
        try #require(onTheWay.last?.man.passage != nil && onTheWay.last?.carried == nil, "he never took the way out with it")
        r.ask(.asking)
        let after = Self.run(&r, to: r.t + 20)
        let down = try #require(after.first { $0.down != nil }?.down, "the box was never set down")
        #expect(down.id == "box" && after.first { $0.down != nil }?.man.place == "foot", "not set down at the foot")
        let off = try #require(after.firstIndex { $0.man.passage == nil }, "he never left the way")
        Self.inOnePlace(after[off...], r.t)
        r.ask(.none)
        let fetched = Self.run(&r, to: r.t + 120) { $0.carried?.id == "box" && $0.down == nil }
        #expect(fetched.last?.carried?.id == "box" && fetched.last?.script == "load", "the box was never fetched")
    }

    // MARK: He fetches it

    /// `load` with the box carried from the pier to the lantern, so he walks with it facing right.
    static let toTheLantern = SceneScript(
        steps: [
            ScriptStep(seconds: 0.5, place: "pier", pose: .light),
            ScriptStep(seconds: 0.4, place: "pier", hide: ["rest"], carry: .things(["box"])),
            ScriptStep(seconds: 0.6, place: "lantern", carry: .things(["box"])),
            ScriptStep(seconds: 1, place: "lantern", pose: .light, show: ["set"]),
            ScriptStep(seconds: 1, pose: .look),
        ],
        starts: SceneScript.startsOnATenth, waits: true)

    /// How many times `set` came to be shown.
    static func setsShown(_ outputs: [DirectorOutput]) -> Int {
        zip(outputs, [nil] + outputs.dropLast()).filter { o, before in
            o.shown.contains("set") && before?.shown.contains("set") != true
        }.count
    }

    /// The values `laid` took one after the other, from `from`.
    static func laidSteps(_ outputs: [DirectorOutput], from: Int) -> [Int] {
        outputs.reduce(into: [from]) { if $0.last != $1.laid { $0.append($1.laid) } }
    }

    /// From an update with the thing in his hands or on the ground, never both nor neither, up to `end`.
    static func inOnePlace(_ outputs: ArraySlice<DirectorOutput>, _ t: Double) {
        for o in outputs where !o.man.hidden {
            let inHands = o.carried?.id == "box", onGround = o.down?.id == "box"
            #expect(inHands != onGround, "in his hands \(inHands), on the ground \(onGround) by \(t)")
        }
    }

    @Test func afterTheAlarmHeFetchesItAndTheScriptEndsFromTheStepThatCarried() throws {
        var (r, down) = try Self.downMidWalk(Self.doc())
        let waited = Self.run(&r, to: r.t + 30)
        try #require(waited.last?.man.place == "lantern" && waited.last?.down == down, "not at the lantern with it down")
        let laid = waited.last!.laid
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 120)
        let taken = try #require(after.firstIndex { $0.down == nil }, "never taken up")
        #expect(after[taken].carried?.id == "box", "it left the ground and is not in his hands")
        #expect(after[taken].man.x == down.x, "taken up at \(after[taken].man.x), down at \(down.x)")
        #expect(after[..<taken].allSatisfy { $0.down == down }, "it moved before he took it up")
        #expect(after[..<taken].contains { $0.man.pose == .walk }, "he never walked to it")
        let set = try #require(after.firstIndex { $0.shown.contains("set") }, "it was never set")
        Self.inOnePlace(after[..<set], r.t)
        #expect(after[set].man.place == "bench", "set at \(String(describing: after[set].man.place))")
        #expect(Self.setsShown(after) == 1)
        #expect(Self.laidSteps(after, from: laid) == [laid, laid + 1], "\(Self.laidSteps(after, from: laid))")
        let end = try #require(after.firstIndex { $0.script != "load" }, "the script never ended")
        #expect(end > set && after[end].script == nil, "\(String(describing: after[end].script)) at \(end)")
    }

    @Test func heTakesItUpFacingAsHeHeldIt() throws {
        var r = Self.tripped(Self.doc(trip: Self.toTheLantern))
        let pier = try #require(DirectorTests.graph(Self.doc()).point("pier")).x
        let walking = Self.run(&r, to: 60) { $0.carried?.id == "box" && $0.man.place == nil && $0.man.x > pier + 40 }
        try #require(walking.last?.carried?.id == "box" && walking.last?.man.facingRight == true, "never walked right")
        r.ask(.asking)
        let down = try #require(Self.run(&r, to: r.t + 30).last?.down, "the thing was never set down")
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 120) { $0.carried?.id == "box" }
        try #require(after.last?.carried?.id == "box", "never taken up")
        let light = try #require(after.firstIndex { $0.man.pose == .light }, "he never bent to it")
        #expect(after[..<light].contains { $0.man.pose == .turn && $0.man.x == down.x }, "no turn at it")
        #expect(after[light...].allSatisfy { $0.man.facingRight == down.facingRight && $0.man.x == down.x })
    }

    @Test func answeredAsHeRunsOffHeTurnsStraightBackToIt() throws {
        var r = try Self.askedMidWalk(Self.doc())
        let off = Self.run(&r, to: r.t + 5) { $0.man.pose == .run }
        let down = try #require(off.last?.down, "not down as he ran off")
        _ = Self.run(&r, to: r.t + 1)
        r.ask(.none)
        let back = Self.run(&r, to: r.t + 30) { $0.carried?.id == "box" }
        try #require(back.last?.carried?.id == "box", "never taken up")
        let at = try #require(back.firstIndex { $0.man.x == down.x }, "never back at it")
        #expect(Self.poses(back[...at]).filter { $0 == .turn }.count == 1, "\(Self.poses(back[...at]))")
        #expect(!back[...at].contains { $0.man.place != nil }, "he stood at a place on the way")
    }

    @Test func askedAgainBeforeHeHasItItStands() throws {
        var (r, down) = try Self.downMidWalk(Self.doc())
        _ = Self.run(&r, to: r.t + 30)
        r.ask(.none)
        let going = Self.run(&r, to: r.t + 2)
        try #require(going.last?.man.pose == .walk && going.last?.down == down, "not on his way to it")
        r.ask(.asking)
        let again = Self.run(&r, to: r.t + 30)
        #expect(again.allSatisfy { $0.down == down }, "it moved or left the ground")
        #expect(again.last?.man.place == "lantern")
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 120) { $0.carried?.id == "box" }
        #expect(after.last?.carried?.id == "box" && after.last?.man.x == down.x, "not fetched")
        #expect(after.dropLast().allSatisfy { $0.down == down })
    }

    @Test func askedAgainWithItHeSetsItDownWhereHeThenStands() throws {
        var (r, first) = try Self.downMidWalk(Self.doc())
        _ = Self.run(&r, to: r.t + 30)
        r.ask(.none)
        let fetched = Self.run(&r, to: r.t + 120) { $0.carried?.id == "box" }
        try #require(fetched.last?.carried?.id == "box", "never fetched")
        _ = Self.run(&r, to: r.t + 1)
        r.ask(.asking)
        let again = Self.run(&r, to: r.t + 2)
        let i = try #require(again.firstIndex { $0.down != nil }, "never set down again")
        #expect(Double(i) * Self.tick <= Director.setDownSeconds, "down \(Double(i) * Self.tick) s after the question")
        #expect(again[i].down?.x != first.x, "down again where it first stood")
    }

    /// A bug the branch's review found: asked again on the very update the pick-up put the thing back in his hands,
    /// the run was let go and the box was in neither his hands nor on the ground.
    @Test func askedAgainAsItComesIntoHisHandsHeSetsItDownAgain() throws {
        var (r, _) = try Self.downMidWalk(Self.doc())
        _ = Self.run(&r, to: r.t + 30)
        r.ask(.none)
        // On until the next update is the first with the box in his hands again.
        var probe = r
        while Self.run(&probe, to: probe.t + Self.tick).last?.carried?.id != "box" {
            try #require(r.t < 200, "never taken up")
            _ = Self.run(&r, to: r.t + Self.tick)
            probe = r
        }
        r.ask(.asking)
        let again = Self.run(&r, to: r.t + 2)
        Self.inOnePlace(again[...], r.t)
        #expect(again.contains { $0.down?.id == "box" }, "never set down again")
        #expect(again.allSatisfy { $0.script == "load" || $0.script == nil }, "the run was let go")
        let rest = Self.run(&r, to: r.t + 30)
        #expect(rest.last?.down?.id == "box", "it is not standing while he is at the lantern")
    }

    @Test func answeredWhileHeSetsItDownHeTakesItUpWhereHeStands() throws {
        // Answered as it reaches the ground: the set-down ends and he takes it up where he stands.
        var r = try Self.askedMidWalk(Self.doc())
        let setting = Self.run(&r, to: r.t + 3) { $0.down != nil }
        let x = try #require(setting.last?.down != nil ? setting.last?.man.x : nil, "never set down")
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 120) { $0.shown.contains("set") }
        let taken = try #require(after.firstIndex { $0.carried?.id == "box" }, "never taken up")
        #expect(after[...taken].allSatisfy { $0.man.x == x }, "he moved before he had it")
        #expect(Self.poses(after[...taken]) == [.light, .stand, .light, .hold], "\(Self.poses(after[...taken]))")
        Self.inOnePlace(after.dropLast(), r.t)

        // Answered while it is still in his hands: the script has him again at once, and it never stands.
        var early = try Self.askedMidWalk(Self.doc())
        let laid = early.at(early.t + Self.tick).laid
        early.ask(.none)
        let on = Self.run(&early, to: early.t + 120)
        #expect(on[0].script == "load" && on[0].carried?.id == "box", "\(String(describing: on[0].script))")
        #expect(!on.contains { $0.down != nil }, "it stood on the ground")
        let set = try #require(on.firstIndex { $0.shown.contains("set") }, "it was never set")
        #expect(on[set].man.place == "bench" && Self.setsShown(on) == 1)
        #expect(Self.laidSteps(on, from: laid) == [laid, laid + 1], "\(Self.laidSteps(on, from: laid))")
    }

    @Test func heFetchesItThoughHisBedCallsHim() throws {
        var d = Self.doc()
        d.routine.insert(
            RoutineEntry(name: "bed", when: DirectorTests.cond("asleep"), place: "lantern", pose: .lie), at: 0)
        var (r, down) = try Self.downMidWalk(d)
        r.asleep = true
        _ = Self.run(&r, to: r.t + 30)
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 120)
        let taken = try #require(after.firstIndex { $0.down == nil }, "never taken up")
        #expect(after[taken].man.x == down.x && after[taken].carried?.id == "box", "not taken up where it stood")
        let set = try #require(after.firstIndex { $0.shown.contains("set") }, "it was never set")
        #expect(!after[..<set].contains { $0.man.pose == .lie }, "he lay down first")
        #expect(after.last?.script == nil && after.last?.routine == "bed", "\(String(describing: after.last?.script))")
    }

    @Test func whileHeFetchesItNothingElseStarts() throws {
        var (r, _) = try Self.downMidWalk(Self.doc())
        r.everyday = true
        let laid = Self.run(&r, to: r.t + 30).last!.laid
        r.ask(.none)
        r.signals.welcomeAt = DirectorTests.date(r.t)
        DirectorWaitsTests.context(&r, 5, tenthAge: 0)
        let after = Self.run(&r, to: r.t + 200)
        let set = try #require(after.firstIndex { $0.shown.contains("set") }, "it was never set")
        let taken = try #require(after.firstIndex { $0.down == nil }, "never taken up")
        #expect(taken < set && after[taken].carried?.id == "box", "another trip set its thing first, at \(set)")
        #expect(!after[..<set].contains { $0.own != nil }, "one of his own began before the thing was set")
        #expect(after[..<set].allSatisfy { $0.hiddenItems.contains("rest") }, "its resting place showed")
        #expect(Self.laidSteps(after, from: laid) == [laid, laid + 1, laid + 2], "\(Self.laidSteps(after, from: laid))")
    }

    @Test func aCompactionWaitsUntilTheThingIsFetchedAndSet() throws {
        var (r, _) = try Self.downMidWalk(Self.doc(also: ["grill": DirectorWaitsTests.grill]))
        let since = r.t + 2
        while r.t < since + 28 { _ = DirectorWaitsTests.compacted(&r, from: since, to: 1e6) }
        r.ask(.none)
        var after: [DirectorOutput] = []
        while r.t < since + 200 { after.append(DirectorWaitsTests.compacted(&r, from: since, to: 1e6)) }
        let set = after.firstIndex { $0.shown.contains("set") }
        let grill = try #require(after.firstIndex { $0.script == "grill" || $0.shown.contains("coal") }, "no grill")
        #expect(set.map { $0 < grill } == true, "the grill came first, at \(grill); set at \(String(describing: set))")
    }

    @Test func letGoInAStillSceneTheThingIsOffTheGroundInTheSameFrame() throws {
        var (r, _) = try Self.downMidWalk(Self.doc())
        _ = Self.run(&r, to: r.t + 5)
        r.still = true
        _ = r.at(r.t + Self.tick)
        r.ask(.none)
        let o = r.at(r.t + Self.tick)
        #expect(o.down == nil && o.script == "load", "down \(String(describing: o.down)), \(String(describing: o.script))")
        #expect(o.hiddenItems.contains("rest"), "its resting place shows")

        // Set aside in the step that took it up at the pier, and let go at the lantern: that step had begun, and what
        // it hid stays hidden.
        var p = Self.tripped(Self.doc())
        let taking = Self.run(&p, to: 60) { $0.carried?.id == "box" && $0.man.place == "pier" }
        try #require(taking.last?.carried?.id == "box", "he never took it up at the pier")
        p.ask(.asking)
        let waited = Self.run(&p, to: p.t + 30)
        try #require(waited.last?.down != nil && waited.last?.man.place == "lantern", "not down with him away")
        p.still = true
        _ = p.at(p.t + Self.tick)
        p.ask(.none)
        for o in Self.run(&p, to: p.t + 0.3) {
            #expect(o.down == nil && o.hiddenItems.contains("rest"), "its resting place shows at \(p.t)")
        }
    }

    @Test func afterAnAlarmsScriptHeFetchesItOnceItsEndIsPlayed() throws {
        var d = DirectorAlarmScriptTests.doc(extra: ["load": Self.load])
        d.carried = DirectorCarryTests.things
        var r = try Self.askedMidWalk(d)
        let lit = Self.run(&r, to: r.t + 30) { $0.light != .off }
        let down = try #require(lit.last?.light != .off ? lit.last?.down : nil, "never lit with it down")
        r.ask(.none)
        let after = Self.run(&r, to: r.t + 120) { $0.carried?.id == "box" }
        try #require(after.last?.carried?.id == "box", "never taken up")
        let fetch = try #require(after.firstIndex { $0.script != "launch" }, "the alarm's script never ended")
        #expect(fetch > 0, "the alarm's script played no end")
        #expect(after[fetch...].allSatisfy { $0.script == "load" }, "\(after[fetch...].map(\.script))")
        #expect(after.dropLast().allSatisfy { $0.down == down }, "it left the ground before he took it up")
        #expect(after.last?.man.x == down.x)
    }
}
