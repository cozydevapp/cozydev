import Foundation
import Testing
@testable import CozyCore

/// A glyph theme's file holding its cells in several densities beside one shared head: each density comes back as it
/// was written, what is shared is written once, and a file whose densities do not hold together is refused.
@Suite struct GlyphDensityFileTests {
    // MARK: Helpers

    /// A cell layer at a density's canvas of `columns` × `rows`: `cells(frame, tile, size)` gives a frame's cells in a
    /// tile, placed within it; they lie as R1 says, every tile's shades and then every tile's puts.
    static func cellLayer(
        _ name: String, kind: GlyphLayer.Kind, frames count: Int, when: [String], columns: Int, rows: Int,
        cells: (Int, Int, (columns: Int, rows: Int)) -> [GlyphCell]
    ) -> GlyphEntry {
        let across = (columns + 127) / 128, down = (rows + 511) / 512
        var data = Data(), frames: [GlyphFrame] = [], first = 0
        for f in 0..<count {
            var tiles: [GlyphFrame.Tile] = [], shades: [GlyphCell] = [], puts: [GlyphCell] = []
            for t in 0..<(across * down) {
                let size = (min(128, columns - 128 * (t % across)), min(512, rows - 512 * (t / across)))
                let list = cells(f, t, size)
                shades += list.filter(\.isShade)
                puts += list.filter { !$0.isShade }
                tiles.append(.init(shades: list.filter(\.isShade).count, puts: list.filter { !$0.isShade }.count))
            }
            for cell in shades + puts { cell.append(to: &data) }
            frames.append(GlyphFrame(
                first: first, shades: shades.count, puts: puts.count, tiles: tiles.count > 1 ? tiles : []))
            first += shades.count + puts.count
        }
        return .layer(GlyphLayer(name: name, kind: kind, every: 2, frames: frames, cells: data, when: when))
    }

    static let cloud = GlyphCloud(
        camera: GlyphCamera(eye: [0, 0, -10], look: [0, 0, 0], fov: 40, centre: [120, 300]), unit: 1.0 / 256,
        fog: [2, 50], sizeAt: 10, light: [0.3, 0.8, -0.5], ambient: 0.3, back: 0.5, lit: 0.5, emitters: 0)

    /// The theme at each of `densities`, made by hand: a tone, a still ground with cells in every tile, a still that
    /// answers the question, a loop of three frames that shows urgency, a free layer of two marks and a cloud of four
    /// points. Its cells differ between densities (their size is ten times the density); the rest does not.
    static func pair(columns: Int = 80, rows: Int = 300, densities: [Double] = [1, 1.5]) -> [GlyphTheme] {
        densities.map { d in
            let c = Int((Double(columns) * d).rounded()), r = Int((Double(rows) * d).rounded())
            let size = Int(d * 10) % 64
            let ground = cellLayer("ground", kind: .still, frames: 1, when: [], columns: c, rows: r) { _, _, tile in
                [
                    .shade(column: 0, row: 0, factor: 100),
                    .put(column: tile.columns - 1, row: tile.rows - 1, mark: .dot, size: size, ink: 1, through: 0, ground: 0),
                    .put(column: tile.columns / 2, row: tile.rows / 2, mark: .dash, size: size, ink: 0, through: 1, ground: 2),
                ]
            }
            let question = cellLayer("question", kind: .still, frames: 1, when: ["asking"], columns: c, rows: r) { _, t, _ in
                t == 0 ? [.put(column: 3, row: 4, mark: .bar, size: size, ink: 1, through: 0, ground: 0)] : []
            }
            let alarm = cellLayer("alarm", kind: .loop, frames: 3, when: ["urgent"], columns: c, rows: r) { k, t, _ in
                t == 0 ? (0...k).map { .put(column: $0, row: k, mark: .slash, size: size, ink: 1, through: 0, ground: 0) } : []
            }
            var motes = Data()
            for x in [4.0, 20.0] {
                GlyphFreeMark(fromRight: x, y: 8, size: 2, mark: .dot, angle: 0, ink: 1, alpha: 1, add: false, weight: 3)
                    .append(to: &motes)
            }
            var stars = Data()
            for i in 0..<4 { GlyphCloudPoint(x: i * 10, y: -i, z: i, light: 200, size: 12, ink: 1).append(to: &stars) }
            return GlyphTheme(
                name: "pair", title: "Pair", author: "Someone", license: "MIT", version: "1.0.0",
                canvas: GlyphCanvas(columns: columns, rows: rows, anchor: .bottom, densities: densities),
                rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 6, alpha: 1)],
                inks: GlyphInks(stops: [
                    .init(elevation: -6, side: .both, colours: [RGB(r: 0, g: 0, b: 0), RGB(r: 20, g: 30, b: 60)]),
                    .init(elevation: 10, side: .rising, colours: [RGB(r: 10, g: 10, b: 10), RGB(r: 255, g: 255, b: 255)]),
                ]),
                stack: [
                    .field(name: "sky", .tone(GlyphTone(from: .top, length: 40, ramp: [
                        .init(at: 0, ink: 0, mark: .dot, size: 2), .init(at: 1, ink: 1, mark: .dot, size: 4),
                    ])), when: [], follows: []),
                    ground, question, alarm,
                    .layer(GlyphLayer(
                        name: "motes", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 2)],
                        cells: motes, free: true)),
                    .layer(GlyphLayer(
                        name: "stars", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 4)],
                        cells: stars, cloud: cloud)),
                ],
                glow: GlyphGlow(near: .init(reach: 6, gain: 1)), density: d)
        }
    }

    /// The pair's themes without the free layer and the cloud, and with ten more stills: thirteen cell layers.
    static func thirteen(densities: [Double]) -> [GlyphTheme] {
        pair(densities: densities).map { theme in
            var theme = theme
            theme.stack.removeLast(2)
            let (c, r) = (theme.columns, theme.rows)
            for n in 0..<10 {
                theme.stack.append(cellLayer("still-\(n)", kind: .still, frames: 1, when: [], columns: c, rows: r) { _, _, tile in
                    [.put(column: tile.columns - 1 - n, row: n, mark: .dot, size: Int(theme.density * 10), ink: 1, through: 0, ground: 0)]
                })
            }
            return theme
        }
    }

    static func write(_ themes: [GlyphTheme]) throws -> Data {
        try GlyphFile.write(themes[0], denser: Array(themes.dropFirst()))
    }

    /// A file taken apart: its head as JSON and its blocks, each packed with its unpacked length.
    struct Parts {
        var head: [String: Any]
        var blocks: [(packed: Data, unpacked: Int)]

        init(_ file: Data) {
            let bytes = [UInt8](file)
            func u32(_ at: Int) -> Int {
                Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
            }
            let length = u32(4)
            head = try! JSONSerialization.jsonObject(with: Data(bytes[8..<(8 + length)])) as! [String: Any]
            let count = u32(8 + length)
            var at = 12 + length + count * 8
            blocks = (0..<count).map { i in
                let packed = u32(12 + length + i * 8), unpacked = u32(16 + length + i * 8)
                defer { at += packed }
                return (Data(bytes[at..<(at + packed)]), unpacked)
            }
        }

        var file: Data {
            let json = try! JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
            var file = Data("CZG2".utf8)
            func u32(_ value: Int) { file.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) }) }
            u32(json.count)
            file.append(json)
            u32(blocks.count)
            for block in blocks {
                u32(block.packed.count)
                u32(block.unpacked)
            }
            for block in blocks { file.append(block.packed) }
            return file
        }

        /// The stack's entry named `name` in the head, changed by `change`.
        mutating func entry(_ name: String, _ change: (inout [String: Any]) -> Void) {
            var stack = head["stack"] as! [[String: Any]]
            let i = stack.firstIndex { ($0["layer"] ?? $0["name"]) as? String == name }!
            change(&stack[i])
            head["stack"] = stack
        }
    }

    private func refusal(_ data: Data, density: Double = 1) -> String? {
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(data, density: density) }
        return error?.description
    }

    // MARK: Densities come back

    @Test(arguments: [
        ("80 × 300 at 1 and 1.5", pair()),
        ("100 × 400 at 1 and 2, four tiles", pair(columns: 100, rows: 400, densities: [1, 2])),
        ("thirteen cell layers at 1, 1.5 and 2", thirteen(densities: [1, 1.5, 2])),
        ("one density", pair(densities: [1])),
    ])
    func eachDensityComesBackFromItsFileAsItWasWritten(_ what: String, _ themes: [GlyphTheme]) throws {
        let file = try Self.write(themes)
        #expect(try GlyphFile.densities(of: file) == themes.map(\.density), "\(what)")
        for theme in themes {
            #expect(try GlyphFile.read(file, density: theme.density) == theme, "\(what) at \(theme.density)")
        }
    }

    @Test func aThemeOfOneDensityIsWrittenAsBefore() throws {
        let fixture = try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("one-density.scene.bin"))
        #expect(try GlyphFile.write(Self.pair(densities: [1])[0]) == fixture)
    }

    @Test func whatIsSharedIsInTheFileOnce() throws {
        let themes = Self.pair()
        let file = try Self.write(themes)
        try #require(try GlyphFile.read(file, density: 1.5) == themes[1])
        let alone = try GlyphFile.write(themes[0])
        var lone = themes[1]
        lone.density = 1
        let other = try GlyphFile.write(lone)
        // Alone, the stack's blocks are ground, question, alarm, motes and stars.
        let shared = Parts(alone).blocks[3...4].reduce(0) { $0 + $1.packed.count }
        #expect(file.count + shared <= alone.count + other.count, "\(file.count) + \(shared), \(alone.count) + \(other.count)")
        // Block for block: the pair's blocks are the two files' blocks with the free layer's and the cloud's once.
        func blocks(_ file: Data) -> Int { Parts(file).blocks.reduce(0) { $0 + $1.packed.count } }
        #expect(blocks(file) == blocks(alone) + blocks(other) - shared)
    }

    @Test func aFileIsWrittenFromDensityOneUpward() throws {
        let themes = Self.pair(densities: [1, 1.5, 2])
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.write(themes[1]) }
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.write(themes[0], denser: [themes[2], themes[1]]) }
        #expect(throws: GlyphFileError.self) { _ = try GlyphFile.write(themes[0], denser: [themes[1], themes[1]]) }
    }

    /// The file lists the densities it is given: one run of a theme of two densities writes a file of one, and the
    /// theme read back lists the file's.
    @Test func theFileListsTheDensitiesItIsGiven() throws {
        let themes = Self.pair()
        let back = try GlyphFile.read(GlyphFile.write(themes[0]))
        #expect(back.canvas.densities == [1])
        var expected = themes[0]
        expected.canvas.densities = [1]
        #expect(back == expected)
    }

    // MARK: Refusals

    enum Difference: String, CaseIterable {
        case order, name, frameCount, every, when, fieldNumber, ink, glow, freeMarks, cloudPoints

        /// What the writer's line names.
        var says: String {
            switch self {
            case .order: "order"
            case .name: "name"
            case .frameCount: "frames"
            case .every: "every"
            case .when: "when"
            case .fieldNumber: "sky"
            case .ink: "inks"
            case .glow: "glow"
            case .freeMarks: "marks"
            case .cloudPoints: "points"
            }
        }

        func apply(_ theme: inout GlyphTheme) {
            func layer(_ name: String, _ change: (inout GlyphLayer) -> Void) {
                let i = theme.stack.firstIndex { $0.name == name }!
                guard case .layer(var layer) = theme.stack[i] else { return }
                change(&layer)
                theme.stack[i] = .layer(layer)
            }
            switch self {
            case .order: theme.stack.swapAt(1, 2)
            case .name: layer("alarm") { $0.name = "bell" }
            case .frameCount:
                layer("alarm") {
                    let last = $0.frames.removeLast()
                    $0.cells.removeLast(last.cells * GlyphCell.bytes)
                }
            case .every: layer("alarm") { $0.every = 3 }
            case .when: layer("question") { $0.when = ["asking", "night"] }
            case .fieldNumber:
                guard case .field(let name, .tone(var tone), let when, let follows) = theme.stack[0] else { return }
                tone.length = 41
                theme.stack[0] = .field(name: name, .tone(tone), when: when, follows: follows)
            case .ink: theme.inks.stops[0].colours[1] = RGB(r: 21, g: 30, b: 60)
            case .glow: theme.glow = GlyphGlow(near: .init(reach: 6, gain: 2))
            case .freeMarks: layer("motes") { $0.cells[0] ^= 1 }
            case .cloudPoints: layer("stars") { $0.cells[0] ^= 1 }
            }
        }
    }

    @Test(arguments: Difference.allCases)
    func densitiesThatDifferInWhatMustBeTheSameAreRefused(_ difference: Difference) {
        var themes = Self.pair()
        difference.apply(&themes[1])
        let error = #expect(throws: GlyphFileError.self) { _ = try Self.write(themes) }
        let line = error?.description ?? ""
        #expect(line.contains("1.5") && line.contains(difference.says), "\(line)")
    }

    /// The hostile lists of the plan's Review Focus 1, on a canvas of 100 × 400, where 4.01 gives whole columns and
    /// rows (401 × 1 604) so it is refused for being over 4 alone.
    @Test(arguments: [
        ("empty", [Double]()), ("begins at 1.5", [1.5, 2]), ("falls", [1, 2, 1.5]), ("repeats", [1, 1.5, 1.5]),
        ("five", [1, 1.25, 1.5, 2, 3]), ("over 4", [1, 4.01]), ("not finite", [1, -Double.infinity]),
        ("a part of a column", [1, 1.005]),
    ])
    func aDensityListOutsideItsBoundsIsRefused(_ what: String, _ list: [Double]) throws {
        var parts = Parts(try GlyphFile.write(Self.pair(columns: 100, rows: 400, densities: [1])[0]))
        var canvas = parts.head["canvas"] as! [String: Any]
        canvas["densities"] = list.map { $0.isFinite ? $0 as Any : "@" as Any }
        parts.head["canvas"] = canvas
        var file = parts.file
        if list.contains(where: { !$0.isFinite }) {
            // JSON has no infinity; -1e999 is how a head comes to carry one. It goes into the head alone, and the head's
            // length is counted after it: the blocks are not text, and the length must say the head's new size.
            let json = try JSONSerialization.data(withJSONObject: parts.head, options: [.sortedKeys])
            let head = Data(String(decoding: json, as: UTF8.self).replacingOccurrences(of: "\"@\"", with: "-1e999").utf8)
            file = Data("CZG2".utf8) + Data([0, 8, 16, 24].map { UInt8(truncatingIfNeeded: head.count >> $0) }) + head
                + file[(8 + json.count)...]
        }
        let error = #expect(throws: GlyphFileError.self, "\(what)") { _ = try GlyphFile.densities(of: file) }
        #expect(error?.description.contains("densities") == true, "\(what): \(error?.description ?? "")")
        #expect(refusal(file)?.contains("densities") == true, "\(what)")
    }

    @Test func aDensityThatIsNotANumberIsRefused() {
        #expect(GlyphFile.densityProblem([1, .nan], columns: 100, rows: 400) != nil)
        #expect(GlyphFile.densityProblem([1, 1.5, 2], columns: 100, rows: 400) == nil)
    }

    enum Hostile: String, CaseIterable {
        case denseFrameTooFew, tileCountsOverTheBlock, cellPastItsTile, blockTooFew, denseOnAFreeLayer, densityInTheHead
        case unlistedDensity

        var says: [String] {
            switch self {
            case .denseFrameTooFew: ["alarm", "1.5", "frames"]
            case .tileCountsOverTheBlock: ["ground", "density 2"]
            case .cellPastItsTile: ["ground", "tile 1"]
            case .blockTooFew: ["blocks"]
            case .denseOnAFreeLayer: ["motes", "dense"]
            case .densityInTheHead: ["density", "run"]
            case .unlistedDensity: ["density 2"]
            }
        }
    }

    @Test(arguments: Hostile.allCases)
    func aFileWhoseDensitiesDoNotHoldTogetherIsRefused(_ hostile: Hostile) throws {
        var themes = Self.pair()
        var density = 1.0
        var parts: Parts
        switch hostile {
        case .denseFrameTooFew:
            parts = Parts(try Self.write(themes))
            parts.entry("alarm") { entry in
                guard var dense = entry["dense"] as? [[Any]], !dense.isEmpty, !dense[0].isEmpty else { return }
                dense[0].removeLast()
                entry["dense"] = dense
            }
        case .tileCountsOverTheBlock:
            themes = Self.pair(columns: 100, rows: 400, densities: [1, 2])
            parts = Parts(try Self.write(themes))
            parts.entry("ground") { entry in
                guard var dense = entry["dense"] as? [[[Int]]], !dense.isEmpty, !dense[0].isEmpty, !dense[0][0].isEmpty
                else { return }
                dense[0][0][0] += 1
                entry["dense"] = dense
            }
            density = 2
        case .cellPastItsTile:
            themes = Self.pair(columns: 100, rows: 400, densities: [1, 2])
            guard case .layer(var ground) = themes[1].stack[1] else { return }
            // Four shades, then tile 0's two puts: tile 1's first put is cell 6. Tile 1 is 72 columns wide.
            var cells = ground.cells
            var put = Data()
            GlyphCell.put(column: 100, row: 0, mark: .dot, size: 20, ink: 1, through: 0, ground: 0).append(to: &put)
            cells.replaceSubrange((6 * GlyphCell.bytes)..<(7 * GlyphCell.bytes), with: put)
            ground.cells = cells
            themes[1].stack[1] = .layer(ground)
            parts = Parts(try Self.write(themes))
            density = 2
        case .blockTooFew:
            parts = Parts(try Self.write(themes))
            parts.blocks.removeLast()
        case .denseOnAFreeLayer:
            parts = Parts(try Self.write(themes))
            parts.entry("motes") { $0["dense"] = [[[0, 2]]] }
        case .densityInTheHead:
            parts = Parts(try Self.write(themes))
            parts.head["density"] = 1.5
        case .unlistedDensity:
            parts = Parts(try Self.write(themes))
            density = 2
        }
        let line = refusal(parts.file, density: density) ?? ""
        #expect(hostile.says.allSatisfy(line.contains), "\(line)")
    }

    /// The pair with the loop's first frame in `density` holding `count` puts.
    static func crowded(_ count: Int, in density: Double) -> [GlyphTheme] {
        Self.pair().map { theme in
            guard theme.density == density else { return theme }
            var theme = theme
            theme.stack[3] = cellLayer("alarm", kind: .loop, frames: 3, when: ["urgent"], columns: theme.columns, rows: theme.rows) { k, _, _ in
                (0..<(k == 0 ? count : 1)).map { _ in .put(column: 1, row: 1, mark: .slash, size: 15, ink: 1, through: 0, ground: 0) }
            }
            return theme
        }
    }

    @Test func aDensityOverItsCapIsRefused() throws {
        // The free layer's two marks count toward every density's frame.
        let cap = GlyphCaps.cellsAFrame(at: 1.5)
        let over = try Self.write(Self.crowded(cap + 1 - 2, in: 1.5))
        for density in [1, 1.5] {
            #expect(refusal(over, density: density)?.contains("\(cap)") == true)
        }
        let within = Self.crowded(cap - 2, in: 1.5)
        #expect(try GlyphFile.read(Self.write(within), density: 1.5) == within[1])

        // The 1.5's ground block is said to unpack to so much that the density's blocks come to a byte over its cap.
        var parts = Parts(try Self.write(Self.pair()))
        try #require(parts.blocks.count == 8)
        let decoded = GlyphCaps.decodedBytes(at: 1.5)
        // Blocks: ground at 1 and 1.5, question at 1 and 1.5, alarm at 1 and 1.5, motes, stars.
        let others = [3, 5, 6, 7].reduce(0) { $0 + parts.blocks[$1].unpacked }
        parts.blocks[1].unpacked = decoded + 1 - others
        #expect(refusal(parts.file, density: 1.5)?.contains("\(decoded)") == true)
    }

    @Test func aDenserDensityHasRoomInProportion() throws {
        let count = GlyphCaps.cellsAFrame(at: 1) + 1 - 2
        #expect(refusal(try Self.write(Self.crowded(count, in: 1)))?.contains("\(GlyphCaps.cellsAFrame(at: 1))") == true)
        let denser = Self.crowded(count, in: 1.5)
        #expect(try GlyphFile.read(Self.write(denser), density: 1.5) == denser[1])
    }

    /// A bug the branch's review found: a bake judged a run's head against one density's cap while the reader allows
    /// the file's head the cap of every density it lists, so a dense run (two counts a tile) could be refused for a
    /// file the reader would take.
    @Test func aRunsHeadHasTheRoomItsFileHas() throws {
        let theme = Self.pair()[0]
        let bytes = [UInt8](try GlyphFile.write(theme))
        let length = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        var head = try #require(try JSONSerialization.jsonObject(with: Data(bytes[8..<(8 + length)])) as? [String: Any])
        var canvas = try #require(head["canvas"] as? [String: Any])
        canvas["densities"] = [1, 1.5]
        head["canvas"] = canvas
        let json = try JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
        func padded(to count: Int) -> Data { json + Data(repeating: 0x20, count: count - json.count) }
        let cells = theme.layers.map(\.cells)
        let room = GlyphCaps.headBytes(for: [1, 1.5])
        #expect(try GlyphFile.theme(head: padded(to: GlyphCaps.headBytes + 1), cells: cells) == theme)
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.theme(head: padded(to: room + 1), cells: cells) }
        #expect(error?.description.contains("\(room)") == true)
    }

    @Test func readingOneDensityDoesNotUnpackAnother() throws {
        let themes = Self.pair()
        var parts = Parts(try Self.write(themes))
        try #require(parts.blocks.count == 8)
        // The 1.5's blocks: ground's, question's and alarm's second.
        for i in [1, 3, 5] {
            parts.blocks[i].packed = Data((0..<parts.blocks[i].packed.count).map { UInt8(truncatingIfNeeded: $0 &* 151 &+ 7) })
        }
        #expect(try GlyphFile.read(parts.file, density: 1) == themes[0])
        #expect(refusal(parts.file, density: 1.5) != nil)
    }

    // MARK: Tiles

    @Test(arguments: [(128, 512, 1, 1), (129, 512, 2, 1), (192, 600, 2, 2), (512, 2048, 4, 4)])
    func aTileKnowsItsPartOfTheCanvas(_ columns: Int, _ rows: Int, _ across: Int, _ down: Int) {
        #expect(GlyphTiles.across(columns) == across && GlyphTiles.down(rows) == down)
        var area = 0
        var seen: [(column: Int, row: Int, columns: Int, rows: Int)] = []
        for t in 0..<(across * down) {
            let origin = GlyphTiles.origin(t, across: across), size = GlyphTiles.size(t, columns: columns, rows: rows)
            #expect(size.columns >= 1 && size.columns <= GlyphTiles.columns && size.rows >= 1 && size.rows <= GlyphTiles.rows)
            #expect(origin.column + size.columns <= columns && origin.row + size.rows <= rows)
            // Row-major: tile t lies right of tile t - 1 in its row, or starts the next row at the left edge.
            if let last = seen.last {
                let right = origin.row == last.row && origin.column == last.column + last.columns
                let below = origin.column == 0 && origin.row == last.row + last.rows
                #expect(right || below, "tile \(t) at \(origin)")
            } else {
                #expect(origin.column == 0 && origin.row == 0)
            }
            seen.append((origin.column, origin.row, size.columns, size.rows))
            area += size.columns * size.rows
        }
        #expect(area == columns * rows)
        if columns == 192 {
            #expect(seen.map { [$0.column, $0.row, $0.columns, $0.rows] } == [
                [0, 0, 128, 512], [128, 0, 64, 512], [0, 512, 128, 88], [128, 512, 64, 88],
            ])
        }
    }
}
