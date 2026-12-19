import CozyCore
import Darwin
import Foundation

/// Whose engine drew and whether a command baked: the checkout the running engine was built in, its commit and
/// whether its working tree has changes, and each scene the command read with what its bake did. A command that
/// bakes a theme folder prints `line` first, and its JSON has the origin as "origin".
public struct Origin: Codable, Equatable {
    /// The checkout's folder name, "cozydev" or the worktree's.
    public var checkout: String
    /// Short; nil outside git.
    public var commit: String?
    /// The working tree has changes.
    public var changed: Bool
    /// The scenes the command read, in the order it was given them.
    public var scenes: [Scene]
    /// What a glyph command's bakes did with their runs (`RunCacheLine.runs`), said after the scenes; nil for a
    /// command that made no glyph run.
    public var glyph: String?

    /// A scene a command read, and what its bake did.
    public struct Scene: Codable, Equatable {
        public enum Bake: String, Codable {
            /// A bake wrote the file now: its bytes differ from what lay there before.
            case baked
            /// The bake wrote the bytes that lay there already.
            case kept
            /// A scene file given as it is: nothing was baked.
            case given
            /// A glyph bake wrote the file now from runs the run cache gave, every one: nothing ran.
            case fetched
        }

        public var file: String
        public var bake: Bake

        public init(file: String, bake: Bake) {
            self.file = file
            self.bake = bake
        }
    }

    /// The scene file a bake wrote now; nil when it already was the sources' (or nothing was baked).
    public var baked: String? { scenes.first { $0.bake == .baked || $0.bake == .fetched }?.file }

    /// The engine of this process with `scenes`.
    public init(scenes: [Scene]) {
        let engine = Self.engine
        self.init(checkout: engine.checkout, commit: engine.commit, changed: engine.changed, scenes: scenes)
    }

    public init(checkout: String, commit: String?, changed: Bool, scenes: [Scene]) {
        self.checkout = checkout
        self.commit = commit
        self.changed = changed
        self.scenes = scenes
    }

    /// "engine cozydev @ 16cc7e7 (with changes); baked Themes/x/x.scene.json". With one scene its bake is said
    /// plainly; with more, each is named.
    public var line: String {
        var engine = "engine \(Printable.name(checkout))"
        engine += commit.map { " @ \($0)" } ?? " (not in git)"
        if changed { engine += " (with changes)" }
        let named = scenes.count > 1
        let bakes = scenes.map { scene -> String in
            let file = Self.shown(scene.file)
            switch scene.bake {
            case .baked: return "baked \(file)"
            case .kept: return named ? "\(file) was already the sources' bake" : "the bake was already the sources'"
            case .given: return named ? "\(file) given as a scene file, nothing baked" : "a scene file given, nothing baked"
            case .fetched: return "wrote \(file) from the run cache"
            }
        }
        return ([engine] + bakes + (glyph.map { [$0] } ?? [])).joined(separator: "; ")
    }

    /// A path as the line shows it: from the working directory when it lies under it, raw as the commands print their
    /// pictures' paths, and quoted only when it holds a character that would move or hide text.
    static func shown(_ path: String) -> String {
        let here = FileManager.default.currentDirectoryPath
        let prefix = here.hasSuffix("/") ? here : here + "/"
        let relative = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
        let plain = relative.unicodeScalars.allSatisfy { !$0.properties.generalCategory.isHidden }
        return plain ? relative : Printable.quoted(relative)
    }

    private enum CodingKeys: String, CodingKey { case checkout, commit, changed, scenes, glyph, baked, line }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        checkout = try container.decode(String.self, forKey: .checkout)
        commit = try container.decodeIfPresent(String.self, forKey: .commit)
        changed = try container.decode(Bool.self, forKey: .changed)
        scenes = try container.decode([Scene].self, forKey: .scenes)
        glyph = try container.decodeIfPresent(String.self, forKey: .glyph)
    }

    /// The fields, and `baked` and `line` beside them, so that a reader of the JSON need not make them.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(checkout, forKey: .checkout)
        try container.encode(commit, forKey: .commit)
        try container.encode(changed, forKey: .changed)
        try container.encode(scenes, forKey: .scenes)
        try container.encodeIfPresent(glyph, forKey: .glyph)
        try container.encode(baked, forKey: .baked)
        try container.encode(line, forKey: .line)
    }

    // MARK: making it

    /// `bake` run, which writes `file` (or returns the file it wrote), and what it did: `baked` when the file's bytes
    /// differ from before, else `kept`. Every way a command bakes a theme folder goes through here.
    static func baking(_ file: URL, _ bake: () throws -> URL) rethrows -> (file: URL, scene: Scene) {
        let before = FileManager.default.contents(atPath: file.path)
        let written = try bake()
        let after = FileManager.default.contents(atPath: written.path)
        return (written, Scene(file: written.path, bake: before != nil && before == after ? .kept : .baked))
    }

    /// The running engine, found once a process: the bundle the tool ships in, or the checkout the image holding this
    /// code lies in (the tool's executable, or a test bundle), never the working directory, which through MCP is
    /// another checkout.
    static let engine = engine(in: .current)

    /// The engine of a tool at `home`. A bundle's is named by its folder without `.app` (a dot is not plain to
    /// `Printable.name`) and by its stamp, the digest the bundle was made with, never a commit: a bundle carries no git.
    /// A checkout's is found from `image`, whatever the home's folder, which is the working directory's.
    static func engine(in home: ToolHome) -> (checkout: String, commit: String?, changed: Bool) {
        if case .bundle(let app) = home {
            return (app.standardizedFileURL.deletingPathExtension().lastPathComponent, home.stamp.map { "bundle " + $0.prefix(12) }, false)
        }
        let root = Quiet.checkoutRoot(from: image)
        let commit = git(["rev-parse", "--short", "HEAD"], in: root)
        // A tracked file anywhere in the checkout that differs from the commit (the sources, the scripts that build
        // and run the tool, the pin of Ghostty), or a new file among the sources not yet added. An untracked folder
        // of the checkout's own elsewhere does not count: it would say "with changes" on every command. Both are read
        // without git's optional index refresh, which takes the index's lock and would make a commit running beside
        // a tool call fail.
        let tracked = git(["--no-optional-locks", "status", "--porcelain", "--untracked-files=no"], in: root)
        let added = git(["--no-optional-locks", "status", "--porcelain", "--untracked-files=all", "--", "Sources"], in: root)
        let status = (tracked ?? "") + (added ?? "")
        let changed = commit != nil && !status.isEmpty
        return (root.lastPathComponent, commit, changed)
    }

    /// The file of the image that holds ThemeKit's code, else the process's executable.
    static var image: URL {
        var info = Dl_info()
        if dladdr(#dsohandle, &info) != 0, let name = info.dli_fname {
            return URL(fileURLWithPath: String(cString: name)).resolvingSymlinksInPath()
        }
        return (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    }

    /// A git command's stdout in `folder`, trimmed; nil when git fails or the folder is in no repository.
    static func git(_ arguments: [String], in folder: URL) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder.path] + arguments
        process.standardInput = FileHandle.nullDevice
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `json`, a command's JSON, with the origin as its "origin": inserted first in an object, in the object's own
    /// layout (pretty or on one line). JSON that is not an object (a list) is given back as it is.
    func merged(into json: String) -> String {
        guard let open = json.firstIndex(of: "{"), json[..<open].allSatisfy(\.isWhitespace),
            let encoded = try? Studio.json(self)
        else { return json }
        let rest = json[json.index(after: open)...]
        let empty = rest.drop { $0.isWhitespace }.first == "}"
        let pretty = rest.first == "\n"
        if pretty {
            let value = encoded.replacingOccurrences(of: "\n", with: "\n  ")
            return "{\n  \"origin\" : \(value)" + (empty ? "\n}" : "," + rest)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let compact = try? encoder.encode(self) else { return json }
        return "{\"origin\":\(String(decoding: compact, as: UTF8.self))" + (empty ? "}" : "," + rest)
    }
}

extension Unicode.GeneralCategory {
    /// A control, format, separator or unassigned character: one that moves or hides text when printed.
    fileprivate var isHidden: Bool {
        switch self {
        case .control, .format, .lineSeparator, .paragraphSeparator, .unassigned, .privateUse, .surrogate: return true
        default: return false
        }
    }
}
