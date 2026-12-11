import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// The studio's picture of a glyph theme: the fixture `tiny` (Fixtures/glyphs/tiny) shot as the app would draw it on
/// the same tick, with the question arriving partway through, and a command that has no way for a glyph theme yet.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphShotTests {
    static let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    /// The whole bake, every loop frame drawn, as a file that ships holds it.
    static let whole = try! GlyphBake.theme(folder: tiny)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    static func options(seconds: Double, signals: String = "") -> ShotOptions {
        var options = ShotOptions()
        options.seconds = seconds
        options.textRight = 720
        options.signals = signals
        return options
    }

    @Test func aShotIsWhatTheAppWouldDrawOnThatTick() throws {
        let options = Self.options(seconds: 3)
        let shot = try GlyphShot.render(folder: Self.tiny, options: options, renderer: renderer)

        // The app: a scene of the whole bake, asked once a tick from tick 0 as its view's link asks it, then drawn.
        var inputs = WorldInputs()
        inputs.place = options.place
        let world = inputs
        let scene = GlyphScene(theme: Self.whole, world: { world })
        func frame(_ tick: Int) -> SceneFrame {
            SceneFrame(
                width: options.width, height: options.height, time: Double(tick) / 24,
                date: options.at.addingTimeInterval(Double(tick) / 24 - options.seconds), still: false, light: false,
                view: 1, textRight: options.textRight)
        }
        try scene.prepare(renderer)
        for tick in 0...72 { _ = scene.revision(layer: 0, frame: frame(tick)) }
        let app = try OffscreenRender.render(glyphs: scene, frame: frame(72), scale: 2, renderer: renderer)

        #expect(shot.width == app.width && shot.height == app.height)
        // Not two empty frames: the pad and the fish are drawn on ink 0.
        #expect(Set(stride(from: 0, to: app.pixels.count, by: 4).map { app.pixels[$0] }).count > 1)
        #expect(shot == app)
    }

    @Test func aShotTakenWhileTheQuestionsClipPlaysShowsTheClip() throws {
        let theme = try GlyphBake.theme(folder: Self.tiny, loopTicks: 30...30)
        let asked = try GlyphShot.shot(
            theme: theme, options: Self.options(seconds: 1.25, signals: "asking"), signalsAt: 1, renderer: renderer)
        #expect(asked.scene.playing(view: asked.view).contains("opens"))
        let quiet = try GlyphShot.render(folder: Self.tiny, options: Self.options(seconds: 1.25), renderer: renderer)
        #expect(asked.image != quiet)
    }

    @Test func aCommandWithNoGlyphWaySaysSoAndChangesNothing() throws {
        let names = ["manifest.json", "tiny.js"]
        let folder = try ThemeFolder(
            manifest: try String(contentsOf: Self.tiny.appendingPathComponent("manifest.json"), encoding: .utf8),
            files: ["tiny.js": try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)])
        let run = try runTool(["measure", folder.url.path, "--moment", "asks"])
        #expect(run.status == 2, "\(run.stderr)")
        #expect(run.stderr.contains("measure: not for a glyph theme yet"), "\(run.stderr)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).sorted() == names)
    }
}
