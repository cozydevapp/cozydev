import CozyCore
import CryptoKit
import Foundation

/// Turns a glyph theme's folder (a manifest whose kind is "glyphs") into its file of format 2: runs cozy.js and the
/// theme's sources once in the locked sandbox, calls generate({seed: 1}), whose result is what `g.doc()` returns (the
/// head, and each layer's cells as bytes), judges it as the reader does, writes the file, and reads it back.
public enum GlyphBake {
    /// Bakes <folder> to <folder>/<name>.scene.bin (format 2), or to `out`, with its source map beside it
    /// (`SourceMap`, each layer's and field's rows as "layer:<name>" and "field:<name>"). A bake with values writes
    /// only to an `out` outside the folder, as `Bake` does.
    ///
    /// The source runs once a density (R4): first at 1, which gives the theme's list, then at each further density, its
    /// budget scaled by the density's square. `densities` keeps to those named (1 always among them; nil for every
    /// density the theme lists), and the file's canvas lists the densities it holds. Runs that differ in what the file
    /// holds once are refused with a line naming what differs. The source map is the first run's. With `shown`, a
    /// window's desired scale, the density it shows is kept too (`app start`, R5). A theme that asks for characters is
    /// run as R5 has it (`asking`), and its characters are drawn from the tool's font.
    public static func bake(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], out: URL? = nil,
        densities: [Double]? = nil, shown: Double? = nil
    ) throws -> BakeReport {
        try bake(
            folder: folder, budget: budget, values: values, out: out, densities: densities, shown: shown,
            draw: GlyphCharDraw.images)
    }

    /// The bake with the characters' images drawn by `draw` (the set, density 1's cell), as a test makes them by hand.
    static func bake(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], out: URL? = nil,
        densities: [Double]? = nil, shown: Double? = nil, draw: (String, GlyphCellSize) throws -> Data
    ) throws -> BakeReport {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValues(values, out: out, folder: folder)
        let (run, themes, listed) = try whole(
            folder: folder, manifest: manifest, budget: budget, values: values, densities: densities, shown: shown,
            draw: draw)
        let theme = themes[0], denser = Array(themes.dropFirst())
        let kept = theme.canvas.densities
        let data: Data
        do {
            data = try GlyphFile.write(theme, denser: denser)
            // The file is read back as the app reads it, so what it refuses is refused here.
            for one in [theme] + denser {
                guard try GlyphFile.read(data, density: one.density) == one else {
                    throw BakeError.glyphs(
                        "the file read back at density \(GlyphFile.word(one.density)) is not the theme that was baked")
                }
            }
        } catch let error as GlyphFileError {
            throw BakeError.glyphs(error.description)
        }
        let map = try SourceMap.baked(rows: run.rows, scene: data, sources: run.sources)
        let output = out ?? folder.appendingPathComponent("\(manifest.name).scene.bin")
        do {
            try data.write(to: output, options: .atomic)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(map).write(to: SourceMap.url(forScene: output), options: .atomic)
        } catch {
            throw BakeError.manifest("cannot write \(output.path) and its map: \(error.localizedDescription)")
        }
        let caps = Self.caps(of: themes, fileBytes: data.count)
        return BakeReport(
            outputPath: output.path, ticks: run.ticks, heapPeak: run.heapPeak, bytes: data.count, caps: caps,
            densities: kept, listed: listed)
    }

    /// The theme whole, every frame of it, once a density it keeps (R4), density 1 first: what a bake writes, and what
    /// `check` judges. `densities` keeps to those named (1 always among them; nil for every density the theme lists),
    /// and each theme's canvas lists the densities kept.
    static func themes(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], densities: [Double]? = nil
    ) throws -> [GlyphTheme] {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        return try whole(
            folder: folder, manifest: manifest, budget: budget, values: values, densities: densities, shown: nil,
            draw: GlyphCharDraw.images).themes
    }

    /// The caps of the whole file and density 1, then the rows each further density has of its own.
    static func caps(of themes: [GlyphTheme], fileBytes: Int) -> [CapUse] {
        guard let first = themes.first else { return [] }
        var caps = GlyphCaps.use(of: first, fileBytes: fileBytes)
        for dense in themes.dropFirst() {
            let named = Set(caps.map(\.name))
            caps += GlyphCaps.use(of: dense, fileBytes: fileBytes).filter { !named.contains($0.name) }
        }
        return caps
    }

    /// The first run, at density 1 (twice for a theme that asks for characters, R5), then one run a further density
    /// kept, each given the same characters, each judged; the theme's own list beside.
    private static func whole(
        folder: URL, manifest: Bake.Manifest, budget: JSBudget, values: [String: String], densities: [Double]?,
        shown: Double?, draw: (String, GlyphCellSize) throws -> Data
    ) throws -> (run: Run, themes: [GlyphTheme], listed: [Double]) {
        let (run, given) = try asking(draw: draw) { chars in
            try self.run(
                folder: folder, manifest: manifest, budget: budget, values: values, loopTicks: nil, wanted: 1, chars: chars)
        }
        var theme = try judged(run, given: given)
        let listed = theme.canvas.densities
        let kept = try chosen(
            densities.map { named in named + (shown.map { [GlyphFit.density(desired: $0, of: listed)] } ?? []) }, of: listed)
        theme.canvas.densities = kept
        var themes = [theme]
        for d in kept.dropFirst() {
            let denser = try knowing(given) { chars in
                try self.run(
                    folder: folder, manifest: manifest, budget: budget.scaled(by: d * d), values: values, loopTicks: nil,
                    wanted: d, chars: chars)
            }
            var dense = try judged(denser, given: given)
            guard GlyphFile.same(dense.density, d) else {
                throw BakeError.glyphs(
                    "the run for density \(GlyphFile.word(d)) built density \(GlyphFile.word(dense.density))")
            }
            dense.canvas.densities = kept
            themes.append(dense)
        }
        return (run, themes, listed)
    }

    /// The densities a bake keeps of those the theme lists: all of them for nil, else those named and 1; a named one
    /// the theme does not list is refused.
    static func chosen(_ named: [Double]?, of listed: [Double]) throws -> [Double] {
        guard let named else { return listed }
        for d in named where !listed.contains(where: { GlyphFile.same($0, d) }) {
            throw BakeError.glyphs(
                "density \(GlyphFile.word(d)) is not one of the theme's, which are "
                    + listed.map(GlyphFile.word).joined(separator: ", "))
        }
        return listed.enumerated().filter { i, d in i == 0 || named.contains { GlyphFile.same($0, d) } }.map(\.element)
    }

    /// The densities `--densities` names: "all" (nil, every density the theme lists) or numbers split by commas.
    public static func densities(_ text: String) throws -> [Double]? {
        if text == "all" { return nil }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.filter(\.isFinite)
        guard !parts.isEmpty, numbers.count == parts.count else {
            throw BakeError.manifest("--densities is all or a list of densities split by commas, like 1,1.5; not \(text)")
        }
        return numbers
    }

    /// The theme in memory, from one run at the density `wanted` picks (the densest the theme lists not over it, as
    /// `GlyphFit.density` picks), its budget scaled by the square of `wanted` held to 1...4. With `loopTicks`, a loop's
    /// draw function is called only for the frames those ticks show (`GlyphPlayer.loopFrame`) and its other frames are
    /// empty; stills, parts and clips are always whole. A theme that asks for characters is run twice (R5). For a
    /// picture, never for a file that ships.
    public static func theme(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1
    ) throws -> GlyphTheme {
        try theme(folder: folder, values: values, loopTicks: loopTicks, wanted: wanted, draw: GlyphCharDraw.images)
    }

    /// The theme for a picture with the characters' images drawn by `draw`, as a test makes them by hand.
    static func theme(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1,
        draw: (String, GlyphCellSize) throws -> Data
    ) throws -> GlyphTheme {
        try mapped(folder: folder, values: values, loopTicks: loopTicks, wanted: wanted, draw: draw).theme
    }

    /// The theme for a picture as `theme` gives it, with the source rows its layers and fields were made on (the map a
    /// bake writes beside its file, here with no file: its scene digest is empty).
    static func mapped(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1,
        draw: (String, GlyphCellSize) throws -> Data = GlyphCharDraw.images
    ) throws -> (theme: GlyphTheme, map: SourceMap) {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        let w = wanted.isFinite ? min(max(wanted, 1), GlyphCaps.densest) : 1
        let (run, given) = try asking(draw: draw) { chars in
            try self.run(
                folder: folder, manifest: manifest, budget: JSBudget.glyphs.scaled(by: w * w), values: values,
                loopTicks: loopTicks, wanted: wanted.isFinite ? wanted : 1, chars: chars)
        }
        return (try judged(run, given: given), try SourceMap.baked(rows: run.rows, scene: Data(), sources: run.sources))
    }

    // MARK: Characters (R5)

    /// What a theme's source asked for and was given: the characters drawn, and the constant `COZY_GLYPH_CHARS` that
    /// tells a run of the source what they are, `{asked, set, cell, shapes, covers}` (`asked` is the ask's set, null
    /// for the standard characters; the shapes and covers are `GlyphChars`' of the images drawn).
    struct Given {
        var chars: GlyphChars
        var constant: String
    }

    /// What begins the message of the error a source throws to ask for its characters; JSON follows it,
    /// `{"set": <string or null>, "cell": [w, h]}`.
    static let marker = "COZY_WANTS_CHARS "

    /// The source run as R5 has it: once without characters; if that run asks for them, the ask held to the bounds a
    /// file's `chars` and cell have, the images drawn by `draw`, and the source run again with them. An ask in that
    /// second run is refused. A theme that asks for nothing is run once, and given nothing.
    private static func asking(
        draw: (String, GlyphCellSize) throws -> Data, _ attempt: (String?) throws -> Run
    ) throws -> (run: Run, given: Given?) {
        let ask: Substring
        do {
            return (try attempt(nil), nil)
        } catch BakeError.script(.exception(let message)) {
            guard let found = asked(in: message) else { throw BakeError.script(.exception(message)) }
            ask = found
        }
        let (set, cell) = try held(ask)
        let drawn = set ?? GlyphCharDraw.standard
        let images = try draw(drawn, cell)
        if let problem = GlyphChars.imagesProblem(images.count, count: drawn.unicodeScalars.count, cell: cell) {
            throw BakeError.glyphs(problem)
        }
        let chars = GlyphChars(set: drawn, images: images)
        let fields: [String: Any] = [
            "asked": set.map { $0 as Any } ?? NSNull(), "set": drawn, "cell": [cell.width, cell.height],
            "shapes": chars.shapes(cell: cell), "covers": chars.covers(cell: cell),
        ]
        let constant = String(decoding: try JSONSerialization.data(withJSONObject: fields), as: UTF8.self)
        let given = Given(chars: chars, constant: constant)
        return (try knowing(given, attempt), given)
    }

    /// A run of the source given the characters it asked for (or none), in which an ask is refused.
    private static func knowing(_ given: Given?, _ attempt: (String?) throws -> Run) throws -> Run {
        do {
            return try attempt(given?.constant)
        } catch BakeError.script(.exception(let message)) {
            guard let ask = asked(in: message) else { throw BakeError.script(.exception(message)) }
            guard let given else {
                throw BakeError.glyphs(
                    "chars: the source asked for characters (\(excerpt(ask))) in a later density's run, and for none in "
                        + "density 1's; a theme asks for the same characters in every run")
            }
            throw BakeError.glyphs(
                "chars: the source asked for characters again (\(excerpt(ask))) once it had "
                    + "\(Printable.quoted(given.chars.set)); a theme asks for one set of characters in one cell, the same in "
                    + "every run")
        }
    }

    /// A text a line quotes, its first 80 characters.
    private static func excerpt<S: StringProtocol>(_ text: S) -> String {
        Printable.quoted(text.count > 80 ? String(text.prefix(80)) + "…" : String(text))
    }

    /// The JSON of the ask in a script's error, from the marker to the end of its line; nil when there is none.
    static func asked(in message: String) -> Substring? {
        guard let at = message.range(of: marker) else { return nil }
        return message[at.upperBound...].prefix { $0 != "\n" }
    }

    /// The ask held to the bounds a file's `chars` and cell have: a set that `GlyphChars.problem` passes, or null for
    /// the standard characters, and a cell of whole points whose sides are within `GlyphCaps.cellSide`.
    static func held(_ ask: Substring) throws -> (set: String?, cell: GlyphCellSize) {
        let shape = "{\"set\": a string of characters or null, \"cell\": [width, height]}"
        guard let object = try? JSONSerialization.jsonObject(with: Data(ask.utf8)),
            let fields = object as? [String: Any], let given = fields["set"], let sides = fields["cell"] as? [Any]
        else {
            throw BakeError.glyphs("chars: the source's ask for characters is not \(shape): \(excerpt(ask))")
        }
        let set: String?
        switch given {
        case is NSNull: set = nil
        case let text as String:
            if let problem = GlyphChars.problem(text) { throw BakeError.glyphs(problem) }
            set = text
        default:
            throw BakeError.glyphs(
                "chars: the ask's set is a string of characters, or null for the standard ones, not "
                    + excerpt(String(describing: given)))
        }
        let bounds = GlyphCaps.cellSide
        let numbers = sides.compactMap { ($0 as? NSNumber).map(\.doubleValue) }
        guard numbers.count == 2, sides.count == 2,
            numbers.allSatisfy({ $0 == $0.rounded() && Double(bounds.lowerBound) <= $0 && $0 <= Double(bounds.upperBound) })
        else {
            let said = numbers.count == sides.count
                ? numbers.map(GlyphFile.word).joined(separator: " × ") + " pt"
                : excerpt(String(describing: sides))
            throw BakeError.glyphs(
                "chars: the ask's cell is \(said); it is [width, height], each side a whole "
                    + "\(bounds.lowerBound) to \(bounds.upperBound) pt")
        }
        return (set, GlyphCellSize(width: Int(numbers[0]), height: Int(numbers[1])))
    }

    /// SHA-256 (lower-case hex) of what a bake of the folder reads of it: the manifest's bytes, then each source's name
    /// and bytes in the manifest's order, each with its length before it. Two folders with the same digest bake the
    /// same theme with the same engine.
    public static func sourcesDigest(folder: URL) throws -> String {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        var hasher = SHA256()
        func add(_ data: Data) {
            withUnsafeBytes(of: UInt64(data.count).littleEndian) { hasher.update(bufferPointer: $0) }
            hasher.update(data: data)
        }
        add(try Bake.readData(
            folder.appendingPathComponent("manifest.json"), cap: Bake.Caps.manifestBytes, label: "manifest.json"))
        for name in manifest.sources {
            add(Data(name.utf8))
            add(try Bake.readData(try Bake.source(name, in: folder), cap: Bake.Caps.sourceBytes, label: name))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Whether the folder's manifest says it holds a glyph theme.
    public static func isGlyphs(folder: URL) -> Bool {
        (try? Bake.readManifest(in: folder))?.kind == Bake.Manifest.glyphs
    }

    private static func glyphManifest(in folder: URL) throws -> Bake.Manifest {
        let manifest = try Bake.readManifest(in: folder)
        guard manifest.kind == Bake.Manifest.glyphs else {
            throw BakeError.glyphs("manifest.json's kind is not \"glyphs\": this folder holds a scene, which Bake bakes")
        }
        return manifest
    }

    /// What one run of the theme gave: the head as JSON, each layer's cells, the rows for the source map, the sources
    /// as they were read, and what the run spent.
    private struct Run {
        var head: String, cells: [Data], rows: String, sources: [(name: String, bytes: Data)]
        var ticks: Int, heapPeak: Int
    }

    /// One run of the source; with `chars`, the constant `COZY_GLYPH_CHARS` (`Given`), without it none.
    private static func run(
        folder: URL, manifest: Bake.Manifest, budget: JSBudget, values: [String: String], loopTicks: ClosedRange<Int>?,
        wanted: Double, chars: String?
    ) throws -> Run {
        guard let library = Bake.library else {
            throw BakeError.manifest("ThemeKit's cozy.js is missing from its resources")
        }
        let read = try manifest.sources.map { name in
            (name: name, bytes: try Bake.readData(try Bake.source(name, in: folder), cap: Bake.Caps.sourceBytes, label: name))
        }
        let sources = try read.map { (name: $0.name, source: try Bake.utf8($0.bytes, label: $0.name)) }
        let overrides = try JSONSerialization.data(withJSONObject: values.sorted { $0.key < $1.key }.map { [$0.key, $0.value] })
        let given = (name: "values.js", source: Bake.constantScript("COZY_VALUES", String(decoding: overrides, as: UTF8.self)))
        let shown = loopTicks.map { "[\($0.lowerBound), \($0.upperBound)]" } ?? "null"
        let ticks = (name: "ticks.js", source: Bake.constantScript("COZY_GLYPH_TICKS", shown))
        let scale = (name: "wanted.js", source: Bake.constantScript("COZY_GLYPH_WANTED", "\(wanted)"))
        let known = chars.map { [(name: "chars.js", source: Bake.constantScript("COZY_GLYPH_CHARS", $0))] } ?? []

        let result: (json: String, ticks: Int, heapPeak: Int, also: String?, bytes: [Data])
        do {
            result = try JSSandbox(budget: budget).run(
                scripts: [library[0], given, ticks, scale] + known + [library[1]] + sources, call: "generate",
                argument: #"{"seed": 1}"#,
                also: "cozy.rows")
        } catch let error as JSSandboxError {
            throw BakeError.script(error)
        }
        let rows = result.also ?? ""
        if let first = SourceMap.unread(rows: rows).sorted().first {
            let declared = (try? SourceMap.declaredNames(rows: rows)) ?? []
            throw BakeError.manifest(
                "no cozy.value call reads \(ThemeValue.printed(first)); the theme's values are "
                    + (declared.isEmpty ? "none" : declared.joined(separator: ", ")))
        }
        return Run(
            head: result.json, cells: result.bytes, rows: rows, sources: read, ticks: result.ticks,
            heapPeak: result.heapPeak)
    }

    /// The theme the run's head and cells describe, with the characters' images it was given, judged as the reader
    /// judges a file; its characters must be those drawn.
    private static func judged(_ run: Run, given: Given?) throws -> GlyphTheme {
        let theme: GlyphTheme
        do {
            theme = try GlyphFile.theme(head: Data(run.head.utf8), cells: run.cells, chars: given?.chars.images)
        } catch let error as GlyphFileError {
            throw BakeError.glyphs(error.description)
        }
        if let given, theme.chars?.set != given.chars.set {
            throw BakeError.glyphs(
                "head: chars is \(Printable.quoted(theme.chars?.set ?? "")), and the characters drawn are "
                    + Printable.quoted(given.chars.set))
        }
        return theme
    }
}
