import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A glyph theme written against cozy.glyphs, baked to format 2: the fixture `tiny` (Fixtures/glyphs/tiny).
@Suite struct GlyphBakeTests {
    static let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    static let baked = try! GlyphBake.theme(folder: tiny)

    static func layer(_ name: String, in theme: GlyphTheme) throws -> GlyphLayer {
        try #require(theme.layers.first { $0.name == name })
    }

    /// The bytes of frame `index`'s cells.
    static func cells(of layer: GlyphLayer, frame index: Int) -> Data {
        let frame = layer.frames[index]
        let start = layer.cells.startIndex + frame.first * GlyphCell.bytes
        return layer.cells[start..<(start + frame.cells * GlyphCell.bytes)]
    }

    @Test func theSameSourceBakesToTheSameBytes() throws {
        let one = try ThemeFolder(manifest: "{}", files: [:])
        let two = try ThemeFolder(manifest: "{}", files: [:])
        let first = try GlyphBake.bake(folder: Self.tiny, out: one.url.appendingPathComponent("tiny.scene.bin"))
        let second = try GlyphBake.bake(folder: Self.tiny, out: two.url.appendingPathComponent("tiny.scene.bin"))
        let a = try Data(contentsOf: URL(fileURLWithPath: first.outputPath))
        let b = try Data(contentsOf: URL(fileURLWithPath: second.outputPath))
        #expect(!a.isEmpty)
        #expect(a == b)
    }

    @Test func aBakedThemeKeepsItsLayersInTheOrderTheyWereDeclared() {
        #expect(Self.baked.stack.map(\.name) == ["pad", "fish", "opens", "lit", "hot"])
    }

    @Test func aFrameBakedAloneEqualsTheSameFrameInTheWholeBake() throws {
        let alone = try GlyphBake.theme(folder: Self.tiny, loopTicks: 7...7)
        let whole = try Self.layer("fish", in: Self.baked)
        let fish = try Self.layer("fish", in: alone)
        #expect(fish.frames.count == whole.frames.count)
        #expect(Self.cells(of: whole, frame: 7).count > 0)
        #expect(Self.cells(of: fish, frame: 7) == Self.cells(of: whole, frame: 7))
        #expect(fish.frames[8].cells == 0)
    }

    @Test func aThemeWithoutAQuestionIsNotBaked() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        let without = lines.filter { !$0.hasPrefix("  g.still(\"lit\"") }
        #expect(without.count == lines.count - 1)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": without.joined(separator: "\n")])
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("a theme without a question was baked")
        } catch BakeError.glyphs(let line) {
            #expect(line.contains("asking"))
        }
        #expect(!FileManager.default.fileExists(atPath: out.url.appendingPathComponent("tiny.scene.bin").path))
    }

    @Test func aToneAndParticlesBakeToTheFieldsTheEngineDraws() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let fields = """
              g.tone({name: "sky", from: [3, 4], length: 12, ramp: [{at: 0, ink: dim, mark: "dot"}, {at: 0.5, ink: white, mark: "dash", size: 0.5}]});
              g.particles({name: "rain", count: 200, area: "scene", velocity: [0, 18], spread: 1, life: 2, mark: "bar", ink: white, over: true}).when("rain").follows({of: "wind", param: "velocity", from: 1, to: 2, between: [2, 12]});
              g.particles({name: "flies", count: 12, area: {column: 2, row: 3, columns: 5, rows: 6}, velocity: [1, 0], spread: 0.5, life: 3, mark: "dot", size: 0.25, ink: dim});
              return g.doc();
            """
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": source.replacingOccurrences(of: "  return g.doc();\n", with: fields)])
        let theme = try GlyphBake.theme(folder: folder.url)
        func field(_ name: String) -> GlyphEntry? { theme.stack.first { $0.name == name } }
        #expect(field("sky") == .field(
            name: "sky",
            .tone(GlyphTone(from: .point(column: 3, row: 4), length: 12, ramp: [
                .init(at: 0, ink: 1, mark: .dot, size: 63), .init(at: 0.5, ink: 3, mark: .dash, size: 32),
            ])),
            when: [], follows: []))
        #expect(field("rain") == .field(
            name: "rain",
            .particles(GlyphParticles(
                count: 200, area: nil, velocity: [0, 18], spread: 1, life: 2, mark: .bar, size: 63, ink: 3, over: true)),
            when: ["rain"], follows: [GlyphFollows(of: .wind, param: "velocity", from: 1, to: 2, low: 2, high: 12)]))
        #expect(field("flies") == .field(
            name: "flies",
            .particles(GlyphParticles(
                count: 12, area: .init(column: 2, row: 3, columns: 5, rows: 6), velocity: [1, 0], spread: 0.5, life: 3,
                mark: .dot, size: 16, ink: 1, over: false)),
            when: [], follows: []))
    }

    /// The tiny theme with `fields` written before its `return g.doc()`.
    static func with(_ fields: String) throws -> ThemeFolder {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        return try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: [
                "tiny.js": source.replacingOccurrences(of: "  return g.doc();\n", with: fields + "\n  return g.doc();\n"),
            ])
    }

    @Test func particlesThatFadeTrailTurnAndSwayBakeToTheFieldTheEngineDraws() throws {
        let folder = try Self.with("""
              g.particles({name: "rain", count: 40, area: "scene", velocity: [-1, 20], spread: 0, life: 0.5, mark: "lens", weight: 2, ink: white, fade: [0.15, 0.35], tail: 3, along: true, sway: {amount: 0.5, period: 2}});
            """)
        let theme = try GlyphBake.theme(folder: folder.url)
        #expect(theme.stack.first { $0.name == "rain" } == .field(
            name: "rain",
            .particles(GlyphParticles(
                count: 40, area: nil, velocity: [-1, 20], spread: 0, life: 0.5, mark: .lens,
                size: GlyphMark.lensSize(angle: 0, weight: 2), ink: 3, over: false, fade: [0.15, 0.35], tail: 3,
                along: true, sway: .init(amount: 0.5, period: 2))),
            when: [], follows: []))
    }

    @Test(arguments: [
        ("mark: \"dot\", along: true", "only a lens"),
        ("mark: \"lens\", fade: [0.6, 0.5]", "sum"),
        ("mark: \"lens\", tail: 0", "tail"),
        ("mark: \"lens\", tail: 5", "tail"),
        ("mark: \"lens\", sway: {amount: 16.5, period: 2}", "amount"),
        ("mark: \"lens\", sway: {amount: 1, period: 0.25}", "period"),
        ("mark: \"lens\", sway: {amount: 1, period: NaN}", "period"),
    ])
    func particlesThatFadeTrailTurnOrSwayPastTheirBoundsAreRefusedByTheBake(given: String, says: String) throws {
        let folder = try Self.with("""
              g.particles({name: "rain", count: 40, area: "scene", velocity: [0, 20], spread: 0, life: 1, ink: white, \(given)});
            """)
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("\(given) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains(says), "\(line)")
        }
    }

    /// A pond of one wave whose water is inks dim and white, with `drops` written into it.
    static func pond(drops: String) throws -> ThemeFolder {
        try with("""
              g.waves({name: "pond", waves: [{kx: 3, ky: 1, speed: 1, slope: 0.2, phase: 0}], caustic: [0, 0, 0, 0], live: 0.5, inks: {shallow: dim, middle: dim, deep: dim, glint: white}, spark: 0, dashBelow: 0.3, drops: \(drops)});
            """)
    }

    @Test func dropsOnTheWaterBakeToTheFieldTheEngineDraws() throws {
        let folder = try Self.pond(drops: "{rate: 20, life: 1.5, speed: 8, wavelength: 3, strength: 2}")
        let theme = try GlyphBake.theme(folder: folder.url)
        guard case .field(_, .waves(let waves), _, _)? = theme.stack.first(where: { $0.name == "pond" }) else {
            Issue.record("no pond")
            return
        }
        #expect(waves.drops == GlyphWaves.Drops(rate: 20, life: 1.5, speed: 8, wavelength: 3, strength: 2))
    }

    @Test(arguments: [
        ("{rate: 200.5, life: 1, speed: 4, wavelength: 3, strength: 1}", "rate"),
        ("{rate: 1, life: 0.1, speed: 4, wavelength: 3, strength: 1}", "life"),
        ("{rate: 1, life: 1, speed: 4, wavelength: 3, strength: NaN}", "strength"),
        ("{rate: 200, life: 4, speed: 40, wavelength: 3, strength: 1}", "lower the rate"),
    ])
    func dropsPastTheirBoundsOrAskingForMoreRingsThanTheWaterHoldsAreRefusedByTheBake(drops: String, says: String)
        throws
    {
        let folder = try Self.pond(drops: drops)
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("\(drops) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains(says), "\(line)")
        }
    }

    @Test func anAngleOnAMarkThatIsNotALensIsRefused() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let lenses = """
              g.still("reeds", (f) => { f.put(9, 9, {mark: "lens", angle: Math.PI / 2, weight: 3, ink: dim}); f.put(10, 9, {mark: "dot", angle: 0.5, ink: dim}); });
              return g.doc();
            """
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": source.replacingOccurrences(of: "  return g.doc();\n", with: lenses)])
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("a dot with an angle was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("\"reeds\"") && line.contains("put"))
            #expect(line.contains("angle and weight belong to a lens"))
        }
    }

    @Test func aLightBakesToTheCellTheEngineReadsAndTheLastWriteToAPlaceWins() throws {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let lamps = """
              g.still("lamps", (f) => { f.light(9, 9, {ink: white, strength: 0.5}); f.put(10, 9, {mark: "dot", ink: dim}); f.light(10, 9, {ink: dim, strength: 1}); f.light(11, 9, {ink: white, strength: 0.2}); f.put(11, 9, {mark: "dash", ink: white}); });
              return g.doc();
            """
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": source.replacingOccurrences(of: "  return g.doc();\n", with: lamps)])
        let lamp = try Self.layer("lamps", in: GlyphBake.theme(folder: folder.url))
        #expect(lamp.frames == [GlyphFrame(first: 0, shades: 2, puts: 1)])
        let cells = (0..<3).map { GlyphCell.at($0, in: lamp.cells) }
        #expect(cells[0] == .light(column: 9, row: 9, ink: 3, strength: 128, lays: true))
        #expect(cells[1] == .light(column: 10, row: 9, ink: 1, strength: 255, lays: true))
        #expect(cells[2] == .put(column: 11, row: 9, mark: .dash, size: 63, ink: 3, through: 0, ground: 0))
    }

    /// tiny with `lines` before its `return g.doc();`.
    static func tiny(adding lines: String) throws -> ThemeFolder {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        return try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": source.replacingOccurrences(of: "  return g.doc();\n", with: lines + "\n  return g.doc();\n")])
    }

    @Test func aGlowAndWhatFeedsItBakeToWhatTheEngineReads() throws {
        let folder = try Self.tiny(adding: """
              g.glow({near: {reach: 9, gain: 4}, wide: {reach: 40, gain: 2}});
              g.still("lamps", (f) => { f.light(9, 9, {ink: white, strength: 1, lay: false, glow: "wide"}); f.light(10, 9, {ink: dim, strength: 0.5, glow: "near"}); f.put(11, 9, {mark: "dot", ink: white, emit: true}); }).emits({strength: 2.5, reach: "near"});
            """)
        let theme = try GlyphBake.theme(folder: folder.url)
        #expect(theme.glow == GlyphGlow(near: .init(reach: 9, gain: 4), wide: .init(reach: 40, gain: 2), haze: 0))
        let lamps = try Self.layer("lamps", in: theme)
        #expect(lamps.emit == GlyphEmit(strength: 2.5, reach: .near))
        let cells = (0..<3).map { GlyphCell.at($0, in: lamps.cells) }
        #expect(cells[0] == .light(column: 9, row: 9, ink: 3, strength: 255, lays: false, feeds: .wide))
        #expect(cells[1] == .light(column: 10, row: 9, ink: 1, strength: 128, lays: true, feeds: .near))
        #expect(cells[2] == .put(column: 11, row: 9, mark: .dot, size: 63, ink: 3, through: 0, ground: 0, emits: true))
    }

    @Test func aLightThatFeedsAGlowTheThemeDoesNotHaveIsRefusedByTheBake() throws {
        let folder = try Self.tiny(adding: """
              g.glow({near: {reach: 9, gain: 4}});
              g.still("lamps", (f) => { f.light(9, 9, {ink: white, strength: 1, lay: false, glow: "wide"}); });
            """)
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("a light feeding a reach the glow lacks was baked")
        } catch {
            #expect("\(error)".contains("lamps") && "\(error)".contains("wide"), "\(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: out.url.appendingPathComponent("tiny.scene.bin").path))
    }

    @Test func aFreeFieldBakesToTheFieldTheEngineDraws() throws {
        let folder = try Self.tiny(adding: """
              g.glow({near: {reach: 9, gain: 4}});
              g.particles({name: "motes", count: 3000, area: "scene", velocity: [0.5, -1], spread: 0.2, life: 4, mark: "lens", angle: Math.PI / 4, ink: white, fade: [0.2, 0.3], free: {size: 1.5, sizeSpread: 0.4, glow: {strength: 2, reach: "near"}}});
              g.particles({name: "dust", count: 10, area: "scene", velocity: [0, 1], spread: 0, life: 2, mark: "ring", ink: dim, free: {size: 3, add: true, weight: 6}});
            """)
        let theme = try GlyphBake.theme(folder: folder.url)
        #expect(theme.stack.first { $0.name == "motes" } == .field(
            name: "motes",
            .particles(GlyphParticles(
                count: 3000, area: nil, velocity: [0.5, -1], spread: 0.2, life: 4, mark: .lens,
                size: GlyphMark.lensSize(angle: .pi / 4, weight: 1), ink: 3, over: false, fade: [0.2, 0.3],
                free: .init(size: 1.5, sizeSpread: 0.4, glow: GlyphEmit(strength: 2, reach: .near)))),
            when: [], follows: []))
        #expect(theme.stack.first { $0.name == "dust" } == .field(
            name: "dust",
            .particles(GlyphParticles(
                count: 10, area: nil, velocity: [0, 1], spread: 0, life: 2, mark: .ring, size: 63, ink: 1, over: false,
                free: .init(size: 3, add: true, weight: 6))),
            when: [], follows: []))
    }

    @Test(arguments: [
        ("mark: \"dash\", free: {size: 1}", "free grains are a dot"),
        ("mark: \"dot\", over: true, free: {size: 1}", "no over"),
        ("mark: \"dot\", size: 0.5, free: {size: 1}", "no size"),
        ("mark: \"dot\", count: 4097, free: {size: 1}", "0...4096"),
        ("mark: \"dot\", free: {size: 0}", "over 0 pt"),
        ("mark: \"dot\", free: {size: 1, sizeSpread: 1.1}", "sizeSpread is"),
        ("mark: \"dot\", free: {size: 1, glow: {strength: 1, reach: \"wide\"}}", "wide reach"),
    ])
    func aFreeFieldPastItsBoundsIsRefusedByTheBake(given: String, says: String) throws {
        let folder = try Self.tiny(adding: """
              g.glow({near: {reach: 9, gain: 4}});
              g.particles(Object.assign({name: "motes", count: 40, area: "scene", velocity: [0, 1], spread: 0, life: 1, ink: white}, {\(given)}));
            """)
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: folder.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("\(given) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains(says), "\(line)")
        }
    }

    @Test func aFreeMarkBakesToTheRecordTheEngineReads() throws {
        // On the 60 pt canvas: one mark inside it, one whose centre lies past its right edge, which is left out.
        let folder = try Self.tiny(adding: """
              g.freeStill("motes", (f) => { f.mark(10.25, 20.5, {mark: "lens", size: 4, ink: white, angle: Math.PI / 2, alpha: 0.6, weight: 5}); f.mark(60.5, 3, {mark: "dot", size: 1, ink: white}); f.mark(1, 2, {mark: "ring", size: 32, ink: dim, add: true}); });
            """)
        let motes = try Self.layer("motes", in: GlyphBake.theme(folder: folder.url))
        #expect(motes.free && motes.frames == [GlyphFrame(first: 0, shades: 0, puts: 2)])
        let lens = GlyphFreeMark.at(0, in: motes.cells), ring = GlyphFreeMark.at(1, in: motes.cells)
        #expect(lens == GlyphFreeMark(
            fromRight: 49.75, y: 20.5, size: 4, mark: .lens, angle: .pi / 2, ink: 3, alpha: 0.6, add: false, weight: 5))
        #expect(ring == GlyphFreeMark(
            fromRight: 59, y: 2, size: 32, mark: .ring, angle: 0, ink: 1, alpha: 1, add: true, weight: 3))
    }

    @Test func aFreeLoopBakedForAFewTicksHasOnlyThoseFrames() throws {
        let folder = try Self.tiny(adding: """
              g.freeLoop("drift", {seconds: 1, every: 1}, (f, k) => { for (let i = 0; i < 3; i++) f.mark(2 + 2 * k + i, 50, {mark: "dot", size: 1.5, ink: white}); });
            """)
        let whole = try Self.layer("drift", in: GlyphBake.theme(folder: folder.url))
        let alone = try Self.layer("drift", in: GlyphBake.theme(folder: folder.url, loopTicks: 7...7))
        #expect(alone.frames.count == whole.frames.count)
        func marks(_ layer: GlyphLayer, _ frame: Int) -> Data {
            let f = layer.frames[frame]
            let start = layer.cells.startIndex + f.first * GlyphFreeMark.bytes(for: .strip)
            return layer.cells[start..<(start + f.cells * GlyphFreeMark.bytes(for: .strip))]
        }
        #expect(whole.frames.allSatisfy { $0.cells == 3 })
        #expect(marks(alone, 7) == marks(whole, 7))
        #expect(alone.frames.indices.filter { alone.frames[$0].cells > 0 } == [7])
    }

    @Test func aPutOutsideTheCanvasIsLeftOut() throws {
        let fish = try Self.layer("fish", in: Self.baked)
        try #require(fish.frames[21].cells == 3)
        let columns = Set((0..<3).map { GlyphCell.at(fish.frames[21].first + $0, in: fish.cells).column })
        #expect(columns == [19])
        #expect(fish.frames[22].cells == 0)
    }

    /// tiny with its canvas given `ground`.
    static func tiny(ground: String) throws -> ThemeFolder {
        let source = try String(contentsOf: Self.tiny.appendingPathComponent("tiny.js"), encoding: .utf8)
        let canvas = #"canvas: {columns: 20, rows: 20, anchor: "top"}"#
        #expect(source.contains(canvas))
        return try ThemeFolder(
            manifest: #"{"name": "tiny", "kind": "glyphs", "sources": ["tiny.js"]}"#,
            files: ["tiny.js": source.replacingOccurrences(
                of: canvas, with: #"canvas: {columns: 20, rows: 20, anchor: "top", ground: "# + ground + "}")])
    }

    @Test func aCanvasSaysItsGroundInTheSource() throws {
        let folder = try Self.tiny(ground: #""hard""#)
        #expect(try GlyphBake.theme(folder: folder.url).canvas.ground == .hard)

        let firm = try Self.tiny(ground: #""firm""#)
        let out = try ThemeFolder(manifest: "{}", files: [:])
        do {
            _ = try GlyphBake.bake(folder: firm.url, out: out.url.appendingPathComponent("tiny.scene.bin"))
            Issue.record("a ground of firm was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains("cozy.glyphs") && line.contains("soft") && line.contains("hard"), "\(line)")
        }
    }
}
