import CozyCore
import Foundation

/// A theme as it is shared: its sources as text, the baked scene and what the sharing tool found. One JSON file.
///
/// The file is a stranger's until it has been read here: `read` holds it to the caps and to plain file names before
/// anything is decoded or written, and nothing in it is ever run.
public struct SharedTheme: Codable, Equatable {
    public static let format = 1
    public static let suffix = ".share.json"
    /// The caps a file is read under: at most `mostFiles` names, `fileBytes` a text, `allBytes` in all. The five
    /// shipped themes measure (sources and moments, scene) at most 15 names, 84 KB a file (moments.json) and a 2.2 MB scene (Lagoon),
    /// about 2.7 MB in all with the scene's quotes escaped; a text is held to the scene reader's own 4 MiB, and the
    /// whole file to 16 MiB, room for a scene at its cap with every quote escaped and under GitHub's 25 MB.
    public static let mostFiles = 40, fileBytes = SceneDocReader.Caps.fileBytes, allBytes = 16 << 20

    public var format: Int
    public var files: [String: String]
    public var scene: String
    public var report: Report

    public struct Report: Codable, Equatable {
        /// The bundle's stamp; nil from a checkout.
        public var stamp: String?
        /// `check`'s findings that are not fails, its warnings and its notes, a line each beginning with which.
        public var warnings: [String]

        public init(stamp: String? = nil, warnings: [String] = []) {
            self.stamp = stamp
            self.warnings = warnings
        }
    }

    public init(files: [String: String], scene: String, report: Report) {
        self.format = Self.format
        self.files = files
        self.scene = scene
        self.report = report
    }

    /// `manifest.json`, `moments.json`, or 1 to 64 of a-z, A-Z, 0-9, `-`, `_` and `.` ending in `.js` and not
    /// starting with a dot.
    public static func isFileName(_ name: String) -> Bool {
        if name == "manifest.json" || name == "moments.json" { return true }
        let scalars = Array(name.unicodeScalars)
        guard (1...64).contains(scalars.count), name.hasSuffix(".js"), scalars.first != "." else { return false }
        return scalars.allSatisfy {
            ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x41 && $0.value <= 0x5A)
                || ($0.value >= 0x30 && $0.value <= 0x39) || $0 == "-" || $0 == "_" || $0 == "."
        }
    }

    /// The file's bytes, sorted keys, so the same theme gives the same file.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Read under the caps: the size before anything is decoded, then the format, the names and each text.
    public static func read(_ data: Data) throws -> SharedTheme {
        guard data.count <= allBytes else {
            throw StudioError("the file is \(data.count) bytes, at most \(allBytes) are read")
        }
        let theme: SharedTheme
        do {
            theme = try JSONDecoder().decode(SharedTheme.self, from: data)
        } catch {
            throw StudioError("the file is not a shared theme: \(error.localizedDescription)")
        }
        guard theme.format == format else {
            throw StudioError("the file's format is \(theme.format); this tool reads format \(format)")
        }
        guard theme.files.count <= mostFiles else {
            throw StudioError("the file holds \(theme.files.count) files, at most \(mostFiles) are read")
        }
        try theme.checkNames()
        for (name, text) in theme.files.sorted(by: { $0.key < $1.key }) where text.utf8.count > fileBytes {
            throw StudioError("\(Printable.quoted(name)) is \(text.utf8.count) bytes, at most \(fileBytes) are read")
        }
        guard theme.scene.utf8.count <= fileBytes else {
            throw StudioError("the scene is \(theme.scene.utf8.count) bytes, at most \(fileBytes) are read")
        }
        return theme
    }

    /// Writes `files` into `folder`, which this makes and which must not exist: nothing else is written.
    public func write(into folder: URL) throws {
        try checkNames()
        let manager = FileManager.default
        guard !manager.fileExists(atPath: folder.path) else {
            throw StudioError("\(Printable.quoted(folder.path)) exists already; nothing was written")
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        for (name, text) in files {
            try Data(text.utf8).write(to: folder.appendingPathComponent(name))
        }
    }

    private func checkNames() throws {
        for name in files.keys.sorted() where !Self.isFileName(name) {
            throw StudioError(
                "the file name \(Printable.quoted(name)) is not a plain name: manifest.json, moments.json or a "
                    + ".js file of letters, digits, - _ and . (at most 64 characters)")
        }
        // A folder on a case-insensitive volume would keep only one of two names that differ in case.
        var seen: [String: String] = [:]
        for name in files.keys.sorted() {
            if let other = seen[name.lowercased()] {
                throw StudioError(
                    "the file names \(Printable.quoted(other)) and \(Printable.quoted(name)) differ only in case")
            }
            seen[name.lowercased()] = name
        }
    }
}
