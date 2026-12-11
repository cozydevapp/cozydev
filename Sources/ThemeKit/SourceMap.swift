import CryptoKit
import Foundation

/// Where each thing of a baked theme was made: the rows of the theme's sources that led to its builder call, written by
/// the bake beside the scene file as `<name>.scene.map.json`. It is the theme's claim, not a truth, since a theme can
/// forge its stack: a row is kept only when its file is one of the manifest's sources and its line is within that
/// file, when the bake writes the map and again when a tool reads it.
public struct SourceMap: Codable, Equatable {
    /// A source as the bake read it: its name in the manifest, the SHA-256 of its bytes and its count of lines.
    public struct Source: Codable, Equatable {
        public var name: String
        public var sha256: String
        public var lines: Int
    }

    /// A row of a source: `file` is the source's index in `sources`, `line` counts from 1. It is written [file, line].
    public struct Row: Codable, Equatable {
        public var file: Int
        public var line: Int

        public init(file: Int, line: Int) {
            self.file = file
            self.line = line
        }

        public init(from decoder: Decoder) throws {
            var pair = try decoder.unkeyedContainer()
            file = try pair.decode(Int.self)
            line = try pair.decode(Int.self)
            guard pair.isAtEnd else {
                throw DecodingError.dataCorruptedError(in: pair, debugDescription: "a row is [file, line]")
            }
        }

        public func encode(to encoder: Encoder) throws {
            var pair = encoder.unkeyedContainer()
            try pair.encode(file)
            try pair.encode(line)
        }
    }

    public var format: Int
    /// The SHA-256 of the scene file's bytes the map belongs to.
    public var scene: String
    /// The manifest's sources, in its order.
    public var sources: [Source]
    /// Each thing's chain by "<kind>:<name>", innermost row first.
    public var things: [String: [Row]]
    /// Each plate's shapes' chains, one a shape in the plate's order.
    public var plateShapes: [String: [[Row]]]

    /// A value the theme declares: its default and the row of its first `cozy.value` call, when that row is kept.
    public struct Declared: Codable, Equatable {
        public var value: ThemeValue
        public var row: Row?
    }

    /// Each declared value by its name; a map written before values existed has none.
    public var values: [String: Declared]

    public init(
        format: Int, scene: String, sources: [Source], things: [String: [Row]], plateShapes: [String: [[Row]]],
        values: [String: Declared] = [:]
    ) {
        self.format = format
        self.scene = scene
        self.sources = sources
        self.things = things
        self.plateShapes = plateShapes
        self.values = values
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        format = try keys.decode(Int.self, forKey: .format)
        scene = try keys.decode(String.self, forKey: .scene)
        sources = try keys.decode([Source].self, forKey: .sources)
        things = try keys.decode([String: [Row]].self, forKey: .things)
        plateShapes = try keys.decode([String: [[Row]]].self, forKey: .plateShapes)
        values = try keys.decodeIfPresent([String: Declared].self, forKey: .values) ?? [:]
    }

    public static let fileSuffix = ".scene.map.json"

    /// The map beside a scene file: `<name>.scene.map.json` for `<name>.scene.json`, and for a glyph theme's
    /// `<name>.scene.bin`.
    public static func url(forScene file: URL) -> URL {
        var name = file.lastPathComponent
        for suffix in [".scene.json", ".scene.bin"] where name.hasSuffix(suffix) { name.removeLast(suffix.count) }
        return file.deletingLastPathComponent().appendingPathComponent(name + fileSuffix)
    }

    /// The map beside `file`, refused ("bake again") when it was not written for the scene file's bytes as they are.
    /// Its rows are held to the rule again, against the manifest beside the scene file when there is one: a row is
    /// kept only when its source is one of the manifest's and its line within the file as it is now.
    public static func read(forScene file: URL) throws -> SourceMap {
        let mapURL = url(forScene: file)
        let scene: Data, data: Data
        do {
            scene = try Data(contentsOf: file)
            data = try Data(contentsOf: mapURL)
        } catch {
            throw SourceMapError("no source map for \(file.lastPathComponent): bake again")
        }
        var map: SourceMap
        do {
            map = try JSONDecoder().decode(SourceMap.self, from: data)
        } catch {
            throw SourceMapError("\(mapURL.lastPathComponent) cannot be read: bake again")
        }
        guard map.format == 1 else { throw SourceMapError("\(mapURL.lastPathComponent) is of format \(map.format): bake again") }
        guard map.scene == digest(scene) else {
            throw SourceMapError("\(mapURL.lastPathComponent) was written for another \(file.lastPathComponent): bake again")
        }
        let folder = file.deletingLastPathComponent()
        let limits: [Int?]
        if let names = try? Bake.sourceNames(in: folder) {
            limits = map.sources.map { source in
                guard names.contains(source.name), let url = try? Bake.source(source.name, in: folder),
                    let data = try? Bake.readData(url, cap: Bake.Caps.sourceBytes, label: source.name)
                else { return nil }
                return min(source.lines, lineCount(data))
            }
        } else {
            limits = map.sources.map { $0.lines }
        }
        map.keepRows { row in
            guard limits.indices.contains(row.file), let lines = limits[row.file] else { return false }
            return row.line >= 1 && row.line <= lines
        }
        return map
    }

    /// The chain of the thing `kind` `name` ("plate", "rock"), innermost row first; empty when the map has none.
    public func chain(kind: String, name: String) -> [Row] {
        things["\(kind):\(name)"] ?? []
    }

    /// A row as a person reads it: "catch.js:229", or "source 3:229" when the source's name is not plain.
    public func shown(_ row: Row) -> String {
        let name = sources.indices.contains(row.file) ? sources[row.file].name : ""
        return (Self.isPlain(name) ? name : "source \(row.file + 1)") + ":\(row.line)"
    }

    /// A chain as a person reads it, innermost first: "catch.js:229 ← catch.js:227 ← routine.js:390".
    public func shown(chain: [Row]) -> String {
        chain.map { shown($0) }.joined(separator: " ← ")
    }

    /// The names of the sources whose bytes in `folder` differ from the digest the bake read, or that are gone.
    public func changedSources(in folder: URL) -> [String] {
        sources.filter { source in
            guard let url = try? Bake.source(source.name, in: folder.standardizedFileURL.resolvingSymlinksInPath()),
                let data = try? Data(contentsOf: url)
            else { return true }
            return Self.digest(data) != source.sha256
        }.map(\.name)
    }

    /// The keys of the things whose chain passes through `file` at `line`, sorted. A plate counts when one of its
    /// shapes' chains passes through it too.
    public func things(file: String, line: Int) -> [String] {
        guard let index = sources.firstIndex(where: { $0.name == file }) else { return [] }
        let row = Row(file: index, line: line)
        var found = Set(things.filter { $0.value.contains(row) }.map(\.key))
        for (plate, shapes) in plateShapes where shapes.contains(where: { $0.contains(row) }) {
            found.insert("plate:\(plate)")
        }
        return found.sorted()
    }

    /// A file name printed raw: letters, digits, `-`, `_`, `.` and `/`, at most 64 characters.
    static func isPlain(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 64
            && name.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || "-_./".unicodeScalars.contains($0)) }
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// The lines of a text: a last line without its newline counts too.
    static func lineCount(_ bytes: Data) -> Int {
        var count = 0
        var last: UInt8 = 10
        for byte in bytes {
            if byte == 10 { count += 1 }
            last = byte
        }
        return last == 10 ? count : count + 1
    }

    /// Drops every row `keep` refuses, from each chain.
    mutating func keepRows(_ keep: (Row) -> Bool) {
        things = things.mapValues { $0.filter(keep) }
        plateShapes = plateShapes.mapValues { $0.map { $0.filter(keep) } }
        values = values.filter { ThemeValue.isName($0.key) }.mapValues { declared in
            var declared = declared
            if let row = declared.row, !keep(row) { declared.row = nil }
            return declared
        }
    }
}

/// Why a source map was not read.
public struct SourceMapError: Error, CustomStringConvertible {
    public var description: String

    init(_ description: String) {
        self.description = description
    }
}

extension SourceMap {
    /// The map of a bake: `rows` is what cozy.rows() returned, {things: {key: [[file, line], …]}, plateShapes: {plate:
    /// [[[file, line], …], …]}}, whose rows are kept only when their file is one of `sources` and their line within it.
    static func baked(rows: String, scene: Data, sources: [(name: String, bytes: Data)]) throws -> SourceMap {
        struct Claimed: Decodable {
            var things: [String: [Frame]]
            var plateShapes: [String: [[Frame]]]
            var values: [String: ClaimedValue]?
        }
        struct ClaimedValue: Decodable {
            var `default`: ThemeValue
            var chain: [Frame]
        }
        /// A frame as the theme's stack gave it; anything but [string, number] is no row.
        struct Frame: Decodable {
            var file: String?
            var line: Int?

            init(from decoder: Decoder) throws {
                var pair = try decoder.unkeyedContainer()
                file = try? pair.decode(String.self)
                line = try? pair.decode(Int.self)
            }
        }
        let claimed: Claimed
        do {
            claimed = try JSONDecoder().decode(Claimed.self, from: Data(rows.utf8))
        } catch {
            throw BakeError.manifest("cozy.rows() did not give the theme's rows: \(error)")
        }
        let read = sources.map { Source(name: $0.name, sha256: digest($0.bytes), lines: lineCount($0.bytes)) }
        let index = Dictionary(read.enumerated().map { ($0.element.name, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let kept = { (chain: [Frame]) -> [Row] in
            chain.compactMap { frame in
                guard let file = frame.file, let line = frame.line, let at = index[file],
                    line >= 1, line <= read[at].lines
                else { return nil }
                return Row(file: at, line: line)
            }
        }
        return SourceMap(
            format: 1, scene: digest(scene), sources: read, things: claimed.things.mapValues(kept),
            plateShapes: claimed.plateShapes.mapValues { $0.map(kept) },
            values: (claimed.values ?? [:]).filter { ThemeValue.isName($0.key) }.mapValues {
                Declared(value: $0.default, row: kept($0.chain).first)
            })
    }
}

extension SourceMap {
    /// The names of the overrides no `cozy.value` call read, as cozy.rows() lists them.
    static func declaredNames(rows: String) throws -> [String] {
        struct Names: Decodable { var values: [String: ThemeValueSkip]? }
        struct ThemeValueSkip: Decodable {}
        return try JSONDecoder().decode(Names.self, from: Data(rows.utf8)).values?.keys.filter(ThemeValue.isName).sorted() ?? []
    }

    static func unread(rows: String) -> [String] {
        struct Tail: Decodable { var unread: [String]? }
        return (try? JSONDecoder().decode(Tail.self, from: Data(rows.utf8)))?.unread ?? []
    }
}
