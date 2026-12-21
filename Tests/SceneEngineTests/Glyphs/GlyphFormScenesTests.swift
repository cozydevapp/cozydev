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

    // MARK: Drawing on a screen canvas

    typealias Tone = GlyphToneTests
    typealias Cloud = GlyphCloudSceneTests

    /// A screen canvas of `columns` × `rows` cells of 4 pt with a tone of 4, round a focus at its middle: a tone cell
    /// is a point, and at scale 1 on a screen of a pixel a point a pixel.
    nonisolated static func screenCanvas(columns: Int = 480, rows: Int = 270) -> GlyphCanvas {
        GlyphCanvas(
            columns: columns, rows: rows, anchor: .bottom, cell: GlyphCellSize(width: 4, height: 4), densities: [1],
            tone: 4, form: .screen, focus: GlyphFocus(x: 0.5, y: 0.5))
    }

    /// A free still of `marks` in a screen's records, twelve bytes a mark.
    nonisolated static func screenFree(_ marks: [GlyphFreeMark]) -> GlyphEntry {
        var data = Data()
        for mark in marks { mark.append(to: &data, form: .screen) }
        return .layer(GlyphLayer(
            name: "marks", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: marks.count)],
            cells: data, free: true))
    }

    /// A green dot 6 pt across, `fromRight` points left of the canvas's right edge and `y` below its top.
    nonisolated static func greenDot(fromRight: Double, y: Double) -> GlyphFreeMark {
        GlyphFreeMark(
            fromRight: fromRight, y: y, size: 6, mark: .dot, angle: 0, ink: Tone.greenInk, alpha: 1, add: false,
            weight: 3)
    }

    /// Red tone cells at `cells` and green marks at `marks` (points from the canvas's right edge, and down) on
    /// `canvas`, in the tone suites' inks.
    nonisolated static func placed(
        canvas: GlyphCanvas = screenCanvas(), cells: [(Int, Int)], marks: [(Double, Double)] = []
    ) -> GlyphTheme {
        let tone = Tone.toneStill("tone", cells.map {
            GlyphToneCell(column: $0.0, row: $0.1, tone: 255, surface: 0, coverage: GlyphToneCell.full)
        })
        let free = marks.isEmpty ? [] : [screenFree(marks.map { greenDot(fromRight: $0.0, y: $0.1) })]
        return Tone.theme([tone] + free, surfaces: [Tone.plain(Tone.red)], canvas: canvas)
    }

    /// The tone cells and marks the crop's test reads, on the 1 920 × 1 080 pt canvas.
    nonisolated static let placedCells = [(100, 500), (1900, 500), (700, 400)]
    nonisolated static let placedMarks = [(1800.0, 500.0), (1000.0, 400.0)]

    /// `theme`'s frame in a background `width` × `height` points, at a pixel a point.
    static func background(_ theme: GlyphTheme, width: Int = 1920, height: Int = 1080, renderer: SceneRenderer)
        throws -> RGBAImage
    {
        let frame = SceneFrame(
            width: width, height: height, time: 0, date: GlyphSceneTests.noon, still: false, light: false, view: 1,
            textRight: nil, inStrip: false)
        return try OffscreenRender.render(
            glyphs: GlyphScene(theme: theme, world: { WorldInputs() }), frame: frame, scale: 1, renderer: renderer)
    }

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> RGB { GlyphSceneTests.pixel(image, x, y) }
    static func isRed(_ c: RGB) -> Bool { c.r > 200 && c.g < 40 && c.b < 40 }
    static func isGreen(_ c: RGB) -> Bool { c.g > 200 && c.r < 40 && c.b < 40 }

    @Test func aToneCellFarLeftOnAScreenCanvasIsDrawnAtItsPlace() throws {
        let image = try Self.background(Self.placed(cells: Self.placedCells), renderer: try SceneRenderer.make())
        #expect(Self.isRed(Self.pixel(image, 100, 500)), "tone cell (100, 500)")
        #expect(Self.isRed(Self.pixel(image, 1900, 500)), "tone cell (1 900, 500)")
        #expect(!Self.isRed(Self.pixel(image, 102, 500)) && !Self.isRed(Self.pixel(image, 100, 502)))
    }

    @Test func aToneCellPastAStripsColumnsIsDrawnAtItsPlace() throws {
        let theme = Self.placed(canvas: Self.screenCanvas(columns: 600), cells: [(2300, 500)])
        let image = try Self.background(theme, width: 2400, renderer: try SceneRenderer.make())
        #expect(Self.isRed(Self.pixel(image, 2300, 500)), "tone cell (2 300, 500)")
        // Read without its column's high bits it would stand 2 048 columns to the left.
        #expect(!Self.isRed(Self.pixel(image, 2300 - 2048, 500)))
    }

    @Test func aFreeMarkFarLeftOnAScreenCanvasIsDrawnAtItsPlace() throws {
        let theme = Self.placed(cells: [], marks: [(1800, 500)])
        let image = try Self.background(theme, renderer: try SceneRenderer.make())
        #expect(Self.isGreen(Self.pixel(image, 120, 500)), "a mark 1 800 pt from the right edge, at x = 120 pt")
    }

    @Test func aScreenFieldDrawsEveryGrainPastAStripsCap() throws {
        let renderer = try SceneRenderer.make()
        func frame(grains: Int) throws -> RGBAImage {
            let field = GlyphParticles(
                count: grains, area: nil, velocity: [0, 0], spread: 0, life: 1000, mark: .dot, size: 63,
                ink: Tone.red, over: false, free: .init(size: 3))
            let theme = GlyphSceneTests.theme(
                canvas: Self.screenCanvas(), stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: Tone.inks)],
                stack: [.field(name: "grains", .particles(field), when: [], follows: [])])
            return try Self.background(theme, renderer: renderer)
        }
        // A strip's field holds 4 096 grains; this canvas's, 4 096 × 129 600 / 65 536, 8 100.
        #expect(try frame(grains: 6000).pixels != frame(grains: 5999).pixels, "the 6 000th grain is drawn")
    }

    @Test func aCloudPointLandsRoundItsCentreOnAScreenCanvas() throws {
        let renderer = try SceneRenderer.make()
        let camera = GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 90, centre: [960, 540])
        func theme(_ change: (inout GlyphCloud) -> Void, size: Double = 1) -> GlyphTheme {
            var model = Cloud.model(camera: camera, fog: [1024, 1024])
            change(&model)
            var point = Cloud.point(0, 0, 0, size: size, ink: Tone.red)
            point.material = 0
            var records = Data()
            point.append(to: &records)
            var theme = Tone.theme(
                [Cloud.layer(records, puts: 1, model: model)], surfaces: [Tone.plain(Tone.red)],
                canvas: Self.screenCanvas())
            theme.chars = Self.fullChars
            theme.materials = [GlyphMaterial(among: [0, 1], gain: 1, dim: 1)]
            return theme
        }
        let toned = try Self.background(theme { $0.tone = true }, renderer: renderer)
        #expect(Self.isRed(Self.pixel(toned, 960, 540)), "in tone, at tone cell (960, 540)")
        let written = try Self.background(theme { $0.chars = true }, renderer: renderer)
        // Cell (240, 135), its pixels 960…963 across and 540…543 down.
        #expect(Self.isRed(Self.pixel(written, 961, 541)), "in characters, in the cell round (960, 540)")
        let dots = try Self.background(theme({ _ in }, size: 3), renderer: renderer)
        #expect(Cloud.brightest(dots, near: (960, 540), reach: 1) > 200, "as a dot, at (960, 540)")
    }

    /// Two characters for a cell of 4 × 4 pt: the first empty, the second full.
    nonisolated static let fullChars: GlyphChars = {
        let cell = GlyphCellSize(width: 4, height: 4)
        var images = Data()
        for level in 0..<GlyphChars.levels {
            let side = GlyphChars.side(of: cell, level: level)
            for i in 0..<2 { images.append(Data(repeating: i == 0 ? 0 : 255, count: side.width * side.height)) }
        }
        return GlyphChars(set: "ab", images: images)
    }()

    @Test func aScreenCanvasCroppedByItsFocusKeepsToneAndMarksInPlace() throws {
        let theme = Self.placed(cells: Self.placedCells, marks: Self.placedMarks)
        let grid = GlyphGrid(
            width: 960, height: 600, textRight: nil, inStrip: false, canvas: theme.canvas, pixelsPerPoint: 1)
        try #require(grid.fit.scale == 1)
        // The canvas's surplus, 960 × 480 pt, split round its middle: 480 pt cut off its left and 240 off its top.
        let image = try Self.background(theme, width: 960, height: 600, renderer: try SceneRenderer.make())
        #expect(Self.isRed(Self.pixel(image, 700 - 480, 400 - 240)), "tone cell (700, 400)")
        #expect(Self.isGreen(Self.pixel(image, 1920 - 1000 - 480, 400 - 240)), "the mark 1 000 pt from the right edge")
    }

    @Test func aViewPastTheCanvasReadsNoToneCellOutsideIt() throws {
        // A canvas of 60 × 40 cells, 240 × 160 pt, in a view of 1 200 × 800: at the ceiling's scale of 4 it is
        // 960 × 640 pixels, 120 from the view's left and 80 from its top, and the view goes on past it.
        let canvas = Self.screenCanvas(columns: 60, rows: 40)
        let grid = GlyphGrid(
            width: 1200, height: 800, textRight: nil, inStrip: false, canvas: canvas, pixelsPerPoint: 1)
        try #require(grid.fit.scale == 4)
        let edges = (0..<240).flatMap { [($0, 0), ($0, 159)] } + (0..<160).flatMap { [(0, $0), (239, $0)] }
        let renderer = try SceneRenderer.make()
        let toned = try Self.background(
            Self.placed(canvas: canvas, cells: edges), width: 1200, height: 800, renderer: renderer)
        let bare = try Self.background(
            Self.placed(canvas: canvas, cells: []), width: 1200, height: 800, renderer: renderer)
        #expect(Self.isRed(Self.pixel(toned, 121, 81)) && Self.isRed(Self.pixel(toned, 1078, 718)), "the edges' tone")
        var outside = 0, differs = 0
        for y in 0..<800 {
            for x in 0..<1200 where !(120..<1080).contains(x) || !(80..<720).contains(y) {
                outside += 1
                if Self.pixel(toned, x, y) != Self.pixel(bare, x, y) { differs += 1 }
            }
        }
        #expect(outside > 0 && differs == 0, "\(differs) of \(outside) pixels past the canvas differ from its ground")
    }
}
