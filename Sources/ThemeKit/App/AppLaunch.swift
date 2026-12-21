import CozyCore
import Darwin
import Foundation

/// What the tool knows of an app it started: `app.json` in the app's folder.
public struct AppRecord: Codable, Equatable {
    public var pid: Int32
    /// The bundle's Contents/MacOS/cozydev, standardized.
    public var binary: String
    public var checkout: String
    /// The theme folder's name; empty for an app started on the bundle's own themes.
    public var theme: String
    public var values: [String: String]
    /// SHA-256 of the scene file copied in, lower-case hex; for an app on the bundle's own themes, of the bundle's
    /// themes/bundled.json.
    public var digest: String
    public var started: Date
    /// True for an app started on the bundle's own themes (`app start --bundled`), which names no doc; nil in a
    /// record written before there was such a start, which was always on a folder.
    public var bundled: Bool?
    /// For an app started on a glyph theme: SHA-256 of the theme's manifest and sources as they were when it was
    /// started (`GlyphBake.sourcesDigest`), which `stage` holds the folder to; nil for any other app, and in a record
    /// written before there was such a digest.
    public var sources: String?
    /// The scene's day the app was started pinned to (`app start --at`, or the start's own moment when only a lapse
    /// was given), ISO 8601; nil for an app on the wall clock, and in a record written before a start kept it.
    public var at: String?
    /// The world's seconds a wall second the app was started with (`app start --lapse`); nil without one.
    public var lapse: Double?
    /// True for an app started with the studio's satellites (`app start --satellites`); nil without them.
    public var satellites: Bool?

    public init(
        pid: Int32, binary: String, checkout: String, theme: String, values: [String: String], digest: String, started: Date,
        bundled: Bool? = nil, sources: String? = nil, at: String? = nil, lapse: Double? = nil, satellites: Bool? = nil
    ) {
        self.pid = pid
        self.binary = binary
        self.checkout = checkout
        self.theme = theme
        self.values = values
        self.digest = digest
        self.started = started
        self.bundled = bundled
        self.sources = sources
        self.at = at
        self.lapse = lapse
        self.satellites = satellites
    }

    // `started` is written as ISO 8601 and read from that, or from a number of seconds as the default coder writes it.
    private enum Key: String, CodingKey { case pid, binary, checkout, theme, values, digest, started, bundled, sources, at, lapse, satellites }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        pid = try c.decode(Int32.self, forKey: .pid)
        binary = try c.decode(String.self, forKey: .binary)
        checkout = try c.decode(String.self, forKey: .checkout)
        theme = try c.decode(String.self, forKey: .theme)
        values = try c.decode([String: String].self, forKey: .values)
        digest = try c.decode(String.self, forKey: .digest)
        if let text = try? c.decode(String.self, forKey: .started), let date = ISO8601DateFormatter().date(from: text) {
            started = date
        } else {
            started = Date(timeIntervalSinceReferenceDate: try c.decode(Double.self, forKey: .started))
        }
        bundled = try c.decodeIfPresent(Bool.self, forKey: .bundled)
        sources = try c.decodeIfPresent(String.self, forKey: .sources)
        at = try c.decodeIfPresent(String.self, forKey: .at)
        lapse = try c.decodeIfPresent(Double.self, forKey: .lapse)
        satellites = try c.decodeIfPresent(Bool.self, forKey: .satellites)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(pid, forKey: .pid)
        try c.encode(binary, forKey: .binary)
        try c.encode(checkout, forKey: .checkout)
        try c.encode(theme, forKey: .theme)
        try c.encode(values, forKey: .values)
        try c.encode(digest, forKey: .digest)
        try c.encode(ISO8601DateFormatter().string(from: started), forKey: .started)
        try c.encodeIfPresent(bundled, forKey: .bundled)
        try c.encodeIfPresent(sources, forKey: .sources)
        try c.encodeIfPresent(at, forKey: .at)
        try c.encodeIfPresent(lapse, forKey: .lapse)
        try c.encodeIfPresent(satellites, forKey: .satellites)
    }
}

/// The one way the tool starts cozydev.app: its state folder made ready, its environment cut down to the tool's own
/// switches, and its process detached from the tool.
public enum AppLaunch {
    /// Where the bundle's binary lies in a checkout.
    public static func binary(in checkout: URL) -> URL {
        checkout.appendingPathComponent("build/cozydev.app/Contents/MacOS/cozydev").standardizedFileURL
    }

    /// Whether the checkout's bundle binary is older than any file under the app's own targets: Sources/cozydev,
    /// Sources/SceneEngine, Sources/CozyCore, Sources/TerminalKit, Sources/cozydev-hook, App/, Package.swift,
    /// Themes/bundled.json, or the scene file of any theme on that list. ThemeKit and cozydev-theme do not count. A
    /// missing binary is stale. The list and the scene files count only when their bytes differ from the bundle's
    /// copies: every bake of a theme writes its scene file again, the same.
    public static func isStale(checkout: URL) -> Bool {
        let manager = FileManager.default
        func modified(_ url: URL) -> Date? {
            try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
        guard let built = modified(binary(in: checkout)) else { return true }
        let shipped = checkout.appendingPathComponent("build/cozydev.app/Contents/Resources/themes")
        let list = checkout.appendingPathComponent("Themes/\(ThemeCatalog.listName)")
        var themes = [(list, shipped.appendingPathComponent(ThemeCatalog.listName))]
        for id in bundledIDs(list) {
            themes.append((
                checkout.appendingPathComponent("Themes/\(id)/\(id).scene.json"), shipped.appendingPathComponent("\(id).scene.json")))
        }
        for (source, copy) in themes {
            if let date = modified(source), date > built, manager.contents(atPath: source.path) != manager.contents(atPath: copy.path) {
                return true
            }
        }
        let roots = ["Sources/cozydev", "Sources/SceneEngine", "Sources/CozyCore", "Sources/TerminalKit",
                     "Sources/cozydev-hook", "App", "Package.swift"]
        for root in roots {
            let url = checkout.appendingPathComponent(root)
            if let date = modified(url), date > built { return true }
            guard let files = manager.enumerator(
                at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
            else { continue }
            for case let file as URL in files {
                if let date = modified(file), date > built { return true }
            }
        }
        return false
    }

    /// The ids on a bundled.json, those that are ids at all (ThemeCatalog.isID), so that none becomes a path outside
    /// Themes; none when the list cannot be read.
    static func bundledIDs(_ list: URL) -> [String] {
        struct List: Decodable {
            struct Row: Decodable { let id: String }
            let themes: [Row]
        }
        guard let data = FileManager.default.contents(atPath: list.path),
              let rows = try? JSONDecoder().decode(List.self, from: data)
        else { return [] }
        return rows.themes.map(\.id).filter(ThemeCatalog.isID)
    }

    /// The rows of a bundled.json that are ids at all, each with whether it is a shared theme; none when the list
    /// cannot be read. A shared theme ships its scene file and not its sources.
    static func shippedRows(_ list: URL) -> [(id: String, community: Bool)] {
        struct List: Decodable {
            struct Row: Decodable { let id: String; let community: Bool? }
            let themes: [Row]
        }
        guard let data = FileManager.default.contents(atPath: list.path),
              let rows = try? JSONDecoder().decode(List.self, from: data)
        else { return [] }
        return rows.themes.filter { ThemeCatalog.isID($0.id) }.map { ($0.id, $0.community == true) }
    }

    /// The caller's environment without any COZYDEV_ or REX_ variable, then `set`: a shell in an app started from a
    /// Rex block would otherwise tell that block's Rex what its own programs do (OSC 7501).
    public static func environment(base: [String: String], set: [String: String]) -> [String: String] {
        var result = base.filter { !$0.key.hasPrefix("COZYDEV_") && !$0.key.hasPrefix("REX_") }
        for (key, value) in set { result[key] = value }
        return result
    }

    /// One window whose content is `size` points, one tab in `tabFolder`.
    public static func session(size: (Int, Int), tabFolder: URL) -> SessionState {
        SessionState(windows: [WindowState(
            frame: CGRect(x: 200, y: 150, width: size.0, height: size.1),
            tabs: [TabState(title: "tab", customName: nil, pwd: tabFolder.path)], selectedIndex: 0)])
    }

    /// `words` as one shell command, each in single quotes.
    static func shellLine(_ words: [String]) -> String {
        words.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
    }

    /// Writes session.json; writes claude-settings.json with the hooks (ClaudeSettings.installing) and the status line
    /// wrapped (ClaudeSettings.wrappingStatusLine), the helper copied to HelperCopy.location, so neither the hooks'
    /// offer nor the meter's shows; writes tab.sh, which `exec`s the tab's program; launches the binary detached with
    /// its stderr in app.log; returns the pid. `extraArguments` follow the tool's own, for a caller that measures.
    public static func launch(
        binary: URL, state: URL, environment: [String: String], tabProgram: [String], saving: String, size: (Int, Int),
        extraArguments: [String] = []
    ) throws -> Int32 {
        let manager = FileManager.default
        try session(size: size, tabFolder: state).encoded().write(to: state.appendingPathComponent("session.json"), options: .atomic)

        let helperSource = binary.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Helpers/cozydev-hook").path
        let helper = HelperCopy.location(home: manager.homeDirectoryForCurrentUser, environment: environment)
        do {
            try HelperCopy.refresh(from: helperSource, to: helper)
            let hooks = try ClaudeSettings.installing(into: nil, helper: helper)
            let settings = try ClaudeSettings.wrappingStatusLine(in: hooks, helper: helper)
            try Data(settings.utf8).write(to: state.appendingPathComponent("claude-settings.json"), options: .atomic)
        } catch {
            throw StudioError("the app's hooks could not be set up: \(error)")
        }

        let tab = state.appendingPathComponent("tab.sh")
        try Data(("#!/bin/sh\nexec " + shellLine(tabProgram) + "\n").utf8).write(to: tab, options: .atomic)
        chmod(tab.path, 0o755)

        let log = state.appendingPathComponent("app.log")
        manager.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600])
        // Its own session, so a Ctrl-C or a hang-up meant for the tool never reaches the app.
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 2, log.path, O_WRONLY | O_APPEND, 0o600)
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID))
        let arguments = [binary.path, "-motion", "full", "-saving", saving, "--command=\(tab.path)"] + extraArguments
        let argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        let envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { for pointer in argv + envp { free(pointer) } }
        var pid: pid_t = 0
        let status = posix_spawn(&pid, binary.path, &actions, &attributes, argv, envp)
        guard status == 0 else {
            throw StudioError("\(Printable.name(binary.path)) did not start: \(String(cString: strerror(status)))")
        }
        return pid
    }

    /// Polls `state` on the socket until it answers ok; throws after `seconds`.
    public static func waitForSocket(_ socket: String, seconds: Double) throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let reply = try? RemoteClient.send("state", to: socket), reply.hasPrefix("ok") { return }
            Thread.sleep(forTimeInterval: 0.2)
        }
        throw StudioError("the app did not answer on \(socket) within \(Int(seconds)) s (its stderr is app.log beside it)")
    }

    /// Polls `state` until the app says it shows the scene file whose sha-256 is `digest`; throws after `seconds`.
    public static func waitForDigest(_ digest: String, socket: String, seconds: Double) throws {
        try waitForDigest(digest, seconds: seconds) {
            guard let reply = try? RemoteClient.send("state", to: socket), reply.hasPrefix("ok ") else { return nil }
            return try? AppState.read(String(reply.dropFirst(3)))
        }
    }

    /// The app refused the bake that was waited for: why, as the app said it.
    struct Refused: Error, CustomStringConvertible {
        var why: String
        var description: String { "the app refused the new bake: \(Printable.quoted(why))" }
    }

    /// Polls `state` until the app's answer says it shows the scene file whose sha-256 is `digest`; throws
    /// `Refused` at once when the answer says the app refused those bytes, and a `StudioError` after `seconds`. A
    /// refusal of other bytes, an earlier bake's read before the app's file watch fired, is waited through.
    static func waitForDigest(_ digest: String, seconds: Double, state: () -> AppState?) throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let app = state()
            if app?.digest == digest { return }
            if let refused = app?.refused, refused.digest == digest { throw Refused(why: refused.why) }
            Thread.sleep(forTimeInterval: 0.2)
        }
        throw StudioError("the app did not show the new bake within \(Int(seconds)) s (its stderr is app.log beside it)")
    }

    /// Whether the process at the record's pid is still its binary (proc_pidpath against the standardized path).
    public static func isRunning(_ record: AppRecord) -> Bool {
        guard record.pid > 0 else { return false }
        var buffer = [CChar](repeating: 0, count: 4 * 1024)
        guard proc_pidpath(record.pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        return URL(fileURLWithPath: String(cString: buffer)).standardizedFileURL.path == record.binary
    }
}
