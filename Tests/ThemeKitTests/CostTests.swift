import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// `cozydev-theme cost` on the tiny fixture. The live runs are short (a second or two) so the suite stays quick; the
/// assertions that bound a time are only made with COZYDEV_GPU_TIMING=1, so a busy machine does not fail
/// `swift test` on time.
@Suite struct CostTests {
    let tiny: BakedTiny

    init() throws {
        tiny = try BakedTiny.shared.get()
    }

    static let timing = ProcessInfo.processInfo.environment["COZYDEV_GPU_TIMING"] == "1"

    /// Tiny moving at night at 960 × 600 for 2 s with the agent asking, so the lantern's beam sweeps, measured once
    /// for the tests that read it.
    static let moving = Result {
        try Cost.measure(
            scene: BakedTiny.shared.get().file,
            options: ShotOptions.parse(["--at", "2026-10-26T22:00", "--signals", "asking"]), seconds: 2)
    }

    @Test func layerCostsAreCounted() throws {
        let report = try Self.moving.get()
        let doc = try Shot.doc(tiny.file)
        #expect(report.width == 960 && report.height == 600)
        #expect(report.run.coarse == false)
        #expect(report.coarseRun == nil, "only full screen makes the second run")
        #expect(report.run.layers.map(\.name) == doc.layers.map(\.name))
        #expect(report.run.layers.map(\.cadence) == doc.layers.map(\.cadence))
        for (layer, spec) in zip(report.run.layers, doc.layers) {
            #expect(layer.msPerSecond == layer.msPerDraw * layer.draws, "\(layer.name)")
            #expect(layer.maxMs >= layer.msPerDraw, "\(layer.name)")
            #expect(layer.width == 960 && layer.height == 600, "\(layer.name)")
            #expect(layer.textureBytes == 960 * 600 * 4, "\(layer.name)")
            // Never more than its cadence allows, and a layer drawn on change only is not drawn after the first frame.
            let most = spec.cadence > 0 ? 24 / Double(spec.cadence) : 0
            #expect(layer.draws >= 0 && layer.draws <= most, "\(layer.name): \(layer.draws) a second")
        }
        // At night the beam sweeps every tick; the sea's flipbook turns 4 times a second.
        let beam = try #require(report.run.layers.first { $0.name == "beam" })
        #expect(beam.draws > 20, "\(beam.draws)")
        let sea = try #require(report.run.layers.first { $0.name == "sea" })
        #expect(sea.draws == 4)
        #expect(sea.sampled)
        // The sky's 10 s period reaches past the 2 s run: not sampled, its cadence's rate standing in as the bound.
        let sky = try #require(report.run.layers.first { $0.name == "sky" })
        #expect(!sky.sampled)
        #expect(sky.draws == 24.0 / 240)
        #expect(report.table().contains("not sampled (period ≥ run)"))
        let land = try #require(report.run.layers.first { $0.name == "land" })
        #expect(land.sampled && land.draws == 0, "a layer drawn on change is not drawn again")
        #expect(report.run.textureBytes == doc.layers.count * 960 * 600 * 4)
        // The compositor's own: a cache of the target's size whenever one was held, and a count of the frames it
        // started from it.
        let fromCache = try #require(report.run.framesFromCache)
        #expect(fromCache >= 0 && fromCache <= report.run.live.frames)
        #expect([0, 960 * 600 * 4].contains(try #require(report.run.cacheBytes)))
        #expect(report.table().contains("live frames started from its cache"))
        #expect(report.table().contains("| beam |"))
    }

    @Test func blankLayersCostNothing() throws {
        // Tiny with an events layer drawn every tick, at a moment with no event up and no signal.
        var doc = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: tiny.file)) as? [String: Any])
        var layers = try #require(doc["layers"] as? [[String: Any]])
        layers.insert(["name": "front", "kind": "eventsFront", "cadence": 1], at: 2)
        doc["layers"] = layers
        let file = tiny.folder.appendingPathComponent("cost-events-\(UUID().uuidString).scene.json")
        try JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys]).write(to: file)

        let report = try Cost.measure(scene: file, options: ShotOptions.parse(["--at", "2026-10-26T03:00"]), seconds: 1)
        let front = try #require(report.run.layers.first { $0.name == "front" })
        #expect(front.draws == 0)
        #expect(front.msPerSecond == 0)
        #expect(front.msPerDraw > 0, "timed alone it still clears its texture")

        // The same layer with a kite up is drawn as it moves.
        let flying = try Cost.measure(scene: file, options: ShotOptions.parse(["--event", "kite"]), seconds: 1)
        let kite = try #require(flying.run.layers.first { $0.name == "front" })
        #expect(kite.draws > 0)
    }

    @Test func overheadIsCounted() throws {
        let live = try Self.moving.get().run.live
        #expect(live.frames > 0)
        #expect(live.frames <= Int(live.seconds) * FrameSchedule.ticksPerSecond)
        // One window draws each frame on its own tick.
        #expect(abs(live.overheadMs - GPUGuard.tickOverheadMs * Double(live.frames)) < 1e-9)
        #expect(abs(live.msPerSecond - (live.ms + live.overheadMs) / live.seconds) < 1e-9)
        #expect(live.maxFrameMs >= live.medianFrameMs)
        #expect(live.worstSecondMs >= live.overheadMs / live.seconds.rounded(.up))
    }

    /// Draws share the renderer, but `cost` reads the process's GPU time, so a draw beside it would be counted as
    /// the theme's.
    @Test func costMeasuresWithNoDrawBesideIt() throws {
        final class Asked: @unchecked Sendable {
            var once = false
            var drewBeside = false
        }
        let asked = Asked()
        let started = DispatchSemaphore(value: 0)
        let drawIn = DispatchSemaphore(value: 0)
        let drawOut = DispatchSemaphore(value: 0)
        _ = try Cost.measure(scene: tiny.file, options: ShotOptions.parse(["--size", "480x300"]), seconds: 1) { _ in
            // Told on the measuring thread as the live run starts, inside the renderer's hold.
            guard !asked.once else { return }
            asked.once = true
            Thread {
                started.signal()
                _ = try? Shot.withRenderer { _ in drawIn.signal() }
                drawOut.signal()
            }.start()
            // Counted from when the draw's thread runs, so a slow start on a busy machine is not taken for waiting.
            started.wait()
            asked.drewBeside = drawIn.wait(timeout: .now() + 0.5) == .success
        }
        #expect(asked.once)
        if asked.once { #expect(drawOut.wait(timeout: .now() + 30) == .success, "the draw never went in after cost") }
        #expect(!asked.drewBeside, "a draw went in while cost measured")
    }

    @Test func ioregReadsOrSaysSo() throws {
        let report = try Self.moving.get()
        guard let before = ProcessGPUTime.now() else {
            #expect(report.run.ioregMsPerSecond == nil)
            #expect(report.table().contains("ioreg: none"))
            return
        }
        try Shot.withRenderer { renderer in
            let run = try ShotRun(file: tiny.file, options: ShotOptions(), renderer: renderer)
            for i in 0..<24 { _ = run.render(at: 20 + Double(i) / 24, still: false) }
        }
        let after = try #require(ProcessGPUTime.now())
        #expect(after > before)
        #expect(report.run.ioregMsPerSecond != nil)
        #expect(report.table().contains("ioreg: "))
        #expect(!report.table().contains("ioreg: none"))
    }

    @Test func ratioAgainstBaseline() throws {
        let report = try Self.moving.get()
        let same = Cost.compare(report, against: report)
        #expect(same.ratio == 1)
        #expect(same.within)

        var half = report
        half.run.live.ms /= 2
        half.run.live.overheadMs /= 2
        let doubled = Cost.compare(report, against: half)
        #expect(abs(doubled.ratio - 2) < 1e-9)
        #expect(!doubled.within)

        // A baseline is read back from the JSON `--json` prints.
        let json = try JSONEncoder().encode(report)
        #expect(try JSONDecoder().decode(CostReport.self, from: json) == report)
    }

    @Test func composeIsARow() throws {
        let run = try Self.moving.get().run
        #expect(run.compose.name == "compose")
        #expect(run.compose.width == 960 && run.compose.height == 600)
        // It runs with every frame that draws a layer; a frame of the figures alone stacks nothing.
        #expect(run.compose.draws > 0 && run.compose.draws <= Double(run.live.frames) / run.live.seconds)
        #expect(run.compose.msPerDraw > 0)
        #expect(run.compose.msPerSecond == run.compose.msPerDraw * run.compose.draws)
        let layers = run.layers.map(\.msPerSecond).reduce(0, +)
        #expect(run.rowsMsPerSecond == layers + run.compose.msPerSecond + (run.figures?.msPerSecond ?? 0))
        #expect(try Self.moving.get().table().contains("| compose"))
        if Self.timing {
            // Every live frame stacks the layers, so a frame takes at least the compositor's pass.
            #expect(run.live.medianFrameMs >= 0.8 * run.compose.msPerDraw)
        }
    }

    /// Tiny has a man: his figures are drawn on every tick of the live run and timed alone as one more row.
    @Test func costCountsTheFigures() throws {
        let run = try Self.moving.get().run
        let figures = try #require(run.figures)
        #expect(figures.name == "figures")
        #expect(figures.draws == 24)
        #expect(figures.msPerDraw > 0)
        #expect(figures.msPerSecond == figures.msPerDraw * figures.draws)
        // They are in the live run: with them every tick draws a frame, whatever the layers do.
        #expect(run.live.frames == Int(run.live.seconds) * FrameSchedule.ticksPerSecond)
        #expect(try Self.moving.get().table().contains("| figures |"))
        if Self.timing {
            let layers = run.layers.filter(\.sampled).map(\.msPerSecond).reduce(0, +)
            #expect(run.live.msPerSecond >= layers + figures.msPerSecond)
        }

        // A baseline written before the row was counted still reads, without it.
        var report = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(try Self.moving.get())) as? [String: Any])
        var before = try #require(report["run"] as? [String: Any])
        #expect(before.removeValue(forKey: "figures") != nil)
        report["run"] = before
        let old = try JSONDecoder().decode(CostReport.self, from: JSONSerialization.data(withJSONObject: report))
        #expect(old.run.figures == nil)
        #expect(old.run.layers == run.layers)
    }

    @Test func firstStepFromFrames() {
        func seconds(_ count: Int, ms: (Int) -> Double) -> [(ms: Double, tick: Int)] {
            (0..<(count * 24)).map { (ms: ms($0), tick: $0) }
        }
        // 24 × 3.0 ms is 72, and with 0.45 ms a tick 82.8 ms a second, over 75: the first two seconds trip, and the
        // guard steps when the second closes.
        #expect(Cost.firstStep(frames: seconds(3) { _ in 3.0 }) == 2)
        // Every frame long, but 24 × 2.1 ms is 61 ms a second with the overhead: long frames no longer trip it.
        #expect(Cost.firstStep(frames: seconds(3) { _ in 2.1 }) == nil)
        #expect(Cost.firstStep(frames: seconds(3) { _ in 0.7 }) == nil)
        // One long frame a second never trips, however long it is.
        #expect(Cost.firstStep(frames: seconds(3) { $0 % 24 == 0 ? 9 : 0.7 }) == nil)
        // 24 × 2.7 ms is 64.8, and with 0.45 ms a tick 75.6 ms a second, over 75; 24 × 2.6 ms is 73.2, under it.
        #expect(Cost.firstStep(frames: seconds(3) { _ in 2.7 }) == 2)
        #expect(Cost.firstStep(frames: seconds(3) { _ in 2.6 }) == nil)
        // Tripping only from the second second on: the guard steps after the third.
        #expect(Cost.firstStep(frames: seconds(4) { $0 < 24 ? 0.7 : 3.0 }) == 3)
        #expect(Cost.firstStep(frames: []) == nil)
    }

    @Test func theLongFramesAreNamedWithTheirLayersLongestFirst() throws {
        let long = Cost.longFrames([(1, 1.0, ["sky"]), (2, 6.2, ["back", "land"]), (3, 2.4, ["sea"])])
        #expect(long.map(\.tick) == [2, 3] && long[0].layers == ["back", "land"])
        let many = Cost.longFrames((0..<40).map { (tick: $0, ms: 3.0 + Double($0), layers: ["sky"]) })
        #expect(many.count == Cost.mostLongFrames && many.count < 40, "capped, not all forty")
        #expect(many.map(\.tick) == Array((40 - many.count..<40).reversed()), "the longest kept, the longest first")
    }

    /// Lighthouse's baseline as it was before the frames' own passes were timed, kept as a fixture so that recording the
    /// baselines anew does not change what these tests read.
    static func baselineBeforeOwnPasses() throws -> CostReport {
        let url = try #require(Bundle.module.resourceURL)
            .appendingPathComponent("Fixtures/lighthouse-before-own-passes.cost.json")
        return try JSONDecoder().decode(CostReport.self, from: Data(contentsOf: url))
    }

    @Test func aBaselineRecordedBeforeStillReads() throws {
        let report = try Self.baselineBeforeOwnPasses()
        #expect(report.run.live.long == nil)
    }

    /// Review Focus 3: a baseline recorded before the own passes were timed reads without them, and a report that
    /// has them is set beside it by the spans' ms a second, as before.
    @Test func aBaselineFromBeforeStillReadsAndComparesTheSame() throws {
        let baseline = try Self.baselineBeforeOwnPasses()
        #expect(baseline.run.live.own == nil)
        #expect(baseline.run.live.judgedFrameMs == baseline.run.live.maxFrameMs)
        var report = CostReport(width: 960, height: 600, run: Self.fixture(coarse: false, firstStep: nil))
        report.run.live.own = LiveCost.OwnPasses(
            ms: 3, maxFrameMs: 0.05, medianFrameMs: 0.01, longFrames: 0, long: [], untimed: 0)
        let comparison = Cost.compare(report, against: baseline)
        #expect(comparison.ratio == report.run.live.msPerSecond / baseline.run.live.msPerSecond)
    }

    @Test func aReportWithOwnPassesIsWrittenAndReadBackTheSame() throws {
        var report = CostReport(width: 960, height: 600, run: Self.fixture(coarse: false, firstStep: nil))
        report.run.live.own = LiveCost.OwnPasses(
            ms: 7.5, maxFrameMs: 3.1, medianFrameMs: 0.2, longFrames: 1,
            long: [LiveCost.LongFrame(tick: 12, ms: 3.1, layers: ["back", "land"])], untimed: 2)
        let data = try JSONEncoder().encode(report)
        let read = try JSONDecoder().decode(CostReport.self, from: data)
        #expect(read == report)
        #expect(read.run.live.own?.long?.first?.layers == ["back", "land"])
    }

    @Test func aFrameWhoseSpanIsLongButWhoseOwnPassesAreShortHoldsTheFrameLine() {
        let budget = GPUGuard.frameBudgetMs
        let live = Cost.liveCost(
            times: [budget * 4, 0.3], own: [0.3, 0.3], ticks: [0, 1], layers: [["sea"], []], seconds: 1)
        #expect(live.longFrames == 1 && live.own?.longFrames == 0)
        #expect(Cost.meetsTarget(worstSecondMs: live.worstSecondMs, maxFrameMs: live.judgedFrameMs))
    }

    @Test func aFrameWhoseOwnPassesAreLongFallsAndNamesItsLayers() {
        let budget = GPUGuard.frameBudgetMs
        let live = Cost.liveCost(times: [budget * 2], own: [budget * 1.5], ticks: [7], layers: [["back", "land"]], seconds: 1)
        #expect(!Cost.meetsTarget(worstSecondMs: live.worstSecondMs, maxFrameMs: live.judgedFrameMs))
        #expect(live.own?.long?.first == LiveCost.LongFrame(tick: 7, ms: budget * 1.5, layers: ["back", "land"]))
    }

    @Test func aPassThatDrewNothingAddsNoTime() {
        let passes = [
            LayerTimer.PassTime(layer: 0, stagesMs: 1, spanMs: 2, stages: [0...1]),
            .init(layer: 1, stagesMs: nil, spanMs: nil),
            .init(layer: LayerTimer.figures, stagesMs: 0.5, spanMs: 0.5, stages: [4...4.5]),
        ]
        #expect(Cost.ownMs(passes) == 1.5)
    }

    /// Passes the GPU runs side by side are one stretch of its time: Deepwood's frame at tick 214 added up to 12.2 ms
    /// of stages in a span of 7.4.
    @Test func twoPassesThatRunTogetherCountOnce() {
        let passes = [
            LayerTimer.PassTime(layer: 0, stagesMs: 2, spanMs: 2, stages: [0...2]),
            .init(layer: 1, stagesMs: 2, spanMs: 2, stages: [1...3]),
        ]
        #expect(Cost.ownMs(passes) == 3)
    }

    /// A frame the timer could not time has only its span to go by, as a run without a timer has: left out, a run
    /// whose frames all went untimed passed the frame line whatever their spans.
    @Test func anUntimedFrameIsCountedAndJudgedOnItsSpan() throws {
        let budget = GPUGuard.frameBudgetMs
        let live = Cost.liveCost(times: [0.4, budget * 3], own: [0.3, nil], ticks: [0, 1], layers: [[], ["sea"]], seconds: 1)
        let own = try #require(live.own)
        #expect(own.untimed == 1)
        #expect(own.maxFrameMs == 0.3 && own.ms == 0.3)
        #expect(live.judgedFrameMs == budget * 3)
        #expect(!Cost.meetsTarget(worstSecondMs: live.worstSecondMs, maxFrameMs: live.judgedFrameMs))
    }

    /// A frame none of whose drawing passes could be read has no time: it is untimed, not 0 ms. One unread pass
    /// beside read ones adds nothing, as a pass whose draws gave no fragments may write no stage samples; it made the
    /// whole frame untimed, judged on a span the Mac's other work lengthens.
    @Test func aFrameNoneOfWhosePassesCouldBeReadIsUntimed() {
        let read = LayerTimer.PassTime(layer: 0, stagesMs: 1, spanMs: 1, stages: [0...1])
        let blank = LayerTimer.PassTime(layer: 1, stagesMs: nil, spanMs: nil, drew: false)
        let unread = LayerTimer.PassTime(layer: 2, stagesMs: nil, spanMs: nil)
        #expect(Cost.frameOwnMs([read, blank]) == 1)
        #expect(Cost.frameOwnMs([unread]) == nil)
        #expect(Cost.frameOwnMs([unread, blank]) == nil)
        #expect(Cost.frameOwnMs([read, unread]) == 1)
    }

    @Test func withoutOwnPassesTheSpanIsJudgedAsBefore() {
        let budget = GPUGuard.frameBudgetMs
        let live = Cost.liveCost(times: [0.4, budget * 3], own: nil, ticks: [0, 1], layers: [[], ["sea"]], seconds: 1)
        #expect(live.own == nil)
        #expect(live.judgedFrameMs == live.maxFrameMs)
        #expect(!Cost.meetsTarget(worstSecondMs: live.worstSecondMs, maxFrameMs: live.judgedFrameMs))
    }

    /// Review Focus 2, in the run itself: every frame the live run draws has its own passes timed, and
    /// `--spans-only` leaves the timer out.
    @Test func theLiveRunTimesTheFramesItDraws() throws {
        guard let device = MTLCreateSystemDefaultDevice(), LayerTimer(device: device, layers: 1, stages: true) != nil
        else { return }
        let report = try Cost.measure(scene: tiny.file, options: ShotOptions.parse(["--at", "2026-10-26T22:00"]), seconds: 1)
        let own = try #require(report.run.live.own)
        #expect(own.ms > 0 && own.untimed == 0)
        var spans = try ShotOptions.parse(["--at", "2026-10-26T22:00"])
        spans.spansOnly = true
        let plain = try Cost.measure(scene: tiny.file, options: spans, seconds: 1)
        #expect(plain.run.live.own == nil)
        #expect(plain.run.live.frames > 0)
    }

    /// `cost --json` had no field for the number `cost` writes, the live run's ms a second with its overhead, so it
    /// had to be worked out again from the report: each run's `live` carries it as the table writes it, and a report
    /// read back is the same report.
    @Test func theJSONHoldsTheMsASecondTheTableWrites() throws {
        let report = CostReport(width: 960, height: 600, run: Self.fixture(coarse: false, firstStep: nil))
        let data = try JSONEncoder().encode(report)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let live = try #require((object["run"] as? [String: Any])?["live"] as? [String: Any])
        let written = try #require(live["msPerSecond"] as? Double)
        #expect(report.table().contains("= \(String(format: "%.3f", written)) ms/s"))
        #expect(try JSONDecoder().decode(CostReport.self, from: data) == report)
    }

    @Test func aLiveRunNamesTheLayersOfItsLongFrames() throws {
        let live = Cost.liveCost(
            times: [0.5, 3.0, 2.5], own: nil, ticks: [0, 1, 2], layers: [["sky"], ["sea", "land"], []], seconds: 1)
        #expect(live.long == [
            LiveCost.LongFrame(tick: 1, ms: 3.0, layers: ["sea", "land"]),
            LiveCost.LongFrame(tick: 2, ms: 2.5, layers: []),
        ])
        #expect(live.longFrames == 2 && live.maxFrameMs == 3.0, "the numbers the guard reads are as they were")
    }

    /// A report whose live run has these frames' spans and own passes, as `liveCost` counts them, in the fixture's run.
    static func report(spans: [Double], own: [Double?]?, layers: [[String]]) -> CostReport {
        var run = fixture(coarse: false, firstStep: nil)
        run.live = Cost.liveCost(times: spans, own: own, ticks: Array(spans.indices), layers: layers, seconds: 10)
        run.withinBudget = Cost.meetsTarget(worstSecondMs: run.live.worstSecondMs, maxFrameMs: run.live.judgedFrameMs)
        return CostReport(width: 960, height: 600, run: run)
    }

    @Test func theSpanIsSaidAsTheMacsNotTheThemes() {
        let budget = GPUGuard.frameBudgetMs
        let text = Self.report(
            spans: [budget * 3, budget * 4, budget * 2.5, 0.2], own: [0.2, 0.2, 0.2, 0.2],
            layers: [["sea"], ["sea"], ["sea"], []]
        ).table()
        #expect(text.contains("budget: within"))
        let line = text.split(separator: "\n").first { $0.contains("spans") && $0.contains("over 2 ms") }
        #expect(line?.contains("3 over 2 ms") == true && line?.contains("the Mac, not the theme") == true)
        #expect(!text.contains("budget: over"))
    }

    @Test func aRunWhoseOwnPassesWereNotTimedSaysSo() {
        let budget = GPUGuard.frameBudgetMs
        let text = Self.report(spans: [budget * 3, 0.2], own: nil, layers: [["sea"], []]).table()
        #expect(text.contains("own passes: not timed"))
        #expect(text.contains("the frame line judges the spans"))
        #expect(text.contains("budget: over"))
    }

    @Test func theLongestFrameNamedIsTheOwnPassesLongest() {
        let budget = GPUGuard.frameBudgetMs
        // The spans' longest is tick 3; the own passes' longest is tick 9, redrawing back and land.
        var spans = [Double](repeating: 0.3, count: 12), own = [Double?](repeating: 0.3, count: 12)
        var layers = [[String]](repeating: ["sky"], count: 12)
        spans[3] = budget * 9
        spans[9] = budget * 2
        own[9] = budget * 1.5
        layers[3] = ["sea"]
        layers[9] = ["back", "land"]
        let text = Self.report(spans: spans, own: own, layers: layers).table()
        let line = text.split(separator: "\n").first { $0.hasPrefix("longest frame") }
        #expect(line?.contains("at tick 9") == true && line?.contains("back, land") == true)
        #expect(text.contains("budget: over"), "the own passes' 3 ms judge it")
        #expect(text.contains("1 frame over 2 ms, the longest 3.000 ms"), "the reason names the own passes, not the spans")
    }

    /// The longest frame named is the one the frame line judged, an untimed frame's span among them; it named a
    /// timed frame while the budget line gave an untimed one's longer span.
    @Test func theLongestFrameNamedIsTheOneTheFrameLineJudged() {
        let budget = GPUGuard.frameBudgetMs
        let text = Self.report(
            spans: [budget * 1.5, budget * 2, 0.3], own: [budget * 1.2, nil, 0.3], layers: [["sea"], ["land"], []]
        ).table()
        let line = text.split(separator: "\n").first { $0.hasPrefix("longest frame") }
        #expect(line?.contains("at tick 1") == true && line?.contains("land") == true)
        #expect(text.contains("2 frames over 2 ms, the longest 4.000 ms"))
    }

    /// Within budget with untimed frames, the line does not say every frame's own passes were held to 2 ms.
    @Test func aRunWithUntimedFramesSaysTheirSpansWereJudged() {
        let text = Self.report(spans: [0.4, 0.5], own: [0.3, nil], layers: [["sea"], ["sea"]]).table()
        let line = text.split(separator: "\n").first { $0.hasPrefix("budget: within") }
        #expect(line?.contains("untimed frames' spans") == true)
    }

    @Test func aLayersRowCarriesTheBoxItDraws() throws {
        let report = try Self.moving.get()
        let land = try #require(report.run.layers.first { $0.name == "land" })
        let box = try #require(land.box, "the plates' layer draws a part of the window")
        #expect(box.w > 0 && box.h > 0 && box.w < 960 && box.h < 600)
        #expect(box.x >= 0 && box.y >= 0 && box.maxX <= 960 && box.maxY <= 600)
        #expect(land.width == 960 && land.height == 600, "the texture's size stays as it was")
        let sky = try #require(report.run.layers.first { $0.name == "sky" })
        #expect(sky.box == nil, "the sky covers the whole layer, which the engine says as none")
    }

    /// A run with nothing measured, the guard stepping at `firstStep`.
    static func fixture(coarse: Bool, firstStep: Double?) -> GridRun {
        let layer = LayerCost(
            name: "sky", cadence: 1, width: 1512, height: 982, msPerDraw: 0.1, maxMs: 0.2, draws: 24, sampled: true,
            msPerSecond: 2.4, textureBytes: 1512 * 982 * 4)
        let live = LiveCost(
            seconds: 10, frames: 240, ms: 24, overheadMs: 108, maxFrameMs: 0.2, medianFrameMs: 0.1, longFrames: 0,
            worstSecondMs: 13.2)
        return GridRun(
            coarse: coarse, layers: [layer], compose: layer, live: live, ioregMsPerSecond: nil, withinBudget: true,
            firstStep: firstStep)
    }

    @Test func aThemeIsHeldToTheTargetNotTheBrake() {
        // 60 ms/s is under the guard's brake of 75 but over the design's 50.
        #expect(!Cost.meetsTarget(worstSecondMs: 60, maxFrameMs: 1.5))
        #expect(Cost.meetsTarget(worstSecondMs: 50, maxFrameMs: 2.0))
        #expect(!Cost.meetsTarget(worstSecondMs: 40, maxFrameMs: 2.1))
        // The guard, fed 60 ms/s seconds, does not move.
        let frames = (0..<(5 * 24)).map { (ms: (60 - 24 * GPUGuard.tickOverheadMs) / 24, tick: $0) }
        #expect(Cost.firstStep(frames: frames) == nil)
    }

    @Test func theGuardIsTheGate() {
        func report(_ run: GridRun, _ coarseRun: GridRun? = nil) -> CostReport {
            CostReport(width: 1512, height: 982, run: run, coarseRun: coarseRun)
        }
        // A window, or the base grid alone: the guard must not leave 1 pt.
        #expect(report(Self.fixture(coarse: false, firstStep: nil)).guardHolds)
        #expect(!report(Self.fixture(coarse: false, firstStep: 3)).guardHolds)
        // Full screen: the step to 2 pt is accepted, a still image is not.
        #expect(report(Self.fixture(coarse: false, firstStep: 2), Self.fixture(coarse: true, firstStep: nil)).guardHolds)
        #expect(!report(Self.fixture(coarse: false, firstStep: 2), Self.fixture(coarse: true, firstStep: 2)).guardHolds)
        #expect(!report(Self.fixture(coarse: false, firstStep: nil), Self.fixture(coarse: true, firstStep: 4)).guardHolds)
        // --coarse alone: the guard must not leave 2 pt.
        #expect(report(Self.fixture(coarse: true, firstStep: nil)).guardHolds)
        #expect(!report(Self.fixture(coarse: true, firstStep: 2)).guardHolds)
        // The strict budget is not the gate.
        var strict = Self.fixture(coarse: false, firstStep: nil)
        strict.withinBudget = false
        #expect(report(strict).guardHolds)
    }

    @Test func notesComeBeforeTheVerdict() throws {
        let full = CostReport(
            width: 1512, height: 982, run: Self.fixture(coarse: false, firstStep: 2),
            coarseRun: Self.fixture(coarse: true, firstStep: nil))
        let lines = full.table(notes: ["against lighthouse.cost.json: 1.10 × its 40.000 ms/s, within 1.25"])
            .split(separator: "\n")
        let last = try #require(lines.last)
        #expect(last == "Full screen does not hold at 1 pt: the guard steps to 2 pt after 2 s. At 2 pt it holds: the guard did not move in 10 s.")
        let note = try #require(lines.firstIndex { $0.hasPrefix("against ") })
        #expect(note < lines.count - 1)
        #expect(full.table() == full.table(notes: []))
    }

    @Test func fullScreenRunsBothGrids() throws {
        let doc = try Shot.doc(tiny.file)
        let report = try Cost.measure(scene: tiny.file, options: ShotOptions.parse(["--size", "full"]), seconds: 1)
        #expect(report.width == 1512 && report.height == 982)
        #expect(report.run.coarse == false)
        for layer in report.run.layers {
            #expect(layer.width == 1512 && layer.height == 982, "\(layer.name)")
        }
        #expect(report.run.compose.width == 1512 && report.run.compose.height == 982)
        let coarse = try #require(report.coarseRun)
        #expect(coarse.coarse)
        #expect(coarse.layers.map(\.name) == doc.layers.map(\.name))
        for (layer, spec) in zip(coarse.layers, doc.layers) {
            if spec.kind.isEngine && spec.coarsens {
                #expect(layer.width == 756 && layer.height == 491, "\(layer.name)")
                #expect(layer.textureBytes == 756 * 491 * 4, "\(layer.name)")
            } else {
                #expect(layer.width == 1512 && layer.height == 982, "\(layer.name)")
            }
        }
        #expect(coarse.compose.width == 1512 && coarse.compose.height == 982, "the stack is the drawable's size")
        #expect(coarse.layers.contains { $0.width == 756 }, "tiny's sky and beam coarsen")
        let lines = report.table().split(separator: "\n")
        let last = try #require(lines.last)
        #expect(last.contains("1 pt") && last.contains("2 pt"), "\(last)")
        #expect(report.table().contains("1512 × 982"))
    }

    @Test func coarseFlagRunsTheCoarseGrid() throws {
        let report = try Cost.measure(scene: tiny.file, options: ShotOptions.parse(["--coarse"]), seconds: 1)
        #expect(report.width == 960 && report.height == 600, "the base grid's size, whatever the run")
        #expect(report.run.coarse)
        #expect(report.coarseRun == nil)
        let sky = try #require(report.run.layers.first { $0.name == "sky" })
        #expect(sky.width == 480 && sky.height == 300)
        let man = try #require(report.run.layers.first { $0.name == "man" })
        #expect(man.width == 960 && man.height == 600)
    }
}
