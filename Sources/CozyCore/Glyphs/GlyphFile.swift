import Compression
import Foundation

/// A refusal of a glyph file, one line naming what and where.
public struct GlyphFileError: Error, Equatable, CustomStringConvertible {
    public var description: String

    public init(_ description: String) { self.description = description }
}

/// Format 2: `"CZG2"`, a `u32` head length, the head as UTF-8 JSON, a `u32` block count, a table of `(u32 packed
/// length, u32 unpacked length)` a block, then the blocks, zlib (raw deflate, as `COMPRESSION_ZLIB` makes it). All
/// integers little-endian.
///
/// The blocks go in stack order (R3): a free layer and a cloud have one, the same in every density, and a cell layer
/// one a density, in the densities' order. The head's `canvas.densities` lists them (left out for `[1]`); a cell
/// layer's `frames` are density 1's, and its `dense` holds one table a further density, each frame an array of its
/// tiles' counts `[shades₀, puts₀, shades₁, puts₁, …]` (R1, `GlyphTiles`). A file of one density is byte for byte
/// what it was before densities. A theme with characters has the head's `chars`, its set as one string, and their
/// images (`GlyphChars`) as the last block, after every layer's, once for all densities; a file without `chars` has no
/// such block, and is byte for byte what it was before characters.
///
/// A toned theme (R2) has the canvas's `tone` and the head's `surfaces`, each surface written without the keys it
/// leaves at their defaults; a tone layer has `tone` (`step`, and `lift` for a lift) and one block a density of
/// `GlyphToneCell` records, as a cell layer's, its frames without tiles; a cloud in tone has `tone` and perhaps `front`.
/// A file without them is byte for byte what it was before tone.
///
/// A canvas is the strip's or the screen's (`GlyphForm`). A screen canvas has the canvas's `"form": "screen"` and its
/// `focus` `[x, y]`, and no `anchor`; it may be up to 768 columns wide, so in density 1 too it may be several tiles, and
/// its caps that count cells grow with its area (`GlyphCaps.area(of:)`). A strip canvas has neither key, and its file
/// is byte for byte what it was before forms.
///
/// `write` does not judge the theme; `read` does, and refuses whatever it cannot trust before it is used.
public enum GlyphFile {
    public static let magic: [UInt8] = Array("CZG2".utf8)
    public static let format = 2

    /// Whether the data begins as a glyph file does: a theme's one form (`CZG2`) or its forms (`CZGF`, `GlyphForms`).
    public static func isGlyphFile(_ data: Data) -> Bool {
        data.prefix(4).elementsEqual(magic) || data.prefix(4).elementsEqual(formsMagic)
    }

    // MARK: Reading

    /// Whether two densities are the same one: a file's list read back may differ from a caller's in the last bit.
    public static func same(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 }

    /// A density as a line names it: 1.5, or 2 for a whole one.
    public static func word(_ density: Double) -> String {
        density.isFinite && density == density.rounded() && abs(density) < 1e9 ? "\(Int(density))" : "\(density)"
    }

    /// What is wrong with a canvas's densities, or nil: at most `GlyphCaps.densities`, the first 1, rising, none over
    /// `GlyphCaps.densest`, each giving a canvas of `columns` × `rows` a whole number of columns and rows (each within
    /// 10⁻⁶ of one).
    static func densityProblem(_ list: [Double], columns: Int, rows: Int) -> String? {
        guard !list.isEmpty else { return "canvas: densities is empty; the first density is 1" }
        guard list.count <= GlyphCaps.densities else {
            return "canvas: \(list.count) densities, over the \(GlyphCaps.densities) a theme may have"
        }
        for (i, d) in list.enumerated() {
            guard d.isFinite else { return "canvas: densities[\(i)] is not finite" }
            if i == 0 {
                guard d == 1 else { return "canvas: densities begin at \(d); the first density is 1" }
                continue
            }
            guard d > list[i - 1] else { return "canvas: densities[\(i)] \(d) does not rise from \(list[i - 1])" }
            guard d <= GlyphCaps.densest else {
                return "canvas: densities[\(i)] \(d) is over the densest, \(word(GlyphCaps.densest))"
            }
            let c = Double(columns) * d, r = Double(rows) * d
            guard abs(c - c.rounded()) <= 1e-6, abs(r - r.rounded()) <= 1e-6 else {
                return "canvas: densities[\(i)] \(d) gives \(c) columns and \(r) rows, not a whole number of each"
            }
        }
        return nil
    }

    /// The head's bytes: what follows the magic and the head's length, held to the largest head any canvas may have
    /// (four densities on the largest screen canvas); the head's own densities and canvas hold it to less once they
    /// are read.
    private static func headSlice(_ data: Data) throws -> Data {
        guard data.prefix(4).elementsEqual(magic) else {
            throw GlyphFileError(data.prefix(4).elementsEqual(formsMagic)
                ? "the file holds a theme's forms, and each is read from its own part"
                : "not a glyph theme: it does not begin with CZG2")
        }
        let start = data.startIndex
        guard data.count >= 8 else { throw GlyphFileError("the file ends inside the head's length") }
        let length = (4..<8).reduce(0) { $0 | Int(data[start + $1]) << (8 * ($1 - 4)) }
        let most = GlyphCaps.largestHeadBytes
        guard length <= most else {
            throw GlyphFileError("the head is \(length) bytes, over the \(most) of the largest head a theme may have")
        }
        guard 8 + length <= data.count else { throw GlyphFileError("the head reaches past the end of the file") }
        return Data(data[(start + 8)..<(start + 8 + length)])
    }

    /// A head's densities and its canvas's area factor, judged: read from its canvas alone, after its format.
    private static func densities(head headBytes: Data) throws -> (densities: [Double], area: Double) {
        let head = try json(headBytes)
        let canvas = try GlyphHead(head["canvas"], at: "head: canvas", keys: [], open: true)
        let columns = try canvas.int("columns"), rows = try canvas.int("rows")
        let form = canvas.has("form") ? try canvas.choice("form", GlyphForm.self) : .strip
        try checkCanvas(columns: columns, rows: rows, form: form)
        let list = canvas.has("densities") ? try canvas.doubles("densities") : [1]
        if let problem = densityProblem(list, columns: columns, rows: rows) { throw GlyphFileError(problem) }
        return (list, GlyphCaps.area(of: GlyphCanvas(columns: columns, rows: rows, anchor: .bottom, form: form)))
    }

    /// The form a file's canvas says it is, from its head alone.
    static func canvasForm(of data: Data) throws -> GlyphForm {
        let canvas = try GlyphHead(json(headSlice(data))["canvas"], at: "head: canvas", keys: [], open: true)
        return canvas.has("form") ? try canvas.choice("form", GlyphForm.self) : .strip
    }

    /// A head's densities and its canvas's area factor, and the head held to the cap they give it: a file's and a
    /// run's alike, so a bake never refuses a run whose file the reader would take (a denser run's frames carry two
    /// counts a tile).
    private static func judgedDensities(head headBytes: Data) throws -> (densities: [Double], area: Double) {
        let most = GlyphCaps.largestHeadBytes
        guard headBytes.count <= most else {
            throw GlyphFileError("the head is \(headBytes.count) bytes, over the \(most) of the largest head a theme may have")
        }
        let (densities, area) = try densities(head: headBytes)
        let cap = GlyphCaps.headBytes(for: densities, area: area)
        guard headBytes.count <= cap else {
            throw GlyphFileError(densities.count == 1 && area == 1
                ? "the head is \(headBytes.count) bytes, over 1 MiB"
                : "the head is \(headBytes.count) bytes, over the \(cap) of a head of \(densities.count) "
                    + "densit\(densities.count == 1 ? "y" : "ies")\(onArea(area))")
        }
        return (densities, area)
    }

    /// How a refusal names a canvas's area: nothing for a factor of 1.
    static func onArea(_ area: Double) -> String { area == 1 ? "" : " on a screen canvas of area \(word(area))" }

    /// The densities a file holds, from its head alone, judged as `read` judges them.
    public static func densities(of data: Data) throws -> [Double] { try densities(head: headSlice(data)).densities }

    /// The cap on a file of the densities its head lists on its canvas, from its first bytes: `8 +
    /// GlyphCaps.largestHeadBytes` hold the head of any file the reader takes.
    public static func fileLimit(ofHead prefix: Data) throws -> Int {
        let (densities, area) = try densities(head: headSlice(prefix))
        return GlyphCaps.fileBytes(for: densities, area: area)
    }

    /// The theme in `data` at `density`, one of the densities the file lists, or a `GlyphFileError`. Only that
    /// density's blocks and the shared ones are unpacked and their cells judged; the head, every density's frame
    /// tables and the caps they tell are judged at every read (R2). `knows` says whether a word of a `when` (without
    /// its "!"), an `on` or a `count` is one the engine has.
    public static func read(_ data: Data, density: Double = 1, knows: (String) -> Bool = GlyphConditions.knows) throws
        -> GlyphTheme
    {
        let headBytes = try headSlice(data)
        let (densities, area) = try judgedDensities(head: headBytes)
        let fileCap = GlyphCaps.fileBytes(for: densities, area: area)
        guard data.count <= fileCap else {
            throw GlyphFileError(densities.count == 1 && area == 1
                ? "the file is \(data.count) bytes, over 6 MiB"
                : "the file is \(data.count) bytes, over the \(fileCap) of a file of "
                    + "densities \(densities.map(word).joined(separator: ", "))\(onArea(area))")
        }
        guard let k = densities.firstIndex(where: { same($0, density) }) else {
            throw GlyphFileError(
                "the file holds densities \(densities.map(word).joined(separator: ", ")), not density \(word(density))")
        }
        let bytes = [UInt8](data)
        var at = 8 + headBytes.count
        func u32(_ what: String) throws -> Int {
            guard at + 4 <= bytes.count else { throw GlyphFileError("the file ends inside \(what)") }
            defer { at += 4 }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
        }

        // The head is read before the block table, so that the blocks' cap can give each group's members theirs (R16).
        let shape = try GlyphShape(json(headBytes), run: false)
        let blockCount = try u32("the block count")
        let mostBlocks = GlyphCaps.blocks(for: densities, members: GlyphCaps.members(of: shape.theme))
        guard blockCount <= mostBlocks else {
            throw GlyphFileError(densities.count == 1
                ? "the file has \(blockCount) blocks, over the \(mostBlocks) a stack and its characters may hold"
                : "the file has \(blockCount) blocks, over the \(mostBlocks) a stack of \(densities.count) densities and its "
                    + "characters may hold")
        }
        guard at + blockCount * 8 <= bytes.count else { throw GlyphFileError("the block table reaches past the end") }
        var table: [(packed: Int, unpacked: Int)] = []
        for _ in 0..<blockCount {
            table.append((try u32("the block table"), try u32("the block table")))
        }
        var starts: [Int] = []
        for (i, entry) in table.enumerated() {
            guard at + entry.packed <= bytes.count else {
                throw GlyphFileError("block \(i) reaches past the end of the file")
            }
            starts.append(at)
            at += entry.packed
        }
        guard at == bytes.count else { throw GlyphFileError("\(bytes.count - at) bytes follow the last block") }

        if let chars = shape.theme.chars, blockCount == shape.blocks - 1 {
            throw GlyphFileError(
                "head: chars names \(chars.count) characters, and the file has no block for their images after the layers'")
        }
        if shape.theme.chars == nil, blockCount == shape.blocks + 1 {
            throw GlyphFileError(
                "the file has a block after the layers' and its head has no chars; a block of characters' images needs them")
        }
        guard shape.blocks == blockCount else {
            throw GlyphFileError(densities.count == 1
                ? "the head has \(shape.layers.count) layers and the file \(blockCount) blocks"
                : "the head's \(shape.layers.count) layers in \(densities.count) densities need \(shape.blocks) blocks, "
                    + "the file has \(blockCount)")
        }
        let form = shape.theme.canvas.form
        // Every density's caps that its frame tables and the block table tell, before any block is unpacked.
        // The characters' images count with every density's decoded bytes.
        let charsBytes = shape.charsBlock.map { table[$0].unpacked } ?? 0
        for (j, d) in densities.enumerated() {
            let unpacked = shape.layers.reduce(charsBytes) { $0 + table[$1.block(j)].unpacked }
            let cap = GlyphCaps.decodedBytes(at: d, area: area)
            guard unpacked <= cap else {
                throw GlyphFileError(j == 0 && area == 1
                    ? "the blocks unpack to \(unpacked) bytes, over 16 MiB"
                    : "density \(word(d))'s blocks and the shared ones unpack to \(unpacked) bytes, over the "
                        + "\(cap) of its cap on decoded bytes\(onArea(area))")
            }
        }
        for (j, d) in densities.enumerated() {
            for place in shape.layers {
                guard case .layer(let layer) = shape.theme.stack[place.entry] else { continue }
                let want = place.cells(j) * layer.recordBytes(for: form), got = table[place.block(j)].unpacked
                guard got == want else {
                    throw GlyphFileError(place.shared || j == 0
                        ? "layer \(layer.name): its block unpacks to \(got) bytes, its frames hold \(want)"
                        : "layer \(layer.name): its block for density \(word(d)) unpacks to \(got) bytes, its frames "
                            + "there hold \(want)")
                }
            }
            let drawn = shape.cellsAFrame(j)
            guard drawn <= GlyphCaps.cellsAFrame(at: d, area: area) else { throw cellsAFrameError(drawn, at: d, area: area) }
            let toned = shape.toneCellsAFrame(j)
            guard toned <= GlyphCaps.toneCellsAFrame(at: d, area: area) else {
                throw toneCellsAFrameError(toned, at: d, area: area)
            }
        }

        if let n = shape.charsBlock, let chars = shape.theme.chars,
           let problem = GlyphChars.imagesProblem(table[n].unpacked, count: chars.count, cell: shape.theme.canvas.cell) {
            throw GlyphFileError(problem)
        }

        var theme = shape.theme(at: k)
        for place in shape.layers {
            guard case .layer(var layer) = theme.stack[place.entry] else { continue }
            let n = place.block(k)
            layer.cells = try unpack(
                bytes, from: starts[n], packed: table[n].packed, to: place.cells(k) * layer.recordBytes(for: form),
                what: "layer \(layer.name)")
            theme.stack[place.entry] = .layer(layer)
        }
        if let n = shape.charsBlock {
            theme.chars?.images = try unpack(
                bytes, from: starts[n], packed: table[n].packed, to: table[n].unpacked, what: "chars")
        }
        try judge(theme, knows: knows)
        return theme
    }

    /// The theme a run's head and its layers' cells describe, unpacked, one `Data` a layer in stack order, judged as
    /// `read` judges a file: what a bake has before it writes one. A run's head alone may carry `density`, the one its
    /// cells are in (1 without it), and its layers' frames are that density's. A head with `chars` takes its
    /// characters' images from `chars`, and only such a head takes them.
    public static func theme(
        head headBytes: Data, cells: [Data], chars: Data? = nil, knows: (String) -> Bool = GlyphConditions.knows
    ) throws -> GlyphTheme {
        let area = try judgedDensities(head: headBytes).area
        let shape = try GlyphShape(json(headBytes), run: true)
        let density = shape.theme.density
        if let set = shape.theme.chars, chars == nil {
            throw GlyphFileError("head: chars names \(set.count) characters, and no block of their images is given")
        }
        if shape.theme.chars == nil, chars != nil {
            throw GlyphFileError("a block of characters' images is given and the head has no chars")
        }
        let unpacked = cells.reduce(chars?.count ?? 0) { $0 + $1.count }
        let cap = GlyphCaps.decodedBytes(at: density, area: area)
        guard unpacked <= cap else {
            throw GlyphFileError(density == 1 && area == 1
                ? "the layers' cells come to \(unpacked) bytes, over 16 MiB"
                : "the layers' cells come to \(unpacked) bytes, over the \(cap) of "
                    + "density \(word(density))'s cap on decoded bytes\(onArea(area))")
        }
        guard shape.layers.count == cells.count else {
            throw GlyphFileError("the head has \(shape.layers.count) layers and \(cells.count) blocks of cells are given")
        }
        var theme = shape.theme(at: 0)
        for (n, place) in shape.layers.enumerated() {
            guard case .layer(var layer) = theme.stack[place.entry] else { continue }
            let want = place.cells(0) * layer.recordBytes(for: shape.theme.canvas.form)
            guard cells[n].count == want else {
                throw GlyphFileError("layer \(layer.name): its cells are \(cells[n].count) bytes, its frames hold \(want)")
            }
            layer.cells = cells[n]
            theme.stack[place.entry] = .layer(layer)
        }
        if let chars { theme.chars?.images = chars }
        try judge(theme, knows: knows)
        return theme
    }

    /// The head's JSON as an object, its format first: a newer one may have keys this reader does not know.
    private static func json(_ headBytes: Data) throws -> [String: Any] {
        guard let tree = try? JSONSerialization.jsonObject(with: headBytes), let head = tree as? [String: Any] else {
            throw GlyphFileError("the head is not a JSON object")
        }
        let format = try GlyphHead(head, at: "head", keys: [], open: true).int("format")
        guard format <= Self.format else { throw GlyphFileError("needs a newer cozydev (format \(format))") }
        guard format == Self.format else { throw GlyphFileError("head: format \(format) is not a glyph format (2)") }
        return head
    }

    /// A canvas within its form's cap, in density 1's cells.
    static func checkCanvas(columns: Int, rows: Int, form: GlyphForm = .strip) throws {
        let most = GlyphCaps.canvas(for: form)
        guard (1...most.columns).contains(columns), (1...most.rows).contains(rows) else {
            throw GlyphFileError(
                "canvas: \(columns) × \(rows) cells, \(form == .strip ? "it" : "a screen canvas") must be 1 to "
                    + "\(most.columns) × 1 to \(most.rows)")
        }
    }

    static func cellsAFrameError(_ drawn: Int, at density: Double, area: Double = 1) -> GlyphFileError {
        GlyphFileError(
            "stack: loops, clips and free layers draw \(drawn) cells a frame\(density == 1 ? "" : " in density \(word(density))"), "
                + "over the \(GlyphCaps.cellsAFrame(at: density, area: area)) of the cap on cells a frame\(onArea(area))")
    }

    static func toneCellsAFrameError(_ drawn: Int, at density: Double, area: Double = 1) -> GlyphFileError {
        GlyphFileError(
            "stack: loops and clips in tone draw \(drawn) tone cells a frame"
                + "\(density == 1 ? "" : " in density \(word(density))"), over the "
                + "\(GlyphCaps.toneCellsAFrame(at: density, area: area)) of the cap on tone cells a frame\(onArea(area))")
    }

    /// Exactly `count` bytes from the block, or a refusal: one more byte of room shows a block that holds more.
    private static func unpack(_ bytes: [UInt8], from start: Int, packed: Int, to count: Int, what: String) throws
        -> Data
    {
        if count == 0 {
            guard packed == 0 else { throw GlyphFileError("\(what): an empty block of \(packed) packed bytes") }
            return Data()
        }
        var out = [UInt8](repeating: 0, count: count + 1)
        let made = bytes.withUnsafeBufferPointer { source in
            out.withUnsafeMutableBufferPointer { target in
                compression_decode_buffer(
                    target.baseAddress!, target.count, source.baseAddress! + start, packed, nil, COMPRESSION_ZLIB)
            }
        }
        guard made == count else {
            throw GlyphFileError(
                "\(what): its block unpacks to \(made > count ? "more than \(count)" : "\(made)") bytes, "
                    + "the table says \(count)")
        }
        return Data(out[0..<count])
    }

    /// The theme's own events, each named once, by a name no word of the engine's has, with a slot of
    /// `GlyphCaps.eventEvery`; and its sky's share, `GlyphCaps.sky`. Their names.
    private static func judgeEvents(_ theme: GlyphTheme) throws -> Set<String> {
        try within(theme.sky, GlyphCaps.sky, "sky")
        var names = Set<String>()
        for event in theme.events {
            let at = "events: \(event.name)"
            try checkName(event.name, at: "events: a name")
            guard !GlyphConditions.knows(event.name) else {
                throw GlyphFileError("\(at) is already a word of the engine's")
            }
            guard names.insert(event.name).inserted else { throw GlyphFileError("\(at) is named twice") }
            try within(event.every, GlyphCaps.eventEvery, "\(at): every")
        }
        return names
    }

    /// A screen canvas's focus, within its canvas; a strip canvas has none. A screen form holds all a strip's may:
    /// tone, free marks and clouds too, each held to its canvas and to caps that grow with its area (R11, R12).
    private static func judgeForm(_ theme: GlyphTheme) throws {
        let canvas = theme.canvas
        guard canvas.form == .screen else {
            if canvas.focus != nil {
                throw GlyphFileError("canvas: focus, and only a screen canvas has a focus; a strip canvas keeps to its anchor")
            }
            return
        }
        guard let focus = canvas.focus else {
            throw GlyphFileError("canvas: focus is missing; a screen canvas says where its eye rests")
        }
        guard (0...1).contains(focus.x), (0...1).contains(focus.y) else {
            throw GlyphFileError(
                "canvas: focus [\(focus.x), \(focus.y)] lies outside the canvas; each is a share of it, 0 to 1")
        }
    }

    /// Everything the head says that the bytes alone do not: caps, names, cells, inks, fields and signals.
    private static func judge(_ theme: GlyphTheme, knows: (String) -> Bool) throws {
        let canvas = theme.canvas
        try checkCanvas(columns: canvas.columns, rows: canvas.rows, form: canvas.form)
        try judgeForm(theme)
        let area = GlyphCaps.area(of: canvas)
        if let problem = densityProblem(canvas.densities, columns: canvas.columns, rows: canvas.rows) {
            throw GlyphFileError(problem)
        }
        guard canvas.densities.contains(where: { same($0, theme.density) }) else {
            throw GlyphFileError("density \(word(theme.density)) is not one of the canvas's densities")
        }
        // The canvas of the theme's density, and its tiles.
        let columns = theme.columns, rows = theme.rows
        let across = GlyphTiles.across(columns), tileCount = GlyphTiles.count(columns: columns, rows: rows)
        let cell = canvas.cell
        guard GlyphCaps.cellSide.contains(cell.width), GlyphCaps.cellSide.contains(cell.height) else {
            throw GlyphFileError(
                "canvas: a cell of \(cell.width) × \(cell.height) pt, each side must be \(GlyphCaps.cellSide.lowerBound) "
                    + "to \(GlyphCaps.cellSide.upperBound) pt")
        }
        if let tone = canvas.tone {
            guard GlyphCaps.tones.contains(tone) else {
                throw GlyphFileError("canvas: tone \(tone), it must be 1, 2 or 4 tone cells a cell's side")
            }
            guard cell.width % tone == 0, cell.height % tone == 0 else {
                throw GlyphFileError(
                    "canvas: a tone of \(tone) does not divide its cell of \(cell.width) × \(cell.height) pt; a tone "
                        + "cell's sides are whole points")
            }
        }
        try checkName(theme.name, at: "head: name")
        if let chars = theme.chars {
            if let problem = GlyphChars.problem(chars.set) { throw GlyphFileError(problem) }
            if let problem = GlyphChars.imagesProblem(chars.images.count, count: chars.count, cell: cell) {
                throw GlyphFileError(problem)
            }
        }
        // Whether a mark that is a character names one the theme has: `size` is which.
        func character(_ mark: GlyphMark, _ size: Int, _ at: String) throws {
            guard mark == .char else { return }
            guard let chars = theme.chars else {
                throw GlyphFileError("\(at) is a character, and the theme has no chars")
            }
            guard size < chars.count else {
                throw GlyphFileError("\(at) names character \(size), the theme has \(chars.count)")
            }
        }
        let stops = theme.inks.stops
        guard !stops.isEmpty, stops.count <= GlyphCaps.inkStops else {
            throw GlyphFileError("inks: \(stops.count) stops, it must be 1 to \(GlyphCaps.inkStops)")
        }
        let inks = theme.inks.count
        guard inks <= GlyphCaps.inks else { throw GlyphFileError("inks: \(inks) a stop, over \(GlyphCaps.inks)") }
        for (i, stop) in stops.enumerated() where stop.colours.count != inks {
            throw GlyphFileError("inks: stop \(i) has \(stop.colours.count) colours, stop 0 has \(inks)")
        }
        // The rim and the inks keep format 1's rules for stops by the sun, the inks once for each side: the stops that
        // hold for the rising sun (both and rising) go up by elevation, and so do those for the setting sun.
        guard !theme.rim.isEmpty else { throw GlyphFileError("rim: the rim needs at least one stop") }
        if let first = SceneDocRules.elevationProblems(theme.rim.map(\.elevation)).first {
            throw GlyphFileError("rim[\(first.index)].elevation: \(first.problem)")
        }
        for (k, stop) in theme.rim.enumerated() {
            if let problem = SceneDocRules.alphaProblem(stop.alpha) { throw GlyphFileError("rim[\(k)].alpha: \(problem)") }
        }
        for side in [GlyphInks.Side.rising, .setting] {
            let held = stops.indices.filter { stops[$0].side == .both || stops[$0].side == side }
            guard !held.isEmpty else {
                throw GlyphFileError("inks: no stop holds for the \(side.rawValue) sun; a stop is both, rising or setting")
            }
            if let first = SceneDocRules.elevationProblems(held.map { stops[$0].elevation }).first {
                throw GlyphFileError(
                    "inks.stops[\(held[first.index])].elevation, for the \(side.rawValue) sun: \(first.problem)")
            }
        }
        let places = theme.places
        guard places.count <= GlyphCaps.stack else {
            throw GlyphFileError("stack: \(places.count) places, over \(GlyphCaps.stack)")
        }
        try judgeGroups(theme, places: places)
        if let glow = theme.glow {
            guard glow.near != nil || glow.wide != nil else {
                throw GlyphFileError("glow: it has neither a near reach nor a wide one")
            }
            for reach in [GlyphReach.near, .wide] {
                guard let spread = glow.spread(reach) else { continue }
                try within(spread.reach, GlyphCaps.reach(reach), "glow: the \(reach.rawValue) reach")
                try within(spread.gain, GlyphCaps.glowGain, "glow: the \(reach.rawValue) gain")
            }
            try within(glow.haze, GlyphCaps.haze, "glow: haze")
        }
        // Whether the theme's glow has a reach an emitter names.
        func glows(_ reach: GlyphReach, _ at: String) throws {
            guard theme.glow?.spread(reach) != nil else {
                throw GlyphFileError("\(at) feeds the glow's \(reach.rawValue) reach, which the theme's glow does not have")
            }
        }

        func ink(_ value: Int, _ at: String) throws {
            guard (0..<inks).contains(value) else { throw GlyphFileError("\(at): ink \(value), the inks are 0 to \(inks - 1)") }
        }
        try judgeSurfaces(theme, ink: ink, glows: glows)

        var names = Set<String>()
        for entry in theme.stack {
            try checkName(entry.name, at: "stack: an entry's name")
            guard names.insert(entry.name).inserted else {
                throw GlyphFileError("stack: the name \(entry.name) is used twice")
            }
        }
        let clips = Set(theme.layers.filter { $0.kind == .clip }.map(\.name))
        try judgeMaterials(theme, ink: ink)
        func signal(_ word: String, _ at: String) throws {
            guard knows(word) else { throw GlyphFileError("\(at): the engine does not know \"\(word)\"") }
        }
        let events = try judgeEvents(theme)
        // A layer's `on` names an event the engine gives or one of the theme's own.
        func event(_ word: String, _ at: String) throws {
            guard GlyphEvent(rawValue: word) != nil || events.contains(word) else {
                throw GlyphFileError(
                    "\(at): on \"\(word)\" is no event: neither one the engine gives nor one of the theme's events")
            }
        }

        // What each entry draws a frame, by stack index; a group's largest member counts for it (R16).
        var drawn: [Drawn] = []
        var grains = 0
        for entry in theme.stack {
            let at = "\(entry.name)"
            var here = Drawn()
            defer { drawn.append(here) }
            for atom in entry.when { try signal(atom.hasPrefix("!") ? String(atom.dropFirst()) : atom, "\(at): when") }
            switch entry {
            case .layer(let layer):
                guard (1...4).contains(layer.every) else {
                    throw GlyphFileError("\(at): every \(layer.every), it must be 1 to 4")
                }
                if layer.finishes, layer.kind != .clip || layer.on == nil {
                    throw GlyphFileError("\(at): finishes, and only a clip on an event is played to its end")
                }
                try judgeFollows(layer, at: at, theme: theme, events: events)
                let ticks = layer.frames.count * layer.every
                let loopTicks = GlyphCaps.loopTicks(for: canvas.form)
                if layer.kind == .loop, ticks > loopTicks {
                    throw GlyphFileError(
                        "\(at): a loop of \(ticks) ticks, over \(loopTicks / GlyphCaps.ticksASecond) s"
                            + "\(canvas.form == .strip ? "" : " in a screen form")")
                }
                let clipTicks = GlyphCaps.clipTicks(tone: layer.tone != nil && layer.cloud == nil)
                if layer.kind == .clip, ticks > clipTicks {
                    throw GlyphFileError(
                        "\(at): a \(layer.tone == nil ? "clip" : "clip in tone") of \(ticks) ticks, over "
                            + "\(clipTicks / GlyphCaps.ticksASecond) s")
                }
                if let cloud = layer.cloud {
                    let held = try judgeCloud(
                        layer, cloud, at: at, theme: theme, canvas: canvas, chars: theme.chars,
                        materials: theme.materials.count, surfaces: theme.surfaces.count, ink: ink, glows: glows)
                    // Gathered points, in characters or in tone, count together (R15, F2).
                    if cloud.chars || cloud.tone { here.gathered += held.points } else { here.cloudPoints += held.points }
                    here.cloudCover += held.cover
                    continue
                }
                for (word, target) in [("enter", layer.enter), ("exit", layer.exit)] {
                    if let target, !clips.contains(target) {
                        throw GlyphFileError("\(at): \(word) names \(target), which is not a clip of the stack")
                    }
                }
                if let tone = layer.tone {
                    here.toneCells += try judgeTone(layer, tone, at: at, theme: theme)
                    if let on = layer.on { try event(on, at) }
                    if let count = layer.count { try signal(count, "\(at): count") }
                    continue
                }
                if let emit = layer.emit {
                    try within(emit.strength, GlyphCaps.emitStrength, "\(at): emit strength")
                    try glows(emit.reach, "\(at): emit")
                }
                if let on = layer.on { try event(on, at) }
                if let count = layer.count { try signal(count, "\(at): count") }
                if layer.free || layer.kind == .loop || layer.kind == .clip {
                    here.cells += layer.frames.map(\.cells).max() ?? 0
                }
                if layer.free {
                    here.freeArea += try judgeFree(layer, at: at, canvas: canvas, ink: ink)
                    continue
                }
                for (f, frame) in layer.frames.enumerated() {
                    // The frame's runs tile by tile: every tile's shades, then every tile's puts (R1).
                    let tiles = frame.tiles.isEmpty ? [GlyphFrame.Tile(shades: frame.shades, puts: frame.puts)] : frame.tiles
                    guard tiles.count == tileCount else {
                        throw GlyphFileError("\(at): frame \(f) has \(tiles.count) tiles, the canvas of its density \(tileCount)")
                    }
                    guard tiles.reduce(0, { $0 + $1.shades }) == frame.shades, tiles.reduce(0, { $0 + $1.puts }) == frame.puts else {
                        throw GlyphFileError("\(at): frame \(f)'s tiles do not sum to its shades and puts")
                    }
                    var runs: [(tile: Int, shade: Bool, count: Int)] = []
                    for (t, tile) in tiles.enumerated() { runs.append((t, true, tile.shades)) }
                    for (t, tile) in tiles.enumerated() { runs.append((t, false, tile.puts)) }
                    var i = frame.first
                    for run in runs {
                        let size = GlyphTiles.size(run.tile, columns: columns, rows: rows)
                        let origin = GlyphTiles.origin(run.tile, across: across)
                        for _ in 0..<run.count {
                            defer { i += 1 }
                            let cell = GlyphCell.at(i, in: layer.cells)
                            let place = "\(at): frame \(f), cell \(i - frame.first)"
                            let shade = run.shade
                            guard cell.isShade == shade else {
                                throw GlyphFileError("\(place) is a \(cell.isShade ? "shade" : "put") where a \(shade ? "shade" : "put") belongs")
                            }
                            guard !cell.hasSpareBits else { throw GlyphFileError("\(place) has spare bits set") }
                            guard cell.column < size.columns, cell.row < size.rows else {
                                throw GlyphFileError(tileCount == 1
                                    ? "\(place) at column \(cell.column), row \(cell.row) lies outside the canvas of \(columns) × \(rows)"
                                    : "\(place) at column \(cell.column), row \(cell.row) lies outside tile \(run.tile) of "
                                        + "\(size.columns) × \(size.rows) at column \(origin.column), row \(origin.row)")
                            }
                            if cell.isLight {
                                guard cell.lays || cell.feeds != nil else {
                                    throw GlyphFileError("\(place) is a light that neither lays nor feeds, and so does nothing")
                                }
                                if let reach = cell.feeds { try glows(reach, "\(place), a light,") }
                                try ink(cell.lightInk, place)
                            }
                            if !shade {
                                guard GlyphMark(rawValue: cell.markNumber) != nil else {
                                    throw GlyphFileError("\(place) has mark \(cell.markNumber), which the engine does not have")
                                }
                                try ink(cell.ink, place)
                                try character(cell.mark, cell.size, place)
                                if cell.emits, layer.emit == nil {
                                    throw GlyphFileError("\(place) is a put that emits in a layer without emit")
                                }
                            }
                        }
                    }
                }
            case .field(_, let field, _, let follows):
                var params: Set<String> = []
                switch field {
                case .waves(let waves):
                    params = ["live"]
                    guard waves.waves.count <= GlyphCaps.waves else {
                        throw GlyphFileError("\(at): \(waves.waves.count) waves, over \(GlyphCaps.waves)")
                    }
                    try within(waves.live, 0...1, "\(at): live")
                    try within(waves.spark, 0...1, "\(at): spark")
                    try within(waves.dashBelow, 0...1, "\(at): dashBelow")
                    for (w, wave) in waves.waves.enumerated() where !wave.phase.isFinite {
                        throw GlyphFileError("\(at): wave \(w)'s phase is not finite")
                    }
                    for (name, value) in [
                        ("shallow", waves.shallow), ("middle", waves.middle), ("deep", waves.deep), ("glint", waves.glint),
                    ] { try ink(value, "\(at): \(name)") }
                    if let drops = waves.drops {
                        try within(drops.rate, GlyphCaps.dropRate, "\(at): the drops' rate")
                        try within(drops.life, GlyphCaps.dropLife, "\(at): the drops' life")
                        try within(drops.speed, GlyphCaps.dropSpeed, "\(at): the drops' speed")
                        try within(drops.wavelength, GlyphCaps.dropWavelength, "\(at): the drops' wavelength")
                        try within(drops.strength, GlyphCaps.dropStrength, "\(at): the drops' strength")
                        guard drops.rings <= Double(GlyphCaps.ringsAPlace) else {
                            throw GlyphFileError(
                                "\(at): its drops ask for \(drops.rings) rings at once in one place, where the water "
                                    + "holds \(GlyphCaps.ringsAPlace); lower the rate, the life or the speed")
                        }
                    }
                case .tone(let tone):
                    if let toned = tone.toned {
                        try judgeTonedField(toned, ramp: tone.ramp.count, theme: theme, at: at)
                    } else {
                        guard (1...GlyphCaps.rampSteps).contains(tone.ramp.count) else {
                            throw GlyphFileError(
                                "\(at): a ramp of \(tone.ramp.count) steps, it must be 1 to \(GlyphCaps.rampSteps)")
                        }
                    }
                    guard tone.length > 0 else { throw GlyphFileError("\(at): length \(tone.length), it must be over 0") }
                    if case .point(let column, let row) = tone.from,
                       !(0..<canvas.columns).contains(column) || !(0..<canvas.rows).contains(row) {
                        throw GlyphFileError("\(at): from column \(column), row \(row) lies outside the canvas")
                    }
                    for (s, step) in tone.ramp.enumerated() {
                        if s > 0, step.at <= tone.ramp[s - 1].at {
                            throw GlyphFileError("\(at): ramp step \(s) does not rise in at")
                        }
                        try ink(step.ink, "\(at): ramp step \(s)")
                        try within(Double(step.size), 0...63, "\(at): ramp step \(s) size")
                        try character(step.mark, step.size, "\(at): ramp step \(s)")
                    }
                case .particles(let particles):
                    params = ["count", "velocity"]
                    if let free = particles.free {
                        try within(Double(particles.count), 0...Double(GlyphCaps.grains(area: area)), "\(at): count")
                        guard GlyphFreeMark.marks.contains(particles.mark) else {
                            throw GlyphFileError("\(at): its grains are free, so its mark is a dot, a lens, a square or a ring")
                        }
                        guard !particles.over else {
                            throw GlyphFileError("\(at): its grains are free and drawn over the marks; it has no over")
                        }
                        guard free.size > 0, free.size <= GlyphCaps.freeMarkPoints else {
                            throw GlyphFileError(
                                "\(at): a grain's size \(free.size) pt, it must be over 0 to \(GlyphCaps.freeMarkPoints)")
                        }
                        try within(free.sizeSpread, 0...1, "\(at): size spread")
                        try within(Double(free.weight), 0...7, "\(at): weight")
                        if let glow = free.glow {
                            try within(glow.strength, GlyphCaps.emitStrength, "\(at): glow strength")
                            try glows(glow.reach, "\(at): glow")
                        }
                        grains += GlyphCaps.grains(particles, follows: follows, area: area)
                        here.freeArea += GlyphCaps.grainArea(particles, follows: follows, area: area)
                    } else {
                        try within(
                            Double(particles.count), 0...Double(GlyphCaps.particles(at: 1, area: area)), "\(at): count")
                    }
                    try within(particles.spread, 0...Double.greatestFiniteMagnitude, "\(at): spread")
                    // At least a tick: a shorter life would have the engine count more lives than a number holds.
                    let tick = 1 / Double(GlyphCaps.ticksASecond)
                    guard particles.life.isFinite, particles.life >= tick else {
                        throw GlyphFileError("\(at): life \(particles.life) s, it must be at least a tick, 1/24 s")
                    }
                    try within(Double(particles.size), 0...63, "\(at): size")
                    try character(particles.mark, particles.size, at)
                    try ink(particles.ink, "\(at): ink")
                    if let fade = particles.fade {
                        guard fade.count == 2 else {
                            throw GlyphFileError("\(at): a fade of \(fade.count) numbers, it must be 2 (in and out)")
                        }
                        try within(fade[0], 0...1, "\(at): fade in")
                        try within(fade[1], 0...1, "\(at): fade out")
                        guard fade[0] + fade[1] <= 1 else {
                            throw GlyphFileError(
                                "\(at): a fade in of \(fade[0]) and out of \(fade[1]) sum over its life, 1")
                        }
                    }
                    if let tail = particles.tail { try within(Double(tail), 1...Double(GlyphCaps.tail), "\(at): tail") }
                    if particles.along == true, particles.mark != .lens {
                        throw GlyphFileError("\(at): turned along its path, its mark must be a lens")
                    }
                    if let sway = particles.sway {
                        try within(sway.amount, GlyphCaps.swayAmount, "\(at): sway amount")
                        try within(sway.period, GlyphCaps.swayPeriod, "\(at): sway period")
                    }
                    if let area = particles.area {
                        guard area.column >= 0, area.row >= 0, area.columns >= 1, area.rows >= 1,
                              area.column + area.columns <= canvas.columns, area.row + area.rows <= canvas.rows
                        else { throw GlyphFileError("\(at): the area lies outside the canvas") }
                    }
                }
                for follow in follows {
                    guard params.contains(follow.param) else {
                        throw GlyphFileError("\(at): follows \(follow.param), which the field does not have")
                    }
                    var span = -Double.greatestFiniteMagnitude...Double.greatestFiniteMagnitude
                    switch follow.param {
                    case "live": span = 0...1
                    case "count":
                        var cap = GlyphCaps.particles(at: 1, area: area)
                        if case .particles(let particles) = field, particles.free != nil { cap = GlyphCaps.grains(area: area) }
                        span = 0...Double(cap)
                    default: break
                    }
                    guard let pair = follow.pair else {
                        // A follow of any source, through a line and with an inertia (R24).
                        let new = follow.effective
                        try judgeFollow(new, span: span, at: "\(at): follows \(follow.param)", events: events)
                        if case .waves = field, follow.param == "live", !new.of.isWorlds {
                            throw GlyphFileError(
                                "\(at): follows live by what is not the world's; a waves field's live follows only the "
                                    + "world's numbers: "
                                    + GlyphNumber.allCases.filter(\.isWorlds).map(\.rawValue).joined(separator: ", "))
                        }
                        continue
                    }
                    guard pair.low < pair.high else {
                        throw GlyphFileError("\(at): follows \(pair.param) from low \(pair.low) to high \(pair.high), low must be under high")
                    }
                    switch pair.param {
                    case "live":
                        try within(pair.from, span, "\(at): follows live from")
                        try within(pair.to, span, "\(at): follows live to")
                    case "count":
                        try within(pair.from, span, "\(at): follows count from")
                        try within(pair.to, span, "\(at): follows count to")
                    default: break
                    }
                }
            }
        }
        try judgeFollowsAcross(theme)
        func largest<T: Comparable & AdditiveArithmetic>(_ value: (Drawn) -> T) -> T {
            GlyphCaps.largest(places) { value(drawn[$0]) }
        }
        let cellsAFrame = largest(\.cells), freeArea = largest(\.freeArea), cloudPoints = largest(\.cloudPoints)
        let gatheredPoints = largest(\.gathered), cloudCover = largest(\.cloudCover), toneCellsAFrame = largest(\.toneCells)
        guard cellsAFrame <= GlyphCaps.cellsAFrame(at: theme.density, area: area) else {
            throw cellsAFrameError(cellsAFrame, at: theme.density, area: area)
        }
        guard grains <= GlyphCaps.grainsATheme(area: area) else {
            throw GlyphFileError(
                "stack: the free particles fields hold \(grains) grains, over the \(GlyphCaps.grainsATheme(area: area)) of "
                    + "the cap on free grains\(onArea(area))")
        }
        guard freeArea <= Double(GlyphCaps.freeArea(area: area)) else {
            throw GlyphFileError(
                "stack: the free marks cover \(Int(freeArea.rounded(.up))) pt² a frame, over the "
                    + "\(GlyphCaps.freeArea(area: area)) of the cap on free marks' area a frame\(onArea(area))")
        }
        guard cloudPoints <= GlyphCaps.cloudPointsATheme else {
            throw GlyphFileError(
                "stack: the clouds of dots hold \(cloudPoints) points, over the \(GlyphCaps.cloudPointsATheme) of the cap on "
                    + "cloud points")
        }
        guard gatheredPoints <= GlyphCaps.charCloudPoints else {
            throw GlyphFileError(
                "stack: the clouds in characters and in tone hold \(gatheredPoints) points, over the "
                    + "\(GlyphCaps.charCloudPoints) of the cap on points gathered")
        }
        guard toneCellsAFrame <= GlyphCaps.toneCellsAFrame(at: theme.density, area: area) else {
            throw toneCellsAFrameError(toneCellsAFrame, at: theme.density, area: area)
        }
        let plates = GlyphCaps.tonePlates(of: theme)
        guard plates <= GlyphCaps.tonePlateBytes(at: theme.density, area: area) else {
            throw GlyphFileError(
                "stack: the plates of the tone stills and parts take \(plates) bytes"
                    + "\(theme.density == 1 ? "" : " in density \(word(theme.density))"), over the "
                    + "\(GlyphCaps.tonePlateBytes(at: theme.density, area: area)) of the cap on tone plate bytes"
                    + "\(onArea(area)); a part's every frame is a plate of the whole canvas")
        }
        guard cloudCover <= GlyphCaps.cloudArea(area: area) else {
            throw GlyphFileError(
                "stack: the clouds cover \(Int(cloudCover.rounded(.up))) pt² at their points' own size, over the "
                    + "\(Int(GlyphCaps.cloudArea(area: area))) of the cap on cloud area\(onArea(area))")
        }
        guard theme.stack.contains(where: { $0.when.contains("asking") }) else {
            throw GlyphFileError("stack: no entry shows when asking, so the question would not show")
        }
        guard theme.stack.contains(where: { $0.when.contains("urgent") }) else {
            throw GlyphFileError("stack: no entry shows when urgent, so urgency would not show")
        }
    }

    /// A follow's line, inertia and source (R24): 2 to `GlyphCaps.followPoints` points whose `at` rises and whose values
    /// lie within `span`, an inertia within `GlyphCaps.followInertia`, a pulse of an event the engine gives or the
    /// theme names over `GlyphCaps.pulseSeconds`, and a condition of atoms the engine knows.
    private static func judgeFollow(
        _ follow: GlyphFollow, span: ClosedRange<Double>, at: String, events: Set<String>
    ) throws {
        let points = GlyphCaps.followPoints
        guard points.contains(follow.line.count) else {
            throw GlyphFileError(
                "\(at): a line of \(follow.line.count) points, it must be \(points.lowerBound) to \(points.upperBound)")
        }
        for (k, point) in follow.line.enumerated() {
            guard point.at.isFinite, point.value.isFinite else {
                throw GlyphFileError("\(at): the line's point \(k) is not finite")
            }
            if k > 0, point.at <= follow.line[k - 1].at {
                throw GlyphFileError("\(at): the line's point \(k) does not rise in at")
            }
            try within(point.value, span, "\(at): the line's point \(k)'s value")
        }
        try within(follow.inertia, GlyphCaps.followInertia, "\(at): inertia")
        switch follow.of {
        case .number: break
        case .pulse(let event, let seconds):
            guard GlyphEvent(rawValue: event) != nil || events.contains(event) else {
                throw GlyphFileError(
                    "\(at): a pulse of \"\(event)\", which is no event: neither one the engine gives nor one of the "
                        + "theme's events")
            }
            try within(seconds, GlyphCaps.pulseSeconds, "\(at): a pulse's seconds")
        case .holds(let atoms):
            for atom in atoms where GlyphAtom.parse(atom) == nil {
                throw GlyphFileError("\(at): when: the engine does not know \"\(atom)\"")
            }
        }
    }

    /// What a layer is, for a refusal of a follow it has nothing of.
    private static func kind(of layer: GlyphLayer) -> String {
        if let cloud = layer.cloud { return cloud.chars ? "a cloud in characters" : cloud.tone ? "a cloud in tone" : "a cloud of dots" }
        if let tone = layer.tone { return tone.lift ? "a lift" : "a tone \(layer.kind.rawValue) of step \(tone.step)" }
        return "a \(layer.free ? "free " : "")\(layer.kind.rawValue) of \(layer.free ? "marks" : "cells")"
    }

    /// The surfaces with `emits` a tone layer's cells lay.
    private static func emittingSurfaces(of layer: GlyphLayer, theme: GlyphTheme) -> Set<Int> {
        guard let tone = layer.tone, !tone.lift, layer.cloud == nil else { return [] }
        var found = Set<Int>()
        for i in 0..<(layer.cells.count / GlyphToneCell.recordBytes) {
            let surface = GlyphToneCell.at(i, in: layer.cells).surface
            if surface < theme.surfaces.count, theme.surfaces[surface].emits != nil { found.insert(surface) }
        }
        return found
    }

    /// A layer's follows (R24, F14): each target at most once and one the layer has, its line within the target's
    /// values; `pick` not beside `count`, and a `count` follow not beside the layer's own `count`.
    private static func judgeFollows(_ layer: GlyphLayer, at: String, theme: GlyphTheme, events: Set<String>) throws {
        guard !layer.follows.isEmpty else { return }
        var seen = Set<GlyphFollowTarget>()
        let cloud = layer.cloud, inTone = cloud?.tone == true && cloud?.chars != true
        let toneLayer = layer.tone != nil && cloud == nil && !layer.free
        let frames = Double(layer.frames.count)
        for follow in layer.follows {
            let what = follow.what
            let place = "\(at): follows \(what.rawValue)"
            guard seen.insert(what).inserted else { throw GlyphFileError("\(place) twice") }
            let has: Bool
            var span: ClosedRange<Double> = 0...1
            switch what {
            case .cover: has = toneLayer && layer.tone?.lift == false
            case .lift: has = toneLayer && layer.tone?.lift == true
            case .emit:
                has = cloud != nil ? layer.emit != nil || (inTone && cloud?.front?.emit != nil)
                    : toneLayer ? !emittingSurfaces(of: layer, theme: theme).isEmpty
                    : layer.emit != nil
                span = GlyphCaps.emitStrength
            case .light: has = cloud != nil && cloud?.chars != true; span = 0...4
            case .gloss: has = inTone; span = 0...4
            case .front: has = inTone && cloud?.front != nil
            case .count: has = cloud == nil && layer.kind == .parts; span = 0...frames
            case .pick: has = cloud == nil && layer.kind == .parts; span = 0...max(frames - 1, 0)
            case .points: has = cloud != nil && cloud?.chars != true
            case .column:
                has = toneLayer && layer.tone?.step == 1
                span = -Double(theme.canvas.columns)...Double(theme.canvas.columns)
            case .row:
                has = toneLayer && layer.tone?.step == 1
                span = -Double(theme.canvas.rows)...Double(theme.canvas.rows)
            case .turn, .tilt, .lightElevation:
                // An angle in degrees: any finite value, which the engine folds (R3, R6).
                has = cloud != nil
                span = -Double.greatestFiniteMagnitude...Double.greatestFiniteMagnitude
            }
            guard has else { throw GlyphFileError("\(place), and \(kind(of: layer)) has none of it") }
            if what == .turn || what == .tilt, follow.follow.inertia != 0 {
                throw GlyphFileError("\(place) with an inertia of \(follow.follow.inertia) s; a cloud's \(what.rawValue) has none")
            }
            try judgeFollow(follow.follow, span: span, at: place, events: events)
        }
        if seen.contains(.pick), seen.contains(.count) {
            throw GlyphFileError("\(at): follows both pick and count; parts show one alone or their first so many")
        }
        if seen.contains(.count), let count = layer.count {
            throw GlyphFileError("\(at): follows count, and is already counted by \(count)")
        }
    }

    /// The follows across the stack: at most `GlyphCaps.movedToneLayers` tone layers moved by a `column` or `row`
    /// follow (R6), and no emitting surface whose emission two tone layers' `emit` follows would both scale (F4).
    private static func judgeFollowsAcross(_ theme: GlyphTheme) throws {
        var moved = 0
        var scaled: [Int: String] = [:]
        for layer in theme.layers where layer.tone != nil && layer.cloud == nil {
            let targets = Set(layer.follows.map(\.what))
            if targets.contains(.column) || targets.contains(.row) { moved += 1 }
            guard targets.contains(.emit) else { continue }
            for surface in emittingSurfaces(of: layer, theme: theme).sorted() {
                if let other = scaled[surface] {
                    throw GlyphFileError(
                        "\(layer.name): follows emit, and so does \(other), which lays the same emitting surface "
                            + "\(surface); a surface's emission is scaled surface-wide, by one layer")
                }
                scaled[surface] = layer.name
            }
        }
        guard moved <= GlyphCaps.movedToneLayers else {
            throw GlyphFileError(
                "stack: \(moved) tone layers moved by a follow of column or row, over the \(GlyphCaps.movedToneLayers) "
                    + "of the cap on moved tone layers")
        }
    }

    /// A free layer's frames and marks: no shades, and each mark one of the free marks, of one of the theme's inks,
    /// of a size over 0, its centre inside the canvas. The largest summed area of a frame, in square points.
    /// What one stack entry draws a frame, toward the caps on what a frame draws.
    private struct Drawn {
        var cells = 0, toneCells = 0, cloudPoints = 0, gathered = 0
        var freeArea = 0.0, cloudCover = 0.0
    }

    /// A theme's `either` groups (R16): each a name, its members layers that stand next to each other in the stack, no
    /// clip among them, and a member without `when` only as the group's last, since it always holds and would hide
    /// those after it.
    private static func judgeGroups(_ theme: GlyphTheme, places: [Range<Int>]) throws {
        var seen = Set<String>()
        for place in places {
            guard let group = theme.stack[place.lowerBound].either else { continue }
            try checkName(group, at: "stack: either group")
            guard seen.insert(group).inserted else {
                throw GlyphFileError(
                    "stack: the members of either group \(group) stand apart; a group's members stand next to each other")
            }
            for i in place {
                guard case .layer(let layer) = theme.stack[i] else { continue }
                guard layer.kind != .clip else {
                    throw GlyphFileError(
                        "\(layer.name): a clip is not a member of either group \(group); a clip plays by its own event")
                }
                if layer.when.isEmpty, i != place.upperBound - 1 {
                    throw GlyphFileError(
                        "\(layer.name): a member of either group \(group) without when stands before the group's last; it "
                            + "always holds, so those after it would never show")
                }
            }
        }
    }

    private static func judgeFree(
        _ layer: GlyphLayer, at: String, canvas: GlyphCanvas, ink: (Int, String) throws -> Void
    ) throws -> Double {
        guard layer.kind != .parts else { throw GlyphFileError("\(at): a free layer is a still, a loop or a clip, not parts") }
        guard layer.emit == nil else {
            throw GlyphFileError("\(at): a free layer has emit, but its marks feed no glow")
        }
        let width = Double(canvas.columns * canvas.cell.width), height = Double(canvas.rows * canvas.cell.height)
        var largest = 0.0
        for (f, frame) in layer.frames.enumerated() {
            guard frame.shades == 0 else {
                throw GlyphFileError("\(at): frame \(f) has \(frame.shades) shades; a free layer's frames hold only marks")
            }
            var area = 0.0
            for i in frame.first..<(frame.first + frame.cells) {
                let mark = GlyphFreeMark.at(i, in: layer.cells, form: canvas.form)
                let place = "\(at): frame \(f), mark \(i - frame.first)"
                guard !mark.hasSparePlaceBits else { throw GlyphFileError("\(place) has bits past its place set") }
                guard GlyphFreeMark.marks.contains(where: { $0.rawValue == mark.markNumber }) else {
                    throw GlyphFileError("\(place) has mark \(mark.markNumber), which is not a dot, a lens, a square or a ring")
                }
                try ink(mark.ink, place)
                guard mark.sizeStep > 0 else { throw GlyphFileError("\(place) has size 0; a free mark's size is over 0") }
                guard mark.fromRight <= width, mark.y <= height else {
                    throw GlyphFileError(
                        "\(place) at \(mark.fromRight) pt from the right edge and \(mark.y) pt down lies outside the "
                            + "canvas of \(width) × \(height) pt")
                }
                area += mark.area
            }
            largest = max(largest, area)
        }
        return largest
    }

    /// A theme's materials: none, or at most `GlyphCaps.materials` in a theme with characters, each a ramp of one or
    /// more of the theme's characters, each named once, its gain and dim within their bounds and its ground one of the
    /// theme's inks.
    private static func judgeMaterials(_ theme: GlyphTheme, ink: (Int, String) throws -> Void) throws {
        let materials = theme.materials
        guard !materials.isEmpty else { return }
        guard materials.count <= GlyphCaps.materials else {
            throw GlyphFileError("materials: \(materials.count), over the \(GlyphCaps.materials) a theme may have")
        }
        guard let chars = theme.chars else {
            throw GlyphFileError("materials: the theme has \(materials.count), and no chars to draw them in")
        }
        for (m, material) in materials.enumerated() {
            let at = "materials[\(m)]"
            guard !material.among.isEmpty else {
                throw GlyphFileError("\(at): among names no character; a material has at least one")
            }
            var seen = Set<Int>()
            for index in material.among {
                guard (0..<chars.count).contains(index) else {
                    throw GlyphFileError("\(at): among names character \(index), the theme has \(chars.count)")
                }
                guard seen.insert(index).inserted else {
                    throw GlyphFileError("\(at): among names character \(index) twice")
                }
            }
            try within(material.gain, GlyphCaps.cloudCharGain, "\(at): gain")
            try within(material.dim, 0...1, "\(at): dim")
            if let ground = material.ground { try ink(ground, "\(at): ground") }
        }
    }

    /// A tone field that writes tone (R2): in a theme whose canvas has a tone cell, without a ramp, naming one of the
    /// theme's surfaces, with 2 to `GlyphCaps.rampSteps` tones whose `at` rises over 0...1 and whose tone is 0...1.
    private static func judgeTonedField(_ toned: GlyphTone.Toned, ramp: Int, theme: GlyphTheme, at: String) throws {
        guard ramp == 0 else {
            throw GlyphFileError("\(at): both a ramp and tones; a tone field writes marks or tone, not both")
        }
        guard theme.canvas.toneCell != nil else {
            throw GlyphFileError("\(at): a tone field in tone, and the canvas has no tone cell (its tone)")
        }
        guard (0..<theme.surfaces.count).contains(toned.surface) else {
            throw GlyphFileError(
                "\(at): names surface \(toned.surface), and the theme has \(theme.surfaces.count) surfaces")
        }
        guard (2...GlyphCaps.rampSteps).contains(toned.steps.count) else {
            throw GlyphFileError(
                "\(at): \(toned.steps.count) tones, it must be 2 to \(GlyphCaps.rampSteps)")
        }
        for (s, step) in toned.steps.enumerated() {
            try within(step.at, 0...1, "\(at): tones[\(s)] at")
            try within(step.tone, 0...1, "\(at): tones[\(s)] tone")
            if s > 0, step.at <= toned.steps[s - 1].at {
                throw GlyphFileError("\(at): tones[\(s)] does not rise in at")
            }
        }
    }

    /// A theme's surfaces: none, or at most `GlyphCaps.surfaces` in a theme whose canvas has a tone cell, each a ramp
    /// of 2 to 8 of the theme's inks, a `lit` ramp as long, its dither, grain, takes and gloss within their bounds, and
    /// an `emits` of a strength over 0 to a reach the glow has (R2, F10).
    private static func judgeSurfaces(
        _ theme: GlyphTheme, ink: (Int, String) throws -> Void, glows: (GlyphReach, String) throws -> Void
    ) throws {
        let surfaces = theme.surfaces
        guard !surfaces.isEmpty else { return }
        guard surfaces.count <= GlyphCaps.surfaces else {
            throw GlyphFileError("surfaces: \(surfaces.count), over the \(GlyphCaps.surfaces) a theme may have")
        }
        guard theme.canvas.toneCell != nil else {
            throw GlyphFileError(
                "surfaces: the theme has \(surfaces.count), and its canvas no tone cell to draw them in (its tone)")
        }
        for (k, surface) in surfaces.enumerated() {
            let at = "surfaces[\(k)]"
            guard GlyphCaps.toneRamp.contains(surface.ramp.count) else {
                throw GlyphFileError(
                    "\(at): a ramp of \(surface.ramp.count) inks, it must be \(GlyphCaps.toneRamp.lowerBound) to "
                        + "\(GlyphCaps.toneRamp.upperBound)")
            }
            for value in surface.ramp { try ink(value, "\(at): ramp") }
            if let lit = surface.lit {
                guard lit.count == surface.ramp.count else {
                    throw GlyphFileError("\(at): lit has \(lit.count) inks, its ramp \(surface.ramp.count)")
                }
                for value in lit { try ink(value, "\(at): lit") }
            }
            try within(surface.dither, GlyphCaps.toneDither, "\(at): dither")
            guard GlyphCaps.toneGrains.contains(surface.grain) else {
                throw GlyphFileError(
                    "\(at): grain \(surface.grain) pt, it must be one of "
                        + GlyphCaps.toneGrains.map { word($0) }.joined(separator: ", "))
            }
            try within(surface.takes, GlyphCaps.toneTakes, "\(at): takes")
            if let gloss = surface.gloss {
                try within(gloss.strength, GlyphCaps.glossStrength, "\(at): gloss strength")
                try within(gloss.tightness, GlyphCaps.glossTightness, "\(at): gloss tightness")
            }
            if let emits = surface.emits {
                // A strength of 0 would run the glow for nothing.
                guard emits.strength > 0, emits.strength <= GlyphCaps.emitStrength.upperBound else {
                    throw GlyphFileError(
                        "\(at): emits strength \(emits.strength), it must be over 0 to "
                            + "\(GlyphCaps.emitStrength.upperBound)")
                }
                try glows(emits.reach, "\(at): emits")
            }
        }
    }

    /// A tone layer in a theme whose canvas has a tone cell: neither free nor a cloud, without `emit` (its surfaces
    /// feed the glow), of a step of 1, 2 or 4, its frames holding only tone cells, each without spare bits, inside the
    /// canvas of its density in its steps and naming one of the theme's surfaces; a lift's cells are surface 0 and
    /// coverage 15 (F11). Gives the tone cells it draws a frame as points: a loop's or a clip's largest frame, 0 for a
    /// still and parts, which are laid from their plates.
    private static func judgeTone(_ layer: GlyphLayer, _ tone: GlyphToneLayer, at: String, theme: GlyphTheme) throws
        -> Int
    {
        guard let canvasTone = theme.canvas.tone, theme.canvas.toneCell != nil else {
            throw GlyphFileError("\(at): a tone layer, and the canvas has no tone cell (its tone)")
        }
        guard !layer.free else { throw GlyphFileError("\(at): a tone layer is not free") }
        guard layer.emit == nil else {
            throw GlyphFileError("\(at): a tone layer has emit; its surfaces' emits feed the glow")
        }
        guard GlyphCaps.toneSteps.contains(tone.step) else {
            throw GlyphFileError("\(at): a tone layer of step \(tone.step), it must be 1, 2 or 4")
        }
        // The canvas in the layer's steps, in its density: a block that begins inside it lies inside.
        let width = theme.columns * canvasTone, height = theme.rows * canvasTone
        let across = (width + tone.step - 1) / tone.step, down = (height + tone.step - 1) / tone.step
        let held = layer.cells.count / GlyphToneCell.recordBytes
        for (f, frame) in layer.frames.enumerated() {
            guard frame.shades == 0, frame.first >= 0, frame.puts >= 0, frame.first + frame.puts <= held else {
                throw GlyphFileError("\(at): frame \(f) holds shades; a tone layer's frames hold only tone cells")
            }
            for i in frame.first..<(frame.first + frame.puts) {
                let cell = GlyphToneCell.at(i, in: layer.cells)
                let place = "\(at): frame \(f), tone cell \(i - frame.first)"
                guard !cell.hasSpareBits else { throw GlyphFileError("\(place) has spare bits set") }
                guard cell.column < across, cell.row < down else {
                    throw GlyphFileError(
                        "\(place) at column \(cell.column), row \(cell.row) lies outside the canvas of \(across) × "
                            + "\(down) in its steps of \(tone.step)")
                }
                if tone.lift {
                    guard cell.surface == 0, cell.coverage == GlyphToneCell.full else {
                        throw GlyphFileError(
                            "\(place) is a lift's with surface \(cell.surface) and coverage \(cell.coverage); a lift's "
                                + "cell is surface 0 and coverage \(GlyphToneCell.full)")
                    }
                } else if cell.surface >= theme.surfaces.count {
                    throw GlyphFileError("\(place) names surface \(cell.surface), the theme has \(theme.surfaces.count)")
                }
            }
        }
        guard layer.kind == .loop || layer.kind == .clip else { return 0 }
        return layer.frames.map(\.cells).max() ?? 0
    }

    /// A cloud layer: a still of one frame of points and nothing else a layer has but `when` and `emit`, a camera and a
    /// look within the calm's bounds, and points of an ink the theme has, a size over 0 and no bit that is not the
    /// model's; a cloud in characters in a theme with characters and materials, each of its points naming one of the
    /// `materials` the theme has; a cloud in tone in a theme with a tone cell, each of its points naming one of the
    /// `surfaces` it has, and its front within its points, its lift within 0…1 and its emit within its bounds to a reach
    /// the glow has; and a cloud of dots with points that name none. Its pivot, its rider and its angles' follows are
    /// `judgeTurning`'s. Gives the cloud's points and what they cover at their own size, in square points.
    private static func judgeCloud(
        _ layer: GlyphLayer, _ cloud: GlyphCloud, at: String, theme: GlyphTheme, canvas: GlyphCanvas, chars: GlyphChars?,
        materials: Int, surfaces: Int, ink: (Int, String) throws -> Void, glows: (GlyphReach, String) throws -> Void
    ) throws -> (points: Int, cover: Double) {
        guard !(cloud.chars && cloud.tone) else {
            throw GlyphFileError("\(at): a cloud both in characters and in tone; it is gathered to one of them")
        }
        guard layer.tone == nil else {
            throw GlyphFileError("\(at): a cloud is not a tone layer; a cloud in tone says so in its cloud")
        }
        guard !layer.free else { throw GlyphFileError("\(at): a cloud is not a free layer") }
        guard layer.kind == .still, layer.frames.count == 1, layer.frames[0].first == 0, layer.frames[0].shades == 0 else {
            throw GlyphFileError("\(at): a cloud is a still of one frame of points, with no shades")
        }
        for (word, value) in [("enter", layer.enter), ("exit", layer.exit), ("on", layer.on), ("count", layer.count)]
        where value != nil {
            throw GlyphFileError("\(at): a cloud has no \(word); it has only when and emit")
        }
        let count = layer.frames[0].puts
        guard count > 0 else { throw GlyphFileError("\(at): a cloud of no points") }
        if cloud.chars || cloud.tone {
            guard count <= GlyphCaps.charCloudPoints else {
                throw GlyphFileError(
                    "\(at): a cloud in \(cloud.chars ? "characters" : "tone") of \(count) points, over the "
                        + "\(GlyphCaps.charCloudPoints) of the cap on points gathered")
            }
        } else {
            guard count <= GlyphCaps.cloudPoints else {
                throw GlyphFileError(
                    "\(at): a cloud of dots of \(count) points, over the \(GlyphCaps.cloudPoints) of the cap on points in a "
                        + "cloud")
            }
        }
        guard layer.cells.count == count * GlyphCloudPoint.bytes else {
            throw GlyphFileError(
                "\(at): a cloud's \(layer.cells.count) bytes are not \(count) points of \(GlyphCloudPoint.bytes) bytes")
        }

        func numbers(_ values: [Double], _ count: Int, _ name: String) throws {
            guard values.count == count else { throw GlyphFileError("\(at): a cloud's \(name) is \(values.count) numbers, it must be \(count)") }
            guard values.allSatisfy(\.isFinite) else { throw GlyphFileError("\(at): a cloud's \(name) is not finite") }
        }
        try within(cloud.unit, GlyphCaps.cloudUnit, "\(at): a cloud's unit")
        let camera = cloud.camera
        try numbers(camera.eye, 3, "eye")
        try numbers(camera.look, 3, "look")
        try numbers(camera.centre, 2, "centre")
        try numbers(cloud.fog, 2, "fog")
        let reach = -GlyphCaps.cloudReach...GlyphCaps.cloudReach
        for (name, vector) in [("eye", camera.eye), ("look", camera.look)] {
            for (i, value) in vector.enumerated() { try within(value, reach, "\(at): a cloud's \(name)[\(i)]") }
        }
        try within(camera.fov, GlyphCaps.cloudFov, "\(at): a cloud's fov")
        try within(camera.centre[0], 0...Double(canvas.columns * canvas.cell.width), "\(at): a cloud's centre x")
        try within(camera.centre[1], 0...Double(canvas.rows * canvas.cell.height), "\(at): a cloud's centre y")
        let view = (0..<3).map { camera.look[$0] - camera.eye[$0] }
        let distance = view.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard distance >= GlyphCaps.cloudLookDistance else {
            throw GlyphFileError(
                "\(at): a cloud's eye is \(distance) from its look, it must be at least \(GlyphCaps.cloudLookDistance)")
        }
        guard abs(view[1]) / distance <= GlyphCaps.cloudSteep else {
            throw GlyphFileError("\(at): a cloud's view is steeper than \(GlyphCaps.cloudSteep) of straight down or up")
        }
        switch camera.motion {
        case nil: break
        case .turn(let ticks, let pivot, _)?:
            try within(Double(ticks), Double(GlyphCaps.turnTicks.lowerBound)...Double(GlyphCaps.turnTicks.upperBound), "\(at): a cloud's turn ticks")
            try numbers(pivot, 2, "pivot")
            for (i, value) in pivot.enumerated() { try within(value, reach, "\(at): a cloud's pivot[\(i)]") }
        case .sway(let ticks, let degrees)?:
            try within(Double(ticks), Double(GlyphCaps.swingTicks.lowerBound)...Double(GlyphCaps.swingTicks.upperBound), "\(at): a cloud's sway ticks")
            guard degrees.isFinite, degrees > 0, degrees <= GlyphCaps.swayDegrees else {
                throw GlyphFileError("\(at): a cloud's sway of \(degrees) degrees, it must be over 0 to \(GlyphCaps.swayDegrees)")
            }
        case .drift(let ticks, let along)?:
            try within(Double(ticks), Double(GlyphCaps.swingTicks.lowerBound)...Double(GlyphCaps.swingTicks.upperBound), "\(at): a cloud's drift ticks")
            try numbers(along, 3, "drift")
            let length = along.reduce(0) { $0 + $1 * $1 }.squareRoot()
            guard length.isFinite, length <= GlyphCaps.driftShare * distance else {
                throw GlyphFileError(
                    "\(at): a cloud's drift goes \(length), it may go at most \(GlyphCaps.driftShare) of the \(distance) to what it looks at")
            }
        }
        try within(cloud.fog[0], GlyphCaps.cloudFogStart, "\(at): a cloud's fog start")
        try within(cloud.fog[1], GlyphCaps.cloudFogLength, "\(at): a cloud's fog length")
        try within(cloud.sizeAt, GlyphCaps.cloudSizeAt, "\(at): a cloud's sizeAt")
        if let light = cloud.light {
            try numbers(light, 3, "light")
            for (i, value) in light.enumerated() { try within(value, -GlyphCaps.cloudLightReach...GlyphCaps.cloudLightReach, "\(at): a cloud's light[\(i)]") }
            guard light.reduce(0, { $0 + $1 * $1 }).squareRoot() >= GlyphCaps.cloudLightLength else {
                throw GlyphFileError("\(at): a cloud's light is shorter than \(GlyphCaps.cloudLightLength), it has no direction")
            }
        }
        // After the light is held to three finite numbers, which the light's elevation reads.
        try judgeTurning(layer, cloud, at: at, theme: theme)
        try within(cloud.ambient, 0...1, "\(at): a cloud's ambient")
        try within(cloud.back, 0...1, "\(at): a cloud's back")
        try within(cloud.lit, 0...1, "\(at): a cloud's lit")
        guard (0...count).contains(cloud.emitters) else {
            throw GlyphFileError("\(at): a cloud's \(cloud.emitters) emitters, it has \(count) points")
        }
        guard cloud.emitters <= GlyphCaps.cloudPoints else {
            throw GlyphFileError(
                "\(at): a cloud's \(cloud.emitters) shining points, over the \(GlyphCaps.cloudPoints) of the cap on shining "
                    + "points in a cloud")
        }
        if let emit = layer.emit {
            try within(emit.strength, GlyphCaps.emitStrength, "\(at): emit strength")
            try glows(emit.reach, "\(at): emit")
            guard cloud.emitters > 0 else { throw GlyphFileError("\(at): a cloud has emit but no shining points") }
        } else if cloud.emitters > 0 {
            throw GlyphFileError("\(at): a cloud has shining points but no emit")
        }
        if cloud.chars {
            guard chars != nil else { throw GlyphFileError("\(at): a cloud in characters, and the theme has no chars") }
            guard materials > 0 else {
                throw GlyphFileError("\(at): a cloud in characters, and the theme has no material to draw it in")
            }
        }
        if cloud.tone {
            guard canvas.toneCell != nil else {
                throw GlyphFileError("\(at): a cloud in tone, and the canvas has no tone cell (its tone)")
            }
        }
        if let front = cloud.front {
            guard cloud.tone else { throw GlyphFileError("\(at): a cloud has a front, which only a cloud in tone has") }
            guard (0...count).contains(front.points) else {
                throw GlyphFileError("\(at): a cloud's front of \(front.points) points, it has \(count)")
            }
            try within(front.lift, 0...1, "\(at): a cloud's front's lift")
            if let emit = front.emit {
                try within(emit.strength, GlyphCaps.emitStrength, "\(at): a cloud's front's emit strength")
                try glows(emit.reach, "\(at): a cloud's front")
            }
        }

        var cover = 0.0
        for i in 0..<count {
            // A point in tone reads bit 11 as its surface's sixth bit; in characters it is the ink's, and a material is
            // one of the 32 its five bits name.
            let point = GlyphCloudPoint.at(i, in: layer.cells, inTone: cloud.tone)
            let place = "\(at): a cloud's point \(i)"
            guard point.size > 0 else { throw GlyphFileError("\(place) has size 0; a point's size is over 0") }
            try ink(point.ink, place)
            if cloud.chars {
                guard point.material < materials else {
                    throw GlyphFileError("\(place) names material \(point.material), the theme has \(materials)")
                }
            } else if cloud.tone {
                guard point.material < surfaces else {
                    throw GlyphFileError("\(place) names surface \(point.material), the theme has \(surfaces)")
                }
                // Past surface 31 the ink's bits are the surface's own neighbours and hold nothing (R9); in the first 32
                // a point in tone is read as before, its ink not looked at past the inks' range.
                guard point.material < 32 || point.ink == 0 else {
                    throw GlyphFileError(
                        "\(place) names surface \(point.material) and ink \(point.ink); a point in tone past surface 31 "
                            + "has no ink")
                }
            } else if point.material != 0 {
                throw GlyphFileError("\(place) names material \(point.material); a point of a cloud of dots has none")
            }
            guard !point.flatHasNormal else { throw GlyphFileError("\(place) is flat and has a normal's bits set") }
            // A point gathered into the cells covers nothing unless it shines (R9).
            if i < cloud.emitters { cover += point.area * 9 } else if !cloud.chars && !cloud.tone { cover += point.area }
        }
        return (count, cover)
    }

    /// A cloud's pivot, its rider and its angles' follows: the pivot three numbers within the reach that agree with a
    /// turn motion's in x and z (R1); a `turn` follow beside no turn motion of the camera unless the cloud rides, whose
    /// camera's motion is then the ridden's, counted once; a ridden cloud one of the stack other than itself that rides
    /// nothing, follows no `tilt` and turns, by a follow or its camera, seen through the rider's camera and turning
    /// about its pivot; and a `lightElevation` follow on a cloud whose light has a bearing (R6).
    private static func judgeTurning(_ layer: GlyphLayer, _ cloud: GlyphCloud, at: String, theme: GlyphTheme) throws {
        let reach = -GlyphCaps.cloudReach...GlyphCaps.cloudReach
        if let pivot = cloud.pivot {
            guard pivot.count == 3 else { throw GlyphFileError("\(at): a cloud's pivot is \(pivot.count) numbers, it must be 3") }
            for (i, value) in pivot.enumerated() { try within(value, reach, "\(at): a cloud's pivot[\(i)]") }
            if case .turn(_, let turn, _)? = cloud.camera.motion, turn != [pivot[0], pivot[2]] {
                throw GlyphFileError(
                    "\(at): a cloud's pivot \(pivot) is not over its turn's pivot \(turn); the two agree in x and z")
            }
        }
        let targets = Set(layer.follows.map(\.what))
        if targets.contains(.turn), case .turn? = cloud.camera.motion, cloud.rides == nil {
            throw GlyphFileError(
                "\(at): follows turn, and its camera turns by its motion; a cloud turns by one or the other unless it rides")
        }
        if targets.contains(.lightElevation) {
            guard let light = cloud.light else {
                throw GlyphFileError("\(at): follows lightElevation, and the cloud has no light to raise")
            }
            let length = light.reduce(0) { $0 + $1 * $1 }.squareRoot()
            let across = (light[0] * light[0] + light[2] * light[2]).squareRoot()
            guard across >= length / 1000 else {
                throw GlyphFileError(
                    "\(at): follows lightElevation, and its light \(light) stands straight up or down; it has no bearing "
                        + "to raise it over")
            }
        }
        guard let rides = cloud.rides else { return }
        let place = "\(at): rides \(rides)"
        guard rides != layer.name else { throw GlyphFileError("\(place), itself; a cloud rides another") }
        guard let ridden = theme.layers.first(where: { $0.name == rides }), let other = ridden.cloud else {
            throw GlyphFileError("\(place), which is no cloud of the stack")
        }
        if let further = other.rides {
            throw GlyphFileError("\(place), which rides \(further); a cloud rides one that rides nothing")
        }
        if ridden.follows.contains(where: { $0.what == .tilt }) {
            throw GlyphFileError("\(place), which follows tilt; a cloud rides one that does not tilt")
        }
        guard other.turns(follows: ridden.follows) else {
            throw GlyphFileError("\(place), which does not turn: it has neither a follow of turn nor a turn motion")
        }
        guard cloud.camera == other.camera else {
            throw GlyphFileError("\(place), whose camera is not this cloud's; a rider is seen through the ridden's camera")
        }
        guard cloud.heldPivot == other.heldPivot else {
            func shown(_ p: SIMD3<Double>) -> [Double] { [p.x, p.y, p.z] }
            throw GlyphFileError(
                "\(place), whose pivot \(shown(other.heldPivot)) is not this cloud's \(shown(cloud.heldPivot)); a rider "
                    + "turns about the ridden's")
        }
    }

    private static func within(_ value: Double, _ range: ClosedRange<Double>, _ at: String) throws {
        guard range.contains(value) else {
            throw GlyphFileError("\(at): \(value), it must be \(range.lowerBound) to \(range.upperBound)")
        }
    }

    private static func checkName(_ name: String, at: String) throws {
        let fits = (1...40).contains(name.utf8.count) && name.utf8.allSatisfy {
            (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0) || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0)
                || $0 == UInt8(ascii: "-")
        }
        guard fits else { throw GlyphFileError("\(at) \"\(name)\" is not 1 to 40 of a-z, 0-9 and -") }
    }

    // MARK: Writing

    /// The file for `theme` at density 1 and `denser`, the further densities, rising: the same bytes for the same
    /// themes. The file lists the densities it is given, whatever the themes' canvases list. It throws for themes it
    /// cannot write: `theme` not at 1, `denser` not rising, themes that differ in anything but their canvases' lists,
    /// their cell layers' frames' counts and cells and their density, frames that do not lie end to end over a
    /// layer's cells, or a block that does not pack. It does not judge them otherwise; `read` does.
    public static func write(_ theme: GlyphTheme, denser: [GlyphTheme] = []) throws -> Data {
        guard theme.density == 1 else {
            throw GlyphFileError("the theme is at density \(word(theme.density)); a file is written from density 1")
        }
        var last = 1.0
        for other in denser {
            guard other.density > last else {
                throw GlyphFileError("density \(word(other.density)) does not rise from \(word(last))")
            }
            last = other.density
            if let what = difference(theme, other) {
                throw GlyphFileError("density \(word(other.density)) differs from density 1 in \(what)")
            }
        }
        let head = try headJSON(theme, denser: denser)
        var blocks: [(packed: Data, unpacked: Int)] = []
        for (i, entry) in theme.stack.enumerated() {
            guard case .layer(let layer) = entry else { continue }
            blocks.append((try pack(layer.cells, what: "layer \(layer.name)"), layer.cells.count))
            guard !layer.free, layer.cloud == nil else { continue }
            for other in denser {
                guard case .layer(let dense) = other.stack[i] else { continue }
                blocks.append((try pack(dense.cells, what: "layer \(dense.name)"), dense.cells.count))
            }
        }
        // The characters' images, once for every density, after every layer's block (R4).
        if let chars = theme.chars { blocks.append((try pack(chars.images, what: "chars"), chars.images.count)) }
        var file = Data(magic)
        func u32(_ value: Int) { file.append(contentsOf: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: value >> $0) }) }
        u32(head.count)
        file.append(head)
        u32(blocks.count)
        for block in blocks {
            u32(block.packed.count)
            u32(block.unpacked)
        }
        for block in blocks { file.append(block.packed) }
        return file
    }

    /// The head's length for `theme` written alone, 0 when it cannot be written.
    public static func headBytes(of theme: GlyphTheme) -> Int { (try? headJSON(theme, denser: []))?.count ?? 0 }

    /// What `other`, a further density of `theme`, differs from it in beyond what a density may change, or nil.
    static func difference(_ theme: GlyphTheme, _ other: GlyphTheme) -> String? {
        // `other` with what a density may change taken from `theme`: if they are then the same, nothing else differs.
        var same = other
        same.density = theme.density
        same.canvas.densities = theme.canvas.densities
        for (i, entry) in theme.stack.enumerated() where i < same.stack.count {
            guard case .layer(let mine) = entry, !mine.free, mine.cloud == nil,
                  case .layer(var theirs) = same.stack[i], !theirs.free, theirs.cloud == nil,
                  theirs.frames.count == mine.frames.count
            else { continue }
            theirs.frames = mine.frames
            theirs.cells = mine.cells
            same.stack[i] = .layer(theirs)
        }
        guard same != theme else { return nil }

        for (what, a, b) in [
            ("name", theme.name, same.name), ("title", theme.title, same.title), ("author", theme.author, same.author),
            ("license", theme.license, same.license), ("version", theme.version, same.version),
        ] where a != b { return "the head's \(what)" }
        if theme.canvas != same.canvas { return "the canvas" }
        if theme.chars != same.chars { return "the characters" }
        if theme.materials != same.materials { return "the materials" }
        if theme.surfaces != same.surfaces { return "the surfaces" }
        if theme.rim != same.rim { return "the rim" }
        if theme.inks != same.inks { return "the inks" }
        if theme.glow != same.glow { return "the glow" }
        if theme.events != same.events { return "the events" }
        if theme.sky != same.sky { return "the sky" }
        let names = theme.stack.map(\.name), others = same.stack.map(\.name)
        if names != others {
            if names.sorted() == others.sorted() { return "the stack's order" }
            guard names.count == others.count else {
                return "the stack's length, \(names.count) entries against \(others.count)"
            }
            let i = names.indices.first { names[$0] != others[$0] } ?? 0
            return "stack[\(i)]'s name, \(names[i]) against \(others[i])"
        }
        for (a, b) in zip(theme.stack, same.stack) where a != b {
            let name = a.name
            switch (a, b) {
            case (.field(_, let x, let xWhen, let xFollows), .field(_, let y, let yWhen, let yFollows)):
                if xWhen != yWhen { return "\(name)'s when" }
                if xFollows != yFollows { return "\(name)'s follows" }
                return x == y ? "field \(name)" : "field \(name)'s numbers"
            case (.layer(let x), .layer(let y)):
                if x.kind != y.kind { return "\(name)'s kind" }
                if x.every != y.every { return "\(name)'s every" }
                if x.frames.count != y.frames.count {
                    return "\(name)'s frames, \(x.frames.count) against \(y.frames.count)"
                }
                if x.when != y.when { return "\(name)'s when" }
                if x.enter != y.enter || x.exit != y.exit || x.on != y.on || x.count != y.count {
                    return "\(name)'s enter, exit, on or count"
                }
                if x.emit != y.emit { return "\(name)'s emit" }
                if x.free != y.free { return "whether \(name) is free" }
                if x.cloud != y.cloud { return "\(name)'s cloud" }
                if x.tone != y.tone { return "\(name)'s tone" }
                if x.finishes != y.finishes { return "whether \(name) finishes" }
                if x.follows != y.follows { return "\(name)'s follows" }
                if x.frames != y.frames { return "\(name)'s frames" }
                return x.cloud != nil ? "the points of \(name)" : x.tone != nil ? "the tone cells of \(name)" : "the marks of \(name)"
            default:
                return "\(name), a field in one and a layer in the other"
            }
        }
        return "what it holds"
    }

    /// A frame's counts as the head holds them: `[shades, puts]`, or each tile's two in a density of several tiles.
    private static func counts(_ frame: GlyphFrame) -> [Int] {
        frame.tiles.isEmpty ? [frame.shades, frame.puts] : frame.tiles.flatMap { [$0.shades, $0.puts] }
    }

    /// Whether a layer's frames lie end to end over its cells, their tiles summing to their counts.
    private static func checkFrames(_ layer: GlyphLayer, density: Double, form: GlyphForm) throws {
        let what = density == 1 ? "" : " in density \(word(density))"
        var next = 0
        for frame in layer.frames {
            let tilesHold = frame.tiles.isEmpty
                || (frame.tiles.allSatisfy { $0.shades >= 0 && $0.puts >= 0 }
                    && frame.tiles.reduce(0) { $0 + $1.shades } == frame.shades
                    && frame.tiles.reduce(0) { $0 + $1.puts } == frame.puts)
            guard frame.first == next, frame.shades >= 0, frame.puts >= 0, tilesHold else {
                throw GlyphFileError("layer \(layer.name)\(what): its frames do not lie end to end from 0")
            }
            next += frame.cells
        }
        guard next * layer.recordBytes(for: form) == layer.cells.count else {
            throw GlyphFileError(
                "layer \(layer.name)\(what): its frames hold \(next) cells, its data \(layer.cells.count) bytes")
        }
    }

    private static func pack(_ data: Data, what: String) throws -> Data {
        guard !data.isEmpty else { return Data() }
        let source = [UInt8](data)
        var out = [UInt8](repeating: 0, count: source.count + source.count / 8 + 1024)
        let made = source.withUnsafeBufferPointer { from in
            out.withUnsafeMutableBufferPointer { into in
                compression_encode_buffer(into.baseAddress!, into.count, from.baseAddress!, from.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard made > 0 else { throw GlyphFileError("\(what): its \(what == "chars" ? "images" : "cells") did not pack") }
        return Data(out[0..<made])
    }

    /// A follow as the head holds it (R24): `of` a number's name, `{"pulse", "seconds"}` or `{"when"}`, `line` a list
    /// of `[at, value]`, and `inertia` only when it has one.
    private static func followObject(_ follow: GlyphFollow) -> [String: Any] {
        let of: Any = switch follow.of {
        case .number(let number): number.rawValue
        case .pulse(let event, let seconds): ["pulse": event, "seconds": seconds] as [String: Any]
        case .holds(let atoms): ["when": atoms]
        }
        var object: [String: Any] = ["of": of, "line": follow.line.map { [$0.at, $0.value] }]
        if follow.inertia != 0 { object["inertia"] = follow.inertia }
        return object
    }

    private static func headJSON(_ theme: GlyphTheme, denser: [GlyphTheme]) throws -> Data {
        var stack: [[String: Any]] = []
        var block = 0
        for (i, entry) in theme.stack.enumerated() {
            var object: [String: Any]
            switch entry {
            case .layer(let layer):
                try checkFrames(layer, density: 1, form: theme.canvas.form)
                object = [
                    "layer": layer.name, "kind": layer.kind.rawValue, "every": layer.every, "block": block,
                    "frames": layer.frames.map(counts),
                ]
                block += 1
                if !layer.free, layer.cloud == nil, !denser.isEmpty {
                    object["dense"] = try denser.map { other -> [[Int]] in
                        guard case .layer(let dense) = other.stack[i] else { return [] }
                        try checkFrames(dense, density: other.density, form: other.canvas.form)
                        return dense.frames.map(counts)
                    }
                    block += denser.count
                }
                for (key, value) in [
                    ("enter", layer.enter), ("exit", layer.exit), ("on", layer.on), ("count", layer.count),
                    ("either", layer.either),
                ] {
                    if let value { object[key] = value }
                }
                if let emit = layer.emit {
                    object["emit"] = ["strength": emit.strength, "reach": emit.reach.rawValue] as [String: Any]
                }
                if layer.free { object["free"] = true }
                // A clip that is not played to its end is written without `finishes`.
                if layer.finishes { object["finishes"] = true }
                // A layer that follows nothing is written without `follows`.
                if !layer.follows.isEmpty {
                    object["follows"] = layer.follows.map { follow -> [String: Any] in
                        var object = followObject(follow.follow)
                        object["what"] = follow.what.rawValue
                        return object
                    }
                }
                // A tone layer's step, and `lift` only for a lift (R2).
                if let tone = layer.tone {
                    var head: [String: Any] = ["step": tone.step]
                    if tone.lift { head["lift"] = true }
                    object["tone"] = head
                }
                if let cloud = layer.cloud {
                    var head: [String: Any] = [
                        "unit": cloud.unit, "eye": cloud.camera.eye, "look": cloud.camera.look, "fov": cloud.camera.fov,
                        "centre": cloud.camera.centre, "fog": cloud.fog, "sizeAt": cloud.sizeAt, "ambient": cloud.ambient,
                        "back": cloud.back, "lit": cloud.lit, "emitters": cloud.emitters,
                    ]
                    if let light = cloud.light { head["light"] = light }
                    // A cloud drawn as dots is written without `chars`; which characters is its points' (R1).
                    if cloud.chars { head["chars"] = true }
                    // A cloud in tone, and its front, are written only when it has them (R2).
                    if cloud.tone { head["tone"] = true }
                    if let front = cloud.front {
                        var object: [String: Any] = ["points": front.points, "lift": front.lift]
                        if let emit = front.emit {
                            object["emit"] = ["strength": emit.strength, "reach": emit.reach.rawValue] as [String: Any]
                        }
                        head["front"] = object
                    }
                    // A pivot and a ridden cloud are written only when the cloud has them.
                    if let pivot = cloud.pivot { head["pivot"] = pivot }
                    if let rides = cloud.rides { head["rides"] = rides }
                    switch cloud.camera.motion {
                    case nil: break
                    case .turn(let ticks, let pivot, let reverse)?:
                        head["motion"] = ["kind": "turn", "ticks": ticks, "pivot": pivot, "reverse": reverse] as [String: Any]
                    case .sway(let ticks, let degrees)?:
                        head["motion"] = ["kind": "sway", "ticks": ticks, "degrees": degrees] as [String: Any]
                    case .drift(let ticks, let along)?:
                        head["motion"] = ["kind": "drift", "ticks": ticks, "along": along] as [String: Any]
                    }
                    object["cloud"] = head
                }
            case .field(let name, let field, _, let follows):
                object = ["name": name]
                switch field {
                case .waves(let waves):
                    object["field"] = "waves@1"
                    var params: [String: Any] = [
                        "waves": waves.waves.map {
                            ["kx": $0.kx, "ky": $0.ky, "speed": $0.speed, "slope": $0.slope, "phase": $0.phase]
                        },
                        "caustic": waves.caustic, "live": waves.live, "shallow": waves.shallow,
                        "middle": waves.middle, "deep": waves.deep, "glint": waves.glint, "spark": waves.spark,
                        "dashBelow": waves.dashBelow,
                    ]
                    if let drops = waves.drops {
                        params["drops"] = [
                            "rate": drops.rate, "life": drops.life, "speed": drops.speed,
                            "wavelength": drops.wavelength, "strength": drops.strength,
                        ]
                    }
                    object["params"] = params
                case .tone(let tone):
                    object["field"] = "tone@1"
                    let from: Any = switch tone.from {
                    case .top: "top"
                    case .left: "left"
                    case .point(let column, let row): ["column": column, "row": row]
                    }
                    var params: [String: Any] = ["from": from, "length": tone.length]
                    // A field that writes tone holds its surface and tones in place of its ramp (R2); one that holds
                    // both is written as it is, for the reader to refuse.
                    if tone.toned == nil || !tone.ramp.isEmpty {
                        params["ramp"] = tone.ramp.map {
                            ["at": $0.at, "ink": $0.ink, "mark": $0.mark.rawValue, "size": $0.size]
                        }
                    }
                    if let toned = tone.toned {
                        params["surface"] = toned.surface
                        params["tones"] = toned.steps.map { [$0.at, $0.tone] }
                    }
                    object["params"] = params
                case .particles(let particles):
                    object["field"] = "particles@1"
                    var params: [String: Any] = [
                        "count": particles.count, "velocity": particles.velocity, "spread": particles.spread,
                        "life": particles.life, "mark": particles.mark.rawValue, "size": particles.size,
                        "ink": particles.ink, "over": particles.over,
                    ]
                    if let area = particles.area {
                        params["area"] = ["column": area.column, "row": area.row, "columns": area.columns, "rows": area.rows]
                    }
                    if let fade = particles.fade { params["fade"] = fade }
                    if let tail = particles.tail { params["tail"] = tail }
                    if let along = particles.along { params["along"] = along }
                    if let sway = particles.sway { params["sway"] = ["amount": sway.amount, "period": sway.period] }
                    if let free = particles.free {
                        var object: [String: Any] = [
                            "size": free.size, "sizeSpread": free.sizeSpread, "add": free.add, "weight": free.weight,
                        ]
                        if let glow = free.glow { object["glow"] = ["strength": glow.strength, "reach": glow.reach.rawValue] }
                        params["free"] = object
                    }
                    object["params"] = params
                }
                // Today's pair, and a follow a pair can say, keep today's six keys; any other follow is written as a
                // layer's is, with its param.
                if !follows.isEmpty {
                    object["follows"] = follows.map { follow -> [String: Any] in
                        guard let pair = follow.pair else {
                            var object = followObject(follow.effective)
                            object["param"] = follow.param
                            return object
                        }
                        return [
                            "of": pair.of.rawValue, "param": pair.param, "from": pair.from, "to": pair.to,
                            "low": pair.low, "high": pair.high,
                        ]
                    }
                }
            }
            if !entry.when.isEmpty { object["when"] = entry.when }
            stack.append(object)
        }
        // A 3 × 3 cell is the one a file without `cell` has, and is written without it. A strip canvas is written with
        // its anchor and without `form`, as before forms; a screen canvas with its form and no anchor. A focus is
        // written wherever there is one, so a strip canvas that has one is refused as it is read.
        var canvas: [String: Any] = ["columns": theme.canvas.columns, "rows": theme.canvas.rows]
        if theme.canvas.form == .strip {
            canvas["anchor"] = theme.canvas.anchor.rawValue
        } else {
            canvas["form"] = theme.canvas.form.rawValue
        }
        if let focus = theme.canvas.focus {
            guard focus.x.isFinite, focus.y.isFinite else {
                throw GlyphFileError("canvas: focus [\(focus.x), \(focus.y)] is not finite, and JSON cannot hold it")
            }
            canvas["focus"] = [focus.x, focus.y]
        }
        if theme.canvas.cell != .standard { canvas["cell"] = [theme.canvas.cell.width, theme.canvas.cell.height] }
        // The densities the file is given; `[1]`, the one a file without them has, is written without them.
        if !denser.isEmpty { canvas["densities"] = [1.0] + denser.map(\.density) }
        // A soft ground, the one a file without `ground` has, is written without it.
        if theme.canvas.ground != .soft { canvas["ground"] = theme.canvas.ground.rawValue }
        // A canvas without tone is written without `tone`.
        if let tone = theme.canvas.tone { canvas["tone"] = tone }
        var head: [String: Any] = [
            "format": format, "name": theme.name, "title": theme.title, "author": theme.author,
            "license": theme.license, "version": theme.version,
            "canvas": canvas,
            "rim": theme.rim.map { ["elevation": $0.elevation, "alpha": $0.alpha] },
            "inks": ["stops": theme.inks.stops.map {
                ["elevation": $0.elevation, "side": $0.side.rawValue, "colours": $0.colours.map(\.hex)] as [String: Any]
            }],
            "stack": stack,
        ]
        // A theme without characters is written without `chars`.
        if let chars = theme.chars { head["chars"] = chars.set }
        // A theme without events of its own is written without `events`, and one that sees the whole sky without `sky`.
        if !theme.events.isEmpty { head["events"] = theme.events.map { ["name": $0.name, "every": $0.every] as [String: Any] } }
        if theme.sky != 1 { head["sky"] = theme.sky }
        // A theme without materials is written without `materials`, and a material without a ground without `ground`.
        if !theme.materials.isEmpty {
            head["materials"] = theme.materials.map { material in
                var object: [String: Any] = ["among": material.among, "gain": material.gain, "dim": material.dim]
                if let ground = material.ground { object["ground"] = ground }
                return object
            }
        }
        // A theme without surfaces is written without `surfaces`, and each surface without the keys it leaves at their
        // defaults: a dither of 1, a grain of 1, Bayer's threshold and no takes (R2).
        if !theme.surfaces.isEmpty {
            head["surfaces"] = theme.surfaces.map { surface in
                var object: [String: Any] = ["ramp": surface.ramp]
                if surface.dither != 1 { object["dither"] = surface.dither }
                if surface.grain != 1 { object["grain"] = surface.grain }
                if surface.threshold != .bayer { object["threshold"] = surface.threshold.rawValue }
                if surface.takes != 0 { object["takes"] = surface.takes }
                if let lit = surface.lit { object["lit"] = lit }
                if let gloss = surface.gloss { object["gloss"] = ["strength": gloss.strength, "tightness": gloss.tightness] }
                if let emits = surface.emits {
                    object["emits"] = ["strength": emits.strength, "reach": emits.reach.rawValue] as [String: Any]
                }
                return object
            }
        }
        if let glow = theme.glow {
            var object: [String: Any] = ["haze": glow.haze]
            for reach in [GlyphReach.near, .wide] {
                if let spread = glow.spread(reach) { object[reach.rawValue] = ["reach": spread.reach, "gain": spread.gain] }
            }
            head["glow"] = object
        }
        guard JSONSerialization.isValidJSONObject(head) else {
            throw GlyphFileError("the head holds a number JSON cannot (not finite)")
        }
        return try JSONSerialization.data(withJSONObject: head, options: [.sortedKeys])
    }
}

// MARK: The head, read strictly

/// One JSON object of the head: every key it has must be one of `keys`, and each value is read as the model needs it.
private struct GlyphHead {
    let object: [String: Any]
    let at: String

    init(_ value: Any?, at: String, keys: Set<String>, open: Bool = false) throws {
        guard let object = value as? [String: Any] else { throw GlyphFileError("\(at) is not an object") }
        if !open, let unknown = object.keys.sorted().first(where: { !keys.contains($0) }) {
            throw GlyphFileError("\(at): unknown key \"\(unknown)\"")
        }
        self.object = object
        self.at = at
    }

    func has(_ key: String) -> Bool { object[key] != nil }

    private func value(_ key: String) throws -> Any {
        guard let value = object[key] else { throw GlyphFileError("\(at): \(key) is missing") }
        return value
    }

    private func number(_ any: Any, _ key: String) throws -> NSNumber {
        guard let number = any as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            throw GlyphFileError("\(at): \(key) is not a number")
        }
        return number
    }

    func string(_ key: String) throws -> String {
        guard let string = try value(key) as? String else { throw GlyphFileError("\(at): \(key) is not a string") }
        return string
    }

    func optionalString(_ key: String) throws -> String? { has(key) ? try string(key) : nil }

    func int(_ key: String) throws -> Int { try Self.int(number(value(key), key), at: "\(at): \(key)") }

    static func int(_ number: NSNumber, at: String) throws -> Int {
        let double = number.doubleValue
        guard double.rounded() == double, abs(double) <= 1e9 else { throw GlyphFileError("\(at) is not a whole number") }
        return Int(double)
    }

    func double(_ key: String) throws -> Double {
        let double = try number(value(key), key).doubleValue
        guard double.isFinite else { throw GlyphFileError("\(at): \(key) is not finite") }
        return double
    }

    func bool(_ key: String) throws -> Bool {
        guard let number = try value(key) as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            throw GlyphFileError("\(at): \(key) is not true or false")
        }
        return number.boolValue
    }

    func list(_ key: String) throws -> [Any] {
        guard let list = try value(key) as? [Any] else { throw GlyphFileError("\(at): \(key) is not a list") }
        return list
    }

    func doubles(_ key: String) throws -> [Double] {
        try list(key).enumerated().map { i, any in
            let double = try number(any, "\(key)[\(i)]").doubleValue
            guard double.isFinite else { throw GlyphFileError("\(at): \(key)[\(i)] is not finite") }
            return double
        }
    }

    func ints(_ key: String) throws -> [Int] {
        try list(key).enumerated().map { i, any in
            try Self.int(number(any, "\(key)[\(i)]"), at: "\(at): \(key)[\(i)]")
        }
    }

    func strings(_ key: String) throws -> [String] {
        try list(key).enumerated().map { i, any in
            guard let string = any as? String else { throw GlyphFileError("\(at): \(key)[\(i)] is not a string") }
            return string
        }
    }

    func object(_ key: String, keys: Set<String>) throws -> GlyphHead {
        try GlyphHead(value(key), at: "\(at): \(key)", keys: keys)
    }

    func objects(_ key: String, keys: Set<String>) throws -> [GlyphHead] {
        try list(key).enumerated().map { i, any in try GlyphHead(any, at: "\(at): \(key)[\(i)]", keys: keys) }
    }

    func choice<T: RawRepresentable>(_ key: String, _: T.Type) throws -> T where T.RawValue == String {
        let word = try string(key)
        guard let value = T(rawValue: word) else { throw GlyphFileError("\(at): \(key) \"\(word)\" is not one the engine has") }
        return value
    }

    func mark(_ key: String) throws -> GlyphMark {
        let number = try int(key)
        guard let mark = GlyphMark(rawValue: number) else {
            throw GlyphFileError("\(at): \(key) \(number) is not a mark the engine has")
        }
        return mark
    }
}

/// The theme as the head describes it at density 1 (a run's head at its own density), its layers' cells still empty,
/// and where each layer stands in the stack and in the blocks.
private struct GlyphShape {
    /// A layer: its stack index, its frames a density (one list for a shared layer and in a run), and its first block.
    struct Place {
        var entry: Int
        var shared: Bool
        var frames: [[GlyphFrame]]
        var first: Int

        /// The index of its block in density `j`.
        func block(_ j: Int) -> Int { first + (shared ? 0 : j) }
        /// Its frames in density `j`.
        func frames(_ j: Int) -> [GlyphFrame] { frames[shared ? 0 : j] }
        /// The cells its frames hold in density `j`.
        func cells(_ j: Int) -> Int { frames(j).reduce(0) { $0 + $1.cells } }
    }

    var theme: GlyphTheme
    var layers: [Place] = []
    /// The blocks the head's layers need.
    var blocks = 0
    /// The densities the head lists.
    var densities: [Double] = [1]

    /// The theme in density `j`: its cell layers' frames that density's, its cells still empty.
    func theme(at j: Int) -> GlyphTheme {
        var theme = theme
        if j > 0 { theme.density = densities[j] }
        for place in layers where !place.shared {
            guard case .layer(var layer) = theme.stack[place.entry] else { continue }
            layer.frames = place.frames(j)
            theme.stack[place.entry] = .layer(layer)
        }
        return theme
    }

    /// What the loops, clips and free layers draw a frame in density `j`: each one's largest frame, an `either`
    /// group's largest member's alone (R16). A tone layer's records are tone cells and count toward `toneCellsAFrame`.
    func cellsAFrame(_ j: Int) -> Int {
        drawn(j) { $0.cloud == nil && $0.tone == nil && ($0.free || $0.kind == .loop || $0.kind == .clip) }
    }

    /// What the loops and clips in tone draw a frame in density `j` as points: each one's largest frame, an `either`
    /// group's largest member's alone (R16).
    func toneCellsAFrame(_ j: Int) -> Int {
        drawn(j) { $0.cloud == nil && $0.tone != nil && ($0.kind == .loop || $0.kind == .clip) }
    }

    /// The largest frame in density `j` of each layer `counts` takes, summed over the stack's places.
    private func drawn(_ j: Int, _ counts: (GlyphLayer) -> Bool) -> Int {
        var largest: [Int: Int] = [:]
        for place in layers {
            guard case .layer(let layer) = theme.stack[place.entry], counts(layer) else { continue }
            largest[place.entry] = place.frames(j).map(\.cells).max() ?? 0
        }
        return GlyphCaps.largest(theme.places) { largest[$0] ?? 0 }
    }

    /// One frame's counts at a density of `tiles` tiles: `[shades, puts]` a tile, in order.
    static func frame(_ any: Any, tiles: Int, first: Int, at: String) throws -> GlyphFrame {
        guard let list = any as? [Any], list.count == 2 * tiles else {
            throw GlyphFileError(tiles == 1
                ? "\(at) is not [shades, puts]"
                : "\(at) is not [shades, puts] for each of its density's \(tiles) tiles")
        }
        var counts: [Int] = []
        for value in list {
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
                throw GlyphFileError("\(at) is not [shades, puts]")
            }
            let n = try GlyphHead.int(number, at: at)
            guard n >= 0 else { throw GlyphFileError("\(at) has a count under 0") }
            counts.append(n)
        }
        let parts = stride(from: 0, to: counts.count, by: 2).map { GlyphFrame.Tile(shades: counts[$0], puts: counts[$0 + 1]) }
        return GlyphFrame(
            first: first, shades: parts.reduce(0) { $0 + $1.shades }, puts: parts.reduce(0) { $0 + $1.puts },
            tiles: tiles == 1 ? [] : parts)
    }

    /// A layer's frames at `density`, each held to the density's cap on decoded bytes on a canvas of area factor
    /// `area`.
    static func frames(
        _ list: [Any], density: Double, area: Double, tiles: Int, recordBytes: Int, at named: String
    ) throws -> [GlyphFrame] {
        var frames: [GlyphFrame] = []
        var cells = 0
        let what = density == 1 ? "" : " in density \(GlyphFile.word(density))"
        for (f, any) in list.enumerated() {
            let frame = try frame(any, tiles: tiles, first: cells, at: "\(named): frame \(f)\(what)")
            frames.append(frame)
            cells += frame.cells
            let cap = GlyphCaps.decodedBytes(at: density, area: area)
            guard cells * recordBytes <= cap else {
                throw GlyphFileError(density == 1 && area == 1
                    ? "\(named): its frames hold more cells than 16 MiB"
                    : "\(named): its frames\(what) hold more cells than the \(cap) of the cap on decoded bytes"
                        + GlyphFile.onArea(area))
            }
        }
        return frames
    }

    /// A layer's `cloud` object, as the model holds it; the judge holds its numbers to their bounds.
    /// A follow of the head: its source, its line of `[at, value]` pairs of finite numbers, and its inertia, 0 when it
    /// has none. Its bounds are the judge's.
    static func follow(_ f: GlyphHead) throws -> GlyphFollow {
        let of: GlyphSource
        switch f.object["of"] {
        case let word as String:
            guard let number = GlyphNumber(rawValue: word) else {
                throw GlyphFileError("\(f.at): of \"\(word)\" is no number the engine knows")
            }
            of = .number(number)
        case let object as [String: Any] where object["pulse"] != nil:
            let pulse = try f.object("of", keys: ["pulse", "seconds"])
            of = .pulse(event: try pulse.string("pulse"), seconds: try pulse.double("seconds"))
        case let object as [String: Any] where object["when"] != nil:
            of = .holds(try f.object("of", keys: ["when"]).strings("when"))
        case nil: throw GlyphFileError("\(f.at): of is missing")
        default: throw GlyphFileError("\(f.at): of is neither a number's name, a pulse nor a when")
        }
        let line = try f.list("line").enumerated().map { k, pair -> GlyphFollowPoint in
            func finite(_ any: Any) -> Double? {
                guard let number = any as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                    number.doubleValue.isFinite
                else { return nil }
                return number.doubleValue
            }
            guard let pair = pair as? [Any], pair.count == 2, let at = finite(pair[0]), let value = finite(pair[1]) else {
                throw GlyphFileError("\(f.at): line[\(k)] is not a pair of numbers [at, value]")
            }
            return GlyphFollowPoint(at: at, value: value)
        }
        return GlyphFollow(of: of, line: line, inertia: f.has("inertia") ? try f.double("inertia") : 0)
    }

    static func cloud(_ c: GlyphHead) throws -> GlyphCloud {
        // Before materials a cloud wrote its own characters as an object; its theme is baked again to say them.
        if c.object["chars"] is [String: Any] {
            throw GlyphFileError(
                "\(c.at): chars is an object, a cloud's own characters, which a file no longer holds; bake the theme "
                    + "again, and its materials say them")
        }
        let chars = c.has("chars") ? try c.bool("chars") : false
        var motion: GlyphCloudMotion?
        if c.has("motion") {
            let m = try c.object("motion", keys: ["kind", "ticks", "pivot", "reverse", "degrees", "along"])
            let ticks = try m.int("ticks")
            let kind = try m.string("kind")
            let keys: Set<String>
            switch kind {
            case "turn": keys = ["kind", "ticks", "pivot", "reverse"]
            case "sway": keys = ["kind", "ticks", "degrees"]
            case "drift": keys = ["kind", "ticks", "along"]
            default: throw GlyphFileError("\(m.at): kind \"\(kind)\" is not a turn, a sway or a drift")
            }
            let strict = try GlyphHead(m.object, at: m.at, keys: keys)
            switch kind {
            case "turn": motion = .turn(ticks: ticks, pivot: try strict.doubles("pivot"), reverse: try strict.bool("reverse"))
            case "sway": motion = .sway(ticks: ticks, degrees: try strict.double("degrees"))
            default: motion = .drift(ticks: ticks, along: try strict.doubles("along"))
            }
        }
        return GlyphCloud(
            camera: GlyphCamera(
                eye: try c.doubles("eye"), look: try c.doubles("look"), fov: try c.double("fov"),
                centre: try c.doubles("centre"), motion: motion),
            unit: try c.double("unit"), fog: try c.doubles("fog"), sizeAt: try c.double("sizeAt"),
            light: c.has("light") ? try c.doubles("light") : nil, ambient: try c.double("ambient"),
            back: try c.double("back"), lit: try c.double("lit"), emitters: try c.int("emitters"), chars: chars,
            tone: c.has("tone") ? try c.bool("tone") : false,
            front: c.has("front") ? try {
                let f = try c.object("front", keys: ["points", "lift", "emit"])
                return GlyphFront(
                    points: try f.int("points"), lift: try f.double("lift"),
                    emit: f.has("emit") ? try {
                        let e = try f.object("emit", keys: ["strength", "reach"])
                        return GlyphEmit(strength: try e.double("strength"), reach: try e.choice("reach", GlyphReach.self))
                    }() : nil)
            }() : nil,
            pivot: c.has("pivot") ? try c.doubles("pivot") : nil, rides: try c.optionalString("rides"))
    }

    /// A file's head (`run` false), which lists every density and names none, or a run's, which may name the one
    /// density its frames are in.
    init(_ json: [String: Any], run: Bool) throws {
        let head = try GlyphHead(json, at: "head", keys: [
            "format", "name", "title", "author", "license", "version", "canvas", "rim", "inks", "stack", "glow", "density",
            "chars", "materials", "surfaces", "events", "sky", "forms",
        ])
        // The forms the source declared, which tell the bake what else to run: a run's head alone carries them, and
        // the theme itself is the one form the run built.
        if head.has("forms") {
            guard run else {
                throw GlyphFileError("head: forms belongs in a run's head; a file holds each of its forms as a part")
            }
            _ = try head.strings("forms")
        }
        var glow: GlyphGlow?
        if head.has("glow") {
            let g = try head.object("glow", keys: ["near", "wide", "haze"])
            func spread(_ key: String) throws -> GlyphGlow.Spread? {
                guard g.has(key) else { return nil }
                let s = try g.object(key, keys: ["reach", "gain"])
                return .init(reach: try s.double("reach"), gain: try s.double("gain"))
            }
            glow = GlyphGlow(near: try spread("near"), wide: try spread("wide"), haze: g.has("haze") ? try g.double("haze") : 0)
        }
        let canvas = try head.object(
            "canvas", keys: ["columns", "rows", "anchor", "cell", "densities", "ground", "tone", "form", "focus"])
        let columns = try canvas.int("columns"), rows = try canvas.int("rows")
        // A strip canvas keeps to its anchor and has no focus; a screen canvas rests on its focus and has no anchor.
        let form = canvas.has("form") ? try canvas.choice("form", GlyphForm.self) : .strip
        try GlyphFile.checkCanvas(columns: columns, rows: rows, form: form)
        let anchor: GlyphCanvas.Anchor, focus: GlyphFocus?
        switch form {
        case .strip:
            if canvas.has("focus") {
                throw GlyphFileError("\(canvas.at): focus, and only a screen canvas has a focus; a strip canvas keeps to its anchor")
            }
            anchor = try canvas.choice("anchor", GlyphCanvas.Anchor.self)
            focus = nil
        case .screen:
            if canvas.has("anchor") {
                throw GlyphFileError("\(canvas.at): anchor, and a screen canvas has none; it rests on its focus")
            }
            guard canvas.has("focus") else {
                throw GlyphFileError("\(canvas.at): focus is missing; a screen canvas says where its eye rests")
            }
            let point = try canvas.doubles("focus")
            guard point.count == 2 else {
                throw GlyphFileError("\(canvas.at): focus is \(point.count) numbers, it must be 2 (its x and y)")
            }
            anchor = .bottom
            focus = GlyphFocus(x: point[0], y: point[1])
        }
        let area = GlyphCaps.area(of: GlyphCanvas(columns: columns, rows: rows, anchor: anchor, form: form))
        let densities = canvas.has("densities") ? try canvas.doubles("densities") : [1]
        if let problem = GlyphFile.densityProblem(densities, columns: columns, rows: rows) {
            throw GlyphFileError(problem)
        }
        var density = 1.0
        if head.has("density") {
            guard run else {
                throw GlyphFileError(
                    "head: density belongs in a run's head; a file's head lists its densities in canvas and names none")
            }
            density = try head.double("density")
            guard let listed = densities.first(where: { GlyphFile.same($0, density) }) else {
                throw GlyphFileError("head: density \(GlyphFile.word(density)) is not one of the canvas's densities")
            }
            density = listed
        }
        // The densities whose frames the head holds: a file's every one, a run's its own.
        let held = run ? [density] : densities
        let tiles = held.map {
            GlyphTiles.count(
                columns: GlyphCanvas(columns: columns, rows: rows, anchor: .top).columns(at: $0),
                rows: GlyphCanvas(columns: columns, rows: rows, anchor: .top).rows(at: $0))
        }
        var cell = GlyphCellSize.standard
        if canvas.has("cell") {
            let sides = try canvas.ints("cell")
            guard sides.count == 2 else {
                throw GlyphFileError("\(canvas.at): cell is \(sides.count) numbers, it must be 2 (its width and height)")
            }
            cell = GlyphCellSize(width: sides[0], height: sides[1])
        }
        let rim = try head.objects("rim", keys: ["elevation", "alpha"]).map {
            RimStop(elevation: try $0.double("elevation"), alpha: try $0.double("alpha"))
        }
        let inks = try head.object("inks", keys: ["stops"])
        let stops = try inks.objects("stops", keys: ["elevation", "side", "colours"]).map { stop in
            let colours = try stop.strings("colours")
            guard colours.count <= GlyphCaps.inks else {
                throw GlyphFileError("\(stop.at): \(colours.count) colours, over \(GlyphCaps.inks)")
            }
            return GlyphInks.Stop(
                elevation: try stop.double("elevation"), side: try stop.choice("side", GlyphInks.Side.self),
                colours: try colours.map { hex in
                    guard hex.count == 7, let rgb = RGB(hex: hex) else {
                        throw GlyphFileError("\(stop.at): colour \"\(hex)\" is not #rrggbb")
                    }
                    return rgb
                })
        }
        let entries = try head.list("stack")
        // A group's members take one place together (R16); an `either` that is not a name is refused with its entry.
        let places = GlyphTheme.places(of: entries.map { ($0 as? [String: Any])?["either"] as? String }).count
        guard places <= GlyphCaps.stack else {
            throw GlyphFileError("stack: \(places) places, over \(GlyphCaps.stack)")
        }
        var stack: [GlyphEntry] = []
        var layers: [Place] = []
        var blocks = 0
        for (i, any) in entries.enumerated() {
            let at = "stack[\(i)]"
            guard let object = any as? [String: Any] else { throw GlyphFileError("\(at) is not an object") }
            if object["layer"] != nil {
                let entry = try GlyphHead(object, at: at, keys: [
                    "layer", "kind", "every", "frames", "block", "when", "enter", "exit", "on", "count", "emit", "free", "cloud",
                    "dense", "tone", "either", "finishes", "follows",
                ])
                let cloud = entry.has("cloud") ? try Self.cloud(entry.object("cloud", keys: [
                    "unit", "eye", "look", "fov", "centre", "motion", "fog", "sizeAt", "light", "ambient", "back", "lit",
                    "emitters", "chars", "tone", "front", "pivot", "rides",
                ])) : nil
                let free = entry.has("free") ? try entry.bool("free") : false
                var tone: GlyphToneLayer?
                if entry.has("tone") {
                    let t = try entry.object("tone", keys: ["step", "lift"])
                    tone = GlyphToneLayer(step: try t.int("step"), lift: t.has("lift") ? try t.bool("lift") : false)
                    // A tone layer's records are tone cells: one that says it is a cloud or free is refused here, before
                    // its block is measured in another kind's records.
                    guard cloud == nil else {
                        throw GlyphFileError("\(at): a tone layer is not a cloud; a cloud in tone says so in its cloud")
                    }
                    guard !free else { throw GlyphFileError("\(at): a tone layer is not free") }
                }
                let recordBytes = cloud != nil ? GlyphCloudPoint.bytes : tone != nil ? GlyphToneCell.recordBytes
                    : free ? GlyphFreeMark.bytes(for: form) : GlyphCell.bytes
                var emit: GlyphEmit?
                if entry.has("emit") {
                    let e = try entry.object("emit", keys: ["strength", "reach"])
                    emit = GlyphEmit(strength: try e.double("strength"), reach: try e.choice("reach", GlyphReach.self))
                }
                let name = try entry.string("layer")
                let named = "\(at) (\(name))"
                guard try entry.int("block") == blocks else {
                    throw GlyphFileError(
                        "\(named): block \(try entry.int("block")), the layers' blocks go in stack order from 0, a cell "
                            + "layer's one a density")
                }
                // A free layer and a cloud are the same in every density; a cell layer's cells and a tone layer's are a
                // density's. A tone layer has no tiles (R1).
                let shared = free || cloud != nil
                let tiled = !shared && tone == nil
                let frames = try Self.frames(
                    entry.list("frames"), density: held[0], area: area, tiles: tiled ? tiles[0] : 1,
                    recordBytes: recordBytes, at: named)
                var all = [frames]
                if shared {
                    if entry.has("dense") {
                        throw GlyphFileError(
                            "\(named): \(cloud != nil ? "a cloud" : "a free layer") has no dense; it is the same in every density")
                    }
                } else if run {
                    if entry.has("dense") {
                        throw GlyphFileError("\(named): dense belongs in a file's head; a run's head holds one density")
                    }
                } else if held.count > 1 || entry.has("dense") {
                    guard entry.has("dense") else {
                        throw GlyphFileError("\(named): dense is missing; a cell layer has a table for each density past 1")
                    }
                    let dense = try entry.list("dense")
                    guard dense.count == held.count - 1 else {
                        throw GlyphFileError(
                            "\(named): dense has \(dense.count) tables, the densities past 1 are \(held.count - 1)")
                    }
                    for (j, any) in dense.enumerated() {
                        let d = held[j + 1]
                        guard let table = any as? [Any] else {
                            throw GlyphFileError("\(named): dense's table for density \(GlyphFile.word(d)) is not a list")
                        }
                        guard table.count == frames.count else {
                            throw GlyphFileError(
                                "\(named): dense's table for density \(GlyphFile.word(d)) has \(table.count) frames, "
                                    + "its frames are \(frames.count)")
                        }
                        all.append(try Self.frames(
                            table, density: d, area: area, tiles: tiled ? tiles[j + 1] : 1, recordBytes: recordBytes,
                            at: named))
                    }
                }
                layers.append(Place(entry: stack.count, shared: shared, frames: all, first: blocks))
                blocks += shared || run ? 1 : held.count
                stack.append(.layer(GlyphLayer(
                    name: name, kind: try entry.choice("kind", GlyphLayer.Kind.self), every: try entry.int("every"),
                    frames: frames, cells: Data(), when: entry.has("when") ? try entry.strings("when") : [],
                    enter: try entry.optionalString("enter"), exit: try entry.optionalString("exit"),
                    on: try entry.optionalString("on"), count: try entry.optionalString("count"), emit: emit, free: free, cloud: cloud,
                    tone: tone, either: try entry.optionalString("either"),
                    finishes: entry.has("finishes") ? try entry.bool("finishes") : false,
                    follows: entry.has("follows")
                        ? try entry.objects("follows", keys: ["what", "of", "line", "inertia"]).map {
                            GlyphLayerFollow(what: try $0.choice("what", GlyphFollowTarget.self), follow: try Self.follow($0))
                        } : [])))
            } else if object["field"] != nil {
                let entry = try GlyphHead(object, at: at, keys: ["field", "name", "params", "when", "follows"])
                let name = try entry.string("name")
                let named = "\(at) (\(name))"
                let kind = try entry.string("field")
                let field: GlyphField
                switch kind {
                case "waves@1":
                    let p = try entry.object("params", keys: [
                        "waves", "caustic", "live", "shallow", "middle", "deep", "glint", "spark", "dashBelow", "drops",
                    ])
                    let waves = try p.list("waves")
                    guard waves.count <= GlyphCaps.waves else {
                        throw GlyphFileError("\(named): \(waves.count) waves, over \(GlyphCaps.waves)")
                    }
                    let caustic = try p.doubles("caustic")
                    guard caustic.count == 4 else {
                        throw GlyphFileError("\(named): a caustic of \(caustic.count) numbers, it must be 4")
                    }
                    field = .waves(GlyphWaves(
                        waves: try p.objects("waves", keys: ["kx", "ky", "speed", "slope", "phase"]).map {
                            .init(kx: try $0.double("kx"), ky: try $0.double("ky"), speed: try $0.double("speed"),
                                  slope: try $0.double("slope"), phase: try $0.double("phase"))
                        },
                        caustic: caustic, live: try p.double("live"), shallow: try p.int("shallow"),
                        middle: try p.int("middle"), deep: try p.int("deep"), glint: try p.int("glint"),
                        spark: try p.double("spark"), dashBelow: try p.double("dashBelow"),
                        drops: p.has("drops") ? try {
                            let d = try p.object("drops", keys: ["rate", "life", "speed", "wavelength", "strength"])
                            return .init(
                                rate: try d.double("rate"), life: try d.double("life"), speed: try d.double("speed"),
                                wavelength: try d.double("wavelength"), strength: try d.double("strength"))
                        }() : nil))
                case "tone@1":
                    let p = try entry.object("params", keys: ["from", "length", "ramp", "surface", "tones"])
                    let from: GlyphTone.From
                    switch p.object["from"] {
                    case let word as String where word == "top": from = .top
                    case let word as String where word == "left": from = .left
                    case let word as String: throw GlyphFileError("\(named): from \"\(word)\" is not top, left or a point")
                    default:
                        let point = try p.object("from", keys: ["column", "row"])
                        from = .point(column: try point.int("column"), row: try point.int("row"))
                    }
                    // A field that writes tone has a surface and tones in place of its ramp (R2).
                    let tones = p.has("tones") || p.has("surface")
                    var steps: [GlyphTone.Step] = []
                    if !tones || p.has("ramp") {
                        let ramp = try p.list("ramp")
                        guard ramp.count <= GlyphCaps.rampSteps else {
                            throw GlyphFileError("\(named): a ramp of \(ramp.count) steps, over \(GlyphCaps.rampSteps)")
                        }
                        steps = try p.objects("ramp", keys: ["at", "ink", "mark", "size"]).map {
                            .init(at: try $0.double("at"), ink: try $0.int("ink"), mark: try $0.mark("mark"),
                                  size: try $0.int("size"))
                        }
                    }
                    var toned: GlyphTone.Toned?
                    if tones {
                        let list = try p.list("tones")
                        guard list.count <= GlyphCaps.rampSteps else {
                            throw GlyphFileError("\(named): \(list.count) tones, over \(GlyphCaps.rampSteps)")
                        }
                        toned = GlyphTone.Toned(
                            surface: try p.int("surface"),
                            steps: try list.enumerated().map { k, pair in
                                // A number that is not true or false, and finite.
                                func finite(_ any: Any) -> Double? {
                                    guard let number = any as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                                        number.doubleValue.isFinite
                                    else { return nil }
                                    return number.doubleValue
                                }
                                guard let pair = pair as? [Any], pair.count == 2, let at = finite(pair[0]),
                                    let tone = finite(pair[1])
                                else {
                                    throw GlyphFileError("\(named): tones[\(k)] is not a pair of numbers [at, tone]")
                                }
                                return .init(at: at, tone: tone)
                            })
                    }
                    field = .tone(GlyphTone(from: from, length: try p.double("length"), ramp: steps, toned: toned))
                case "particles@1":
                    let p = try entry.object("params", keys: [
                        "count", "area", "velocity", "spread", "life", "mark", "size", "ink", "over", "fade", "tail",
                        "along", "sway", "free",
                    ])
                    var area: GlyphParticles.Area?
                    if p.has("area") {
                        let a = try p.object("area", keys: ["column", "row", "columns", "rows"])
                        area = .init(column: try a.int("column"), row: try a.int("row"), columns: try a.int("columns"),
                                     rows: try a.int("rows"))
                    }
                    let velocity = try p.doubles("velocity")
                    guard velocity.count == 2 else {
                        throw GlyphFileError("\(named): a velocity of \(velocity.count) numbers, it must be 2 (x and y)")
                    }
                    field = .particles(GlyphParticles(
                        count: try p.int("count"), area: area, velocity: velocity, spread: try p.double("spread"),
                        life: try p.double("life"), mark: try p.mark("mark"), size: try p.int("size"),
                        ink: try p.int("ink"), over: try p.bool("over"),
                        fade: p.has("fade") ? try p.doubles("fade") : nil,
                        tail: p.has("tail") ? try p.int("tail") : nil,
                        along: p.has("along") ? try p.bool("along") : nil,
                        sway: p.has("sway") ? try {
                            let sway = try p.object("sway", keys: ["amount", "period"])
                            return .init(amount: try sway.double("amount"), period: try sway.double("period"))
                        }() : nil,
                        free: p.has("free") ? try {
                            let free = try p.object("free", keys: ["size", "sizeSpread", "add", "weight", "glow"])
                            return .init(
                                size: try free.double("size"), sizeSpread: try free.double("sizeSpread"),
                                add: try free.bool("add"), weight: try free.int("weight"),
                                glow: free.has("glow") ? try {
                                    let glow = try free.object("glow", keys: ["strength", "reach"])
                                    return GlyphEmit(
                                        strength: try glow.double("strength"), reach: try glow.choice("reach", GlyphReach.self))
                                }() : nil)
                        }() : nil))
                default:
                    throw GlyphFileError("\(named): field \"\(kind)\" is not one the engine has")
                }
                // A follow with a line is of any source (R24); one without is today's pair.
                let follows = entry.has("follows")
                    ? try entry.list("follows").enumerated().map { k, any -> GlyphFollows in
                        let place = "\(named): follows[\(k)]"
                        if let object = any as? [String: Any], object["line"] != nil {
                            let f = try GlyphHead(object, at: place, keys: ["param", "of", "line", "inertia"])
                            return GlyphFollows(param: try f.string("param"), follow: try Self.follow(f))
                        }
                        let f = try GlyphHead(any, at: place, keys: ["of", "param", "from", "to", "low", "high"])
                        return GlyphFollows(
                            of: try f.choice("of", GlyphFollows.Of.self), param: try f.string("param"),
                            from: try f.double("from"), to: try f.double("to"), low: try f.double("low"),
                            high: try f.double("high"))
                    } : []
                stack.append(.field(
                    name: name, field, when: entry.has("when") ? try entry.strings("when") : [], follows: follows))
            } else {
                throw GlyphFileError("\(at) is neither a layer nor a field")
            }
        }
        // The characters' images are the last block, after every layer's, once for all densities (R4).
        var chars: GlyphChars?
        if head.has("chars") {
            let set = try head.string("chars")
            if let problem = GlyphChars.problem(set) { throw GlyphFileError(problem) }
            chars = GlyphChars(set: set, images: Data())
            blocks += 1
        }
        let materials = head.has("materials")
            ? try head.objects("materials", keys: ["among", "gain", "dim", "ground"]).map {
                GlyphMaterial(
                    among: try $0.ints("among"), gain: try $0.double("gain"), dim: try $0.double("dim"),
                    ground: $0.has("ground") ? try $0.int("ground") : nil)
            } : []
        let surfaces = head.has("surfaces")
            ? try head.objects("surfaces", keys: [
                "ramp", "dither", "grain", "threshold", "takes", "lit", "gloss", "emits",
            ]).map { s in
                GlyphSurface(
                    ramp: try s.ints("ramp"), dither: s.has("dither") ? try s.double("dither") : 1,
                    grain: s.has("grain") ? try s.double("grain") : 1,
                    threshold: s.has("threshold") ? try s.choice("threshold", GlyphSurface.Threshold.self) : .bayer,
                    takes: s.has("takes") ? try s.double("takes") : 0, lit: s.has("lit") ? try s.ints("lit") : nil,
                    gloss: s.has("gloss") ? try {
                        let g = try s.object("gloss", keys: ["strength", "tightness"])
                        return GlyphSurface.Gloss(strength: try g.double("strength"), tightness: try g.double("tightness"))
                    }() : nil,
                    emits: s.has("emits") ? try {
                        let e = try s.object("emits", keys: ["strength", "reach"])
                        return GlyphEmit(strength: try e.double("strength"), reach: try e.choice("reach", GlyphReach.self))
                    }() : nil)
            } : []
        self.layers = layers
        self.blocks = blocks
        self.densities = densities
        theme = GlyphTheme(
            name: try head.string("name"), title: try head.string("title"), author: try head.string("author"),
            license: try head.string("license"), version: try head.string("version"),
            canvas: GlyphCanvas(
                columns: columns, rows: rows, anchor: anchor, cell: cell, densities: densities,
                ground: canvas.has("ground") ? try canvas.choice("ground", GlyphCanvas.Ground.self) : .soft,
                tone: canvas.has("tone") ? try canvas.int("tone") : nil, form: form, focus: focus),
            rim: rim, inks: GlyphInks(stops: stops), stack: stack, glow: glow, density: held[0], chars: chars,
            materials: materials, surfaces: surfaces,
            events: head.has("events")
                ? try head.objects("events", keys: ["name", "every"]).map {
                    GlyphTimedEvent(name: try $0.string("name"), every: try $0.double("every"))
                } : [],
            sky: head.has("sky") ? try head.double("sky") : 1)
    }

    /// The index of the characters' block, if the head has characters.
    var charsBlock: Int? { theme.chars == nil ? nil : blocks - 1 }
}
