import CozyCore
import Foundation
import Testing
@testable import ThemeKit

@Suite struct AppGatesTests {
    let caseA = GateCase.builtIn.first { $0.name == "a" }!
    let caseD0 = GateCase.builtIn.first { $0.name == "d0" }!
    let this = URL(fileURLWithPath: "/checkouts/this", isDirectory: true)
    let other = URL(fileURLWithPath: "/checkouts/main", isDirectory: true)
    let quiet = Quiet(builds: [], apps: [], tools: [], idleSeconds: 5)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gates-\(UUID().uuidString)")

    func calm(gpu: Double) -> GateRun {
        GateRun(appGPU: gpu, appCPU: 3, windowServerGPU: 4, sceneGPU: nil, fps: nil, front: ["cozydev", "cozydev"], disturbed: false)
    }
    var calm: GateRun { calm(gpu: 22) }
    func disturbed(gpu: Double) -> GateRun {
        GateRun(appGPU: gpu, appCPU: 3, windowServerGPU: 4, sceneGPU: nil, fps: nil, front: ["cozydev", "Safari"], disturbed: true)
    }

    @Test func theAppsGPUIsCountedFromItsOwnClientsAlone() throws {
        let text = """
            +-o AGXDeviceUserClient  <class AGXDeviceUserClient>
                "IOUserClientCreator" = "pid 501, cozydev"
                "AppUsage" = ({"accumulatedGPUTime"=100},{"accumulatedGPUTime"=50})
            +-o AGXDeviceUserClient  <class AGXDeviceUserClient>
                "IOUserClientCreator" = "pid 77, WindowServer"
                "AppUsage" = ({"accumulatedGPUTime"=9})
            +-o AGXDeviceUserClient  <class AGXDeviceUserClient>
                "AppUsage" = ({"accumulatedGPUTime"=1000})
            """
        #expect(AppGates.gpu(ioreg: text) == [501: 150, 77: 9])
    }

    @Test func aSittingAlternatesTheTwoAppsCaseByCase() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var order: [String] = []
        let report = try AppGates.sitting(
            cases: [caseA, caseD0], this: this, against: other, runs: 2, anyway: false, quiet: quiet, out: dir
        ) {
            order.append("\($0.name) \($1 == this ? "this" : "against")")
            return calm
        }
        #expect(order == ["a this", "a against", "a this", "a against", "d0 this", "d0 against", "d0 this", "d0 against"])
        #expect(!report.guiding)
        let written = try JSONDecoder().decode(GatesReport.self, from: Data(contentsOf: dir.appendingPathComponent("gates.json")))
        #expect(written == report)
    }

    /// A sitting tells Rex how far it has come after each run, against every case's runs on each side known from the
    /// start; a disturbed run run again adds one, and the number never goes back.
    @Test func aSittingTellsRexHowFarItHasComeAfterEachRun() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let written = RexProgressTests.Written()
        let progress = try #require(
            RexProgress(environment: RexProgressTests.rex, isTerminal: true, write: { written.add($0) }, expected: nil))
        var calls = 0
        _ = try RexProgress.$current.withValue(progress) {
            try AppGates.sitting(
                cases: [caseA, caseD0], this: this, against: other, runs: 1, anyway: false, quiet: quiet, out: dir,
                idle: { 5 }
            ) { _, _ in
                calls += 1
                return calls == 1 ? disturbed(gpu: 30) : calm
            }
        }
        // Four runs known, the first disturbed and run again: five steps of five.
        #expect(calls == 5)
        #expect(written.numbers == [0, 25, 40, 60, 80, 99], "\(written.lines)")
    }

    @Test func aSittingOnAMacThatIsNotQuietMeasuresNothing() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var called = false
        let busy = Quiet(builds: ["swift-build"], apps: [], tools: [], idleSeconds: 0)
        let error = #expect(throws: (any Error).self) {
            try AppGates.sitting(cases: [caseA], this: this, against: nil, runs: 1, anyway: false, quiet: busy, out: dir) { _, _ in
                called = true
                return calm
            }
        }
        #expect("\(error!)".contains("swift-build") && !called)
        #expect(try AppGates.sitting(cases: [caseA], this: this, against: nil, runs: 1, anyway: true, quiet: busy, out: dir) { _, _ in calm }.guiding)
    }

    /// The samples' cases are refused whole for one bad case: the crystal's night once asked with `12:asking`, a word
    /// the remote does not know, and `gates --file Samples/gates.json` ran nothing, the yardsticks included.
    @Test func theSamplesCasesAreAllRunnable() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Samples/gates.json")
        #expect(AppGates.problems(try AppGates.known(file: file)) == [])
    }

    /// The cases kept from before the background and the panel were where a glyph theme is shown: each measures the
    /// theme in a terminal's window and guards a series measured that way, so it is kept, and says so in its about.
    static let terminalSeries: Set<String> = [
        // Samples/gates.json and Themes/pond/gates.json
        "pond", "pond-full", "pond-rain-full", "pond-asking", "pond-rain", "pond-light",
        "glade-night", "glade-night-full", "glade-golden-full", "caps-1-night", "caps-1-night-full",
        "caps-chars-night", "caps-chars-night-full", "caps-tone-night", "caps-tone-night-full", "tarn-night",
        "crystal-night", "cliffhut-night", "cliffhut-night-full", "tree-night-full", "path-night-full",
        "gorge-night", "gorge-night-full", "moss-night", "moss-night-full", "spruce-night", "spruce-night-full",
        // Samples/gates-forms.json
        "forms-strip",
        // Samples/gates-surfaces.json: the terminal alone and the panel's controls, which the surfaces are measured against
        "pond-night-terminal", "pond-night-panel-control", "pond-night-panel-control-dragged",
        "pond-night-panel-control-moved", "pond-night-terminal-under-blur", "pond-night-terminal-swarm-answer",
        "pond-night-terminal-swarm",
    ]

    /// Whether a case measures the scene outside a terminal's window: as the background (`surface background …`), in a
    /// window of its own without text (`surface window …`), or as a panel beside another window.
    static func outsideTheTerminal(_ gate: GateCase) -> Bool {
        let surfaced = (gate.remote ?? []).contains { item in
            let word = item.split(separator: ":", maxSplits: 1).last.map(String.init) ?? ""
            return word.hasPrefix("surface background") || word.hasPrefix("surface window")
        }
        return surfaced || (gate.beside.map { $0.panel != false } ?? false)
    }

    /// A glyph theme is shown as the background and in the panel, so its gates measure it there: every glyph case of
    /// the samples' and the pond's files is a background or a panel, or one of the terminal's series kept and marked
    /// so; every glyph theme a file names is measured outside the terminal in that file; and every file's cases are
    /// runnable as they are, as `gates --file` checks them before any run.
    @Test func everyGlyphGatesCaseIsABackgroundOrAPanel() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let samples = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Samples").path)
            .filter { $0.hasPrefix("gates") && $0.hasSuffix(".json") }.sorted().map { "Samples/" + $0 }
        try #require(samples.count >= 4)
        var kept: Set<String> = []
        for path in samples + ["Themes/pond/gates.json"] {
            let file = root.appendingPathComponent(path)
            let cases = try JSONDecoder().decode([GateCase].self, from: Data(contentsOf: file))
            #expect(AppGates.problems(try AppGates.known(file: file)) == [], "\(path)")
            let glyph = cases.filter { $0.theme?.hasSuffix(".scene.bin") == true }
            for gate in glyph where !Self.outsideTheTerminal(gate) {
                #expect(Self.terminalSeries.contains(gate.name), "\(path): \(gate.name) measures a terminal's window alone")
                #expect(gate.about.hasSuffix("(the terminal's series)"), "\(path): \(gate.name) is not marked as the terminal's")
                kept.insert(gate.name)
            }
            for theme in Set(glyph.compactMap(\.theme)) {
                #expect(glyph.contains { $0.theme == theme && Self.outsideTheTerminal($0) },
                    "\(path): \(theme) is measured in a terminal's window alone")
            }
        }
        // The list names no case that is gone or no longer the terminal's.
        #expect(kept == Self.terminalSeries)
    }

    @Test func aCaseWithAWordTheRemoteDoesNotKnowIsRefusedBeforeAnyRun() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var bad = caseD0
        bad.remote = ["5:agents 9"]
        var called = false
        let error = #expect(throws: (any Error).self) {
            try AppGates.sitting(cases: [caseA, bad], this: this, against: nil, runs: 1, anyway: true, quiet: quiet, out: dir) { _, _ in
                called = true
                return calm
            }
        }
        #expect("\(error!)".contains("agents 9") && !called)
    }

    @Test func aCaseWithAnAgentStepTheLintRefusesIsRefusedBeforeAnyRun() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var bad = caseA
        bad.agent = [.init(at: 2, hook: "SessionStart"), .init(at: 1, hook: "Stop")]
        var called = false
        let error = #expect(throws: (any Error).self) {
            try AppGates.sitting(cases: [bad], this: this, against: nil, runs: 1, anyway: true, quiet: quiet, out: dir) { _, _ in
                called = true
                return calm
            }
        }
        #expect("\(error!)".contains("before the step before it") && !called)
    }

    @Test func aDisturbedRunIsRunAgainAndKeptOutOfTheMedian() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var calls = 0
        let report = try AppGates.sitting(cases: [caseA], this: this, against: nil, runs: 2, anyway: true, quiet: quiet, out: dir) { _, _ in
            calls += 1
            return calls == 1 ? disturbed(gpu: 90) : calm(gpu: 20)
        }
        #expect(calls == 3 && report.cases[0].this.runs.count == 3 && report.cases[0].this.median == 20)
    }

    /// Sea Railway's end stop: every run after the Mac was left alone went still, and each was run again for nothing.
    /// A run that went still while nobody had touched the Mac past the app's limit ends the sitting with the reason,
    /// what was measured so far kept; a run that went still on a Mac in use is run again once, as before.
    @Test func gatesEndWhenTheSceneStoodStillBecauseNobodyTouchedTheMac() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let away = MotionPolicy.awayInFull + 100
        let still = GateRun(
            appGPU: 1.4, appCPU: 1, windowServerGPU: 1, sceneGPU: nil, fps: nil, front: ["cozydev", "cozydev"],
            disturbed: true, why: [AppGates.wentStill])
        var calls = 0
        let report = try AppGates.sitting(
            cases: [caseA, caseD0], this: this, against: nil, runs: 2, anyway: true, quiet: quiet, out: dir, idle: { away }
        ) { _, _ in
            calls += 1
            return calls == 2 ? still : calm
        }
        #expect(calls == 2)
        #expect(report.stopped?.contains("untouched for \(Int(away / 60)) min") == true)
        #expect(report.cases.map(\.name) == ["a"] && report.cases[0].this.runs == [calm, still])
        let written = try JSONDecoder().decode(GatesReport.self, from: Data(contentsOf: dir.appendingPathComponent("gates.json")))
        #expect(written == report)

        calls = 0
        let inUse = try AppGates.sitting(
            cases: [caseA], this: this, against: nil, runs: 2, anyway: true, quiet: quiet, out: dir, idle: { 30 }
        ) { _, _ in
            calls += 1
            return calls == 2 ? still : calm
        }
        #expect(calls == 3 && inUse.stopped == nil && inUse.cases[0].this.runs.count == 3)
    }

    @Test func aRunWithoutTheRegistrysNumberIsNoMeasure() {
        #expect(AppGates.gpuPerSecond(pid: 501, before: [77: 9], after: [77: 12], span: 20) == nil)
        #expect(AppGates.gpuPerSecond(pid: 501, before: [501: 100], after: [:], span: 20) == nil)
        #expect(AppGates.gpuPerSecond(pid: 501, before: [501: 0], after: [501: 40_000_000], span: 20) == 2)
    }

    /// A run the registry did not count was read as 0 ms/s and passed every gate. It is disturbed, run again once,
    /// and a second miss ends the sitting with the reason.
    @Test func gatesEndWhenTheRegistryGivesNoNumberTwice() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let missing = GateRun(
            appGPU: 0, appCPU: 1, windowServerGPU: 1, sceneGPU: 3, fps: 24, front: ["cozydev", "cozydev"],
            disturbed: true, why: ["\(AppGates.noRegistryNumber) (pid 501)"])
        var calls = 0
        let report = try AppGates.sitting(
            cases: [caseA, caseD0], this: this, against: nil, runs: 2, anyway: true, quiet: quiet, out: dir, idle: { 30 }
        ) { _, _ in
            calls += 1
            return missing
        }
        #expect(calls == 2)
        #expect(report.stopped?.contains("run 1 of a") == true && report.stopped?.contains(AppGates.noRegistryNumber) == true)
        #expect(report.cases.map(\.name) == ["a"] && report.cases[0].this.median == nil)
    }

    @Test func aCaseForThisCheckoutAloneIsNotRunAgainstTheOther() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        var f = caseD0
        f.name = "f"
        f.thisOnly = true
        var order: [String] = []
        let report = try AppGates.sitting(cases: [f], this: this, against: other, runs: 2, anyway: true, quiet: quiet, out: dir) {
            order.append("\($0.name) \($1 == this ? "this" : "against")")
            return calm
        }
        #expect(order == ["f this", "f this"])
        #expect(report.cases[0].against == nil)
    }

    // The per-pass timer costs frames, so a cost run is timed only when its case asks: gates stay comparable with the
    // runs measured before it.
    @Test func aGatesCaseRunsWithoutThePassTimerUnlessItAsks() throws {
        #expect(try AppGates.launchSettings(for: caseA, checkout: this).set["COZYDEV_PASS_STATS"] == nil)
        var own = caseA
        own.env = ["COZYDEV_PASS_STATS": "1"]
        #expect(try AppGates.launchSettings(for: own, checkout: this).set["COZYDEV_PASS_STATS"] == "1")
    }

    @Test func aGateCaseCanNameItsThemeAndItsSaving() throws {
        let json = """
            [{"name": "alarm", "about": "x", "date": "2026-11-07T20:00:00+01:00", "from": 1, "seconds": 2, "end": 4,
              "theme": "themes/lighthouse/lighthouse.scene.json", "saving": "saver"},
             {"name": "abs", "about": "x", "date": "2026-11-07T20:00:00+01:00", "from": 1, "seconds": 2, "end": 4,
              "theme": "/elsewhere/own.scene.json"}]
            """
        let cases = try JSONDecoder().decode([GateCase].self, from: Data(json.utf8))
        let named = try AppGates.launchSettings(for: cases[0], checkout: this)
        #expect(named.set["COZYDEV_THEME"] == "/checkouts/this/themes/lighthouse/lighthouse.scene.json" && named.saving == "saver")
        #expect(try AppGates.launchSettings(for: cases[1], checkout: this).set["COZYDEV_THEME"] == "/elsewhere/own.scene.json")
        let plain = try AppGates.launchSettings(for: caseA, checkout: this)
        // A case that names no saving launches as one that names full motion: no theme, and the same mode.
        var full = caseA
        full.saving = "full"
        let asFull = try AppGates.launchSettings(for: full, checkout: this)
        #expect(plain.set["COZYDEV_THEME"] == nil && plain.saving == asFull.saving && plain.set == asFull.set)
        #expect(plain.set["COZYDEV_DEV"] == nil && plain.set["COZYDEV_SCENE_DATE"] == caseA.date)
        #expect(try AppGates.launchSettings(for: caseD0, checkout: this).set["COZYDEV_DEV"] == "1")
    }

    /// The glyph cases launch with COZYDEV_DEV and go full screen through COZYDEV_MENU without a remote word: what a
    /// case's env names reaches the launched app, and wins over what the case's other fields set.
    @Test func aCasesEnvReachesTheAppAndWinsOverWhatTheCaseSet() throws {
        let json = """
            [{"name": "full", "about": "x", "date": "2026-11-07T13:00:00+01:00", "from": 7, "seconds": 8, "end": 17,
              "theme": "Themes/pond/pond.scene.bin",
              "env": {"COZYDEV_DEV": "1", "COZYDEV_MENU": "toggleFullScreen:", "COZYDEV_THEME": "/elsewhere/own.scene.bin"}}]
            """
        let full = try JSONDecoder().decode([GateCase].self, from: Data(json.utf8))[0]
        let set = try AppGates.launchSettings(for: full, checkout: this).set
        #expect(set["COZYDEV_DEV"] == "1" && set["COZYDEV_MENU"] == "toggleFullScreen:")
        #expect(set["COZYDEV_THEME"] == "/elsewhere/own.scene.bin" && set["COZYDEV_SCENE_DATE"] == full.date)
    }

    /// The bug that happened in Task 17: a pond case whose baked file was missing launched the app on plain ink, measured
    /// it, and blamed the idle Mac. A case whose theme file is missing is refused before anything is launched, and a
    /// glyph folder's missing bake says how to make it.
    @Test func aCaseWhoseThemeFileIsMissingIsRefusedWithHowToBakeIt() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let pond = dir.appendingPathComponent("Themes/pond", isDirectory: true)
        try FileManager.default.createDirectory(at: pond, withIntermediateDirectories: true)
        try Data(#"{"name": "pond", "kind": "glyphs", "sources": ["pond.js"]}"#.utf8)
            .write(to: pond.appendingPathComponent("manifest.json"))
        var glyph = caseD0, scene = caseD0, present = caseD0
        glyph.name = "pond"; glyph.theme = "Themes/pond/pond.scene.bin"
        scene.name = "gone"; scene.theme = "/elsewhere/gone.scene.json"
        present.name = "here"; present.theme = "Themes/pond/manifest.json"
        let lines = AppGates.missingThemes([glyph, scene, present, caseA], checkout: URL(fileURLWithPath: dir.path, isDirectory: true))
        try #require(lines.count == 2)
        #expect(lines[0].contains("pond") && lines[0].contains("pond.scene.bin")
            && lines[0].contains("bake it first: scripts/theme bake \(pond.path)"))
        #expect(lines[1].contains("gone") && lines[1].contains("/elsewhere/gone.scene.json") && !lines[1].contains("bake"))
    }

    /// A glyph theme of the strip and the screen at `Themes/t` under `dir` (with `extra`, a second source `u.js`), baked
    /// whole or in the forms named, and a case that launches on its file as the background on every screen.
    func glyphTheme(forms: [GlyphForm]? = nil, extra: Bool = false) throws -> (folder: URL, gate: GateCase) {
        let folder = dir.appendingPathComponent("Themes/t", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let sources = extra ? #""t.js", "u.js""# : #""t.js""#
        try Data(#"{"name": "t", "kind": "glyphs", "sources": ["# .utf8 + Data(sources.utf8) + Data("]}".utf8))
            .write(to: folder.appendingPathComponent("manifest.json"))
        if extra { try Data("// a second source\n".utf8).write(to: folder.appendingPathComponent("u.js")) }
        try Data(GlyphFormBakeTests.source(forms: GlyphFormBakeTests.strip + ", " + GlyphFormBakeTests.screen, body: "").utf8)
            .write(to: folder.appendingPathComponent("t.js"))
        _ = try GlyphBake.bake(folder: folder, forms: forms)
        var gate = caseD0
        gate.name = "t-screen-background"
        gate.theme = "Themes/t/t.scene.bin"
        gate.remote = ["2:surface background all"]
        return (folder, gate)
    }

    /// The fault the instructions reading found: the pond's file held the strip alone, and a case of the screen form
    /// would have launched on it and measured the strip. A file that lacks a form its source declares is refused
    /// before anything is launched, with the bake that makes it whole.
    @Test func aScreenCaseRefusesAFileOfTheStripAlone() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (folder, gate) = try glyphTheme(forms: [.strip])
        let lines = AppGates.unfitThemes([gate], checkout: URL(fileURLWithPath: dir.path, isDirectory: true))
        try #require(lines.count == 1)
        #expect(lines[0].contains("t-screen-background") && lines[0].contains("screen")
            && lines[0].hasSuffix("scripts/theme bake \(folder.path)"), "\(lines[0])")
        #expect(!lines[0].contains("--forms"))
    }

    /// A file baked before its source was changed would measure a theme that is no longer the folder's: refused, with
    /// the source that differs and the bake that makes it again.
    @Test func aFileFromOtherSourcesIsRefused() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (folder, gate) = try glyphTheme()
        let source = folder.appendingPathComponent("t.js")
        try Data((String(decoding: try Data(contentsOf: source), as: UTF8.self) + "\n// changed after the bake\n").utf8)
            .write(to: source)
        let lines = AppGates.unfitThemes([gate], checkout: URL(fileURLWithPath: dir.path, isDirectory: true))
        try #require(lines.count == 1)
        #expect(lines[0].contains("t-screen-background") && lines[0].contains("t.js")
            && lines[0].hasSuffix("scripts/theme bake \(folder.path)"), "\(lines[0])")
    }

    /// A file baked whole from the folder as it is, and a case that names no glyph file, are taken.
    @Test func aWholeFreshFileIsTaken() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (_, gate) = try glyphTheme()
        #expect(AppGates.unfitThemes([gate, caseA], checkout: URL(fileURLWithPath: dir.path, isDirectory: true)) == [])
    }

    /// A file whose map is gone, or was written for other bytes, cannot say which sources it was baked from: refused.
    @Test(arguments: ["gone", "other bytes"])
    func aGlyphFileWithoutAMapOfItsOwnIsRefused(how: String) throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (folder, gate) = try glyphTheme()
        let file = folder.appendingPathComponent("t.scene.bin")
        if how == "gone" {
            try FileManager.default.removeItem(at: SourceMap.url(forScene: file))
        } else {
            try (Data(contentsOf: file) + Data([0])).write(to: file)
        }
        let lines = AppGates.unfitThemes([gate], checkout: URL(fileURLWithPath: dir.path, isDirectory: true))
        try #require(lines.count == 1, "\(how)")
        #expect(lines[0].contains("has no map of its own") && lines[0].hasSuffix("scripts/theme bake \(folder.path)"),
            "\(how): \(lines[0])")
    }

    /// A source the bake read that the manifest has since dropped: the file holds a theme the folder no longer makes.
    @Test func aSourceDroppedSinceTheBakeIsRefused() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (folder, gate) = try glyphTheme(extra: true)
        try Data(#"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#.utf8)
            .write(to: folder.appendingPathComponent("manifest.json"))
        let lines = AppGates.unfitThemes([gate], checkout: URL(fileURLWithPath: dir.path, isDirectory: true))
        try #require(lines.count == 1)
        #expect(lines[0].contains("u.js") && lines[0].contains("other sources"), "\(lines[0])")
    }

    /// Under --against the other checkout's source would run on this checkout's engine, so its forms are not judged:
    /// a file of the strip alone is taken there, and a file from other sources is still refused.
    @Test func anotherCheckoutsFileIsJudgedByItsSourcesAlone() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (folder, gate) = try glyphTheme(forms: [.strip])
        let checkout = URL(fileURLWithPath: dir.path, isDirectory: true)
        #expect(AppGates.unfitThemes([gate], checkout: checkout, judgingForms: false) == [])
        let source = folder.appendingPathComponent("t.js")
        try (Data(contentsOf: source) + Data("\n// changed\n".utf8)).write(to: source)
        let lines = AppGates.unfitThemes([gate], checkout: checkout, judgingForms: false)
        #expect(lines.count == 1 && lines.first?.contains("t.js") == true, "\(lines)")
    }

    /// Learning a file's forms runs the theme's first run when no cache holds it, which can take minutes: the caller
    /// is told first, once a folder, whatever the count of cases on it.
    @Test func aFormsRunNotInTheCacheIsToldBeforeItRuns() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        let (folder, gate) = try glyphTheme()
        var again = gate
        again.name = "t-again"
        var told: [URL] = []
        let lines = AppGates.unfitThemes([gate, again], checkout: URL(fileURLWithPath: dir.path, isDirectory: true)) {
            told.append($0)
        }
        #expect(lines == [])
        #expect(told.map(\.path) == [folder.standardizedFileURL.path])
    }

    @Test func aSavingThatIsNeitherIsRefused() throws {
        var bad = caseA
        bad.saving = "eco"
        let error = #expect(throws: (any Error).self) { try AppGates.launchSettings(for: bad, checkout: this) }
        #expect("\(error!)".contains("full") && "\(error!)".contains("saver"))
        #expect(AppGates.problems([bad]).contains { $0.contains("full") && $0.contains("saver") })
    }

    @Test func aSaversAlarmSecondWithoutAFrameIsNotStill() {
        func line(_ t: Double, _ motion: String) -> String { "{\"t\": \(t), \"frames\": 0, \"gpu_ms\": 0.1, \"motion\": \"\(motion)\"}" }
        let text = (4...11).map { line(Double($0), "alarm") }.joined(separator: "\n")
        #expect(AppGates.summarize(stats: text, from: 3, seconds: 8, saving: "saver").why.isEmpty)
        #expect(AppGates.summarize(stats: text, from: 3, seconds: 8).why == [AppGates.wentStill])
    }

    /// The bug that happened in the first trial: an idle Mac stilled the scene and the run counted 1.4 ms/s as its cost.
    @Test func aWindowWhoseSceneWentStillOrWroteNoStatsIsDisturbed() throws {
        func line(_ t: Double, _ frames: Int, _ motion: String) -> String {
            "{\"t\":\(t),\"window\":1,\"frames\":\(frames),\"gpu_ms\":\(Double(frames) * 0.4),\"motion\":\"\(motion)\",\"level\":\"full\"}"
        }
        let moving = (1...12).map { line(Double($0) + 0.16, 24, "moving") }
        let calm = AppGates.summarize(stats: moving.joined(separator: "\n"), from: 3, seconds: 8)
        #expect(calm.why.isEmpty && calm.fps == 24)

        var stilled = moving
        stilled[7] = line(8.16, 24, "still")
        #expect(AppGates.summarize(stats: stilled.joined(separator: "\n"), from: 3, seconds: 8).why == ["the scene went still"])

        let idle = (1...12).map { line(Double($0) + 0.16, 0, "still") }
        #expect(AppGates.summarize(stats: idle.joined(separator: "\n"), from: 3, seconds: 8).why == ["the scene went still"])

        #expect(AppGates.summarize(stats: "", from: 3, seconds: 8).why == ["no scene stats"])
    }

    /// A moving scene that draws no frame the same as the last may go a second without one; that is the saving
    /// measured, not a scene gone still (Codex's instruction reading 2, 2026-12-18, finding 1.4). A window in which
    /// most seconds drew nothing tells a starved renderer no better than a scene at rest, and is disturbed.
    @Test func aMovingSecondWithoutAFrameIsNotStillButAWindowThatMostlyDrewNothingIs() {
        func line(_ t: Double, _ frames: Int, _ motion: String) -> String {
            "{\"t\":\(t),\"window\":1,\"frames\":\(frames),\"gpu_ms\":\(Double(frames) * 0.4),\"motion\":\"\(motion)\",\"level\":\"full\"}"
        }
        var skipping = (1...12).map { line(Double($0) + 0.16, 24, "moving") }
        skipping[6] = line(7.16, 0, "moving")
        skipping[7] = line(8.16, 0, "moving-light")
        #expect(AppGates.summarize(stats: skipping.joined(separator: "\n"), from: 3, seconds: 8).why.isEmpty)

        let nothing = (1...12).map { line(Double($0) + 0.16, 0, "moving") }
        #expect(AppGates.summarize(stats: nothing.joined(separator: "\n"), from: 3, seconds: 8).why == [AppGates.drewNothing])
        var starved = (1...12).map { line(Double($0) + 0.16, 24, "moving") }
        for i in 3...7 { starved[i] = line(Double(i + 1) + 0.16, 0, "moving") }
        #expect(AppGates.summarize(stats: starved.joined(separator: "\n"), from: 3, seconds: 8).why == [AppGates.drewNothing])
    }

    /// A case file written before the panel's cases had a window beside reads as it did, and one that asks for it
    /// reads with it.
    @Test func aCaseFileWithoutAWindowBesideStillReads() throws {
        let old = #"[{"name":"w","about":"a window","date":"2026-11-07T13:00:00+01:00","from":3,"seconds":8,"end":14}]"#
        let cases = try JSONDecoder().decode([GateCase].self, from: Data(old.utf8))
        #expect(cases.first?.beside == nil)
        let beside = #"[{"name":"p","about":"a panel","date":"2026-11-07T13:00:00+01:00","from":3,"seconds":8,"end":14,"beside":{"resizes":30}}]"#
        #expect(try JSONDecoder().decode([GateCase].self, from: Data(beside.utf8)).first?.beside?.resizes == 30)
    }

    /// The panel's drag case resizes the window beside it back and forth through the measured seconds only, so the
    /// panel's following is what the window measures.
    @Test func theWindowBesideIsResizedBackAndForthThroughTheMeasuredSeconds() throws {
        let moments = GateCase.resizes(from: 3, seconds: 2, perSecond: 30)
        #expect(moments.count == 60)
        #expect(moments.first?.at == 3)
        #expect(moments.allSatisfy { $0.at >= 3 && $0.at < 5 })
        #expect(zip(moments, moments.dropFirst()).allSatisfy { $0.word != $1.word && $0.at < $1.at })
        #expect(Set(moments.map(\.word)).count == 2)
        for moment in moments { #expect(throws: Never.self) { try RemoteCommand.parse(moment.word) } }
    }

    /// The panel's move case shifts the window beside it there and back through the measured seconds, never resizing
    /// it, so the panel follows a window whose size stays as a title-bar drag leaves it. It goes left first: moved
    /// right, the window leaves its panel no room on the right, and the panel changes sides (seen in a run's window
    /// list, 2026-12-18).
    @Test func theWindowBesideIsMovedThereAndBackWithoutResizing() throws {
        let moments = GateCase.moves(from: 3, seconds: 2, perSecond: 30)
        #expect(moments.count == 60)
        #expect(moments.allSatisfy { $0.at >= 3 && $0.at < 5 && $0.word.hasPrefix("move ") })
        var dx = 0
        for moment in moments {
            guard case .move(let x, 0, nil) = try RemoteCommand.parse(moment.word) else {
                Issue.record("\(moment.word) is no move along the screen"); continue
            }
            dx += x
            #expect(dx == 0 || dx == -200, "the window wanders off, or to the right: \(dx) after \(moment.word)")
        }
        #expect(dx == 0)
    }

    /// A case that both resizes and moves the window beside would measure neither alone: refused.
    @Test func aCaseThatMovesAndResizesTheWindowBesideIsRefused() {
        var both = caseA
        both.name = "both"
        both.beside = .init(resizes: 30, moves: 30)
        var moved = caseA
        moved.beside = .init(moves: 30)
        #expect(AppGates.problems([moved]) == [])
        let lines = AppGates.problems([both])
        #expect(lines.contains { $0.hasPrefix("both:") && $0.contains("moves and resizes") }, "\(lines)")
    }

    /// The background with the terminal closed leaves cozydev no window to bring to the front, so the desktop's
    /// owner, Finder, stands there as the case means (sitting 6, 2026-12-18: every run was set aside for it). Finder
    /// in front of a case that keeps the terminal is still a disturbance.
    @Test func finderInFrontOfTheBackgroundWithoutTheTerminalIsTheCaseAsMeant() {
        var background = caseA
        background.remote = ["2:surface background 1", "3:close now"]
        var terminal = caseA
        terminal.remote = ["2:surface background 1"]
        #expect(AppGates.inFrontAsMeant(background, front: "Finder", frontPid: 400, app: 100, beside: nil))
        #expect(!AppGates.inFrontAsMeant(terminal, front: "Finder", frontPid: 400, app: 100, beside: nil))
        #expect(!AppGates.inFrontAsMeant(background, front: "Safari", frontPid: 500, app: 100, beside: nil))
        #expect(AppGates.inFrontAsMeant(terminal, front: "cozydev", frontPid: 100, app: 100, beside: nil))
    }

    @Test func theSurfacesCasesAreAllRunnable() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Samples/gates-surfaces.json")
        #expect(AppGates.problems(try AppGates.known(file: file)) == [])
    }

    /// A cover is a blurred window, and it needs its seconds to settle before the measured window: any
    /// other is refused before a run, as an unknown word is.
    @Test func aCoverThatIsNeitherOrComesTooLateToSettleIsRefused() {
        var glass = caseA
        glass.cover = "glass"
        glass.from = 5
        glass.name = "glass"
        var early = caseA
        early.cover = "blur"
        early.from = 2
        early.name = "early"
        var good = caseA
        good.cover = "blur"
        good.from = 5
        let lines = AppGates.problems([glass, early, good])
        #expect(lines.count == 2, "\(lines)")
        #expect(lines.contains { $0.hasPrefix("glass:") && $0.contains("is not blur") })
        #expect(lines.contains { $0.hasPrefix("early:") && $0.contains("before the measured window") })
    }

    /// The drag cases move or resize the window beside while the panel follows it, so their cost against a still
    /// control mixes the panel's following with the window's own drag (Codex's instruction reading 2, 2026-12-18,
    /// finding 1.2). The control is dragged as the panel's case is, with the same words, and is never made a panel.
    @Test func aPanelsControlCanBeDraggedAsThePanelIs() {
        for beside: GateCase.Beside in [.init(resizes: 30), .init(moves: 30)] {
            var panel = caseA
            panel.beside = beside
            var control = caseA
            control.beside = .init(resizes: beside.resizes, panel: false, moves: beside.moves)
            #expect(AppGates.problems([control]) == [], "\(beside)")
            let theirs = AppGates.besideWords(for: control), ours = AppGates.besideWords(for: panel)
            #expect(theirs.panel == nil && ours.panel != nil)
            #expect(theirs.moments.count == 30 * Int(caseA.seconds) && theirs.moments.map(\.word) == ours.moments.map(\.word))
        }
        var still = caseA
        still.beside = .init(resizes: 0, panel: false)
        #expect(AppGates.besideWords(for: still).moments.isEmpty && AppGates.besideWords(for: still).panel == nil)
    }

    /// The app shows a glyph file only with the developer's switch, and gates set it only for remote words and a
    /// window beside: a glyph case with neither measured a refused start (Codex's instruction reading 2, 2026-12-18,
    /// finding 2.2). A case whose theme file is a glyph file launches with the switch; a format 1 file does not.
    @Test func aCaseNamingAGlyphFileLaunchesWithTheDevelopersSwitch() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gates-glyph-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let glyph = folder.appendingPathComponent("own.scene.bin"), doc = folder.appendingPathComponent("own.scene.json")
        try Data(GlyphFile.magic + [0, 1, 2, 3]).write(to: glyph)
        try Data("{}".utf8).write(to: doc)
        var glyphCase = caseD0
        glyphCase.remote = nil
        glyphCase.theme = glyph.path
        var docCase = glyphCase
        docCase.theme = doc.path
        #expect(try AppGates.launchSettings(for: glyphCase, checkout: this).set["COZYDEV_DEV"] == "1")
        #expect(try AppGates.launchSettings(for: docCase, checkout: this).set["COZYDEV_DEV"] == nil)
    }

    /// Sitting 6's swarm case asked for its second swarm before the first answered, and that one answered after the
    /// measured seconds (Codex's instruction reading 2, 2026-12-18, finding 1.3). The answer case's swarm answers
    /// inside them, its whole answer, and asks for no second swarm.
    @Test func theSwarmAnswerCaseAnswersInsideItsMeasuredSeconds() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Samples/gates-surfaces.json")
        let gate = try #require(try AppGates.known(file: file).first { $0.name == "pond-night-terminal-swarm-answer" })
        let swarms = (gate.remote ?? []).compactMap { item -> Double? in
            let parts = item.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, case .swarm = try? RemoteCommand.parse(String(parts[1])) else { return nil }
            return Double(parts[0])
        }
        #expect(swarms.count == 1)
        let asked = try #require(swarms.first)
        let answer = asked + LightTimeline.leadSeconds + LightTimeline.gestureSeconds + LightTimeline.flightSeconds
        #expect(answer >= gate.from && answer + LightTimeline.answerSeconds <= gate.from + gate.seconds, "answers at \(answer)")
    }

    /// A pass reads the panel's cost in WindowServer and the flies' in the app's CPU: the table gives each side's
    /// median of both over the undisturbed runs, beside the app's GPU (sitting 6 had them counted by hand).
    @Test func theTableGivesTheMediansOfCPUAndWindowServerToo() {
        func run(_ cpu: Double, _ ws: Double, disturbed: Bool = false) -> GateRun {
            GateRun(appGPU: 20, appCPU: cpu, windowServerGPU: ws, sceneGPU: 7, fps: 24, front: ["cozydev"], disturbed: disturbed)
        }
        let runs = [run(12, 30), run(14, 34), run(13, 31), run(90, 300, disturbed: true)]
        let report = GatesReport(flags: [], machine: "m", power: "mains", beside: [], guiding: false,
            cases: [.init(name: "c", this: AppGates.side(runs), against: nil)])
        let text = AppGates.table(report)
        #expect(text.contains("median app GPU 20.0 ms/s, CPU 13.0 %, WindowServer GPU 31.0 ms/s"), "\(text)")
    }

    /// Sitting 6's background case had every run disturbed and gates ended as if it had measured (finding 2.4): a
    /// case with a side without a median is named, so the command fails after writing its report.
    @Test func aSittingWhoseCaseHasNoMedianSaysSo() {
        let bad = GateRun(appGPU: 1, appCPU: 1, windowServerGPU: 1, sceneGPU: nil, fps: nil, front: [], disturbed: true)
        let good = GateRun(appGPU: 20, appCPU: 12, windowServerGPU: 30, sceneGPU: 7, fps: 24, front: ["cozydev"], disturbed: false)
        let report = GatesReport(flags: [], machine: "m", power: "mains", beside: [], guiding: false, cases: [
            .init(name: "measured", this: AppGates.side([good]), against: AppGates.side([good])),
            .init(name: "lost", this: AppGates.side([good]), against: AppGates.side([bad, bad])),
        ])
        #expect(AppGates.unmeasured(report) == ["lost"])
    }

    /// A run whose WindowServer or CPU reading was missing records 0 and stays undisturbed (the app's GPU is the
    /// gate): its 0 is no reading, and is left out of those medians, never counted as a cost of nothing.
    @Test func aMissingReadingIsLeftOutOfTheMediansNotCountedAsZero() {
        func run(_ cpu: Double, _ ws: Double) -> GateRun {
            GateRun(appGPU: 20, appCPU: cpu, windowServerGPU: ws, sceneGPU: 7, fps: 24, front: ["cozydev"], disturbed: false)
        }
        let side = AppGates.side([run(12, 60), run(0, 0), run(13, 0)])
        #expect(side.windowServerMedian == 60 && side.cpuMedian == 12.5)
        #expect(AppGates.side([run(0, 0)]).windowServerMedian == nil)
    }

    /// gates ended 0 when every undisturbed run lacked a WindowServer reading, though the panel's cost is read there
    /// (Codex's instruction reading 3, finding 1.1): such a case is named, so the command fails after its report; and
    /// a median read in fewer runs than were undisturbed says how many it rests on.
    @Test func aSittingWithoutAWindowServerOrCPUReadingSaysSo() {
        func run(_ cpu: Double, _ ws: Double) -> GateRun {
            GateRun(appGPU: 20, appCPU: cpu, windowServerGPU: ws, sceneGPU: 7, fps: 24, front: ["cozydev"], disturbed: false)
        }
        let report = GatesReport(flags: [], machine: "m", power: "mains", beside: [], guiding: false, cases: [
            .init(name: "read", this: AppGates.side([run(12, 60), run(13, 61)]), against: nil),
            .init(name: "no-windowserver", this: AppGates.side([run(12, 0), run(13, 0)]), against: nil),
            .init(name: "no-cpu", this: AppGates.side([run(12, 60)]), against: AppGates.side([run(0, 60)])),
            .init(name: "one-of-three", this: AppGates.side([run(12, 60), run(13, 0), run(14, 0)]), against: nil),
        ])
        #expect(AppGates.unread(report) == ["no-windowserver", "no-cpu"])
        let text = AppGates.table(report)
        #expect(text.contains("WindowServer GPU 60.0 ms/s; WindowServer read in 1 of 3 undisturbed runs"), "\(text)")
        let whole = GatesReport(flags: [], machine: "m", power: "mains", beside: [], guiding: false, cases: [report.cases[0]])
        #expect(!AppGates.table(whole).contains("read in"), "\(AppGates.table(whole))")
    }

    /// A scene writes no stats line while its window is hidden (SceneView stops the timer), so a window hidden for
    /// part of the measured seconds leaves a gap and no hidden line to tell by: a window missing more than one
    /// second's line is disturbed. Each window counts on its own, so a panel that hid while the terminal drew is seen.
    @Test func aWindowWhoseStatsStopForSecondsIsDisturbed() {
        func line(_ t: Double, window: Int) -> String {
            "{\"t\":\(t),\"window\":\(window),\"frames\":24,\"gpu_ms\":9.6,\"motion\":\"moving\",\"level\":\"full\"}"
        }
        let whole = (1...12).map { line(Double($0) + 0.16, window: 1) }
        let two = whole + (1...12).map { line(Double($0) + 0.16, window: 2) }
        #expect(AppGates.summarize(stats: two.joined(separator: "\n"), from: 3, seconds: 8).why.isEmpty)
        let gap = whole + (1...12).filter { !(6...8).contains($0) }.map { line(Double($0) + 0.16, window: 2) }
        #expect(AppGates.summarize(stats: gap.joined(separator: "\n"), from: 3, seconds: 8).why == [AppGates.statsGap])
    }

    /// The background and the terminal each write their lines: a window that drew no frame in most of its seconds
    /// is disturbed though the other drew every second (`/code-review medium`, 2026-12-18).
    @Test func aWindowThatMostlyDrewNothingIsSeenBesideOneThatDrew() {
        func line(_ t: Double, window: Int, frames: Int) -> String {
            "{\"t\":\(t),\"window\":\(window),\"frames\":\(frames),\"gpu_ms\":1,\"motion\":\"moving\",\"level\":\"full\"}"
        }
        let drawn = (1...12).map { line(Double($0) + 0.16, window: 1, frames: 24) }
        let starved = (1...12).map { line(Double($0) + 0.16, window: 2, frames: 0) }
        #expect(AppGates.summarize(stats: (drawn + starved).joined(separator: "\n"), from: 3, seconds: 8).why == [AppGates.drewNothing])
    }

    /// A second in which some due tick changed and still no frame came is not rest: it stays moving, and a window
    /// of such seconds is one that drew nothing (a starved renderer is never hidden by a resting scene).
    @Test func aSecondThatChangedAndDrewNothingIsStillToldAsStarved() throws {
        var stats = SceneStats(window: 1)
        let lines = (1...12).map { second -> String in
            // Ticks that cover the second, so only the change keeps it from rest.
            for i in 0..<24 {
                stats.looked(at: Double(second) - 0.84 + (Double(i) + 0.5) / 24)
                if i < 20 { stats.rested() } else { stats.changed() }
            }
            return stats.close(at: Double(second) + 0.16, motion: "moving", level: "full")
        }
        for line in lines {
            let json = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            #expect(json["motion"] as? String == "moving", "\(line)")
        }
        #expect(AppGates.summarize(stats: lines.joined(separator: "\n"), from: 3, seconds: 8).why == [AppGates.drewNothing])
    }

    /// A scene that rests by choice most of its window still counts: no reason to throw it out, and a median.
    @Test func aRestingSceneGetsAMedian() {
        func line(_ t: Double, _ frames: Int, _ motion: String) -> String {
            "{\"t\":\(t),\"window\":1,\"frames\":\(frames),\"gpu_ms\":\(Double(frames) * 0.4),\"motion\":\"\(motion)\",\"level\":\"full\"}"
        }
        var lines = (0..<11).map { line(Double($0) + 0.5, 0, "resting") }
        lines[5] = line(5.5, 24, "moving")
        let summary = AppGates.summarize(stats: lines.joined(separator: "\n"), from: 0, seconds: 11)
        #expect(summary.why.isEmpty)
        #expect(summary.gpu != nil)
    }
}
