import Foundation
import Testing
@testable import CozyCore

/// What the man does of his own accord, as scripts in the director's script machinery, and the first of them, the
/// tea break: when it starts, how long it lasts, and that everything of the theme's takes him from it at once.
@Suite struct DirectorOwnTests {
    typealias Rig = DirectorTests.Rig

    static let tick = 1.0 / 24

    /// The standard doc with a tea table left of the bench, on a path from it, and the spot that names it. By day he
    /// fishes at the pier, 260 pt from the table.
    static func teaDoc(scripts: [String: SceneScript] = [:], schedules: [SlotSchedule] = []) -> SceneDoc {
        var doc = DirectorTests.standard(scripts: scripts, schedules: schedules)
        doc.places["tea"] = Anchor(x: 40, y: 0)
        doc.paths.append(PathEdge(from: "bench", to: "tea", kind: .walk))
        doc.spots = Spots(tea: "tea")
        return doc
    }

    /// A rig by day in everyday motion whose agent has worked since the scene second `since`.
    static func working(_ doc: SceneDoc = teaDoc(), since: Double = 0) -> Rig {
        var r = Rig(doc)
        r.everyday = true
        r.signals.workingSince = DirectorTests.date(since)
        return r
    }

    /// Ticks until he sits, to `end` at most: when he first did, nil if he never did.
    static func sits(_ r: inout Rig, by end: Double) -> Double? {
        while r.t < end - 1e-9 {
            if r.at(min(r.t + tick, end)).man.pose == .sit { return r.t }
        }
        return nil
    }

    /// Ticks to `end` and says whether one of his own had him, or he sat, on any tick on the way.
    static func anyOwn(_ r: inout Rig, until end: Double) -> Bool {
        var any = false
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            if o.own != nil || o.man.pose == .sit { any = true }
        }
        return any
    }

    /// A rig whose man has sat at the table for `seconds`, and when he sat down.
    static func sitting(_ doc: SceneDoc = teaDoc(), for seconds: Double = 30) throws -> (rig: Rig, sat: Double) {
        var r = working(doc)
        let sat = try #require(sits(&r, by: 210))
        let o = r.at(sat + seconds)
        #expect(o.man.pose == .sit && o.man.place == "tea" && o.own == .tea)
        return (r, sat)
    }

    /// Ticks to `end`, expecting that none of his own has him and that he never sits; returns the places he rested at.
    static func neverSits(_ r: inout Rig, until end: Double) -> [String] {
        var places: [String] = []
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            #expect(o.own == nil, "at \(r.t)")
            #expect(o.man.pose != .sit, "sitting at \(o.man.place ?? "no place") at \(r.t)")
            if let place = o.man.place, places.last != place { places.append(place) }
        }
        return places
    }

    // MARK: The slots and the steps

    @Test func teaSlotsAreAtThreeThirteenTwentyThree() {
        #expect(OwnScripts.teaSlot(worked: 179) == nil)
        #expect(OwnScripts.teaSlot(worked: 180) == 0)
        #expect(OwnScripts.teaSlot(worked: 299) == 0)
        #expect(OwnScripts.teaSlot(worked: 301) == nil)
        #expect(OwnScripts.teaSlot(worked: 780) == 1)
        #expect(OwnScripts.teaSlot(worked: 1380) == 2)
        #expect(OwnScripts.teaSlot(worked: -5) == nil && OwnScripts.teaSlot(worked: .nan) == nil)
        #expect(OwnScript.allCases == [.welcome, .pack, .conjure, .tea, .yawn], "strongest first")
    }

    @Test func theTeasStepsAreTwoMinutesOfReadingWithATurnOrASipNowAndThen() {
        let steps = OwnScripts.steps(.tea, teaPlace: "tea")
        #expect(abs(steps.reduce(0) { $0 + $1.seconds } - OwnScripts.teaSeconds) < 1e-6)
        #expect(steps.first?.place == "tea" && steps.dropFirst().allSatisfy { $0.place == nil })
        #expect(steps.allSatisfy { $0.pose == .sit && $0.frame != nil && $0.show.isEmpty && $0.hide.isEmpty })
        #expect(steps.allSatisfy { $0.frame != 0 || $0.seconds <= 20 }, "something at least every 20 s")
        // A page turn is frame 1 for 0.4 s; a sip is the cup lifted, sipped from and lowered.
        let moves = steps.filter { $0.frame != 0 }.map { "\($0.frame!):\($0.seconds)" }
        #expect(moves.contains("1:0.4"))
        #expect(moves.joined(separator: " ").contains("2:0.5 3:0.9 2:0.4"))
        #expect(steps.first?.frame == 0 && steps.last?.frame == 0, "he reads as he sits down and as he gets up")
        // Without a tea place no step names one: he sits where he stands.
        #expect(OwnScripts.steps(.tea, teaPlace: nil).allSatisfy { $0.place == nil })
    }

    // MARK: The tea at a railing

    private static let railSpots = [
        RailSpot(place: "rail-a", facingRight: true), RailSpot(place: "rail-b", facingRight: false),
        RailSpot(place: "rail-c", facingRight: true),
    ]

    private static func railSteps(_ spots: [RailSpot]) -> [ScriptStep] {
        OwnScripts.steps(.tea, teaPlace: "tea", rail: spots, teaFacingRight: false)
    }

    /// The steps of each spot: everything after the pour's five steps.
    private static func perSpot(_ steps: [ScriptStep]) -> [[ScriptStep]] {
        var groups: [[ScriptStep]] = []
        for step in steps.dropFirst(5) {
            if step.facingRight != nil { groups.append([]) }
            groups[groups.count - 1].append(step)
        }
        return groups
    }

    @Test func atARailHePoursAndLeans() {
        let steps = Self.railSteps(Self.railSpots)
        #expect(steps.prefix(5).map { $0.pose } == Array(repeating: .pour, count: 5))
        #expect(steps.prefix(5).map { $0.frame } == [0, 1, 2, 1, 3])
        #expect(steps.prefix(5).map { $0.seconds } == [0.6, 0.5, 1.3, 0.35, 0.7])
        #expect(steps[0].place == "tea" && steps[0].facingRight == false)
        #expect(steps.last?.pose == .cup, "he keeps the mug at the end")
        #expect(abs(steps.reduce(0) { $0 + $1.seconds } - 120) < 1e-6)
        let groups = Self.perSpot(steps)
        #expect(groups.count == 3)
        for (group, spot) in zip(groups, Self.railSpots) {
            #expect(abs(group.reduce(0) { $0 + $1.seconds } - (120 - 3.45) / 3) < 1e-6)
            #expect(group[0].place == spot.place && group[0].facingRight == spot.facingRight)
            #expect(group.dropFirst().allSatisfy { $0.place == nil })
        }
        for step in steps.dropFirst(5) {
            switch step.pose {
            case .cup: #expect(step.frame == nil)
            case .sip: #expect(step.frame == 0 || step.frame == 1)
            default: Issue.record("unexpected pose \(String(describing: step.pose))")
            }
        }
        #expect(steps.allSatisfy { $0.pose != .sit })
    }

    @Test func noSipIsCutShort() {
        for count in 1...3 {
            let steps = Self.railSteps(Array(Self.railSpots.prefix(count)))
            #expect(steps.filter { $0.pose == .sip && $0.frame == 1 }.allSatisfy { $0.seconds == 1.0 })
            let groups = Self.perSpot(steps)
            #expect(groups.count == count)
            #expect(groups.allSatisfy { $0.last?.pose == .cup })
            #expect(abs(steps.reduce(0) { $0 + $1.seconds } - 120) < 1e-6)
        }
    }

    @Test func aSipComesAboutEveryTwelveSeconds() {
        for group in Self.perSpot(Self.railSteps(Self.railSpots)) {
            var at = 0.0
            var sips: [Double] = []
            for step in group {
                if step.pose == .sip, step.frame == 1 { sips.append(at) }
                at += step.seconds
            }
            #expect(sips.count >= 2)
            for (a, b) in zip(sips, sips.dropFirst()) { #expect(abs((b - a) - (1.0 + 10 + 0.4 + 0.45)) < 1e-6) }
        }
    }

    @Test func oneRailSpotAtTheTableWalksNowhere() {
        let steps = OwnScripts.steps(
            .tea, teaPlace: "tea", rail: [RailSpot(place: "tea", facingRight: true)], teaFacingRight: false)
        // The pour names the tea place; the spot after it names nothing.
        #expect(steps.compactMap { $0.place } == ["tea"])
        #expect(steps[0].place == "tea" && steps.dropFirst().allSatisfy { $0.place == nil })
        #expect(abs(steps.reduce(0) { $0 + $1.seconds } - 120) < 1e-6)
        // A later spot at the tea place does name it.
        let two = OwnScripts.steps(
            .tea, teaPlace: "tea",
            rail: [RailSpot(place: "tea", facingRight: true), RailSpot(place: "tea", facingRight: false)],
            teaFacingRight: false)
        #expect(two.compactMap { $0.place } == ["tea", "tea"])
    }

    /// The steps' seconds are the pause's two minutes with one, two and three spots, and the last is a lean with the
    /// mug: there is no frame that sets it down. With one spot at the table the pause has him for those two minutes.
    @Test func thePauseIsAHundredAndTwentySecondsOfSteps() throws {
        for count in 1...3 {
            let steps = Self.railSteps(Array(Self.railSpots.prefix(count)))
            #expect(abs(steps.reduce(0) { $0 + $1.seconds } - 120) < 1e-6, "\(count) spots")
            #expect(steps.last?.pose == .cup, "\(count) spots")
            #expect(!steps.contains { $0.pose == .pour && ($0.frame ?? 0) > 3 }, "\(count) spots")
        }
        let during = try Self.railPause(Self.railDoc(rail: [RailSpot(place: "tea", facingRight: true)])).during
        #expect(abs(Double(during.count - 1) * Self.tick - 120) < 2 * Self.tick, "\(Double(during.count - 1) * Self.tick) s")
    }

    /// The seated tea has no rail, no pour and no mug in sight: two minutes of `sit`, as before this pass.
    @Test func theSeatedTeaIsAsBefore() throws {
        let seated = OwnScripts.steps(.tea, teaPlace: "tea")
        #expect(OwnScripts.steps(.tea, teaPlace: "tea", rail: [], teaFacingRight: true) == seated)
        #expect(seated.allSatisfy { $0.pose == .sit })
        #expect(abs(seated.reduce(0) { $0 + $1.seconds } - 120) < 1e-6)
        var r = Self.working()
        let sat = try #require(Self.sits(&r, by: 210))
        while r.t < sat + 130 {
            let o = r.at(r.t + Self.tick)
            #expect(!o.mug && !Self.mugPoses.contains(o.man.pose) && !o.pouring, "\(o.man.pose) at \(r.t - sat)")
        }
    }

    // MARK: When it comes

    @Test func teaComesThreeMinutesIn() throws {
        var r = Self.working()
        let before = r.at(180 - Self.tick / 2)
        #expect(before.own == nil && before.routine == "day")
        #expect(before.man.place == "pier" && before.man.pose == .fish)
        var walkedLeft = false
        var sat: DirectorOutput?
        while r.t < 210 - 1e-9, sat == nil {
            let o = r.at(r.t + Self.tick)
            #expect(o.own == .tea && o.routine == "tea", "at \(r.t)")
            #expect(o.script == nil, "one of his own is no theme's script, at \(r.t)")
            if o.man.pose == .walk, o.man.x < 300 { walkedLeft = true }
            if o.man.pose == .sit { sat = o }
        }
        #expect(walkedLeft, "he walks toward the table")
        let there = try #require(sat)
        #expect(there.man.place == "tea" && there.man.x == 40 && there.man.frame == 0)
        #expect(there.own == .tea)
    }

    @Test func teaLastsTwoMinutesFromWhenHeSits() throws {
        var r = Self.working()
        let sat = try #require(Self.sits(&r, by: 210))
        var frames = Set<Int>()
        var reading = 0.0, longestRead = 0.0
        while r.t < sat + 120 - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .sit && o.man.place == "tea" && o.own == .tea, "at \(r.t - sat)")
            frames.insert(o.man.frame)
            reading = o.man.frame == 0 ? reading + Self.tick : 0
            longestRead = max(longestRead, reading)
        }
        #expect(frames == [0, 1, 2, 3], "he reads, turns a page and sips: \(frames)")
        #expect(longestRead <= 20, "\(longestRead)")
        let up = r.at(sat + 120 + 2 * Self.tick)
        #expect(up.man.pose != .sit && up.own == nil && up.routine == "day")
        let places = Self.neverSits(&r, until: sat + 120 + 40)
        #expect(places.last == "pier")
        #expect(r.last!.man.pose == .fish)
    }

    @Test func teaComesAgainTenMinutesLater() throws {
        var r = Self.working()
        let first = try #require(Self.sits(&r, by: 210))
        _ = r.at(first + 120 + 2 * Self.tick)
        _ = Self.neverSits(&r, until: 780 - Self.tick / 2)
        let second = try #require(Self.sits(&r, by: 810))
        #expect(second > 780 && r.last!.man.place == "tea" && r.last!.own == .tea)
    }

    @Test func aPauseHeCannotStartIsSkipped() throws {
        // The storm has him at his watch from 170 to 305, past the two minutes the pause due at 180 may start in.
        var r = Self.working()
        _ = r.at(170)
        r.storm = true
        _ = Self.neverSits(&r, until: 305)
        #expect(r.last!.man.pose == .brace)
        r.storm = false
        let places = Self.neverSits(&r, until: 780 - Self.tick / 2)
        #expect(places.last == "pier")
        #expect(Self.sits(&r, by: 810) != nil, "the next one comes")
    }

    /// A pause that comes due while the scene stands still waits for it: the scene moves again twenty seconds into
    /// the two minutes the pause may start in, and he walks to his tea then.
    ///
    /// Step 3 had this as `aPauseDueInAStillSceneIsLost`, which expected no pause before the one at 13:00: a slot due
    /// on an update without everyday motion was taken there and then. The pass of the balcony and the conjuring
    /// changed the rule: a pause that
    /// is due may start any time in its two minutes, and only the end of them loses it
    /// (`aTeaSlotIsGoneWhenItsTwoMinutesAre`).
    @Test func aPauseDueInAStillSceneStartsWhenItMoves() throws {
        var r = Self.working()
        _ = r.at(170)
        r.still = true
        _ = Self.neverSits(&r, until: 200)
        r.still = false
        r.last = nil  // a still scene shows the klump at once where it is wanted; that is no step of its own
        let sat = try #require(Self.sits(&r, by: 240))
        #expect(sat > 200 && r.last!.man.place == "tea" && r.last!.own == .tea)
        // The slot is his now: after the pause there is none until the next one.
        _ = r.at(sat + 120 + 2 * Self.tick)
        #expect(Self.neverSits(&r, until: 780 - Self.tick / 2).last == "pier")
    }

    /// The scene without everyday motion (standing still, or moving in a saver mode or with Reduce Motion) from
    /// before the pause is due at 3:00, through 3:10 and on to 3:40: the slot has its two minutes left, and he goes.
    @Test func aTeaSlotSurvivesAStillMoment() throws {
        for (still, everyday) in [(true, true), (false, false), (true, false)] {
            var r = Self.working()
            _ = r.at(170)
            r.still = still
            r.everyday = everyday
            _ = Self.neverSits(&r, until: 190)
            _ = Self.neverSits(&r, until: 220)
            r.still = false
            r.everyday = true
            r.last = nil  // a still scene shows the klump at once where it is wanted; that is no step of its own
            let sat = try #require(Self.sits(&r, by: 260), "still \(still), everyday \(everyday)")
            #expect(sat > 220 && r.last!.man.place == "tea" && r.last!.own == .tea)
        }
    }

    /// Without everyday motion until 5:01, a second past the two minutes the pause due at 3:00 may start in: the
    /// slot is gone, and the next one comes at 13:00.
    @Test func aTeaSlotIsGoneWhenItsTwoMinutesAre() {
        for (still, everyday) in [(true, true), (false, false), (true, false)] {
            var r = Self.working()
            _ = r.at(170)
            r.still = still
            r.everyday = everyday
            _ = Self.neverSits(&r, until: 301)
            r.still = false
            r.everyday = true
            r.last = nil  // a still scene shows the klump at once where it is wanted; that is no step of its own
            let places = Self.neverSits(&r, until: 780 - Self.tick / 2)
            #expect(places.last == "pier", "still \(still), everyday \(everyday)")
            let next = Self.sits(&r, by: 810)
            #expect(next.map { $0 > 780 } == true, "the next one comes, still \(still), everyday \(everyday)")
        }
    }

    /// He set off for his tea at 3:00 and was on his way at 3:10; the alarm took him from it at 3:30. With the alarm
    /// off and the scene still, and then in everyday motion again at 4:50, the same slot is still open by the clock
    /// and is not his again: a slot begun is taken however it ended.
    @Test func aTeaSlotIsNotTakenTwice() {
        var r = Self.working()
        let walking = r.at(190)
        #expect(walking.own == .tea)
        _ = r.at(210)
        #expect(r.last!.own == .tea)
        r.ask(.asking)
        #expect(r.at(r.t + Self.tick).own == nil)
        _ = Self.neverSits(&r, until: 230)
        r.ask(.none)
        r.still = true
        while r.t < 290 - 1e-9 {
            r.last = nil  // a still scene shows him and the klump at once where they are wanted
            let o = r.at(min(r.t + Self.tick, 290))
            #expect(o.own == nil && o.man.pose != .sit, "at \(r.t)")
        }
        r.still = false
        r.last = nil
        #expect(OwnScripts.teaSlot(worked: 290) == 0, "the slot he went in is still open")
        #expect(Self.neverSits(&r, until: 780 - Self.tick / 2).last == "pier")
        #expect(Self.sits(&r, by: 810) != nil, "the next one comes")
    }

    @Test func noTeaWithoutEverydayMotion() {
        // The saver modes and Reduce Motion (no everyday motion), and a still scene.
        for (still, everyday) in [(false, false), (true, true), (true, false)] {
            var r = Self.working()
            r.still = still
            r.everyday = everyday
            #expect(!Self.anyOwn(&r, until: 310), "still \(still), everyday \(everyday)")
        }
    }

    @Test func noTeaWhileHeSleeps() {
        // A theme whose night has him stand where he stood: his pose is calm, and still nothing starts in his sleep.
        let routine = [RoutineEntry(name: "day", when: DirectorTests.cond("always"), place: "pier", pose: .stand)]
        var doc = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern")
        doc.places["tea"] = Anchor(x: 40, y: 0)
        doc.paths.append(PathEdge(from: "bench", to: "tea", kind: .walk))
        doc.spots = Spots(tea: "tea")
        var asleep = Self.working(doc)
        asleep.asleep = true
        #expect(!Self.anyOwn(&asleep, until: 310))
        #expect(asleep.last!.man.pose == .stand)
        // Awake, the same theme gives him his tea.
        var awake = Self.working(doc)
        #expect(Self.sits(&awake, by: 210) != nil)
    }

    @Test func noTeaWithoutWork() {
        var r = Rig(Self.teaDoc())
        r.everyday = true
        #expect(!Self.anyOwn(&r, until: 400))
    }

    /// At his tea the state names it as his own and no theme's script, and has him leaving his place's props: a
    /// recipe asks for `by:tea`, never `at:tea`.
    @Test func atHisTeaTheStateNamesHisOwn() throws {
        var (r, _) = try Self.sitting()
        let o = r.at(r.t + Self.tick)
        #expect(o.own == .tea && o.script == nil)
        let man = ManState(o)
        #expect(man.own == "tea" && man.leaving && man.pose == "sit" && man.place == "tea" && man.script == nil)
    }

    /// The handoff's `work=4` at launch: the launch's signals are timed on the wall clock (`Debug.sceneSignals`
    /// calls `SceneSignals.parse(_:now:)` with it) while his tea counts the work on the scene's day. With the world
    /// pinned four days before the wall clock, the work began in the scene's future and no tea comes; timed on the
    /// world's own date, it comes at once.
    @Test func workAtLaunchCountsFromTheClockItWasParsedOn() throws {
        let fourDays = 4 * 86_400.0
        var late = Rig(Self.teaDoc())
        late.everyday = true
        late.signals = try SceneSignals.parse("work=4", now: DirectorTests.date(fourDays))
        #expect(!Self.anyOwn(&late, until: 120), "work parsed four days after the world's date starts no tea")
        var onTime = Rig(Self.teaDoc())
        onTime.everyday = true
        onTime.signals = try SceneSignals.parse("work=4", now: DirectorTests.date(0))
        #expect(Self.anyOwn(&onTime, until: 120), "work parsed on the world's date starts his tea")
    }

    @Test func teaWithoutASpotIsWhereHeStands() throws {
        var r = Self.working(DirectorTests.standard())
        let before = r.at(180 - Self.tick / 2)
        #expect(before.man.pose == .fish && !before.leaving)
        let sat = try #require(Self.sits(&r, by: 181))
        while r.t < sat + 120 - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .sit && o.man.place == "pier" && o.man.x == 300, "at \(r.t - sat)")
            #expect(o.leaving, "what the theme hangs on his place is put away")
            #expect(o.own == .tea && o.routine == "tea")
        }
        // What he held at his place comes back with the pause's end.
        let after = r.at(sat + 120 + 2 * Self.tick)
        #expect(after.man.pose == .fish && after.man.place == "pier" && !after.leaving && after.own == nil)
    }

    // MARK: What takes him from it

    @Test func theAlarmTakesHimFromHisTea() throws {
        var (r, _) = try Self.sitting(for: 60)
        r.ask(.asking)
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.routine == "alarm")
        #expect(cut.man.pose != .sit)
        let places = Self.neverSits(&r, until: r.t + 60)
        #expect(places.last == "lantern")
        #expect(r.last!.man.pose == .lantern && r.last!.light == .asking)
        // The pause is over: when the alarm ends he goes back to his day, not to the table.
        r.ask(.none)
        #expect(Self.neverSits(&r, until: r.t + 60).last == "pier")
    }

    /// On his way to the table the pause is his already, and the alarm takes him from the walk the same way.
    @Test func theAlarmTakesHimOnHisWayToTheTable() {
        var r = Self.working()
        let walking = r.at(190)
        #expect(walking.own == .tea && walking.man.pose == .walk && !walking.leaving)
        r.ask(.done)
        #expect(r.at(r.t + Self.tick).own == nil)
        #expect(Self.neverSits(&r, until: r.t + 60).last == "lantern")
        r.ask(.none)
        // The slot is taken: no pause until the next one.
        #expect(Self.neverSits(&r, until: 780 - Self.tick / 2).last == "pier")
    }

    @Test func aCatchCutsInOnHisTea() throws {
        let landing = SceneScript(steps: [
            ScriptStep(seconds: 1, place: "pier", pose: .land, show: ["fish"]),
            ScriptStep(seconds: 1.5, show: ["splash"]),
        ])
        var (r, _) = try Self.sitting(Self.teaDoc(scripts: ["catch": landing]))
        r.signals.lastTenthAt = DirectorTests.date(r.t)
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.man.pose != .sit)
        // He walks to his rod and lands it there, in full.
        var landed = false
        while r.t < 280 {
            let o = r.at(r.t + Self.tick)
            #expect(o.own == nil && o.man.pose != .sit, "at \(r.t)")
            if o.shown.contains("fish") {
                landed = true
                #expect(o.man.place == "pier")
            }
        }
        #expect(landed)
        #expect(r.last!.man.pose == .fish && r.last!.shown.isEmpty)
    }

    @Test func aScheduledEventCutsInOnHisTea() throws {
        let gust = SceneScript(steps: [ScriptStep(seconds: 3, pose: .slip, show: ["leaf"])], schedules: ["gust-9"])
        var (r, _) = try Self.sitting(Self.teaDoc(scripts: ["gust": gust]))
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)]
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.routine == "day")
        #expect(cut.shown == ["leaf"] && cut.man.pose == .slip)
        #expect(Self.neverSits(&r, until: r.t + 40).last == "pier")
    }

    @Test func aCompactionTakesHimFromHisTea() throws {
        let grill = SceneScript(steps: [ScriptStep(seconds: 5, place: "bench", pose: .grill, show: ["grill"])])
        var (r, _) = try Self.sitting(Self.teaDoc(scripts: ["grill": grill]))
        r.signals.compactingSince = DirectorTests.date(r.t)
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.man.pose != .sit)
        _ = Self.neverSits(&r, until: r.t + 10)
        #expect(r.last!.man.place == "bench" && r.last!.man.pose == .grill && r.last!.shown == ["grill"])
    }

    @Test func theStormTakesHimFromHisTea() throws {
        var (r, _) = try Self.sitting()
        r.storm = true
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.routine == "storm")
        #expect(cut.man.pose != .sit)
        // He walks to his watch and is never shown sitting there.
        #expect(Self.neverSits(&r, until: r.t + 90).last == "top")
        #expect(r.last!.man.pose == .brace)
    }

    @Test func threeOClockTakesHimFromHisTea() throws {
        var (r, _) = try Self.sitting()
        r.asleep = true
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.routine == "hammock")
        #expect(cut.man.pose != .sit)
        #expect(Self.neverSits(&r, until: r.t + 30).last == "bench")
        #expect(r.last!.man.pose == .lie)
    }

    /// A key of his routine's track whose script comes due where he sits takes over, within its second of grace.
    @Test func aKeysScriptTakesOverHisOwn() {
        // No tea place: he sits at the pier, where the bite comes at 30 s. He has worked three minutes at 20 s.
        var r = Self.working(DirectorTests.fishingDoc(), since: 20 - OwnScripts.teaFirst)
        let sitting = r.at(29.9)
        #expect(sitting.man.pose == .sit && sitting.man.place == "pier" && sitting.own == .tea)
        let bite = DirectorTests.bobber(&r, from: 29.9, to: 40)
        #expect(bite.first.map { $0 >= 30 && $0 < 30 + Self.tick + 1e-6 } == true, "\(bite.first ?? -1)")
        var after = Self.working(DirectorTests.fishingDoc(), since: 20 - OwnScripts.teaFirst)
        _ = after.at(30 + 2 * Self.tick)
        #expect(after.last!.own == nil && after.last!.man.pose == .look && after.last!.shown == ["bobber"])
        // The bite over, he fishes on: the pause it took is not taken up again.
        _ = Self.neverSits(&after, until: 59)
        #expect(after.last!.man.pose == .fish)
    }

    // MARK: What does not end it

    @Test func aPauseOutlastsTheWork() throws {
        var (r, sat) = try Self.sitting()
        r.signals.workingSince = nil
        while r.t < sat + 120 - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .sit && o.own == .tea, "at \(r.t - sat)")
        }
        #expect(r.at(sat + 120 + 2 * Self.tick).own == nil)
        #expect(Self.neverSits(&r, until: sat + 160).last == "pier")
    }

    @Test func aStillSceneKeepsThePausesClock() throws {
        var (r, sat) = try Self.sitting(for: 60)
        // Still from mid-pause to past its end: while the pause lasts he is as he was.
        r.still = true
        while r.t < sat + 120 - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .sit && o.man.place == "tea" && o.man.x == 40, "at \(r.t - sat)")
        }
        // The script's clock ends it in the still scene, as it ends a theme's script there: he has not moved. (A
        // still scene shows the klump at once where it is wanted then, which is no step of its own for the rig.)
        while r.t < sat + 130 {
            r.last = nil
            let o = r.at(r.t + Self.tick)
            #expect(o.man.x == 40 && o.man.feetRow == 400, "at \(r.t - sat)")
        }
        #expect(r.last!.own == nil)
        // The scene moves again: he walks back to his day.
        r.still = false
        #expect(Self.neverSits(&r, until: sat + 170).last == "pier")
        #expect(r.last!.man.pose == .fish)
    }

    @Test func aResizeMidPauseKeepsHimAtTheTable() throws {
        let doc = Self.teaDoc()
        var (r, sat) = try Self.sitting(doc)
        #expect(r.last!.man.feetRow == 400)
        r.director.resize(DirectorTests.taller(doc))
        r.last = nil  // the window moved under him; that is not a step of his
        let moved = r.at(r.t + Self.tick)
        #expect(moved.man.place == "tea" && moved.man.pose == .sit && moved.own == .tea)
        #expect(moved.man.x == 40 && moved.man.feetRow == 600, "\(moved.man.x), \(moved.man.feetRow)")
        // He sits on there, with no step of his own, until the pause's two minutes are up.
        while r.t < sat + 120 - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .sit && o.man.x == 40 && o.man.feetRow == 600, "at \(r.t - sat)")
        }
        #expect(r.at(sat + 120 + 2 * Self.tick).own == nil)
    }

    // MARK: The mug in his hand

    /// The tea doc with a table at the tea place, which he faces to the left, and three spots at a railing right of
    /// it on walk edges 12 pt apart. The first is not the tea place, and each lies the other way from where he faced
    /// before, so every leg of the pause begins with a turn. The railing's floor (the table and the spots) is left
    /// only by a door of 2 s from its right end to the pier, where his day has him: the table's walk to the bench is
    /// gone, and nothing else stands him on the floor.
    static func railDoc(rail: [RailSpot]? = nil, scripts: [String: SceneScript] = [:]) -> SceneDoc {
        var doc = teaDoc(scripts: scripts)
        doc.paths.removeAll { $0.from == "bench" && $0.to == "tea" }
        for x in [52, 64, 76] { doc.places["rail\(x)"] = Anchor(x: x, y: 0) }
        doc.paths += [
            PathEdge(from: "tea", to: "rail52", kind: .walk), PathEdge(from: "rail52", to: "rail64", kind: .walk),
            PathEdge(from: "rail64", to: "rail76", kind: .walk),
            PathEdge(from: "rail76", to: "pier", kind: .door, seconds: 2),
        ]
        let spots = rail ?? [
            RailSpot(place: "rail64", facingRight: true), RailSpot(place: "rail52", facingRight: false),
            RailSpot(place: "rail76", facingRight: true),
        ]
        doc.spots = Spots(tea: "tea", teaFacingRight: false, rail: spots)
        return doc
    }

    /// The spots with the last at the railing's left end, so that he walks the length of the floor to its door with
    /// the mug when the pause is over.
    static let endsLeft = [
        RailSpot(place: "rail64", facingRight: true), RailSpot(place: "rail76", facingRight: true),
        RailSpot(place: "rail52", facingRight: false),
    ]

    /// The rail doc with the spots `endsLeft` and his day's place moved from the pier to `place`.
    static func railDoc(day place: String) -> SceneDoc {
        var doc = railDoc(rail: endsLeft)
        if let i = doc.routine.firstIndex(where: { $0.name == "day" }) { doc.routine[i].place = place }
        return doc
    }

    /// Ticks a rig in a rail doc through its pause: what was shown from the tick the pause first had him up to the
    /// first tick he is shown pouring, and from that tick (the hand out) to the first tick the pause no longer has him.
    static func railPause(_ doc: SceneDoc = railDoc()) throws -> (before: [DirectorOutput], during: [DirectorOutput]) {
        var r = working(doc)
        var before: [DirectorOutput] = [], during: [DirectorOutput] = []
        while r.t < 420, during.last.map({ $0.own == .tea }) ?? true {
            let o = r.at(r.t + tick)
            if !during.isEmpty || o.man.pose == .pour {
                during.append(o)
            } else if o.own == .tea {
                before.append(o)
            }
        }
        #expect(during.last?.own == nil, "the pause ended by 420 s")
        return (before, during)
    }

    static let mugPoses: Set<ManPose> = [.pour, .cup, .sip, .carry, .hurry]

    /// Ticks to `end`: until the walker first has him inside, every tick he is in sight shows the mug; from that tick
    /// on none does, nor `carry` or `hurry`. When he was first inside, nil if he never was.
    @discardableResult
    static func mugUntilInside(_ r: inout Rig, until end: Double) -> Double? {
        var inside: Double?
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            if inside == nil, o.man.inside { inside = r.t }
            if inside == nil {
                #expect(o.man.hidden || o.mug, "\(o.man.pose) \(o.man.frame) in sight without the mug at \(r.t)")
            } else {
                #expect(!o.mug && o.man.pose != .carry && o.man.pose != .hurry, "\(o.man.pose) with the mug at \(r.t)")
            }
        }
        return inside
    }

    /// Ticks a rail rig until the pause is over and he walks off from his last spot with the mug.
    static func afterPause(_ doc: SceneDoc = railDoc(rail: endsLeft)) throws -> Rig {
        var r = working(doc)
        var poured = false, over = false
        while r.t < 420 {
            let was = r.last
            let o = r.at(r.t + tick)
            if o.man.pose == .pour { poured = true }
            if poured, o.own == nil { over = true }
            if over, o.man.pose == .carry, let was, was.man.x != o.man.x { return r }
        }
        Issue.record("he never walked off with the mug after the pause")
        throw CancellationError()
    }

    /// Ticks a rail rig until he leans with the mug at `place`.
    static func leaning(at place: String, _ doc: SceneDoc = railDoc()) throws -> Rig {
        var r = working(doc)
        while r.t < 420 {
            let o = r.at(r.t + tick)
            if o.man.pose == .cup, o.man.place == place, o.own == .tea { return r }
        }
        Issue.record("he never leaned at \(place)")
        throw CancellationError()
    }

    /// From the first pour frame with the mug until the walker has him inside, every tick in sight shows the mug; from
    /// the tick he is first inside, none does.
    @Test func theMugIsInHisHandUntilHeIsInside() throws {
        var r = Self.working(Self.railDoc())
        while r.t < 300, !(r.last.map { $0.man.pose == .pour && $0.man.frame == 1 } ?? false) { _ = r.at(r.t + Self.tick) }
        #expect(r.last!.mug, "the mug is in his hand from the pour's second frame")
        let start = r.t
        let inside = Self.mugUntilInside(&r, until: start + 180)
        let first = try #require(inside, "he never went in")
        #expect(first - start > 119, "he went in \(first - start) s after the pour")
        #expect(r.last!.man.place == "pier" && r.last!.man.pose == .fish)
    }

    @Test func heCarriesHisMugBetweenTheSpots() throws {
        let during = try Self.railPause().during
        let first = try #require(during.firstIndex { $0.man.pose == .pour && $0.man.frame == 1 })
        var carryFrames = Set<Int>()
        // Each leg from where he stood with the mug: the ticks shown in `carry` before his first step, through his
        // look ahead and his turn, and whether he then moved.
        var legs: [(still: Int, frames: Set<Int>)] = []
        var leg: (still: Int, frames: Set<Int>)?
        for i in first..<during.count {
            let o = during[i], before = during[i - 1]
            #expect(Self.mugPoses.contains(o.man.pose) && o.mug, "\(o.man.pose) \(o.man.frame) at tick \(i)")
            // The tick he arrives on he is at the spot, in its pose.
            let moved = o.man.x != before.man.x && o.man.place == nil
            if moved {
                #expect(o.man.pose == .carry, "\(o.man.pose) as he moves at tick \(i)")
                carryFrames.insert(o.man.frame)
                if let l = leg { legs.append(l) }
                leg = nil
            } else if o.man.pose == .carry, before.man.pose != .carry || leg != nil {
                var l = leg ?? (0, [])
                l.still += 1
                l.frames.insert(o.man.frame)
                leg = l
            }
        }
        #expect(carryFrames == [0, 1], "the walk's frames, with his mug: \(carryFrames)")
        #expect(legs.count == 3, "to each of the three spots: \(legs.count) legs")
        for l in legs {
            #expect(l.still >= 8, "his look and his turn: \(l.still) ticks")
            #expect(l.frames == [0], "\(l.frames)")
        }
        #expect(during.last!.mug, "the mug is still in his hand when the pause is over")
    }

    @Test func heWalksToTheTableWithoutAMug() throws {
        let before = try Self.railPause().before
        #expect(before.contains { $0.man.pose == .walk })
        #expect(before.allSatisfy { !Self.mugPoses.contains($0.man.pose) && !$0.pouring && !$0.mug })
    }

    @Test func heFacesEachSpotItsWay() throws {
        let during = try Self.railPause().during
        let facing = ["rail64": true, "rail52": false, "rail76": true]
        var leaned = Set<String>()
        for o in during {
            if o.man.pose == .pour { #expect(o.man.place == "tea" && o.man.facingRight == false) }
            guard o.man.pose == .cup || o.man.pose == .sip, let place = o.man.place, let way = facing[place] else { continue }
            #expect(o.man.facingRight == way, "at \(place)")
            leaned.insert(place)
        }
        #expect(leaned == Set(facing.keys))
    }

    /// Ticks a rail rig until he carries the mug between the first spot and the second, moving.
    static func midCarry(_ doc: SceneDoc = railDoc()) throws -> Rig {
        var r = working(doc)
        var leaned = false
        while r.t < 420 {
            let was = r.last
            let o = r.at(r.t + tick)
            if o.man.pose == .cup { leaned = true }
            if leaned, o.man.pose == .carry, let was, was.man.x != o.man.x { return r }
        }
        Issue.record("he never carried the mug between two spots")
        throw CancellationError()
    }

    /// Ticks to `end`, expecting the mug and the pause gone on every tick.
    static func noMug(_ r: inout Rig, until end: Double) {
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            #expect(o.own != .tea && !Self.mugPoses.contains(o.man.pose) && !o.pouring && !o.mug, "\(o.man.pose) at \(r.t)")
        }
    }

    /// A compaction (his packing's, or the theme's grill) or a catch ends the pause: he keeps the mug until the
    /// door takes him out of sight, and then does what took him.
    @Test func thePackingAndTheGrillTakeHimWithTheMugOutByTheDoor() throws {
        let grill = SceneScript(steps: [ScriptStep(seconds: 5, place: "bench", pose: .grill, show: ["grill"])])
        let landing = SceneScript(steps: [
            ScriptStep(seconds: 1, place: "pier", pose: .land, show: ["fish"]), ScriptStep(seconds: 1.5, show: ["splash"]),
        ])
        // A compaction where it is his packing's, a compaction where the theme grills, and a catch.
        for (doc, cut) in [
            (Self.railDoc(), "packing"), (Self.railDoc(scripts: ["grill": grill]), "grill"),
            (Self.railDoc(scripts: ["catch": landing]), "catch"),
        ] {
            var r = try Self.midCarry(doc)
            if cut == "catch" {
                r.signals.lastTenthAt = DirectorTests.date(r.t)
            } else {
                r.signals.compactingSince = DirectorTests.date(r.t)
            }
            let taken = r.at(r.t + Self.tick)
            #expect(taken.own == nil && taken.mug, "\(cut): \(taken.man.pose)")
            #expect(Self.mugUntilInside(&r, until: r.t + 40) != nil, "\(cut): he never went in")
            switch cut {
            case "packing": #expect(r.last!.own == .pack && r.last!.man.place == "pier")
            case "grill": #expect(r.last!.man.pose == .grill && r.last!.man.place == "bench")
            default: #expect(r.last!.man.pose == .fish && r.last!.man.place == "pier")
            }
        }
    }

    /// Claude asks while he leans at the spot furthest from the door, and while he walks between two spots: he runs
    /// with the mug (`hurry`, never `run`) until the door takes him in, and comes out running without it.
    @Test func askedMidPauseHeRunsWithTheMug() throws {
        for when in ["leaning", "walking"] {
            var r = when == "leaning" ? try Self.leaning(at: "rail52") : try Self.midCarry()
            r.ask(.asking)
            var hurried = Set<Int>()
            var inside = false, ranOut = false
            let end = r.t + 60
            while r.t < end - 1e-9 {
                let was = r.last!
                let o = r.at(r.t + Self.tick)
                if o.man.inside { inside = true }
                let moved = !o.man.hidden && !was.man.hidden && o.man.x != was.man.x
                if !inside {
                    #expect(o.man.hidden || o.mug, "\(when): \(o.man.pose) without the mug at \(r.t)")
                    #expect(o.man.pose != .run, "\(when): run with the mug at \(r.t)")
                    if moved { #expect(o.man.pose == .hurry, "\(when): \(o.man.pose) as he runs at \(r.t)") }
                    if o.man.pose == .hurry { hurried.insert(o.man.frame) }
                } else {
                    #expect(!o.mug && o.man.pose != .hurry && o.man.pose != .carry, "\(when): \(o.man.pose) at \(r.t)")
                    if moved, o.man.pose == .run { ranOut = true }
                }
            }
            #expect(inside && ranOut, "\(when): in \(inside), ran out \(ranOut)")
            #expect(hurried == [0, 1], "\(when): the run's frames with the mug: \(hurried)")
            #expect(r.last!.man.pose == .lantern && r.last!.light == .asking, "\(when)")
            // The slot is taken: when the alarm ends he goes back to his day, with no mug.
            r.ask(.none)
            Self.noMug(&r, until: r.t + 60)
            #expect(r.last!.man.place == "pier", "\(when)")
        }
    }

    /// The two spots are also joined by a hidden edge, cheaper than the walk between them: with the mug he keeps to
    /// the walk.
    @Test func betweenTheSpotsHeNeverTakesADoor() throws {
        var doc = Self.railDoc()
        doc.paths.append(PathEdge(from: "rail52", to: "rail64", kind: .hidden, seconds: 0.1))
        let during = try Self.railPause(doc).during
        #expect(during.allSatisfy { !$0.man.inside && !$0.man.hidden })
        // Without the mug the hidden edge is his way: on his way to the table from the door he takes it.
        var r = Self.working(doc)
        var tookIt = false
        while r.t < 200, !(r.last.map { $0.man.pose == .pour } ?? false) {
            let o = r.at(r.t + Self.tick)
            if o.man.inside, o.man.x < 70 { tookIt = true }
        }
        #expect(tookIt, "the hidden edge is cheaper than the walk")
    }

    /// A theme's scheduled script with a step that names no place takes him where he stands as he leans: the mug is
    /// gone on its first tick, and when it ends he leaves walking, not carrying.
    @Test func aThemeScriptTakesTheMugWhereHeStands() throws {
        let gust = SceneScript(steps: [ScriptStep(seconds: 3, pose: .brace)], schedules: ["gust-9"])
        var r = try Self.leaning(at: "rail64", Self.railDoc(scripts: ["gust": gust]))
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)]
        let cut = r.at(r.t + Self.tick)
        #expect(cut.man.pose == .brace && !cut.mug && cut.own == nil)
        _ = r.at(r.t + 3)
        var walked = false
        let end = r.t + 20
        while r.t < end - 1e-9 {
            let o = r.at(r.t + Self.tick)
            #expect(!o.mug && o.man.pose != .carry && o.man.pose != .hurry, "\(o.man.pose) at \(r.t)")
            if o.man.pose == .walk { walked = true }
        }
        #expect(walked)
    }

    /// The pause is over and he walks off with the mug; the scene stands still for five minutes; on the next tick
    /// it moves he has no mug.
    @Test func aLongStillAfterThePauseLetsTheMugGo() throws {
        var r = try Self.afterPause()
        #expect(r.last!.mug)
        r.still = true
        let still = r.t
        while r.t < still + 300 { _ = r.at(r.t + 1) }
        r.still = false
        let o = r.at(r.t + Self.tick)
        #expect(!o.mug && o.man.pose != .carry, "\(o.man.pose)")
    }

    /// He walks off with the mug toward a day beyond the door, and the next update comes long after he came out of it
    /// on the other side: he is past the door, walking, and without the mug.
    @Test func anUpdateThatSpansTheWholeDoorLeavesTheMugInside() throws {
        var r = try Self.afterPause(Self.railDoc(day: "bench"))
        #expect(r.last!.mug)
        // A copy of the rig finds when he is out of the door, walking on to the bench.
        var probe = r
        var wentIn = false
        var out: Double?
        while probe.t < r.t + 30, out == nil {
            let o = probe.at(probe.t + Self.tick)
            if o.man.inside { wentIn = true } else if wentIn, !o.man.hidden { out = probe.t }
        }
        let at = try #require(out) + 1
        let o = r.director.update(
            world: DirectorTests.world(at), signals: r.signals, at: at, everyday: true)
        #expect(!o.man.hidden && o.man.place == nil && o.man.x < 300 && !o.mug, "\(o.man.pose) at \(o.man.x)")
        #expect(o.man.pose == .walk, "\(o.man.pose)")
    }

    /// After the pause his day's key names no place, only a pose at the pier beyond the door: he is not settled at the
    /// railing in it with the mug, but goes out by the door first, and is then at the pier as the key has him.
    @Test func aRoutineThatNamesNoPlaceDoesNotSettleHimWithTheMug() throws {
        var doc = Self.railDoc(rail: Self.endsLeft)
        if let i = doc.routine.firstIndex(where: { $0.name == "day" }) {
            doc.routine[i] = RoutineEntry(name: "day", when: DirectorTests.cond("day"), track: "day")
        }
        doc.tracks["day"] = Track(loop: 0, keys: [TrackKey(t: 0, place: "pier", pose: .look)])
        var r = try Self.afterPause(doc)
        #expect(Self.mugUntilInside(&r, until: r.t + 30) != nil, "he never went in")
        #expect(r.last!.man.place == "pier" && r.last!.man.pose == .look, "\(r.last!.man.pose) at \(r.last!.man.place ?? "-")")
    }

    /// A yawn asked for as the pause ends waits until the door has had him: none of his own starts while he has the
    /// mug.
    @Test func hisOwnDoNotStartWhileHeHasTheMug() throws {
        var r = Self.working(Self.railDoc())
        var poured = false
        while r.t < 420 {
            let o = r.at(r.t + Self.tick)
            if o.man.pose == .pour { poured = true }
            if poured, o.own == nil { break }
        }
        r.signals.yawnAt = DirectorTests.date(r.t)
        var inside = false, yawned = false
        let end = r.t + 12
        while r.t < end - 1e-9, !yawned {
            let o = r.at(r.t + Self.tick)
            if o.man.inside { inside = true }
            if o.own == .yawn {
                #expect(inside, "he yawned with the mug at \(r.t)")
                yawned = true
            }
        }
        #expect(yawned, "the yawn came once he had been inside")
    }

    /// The window changes size with the same places while he carries the mug: he still carries it.
    @Test func theMugOutlivesAResize() throws {
        let doc = Self.railDoc()
        var r = try Self.midCarry(doc)
        r.director.resize(DirectorTests.graph(doc))
        let o = r.at(r.t + Self.tick)
        #expect(o.man.pose == .carry && o.mug, "\(o.man.pose)")
    }

    /// The scene stands still while the pot is in his hand and moves again after the pour's time: the pot is told as
    /// in his hand only on ticks he is shown with it, never by the clock.
    @Test func aStillSceneMidPourLeavesNoPotInHisHand() throws {
        var r = Self.working(Self.railDoc())
        while r.t < 260, !(r.last.map { $0.man.pose == .pour && $0.man.frame == 2 } ?? false) { _ = r.at(r.t + Self.tick) }
        #expect(r.last!.pouring, "the pot is in his hand")
        func pots(_ o: DirectorOutput) -> Bool { o.man.pose == .pour && [1, 2].contains(o.man.frame) && !o.man.hidden }
        // Still for four seconds, past the pour's end: the klump is shown at once where it is wanted, which is no
        // step of its own for the rig.
        r.still = true
        let still = r.t
        while r.t < still + 4 {
            r.last = nil
            let o = r.at(r.t + Self.tick)
            #expect(o.pouring == pots(o), "\(o.man.pose) \(o.man.frame) at \(r.t - still)")
        }
        r.still = false
        r.last = nil
        var pouredAgain = false
        while r.t < still + 40 {
            let o = r.at(r.t + Self.tick)
            #expect(o.pouring == pots(o), "\(o.man.pose) \(o.man.frame) at \(r.t - still)")
            if o.pouring { pouredAgain = true }
        }
        #expect(!pouredAgain, "the pour was over while the scene stood still")
    }

    /// One spot, at the table: he pours and leans there without a step, keeps the mug as the pause ends, and the
    /// pause still lasts its two minutes.
    @Test func oneSpotAtTheTableNeverWalks() throws {
        let during = try Self.railPause(Self.railDoc(rail: [RailSpot(place: "tea", facingRight: true)])).during
        let pause = during.dropLast()
        #expect(pause.allSatisfy { $0.man.x == 40 && $0.man.place == "tea" && $0.man.pose != .carry })
        #expect(pause.contains { $0.man.pose == .cup && $0.man.facingRight })
        #expect(pause.last.map { $0.man.pose == .cup && $0.mug } == true)
        #expect(abs(Double(pause.count) * Self.tick - 120) < 2 * Self.tick, "\(Double(pause.count) * Self.tick) s")
    }

    // MARK: The other three: helpers

    /// A rig in everyday motion: by day he fishes at the pier.
    static func everyday(_ doc: SceneDoc = DirectorTests.standard(), seed: UInt64 = 0) -> Rig {
        var r = Rig(doc, seed: seed)
        r.everyday = true
        return r
    }

    /// A rig in everyday motion in the hours after midnight: he stands at the bench.
    static func lateNight(seed: UInt64 = 0) -> Rig {
        var r = everyday(seed: seed)
        r.dark = true
        r.lateNight = true
        return r
    }

    /// Ticks to `end` and returns each stretch one of his own had him: which, from when and for how long.
    static func stretches(_ r: inout Rig, until end: Double) -> [(own: OwnScript, from: Double, seconds: Double)] {
        var found: [(own: OwnScript, from: Double, seconds: Double)] = []
        var open: (own: OwnScript, from: Double)?
        while r.t < end - 1e-9 {
            let own = r.at(min(r.t + tick, end)).own
            if let was = open, was.own != own {
                found.append((was.own, was.from, r.t - was.from))
                open = nil
            }
            if open == nil, let own { open = (own, r.t) }
        }
        if let open { found.append((open.own, open.from, r.t - open.from)) }
        return found
    }

    /// The poses of the three, none of which a theme's routine gives him in these rigs.
    static let ownPoses: Set<ManPose> = [.wave, .yawn, .pack]

    /// Ticks to `end`, expecting that none of his own has him, that he is in none of the three's poses and that his
    /// face is not the yawn's.
    static func noneOfHisOwn(_ r: inout Rig, until end: Double) {
        while r.t < end - 1e-9 {
            let o = r.at(min(r.t + tick, end))
            #expect(o.own == nil, "at \(r.t)")
            #expect(!ownPoses.contains(o.man.pose), "\(o.man.pose) at \(r.t)")
            #expect(o.face != .zz, "at \(r.t)")
        }
    }

    // MARK: The welcome

    @Test func heWavesWhenWelcomed() {
        var r = Self.everyday()
        let before = r.at(10)
        #expect(before.man.pose == .fish && DirectorKlumpTests.underCap(before.klump, before.man) && !before.leaving)
        r.signals.welcomeAt = DirectorTests.date(10)
        while r.t < 11.5 - Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .wave && o.man.place == "pier" && o.man.x == 300, "at \(r.t)")
            #expect(o.own == .welcome && o.routine == "welcome", "at \(r.t)")
            #expect(o.leaving, "what he held is put away for the wave, at \(r.t)")
            // The klump is under his cap through the wave: nothing startles it.
            #expect(DirectorKlumpTests.underCap(o.klump, o.man), "at \(r.t): \(o.klump)")
        }
        let after = r.at(11.5 + 2 * Self.tick)
        #expect(after.man.pose == .fish && after.man.place == "pier" && after.own == nil && after.routine == "day")
        #expect(!after.leaving, "what he held comes back")
        #expect(DirectorKlumpTests.underCap(after.klump, after.man))
        #expect(after.faceSince == 0)
    }

    /// What he does where he stands he does facing as he stood, the klump under his cap: a theme whose day has him
    /// fish facing left.
    @Test func heWavesAndYawnsFacingAsHeStood() {
        var routine = DirectorTests.routine
        let day = routine.firstIndex { $0.name == "day" }!
        routine[day].facingRight = false
        let doc = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern")
        for own in [OwnScript.welcome, .yawn, .pack] {
            var r = Self.everyday(doc)
            let before = r.at(10)
            #expect(before.man.pose == .fish && !before.man.facingRight)
            switch own {
            case .welcome: r.signals.welcomeAt = DirectorTests.date(10)
            case .yawn: r.signals.yawnAt = DirectorTests.date(10)
            default: r.signals.compactingSince = DirectorTests.date(10)
            }
            while r.t < 11.5 - Self.tick {
                let o = r.at(r.t + Self.tick)
                #expect(o.own == own && !o.man.facingRight, "\(own) at \(r.t)")
                #expect(DirectorKlumpTests.underCap(o.klump, o.man), "\(own) at \(r.t): \(o.klump)")
            }
        }
    }

    @Test func theKlumpStaysUnderHisCapInTheWet() {
        var r = Self.everyday()
        r.wet = true
        #expect(r.at(10).klump.hidden)
        r.signals.welcomeAt = DirectorTests.date(10)
        while r.t < 11.5 - Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .wave && o.own == .welcome, "at \(r.t)")
            #expect(o.klump.hidden && o.klump.pose != .hop, "at \(r.t)")
        }
    }

    /// The rig's man sent walking from the pier to the bench by nightfall at 20 s, a welcome asked for at `asked`
    /// seconds before he stands there (nil: none), ticked to the tick he stands at the bench: the rig and that time.
    static func walkingToTheBench(welcomed asked: Double? = nil, arrives: Double? = nil) -> (rig: Rig, arrives: Double) {
        var r = everyday()
        _ = r.at(20)
        r.dark = true
        while r.t < 60 {
            if let asked, let arrives, r.signals.welcomeAt == nil, r.t >= arrives - asked - 1e-9 {
                r.signals.welcomeAt = DirectorTests.date(r.t)
            }
            let o = r.at(r.t + tick)
            if o.man.place == "bench", o.man.pose != .walk { break }
            #expect(o.own == nil, "at \(r.t)")
        }
        return (r, r.t)
    }

    @Test func aWelcomeWaitsTenSecondsThenIsDropped() {
        let arrives = Self.walkingToTheBench().arrives
        #expect(arrives > 32 && arrives < 60, "he walks for more than eleven seconds: \(arrives)")
        // Asked for 11 s before he stands calmly again: there is none.
        var late = Self.walkingToTheBench(welcomed: 11, arrives: arrives).rig
        #expect(late.signals.welcomeAt != nil)
        Self.noneOfHisOwn(&late, until: arrives + 30)
        #expect(late.last!.man.pose == .stand && late.last!.man.place == "bench")
        // Asked for 8 s before: he waves as soon as he stands there.
        var soon = Self.walkingToTheBench(welcomed: 8, arrives: arrives).rig
        let waves = Self.stretches(&soon, until: arrives + 30)
        #expect(waves.map(\.own) == [.welcome])
        #expect(waves.first.map { $0.from - arrives <= 3 * Self.tick } == true, "\(waves)")
    }

    @Test func noWelcomeAsleepNorInTheMorningAfter() {
        // A theme whose night has him stand where he stood: his pose is calm, and still nothing starts in his sleep.
        let routine = [RoutineEntry(name: "day", when: DirectorTests.cond("always"), place: "pier", pose: .stand)]
        let doc = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern")
        var r = Self.everyday(doc)
        r.asleep = true
        _ = r.at(5)
        r.signals.welcomeAt = DirectorTests.date(5)
        Self.noneOfHisOwn(&r, until: 7)
        // He wakes two seconds on, well inside the ten a welcome waits: it was dropped when it came.
        r.asleep = false
        Self.noneOfHisOwn(&r, until: 40)
        // Awake, the same theme has him wave.
        var awake = Self.everyday(doc)
        _ = awake.at(5)
        awake.signals.welcomeAt = DirectorTests.date(5)
        #expect(Self.stretches(&awake, until: 40).map(\.own) == [.welcome])
    }

    @Test func theSameWelcomeIsPlayedOnce() {
        var r = Self.everyday()
        _ = r.at(10)
        r.signals.welcomeAt = DirectorTests.date(10)
        let first = Self.stretches(&r, until: 40)
        #expect(first.map(\.own) == [.welcome])
        #expect(first.first.map { abs($0.seconds - 1.5) <= Self.tick + 1e-6 } == true, "\(first)")
        // Asked again, he waves again.
        r.signals.welcomeAt = DirectorTests.date(40)
        #expect(Self.stretches(&r, until: 60).map(\.own) == [.welcome])
    }

    /// A welcome asked for while the scene stands still, or moves without everyday motion, waits its ten seconds
    /// like any welcome he cannot start: you are back at the Mac, and the scene moves a moment later.
    @Test func aWelcomeWaitsTenSecondsForTheSceneToMove() {
        for (still, everyday) in [(true, true), (false, false), (true, false)] {
            var r = Self.everyday()
            _ = r.at(9)
            r.still = still
            r.everyday = everyday
            _ = r.at(10)
            r.signals.welcomeAt = DirectorTests.date(10)
            Self.noneOfHisOwn(&r, until: 15)
            // The scene moves 5 s after it was asked for: he waves.
            r.still = false
            r.everyday = true
            r.last = nil  // a still scene shows the klump at once where it is wanted; that is no step of its own
            let waves = Self.stretches(&r, until: 40)
            #expect(waves.map(\.own) == [.welcome], "still \(still), everyday \(everyday)")
            #expect(waves.first.map { $0.from - 15 <= 2 * Self.tick } == true, "\(waves)")
        }
    }

    @Test func aWelcomeStillForElevenSecondsIsDropped() {
        for (still, everyday) in [(true, true), (false, false)] {
            var r = Self.everyday()
            _ = r.at(9)
            r.still = still
            r.everyday = everyday
            _ = r.at(10)
            r.signals.welcomeAt = DirectorTests.date(10)
            Self.noneOfHisOwn(&r, until: 21)
            r.still = false
            r.everyday = true
            r.last = nil
            Self.noneOfHisOwn(&r, until: 60)
        }
    }

    /// Asked for in a still scene while he sleeps, it is dropped at once: he wakes and the scene moves two
    /// seconds on, well inside its ten, and nothing plays.
    @Test func noWelcomeFromAStillSceneInHisSleep() {
        let routine = [RoutineEntry(name: "day", when: DirectorTests.cond("always"), place: "pier", pose: .stand)]
        let doc = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern")
        var r = Self.everyday(doc)
        r.asleep = true
        _ = r.at(4)
        r.still = true
        _ = r.at(5)
        r.signals.welcomeAt = DirectorTests.date(5)
        Self.noneOfHisOwn(&r, until: 7)
        r.asleep = false
        r.still = false
        r.last = nil
        Self.noneOfHisOwn(&r, until: 40)
    }

    /// A yawn asked for keeps the other rule: one that comes while the scene stands still is gone.
    @Test func aYawnAskedForInAStillSceneIsLost() {
        var r = Self.everyday()
        _ = r.at(9)
        r.still = true
        _ = r.at(10)
        r.signals.yawnAt = DirectorTests.date(10)
        Self.noneOfHisOwn(&r, until: 12)
        r.still = false
        r.last = nil
        Self.noneOfHisOwn(&r, until: 40)
    }

    // MARK: The yawn

    @Test func theYawnsOfANightComeFiveToTenMinutesApart() {
        for seed in [UInt64(0), 1, 77, 123_456] {
            let starts = (1...40).map { OwnScripts.yawnStart($0, seed: seed) }
            #expect(starts[0] >= 375 && starts[0] <= 525)
            for (a, b) in zip(starts, starts.dropFirst()) { #expect(b - a >= 300 && b - a <= 600, "\(b - a)") }
            #expect(OwnScripts.yawnDue(at: starts[2], seed: seed) == 3)
            #expect(OwnScripts.yawnDue(at: starts[2] + 10, seed: seed) == 3)
            #expect(OwnScripts.yawnDue(at: starts[2] + 10.1, seed: seed) == nil)
            #expect(OwnScripts.yawnDue(at: starts[2] - 0.1, seed: seed) == nil)
        }
        #expect(OwnScripts.yawnDue(at: 0, seed: 0) == nil && OwnScripts.yawnDue(at: .nan, seed: 0) == nil)
    }

    @Test func heYawnsLateWhenYouType() {
        var r = Self.lateNight()
        var starts: [Double] = [], lengths: [Double] = []
        var yawned = false
        while r.t < 1200 {
            // You type on: the windows are told once a minute.
            r.signals.typedAt = DirectorTests.date((r.t / 60).rounded(.down) * 60)
            let o = r.at(r.t + Self.tick)
            let yawns = o.man.pose == .yawn
            #expect(yawns == (o.own == .yawn), "at \(r.t)")
            #expect(yawns == (o.face == .zz), "`zz` is on his screen while he yawns and never else, at \(r.t)")
            if yawns {
                #expect(o.leaving && o.man.place == "bench" && o.routine == "yawn", "at \(r.t)")
            } else {
                #expect(o.man.pose == .stand || r.t < 1, "at \(r.t)")
                #expect(o.own == nil && o.faceSince == 0, "at \(r.t)")
            }
            if yawns, !yawned { starts.append(r.t) }
            if !yawns, yawned { lengths.append(r.t - starts.last!) }
            yawned = yawns
        }
        #expect(starts.count == 2 || starts.count == 3, "\(starts)")
        for (a, b) in zip(starts, starts.dropFirst()) { #expect(b - a >= 300, "\(starts)") }
        #expect(lengths.count == starts.count)
        for length in lengths { #expect(abs(length - 1.5) <= Self.tick + 1e-6, "\(length)") }
    }

    @Test func aYawnAskedForPlaysAtNoon() {
        var r = Self.everyday()
        #expect(r.at(10).man.pose == .fish)
        r.signals.yawnAt = DirectorTests.date(10)
        var frames: [Int] = []
        var ticks: [Int: Int] = [:], twoZs: [Int: Int] = [:]
        while r.t < 11.5 - Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .yawn && o.man.place == "pier" && o.own == .yawn && o.face == .zz, "at \(r.t)")
            if frames.last != o.man.frame { frames.append(o.man.frame) }
            ticks[o.man.frame, default: 0] += 1
            twoZs[o.man.frame, default: 0] += ManSprites.faceFrame(.zz, at: r.t - o.faceSince)
        }
        #expect(frames == [0, 1, 2], "the breath in, wide, settling")
        // The breath in and the settling show the one z, whole there; the wide frame, where his hand covers most
        // of the one z, shows the two for 2/3 s of its 0.9 s, from the tick his mouth opens.
        #expect(twoZs[0] == 0 && twoZs[2] == 0)
        #expect((ticks[1] ?? 0) >= 21 && (twoZs[1] ?? 0) >= 16, "\(ticks) \(twoZs)")
        let after = r.at(11.5 + 2 * Self.tick)
        #expect(after.man.pose == .fish && after.own == nil && after.face != .zz && after.faceSince == 0)
        // It is played once.
        Self.noneOfHisOwn(&r, until: 40)
    }

    @Test func noYawnWithoutTyping() {
        let due = OwnScripts.yawnStart(1, seed: 0)
        // Your last key was 301 s before the yawn is due, and 311 s when its ten seconds are up.
        var quiet = Self.lateNight()
        quiet.signals.typedAt = DirectorTests.date(due - 301)
        Self.noneOfHisOwn(&quiet, until: due + 20)
        // No key at all.
        var silent = Self.lateNight()
        Self.noneOfHisOwn(&silent, until: due + 20)
        // A key 280 s before it: he yawns.
        var typing = Self.lateNight()
        typing.signals.typedAt = DirectorTests.date(due - 280)
        #expect(Self.stretches(&typing, until: due + 20).map(\.own) == [.yawn])
    }

    @Test func noYawnBeforeMidnight() {
        let due = OwnScripts.yawnStart(1, seed: 0)
        var r = Self.lateNight()
        r.lateNight = false
        r.signals.typedAt = DirectorTests.date(due - 30)
        Self.noneOfHisOwn(&r, until: due + 20)
    }

    /// A yawn due half a second before three: he is never shown yawning in his hammock.
    @Test func noYawnAsleepAtThree() {
        let due = OwnScripts.yawnStart(1, seed: 0)
        var r = Self.lateNight()
        r.signals.typedAt = DirectorTests.date(due - 30)
        #expect(r.at(due + 0.5).man.pose == .yawn)
        r.asleep = true
        r.lateNight = false
        Self.noneOfHisOwn(&r, until: due + 30)
        #expect(r.last!.man.pose == .lie && r.last!.routine == "hammock")
        // One due as he falls asleep does not start.
        var asleep = Self.lateNight()
        asleep.signals.typedAt = DirectorTests.date(due - 30)
        _ = asleep.at(due - 1)
        asleep.asleep = true
        Self.noneOfHisOwn(&asleep, until: due + 30)
    }

    @Test func hisBinocularsAreAwayForTheYawn() {
        var r = Self.everyday()
        #expect(!r.at(10).leaving)
        r.signals.yawnAt = DirectorTests.date(10)
        while r.t < 11.5 - Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.leaving && o.man.pose == .yawn, "at \(r.t)")
        }
        let after = r.at(11.5 + 2 * Self.tick)
        #expect(!after.leaving && after.man.pose == .fish && after.man.place == "pier")
    }

    // MARK: The packing

    static let grill = SceneScript(steps: [ScriptStep(seconds: 5, place: "bench", pose: .grill, show: ["grill"])])

    /// A rig whose man grills at the bench through a compaction from 10 s that ends at `ends`: the embers are out
    /// three seconds after it.
    static func grilling(until ends: Double = 40) -> Rig {
        var r = everyday(DirectorTests.standard(scripts: ["grill": grill]))
        _ = r.at(10)
        r.signals.compactingSince = DirectorTests.date(10)
        _ = r.at(ends)
        r.signals.compactedAt = DirectorTests.date(ends)
        return r
    }

    @Test func hePacksWhenTheEmbersAreOut() throws {
        var r = Self.grilling()
        #expect(r.last!.man.pose == .grill && r.last!.man.place == "bench")
        var began: Double?
        while began == nil, r.t < 45 {
            let o = r.at(r.t + Self.tick)
            if o.man.pose == .grill {
                #expect(o.own == nil && o.shown == ["grill"], "at \(r.t)")
            } else {
                // The update the grill ends is the one he begins to pack on, where it left him.
                began = r.t
                #expect(o.man.pose == .pack && o.own == .pack && o.shown.isEmpty)
            }
        }
        let from = try #require(began)
        #expect(abs(from - 43) <= Self.tick + 1e-6, "\(from)")
        var frames: [Int] = []
        while r.t < from + 5 - 2 * Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose == .pack && o.man.place == "bench" && o.man.x == 100, "at \(r.t - from)")
            #expect(o.own == .pack && o.routine == "pack" && o.leaving, "at \(r.t - from)")
            // He puts things in the jar, frames 0 and 1 by turns, for 4 s, and ties it shut for the last.
            let elapsed = r.t - from
            if elapsed > 4 + Self.tick { #expect(o.man.frame == 2, "at \(elapsed)") }
            if elapsed < 4 - Self.tick { #expect(o.man.frame < 2, "at \(elapsed)") }
            if frames.last != o.man.frame { frames.append(o.man.frame) }
        }
        #expect(frames == [0, 1, 0, 1, 0, 1, 0, 1, 2], "\(frames)")
        // Then his day has him again.
        _ = r.at(from + 5 + 2 * Self.tick)
        Self.noneOfHisOwn(&r, until: from + 40)
        #expect(r.last!.man.place == "pier" && r.last!.man.pose == .fish)
    }

    @Test func noPackingWhenTheAlarmHasHimThen() {
        var r = Self.grilling()
        _ = r.at(41)
        r.ask(.asking)
        Self.noneOfHisOwn(&r, until: 80)
        #expect(r.last!.man.place == "lantern")
        // Nor afterwards: it never waits.
        r.ask(.none)
        Self.noneOfHisOwn(&r, until: 120)
    }

    @Test func noPackingInAStillScene() {
        // A still scene as the embers go out, and a scene that moves without everyday motion.
        for (still, everyday) in [(true, true), (false, false)] {
            var r = Self.grilling()
            _ = r.at(41)
            r.still = still
            r.everyday = everyday
            while r.t < 45 {
                // A still scene shows the klump at once where it is wanted, which is no step of its own.
                if still { r.last = nil }
                Self.noneOfHisOwn(&r, until: r.t + Self.tick)
            }
            r.still = false
            r.everyday = true
            r.last = nil
            Self.noneOfHisOwn(&r, until: 80)
        }
    }

    /// A compaction long under way when he first sees it, past the grill's steps, and over before he is at the grill:
    /// the embers go out while he walks, and he does not pack.
    @Test func noPackingWhenHeIsNotAtRestThen() {
        var r = Self.everyday(DirectorTests.standard(scripts: ["grill": Self.grill]))
        _ = r.at(10)
        r.signals.compactingSince = DirectorTests.date(0)
        _ = r.at(12)
        r.signals.compactedAt = DirectorTests.date(12)
        #expect(r.last!.man.pose == .walk)
        Self.noneOfHisOwn(&r, until: 60)
    }

    /// The embers go out while he still looks toward the grill's place, before the grill ever had him (you came to
    /// a tab whose compaction had just ended): he does not pack where he stands.
    @Test func noPackingWhenTheGrillNeverHadHim() {
        var r = Self.everyday(DirectorTests.standard(scripts: ["grill": Self.grill]))
        #expect(r.at(10).man.pose == .fish)
        r.signals.compactingSince = DirectorTests.date(5)
        r.signals.compactedAt = DirectorTests.date(7.2)
        // The embers have 0.2 s left, inside his 0.3 s look toward the bench.
        let looking = r.at(10 + 2 * Self.tick)
        #expect(looking.man.place == "pier" && looking.man.pose != .walk && looking.own == nil)
        Self.noneOfHisOwn(&r, until: 40)
        #expect(r.last!.man.place == "pier" && r.last!.man.pose == .fish)
    }

    /// The same when the alarm lets go of him a moment before the embers are out: no packing at the lantern.
    @Test func noPackingAtTheLantern() {
        // The alarm has him at the lantern through the compaction's end and lets him go 0.1 s before the embers
        // are out: the grill's step looks toward its bench from the lantern, and has never had him.
        var r = Self.everyday(DirectorTests.standard(scripts: ["grill": Self.grill]))
        _ = r.at(10)
        r.signals.compactingSince = DirectorTests.date(10)
        _ = r.at(15)
        r.ask(.asking)
        _ = r.at(40)
        r.signals.compactedAt = DirectorTests.date(40)
        _ = r.at(42.9)
        #expect(r.last!.man.pose == .lantern && r.last!.man.place == "lantern")
        r.ask(.none)
        Self.noneOfHisOwn(&r, until: 80)
    }

    /// A compaction a still scene saw from its start to its embers showed him no step of the grill. A still scene
    /// is updated only when a signal changes: once as the compaction begins and once as it ends. When the scene
    /// moves again just after the embers went out, he is where his day has him and packs nothing there.
    @Test func noPackingAfterAGrillAStillSceneNeverShowedHim() {
        var r = Self.everyday(DirectorTests.standard(scripts: ["grill": Self.grill]))
        #expect(r.at(10).man.pose == .fish)
        r.still = true
        r.signals.compactingSince = DirectorTests.date(10)
        r.last = nil
        _ = r.at(10 + Self.tick)
        r.t = 20
        r.signals.compactedAt = DirectorTests.date(20)
        r.last = nil
        _ = r.at(20 + Self.tick)
        // Nothing more until the scene moves, half a second after the embers went out.
        r.t = 23.5
        r.still = false
        r.last = nil
        Self.noneOfHisOwn(&r, until: 60)
        #expect(r.last!.man.pose != .pack)
    }

    /// A new round of the packing is a start: without everyday motion he finishes the round under way and starts
    /// no other.
    @Test func noNewRoundOfPackingWithoutEverydayMotion() {
        var r = Self.everyday()
        _ = r.at(10)
        r.signals.compactingSince = DirectorTests.date(10)
        #expect(r.at(21).own == .pack)
        r.everyday = false
        // The round that began at 20 s runs to 25 s.
        while r.t < 25 - Self.tick {
            let o = r.at(r.t + Self.tick)
            #expect(o.own == .pack && o.man.pose == .pack, "at \(r.t)")
        }
        _ = r.at(25 + 3 * Self.tick)
        Self.noneOfHisOwn(&r, until: 40)
        // In everyday motion again, and the compaction still on, he packs again.
        r.everyday = true
        #expect(r.at(41).own == .pack)
    }

    @Test func aThemeThatNamesNoCompactionPacksThroughIt() {
        var r = Self.everyday()
        #expect(!DirectorTests.standard().namesCompacting)
        #expect(r.at(10).man.pose == .fish)
        r.signals.compactingSince = DirectorTests.date(10)
        var frames = Set<Int>()
        func packs(_ o: DirectorOutput, _ t: Double) {
            #expect(o.man.pose == .pack && o.man.place == "pier" && o.man.x == 300, "at \(t)")
            #expect(o.own == .pack && o.routine == "pack" && o.leaving, "at \(t)")
        }
        // Through the compaction, the steps starting over with no tick of his day between them.
        while r.t < 40 {
            let o = r.at(r.t + Self.tick)
            packs(o, r.t)
            frames.insert(o.man.frame)
        }
        #expect(frames == [0, 1, 2])
        // And for eight seconds after its end.
        r.signals.compactedAt = DirectorTests.date(40)
        while r.t < 48 - 2 * Self.tick { packs(r.at(r.t + Self.tick), r.t) }
        let after = r.at(48 + 2 * Self.tick)
        #expect(after.man.pose == .fish && after.own == nil && !after.leaving)
        Self.noneOfHisOwn(&r, until: 80)
    }

    @Test func aThemeWithItsOwnCompactionSceneAndNoGrillDoesNotPack() {
        var routine = DirectorTests.routine
        routine.insert(
            RoutineEntry(name: "compacting", when: DirectorTests.cond("compacting"), place: "bench", pose: .look), at: 0)
        let doc = DirectorTests.doc(
            places: DirectorTests.places, paths: DirectorTests.paths, routine: routine, alarmPlace: "lantern")
        #expect(doc.namesCompacting)
        var r = Self.everyday(doc)
        _ = r.at(15)
        r.signals.compactingSince = DirectorTests.date(15)
        Self.noneOfHisOwn(&r, until: 50)
        #expect(r.last!.man.place == "bench" && r.last!.man.pose == .look && r.last!.routine == "compacting")
        r.signals.compactedAt = DirectorTests.date(50)
        Self.noneOfHisOwn(&r, until: 90)
    }

    @Test func aDocNamesCompactingByItsGrillOrAnAtom() {
        let plain = DirectorTests.standard()
        #expect(!plain.namesCompacting)
        #expect(DirectorTests.standard(scripts: ["grill": Self.grill]).namesCompacting)
        #expect(!DirectorTests.standard(scripts: ["catch": Self.grill]).namesCompacting)
        let when = DirectorTests.cond("day", "not-compacting")
        var item = plain
        item.layers = [
            LayerDoc(name: "things", kind: .sprites, cadence: 1, items: [LayerItem(id: "kettle", sprite: "kettle", when: when)])
        ]
        #expect(item.namesCompacting)
        item.layers[0].items[0].when = DirectorTests.cond("day")
        #expect(!item.namesCompacting)
        for params in [
            EngineParams.fire(FireParams(when: when)), .fire(FireParams(smoke: SmokeParams(when: when))),
            .smoke(SmokeParams(when: when)),
        ] {
            var engine = plain
            engine.layers = [LayerDoc(name: "fire", kind: .fire, cadence: 1, params: params)]
            #expect(engine.namesCompacting, "\(params)")
        }
    }

    // MARK: More than one, and what takes him from them

    @Test func whenTwoAreDueTheStrongerGoesFirst() throws {
        var r = Self.working()
        _ = r.at(180 - Self.tick / 2)
        r.signals.welcomeAt = DirectorTests.date(r.t)
        // The welcome and the tea break are due on the same update: he waves, and then goes for his tea, whose two
        // minutes of grace still hold.
        var order: [OwnScript] = []
        while r.t < 186 {
            if let own = r.at(r.t + Self.tick).own, order.last != own { order.append(own) }
        }
        #expect(order == [.welcome, .tea])
        // A yawn asked for while he has his tea is dropped: its ten seconds pass at the table.
        let sat = try #require(Self.sits(&r, by: 215))
        r.signals.yawnAt = DirectorTests.date(r.t)
        while r.t < sat + 160 {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose != .yawn && o.own != .yawn && o.face != .zz, "at \(r.t)")
        }
        #expect(r.last!.man.place == "pier" && r.last!.own == nil)
    }

    /// In a theme with no scene of its own for a compaction, the compaction takes him from his tea all the same:
    /// he goes back to his day and packs there while it lasts.
    @Test func aCompactionTakesHimFromHisTeaInAThemeWithoutAGrill() throws {
        var (r, _) = try Self.sitting()
        r.signals.compactingSince = DirectorTests.date(r.t)
        let cut = r.at(r.t + Self.tick)
        #expect(cut.own == nil && cut.man.pose != .sit)
        var packedAt: String?
        let end = r.t + 60
        while r.t < end {
            let o = r.at(r.t + Self.tick)
            #expect(o.man.pose != .sit && (o.own == nil || o.own == .pack), "at \(r.t)")
            if o.own == .pack { packedAt = o.man.place }
        }
        #expect(packedAt == "pier" && r.last!.own == .pack)
    }

    /// Each of the three under way, and each thing of the theme's that wants him: on the next tick none of his own
    /// has him, he is not in its pose, and `zz` is off his screen.
    @Test func whateverTakesHimFromHisTeaTakesHimFromTheOthers() {
        let gust = SceneScript(steps: [ScriptStep(seconds: 3, pose: .slip, show: ["leaf"])], schedules: ["gust-9"])
        let landing = SceneScript(steps: [ScriptStep(seconds: 1, place: "pier", pose: .land, show: ["fish"])])
        let doc = DirectorTests.standard(scripts: ["gust": gust, "catch": landing])
        for own in [OwnScript.welcome, .yawn, .pack] {
            for cut in ["alarm", "storm", "sleep", "event", "catch"] {
                var r = Self.everyday(doc)
                _ = r.at(10)
                switch own {
                case .welcome: r.signals.welcomeAt = DirectorTests.date(10)
                case .yawn: r.signals.yawnAt = DirectorTests.date(10)
                default: r.signals.compactingSince = DirectorTests.date(10)
                }
                let under = r.at(10.5)
                #expect(under.own == own && Self.ownPoses.contains(under.man.pose), "\(own)")
                switch cut {
                case "alarm": r.ask(.asking)
                case "storm": r.storm = true
                case "sleep": r.asleep = true
                case "event": r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)]
                default: r.signals.lastTenthAt = DirectorTests.date(r.t)
                }
                let taken = r.at(r.t + Self.tick)
                #expect(taken.own == nil && !Self.ownPoses.contains(taken.man.pose), "\(own), \(cut)")
                #expect(taken.face != .zz, "\(own), \(cut)")
                switch cut {
                case "alarm": #expect(taken.routine == "alarm")
                case "event": #expect(taken.man.pose == .slip && taken.shown == ["leaf"], "\(own)")
                case "catch": #expect(taken.man.pose == .land && taken.shown == ["fish"], "\(own)")
                default: break
                }
                // What lasts keeps him: the alarm, the storm and his sleep. (A compaction that goes on has him
                // pack again once a gust or a catch is over, which is its rule and not a wave or a yawn's.)
                if ["alarm", "storm", "sleep"].contains(cut) { Self.noneOfHisOwn(&r, until: 60) }
                if own != .pack { Self.noneOfHisOwn(&r, until: 60) }
            }
        }
    }
}
