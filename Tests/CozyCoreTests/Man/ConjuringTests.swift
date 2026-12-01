import Foundation
import Testing
@testable import CozyCore

/// The conjuring: commits wait for him, he walks to the place the theme names and brings them up with both arms
/// out, at most once in ten minutes; and whatever takes him from it, every commit ends as its mushroom once.
@Suite struct ConjuringTests {
    typealias Rig = DirectorTests.Rig

    static let tick = 1.0 / 24

    /// The standard doc with a day he stands through at the pier, the islet's end ("foot") 60 pt right of the pier
    /// on a path from it, and a garden that begins 20 pt right of the foot, so he faces right to conjure. The
    /// garden is too far from the pier for a glance.
    static func doc(
        conjure: String? = "foot", scripts: [String: SceneScript] = [:], dayPlace: String = "pier"
    ) -> SceneDoc {
        var routine = DirectorTests.routine
        let day = routine.firstIndex { $0.name == "day" }!
        routine[day] = RoutineEntry(name: "day", when: DirectorTests.cond("day"), place: dayPlace, pose: .stand)
        var doc = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern",
            scripts: scripts)
        doc.places["foot"] = Anchor(x: 360, y: 0)
        doc.places["gardenLeft"] = Anchor(x: 380, y: 0)
        doc.places["gardenRight"] = Anchor(x: 420, y: 0)
        doc.paths.append(PathEdge(from: "pier", to: "foot", kind: .walk))
        doc.spots = Spots(garden: ["gardenLeft", "gardenRight"], conjure: conjure)
        return doc
    }

    /// A rig by day in everyday motion that can come back, he standing calmly at his day's place with `commits`
    /// standing in the garden.
    static func rig(_ doc: SceneDoc = doc(), commits: Int = 3, at place: String = "pier") -> Rig {
        var r = Rig(doc)
        r.everyday = true
        r.canReturn = true
        r.signals.commits = commits
        let o = r.at(5)
        #expect(o.man.place == place && o.man.pose == .stand && o.own == nil)
        #expect(o.garden == GardenShow(up: min(commits, GardenState.full)) && !o.gardenInFront)
        return r
    }

    /// A commit: the count is `n` from now, and its moment `ago` seconds before now.
    static func commit(_ r: inout Rig, to n: Int, ago: Double = 0) {
        r.signals.commits = n
        r.signals.commitAt = DirectorTests.date(r.t - ago)
    }

    /// Ticks until he is shown conjuring, to `end` at most: the time of the first such tick, when his gesture
    /// begins; nil if he never was.
    static func gesture(_ r: inout Rig, by end: Double? = nil) -> Double? {
        let end = end ?? r.t + 40
        while r.t < end - 1e-9 {
            if r.at(min(r.t + tick, end)).man.pose == .conjure { return r.t }
        }
        return nil
    }

    /// Ticks to `end`, handing each tick's direction to `body`.
    static func each(_ r: inout Rig, until end: Double, _ body: (DirectorOutput, Double) -> Void) {
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            body(o, r.t)
        }
    }

    /// Ticks to `end`, expecting that the conjuring never has him and that he is never shown conjuring, with no
    /// spark and the garden under him.
    static func neverConjures(_ r: inout Rig, until end: Double, _ what: String = "") {
        each(&r, until: end) { o, t in
            #expect(o.own != .conjure && o.man.pose != .conjure, "\(what) at \(t)")
            #expect(o.garden.sparksSince == nil && !o.gardenInFront, "\(what) at \(t)")
        }
    }

    /// Ticks to `end` and gives every rising the garden showed on the way, each once, and expects that what
    /// shows of the garden never becomes less.
    static func risings(_ r: inout Rig, until end: Double, from first: GardenShow.Rising? = nil) -> [GardenShow.Rising] {
        var seen = first.map { [$0] } ?? []
        var shown = r.last.map { $0.garden.state(at: r.t, frameSeconds: 0.25, frames: 2).commits } ?? 0
        each(&r, until: end) { o, t in
            if let rising = o.garden.rising, !seen.contains(rising) { seen.append(rising) }
            let now = o.garden.state(at: t, frameSeconds: 0.25, frames: 2).commits
            #expect(now >= shown, "\(now) after \(shown) at \(t)")
            shown = now
        }
        return seen
    }

    // MARK: The steps

    @Test func theConjuringsStepsAreHisArmsAndHisLook() {
        let steps = OwnScripts.steps(.conjure, teaPlace: "tea", conjurePlace: "foot")
        #expect(steps.map(\.pose) == [.conjure, .conjure, .conjure, .conjure, .conjure, .look])
        #expect(steps.map(\.frame) == [0, 1, 2, 1, 2, nil])
        #expect(steps.first?.place == "foot" && steps.dropFirst().allSatisfy { $0.place == nil })
        #expect(steps.allSatisfy { $0.show.isEmpty && $0.hide.isEmpty && !$0.hidden })
        // His arms are up after the first step, and the sparks begin with them.
        #expect(steps[0].seconds == OwnScripts.conjureSparksAfter && OwnScripts.conjureSparksAfter == 0.3)
        #expect(steps[1...4].allSatisfy { abs($0.seconds - 0.425) < 1e-9 })
        #expect(abs(steps.prefix(5).reduce(0) { $0 + $1.seconds } - OwnScripts.conjureArms) < 1e-9)
        #expect(steps[5].seconds == OwnScripts.conjureLook)
        // The first mushroom comes after the sparks have begun.
        #expect(OwnScripts.conjureRiseAfter > OwnScripts.conjureSparksAfter)
        // Without a place there is no conjuring: he never does it where he happens to stand.
        #expect(OwnScripts.steps(.conjure, teaPlace: "tea", conjurePlace: nil).isEmpty)
        #expect(OwnScript.allCases == [.welcome, .pack, .conjure, .tea, .yawn], "strongest first")
        #expect(!Director.calm.contains(.conjure))
    }

    // MARK: He walks down and conjures

    @Test func aCommitSendsHimToTheIslet() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let first = r.at(r.t + Self.tick)
        #expect(first.own == .conjure && first.routine == "conjure")
        #expect(first.garden == GardenShow(up: 3) && !first.gardenInFront)
        var walked = false
        var arrived: DirectorOutput?
        while r.t < 45, arrived == nil {
            let o = r.at(r.t + Self.tick)
            #expect(o.own == .conjure, "at \(r.t)")
            if o.man.pose == .conjure {
                arrived = o
            } else {
                if o.man.pose == .walk { walked = true }
                #expect(o.garden == GardenShow(up: 3) && !o.gardenInFront, "at \(r.t)")
            }
        }
        #expect(walked, "he walks there")
        let there = try #require(arrived)
        #expect(there.man.place == "foot" && there.man.x == 360 && there.man.frame == 0)
        #expect(there.man.facingRight, "he faces the garden")
        #expect(there.garden.up == 3 && there.garden.rising == nil, "the garden still shows 3")
    }

    @Test func theMushroomsComeUpWhileHisArmsAreUp() throws {
        // The commit had waited 118 s when he set off, so its two minutes pass on his walk: nothing rises there,
        // though he has set off and is no longer wanted.
        var r = Self.rig()
        Self.commit(&r, to: 4, ago: 118)
        let setOff = r.t + Self.tick
        var began: Double?
        while r.t < 45, began == nil {
            let o = r.at(r.t + Self.tick)
            #expect(o.own == .conjure, "at \(r.t)")
            if o.man.pose == .conjure {
                began = r.t
            } else {
                #expect(o.garden == GardenShow(up: 3), "nothing rises on his walk, at \(r.t)")
            }
        }
        let g = try #require(began)
        #expect(g - setOff > 2.1, "the walk took him past the commit's two minutes: \(g - setOff)")
        // The sparks begin as his arms are up, 0.3 s into the gesture; the garden is before his feet.
        #expect(abs((r.last!.garden.sparksSince ?? -1) - (g + OwnScripts.conjureSparksAfter)) < 1e-6)
        #expect(r.last!.gardenInFront)
        while r.t + Self.tick < g + OwnScripts.conjureRiseAfter - 1e-9 {
            let o = r.at(r.t + Self.tick)
            #expect(o.garden.up == 3 && o.garden.rising == nil, "at \(r.t - g)")
            #expect(abs((o.garden.sparksSince ?? -1) - (g + OwnScripts.conjureSparksAfter)) < 1e-6)
        }
        // 0.4 s in, the mushroom rises, his doing.
        let rising = r.at(r.t + Self.tick).garden
        #expect(rising.up == 3)
        #expect(rising.rising?.to == 4 && rising.rising?.conjured == true && rising.rising?.step == 0.3)
        #expect(abs((rising.rising?.since ?? -1) - (g + OwnScripts.conjureRiseAfter)) < 1e-6)
        #expect(abs((rising.sparksSince ?? -1) - (g + OwnScripts.conjureSparksAfter)) < 1e-6)
        // Through the script the sparks' moment stays and the garden is before his feet; after it neither.
        Self.each(&r, until: g + OwnScripts.conjureArms + OwnScripts.conjureLook - Self.tick) { o, t in
            #expect(o.own == .conjure && o.gardenInFront, "at \(t - g)")
            #expect(abs((o.garden.sparksSince ?? -1) - (g + OwnScripts.conjureSparksAfter)) < 1e-6, "at \(t - g)")
        }
        let after = r.at(g + OwnScripts.conjureArms + OwnScripts.conjureLook + 2 * Self.tick)
        #expect(after.own == nil && !after.gardenInFront)
        #expect(after.garden == GardenShow(up: 4), "\(after.garden)")
    }

    @Test func allThatWaitComeUpAtOneGesture() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        _ = r.at(r.t + 0.4)
        Self.commit(&r, to: 6)
        _ = r.at(r.t + 0.4)
        Self.commit(&r, to: 9)
        #expect(r.at(r.t + Self.tick).man.pose != .conjure, "they came on his way")
        let g = try #require(Self.gesture(&r))
        let seen = Self.risings(&r, until: g + 6)
        #expect(seen.count == 1, "\(seen)")
        #expect(seen.first?.to == 9 && seen.first?.conjured == true)
        #expect(seen.first?.step == OwnScripts.conjureStep(waiting: 6))
        #expect(r.last!.garden == GardenShow(up: 9))
    }

    @Test func heLooksAndGoesBack() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let g = try #require(Self.gesture(&r))
        var frames = [r.last!.man.frame]
        while r.t + Self.tick < g + OwnScripts.conjureArms - Self.tick / 2 {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .conjure && o.man.place == "foot" && o.own == .conjure, "at \(r.t - g)")
            // His eyes are on the garden, the side he faces.
            #expect(o.man.gaze == .ahead && o.man.facingRight, "at \(r.t - g)")
            #expect(o.leaving, "what the theme hangs on the place is put away")
            if o.man.frame != frames.last { frames.append(o.man.frame) }
        }
        #expect(frames == [0, 1, 2, 1, 2])
        // He looks at them for a second where he stands.
        while r.t + Self.tick < g + OwnScripts.conjureArms + OwnScripts.conjureLook - Self.tick / 2 {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .look && o.man.place == "foot" && o.own == .conjure, "at \(r.t - g)")
        }
        // Then the routine has him again, and he walks back to where he came from.
        let after = r.at(g + OwnScripts.conjureArms + OwnScripts.conjureLook + 2 * Self.tick)
        #expect(after.own == nil && after.routine == "day" && after.man.pose != .conjure && after.man.pose != .look)
        Self.neverConjures(&r, until: r.t + 40)
        #expect(r.last!.man.place == "pier" && r.last!.man.pose == .stand)
    }

    @Test func heConjuresWhereHeStandsWhenHisDayHasHimThere() throws {
        // His day has him at the islet's end: the gesture begins on the update the conjuring starts.
        var r = Self.rig(Self.doc(dayPlace: "foot"), at: "foot")
        Self.commit(&r, to: 4)
        let first = r.at(r.t + Self.tick)
        #expect(first.own == .conjure && first.man.pose == .conjure && first.man.place == "foot")
        #expect(first.gardenInFront && first.man.facingRight)
        let seen = Self.risings(&r, until: r.t + 6)
        #expect(seen.count == 1 && seen.first?.conjured == true)
        #expect(r.last!.garden == GardenShow(up: 4) && r.last!.own == nil && r.last!.man.pose == .stand)
    }

    // MARK: At most once in ten minutes

    @Test func withinTenMinutesTheyComeUpByThemselves() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let setOff = r.t + Self.tick
        _ = try #require(Self.gesture(&r))
        r.tick(to: setOff + 300)
        #expect(r.last!.garden == GardenShow(up: 4) && r.last!.man.place == "pier")
        // Five minutes after he set off: it rises at once, of itself, and he does not move.
        Self.commit(&r, to: 5)
        let o = r.at(r.t + Self.tick)
        #expect(o.own == nil && o.garden.up == 4)
        #expect(o.garden.rising?.to == 5 && o.garden.rising?.conjured == false)
        Self.each(&r, until: r.t + 5) { o, t in
            #expect(o.own == nil && o.man.place == "pier" && o.man.pose == .stand, "at \(t)")
            #expect(o.garden.sparksSince == nil && !o.gardenInFront)
        }
        #expect(r.last!.garden == GardenShow(up: 5))
        // A second short of the ten minutes he still stays; past them the next commit sends him again.
        r.tick(to: setOff + 599)
        Self.commit(&r, to: 6)
        #expect(r.at(r.t + Self.tick).own == nil)
        r.tick(to: setOff + 600 + Self.tick)
        #expect(r.last!.garden == GardenShow(up: 6))
        Self.commit(&r, to: 7)
        let again = r.at(r.t + Self.tick)
        #expect(again.own == .conjure && again.garden == GardenShow(up: 6))
        #expect(Self.gesture(&r) != nil)
    }

    @Test func theRemoteForgetsTheTenMinutes() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let setOff = r.t + Self.tick
        _ = try #require(Self.gesture(&r))
        r.tick(to: setOff + 60)
        #expect(r.last!.man.place == "pier" && r.last!.own == nil)
        r.signals.conjureAskedAt = DirectorTests.date(r.t)
        Self.commit(&r, to: 5)
        let o = r.at(r.t + Self.tick)
        #expect(o.own == .conjure && o.garden == GardenShow(up: 4), "he is wanted again")
        #expect(Self.gesture(&r) != nil)
        // The same moment again forgets nothing more.
        r.tick(to: r.t + 30)
        Self.commit(&r, to: 6)
        #expect(r.at(r.t + Self.tick).own == nil)
    }

    // MARK: He cannot go

    @Test func heIsNotSentWhileHeCannotGo() {
        let holds: [(String, (inout Rig) -> Void)] = [
            ("the alarm", { $0.ask(.asking) }), ("the storm", { $0.storm = true }), ("his sleep", { $0.asleep = true }),
        ]
        for (what, hold) in holds {
            var r = Self.rig()
            Self.commit(&r, to: 4)
            hold(&r)
            Self.each(&r, until: r.t + 60) { o, t in
                #expect(o.own != .conjure && o.man.pose != .conjure, "\(what) at \(t)")
                #expect(o.garden == GardenShow(up: 3), "it waits through \(what), at \(t)")
            }
        }
    }

    @Test func afterTwoMinutesTheyComeUpWithoutHim() {
        var r = Self.rig()
        let came = r.t
        Self.commit(&r, to: 4)
        r.ask(.asking)
        Self.each(&r, until: came + 119) { o, t in
            #expect(o.garden == GardenShow(up: 3), "at \(t - came)")
        }
        r.tick(to: came + 120 - Self.tick)
        let o = r.at(came + 120 + Self.tick)
        #expect(o.garden.up == 3 && o.garden.rising?.to == 4 && o.garden.rising?.conjured == false, "\(o.garden)")
        #expect(o.garden.rising.map { $0.since > came + 119.9 } == true, "it rises now, not from its commit")
        // The alarm over, nothing waits and he goes back to his day.
        r.ask(.none)
        Self.neverConjures(&r, until: r.t + 40)
        #expect(r.last!.garden == GardenShow(up: 4) && r.last!.man.place == "pier")
    }

    @Test func whereMotionNeverComesTheyComeUpAtOnce() {
        // Motion "Stilla", the pause key or Reduce Motion: no wait at all. Moving, the commit rises; still, it stands.
        for still in [false, true] {
            var r = Self.rig()
            r.canReturn = false
            r.everyday = false
            r.still = still
            _ = r.at(r.t + 1)
            Self.commit(&r, to: 4)
            let o = r.at(r.t + Self.tick)
            #expect(o.own == nil && o.garden == GardenShow(up: 4), "still \(still): \(o.garden)")
            Self.neverConjures(&r, until: r.t + 10)
        }
        // The commit rises where the scene is in everyday motion and nothing says the motion can come back.
        var moving = Self.rig()
        moving.canReturn = false
        Self.commit(&moving, to: 4)
        let o = moving.at(moving.t + Self.tick)
        #expect(o.own == nil && o.garden.rising?.to == 4 && o.garden.rising?.conjured == false)
    }

    @Test func aStillSceneShowsThemAtOnce() {
        // Without everyday motion, where it can come back, a waiting commit waits its two minutes and then stands.
        for still in [false, true] {
            var r = Self.rig()
            r.everyday = false
            r.still = still
            let came = r.t
            Self.commit(&r, to: 4)
            Self.each(&r, until: came + 119) { o, t in
                #expect(o.own == nil && o.garden == GardenShow(up: 3), "still \(still) at \(t - came)")
            }
            #expect(r.at(came + 120 + Self.tick).garden == GardenShow(up: 4), "still \(still)")
        }
        // On an update without everyday motion while some rise, everything stands.
        for still in [false, true] {
            var r = Self.rig(Self.doc(conjure: nil))
            Self.commit(&r, to: 6)
            #expect(r.at(r.t + 2 * Self.tick).garden.rising?.to == 6)
            Self.commit(&r, to: 7)
            if still { r.still = true } else { r.everyday = false }
            #expect(r.at(r.t + Self.tick).garden == GardenShow(up: 7), "still \(still)")
        }
    }

    // MARK: He is taken from it

    @Test func takenOnTheWayTheyComeUpAtOnce() {
        let gust = SceneScript(steps: [ScriptStep(seconds: 3, pose: .slip, show: ["leaf"])], schedules: ["gust-9"])
        let cuts: [(String, (inout Rig) -> Void, (inout Rig) -> Void)] = [
            ("the alarm", { $0.ask(.asking) }, { $0.ask(.none) }),
            ("the storm", { $0.storm = true }, { $0.storm = false }),
            ("03:00", { $0.asleep = true }, { $0.asleep = false }),
            ("an event", { $0.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)] }, { $0.events = [] }),
        ]
        for (what, cut, free) in cuts {
            var r = Self.rig(Self.doc(scripts: ["gust": gust]))
            Self.commit(&r, to: 4)
            let setOff = r.t + Self.tick
            let walking = r.at(r.t + 1.5)
            #expect(walking.own == .conjure && walking.man.pose == .walk, "\(what)")
            cut(&r)
            // The waiting rise on that update, without him.
            let o = r.at(r.t + Self.tick)
            #expect(o.own == nil && o.man.pose != .conjure, "\(what)")
            #expect(o.garden.up == 3 && o.garden.rising?.to == 4 && o.garden.rising?.conjured == false, "\(what): \(o.garden)")
            #expect(o.garden.sparksSince == nil && !o.gardenInFront, "\(what)")
            Self.neverConjures(&r, until: r.t + 20, what)
            #expect(r.last!.garden == GardenShow(up: 4), "\(what)")
            free(&r)
            // The ten minutes count from his setting off: a commit a minute later does not send him.
            r.tick(to: setOff + 60)
            Self.commit(&r, to: 5)
            Self.neverConjures(&r, until: r.t + 20, what)
            #expect(r.last!.garden == GardenShow(up: 5), "\(what)")
        }
    }

    /// A key of his routine's track whose script comes due where he still stands, looking toward the islet,
    /// takes him from the conjuring as it takes him from his tea.
    @Test func aKeysScriptTakesHimBeforeHeSetsOff() {
        var doc = DirectorTests.fishingDoc()
        doc.places["foot"] = Anchor(x: 360, y: 0)
        doc.places["gardenLeft"] = Anchor(x: 380, y: 0)
        doc.places["gardenRight"] = Anchor(x: 420, y: 0)
        doc.paths.append(PathEdge(from: "pier", to: "foot", kind: .walk))
        doc.spots = Spots(garden: ["gardenLeft", "gardenRight"], conjure: "foot")
        var r = Rig(doc)
        r.everyday = true
        r.canReturn = true
        r.signals.commits = 3
        _ = r.at(29.8)
        Self.commit(&r, to: 4)
        #expect(r.at(r.t + Self.tick).own == .conjure)
        // The bite comes at 30 s.
        let cut = r.at(30 + 2 * Self.tick)
        #expect(cut.own == nil && cut.shown == ["bobber"])
        #expect(cut.garden.rising?.to == 4 && cut.garden.rising?.conjured == false)
        Self.neverConjures(&r, until: r.t + 20)
        #expect(r.last!.garden == GardenShow(up: 4))
        r.tick(to: 95)
        Self.commit(&r, to: 5)
        Self.neverConjures(&r, until: r.t + 20)
        #expect(r.last!.garden == GardenShow(up: 5))
    }

    @Test func takenMidGestureNothingIsShownTwice() throws {
        // Cut a second into the arms: what was rising goes on rising, and ends at the count.
        var r = Self.rig()
        Self.commit(&r, to: 9)
        let g = try #require(Self.gesture(&r))
        r.tick(to: g + 1)
        let before = r.last!.garden
        #expect(before.up == 3 && before.rising?.to == 9 && before.rising?.conjured == true)
        r.ask(.asking)
        let o = r.at(r.t + Self.tick)
        #expect(o.own == nil && o.man.pose != .conjure && !o.gardenInFront && o.garden.sparksSince == nil)
        #expect(o.garden.up == 3 && o.garden.rising == before.rising)
        let seen = Self.risings(&r, until: g + 8, from: before.rising)
        #expect(seen.count == 1, "\(seen)")
        #expect(r.last!.garden == GardenShow(up: 9))
        #expect(r.last!.man.pose != .conjure && r.last!.routine == "alarm")

        // Cut before the first mushroom: the waiting rise on that update, of themselves, once.
        var early = Self.rig()
        Self.commit(&early, to: 9)
        let began = try #require(Self.gesture(&early))
        early.tick(to: began + 0.2)
        #expect(early.last!.garden.rising == nil && early.last!.garden.sparksSince != nil)
        early.storm = true
        let cut = early.at(early.t + Self.tick)
        #expect(cut.own == nil && cut.man.pose != .conjure && !cut.gardenInFront && cut.garden.sparksSince == nil)
        #expect(cut.garden.up == 3 && cut.garden.rising?.to == 9 && cut.garden.rising?.conjured == false)
        let rest = Self.risings(&early, until: began + 8, from: cut.garden.rising)
        #expect(rest.count == 1, "\(rest)")
        #expect(early.last!.garden == GardenShow(up: 9))
    }

    /// A commit that comes while his arms are up, after the others have begun to rise, comes up when they stand.
    @Test func aCommitMidGestureComesUpOnce() throws {
        var r = Self.rig()
        Self.commit(&r, to: 5)
        let g = try #require(Self.gesture(&r))
        r.tick(to: g + 0.6)
        #expect(r.last!.garden.rising?.to == 5)
        Self.commit(&r, to: 6)
        let seen = Self.risings(&r, until: g + 10, from: r.last!.garden.rising)
        #expect(seen.map(\.to) == [5, 6], "\(seen)")
        #expect(r.last!.garden == GardenShow(up: 6))
    }

    @Test func aSceneThatStopsEndsTheConjuring() throws {
        for still in [false, true] {
            for midGesture in [false, true] {
                let what = "still \(still), mid-gesture \(midGesture)"
                var r = Self.rig()
                Self.commit(&r, to: 4)
                if midGesture {
                    let g = try #require(Self.gesture(&r))
                    r.tick(to: g + 0.2)
                    #expect(r.last!.man.pose == .conjure && r.last!.garden.rising == nil, "\(what)")
                } else {
                    #expect(r.at(r.t + 1.5).man.pose == .walk, "\(what)")
                }
                if still { r.still = true } else { r.everyday = false }
                // The script ends, unlike his tea, and the waiting stand at once.
                let o = r.at(r.t + Self.tick)
                #expect(o.own == nil && o.man.pose != .conjure, "\(what)")
                #expect(o.garden == GardenShow(up: 4) && !o.gardenInFront, "\(what): \(o.garden)")
                // Review Focus 2: mid-gesture the klump was gliding up. A still scene has it wholly under at once;
                // one that only lost its everyday motion may go on gliding down, but never hops.
                if still { #expect(DirectorKlumpTests.underCap(o.klump, o.man), "\(what): \(o.klump)") }
                #expect(o.klump.pose == .rest, "\(what)")
                // When the scene moves again he does not walk down to gesture at nothing.
                r.still = false
                r.everyday = true
                Self.neverConjures(&r, until: r.t + 30, what)
                #expect(r.last!.man.place == "pier" && r.last!.garden == GardenShow(up: 4), "\(what)")
            }
        }
    }

    @Test func nothingLeftToConjureSendsHimBack() {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let setOff = r.t + Self.tick
        #expect(r.at(r.t + 1.5).man.pose == .walk)
        // The count falls to what is up while he walks (a new day): it is shown at once, and he walks on.
        r.signals.commits = 3
        var reached = false
        Self.each(&r, until: r.t + 40) { o, t in
            #expect(o.man.pose != .conjure, "at \(t)")
            #expect(o.garden == GardenShow(up: 3) && !o.gardenInFront, "at \(t)")
            if o.man.place == "foot" { reached = true }
            // The script ends as his gesture would begin.
            #expect((o.own == .conjure) == !reached, "at \(t), reached \(reached)")
        }
        #expect(reached && r.last!.man.place == "pier" && r.last!.man.pose == .stand)
        // He did set off: the next commit within the ten minutes comes up of itself.
        r.tick(to: setOff + 60)
        Self.commit(&r, to: 4)
        Self.neverConjures(&r, until: r.t + 20)
        #expect(r.last!.garden == GardenShow(up: 4))
    }

    @Test func aTabChangeAndAResizeKeepTheTally() {
        for change in ["tab", "resize", "resize mid-gesture"] {
            let doc = Self.doc()
            var r = Self.rig(doc)
            Self.commit(&r, to: 6)
            if change == "resize mid-gesture" {
                _ = Self.gesture(&r)
                r.tick(to: r.t + 0.7)
                #expect(r.last!.garden.rising != nil)
            } else {
                #expect(r.at(r.t + 1.5).man.pose == .walk)
            }
            if change == "tab" {
                r.signals.selected = UUID()
                r.signals.agents = 2
                r.signals.workingSince = DirectorTests.date(r.t - 30)
            } else {
                r.director.resize(DirectorTests.graph(doc, width: 1200))
            }
            // The conjuring goes on, or ends; either way every commit ends as its mushroom, once.
            let seen = Self.risings(&r, until: r.t + 60, from: r.last!.garden.rising)
            #expect(seen.count == 1 && seen.first?.to == 6, "\(change): \(seen)")
            #expect(r.last!.garden == GardenShow(up: 6), "\(change)")
            #expect(r.last!.own == nil && r.last!.man.place == "pier" && !r.last!.gardenInFront, "\(change)")
        }
    }

    // MARK: A window that was not drawn, and clocks that jump

    @Test func aWindowHiddenForAnHourShowsEverything() {
        var r = Self.rig()
        // No update for an hour; then five more commits, the newest 30 s old.
        r.t += 3600
        Self.commit(&r, to: 8, ago: 30)
        let o = r.at(r.t + Self.tick)
        #expect(o.garden == GardenShow(up: 8) && o.own == nil)
        Self.neverConjures(&r, until: r.t + 20)
        #expect(r.last!.man.place == "pier" && r.last!.garden == GardenShow(up: 8))

        // Hidden while he walked down: he does not gesture at nothing when it is drawn again.
        var walking = Self.rig()
        Self.commit(&walking, to: 4)
        #expect(walking.at(walking.t + 1.5).man.pose == .walk)
        walking.t += 3600
        walking.last = nil  // an hour passed under him; that is not a step of his
        Self.each(&walking, until: walking.t + 40) { o, t in
            #expect(o.man.pose != .conjure && o.garden == GardenShow(up: 4) && !o.gardenInFront, "at \(t)")
        }
        #expect(walking.last!.man.place == "pier" && walking.last!.own == nil)
    }

    @Test func aWindowOpenedMidDayShowsTheGardenAsItIs() {
        var r = Rig(Self.doc())
        r.everyday = true
        r.canReturn = true
        r.signals.commits = 9
        r.signals.commitAt = DirectorTests.date(-30)
        #expect(r.at(Self.tick).garden == GardenShow(up: 9))
        Self.neverConjures(&r, until: 30)
        #expect(r.last!.garden == GardenShow(up: 9) && r.last!.man.place == "pier")
    }

    @Test func aSceneClockThatWentBackShowsEverything() {
        // While some rise of themselves.
        var r = Self.rig(Self.doc(conjure: nil))
        Self.commit(&r, to: 6)
        #expect(r.at(r.t + 2 * Self.tick).garden.rising?.to == 6)
        r.t -= 3
        r.last = nil  // the clock moved under him; that is not a step of his
        #expect(r.at(r.t + Self.tick).garden == GardenShow(up: 6))
        // On his way: the conjuring is over and they stand.
        var walking = Self.rig()
        Self.commit(&walking, to: 4)
        #expect(walking.at(walking.t + 1.5).man.pose == .walk)
        walking.t -= 3
        walking.last = nil
        let o = walking.at(walking.t + Self.tick)
        #expect(o.own == nil && o.garden == GardenShow(up: 4) && !o.gardenInFront)
        Self.neverConjures(&walking, until: walking.t + 20)
    }

    /// A still frame is timed at the moment it is drawn and a moving one at the display's next frame, so the first
    /// still frame after a moving one is a few milliseconds behind it. That is the same clock.
    @Test func aFrameTimedALittleBehindTheLastIsTheSameClock() {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        r.ask(.asking)
        #expect(r.at(r.t + 2 * Self.tick).garden == GardenShow(up: 3))
        // The still frame, as the view asks for it when the window goes behind: still, with no everyday motion, but
        // with everyday motion to come back.
        let back = r.t - 0.02
        let o = r.director.update(
            world: DirectorTests.world(back), signals: r.signals, at: back, still: true, everyday: false,
            everydayCanReturn: true)
        #expect(o.garden == GardenShow(up: 3), "it still waits for him")
        // The rig goes on from the still frame, which is what was last shown.
        r.last = o
        // A clock that is behind by more than a frame did start over, and then everything stands.
        var over = Self.rig()
        Self.commit(&over, to: 4)
        over.ask(.asking)
        #expect(over.at(over.t + 2 * Self.tick).garden == GardenShow(up: 3))
        let far = over.t - 0.5
        let stood = over.director.update(
            world: DirectorTests.world(far), signals: over.signals, at: far, everyday: true, everydayCanReturn: true)
        #expect(stood.garden == GardenShow(up: 4))
        Self.each(&r, until: r.t + 30) { o, t in
            #expect(o.garden == GardenShow(up: 3), "it still waits for him, at \(t)")
        }
    }

    /// Signals from outside the app are held to what a garden can be before anything counts with them.
    @Test func wildCountsStandAsAGarden() {
        var r = Rig(Self.doc())
        r.everyday = true
        r.canReturn = true
        r.signals.commits = 5
        r.signals.gardenUp = 99
        #expect(r.at(Self.tick).garden == GardenShow(up: 5))
        var low = Rig(Self.doc())
        low.everyday = true
        low.canReturn = true
        low.signals.commits = .max
        low.signals.gardenUp = .min
        low.signals.commitAt = .distantFuture
        low.signals.conjureAskedAt = .distantPast
        let o = low.at(Self.tick).garden
        #expect(o.up + (o.rising.map { $0.to - o.up } ?? 0) <= GardenState.full)
        Self.each(&low, until: 5) { o, _ in #expect(o.garden.up <= GardenState.full) }
        #expect(low.last!.garden == GardenShow(up: GardenState.full))
    }

    // MARK: A theme that cannot conjure, and a garden that is full

    @Test func aThemeWithoutTheSpotIsAsBefore() {
        // No spot, a spot his graph does not hold, and a spot with no garden to conjure.
        var noGarden = Self.doc()
        noGarden.spots = Spots(conjure: "foot")
        for (what, doc) in [("no spot", Self.doc(conjure: nil)), ("no such place", Self.doc(conjure: "nowhere")), ("no garden", noGarden)] {
            var r = Self.rig(doc)
            let came = r.t
            Self.commit(&r, to: 4)
            let o = r.at(r.t + Self.tick)
            #expect(o.own == nil && o.garden.up == 3, "\(what)")
            #expect(o.garden.rising?.to == 4 && o.garden.rising?.conjured == false, "\(what): \(o.garden)")
            #expect(abs((o.garden.rising?.since ?? -1) - came) < 1e-6, "from its moment, \(what)")
            Self.neverConjures(&r, until: r.t + 10, what)
            #expect(r.last!.garden == GardenShow(up: 4) && r.last!.man.place == "pier", "\(what)")
        }
        // He glances at it when he stands near, as before, from when it begins to rise.
        var night = Rig(DirectorTests.gardenDoc(at: 130))
        night.dark = true
        night.everyday = true
        night.canReturn = true
        night.signals.commits = 3
        _ = night.at(10)
        #expect(night.last!.man.place == "bench" && night.last!.man.gaze == .straight)
        let toward = ManGaze(dx: night.last!.man.facingRight ? 1 : -1, dy: 0)
        Self.commit(&night, to: 4)
        #expect(DirectorTests.gazes(&night, until: 10.95) == [toward])
        _ = night.at(11.1)
        #expect(DirectorTests.gazes(&night, until: 13) == [.straight])
        // A commit whose moment is long past rises when the window first counts it, and that is when he looks.
        _ = night.at(20)
        Self.commit(&night, to: 5, ago: 100)
        #expect(night.at(20 + Self.tick).garden.rising?.to == 5)
        #expect(DirectorTests.gazes(&night, until: 20.95) == [toward])
        _ = night.at(21.2)
        #expect(DirectorTests.gazes(&night, until: 23) == [.straight])
    }

    @Test func aFullGardenSendsNobody() {
        var r = Self.rig(commits: GardenState.full)
        Self.commit(&r, to: GardenState.full + 1)
        Self.each(&r, until: r.t + 30) { o, t in
            #expect(o.own == nil && o.garden == GardenShow(up: GardenState.full), "at \(t)")
        }
        #expect(r.last!.man.place == "pier")
    }

    // MARK: Among his own, and his klumps

    @Test func hisOwnComeInOrder() {
        var doc = Self.doc()
        doc.places["tea"] = Anchor(x: 40, y: 0)
        doc.paths.append(PathEdge(from: "bench", to: "tea", kind: .walk))
        doc.spots?.tea = "tea"
        var r = Self.rig(doc)
        // A welcome, a waiting commit and a tea slot, all due at once.
        r.signals.welcomeAt = DirectorTests.date(r.t)
        r.signals.workingSince = DirectorTests.date(r.t - OwnScripts.teaFirst)
        Self.commit(&r, to: 4)
        var order: [OwnScript] = []
        Self.each(&r, until: r.t + 110) { o, _ in
            if let own = o.own, order.last != own { order.append(own) }
        }
        #expect(order == [.welcome, .conjure, .tea], "\(order)")
        #expect(r.last!.garden == GardenShow(up: 4))
    }

    typealias K = DirectorKlumpTests

    /// Ticks until he is shown conjuring, expecting the klump under his cap on every tick before: the gesture's
    /// first tick.
    static func hiddenUntilTheGesture(_ r: inout Rig, _ what: String = "") throws -> Double {
        let end = r.t + 40
        while r.t < end - 1e-9 {
            let o = r.at(r.t + tick)
            if o.man.pose == .conjure { return r.t }
            #expect(K.underCap(o.klump, o.man), "\(what) at \(r.t): \(o.klump)")
        }
        Issue.record("he never conjured \(what)")
        throw CancellationError()
    }

    /// The next eight ticks sink it 2 pt a tick from its seat, on his cap wherever he goes, never hopping, hidden
    /// only when it is wholly under.
    static func glidesDown(_ r: inout Rig, _ what: String = "") {
        for n in 1...8 {
            let o = r.at(r.t + tick)
            #expect(o.klump.depth == 2 * n, "\(what), tick \(n): \(o.klump)")
            #expect(o.klump.hidden == (n == 8) && o.klump.pose == .rest, "\(what), tick \(n): \(o.klump)")
            #expect(K.onCap(o.klump, o.man), "\(what), tick \(n): \(o.klump) on \(o.man)")
        }
    }

    /// Under his cap until his gesture begins; out of its top 2 pt a tick, seated before the first mushroom rises;
    /// on his cap through his arms and his look; and into the cap again as he leaves, 2 pt a tick. It never hops.
    @Test func theKlumpSitsOnHisCapWhileHeConjures() throws {
        for dayPlace in ["pier", "foot"] {
            var r = Self.rig(Self.doc(dayPlace: dayPlace), at: dayPlace)
            #expect(K.underCap(r.last!.klump, r.last!.man))
            Self.commit(&r, to: 4)
            let g = try Self.hiddenUntilTheGesture(&r, dayPlace)
            let end = g + OwnScripts.conjureArms + OwnScripts.conjureLook
            var n = 0
            var o = r.last!
            while r.t < end - Self.tick - 1e-9 {
                #expect(o.klump.depth == max(14 - 2 * n, 0), "\(dayPlace), tick \(n): \(o.klump)")
                #expect(!o.klump.hidden && o.klump.pose == .rest, "\(dayPlace), tick \(n): \(o.klump)")
                #expect(K.onCap(o.klump, o.man) && o.klump.cut == o.klump.feetRow + 1, "\(dayPlace), tick \(n)")
                #expect(o.gardenInFront && o.man.place == "foot", "\(dayPlace), tick \(n)")
                if r.t >= g + OwnScripts.conjureRiseAfter - 1e-9 {
                    #expect(o.klump.depth == 0, "seated before the first mushroom, at \(r.t - g)")
                }
                o = r.at(r.t + Self.tick)
                n += 1
            }
            // His look over, it turns back down within four ticks, and is under before he is far.
            var waited = 0
            while r.last!.klump.depth == 0, waited < 4 {
                _ = r.at(r.t + Self.tick)
                waited += 1
            }
            #expect(r.last!.klump.depth == 2, "\(dayPlace): \(r.last!.klump) \(waited) ticks after his look")
            var depths: [Int] = []
            for _ in 1...8 {
                let d = r.at(r.t + Self.tick)
                depths.append(d.klump.depth)
                #expect(d.klump.hidden == (d.klump.depth == Klump.sunk) && d.klump.pose == .rest, "\(d.klump)")
                #expect(K.onCap(d.klump, d.man), "\(dayPlace): \(d.klump) on \(d.man)")
            }
            #expect(depths == [4, 6, 8, 10, 12, 14, 16, 16], "\(dayPlace): \(depths)")
            K.hiddenThroughout(&r, until: r.t + 40, "\(dayPlace), after")
            #expect(r.last!.man.place == dayPlace && r.last!.own == nil)
            #expect(r.largestKlumpStep <= 12, "it never teleports")
        }
    }

    /// In the rain he conjures with it under his cap.
    @Test func inTheRainHeConjuresWithItUnderHisCap() throws {
        var r = Self.rig()
        r.wet = true
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        #expect(K.underCap(r.last!.klump, r.last!.man))
        Self.each(&r, until: g + OwnScripts.conjureArms + OwnScripts.conjureLook - Self.tick) { o, t in
            #expect(o.own == .conjure && o.gardenInFront, "at \(t - g)")
            #expect(K.underCap(o.klump, o.man), "at \(t - g): \(o.klump)")
        }
        K.hiddenThroughout(&r, until: r.t + 30)
    }

    /// Where the theme lets snow fall as rain he conjures with the klump under his cap, as in rain; in snow that
    /// falls as snow it comes out, as in dry weather.
    @Test func theKlumpStaysUnderHisCapInSnowThatFallsAsRain() throws {
        var r = Self.rig()
        r.snow = true
        r.snowIsRain = true
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        Self.each(&r, until: g + OwnScripts.conjureArms + OwnScripts.conjureLook - Self.tick) { o, t in
            #expect(o.own == .conjure && K.underCap(o.klump, o.man), "at \(t - g): \(o.klump)")
        }
        var dry = Self.rig()
        dry.snow = true
        Self.commit(&dry, to: 4)
        let h = try Self.hiddenUntilTheGesture(&dry)
        dry.tick(to: h + 1)
        #expect(!dry.last!.klump.hidden, "it is out in snow that falls as snow: \(dry.last!.klump)")
    }

    /// Review Focus 4: rain, or a storm, that begins while it sits on his cap sends it down gliding: it does not
    /// vanish on a tick.
    @Test func rainThatBeginsMidGestureSendsItDownGliding() throws {
        for storm in [false, true] {
            var r = Self.rig()
            Self.commit(&r, to: 4)
            let g = try Self.hiddenUntilTheGesture(&r)
            r.tick(to: g + 1)
            #expect(r.last!.klump.depth == 0 && !r.last!.klump.hidden)
            if storm { r.storm = true } else { r.wet = true }
            Self.glidesDown(&r, storm ? "storm" : "rain")
            K.hiddenThroughout(&r, until: r.t + 30)
        }
    }

    /// Mushrooms that come up of themselves, he being held from them, bring no klump.
    @Test func mushroomsThatRiseOfThemselvesBringNoKlump() {
        var r = Self.rig()
        let came = r.t
        Self.commit(&r, to: 4)
        r.ask(.asking)
        K.hiddenThroughout(&r, until: came + 125, "waiting")
        #expect(r.last!.garden.up == 4 || r.last!.garden.rising?.to == 4, "\(r.last!.garden)")
        r.ask(.none)
        K.hiddenThroughout(&r, until: r.t + 40, "after")
        #expect(r.last!.garden == GardenShow(up: 4) && r.last!.man.place == "pier")
    }

    /// Review Focus 3: Claude asks mid-gesture. It glides down as he runs, on his cap all the way, never hopping.
    @Test func cutShortItGlidesDownAsHeRuns() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        r.tick(to: g + 1)
        r.ask(.asking)
        Self.glidesDown(&r)
        #expect(r.last!.own == nil && r.last!.man.pose != .conjure)
        K.hiddenThroughout(&r, until: r.t + 30)
        #expect(r.last!.man.pose == .lantern && r.largestKlumpStep <= 12)
    }

    /// The conjuring's doc with the lantern up through a door whose way in starts where he conjures.
    static func wayDoc() -> SceneDoc {
        var doc = Self.doc()
        doc.places["up"] = Anchor(x: 360, y: 120)
        let down = Way(
            out: [
                WayKey(t: 0, dx: 0, dy: 0, pose: .stand, facingRight: true),
                WayKey(t: 7.0 / 24, dx: 0, dy: 53, pose: .stand, facingRight: true),
            ],
            clip: WayClip(x: -60, y: -200, width: 143, height: 200))
        doc.paths.append(PathEdge(from: "foot", to: "up", kind: .door, seconds: 3, ways: PathWays(from: down)))
        doc.alarm = AlarmSpec(place: "up", pose: .lantern, beamLayer: "beam")
        return doc
    }

    /// Everyday motion goes mid-gesture (Reduce Motion, the guard) as Claude asks, so he has no look round to stand
    /// through before the way in: the way still waits until the klump is wholly under, and it is seen on no way.
    @Test func withoutEverydayMotionAWayInStillWaitsForItsGlide() throws {
        var r = Self.rig(Self.wayDoc())
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        r.tick(to: g + 1)
        #expect(r.last!.klump.depth == 0 && !r.last!.klump.hidden)
        r.everyday = false
        r.ask(.asking)
        r.cuts = true
        let asked = r.t
        var onWay = 0
        while r.t < asked + 20 {
            let o = r.at(r.t + Self.tick)
            if o.man.way != nil {
                onWay += 1
                #expect(o.klump.hidden, "on the way at \(r.t - asked): \(o.klump)")
            }
            #expect(o.klump.pose == .rest)
        }
        #expect(onWay >= 7 && r.last!.man.place == "up", "\(onWay) ticks on a way, \(r.last!.man)")
    }

    /// Review Focus 3: the lantern is through a door whose way in starts where he conjures. Asked mid-gesture he
    /// waits there for the klump to be under his cap, at most its glide's 8 ticks, and it is never seen on the way.
    @Test func aWayInAfterTheConjuringWaitsForItsGlide() throws {
        var r = Self.rig(Self.wayDoc())
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        r.tick(to: g + 1)
        r.ask(.asking)
        let asked = r.t
        // The way moves him further than a step a tick: this test checks him itself.
        r.cuts = true
        var before = r.last!
        var o = r.at(r.t + Self.tick)
        while o.man.way == nil, !o.man.hidden, r.t < asked + 3 {
            #expect(K.onCap(o.klump, o.man) && o.klump.pose == .rest, "\(o.klump)")
            before = o
            o = r.at(r.t + Self.tick)
        }
        #expect(o.man.way != nil, "\(o.man)")
        #expect(before.klump.hidden, "it was under before the way began: \(before.klump)")
        let ticks = Int(((r.t - asked) / Self.tick).rounded())
        #expect(ticks >= 9 && ticks <= 10, "the way began \(ticks) ticks after Claude asked")
        while r.t < asked + 20 {
            let w = r.at(r.t + Self.tick)
            #expect(w.klump.hidden, "at \(r.t): \(w.klump)")
        }
        #expect(r.last!.man.place == "up")
    }

    /// A theme's script whose first step hides him takes him mid-gesture: the klump is out of sight on every tick
    /// he is, and never sinks alone where he stood.
    @Test func aScriptThatHidesHimMidGestureHidesItToo() throws {
        let gone = SceneScript(
            steps: [ScriptStep(seconds: 3, hidden: true), ScriptStep(seconds: 1, pose: .stand)], schedules: ["gust-9"])
        var r = Self.rig(Self.doc(scripts: ["gone": gone]))
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        r.tick(to: g + 1)
        #expect(!r.last!.klump.hidden)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 4)]
        var unseen = 0
        Self.each(&r, until: r.t + 6) { o, t in
            if o.man.hidden {
                unseen += 1
                #expect(o.klump.hidden, "the klump alone at \(t - g): \(o.klump)")
            }
            #expect(o.klump.pose == .rest)
        }
        #expect(unseen >= 24 * 3 - 3, "\(unseen) ticks out of sight")
        #expect(r.last!.klump.hidden)
    }

    /// Review Focus 5: a resize while it glides up, and one while it sits. It moves with him, its depth is kept,
    /// it is cut at the cap's top still and it never hops.
    @Test func aResizeMidGlideKeepsItOnHisCap() throws {
        let doc = Self.doc()
        var r = Self.rig(doc)
        Self.commit(&r, to: 4)
        let g = try Self.hiddenUntilTheGesture(&r)
        for (at, width) in [(g + 3 * Self.tick, 1200), (g + 1, 800)] {
            r.tick(to: at)
            let before = r.last!.klump
            #expect(!before.hidden)
            r.director.resize(DirectorTests.graph(doc, width: width))
            r.last = nil
            let o = r.at(r.t + Self.tick)
            #expect(K.onCap(o.klump, o.man), "\(width): \(o.klump) on \(o.man)")
            #expect(abs(o.klump.depth - before.depth) <= 2, "\(width): \(before.depth) to \(o.klump.depth)")
            #expect(o.klump.cut == o.klump.feetRow + 1 && o.klump.pose == .rest, "\(width): \(o.klump)")
        }
        Self.each(&r, until: r.t + 30) { o, t in
            #expect(o.klump.pose == .rest && K.onCap(o.klump, o.man), "at \(t): \(o.klump)")
            #expect(o.klump.hidden == (o.klump.depth == Klump.sunk), "at \(t)")
        }
        #expect(r.last!.klump.hidden)
    }

    @Test func theSmallKlumpsDoNotTravelWhileHeConjures() throws {
        var r = Self.rig()
        Self.commit(&r, to: 4)
        let g = try #require(Self.gesture(&r))
        r.tick(to: g + 0.5)
        // Agents start while his arms are up: the count changes with nobody in sight, as during a cast.
        r.signals.agents = 3
        Self.each(&r, until: g + OwnScripts.conjureArms - Self.tick) { o, t in
            #expect(o.man.pose == .conjure && o.smalls.isEmpty, "at \(t - g)")
        }
        #expect(r.director.brood.out == 3)
        Self.each(&r, until: r.t + 20) { o, t in #expect(o.smalls.isEmpty, "at \(t - g)") }
    }
}
