import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// A glyph theme's moments on the fixture `tiny` (Fixtures/glyphs/tiny), whose `lit` enters by the half-second clip
/// `opens` when the question comes: a moment run on the player and judged on the scene's state, a moment that names
/// what the theme does not have, and the state the app's `state` names.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphMomentsTests {
    static let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    static let theme = try! GlyphBake.theme(folder: tiny, loopTicks: 0...0)

    /// The question at 1 s, and an expectation of `holds` within `within` seconds of it.
    static func asks(_ name: String, within: Double, holds: [String]) -> Moment {
        Moment(
            name: name, at: "2026-12-21T22:00", steps: [Moment.Step(at: 1, do: "signal asking")],
            expect: [Moment.Expectation(after: 0, within: within, holds: holds)])
    }

    @Test func aMomentWhoseQuestionShowsInTimeHolds() throws {
        let findings = try GlyphMoments.run(Self.asks("asks", within: 1, holds: ["shows:lit"]), folder: Self.tiny)
        #expect(findings.isEmpty, "\(findings)")
    }

    @Test func aMomentThatExpectsTheQuestionSoonerThanItsClipEndsFails() throws {
        // `opens` plays half a second before `lit` shows: 0.2 s is too soon.
        let findings = try GlyphMoments.run(Self.asks("too-soon", within: 0.2, holds: ["shows:lit"]), folder: Self.tiny)
        #expect(findings.count == 1, "\(findings)")
        #expect(findings.first?.rule == GlyphMoments.rule)
        #expect(findings.first?.detail.contains("too-soon") == true, "\(findings)")
    }

    @Test func aMomentThatNamesALayerTheThemeDoesNotHaveIsLinted() throws {
        let findings = GlyphMoments.lint(Self.asks("lotus", within: 1, holds: ["shows:lotus"]), theme: Self.theme)
        #expect(findings.contains { $0.detail.contains("lotus") && $0.detail.contains("no layer") }, "\(findings)")
    }

    @Test func aNeverFromASecondLooksOnlyFromThatSecondOn() throws {
        // The question at 1 s and off at 2 s: `lit` shows between, and not after the answer.
        var moment = Self.asks("answered", within: 1, holds: ["shows:lit"])
        moment.steps?.append(Moment.Step(at: 2, do: "signal off"))
        moment.expect = [Moment.Expectation(never: true, from: 2.1, holds: ["shows:lit"])]
        #expect(try GlyphMoments.run(moment, folder: Self.tiny).isEmpty)
        moment.expect = [Moment.Expectation(never: true, holds: ["shows:lit"])]
        #expect(try GlyphMoments.run(moment, folder: Self.tiny).count == 1)
    }

    @Test func aThemesMomentThatDoesNotHoldFailsItsCheck() throws {
        let moments = #"{"moments": [{"name": "too-soon", "at": "2026-12-21T22:00", "steps": [{"at": 1, "do": "signal asking"}], "expect": [{"after": 0, "within": 0.2, "holds": ["shows:lit"]}]}]}"#
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: [
                "tiny.js": try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8),
                "moments.json": moments,
            ])
        let findings = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule])
        #expect(findings.contains { $0.rule == GlyphMoments.rule && $0.severity == .fail && $0.detail.contains("too-soon") }, "\(findings)")
    }

    @Test func aStageIsRefusedWhenTheThemeChangedSinceAppStart() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#, files: ["tiny.js": source])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-apps-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: root) }
        // The app's record as app start writes it for this folder.
        try AppCommands.write(
            AppRecord(
                pid: 0, binary: "/nowhere", checkout: "/nowhere", theme: folder.url.standardizedFileURL.lastPathComponent,
                values: [:], digest: "", started: Date(), sources: try GlyphBake.sourcesDigest(folder: folder.url)),
            to: try AppFolder(name: "pond", root: root))
        #expect(try GlyphStudio.stageRefusal(folder: folder.url, app: "pond", root: root) == nil)

        try Data((source + "\n// an edit\n").utf8).write(to: folder.url.appendingPathComponent("tiny.js"))
        let refusal = try GlyphStudio.stageRefusal(folder: folder.url, app: "pond", root: root)
        #expect(refusal?.contains("changed since app start") == true, "\(String(describing: refusal))")
    }

    /// A glyph stage plays the theme as it is, so an app started on a variant (`--value`) is refused rather than judged
    /// against moments linted on the plain theme.
    @Test func aStageIsRefusedForAnAppStartedWithValues() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#, files: ["tiny.js": source])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-apps-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: root) }
        try AppCommands.write(
            AppRecord(
                pid: 0, binary: "/nowhere", checkout: "/nowhere", theme: folder.url.standardizedFileURL.lastPathComponent,
                values: ["x": "1"], digest: "", started: Date(), sources: try GlyphBake.sourcesDigest(folder: folder.url)),
            to: try AppFolder(name: "pond", root: root))
        let refusal = try GlyphStudio.stageRefusal(folder: folder.url, app: "pond", root: root)
        #expect(refusal?.contains("--value") == true, "\(String(describing: refusal))")
    }

    /// A moment with the station staged in an app started without the satellites is refused and told to start it with
    /// them: the app reads them only at launch, so the play would fail with nothing saying why (three readers,
    /// 2026-12-21). An app started with them plays it, and a moment without the station needs none.
    @Test func aStationMomentIsRefusedInAnAppWithoutTheSatellites() throws {
        let record = AppRecord(pid: 0, binary: "/nowhere", checkout: "/nowhere", theme: "globe", values: [:], digest: "", started: Date())
        var station = Moment(name: "station")
        station.iss = true
        let refusal = GlyphStudio.satelliteRefusal(station, app: "main", record: record)
        #expect(refusal?.contains("--satellites") == true, "\(String(describing: refusal))")
        var with = record
        with.satellites = true
        #expect(GlyphStudio.satelliteRefusal(station, app: "main", record: with) == nil)
        #expect(GlyphStudio.satelliteRefusal(Moment(name: "plain"), app: "main", record: record) == nil)
    }

    @Test func theStateSaysWhatShowsAndWhatPlays() throws {
        let scene = GlyphScene(theme: Self.theme, world: { WorldInputs() })
        let start = Date(timeIntervalSince1970: 1_797_073_200)
        let asking = try SceneSignals.parse("asking", now: start.addingTimeInterval(1))
        func frame(_ tick: Int) -> SceneFrame {
            let seconds = Double(tick) / 24
            return SceneFrame(
                width: 960, height: 600, time: seconds, date: start.addingTimeInterval(seconds), still: false, light: false,
                view: 1, signals: tick >= 24 ? asking : SceneSignals(), textRight: 720)
        }
        // The question at tick 24; `opens` plays its twelve ticks from there.
        for tick in 0...30 { _ = scene.revision(layer: 0, frame: frame(tick)) }
        let state = scene.state(view: 1, frame: frame(30))
        #expect(state.contains("asking"), "\(state)")
        #expect(state.contains("playing:opens"), "\(state)")
        #expect(!state.contains("shows:lit"), "\(state)")
        // The app's `state` names what the last frame kept.
        #expect(scene.state(view: 1) == state)
    }

    /// tiny with a layer `waits` that shows while the question has waited 5 s to the end of its span.
    static func waiting() throws -> ThemeFolder {
        let source = try String(contentsOf: tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
            .replacingOccurrences(
                of: "  return g.doc();",
                with: #"""
                  g.still("waits", (f) => { f.put(0, 19, {mark: "dot", size: 1, ink: white}); }).when("in:waited:5:240");
                  return g.doc();
                """#)
        return try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#, files: ["tiny.js": source])
    }

    @Test func aMomentCanPinANumberAndExpectWhatFollowsIt() throws {
        let folder = try Self.waiting()
        func pins(_ name: String, _ word: String, holds: [String]) -> Moment {
            Moment(
                name: name, at: "2026-12-21T22:00", steps: [Moment.Step(at: 1, do: word)],
                expect: [Moment.Expectation(after: 0, within: 0.5, holds: holds)])
        }
        let held = try GlyphMoments.run(
            pins("pinned", "number waited 30", holds: ["shows:waits", "in:waited:5:45"]), folder: folder.url)
        #expect(held.isEmpty, "\(held)")

        let missed = try GlyphMoments.run(
            pins("too-long", "number waited 30", holds: ["shows:waits", "in:waited:40:45"]), folder: folder.url)
        #expect(missed.count == 1, "\(missed)")
        #expect(missed.first?.detail.contains("in:waited:40:45") == true, "\(missed)")

        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        let lint = GlyphMoments.lint(pins("hungry", "number hunger 3", holds: ["shows:waits"]), theme: theme)
        #expect(lint.contains { $0.detail.contains("hunger") }, "\(lint)")
    }

    @Test func aLandedLineSaysThePinnedNumbersAndTheFiredEvents() throws {
        // A theme written here whose layer follows `worked` and which has the event `owl`; a moment that pins `worked`
        // and fires `owl` at a second.
        let body = """
            g.event("owl", {every: 240});
              g.particles({name: "sparks", count: 20, area: "scene", velocity: [0, 1], spread: 0, life: 2, mark: "dot", ink: white})
                .follows({param: "count", of: "worked", line: [[0, 0], [24, 40]]});
              g.clip("hoot", {seconds: 0.5, every: 4}, (f) => f.put(2, 2, {mark: "dot", ink: white})).on("owl");
            """
        let moments = #"""
            {"moments": [{"name": "pinned", "at": "2026-12-21T22:00", "steps": [
              {"at": 0, "do": "number worked 12"}, {"at": 1, "do": "fire owl"}], "watch": {"from": 0, "to": 2}}]}
            """#
        let folder = try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#,
            files: [
                "t.js": GlyphDensityBakeTests.source(canvas: GlyphToneBakeTests.canvas, body: body), "moments.json": moments,
            ])
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-pinned-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let look = try GlyphStudio.look(
            folder: folder.url, moment: "pinned", tick: 72, region: "window", out: out.appendingPathComponent("look"))
        let landed = try #require(look.text.split(separator: "\n").first.map(String.init))
        #expect(landed.contains("number:worked=12") && landed.contains("fired:owl@1"), "\(look.text)")
        // A number the scene reads but the moment did not set is not said to be pinned.
        #expect(!landed.contains("number:activity="), "\(look.text)")
        // A moment that fires nothing before the tick says nothing of it.
        let early = try GlyphStudio.look(
            folder: folder.url, moment: "pinned", tick: 12, region: "window", out: out.appendingPathComponent("early"))
        #expect(!early.text.contains("fired:"), "\(early.text)")
        let clip = try GlyphStudio.clip(folder: folder.url, moment: "pinned", region: "window", out: out.appendingPathComponent("clip"))
        #expect(clip.text.contains("number:worked=12") && clip.text.contains("fired:owl@1"), "\(clip.text)")
    }

    @Test func aGlyphMomentFiringAnEventTheThemeHasNotIsLinted() throws {
        func fires(_ event: String) -> [Finding] {
            GlyphMoments.lint(
                Moment(name: "f", at: "2026-12-21T22:00", steps: [Moment.Step(at: 1, do: "fire \(event)")]), theme: Self.theme)
        }
        #expect(fires("meteor").isEmpty, "\(fires("meteor"))")
        let lint = fires("owll")
        #expect(lint.count == 1 && lint[0].detail.contains("the theme has no event of that name"), "\(lint)")
    }

    @Test func aGlyphMomentPinningANumberTheThemeDoesNotReadIsLinted() throws {
        // tiny reads no number; a theme with a `in:waited` layer reads `waited`, and only that.
        func pins(_ word: String, in theme: GlyphTheme) -> [Finding] {
            GlyphMoments.lint(
                Moment(name: "p", at: "2026-12-21T22:00", steps: [Moment.Step(at: 1, do: word)]), theme: theme)
        }
        let lint = pins("number worked 3", in: Self.theme)
        #expect(lint.count == 1 && lint[0].detail.contains("nothing in the theme reads it"), "\(lint)")
        let folder = try Self.waiting()
        let waiting = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        #expect(pins("number waited 30", in: waiting).isEmpty)
        #expect(pins("number worked 3", in: waiting).count == 1)
    }

    /// Every new word works in a moment (the spec's Del 6): a failed turn, the limit with its reset ahead or unknown, a
    /// count pinned by name and the event of a step done lint clean against the pond, which reads none of them.
    @Test func aGlyphMomentMaySetEveryNewWord() throws {
        let pond = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Themes/pond")
        let theme = try GlyphBake.theme(folder: pond, loopTicks: 0...0)
        let words = ["signal failed", "limit 45", "limit unknown", "count steps 5", "count sessionsAsking 2", "fire stepDone"]
        let moment = Moment(
            name: "every-new-word", at: "2026-12-21T22:00",
            steps: words.enumerated().map { Moment.Step(at: Double($0.offset), do: $0.element) })
        let lint = GlyphMoments.lint(moment, theme: theme)
        #expect(lint.isEmpty, "\(lint)")
    }

    /// A theme that asks only for a stall reads the number `quiet` through it, so a moment may pin the quiet, and the
    /// stall it brings is seen in the state an expectation reads.
    @Test func aMomentMayPinTheQuietOfAThemeThatAsksOnlyForAStall() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
            .replacingOccurrences(
                of: "  return g.doc();",
                with: #"""
                  g.still("stall", (f) => { f.put(0, 19, {mark: "dot", size: 1, ink: white}); }).when("stalled");
                  return g.doc();
                """#)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#, files: ["tiny.js": source])
        let moment = Moment(
            name: "stalls", at: "2026-12-21T22:00", steps: [Moment.Step(at: 1, do: "number quiet 12")],
            expect: [Moment.Expectation(after: 0, within: 0.5, holds: ["stalled", "shows:stall", "in:quiet:10:60"])])
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...0)
        #expect(GlyphMoments.lint(moment, theme: theme).isEmpty, "\(GlyphMoments.lint(moment, theme: theme))")
        let findings = try GlyphMoments.run(moment, folder: folder.url)
        #expect(findings.isEmpty, "\(findings)")
    }

    /// A glyph stage's shot is the app's picture and the tool's drawn at the same tick, set side by side the way a
    /// scene's shot is: both written, the app's outlined where they differ, the worst region paired, and the ΔE said.
    /// Works on two given rasters, with no app. (Fixture: none; two flat pictures, one with a bright block.)
    @Test func aGlyphStagesShotsAreSetBesideTheToolsAtTheSameTick() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-shots-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = Raster(width: 96, height: 64, fill: SIMD3(20, 30, 50))
        var app = tool
        for y in 20..<40 { for x in 30..<60 { app[x, y] = SIMD3(240, 220, 120) } }
        let moment = Moment(name: "asks")
        let (verdict, pictures) = try Studio.compared(
            app: app, tool: tool, label: "2", moment: moment, tick: 48, head: "shot 2 s: tick 48",
            verdict: Studio.ShotVerdict(asked: 2, folder: "f", nothingNew: false, line: ""), out: folder)
        let names = pictures.map { URL(fileURLWithPath: $0.path).lastPathComponent }
        #expect(names.contains("app-2.png") && names.contains("tool-2.png") && names.contains("outline-2.png"), "\(names)")
        #expect(names.contains("pair-2-1.png"), "\(names)")
        #expect(pictures.allSatisfy { $0.ticks == [48] }, "both pictures stand at the one tick")
        #expect(verdict.within == false)
        #expect((verdict.meanDeltaE ?? 0) > 0 && (verdict.worstTileDeltaE ?? 0) > 0, "\(verdict)")
        #expect(verdict.line.hasPrefix("shot 2 s: tick 48: ") && verdict.line.contains("ΔE"), Comment(rawValue: verdict.line))

        let same = try Studio.compared(
            app: tool, tool: tool, label: "3", moment: moment, tick: 72, head: "shot 3 s: tick 72",
            verdict: Studio.ShotVerdict(asked: 3, folder: "f", nothingNew: false, line: ""), out: folder)
        #expect(same.0.within == true && same.0.regions == 0, "\(same.0.line)")
        #expect(same.0.line.contains("no pixel differs"), Comment(rawValue: same.0.line))
    }

    // MARK: An agent's moment

    /// An agent's moment of a prompt, a tool for ten seconds and a Stop, on the wall clock (no day of its own).
    static let agentMoment = Moment(
        name: "works-then-stops",
        agent: [
            .init(at: 0.5, hook: "UserPromptSubmit"), .init(at: 1, hook: "PreToolUse", tool: "Bash"),
            .init(at: 11, hook: "PostToolUse", tool: "Bash"), .init(at: 12, hook: "Stop"),
        ])

    /// tiny with a moments file holding the agent's moment and a plain question.
    static func withAnAgentsMoment() throws -> ThemeFolder {
        let moments = #"""
            {"moments": [
              {"name": "asks", "at": "2026-12-21T22:00", "steps": [{"at": 1, "do": "signal asking"}],
               "expect": [{"after": 0, "within": 1, "holds": ["shows:lit"]}]},
              {"name": "works-then-stops", "hours": "00-24", "agent": [
                {"at": 0.5, "hook": "UserPromptSubmit"}, {"at": 1, "hook": "PreToolUse", "tool": "Bash"},
                {"at": 11, "hook": "PostToolUse", "tool": "Bash"}, {"at": 12, "hook": "Stop"}]}
            ]}
            """#
        return try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: [
                "tiny.js": try String(contentsOf: tiny.appendingPathComponent("tiny.js"), encoding: .utf8),
                "moments.json": moments,
            ])
    }

    /// The pond takes an agent's moment as format 1 does: its steps and hours are checked, and nothing asks it for a
    /// day of its own, since it plays on the wall clock.
    @Test func anAgentsMomentInAGlyphThemeLintsClean() throws {
        let pond = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Themes/pond")
        let theme = try GlyphBake.theme(folder: pond, loopTicks: 0...0)
        var moment = Self.agentMoment
        moment.hours = "08-22"
        let lint = GlyphMoments.lint(moment, theme: theme)
        #expect(lint.isEmpty, "\(lint)")
        // As for format 1: a day pinned or a step out of order is still said.
        moment.at = "2026-12-21T22:00"
        moment.agent?[3].at = 0.2
        let wrong = GlyphMoments.lint(moment, theme: theme).map(\.detail)
        #expect(wrong.contains { $0.contains("wall clock") } && wrong.contains { $0.contains("step 3") }, "\(wrong)")
    }

    /// The tool's run has no agent, so a moment of one asked for by name in look, clip, what or a job is refused with
    /// a line that sends it to stage; check passes over it, as format 1's does.
    @Test func anAgentsMomentIsNotRunInTheTool() throws {
        let folder = try Self.withAnAgentsMoment()
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-agent-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let named = "works-then-stops"
        let refusals: [StudioError?] = [
            #expect(throws: StudioError.self) {
                try GlyphStudio.look(folder: folder.url, moment: named, out: out.appendingPathComponent("look"))
            },
            #expect(throws: StudioError.self) {
                try GlyphStudio.clip(folder: folder.url, moment: named, from: 0, to: 1, out: out.appendingPathComponent("clip"))
            },
            #expect(throws: StudioError.self) {
                try GlyphStudio.what(folder: folder.url, moment: named, at: (10, 10))
            },
            #expect(throws: StudioError.self) {
                try GlyphJobs.run(
                    folder: folder.url, jobs: [GlyphJob(name: "a", moment: .named(named), draw: .still(ticks: [24]))],
                    moments: nil, values: [:], out: out.appendingPathComponent("jobs"))
            },
        ]
        for refusal in refusals {
            #expect(refusal?.message.contains("cozydev-theme stage") == true, "\(String(describing: refusal?.message))")
        }
        let findings = try GlyphCheck.run(folder: folder.url, only: [GlyphMoments.rule])
        #expect(!findings.contains { $0.rule == GlyphMoments.rule || $0.severity == .fail }, "\(findings)")
    }

    /// A moment's lapse is taken by its run: from 01:00 in Stockholm (midnight at Greenwich) at 4 320, the sun's
    /// longitude stands half a turn on at second 10. A lapse given to the run stands over the moment's.
    @Test func aMomentsLapseIsTaken() throws {
        let moment = Moment(name: "day", at: "2026-12-21T01:00", lapse: 4320)
        func longitudes(_ run: GlyphMomentRun) throws -> (Double, Double) {
            try run.advance(to: 10)
            let first = try #require(run.samples.first), last = try #require(run.samples.last)
            #expect(last.seconds == 10)
            return (
                try GlyphShotTests.number("sunLongitude", in: first.state),
                try GlyphShotTests.number("sunLongitude", in: last.state))
        }
        let lapsed = try longitudes(try GlyphMomentRun(moment: moment, theme: Self.theme, forms: [.strip]))
        #expect(abs(GlyphShotTests.apart(lapsed.0, lapsed.1) - 180) < 0.5, "\(lapsed)")
        let given = try longitudes(try GlyphMomentRun(moment: moment, theme: Self.theme, forms: [.strip], lapse: 1))
        #expect(GlyphShotTests.apart(given.0, given.1) < 0.1, "\(given)")
    }

    /// A moment that sees the satellites has the station where the world puts it: its subpoint is the one a shot with
    /// --iss gives at the same moment. A moment without them has no station. The day is the studio's elements' own
    /// (`ShotOptions.issElements`, 2026-10-24), which `ISSOrbit` takes for three days either side.
    @Test func aMomentWithTheStationSeesItWhereTheWorldPutsIt() throws {
        var moment = Moment(name: "station", at: "2026-10-24T13:00", iss: true)
        func state(_ moment: Moment) throws -> [String] {
            let run = try GlyphMomentRun(moment: moment, theme: Self.theme, forms: [.strip])
            try run.advance(to: 0)
            return try #require(run.samples.last).state
        }
        var options = try ShotOptions.parse(["--iss", "--at", "2026-10-24T13:00", "--size", "200x200"])
        options.seconds = 0
        let shot = try GlyphShotRun(theme: Self.theme, options: options, signalsAt: 0)
        let frame = shot.frame(0)
        _ = shot.scene.revision(layer: 0, frame: frame)
        let world = shot.scene.state(view: GlyphShotRun.view, frame: frame)
        let seen = try state(moment)
        for name in ["issLatitude", "issLongitude"] {
            let put = try GlyphShotTests.number(name, in: world)
            #expect(put != 0, "\(name) in the shot: \(put)")
            #expect(abs(try GlyphShotTests.number(name, in: seen) - put) < 0.001, "\(name): \(seen)")
        }
        moment.iss = nil
        let unseen = try state(moment)
        for name in ["issLatitude", "issLongitude"] {
            #expect(try GlyphShotTests.number(name, in: unseen) == 0, "\(name): \(unseen)")
        }
    }

    /// A lapse is said in the line look and clip write, whether the moment's own or one given over it, so a picture of
    /// a lapsed day is never read as a still one; on the fixture `tiny`.
    @Test func lookAndClipSayTheLapse() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-lapse-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("moments.json")
        try Data(#"{"moments": [{"name": "day", "at": "2026-12-21T17:30", "lapse": 4320, "watch": {"from": 0, "to": 1}}]}"#.utf8)
            .write(to: file)
        let look = try GlyphStudio.look(
            folder: Self.tiny, moment: "day", moments: file, tick: 12, out: folder.appendingPathComponent("look"))
        #expect(look.text.contains("lapse 4320"), "\(look.text)")
        let clip = try GlyphStudio.clip(
            folder: Self.tiny, moment: "day", moments: file, out: folder.appendingPathComponent("clip"))
        #expect(clip.text.contains("lapse 4320"), "\(clip.text)")
        // The MCP reads the JSON alone, so the lapse is said there too (Codex, 2026-12-21).
        #expect(clip.json.contains("lapse 4320"), "\(clip.json)")
        let given = try GlyphStudio.look(
            folder: Self.tiny, moment: "day", moments: file, tick: 12, lapse: 43200,
            out: folder.appendingPathComponent("given"))
        #expect(given.text.contains("lapse 43200"), "\(given.text)")
    }

    @Test func anAgentsMomentIsStagedOnlyWithAnApp() throws {
        let app = GlyphApp()
        let error = #expect(throws: StageError.self) {
            try GlyphMoments.play(Self.agentMoment, transport: app, options: StageOptions.touched)
        }
        #expect(error?.message == "an agent's moment needs an app started with app start", "\(String(describing: error))")
        #expect(app.sent.isEmpty, "\(app.sent)")
    }

    /// The play is written into the app's folder once the scene has restarted, with the moment's steps, and the record
    /// names the second the player ran each at. The player's part is played here by the transport's waits.
    @Test func anAgentsMomentWritesItsPlayForThePlayer() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-stage-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try AppFolder(name: "main", root: root)
        let app = GlyphApp()
        let playFile = folder.url.appendingPathComponent(Player.playFile)
        var beforeRestart = false
        app.onWord = { word in if word == "restart" { beforeRestart = FileManager.default.fileExists(atPath: playFile.path) } }
        var taken: Play?
        var run = Set<Int>()
        app.afterWait = { app in
            if taken == nil, let play = try? Player.take(folder: folder.url)?.get() { taken = play }
            guard let play = taken else { return }
            for (index, step) in play.steps.enumerated() where step.at <= app.seconds && !run.contains(index) {
                Player.played(index: index, at: step.at, session: play.session, folder: folder.url)
                run.insert(index)
            }
        }
        var options = StageOptions.touched
        options.app = folder
        let record = try GlyphMoments.play(Self.agentMoment, transport: app, options: options)
        #expect(!beforeRestart)
        let play = try #require(taken)
        #expect(play.steps == Self.agentMoment.agent)
        #expect(record.agentSent == [0.5, 1, 11, 12], "\(record.agentSent)")
    }
}

/// A glyph app in a script: one window of 960 × 600 whose glyph state is empty, the scene's seconds moving with each
/// wait and starting again at `restart`.
final class GlyphApp: StageTransport {
    var seconds = 0.0
    var sent: [String] = []
    var afterWait: ((GlyphApp) -> Void)?
    var onWord: ((String) -> Void)?

    func wait(_ s: Double) {
        seconds += s
        afterWait?(self)
    }

    func send(_ line: String) throws -> String {
        if line == "state" {
            let state = AppState(
                seconds: seconds, day: Date(timeIntervalSince1970: 1_797_073_200), level: "1pt", guards: "1pt",
                caption: nil, doc: "pond", reloads: 0,
                windows: [
                    AppState.WindowState(
                        number: 1, width: 960, height: 600, textRight: 720, motion: "moving", scene: nil, glyphs: [])
                ], digest: nil, saving: nil)
            return "ok " + (try state.line())
        }
        onWord?(line)
        sent.append(line)
        if line == "restart" { seconds = 0 }
        return "ok"
    }
}
