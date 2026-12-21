import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// `events` for a glyph theme: the list and the scene read the same hash.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphEventsTests {
    /// A theme written here with the event `owl` every 40 s and a clip `hoot` that plays on it.
    static func owlFolder() throws -> ThemeFolder {
        try GlyphToneBakeTests.folder("""
            g.event("owl", {every: 40});
              g.clip("hoot", {seconds: 0.5, every: 4}, (f) => f.put(2, 2, {mark: "dot", ink: white})).on("owl");
            """)
    }

    /// An edit of the bench (`GlyphFormCheckTests.bench(_:)`): the event `gust` every 600 s and a clip that plays on
    /// it, both in the screen form alone.
    static let aScreenEvent = (
        "  // One small disc once round",
        """
          if (g.form === "screen") {
            g.event("gust", {every: 600});
            g.clip("gust-crosses", {seconds: 1, every: 2}, (f) => f.put(0, 0, {mark: "dot", ink: stone})).on("gust");
          }
          // One small disc once round
        """)

    /// An event only the screen form declares is listed when that form is named, and not as the strip's.
    @Test func anEventOfTheScreenFormAloneIsListedWhenTheFormIsNamed() throws {
        let folder = try GlyphFormCheckTests.bench([Self.aScreenEvent])   // g.event("gust", {every: 600}) and a clip on it, in the screen form
        #expect(try GlyphStudio.events(folder: folder.url, hours: 1, form: .screen).text.contains("gust"))
        #expect(try GlyphStudio.events(folder: folder.url, hours: 1).text.contains("no timed events"))
    }

    /// Fixture: a theme written here with the event `owl`. The scene second `events` lists for the owl is the first tick
    /// at which a scene run from that `--at` has the owl's clip playing, a tick after it at the latest.
    @Test func aGlyphThemesTimedEventIsListedWhenTheEngineFiresIt() throws {
        let folder = try Self.owlFolder()
        let renderer = try SceneRenderer.make()
        var options = ShotOptions()
        options.seconds = 0
        let listed = try GlyphStudio.events(folder: folder.url, at: nil, hours: 0.1)
        struct Report: Decodable {
            struct Line: Decodable { var second: Double, tick: Int }
            struct Event: Decodable { var name: String, comes: [Line] }
            var events: [Event]
        }
        let report = try JSONDecoder().decode(Report.self, from: Data(listed.json.utf8))
        let owl = try #require(report.events.first { $0.name == "owl" })
        let first = try #require(owl.comes.first)
        let theme = try GlyphBake.theme(folder: folder.url, loopTicks: 0...(first.tick + 48))
        let run = try GlyphShotRun(theme: theme, options: options, signalsAt: 0)
        try run.scene.prepare(renderer)
        var seen: Int?
        for tick in 0...(first.tick + 48) where seen == nil {
            _ = run.scene.revision(layer: 0, frame: run.frame(tick))
            if run.scene.playing(view: GlyphShotRun.view).contains("hoot") { seen = tick }
        }
        let tick = try #require(seen, "the owl never showed in the run")
        #expect(tick >= first.tick && tick <= first.tick + 1, "listed at tick \(first.tick), the scene showed it at \(tick)")
    }

    /// The engine's events include the meteors seen from above: a clip may play on `meteorBelow`, and the baked theme
    /// keeps it as the event the clip plays on.
    @Test func eventsListsMeteorBelow() throws {
        let folder = try GlyphToneBakeTests.folder("""
              g.clip("streak", {seconds: 0.5, every: 4}, (f) => f.put(2, 2, {mark: "dot", ink: white})).on("meteorBelow");
            """)
        do {
            let theme = try GlyphBake.theme(folder: folder.url)
            #expect(try GlyphToneBakeTests.layer("streak", in: theme).on == "meteorBelow")
        } catch {
            Issue.record("refused: \(Bake.messages(for: error, budget: .glyphs).joined(separator: "\n"))")
        }
    }

    /// Fixture: the same theme. A span too short to hold the owl says so by its name, and no hours are refused.
    @Test func aSpanThatHoldsNoSlotSaysSoAndNoHoursIsRefused() throws {
        let folder = try Self.owlFolder()
        let tight = try GlyphStudio.events(folder: folder.url, at: nil, hours: 0.0001)
        #expect(tight.text.contains("owl: none"), "\(tight.text)")
        #expect(throws: StudioError.self) { try GlyphStudio.events(folder: folder.url, at: nil, hours: 0) }
    }
}
