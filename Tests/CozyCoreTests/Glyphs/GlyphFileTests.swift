import Foundation
import Testing
@testable import CozyCore

@Suite struct GlyphFileTests {
    // MARK: Helpers

    /// A still layer of one frame: its shades first, then its puts.
    private func still(_ name: String, when: [String] = [], cells: [GlyphCell]) -> GlyphEntry {
        let shades = cells.filter(\.isShade).count
        var data = Data()
        for cell in cells { cell.append(to: &data) }
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1,
            frames: [GlyphFrame(first: 0, shades: shades, puts: cells.count - shades)],
            cells: data, when: when))
    }

    /// The smallest valid theme: a canvas of 8 by 8, two inks, a still ground, a still that answers the question and
    /// a still that shows urgency.
    private func tiny() -> GlyphTheme {
        GlyphTheme(
            name: "tiny", title: "Tiny", author: "Someone", license: "MIT", version: "1.0.0",
            canvas: GlyphCanvas(columns: 8, rows: 8, anchor: .bottom),
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)],
            inks: GlyphInks(stops: [
                .init(elevation: -6, side: .both, colours: [RGB(r: 0, g: 0, b: 0), RGB(r: 20, g: 30, b: 60)]),
                .init(elevation: 10, side: .rising, colours: [RGB(r: 10, g: 10, b: 10), RGB(r: 255, g: 255, b: 255)]),
            ]),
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

    /// The file's head as JSON and the bytes after it (the block count, the table and the blocks).
    private func split(_ file: Data) -> (head: [String: Any], rest: Data) {
        let bytes = [UInt8](file)
        let length = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        let head = try! JSONSerialization.jsonObject(with: Data(bytes[8..<(8 + length)])) as! [String: Any]
        return (head, Data(bytes[(8 + length)...]))
    }

    private func joined(head: [String: Any], rest: Data) -> Data {
        let json = try! JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
        var file = Data("CZG2".utf8)
        let length = UInt32(json.count)
        file.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: length >> $0) })
        return file + json + rest
    }

    /// tiny() written, with its head changed by `change`.
    private func patched(_ change: (inout [String: Any]) -> Void) throws -> Data {
        var (head, rest) = split(try GlyphFile.write(tiny()))
        change(&head)
        return joined(head: head, rest: rest)
    }

    private func with(format: Int) throws -> Data { try patched { $0["format"] = format } }

    /// tiny() written, with the first block's unpacked length in the table set to `unpacked`.
    private func lying(unpacked: Int) throws -> Data {
        let file = try GlyphFile.write(tiny())
        let (head, rest) = split(file)
        var table = [UInt8](rest)
        // The block count is the first four bytes; the first entry is packed length then unpacked length.
        for (i, shift) in [0, 8, 16, 24].enumerated() { table[8 + i] = UInt8(truncatingIfNeeded: unpacked >> shift) }
        return joined(head: head, rest: Data(table))
    }

    private func refusal(_ data: Data) -> String? {
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(data) }
        return error?.description
    }

    private func refusal(_ theme: GlyphTheme) throws -> String? { refusal(try GlyphFile.write(theme)) }

    /// What reading `data` refuses, or nil when it reads; for a theme that is meant to read.
    private func said(_ data: Data, density: Double = 1) -> String? {
        do { _ = try GlyphFile.read(data, density: density); return nil } catch { return "\(error)" }
    }

    // MARK: The container

    /// A theme may use every word the signals outside the terminal brought (a failed turn, the limit, a stall, a plan,
    /// its share done, its steps counted and a step done) and needs none of them: a file written before them, which
    /// uses none, is read as it was.
    @Test func aThemeMayUseEveryNewWordAndNeedsNone() throws {
        var theme = tiny()
        let dot = GlyphCell.put(column: 2, row: 2, mark: .dot, size: 3, ink: 1, through: 0, ground: 0)
        for (name, when) in [
            ("failure", ["failed"]), ("rest", ["limited"]), ("stall", ["!stalled"]), ("plan", ["planned"]),
            ("halfway", ["in:progress:0.5:1", "in:quiet:0:60", "in:reset:0:10080", "in:sessionsAsking:1:7"]),
        ] {
            theme.stack.append(still(name, when: when, cells: [dot]))
        }
        guard case .layer(var counted) = still("steps", cells: [dot]) else { Issue.record("the counted layer is no layer"); return }
        counted.count = "steps"
        theme.stack.append(.layer(counted))
        guard case .layer(var done) = still("step-done", cells: [dot]) else { Issue.record("the step-done layer is no layer"); return }
        done.kind = .clip
        done.on = "stepDone"
        theme.stack.append(.layer(done))
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
        let fixture = try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("one-density.scene.bin"))
        #expect(try GlyphFile.write(GlyphFile.read(fixture)) == fixture)
    }

    @Test func aThemeComesBackAsItWasWritten() throws { #expect(try GlyphFile.read(GlyphFile.write(tiny())) == tiny()) }

    @Test func theSameThemeWritesTheSameBytes() throws { #expect(try GlyphFile.write(tiny()) == GlyphFile.write(tiny())) }

    @Test func aThemeWithEveryFieldComesBackAsItWasWritten() throws {
        var theme = tiny()
        let waves = GlyphWaves(
            waves: [
                .init(kx: 0.3, ky: -0.1, speed: 1.5, slope: 0.25, phase: 1.25),
                .init(kx: 0.05, ky: 0.2, speed: 0.7, slope: 0.5, phase: -2.5),
            ],
            caustic: [0.1, 0.2, 0.3, 0.4], live: 0.6, shallow: 0, middle: 1, deep: 0, glint: 1, spark: 0.02,
            dashBelow: 0.35)
        let tone = GlyphTone(from: .point(column: 2, row: 5), length: 6.5, ramp: [
            .init(at: 0, ink: 0, mark: .dot, size: 2), .init(at: 0.5, ink: 1, mark: .long, size: 9),
        ])
        let snow = GlyphParticles(
            count: 200, area: .init(column: 1, row: 0, columns: 6, rows: 8), velocity: [-0.5, 2], spread: 0.3,
            life: 4, mark: .backslash, size: 4, ink: 1, over: true)
        theme.stack.insert(.field(name: "water", .waves(waves), when: ["!dark"], follows: [
            GlyphFollows(of: .wind, param: "live", from: 0.2, to: 1, low: 0, high: 12),
        ]), at: 0)
        theme.stack.insert(.field(name: "dusk", .tone(tone), when: [], follows: []), at: 1)
        theme.stack.append(.field(name: "snow", .particles(snow), when: ["snow"], follows: [
            GlyphFollows(of: .cover, param: "count", from: 0, to: 500, low: 0.2, high: 0.9),
            GlyphFollows(of: .wind, param: "velocity", from: 1, to: 3, low: 2, high: 14),
        ]))
        // Leaves that fade, trail, turn along their path and sway.
        theme.stack.append(.field(name: "leaves", .particles(GlyphParticles(
            count: 12, area: nil, velocity: [1, 3], spread: 0.5, life: 6, mark: .lens,
            size: GlyphMark.lensSize(angle: 0, weight: 2), ink: 1, over: false, fade: [0.2, 0.3], tail: 3, along: true,
            sway: .init(amount: 2.5, period: 4))), when: [], follows: []))
        // Motes whose grains lie anywhere, of spread sizes, added, and feeding the glow's near reach.
        theme.glow = GlyphGlow(near: .init(reach: 6, gain: 1))
        theme.stack.append(.field(name: "motes", .particles(GlyphParticles(
            count: 900, area: nil, velocity: [0.5, -1], spread: 0.25, life: 5, mark: .square, size: 63, ink: 1,
            over: false, fade: [0.1, 0.4], tail: 2,
            free: .init(size: 1.75, sizeSpread: 0.5, add: true, weight: 6, glow: GlyphEmit(strength: 1.5, reach: .near)))),
            when: [], follows: [GlyphFollows(of: .wind, param: "count", from: 100, to: 2000, low: 0, high: 10)]))
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
    }

    @Test func aCellKeepsEveryPartAtItsLargest() throws {
        let put = GlyphCell.put(column: 127, row: 511, mark: .backslash, size: 63, ink: 4095, through: 7, ground: 7)
        let shade = GlyphCell.shade(column: 127, row: 511, factor: 255)
        var data = Data()
        put.append(to: &data)
        shade.append(to: &data)
        #expect(data.count == 2 * GlyphCell.bytes)
        let back = (GlyphCell.at(0, in: data), GlyphCell.at(1, in: data))
        #expect(back.0 == put && back.1 == shade)
        let parts: [Int] = [back.0.column, back.0.row, back.0.mark.rawValue, back.0.size, back.0.ink, back.0.through, back.0.ground]
        #expect(parts == [127, 511, GlyphMark.backslash.rawValue, 63, 4095, 7, 7])
        #expect(!back.0.isShade && back.1.isShade && back.1.factor == 255 && back.1.column == 127 && back.1.row == 511)
    }

    @Test func aTiledLensReadsBackAsItWasWritten() throws {
        var theme = tiny()
        let size = GlyphMark.lensSize(angle: 3 * .pi / 16, weight: 2)
        theme.stack.append(still("panes", cells: [
            .put(column: 2, row: 6, mark: .lens, size: size, ink: 1, through: 1, ground: 7, tile: true),
        ]))
        let back = try GlyphFile.read(GlyphFile.write(theme))
        #expect(back == theme)
        guard case .layer(let panes) = back.stack.last else {
            Issue.record("the layer did not come back")
            return
        }
        let cell = GlyphCell.at(0, in: panes.cells)
        #expect(cell.mark == .lens && cell.tile && cell.size == 3 | 2 << 4)
    }

    @Test func aLightThatDoesNothingIsRefused() throws {
        var theme = tiny()
        theme.stack.append(still("lamps", cells: [
            .light(column: 2, row: 2, ink: 1, strength: 200, lays: true),
            .light(column: 3, row: 2, ink: 1, strength: 200, lays: false),
        ]))
        let line = try refusal(theme)
        #expect(line?.contains("lamps") == true)
        #expect(line?.contains("cell 1") == true)
    }

    /// tiny() with a glow of a near reach and a layer that feeds it: a light at (2, 2) and an emitting put at (3, 2).
    private func glowing() -> GlyphTheme {
        var theme = tiny()
        theme.glow = GlyphGlow(near: .init(reach: 9, gain: 4), haze: 0.25)
        var data = Data()
        GlyphCell.light(column: 2, row: 2, ink: 1, strength: 200, lays: false, feeds: .near).append(to: &data)
        GlyphCell.put(column: 3, row: 2, mark: .dot, size: 20, ink: 1, through: 0, ground: 0, emits: true)
            .append(to: &data)
        theme.stack.append(.layer(GlyphLayer(
            name: "lamps", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 1, puts: 1)], cells: data,
            emit: GlyphEmit(strength: 1.5, reach: .near))))
        return theme
    }

    @Test func aGlowAndItsEmittersComeBackAsTheyWereWritten() throws {
        #expect(try GlyphFile.read(GlyphFile.write(glowing())) == glowing())
    }

    @Test func anEmitterNamingAReachTheThemeLacksIsRefused() throws {
        // A light that feeds the wide reach, and a layer that emits to it, in a theme whose glow has only the near.
        var light = glowing()
        light.stack.append(still("far", cells: [.light(column: 5, row: 5, ink: 1, strength: 99, lays: false, feeds: .wide)]))
        #expect(try refusal(light)?.contains("wide") == true)
        var layer = glowing()
        guard case .layer(var lamps) = layer.stack.last else { return }
        lamps.emit = GlyphEmit(strength: 1, reach: .wide)
        layer.stack[layer.stack.count - 1] = .layer(lamps)
        #expect(try refusal(layer)?.contains("wide") == true)
    }

    @Test func anEmittingPutInALayerWithoutEmitIsRefused() throws {
        var theme = glowing()
        guard case .layer(var lamps) = theme.stack.last else { return }
        lamps.emit = nil
        theme.stack[theme.stack.count - 1] = .layer(lamps)
        let line = try refusal(theme)
        #expect(line?.contains("lamps") == true)
        #expect(line?.contains("emit") == true)
    }

    /// A glow's numbers each just past its bound, or not a number, or a glow of no reach at all.
    enum Past: CaseIterable { case nearReach, wideReach, gain, haze, emitStrength, notANumber, noReach }

    @Test(arguments: Past.allCases) func aGlowOutsideItsBoundsIsRefused(past: Past) throws {
        var theme = glowing()
        let over = 0.5
        switch past {
        case .nearReach: theme.glow?.near?.reach = GlyphCaps.nearReach.upperBound + over
        case .wideReach: theme.glow?.wide = .init(reach: GlyphCaps.wideReach.upperBound + over, gain: 1)
        case .gain: theme.glow?.near?.gain = GlyphCaps.glowGain.upperBound + over
        case .haze: theme.glow?.haze = GlyphCaps.haze.upperBound + over
        case .notANumber: theme.glow?.near?.reach = .nan
        case .noReach: theme.glow?.near = nil
        case .emitStrength:
            guard case .layer(var lamps) = theme.stack.last else { return }
            lamps.emit?.strength = GlyphCaps.emitStrength.upperBound + over
            theme.stack[theme.stack.count - 1] = .layer(lamps)
        }
        // A number JSON cannot hold is refused as the file is written; any other as it is read.
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(try GlyphFile.write(theme)) }
    }

    @Test func aFileCutOffMidBlockIsRefused() throws {
        let whole = try GlyphFile.write(tiny())
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(whole.prefix(whole.count - 3)) }
    }

    @Test func aBlockThatClaimsMoreThanTheCapIsRefusedBeforeItIsUnpacked() throws {
        // the table's unpacked length set to 17 MiB over a block of a few bytes
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(lying(unpacked: 17 << 20)) }
        #expect(error?.description.contains("16 MiB") == true)
    }

    @Test func aBlockThatUnpacksToMoreThanItsTableSaysIsRefused() throws {
        // the first layer packs two cells, 12 bytes; its head and the table both say one cell, 6
        var (head, rest) = split(try lying(unpacked: GlyphCell.bytes))
        var stack = head["stack"] as! [[String: Any]]
        stack[0]["frames"] = [[0, 1]]
        head["stack"] = stack
        let line = refusal(joined(head: head, rest: rest))
        #expect(line?.contains("ground") == true)
    }

    @Test func aNewerFormatSaysItNeedsANewerCozydev() throws {
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(with(format: 3)) }
        #expect(error?.description == "needs a newer cozydev (format 3)")
    }

    @Test func anUnknownKeyIsAnError() throws {
        let line = refusal(try patched { $0["shader"] = "void main() {}" })
        #expect(line?.contains("shader") == true)
    }

    // MARK: The cell's size

    @Test(arguments: [(2, 2), (4, 6), (8, 8), (3, 3)])
    func aCellsSizeComesBackFromItsFile(_ width: Int, _ height: Int) throws {
        var theme = tiny()
        theme.canvas.cell = GlyphCellSize(width: width, height: height)
        let file = try GlyphFile.write(theme)
        #expect(try GlyphFile.read(file) == theme)
        // A 3 × 3 cell is written as a file without one says it.
        let canvas = split(file).head["canvas"] as? [String: Any]
        #expect((canvas?["cell"] == nil) == (width == 3 && height == 3), "\(canvas ?? [:])")
    }

    enum PastCell: CaseIterable {
        case underWidth, overHeight, half, oneSide, threeSides, word
    }

    @Test(arguments: PastCell.allCases) func aCellSizeOutsideItsBoundsIsRefused(_ past: PastCell) throws {
        let least = GlyphCaps.cellSide.lowerBound, most = GlyphCaps.cellSide.upperBound
        func with(_ cell: Any) throws -> Data {
            try patched {
                var canvas = $0["canvas"] as! [String: Any]
                canvas["cell"] = cell
                $0["canvas"] = canvas
            }
        }
        let file: Data
        switch past {
        case .underWidth: file = try with([least - 1, 3])
        case .overHeight: file = try with([3, most + 1])
        case .half: file = try with([2.5, 3])
        case .oneSide: file = try with([4])
        case .threeSides: file = try with([4, 4, 4])
        case .word: file = try with("large")
        }
        let line = refusal(file)
        #expect(line?.contains("canvas") == true, "\(line ?? "read")")
    }

    enum UnknownGround: CaseIterable {
        case word, number
    }

    @Test(arguments: UnknownGround.allCases) func aGroundTheReaderDoesNotKnowIsRefused(_ ground: UnknownGround) throws {
        let file = try patched {
            var canvas = $0["canvas"] as! [String: Any]
            canvas["ground"] = ground == .word ? "firm" as Any : 7 as Any
            $0["canvas"] = canvas
        }
        let line = refusal(file)
        #expect(line?.contains("canvas: ground") == true, "\(line ?? "read")")
    }

    @Test func aHardGroundIsKeptThroughTheFileAndByEveryDensity() throws {
        var themes = GlyphDensityFileTests.pair()
        for i in themes.indices { themes[i].canvas.ground = .hard }
        let file = try GlyphDensityFileTests.write(themes)
        for theme in themes {
            let read = try GlyphFile.read(file, density: theme.density)
            #expect(read.canvas.ground == .hard, "at \(theme.density)")
            #expect(read == theme, "at \(theme.density)")
        }
        // Two themes that differ in their ground are not densities of one theme.
        themes[1].canvas.ground = .soft
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphDensityFileTests.write(themes) }
        #expect(error?.description.contains("the canvas") == true, "\(error?.description ?? "written")")
    }

    // MARK: The theme

    @Test func aCellOutsideTheCanvasIsRefused() throws {
        var theme = tiny()
        theme.stack[0] = still("ground", cells: [
            .put(column: 9, row: 0, mark: .dot, size: 3, ink: 1, through: 0, ground: 0),
        ])
        let line = try refusal(theme)
        #expect(line?.contains("column 9") == true)
    }

    @Test func aThemeThatDoesNotAnswerTheQuestionIsRefused() throws {
        var theme = tiny()
        theme.stack.removeAll { $0.name == "question" }
        let line = try refusal(theme)
        #expect(line?.contains("asking") == true)
    }

    @Test func aLayerThatShowsOnlyWhenNobodyAsksDoesNotAnswerTheQuestion() throws {
        var theme = tiny()
        theme.stack[1] = still("question", when: ["!asking"], cells: [
            .put(column: 4, row: 4, mark: .bar, size: 12, ink: 1, through: 0, ground: 0),
        ])
        let line = try refusal(theme)
        #expect(line?.contains("asking") == true)
    }

    @Test func aThemeWithoutUrgencyIsRefused() throws {
        var theme = tiny()
        theme.stack.removeAll { $0.name == "alarm" }
        let line = try refusal(theme)
        #expect(line?.contains("urgent") == true)
    }

    @Test func aThemeOverItsCellsAFrameIsRefused() throws {
        let half = GlyphCaps.cellsAFrame / 2 + 1
        func loop(_ name: String) -> GlyphEntry {
            var data = Data()
            for i in 0..<half {
                GlyphCell.put(column: i % 8, row: (i / 8) % 8, mark: .dot, size: 1, ink: 0, through: 0, ground: 0)
                    .append(to: &data)
            }
            return .layer(GlyphLayer(
                name: name, kind: .loop, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: half)], cells: data))
        }
        var theme = tiny()
        theme.stack += [loop("ripples"), loop("reeds")]
        let line = try refusal(theme)
        #expect(line?.contains("\(GlyphCaps.cellsAFrame)") == true)
    }

    @Test func particlesThatLiveLessThanATickAreRefused() throws {
        // A life far under a tick would make the engine count more lives than a number holds.
        var theme = tiny()
        theme.stack.append(.field(
            name: "dust",
            .particles(GlyphParticles(
                count: 10, area: nil, velocity: [0, 1], spread: 0, life: 1e-300, mark: .dot, size: 4, ink: 1,
                over: false)),
            when: [], follows: []))
        let line = try refusal(theme)
        #expect(line?.contains("life") == true)
    }

    /// tiny() with a particles field of lenses that drift down, changed by `change`.
    private func drifting(_ change: (inout GlyphParticles) -> Void) -> GlyphTheme {
        var particles = GlyphParticles(
            count: 10, area: nil, velocity: [0, 1], spread: 0, life: 2, mark: .lens,
            size: GlyphMark.lensSize(angle: 0, weight: 1), ink: 1, over: false)
        change(&particles)
        var theme = tiny()
        theme.stack.append(.field(name: "drift", .particles(particles), when: [], follows: []))
        return theme
    }

    @Test func aParticlesFieldAlongItsPathWithAnotherMarkThanALensIsRefused() throws {
        let lens = drifting { $0.along = true }
        #expect(try GlyphFile.read(GlyphFile.write(lens)) == lens)
        let line = try refusal(drifting {
            $0.along = true
            $0.mark = .dash
            $0.size = 6
        })
        #expect(line?.contains("lens") == true)
    }

    @Test func aFadeThatSumsOverItsLifeIsRefused() throws {
        let whole = drifting { $0.fade = [0.5, 0.5] }
        #expect(try GlyphFile.read(GlyphFile.write(whole)) == whole)
        let line = try refusal(drifting { $0.fade = [0.6, 0.5] })
        #expect(line?.contains("fade") == true)
    }

    /// A tail or a sway each just past its bound, or not a number.
    enum PastSway: CaseIterable { case noTail, longTail, amount, period, shortPeriod, periodNotANumber }

    @Test(arguments: PastSway.allCases) func aTailOrASwayOutsideItsBoundsIsRefused(past: PastSway) throws {
        let over = 0.25
        let theme = drifting {
            $0.sway = .init(amount: 1, period: 2)
            switch past {
            case .noTail: $0.tail = 0
            case .longTail: $0.tail = GlyphCaps.tail + 1
            case .amount: $0.sway?.amount = GlyphCaps.swayAmount.upperBound + over
            case .period: $0.sway?.period = GlyphCaps.swayPeriod.upperBound + over
            case .shortPeriod: $0.sway?.period = GlyphCaps.swayPeriod.lowerBound - over
            case .periodNotANumber: $0.sway?.period = .nan
            }
        }
        // A number JSON cannot hold is refused as the file is written; any other as it is read.
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(try GlyphFile.write(theme)) }
    }

    /// tiny() with a waves field whose drops are changed by `change`.
    private func raining(_ change: (inout GlyphWaves.Drops) -> Void) -> GlyphTheme {
        var drops = GlyphWaves.Drops(rate: 20, life: 1.5, speed: 8, wavelength: 3, strength: 2)
        change(&drops)
        var theme = tiny()
        theme.stack.insert(.field(name: "pond", .waves(GlyphWaves(
            waves: [.init(kx: 0.3, ky: -0.1, speed: 1.5, slope: 0.25, phase: 1.25)], caustic: [0.1, 0.2, 0.3, 0.4],
            live: 0.6, shallow: 0, middle: 1, deep: 0, glint: 1, spark: 0.02, dashBelow: 0.35, drops: drops)),
            when: [], follows: []), at: 0)
        return theme
    }

    /// Each of the drops' five numbers just past each of its bounds, a rate that is no number, and drops within every
    /// bound that ask for more rings than the water holds.
    enum PastDrops: CaseIterable {
        case lowRate, highRate, shortLife, longLife, slow, fast, shortWave, longWave, weak, strong, rateNotANumber
        case tooManyRings
    }

    @Test(arguments: PastDrops.allCases) func dropsOutsideTheirBoundsAreRefused(past: PastDrops) throws {
        let rain = raining { _ in }
        #expect(try GlyphFile.read(GlyphFile.write(rain)) == rain)
        let over = 0.25
        let theme = raining {
            switch past {
            case .lowRate: $0.rate = GlyphCaps.dropRate.lowerBound - over
            case .highRate: $0.rate = GlyphCaps.dropRate.upperBound + over
            case .shortLife: $0.life = GlyphCaps.dropLife.lowerBound - over / 4
            case .longLife: $0.life = GlyphCaps.dropLife.upperBound + over
            case .slow: $0.speed = GlyphCaps.dropSpeed.lowerBound - over
            case .fast: $0.speed = GlyphCaps.dropSpeed.upperBound + over
            case .shortWave: $0.wavelength = GlyphCaps.dropWavelength.lowerBound - over
            case .longWave: $0.wavelength = GlyphCaps.dropWavelength.upperBound + over
            case .weak: $0.strength = GlyphCaps.dropStrength.lowerBound - over
            case .strong: $0.strength = GlyphCaps.dropStrength.upperBound + over
            case .rateNotANumber: $0.rate = .nan
            case .tooManyRings:
                $0 = .init(
                    rate: GlyphCaps.dropRate.upperBound, life: GlyphCaps.dropLife.upperBound,
                    speed: GlyphCaps.dropSpeed.upperBound, wavelength: 3, strength: 2)
            }
        }
        // A number JSON cannot hold is refused as the file is written; any other as it is read.
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(try GlyphFile.write(theme)) }
        if past == .tooManyRings { #expect(error?.description.contains("lower the rate") == true) }
    }

    // MARK: Free layers

    /// A free layer of `kind` whose one frame holds `marks`.
    private func free(_ name: String, kind: GlyphLayer.Kind = .still, _ marks: [GlyphFreeMark]) -> GlyphEntry {
        var data = Data()
        for mark in marks { mark.append(to: &data) }
        return .layer(GlyphLayer(
            name: name, kind: kind, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: marks.count)], cells: data,
            free: true))
    }

    private func mark(fromRight: Double = 4, y: Double = 4, size: Double = 2, ink: Int = 1) -> GlyphFreeMark {
        GlyphFreeMark(fromRight: fromRight, y: y, size: size, mark: .dot, angle: 0, ink: ink, alpha: 1, add: false, weight: 3)
    }

    @Test func aFreeLayerComesBackAsItWasWritten() throws {
        var theme = tiny()
        theme.stack.append(free("motes", [mark(), mark(fromRight: 24, y: 0, size: 32)]))
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
    }

    @Test func aFreeLayerWhoseBlockIsNotWholeRecordsIsRefused() throws {
        var theme = tiny()
        theme.stack.append(free("motes", [mark()]))
        let head = split(try GlyphFile.write(theme)).head
        let json = try JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
        var cells = theme.layers.map(\.cells)
        // Twelve bytes where the frames hold one mark of eight: a mark and a half.
        cells[cells.count - 1] += Data([1, 2, 3, 4])
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.theme(head: json, cells: cells) }
        #expect(error?.description.contains("motes") == true && error?.description.contains("12 bytes") == true)
    }

    @Test func aFreeMarkOutsideTheCanvasIsRefused() throws {
        // The canvas is 8 × 8 cells, 24 pt each way; a mark may lie on its edges but not past them.
        var edge = tiny()
        edge.stack.append(free("motes", [mark(fromRight: 24, y: 24)]))
        #expect(try GlyphFile.read(GlyphFile.write(edge)) == edge)
        for (fromRight, y) in [(24.25, 4.0), (4.0, 24.25)] {
            var theme = tiny()
            theme.stack.append(free("motes", [mark(fromRight: fromRight, y: y)]))
            let line = try refusal(theme)
            #expect(line?.contains("motes") == true && line?.contains("outside the canvas") == true, "\(line ?? "")")
        }
    }

    @Test func aFreeMarkThatIsNoFreeMarkOrHasNoSizeIsRefused() throws {
        // A dash where a free mark is a dot, a lens, a square or a ring, and a size of step 0.
        let dash = GlyphFreeMark(raw: mark().raw & ~(UInt64(0xf) << 32) | UInt64(GlyphMark.dash.rawValue) << 32)
        let none = GlyphFreeMark(raw: mark().raw & ~(UInt64(0xff) << 24))
        let foreign = GlyphFreeMark(raw: mark(ink: 1).raw | UInt64(0xff0) << 44)
        for (bad, says) in [(dash, "mark 2"), (none, "size 0"), (foreign, "ink")] {
            var theme = tiny()
            theme.stack.append(free("motes", [bad]))
            let line = try refusal(theme)
            #expect(line?.contains("motes") == true && line?.contains(says) == true, "\(line ?? "")")
        }
    }

    @Test func aFreeLayerThatEmitsIsRefused() throws {
        var theme = tiny()
        theme.glow = GlyphGlow(near: .init(reach: 6, gain: 1))
        guard case .layer(var motes) = free("motes", [mark()]) else { return }
        motes.emit = GlyphEmit(strength: 1, reach: .near)
        theme.stack.append(.layer(motes))
        let line = try refusal(theme)
        #expect(line?.contains("motes") == true && line?.contains("emit") == true, "\(line ?? "")")
    }

    @Test func aFreeLayerOfPartsIsRefused() throws {
        var theme = tiny()
        theme.stack.append(free("motes", kind: .parts, [mark()]))
        let line = try refusal(theme)
        #expect(line?.contains("motes") == true && line?.contains("parts") == true, "\(line ?? "")")
    }

    @Test func freeMarksCountTowardWhatAFrameDraws() throws {
        let marks = (0...GlyphCaps.cellsAFrame).map { mark(fromRight: Double($0 % 24), y: Double($0 / 24 % 24), size: 0.5) }
        var theme = tiny()
        theme.stack.append(free("motes", marks))
        let line = try refusal(theme)
        #expect(line?.contains("cells a frame") == true && line?.contains("\(GlyphCaps.cellsAFrame)") == true, "\(line ?? "")")
    }

    @Test func freeMarksOverTheAreaCapAreRefused() throws {
        let largest = GlyphCaps.freeMarkPoints * GlyphCaps.freeMarkPoints
        let count = Int(Double(GlyphCaps.freeArea) / largest) + 1
        let marks = (0..<count).map { _ in mark(fromRight: 12, y: 12, size: GlyphCaps.freeMarkPoints) }
        var theme = tiny()
        theme.stack.append(free("motes", marks))
        let line = try refusal(theme)
        #expect(line?.contains("free marks' area a frame") == true, "\(line ?? "")")
        // One fewer is within the cap, and the caps' use counts the marks and what they cover.
        theme.stack[theme.stack.count - 1] = free("motes", Array(marks.dropFirst()))
        let file = try GlyphFile.write(theme)
        #expect(try GlyphFile.read(file) == theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        #expect(uses.first { $0.name == "free marks' area a frame" }?.used == Int(Double(count - 1) * largest))
        #expect(uses.first { $0.name == "cells a frame" }?.used == count - 1)
    }

    // MARK: Free grains

    /// A free particles field of `count` dots of `size` points.
    private func grains(
        _ name: String, count: Int, size: Double = 1, _ change: (inout GlyphParticles) -> Void = { _ in }
    ) -> GlyphEntry {
        var field = GlyphParticles(
            count: count, area: nil, velocity: [0, 1], spread: 0, life: 2, mark: .dot, size: 63, ink: 1, over: false,
            free: .init(size: size))
        change(&field)
        return .field(name: name, .particles(field), when: [], follows: [])
    }

    @Test func aFreeFieldOverItsGrainsIsRefused() throws {
        var theme = tiny()
        theme.stack.append(grains("motes", count: GlyphCaps.grains))
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
        theme.stack[theme.stack.count - 1] = grains("motes", count: GlyphCaps.grains + 1)
        let line = try refusal(theme)
        #expect(line?.contains("motes") == true && line?.contains("count") == true, "\(line ?? "")")
    }

    @Test func aThemeOverItsGrainsIsRefused() throws {
        // Fields that each hold no more than a field may, together one grain past a theme's cap.
        var counts: [Int] = []
        var left = GlyphCaps.grainsATheme + 1
        while left > 0 {
            counts.append(min(left, GlyphCaps.grains))
            left -= counts.last!
        }
        var theme = tiny()
        theme.stack += counts.enumerated().map { grains("motes-\($0.offset)", count: $0.element) }
        let line = try refusal(theme)
        #expect(line?.contains("\(GlyphCaps.grainsATheme)") == true && line?.contains("grains") == true, "\(line ?? "")")
        // One fewer is within the cap, and the caps' use counts the theme's grains and names its fullest field.
        theme.stack[theme.stack.count - 1] = grains("motes-\(counts.count - 1)", count: counts.last! - 1)
        let file = try GlyphFile.write(theme)
        #expect(try GlyphFile.read(file) == theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        #expect(uses.first { $0.name == "free grains" }?.used == GlyphCaps.grainsATheme)
        #expect(uses.first { $0.name == "free grains in a field" }?.used == GlyphCaps.grains)
    }

    @Test func grainsCountTowardTheFreeArea() throws {
        // Grains of the largest size, each at four places of its tail: one more than the area's cap takes is refused.
        let size = GlyphCaps.freeMarkPoints, tail = GlyphCaps.tail
        let each = Double(tail) * size * size
        let count = Int(Double(GlyphCaps.freeArea) / each) + 1
        var theme = tiny()
        theme.stack.append(grains("motes", count: count, size: size) { $0.tail = tail })
        let line = try refusal(theme)
        #expect(line?.contains("free marks' area a frame") == true, "\(line ?? "")")
        theme.stack[theme.stack.count - 1] = grains("motes", count: count - 1, size: size) { $0.tail = tail }
        let file = try GlyphFile.write(theme)
        #expect(try GlyphFile.read(file) == theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        #expect(uses.first { $0.name == "free marks' area a frame" }?.used == Int(Double(count - 1) * each))
    }

    /// A grain's size, its spread or its glow's strength just past its bound.
    enum PastGrain: CaseIterable { case noSize, largeSize, negativeSpread, wideSpread, strongGlow }

    @Test(arguments: PastGrain.allCases) func aGrainsSizeOrSpreadOutsideItsBoundsIsRefused(past: PastGrain) throws {
        var theme = tiny()
        theme.glow = GlyphGlow(near: .init(reach: 6, gain: 1))
        theme.stack.append(grains("motes", count: 10) {
            $0.free?.glow = GlyphEmit(strength: 1, reach: .near)
            switch past {
            case .noSize: $0.free?.size = 0
            case .largeSize: $0.free?.size = GlyphCaps.freeMarkPoints + 0.25
            case .negativeSpread: $0.free?.sizeSpread = -0.1
            case .wideSpread: $0.free?.sizeSpread = 1.1
            case .strongGlow: $0.free?.glow?.strength = GlyphCaps.emitStrength.upperBound + 0.25
            }
        })
        let line = try refusal(theme)
        #expect(line?.contains("motes") == true, "\(line ?? "")")
    }

    @Test func aFreeFieldThatIsNoFreeMarkOrIsDrawnOverIsRefused() throws {
        for (change, says) in [
            ({ (p: inout GlyphParticles) in p.mark = .dash }, "dot, a lens"),
            ({ (p: inout GlyphParticles) in p.over = true }, "over"),
            ({ (p: inout GlyphParticles) in p.free?.glow = GlyphEmit(strength: 1, reach: .wide) }, "wide"),
        ] {
            var theme = tiny()
            theme.glow = GlyphGlow(near: .init(reach: 6, gain: 1))
            theme.stack.append(grains("motes", count: 10, change))
            let line = try refusal(theme)
            #expect(line?.contains("motes") == true && line?.contains(says) == true, "\(line ?? "")")
        }
    }

    // MARK: The rim and the inks, held to format 1's rules

    @Test func anEmptyRimIsRefused() throws {
        var theme = tiny()
        theme.rim = []
        let line = try refusal(theme)
        #expect(line?.contains("rim") == true)
    }

    @Test func aRimAlphaOutsideZeroToOneIsRefused() throws {
        var theme = tiny()
        theme.rim[1].alpha = 7
        let line = try refusal(theme)
        #expect(line?.contains("rim[1].alpha") == true)
    }

    @Test func aRimThatDoesNotRiseIsRefused() throws {
        var theme = tiny()
        theme.rim = [RimStop(elevation: 6, alpha: 0), RimStop(elevation: -6, alpha: 1)]
        let line = try refusal(theme)
        #expect(line?.contains("rim[1].elevation") == true)
    }

    @Test func inkStopsThatFallForASideAreRefused() throws {
        var theme = tiny()
        // the rising side reads -6 (both) then -10 (rising)
        theme.inks.stops[1].elevation = -10
        let line = try refusal(theme)
        #expect(line?.contains("inks.stops[1].elevation") == true)
        #expect(line?.contains("rising") == true)
    }

    @Test func inksWithoutAStopForTheSettingSunAreRefused() throws {
        var theme = tiny()
        theme.inks.stops[0].side = .rising
        let line = try refusal(theme)
        #expect(line?.contains("setting") == true)
    }

    @Test func aRisingAndASettingStopMayShareAnElevation() throws {
        var theme = tiny()
        let colours = theme.inks.stops[1].colours
        theme.inks.stops = [
            .init(elevation: -6, side: .both, colours: colours),
            .init(elevation: 0, side: .rising, colours: colours),
            .init(elevation: 0, side: .setting, colours: colours),
        ]
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
    }

    // MARK: The caps

    @Test func theCapsCountTheLargestFrameOfEachMovingLayerAndNameTheLongestLoop() throws {
        func loop(_ name: String, frames sizes: [Int], every: Int) -> GlyphEntry {
            var data = Data()
            var frames: [GlyphFrame] = []
            for size in sizes {
                frames.append(GlyphFrame(first: data.count / GlyphCell.bytes, shades: 0, puts: size))
                for _ in 0..<size {
                    GlyphCell.put(column: 1, row: 1, mark: .dot, size: 1, ink: 0, through: 0, ground: 0).append(to: &data)
                }
            }
            return .layer(GlyphLayer(name: name, kind: .loop, every: every, frames: frames, cells: data))
        }
        var theme = tiny()
        theme.stack += [loop("ripples", frames: [3, 7, 2], every: 2), loop("reeds", frames: [5], every: 4)]
        let file = try GlyphFile.write(theme)
        let uses = GlyphCaps.use(of: theme, fileBytes: file.count)
        let cells = try #require(uses.first { $0.name == "cells a frame" })
        #expect(cells.used == 7 + 5 && cells.wholeScene)
        let ticks = try #require(uses.first { $0.name == "ticks a loop plays" })
        #expect(ticks.used == 6 && ticks.holder == "ripples" && !ticks.wholeScene)
        #expect(uses.first { $0.name == "file bytes" }?.used == file.count)
    }

    // MARK: A theme's events

    /// tiny() with an event of its own every 240 s, a sky of 0.2 and a clip on the event that finishes.
    private func eventful(
        events: [GlyphTimedEvent] = [GlyphTimedEvent(name: "owl", every: 240)], sky: Double = 0.2,
        on: String = "owl", kind: GlyphLayer.Kind = .clip
    ) -> GlyphTheme {
        var theme = tiny()
        theme.events = events
        theme.sky = sky
        var data = Data()
        GlyphCell.put(column: 2, row: 2, mark: .dot, size: 3, ink: 1, through: 0, ground: 0).append(to: &data)
        theme.stack.append(.layer(GlyphLayer(
            name: "hoot", kind: kind, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: data,
            on: kind == .clip ? on : nil, finishes: true)))
        return theme
    }

    @Test func aThemesEventsAreKeptAndWhatDoesNotFitIsRefused() throws {
        let theme = eventful()
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
        // A clip on an event the engine gives needs no event of the theme's own.
        #expect(try GlyphFile.read(GlyphFile.write(eventful(events: [], on: "meteor"))) == eventful(events: [], on: "meteor"))

        #expect(try refusal(eventful(events: [GlyphTimedEvent(name: "commit", every: 240)]))?.contains("already") == true)
        let twice = [GlyphTimedEvent(name: "owl", every: 240), GlyphTimedEvent(name: "owl", every: 600)]
        #expect(try refusal(eventful(events: twice))?.contains("twice") == true)
        for every in [GlyphCaps.eventEvery.lowerBound - 1, GlyphCaps.eventEvery.upperBound + 1] {
            #expect(try refusal(eventful(events: [GlyphTimedEvent(name: "owl", every: every)]))?.contains("every") == true)
        }
        #expect(try refusal(eventful(sky: GlyphCaps.sky.upperBound + 0.1))?.contains("sky") == true)
        #expect(try refusal(eventful(kind: .still))?.contains("clip") == true)
        #expect(try refusal(eventful(on: "fox"))?.contains("no event") == true)
    }

    // MARK: A theme's follows

    private func line(_ points: [(Double, Double)]) -> [GlyphFollowPoint] { points.map { .init(at: $0.0, value: $0.1) } }

    private func follows(
        _ what: GlyphFollowTarget, of: GlyphSource = .number(.waited), _ points: [(Double, Double)] = [(0, 0), (40, 1)],
        inertia: Double = 0
    ) -> GlyphLayerFollow {
        GlyphLayerFollow(what: what, follow: GlyphFollow(of: of, line: line(points), inertia: inertia))
    }

    /// The toned theme with an event of its own, a field of water and one of snow, and follows of every source on its
    /// layers, its cloud and its fields: the water's live follows the wind in two points, as today's pair says it.
    private func following() -> GlyphTheme {
        var theme = GlyphToneFileTests.fitting
        theme.events = [GlyphTimedEvent(name: "owl", every: 240)]
        let set: [(String, [GlyphLayerFollow])] = [
            ("sand", [follows(.emit, of: .pulse(event: "commit", seconds: 2), [(0, 0), (1, 2)])]),
            ("shimmer", [
                follows(.lift, of: .number(.moonlight), [(0, 0), (1, 1)], inertia: 30),
                follows(.column, of: .number(.moonBearing), [(-10, -5), (10, 5)]),
            ]),
            ("flash", [
                follows(.cover, of: .holds(["asking", "!dark"]), [(0, 0.2), (1, 1)]),
                follows(.row, [(0, 0), (240, 3)]),
            ]),
            ("drift", [follows(.count, [(0, 0), (40, 2)], inertia: 5)]),
            ("crystal", [
                follows(.points, of: .number(.worked), [(0, 0), (3, 0.5), (6, 1)], inertia: 60),
                follows(.gloss, of: .pulse(event: "owl", seconds: 4), [(0, 1), (1, 3)]),
                follows(.front, of: .number(.activity), [(0, 0), (1, 1)]),
                follows(.light, of: .number(.weekday), [(1, 0.5), (7, 2)]),
                follows(.emit, of: .number(.moonPhase), [(0, 0), (0.5, 4), (1, 0)]),
            ]),
        ]
        for (name, list) in set { theme = GlyphToneFileTests.changing(theme, name) { $0.follows = list } }
        let waves = GlyphWaves(
            waves: [.init(kx: 0.3, ky: -0.1, speed: 1.5, slope: 0.25, phase: 1.25)], caustic: [0.1, 0.2, 0.3, 0.4],
            live: 0.6, shallow: 0, middle: 1, deep: 2, glint: 3, spark: 0.02, dashBelow: 0.35)
        theme.stack.append(.field(name: "water", .waves(waves), when: [], follows: [
            GlyphFollows(param: "live", follow: GlyphFollow(of: .wind, line: line([(0, 0.2), (12, 1)]))),
        ]))
        let snow = GlyphParticles(
            count: 20, area: nil, velocity: [0, 2], spread: 0.3, life: 4, mark: .dot, size: 4, ink: 1, over: false)
        theme.stack.append(.field(name: "snow", .particles(snow), when: [], follows: [
            GlyphFollows(param: "count", follow: GlyphFollow(
                of: .holds(["working"]), line: line([(0, 10), (1, 300)]), inertia: 2)),
            GlyphFollows(param: "velocity", follow: GlyphFollow(
                of: .pulse(event: "owl", seconds: 30), line: line([(0, 1), (1, 3)]))),
        ]))
        return theme
    }

    /// The head's entry of the stack named `name`.
    private func entry(_ name: String, in file: Data) -> [String: Any]? {
        (split(file).head["stack"] as? [[String: Any]])?.first { ($0["layer"] ?? $0["name"]) as? String == name }
    }

    @Test func aThemesFollowsAreKeptAndWhatDoesNotFitIsRefused() throws {
        let theme = following()
        let file = try GlyphFile.write(theme)
        #expect(try GlyphFile.read(file) == theme)
        // The wind's follow in two points is today's pair, written in its six keys; any other keeps its line.
        let water = try #require(entry("water", in: file)?["follows"] as? [[String: Any]])
        #expect(water.map { $0.keys.sorted() } == [["from", "high", "low", "of", "param", "to"]])
        let snow = try #require(entry("snow", in: file)?["follows"] as? [[String: Any]])
        #expect(snow.allSatisfy { $0["line"] != nil })
        let fixture = try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("one-density.scene.bin"))
        #expect(try GlyphFile.write(GlyphFile.read(fixture)) == fixture)
        // Only the new form is followed (F13): a theme whose one follow is today's pair keeps no follow state.
        let traits = GlyphTraits(of: theme)
        #expect(traits.follows)
        #expect(traits.movedToneLayers.map { theme.stack[$0].name } == ["shimmer", "flash"])
        var paired = GlyphToneFileTests.fitting
        paired.stack += theme.stack.filter { $0.name == "water" }
        #expect(!GlyphTraits(of: paired).follows)

        func changed(_ name: String, _ change: (inout GlyphLayer) -> Void) throws -> String? {
            try refusal(GlyphToneFileTests.changing(theme, name, change))
        }
        func says(_ refusal: String?, _ word: String, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(refusal?.contains(word) == true, "\(refusal ?? "read")", sourceLocation: sourceLocation)
        }
        // A target the layer has none of.
        says(try changed("question") { $0.follows = [follows(.cover)] }, "none of")
        says(try changed("alarm") { $0.follows = [follows(.points)] }, "none of")
        says(try changed("sand") { $0.follows = [follows(.column)] }, "none of")
        says(try changed("shimmer") { $0.follows = [follows(.count)] }, "none of")
        // Two ways to show parts, or one target twice.
        says(try changed("drift") { $0.follows = [follows(.count), follows(.pick)] }, "both pick and count")
        says(try changed("drift") { $0.count = "commits" }, "already counted")
        says(try changed("drift") { $0.follows = [follows(.count), follows(.count)] }, "twice")
        // A line that is no line, an inertia out of its bounds.
        let most = GlyphCaps.followPoints.upperBound + 1
        for points in [[(0.0, 0.0)], (0..<most).map { (Double($0), 0.0) }] {
            says(try changed("drift") { $0.follows = [follows(.count, points)] }, "a line of")
        }
        says(try changed("drift") { $0.follows = [follows(.count, [(0, 0), (10, 1), (10, 2)])] }, "does not rise")
        for inertia in [GlyphCaps.followInertia.lowerBound - 1, GlyphCaps.followInertia.upperBound + 1] {
            says(try changed("drift") { $0.follows = [follows(.count, inertia: inertia)] }, "inertia")
        }
        // A source nobody gives.
        says(try changed("drift") { $0.follows = [follows(.count, of: .pulse(event: "fox", seconds: 2))] }, "no event")
        let short = GlyphCaps.pulseSeconds.lowerBound / 2
        says(try changed("drift") { $0.follows = [follows(.count, of: .pulse(event: "commit", seconds: short))] }, "seconds")
        says(try changed("drift") { $0.follows = [follows(.count, of: .holds(["hungry"]))] }, "does not know")
        var head = split(file)
        var stack = head.head["stack"] as! [[String: Any]]
        let drift = stack.firstIndex { $0["layer"] as? String == "drift" }!
        var list = stack[drift]["follows"] as! [[String: Any]]
        list[0]["of"] = "hunger"
        stack[drift]["follows"] = list
        head.head["stack"] = stack
        says(refusal(joined(head: head.head, rest: head.rest)), "no number")
        // A waves field's live follows only the world's numbers (F7).
        var lively = theme
        let w = lively.stack.firstIndex { $0.name == "water" }!
        if case .field(let name, let field, let when, _) = lively.stack[w] {
            lively.stack[w] = .field(name: name, field, when: when, follows: [
                GlyphFollows(param: "live", follow: GlyphFollow(of: .number(.activity), line: line([(0, 0), (1, 1)]))),
            ])
        }
        says(try refusal(lively), "world")
        // Two tone layers that scale the same emitting surface (F4).
        var twice = theme
        twice.stack.insert(GlyphToneFileTests.toneLayer("dune", kind: .still, frames: [[
            GlyphToneCell(column: 1, row: 1, tone: 90, surface: 0),
        ]]), at: 2)
        twice = GlyphToneFileTests.changing(twice, "dune") { $0.follows = [follows(.emit, [(0, 0), (40, 1)])] }
        says(try refusal(twice), "same emitting surface")
        // One tone layer moved more than the cap.
        var moved = GlyphToneFileTests.base()
        for k in 0...GlyphCaps.movedToneLayers {
            moved.stack.append(GlyphToneFileTests.toneLayer("stone-\(k)", kind: .still, frames: [[
                GlyphToneCell(column: k, row: 1, tone: 90, surface: 2),
            ]]))
            moved = GlyphToneFileTests.changing(moved, "stone-\(k)") { $0.follows = [follows(.column, [(0, 0), (40, 1)])] }
        }
        says(try refusal(moved), "moved")
        // Points and light are not a cloud in characters' (F14).
        let lettered = GlyphMaterialTests.fitting
        let cloud = try #require(lettered.layers.first { $0.cloud != nil }?.name)
        for what in [GlyphFollowTarget.points, .light] {
            says(try refusal(GlyphToneFileTests.changing(lettered, cloud) { $0.follows = [follows(what, [(0, 0), (1, 1)])] }),
                 "none of")
        }
    }

    /// A move is counted in the canvas's own cells whatever density is read, as the engine holds it: a column follow
    /// past the canvas's 60 columns is refused at density 2 too, where the denser grid has 120, and one at the edge
    /// reads at both (a bug the review found: density 2 took what density 1 refused, and the engine cut it).
    @Test func aMovesSpanIsTheCanvasOwnCellsInEveryDensity() throws {
        func written(_ most: Double) throws -> Data {
            let themes = [1.0, 2.0].map { density -> GlyphTheme in
                var theme = GlyphToneFileTests.base(density: density, densities: [1, 2])
                theme.stack.append(GlyphToneFileTests.toneLayer("stone", kind: .still, frames: [[
                    GlyphToneCell(column: 1, row: 1, tone: 90, surface: 0),
                ]]))
                return GlyphToneFileTests.changing(theme, "stone") { $0.follows = [follows(.column, [(0, 0), (1, most)])] }
            }
            return try GlyphFile.write(themes[0], denser: [themes[1]])
        }
        let edge = try written(60), past = try written(61)
        for density in [1.0, 2.0] {
            #expect(said(edge, density: density) == nil, "density \(density): \(said(edge, density: density) ?? "")")
            #expect(said(past, density: density) != nil, "density \(density)")
        }
    }


    // MARK: A cloud's pivot and its rider

    /// A cloud of one point on the plain camera, named `name`, with its follows.
    private func cloud(_ name: String, _ cloud: GlyphCloud, follows: [GlyphLayerFollow] = []) -> GlyphEntry {
        var layer = GlyphCloudTests.cloudLayer(cloud, points: [GlyphCloudTests.point()], name: name)
        layer.follows = follows
        return .layer(layer)
    }

    /// A turn of a whole turn over the line, with no inertia.
    private var turning: GlyphLayerFollow { follows(.turn, [(0, 0), (40, 360)]) }

    /// A globe that turns by a follow about its own pivot, and a moon on its camera and pivot that rides it and turns
    /// by its own follow as well; `change` edits the two before the theme is made.
    private func riding(_ change: (inout GlyphCloud, inout [GlyphLayerFollow], inout GlyphCloud, inout [GlyphLayerFollow]) -> Void = { _, _, _, _ in })
        -> GlyphTheme
    {
        var globe = GlyphCloudTests.plain, moon = GlyphCloudTests.plain
        globe.pivot = [1, 2, 3]
        moon.pivot = [1, 2, 3]
        moon.rides = "globe"
        var globeFollows = [turning], moonFollows = [turning]
        change(&globe, &globeFollows, &moon, &moonFollows)
        return GlyphCloudTests.base(layers: [cloud("globe", globe, follows: globeFollows), cloud("moon", moon, follows: moonFollows)])
    }

    /// Whether the reader's refusal of `theme` names `layer` and says `word`.
    private func refuses(_ theme: GlyphTheme, naming layer: String, _ word: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let line = try refusal(theme)
        #expect(line?.contains(layer) == true, "\(line ?? "read")", sourceLocation: sourceLocation)
        #expect(line?.contains(word) == true, "\(line ?? "read")", sourceLocation: sourceLocation)
    }

    @Test func aCloudsPivotAndRiderAreReadBack() throws {
        let theme = riding()
        let file = try GlyphFile.write(theme)
        #expect(try GlyphFile.read(file) == theme)
        let moon = try #require(entry("moon", in: file)?["cloud"] as? [String: Any])
        #expect(moon["pivot"] as? [Double] == [1, 2, 3])
        #expect(moon["rides"] as? String == "globe")
        // A head written by hand with the two keys reads to the model that says them.
        let plain = riding { globe, _, moon, _ in
            globe.pivot = nil
            moon.pivot = nil
            moon.rides = nil
        }
        var (head, rest) = split(try GlyphFile.write(plain))
        var stack = head["stack"] as! [[String: Any]]
        for (k, object) in stack.enumerated() where object["cloud"] != nil {
            var cloud = object["cloud"] as! [String: Any]
            cloud["pivot"] = [1, 2, 3]
            if object["layer"] as? String == "moon" { cloud["rides"] = "globe" }
            stack[k]["cloud"] = cloud
        }
        head["stack"] = stack
        #expect(said(joined(head: head, rest: rest)) == nil)
        #expect(try GlyphFile.read(joined(head: head, rest: rest)) == theme)
    }

    /// The head `main` wrote for the plain cloud of one point, before a cloud had a pivot or a rider: a cloud with
    /// neither is written to the same bytes.
    @Test func aCloudWithoutThemIsWrittenAsBefore() throws {
        let main = ##"{"author":"Someone","canvas":{"anchor":"bottom","columns":80,"rows":200},"format":2,"inks":{"stops":[{"colours":["#000000","#141e3c"],"elevation":-6,"side":"both"},{"colours":["#0a0a0a","#ffffff"],"elevation":10,"side":"rising"}]},"license":"MIT","name":"sky","rim":[{"alpha":0,"elevation":-6},{"alpha":1,"elevation":6}],"stack":[{"block":0,"every":1,"frames":[[0,1]],"kind":"still","layer":"question","when":["asking"]},{"block":1,"every":1,"frames":[[0,1]],"kind":"still","layer":"alarm","when":["urgent"]},{"block":2,"cloud":{"ambient":0.29999999999999999,"back":0.5,"centre":[120,300],"emitters":0,"eye":[0,0,-10],"fog":[2,50],"fov":40,"light":[0.29999999999999999,0.80000000000000004,-0.5],"lit":0.5,"look":[0,0,0],"sizeAt":10,"unit":0.00390625},"every":1,"frames":[[0,1]],"kind":"still","layer":"stars"}],"title":"Sky","version":"1.0.0"}"##
        let bytes = [UInt8](try GlyphFile.write(GlyphCloudTests.theme(points: [GlyphCloudTests.point()])))
        let length = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        let head = String(decoding: bytes[8..<(8 + length)], as: UTF8.self)
        #expect(head == main)
        #expect(!head.contains("pivot") && !head.contains("rides"))
    }

    @Test func aRiderKeepsItsRiddensTurnMotion() throws {
        let theme = riding { globe, globeFollows, moon, _ in
            globe.camera.motion = .turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [1, 3], reverse: false)
            moon.camera.motion = globe.camera.motion
            globe.pivot = nil
            moon.pivot = nil
            globeFollows = []
        }
        #expect(said(try GlyphFile.write(theme)) == nil)
        #expect(try GlyphFile.read(GlyphFile.write(theme)) == theme)
    }

    @Test func aTurnFollowOnALayerOfCellsIsRefused() throws {
        for what in [GlyphFollowTarget.turn, .tilt, .lightElevation] {
            let theme = GlyphToneFileTests.changing(riding(), "question") { $0.follows = [follows(what, [(0, 0), (40, 90)])] }
            try refuses(theme, naming: "question", "follows \(what.rawValue)")
        }
    }

    @Test func anInertiaOnATurnIsRefused() throws {
        for what in [GlyphFollowTarget.turn, .tilt] {
            try refuses(riding { _, globeFollows, _, _ in globeFollows = [follows(what, [(0, 0), (40, 90)], inertia: 2)] },
                         naming: "globe", "inertia")
        }
        // The light's elevation may take one.
        let slow = riding { _, globeFollows, _, _ in globeFollows.append(follows(.lightElevation, [(0, 0), (40, 90)], inertia: 2)) }
        #expect(said(try GlyphFile.write(slow)) == nil)
    }

    @Test func aTurnFollowBesideATurnMotionIsRefused() throws {
        try refuses(riding { globe, _, moon, _ in
            globe.camera.motion = .turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [1, 3], reverse: false)
            moon.camera.motion = globe.camera.motion
        }, naming: "globe", "turn")
    }

    @Test func ridingWhatIsNoCloudIsRefused() throws {
        // A layer of cells, a name the stack does not have, and the cloud itself.
        for ridden in ["question", "sun", "moon"] {
            try refuses(riding { _, _, moon, _ in moon.rides = ridden }, naming: "moon", "rides")
        }
    }

    @Test func ridingARiderIsRefused() throws {
        var theme = riding()
        var star = GlyphCloudTests.plain
        star.pivot = [1, 2, 3]
        star.rides = "moon"
        theme.stack.append(cloud("star", star, follows: [turning]))
        try refuses(theme, naming: "star", "rides")
    }

    @Test func ridingATiltedCloudIsRefused() throws {
        try refuses(riding { _, globeFollows, _, _ in globeFollows.append(follows(.tilt, [(0, 0), (40, 20)])) },
                    naming: "moon", "tilt")
    }

    @Test func ridingACloudThatDoesNotTurnIsRefused() throws {
        try refuses(riding { _, globeFollows, _, _ in globeFollows = [] }, naming: "moon", "turn")
    }

    @Test func aRiderOfAnotherCameraOrPivotIsRefused() throws {
        try refuses(riding { _, _, moon, _ in moon.camera.eye = [0, 1, -10] }, naming: "moon", "camera")
        try refuses(riding { _, _, moon, _ in moon.pivot = [1, 2, 4] }, naming: "moon", "pivot")
        // One that says the ridden's pivot through its motion, as the ridden says it by its own key, is read.
        let same = riding { globe, globeFollows, moon, _ in
            globe.camera.motion = .turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [1, 3], reverse: false)
            moon.camera.motion = globe.camera.motion
            globe.pivot = [1, 0, 3]
            moon.pivot = nil
            globeFollows = []
        }
        #expect(said(try GlyphFile.write(same)) == nil)
    }

    @Test func aLightsElevationWithoutABearingIsRefused() throws {
        for light in [nil, [0, 1, 0], [0.0004, 1, 0.0004]] as [[Double]?] {
            try refuses(riding { globe, globeFollows, _, _ in
                globe.light = light
                globeFollows.append(follows(.lightElevation, [(0, 0), (40, 90)]))
            }, naming: "globe", "light")
        }
        let leaning = riding { globe, globeFollows, _, _ in
            globe.light = [0.002, 1, 0]
            globeFollows.append(follows(.lightElevation, [(0, -90), (40, 90)]))
        }
        #expect(said(try GlyphFile.write(leaning)) == nil)
    }

    /// A file whose cloud's light is not three numbers and whose light's elevation follows is refused for its light, as
    /// any cloud's light is, and does not trap the reader (a bug the review found).
    @Test func aLightOfTwoNumbersBesideALightsElevationIsRefused() throws {
        for light in [[0.3, 0.8], [0.3], []] as [[Double]] {
            try refuses(riding { globe, globeFollows, _, _ in
                globe.light = light
                globeFollows.append(follows(.lightElevation, [(0, 0), (40, 90)]))
            }, naming: "globe", "light is \(light.count) numbers")
        }
    }

    @Test func aPivotBesideAnotherMotionPivotIsRefused() throws {
        func turning(pivot: [Double]?) -> GlyphTheme {
            riding { globe, globeFollows, moon, _ in
                globe.camera.motion = .turn(ticks: GlyphCaps.turnTicks.lowerBound, pivot: [1, 3], reverse: false)
                moon.camera.motion = globe.camera.motion
                globe.pivot = pivot
                moon.pivot = nil
                globeFollows = []
            }
        }
        try refuses(turning(pivot: [2, 0, 3]), naming: "globe", "pivot")
        try refuses(turning(pivot: [1, 0, 2]), naming: "globe", "pivot")
        #expect(said(try GlyphFile.write(turning(pivot: [1, 0, 3]))) == nil)
        // A pivot that is not three numbers within the reach.
        try refuses(riding { globe, _, _, _ in globe.pivot = [1, 2] }, naming: "globe", "pivot")
        try refuses(riding { globe, _, moon, _ in
            globe.pivot = [GlyphCaps.cloudReach + 1, 0, 0]
            moon.pivot = globe.pivot
        }, naming: "globe", "pivot")
    }

    // MARK: Sixty-four surfaces and 524 288 gathered points

    /// The toned theme of `GlyphToneFileTests` with `count` surfaces, a tone cell and a point of its cloud in tone in
    /// the last of the first 64.
    private func surfaced(_ count: Int) -> GlyphTheme {
        typealias T = GlyphToneFileTests
        var theme = T.fitting
        theme.surfaces += (theme.surfaces.count..<count).map { k in
            GlyphSurface(ramp: [k % 4, (k + 1) % 4])
        }
        let last = min(count, 64) - 1
        theme = T.holding(theme, "sand", [
            GlyphToneCell(column: 3, row: 4, tone: 90, surface: 0),
            GlyphToneCell(column: 5, row: 4, tone: 200, surface: last, coverage: 7),
        ])
        theme.stack[theme.stack.count - 1] = T.cloud([
            T.point(0, surface: 0), T.point(1, surface: last), T.point(2, surface: 0), T.point(3, surface: last),
        ])
        return theme
    }

    @Test func aThemeOfSixtyFourSurfacesIsRead() throws {
        let theme = surfaced(64)
        let file = try GlyphFile.write(theme)
        #expect(said(file) == nil)
        #expect((try? GlyphFile.read(file)) == theme)
    }

    @Test func aPointInTonePastSurfaceThirtyOneWithAnInkIsRefusedWithALine() throws {
        // Word 2 flat (bit 12), bit 11 the surface's sixth and bit 0 an ink: surface 32 beside ink 1, which no writer
        // makes; the reader refuses it with a line rather than stopping.
        var theme = surfaced(64)
        var record = Data()
        GlyphToneFileTests.point(0, surface: 0).append(to: &record)
        let w2 = UInt32(0x1000 | 0x800 | 0x1)
        for k in 0..<4 { record[record.startIndex + 8 + k] = UInt8(truncatingIfNeeded: w2 >> (8 * UInt32(k))) }
        let last = theme.stack.count - 1
        guard case .layer(var crystal) = theme.stack[last] else { Issue.record("no cloud"); return }
        crystal.cells = record
        crystal.frames = [GlyphFrame(first: 0, shades: 0, puts: 1)]
        crystal.cloud?.front = nil
        theme.stack[last] = .layer(crystal)
        let line = try refusal(theme)
        #expect(line?.contains("crystal") == true && line?.contains("point 0 names surface 32 and ink 1") == true,
            "\(line ?? "read")")
    }

    @Test func aSixtyFifthSurfaceIsRefused() throws {
        let line = try refusal(surfaced(65))
        #expect(line?.contains("surfaces: 65, over the 64") == true, "\(line ?? "read")")
    }

    @Test func gatheredPointsAreReadToTheNewCapAndRefusedPastIt() throws {
        // Two clouds in tone of points all alike, so that the file packs under its cap of bytes.
        func theme(_ counts: [Int]) -> GlyphTheme {
            var theme = GlyphToneFileTests.base()
            var model = GlyphCloudTests.plain
            model.tone = true
            let point = GlyphToneFileTests.point(1, surface: 2)
            theme.stack += counts.enumerated().map { k, count in
                .layer(GlyphLayer(
                    name: "crystal\(k)", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: count)],
                    cells: GlyphCloudTests.records(point, count: count), cloud: model))
            }
            return theme
        }
        let full = theme([262_144, 262_144])
        let file = try GlyphFile.write(full)
        #expect(said(file) == nil)
        let line = try refusal(theme([262_144, 262_145]))
        #expect(line?.contains("over the 524288") == true, "\(line ?? "read")")
    }
}
