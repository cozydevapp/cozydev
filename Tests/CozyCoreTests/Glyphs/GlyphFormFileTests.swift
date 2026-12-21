import CryptoKit
import Foundation
import Testing
@testable import CozyCore

/// A glyph canvas says whether it is the strip's or the screen's: a screen canvas is written with its form and focus
/// and read back as it was, with its tone, free marks and clouds, and its caps follow its area. A strip canvas is
/// written byte for byte as it was before forms.
@Suite struct GlyphFormFileTests {
    // MARK: Helpers

    typealias Parts = GlyphDensityFileTests.Parts

    static let inks = GlyphInks(stops: [
        .init(elevation: -6, side: .both, colours: [RGB(r: 0, g: 0, b: 0), RGB(r: 20, g: 30, b: 60)]),
        .init(elevation: 10, side: .rising, colours: [RGB(r: 10, g: 10, b: 10), RGB(r: 255, g: 255, b: 255)]),
    ])

    /// A theme on a canvas of `columns` × `rows` in `form`: a still ground with a put in row 0 of each of `marked`
    /// columns, counted across the whole canvas, a still that answers the question and `urgent`, which shows urgency
    /// (by default a loop of one put).
    static func theme(
        _ form: GlyphForm, columns: Int, rows: Int, focus: GlyphFocus? = nil, marked: [Int] = [0],
        urgent: GlyphEntry? = nil
    ) -> GlyphTheme {
        let ground = GlyphDensityFileTests.cellLayer(
            "ground", kind: .still, frames: 1, when: [], columns: columns, rows: rows
        ) { _, t, _ in
            marked.filter { $0 / GlyphTiles.columns == t }.map {
                .put(column: $0 % GlyphTiles.columns, row: 0, mark: .dot, size: 3, ink: 1, through: 0, ground: 0)
            }
        }
        let question = GlyphDensityFileTests.cellLayer(
            "question", kind: .still, frames: 1, when: ["asking"], columns: columns, rows: rows
        ) { _, t, _ in
            t == 0 ? [.put(column: 3, row: 4, mark: .bar, size: 12, ink: 1, through: 0, ground: 0)] : []
        }
        let alarm = urgent ?? GlyphDensityFileTests.cellLayer(
            "alarm", kind: .loop, frames: 1, when: ["urgent"], columns: columns, rows: rows
        ) { _, t, _ in
            t == 0 ? [.put(column: 5, row: 1, mark: .slash, size: 8, ink: 1, through: 0, ground: 0)] : []
        }
        return GlyphTheme(
            name: "form", title: "Form", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(columns: columns, rows: rows, anchor: .bottom, form: form, focus: focus),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)], inks: inks,
            stack: [ground, question, alarm])
    }

    static let focus = GlyphFocus(x: 0.61, y: 0.38)

    static func screen(columns: Int, rows: Int, marked: [Int] = [0], urgent: GlyphEntry? = nil) -> GlyphTheme {
        theme(.screen, columns: columns, rows: rows, focus: focus, marked: marked, urgent: urgent)
    }

    /// GlyphFileTests' `tiny()`: the smallest valid strip theme, a canvas of 8 by 8.
    static func tiny() -> GlyphTheme {
        func still(_ name: String, when: [String] = [], cells: [GlyphCell]) -> GlyphEntry {
            let shades = cells.filter(\.isShade).count
            var data = Data()
            for cell in cells { cell.append(to: &data) }
            return .layer(GlyphLayer(
                name: name, kind: .still, every: 1,
                frames: [GlyphFrame(first: 0, shades: shades, puts: cells.count - shades)], cells: data, when: when))
        }
        return GlyphTheme(
            name: "tiny", title: "Tiny", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(columns: 8, rows: 8, anchor: .bottom),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)], inks: inks,
            stack: [
                still("ground", cells: [
                    .put(column: 0, row: 0, mark: .dot, size: 3, ink: 1, through: 0, ground: 0),
                    .put(column: 7, row: 7, mark: .dash, size: 5, ink: 0, through: 2, ground: 1),
                ]),
                still("question", when: ["asking"], cells: [
                    .shade(column: 3, row: 3, factor: 128),
                    .put(column: 4, row: 4, mark: .bar, size: 12, ink: 1, through: 0, ground: 0),
                ]),
                still("alarm", when: ["urgent"], cells: [
                    .put(column: 5, row: 1, mark: .slash, size: 8, ink: 1, through: 0, ground: 0),
                ]),
            ])
    }

    /// A loop that shows urgency, of `frames` frames played every tick, each of `cells` puts in the canvas's first
    /// tile, in a canvas of `columns` × `rows`.
    static func loop(frames: Int, cells: Int, columns: Int, rows: Int) -> GlyphEntry {
        var one = Data()
        for i in 0..<cells {
            GlyphCell.put(
                column: i % GlyphTiles.columns, row: i / GlyphTiles.columns % rows, mark: .dot, size: 3, ink: 1,
                through: 0, ground: 0
            ).append(to: &one)
        }
        let across = GlyphTiles.count(columns: columns, rows: rows)
        let tiles = across == 1 ? [] : [GlyphFrame.Tile(shades: 0, puts: cells)]
            + Array(repeating: GlyphFrame.Tile(shades: 0, puts: 0), count: across - 1)
        var data = Data(capacity: one.count * frames)
        for _ in 0..<frames { data.append(one) }
        return .layer(GlyphLayer(
            name: "alarm", kind: .loop, every: 1,
            frames: (0..<frames).map { GlyphFrame(first: $0 * cells, shades: 0, puts: cells, tiles: tiles) },
            cells: data, when: ["urgent"]))
    }

    /// "the same" when `theme` comes back from its file as it was written, else what came back or what was refused.
    private func back(_ theme: GlyphTheme) -> String {
        do {
            let read = try GlyphFile.read(try GlyphFile.write(theme))
            return read == theme ? "the same" : "another theme, its canvas \(read.canvas)"
        } catch { return "\(error)" }
    }

    private func refusal(_ data: Data) -> String? {
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(data) }
        return error?.description
    }

    private func refusal(_ theme: GlyphTheme) -> String? {
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(try GlyphFile.write(theme)) }
        return error?.description
    }

    // MARK: Tests

    @Test func aScreenCanvasWiderThanATileReadsBackAsItWasWritten() throws {
        let theme = Self.screen(columns: 300, rows: 40, marked: [0, 200, 299])
        let file = try GlyphFile.write(theme)
        let ground = try #require((Parts(file).head["stack"] as? [[String: Any]])?.first?["frames"] as? [[Int]])
        // Three tiles across, each with its own put.
        #expect(ground == [[0, 1, 0, 1, 0, 1]])
        #expect(back(theme) == "the same")
    }

    @Test func aStripFileIsTheBytesItWasBeforeForms() throws {
        // The digest of tiny() written by main at b764c75, before forms.
        let digest = SHA256.hash(data: try GlyphFile.write(Self.tiny())).map { String(format: "%02x", $0) }.joined()
        #expect(digest == "1c1e7d33d2664468610286f33eab2778263d03d853c7cceee7ef318d7561bc74")
    }

    @Test func aScreenCanvasMayHoldMoreThanAStripAndIsStillHeldToItsArea() throws {
        // 436 frames of 8 000 cells: 20 928 000 bytes, over a strip's 16 MiB and under the 32 MiB of an area of 2.
        let screen = Self.screen(
            columns: 512, rows: 256, urgent: Self.loop(frames: 436, cells: 8000, columns: 512, rows: 256))
        #expect(GlyphCaps.area(of: screen.canvas) == 2)
        #expect(back(screen) == "the same")
        let strip = Self.theme(
            .strip, columns: 128, rows: 256, urgent: Self.loop(frames: 436, cells: 8000, columns: 128, rows: 256))
        #expect(refusal(strip)?.contains("16 MiB") == true)

        // 700 frames of 8 000 cells, 33 600 000 bytes, over the screen's 32 MiB; its block is no deflate at all.
        var parts = Parts(try GlyphFile.write(screen))
        let frame = [0, 8000] + Array(repeating: 0, count: 6)
        parts.entry("alarm") { $0["frames"] = Array(repeating: frame, count: 700) }
        parts.blocks[2] = (Data(repeating: 0xff, count: 64), 700 * 8000 * GlyphCell.bytes)
        let line = refusal(parts.file)
        #expect(line?.contains("\(GlyphCaps.decodedBytes(at: 1, area: 2))") == true, "\(line ?? "")")
        #expect(line?.contains("decoded bytes") == true, "\(line ?? "")")
    }

    @Test func aLoopInAScreenFormMayPlayFiveMinutesAndNoLonger() throws {
        let five = Self.screen(columns: 300, rows: 40, urgent: Self.loop(frames: 7200, cells: 0, columns: 300, rows: 40))
        #expect(back(five) == "the same")
        let over = Self.screen(columns: 300, rows: 40, urgent: Self.loop(frames: 7201, cells: 0, columns: 300, rows: 40))
        #expect(refusal(over)?.contains("7201 ticks") == true)
        let strip = Self.theme(.strip, columns: 100, rows: 40, urgent: Self.loop(frames: 2881, cells: 0, columns: 100, rows: 40))
        #expect(refusal(strip)?.contains("2881 ticks") == true)
    }

    @Test(arguments: [
        ("no focus", nil), ("x past the right", GlyphFocus(x: 1.2, y: 0.5)),
        ("y above the top", GlyphFocus(x: 0.5, y: -0.1)), ("not a number", GlyphFocus(x: .nan, y: 0.5)),
    ] as [(String, GlyphFocus?)])
    func aScreenCanvasIsRefusedWithoutAFocusOrWithOneOutsideIt(_ what: String, _ focus: GlyphFocus?) throws {
        var theme = Self.screen(columns: 300, rows: 40)
        theme.canvas.focus = focus
        let error = #expect(throws: GlyphFileError.self, "\(what)") {
            _ = try GlyphFile.read(try GlyphFile.write(theme))
        }
        #expect(error?.description.contains("canvas: focus") == true, "\(what): \(error?.description ?? "")")
    }

    @Test func aStripCanvasIsRefusedAFocusAndAScreenCanvasAnAnchor() throws {
        var strip = Parts(try GlyphFile.write(Self.tiny()))
        var canvas = strip.head["canvas"] as! [String: Any]
        canvas["focus"] = [0.5, 0.5]
        strip.head["canvas"] = canvas
        #expect(refusal(strip.file)?.contains("focus") == true)

        var focused = Self.tiny()
        focused.canvas.focus = GlyphFocus(x: 0.5, y: 0.5)
        #expect(refusal(focused)?.contains("focus") == true)

        var screen = Parts(try GlyphFile.write(Self.screen(columns: 300, rows: 40)))
        canvas = screen.head["canvas"] as! [String: Any]
        canvas["anchor"] = "bottom"
        screen.head["canvas"] = canvas
        #expect(refusal(screen.file)?.contains("anchor") == true)
    }

    // MARK: Tone, free marks and clouds in a screen form

    /// A free layer of one still frame of `marks`, written as `form` writes a free mark.
    static func free(_ name: String, _ marks: [GlyphFreeMark], form: GlyphForm) -> GlyphEntry {
        var data = Data()
        for mark in marks { mark.append(to: &data, form: form) }
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: marks.count)],
            cells: data, free: true))
    }

    static func mark(fromRight: Double, y: Double) -> GlyphFreeMark {
        GlyphFreeMark(fromRight: fromRight, y: y, size: 2, mark: .dot, angle: 0, ink: 1, alpha: 1, add: false, weight: 3)
    }

    /// `theme` with a tone of 1 and one surface of its two inks, so it may hold tone.
    static func toned(_ theme: GlyphTheme) -> GlyphTheme {
        var theme = theme
        theme.canvas.tone = 1
        theme.surfaces = [GlyphSurface(ramp: [0, 1])]
        return theme
    }

    /// A tone loop that shows urgency, of one frame of `count` tone cells, each in a place of its own, a row of
    /// `across` at a time.
    static func toneLoop(_ count: Int, across: Int) -> GlyphEntry {
        GlyphToneFileTests.toneLayer("wash", kind: .loop, frames: [
            (0..<count).map { GlyphToneCell(column: $0 % across, row: $0 / across, tone: 128, surface: 0) },
        ], when: ["urgent"])
    }

    /// The marks of the first free layer of the screen's form read back from `theme`'s file.
    private func marksBack(_ theme: GlyphTheme) throws -> [GlyphFreeMark] {
        let read = try GlyphFile.read(try GlyphFile.write(theme))
        let layer = try #require(read.layers.first { $0.free })
        return (0..<layer.frames[0].puts).map { GlyphFreeMark.at($0, in: layer.cells, form: read.canvas.form) }
    }

    @Test func aScreenFormWithToneFreeMarksAndACloudIsRead() throws {
        // A screen of 300 × 200 cells, 900 × 600 pt: a tone loop in its far corner, a free mark 850 pt from its right
        // edge, past the 511.75 pt a strip's mark holds, and a cloud whose centre lies right of the middle.
        var screen = Self.toned(Self.screen(columns: 300, rows: 200))
        var cloud = GlyphDensityFileTests.cloud
        cloud.camera.centre = [800, 500]
        var stars = Data()
        for i in 0..<4 { GlyphCloudPoint(x: i * 10, y: -i, z: i, light: 200, size: 12, ink: 1).append(to: &stars) }
        screen.stack += [
            GlyphToneFileTests.toneLayer("wash", kind: .loop, frames: [
                [GlyphToneCell(column: 299, row: 199, tone: 128, surface: 0)],
                [GlyphToneCell(column: 0, row: 0, tone: 64, surface: 0, coverage: 7)],
            ]),
            Self.free("motes", [Self.mark(fromRight: 850, y: 590.25)], form: .screen),
            .layer(GlyphLayer(
                name: "stars", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 4)], cells: stars,
                cloud: cloud)),
        ]
        let strip = Self.theme(.strip, columns: 100, rows: 200)
        let file = try GlyphFile.write(forms: [.strip: (strip, []), .screen: (screen, [])])
        #expect((try? GlyphFile.forms(of: file)) == [.strip, .screen])
        let read: GlyphTheme
        do { read = try GlyphFile.read(try GlyphFile.part(file, form: .screen)) } catch {
            Issue.record("the screen's form was refused: \(error)")
            return
        }
        #expect(read == screen)
        #expect(read.layers.map(\.name) == ["ground", "question", "alarm", "wash", "motes", "stars"])
    }

    @Test func aFreeMarkFarLeftOnAScreenCanvasKeepsItsPlace() throws {
        // A screen of 768 × 200 cells is 2 304 pt wide.
        let mark = Self.mark(fromRight: 1800, y: 40)
        var record = Data()
        mark.append(to: &record, form: .screen)
        #expect(record.count == 12)
        #expect(GlyphFreeMark(record: record, form: .screen).fromRight == 1800)
        var theme = Self.screen(columns: 768, rows: 200)
        theme.stack.append(Self.free("motes", [mark], form: .screen))
        #expect((try? marksBack(theme))?.map(\.fromRight) == [1800])
    }

    @Test func aFreeMarkLowOnATallScreenCanvasKeepsItsPlace() throws {
        // 512 rows of 8 pt are 4 096 pt, past the 2 047.75 pt a strip's mark holds down.
        var theme = Self.screen(columns: 300, rows: 512)
        theme.canvas.cell = GlyphCellSize(width: 8, height: 8)
        theme.stack.append(Self.free("motes", [Self.mark(fromRight: 20, y: 3000)], form: .screen))
        #expect((try? marksBack(theme))?.map(\.y) == [3000])
    }

    @Test func aStripsFreeMarkIsWrittenInEightBytesAsBefore() throws {
        // The bytes `GlyphFreeMark.append(to:)` wrote for this mark on main at 98acae9, before a screen's marks.
        let mark = GlyphFreeMark(
            fromRight: 383.75, y: 1535, size: 2, mark: .square, angle: 1, ink: 4095, alpha: 1, add: true, weight: 7)
        var record = Data()
        mark.append(to: &record, form: .strip)
        #expect([UInt8](record) == [255, 229, 191, 64, 152, 242, 255, 255])
        #expect(GlyphFreeMark.at(0, in: record, form: .strip) == mark)
        // A strip theme with a free layer is the file the branch wrote before a screen's marks (its free mark's record
        // code unchanged since 98acae9), and its marks come back.
        let marks = [Self.mark(fromRight: 383.75, y: 1535), Self.mark(fromRight: 4, y: 8)]
        var theme = Self.theme(.strip, columns: 128, rows: 512)
        theme.stack.append(Self.free("motes", marks, form: .strip))
        let digest = SHA256.hash(data: try GlyphFile.write(theme)).map { String(format: "%02x", $0) }.joined()
        #expect(digest == "caf9b69d7acaa0f447a0660eba1ec6da7d6837b0109bdb4f20c9155d805ec98d")
        do { #expect(try marksBack(theme) == marks) } catch { Issue.record("\(error)") }
    }

    @Test func aScreenFreeMarkWithABitPastItsPlaceIsRefused() throws {
        // A screen's third word holds x's high 16 bits and y's high 3; bit 19 is past them.
        var record = Data()
        Self.mark(fromRight: 4, y: 8).append(to: &record, form: .strip)
        record.append(contentsOf: [0, 0, 0x08, 0])
        var theme = Self.screen(columns: 300, rows: 40)
        theme.stack.append(.layer(GlyphLayer(
            name: "motes", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: record,
            free: true)))
        let line = refusal(theme)
        #expect(line?.contains("motes: frame 0, mark 0 has bits past its place set") == true, "\(line ?? "")")
    }

    @Test func aToneCellPastAStripsColumnsIsRefusedInAStrip() throws {
        // A tone cell's record holds 16 384 columns; a strip canvas of 128 columns in tone 1 has 128.
        var theme = Self.toned(Self.theme(.strip, columns: 128, rows: 40))
        theme.stack.append(GlyphToneFileTests.toneLayer("wash", kind: .still, frames: [
            [GlyphToneCell(column: 2048, row: 0, tone: 128, surface: 0)],
        ]))
        let line = refusal(theme)
        #expect(line?.contains("wash: frame 0, tone cell 0 at column 2048, row 0 lies outside the canvas") == true, "\(line ?? "")")
    }

    @Test func aScreensToneCellsAreHeldToTheirCapTimesItsArea() throws {
        // A screen of 480 × 270 cells has the area factor 129 600 / 65 536, so its tone cells a frame are held to
        // 32 000 times that, rounded down: 63 281.
        let fits = Self.toned(Self.screen(columns: 480, rows: 270, urgent: Self.toneLoop(63_281, across: 480)))
        #expect(back(fits) == "the same")
        let over = Self.toned(Self.screen(columns: 480, rows: 270, urgent: Self.toneLoop(63_282, across: 480)))
        let line = refusal(over)
        #expect(line?.contains("63282 tone cells a frame") == true, "\(line ?? "")")
        #expect(line?.contains("over the 63281 of the cap on tone cells a frame") == true, "\(line ?? "")")
    }

    @Test func aLargeScreensFreeFieldsAreCountedWholeAgainstItsGrains() throws {
        // A screen of 768 × 512 cells has the area factor 6: a field may hold 24 576 grains and the theme 49 152.
        // Three full fields hold 73 728 together, which the engine would draw, so the theme is refused.
        let field = GlyphCaps.grains(area: 6)
        func motes(_ name: String) -> GlyphEntry {
            .field(name: name, .particles(GlyphParticles(
                count: field, area: nil, velocity: [0, 1], spread: 0, life: 2, mark: .dot, size: 63, ink: 1,
                over: false, free: .init(size: 0.25))), when: [], follows: [])
        }
        var theme = Self.screen(columns: 768, rows: 512)
        theme.stack += [motes("a"), motes("b")]
        #expect(back(theme) == "the same")
        theme.stack.append(motes("c"))
        let line = refusal(theme)
        #expect(line?.contains("hold \(3 * field) grains") == true, "\(line ?? "")")
    }

    @Test(arguments: [(769, 512), (768, 513)])
    func aScreenCanvasOverItsCapIsRefused(_ columns: Int, _ rows: Int) throws {
        let line = refusal(Self.screen(columns: columns, rows: rows))
        #expect(line?.contains("canvas: \(columns) × \(rows)") == true, "\(line ?? "")")
        // The cap itself holds.
        #expect(back(Self.screen(columns: 768, rows: 512)) == "the same")
    }
}
