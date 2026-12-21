import CozyCore
import Foundation
import Metal
import SceneEngine
import Testing
@testable import ThemeKit

/// The sample scenes (Samples/), drawn for the tests, the studio and the cost cases rather than for the app: each bakes,
/// fits every cap, and passes its check, its own moments of the question and the urgency included.
@Suite struct SampleTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let glade = repo.appendingPathComponent("Samples/glade")

    @Test func theGladeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.glade)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.glade).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let tree = repo.appendingPathComponent("Samples/tree")

    /// The turning conifer of light, the step's sample of a point cloud: it bakes, its clouds fit the clouds' caps and
    /// every other, and it passes its check, the question and the urgency in its own moments included.
    @Test func theTreeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.tree)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.tree).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let path = repo.appendingPathComponent("Samples/path")

    /// The path into a wood, seen by a camera that walks up it and back, the step's sample of clouds that share one
    /// camera and of the fill's cap: it bakes, its clouds fit the clouds' caps, the area among them, and every other,
    /// and it passes its check, the question and the urgency in its own moments included.
    @Test func thePathBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.path)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.path).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let gorge = repo.appendingPathComponent("Samples/gorge")

    /// The gorge at night, the step's sample of a world of letters: a wall whose characters are picked by the shape of
    /// its light, a heron in fine free marks, and a question that flips in over the wall as a split-flap. Its density 1
    /// bakes within the bake's budget, fits every cap, and passes its check in that density alone (its 1.5 is baked
    /// and checked whole from the command line, R13), the question and the urgency in its own moments included.
    @Test func theGorgeBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.gorge)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.gorge.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["asking", "urgent"]).isSubset(of: named), "the moments the check holds: \(named)")
        let fails = try GlyphCheck.run(folder: Self.gorge, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let moss = repo.appendingPathComponent("Samples/moss")

    /// The moss at night, the step's sample of a hard ground: a whole scene in 2 pt cells, a pixel a cell, lit by its
    /// own glowing plants through the glow's two reaches. Its density 1 bakes within the bake's budget, fits every cap,
    /// and passes its check in that density alone (its 1.5 is baked and checked whole from the command line, R13), the
    /// question and the urgency in its own moments included.
    @Test func theMossBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.moss)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.moss.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["asking", "urgent"]).isSubset(of: named), "the moments the check holds: \(named)")
        let fails = try GlyphCheck.run(folder: Self.moss, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let spruce = repo.appendingPathComponent("Samples/spruce")

    /// The spruce at night, the step's sample of a cloud gathered into characters: a conifer of points turning under a
    /// light that does not turn, each cell the character its nearest point's light has on a ramp. Its density 1 bakes
    /// within the bake's budget, fits every cap, and passes its check in that density alone (its 1.5 is baked and
    /// checked whole from the command line, R13), the question and the urgency in its own moments included.
    @Test func theSpruceBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.spruce)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.spruce.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["asking", "urgent"]).isSubset(of: named), "the moments the check holds: \(named)")
        let fails = try GlyphCheck.run(folder: Self.spruce, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let cliffhut = repo.appendingPathComponent("Samples/cliffhut")

    /// The cliff hut under the northern lights, the pass's sample scene of letters in materials: logs, boards, snow,
    /// stone, needles, far fells and windows each in characters of their own, each solid with a body, the aurora behind
    /// the written and the smoke and glitter over it. Its density 1 bakes within the bake's budget, fits every cap, and
    /// passes its check in that density alone (its 1.5 is baked and checked whole from the command line, R12); its
    /// moments hold the three lights it is judged in and the question and the urgency the check holds.
    @Test func theCliffHutBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.cliffhut)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.cliffhut.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        #expect(Set(["night", "dusk", "day", "asking", "urgent"]).isSubset(of: named), "the moments: \(named)")
        let fails = try GlyphCheck.run(folder: Self.cliffhut, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let caps = repo.appendingPathComponent("Samples/caps-1")

    /// The scene the step's cost is measured on stands at its caps: the stack, the cells and free marks a frame, the
    /// free grains and the free marks' and grains' area each at 95 % of its cap or over, and nothing over a cap, so
    /// what it costs is what the heaviest theme the reader takes could cost.
    @Test func theSceneAtTheCapsStandsAtThem() throws {
        let theme = try GlyphBake.theme(folder: Self.caps)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let over = uses.filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let held = ["stack entries", "cells a frame", "free grains", "free marks' area a frame"]
        let short = held.compactMap { name -> String? in
            guard let use = uses.first(where: { $0.name == name }) else { return "\(name): not counted" }
            return Double(use.used) >= 0.95 * Double(use.cap) ? nil : "\(name) \(use.used)/\(use.cap)"
        }
        #expect(short.isEmpty, "under 95 % of the cap: \(short)")
    }

    static let capsChars = repo.appendingPathComponent("Samples/caps-chars")

    /// The scene the gather in characters' own time is read on stands at half the gather's cap, which clouds in
    /// characters and in tone share: its points in clouds in characters at 95 % of half the cap or over, nothing over
    /// a cap, and its check passes in density 1 (its 1.5 is baked and checked whole from the command line, R12), the
    /// question and the urgency in its own moments included. `caps-tone` carries the whole shared cap.
    @Test func theSceneOfTheGatherInCharactersStandsAtHalfTheSharedCap() throws {
        let theme = try GlyphBake.theme(folder: Self.capsChars)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let over = uses.filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let use = try #require(uses.first { $0.name == "points gathered" })
        #expect(use.cap == GlyphCaps.charCloudPoints)
        #expect(Double(use.used) >= 0.95 * Double(use.cap / 2), "\(use.used)/\(use.cap)")
        let fails = try GlyphCheck.run(folder: Self.capsChars, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let capsTone = repo.appendingPathComponent("Samples/caps-tone")

    /// The scene the tone's own time is read on stands at the tone's caps: its tone loops lay exactly the tone cells a
    /// frame may hold, and its turning cloud in tone exactly the points gathered may hold, nothing is over a cap, and
    /// its check passes in density 1 (its 1.5 is baked and checked whole from the command line, R29), the question and
    /// the urgency in its own moments included.
    @Test func theCapsSceneInToneStandsAtItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.capsTone)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let over = uses.filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let short = ["tone cells a frame", "points gathered"].compactMap { name -> String? in
            guard let use = uses.first(where: { $0.name == name }) else { return "\(name): not counted" }
            return use.used == use.cap ? nil : "\(name) \(use.used)/\(use.cap)"
        }
        #expect(short.isEmpty, "not at the cap: \(short)")
        let fails = try GlyphCheck.run(folder: Self.capsTone, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    /// The tone's caps scene at the caps the earth's engine raised: its check passes in density 1, its tone loops lay the
    /// tone cells a frame may hold, and its theme holds every surface a theme may have, the column's bands past the
    /// 32nd among them in its points and in its loop's tone cells.
    @Test func capsToneStandsAtTheNewCaps() throws {
        let theme = try GlyphBake.theme(folder: Self.capsTone)
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let surfaces = try #require(uses.first { $0.name == "surfaces" })
        #expect(surfaces.used == surfaces.cap && surfaces.cap == GlyphCaps.surfaces, "\(surfaces.used)/\(surfaces.cap)")
        let fails = try GlyphCheck.run(folder: Self.capsTone, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    // MARK: The globe, the earth's engine's test case

    static let globe = repo.appendingPathComponent("Samples/globe")

    /// The globe bakes in both its forms, the strip's and the screen's, each within every cap of its own canvas, and
    /// passes its check in both, its moments in either form included.
    @Test func theGlobeHoldsToItsCapsAndItsCheckInBothForms() throws {
        let made = try GlyphBake.made(folder: Self.globe)
        #expect(Set(made.themes.keys) == [.strip, .screen], "forms: \(made.themes.keys)")
        for (form, themes) in made.themes {
            for theme in themes {
                let file = try GlyphFile.write(theme)
                let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
                #expect(over.isEmpty, "\(form): over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
            }
        }
        let fails = try GlyphCheck.run(folder: Self.globe).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    /// The globe's screen form over a whole screen with no text, from `at` (Stockholm) with the shot's `flags` beside,
    /// baked for `ticks`, and a run of it as `shot --film` runs one, and a second run of the same bake for reading
    /// revisions apart from the drawing.
    static func globeRuns(at: String, _ flags: [String] = [], ticks: ClosedRange<Int>) throws
        -> (drawn: GlyphShotRun, read: GlyphShotRun, theme: GlyphTheme)
    {
        var options = try ShotOptions.parse(["--at", at, "--size", "full", "--text-right", "none"] + flags)
        options.seconds = 0
        let baked = try GlyphShot.baked(folder: Self.globe, options: options, loopTicks: ticks)
        #expect(baked.theme.canvas.form == .screen)
        return (
            try GlyphShotRun(theme: baked.theme, options: baked.options, signalsAt: 0),
            try GlyphShotRun(theme: baked.theme, options: baked.options, signalsAt: 0), baked.theme
        )
    }

    /// A number the scene's state gives on the run's `tick`.
    static func number(_ name: String, _ run: GlyphShotRun, tick: Int) throws -> Double {
        try GlyphShotTests.number(name, in: run.scene.state(view: GlyphShotRun.view, frame: run.frame(tick)))
    }

    /// The colours a surface's ramp lays: the inks of the surface the first point of the cloud `layer` is drawn in.
    static func colours(ofCloud layer: String, in theme: GlyphTheme) throws -> Set<RGB> {
        let cloud = try #require(theme.layers.first { $0.name == layer })
        let surface = GlyphCloudPoint.at(0, in: cloud.cells, inTone: true).material
        return Set(theme.surfaces[surface].ramp.map { theme.inks.stops[0].colours[$0] })
    }

    static func colour(_ image: RGBAImage, _ x: Int, _ y: Int) -> RGB {
        let i = 4 * (y * image.width + x)
        return RGB(r: image.pixels[i], g: image.pixels[i + 1], b: image.pixels[i + 2])
    }

    /// Where a canvas point of the screen form lands in an image of `scale` pixels a point: the globe's centre is the
    /// canvas's focus, and the canvas is laid round it at the window's fit.
    static func pixel(_ point: (x: Double, y: Double), theme: GlyphTheme, run: GlyphShotRun, scale: Int) throws
        -> (x: Double, y: Double)
    {
        let grid = GlyphShot.grid(theme: theme, options: run.options, scale: scale)
        let focus = try #require(grid.focus)
        let width = Double(theme.canvas.columns * theme.canvas.cell.width)
        let height = Double(theme.canvas.rows * theme.canvas.cell.height)
        let x = focus.x + (point.x - width / 2) * grid.fit.scale, y = focus.y + (point.y - height / 2) * grid.fit.scale
        return (x * Double(scale), y * Double(scale))
    }

    /// In December at noon UTC nothing moves by the clock: two seconds of the film are one picture, and the moving
    /// frame's revision stands from the first tick to the last, so the app draws the globe once.
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func theGlobeRestsWhenNothingAsks() throws {
        let renderer = try SceneRenderer.make()
        let runs = try Self.globeRuns(at: "2026-12-21T13:00", ticks: 0...48)
        let first = try runs.drawn.draw(tick: 0, still: false, renderer: renderer)
        var differ: [Int] = []
        for tick in 1...48 where try runs.drawn.draw(tick: tick, still: false, renderer: renderer) != first {
            differ.append(tick)
        }
        #expect(differ.isEmpty, "ticks whose picture is not the first's: \(differ)")
        let revisions = (0...48).map { runs.read.scene.revision(layer: 0, frame: runs.read.frame($0)) }
        #expect(revisions[0] != nil && Set(revisions).count == 1, "\(Set(revisions).count) revisions over 49 ticks")
    }

    /// While the question's loop of light goes round, the globe's scene is drawn again on every tick.
    @Test func theGlobeIsDrawnEveryTickWhileTheQuestionPlays() throws {
        let runs = try Self.globeRuns(at: "2026-12-21T13:00", ["--signals", "asking"], ticks: 0...48)
        let revisions = (0...48).map { runs.read.scene.revision(layer: 0, frame: runs.read.frame($0)) }
        let behind = revisions.enumerated().filter { $0.element != $0.offset }.map(\.offset)
        #expect(behind.isEmpty, "ticks not drawn anew: \(behind)")
    }

    /// A day in twenty seconds turns the globe once under the sun. The graticule looks the same every 15°, so the
    /// turn is told by the marked lines and the sea. The frames at 0 and 20 s agree but for the day's own drift of the
    /// sun, a step or two of a sixteenth of a degree (measured: 1.9 % of the disc's pixels in another of the globe's
    /// surfaces, 93 % of the marked pixels where they were): under 3 % of the disc's pixels differ in surface, a meteor
    /// that falls in the day aside, and 85 % or more of the marked pixels stand where they stood. At 10 s the prime
    /// meridian, which stood near the middle at 0 s, has gone round to the far side, leaving the marked surface the
    /// equator's alone (under two thirds of what it was), and the tone cell at the sphere's centre is the sea's.
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func theGlobeTurnsOnceInADay() throws {
        let renderer = try SceneRenderer.make()
        let runs = try Self.globeRuns(at: "2026-12-21T17:30", ["--lapse", "4320"], ticks: 0...480)
        let start = try runs.drawn.draw(tick: 0, still: false, renderer: renderer)
        let half = try runs.drawn.draw(tick: 240, still: false, renderer: renderer)
        let whole = try runs.drawn.draw(tick: 480, still: false, renderer: renderer)
        let centre = try Self.pixel(
            (Double(runs.theme.canvas.columns * runs.theme.canvas.cell.width) / 2,
             Double(runs.theme.canvas.rows * runs.theme.canvas.cell.height) / 2),
            theme: runs.theme, run: runs.drawn, scale: GlyphShot.scale)
        // Each pixel of the disc (within 95 % of the sphere's 100 pt of its centre, two pixels a point) told by the
        // surface whose colours it has: the sea, the graticule or the marked lines.
        let globe = try #require(runs.theme.layers.first { $0.name == "globe" })
        var told: [RGB: Int] = [:]
        for k in 0..<(globe.cells.count / GlyphCloudPoint.bytes) {
            let surface = GlyphCloudPoint.at(k, in: globe.cells, inTone: true).material
            for ink in runs.theme.surfaces[surface].ramp { told[runs.theme.inks.stops[0].colours[ink]] = surface }
        }
        let sea = try Self.colours(ofCloud: "globe", in: runs.theme)
        // The globe's three surfaces were made sea, graticule, marked lines: the marked lines' is the last.
        #expect(Set(told.values).count == 3, "the globe's surfaces: \(Set(told.values))")
        let marked = try #require(Set(told.values).max())
        let radius = 95.0 * Double(GlyphShot.scale)
        func disc(_ each: (Int, Int) -> Void) {
            for y in Int(centre.y - radius)...Int(centre.y + radius) {
                for x in Int(centre.x - radius)...Int(centre.x + radius)
                where hypot(Double(x) + 0.5 - centre.x, Double(y) + 0.5 - centre.y) < radius { each(x, y) }
            }
        }
        func apart(_ a: RGBAImage, _ b: RGBAImage) -> Double {
            var differ = 0, total = 0
            disc { x, y in
                guard let one = told[Self.colour(a, x, y)], let other = told[Self.colour(b, x, y)] else { return }
                total += 1
                if one != other { differ += 1 }
            }
            return Double(differ) / Double(max(total, 1))
        }
        func markedPixels(_ image: RGBAImage) -> Set<Int> {
            var found = Set<Int>()
            disc { x, y in if told[Self.colour(image, x, y)] == marked { found.insert(y * image.width + x) } }
            return found
        }
        let before = markedPixels(start), after = markedPixels(whole), across = markedPixels(half)
        #expect(apart(start, whole) < 0.03, "a day apart: \(apart(start, whole))")
        let stayed = Double(before.intersection(after).count) / Double(max(before.count, 1))
        #expect(stayed >= 0.85, "of the marked pixels at 0 s, \(stayed) are marked at 20 s")
        #expect(
            Double(across.count) < 2.0 / 3 * Double(before.count),
            "marked pixels at 0 s: \(before.count), at 10 s: \(across.count)")
        let middle = Self.colour(half, Int(centre.x), Int(centre.y))
        #expect(sea.contains(middle), "the centre at 10 s is \(middle), not one of the sea's \(sea)")
    }

    /// In December at noon UTC the place's rider stands where `g.project` puts the place's latitude and longitude on
    /// the globe as it is turned then: the source's own camera, the place's tilt and the sum of the place's turn and
    /// the globe's (the sun's longitude through the globe's line), within a point and a half.
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func thePlaceRidesTheGlobe() throws {
        let renderer = try SceneRenderer.make()
        let runs = try Self.globeRuns(at: "2026-12-21T13:00", ticks: 24...24)
        let image = try runs.drawn.draw(tick: 24, still: false, renderer: renderer)
        let sun = try Self.number("sunLongitude", runs.read, tick: 24)
        let latitude = try Self.number("placeLatitude", runs.read, tick: 24)
        let longitude = try Self.number("placeLongitude", runs.read, tick: 24)
        // g.project's place, run in the sandbox on the globe's own source in its screen form.
        let source = try String(contentsOf: Self.globe.appendingPathComponent("globe.js"), encoding: .utf8)
        let make = """
            function make() {
              const g = cozy.glyphs(GLOBE);
              const v = view(g);
              const [a, b] = TURN_LINE, sun = \(sun);
              const turn = a[1] + (sun - a[0]) * (b[1] - a[1]) / (b[0] - a[0]);
              return g.project(v.camera, onSphere(0, 0, PLACE_LIFT), {tilt: \(latitude), turn: \(longitude) + turn});
            }
            """
        let library = try #require(Bake.library)
        let form = (name: "form.js", source: Bake.constantScript("COZY_GLYPH_FORM", "\"screen\""))
        let scripts = [library[0], form, library[1], (name: "globe.js", source: source), (name: "make.js", source: make)]
        let out = try JSSandbox(budget: JSBudget()).run(scripts: scripts, call: "make", argument: "{}").json
        let p = try #require(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Double], "\(out)")
        let projected = try Self.pixel(
            (try #require(p["x"]), try #require(p["y"])), theme: runs.theme, run: runs.drawn, scale: GlyphShot.scale)
        // The rider's pixels, its surface's colours, and where they stand.
        let place = try Self.colours(ofCloud: "place", in: runs.theme)
        var sum = (x: 0.0, y: 0.0), count = 0
        for y in 0..<image.height {
            for x in 0..<image.width where place.contains(Self.colour(image, x, y)) {
                sum = (sum.x + Double(x) + 0.5, sum.y + Double(y) + 0.5)
                count += 1
            }
        }
        #expect(count > 0, "no pixel of the place's rider")
        let seen = (x: sum.x / Double(max(count, 1)), y: sum.y / Double(max(count, 1)))
        let off = hypot(seen.x - projected.x, seen.y - projected.y) / Double(GlyphShot.scale)
        #expect(off < 1.5, "the rider at \(seen), g.project's place at \(projected): \(off) pt apart")
    }

    static let signals = repo.appendingPathComponent("Samples/signals")

    /// The board that shows every signal by itself, a test piece and no theme: it bakes, fits its caps, and passes its
    /// check, each of its moments held to what it must and must never show: a failed turn apart from a finish, the
    /// limit with a reset known apart from one nobody knows, a stall, the plan and a step of it done, the sessions by
    /// what they do, the background tasks, and the flashes of an interruption and of a session that went on.
    @Test func theSignalsBoardShowsEverySignalByItselfAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.signals)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let moments = try JSONSerialization.jsonObject(
            with: Data(contentsOf: Self.signals.appendingPathComponent("moments.json"))) as? [String: Any]
        let named = (moments?["moments"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let board = [
            "failed", "done-not-failed", "limited-45", "limited-unknown", "stalled", "plan-2-of-5", "plan-step-done",
            "sessions-3-one-asks", "background-2", "interrupted", "resumed", "fails-in-a-tab",
        ]
        #expect(Set(board).isSubset(of: named), "the board's moments: \(named)")
        let fails = try GlyphCheck.run(folder: Self.signals).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }

    static let tarn = repo.appendingPathComponent("Samples/tarn")

    /// The tarn among boulders under a low mist, the sample of drawing in tone: its density 1 bakes, every tone loop's
    /// frames stay within the tone cells a frame may hold and nothing else is over a cap, and its check passes in that
    /// density (its 1.5 is baked and checked whole from the command line, R29), its own moments of the question and the
    /// urgency in night, dusk and day and of a full and a new moon included.
    @Test func theTarnBakesFitsItsCapsAndPassesItsCheck() throws {
        let theme = try GlyphBake.theme(folder: Self.tarn)
        let file = try GlyphFile.write(theme)
        let over = GlyphCaps.use(of: theme, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
        let fails = try GlyphCheck.run(folder: Self.tarn, densities: [1]).filter { $0.severity == .fail }
        #expect(fails.isEmpty, "fails: \(fails.map { "\($0.rule): \($0.detail)" })")
    }
}
