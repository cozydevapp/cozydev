import CozyCore
import Foundation
import Testing
@testable import ThemeKit

@Suite struct StudioRunTests {
    let tiny: BakedTiny
    init() throws { tiny = try BakedTiny.shared.get() }

    static let lighthouse = repo.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")

    @Test func aLayerIsDrawnAtItsOwnCadence() throws {
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: tiny.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer)
            let sea = try #require(run.layerNames.firstIndex(of: "sea"))       // cadence 6 in tiny
            try run.advance(to: 1)
            let drawnAt = run.ticks.filter { $0.drawn.contains(sea) }.map(\.tick)
            #expect(drawnAt == [0, 6, 12, 18, 24])
            #expect(run.ticks[0].drawn == Array(run.layerNames.indices))
        }
    }

    @Test func itsFirstFrameIsTheShotsFrame() throws {
        let options = try ShotOptions.parse(["--at", "2026-10-26T13:00", "--time", "0"])
        // Taken before the renderer is: Reference.render takes the renderer's lock itself. The layers over the ink,
        // a pixel a scene pixel.
        let shot = try Reference.render(file: tiny.file, options: options)
        let frame = try Shot.withRenderer { renderer in
            let run = try StudioRun(file: tiny.file, source: .shot(options), renderer: renderer)
            try run.advance()
            return try run.frame()
        }
        #expect(frame == shot)
    }

    @Test func aStepIsAppliedAtItsSecondAndRedrawsEveryLayer() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T22:00", "steps": [{"at": 2, "do": "signal asking"}]"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 20)
            #expect(run.appliedAt == [48])
            #expect(run.ticks[48].steps == [0] && run.ticks[48].refreshed)
            #expect(run.ticks[48].drawn == Array(run.layerNames.indices))
            #expect(run.ticks[47].scene.signals.waiting == "none")
            #expect(run.ticks[49].scene.signals.waiting == "asking")
            #expect(run.ticks.contains { $0.scene.holds(["lit"]) == true })
            #expect(throws: StudioRunError.self) { try run.frame() }
        }
    }

    /// A step may wait on what is seen. The contact fixture's flag shows once he leaves his first place, which the
    /// signal at 1 s sends him from, and he meets the post seconds later, at the alarm's place. No expectation names a
    /// sight atom and the run is made without draws, so it draws for the steps' sake alone; a step is judged, as a
    /// `when` on the state is, on the last tick's frame. The flag shows on the signal's own tick, so only the post,
    /// which comes long after the step before it, shows that what is seen holds a step back.
    @Test func aStepThatWaitsOnWhatIsSeenIsAppliedWhenItShows() throws {
        let contact = try Baked.fixture("contact")
        let moment = try recipe(#"""
            "at": "2026-10-26T13:00",
            "steps": [{"at": 1, "do": "signal asking"}, {"when": ["shown:flag"], "within": 5, "do": "mark seen"},
                      {"when": ["meets:man:post"], "within": 20, "do": "mark there"}]
            """#)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: contact.file, source: .recipe(moment), renderer: renderer, draws: false)
            let post = try #require(SightAtom("meets:man:post"))
            var seen: Int?, met: Int?
            while run.ticks.count < 16 * 24 {
                let tick = try run.advance()
                let view = SightView(run: run)                                 // asked tick by tick in the test
                if seen == nil, try SightAtom.shown("flag").holds(view) { seen = tick.tick }
                if met == nil, try post.holds(view) { met = tick.tick }
            }
            let shown = try #require(seen), meets = try #require(met)
            let signalled = try #require(run.appliedAt[0])
            let applied = try #require(run.appliedAt[1])                      // a tick, not seconds
            #expect(applied >= shown && applied <= shown + 1)
            #expect(shown >= signalled)                                        // the flag waits for the signal
            let there = try #require(run.appliedAt[2])
            #expect(there >= meets && there <= meets + 1)
            #expect(meets > applied + 24)                                      // held back by what is seen alone
            #expect(run.ticks[applied].steps == [1] && run.ticks[there].steps == [2])
        }
    }

    /// A step whose sight never comes gives up after its `within` and is never applied; its opposite, waiting on what
    /// is not seen, holds on the first frame.
    @Test func aStepWhoseSightNeverComesIsNeverApplied() throws {
        let contact = try Baked.fixture("contact")
        try Shot.withRenderer { renderer in
            let never = try recipe(#""at": "2026-10-26T13:00", "steps": [{"when": ["shown:flag"], "within": 2, "do": "mark seen"}]"#)
            let run = try StudioRun(file: contact.file, source: .recipe(never), renderer: renderer, draws: false)
            try run.advance(to: 3)
            #expect(run.appliedAt[0] == nil && run.gaveUp == [0])
            let unseen = try recipe(#""at": "2026-10-26T13:00", "steps": [{"when": ["not-shown:flag"], "within": 2, "do": "mark seen"}]"#)
            let other = try StudioRun(file: contact.file, source: .recipe(unseen), renderer: renderer, draws: false)
            try other.advance(to: 1)
            #expect(other.appliedAt == [1])
        }
    }

    @Test func aStepAtZeroComesAfterTheScenesFirstTick() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "signal asking"}]"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 1)
            #expect(run.appliedAt == [1])
            #expect(run.ticks[0].scene.signals.waiting == "none" && run.ticks[0].steps.isEmpty)
        }
    }

    /// A `when` watches the scene react to the step before it, so it is judged on a tick after that step's.
    @Test func aConditionAfterAStepIsJudgedOnALaterTick() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T22:00", "steps": [{"at": 1, "do": "signal asking"}, {"when": ["not-hidden"], "do": "signal done"}]"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 2)
            #expect(run.ticks[23].scene.holds(["not-hidden"]) == true)
            let first = try #require(run.appliedAt[0]), second = try #require(run.appliedAt[1])
            #expect(second > first)
        }
    }

    @Test func theWorldIsPinnedEvenWhenTheRecipeSaysNothing() throws {
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: tiny.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer, draws: false)
            let state = try run.advance().scene
            #expect(state.weather == WeatherState(code: 0, wind: 3, cloudiness: 30, kp: nil))
            #expect(state.place.latitude == 59.3293 && state.place.longitude == 18.0686)
            // 13:00 in Stockholm on that day is 12:00 UTC, whatever zone the machine is in.
            #expect(state.date == ISO8601DateFormatter().date(from: "2026-10-26T12:00:00Z"))
            #expect(state.flags.contains("day"))
        }
    }

    @Test func aConditionThatNeverHoldsGivesUpAndTheRunGoesOn() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00", "steps": [{"when": ["pose:conjure"], "within": 2, "do": "signal done"}, {"at": 3, "do": "signal asking"}]"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 5)
            #expect(run.gaveUp == [0])
            #expect(run.appliedAt[0] == nil && run.appliedAt[1] == 72)
            #expect(run.ticks.count == 121)
        }
    }

    @Test func aRunIsNoLongerThanItsLimit() throws {
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: tiny.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer, draws: false)
            #expect(throws: StudioRunError.self) { try run.advance(to: 601) }
        }
    }

    /// The handoff's "not understood": signals given at launch are timed on the wall clock, the tea break on the
    /// scene's day. A recipe's `work` is on the scene's day, so it gives the break whatever the date.
    @Test func aRecipesWorkGivesTheTeaBreak() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00", "steps": [{"at": 0, "do": "work 4"}]"#)
            let run = try StudioRun(file: Self.lighthouse, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 40)
            #expect(run.ticks.contains { $0.scene.holds(["own:tea"]) == true })
            #expect(run.ticks.contains { $0.scene.holds(["by:tea", "pose:cup"]) == true })
            #expect(!run.ticks.contains { $0.scene.holds(["at:tea"]) == true })      // his own script has him: leaving
        }
    }

    /// Sea Railway's `asking-carrying` wanted the alarm a moment after he was seen on the step; a `when` alone sends its
    /// word the tick after its atoms held. A `wait` sends it that many seconds later, two seconds being 48 ticks.
    @Test func aStepWaitsItsSecondsAfterItsAtomsHeld() throws {
        try Shot.withRenderer { renderer in
            func applied(_ wait: String) throws -> [Int?] {
                let moment = try recipe(
                    #""at": "2026-10-26T13:00", "steps": [{"at": 0, "do": "work 4"}, {"when": ["by:tea"]\#(wait), "do": "signal asking"}]"#)
                let run = try StudioRun(file: Self.lighthouse, source: .recipe(moment), renderer: renderer, draws: false)
                try run.advance(to: Expectations.seconds(moment))
                #expect(run.gaveUp.isEmpty)
                return run.appliedAt
            }
            let now = try #require(try applied("")[1])
            let waited = try #require(try applied(#", "wait": 2"#)[1])
            #expect(waited == now + 48)
        }
    }

    @Test func heCanBeStoodSomewhere() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00", "start": {"place": "plankFoot", "pose": "conjure"}"#)
            let run = try StudioRun(file: Self.lighthouse, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 1)
            #expect(run.ticks.last?.scene.holds(["by:plankFoot", "pose:conjure"]) == true)
            #expect(run.placeSpots["plankFoot"] != nil && run.manBox() != nil)
        }
    }

    /// What He Carries (the friction list of its Task 3): a start can stand him at a place with one of the theme's
    /// things in his arms, so a moment of a question that finds him carrying need not wait for a script to hand it to
    /// him. He has it from the second tick, at the place, in the pose it is held in.
    @Test func aStagedStartWithAThingHasItInHisHands() throws {
        let contact = try Baked.fixture("contact")
        try Shot.withRenderer { renderer in
            let moment = try recipe(
                #""at": "2026-10-26T13:00", "start": {"place": "a-stand", "pose": "hold", "carry": "box"}"#)
            let run = try StudioRun(file: contact.file, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 0.5)
            #expect(run.ticks[1].scene.holds(["carries:box"]) == true, "\(String(describing: run.ticks[1].scene.man))")
            #expect(run.ticks.last?.scene.holds(["carries:box", "at:a-stand", "pose:hold"]) == true)
        }
    }

    /// The spec's §8: the state says between which places he walks, in the order he goes, and nothing of it while he
    /// stands at a place. In the contact fixture's `urgent` he goes from his stand to the rocks.
    @Test func theStateSaysBetweenWhichPlacesHeWalks() throws {
        let contact = try Baked.fixture("contact")
        let moment = try #require(try Moments.load(theme: contact.folder).first { $0.name == "urgent" })
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: contact.file, source: .recipe(moment), renderer: renderer, draws: false)
            try run.advance(to: 12)
            let first = try #require(run.ticks.first?.scene.man)
            #expect(first.place == "a-stand" && first.between == nil)
            let walking = try #require(run.ticks.compactMap(\.scene.man).first { $0.place == nil && !$0.hidden })
            #expect(walking.between == ["a-stand", "rocks"])
            let there = try #require(run.ticks.last?.scene.man)
            #expect(there.place == "rocks" && there.between == nil)
        }
    }

    /// The handoff of What He Carries' Task 6: `shown` listed every item a running script names in its `show`, also
    /// one that was in sight anyway, so a test could not tell what the script alone brought out. It lists only the
    /// items the doc marks `hidden`: here the step shows the mug, which stands on the table all along, and a spare cup
    /// that is hidden until it is shown.
    @Test func aThingInSightAnywayIsNotCountedAsShown() throws {
        let contact = try Baked.fixture("contact")
        let shows: (inout SceneDoc) -> Void = { doc in
            let land = doc.layers.firstIndex { $0.name == "land" }!
            doc.layers[land].items.append(
                LayerItem(id: "spare", plate: "mug", anchor: Anchor(x: 270, y: 65), hidden: true))
            doc.scripts["shows"] = SceneScript(steps: [ScriptStep(seconds: 5, place: "a-stand", show: ["mug", "spare"])])
            doc.tracks["here"] = Track(loop: 10, keys: [TrackKey(t: 0, place: "a-stand", script: "shows")])
            doc.routine = [RoutineEntry(name: "here", when: StateCondition(all: ["always"]), track: "here")]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(
                file: contact.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer,
                draws: false, change: shows)
            try run.advance(to: 1)
            let man = try #require(run.ticks.compactMap(\.scene.man).last { $0.script == "shows" })
            #expect(man.shown == ["spare"])
        }
    }

    /// A moment staged in a nest yields to the rain when it says so: the theme's routine then takes him to its wet
    /// place once the staged entry has kept him its dwell, and he walks there out of the nest. Without `yields` the
    /// staged entry holds him in the nest through the rain.
    @Test func aStagedStartThatYieldsToRainLetsTheRainTakeHim() throws {
        let (file, doc) = try AlarmScriptTheme.baked(nest: true)
        let graph = MotionChecks.placeGraph(doc, MotionChecks.size)
        let walk = try #require(Walker(graph: graph, at: "nest").seconds(to: "home", run: false))
        let end = 1 + Director.dwell + walk
        func run(_ yields: String) throws -> [TickState] {
            try Shot.withRenderer { renderer in
                let moment = try recipe(#"""
                    "at": "2026-10-26T13:00", "start": {"place": "nest", "pose": "lie"\#(yields)},
                    "steps": [{"at": 1, "do": "weather 63 4 100"}]
                    """#)
                let run = try StudioRun(file: file, source: .recipe(moment), renderer: renderer, draws: false)
                try run.advance(to: end)
                return run.ticks
            }
        }
        let yielding = try run(#", "yields": ["wet"]"#)
        #expect(yielding.contains { $0.scene.holds(["at:home"]) == true }, "at home by \(end) s")
        let held = try run("")
        #expect(held.allSatisfy { $0.scene.holds(["by:nest"]) == true }, "in the nest to \(end) s")
    }

    @Test func aFasterDayDrawsTheSlowLayersMoreOften() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00", "speed": 1800"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer, draws: false)
            let sky = try #require(run.layerNames.firstIndex(of: "sky"))       // cadence 240: every tick at 1800
            try run.advance(to: 0.5)
            #expect(run.ticks.filter { $0.looked.contains(sky) }.count == 13)
        }
    }

    /// A studio run asks every due layer each tick, so a light fades in it: the dark comes at 1 s, and the light is
    /// part way at 3 s and whole at 5 s.
    @Test func aStudioRunFadesALight() throws {
        try Shot.withRenderer { renderer in
            let moment = try recipe(#""at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "at 2026-10-26T22:00"}]"#)
            let run = try StudioRun(file: tiny.file, source: .recipe(moment), renderer: renderer, change: withAGlow)
            let lights = try #require(run.layerNames.firstIndex(of: "lights"))
            // 960 × 600: the horizon row is 600 − 240 = 360, so the glow is at (200, 310).
            func red() throws -> Int {
                let image = try run.layerPixels(lights)
                return Int(image.pixels[(310 * image.width + 200) * 4])
            }
            try run.advance(to: 0.5)
            #expect(try red() == 0)
            try run.advance(to: 3)
            let part = try red()
            #expect(part > 10 && part < 118, "at 3 s: \(part)")
            try run.advance(to: 5)
            #expect(abs(try red() - 128) <= 2)
        }
    }
}
