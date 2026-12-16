import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph scene drawn as the app draws it, into the window's own pixels at 2 px/pt: its layers' cells as marks in the
/// strip right of the text, nothing left of the fade, the question in a still frame, and a window resized while a clip
/// plays. The themes are made here and need no bake.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct GlyphSceneTests {
    static let black = RGB(r: 0, g: 0, b: 0), red = RGB(r: 255, g: 0, b: 0), green = RGB(r: 0, g: 255, b: 0)
    /// 2026-12-12 at noon and the midnight after it in Stockholm (CET), where the default world stands.
    static let noon = Date(timeIntervalSince1970: 1_797_073_200)
    static let midnight = Date(timeIntervalSince1970: 1_797_073_200 + 12 * 3600)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Themes

    static func cells(_ list: [GlyphCell]) -> Data {
        var data = Data()
        for cell in list { cell.append(to: &data) }
        return data
    }

    static func dot(_ column: Int, _ row: Int, ink: Int) -> GlyphCell {
        .put(column: column, row: row, mark: .dot, size: 63, ink: ink, through: 0, ground: 0)
    }

    static func still(_ name: String, _ list: [GlyphCell], when: [String] = [], enter: String? = nil) -> GlyphEntry {
        .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: list.count)],
            cells: cells(list), when: when, enter: enter))
    }

    static func theme(
        canvas: GlyphCanvas = GlyphCanvas(columns: 20, rows: 20, anchor: .top), stops: [GlyphInks.Stop]? = nil,
        stack: [GlyphEntry]
    ) -> GlyphTheme {
        GlyphTheme(
            name: "flat", title: "Flat", author: "test", license: "MIT", version: "1", canvas: canvas,
            rim: [RimStop(elevation: 0, alpha: 0.5)],
            inks: GlyphInks(stops: stops ?? [GlyphInks.Stop(elevation: 0, side: .both, colours: [black, red, green])]),
            stack: stack)
    }

    /// A 20 × 20 canvas anchored top: a red dot at (19, 0), a green one at (19, 1) while asking, one more while urgent.
    static func flat(enter: String? = nil, extra: [GlyphEntry] = [], stops: [GlyphInks.Stop]? = nil) -> GlyphTheme {
        theme(stops: stops, stack: [
            still("mark", [dot(19, 0, ink: 1)]),
            still("q", [dot(19, 1, ink: 2)], when: ["asking"], enter: enter),
            still("alarm", [dot(17, 0, ink: 2)], when: ["urgent"]),
        ] + extra)
    }

    static func frame(
        _ width: Int, _ height: Int, textRight: Double, tick: Int = 0, date: Date = noon, still: Bool = false,
        signals: SceneSignals = SceneSignals(), view: Int = 1
    ) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: Double(tick) / 24, date: date, still: still, light: false, view: view,
            signals: signals, textRight: textRight)
    }

    static var asking: SceneSignals {
        var signals = SceneSignals()
        signals.waiting = .asking
        signals.waitingSince = noon
        return signals
    }

    func render(_ scene: GlyphScene, _ frame: SceneFrame) throws -> RGBAImage {
        try OffscreenRender.render(glyphs: scene, frame: frame, scale: 2, renderer: renderer)
    }

    // MARK: Pixels

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> RGB {
        let i = (y * image.width + x) * 4
        return RGB(r: image.pixels[i], g: image.pixels[i + 1], b: image.pixels[i + 2])
    }

    /// The middle pixel of the cell whose top-left pixel is (x, y), at 2 px/pt: 6 × 6 pixels a cell.
    static func middle(_ image: RGBAImage, cellAt x: Int, _ y: Int) -> RGB { pixel(image, x + 3, y + 3) }

    static func any(_ image: RGBAImage, x: Range<Int>, y: Range<Int>, _ test: (RGB) -> Bool) -> Bool {
        y.contains { yy in x.contains { xx in test(pixel(image, xx, yy)) } }
    }

    static func isRed(_ c: RGB) -> Bool { c.r > 200 && c.g < 40 && c.b < 40 }

    // MARK: Tests

    @Test func theStateGivesEachNumberBesideTheWind() {
        let scene = GlyphScene(theme: Self.flat(), world: { WorldInputs() })
        var signals = SceneSignals()
        signals.numbers["waited"] = 12.3456
        signals.waitedSince = Self.noon.addingTimeInterval(-3600)
        let state = scene.state(view: 1, frame: Self.frame(960, 600, textRight: 720, signals: signals))
        // The pinned wait, to three decimals, and one line for each number the theme may ask.
        #expect(state.contains("number:waited=12.346"), "\(state)")
        #expect(state.filter { $0.hasPrefix(GlyphScene.numberPrefix) }.count == GlyphNumber.allCases.count, "\(state)")
    }

    /// The state the app's `state` and a moment's expectations read names every new signal: a failed turn, the limit,
    /// a stall and a plan as atoms, and the reset, the quiet, the share done and each count as numbers.
    @Test func theStateNamesEveryNewSignal() {
        let scene = GlyphScene(theme: Self.flat(), world: { WorldInputs() })
        var signals = SceneSignals()
        signals.waiting = .done
        signals.waitingSince = Self.noon
        signals.failed = true
        signals.limitedSince = Self.noon.addingTimeInterval(-60)
        signals.limitResetAt = Self.noon.addingTimeInterval(45 * 60)
        signals.quietSince = Self.noon.addingTimeInterval(-12 * 60)
        signals.counts = ["steps": 5, "stepsDone": 2, "sessionsAsking": 2]
        let state = scene.state(view: 1, frame: Self.frame(960, 600, textRight: 720, signals: signals))
        for line in [
            "done", "failed", "limited", "stalled", "planned", "number:reset=45", "number:quiet=12", "number:progress=0.4",
            "number:steps=5", "number:stepsDone=2", "number:sessionsAsking=2",
        ] {
            #expect(state.contains(line), "\(line): \(state)")
        }
    }

    @Test func aMotifIsDrawnInItsCellAtTheRightEdge() throws {
        let scene = GlyphScene(theme: Self.flat(), world: { WorldInputs() })
        let image = try render(scene, Self.frame(960, 600, textRight: 720))
        #expect(image.width == 1920 && image.height == 1200)
        #expect(Self.middle(image, cellAt: 1914, 0) == Self.red)
        #expect(!Self.any(image, x: 1914..<1920, y: 6..<12, Self.isRed))
    }

    @Test func nothingIsDrawnLeftOfTheFade() throws {
        // At scale 2, where a canvas can reach past the fade: the canvas is 128 cells of 6 pt and reaches from 1 152 pt;
        // the scene's area is 512 pt, so the fade begins at 1 248 pt and the scene at 1 408 pt.
        let all = (0..<20).flatMap { row in (0..<128).map { Self.dot($0, row, ink: 1) } }
        let theme = Self.theme(
            canvas: GlyphCanvas(columns: 128, rows: 20, anchor: .top), stack: [Self.still("field", all)])
        let image = try render(GlyphScene(theme: theme, world: { WorldInputs() }), Self.frame(1920, 1200, textRight: 1408))
        #expect(!Self.any(image, x: 0..<2496, y: 0..<2400) { $0 != Self.black })
        #expect(Self.any(image, x: 3200..<3840, y: 0..<240) { $0 != Self.black })
    }

    @Test func theQuestionShowsInAStillFrame() throws {
        let scene = GlyphScene(theme: Self.flat(), world: { WorldInputs() })
        let image = try render(scene, Self.frame(960, 600, textRight: 720, still: true, signals: Self.asking))
        #expect(Self.middle(image, cellAt: 1914, 6) == Self.green)
    }

    @Test func aWindowWithoutAStripIsInkAllOver() throws {
        let scene = GlyphScene(theme: Self.flat(), world: { WorldInputs() })
        let image = try render(scene, Self.frame(600, 400, textRight: 600))
        #expect(image.width == 1200 && image.height == 800)
        #expect(!Self.any(image, x: 0..<1200, y: 0..<800) { $0 != Self.black })
    }

    @Test func aResizedWindowKeepsItsStillLayers() throws {
        let scene = GlyphScene(theme: Self.flat(), world: { WorldInputs() })
        _ = try render(scene, Self.frame(960, 600, textRight: 720))
        let image = try render(scene, Self.frame(1200, 600, textRight: 720, tick: 1))
        #expect(Self.middle(image, cellAt: 2394, 0) == Self.red)
    }

    @Test func aClipGoesOnFromTheSameTickAfterAResize() throws {
        let opens = GlyphEntry.layer(GlyphLayer(
            name: "opens", kind: .clip, every: 1,
            frames: (0..<10).map { GlyphFrame(first: $0, shades: 0, puts: 1) },
            cells: Self.cells((0..<10).map { Self.dot(19 - $0, 3, ink: 1) })))
        let scene = GlyphScene(theme: Self.flat(enter: "opens", extra: [opens]), world: { WorldInputs() })
        for tick in 0...4 {
            _ = try render(scene, Self.frame(960, 600, textRight: 720, tick: tick, signals: tick == 0 ? SceneSignals() : Self.asking))
        }
        let image = try render(scene, Self.frame(1200, 600, textRight: 720, tick: 5, signals: Self.asking))
        // Row 3 is pixels 18...23; canvas column 19 is the last cell, from 2394, and column 15 four cells left of it.
        #expect(Self.middle(image, cellAt: 2370, 18) == Self.red)
        #expect(!Self.any(image, x: 2394..<2400, y: 18..<24, Self.isRed))
        #expect(scene.playing(view: 1) == ["opens"])
    }

    @Test func aStillSceneIsDrawnAgainWhenTheQuestionComesAndWhenTheSunMoves() throws {
        // Ink 1 is dark red with the sun below −12° and red from the horizon up.
        let stops = [
            GlyphInks.Stop(elevation: -12, side: .both, colours: [Self.black, RGB(r: 60, g: 0, b: 0), Self.green]),
            GlyphInks.Stop(elevation: 0, side: .both, colours: [Self.black, Self.red, Self.green]),
        ]
        let scene = GlyphScene(theme: Self.flat(stops: stops), world: { WorldInputs() })
        func revision(tick: Int = 0, date: Date = Self.noon, signals: SceneSignals = SceneSignals()) -> Int? {
            scene.revision(
                layer: 0, frame: Self.frame(960, 600, textRight: 720, tick: tick, date: date, still: true, signals: signals))
        }
        let calm = revision()
        #expect(calm != nil)
        #expect((1...9).allSatisfy { revision(tick: $0) == calm })
        // Only the sun moves: at midnight the inks differ from noon's, and two hours later they are midnight's again.
        let night = revision(tick: 10, date: Self.midnight)
        #expect(night != calm)
        let late = Self.midnight.addingTimeInterval(2 * 3600)
        #expect(revision(tick: 11, date: late) == night)
        // Only the question comes.
        #expect(revision(tick: 12, date: late, signals: Self.asking) != night)
    }

    // MARK: A put without a ground

    /// Cells (10, 10), (12, 10) and (14, 10) laid green, mark none on a ground of the whole ink, on a hard ground, and
    /// `over` after them. At 960 × 600 canvas column c begins at pixel 1800 + 6c, so they begin at 1860, 1872 and 1884,
    /// and row 10 at pixel 60.
    static func onGreen(_ over: [GlyphEntry]) -> GlyphScene {
        let green = [10, 12, 14].map {
            GlyphCell.put(column: $0, row: 10, mark: .none, size: 0, ink: 2, through: 0, ground: 7)
        }
        let theme = Self.theme(
            canvas: GlyphCanvas(columns: 20, rows: 20, anchor: .top, ground: .hard),
            stack: [Self.still("green", green)] + over)
        return GlyphScene(theme: theme, world: { WorldInputs() })
    }

    static func halfDot(_ column: Int, ground: Int, through: Int = 0) -> GlyphCell {
        .put(column: column, row: 10, mark: .dot, size: 32, ink: 1, through: through, ground: ground)
    }

    @Test func aPutWithoutAGroundStandsOnTheGroundUnderIt() throws {
        let scene = Self.onGreen([Self.still("dots", [Self.halfDot(10, ground: 0), Self.halfDot(12, ground: 7)])])
        let image = try render(scene, Self.frame(960, 600, textRight: 720))
        #expect(Self.pixel(image, 1860, 60) == Self.green)
        #expect(Self.middle(image, cellAt: 1860, 60) == Self.red)
        #expect(!Self.any(image, x: 1860..<1866, y: 60..<66) { $0 == Self.black })
        #expect(!Self.any(image, x: 1872..<1878, y: 60..<66) { $0 != Self.red })
    }

    @Test func aPutThroughWithoutAGroundMixesOnlyItsInk() throws {
        let scene = Self.onGreen([Self.still("dot", [Self.halfDot(14, ground: 0, through: 4)])])
        let image = try render(scene, Self.frame(960, 600, textRight: 720))
        #expect(Self.pixel(image, 1884, 60) == Self.green)
        let middle = Self.middle(image, cellAt: 1884, 60)
        #expect(middle != Self.red && middle != Self.green)
    }

    @Test func aTileWithoutAGroundShowsTheGroundUnderItInItsCell() throws {
        let tile = GlyphCell.put(column: 10, row: 10, mark: .none, size: 0, ink: 1, through: 0, ground: 0, tile: true)
        let scene = Self.onGreen([Self.still("tile", [tile])])
        let image = try render(scene, Self.frame(960, 600, textRight: 720))
        #expect(scene.stats(view: 1)?.richMarks == true)
        #expect(Self.middle(image, cellAt: 1860, 60) == Self.green)
    }

    @Test func aLoopsPutWithoutAGroundStandsOnTheGroundUnderIt() throws {
        let loop = GlyphEntry.layer(GlyphLayer(
            name: "dot", kind: .loop, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)],
            cells: Self.cells([Self.halfDot(10, ground: 0)])))
        let image = try render(Self.onGreen([loop]), Self.frame(960, 600, textRight: 720))
        #expect(Self.pixel(image, 1860, 60) == Self.green)
        #expect(Self.middle(image, cellAt: 1860, 60) == Self.red)
        #expect(!Self.any(image, x: 1860..<1866, y: 60..<66) { $0 == Self.black })
    }
}
