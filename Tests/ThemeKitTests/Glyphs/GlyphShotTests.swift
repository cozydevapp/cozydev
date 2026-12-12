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

    @Test func aFreeLayersRegionIsTheBoxOfItsMarks() throws {
        // On tiny's 60 pt canvas at the right edge of a 960 pt window: a dot of 2 pt at (10, 20) pt and a square of
        // 4 pt at (30, 6) pt, so the box reaches from (909, 4) to (932, 21) pt.
        var data = Data()
        for mark in [
            GlyphFreeMark(fromRight: 50, y: 20, size: 2, mark: .dot, angle: 0, ink: 1, alpha: 1, add: false, weight: 3),
            GlyphFreeMark(fromRight: 30, y: 6, size: 4, mark: .square, angle: 0, ink: 1, alpha: 1, add: false, weight: 3),
        ] { mark.append(to: &data) }
        var theme = Self.whole
        theme.stack.append(.layer(GlyphLayer(
            name: "motes", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 2)], cells: data,
            free: true)))
        let rect = try GlyphShot.rect("layer:motes", theme: theme, options: Self.options(seconds: 0), tick: 0, scale: 2)
        #expect(rect == PixelRect(x: 1818, y: 8, w: 46, h: 34))

        // The square turned an eighth of a turn reaches half its diagonal, 2√2 pt, from its centre (930, 6) pt.
        var turned = Data()
        GlyphFreeMark(fromRight: 30, y: 6, size: 4, mark: .square, angle: .pi / 4, ink: 1, alpha: 1, add: false, weight: 3)
            .append(to: &turned)
        theme.stack[theme.stack.count - 1] = .layer(GlyphLayer(
            name: "motes", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: turned,
            free: true))
        let box = try GlyphShot.rect("layer:motes", theme: theme, options: Self.options(seconds: 0), tick: 0, scale: 2)
        let reach = 2 * 2.0.squareRoot()
        #expect(box == PixelRect(
            x: Int(((930 - reach) * 2).rounded()), y: Int(((6 - reach) * 2).rounded()), w: Int((4 * reach).rounded()),
            h: Int((4 * reach).rounded())))
    }

    static let dense = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/dense")

    @Test func aShotOfALargerWindowShowsTheThemeAtItsScale() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-look-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let larger = try GlyphStudio.look(
            folder: Self.dense, options: try ShotOptions.parse(["--size", "1440x900", "--time", "0"]), out: out)
        #expect(larger.text.contains("scale 1.5, density 1.5"), "\(larger.text)")
        // The core, 360 × 900 pt at the right edge, two pixels a point.
        let zoom = larger.pictures.first { $0.kind == "zoom" }
        #expect(zoom?.rect == PixelRect(x: 2 * (1440 - 360), y: 0, w: 2 * 360, h: 2 * 900), "\(String(describing: zoom?.rect))")

        let full = try GlyphStudio.look(
            folder: Self.dense, options: try ShotOptions.parse(["--size", "full", "--time", "0"]), out: out)
        #expect(full.text.contains("scale 1.5, density 1.5"), "\(full.text)")
        #expect(full.text.contains("the text to 1000 pt"), "\(full.text)")
    }

    @Test func theStudiosTextEdgeIsTheAppsInEveryWindow() throws {
        // The app's edges, read through its remote at the stop of step 3a with the default font: 120 columns end at
        // 1 000 pt and 80 at 680 (the studio had said 1 010 for the first).
        for (w, h, app) in [(960, 600, 720.0), (1200, 900, 840), (960, 900, 680), (2560, 1440, 1000), (1512, 982, 1000),
                            (2000, 600, 1000), (1000, 600, 760)] {
            let size = ["\(w)x\(h)"]
            #expect(try GlyphMoments.window(Moment(name: "m", sizes: size)).textRight == app, "\(w) × \(h)")
            #expect(try GlyphMoments.window(Moment(name: "m", sizes: size, textRight: .at(500))).textRight == 500)
            #expect(try GlyphMoments.window(Moment(name: "m", sizes: size, textRight: Moment.TextRight.none)).textRight == nil)
        }
        // A scene of the old kind: 720 at 960 × 600, 1010 at full, none in a window of another size.
        #expect(StudioRun.textRight(width: 960, height: 600, given: nil) == 720)
        #expect(StudioRun.textRight(width: 1512, height: 982, given: nil) == 1010)
        #expect(StudioRun.textRight(width: 1200, height: 900, given: nil) == nil)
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
