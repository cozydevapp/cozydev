import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

@Suite struct MotionMeasuresTests {
    let tiny: BakedTiny
    init() throws { tiny = try BakedTiny.shared.get() }

    static func drift(_ perTick: Double, ticks: Int) -> [SIMD2<Int>?] {
        (0..<ticks).map { SIMD2(Int((Double($0) * perTick).rounded(.down)), 0) }
    }

    /// A state with him at (x, feetRow), standing at `place` or on his way with nil.
    static func at(_ x: Int, _ feetRow: Int, _ place: String?, hidden: Bool = false) -> SceneState {
        let man = ManState(
            x: x, feetRow: feetRow, pose: "stand", frame: 0, facingRight: true, hidden: hidden, leaving: false,
            place: place, moment: nil, lift: 0, routine: nil, script: nil, own: nil, light: "off", shown: [], smalls: 0,
            gardenUp: 0)
        let signals = SignalsState(
            waiting: "none", waited: nil, tenths: nil, commits: 0, worked: nil, agents: 0, compacting: false, tool: "none")
        return SceneState(
            date: Date(timeIntervalSince1970: 0), flags: [], events: [], wind: 0, man: man, klump: nil, signals: signals,
            weather: nil, place: Place(name: "", latitude: 0, longitude: 0))
    }

    @Test func threeQuartersOfAPixelATickIsUneven() {
        let stats = MotionMeasures.steps(Self.drift(0.75, ticks: 24))
        #expect(stats.moves == 17)
        #expect(stats.sizes == [1: 17])
        #expect(stats.intervals == [1: 11, 2: 5])
        #expect(stats.longestHold == 1 && stats.largest == 1)
        #expect(!stats.isEven)
    }

    @Test func aQuarterOfAPixelATickIsEven() {
        let stats = MotionMeasures.steps(Self.drift(0.25, ticks: 24))
        #expect(stats.moves == 5 && stats.sizes == [1: 5] && stats.intervals == [4: 4])
        #expect(stats.longestHold == 3 && stats.isEven)
    }

    @Test func aPixelAndAHalfATickTakesTwoSizes() {
        let stats = MotionMeasures.steps(Self.drift(1.5, ticks: 8))
        #expect(stats.sizes == [1: 4, 2: 3] && stats.intervals == [1: 6] && stats.largest == 2)
        #expect(!stats.isEven)
    }

    @Test func aJumpIsTheLargestStep() {
        #expect(MotionMeasures.steps([0, 1, 2, 3, 15, 16].map { SIMD2($0, 0) }).largest == 12)
    }

    @Test func beingOutOfSightBreaksTheSeries() {
        let stats = MotionMeasures.steps([SIMD2(0, 0), SIMD2(1, 0), nil, nil, SIMD2(40, 0), SIMD2(41, 0)])
        #expect(stats.moves == 2 && stats.largest == 1)
    }

    @Test func aLayerHeldFourTicksIsSixASecond() {
        let stats = MotionMeasures.cadence((0..<24).map { $0 % 4 == 0 })
        #expect(stats.changes == 6 && stats.intervals == [4: 5] && stats.modal == 4)
        #expect(stats.perSecond == 6 && stats.longestHold == 3)
        #expect(MotionMeasures.cadence([true] + Array(repeating: false, count: 23)).perSecond == nil)
    }

    /// The app's own redraw on a refreshed tick breaks the series: the ticks after keep their numbers, so the
    /// interval across it is not counted short, and the redraw itself is not one of the layer's.
    @Test func aRefreshBreaksTheSeriesWithoutShiftingIt() {
        // Redrawn every 6th tick, and by the app on tick 15 as well.
        let changed = (0..<25).map { $0 % 6 == 0 || $0 == 15 }
        let stats = MotionMeasures.cadence(changed, breaks: [0, 15])
        #expect(stats.intervals == [6: 2] && stats.modal == 6)     // 6→12, 18→24; 12→18 spans the break
        #expect(stats.changes == 4)
    }

    @Test func aPopIsFarOverTheMedian() {
        #expect(MotionMeasures.pops([0, 10, 12, 9, 11, 200, 10]) == [5])
        #expect(MotionMeasures.pops([0, 10, 12, 9, 11, 80, 10]).isEmpty)        // 80 is under 8 × 10.5
    }

    @Test func aLayerRedrawnWithoutAChangeRepeats() {
        // Redrawn on every tick, and unchanged on every fourth: the old clouds.
        let unchanged = MotionMeasures.repeats(
            redrawn: Array(repeating: true, count: 24), changedPixels: (0..<24).map { $0 % 4 == 3 ? 0 : 50 })
        #expect(unchanged.share == 0.25 && unchanged.longest == 1)
        // Not redrawn is not a repeat.
        #expect(MotionMeasures.repeats(
            redrawn: (0..<24).map { $0 % 4 == 0 }, changedPixels: (0..<24).map { $0 % 4 == 0 ? 50 : 0 }).share == 0)
    }

    @Test func threeLevelsAreThreeSteps() {
        let stepped = MotionMeasures.lightSteps([0, 0, 0, 0.5, 0.5, 0.5, 1, 1, 1])
        #expect(stepped.levels == 3 && stepped.largestShare == 0.5)
        #expect(MotionMeasures.lightSteps([0.3, 0.3]).largestShare == 0)
    }

    @Test func theRouteNamesThePlacesHePassesAndWhenHeIsOutOfSight() {
        let spots = ["tea": ManSpot(x: 700, feetRow: 200), "door": ManSpot(x: 720, feetRow: 250), "lamp": ManSpot(x: 720, feetRow: 120)]
        let samples: [(seconds: Double, state: SceneState)] = [
            (0, Self.at(700, 200, "tea")), (1, Self.at(700, 200, "tea")), (2, Self.at(710, 200, nil)),
            (3, Self.at(720, 250, nil, hidden: true)), (4, Self.at(720, 180, nil, hidden: true)),
            (5, Self.at(720, 130, nil)), (6, Self.at(720, 120, "lamp")),
        ]
        #expect(MotionMeasures.route(samples, spots: spots) == [
            RouteStop(place: "tea", arrived: 0, left: 2, hidden: false, passed: false),
            RouteStop(place: "door", arrived: 3, left: 4, hidden: true, passed: true),
            RouteStop(place: "lamp", arrived: 6, left: nil, hidden: false, passed: false),
        ])
        #expect(MotionMeasures.hidden(samples) == [Span(from: 3, to: 5)])
    }

    @Test func routesThatDifferAreNamed() {
        let run = [
            RouteStop(place: "tea", arrived: 12, left: 13, hidden: false, passed: false),
            RouteStop(place: "lamp", arrived: 25, left: nil, hidden: false, passed: false),
        ]
        #expect(MotionMeasures.routeDifferences(run, run).isEmpty)
        var late = run
        late[1].arrived = 26.5
        #expect(MotionMeasures.routeDifferences(late, run).count == 1)
        late[1].arrived = 25.9
        #expect(MotionMeasures.routeDifferences(late, run).isEmpty)
        let through = [run[0], RouteStop(place: "door", arrived: 18, left: 18.1, hidden: true, passed: true), run[1]]
        #expect(MotionMeasures.routeDifferences(through, run).isEmpty)       // a place he only passed is not compared
        let stopped = [run[0], RouteStop(place: "door", arrived: 18, left: 20, hidden: true, passed: false), run[1]]
        #expect(MotionMeasures.routeDifferences(stopped, run).count == 1)
    }

    @Test func somethingThatKeepsItsDistanceToAnEdgeDoesNotShift() {
        let at960 = [ItemState(item: "wave", copy: 0, source: "wave", frame: 0, x: 860, y: 372)]
        let at1512 = [ItemState(item: "wave", copy: 0, source: "wave", frame: 0, x: 1412, y: 589)]
        #expect(MotionMeasures.sizeShift(at960, width: 960, horizon: 372, at1512, width: 1512, horizon: 589).isEmpty)
        let moved = [ItemState(item: "wave", copy: 0, source: "wave", frame: 0, x: 1400, y: 589)]
        #expect(MotionMeasures.sizeShift(at960, width: 960, horizon: 372, moved, width: 1512, horizon: 589).count == 1)
    }

    @Test func tinysSeaTurnsFourTimesASecond() throws {
        try Shot.withRenderer { renderer in
            let moment = ResolvedMoment(try recipe(
                #""at": "2026-10-26T22:00", "steps": [{"at": 0, "do": "signal asking"}], "watch": {"from": 0, "to": 4}"#))
            let report = try MotionMeasures.report(moment: moment, file: tiny.file, options: MeasureOptions(), renderer: renderer)
            let sea = try #require(report.layers.first { $0.name == "sea" })
            #expect(sea.perSecond == 4 && sea.modalTicks == 6)
            #expect(report.ok && !report.poses.isEmpty)
        }
    }

    /// Sea Railway's train was forced again as soon as it ended, and an expectation after its seconds saw the next visit
    /// without a word: `measure` lists each forced showing with its first and last second. Forced once, a shooting star
    /// is one showing that ends before the run; forced on, it shows again each time it ends.
    @Test func aForcedShowingIsListedWithItsSeconds() throws {
        try Shot.withRenderer { renderer in
            func forced(_ word: String) throws -> MotionReport {
                let moment = ResolvedMoment(try recipe(
                    #""at": "2026-10-26T22:00", "steps": [{"at": 1, "do": "\#(word)"}], "watch": {"from": 0, "to": 3}"#))
                return try MotionMeasures.report(moment: moment, file: tiny.file, options: MeasureOptions(), renderer: renderer)
            }
            let once = try forced("event shootingStar once")
            #expect(once.forced.count == 1)
            let showing = try #require(once.forced.first)
            #expect(showing.kind == "shootingStar" && showing.from == 1 && showing.to < once.seconds)
            #expect(once.table().contains("forced  (kind  first  last)\n  shootingStar  1.00  \(String(format: "%.2f", showing.to))"))
            // A step that forces it on: a showing after each other, each from where the last ended.
            let on = try forced("event shootingStar")
            #expect(on.forced.count > 1 && on.forced.allSatisfy { $0.kind == "shootingStar" })
            for (a, b) in zip(on.forced, on.forced.dropFirst()) { #expect(b.from > a.to && b.from - a.to < 0.05) }
            // Nothing forced, nothing listed.
            #expect(try forced("signal asking").forced.isEmpty)
        }
    }

    /// A rainbow forced on is held for as long as it is forced, where another event shows again each time it ends:
    /// it is one showing, not a row for each length that passed.
    @Test func aRainbowForcedOnIsOneShowing() throws {
        let doc = try SceneDocReader.read(try Data(contentsOf: tiny.file)).get()
        let length = SkyEvents.forcedLength(of: "rainbow", doc: doc)
        try Shot.withRenderer { renderer in
            let moment = ResolvedMoment(try recipe(
                #""at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "event rainbow"}], "watch": {"from": 0, "to": \#(Int(length) + 3)}"#))
            let report = try MotionMeasures.report(moment: moment, file: tiny.file, options: MeasureOptions(), renderer: renderer)
            #expect(report.forced.map(\.kind) == ["rainbow"])
        }
    }

    /// When `day` ended at a sunset had to be read off a picture: `measure` lists each condition's spans. Run over a
    /// sunset at speed, `day` holds from the start and ends inside the run, and `dark` begins after it and holds to the
    /// end, each as one span.
    @Test func theSpansOfAConditionAreListed() throws {
        try Shot.withRenderer { renderer in
            let moment = ResolvedMoment(try recipe(
                #""at": "2026-10-26T15:30", "speed": 120, "watch": {"from": 0, "to": 60}"#))
            let report = try MotionMeasures.report(moment: moment, file: tiny.file, options: MeasureOptions(), renderer: renderer)
            let day = try #require(report.conditions.first { $0.condition == "day" }?.spans)
            let dark = try #require(report.conditions.first { $0.condition == "dark" }?.spans)
            #expect(day.count == 1 && dark.count == 1)
            #expect(day[0].from == 0 && day[0].to > 0 && day[0].to < report.seconds)
            #expect(dark[0].from > day[0].to && dark[0].to == report.seconds)
            #expect(report.table().contains("conditions  (condition  from  to)"))
            #expect(report.table().contains("  day  0.00  \(String(format: "%.2f", day[0].to))"))
        }
    }

    @Test func aSlowLayerDriftsWhenItDoesNotFollowTheDaysSpeed() throws {
        try Shot.withRenderer { renderer in
            let follows = try MotionMeasures.colourDrift(file: tiny.file, at: "2026-10-26T16:30", renderer: renderer)
            let lags = try MotionMeasures.colourDrift(
                file: tiny.file, at: "2026-10-26T16:30", renderer: renderer, followSpeed: false)
            let sky = try #require(follows["sky"]), lagging = try #require(lags["sky"])
            #expect(sky < 1)
            #expect(lagging > 1)                                       // the measure's own floor for a drift
        }
    }

    // MARK: The klump and a man who pops

    /// A state with him at (x, 250) and a klump with its feet on `klumpFeet`, in the way's terms.
    static func sample(
        _ k: Int, inside: Bool = false, hidden: Bool = false, onWay: Bool = false, door: Double? = nil,
        klumpFeet: Int? = 228, klumpHidden: Bool = false
    ) -> (seconds: Double, state: SceneState) {
        var state = at(700, 250, nil, hidden: hidden || inside)
        state.man?.inside = inside
        state.man?.onWay = onWay
        state.man?.wayPlace = onWay ? "hatch" : nil
        state.man?.door = door
        state.klump = klumpFeet.map { KlumpState(x: 700, feetRow: $0, pose: "ride", hidden: klumpHidden) }
        return (Double(k) / 24, state)
    }

    @Test func aKlumpInSightWhileHeIsInsideIsAFail() {
        let samples = [Self.sample(0)] + (1...10).map { Self.sample($0, inside: true) } + [Self.sample(11)]
        let found = MotionMeasures.klump(samples)
        #expect(found.count == 1, "\(found)")
        #expect(found[0].kind == "klump-alone" && found[0].severity == "fail" && found[0].tick == 1 && found[0].lasted == 10)
        #expect(MotionMeasures.klumpAlone(samples) == [Span(from: 1.0 / 24, to: 11.0 / 24)])
        let carried = (0..<10).map { Self.sample($0, inside: true, klumpHidden: true) }
        #expect(MotionMeasures.klump(carried) == [])
    }

    @Test func aKlumpOnTheGroundUnderAScriptsHiddenStepIsNoFinding() {
        let samples = (0..<10).map { Self.sample($0, hidden: true, klumpFeet: 250) }
        #expect(MotionMeasures.klump(samples) == [])
    }

    @Test func aKlumpFarFromTheCapOnAWayIsAFail() {
        // His cap's top is 22 rows over his feet: 228. The klump's feet 20 over it.
        let far = (0..<4).map { Self.sample($0, onWay: true, klumpFeet: 208) }
        let found = MotionMeasures.klump(far)
        #expect(found.count == 1 && found[0].kind == "klump-far" && found[0].severity == "fail", "\(found)")
        #expect(found[0].value == 20 && found[0].floor == 16 && found[0].lasted == 4)
        let near = (0..<4).map { Self.sample($0, onWay: true, klumpFeet: 212) }
        #expect(MotionMeasures.klump(near) == [])
        let off = (0..<4).map { Self.sample($0, onWay: false, klumpFeet: 100) }
        #expect(MotionMeasures.klump(off) == [])
    }

    @Test func aManWhoShowsWholeWithNoDoorAndNoWayAppears() {
        func appears(_ samples: [(seconds: Double, state: SceneState)]) -> [MotionFinding] {
            MotionMeasures.appearances(samples)
        }
        let popped = [Self.sample(0, inside: true), Self.sample(1, inside: true), Self.sample(2), Self.sample(3)]
        let found = appears(popped)
        #expect(found.count == 1 && found[0].kind == "appears" && found[0].severity == "fail" && found[0].tick == 2, "\(found)")
        let vanished = [Self.sample(0), Self.sample(1), Self.sample(2, inside: true)]
        #expect(appears(vanished).map(\.tick) == [2])
        let onWay = [Self.sample(0, inside: true), Self.sample(1, onWay: true), Self.sample(2, onWay: true)]
        #expect(appears(onWay) == [])
        let wentInOnWay = [Self.sample(0, onWay: true), Self.sample(1, inside: true)]
        #expect(appears(wentInOnWay) == [])
        let door = [Self.sample(0, inside: true), Self.sample(1, door: 0.5), Self.sample(2)]
        #expect(appears(door) == [])
        // A door shut (0) does not hide him.
        let shut = [Self.sample(0, inside: true, door: 0), Self.sample(1, door: nil)]
        #expect(appears(shut).map(\.tick) == [1])
        let scripted = [Self.sample(0, hidden: true), Self.sample(1), Self.sample(2, hidden: true)]
        #expect(appears(scripted) == [])
    }

    @Test func theTablePrintsTheKlump() {
        func report(_ klump: [Span]) -> String {
            MotionReport(
                moment: "m", seconds: 1, ok: true, findings: [], route: [], hidden: [], klump: klump, poses: [],
                layers: [], items: []
            ).table()
        }
        #expect(report([]).contains("klump in sight alone  never"))
        let text = report([Span(from: 8.62, to: 9)])
        #expect(text.contains("klump in sight alone") && text.contains("8.62  9.00"))
    }

    @Test func theStateCarriesTheWayAndTheDoor() throws {
        let sample = Self.sample(0, inside: true, onWay: true, door: 0.5)
        let man = try #require(sample.state.man)
        let back = try JSONDecoder().decode(ManState.self, from: JSONEncoder().encode(man))
        #expect(back == man && back.onWay && back.inside && back.wayPlace == "hatch" && back.door == 0.5)
    }

    // MARK: A lights layer

    /// Tiny with a lights layer, written to a fresh file.
    func lit(_ change: (inout SceneDoc) -> Void) throws -> URL {
        var doc = try Shot.doc(tiny.file)
        change(&doc)
        let file = tiny.folder.appendingPathComponent("lit-\(UUID().uuidString).scene.json")
        try JSONEncoder().encode(doc).write(to: file)
        return file
    }

    @Test func thePixelsMeasureReadsALightsLayer() throws {
        let file = try lit { doc in
            doc.places["glow"] = Anchor(x: 200, y: 50)
            let spot = LightSpot(
                at: "glow", color: "#ffffff", radius: 20, strength: 0.5, breath: Breath(seconds: 8, depth: 0.5))
            doc.layers.append(
                LayerDoc(name: "lights", kind: .lights, cadence: 2, params: .lights(LightsParams(lights: [spot], fade: 4))))
        }
        try Shot.withRenderer { renderer in
            let moment = ResolvedMoment(try recipe(#""at": "2026-10-26T22:00", "watch": {"from": 0, "to": 8}"#))
            let report = try MotionMeasures.report(
                moment: moment, file: file, options: MeasureOptions(pixels: ["lights"]), renderer: renderer)
            let light = try #require(report.findings.first { $0.kind == "light-steps" && $0.subject == "layer:lights" })
            #expect(light.value > 2, "\(light)")                            // the breath takes several levels
            #expect(light.rect != nil)
            // A breath moves by small steps: no tick takes more than a seventh of the range.
            let share = try #require(light.detail.split(separator: " ").drop { $0 != "step" }.dropFirst().first.flatMap { Int($0) })
            #expect(share <= 15, "\(light.detail)")
        }
    }

    @Test func driftLeavesALightsFadeOut() throws {
        let file = try lit { doc in
            var spots: [LightSpot] = []
            for i in 0..<16 {
                doc.places["glow\(i)"] = Anchor(x: 60 + 50 * (i % 8), y: 40 + 60 * (i / 8))
                spots.append(LightSpot(
                    at: "glow\(i)", color: "#ffffff", radius: 64, strength: 0.6, when: StateCondition(all: ["dark"])))
            }
            doc.layers.append(
                LayerDoc(name: "lights", kind: .lights, cadence: 1, params: .lights(LightsParams(lights: spots, fade: 4))))
        }
        try Shot.withRenderer { renderer in
            // Dark comes at about 17:29 on this day, so the sped run, which starts 20 minutes before, reaches it a
            // moment before its end, 0.67 scene seconds into a fade of 4.
            let drift = try MotionMeasures.colourDrift(file: file, at: "2026-10-26T17:30", renderer: renderer)
            let lights = try #require(drift["lights"])
            #expect(lights < 1, "\(drift)")
        }
    }

    // MARK: Held and returning drawings

    @Test func heldDrawingsAreCountedAsRuns() throws {
        let runs = MotionMeasures.runs(["a", "a", "a", "a", "b", "b", nil, "a"])
        #expect(runs.map(\.ticks) == [4, 2, 1] && runs.map(\.drawing) == ["a", "b", "a"])
    }

    @Test func aDrawingThatComesStraightBackIsAReturn() throws {
        #expect(MotionMeasures.returns(MotionMeasures.runs(["a", "a", "a", "a", "b", "a", "a", "a", "a"])) == 1)
        #expect(MotionMeasures.returns(MotionMeasures.runs(["a", "a", "a", "a"] + Array(repeating: "b", count: 12) + ["a"])) == 0)
        // A tick out of sight between is not a drawing coming back.
        #expect(MotionMeasures.returns(MotionMeasures.runs(["a", "a", "b", nil, "a", "a"])) == 0)
    }

    @Test func aSwayIsGivenItsPeriodAndAStillThingHasNone() throws {
        let sway = (0..<360).map { Int((7 * sin(Double($0) * 2 * .pi / 120)).rounded()) }       // ±7 over 120 ticks
        #expect(MotionMeasures.period(sway) == 120)
        #expect(MotionMeasures.period(Array(0..<100)) == nil)
        #expect(MotionMeasures.period(Array(repeating: 3, count: 100)) == nil)
        // Under two whole cycles is not a period yet.
        #expect(MotionMeasures.period(Array(sway.prefix(200))) == nil)
    }

    @Test func theBlinkersDrawingsAreHeldTwoTicksAndComeRoundInASecond() throws {
        let planted = try BakedPlanted.shared.get()
        try Shot.withRenderer { renderer in
            let report = try MotionMeasures.report(
                moment: try PlantedTests.noon(), file: planted.file, options: MeasureOptions(), renderer: renderer)
            let row = try #require(report.runs.first { $0.subject == "item:blinker" })
            #expect(row.longestHold == 2 && row.period == 24)
            // A thing that neither changes its drawing nor moves has no line.
            #expect(!report.runs.contains { $0.subject == "item:hill" })
            // A thing that only moves has no flipbook to count, so no row either.
            #expect(!report.runs.contains { $0.subject == "item:drifter" || $0.subject == "item:holder" })
            #expect(report.table().contains("runs") && report.table().contains("item:blinker"))
        }
    }

    @Test func aMotionThatNeverComesRoundIsFoundItsPeriodInTheRun() throws {
        // Off the declared one: the flipbook's frames over a series that repeats every 5 ticks.
        let drawings = (0..<30).map { "s/\($0 % 5)" as String? }
        #expect(MotionMeasures.period(drawings, Array(repeating: SIMD2(1, 1), count: 30)) == 5)
    }

    @Test func aWatchShorterThanTheMotionIsNoted() throws {
        let planted = try BakedPlanted.shared.get()
        func report(_ to: Int, _ renderer: SceneRenderer) throws -> MotionReport {
            let moment = ResolvedMoment(try recipe(
                #""at": "2026-10-26T13:00", "watch": {"from": 0, "to": \#(to), "regions": [{"item": "drifter"}]}"#))
            return try MotionMeasures.report(moment: moment, file: planted.file, options: MeasureOptions(), renderer: renderer)
        }
        try Shot.withRenderer { renderer in
            let short = try report(2, renderer)
            // It only moves, so it has no row; the note still knows its track's loop.
            #expect(short.runs.first { $0.subject == "item:drifter" } == nil)
            #expect(short.findings.contains { $0.kind == "short-watch" && $0.subject == "item:drifter" && $0.severity == "note" })
            #expect(!(try report(20, renderer)).findings.contains { $0.kind == "short-watch" })
        }
    }

    // MARK: A span of the moment

    /// The planted scene with its moving dots made 40 pixels square and the drift's dot jumping 60 pixels on at
    /// 0.5 s: a pop at tick 12 among the dots' small steps.
    static let aPopAtHalfASecond: (inout SceneDoc) -> Void = { doc in
        guard var dot = doc.sprites["dot"], var track = doc.tracks["drift"], let first = track.keys.first else {
            preconditionFailure("the planted doc has no flipbook dot or track drift")
        }
        (dot.width, dot.height) = (40, 40)
        dot.frames = dot.frames.map { _ in [Shape(geometry: .box(x: 0, y: 0, w: 40, h: 40), ink: 2)] }
        doc.sprites["dot"] = dot
        track.keys.insert(TrackKey(t: 0.5, place: first.place, by: TrackOffset(dx: 60, dy: 0), jump: true), at: 1)
        doc.tracks["drift"] = track
    }

    @Test func aPopOutsideTheSpanIsNotCounted() throws {
        let planted = try BakedPlanted.shared.get()
        let moment = ResolvedMoment(try recipe(#""at": "2026-10-26T13:00", "watch": {"from": 0, "to": 0.9}"#))
        func pops(from: Double, to: Double, _ renderer: SceneRenderer) throws -> (ticks: [Int?], table: String) {
            let report = try MotionMeasures.report(
                moment: moment, file: planted.file, size: (480, 400), options: MeasureOptions(pops: true, from: from, to: to),
                renderer: renderer, change: Self.aPopAtHalfASecond)
            return (report.findings.filter { $0.kind == "pop" }.map(\.tick), report.table())
        }
        try Shot.withRenderer { renderer in
            let around = try pops(from: 0.25, to: 0.9, renderer)
            #expect(around.ticks == [12], "\(around.table)")
            #expect(around.table.split(separator: "\n").first?.contains("frames read from 0.25 s to 0.90 s") == true)
            let before = try pops(from: 0, to: 0.4, renderer)
            #expect(before.ticks.isEmpty, "\(before.table)")
        }
    }

    @Test func aSpanOutsideTheRunIsRefused() throws {
        let planted = try BakedPlanted.shared.get()
        try Shot.withRenderer { renderer in
            for (from, to) in [(10.0, 5.0), (0.0, 30.0)] {
                do {
                    _ = try MotionMeasures.report(
                        moment: try PlantedTests.noon(), file: planted.file, size: (480, 400),
                        options: MeasureOptions(pops: true, from: from, to: to), renderer: renderer)
                    Issue.record("a span from \(from) to \(to) in a run of 2 s was measured")
                } catch {
                    let said = "\(error)"
                    #expect(said.contains("--from \(Moments.plain(from))") && said.contains("--to \(Moments.plain(to))"), "\(said)")
                }
            }
        }
    }

    // MARK: The largest step of light in a cell

    /// A 48 × 36 raster at scale 1 (4 × 3 cells of 12) of black, with the cell at 24,12 given `level` of white.
    static func lamp(_ level: Double) -> Raster {
        var raster = Raster(width: 48, height: 36)
        for y in 12..<24 { for x in 24..<36 { raster[x, y] = SIMD3(repeating: 255 * level) } }
        return raster
    }

    @Test func aLampThatLightsInOneTickIsTheLargestStep() throws {
        let steps = MotionMeasures.lightSteps(previous: Self.lamp(0), now: Self.lamp(1))
        let largest = try #require(steps.max { $0.step < $1.step })
        #expect(largest.cell == PixelRect(x: 24, y: 12, w: 12, h: 12) && largest.step > 0.9)
        #expect(steps.filter { $0.cell != largest.cell }.allSatisfy { $0.step == 0 })
    }

    @Test func aCellIsTwelvePointsAtAnyScale() throws {
        // At 2 pixels a point the same lamp is 24 pixels square, and its cell is still named in points.
        var previous = Raster(width: 96, height: 72), now = previous
        for y in 24..<48 { for x in 48..<72 { now[x, y] = SIMD3(repeating: 255) } }
        previous = Raster(width: 96, height: 72)
        let steps = MotionMeasures.lightSteps(previous: previous, now: now, scale: 2)
        let largest = try #require(steps.max { $0.step < $1.step })
        #expect(largest.cell == PixelRect(x: 24, y: 12, w: 12, h: 12) && largest.step > 0.9)
    }

    @Test func aSlowFadeStepsLessThanASuddenLight() throws {
        let fade = (0..<12).map { k in
            MotionMeasures.lightSteps(previous: Self.lamp(Double(k) / 12), now: Self.lamp(Double(k + 1) / 12))
                .map(\.step).max() ?? 0
        }
        let sudden = try #require(MotionMeasures.lightSteps(previous: Self.lamp(0), now: Self.lamp(1)).map(\.step).max())
        #expect(sudden > 5 * (fade.max() ?? 1))
    }

    @Test func theStepsAreNoFinding() throws {
        let planted = try BakedPlanted.shared.get()
        let moment = ResolvedMoment(try recipe(#""at": "2026-10-26T13:00", "watch": {"from": 0, "to": 0.9}"#))
        try Shot.withRenderer { renderer in
            let report = try MotionMeasures.report(
                moment: moment, file: planted.file, size: (480, 400), options: MeasureOptions(pops: true),
                renderer: renderer, change: Self.aPopAtHalfASecond)
            #expect(!report.lightSteps.isEmpty && report.lightSteps.count <= 3)
            #expect(report.lightSteps == report.lightSteps.sorted { $0.step > $1.step })
            #expect(report.table().contains("light steps (no threshold yet): "))
            // Not a finding of any kind, and not on the findings' lines: `ok` is what the pops alone make it.
            #expect(!report.findings.contains { $0.detail.contains("light steps") || $0.kind == "light-steps" })
            #expect(!report.findingsText().contains("light steps"))
            #expect(report.ok)
            let without = try MotionMeasures.report(
                moment: moment, file: planted.file, size: (480, 400), options: MeasureOptions(),
                renderer: renderer, change: Self.aPopAtHalfASecond)
            #expect(without.lightSteps.isEmpty && !without.table().contains("light steps"))
        }
    }

    // MARK: The runs table is short and sorted

    static func row(_ subject: String, returns: Int = 0, hold: Int = 12, period: Int? = nil) -> RunRow {
        RunRow(
            subject: subject, runs: [FrameRun(drawing: "s/0", from: 0, ticks: hold)], longestHold: hold,
            changesPerSecond: 1, returns: returns, period: period)
    }

    @Test func aRowWithReturnsSortsAboveOneWithoutAndHeStaysFirst() {
        let sorted = MotionMeasures.sortedByInterest([
            Self.row("item:plain"), Self.row("item:periodic", period: 24), Self.row("item:quick", hold: 2),
            Self.row("item:flicker", returns: 3), Self.row("man"),
        ])
        #expect(sorted.map(\.subject) == ["man", "item:flicker", "item:quick", "item:periodic", "item:plain"])
    }

    @Test func moreThanTenChangingThingsShowTenAndSayHowManyMore() {
        let rows = [Self.row("man")] + (0..<13).map { Self.row("item:cap\($0)") }
        let report = MotionReport(
            moment: "t", seconds: 1, ok: true, findings: [], route: [], hidden: [], klump: [], poses: [], layers: [],
            items: [], runs: rows)
        let lines = report.runLines()
        #expect(lines.filter { $0.hasPrefix("  man") || $0.hasPrefix("  item:") }.count == 10)
        #expect(lines.last == "  and 4 more")
        #expect(report.runs.count == 14)                // the JSON keeps every row
    }

    // MARK: The findings alone and the steps

    /// What `measure --findings` says: each finding's line and nothing of the tables.
    @Test func theFindingsAloneCanBeAskedFor() {
        let finding = MotionFinding(
            kind: "pop", subject: "man", tick: 5, seconds: 0.2, lasted: 1, rect: nil, value: 1, floor: nil, severity: "fail",
            detail: "he jumped")
        let report = MotionReport(
            moment: "m", seconds: 1, ok: false, findings: [finding], route: [RouteStop(place: "dock", arrived: 0, left: 1, hidden: false, passed: false)],
            hidden: [], klump: [], poses: [], layers: [], items: [])
        let text = report.findingsText()
        #expect(text.contains("fail pop man  at 0.20 s: he jumped"))
        #expect(!text.contains("route") && !text.contains("layers") && !text.contains("out of sight"))
        #expect(report.table().contains("route") && report.table().contains("fail pop man  at 0.20 s: he jumped"))
    }

    /// The steps' log: a row a step with the second it was applied on, and none for one that never was.
    @Test func aRunsStepsAreSaidWithTheirSeconds() throws {
        let theme = try themed(#"{"moments": [{"name": "two", "at": "2026-10-26T13:00", "steps": [{"at": 1, "do": "signal asking"}, {"when": ["pose:conjure"], "within": 1, "do": "signal done"}], "watch": {"from": 0, "to": 4}}]}"#)
        let output = try Studio.measure(scene: theme, moment: "two", size: nil, options: MeasureOptions())
        let json = try #require(try JSONSerialization.jsonObject(with: Data(output.json.utf8)) as? [String: Any])
        let steps = try #require(json["steps"] as? [[String: Any]])
        try #require(steps.count == 2)
        #expect(steps.map { $0["word"] as? String } == ["signal asking", "signal done"])
        let seconds = try #require(steps[0]["seconds"] as? Double)
        #expect(abs(seconds - 1) < 0.1 && steps[0]["tick"] as? Int != nil)
        #expect(steps[1]["tick"] == nil && steps[1]["seconds"] == nil && steps[1]["index"] as? Int == 1)
    }
}
