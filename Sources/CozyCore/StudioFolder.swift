import Foundation

/// The folder a person makes themes in, `~/cozydev-themes`, and the app's part of it.
///
/// The app's part is written from its own bundle: the theme skill, the link that lets another agent find it, the
/// `.mcp.json` that starts the bundle's tool, and the bundled themes' sources. Everything else in the folder is the
/// person's, also what they put inside the app's folders (a bake of Lighthouse writes `Themes/lighthouse/lighthouse.scene.json`). The
/// marker `.cozydev-studio.json` says which files the app wrote, and the app writes only a file it names, or one that
/// was not there; never through a link and never outside the folder.
public struct StudioFolder: Equatable, Sendable {
    public static let name = "cozydev-themes"
    public static let marker = ".cozydev-studio.json"
    /// With the developer switch on, an absolute folder used in place of `~/cozydev-themes`, so a run of the app in a
    /// test never makes the real one.
    public static let workDirVariable = "COZYDEV_WORK_DIR"

    public var url: URL

    /// `home/cozydev-themes`; with the developer switch on and `COZYDEV_WORK_DIR` set and absolute, that folder.
    public init(home: URL, environment: [String: String]) {
        if DeveloperSwitch.isOn(environment: environment), let named = environment[Self.workDirVariable], named.hasPrefix("/") {
            url = URL(fileURLWithPath: named, isDirectory: true)
        } else {
            url = home.appendingPathComponent(Self.name, isDirectory: true)
        }
    }

    /// What the app's part is written from: the bundle's `Contents/Resources/studio`, its tool, its stamp, and the
    /// bundled ids. Nil when the bundle has no studio (a stamp that is missing or empty, or no `skill/SKILL.md`).
    public struct Source: Equatable, Sendable {
        public var studio: URL, tool: URL, stamp: String, bundled: [String]
        /// Whether the tool stands on a read-only volume, as an app opened straight from its disk image does: a
        /// notarized image is not translocated, and `.mcp.json` would name a tool that is gone once it is ejected.
        public var toolIsReadOnly: Bool

        /// `resources` is the bundle's `Contents/Resources`. Only the ids among `bundled` are kept, each once.
        public init?(resources: URL, tool: URL, bundled: [String]) {
            let studio = resources.appendingPathComponent("studio", isDirectory: true)
            guard let data = try? PlainFile.read(studio.appendingPathComponent("stamp"), limit: 4096, followsLinks: true) else {
                return nil
            }
            let stamp = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !stamp.isEmpty else { return nil }
            // A studio without its skill is no studio: the row that would write it is greyed instead.
            var info = stat()
            guard lstat(studio.appendingPathComponent("skill/SKILL.md").path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
                return nil
            }
            var seen = Set<String>()
            self.studio = studio
            self.tool = tool
            self.stamp = stamp
            self.bundled = bundled.filter { ThemeCatalog.isID($0) && seen.insert($0).inserted }
            self.toolIsReadOnly = (try? tool.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
        }
    }

    public enum Outcome: Equatable, Sendable { case made, renewed, current }

    public struct Prepared: Equatable, Sendable {
        public var outcome: Outcome
        /// Bundled ids whose `Themes/<id>/` is the person's and was left alone.
        public var left: [String]

        public init(outcome: Outcome, left: [String]) {
            self.outcome = outcome
            self.left = left
        }
    }

    /// `path` is what stands in the way; `why` says what it is and, where that helps, to move it away.
    public struct Refusal: Error, Equatable, Sendable {
        public var path: String
        public var why: String

        public init(path: String, why: String) {
            self.path = path
            self.why = why
        }
    }

    static let skillPlace = ".claude/skills/cozydev-theme"
    static let linkPlace = ".agents/skills/cozydev-theme"
    static let linkTarget = "../../.claude/skills/cozydev-theme"
    static let serverFile = ".mcp.json"
    static let markerLimit = 1024 * 1024
    static let fileLimit = 256 * 1024 * 1024
    static let again = "then choose Make Your Own Theme… again"

    /// What the marker holds: the stamp the app's part was last finished with (empty while a writing is under way),
    /// the tool `.mcp.json` names, and the files the app has written, as paths inside the folder.
    struct Marker: Codable, Equatable {
        var stamp: String
        var tool: String
        var files: [String]
    }

    enum Kind: Equatable { case missing, folder, file, link, other }

    /// Lays out the app's part of the folder from `source`, or says what stands in the way. Every refusal is looked
    /// for before anything is written, so a refusal leaves the folder as it was.
    public func prepare(from source: Source) throws -> Prepared {
        // The same test as the update mark's "Move to Applications": translocated, or on a read-only volume.
        if !AppPlace.updatable(bundlePath: source.tool.path, volumeIsReadOnly: source.toolIsReadOnly) {
            throw Refusal(path: url.path, why: "is not set up while cozydev runs from its disk image or where it was downloaded. "
                + "Move cozydev to Applications, \(Self.again)")
        }
        let folderKind = kind(url.path)
        switch folderKind {
        case .missing, .folder: break
        default:
            throw Refusal(path: url.path, why: "is \(Self.named(folderKind)) where cozydev makes the folder you make themes in. "
                + "Move it away, \(Self.again)")
        }

        let ids = source.bundled.filter { Self.lkind(source.studio.appendingPathComponent("Themes/\($0)").path) == .folder }
        let filePlaces = [Self.skillPlace] + ids.map { "Themes/\($0)" }
        let old = folderKind == .folder ? readMarker() : nil
        let listed = Set((old?.files ?? []).filter { Self.usable($0, under: filePlaces) })

        // A bundled theme's folder that holds none of the app's files is the person's.
        let left = ids.filter { id in
            let place = "Themes/\(id)"
            return kind(path(place)) == .folder && !listed.contains { $0.hasPrefix(place + "/") }
        }

        if let old, !old.stamp.isEmpty, old.stamp == source.stamp, old.tool == source.tool.path,
            kind(path(Self.serverFile)) == .file, kind(path(Self.linkPlace)) == .link,
            kind(path(Self.skillPlace + "/SKILL.md")) == .file
        {
            return Prepared(outcome: .current, left: left)
        }

        // What will be written: the studio's folders and files at their places.
        var folders: [String] = [Self.skillPlace]
        var copies: [(from: URL, to: String, mode: mode_t)] = []
        let skill = source.studio.appendingPathComponent("skill", isDirectory: true)
        try Self.walk(skill, into: Self.skillPlace, folders: &folders, copies: &copies)
        // A skill without its SKILL.md is a broken bundle, not a skill that lost its files: nothing is removed for it.
        guard copies.contains(where: { $0.to == Self.skillPlace + "/SKILL.md" }) else {
            throw Refusal(path: skill.appendingPathComponent("SKILL.md").path, why: "is missing from the app's bundle, so "
                + "nothing was changed. Reinstall cozydev, \(Self.again)")
        }
        for id in ids where !left.contains(id) {
            folders.append("Themes/\(id)")
            try Self.walk(source.studio.appendingPathComponent("Themes/\(id)", isDirectory: true), into: "Themes/\(id)",
                folders: &folders, copies: &copies)
        }
        let written = copies.map(\.to) + [Self.serverFile]
        let writtenSet = Set(written)
        let removed = listed.subtracting(writtenSet).sorted()

        // Every refusal first.
        var needed = Set(folders)
        for file in written + removed + [Self.linkPlace] { needed.formUnion(Self.ancestors(of: file)) }
        let ordered = needed.sorted { ($0.split(separator: "/").count, $0) < ($1.split(separator: "/").count, $1) }
        for folder in ordered {
            let found = kind(path(folder))
            switch found {
            case .missing, .folder: continue
            case .link:
                throw Refusal(path: path(folder), why: "is a link where cozydev keeps a folder of its own, and cozydev never "
                    + "writes through a link. Move it away, \(Self.again)")
            default:
                throw Refusal(path: path(folder), why: "is \(Self.named(found)) where cozydev keeps a folder. Move it away, \(Self.again)")
            }
        }
        let markerKind = kind(path(Self.marker))
        if markerKind != .missing, markerKind != .file {
            throw Refusal(path: path(Self.marker), why: "is \(Self.named(markerKind)) where cozydev keeps its record of what it "
                + "wrote. Move it away, \(Self.again)")
        }
        for file in written {
            let found = kind(path(file))
            if found == .missing { continue }
            if listed.contains(file) {
                if found == .file { continue }
                throw Refusal(path: path(file), why: "was written by cozydev and is now \(Self.named(found)), which cozydev "
                    + "will not write over. Move it away, \(Self.again)")
            }
            throw Refusal(path: path(file), why: "is there, and cozydev's record of what it wrote (\(Self.marker)) does not "
                + "name it, so cozydev will not write over it. Move it away, \(Self.again)")
        }
        for file in removed {
            let found = kind(path(file))
            if found == .missing || found == .file { continue }
            throw Refusal(path: path(file), why: "was written by cozydev and is now \(Self.named(found)), which cozydev will "
                + "not remove. Move it away, \(Self.again)")
        }
        let linkKind = kind(path(Self.linkPlace))
        if linkKind != .missing, !(linkKind == .link && (try? FileManager.default.destinationOfSymbolicLink(atPath: path(Self.linkPlace))) == Self.linkTarget) {
            throw Refusal(path: path(Self.linkPlace), why: "is not the link cozydev keeps there (to \(Self.linkTarget)). "
                + "Move it away, \(Self.again)")
        }

        // The writing. The marker comes first with an empty stamp, so a writing cut short is finished by the next.
        if folderKind == .missing {
            do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) } catch {
                throw Refusal(path: url.path, why: "could not be made: \(error.localizedDescription)")
            }
        }
        try writeMarker(Marker(stamp: "", tool: source.tool.path, files: listed.union(writtenSet).sorted()))
        for folder in ordered { try makeFolder(folder) }
        for copy in copies {
            let data: Data
            do { data = try PlainFile.read(copy.from, limit: Self.fileLimit, followsLinks: false) } catch {
                throw Refusal(path: copy.from.path, why: "could not be read from the app's bundle: \(error)")
            }
            try write(data, to: copy.to, mode: copy.mode)
        }
        for file in removed {
            if unlink(path(file)) != 0, errno != ENOENT { throw Refusal(path: path(file), why: "could not be removed: \(Self.error())") }
            // The folders the file leaves empty go too, up to the place it lay under.
            let place = filePlaces.first { file.hasPrefix($0 + "/") } ?? ""
            var folder = (file as NSString).deletingLastPathComponent
            while folder.count > place.count, rmdir(path(folder)) == 0 {
                folder = (folder as NSString).deletingLastPathComponent
            }
        }
        if unlink(path(Self.linkPlace)) != 0, errno != ENOENT {
            throw Refusal(path: path(Self.linkPlace), why: "could not be removed: \(Self.error())")
        }
        if symlink(Self.linkTarget, path(Self.linkPlace)) != 0 {
            throw Refusal(path: path(Self.linkPlace), why: "could not be made: \(Self.error())")
        }
        try write(Self.serverConfig(tool: source.tool), to: Self.serverFile, mode: 0o644)
        try writeMarker(Marker(stamp: source.stamp, tool: source.tool.path, files: written.sorted()))
        return Prepared(outcome: old == nil ? .made : .renewed, left: left)
    }

    /// `.mcp.json`: the bundle's tool as the server `cozydev-theme`, loaded at once.
    static func serverConfig(tool: URL) throws -> Data {
        let config: [String: Any] = [
            "mcpServers": [
                "cozydev-theme": ["type": "stdio", "command": tool.path, "args": ["mcp"], "alwaysLoad": true] as [String: Any],
            ],
        ]
        do {
            return try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        } catch {
            throw Refusal(path: serverFile, why: "could not be put together: \(error.localizedDescription)")
        }
    }

    /// A path out of the marker is used only when it is relative, has no `..` or `.` or empty part, and lies under one
    /// of the app's places (or is `.mcp.json`).
    static func usable(_ file: String, under places: [String]) -> Bool {
        if file == serverFile { return true }
        guard !file.hasPrefix("/") else { return false }
        let parts = file.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else { return false }
        return places.contains { file.hasPrefix($0 + "/") }
    }

    /// The folders inside the work folder on the way to `file`, outermost first.
    static func ancestors(of file: String) -> [String] {
        let parts = file.split(separator: "/").dropLast()
        return parts.indices.map { parts[parts.startIndex...$0].joined(separator: "/") }
    }

    /// The studio's plain files and folders under `from`, each at its place under `into`; a link or anything else is
    /// skipped.
    /// A folder of the studio that cannot be listed, or an entry that cannot be looked at, is a refusal: what it
    /// left out would otherwise count as gone from the bundle, and the installed copy of it would be removed.
    static func walk(_ from: URL, into: String, folders: inout [String], copies: inout [(from: URL, to: String, mode: mode_t)]) throws {
        let names: [String]
        do { names = try FileManager.default.contentsOfDirectory(atPath: from.path) } catch {
            throw Refusal(path: from.path, why: "could not be read from the app's bundle, so nothing was changed: "
                + "\(error.localizedDescription) Reinstall cozydev, \(again)")
        }
        for name in names.sorted() {
            let source = from.appendingPathComponent(name)
            var info = stat()
            guard lstat(source.path, &info) == 0 else {
                throw Refusal(path: source.path, why: "could not be read from the app's bundle, so nothing was changed: "
                    + "\(error()). Reinstall cozydev, \(again)")
            }
            switch info.st_mode & S_IFMT {
            case S_IFDIR:
                folders.append(into + "/" + name)
                try walk(source, into: into + "/" + name, folders: &folders, copies: &copies)
            case S_IFREG:
                copies.append((source, into + "/" + name, info.st_mode & 0o777))
            default:
                continue
            }
        }
    }

    private func path(_ relative: String) -> String { url.path + "/" + relative }

    private func kind(_ path: String) -> Kind { Self.lkind(path) }

    /// What lies at `path`, by `lstat`: a link is a link, never what it points at.
    static func lkind(_ path: String) -> Kind {
        var info = stat()
        guard lstat(path, &info) == 0 else { return errno == ENOENT || errno == ENOTDIR ? .missing : .other }
        switch info.st_mode & S_IFMT {
        case S_IFDIR: return .folder
        case S_IFREG: return .file
        case S_IFLNK: return .link
        default: return .other
        }
    }

    static func named(_ kind: Kind) -> String {
        switch kind {
        case .missing: return "missing"
        case .folder: return "a folder"
        case .file: return "a file"
        case .link: return "a link"
        case .other: return "something that is neither a file nor a folder"
        }
    }

    static func error() -> String { String(cString: strerror(errno)) }

    /// The marker as it reads; nil when it is missing, not a plain file or does not decode.
    private func readMarker() -> Marker? {
        guard let data = try? PlainFile.read(URL(fileURLWithPath: path(Self.marker)), limit: Self.markerLimit, followsLinks: false)
        else { return nil }
        return try? JSONDecoder().decode(Marker.self, from: data)
    }

    private func writeMarker(_ marker: Marker) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data: Data
        do { data = try encoder.encode(marker) } catch {
            throw Refusal(path: path(Self.marker), why: "could not be put together: \(error.localizedDescription)")
        }
        try write(data, to: Self.marker, mode: 0o644)
    }

    private func makeFolder(_ relative: String) throws {
        if mkdir(path(relative), 0o755) == 0 { return }
        let failure = Self.error()
        // One there already must be a folder of its own, as it was when the refusals were looked for.
        guard errno == EEXIST, kind(path(relative)) == .folder else {
            throw Refusal(path: path(relative), why: "could not be made as a folder: \(failure)")
        }
    }

    /// Written to a temporary name beside the file, then renamed over it: a link at the file's place is replaced,
    /// never written through.
    private func write(_ data: Data, to relative: String, mode: mode_t) throws {
        let target = path(relative)
        let folder = (target as NSString).deletingLastPathComponent
        let temporary = folder + "/.\((target as NSString).lastPathComponent).cozydev-\(UUID().uuidString)"
        let descriptor = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode)
        guard descriptor >= 0 else { throw Refusal(path: target, why: "could not be written: \(Self.error())") }
        var failure: String?
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var offset = 0
            while offset < bytes.count {
                let count = Darwin.write(descriptor, bytes.baseAddress! + offset, bytes.count - offset)
                if count < 0 {
                    if errno == EINTR { continue }
                    failure = Self.error()
                    return
                }
                offset += count
            }
        }
        close(descriptor)
        if failure == nil, rename(temporary, target) != 0 { failure = Self.error() }
        if let failure {
            unlink(temporary)
            throw Refusal(path: target, why: "could not be written: \(failure)")
        }
    }
}
