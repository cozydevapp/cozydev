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
    public static func bake(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], out: URL? = nil
    ) throws -> BakeReport {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValues(values, out: out, folder: folder)
        let run = try self.run(folder: folder, manifest: manifest, budget: budget, values: values, loopTicks: nil)
        let theme = try judged(run)
        let data: Data
        do {
            data = try GlyphFile.write(theme)
            // The file is read back as the app reads it, so what it refuses is refused here.
            guard try GlyphFile.read(data) == theme else {
                throw BakeError.glyphs("the file read back is not the theme that was baked")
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
        return BakeReport(
            outputPath: output.path, ticks: run.ticks, heapPeak: run.heapPeak, bytes: data.count,
            caps: GlyphCaps.use(of: theme, fileBytes: data.count))
    }

    /// The theme in memory. With `loopTicks`, a loop's draw function is called only for the frames those ticks show
    /// (`GlyphPlayer.loopFrame`) and its other frames are empty; stills, parts and clips are always whole. For a
    /// picture, never for a file that ships.
    public static func theme(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil
    ) throws -> GlyphTheme {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        return try judged(try run(folder: folder, manifest: manifest, budget: .glyphs, values: values, loopTicks: loopTicks))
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

    private static func run(
        folder: URL, manifest: Bake.Manifest, budget: JSBudget, values: [String: String], loopTicks: ClosedRange<Int>?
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

        let result: (json: String, ticks: Int, heapPeak: Int, also: String?, bytes: [Data])
        do {
            result = try JSSandbox(budget: budget).run(
                scripts: [library[0], given, ticks, library[1]] + sources, call: "generate", argument: #"{"seed": 1}"#,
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

    /// The theme the run's head and cells describe, judged as the reader judges a file.
    private static func judged(_ run: Run) throws -> GlyphTheme {
        do {
            return try GlyphFile.theme(head: Data(run.head.utf8), cells: run.cells)
        } catch let error as GlyphFileError {
            throw BakeError.glyphs(error.description)
        }
    }
}
