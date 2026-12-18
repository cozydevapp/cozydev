import AppKit
import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A theme of two forms in the app: each view is shown the form it is for, a terminal window and the panel the strip
/// and every other surface the screen, side by side in the same tick. The first form asked for is made at once; a
/// further one is made off the thread that draws while its view goes on with the scene held, and is let go only when
/// no open view shows it. A theme of the strip alone is launched as the one scene it always was. On the main thread,
/// as the app draws.
@MainActor @Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphFormScenesTests {
    // MARK: Themes

    nonisolated static let focus = GlyphFocus(x: 0.5, y: 0.45)

    /// A strip of 20 × 20 cells and a screen of 60 × 40, of the same theme, each with a mark of its own, the question
    /// and the alarm.
    nonisolated static let strip = GlyphSceneTests.theme(stack: stack(mark: (19, 0)))
    nonisolated static let screen = GlyphSceneTests.theme(
        canvas: GlyphCanvas(columns: 60, rows: 40, anchor: .bottom, form: .screen, focus: focus),
        stack: stack(mark: (30, 18)))

    nonisolated static func stack(mark: (Int, Int)) -> [GlyphEntry] {
        [
            GlyphSceneTests.still("mark", [GlyphSceneTests.dot(mark.0, mark.1, ink: 1)]),
            GlyphSceneTests.still("q", [GlyphSceneTests.dot(mark.0, mark.1 + 1, ink: 2)], when: ["asking"]),
            GlyphSceneTests.still("alarm", [GlyphSceneTests.dot(mark.0 - 2, mark.1, ink: 2)], when: ["urgent"]),
        ]
    }

    /// A maker of the hand-made forms that counts what it makes, says on which thread, throws for the forms told to,
    /// and waits for the test before it makes a form held back.
    final class Maker: @unchecked Sendable {
        private let lock = NSLock()
        private var _made: [GlyphForm] = []
        private var _onMain: [GlyphForm: Bool] = [:]
        private var _done: Set<GlyphForm> = []
        let fails: Set<GlyphForm>
        let held: GlyphForm?
        let gate = DispatchSemaphore(value: 0)

        init(fails: Set<GlyphForm> = [], held: GlyphForm? = nil) {
            self.fails = fails
            self.held = held
        }

        var made: [GlyphForm] { lock.withLock { _made } }
        func onMain(_ form: GlyphForm) -> Bool? { lock.withLock { _onMain[form] } }
        func done(_ form: GlyphForm) -> Bool { lock.withLock { _done.contains(form) } }

        func make(_ form: GlyphForm) throws -> GlyphScene {
            lock.withLock {
                _made.append(form)
                _onMain[form] = Thread.isMainThread
            }
            if form == held { gate.wait() }
            defer { lock.withLock { _ = _done.insert(form) } }
            if fails.contains(form) { throw GlyphFileError("the \(form.rawValue) form is broken") }
            return GlyphScene(theme: form == .strip ? strip : screen, world: { WorldInputs() })
        }
    }

    /// Lines logged, from any thread.
    final class Lines: @unchecked Sendable {
        private let lock = NSLock()
        private var _all: [String] = []
        var all: [String] { lock.withLock { _all } }
        func log(_ line: String) { lock.withLock { _all.append(line) } }
    }

    static func scenes(_ forms: [GlyphForm] = [.strip, .screen], maker: Maker, lines: Lines = Lines()) -> GlyphFormScenes {
        GlyphFormScenes(forms: forms, maker: { try maker.make($0) }, log: { lines.log($0) })
    }

    /// A frame of `view`, a terminal window's or the panel's with `inStrip`, every other surface's without.
    static func frame(view: Int, inStrip: Bool, width: Int = 960, height: Int = 600, tick: Int = 0) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: Double(tick) / 24, date: GlyphSceneTests.noon, still: false,
            light: false, view: view, textRight: inStrip ? Double(width) * 0.75 : nil, inStrip: inStrip)
    }

    /// The frame asked of the content, as a view asks it before it draws.
    @discardableResult
    static func ask(_ scenes: GlyphFormScenes, _ frame: SceneFrame) -> Int? {
        scenes.revision(layer: 0, frame: frame)
    }

    /// The frame drawn, as the view draws it, into a target `scale` pixels a point.
    static func draw(_ scenes: GlyphFormScenes, _ frame: SceneFrame, renderer: SceneRenderer) throws {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: frame.width * 2, height: frame.height * 2, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let buffer = scenes.encodeFrame(queue: renderer.queue, frame: frame, target: target, timing: nil)
        buffer.commit()
        buffer.waitUntilCompleted()
    }

    /// A temporary file of `data`.
    static func file(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("forms-\(UUID().uuidString).scene.bin")
        try data.write(to: url)
        return url
    }

    /// The launch of `file` under the developer's switch.
    static func launch(_ file: URL) -> SceneFile.Launch {
        SceneFile.launch(
            environment: ["COZYDEV_THEME": file.path, "COZYDEV_DEV": "1"], resources: nil,
            catalog: ThemeCatalog(folder: nil), chosen: nil, own: nil, preview: nil, waitsForDoc: false,
            make: { DocScene(doc: $0, world: { WorldInputs() }) },
            makeGlyphs: { theme, denser in GlyphScene(theme: theme, world: { WorldInputs() }, denser: denser) },
            log: { _ in })
    }

    // MARK: Tests

    @Test func aTerminalWindowAndABackgroundAreShownTheirOwnFormsAtOnce() throws {
        let renderer = try SceneRenderer.make()
        let maker = Maker()
        let scenes = Self.scenes(maker: maker)
        try scenes.prepare(renderer)
        let terminal = Self.frame(view: 1, inStrip: true), background = Self.frame(view: 2, inStrip: false)
        Self.ask(scenes, terminal)
        Self.ask(scenes, background)
        scenes.settle()
        // The same tick, once the screen's scene has landed.
        Self.ask(scenes, terminal)
        Self.ask(scenes, background)
        try Self.draw(scenes, terminal, renderer: renderer)
        try Self.draw(scenes, background, renderer: renderer)
        #expect(scenes.form(for: terminal) == .strip)
        #expect(scenes.form(for: background) == .screen)
        let one = try #require(scenes.scene(view: 1)), two = try #require(scenes.scene(view: 2))
        #expect(one.theme.canvas.form == .strip)
        #expect(two.theme.canvas.form == .screen)
        #expect(one.stats(view: 1) != nil, "the strip's scene drew the terminal's frame")
        #expect(two.stats(view: 2) != nil, "the screen's scene drew the background's frame")
        #expect(maker.made == [.strip, .screen])
    }

    @Test func aThemeWithOnlyAScreenFormShowsItEverywhere() throws {
        let url = try Self.file(try GlyphFile.write(forms: [.screen: (Self.screen, [])]))
        defer { try? FileManager.default.removeItem(at: url) }
        let scenes = try #require(Self.launch(url).content as? GlyphFormScenes)
        #expect(scenes.forms == [.screen])
        for (view, inStrip) in [(1, true), (2, false), (3, true)] {
            let frame = Self.frame(view: view, inStrip: inStrip)
            Self.ask(scenes, frame)
            #expect(scenes.form(for: frame) == .screen)
            #expect(scenes.scene(view: view)?.theme.canvas.form == .screen)
        }
    }

    @Test func aThemeWithOnlyAStripIsOneSceneAsBefore() throws {
        let url = try Self.file(try GlyphFile.write(forms: [.strip: (Self.strip, [])]))
        defer { try? FileManager.default.removeItem(at: url) }
        let content = Self.launch(url).content
        #expect(content is GlyphScene)
        #expect(!(content is GlyphFormScenes))
    }

    @Test func thePanelIsShownTheStrip() throws {
        let maker = Maker()
        let scenes = Self.scenes(maker: maker)
        // A panel: no text, and in the strip.
        let panel = SceneFrame(
            width: 320, height: 876, time: 0, date: GlyphSceneTests.noon, still: false, light: false, view: 1,
            textRight: nil, inStrip: true)
        Self.ask(scenes, panel)
        #expect(scenes.form(for: panel) == .strip)
        #expect(scenes.scene(view: 1)?.theme.canvas.form == .strip)
        #expect(maker.made == [.strip])
    }

    @Test func aFormIsLetGoWhenItsLastViewClosesAndNotWhileItRests() throws {
        let maker = Maker()
        let scenes = Self.scenes(maker: maker)
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        scenes.settle()
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        weak let screen = scenes.scene(view: 2)
        #expect(screen?.theme.canvas.form == .screen)
        // The background rests under a covering window: only the terminal draws.
        for tick in 1...1000 { Self.ask(scenes, Self.frame(view: 1, inStrip: true, tick: tick)) }
        #expect(screen != nil, "a background that rests keeps its form")
        scenes.viewClosed(2)
        #expect(screen == nil, "the screen's scene goes with its last view")
        #expect(scenes.scene(view: 1)?.theme.canvas.form == .strip)
        // A new background makes it again.
        Self.ask(scenes, Self.frame(view: 3, inStrip: false))
        scenes.settle()
        Self.ask(scenes, Self.frame(view: 3, inStrip: false))
        #expect(scenes.scene(view: 3)?.theme.canvas.form == .screen)
        #expect(maker.made == [.strip, .screen, .screen])
    }

    @Test func aSecondFormIsMadeOffTheDrawingThread() throws {
        let maker = Maker(held: .screen)
        let scenes = Self.scenes(maker: maker)
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        #expect(maker.onMain(.strip) == true, "the first form is made at once, on the thread that draws")
        let strip = scenes.scene(view: 1)
        #expect(strip != nil)
        // The background's frame returns while the screen's maker still waits.
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        #expect(!maker.done(.screen))
        #expect(scenes.scene(view: 2) === strip, "the frame is drawn with the scene held")
        maker.gate.signal()
        scenes.settle()
        #expect(maker.onMain(.screen) == false)
        Self.ask(scenes, Self.frame(view: 2, inStrip: false, tick: 1))
        #expect(scenes.scene(view: 2)?.theme.canvas.form == .screen)
    }

    @Test func aSceneMadeLaterStillAsksItsWindowsToDrawAgain() throws {
        let scenes = Self.scenes(maker: Maker())
        var redraws = 0
        scenes.whenChanged { redraws += 1 }
        let tune = SceneTune(shadow: [.dusk: 0.25])
        scenes.tuned(tune)
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        scenes.settle()
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        let screen = try #require(scenes.scene(view: 2))
        #expect(screen.theme.canvas.form == .screen)
        #expect(screen.tune == tune)
        let before = redraws
        screen.densities.onLanded?()
        #expect(redraws == before + 1, "the screen's scene asks the windows to draw again")
    }

    @Test func aBackgroundsCapturedFrameIsOfItsScreenForm() throws {
        let engine = try SceneEngine(
            renderer: try SceneRenderer.make(), content: Self.scenes(maker: Maker()), system: SystemMotionState())
        let background = engine.makeView()
        background.kind = .background
        #expect(background.frameDrawnAgain(seconds: 0, date: GlyphSceneTests.noon).inStrip == false)
        let terminal = engine.makeView()
        #expect(terminal.textRight == nil, "a terminal's view before its first layout")
        #expect(terminal.frameDrawnAgain(seconds: 0, date: GlyphSceneTests.noon).inStrip == true)
        let panel = engine.makeView()
        panel.kind = .panel
        #expect(panel.frameDrawnAgain(seconds: 0, date: GlyphSceneTests.noon).inStrip == true)
        let window = engine.makeView()
        window.kind = .window
        #expect(window.frameDrawnAgain(seconds: 0, date: GlyphSceneTests.noon).inStrip == false)
    }

    @Test func aWindowDraggedFromNarrowToWideKeepsItsForm() throws {
        let maker = Maker()
        let scenes = Self.scenes(maker: maker)
        for (tick, width) in [700, 960, 2400].enumerated() {
            let frame = Self.frame(view: 1, inStrip: true, width: width, tick: tick)
            Self.ask(scenes, frame)
            #expect(scenes.form(for: frame) == .strip)
            #expect(scenes.scene(view: 1)?.theme.canvas.form == .strip)
        }
        #expect(maker.made == [.strip])
    }

    @Test func aFormThatCannotBeReadLeavesTheViewOnTheOther() throws {
        let maker = Maker(fails: [.screen])
        let lines = Lines()
        let scenes = Self.scenes(maker: maker, lines: lines)
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        scenes.settle()
        for tick in 1...3 { Self.ask(scenes, Self.frame(view: 2, inStrip: false, tick: tick)) }
        #expect(scenes.scene(view: 2)?.theme.canvas.form == .strip)
        #expect(lines.all.count == 1)
        #expect(lines.all.first?.contains("screen") == true)
        #expect(maker.made == [.strip, .screen], "a form that could not be read is not read again")
    }

    @Test func aBackgroundAloneIsShownItsScreenFromItsFirstFrameThoughTheRimCameFirst() throws {
        let maker = Maker()
        let scenes = Self.scenes(maker: maker)
        // The engine asks the rim when its follower is set, before any view draws.
        _ = scenes.textRim(at: GlyphSceneTests.noon)
        Self.ask(scenes, Self.frame(view: 1, inStrip: false))
        #expect(scenes.scene(view: 1)?.theme.canvas.form == .screen, "the background's first frame is its own form")
        #expect(maker.onMain(.screen) == true, "made at once, on the thread that draws")
        // The rim then reads the screen's scene, the strip's made for it let go.
        #expect(scenes.textRim(at: GlyphSceneTests.noon).isFinite)
        #expect(maker.made == [.strip, .screen])
    }

    @Test func aFormThatLandsAsksTheWindowsToDrawAgain() async throws {
        let scenes = Self.scenes(maker: Maker())
        var redraws = 0
        scenes.whenChanged { redraws += 1 }
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        scenes.settle()
        // No frame is asked: the landing alone asks for one.
        for _ in 0..<200 where redraws == 0 { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(redraws == 1)
        #expect(scenes.scene(view: 2)?.theme.canvas.form == .strip, "the view still showed the strip until its next frame")
    }

    /// The review of the branch: a terminal's frame took the landed screen form first and dropped the news, so the
    /// background waiting for it was never asked to draw again.
    @Test func aFormTakenByAnotherViewsFrameStillAsksTheWindowsToDrawAgain() async throws {
        let scenes = Self.scenes(maker: Maker())
        var redraws = 0
        scenes.whenChanged { redraws += 1 }
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        scenes.settle()
        // The terminal draws before the landing's own turn on the main thread comes.
        Self.ask(scenes, Self.frame(view: 1, inStrip: true, tick: 1))
        for _ in 0..<200 where redraws == 0 { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(redraws >= 1, "the background is asked to draw its form")
    }

    /// The review of the branch: a background that drew the strip until its form landed stayed among the strip's
    /// views, its state and its density kept there until it closed.
    @Test func aViewThatMovesToItsOwnFormLeavesTheOther() throws {
        let scenes = Self.scenes(maker: Maker())
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        Self.ask(scenes, Self.frame(view: 2, inStrip: false))
        let strip = try #require(scenes.scene(view: 1))
        #expect(strip.viewsKept == [1, 2], "the background drew the strip while it waited")
        scenes.settle()
        Self.ask(scenes, Self.frame(view: 2, inStrip: false, tick: 1))
        #expect(scenes.scene(view: 2)?.theme.canvas.form == .screen)
        #expect(strip.viewsKept == [1], "the strip no longer keeps the background")
    }

    @Test func theLineForAFormGivenUpNamesTheOtherOnlyWhenItIsShown() throws {
        let lines = Lines()
        let scenes = Self.scenes(maker: Maker(fails: [.strip, .screen]), lines: lines)
        Self.ask(scenes, Self.frame(view: 1, inStrip: true))
        #expect(lines.all.count == 2)
        #expect(!lines.all.contains { $0.contains("views show") }, "neither form is shown, so neither line says one is")
    }
}
