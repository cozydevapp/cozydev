import Foundation
import Metal
import Testing
import CozyCore
@testable import SceneEngine

/// A glyph theme in the app: a launch shows one only under the developer's switch, reads it under its own cap and
/// gives ink and a line for a broken one; in light mode the scene keeps its pace and drops its particles, and in coarse
/// mode it draws every second tick; and a question moves a resting scene for its first while. The themes are made here
/// and written with `GlyphFile.write`.
@Suite struct GlyphLaunchTests {
    /// A temporary folder that holds the file `COZYDEV_THEME` names.
    struct Bench {
        let folder: URL
        var file: URL { folder.appendingPathComponent("pond.scene.bin") }

        init(_ data: Data) throws {
            folder = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-launch-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file)
        }

        func cleanUp() { try? FileManager.default.removeItem(at: folder) }
    }

    /// The launch of `bench`'s file, with what it logged and how many times a glyph scene was made.
    func launch(_ bench: Bench, developer: Bool) -> (launch: SceneFile.Launch, lines: [String], madeGlyphs: Int) {
        var environment = ["COZYDEV_THEME": bench.file.path]
        if developer { environment["COZYDEV_DEV"] = "1" }
        return launch(environment: environment, preview: nil)
    }

    /// A launch with `environment` and the stored preview `preview`, with what it logged and how many times a glyph
    /// scene was made.
    func launch(
        environment: [String: String], preview: URL?
    ) -> (launch: SceneFile.Launch, lines: [String], madeGlyphs: Int) {
        var lines: [String] = []
        var made = 0
        let launch = SceneFile.launch(
            environment: environment, resources: nil, catalog: ThemeCatalog(folder: nil), chosen: nil, own: nil,
            preview: preview, waitsForDoc: false, make: { DocScene(doc: $0, world: { WorldInputs() }) },
            makeGlyphs: { theme, denser in
                made += 1
                return GlyphScene(theme: theme, world: { WorldInputs() }, denser: denser)
            },
            log: { lines.append($0) })
        return (launch, lines, made)
    }

    /// A still layer of `count` puts scattered over the whole canvas in every ink, so the packed file is nearly as
    /// large as the cells: a seeded generator, the same file every run.
    static func scattered(_ count: Int) -> GlyphTheme {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 17
        }
        var data = Data(capacity: count * GlyphCell.bytes)
        for _ in 0..<count {
            let r = next()
            GlyphCell.put(
                column: Int(r & 127), row: Int(r >> 7 & 511), mark: GlyphMark(rawValue: Int((r >> 16) % 7))!,
                size: Int(r >> 19 & 63), ink: Int(r >> 25 & 4095), through: Int(r >> 37 & 7), ground: Int(r >> 40 & 7)
            ).append(to: &data)
        }
        let colours = (0..<4096).map { RGB(r: UInt8($0 & 255), g: UInt8($0 >> 4 & 255), b: UInt8($0 >> 8 & 15)) }
        return GlyphTheme(
            name: "big", title: "Big", author: "test", license: "MIT", version: "1",
            canvas: GlyphCanvas(columns: 128, rows: 512, anchor: .top), rim: [RimStop(elevation: 0, alpha: 0.5)],
            inks: GlyphInks(stops: [GlyphInks.Stop(elevation: 0, side: .both, colours: colours)]),
            stack: [
                .layer(GlyphLayer(
                    name: "all", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: count)],
                    cells: data)),
                GlyphSceneTests.still("q", [GlyphSceneTests.dot(0, 0, ink: 1)], when: ["asking"]),
                GlyphSceneTests.still("alarm", [GlyphSceneTests.dot(1, 0, ink: 1)], when: ["urgent"]),
            ])
    }

    @Test func aGlyphFileIsShownOnlyWithTheDevelopersSwitch() throws {
        let bench = try Bench(try GlyphFile.write(GlyphSceneTests.flat()))
        defer { bench.cleanUp() }

        let shown = launch(bench, developer: true)
        #expect(shown.madeGlyphs == 1)
        #expect(shown.launch.content is GlyphScene)
        #expect(shown.launch.file == bench.file)
        #expect(shown.launch.bytes == nil)

        let refused = launch(bench, developer: false)
        #expect(refused.madeGlyphs == 0)
        #expect(refused.launch.content is InkContent)
        #expect(refused.lines.contains { $0.contains("needs a newer cozydev") })
    }

    @Test func aStoredPreviewShowsItsGlyphThemeWithNothingInTheEnvironment() throws {
        let bench = try Bench(try GlyphFile.write(GlyphSceneTests.flat()))
        defer { bench.cleanUp() }

        let shown = launch(environment: [:], preview: bench.file)
        #expect(shown.launch.file == bench.file)
        #expect(shown.madeGlyphs == 1)
        #expect(shown.launch.content is GlyphScene)
        #expect(shown.launch.pinned)
    }

    @Test func theEnvironmentsThemeStandsOverThePreview() throws {
        let bench = try Bench(try GlyphFile.write(GlyphSceneTests.flat()))
        defer { bench.cleanUp() }

        let shown = launch(
            environment: ["COZYDEV_THEME": LighthouseLoadsTests.lighthouse.path], preview: bench.file)
        #expect(shown.launch.file == LighthouseLoadsTests.lighthouse)
        #expect(shown.madeGlyphs == 0)
        #expect(shown.launch.content is DocScene)
    }

    @Test func aPreviewThatCannotBeReadGivesInkAndALine() throws {
        // A glyph file's first bytes and nothing after them.
        let bench = try Bench(Data(GlyphFile.magic))
        defer { bench.cleanUp() }

        let broken = launch(environment: [:], preview: bench.file)
        #expect(broken.madeGlyphs == 0)
        #expect(broken.launch.content is InkContent)
        #expect(broken.lines.contains { $0.contains(bench.file.path) })
    }

    @Test func aGlyphFileLargerThanFormatOnesCapIsStillRead() throws {
        let file = try GlyphFile.write(Self.scattered(1_000_000))
        // The file lies between format 1's cap and the glyph cap, which is the case this test is about.
        try #require(file.count > 5 << 20 && file.count <= GlyphCaps.fileBytes)
        let bench = try Bench(file)
        defer { bench.cleanUp() }

        let shown = launch(bench, developer: true)
        #expect(shown.madeGlyphs == 1)
        #expect(shown.lines.isEmpty)
    }

    @Test func aBrokenGlyphFileGivesInkAndALine() throws {
        let whole = try GlyphFile.write(GlyphSceneTests.flat())
        let bench = try Bench(whole.prefix(whole.count - 3))
        defer { bench.cleanUp() }

        let broken = launch(bench, developer: true)
        #expect(broken.madeGlyphs == 0)
        #expect(broken.launch.content is InkContent)
        #expect(broken.lines.count == 1)
        #expect(broken.lines.first?.contains(bench.file.path) == true)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func inLightAGlyphSceneDropsItsParticlesAndKeepsItsPace() throws {
        // Green dots over the whole scene; the flat theme's own green shows only with a question.
        let drops = GlyphEntry.field(
            name: "drops",
            .particles(GlyphParticles(
                count: 300, area: nil, velocity: [0, 20], spread: 2, life: 1.5, mark: .dot, size: 63, ink: 2,
                over: true)),
            when: [], follows: [])
        let theme = GlyphSceneTests.flat(extra: [drops])
        func frame(tick: Int, light: Bool) -> SceneFrame {
            SceneFrame(
                width: 960, height: 600, time: Double(tick) / 24, date: GlyphSceneTests.noon, still: false,
                light: light, view: 1, textRight: 720)
        }
        let scene = GlyphScene(theme: theme, world: { WorldInputs() })
        let revisions = (0...5).map { scene.revision(layer: 0, frame: frame(tick: $0, light: true)) }
        #expect(Set(revisions).count == 6)

        let renderer = try SceneRenderer.make()
        func greens(light: Bool) throws -> Bool {
            let image = try OffscreenRender.render(
                glyphs: GlyphScene(theme: theme, world: { WorldInputs() }), frame: frame(tick: 30, light: light),
                scale: 2, renderer: renderer)
            return GlyphSceneTests.any(image, x: 0..<image.width, y: 0..<image.height) { $0.g > 200 && $0.r < 40 }
        }
        let inFull = try greens(light: false), inLight = try greens(light: true)
        #expect(inFull)
        #expect(!inLight)
    }

    @Test func coarseAGlyphSceneDrawsEverySecondTick() throws {
        // A loop of two frames keeps the scene going: a scene of stills alone rests (R8).
        let blink = GlyphEntry.layer(GlyphLayer(
            name: "blink", kind: .loop, every: 1, frames: (0..<2).map { GlyphFrame(first: $0, shades: 0, puts: 1) },
            cells: GlyphSceneTests.cells((0..<2).map { GlyphSceneTests.dot(19 - $0, 5, ink: 1) })))
        let scene = GlyphScene(theme: GlyphSceneTests.flat(extra: [blink]), world: { WorldInputs() })
        let revisions = (0...5).map { tick in
            scene.revision(layer: 0, frame: SceneFrame(
                width: 960, height: 600, time: Double(tick) / 24, date: GlyphSceneTests.noon, still: false, light: false,
                view: 1, coarse: true, textRight: 720))
        }
        #expect(Set(revisions).count == 3)
        #expect(revisions[0] == revisions[1] && revisions[2] == revisions[3] && revisions[4] == revisions[5])
    }

    @Test func aQuestionMovesARestingSceneForItsFirstWhileAndThenLetsItRest() throws {
        let noon = GlyphSceneTests.noon
        func scene(signals: SceneSignals) -> GlyphScene {
            let scene = GlyphScene(theme: GlyphSceneTests.flat(), world: { WorldInputs() })
            _ = scene.revision(layer: 0, frame: SceneFrame(
                width: 960, height: 600, time: 0, date: noon, still: true, light: false, view: 1, signals: signals,
                textRight: 720))
            return scene
        }
        let asked = scene(signals: GlyphSceneTests.asking)
        #expect(asked.alarmMoves(view: 1, now: noon, day: noon.addingTimeInterval(1)))
        #expect(!asked.alarmMoves(view: 1, now: noon, day: noon.addingTimeInterval(Director.sweep + 1)))
        #expect(!scene(signals: SceneSignals()).alarmMoves(view: 1, now: noon, day: noon.addingTimeInterval(1)))

        // Another tab's question, the beckon alone, lights the asking layer and moves the scene the same while.
        var beckoned = SceneSignals()
        beckoned.beckon = Beckon(x: 100, light: .asking, since: noon, moving: true)
        let background = scene(signals: beckoned)
        #expect(background.alarmMoves(view: 1, now: noon.addingTimeInterval(1), day: noon))
        #expect(!background.alarmMoves(view: 1, now: noon.addingTimeInterval(Director.sweep + 1), day: noon))
    }

    /// A bug that happened: a beckon was timed against the scene's day, so under a remote that pinned another day the
    /// alarm moved for hours, or never. A beckon is timed on the wall clock and a wait on the day, whatever the other.
    @Test func aBeckonIsTimedOnTheWallClockAndAWaitOnTheSceneDay() throws {
        let noon = GlyphSceneTests.noon
        let december = noon.addingTimeInterval(-180 * 86_400)
        let scene = GlyphScene(theme: GlyphSceneTests.flat(), world: { WorldInputs() })
        var beckoned = SceneSignals()
        beckoned.beckon = Beckon(x: 100, light: .asking, since: december, moving: true)
        _ = scene.revision(layer: 0, frame: SceneFrame(
            width: 960, height: 600, time: 0, date: noon, still: true, light: false, view: 1, signals: beckoned,
            textRight: 720))
        #expect(scene.alarmMoves(view: 1, now: december.addingTimeInterval(1), day: noon))
        #expect(!scene.alarmMoves(view: 1, now: december.addingTimeInterval(Director.sweep + 1), day: noon))
    }

    /// Only a glyph scene grows with its window: the old themes' strip is today's.
    @MainActor @Test func onlyAGlyphSceneScalesWithItsWindow() async throws {
        let renderer = try SceneRenderer.make()
        func scales(_ content: SceneContent) throws -> Bool {
            let engine = try SceneEngine(renderer: renderer, content: content, system: SystemMotionState())
            return engine.makeView().contentScales
        }
        #expect(try scales(GlyphScene(theme: GlyphSceneTests.flat(), world: { WorldInputs() })))
        #expect(try scales(LoadedScene(GlyphScene(theme: GlyphSceneTests.flat(), world: { WorldInputs() }), iterations: 1)))
        #expect(try !scales(InkContent()))
        #expect(try !scales(DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })))
    }
}
