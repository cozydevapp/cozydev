import Foundation
import Testing
@testable import CozyCore

@Suite struct DirectorTests {
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    static func world(
        _ t: Double, dark: Bool = false, wind: Double = 3, storm: Bool = false, events: [ActiveEvent] = [],
        iss: Bool = false, asleep: Bool = false, wet: Bool = false, lateNight: Bool = false,
        snowIsRain: Bool = false, snow: Bool = false
    ) -> WorldSnapshot {
        let pos = SkyPosition(elevation: dark ? -20 : 30, azimuth: 180)
        var world = WorldSnapshot(
            date: base.addingTimeInterval(t), sun: pos, arc: nil,
            moon: MoonState(position: SkyPosition(elevation: -10, azimuth: 0), illumination: 0.3, isWaxing: true),
            nightness: dark ? 1 : 0, sky: wet ? .rain : snow ? .snow : .clear, greyness: 0, cover: 0.3, temperature: 10, wind: wind,
            precipitation: 0, storm: storm, stormAmount: storm ? 1 : 0, aurora: 0, events: events, skyDays: [],
            occasion: nil, activity: asleep ? .sleep : .work, rainbow: false, comet: nil,
            iss: iss ? ISSPass(position: pos, trail: pos) : nil, fullMoon: false)
        world.lateNight = lateNight
        world.snowIsRain = snowIsRain
        return world
    }

    static func date(_ t: Double) -> Date { base.addingTimeInterval(t) }

    static func cond(_ atoms: String...) -> StateCondition { StateCondition(all: atoms) }

    static func doc(
        places: [String: Anchor], paths: [PathEdge], routine: [RoutineEntry], alarmPlace: String,
        tracks: [String: Track] = [:], scripts: [String: SceneScript] = [:], schedules: [SlotSchedule] = []
    ) -> SceneDoc {
        SceneDoc(
            name: "t", title: "t", author: "t", version: "1", license: "MIT", horizon: 0.3, rim: [],
            palettes: [:], places: places, paths: paths, tracks: tracks, schedules: schedules, routine: routine,
            alarm: AlarmSpec(place: alarmPlace, pose: .lantern, beamLayer: "beam"), scripts: scripts, layers: [])
    }

    // bench - pier - lantern, lantern = door (4 s) = top
    static let places: [String: Anchor] = [
        "bench": Anchor(x: 100, y: 0), "pier": Anchor(x: 300, y: 0), "lantern": Anchor(x: 700, y: 0),
        "top": Anchor(x: 760, y: 80),
    ]
    static let paths: [PathEdge] = [
        PathEdge(from: "bench", to: "pier", kind: .walk), PathEdge(from: "pier", to: "lantern", kind: .walk),
        PathEdge(from: "lantern", to: "top", kind: .door, seconds: 4),
    ]
    // Lighthouse's order
    static let routine: [RoutineEntry] = [
        RoutineEntry(name: "storm", when: cond("storm"), place: "top", pose: .brace),
        RoutineEntry(name: "surf", when: cond("windAtLeast:9"), place: "bench", pose: .surf),
        RoutineEntry(name: "hammock", when: cond("asleep"), place: "bench", pose: .lie),
        RoutineEntry(name: "day", when: cond("day"), place: "pier", pose: .fish),
        RoutineEntry(name: "aurora", when: cond("aurora"), place: "bench", pose: .look),
        RoutineEntry(name: "fullMoon", when: cond("fullMoon"), place: "bench", pose: .gaze),
        RoutineEntry(name: "night", when: cond("dark"), place: "bench", pose: .stand),
    ]
    static func standard(scripts: [String: SceneScript] = [:], schedules: [SlotSchedule] = []) -> SceneDoc {
        doc(places: places, paths: paths, routine: routine, alarmPlace: "lantern", scripts: scripts, schedules: schedules)
    }
    static func graph(_ d: SceneDoc, width: Int = 960, height: Int = 600, horizonRow: Int = 400) -> PlaceGraph {
        PlaceGraph(doc: d, width: width, height: height, horizonRow: horizonRow)
    }

    static func near(_ p: ManPlacement, _ q: ManPlacement) -> Bool {
        max(abs(p.x - q.x), abs(p.feetRow - q.feetRow)) <= 2
    }

    /// A director stepped a tick at a time, checking Walker's invariants on every tick.
    struct Rig {
        var director: Director
        var t = 0.0
        var last: DirectorOutput?
        var signals = SceneSignals()
        var dark = false, storm = false, wind = 3.0, iss = false, asleep = false, wet = false
        /// Snow in the sky, and whether the theme lets it fall as rain.
        var snow = false, snowIsRain = false
        /// The hours after midnight in which he yawns.
        var lateNight = false
        var events: [ActiveEvent] = []
        /// The scene in everyday motion, and standing still.
        var everyday = false, still = false
        /// Everyday motion can be counted on to come back (`SceneFrame.everydayCanReturn`).
        var canReturn = false
        /// The largest step he has taken between two ticks in sight, in his pixels.
        var largestStep = 0
        /// The largest step the klump has taken between two ticks in sight, in points as drawn.
        var largestKlumpStep = 0.0
        /// A ride's cut moves him further than a step in one tick: its test checks him itself.
        var cuts = false
        /// The largest step a small klump has taken between two ticks in sight, in points as drawn.
        var largestSmallStep = 0.0
        /// Where each small klump in sight was at the last tick, by the brood's number for it.
        var smallsBefore: [Int: SmallKlump] = [:]

        init(_ doc: SceneDoc, width: Int = 960, seed: UInt64 = 0) {
            director = Director(doc: doc, graph: DirectorTests.graph(doc, width: width), seed: seed)
        }

        mutating func tick(to end: Double) {
            while t < end - 1e-9 {
                t = min(t + 1.0 / 24, end)
                let out = director.update(
                    world: DirectorTests.world(t, dark: dark, wind: wind, storm: storm, events: events, iss: iss,
                        asleep: asleep, wet: wet, lateNight: lateNight, snowIsRain: snowIsRain,
                        snow: snow),
                    signals: signals, at: t, still: still, everyday: everyday, everydayCanReturn: canReturn)
                if let prev = last, !prev.man.hidden, !out.man.hidden, !cuts {
                    #expect(DirectorTests.near(out.man, prev.man), "jumped at \(t)")
                    let moved = max(abs(out.man.x - prev.man.x), abs(out.man.feetRow - prev.man.feetRow))
                    largestStep = max(largestStep, (moved + SceneGrid.manScale - 1) / SceneGrid.manScale)
                }
                // The klump is never in sight while the walker hides him. On or under his cap it goes with the cap
                // as far as he is put on a tick, so its step is measured only between two ticks it is in sight on
                // and over which he moved no further than its 12 pt himself.
                if out.man.inside { #expect(out.klump.hidden, "the klump in sight while he is inside at \(t)") }
                if let prev = last, !prev.klump.hidden, !out.klump.hidden,
                    max(abs(out.man.x - prev.man.x), abs(out.man.feetRow - prev.man.feetRow)) <= 12
                {
                    let dx = Double(out.klump.x - prev.klump.x), dy = Double(out.klump.feetRow - prev.klump.feetRow)
                    let moved = (dx * dx + dy * dy).squareRoot()
                    #expect(moved <= 12, "the klump jumped at \(t)")
                    largestKlumpStep = max(largestKlumpStep, moved)
                }
                // The small klumps move as the klump does, and there are never more than seven.
                #expect(out.smalls.count <= 7, "\(out.smalls.count) small klumps at \(t)")
                let smalls = Dictionary(uniqueKeysWithValues: zip(director.brood.ids, out.smalls))
                if last != nil {
                    for (id, small) in smalls {
                        guard let was = smallsBefore[id] else { continue }
                        let dx = Double(small.x - was.x), dy = Double(small.feetRow - was.feetRow)
                        let moved = (dx * dx + dy * dy).squareRoot()
                        #expect(moved <= 12, "a small klump jumped at \(t)")
                        largestSmallStep = max(largestSmallStep, moved)
                    }
                }
                smallsBefore = smalls
                last = out
            }
        }

        mutating func at(_ time: Double) -> DirectorOutput {
            tick(to: time)
            return last!
        }

        mutating func ask(_ w: SceneSignals.Waiting) {
            signals.waiting = w
            // As SceneSignals.parse does: "done" starts its own clock.
            if w == .none {
                signals.waitingSince = nil
            } else if w == .done || signals.waitingSince == nil {
                signals.waitingSince = DirectorTests.date(t)
            }
        }
    }

    @Test func alarmFirstAndRunning() {
        var r = Rig(Self.standard())
        let fishing = r.at(10)
        #expect(fishing.man.pose == .fish)
        #expect(fishing.light == .off)
        r.ask(.asking)
        let running = r.at(r.t + 1)
        #expect(running.man.pose == .run)
        #expect(running.routine == "alarm")
        #expect(running.light == .off)
        let there = r.at(r.t + 20)
        #expect(there.man.pose == .lantern)
        #expect(there.man.x == 700)
        #expect(there.light == .asking)
    }

    @Test func lightByTheDeadline() {
        let d = Self.doc(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: 2200, y: 0)],
            paths: [PathEdge(from: "a", to: "b", kind: .walk)],
            routine: [RoutineEntry(name: "day", when: Self.cond("always"), place: "a")], alarmPlace: "b")
        var r = Rig(d, width: 2400)
        _ = r.at(5)
        r.ask(.asking)
        let before = r.at(5 + 14.5)
        #expect(before.light == .off)
        let by = r.at(5 + 15)
        #expect(by.light == .asking)
        #expect(by.man.pose == .run)
        #expect(by.man.x < 2200)
    }

    @Test func doneIsWhiteUrgentIsMore() {
        var r = Rig(Self.standard())
        r.ask(.asking)
        #expect(r.at(1).light == .asking)
        #expect(r.at(119).light == .asking)
        #expect(r.at(120).light == .urgent)
        r.ask(.done)
        #expect(r.at(121).light == .done)
        r.ask(.none)
        #expect(r.at(122).light == .off)
    }

    @Test func sweepsFiveMinutes() {
        var r = Rig(Self.standard())
        r.ask(.asking)
        #expect(r.at(299).lightSweeps)
        #expect(!r.at(300).lightSweeps)
        #expect(r.last!.light == .urgent)
    }

    @Test func dwellTenSeconds() {
        var r = Rig(Self.standard())
        r.dark = true
        #expect(r.at(1).routine == "night")
        r.dark = false
        #expect(r.at(5).routine == "night")
        #expect(r.at(10).routine == "night")
        #expect(r.at(11).routine == "day")
    }

    @Test func alarmIgnoresDwell() {
        var r = Rig(Self.standard())
        r.dark = true
        _ = r.at(1)
        r.dark = false
        let held = r.at(2)
        #expect(held.routine == "night")
        r.ask(.asking)
        // a tick after the question, 8 s before the dwell would let him: already running toward the lantern
        let out = r.at(2 + 1.0 / 24)
        #expect(out.routine == "alarm")
        #expect(out.man.pose == .run)
        #expect(out.man.x > held.man.x)
    }

    @Test func fastSignalsNeverTeleport() {
        // asking, done, nothing within 2 s
        var r = Rig(Self.standard())
        _ = r.at(5)
        r.ask(.asking)
        _ = r.at(r.t + 0.7)
        r.ask(.done)
        _ = r.at(r.t + 0.7)
        r.ask(.none)
        _ = r.at(r.t + 10)
        // asking while hidden on the stairs
        var s = Rig(Self.standard())
        s.storm = true
        _ = s.at(40)
        #expect(s.last!.man.x == 760)
        s.storm = false
        var hidden = false
        while !hidden && s.t < 200 {
            _ = s.at(s.t + 1.0 / 24)
            hidden = s.last!.man.hidden
        }
        #expect(hidden)
        let enteredAt = s.t
        s.ask(.asking)
        #expect(s.at(enteredAt + 0.5).man.hidden)
        let g = Self.graph(Self.standard())
        let lantern = g.point("lantern")!, top = g.point("top")!
        var wasHidden = true
        while s.t < enteredAt + 60 {
            _ = s.at(s.t + 1.0 / 24)
            let m = s.last!.man
            if wasHidden && !m.hidden {
                // he comes out at one end of the edge, not anywhere
                #expect((m.x == lantern.x && m.feetRow == lantern.y) || (m.x == top.x && m.feetRow == top.y))
            }
            wasHidden = m.hidden
        }
        #expect(s.last!.man.pose == .lantern)
        #expect(s.last!.light == .asking)
    }

    static let catchScript = SceneScript(steps: [
        ScriptStep(seconds: 1, pose: .land, show: ["fish"]),
        ScriptStep(seconds: 1.5, show: ["splash"]),
    ])

    @Test func catchScriptOnNewTenth() {
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript]))
        #expect(r.at(10).script == nil, "no script has him before the tenth")
        r.signals.lastTenthAt = Self.date(10)
        let first = r.at(10.5)
        #expect(first.shown == ["fish"])
        #expect(first.man.pose == .land)
        #expect(first.script == "catch")
        let splash = r.at(11.2)
        #expect(splash.shown == ["fish", "splash"])
        #expect(splash.script == "catch")
        let done = r.at(12.6)
        #expect(done.shown.isEmpty)
        #expect(done.man.pose == .fish)
        #expect(done.script == nil, "the catch is over")
    }

    /// The catch's script under a theme's own name, marked to start on a tenth.
    static let chopScript = SceneScript(steps: catchScript.steps, starts: "tenth")

    /// A theme that names its own tenth script has it played as the catch is: at once, after the alarm, never over
    /// the grill, and not at all for a tenth older than the script.
    @Test func aNewTenthStartsTheScriptTheThemeNames() {
        var r = Rig(Self.standard(scripts: ["chop": Self.chopScript]))
        #expect(r.at(10).script == nil)
        r.signals.lastTenthAt = Self.date(10)
        let first = r.at(10.5)
        #expect(first.script == "chop")
        #expect(first.shown == ["fish"])
        #expect(first.withheld == ["splash"])
        #expect(r.at(11.2).shown == ["fish", "splash"])
        #expect(r.at(12.6).script == nil)

        // While the alarm has him it waits, withholding all it shows, and plays in full when he is back at rest.
        r.ask(.asking)
        _ = r.at(14)
        r.signals.lastTenthAt = Self.date(14)
        let waiting = r.at(15)
        #expect(waiting.shown.isEmpty)
        #expect(waiting.withheld == ["fish", "splash"])
        r.ask(.none)
        var seen: [Set<String>] = []
        while r.t < 80 {
            let o = r.at(r.t + 1.0 / 24)
            if o.script == "chop", seen.last != o.shown { seen.append(o.shown) }
        }
        #expect(seen == [["fish"], ["fish", "splash"]])

        // While the grill runs it is dropped.
        let grill = SceneScript(steps: [ScriptStep(seconds: 2, pose: .grill, show: ["grill"])])
        var g = Rig(Self.standard(scripts: ["grill": grill, "chop": Self.chopScript]))
        _ = g.at(5)
        g.signals.compactingSince = Self.date(5)
        _ = g.at(6)
        g.signals.lastTenthAt = Self.date(6)
        #expect(g.at(6.5).shown == ["grill"])
        g.signals.compactingSince = nil
        g.signals.compactedAt = Self.date(-100)
        var sawFish = false
        while g.t < 20 {
            if g.at(g.t + 1.0 / 24).shown.contains("fish") { sawFish = true }
        }
        #expect(!sawFish)

        // A tenth older than the script's length starts nothing.
        var old = Rig(Self.standard(scripts: ["chop": Self.chopScript]))
        _ = old.at(10)
        old.signals.lastTenthAt = Self.date(7)
        #expect(old.at(10.1).script == nil)
        #expect(old.last!.shown.isEmpty)
    }

    /// A theme with neither a catch nor a script that starts on a tenth lets a tenth pass: nothing starts and
    /// nothing is withheld.
    @Test func aDocWithNoTenthScriptLetsATenthPass() {
        let other = SceneScript(steps: [ScriptStep(seconds: 1, show: ["fish"])], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["gust": other]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        let o = r.at(10.5)
        #expect(o.script == nil)
        #expect(o.withheld.isEmpty)
        r.ask(.asking)
        _ = r.at(12)
        r.signals.lastTenthAt = Self.date(12)
        #expect(r.at(13).withheld.isEmpty)
    }

    @Test func grillWhileCompacting() {
        let grill = SceneScript(steps: [
            ScriptStep(seconds: 2, pose: .grill, show: ["grill"]), ScriptStep(seconds: 2, show: ["smoke"]),
        ])
        // a catch during the grill is dropped, not jumped to
        var r = Rig(Self.standard(scripts: ["grill": grill, "catch": Self.catchScript]))
        _ = r.at(5)
        r.signals.compactingSince = Self.date(5)
        #expect(r.at(5.5).shown == ["grill"])
        _ = r.at(6)
        r.signals.lastTenthAt = Self.date(6)
        #expect(r.at(6.5).shown == ["grill"])
        #expect(r.at(11).shown == ["grill", "smoke"])
        _ = r.at(12)
        r.signals.compactedAt = Self.date(12)
        #expect(r.at(14.9).shown == ["grill", "smoke"])
        #expect(r.at(15).shown.isEmpty)
    }

    @Test func pointsAtShootingStar() {
        var r = Rig(Self.standard())
        r.dark = true
        #expect(r.at(20).man.pose == .stand)
        r.events = [ActiveEvent(kind: "shootingStar", seed: 1, age: 0.2, length: 0.9)]
        #expect(r.at(20.1).man.pose == .point)
        r.events = []
        #expect(r.at(21.2).man.pose == .point)
        #expect(r.at(21.4).man.pose == .stand)
    }

    @Test func wavesAtTheISS() {
        var r = Rig(Self.standard())
        r.dark = true
        r.iss = true
        #expect(r.at(20).man.pose == .wave)
        r.iss = false
        #expect(r.at(21).man.pose == .stand)
        var day = Rig(Self.standard())
        day.iss = true
        #expect(day.at(20).man.pose == .fish)
    }

    @Test func tracksPlayTheDayLoop() {
        // 36 of his pixels apart, 3 s of walking whatever his size.
        let far = 100 + 36 * SceneGrid.manScale
        let d = Self.doc(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: far, y: 0)],
            paths: [PathEdge(from: "a", to: "b", kind: .walk)],
            routine: [RoutineEntry(name: "loop", when: Self.cond("always"), track: "day")], alarmPlace: "a",
            tracks: [
                "day": Track(
                    loop: 90,
                    keys: [
                        TrackKey(t: 0, place: "a", pose: .stand),
                        TrackKey(t: 44, place: "b", pose: .fish, walk: true),
                        TrackKey(t: 70, place: "b", pose: .gaze),
                    ])
            ])
        var r = Rig(d)
        let early = r.at(40.5)
        #expect(early.man.pose == .stand)
        #expect(early.man.x == 100)
        let walking = r.at(41.5)
        #expect(walking.man.pose == .walk)
        #expect(walking.man.x > 100 && walking.man.x < far)
        let fishing = r.at(45)
        #expect(fishing.man.pose == .fish)
        #expect(fishing.man.x == far)
        #expect(r.at(71).man.pose == .gaze)
        // the loop starts again: the key at 0 only sets his pose where he stands
        #expect(r.at(91).man.pose == .stand)
    }

    /// "pouring" is the scene's to say, not the world's: the caller tells `holds` whether he pours.
    @Test func pouringHoldsOnlyWhileHePours() {
        let world = Self.world(0, wind: 2)
        let signals = SceneSignals()
        #expect(!Self.cond("not-pouring").holds(world: world, signals: signals, lit: false, pouring: true))
        #expect(Self.cond("not-pouring").holds(world: world, signals: signals, lit: false, pouring: false))
        #expect(Self.cond("pouring").holds(world: world, signals: signals, lit: false, pouring: true))
        #expect(!Self.cond("pouring").holds(world: world, signals: signals, lit: false))
    }

    /// "lit" (ruling R31) holds while the lantern is on, which the director says, not the world.
    @Test func litHoldsWhileTheLanternIsOn() {
        let world = Self.world(0, wind: 2)
        #expect(Self.cond("lit").holds(world: world, signals: SceneSignals(), lit: true))
        #expect(!Self.cond("lit").holds(world: world, signals: SceneSignals(), lit: false))
        #expect(Self.cond("not-lit").holds(world: world, signals: SceneSignals(), lit: false))
        #expect(!Self.cond("not-lit", "always").holds(world: world, signals: SceneSignals(), lit: true))
    }

    /// "tenths:<n>" asks the window's context: n tenths shown, none read as 0.
    @Test func tenthsAtomsHold() {
        var signals = SceneSignals()
        let world = Self.world(1)
        func holds(_ atom: String) -> Bool { Self.cond(atom).holds(world: world, signals: signals, lit: false) }
        #expect(holds("tenths:0"))
        #expect(!holds("tenths:3"))
        signals.contextTenths = 3
        #expect(holds("tenths:3"))
        #expect(!holds("tenths:4"))
        #expect(holds("not-tenths:4"))
    }

    @Test func windAtomsHold() {
        let nine = Self.world(0, wind: 9)
        #expect(Self.cond("windAtLeast:9").holds(world: nine, signals: SceneSignals(), lit: false))
        #expect(!Self.cond("windBelow:9").holds(world: nine, signals: SceneSignals(), lit: false))
        #expect(Self.cond("not-windBelow:9", "day").holds(world: nine, signals: SceneSignals(), lit: false))
        let d = Self.doc(
            places: Self.places, paths: Self.paths,
            routine: [
                RoutineEntry(name: "gale", when: Self.cond("windAtLeast:14"), place: "bench"),
                RoutineEntry(name: "breeze", when: Self.cond("windAtLeast:9"), place: "pier"),
                RoutineEntry(name: "calm", when: Self.cond("always"), place: "pier"),
            ], alarmPlace: "lantern")
        var r = Rig(d)
        r.wind = 9
        #expect(r.at(1).routine == "breeze")
        r.wind = 15
        #expect(r.at(11).routine == "gale")
    }

    @Test func scheduledScriptRuns() {
        let gust = SceneScript(
            steps: [
                // Braced where he stands, then at the pier, where he is: neither step waits for him.
                ScriptStep(seconds: 1, pose: .brace, show: ["leaf"]),
                ScriptStep(seconds: 1, place: "pier"),
            ], schedules: ["gust-9", "gust-14"])
        var r = Rig(Self.standard(scripts: ["gust": gust]))
        _ = r.at(10)
        r.events = [ActiveEvent(kind: "gust-14", seed: 5, age: 0, length: 3)]
        let first = r.at(10.5)
        #expect(first.shown == ["leaf"])
        #expect(first.man.pose == .brace)
        r.events = [ActiveEvent(kind: "gust-14", seed: 5, age: 3, length: 3)]
        #expect(r.at(12.5).shown.isEmpty)
        r.events = []
        _ = r.at(20)
        // the other schedule starts it too
        r.events = [ActiveEvent(kind: "gust-9", seed: 6, age: 0, length: 3)]
        #expect(r.at(20.5).shown == ["leaf"])
        r.events = []
        _ = r.at(30)
        // not while the alarm has him
        r.ask(.asking)
        r.events = [ActiveEvent(kind: "gust-9", seed: 7, age: 0, length: 3)]
        #expect(r.at(31).shown.isEmpty)
        #expect(r.at(32).routine == "alarm")
    }

    /// A hidden step has him out of sight where he stands for its seconds, taken up by the UFO, and back in sight at
    /// the same spot after it: no walk, no jump.
    @Test func hiddenStepHidesHimWhereHeStands() {
        let ufo = SceneScript(
            steps: [
                ScriptStep(seconds: 1, pose: .stand),
                ScriptStep(seconds: 2, hidden: true),
                ScriptStep(seconds: 1, pose: .stand),
            ], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["abduction": ufo]))
        let before = r.at(10)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 4)]
        let standing = r.at(10.5)
        #expect(!standing.man.hidden)
        let taken = r.at(12)
        #expect(taken.man.hidden)
        #expect(taken.man.x == before.man.x && taken.man.feetRow == before.man.feetRow)
        let down = r.at(13.5)
        #expect(!down.man.hidden)
        #expect(down.man.x == before.man.x && down.man.feetRow == before.man.feetRow)
    }

    /// A lift step raises his feet over where he stands, eased over its seconds and in whole points: half way through
    /// he is half the points up, his x and his place's row unchanged, in sight and in the step's pose. The klump goes
    /// up with him under his cap.
    @Test func liftRaisesHimOverTheStep() {
        let ufo = SceneScript(
            steps: [
                ScriptStep(seconds: 1, pose: .stand),
                ScriptStep(seconds: 4, pose: .blown, lift: ScriptLift(from: 0, to: 40)),
                ScriptStep(seconds: 1, pose: .stand),
            ], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["abduction": ufo]))
        let before = r.at(10)
        #expect(before.man.lift == 0)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 6)]
        let start = r.t + 1.0 / 24
        let standing = r.at(start + 0.5)
        #expect(standing.man.lift == 0 && standing.man.pose == .stand)
        // A quarter of the way: smoothstep(0.25) × 40 = 6.25.
        #expect(r.at(start + 2).man.lift == 6)
        let half = r.at(start + 3)
        #expect(half.man.lift == 20)
        #expect(half.man.pose == .blown && !half.man.hidden)
        #expect(half.man.x == before.man.x && half.man.feetRow == before.man.feetRow)
        #expect(DirectorKlumpTests.underCap(half.klump, half.man))
        // He rises a point a tick at most, smoothly.
        var last = half.man.lift
        while r.t < start + 5 - 1.5 / 24 {
            let o = r.at(r.t + 1.0 / 24)
            #expect(o.man.lift >= last && o.man.lift - last <= 1)
            #expect(DirectorKlumpTests.underCap(o.klump, o.man))
            last = o.man.lift
        }
        #expect(last >= 39)
        // The script's next step has him from there: on the ground, as it says.
        let down = r.at(start + 5.5)
        #expect(down.man.lift == 0 && down.man.pose == .stand)
    }

    /// A hidden step that comes while he walks waits until he is at rest at a place, so he never walks unseen and
    /// comes out elsewhere: in sight all the way to the bench, out of sight there, and back in sight on the same spot.
    @Test func hiddenStepWaitsUntilHeIsAtRest() {
        let ufo = SceneScript(steps: [ScriptStep(seconds: 2, hidden: true)], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["abduction": ufo]))
        _ = r.at(5)
        r.dark = true  // the night sends him from the pier to the bench, 200 px away
        let setOff = r.at(12)
        #expect(!setOff.man.hidden && setOff.man.x < 300 && setOff.man.x > 100, "on his way: \(setOff.man.x)")
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var hiddenAt: [Int] = []
        var seen = false
        while r.t < 40 {
            let out = r.at(r.t + 1.0 / 24)
            if out.man.hidden {
                hiddenAt.append(out.man.x)
            } else if !hiddenAt.isEmpty {
                seen = true
                #expect(out.man.x == 100, "back in sight where he went out of sight")
                break
            }
        }
        #expect(!hiddenAt.isEmpty && hiddenAt.allSatisfy { $0 == 100 }, "out of sight only at the bench: \(Set(hiddenAt))")
        #expect(seen)
    }

    /// The man's own activities (his surf) start only in his day: never while he sleeps, in the dark, in a storm or
    /// while Claude waits (solar-clawd's surf.ts:38-40). A theme's event (the UFO) still comes, and takes him where he
    /// is.
    @Test func activitiesWaitForHisDay() {
        let surf = SlotSchedule(
            kind: "surf", salt: 1, slotSeconds: 900, chance: 1, seconds: 4, when: EventCondition(), activity: true)
        let ufo = SlotSchedule(kind: "ufo", salt: 2, slotSeconds: 900, chance: 1, seconds: 4, when: EventCondition())
        let scripts = [
            "surf": SceneScript(steps: [ScriptStep(seconds: 4, pose: .surf)], schedules: ["surf"]),
            "visit": SceneScript(steps: [ScriptStep(seconds: 4, pose: .point)], schedules: ["ufo"]),
        ]
        func pose(_ kind: String, _ set: (inout Rig) -> Void) -> ManPose {
            var r = Rig(Self.standard(scripts: scripts, schedules: [surf, ufo]))
            set(&r)
            _ = r.at(30)
            r.events = [ActiveEvent(kind: kind, seed: 3, age: 0, length: 4)]
            return r.at(31).man.pose
        }
        #expect(pose("surf") { _ in } == .surf)
        #expect(pose("surf") { $0.asleep = true } != .surf)
        #expect(pose("surf") { $0.dark = true } != .surf)
        #expect(pose("surf") { $0.storm = true } != .surf)
        #expect(pose("surf") { $0.ask(.asking) } != .surf)
        #expect(pose("ufo") { $0.asleep = true } == .point)
        #expect(pose("ufo") { $0.dark = true } == .point)
    }

    /// What a step shows comes to where he is: `shownAt` is his left edge and feet row at the place he stands at when
    /// the step begins, or at the place he is walking to, so a UFO's items wait over the spot where he comes to rest.
    @Test func shownItemsAreWhereHeIs() {
        let ufo = SceneScript(
            steps: [
                ScriptStep(seconds: 1, show: ["saucer"]),
                ScriptStep(seconds: 2, hidden: true),
            ], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["abduction": ufo]))
        let atPier = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)]
        let shown = r.at(5.5)
        #expect(shown.shownAt["saucer"] == ManSpot(x: atPier.man.x, feetRow: atPier.man.feetRow))

        // Walking from the pier to the bench, the saucer goes to the bench.
        var walking = Rig(Self.standard(scripts: ["abduction": ufo]))
        _ = walking.at(5)
        walking.dark = true
        _ = walking.at(12)
        walking.events = [ActiveEvent(kind: "gust-9", seed: 6, age: 0, length: 60)]
        let bound = walking.at(12.5)
        #expect(bound.shownAt["saucer"] == ManSpot(x: 100, feetRow: 400))
    }

    /// What a step shows plays on from the moment that step began. A later step that waits for him at its place moves
    /// the script's start forward, and that must never move the clock of what is already shown: Lighthouse's wave was set
    /// back by the length of his walk at every carve of his ride, and sank seconds late.
    @Test func aShownItemsClockNeverRewindsWhileALaterStepWaits() {
        let surf = SceneScript(
            steps: [
                ScriptStep(seconds: 1, pose: .paddle, show: ["wave"]),
                // Each of these waits while he walks there: pier to lantern is 400 px, 33 s.
                ScriptStep(seconds: 1, place: "lantern", pose: .surf),
                ScriptStep(seconds: 1, place: "bench", pose: .surf),
                ScriptStep(seconds: 1, place: "pier", pose: .stand, hide: ["wave"]),
            ], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["surf": surf]))
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 200)]
        let shown = r.at(5.5)
        #expect(shown.shown.contains("wave"))
        let since = shown.shownSince["wave"]
        #expect(since != nil)
        var ticks = 0
        while r.t < 150, r.last!.shown.contains("wave") {
            let o = r.at(r.t + 1.0 / 24)
            if o.shown.contains("wave") {
                #expect(o.shownSince["wave"] == since, "at \(r.t): \(String(describing: o.shownSince["wave"])) was \(String(describing: since))")
                ticks += 1
            }
        }
        // It was shown through two long walks and hidden by the last step, back at the pier.
        #expect(ticks > 24 * 60)
        #expect(r.last!.man.place == "pier")
    }

    /// A ride longer than its track leaves him at the last key, and a step after it at the track's first key's place
    /// walks him back there and plays, the script ending instead of waiting for him for ever.
    @Test func aRideEndsAtItsLastKeyAndHisNextAimStillSendsHim() {
        var places = Self.places
        places["r0"] = Anchor(x: 300, y: 0)
        places["r1"] = Anchor(x: 310, y: 0)
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "r0", kind: .walk))
        paths.append(PathEdge(from: "r0", to: "r1", kind: .walk))
        let ride = Track(loop: 60, keys: [TrackKey(t: 0, place: "r0"), TrackKey(t: 2, place: "r1")])
        let surf = SceneScript(
            steps: [
                ScriptStep(seconds: 5, pose: .surf, facingRight: true, ride: "ride"),
                ScriptStep(seconds: 1, place: "r0", pose: .look),
            ], schedules: ["gust-9"])
        let d = Self.doc(
            places: places, paths: paths, routine: Self.routine, alarmPlace: "lantern", tracks: ["ride": ride],
            scripts: ["surf": surf])
        var r = Rig(d)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        // Past the last key at 2 s he stays at it, not sliding back toward r0.
        for k in 0..<48 {
            let o = r.at(start + 2.5 + Double(k) / 24)
            if o.man.pose == .surf { #expect(o.man.x == 310, "\(o.man.x)") }
        }
        var looked = false
        while r.t < start + 20, !looked {
            let o = r.at(r.t + 1.0 / 24)
            looked = o.man.pose == .look
        }
        #expect(looked, "the step at the ride's first key plays")
        _ = r.at(r.t + 3)
        #expect(r.last!.man.pose == .fish, "and the script ends")
    }

    /// A track whose first key comes after 0 starts the ride at that key, where the step waited for him, not part way
    /// back from the last.
    @Test func aRideStartsAtItsFirstKeyWhateverItsTime() {
        var places = Self.places
        places["r0"] = Anchor(x: 300, y: 0)
        places["r1"] = Anchor(x: 310, y: 0)
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "r0", kind: .walk))
        paths.append(PathEdge(from: "r0", to: "r1", kind: .walk))
        let ride = Track(loop: 4, keys: [TrackKey(t: 1, place: "r0"), TrackKey(t: 3, place: "r1")])
        let surf = SceneScript(steps: [ScriptStep(seconds: 2, pose: .surf, ride: "ride")], schedules: ["gust-9"])
        let d = Self.doc(
            places: places, paths: paths, routine: Self.routine, alarmPlace: "lantern", tracks: ["ride": ride],
            scripts: ["surf": surf])
        var r = Rig(d)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var o = r.at(r.t + 1.0 / 24)
        var n = 0
        while o.man.pose != .surf, n < 24 * 10 { o = r.at(r.t + 1.0 / 24); n += 1 }
        #expect(o.man.pose == .surf && o.man.x <= 301, "\(o.man.x)")
        #expect(r.largestStep <= 1)
    }

    /// A ride step takes him along its track: he walks to its first key's place, where the step waits for him, then his
    /// feet follow the track a pixel a tick at most, in the step's pose, and the next step walks on from where the ride
    /// left him, at its last key, with no spring back to its start.
    @Test func aRideStepTakesHimAlongItsTrack() {
        var places = Self.places
        // Four keys up and along from the pier, a carve's worth apart.
        places["r0"] = Anchor(x: 300, y: 0)
        places["r1"] = Anchor(x: 304, y: 4)
        places["r2"] = Anchor(x: 308, y: 0)
        places["r3"] = Anchor(x: 312, y: 4)
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "r0", kind: .walk))
        paths.append(PathEdge(from: "r3", to: "bench", kind: .walk))
        let ride = Track(loop: 60, keys: [
            TrackKey(t: 0, place: "r0"), TrackKey(t: 2, place: "r1"), TrackKey(t: 4, place: "r2"), TrackKey(t: 6, place: "r3"),
        ])
        let surf = SceneScript(
            steps: [
                ScriptStep(seconds: 1, pose: .paddle, show: ["wave"]),
                ScriptStep(seconds: 6, pose: .surf, facingRight: true, ride: "ride"),
                ScriptStep(seconds: 1, place: "bench", pose: .stand, hide: ["wave"]),
            ], schedules: ["gust-9"])
        let d = Self.doc(
            places: places, paths: paths, routine: Self.routine, alarmPlace: "lantern", tracks: ["ride": ride],
            scripts: ["surf": surf])
        var r = Rig(d)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        // Paddling at the pier, which is the ride's first key, so the ride begins at once after its second.
        #expect(r.at(start + 0.5).man.pose == .paddle)
        let riding = r.at(start + 2)
        #expect(riding.man.pose == .surf && riding.man.facingRight)
        #expect(riding.man.place == nil, "between the keys he stands at no place")
        #expect(riding.man.between == Between(from: "r0", to: "r1"), "\(String(describing: riding.man.between))")
        // Half way from r0 to r1 at 1 s into the ride: (302, 398).
        #expect(riding.man.x == 302 && riding.man.feetRow == 398, "\(riding.man.x), \(riding.man.feetRow)")
        #expect(DirectorKlumpTests.onCap(riding.klump, riding.man), "the klump rides on his cap")
        // Half way from r2 to r3 at 5 s in: (310, 398).
        let far = r.at(start + 6)
        #expect(far.man.x == 310 && far.man.feetRow == 398, "\(far.man.x), \(far.man.feetRow)")
        #expect(far.man.between == Between(from: "r2", to: "r3"), "\(String(describing: far.man.between))")
        let end = r.at(start + 7)
        #expect(end.man.x == 312 && end.man.feetRow == 396, "at the last key: \(end.man.x), \(end.man.feetRow)")
        // Then on to the bench from r3, walking, never back through r0.
        let walking = r.at(start + 7.5)
        #expect(walking.man.pose == .walk && walking.man.x < 312 && walking.man.x > 280, "\(walking.man.x)")
        #expect(r.largestStep <= 1)
        var reachedBench = false
        while r.t < start + 40, !reachedBench {
            reachedBench = r.at(r.t + 1.0 / 24).man.place == "bench"
        }
        #expect(reachedBench, "he walked on to the bench from the ride's end")
    }

    /// The alarm cuts a ride short: he is set down at the ride's nearest key and runs to the lantern from there.
    @Test func anAlarmCutsARideShortWhereHeIs() {
        var places = Self.places
        places["r0"] = Anchor(x: 300, y: 0)
        places["r1"] = Anchor(x: 320, y: 0)
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "r0", kind: .walk))
        paths.append(PathEdge(from: "r1", to: "lantern", kind: .walk))
        let ride = Track(loop: 60, keys: [TrackKey(t: 0, place: "r0"), TrackKey(t: 5, place: "r1")])
        let surf = SceneScript(
            steps: [ScriptStep(seconds: 5, pose: .surf, ride: "ride"), ScriptStep(seconds: 1, place: "pier")],
            schedules: ["gust-9"])
        let d = Self.doc(
            places: places, paths: paths, routine: Self.routine, alarmPlace: "lantern", tracks: ["ride": ride],
            scripts: ["surf": surf])
        var r = Rig(d)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        let mid = r.at(start + 2.5)
        #expect(mid.man.pose == .surf && mid.man.x == 310, "\(mid.man.x)")
        r.ask(.asking)
        let cut = r.at(r.t + 1.0 / 24)
        #expect(cut.routine == "alarm")
        var there = false
        while r.t < start + 60, !there {
            let o = r.at(r.t + 1.0 / 24)
            there = o.man.place == "lantern" && o.man.pose == .lantern
        }
        #expect(there, "he ran to the lantern from the ride")
        #expect(r.largestStep <= 2, "a run's step at most, no spring back to the ride's start: \(r.largestStep)")
    }

    /// A compaction mid-ride: the grill's script replaces the surf's, and he is set down where the ride left him and
    /// walks to the grill from there, never snapping back to the ride's start.
    @Test func aCompactionMidRideLandsHimWhereHeIs() {
        var places = Self.places
        places["r0"] = Anchor(x: 300, y: 0)
        places["r1"] = Anchor(x: 330, y: 0)
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "r0", kind: .walk))
        paths.append(PathEdge(from: "r0", to: "r1", kind: .walk))
        let ride = Track(loop: 60, keys: [TrackKey(t: 0, place: "r0"), TrackKey(t: 6, place: "r1")])
        let surf = SceneScript(
            steps: [ScriptStep(seconds: 6, pose: .surf, ride: "ride"), ScriptStep(seconds: 1, place: "pier")],
            schedules: ["gust-9"])
        let grill = SceneScript(steps: [ScriptStep(seconds: 2, place: "pier", pose: .grill, show: ["grill"])])
        let d = Self.doc(
            places: places, paths: paths, routine: Self.routine, alarmPlace: "lantern", tracks: ["ride": ride],
            scripts: ["surf": surf, "grill": grill])
        var r = Rig(d)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        let mid = r.at(start + 4)
        #expect(mid.man.pose == .surf && mid.man.x == 320, "\(mid.man.x)")
        r.signals.compactingSince = Self.date(r.t)
        let next = r.at(r.t + 1.0 / 24)
        #expect(next.man.x >= 319 && next.man.x <= 321, "set down where the ride left him: \(next.man.x)")
        var there = false
        while r.t < start + 30, !there {
            let o = r.at(r.t + 1.0 / 24)
            there = o.man.place == "pier" && o.man.pose == .grill
        }
        #expect(there, "he walked to the grill from the ride")
        #expect(r.largestStep <= 1, "no snap back to the ride's start: \(r.largestStep)")
    }

    /// Launched in the middle of an event's script whose steps name no place, he starts where his routine has him (in
    /// his hammock while he sleeps), not at the routine's first place, so what comes to him finds him there.
    @Test func aLaunchMidVisitStartsHimWhereHisRoutineHasHim() {
        let ufo = SceneScript(steps: [ScriptStep(seconds: 4, show: ["saucer"])], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["abduction": ufo]))
        r.asleep = true
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 1, length: 4)]
        let first = r.at(1.0 / 24)
        #expect(first.shown == ["saucer"])
        #expect(first.man.x == 100, "in his hammock at the bench, not at the storm's top: \(first.man.x)")
        #expect(first.shownAt["saucer"] == ManSpot(x: 100, feetRow: 400))
    }

    /// A scene that goes still while he walks never hides him where he froze: a hidden step hides him only at rest.
    @Test func aStillSceneNeverHidesHimMidWalk() {
        let ufo = SceneScript(steps: [ScriptStep(seconds: 20, hidden: true)], schedules: ["gust-9"])
        var director = Director(doc: Self.standard(scripts: ["abduction": ufo]), graph: Self.graph(Self.standard()))
        var t = 0.0
        func step(dark: Bool, events: [ActiveEvent] = [], still: Bool = false) -> DirectorOutput {
            t += 1.0 / 24
            return director.update(
                world: Self.world(t, dark: dark, events: events), signals: SceneSignals(), at: t, still: still)
        }
        while t < 5 { _ = step(dark: false) }
        while t < 12 { _ = step(dark: true) }  // on his way from the pier to the bench
        let event = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        for _ in 0..<24 {
            let out = step(dark: true, events: event, still: true)
            #expect(!out.man.hidden, "frozen mid-walk at \(out.man.x), in sight")
        }
    }

    /// A ride down a slope from a terrace 40 rows over the horizon, through `mid` 150 rows under it to `valley` 300
    /// under it, which every window below holds only by clamping: 7 s a leg, under 24 scene pixels a second.
    static func slopeDoc(rigid: Bool) -> SceneDoc {
        var places = Self.places
        places["terrace"] = Anchor(x: 200, y: 40)
        places["mid"] = Anchor(x: 230, y: -150)
        places["valley"] = Anchor(x: 260, y: -300)
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "terrace", kind: .walk))
        let ski = Track(
            loop: 60,
            keys: [TrackKey(t: 0, place: "terrace"), TrackKey(t: 7, place: "mid"), TrackKey(t: 14, place: "valley")],
            rigid: rigid)
        let run = SceneScript(
            steps: [
                ScriptStep(seconds: 14, pose: .surf, facingRight: true, ride: "ski"),
                ScriptStep(seconds: 1, place: "pier", pose: .stand),
            ], schedules: ["gust-9"])
        return doc(
            places: places, paths: paths, routine: routine, alarmPlace: "lantern", tracks: ["ski": ski],
            scripts: ["run": run])
    }

    /// The doc's graph for a window of this size, its horizon where the scene puts it (`DocScene.horizonRow`).
    static func sized(_ d: SceneDoc, _ width: Int, _ height: Int) -> PlaceGraph {
        graph(d, width: width, height: height, horizonRow: height - Int((Double(height) * d.horizon).rounded()))
    }

    /// Plays the slope's ride in a window of this size, perhaps resized after `resizeAt` of its ticks, and returns each
    /// tick of it, from its first, as he was drawn.
    static func slopeRide(_ d: SceneDoc, _ g: PlaceGraph, resizeAt: Int? = nil, to resized: PlaceGraph? = nil)
        -> [DirectorOutput]
    {
        var r = Rig(d)
        r.director = Director(doc: d, graph: g, seed: 0)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var riding: [DirectorOutput] = []
        while r.t < 120, riding.isEmpty || r.last!.man.pose == .surf {
            if riding.count == resizeAt, let resized {
                r.director.resize(resized)
                r.last = nil  // the window moved under him; that is not a step of his
            }
            // The ride ends under the window's bottom edge, and he is set down inside it as after any ride: not a step.
            r.cuts = riding.count >= 14 * 24
            let o = r.at(r.t + 1.0 / 24)
            if o.man.pose == .surf { riding.append(o) }
        }
        return riding
    }

    /// On a ride he is drawn raised by its height in the air, linear between its keys: a two-second rigid ride from the
    /// terrace whose middle key has him 20 over the ground has him 20 up there and on the ground at its ends, his feet's
    /// row the ground's all through.
    @Test func onARideHeIsDrawnRaisedByItsHeight() throws {
        var d = Self.slopeDoc(rigid: true)
        d.tracks["ski"] = Track(
            loop: 60,
            keys: [
                TrackKey(t: 0, place: "terrace"),
                TrackKey(t: 1, place: "terrace", by: TrackOffset(dx: 10, dy: 0), lift: 20),
                TrackKey(t: 2, place: "terrace", by: TrackOffset(dx: 20, dy: 0)),
            ], rigid: true)
        d.scripts["run"]!.steps[0].seconds = 2
        let g = Self.sized(d, 960, 600)
        let terrace = try #require(g.point("terrace"))
        let ride = Self.slopeRide(d, g)
        try #require(ride.count >= 2 * 24 - 1, "the ride's 2 s: \(ride.count)")
        #expect(ride.first?.man.lift == 0)
        #expect(ride.last.map { $0.man.lift <= 1 } == true, "\(ride.last?.man.lift ?? -1)")
        // At its middle key, 10 right of the terrace.
        let middle = try #require(ride.first { $0.man.x == terrace.x + 10 })
        #expect(abs(middle.man.lift - 20) <= 1, "\(middle.man.lift)")
        #expect(ride.allSatisfy { $0.man.feetRow == terrace.y }, "the ground under him stays the terrace's row")
    }

    /// A rigid ride keeps its shape at every window height: from the tall windows to the smallest, where the slope's
    /// lower places all lie under the bottom edge, his spot less the first place's is the same at every tick.
    @Test func aRigidRideKeepsItsShapeAtEveryHeight() throws {
        let d = Self.slopeDoc(rigid: true)
        func shape(_ width: Int, _ height: Int) throws -> [[Int]] {
            let g = Self.sized(d, width, height)
            let first = try #require(g.point("terrace"))
            return Self.slopeRide(d, g).map { [$0.man.x - first.x, $0.man.feetRow - first.y] }
        }
        let full = try shape(1512, 982)
        #expect(full.count == 14 * 24, "the ride's 14 s: \(full.count)")
        // At the middle key he is where `mid` lies from the terrace as the anchors have it: 30 right, 190 rows down.
        #expect(full.count > 7 * 24 && full[7 * 24] == [30, 190], "\(full.count > 7 * 24 ? full[7 * 24] : [])")
        for (width, height) in [(360, 200), (640, 400), (960, 700), (960, 600)] {
            let other = try shape(width, height)
            let differs = zip(full, other).enumerated().first { $0.element.0 != $0.element.1 }
            #expect(
                other.count == full.count && differs == nil,
                "\(width)x\(height): \(other.count) ticks, first differs at \(differs.map { "\($0.offset): \($0.element)" } ?? "none")")
        }
    }

    /// A track that is not rigid reads every key's place held in the window, as before: at 640 × 400 the middle key
    /// is clamped to the bottom row, where the rigid ride goes on under it.
    @Test func aTrackThatIsNotRigidIsPlayedAsBefore() throws {
        let plain = Self.slopeDoc(rigid: false)
        let g = Self.sized(plain, 640, 400)
        let mid = try #require(g.point("mid"))
        let ride = Self.slopeRide(plain, g)
        try #require(ride.count > 7 * 24)
        let atMid = ride[7 * 24].man
        #expect(atMid.x == mid.x && atMid.feetRow == mid.y, "\(atMid.x), \(atMid.feetRow)")
        let rigid = Self.slopeRide(Self.slopeDoc(rigid: true), Self.sized(Self.slopeDoc(rigid: true), 640, 400))
        try #require(rigid.count > 7 * 24)
        #expect(rigid[7 * 24].man.feetRow > ride[7 * 24].man.feetRow, "the rigid ride goes on under the clamped key")
    }

    /// The window changes size mid-ride: from the next tick he is on the rigid line of the new window at the ride's
    /// clock, not on the old window's.
    @Test func aResizeMidRideKeepsHimOnTheLineOfTheNewSize() throws {
        let d = Self.slopeDoc(rigid: true)
        let before = Self.sized(d, 960, 600), after = Self.sized(d, 960, 700)
        let first = try #require(after.point("terrace"))
        let k = 9 * 24
        let ride = Self.slopeRide(d, before, resizeAt: k, to: after)
        try #require(ride.count > k + 1)
        for tick in [k, k + 1] {
            // On the second leg, from mid (30 right of the terrace and 190 rows down) to the valley (60 right and 340
            // down, under the new window's bottom edge) over 7 s, from the terrace as the new window holds it; the
            // ride's clock runs a hair past the tick, where the step that waited for him was pinned.
            let f = (Double(tick) / 24 + 1e-6 - 7) / 7
            let spot = (x: first.x + Int((30 + 30 * f).rounded()), y: first.y + Int((190 + 150 * f).rounded()))
            #expect(
                ride[tick].man.x == spot.x && ride[tick].man.feetRow == spot.y,
                "tick \(tick): \(ride[tick].man.x), \(ride[tick].man.feetRow) not \(spot)")
        }
    }

    /// A resize in the middle of a visit moves what stands by him with him: `shownAt` follows the place to the new
    /// window.
    @Test func aResizeMovesWhatStandsByHim() {
        var places = Self.places
        places["bench"] = Anchor(x: 100, y: 0, fromRight: true)
        let ufo = SceneScript(steps: [ScriptStep(seconds: 30, show: ["saucer"])], schedules: ["gust-9"])
        let d = Self.doc(places: places, paths: Self.paths, routine: Self.routine, alarmPlace: "lantern", scripts: ["abduction": ufo])
        var r = Rig(d)
        r.asleep = true
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 30)]
        #expect(r.at(6).shownAt["saucer"]?.x == 860)
        r.director.resize(Self.graph(d, width: 1200))
        r.last = nil  // the window moved under him; that is not a step of his
        #expect(r.at(7).shownAt["saucer"]?.x == 1100)
    }

    /// "by:<place>" holds while he is at the place, out of sight on a hidden step there included; "at:<place>" only
    /// while he is in sight.
    @Test func byHoldsWhileHeIsTakenFromThere() {
        let ufo = SceneScript(steps: [ScriptStep(seconds: 1), ScriptStep(seconds: 5, hidden: true)], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["abduction": ufo]))
        let before = r.at(5)
        #expect(before.man.place == "pier")
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 6)]
        let taken = r.at(8)
        #expect(taken.man.hidden)
        let world = Self.world(8)
        let isAt = { (place: String) in taken.man.place == place }
        let standsAt = { (place: String) in !taken.man.hidden && taken.man.place == place }
        #expect(StateCondition(all: ["by:pier"]).holds(world: world, signals: SceneSignals(), lit: false, standsAt: standsAt, isAt: isAt))
        #expect(!StateCondition(all: ["at:pier"]).holds(world: world, signals: SceneSignals(), lit: false, standsAt: standsAt, isAt: isAt))
    }

    @Test func resizeReAimsWithoutJump() {
        let d = Self.standard()
        var r = Rig(d)
        _ = r.at(5)
        r.ask(.asking)
        _ = r.at(r.t + 2)
        r.director.resize(Self.graph(d, width: 1200))
        let out = r.at(r.t + 30)
        #expect(out.man.pose == .lantern)
    }

    /// A gust at the watch that takes him 8 pt out and back in 2 s, and a window half again as tall, whose ground
    /// lies 200 rows lower: a spot of the old window read in the new one is 200 rows up in the air.
    static let outAndBack = gustDoc(
        [
            TrackKey(t: 0, place: "watch"), TrackKey(t: 1, place: "watch", by: TrackOffset(dx: 8, dy: 0)),
            TrackKey(t: 2, place: "watch"),
        ], seconds: 2)
    static func taller(_ d: SceneDoc) -> PlaceGraph { graph(d, height: 900, horizonRow: 600) }

    /// The window changes size on the frame a ride ends: he is set down where the ride left him in the window as it
    /// now is, at his watch, and not where that spot lay in the old window. (A gust that ended while the window was
    /// dragged left him in the sky, and he walked back to the lighthouse from there.)
    @Test func aRideThatEndsAsTheWindowChangesSizeSetsHimDownInTheNewWindow() {
        let d = Self.outAndBack
        var r = Rig(d)
        _ = Self.rideBegun(&r)
        #expect(r.at(r.t + 2 - 1.0 / 24).man.pose == .blown, "the ride's last tick")
        r.director.resize(Self.taller(d))
        r.last = nil  // the window moved under him; that is not a step of his
        let down = r.at(r.t + 1.0 / 24)
        #expect(down.man.pose == .brace && down.man.place == "watch", "\(down.man.pose) at \(down.man.place ?? "no place")")
        #expect(down.man.x == 600 && down.man.feetRow == 600, "\(down.man.x), \(down.man.feetRow)")
    }

    /// The same when the alarm cuts the ride short on that frame: he is set down where the ride had him, 8 pt out
    /// from his watch on the new window's ground.
    @Test func aRideCutShortAsTheWindowChangesSizeSetsHimDownInTheNewWindow() {
        let d = Self.outAndBack
        var r = Rig(d)
        r.cuts = true
        _ = Self.rideBegun(&r)
        let out = r.at(r.t + 1)
        #expect(out.man.pose == .blown && out.man.x == 608 && out.man.feetRow == 400, "\(out.man.x), \(out.man.feetRow)")
        r.director.resize(Self.taller(d))
        r.last = nil
        r.ask(.asking)
        let cut = r.at(r.t + 1.0 / 24)
        #expect(cut.routine == "alarm")
        #expect(cut.man.x == 608 && cut.man.feetRow == 600, "\(cut.man.x), \(cut.man.feetRow)")
    }

    /// A ride that began where he stood, its first key at a place no path leads to, stops drawing him when a resize
    /// has it wait for him again: he is shown back at his place, and a cut then leaves him there, where he was last
    /// drawn, and never sets him down at the spot on the track the ride had him at before. That the resize takes him
    /// off the track at all is a fault of its own, written down and not this test's claim: the day it is mended this
    /// test has no frame to stand on and goes.
    @Test func aRideThatStoppedDrawingHimSetsHimDownNowhereElse() {
        var places = Self.places
        places["r0"] = Anchor(x: 500, y: 0)
        places["r1"] = Anchor(x: 540, y: 0)
        let ride = Track(loop: 60, keys: [TrackKey(t: 0, place: "r0"), TrackKey(t: 4, place: "r1")])
        let surf = SceneScript(steps: [ScriptStep(seconds: 4, pose: .surf, ride: "ride")], schedules: ["gust-9"])
        let d = Self.doc(
            places: places, paths: Self.paths, routine: Self.routine, alarmPlace: "lantern", tracks: ["ride": ride],
            scripts: ["surf": surf])
        var r = Rig(d)
        r.everyday = true
        r.cuts = true
        #expect(r.at(5).man.place == "pier")
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        // No path leads to the ride's start, so the step does not wait for him there: after his look toward it the
        // ride takes him from where he stands.
        var o = r.at(r.t + 1.0 / 24)
        while o.man.x < 500, r.t < 10 { o = r.at(r.t + 1.0 / 24) }
        let riding = r.at(r.t + 1.5)
        #expect(riding.man.place == nil && riding.man.x == 515, "on the track: \(riding.man.x)")
        r.director.resize(Self.graph(d))
        let back = r.at(r.t + 1.0 / 24)
        #expect(back.man.x == 300, "the setup: the step waits for him again and he is shown at the pier: \(back.man.x)")
        r.ask(.asking)
        let cut = r.at(r.t + 1.0 / 24)
        #expect(cut.routine == "alarm")
        #expect(abs(cut.man.x - 300) <= 2, "still by the pier, not back on the track: \(cut.man.x)")
    }

    // MARK: Review fixes

    static let slowDoor = Self.doc(
        places: Self.places,
        paths: [
            PathEdge(from: "bench", to: "pier", kind: .walk), PathEdge(from: "pier", to: "lantern", kind: .walk),
            PathEdge(from: "lantern", to: "top", kind: .door, seconds: 20),
        ], routine: Self.routine, alarmPlace: "lantern")

    @Test func aDoneAfterAskingKeepsItsLightAndItsClock() {
        var r = Rig(Self.standard())
        r.ask(.asking)
        #expect(r.at(130).light == .urgent)
        r.ask(.done)
        #expect(r.at(131).light == .done)
        #expect(r.at(400).light == .done)
        #expect(!r.last!.lightSweeps)
    }

    @Test func aQuestionWhileClimbingAwayFromTheLantern() {
        var r = Rig(Self.slowDoor)
        r.ask(.asking)
        _ = r.at(30)
        r.ask(.none)
        _ = r.at(31)
        r.storm = true
        var guardT = 0
        while !r.last!.man.hidden && guardT < 24 * 60 {
            _ = r.at(r.t + 1.0 / 24)
            guardT += 1
        }
        #expect(r.last!.man.hidden)
        r.ask(.asking)
        let asked = r.t
        #expect(r.at(asked + 14.5).light == .off)
        #expect(r.last!.man.hidden)
        let lit = r.at(asked + 15)
        #expect(lit.light == .asking)
        #expect(lit.man.hidden)
        // he comes out at the top, goes back in, and ends at the lantern without a jump
        _ = r.at(asked + 80)
        #expect(r.last!.man.pose == .lantern)
        #expect(r.last!.man.x == 700)
    }

    @Test func theAlarmEndsACatchAndItPlaysAfterwards() {
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        #expect(r.at(10.3).shown == ["fish"])
        r.ask(.done)
        let during = r.at(10.5)
        #expect(during.shown.isEmpty)
        #expect(during.routine == "alarm")
        #expect(r.at(15).shown.isEmpty)
        r.ask(.none)
        var seen: [Set<String>] = []
        var played = false
        while r.t < 60 {
            let o = r.at(r.t + 1.0 / 24)
            if o.shown == ["fish"], !played {
                played = true
                // it plays where he is back at rest: at the pier, not at the lantern
                #expect(o.man.x == 300)
            }
            if seen.last != o.shown { seen.append(o.shown) }
        }
        #expect(played)
        #expect(seen.contains(["fish", "splash"]))
        #expect(seen.last == [])
    }

    @Test func aTenthDuringTheAlarmPlaysAfterwards() {
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript]))
        _ = r.at(10)
        r.ask(.asking)
        _ = r.at(12)
        r.signals.lastTenthAt = Self.date(12)
        _ = r.at(13)
        r.signals.lastTenthAt = Self.date(13)
        #expect(r.at(14).shown.isEmpty)
        #expect(r.at(40).shown.isEmpty)
        r.ask(.none)
        var sawFish = false, sawSplash = false
        while r.t < 80 {
            let o = r.at(r.t + 1.0 / 24)
            if o.shown.contains("fish") { sawFish = true }
            if o.shown.contains("splash") { sawSplash = true }
        }
        #expect(sawFish && sawSplash)
        #expect(r.last!.shown.isEmpty)
    }

    @Test func theGrillGoesOnThroughAnAlarm() {
        let grill = SceneScript(steps: [
            ScriptStep(seconds: 2, pose: .grill, show: ["grill"]), ScriptStep(seconds: 2, show: ["smoke"]),
        ])
        var r = Rig(Self.standard(scripts: ["grill": grill]))
        _ = r.at(5)
        r.signals.compactingSince = Self.date(5)
        #expect(r.at(5.5).shown == ["grill"])
        r.ask(.asking)
        #expect(r.at(6.5).shown == ["grill"])
        let late = r.at(8)
        #expect(late.shown == ["grill", "smoke"])
        #expect(late.routine == "alarm")
    }

    @Test func aTimeThatIsNotFiniteNeverTraps() {
        var r = Rig(Self.standard())
        r.dark = true
        r.iss = true
        _ = r.at(2)
        for t in [Double.infinity, -.infinity, .nan, 1e300, -5] {
            let out = r.director.update(world: Self.world(2, dark: true, iss: true), signals: SceneSignals(), at: t)
            #expect(out.man.x % SceneGrid.manScale == 0)
        }
        let out = r.director.update(world: Self.world(3, dark: true, iss: true), signals: SceneSignals(), at: 1e300)
        #expect(out.man.pose == .wave)
    }

    @Test func aScriptWithNoStepsCannotTrap() {
        let empty = SceneScript(steps: [], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["catch": empty, "grill": empty, "gust": empty]))
        _ = r.at(5)
        r.signals.lastTenthAt = Self.date(5)
        r.signals.compactingSince = Self.date(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 1, age: 0, length: 3)]
        #expect(r.at(7).shown.isEmpty)
    }

    @Test func aWalkKeyAtTheLoopStartSetsOffBeforeTheWrap() {
        // 36 of his pixels apart, 3 s of walking whatever his size.
        let far = 100 + 36 * SceneGrid.manScale
        let d = Self.doc(
            places: ["a": Anchor(x: 100, y: 0), "b": Anchor(x: far, y: 0)],
            paths: [PathEdge(from: "a", to: "b", kind: .walk)],
            routine: [RoutineEntry(name: "loop", when: Self.cond("always"), track: "day")], alarmPlace: "a",
            tracks: [
                "day": Track(
                    loop: 60,
                    keys: [
                        TrackKey(t: 2, place: "a", pose: .gaze, walk: true),
                        TrackKey(t: 30, place: "b", pose: .fish, walk: true),
                    ])
            ])
        var r = Rig(d)
        #expect(r.at(26.5).man.x == 100)
        #expect(r.at(27.5).man.pose == .walk)
        #expect(r.at(31).man.x == far)
        #expect(r.at(58).man.pose == .fish)
        let wrapping = r.at(59.5)
        #expect(wrapping.man.pose == .walk)
        #expect(wrapping.man.x < far)
        #expect(r.at(63).man.x == 100)
        #expect(r.last!.man.pose == .gaze)
    }

    /// A step that names a place begins once he stands there: until then its seconds do not run and it shows and
    /// hides nothing, so a catch at the bench is landed at the bench however far he had to walk to it.
    @Test func aStepWithAPlaceWaitsForHim() {
        let atBench = SceneScript(steps: [
            ScriptStep(seconds: 1, place: "bench", pose: .land, show: ["landing"]),
            ScriptStep(seconds: 1.5, place: "bench", pose: .land, show: ["swing"]),
        ])
        var r = Rig(Self.standard(scripts: ["catch": atBench]))
        #expect(r.at(10).man.x == 300)
        r.signals.lastTenthAt = Self.date(10)
        // 200 of his pixels at 12 a second, and a turn: he is on his way for over 16 s, and nothing is shown.
        var arrived: Double?
        while r.t < 40 {
            let o = r.at(r.t + 1.0 / 24)
            if o.man.place == "bench" {
                arrived = r.t
                break
            }
            #expect(o.shown.isEmpty, "shown on the way at \(r.t)")
        }
        guard let arrived else {
            Issue.record("he never got to the bench")
            return
        }
        #expect(arrived > 26)
        let landing = r.at(arrived + 0.5)
        #expect(landing.shown == ["landing"])
        #expect(landing.man.pose == .land)
        #expect(r.at(arrived + 1.2).shown == ["landing", "swing"])
        let over = r.at(arrived + 2.6)
        #expect(over.shown.isEmpty)
        #expect(over.routine == "day")
    }

    /// An item a script shows carries the scene time its step began, so a flipbook shown by a script can play from
    /// its first frame there.
    @Test func shownItemsCarryWhenTheirStepBegan() {
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        let landing = r.at(10.5)
        #expect(abs((landing.shownSince["fish"] ?? -1) - 10) < 1e-6)
        let splash = r.at(11.2)
        #expect(abs((splash.shownSince["fish"] ?? -1) - 10) < 1e-6)
        #expect(abs((splash.shownSince["splash"] ?? -1) - 11) < 1e-6)
        #expect(r.at(12.6).shownSince.isEmpty)
    }

    /// What a catch shows at a step not yet begun is withheld: the engine holds back a counted item's newest copy
    /// until then, so the new fish is not on the line before it is landed. A catch waiting for the alarm to end
    /// withholds all it shows.
    @Test func aCatchWithholdsWhatItShowsLater() {
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript]))
        #expect(r.at(10).withheld.isEmpty)
        r.signals.lastTenthAt = Self.date(10)
        #expect(r.at(10.5).withheld == ["splash"])
        #expect(r.at(11.2).withheld.isEmpty)
        #expect(r.at(12.6).withheld.isEmpty)
        r.ask(.asking)
        _ = r.at(14)
        r.signals.lastTenthAt = Self.date(14)
        #expect(r.at(15).withheld == ["fish", "splash"])
        r.ask(.none)
        var played = false
        while r.t < 80 {
            let o = r.at(r.t + 1.0 / 24)
            if o.shown == ["fish"] {
                played = true
                #expect(o.withheld == ["splash"])
            }
        }
        #expect(played)
        #expect(r.last!.withheld.isEmpty)
    }

    /// A script that starts at a later step (a compaction long under way, or its embers alone) shows nothing of the
    /// steps it jumped over until he is there: while a step waits for him, only what steps that began with him there
    /// showed is shown.
    @Test func aScriptStartedLateShowsNothingUntilHeIsThere() {
        let grill = SceneScript(steps: [
            ScriptStep(seconds: 2, place: "bench", pose: .light, show: ["stones"]),
            ScriptStep(seconds: 8, place: "bench", pose: .grill, show: ["fire"]),
        ])
        var r = Rig(Self.standard(scripts: ["grill": grill]))
        _ = r.at(10)
        r.signals.compactingSince = Self.date(-20)
        var arrived: Double?
        while r.t < 40 {
            let o = r.at(r.t + 1.0 / 24)
            if o.man.place == "bench" {
                arrived = r.t
                break
            }
            #expect(o.shown.isEmpty, "shown on the way at \(r.t): \(o.shown)")
        }
        #expect(arrived != nil)
        #expect(r.at(r.t + 0.5).shown == ["stones", "fire"])
        // Its embers alone: over before he could get there, so nothing shows at all.
        var e = Rig(Self.standard(scripts: ["grill": grill]))
        _ = e.at(10)
        e.signals.compactedAt = Self.date(10)
        while e.t < 20 { #expect(e.at(e.t + 1.0 / 24).shown.isEmpty, "embers at \(e.t)") }
    }

    /// A step may say which way he faces there: arrived at the bench walking left, he turns to face right.
    @Test func aStepSaysWhichWayHeFaces() {
        let facing = SceneScript(steps: [ScriptStep(seconds: 2, place: "bench", pose: .grill, facingRight: true)])
        var r = Rig(Self.standard(scripts: ["catch": facing]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        var there: DirectorOutput?
        while r.t < 40, there == nil {
            let o = r.at(r.t + 1.0 / 24)
            if o.man.place == "bench" { there = r.at(r.t + 0.5) }
        }
        #expect(there?.man.pose == .grill)
        #expect(there?.man.facingRight == true)
    }

    /// While the scene stands still he cannot walk, so a step does not wait for him: the script keeps its own clock
    /// (update(still:)). A step at a place he is not at completes without drawing or hiding anything, since its items
    /// are drawn where he would be (a landing at an empty rod); what it shows stays withheld until the script ends,
    /// so the newest fish simply appears on the line then. A step without a place still plays.
    @Test func aStillSceneDoesNotWaitForHim() {
        let atBench = SceneScript(steps: [
            ScriptStep(seconds: 1, show: ["stones"]),
            ScriptStep(seconds: 1, place: "bench", pose: .land, show: ["landing"], hide: ["rod"]),
            ScriptStep(seconds: 1.5, place: "bench", pose: .fish, show: ["cast", "fish"]),
        ])
        var d = Director(doc: Self.standard(scripts: ["catch": atBench]), graph: Self.graph(Self.standard()))
        var signals = SceneSignals()
        var t = 0.0
        func tick(_ until: Double) -> DirectorOutput {
            var out: DirectorOutput!
            while t < until - 1e-9 {
                t += 1.0 / 24
                out = d.update(world: Self.world(t), signals: signals, at: t, still: true)
            }
            return out
        }
        _ = tick(10)
        signals.lastTenthAt = Self.date(10)
        let stones = tick(10.5)
        #expect(stones.shown == ["stones"])
        #expect(stones.withheld == ["landing", "cast", "fish"])
        let landing = tick(11.5)
        #expect(landing.man.place != "bench")
        #expect(landing.shown == ["stones"] && landing.hiddenItems.isEmpty, "\(landing.shown) \(landing.hiddenItems)")
        #expect(landing.withheld == ["landing", "cast", "fish"])
        let cast = tick(12.8)
        #expect(cast.shown == ["stones"])
        #expect(cast.withheld.contains("fish"))
        let over = tick(13.6)
        #expect(over.shown.isEmpty && over.withheld.isEmpty)
        #expect(over.routine == "day")
    }

    /// In a still scene a step at the place he stands plays as it does when the scene moves.
    @Test func aStillSceneStillPlaysAStepWhereHeStands() {
        let atPier = SceneScript(steps: [ScriptStep(seconds: 1, place: "pier", pose: .land, show: ["landing"])])
        var d = Director(doc: Self.standard(scripts: ["catch": atPier]), graph: Self.graph(Self.standard()))
        var signals = SceneSignals()
        var t = 0.0
        var out: DirectorOutput!
        while t < 10 - 1e-9 {
            t += 1.0 / 24
            out = d.update(world: Self.world(t), signals: signals, at: t, still: t > 5)
        }
        #expect(out.man.place == "pier")
        signals.lastTenthAt = Self.date(10)
        while t < 10.5 - 1e-9 {
            t += 1.0 / 24
            out = d.update(world: Self.world(t), signals: signals, at: t, still: true)
        }
        #expect(out.shown == ["landing"])
        #expect(out.man.pose == .land)
    }

    /// A pause in the updates longer than the waiting step (a window hidden, the app napping) neither skips the
    /// step nor drops the script: the step stays the one in charge until he is there.
    @Test func aLongPauseNeitherSkipsNorDropsAWaitingStep() {
        let atBench = SceneScript(steps: [
            ScriptStep(seconds: 1, place: "bench", pose: .land, show: ["landing"]),
            ScriptStep(seconds: 1.5, place: "bench", pose: .land, show: ["swing"]),
        ])
        var r = Rig(Self.standard(scripts: ["catch": atBench]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        #expect(r.at(10.5).shown.isEmpty)
        // One update 100 s later: he has walked to the bench meanwhile, and the landing begins now.
        let late = r.director.update(world: Self.world(110.5), signals: r.signals, at: 110.5)
        #expect(late.man.place == "bench")
        #expect(late.shown == ["landing"], "\(late.shown)")
        #expect(late.withheld == ["swing"])
        let next = r.director.update(world: Self.world(111.7), signals: r.signals, at: 111.7)
        #expect(next.shown == ["landing", "swing"])
    }

    /// An item an earlier step showed plays on while a later step waits for him: its age since it was shown grows
    /// with the scene's clock, whatever the wait does to the script's start. (Until task 8 it stood frozen, and Lighthouse's
    /// wave held its frame at every carve of his ride.)
    @Test func anEarlierItemPlaysOnWhileALaterStepWaits() {
        let script = SceneScript(steps: [
            ScriptStep(seconds: 1, show: ["stones"]),
            ScriptStep(seconds: 2, place: "bench", show: ["fire"]),
        ])
        var r = Rig(Self.standard(scripts: ["catch": script]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        let first = r.at(12)
        let second = r.at(15)
        #expect(first.man.place != "bench" && second.man.place != "bench")
        #expect(first.shown == ["stones"] && second.shown == ["stones"])
        let ageA = 12 - (first.shownSince["stones"] ?? 0), ageB = 15 - (second.shownSince["stones"] ?? 0)
        #expect(abs(ageA - 2) < 0.05 && abs(ageB - 5) < 0.05, "\(ageA), \(ageB)")
    }

    /// A step at a place he cannot get to does not wait for him: it plays where he is.
    @Test func aStepAtAPlaceHeCannotReachDoesNotWait() {
        var places = Self.places
        places["island"] = Anchor(x: 500, y: 0)
        let d = Self.doc(
            places: places, paths: Self.paths, routine: Self.routine, alarmPlace: "lantern",
            scripts: ["catch": SceneScript(steps: [ScriptStep(seconds: 1, place: "island", show: ["landing"])])])
        var r = Rig(d)
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        #expect(r.at(10.5).shown == ["landing"])
        #expect(r.at(11.2).shown.isEmpty)
    }

    @Test func nightReactionsLeaveBusyPosesAlone() {
        var entries = Self.routine
        entries[6] = RoutineEntry(name: "night", when: Self.cond("dark"), place: "bench", pose: .surf)
        var r = Rig(Self.doc(places: Self.places, paths: Self.paths, routine: entries, alarmPlace: "lantern"))
        r.dark = true
        r.iss = true
        #expect(r.at(20).man.pose == .surf)
    }

    // MARK: Held frames and a ride's drawings

    /// A script with one step that names no place, started by a gust event where he stands.
    static func visit(_ steps: [ScriptStep]) -> SceneScript { SceneScript(steps: steps, schedules: ["gust-9"]) }

    /// A routine that only plays the track "day", one key at the pier in walk, holding frame 1.
    static func heldDoc(scripts: [String: SceneScript] = [:]) -> SceneDoc {
        let day = Track(loop: 60, keys: [TrackKey(t: 0, place: "pier", pose: .walk, frame: 1, walk: true)])
        return doc(
            places: places, paths: paths, routine: [RoutineEntry(name: "day", when: cond("always"), track: "day")],
            alarmPlace: "lantern", tracks: ["day": day], scripts: scripts)
    }

    @Test func aStepHoldsItsFrame() {
        var r = Rig(Self.standard(scripts: ["visit": Self.visit([ScriptStep(seconds: 2, pose: .walk, frame: 1)])]))
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        for at in [0.0, 0.4] {
            let o = r.at(start + at)
            #expect(o.man.pose == .walk && o.man.frame == 1, "at \(at): \(o.man.pose) \(o.man.frame)")
        }
    }

    @Test func aRoutineKeyHoldsItsFrame() {
        var r = Rig(Self.heldDoc())
        for at in [1.0, 1.2, 1.5, 2.0, 3.3, 7.9] {
            let o = r.at(at)
            #expect(o.man.place == "pier" && o.man.pose == .walk && o.man.frame == 1, "at \(at): \(o.man.frame)")
        }
    }

    /// `fish` in a script keeps the stance of the pass: a step in the routine key's pose without a frame of its own
    /// shows the key's frame; one that names a frame, or another pose, shows its own.
    @Test func aStepInTheKeysPoseKeepsTheKeysFrame() {
        let visit = Self.visit([
            ScriptStep(seconds: 1, pose: .walk), ScriptStep(seconds: 1, pose: .walk, frame: 0),
            ScriptStep(seconds: 1, pose: .look),
        ])
        var r = Rig(Self.heldDoc(scripts: ["visit": visit]))
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        let first = r.at(start + 0.5)
        #expect(first.man.pose == .walk && first.man.frame == 1, "\(first.man.frame)")
        let second = r.at(start + 1.5)
        #expect(second.man.pose == .walk && second.man.frame == 0, "\(second.man.frame)")
        let third = r.at(start + 2.5)
        #expect(third.man.pose == .look && third.man.frame == 0)
    }

    // MARK: His skis under his arm

    /// Ticks from the catch at 10 s until he stands at `place`, with the pose and frame of each tick on which he moved;
    /// nil if he never got there.
    static func walkedTo(_ place: String, _ r: inout Rig, by end: Double) -> (arrived: Double, moving: [ManPlacement])? {
        var moving: [ManPlacement] = []
        var before = r.last!.man
        while r.t < end {
            let o = r.at(r.t + 1.0 / 24)
            if o.man.place == place { return (r.t, moving) }
            if o.man.x != before.x || o.man.feetRow != before.feetRow { moving.append(o.man) }
            before = o.man
        }
        return nil
    }

    /// A step that carries his skis has him walk to its place with them under his arm and stand there with them; the
    /// next step, which carries nothing, has him walk off as he always does.
    @Test func aStepThatCarriesHisSkisHasHimWalkWithThem() throws {
        let skis = SceneScript(steps: [
            ScriptStep(seconds: 2, place: "bench", carry: .skis), ScriptStep(seconds: 2, place: "pier"),
        ])
        var r = Rig(Self.standard(scripts: ["catch": skis]))
        #expect(r.at(10).man.place == "pier")
        r.signals.lastTenthAt = Self.date(10)
        let there = try #require(Self.walkedTo("bench", &r, by: 40))
        #expect(there.moving.count > 24, "he walked \(there.moving.count) ticks")
        for man in there.moving {
            #expect(man.pose == .skiCarry && man.frame < ManSkiCarry.stand, "\(man.pose) \(man.frame) on his way")
        }
        let standing = r.at(there.arrived + 1)
        #expect(standing.man.pose == .skiCarry && standing.man.frame == ManSkiCarry.stand)
        let back = try #require(Self.walkedTo("pier", &r, by: there.arrived + 40))
        #expect(back.moving.count > 24, "he walked \(back.moving.count) ticks")
        for man in back.moving { #expect(man.pose == .walk, "\(man.pose) \(man.frame) on his way back") }
    }

    /// A step that carries his skis and names a pose of its own has him walk there with them under his arm, and
    /// shows him at rest in its pose.
    @Test func aStepsOwnPoseWinsOverTheCarry() throws {
        let lay = SceneScript(steps: [
            ScriptStep(seconds: 2, place: "bench", pose: .ski, frame: ManSki.layDown, carry: .skis)
        ])
        var r = Rig(Self.standard(scripts: ["catch": lay]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        let there = try #require(Self.walkedTo("bench", &r, by: 40))
        #expect(!there.moving.isEmpty && there.moving.allSatisfy { $0.pose == .skiCarry })
        let laying = r.at(there.arrived + 1)
        #expect(laying.man.pose == .ski && laying.man.frame == ManSki.layDown, "\(laying.man.pose) \(laying.man.frame)")
    }

    /// A step that shows the walk with his skis and names no frame steps through its walk, never through the stand,
    /// the turn or the frames at the wall (a review finding: the clock cycled all six).
    @Test func aStepInTheWalkWithHisSkisWithNoFrameOnlyWalks() throws {
        let hold = SceneScript(steps: [ScriptStep(seconds: 6, place: "bench", pose: .skiCarry)])
        var r = Rig(Self.standard(scripts: ["catch": hold]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        let there = try #require(Self.walkedTo("bench", &r, by: 40))
        var seen = Set<Int>()
        for k in 1...96 {
            let s = r.at(there.arrived + Double(k) / 24)
            if s.man.pose == .skiCarry { seen.insert(s.man.frame) }
        }
        #expect(!seen.isEmpty && seen.isSubset(of: [ManSkiCarry.walk, ManSkiCarry.walk + 1]), "\(seen.sorted())")
    }

    /// A step that carries his skis on his back has him walk to it in `skiBack` and climb a ladder that stays in sight
    /// in `ladderCarry`, and stand at its top in `skiBack`; the next step, which carries nothing, has him climb down in
    /// `ladder`. The ladder is a hidden edge of 2 s from the bench to an eave 48 rows over it.
    @Test func aStepThatCarriesOnHisBackWalksInThatPose() throws {
        var places = Self.places
        places["eave"] = Anchor(x: 100, y: 48)
        let ladder = Way(
            out: [
                WayKey(t: 0, dx: 0, dy: -48, pose: .ladder, facingRight: true),
                WayKey(t: 2, dx: 0, dy: 0, pose: .ladder, facingRight: true),
            ],
            clip: WayClip(x: -10, y: -90, width: 50, height: 100), sight: true)
        let paths = Self.paths + [
            PathEdge(from: "bench", to: "eave", kind: .hidden, seconds: 2, ways: PathWays(from: ladder))
        ]
        let up = SceneScript(steps: [
            ScriptStep(seconds: 2, place: "eave", carry: .skisOnBack), ScriptStep(seconds: 2, place: "bench"),
        ])
        var r = Rig(Self.doc(places: places, paths: paths, routine: Self.routine, alarmPlace: "lantern", scripts: ["catch": up]))
        #expect(r.at(10).man.place == "pier")
        r.signals.lastTenthAt = Self.date(10)
        let there = try #require(Self.walkedTo("eave", &r, by: 60))
        let walked = there.moving.filter { $0.way == nil }, climbed = there.moving.filter { $0.way != nil }
        #expect(walked.count > 24 && climbed.count >= 40, "walked \(walked.count), climbed \(climbed.count)")
        for man in walked {
            #expect(man.pose == .skiBack && man.frame < ManSkiBack.stand, "\(man.pose) \(man.frame) on his way")
        }
        for man in climbed { #expect(man.pose == .ladderCarry, "\(man.pose) \(man.frame) on the ladder") }
        let standing = r.at(there.arrived + 1)
        #expect(standing.man.pose == .skiBack && standing.man.frame == ManSkiBack.stand)
        let back = try #require(Self.walkedTo("bench", &r, by: there.arrived + 20))
        #expect(back.moving.count >= 40 && back.moving.allSatisfy { $0.pose == .ladder }, "\(back.moving.map(\.pose))")
    }

    // MARK: In the air

    /// A ride with a flight, in a step of three seconds: two seconds rigid from the terrace, 24 right, up to 24 over the ground at its middle and
    /// down again at its end, a pixel a tick, where he lands in `brace`.
    static func flightDoc() -> SceneDoc {
        var d = Self.slopeDoc(rigid: true)
        d.tracks["ski"] = Track(
            loop: 60,
            keys: [
                TrackKey(t: 0, place: "terrace"),
                TrackKey(t: 1, place: "terrace", by: TrackOffset(dx: 12, dy: 0), lift: 24),
                TrackKey(t: 2, place: "terrace", pose: .brace, by: TrackOffset(dx: 24, dy: 0)),
            ], rigid: true)
        // The step outlasts the track, so he stands at its landing key a second.
        d.scripts["run"]!.steps[0].seconds = 3
        return d
    }

    /// Plays the flight's ride up to the top of its flight, and returns the rig there with the terrace's spot.
    static func atTheTop(still: Bool = false) throws -> (rig: Rig, top: DirectorOutput, terrace: (x: Int, y: Int)) {
        let d = Self.flightDoc()
        let g = Self.sized(d, 960, 600)
        var r = Rig(d)
        r.director = Director(doc: d, graph: g, seed: 0)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var out = r.at(r.t + 1.0 / 24)
        while r.t < 60, out.man.lift < 24 { out = r.at(r.t + 1.0 / 24) }
        try #require(out.man.lift == 24 && out.ride == "ski" && out.script == "run", "\(out.man.lift) \(out.ride ?? "-")")
        return (r, out, try #require(g.point("terrace")))
    }

    /// The alarm at the top of a flight takes him only once he has landed: on every tick he is still in the air the
    /// ride's script has him on its track, coming down no faster than a fall; the tick he lands on is the ride's too, at
    /// its landing key in its pose; and he is let go on the tick after, his drawn row never moving more than a fall
    /// does and his feet a pixel a tick on the ground (Task 8: let go on the landing tick, he was drawn running a row
    /// on, 7 pixels from where he was in the air).
    @Test func aDropInTheAirWaitsForTheLanding() throws {
        var (r, top, terrace) = try Self.atTheTop()
        r.ask(.asking)
        var before = top
        var aloft = 0
        var landed: DirectorOutput?
        while r.t < 70 {
            let o = r.at(r.t + 1.0 / 24)
            #expect(abs(o.man.lift - before.man.lift) <= Int(SceneDocReader.Caps.airStep), "at \(r.t): \(before.man.lift) to \(o.man.lift)")
            if o.man.lift == 0 {
                landed = o
                break
            }
            aloft += 1
            #expect(o.script == "run" && o.ride == "ski", "at \(r.t): \(o.script ?? "-") \(o.ride ?? "-")")
            #expect(o.man.feetRow == terrace.y && (terrace.x...terrace.x + 24).contains(o.man.x), "at \(r.t): \(o.man.x)")
            before = o
        }
        #expect(aloft >= 22, "\(aloft) ticks in the air after the alarm")
        let ground = try #require(landed)
        #expect(ground.script == "run" && ground.ride == "ski", "the landing is the ride's: \(ground.script ?? "-")")
        #expect(ground.man.pose == .brace && ground.man.x == terrace.x + 24 && ground.man.feetRow == terrace.y,
            "at the landing key: \(ground.man.pose) \(ground.man.x), \(ground.man.feetRow)")
        let drawn = { (o: DirectorOutput) in o.man.feetRow - o.man.lift }
        #expect(abs(drawn(ground) - drawn(before)) <= Int(SceneDocReader.Caps.airStep))
        var last = ground
        for k in 1...24 {
            let o = r.at(r.t + 1.0 / 24)
            if k == 1 { #expect(o.script != "run" && o.ride == nil, "let go the tick after: \(o.script ?? "-")") }
            #expect(o.man.lift == 0)
            #expect(abs(o.man.x - last.man.x) <= 1 && abs(o.man.feetRow - last.man.feetRow) <= 1, "at \(r.t)")
            last = o
        }
    }

    /// A scene that stands still shows nothing moving, so nothing waits for a landing: the alarm at the top of a flight
    /// takes him from the ride at once, on the ground.
    @Test func inASceneThatStandsStillNothingWaitsForALanding() throws {
        var (r, _, _) = try Self.atTheTop()
        r.still = true
        r.ask(.asking)
        // A still scene shows him at once where the alarm wants him: no step of his.
        r.cuts = true
        let o = r.at(r.t + 1.0 / 24)
        #expect(o.script != "run" && o.ride == nil && o.man.lift == 0, "\(o.script ?? "-") \(o.ride ?? "-") \(o.man.lift)")
    }

    /// The standard places with a watch between the pier and the lantern, and a gust there: a ride in `blown` that
    /// shows a curl, then a brace at the watch that hides it.
    static func gustDoc(
        _ keys: [TrackKey], seconds: Double = 6, pose: ManPose = .blown, extra: [String: Anchor] = [:]
    ) -> SceneDoc {
        var places = Self.places
        places["watch"] = Anchor(x: 600, y: 0)
        places.merge(extra) { $1 }
        var paths = Self.paths
        paths.append(PathEdge(from: "pier", to: "watch", kind: .walk))
        paths.append(PathEdge(from: "watch", to: "lantern", kind: .walk))
        let gust = SceneScript(
            steps: [
                ScriptStep(seconds: seconds, pose: pose, facingRight: false, show: ["curl"], ride: "gust"),
                ScriptStep(seconds: 1, place: "watch", pose: .brace, hide: ["curl"]),
            ], schedules: ["gust-9"])
        return doc(
            places: places, paths: paths, routine: routine, alarmPlace: "lantern",
            tracks: ["gust": Track(loop: 60, keys: keys)], scripts: ["gust": gust])
    }

    /// Starts the gust and steps until the ride has begun: the tick he is first shown in `blown`, at the ride's
    /// clock 0.
    static func rideBegun(_ r: inout Rig) -> DirectorOutput {
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var o = r.at(r.t + 1.0 / 24)
        var n = 0
        while o.man.pose != .blown, n < 24 * 60 {
            o = r.at(r.t + 1.0 / 24)
            n += 1
        }
        #expect(o.man.pose == .blown && o.man.x == 600, "the ride began at the watch: \(o.man.x)")
        return o
    }

    @Test func aRideShowsTheDrawingOfTheKeyItHasReached() {
        let d = Self.gustDoc(
            [
                TrackKey(t: 0, place: "watch", pose: .brace),
                TrackKey(t: 1, place: "watch", pose: .walk, frame: 1, by: TrackOffset(dx: 2, dy: 0)),
                TrackKey(t: 2, place: "watch", by: TrackOffset(dx: 4, dy: 0)),
            ], seconds: 3, pose: .surf)
        var r = Rig(d)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var o = r.at(r.t + 1.0 / 24)
        var n = 0
        while o.man.pose != .brace, n < 24 * 60 {
            o = r.at(r.t + 1.0 / 24)
            n += 1
        }
        #expect(o.man.pose == .brace && o.man.x == 600, "the ride began at the watch, braced: \(o.man.x)")
        let begun = r.t
        #expect(r.at(begun + 0.5).man.pose == .brace)
        for at in [1.5, 2.5] {
            let o = r.at(begun + at)
            #expect(o.man.pose == .walk && o.man.frame == 1, "at \(at): \(o.man.pose) \(o.man.frame)")
        }
        #expect(r.largestStep <= 1)
    }

    /// Lighthouse's surf, whose ride's keys name no drawing: he surfs in the step's pose at the clock's frame, his feet on
    /// the track a tick at a time, as before keys could hold a drawing.
    @Test func aRideWithoutKeyPosesShowsTheStepsPose() throws {
        let doc = try WalkerResizeTests.lighthouse()
        let graph = Self.graph(doc)
        let track = Track(loop: doc.tracks["ride"]!.loop, keys: doc.tracks["ride"]!.keys.sorted { $0.t < $1.t })
        var r = Rig(doc)
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "surf", seed: 5, age: 0, length: 60)]
        var surfing: [DirectorOutput] = []
        while r.t < 120, surfing.isEmpty || r.last!.man.pose == .surf {
            let o = r.at(r.t + 1.0 / 24)
            if o.man.pose == .surf { surfing.append(o) }
        }
        #expect(surfing.count == 16 * 24, "the ride's 16 s: \(surfing.count)")
        for (k, o) in surfing.enumerated() {
            // The ride's clock runs a hair past the tick, where the step that waited for him was pinned.
            let clock = min(Double(k) / 24 + 1e-6, 16)
            let spot = track.spot(at: clock) { graph.point($0).map { ($0.x, $0.y) } }!
            #expect(o.man.frame == 0 && o.man.facingRight, "tick \(k): \(o.man.frame)")
            #expect(o.man.x == spot.x && o.man.feetRow == spot.y, "tick \(k): \(o.man.x), \(o.man.feetRow) not \(spot)")
        }
        #expect(r.largestStep <= 1)
    }

    /// A jump key holds him at the key before's spot and drawing until its tick, and on it puts him at its own spot in
    /// its drawing, in one tick.
    @Test func aJumpKeyPutsHimThereOnItsTick() {
        let d = Self.gustDoc(
            [
                TrackKey(t: 0, place: "watch"),
                TrackKey(t: 1, place: "watch", pose: .brace, by: TrackOffset(dx: 12, dy: 0), jump: true),
            ], seconds: 2)
        var r = Rig(d)
        _ = Self.rideBegun(&r)
        r.cuts = true
        let begun = r.t
        for k in 1..<24 {
            let o = r.at(begun + Double(k) / 24)
            #expect(o.man.pose == .blown && o.man.x == 600, "tick \(k): \(o.man.pose) \(o.man.x)")
        }
        let on = r.at(begun + 1)
        #expect(on.man.pose == .brace && on.man.x == 612 && on.man.feetRow == 400, "\(on.man.pose) \(on.man.x)")
    }

    /// Review Focus 1: a gust cut short by the alarm while he hangs out past the railing is set down where he was
    /// drawn, never left in `blown`, its curl hidden, and he runs from there back onto his paths and to the lantern.
    @Test func aGustCutByTheAlarmSetsHimDownAndHidesItsItems() {
        let out = TrackOffset(dx: 25, dy: 0)
        let d = Self.gustDoc([
            TrackKey(t: 0, place: "watch"), TrackKey(t: 2, place: "watch", by: out), TrackKey(t: 4, place: "watch", by: out),
            TrackKey(t: 6, place: "watch"),
        ])
        var r = Rig(d)
        _ = Self.rideBegun(&r)
        let mid = r.at(r.t + 3)
        #expect(mid.man.pose == .blown && mid.man.x == 625 && mid.shown.contains("curl"), "\(mid.man.x)")
        r.ask(.asking)
        let cut = r.at(r.t + 1.0 / 24)
        #expect(cut.routine == "alarm")
        #expect(cut.man.pose != .blown, "\(cut.man.pose)")
        #expect(!cut.shown.contains("curl"))
        #expect(abs(cut.man.x - 625) <= 1, "set down where he was drawn: \(cut.man.x)")
        let cutAt = r.t
        var there = false
        while r.t < cutAt + 8, !there {
            let o = r.at(r.t + 1.0 / 24)
            #expect(o.man.pose != .blown)
            there = o.man.place == "lantern" && o.man.pose == .lantern
        }
        #expect(there, "he ran to the lantern from where the gust left him")
        #expect(r.largestStep <= 1)
    }

    /// Review Focus 5: cut short nearer a place no path touches than his watch, he is set down on his paths, at the
    /// watch, and runs on to the lantern, never stuck.
    @Test func aCutRideNearAPlaceWithoutPathsStrandsOnHisPaths() {
        let out = TrackOffset(dx: 20, dy: 0)
        let d = Self.gustDoc(
            [
                TrackKey(t: 0, place: "watch"), TrackKey(t: 2, place: "watch", by: out),
                TrackKey(t: 4, place: "watch", by: out), TrackKey(t: 6, place: "watch"),
            ], extra: ["buoy": Anchor(x: 623, y: 0)])
        var r = Rig(d)
        _ = Self.rideBegun(&r)
        #expect(r.at(r.t + 3).man.x == 620)
        r.ask(.asking)
        let cutAt = r.t
        var there = false, back = false
        while r.t < cutAt + 10, !there {
            let o = r.at(r.t + 1.0 / 24)
            back = back || o.man.x == 600
            there = o.man.place == "lantern"
        }
        #expect(back, "back onto his paths at the watch")
        #expect(there, "and on to the lantern")
    }

    // MARK: Scripts take turns, keys start scripts, and a catch cuts in

    /// Three gusts on both bands' schedules, each showing its own letter.
    static func gusts() -> [String: SceneScript] {
        ["gustA": "A", "gustB": "B", "gustC": "C"].mapValues { item in
            SceneScript(steps: [ScriptStep(seconds: 1, show: [item])], schedules: ["gust-9", "gust-20"])
        }
    }

    /// Runs one event of `kind` and slot from now until its script is over, and returns what it showed.
    static func shownBy(_ r: inout Rig, kind: String, seed: Int, slot: Int) -> [Set<String>] {
        var seen: [Set<String>] = []
        let start = r.t
        while r.t < start + 3 {
            let age = r.t - start
            r.events = age < 2 ? [ActiveEvent(kind: kind, seed: seed, age: age, length: 2, slot: slot)] : []
            let o = r.at(r.t + 1.0 / 24)
            if seen.last != o.shown { seen.append(o.shown) }
        }
        return seen
    }

    @Test func scriptsOfOneScheduleTakeTurnsBySlot() {
        var r = Rig(Self.standard(scripts: Self.gusts()))
        _ = r.at(5)
        var started: [Set<String>] = []
        for (i, slot) in [6, 7, 8, 9].enumerated() {
            let seen = Self.shownBy(&r, kind: "gust-9", seed: 10 + i, slot: slot)
            started += seen.filter { !$0.isEmpty }
        }
        #expect(started == [["A"], ["B"], ["C"], ["A"]])
    }

    /// An event first seen late (on launch, or after a still scene) is still its slot's variant, even when a shorter
    /// variant would already be over: the turn is chosen among all of the schedule's scripts.
    @Test func anEventSeenLateIsStillItsSlotsVariant() {
        var scripts = Self.gusts()
        for name in ["gustB", "gustC"] {
            scripts[name] = SceneScript(
                steps: [ScriptStep(seconds: 3, show: [String(name.last!)])], schedules: ["gust-9", "gust-20"])
        }
        var r = Rig(Self.standard(scripts: scripts))
        _ = r.at(5)
        var seen: [Set<String>] = []
        let start = r.t - 1.5
        while r.t < start + 4 {
            let age = r.t - start
            r.events = age < 3 ? [ActiveEvent(kind: "gust-9", seed: 20, age: age, length: 3, slot: 7)] : []
            let o = r.at(r.t + 1.0 / 24)
            if seen.last != o.shown { seen.append(o.shown) }
        }
        #expect(seen.filter { !$0.isEmpty } == [["B"]])
    }

    /// Review Focus 6: the wind changes band between two gusts; each event turns by its own slot, one script each.
    @Test func twoBandsEachTurnByTheirOwnSlots() {
        var r = Rig(Self.standard(scripts: Self.gusts()))
        _ = r.at(5)
        let first = Self.shownBy(&r, kind: "gust-9", seed: 10, slot: 4)
        r.wind = 21
        let second = Self.shownBy(&r, kind: "gust-20", seed: 11, slot: 11)
        #expect(first.filter { !$0.isEmpty } == [["B"]])
        #expect(second.filter { !$0.isEmpty } == [["C"]])
    }

    /// A bite at the pier, 3 s long, that hides the rod and shows the bobber.
    static let bite = SceneScript(steps: [
        ScriptStep(seconds: 3, place: "pier", pose: .look, show: ["bobber"], hide: ["rod"])
    ])

    /// A routine that only plays the track "day": to the pier at the start of the loop, and a bite there at 30 s;
    /// `more` adds keys.
    static func fishingDoc(more: [TrackKey] = [], scripts: [String: SceneScript] = [:]) -> SceneDoc {
        let keys = [
            TrackKey(t: 0, place: "pier", pose: .fish, walk: true),
            TrackKey(t: 30, place: "pier", pose: .fish, walk: true, script: "bite"),
        ] + more
        var all = scripts
        all["bite"] = bite
        return doc(
            places: places, paths: paths, routine: [RoutineEntry(name: "day", when: cond("always"), track: "day")],
            alarmPlace: "lantern", tracks: ["day": Track(loop: 60, keys: keys)], scripts: all)
    }

    /// The times in [from, to) at which the bobber shows.
    static func bobber(_ r: inout Rig, from: Double, to: Double) -> [Double] {
        r.tick(to: from)
        var times: [Double] = []
        while r.t < to - 1e-9 {
            let o = r.at(r.t + 1.0 / 24)
            if o.shown.contains("bobber") { times.append(r.t) }
        }
        return times
    }

    @Test func aRoutineKeyStartsItsScriptOnceWhenHeIsThere() {
        var r = Rig(Self.fishingDoc())
        let before = Self.bobber(&r, from: 0, to: 29.9)
        #expect(before.isEmpty, "\(before)")
        let first = Self.bobber(&r, from: 30, to: 60)
        #expect(first.first.map { $0 >= 30 && $0 < 30 + 1.0 / 24 + 1e-6 } == true, "\(first.first ?? -1)")
        #expect(first.last.map { $0 < 33.1 } == true, "it ran once: \(first.last ?? -1)")
        #expect(r.last!.man.pose == .fish)
        let again = Self.bobber(&r, from: 60, to: 120)
        #expect(again.first.map { $0 >= 90 && $0 < 90 + 1.0 / 24 + 1e-6 } == true, "a loop later")
        #expect(again.last.map { $0 < 93.1 } == true)
    }

    /// Review Focus 3: a key's script starts only when he is at its place within a second of its time.
    @Test func aKeysScriptIsNeverStartedLate() {
        // He walks to the bench at 10, sets off back to the pier so as to arrive there at the key's time, and is held
        // `late` seconds on the way by a still scene, so he arrives that much after it.
        func arriving(late: Double) -> [Double] {
            var r = Rig(Self.fishingDoc(more: [TrackKey(t: 10, place: "bench", pose: .stand, walk: true)]))
            _ = r.at(29)
            #expect(r.last!.man.place == nil, "he is on his way at 29")
            r.still = true
            _ = r.at(29 + late)
            r.still = false
            return Self.bobber(&r, from: r.t, to: 59)
        }
        #expect(!arriving(late: 0.5).isEmpty, "half a second late it starts")
        #expect(arriving(late: 1.5).isEmpty, "a second and a half late it never does")

        // The alarm has him at the key's time, with a catch waiting after it.
        var alarm = Rig(Self.fishingDoc(scripts: ["catch": Self.catchScript]))
        _ = alarm.at(25)
        alarm.ask(.asking)
        _ = alarm.at(26)
        alarm.signals.lastTenthAt = Self.date(26)
        _ = alarm.at(30.5)
        alarm.ask(.none)
        #expect(Self.bobber(&alarm, from: alarm.t, to: 59).isEmpty, "not after the alarm")

        // Another script runs over the key's time.
        let gust = SceneScript(steps: [ScriptStep(seconds: 3, show: ["leaf"])], schedules: ["gust-9"])
        var busy = Rig(Self.fishingDoc(scripts: ["gust": gust]))
        _ = busy.at(29.5)
        busy.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)]
        #expect(busy.at(30.5).shown == ["leaf"])
        #expect(Self.bobber(&busy, from: busy.t, to: 59).isEmpty, "not after the gust")

        // The scene stands still over the key's time.
        var still = Rig(Self.fishingDoc())
        _ = still.at(29.5)
        still.still = true
        _ = still.at(31.5)
        still.still = false
        #expect(Self.bobber(&still, from: still.t, to: 59).isEmpty, "not after the still")
    }

    /// Review Focus 2: a catch cuts in on a keyed script at once, its items go back, and the landing plays in full.
    @Test func aCatchCutsInOnAKeyedScript() {
        var r = Rig(Self.fishingDoc(scripts: ["catch": Self.catchScript]))
        let biting = r.at(31)
        #expect(biting.shown == ["bobber"] && biting.hiddenItems == ["rod"])
        r.signals.lastTenthAt = Self.date(31)
        let landing = r.at(31 + 1.0 / 24)
        #expect(landing.shown == ["fish"])
        #expect(landing.hiddenItems.isEmpty)
        #expect(landing.man.pose == .land)
        #expect(r.at(32.5).shown == ["fish", "splash"])
        #expect(r.at(33.6).shown.isEmpty)
    }

    /// A catch the alarm deferred plays when he is back at his rod, before a key's script that comes due then.
    @Test func aDeferredCatchPlaysBeforeAKeysScript() {
        // Where he is back at the pier after the alarm, on a rig without a second key.
        func run(_ second: Double?) -> (back: Double, shown: [Set<String>]) {
            let more = second.map { [TrackKey(t: $0, place: "pier", pose: .fish, walk: true, script: "bite")] } ?? []
            var r = Rig(Self.fishingDoc(more: more, scripts: ["catch": Self.catchScript]))
            _ = r.at(31)
            r.ask(.asking)
            _ = r.at(32)
            #expect(r.last!.shown.isEmpty, "the alarm ended the bite")
            r.signals.lastTenthAt = Self.date(32)
            _ = r.at(33)
            r.ask(.none)
            var back: Double?
            var seen: [Set<String>] = []
            while r.t < 59 {
                let o = r.at(r.t + 1.0 / 24)
                if back == nil, o.man.place == "pier", o.routine == "day" { back = r.t }
                if seen.last != o.shown { seen.append(o.shown) }
            }
            return (back ?? -1, seen)
        }
        let probe = run(nil)
        #expect(probe.back > 33)
        #expect(probe.shown.filter { !$0.isEmpty } == [["fish"], ["fish", "splash"]])
        // A key's script due on the update after he is back: the catch has it first, and it never starts.
        let keyed = run(probe.back + 0.01)
        #expect(keyed.shown.filter { !$0.isEmpty } == [["fish"], ["fish", "splash"]])
    }

    /// The look before he sets off has him leave his place for `at:` when he looks ahead standing because a script's
    /// pose went with its props (Lighthouse's reel ends as he leaves for the door): the rod is put away as he looks. A look
    /// in the pose he stood in (at rest at his rod) still has him there.
    @Test func lookingAheadStandingAfterAScriptHasHimLeaveHisPlace() throws {
        let probe = Self.fishingDoc()
        let lead = try #require(Walker(graph: Self.graph(probe), at: "pier").seconds(to: "bench", run: false))
        // The bench's key takes charge 1.5 s into the 3-s bite, so he sets off as the bite ends.
        func looks(benchAt t: Double) -> [DirectorOutput] {
            var r = Rig(Self.fishingDoc(more: [TrackKey(t: t, place: "bench", pose: .stand, walk: true)]))
            r.everyday = true
            _ = r.at(30.5)
            var seen: [DirectorOutput] = []
            while r.t < t + 2 {
                let o = r.at(r.t + 1.0 / 24)
                if o.man.place == "pier", !o.shown.contains("bobber"), r.t > 31 { seen.append(o) }
            }
            return seen
        }
        let afterBite = looks(benchAt: 31.5 + lead)
        #expect(!afterBite.isEmpty)
        #expect(afterBite.allSatisfy { $0.man.pose == .stand && $0.leaving }, "\(afterBite.map { ($0.man.pose, $0.leaving) })")
        // Long after the bite he looks ahead from his rod in the pose he fishes in, and is still there.
        let atRest = looks(benchAt: 45 + lead).filter { $0.man.pose != .fish || $0.leaving }
        #expect(atRest.isEmpty, "\(atRest.map { ($0.man.pose, $0.leaving) })")
    }

    @Test func aScheduledScriptReplacesAKeyedOne() {
        let abduction = SceneScript(steps: [ScriptStep(seconds: 4, show: ["saucer"])], schedules: ["gust-9"])
        var r = Rig(Self.fishingDoc(scripts: ["ufo": abduction]))
        #expect(r.at(31).shown == ["bobber"])
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 4)]
        let o = r.at(31 + 1.0 / 24)
        #expect(o.shown == ["saucer"])
        #expect(o.hiddenItems.isEmpty)
    }

    /// A catch that comes during a gust is dropped, as it always was.
    @Test func aCatchDuringAGustIsStillDropped() {
        let gust = SceneScript(steps: [ScriptStep(seconds: 3, show: ["leaf"])], schedules: ["gust-9"])
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript, "gust": gust]))
        _ = r.at(10)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 3)]
        #expect(r.at(10.5).shown == ["leaf"])
        r.signals.lastTenthAt = Self.date(10.5)
        var sawFish = false
        while r.t < 20 {
            if r.at(r.t + 1.0 / 24).shown.contains("fish") { sawFish = true }
        }
        #expect(!sawFish)
    }

    // MARK: At his rod, and in the storm

    /// The runs of `fishGaze` off the float from 0 to `until` s, sampled every `step`: when each begins, how long it
    /// lasts and where it looks.
    static func fishGlances(seed: UInt64, until: Double = 200, step: Double = 0.01)
        -> [(start: Double, length: Double, gaze: ManGaze)]
    {
        var out: [(start: Double, length: Double, gaze: ManGaze)] = []
        var k = 0
        while Double(k) * step < until {
            let e = Double(k) * step
            let g = Director.fishGaze(at: e, seed: seed)
            if g != .downAhead {
                if let last = out.last, abs(last.start + last.length - e) < step / 2, last.gaze == g {
                    out[out.count - 1].length += step
                } else {
                    out.append((e, step, g))
                }
            }
            k += 1
        }
        return out
    }

    @Test func fishGazeIsOnTheFloatAndWandersNowAndThen() {
        var starts = Set<Int>()
        for seed in UInt64(0)..<20 {
            for e in stride(from: 0.0, to: 5.0, by: 0.01) {
                #expect(Director.fishGaze(at: e, seed: seed) == .downAhead, "seed \(seed) at \(e)")
            }
            let glances = Self.fishGlances(seed: seed)
            #expect(glances.count >= 20, "seed \(seed): \(glances.count)")
            // The last may be cut by the end of the sampling.
            for (i, glance) in glances.enumerated() where glance.start < 200 - 3 {
                // Every slot of 9 s has a glance, always out to the sea: he no longer looks back at a klump behind
                // him, which is under his cap, and the slots that were the klump's are the sea's.
                let n = i + 1
                let nominal = Double(n) * 9
                #expect(glance.start >= nominal - 3 - 0.011 && glance.start <= nominal + 3 + 0.011, "seed \(seed) glance \(n): \(glance.start)")
                #expect(glance.gaze == .ahead, "seed \(seed) glance \(n)")
                #expect(abs(glance.length - 2.0) < 0.025, "seed \(seed) glance \(n): \(glance.length)")
                starts.insert(Int((glance.start - nominal) * 10))
            }
        }
        #expect(starts.count > 10, "the seed moves the glances: \(starts.sorted())")
        // Two directors with another seed glance at other times.
        #expect(Self.fishGlances(seed: 1).map(\.start) != Self.fishGlances(seed: 2).map(\.start))

        // In the scene: from when he comes to rest fishing, and again after every script.
        var r = Rig(Self.standard(scripts: ["visit": Self.visit([ScriptStep(seconds: 2, pose: .look)])]), seed: 3)
        r.everyday = true
        var since: Double?
        while r.t < 40 - 1e-9 {
            let o = r.at(r.t + 1.0 / 24)
            guard o.man.pose == .fish, o.man.place == "pier" else { continue }
            if since == nil { since = r.t }
            #expect(o.man.gaze == Director.fishGaze(at: r.t - since!, seed: 3), "at \(r.t)")
        }
        #expect(since.map { $0 < 1 } == true, "\(since ?? -1)")
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        var again: Double?
        while r.t < 90 - 1e-9 {
            let o = r.at(r.t + 1.0 / 24)
            guard o.man.pose == .fish else {
                #expect(again == nil, "fishing again before the visit ended at \(r.t)")
                continue
            }
            if again == nil { again = r.t }
            #expect(o.man.gaze == Director.fishGaze(at: r.t - again!, seed: 3), "after the visit, at \(r.t)")
        }
        #expect(again.map { $0 > 41.5 && $0 < 43 } == true, "\(again ?? -1)")
    }

    @Test func hisEyesAreOnTheFloatThroughAScriptAtHisRod() {
        // At the pier, so it is his own doing at his rod and not a visitor come to him (`visitorComes`), whom he would
        // look up at.
        let visit = Self.visit([
            ScriptStep(seconds: 30, place: "pier", pose: .fish), ScriptStep(seconds: 2, place: "pier", pose: .bite),
            ScriptStep(seconds: 2, place: "pier", pose: .cast),
        ])
        var r = Rig(Self.standard(scripts: ["visit": visit]))
        r.everyday = true
        _ = r.at(5)
        r.events = [ActiveEvent(kind: "gust-9", seed: 5, age: 0, length: 60)]
        let start = r.t + 1.0 / 24
        var seen: Set<ManPose> = []
        while r.t < start + 33.9 {
            let o = r.at(r.t + 1.0 / 24)
            seen.insert(o.man.pose)
            switch o.man.pose {
            case .fish, .bite: #expect(o.man.gaze == .downAhead, "\(o.man.pose) at \(r.t - start)")
            case .cast: #expect(o.man.gaze == .ahead, "cast at \(r.t - start)")
            default: Issue.record("\(o.man.pose) at \(r.t - start)")
            }
        }
        #expect(seen == [.fish, .bite, .cast])
        // In the saver modes and with Reduce Motion (no everyday motion), and in a still scene, he keeps to the float.
        for still in [false, true] {
            var quiet = Rig(Self.standard(), seed: 3)
            quiet.still = still
            while quiet.t < 60 - 1e-9 {
                let o = quiet.at(quiet.t + 1.0 / 24)
                guard o.man.pose == .fish else { continue }
                #expect(o.man.gaze == .downAhead, "still \(still) at \(quiet.t)")
            }
        }
    }

    @Test func noMomentAndNoNightReactionPlaysOverTheNewPoses() {
        let new: [ManPose] = [.slip, .tumble, .blown, .flail, .climb, .roll, .cast, .bite, .ski]
        for pose in new {
            #expect(!Director.calm.contains(pose), "\(pose)")
            #expect(ManMoment.allCases.allSatisfy { !$0.basePoses.contains(pose) }, "\(pose)")
            var entries = Self.routine
            entries[6] = RoutineEntry(name: "night", when: Self.cond("dark"), place: "bench", pose: pose)
            var r = Rig(Self.doc(places: Self.places, paths: Self.paths, routine: entries, alarmPlace: "lantern"))
            r.dark = true
            r.iss = true
            r.everyday = true
            while r.t < 30 - 1e-9 {
                let o = r.at(r.t + 1.0 / 24)
                guard o.man.place == "bench" else { continue }
                #expect(o.man.pose == pose && o.man.moment == nil, "\(pose) at \(r.t): \(o.man.pose)")
            }
            #expect(r.last!.man.place == "bench")
        }
    }

    // MARK: A tab beckons

    static func beckon(_ x: Double, at t: Double, moving: Bool = true, top: Double = 40) -> Beckon {
        Beckon(x: x, light: .asking, since: date(t), moving: moving, top: top)
    }

    /// The klump goes in his stead, so a beckon ends nothing he is doing: the catch plays on at his rod.
    @Test func beckonLeavesAScriptPlaying() {
        var r = Rig(Self.standard(scripts: ["catch": Self.catchScript]))
        _ = r.at(10)
        r.signals.lastTenthAt = Self.date(10)
        #expect(r.at(10.3).shown == ["fish"])
        r.signals.beckon = Self.beckon(400, at: 10.3)
        let during = r.at(10.5)
        #expect(during.routine == "beckon")
        #expect(during.shown == ["fish"])
        #expect(during.man.place == "pier" && during.man.pose == .land)
    }

    // MARK: The garden

    /// The standard doc with a garden whose left end is `x` points from the left edge, 40 pt long, on the ground.
    static func gardenDoc(at x: Int) -> SceneDoc {
        var doc = standard()
        doc.places["gardenLeft"] = Anchor(x: x, y: 0)
        doc.places["gardenRight"] = Anchor(x: x + 40, y: 0)
        doc.spots = Spots(garden: ["gardenLeft", "gardenRight"])
        return doc
    }

    /// A rig at night, when he stands at the bench (x 100, his middle at 111), with a commit that came at `t`.
    static func nightRig(garden x: Int, commits: Int = 3, sproutAt t: Double = 10) -> Rig {
        var r = Rig(gardenDoc(at: x))
        r.dark = true
        r.everyday = true
        r.signals.commits = commits
        _ = r.at(t)
        #expect(r.last?.man.place == "bench" && r.last?.man.pose == .stand)
        r.signals.commitAt = date(t)
        return r
    }

    @Test func theDirectionShowsTheGardenAsTheCountHasIt() {
        var r = Rig(Self.gardenDoc(at: 130))
        r.everyday = true
        // No commit, no garden; a count stands as it is, and nothing asks for the garden before his feet.
        #expect(r.at(1).garden == GardenShow(up: 0))
        r.signals.commits = 5
        #expect(r.at(2).garden == GardenShow(up: 5))
        #expect(r.last?.gardenInFront == false)
        // The newest commit rises from the scene time its moment falls at, for as long as a sprout takes, and
        // stands before that moment and after it.
        r.signals.commitAt = Self.date(10)
        #expect(r.at(9).garden == GardenShow(up: 5))
        let rising = r.at(10.125).garden
        #expect(rising.up == 4 && rising.rising?.to == 5 && rising.rising?.conjured == false)
        #expect(abs((rising.rising?.since ?? 0) - 10) < 1e-6)
        #expect(rising.sparksSince == nil)
        #expect(rising.state(at: 10.125, frameSeconds: 0.25, frames: 2).sprouting == [.init(commit: 5, frame: 0)])
        #expect(r.at(10.375).garden.state(at: 10.375, frameSeconds: 0.25, frames: 2).sprouting == [.init(commit: 5, frame: 1)])
        #expect(r.at(10 + OwnScripts.conjureSprout).garden == GardenShow(up: 5))
        // Past the full garden nothing comes up: the full one stands, whatever the commit's moment.
        r.signals.commits = GardenState.full + 1
        r.signals.commitAt = Self.date(12)
        #expect(r.at(12.1).garden == GardenShow(up: GardenState.full))
        r.signals.commits = -4
        #expect(r.at(12.2).garden == GardenShow(up: 0))
    }

    /// The gazes he shows from now until `end`, a tick at a time.
    static func gazes(_ r: inout Rig, until end: Double) -> Set<ManGaze> {
        var seen = Set<ManGaze>()
        while r.t < end - 1e-9 { seen.insert(r.at(r.t + 1.0 / 24).man.gaze) }
        return seen
    }

    @Test func heGlancesAtANewMushroomNearby() {
        // The garden begins 19 pt right of his middle: he looks that way for a second, then straight again.
        var right = Self.nightRig(garden: 130)
        let facing = right.last!.man.facingRight
        #expect(right.last!.man.gaze == .straight)
        #expect(Self.gazes(&right, until: 10.95) == [ManGaze(dx: facing ? 1 : -1, dy: 0)])
        _ = right.at(11.05)
        #expect(Self.gazes(&right, until: 13) == [.straight])
        // To his left he looks the other way.
        var left = Self.nightRig(garden: 40)
        #expect(Self.gazes(&left, until: 10.95) == [ManGaze(dx: left.last!.man.facingRight ? -1 : 1, dy: 0)])
        // The next commit has him look again; the garden that only stands there does not.
        _ = left.at(20)
        #expect(left.last!.man.gaze == .straight)
        left.signals.commits = 4
        left.signals.commitAt = Self.date(20)
        #expect(Self.gazes(&left, until: 20.9) == [ManGaze(dx: left.last!.man.facingRight ? -1 : 1, dy: 0)])
        // A sprout with no commit has no garden to look at.
        var empty = Self.nightRig(garden: 130, commits: 0)
        #expect(Self.gazes(&empty, until: 11.5) == [.straight])
        // The 24th commit grows the last mushroom, and he looks; past the full garden nothing comes up or grows,
        // so a commit's moment there turns no eyes. (The app holds the count to 24 and gives no moment past it.)
        var last = Self.nightRig(garden: 130, commits: GardenState.full)
        #expect(Self.gazes(&last, until: 10.9) != [.straight])
        for commits in [GardenState.full + 1, 9_999] {
            #expect(GardenLayout.newest(commits: commits) == nil)
            var full = Self.nightRig(garden: 130, commits: commits)
            #expect(Self.gazes(&full, until: 11.5) == [.straight], "\(commits)")
        }
    }

    @Test func noGlanceFromFarAway() {
        // The nearer end 41 pt from his middle is too far, 40 pt is near enough.
        var far = Self.nightRig(garden: 152)
        #expect(Self.gazes(&far, until: 11.5) == [.straight])
        var near = Self.nightRig(garden: 151)
        #expect(Self.gazes(&near, until: 10.9) != [.straight])
        // A theme without a garden has nothing to glance at.
        var none = Rig(Self.standard())
        none.dark = true
        none.everyday = true
        none.signals.commits = 3
        _ = none.at(10)
        none.signals.commitAt = Self.date(10)
        #expect(Self.gazes(&none, until: 11.5) == [.straight])
        // By day he is at the pier, 200 pt from a garden by the bench, with his eyes on the float.
        var fishing = Rig(Self.gardenDoc(at: 130))
        fishing.everyday = true
        fishing.signals.commits = 3
        _ = fishing.at(4)
        #expect(fishing.last?.man.pose == .fish)
        fishing.signals.commitAt = Self.date(4)
        #expect(Self.gazes(&fishing, until: 5.5) == [.downAhead])
    }

    @Test func noGlanceInAStillScene() {
        // Standing still, and in the saver modes and with Reduce Motion (no everyday motion), nothing new starts.
        for (still, everyday) in [(true, true), (true, false), (false, false)] {
            var r = Self.nightRig(garden: 130)
            r.still = still
            r.everyday = everyday
            #expect(Self.gazes(&r, until: 11.5) == [.straight], "still \(still), everyday \(everyday)")
        }
        // On his way somewhere he looks ahead, not at the garden he passes.
        var walking = Self.nightRig(garden: 130)
        walking.dark = false
        _ = walking.at(10.6)
        #expect(walking.last?.man.pose == .walk)
        walking.signals.commitAt = Self.date(10.6)
        _ = walking.at(10.7)
        #expect(walking.last?.man.pose == .walk && walking.last?.man.gaze == .ahead)
    }
}
