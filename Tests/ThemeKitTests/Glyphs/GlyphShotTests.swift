import CozyCore
import Foundation
import ImageIO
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

    /// A theme written here: a tone layer `patch` of two tone cells (3, 2) and (8, 6) on a canvas of 20 × 20 cells of 4 pt
    /// in tone 2 (a tone cell is 2 pt), laid in a surface that ramps to white.
    private func toneTheme() throws -> GlyphTheme {
        let body = """
            const stone = g.surface({ramp: [0, white]});
              g.toneStill("patch", {}, (f) => { f.tone(3, 2, {surface: stone, tone: 1}); f.tone(8, 6, {surface: stone, tone: 1}); });
            """
        let folder = try GlyphToneBakeTests.folder(body)
        return try GlyphBake.theme(folder: folder.url)
    }

    @Test func aToneLayersRegionIsWhereItDraws() throws {
        let theme = try toneTheme()
        let options = Self.options(seconds: 0)
        let rect = try GlyphShot.rect("layer:patch", theme: theme, options: options, tick: 0, scale: 2)
        var bare = theme
        bare.stack.removeAll { if case .layer(let layer) = $0 { return layer.name == "patch" } else { return false } }
        let with = try GlyphShot.shot(theme: theme, options: options, signalsAt: 0, renderer: renderer).image
        let without = try GlyphShot.shot(theme: bare, options: options, signalsAt: 0, renderer: renderer).image
        var low = (x: Int.max, y: Int.max), high = (x: -1, y: -1)
        for i in 0..<(with.width * with.height) where with.pixels[(4 * i)..<(4 * i + 4)] != without.pixels[(4 * i)..<(4 * i + 4)] {
            low = (min(low.x, i % with.width), min(low.y, i / with.width))
            high = (max(high.x, i % with.width), max(high.y, i / with.width))
        }
        #expect(high.x >= 0, "the patch drew nothing")
        // Over what it draws, and not a glyph cell (4 pt, 8 px at most here) beyond.
        let slack = 8 * Int(GlyphShot.grid(theme: theme, options: options, scale: 2).fit.scale.rounded(.up))
        #expect(rect.x <= low.x && rect.y <= low.y && rect.x + rect.w > high.x && rect.y + rect.h > high.y, "\(rect) \(low) \(high)")
        #expect(low.x - rect.x <= slack && low.y - rect.y <= slack && rect.x + rect.w - 1 - high.x <= slack
            && rect.y + rect.h - 1 - high.y <= slack, "\(rect) \(low) \(high)")
    }

    @Test func aBoxRegionIsTheWindowsPixelsItNames() throws {
        let theme = Self.whole
        let options = Self.options(seconds: 0)
        #expect(try GlyphShot.rect("100,40,300,200", theme: theme, options: options, tick: 0, scale: 2)
            == PixelRect(x: 100, y: 40, w: 300, h: 200))
        // Clipped to the 1920 × 1200 frame like any other region.
        #expect(try GlyphShot.rect("1800,1100,500,500", theme: theme, options: options, tick: 0, scale: 2)
            == PixelRect(x: 1800, y: 1100, w: 120, h: 100))
        let refusal = #expect(throws: StudioError.self) {
            try GlyphShot.rect("2000,10,50,50", theme: theme, options: options, tick: 0, scale: 2)
        }
        #expect("\(refusal!)".contains("1920 × 1200"), "\(String(describing: refusal))")
    }

    @Test func theWindowRegionIsTheWholeFrame() throws {
        let options = Self.options(seconds: 0)
        #expect(try GlyphShot.rect("window", theme: Self.whole, options: options, tick: 0, scale: 2)
            == PixelRect(x: 0, y: 0, w: 1920, h: 1200))
    }

    @Test func aGlyphThemeRefusesManAndPlaceNamingItsLayers() throws {
        let theme = try toneTheme()
        for region in ["man", "place:home:10"] {
            let refusal = #expect(throws: StudioError.self) {
                try GlyphShot.rect(region, theme: theme, options: Self.options(seconds: 0), tick: 0, scale: 2)
            }
            let text = "\(refusal!)"
            #expect(text.contains("layer:<name>") && text.contains("no places") && text.contains("patch"), "\(text)")
        }
    }

    /// A PNG's pixels, as RGBA bytes in rows from the top.
    static func pixels(_ png: Data) throws -> [UInt8] {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return bytes
    }

    /// Runs a film of `tiny`, keeping what is written.
    static func film(_ film: GlyphFilm, options: ShotOptions) throws -> (frames: [(tick: Int, png: Data)], bakes: Int) {
        var written: [(tick: Int, png: Data)] = []
        let done = try GlyphShot.film(folder: tiny, options: options, film: film) { written.append(($0, $1)) }
        #expect(done.frames == written.count)
        return (written, done.bakes)
    }

    @Test func aFilmIsOneBakeAndEachFrameIsThatTicksShot() throws {
        // tiny's fish is a loop: each tick of the film shows another frame of it.
        let film = try Self.film(GlyphFilm(from: 0, to: 5.0 / 24), options: Self.options(seconds: 0))
        #expect(film.bakes == 1)
        #expect(film.frames.map(\.tick) == Array(0...5))
        var seen = Set<[UInt8]>()
        for frame in film.frames {
            let shot = try GlyphShot.png(folder: Self.tiny, options: Self.options(seconds: Double(frame.tick) / 24))
            let drawn = try Self.pixels(frame.png)
            #expect(drawn == (try Self.pixels(shot.png)), "tick \(frame.tick)")
            seen.insert(drawn)
        }
        // Not one picture six times: the loop moves.
        #expect(seen.count > 1)
    }

    /// A baked file is filmed as its folder is: `shot Samples/tree --film` and `shot <its .scene.bin> --film` over the
    /// same seconds, with no size given, write the same frames byte for byte. The file says its forms, so its window
    /// is the folder's; the bake goes to a scratch folder, never into the theme's.
    @Test func aBakedGlyphFileIsFilmedAsItsFolderIs() throws {
        let tree = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Samples/tree")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-file-film-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let file = scratch.appendingPathComponent("tree.scene.bin")
        let cache = scratch.appendingPathComponent("runs", isDirectory: true)
        let baked = try runTool(["bake", tree.path, "--out", file.path], limit: .seconds(120), cache: cache)
        #expect(baked.status == 0, "\(baked.stderr)")
        let film = ["--film", "--from", "0", "--to", "0.5"]
        let fromFolder = try runTool(
            ["shot", tree.path] + film + ["--out", scratch.appendingPathComponent("folder").path],
            limit: .seconds(120), cache: cache)
        #expect(fromFolder.status == 0, "\(fromFolder.stderr)")
        let fromFile = try runTool(
            ["shot", file.path] + film + ["--out", scratch.appendingPathComponent("file").path],
            limit: .seconds(120), cache: cache)
        #expect(fromFile.status == 0, "\(fromFile.stderr)")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: scratch.appendingPathComponent("folder").path))?
            .filter { $0.hasSuffix(".png") }.sorted() ?? []
        #expect(names.count == 13, "\(names)")
        let filed = (try? FileManager.default.contentsOfDirectory(atPath: scratch.appendingPathComponent("file").path))?
            .filter { $0.hasSuffix(".png") }.sorted() ?? []
        #expect(filed == names)
        for name in names where filed.contains(name) {
            let a = try Data(contentsOf: scratch.appendingPathComponent("folder/\(name)"))
            let b = try Data(contentsOf: scratch.appendingPathComponent("file/\(name)"))
            #expect(a == b, "\(name)")
        }
    }

    /// Fixture tiny. A film of `--from 1 --to 2 --every 2` shows the ticks `clip` shows over the same seconds.
    @Test func aFilmInSecondsHasAsManyFramesAsAClipOverTheSameSeconds() throws {
        var given = ["--film", "--from", "1", "--to", "2", "--every", "2", "--out", "x"]
        let film = try #require(try GlyphFilm.take(from: &given))
        #expect(given == ["--out", "x"])
        let clip = try GlyphStudio.clip(
            folder: Self.tiny, options: Self.options(seconds: 0), from: 1, to: 2, every: 2,
            out: FileManager.default.temporaryDirectory.appendingPathComponent("film-clip-\(UUID().uuidString)"))
        struct Ticks: Decodable { var ticks: [Int] }
        let ticks = try JSONDecoder().decode(Ticks.self, from: Data(clip.json.utf8)).ticks
        #expect(film.shown == ticks, "\(film.shown) \(ticks)")
        #expect(try Self.film(film, options: Self.options(seconds: 0)).frames.map(\.tick) == ticks)
    }

    /// A film's flags as `--film --from --to --every` give them: a span that runs backwards, `--every`, `--from` or
    /// `--to` without `--film`, a missing end, `--time` beside `--film` and a film of more frames than
    /// `GlyphFilm.longest` are refused before anything is drawn.
    @Test func aFilmsSecondsAreReadOrRefused() throws {
        var given = ["--film", "--from", "0", "--to", "0.5", "--every", "4", "--size", "full"]
        #expect(try GlyphFilm.take(from: &given)?.shown == [0, 4, 8, 12])
        #expect(given == ["--size", "full"])
        var none = ["--at", "2026-12-21T22:00"]
        #expect(try GlyphFilm.take(from: &none) == nil)
        for refused in [
            ["--film", "--from", "2", "--to", "1"], ["--film", "--from", "1"], ["--film", "--to", "1"],
            ["--every", "2"], ["--from", "1"], ["--to", "1"], ["--film", "--from", "0", "--to", "1", "--every", "0"],
            ["--film", "--from", "0", "--to", "1", "--time", "3"], ["--film", "--from", "-1", "--to", "1"],
            ["--film", "--from", "0", "--to", "\(GlyphFilm.longest / 24 + 1)"],
        ] {
            var arguments = refused
            #expect(throws: ShotOptionsError.self, "\(refused)") { try GlyphFilm.take(from: &arguments) }
        }
        // As many frames as a film may have is taken.
        var longest = ["--film", "--from", "0", "--to", "\(GlyphFilm.longest / 24 - 1)"]
        #expect(try GlyphFilm.take(from: &longest)?.shown.count == GlyphFilm.longest - 23)
    }

    @Test func theOldTickFormOfAFilmIsRefusedShowingTheNewOne() throws {
        var arguments = ["--film", "0:72", "--every", "4"]
        let refusal = #expect(throws: ShotOptionsError.self) { try GlyphFilm.take(from: &arguments) }
        #expect("\(refusal!)".contains("takes no value now") && "\(refusal!)".contains("--film --from <s> --to <s>"), "\(String(describing: refusal))")
    }

    /// Fixture tiny. A write that fails on the second frame leaves the first written, and the error names that tick.
    @Test func aFilmsFramesAreWrittenBeforeItEnds() throws {
        var written: [Int] = []
        struct Full: Error {}
        let refusal = #expect(throws: StudioError.self) {
            try GlyphShot.film(folder: Self.tiny, options: Self.options(seconds: 0), film: GlyphFilm(from: 0, to: 1, every: 3)) {
                tick, _ in
                if !written.isEmpty { throw Full() }
                written.append(tick)
            }
        }
        #expect(written == [0])
        #expect("\(refusal!)".contains("tick 3"), "\(String(describing: refusal))")
    }

    /// Fixture tiny. A film's first frame equals a shot at `--time <from>`. (That `--at` is the world at that frame is
    /// guarded by aFilmStartingJustBeforeAnEventPlaysIt, which tiny cannot show: it draws nothing of the date.)
    @Test func aFilmsFirstFrameIsTheShotAtItsFromSecond() throws {
        let film = try Self.film(GlyphFilm(from: 2, to: 2.25), options: Self.options(seconds: 0))
        let first = try #require(film.frames.first)
        let shot = try GlyphShot.png(folder: Self.tiny, options: Self.options(seconds: 2))
        #expect(try Self.pixels(first.png) == (try Self.pixels(shot.png)))
    }

    /// A theme written here with the event `owl` and a clip on it. A film that starts a second before the event comes
    /// plays it: a later frame shows what the first does not.
    @Test func aFilmStartingJustBeforeAnEventPlaysIt() throws {
        let body = """
            g.event("owl", {every: 240});
              g.clip("hoot", {seconds: 0.5, every: 4}, (f) => f.put(2, 2, {mark: "dot", ink: white})).on("owl");
            """
        let folder = try GlyphToneBakeTests.folder(body)
        let owl = GlyphTimedEvent(name: "owl", every: 240)
        // The first whole second at which the owl has come, found from the date alone.
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let came = try #require((0..<240).first { owl.stamp(at: base.addingTimeInterval(Double($0))) != owl.stamp(at: base) })
        let event = try #require(owl.stamp(at: base.addingTimeInterval(Double(came))))
        var options = Self.options(seconds: 0)
        options.at = event.addingTimeInterval(-1)
        var frames: [(tick: Int, png: Data)] = []
        _ = try GlyphShot.film(folder: folder.url, options: options, film: GlyphFilm(from: 1, to: 3, every: 4)) {
            frames.append(($0, $1))
        }
        // The world at the first frame is a second before the owl and at the last a second after it: both quiet, and
        // the owl in between.
        let pictures = try frames.map { try Self.pixels($0.png) }
        #expect(pictures.first == pictures.last)
        #expect(pictures.contains { $0 != pictures.first }, "no frame showed the owl")
    }

    @Test func aGlyphThemesShotTakesItsValues() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        func folder(column: String) throws -> ThemeFolder {
            try ThemeFolder(
                manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
                files: ["tiny.js": source.replacingOccurrences(
                    of: "  return g.doc();",
                    with: #"""
                      g.still("block", (f) => { for (let r = 8; r <= 10; r++) f.put(\#(column), r, {mark: "dot", size: 1, ink: white}); });
                      return g.doc();
                    """#)])
        }
        let valued = try folder(column: #"cozy.value("block.column", 2)"#)
        let written = try folder(column: "15")
        let options = Self.options(seconds: 0)
        let given = try GlyphShot.render(
            folder: valued.url, options: options, values: ["block.column": "15"], renderer: renderer)
        #expect(given == (try GlyphShot.render(folder: written.url, options: options, renderer: renderer)))
        #expect(given != (try GlyphShot.render(folder: valued.url, options: options, renderer: renderer)))
    }

    // MARK: The time-lapse (R18)

    /// A number the scene's state gives, `number:<name>=<value>`.
    static func number(_ name: String, in state: [String]) throws -> Double {
        let prefix = GlyphScene.numberPrefix + name + "="
        let text = try #require(state.first { $0.hasPrefix(prefix) }, "no \(name) in \(state)")
        return try #require(Double(text.dropFirst(prefix.count)))
    }

    /// How far apart two angles in degrees are, the short way round: 0 to 180.
    static func apart(_ a: Double, _ b: Double) -> Double { abs(remainder(a - b, 360)) }

    /// A theme whose only thing is a cloud the sun's longitude turns.
    static func sunTurned() throws -> ThemeFolder {
        try GlyphToneBakeTests.folder("""
            const camera = g.camera({eye: [0, 0, -10], look: [0, 0, 0], fov: 40});
              g.cloud("globe", {camera, sizeAt: 10}, (c) => { c.point(1, 0, 0, {ink: white, size: 1}); c.point(0, 1, 0, {ink: white, size: 1}); })
                .follows({what: "turn", of: "sunLongitude", line: [[-180, -180], [180, 180]]});
            """)
    }

    /// The film of `folder` over `ticks` as `shot --film` runs it (one bake, one run from the film's first second),
    /// each tick's `name` read from the scene's state as the frame is drawn.
    func filmed(_ folder: URL, _ flags: [String], ticks: [Int], number name: String) throws -> [Double] {
        var options = try ShotOptions.parse(flags + ["--size", "200x200"])
        options.seconds = 0
        let baked = try GlyphShot.baked(folder: folder, options: options, loopTicks: ticks.first!...ticks.last!)
        let run = try GlyphShotRun(theme: baked.theme, options: baked.options, signalsAt: 0)
        return try ticks.map { tick in
            _ = try run.draw(tick: tick, still: false, renderer: renderer)
            return try Self.number(name, in: run.scene.state(view: GlyphShotRun.view, frame: run.frame(tick)))
        }
    }

    /// A day in twenty seconds: filmed from midnight with a lapse of 4 320, the globe the sun turns has gone once
    /// round at second 20, and stands half a turn away at second 10.
    @Test func aDayInTwentySecondsTurnsTheWorldOnce() throws {
        let folder = try Self.sunTurned()
        let longitudes = try filmed(
            folder.url, ["--lapse", "4320", "--at", "2026-12-21T00:00", "--tz", "UTC"], ticks: [0, 240, 480],
            number: "sunLongitude")
        #expect(Self.apart(longitudes[2], longitudes[0]) < 0.5, "\(longitudes)")
        #expect(abs(Self.apart(longitudes[1], longitudes[0]) - 180) < 0.5, "\(longitudes)")
    }

    /// A given weather holds through a lapsed film: at a day in twenty seconds the world has passed six hours, past
    /// which a weather report goes stale, a little after second 5, and the sky the shot was given is still overcast
    /// at second 15.
    @Test func aLapsedFilmKeepsItsGivenWeather() throws {
        let folder = try Self.sunTurned()
        let covers = try filmed(
            folder.url,
            ["--lapse", "4320", "--at", "2026-12-21T00:00", "--tz", "UTC", "--weather", "61,8,12,100"],
            ticks: [0, 360], number: "cover")
        #expect(covers == [1, 1], "\(covers)")
    }

    /// The lapse speeds the world's clock only: tiny's fish, a loop of a second, shows the same frame half-way through
    /// it either way. (At a whole second the loop would stand at its start however fast its clock ran.)
    @Test func aLapseDoesNotSpeedALoop() throws {
        var lapsed = Self.options(seconds: 1.5)
        lapsed.lapse = 4320
        let plain = try GlyphShot.render(folder: Self.tiny, options: Self.options(seconds: 1.5), renderer: renderer)
        #expect(try GlyphShot.render(folder: Self.tiny, options: lapsed, renderer: renderer) == plain)
    }

    /// A month in a minute across the spring equinox: every frame's season lies within 0 to 360 and steps forward by
    /// less than a degree, through 360 to 0, never back.
    @Test func aLapseOverTheYearsTurnKeepsTheSeasonWhole() throws {
        let folder = try Self.sunTurned()
        let seasons = try filmed(
            folder.url, ["--lapse", "43200", "--at", "2026-03-20T00:00", "--tz", "UTC"], ticks: Array(0...72),
            number: "season")
        #expect(seasons.allSatisfy { (0..<360).contains($0) }, "\(seasons)")
        let steps = zip(seasons, seasons.dropFirst()).map { (($1 - $0) + 360).truncatingRemainder(dividingBy: 360) }
        #expect(steps.allSatisfy { $0 > 0 && $0 < 1 }, "\(steps)")
        // The equinox comes within the film: the season passes 360 to 0.
        #expect(zip(seasons, seasons.dropFirst()).contains { $0 > 359 && $1 < 1 }, "\(seasons)")
    }

    /// A lapse outside 1 to 86 400, or no number, is refused naming the flag (1 itself: `aLapseOfOneIsRefusedWhereverALapseIsTaken`); a moment's is refused naming its field.
    @Test func aLapseOutsideItsSpanIsRefusedByName() throws {
        for text in ["0", "86401", "abc"] {
            let error = #expect(throws: ShotOptionsError.self, "\(text)") { try ShotOptions.parse(["--lapse", text]) }
            #expect(error?.message.hasPrefix("--lapse: \(text)") == true, "\(String(describing: error))")
        }
        #expect(try ShotOptions.parse(["--lapse", "86400"]).lapse == 86400)
        let theme = try GlyphBake.theme(folder: Self.tiny, loopTicks: 0...0)
        for lapse in [0, 86401] as [Double] {
            let moment = Moment(name: "fast", at: "2026-12-21T01:00", lapse: lapse)
            let error = #expect(throws: StudioError.self) { try GlyphMomentRun(moment: moment, theme: theme, forms: [.strip]) }
            #expect(error?.message.hasPrefix("lapse: ") == true, "\(String(describing: error))")
            #expect(GlyphMoments.problems(moment, theme: theme).contains { $0.hasPrefix("lapse: ") })
        }
    }

    /// A moments file in a folder of its own, away from the fixture `tiny` (which has none): one moment `elsewhere`.
    private func momentsFile() throws -> (file: URL, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-moments-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("elsewhere.json")
        try Data(#"{"moments": [{"name": "elsewhere", "at": "2026-12-21T22:00", "steps": [{"at": 1, "do": "signal asking"}], "watch": {"from": 0, "to": 2}}]}"#.utf8).write(to: file)
        return (file, folder)
    }

    @Test func aGlyphLookDrawsAMomentFromAnotherFile() throws {
        let (file, folder) = try momentsFile()
        let out = folder.appendingPathComponent("out")
        defer { try? FileManager.default.removeItem(at: folder) }
        let look = try GlyphStudio.look(folder: Self.tiny, moment: "elsewhere", moments: file, tick: 30, out: out)
        #expect(look.text.contains("landed: tick 30"), "\(look.text)")
        #expect(look.text.contains("of elsewhere"), "\(look.text)")
        let clip = try GlyphStudio.clip(folder: Self.tiny, moment: "elsewhere", moments: file, every: 12, out: out)
        #expect(clip.text.contains("the moment elsewhere"), "\(clip.text)")
    }

    @Test func aGlyphLookNamesTheFileItDidNotFindTheMomentIn() throws {
        let (file, folder) = try momentsFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            _ = try GlyphStudio.look(folder: Self.tiny, moment: "missing", moments: file, tick: 0, out: folder.appendingPathComponent("out"))
            Issue.record("a moment the file does not hold was drawn")
        } catch {
            #expect("\(error)".contains(file.path), "\(error)")
        }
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
            folder: Self.dense, options: try ShotOptions.parse(["--size", "1512x982", "--time", "0"]), out: out)
        #expect(full.text.contains("scale 1.5, density 1.5"), "\(full.text)")
        #expect(full.text.contains("the text to 1000 pt"), "\(full.text)")
    }

    @Test func theStudiosTextEdgeIsTheAppsInEveryWindow() throws {
        // The app's edges, read through its remote at the stop of step 3a with the default font: 120 columns end at
        // 1 000 pt and 80 at 680 (the studio had said 1 010 for the first).
        for (w, h, app) in [(960, 600, 720.0), (1200, 900, 840), (960, 900, 680), (2560, 1440, 1000), (1512, 982, 1000),
                            (2000, 600, 1000), (1000, 600, 760)] {
            let size = ["\(w)x\(h)"]
            #expect(try GlyphMoments.window(Moment(name: "m", sizes: size), forms: [.strip]).textRight == app, "\(w) × \(h)")
            #expect(
                try GlyphMoments.window(Moment(name: "m", sizes: size, textRight: .at(500)), forms: [.strip]).textRight == 500)
            #expect(
                try GlyphMoments.window(Moment(name: "m", sizes: size, textRight: Moment.TextRight.none), forms: [.strip])
                    .textRight == nil)
        }
        // A scene of the old kind: 720 at 960 × 600, 1010 at full, none in a window of another size.
        #expect(StudioRun.textRight(width: 960, height: 600, given: nil) == 720)
        #expect(StudioRun.textRight(width: 1512, height: 982, given: nil) == 1010)
        #expect(StudioRun.textRight(width: 1200, height: 900, given: nil) == nil)
    }

    /// A copy of a fixture with a moments file of one moment, `held`, on a still second.
    private func themeWithMoment(_ fixture: String) throws -> ThemeFolder {
        let root = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/\(fixture)")
        let source = try String(contentsOf: root.appendingPathComponent("\(fixture).js"), encoding: .utf8)
        return try ThemeFolder(
            manifest: try String(contentsOf: root.appendingPathComponent("manifest.json"), encoding: .utf8),
            files: [
                "\(fixture).js": source,
                "moments.json": #"{"moments": [{"name": "held", "at": "2026-12-21T22:00", "watch": {"from": 0, "to": 1}}]}"#,
            ])
    }

    @Test func aGlyphMomentLookedAtInFullScreenIsDrawnInFullScreensSizeAndDensity() throws {
        let folder = try themeWithMoment("dense")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-full-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let small = try GlyphStudio.look(folder: folder.url, moment: "held", tick: 0, out: out.appendingPathComponent("small"))
        #expect(small.text.contains("density 1,"), "\(small.text)")
        let full = try GlyphStudio.look(
            folder: folder.url, moment: "held", tick: 0, size: "full", out: out.appendingPathComponent("full"))
        // The density the full window asks for, which the 960 × 600 window does not.
        let text = StudioRun.textRight(
            width: ShotOptions.fullSize.width, height: ShotOptions.fullSize.height, given: nil, glyphs: true)
        let desired = GlyphFit.desired(
            width: Double(ShotOptions.fullSize.width), height: Double(ShotOptions.fullSize.height), textRight: text)
        let picked = GlyphFit.density(desired: desired, of: [1, 1.5])
        #expect(picked == 1.5)
        #expect(full.text.contains("density 1.5,"), "\(full.text)")
        // The frame is two pixels a point of the full window, written at one a point as it is over a picture's side.
        let whole = try Self.pixels(Data(contentsOf: out.appendingPathComponent("full/whole.png")))
        #expect(whole.count == ShotOptions.fullSize.width * ShotOptions.fullSize.height * 4)
        let core = try #require(full.pictures.first { $0.kind == "zoom" }?.rect)
        #expect(core.maxY <= 2 * ShotOptions.fullSize.height && core.maxX == 2 * ShotOptions.fullSize.width, "\(core)")
    }

    @Test func aGlyphMomentsZoomIsTheBoxItNames() throws {
        let folder = try themeWithMoment("tiny")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("glyph-zoom-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let look = try GlyphStudio.look(
            folder: folder.url, moment: "held", tick: 0, size: "960x600", zoom: "1700,100,120,80@3", out: out)
        let zoom = try #require(look.pictures.first { $0.path.hasSuffix("zoom-2.png") })
        #expect(zoom.rect == PixelRect(x: 1700, y: 100, w: 120, h: 80) && zoom.scale == 3, "\(zoom)")
        // The box × the scale, and the ruler's band at the left and the top.
        let drawn = try Self.size(of: Data(contentsOf: out.appendingPathComponent("zoom-2.png")))
        #expect(drawn.width == 120 * 3 + Pictures.rulerBand && drawn.height == 80 * 3 + Pictures.rulerBand, "\(drawn)")
        // The region's own zoom is still there beside it.
        #expect(look.pictures.contains { $0.path.hasSuffix("zoom-1.png") })
        #expect(throws: StudioError.self) {
            try GlyphStudio.look(
                folder: folder.url, moment: "held", tick: 0, size: "960x600", zoom: "1700,100,120,80", out: out)
        }
    }

    @Test func aGivenTextEdgeStandsOverTheMomentsAndTheWindowsOwn() throws {
        let moment = Moment(name: "m", sizes: ["960x600"])
        let theme = try GlyphBake.theme(folder: Self.tiny)
        #expect(try GlyphMomentRun(moment: moment, theme: theme, forms: [.strip]).textRight
            == StudioRun.textRight(width: 960, height: 600, given: nil, glyphs: true))
        #expect(try GlyphMomentRun(moment: moment, theme: theme, textRight: .at(500), forms: [.strip]).textRight == 500)
        let sized = try GlyphMomentRun(moment: moment, theme: theme, size: "1200x900", forms: [.strip])
        #expect(sized.width == 1200 && sized.height == 900)
    }

    /// A moment gives the world; a shot's `--at` with it is refused, naming it, whatever else is given.
    @Test func aGlyphMomentStillRefusesTheWorldsFlags() throws {
        let folder = try themeWithMoment("tiny")
        let run = try runTool([
            "look", folder.url.path, "--moment", "held", "--size", "full", "--at", "2026-12-21T22:00",
            "--out", folder.url.appendingPathComponent("out").path,
        ])
        #expect(run.status == 2, "\(run.stderr)")
        #expect(run.stderr.contains("give no shot's flags with it (--at)"), "\(run.stderr)")
        #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("out").path))
    }

    /// A PNG's size in pixels.
    static func size(of png: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return (image.width, image.height)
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

    // MARK: what

    /// `tiny` with one more still, `under`, whose dim dots lie beneath the question's white ones (rows 2 to 4) while
    /// the agent asks, and a moment `asked` that makes it ask.
    private func themeAsked() throws -> ThemeFolder {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let marker = "  // The question:"
        let under = """
              g.still("under", (f) => { for (let r = 2; r <= 4; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: "dot", size: 1, ink: dim}); }).when("asking");

            """
        #expect(source.contains(marker))
        return try ThemeFolder(
            manifest: try String(contentsOf: Self.tiny.appendingPathComponent("manifest.json"), encoding: .utf8),
            files: [
                "tiny.js": source.replacingOccurrences(of: marker, with: under + marker),
                "moments.json": #"{"moments": [{"name": "asked", "at": "2026-12-21T22:00", "steps": [{"at": 0.2, "do": "signal asking"}], "watch": {"from": 0, "to": 2}}]}"#,
            ])
    }

    /// The window's pixel at the middle of a layer's box on tick 30 of `asked`.
    private func middle(of layer: String, in folder: URL) throws -> (x: Int, y: Int) {
        let found = try GlyphMoments.find("asked", folder: folder)
        let theme = try GlyphBake.theme(
            folder: folder, loopTicks: 30...30, wanted: GlyphMoments.wanted(found, size: "960x600", forms: [.strip]))
        let run = try GlyphMomentRun(
            moment: try GlyphMoments.resolve("asked", folder: folder, theme: theme), theme: theme, size: "960x600",
            forms: [.strip])
        let rect = try GlyphShot.rect("layer:\(layer)", theme: theme, options: run.options, tick: 30, scale: GlyphShot.scale)
        return (rect.x + rect.w / 2, rect.y + rect.h / 2)
    }

    @Test func whatAtAPointOfAGlyphThemeNamesTheLayersFrontToBack() throws {
        let folder = try themeAsked()
        let at = try middle(of: "lit", in: folder.url)
        let what = try GlyphStudio.what(folder: folder.url, moment: "asked", tick: 30, size: "960x600", at: at)
        let names = what.text.split(separator: "\n").filter { $0.hasPrefix("layer ") }.map { $0.split(separator: " ")[1] }
        #expect(names == ["lit", "under"], "\(what.text)")
        // The question's white dots hide the dim ones under them: only the front one changes the frame.
        let lines = what.text.split(separator: "\n")
        #expect(lines.first { $0.hasPrefix("layer lit") }?.contains("changes the frame here") == true, "\(what.text)")
        #expect(lines.first { $0.hasPrefix("layer under") }?.contains("buried here") == true, "\(what.text)")
        // A point the question does not reach, on the pad's own rows, names the pad alone and not the question.
        let pad = try middle(of: "pad", in: folder.url)
        let beside = try GlyphStudio.what(folder: folder.url, moment: "asked", tick: 30, size: "960x600", at: pad)
        #expect(beside.text.contains("layer pad") && !beside.text.contains("layer lit"), "\(beside.text)")
        // Before the question is asked, the same point has neither.
        let before = try GlyphStudio.what(folder: folder.url, moment: "asked", tick: 0, size: "960x600", at: at)
        #expect(!before.text.contains("layer lit") && !before.text.contains("layer under"), "\(before.text)")
    }

    @Test func whatPixelsOfAGlyphLayerIsItsBoxAsText() throws {
        let folder = try themeAsked()
        let what = try GlyphStudio.what(folder: folder.url, moment: "asked", tick: 30, size: "960x600", pixels: "layer:pad")
        let found = try GlyphMoments.find("asked", folder: folder.url)
        let theme = try GlyphBake.theme(
            folder: folder.url, loopTicks: 30...30, wanted: GlyphMoments.wanted(found, size: "960x600", forms: [.strip]))
        let run = try GlyphMomentRun(
            moment: try GlyphMoments.resolve("asked", folder: folder.url, theme: theme), theme: theme, size: "960x600",
            forms: [.strip])
        let box = try GlyphShot.rect("layer:pad", theme: theme, options: run.options, tick: 30, scale: GlyphShot.scale)
        #expect(what.text.contains("box x \(box.x) y \(box.y), \(box.w) × \(box.h)"), "\(what.text)")
        // The grid is the box's rows, each as wide as the box, and only the pad's own dots are in it.
        let json = try #require(JSONSerialization.jsonObject(with: Data(what.json.utf8)) as? [String: Any])
        let rows = try #require(json["rows"] as? [String])
        #expect(rows.count == box.h && rows.allSatisfy { $0.count == box.w }, "\(what.text)")
        // Nothing of the question or the fish is in it: the pad's dim dots are the lightest thing.
        #expect(what.text.contains("lightest #1c2a22"), "\(what.text)")
        // Its man is not an engine man, and a glyph theme has no rows or rests to give.
        #expect(throws: StudioError.self) {
            try GlyphStudio.what(folder: folder.url, moment: "asked", tick: 30, pixels: "man")
        }
    }

    @Test func whatRowAndRestsAreRefusedForAGlyphThemeSayingSo() throws {
        let folder = try themeAsked()
        for (flag, value, said) in [("--row", "tiny.js:3", "--row is not for a glyph theme"), ("--rests", "man", "--rests is not for a glyph theme")] {
            let run = try runTool(["what", folder.url.path, "--moment", "asked", flag, value])
            #expect(run.status == 2 && run.stderr.contains(said), "\(run.stderr)")
        }
    }
}
