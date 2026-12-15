import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// A glyph theme's moments on the fixture `tiny` (Fixtures/glyphs/tiny), whose `lit` enters by the half-second clip
/// `opens` when the question comes: a moment run on the player and judged on the scene's state, a moment that names
/// what the theme does not have, and the state the app's `state` names.
@Suite struct GlyphMomentsTests {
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
}
