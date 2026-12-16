import Darwin
import Foundation

/// Claude Code's `settings.json` on disk, and the one way cozydev changes it: read it, decide, write a temporary
/// file beside it, check that nobody wrote the file meanwhile, and rename the temporary file into place. The file
/// is the user's, so nothing is written when nothing would change, a file that does not parse is refused, and the
/// first write keeps a backup of what was there.
public struct ClaudeSettingsFile {
    /// Beside the real file: `settings.json.cozydev-backup`.
    public static let backupSuffix = ".cozydev-backup"
    static func conflict(_ writer: String) -> String { "\(writer) changed the file while cozydev was writing it; try again" }
    static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// The path as the user knows it, which may be a symbolic link.
    public let path: String
    /// The file as a refusal names it: "the settings file", or Codex's hooks file (`CodexHooksFile`).
    let noun: String
    /// Who else writes the file, as the refusal of a write that met another names them.
    let writer: String

    public init(path: String) {
        self.init(path: path, noun: ClaudeSettings.settingsFile, writer: "Claude Code")
    }

    init(path: String, noun: String, writer: String) {
        self.path = path
        self.noun = noun
        self.writer = writer
    }

    /// `COZYDEV_CLAUDE_SETTINGS` when it is set, so a check can point cozydev at a scratch copy; else, in a run
    /// with its own state, `<COZYDEV_STATE_DIR>/claude-settings.json`, so that such a run never writes the user's
    /// file with hooks that run its temporary helper; else `~/.claude/settings.json`.
    public static func location(home: URL, environment: [String: String]) -> String {
        if let path = environment["COZYDEV_CLAUDE_SETTINGS"], !path.isEmpty { return path }
        if usesOwnState(environment: environment), let folder = environment["COZYDEV_STATE_DIR"] {
            return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("claude-settings.json").path
        }
        return home.appendingPathComponent(".claude/settings.json").path
    }

    /// A run with `COZYDEV_STATE_DIR` set (smoke, measurements, dev) keeps its own state and leaves the user's
    /// settings and remembered answers alone.
    public static func usesOwnState(environment: [String: String]) -> Bool {
        guard let folder = environment["COZYDEV_STATE_DIR"] else { return false }
        return !folder.isEmpty
    }

    /// Why cozydev left the file alone, in plain words.
    public struct Refusal: Error, CustomStringConvertible, Equatable {
        public let reason: String
        public var description: String { reason }
        public init(_ reason: String) { self.reason = reason }

        /// Why a `theme` that is not a name is not touched.
        public static let themeNotAName = "its theme is not a name cozydev can put back"
    }

    public enum Change: Equatable {
        /// Adds the hooks, unless the file holds them as an older cozydev wrote them (`ClaudeSettings.isInstalled`).
        case install(helper: String)
        /// Adds the hooks unless every event cozydev reads has its entry (`ClaudeSettings.isComplete`): the new
        /// signals turned on over an older file.
        case upgrade(helper: String)
        /// Takes out the hooks and unwraps the status line.
        case uninstall
        case wrapStatusLine(helper: String)
        case unwrapStatusLine
        /// Sets Claude Code's `theme`, or takes it out for nil.
        case setTheme(String?)
    }

    /// What to write, nil for nothing, and whether to back up the original first.
    public struct Plan: Equatable {
        public var text: Data?
        public var backUp: Bool
    }

    public enum Outcome: Equatable {
        case wrote(backedUp: Bool)
        case unchanged
    }

    public enum State: Equatable {
        case notInstalled
        case installed
        case refused(String)
    }

    /// The status line as the context meter sees it: none, cozydev's wrap for this helper, anything else, or a
    /// `statusLine` or file cozydev will not touch, with why.
    public enum MeterState: Equatable {
        case none
        case ours
        case other
        case refused(String)
    }

    /// What a file was when it was read. A write by anyone else changes at least one of these: an editor or
    /// Claude Code that replaces the file changes its inode, one that writes in place its time or its size.
    public struct Stamp: Equatable {
        public var device: dev_t
        public var inode: ino_t
        public var size: off_t
        public var modified: timespec

        public static func == (a: Stamp, b: Stamp) -> Bool {
            a.device == b.device && a.inode == b.inode && a.size == b.size
                && a.modified.tv_sec == b.modified.tv_sec && a.modified.tv_nsec == b.modified.tv_nsec
        }
    }

    // MARK: - The decision

    /// The decision, with no file system: `original` is the file's bytes, nil when there is no file. A byte order
    /// mark is set aside before parsing and put back in front of what is written. Nothing is written when the
    /// result says the same as the original, so a compact or tab-indented file is never rewritten for nothing.
    public static func plan(_ change: Change, original: Data?, backupExists: Bool) throws -> Plan {
        let none = Plan(text: nil, backUp: false)
        let (mark, text) = try decode(original)

        let edited: String
        do {
            switch change {
            case .install(let helper):
                if let text, ClaudeSettings.isInstalled(in: text, helper: helper) { return none }
                edited = try ClaudeSettings.installing(into: text, helper: helper)
            case .upgrade(let helper):
                if let text, ClaudeSettings.isComplete(in: text, helper: helper) { return none }
                edited = try ClaudeSettings.installing(into: text, helper: helper)
            case .uninstall:
                guard let text else { return none }
                edited = try ClaudeSettings.removing(from: text)
                // The same keys, values and order in another layout: there was nothing of ours to take out.
                if (try? OrderedJSON.parse(edited)) == (try? OrderedJSON.parse(text)) { return none }
            case .wrapStatusLine(let helper):
                if let text, ClaudeSettings.statusLine(in: text, helper: helper) == .ours { return none }
                edited = try ClaudeSettings.wrappingStatusLine(in: text, helper: helper)
            case .unwrapStatusLine:
                guard let text else { return none }
                edited = try ClaudeSettings.unwrappingStatusLine(in: text)
                if (try? OrderedJSON.parse(edited)) == (try? OrderedJSON.parse(text)) { return none }
            case .setTheme(let value):
                if text == nil, value == nil { return none }
                // Parsed first, so a file that is not JSON is refused rather than read as having no theme.
                edited = try ClaudeSettings.settingTheme(value, in: text)
                // The same theme in another layout is not rewritten.
                if let text, (try? OrderedJSON.parse(edited)) == (try? OrderedJSON.parse(text)) { return none }
            }
        } catch let e as ClaudeSettings.EditError {
            throw Refusal(e.reason)
        }

        let out = mark + Data(edited.utf8)
        if out == original { return none }
        return Plan(text: out, backUp: original != nil && !backupExists)
    }

    /// The byte order mark, if any, and the text after it; no text when there is no file.
    static func decode(_ original: Data?, noun: String = ClaudeSettings.settingsFile) throws -> (Data, String?) {
        guard var body = original else { return (Data(), nil) }
        var mark = Data()
        if body.starts(with: byteOrderMark) {
            mark = Data(byteOrderMark)
            body = Data(body.dropFirst(byteOrderMark.count))
        }
        guard let text = String(data: body, encoding: .utf8) else { throw Refusal("\(noun) is not UTF-8 text") }
        return (mark, text)
    }

    /// The JSON to add by hand when cozydev may not: the `hooks` it would have written, as a whole file.
    public static func snippet(helper: String) -> String {
        (try? ClaudeSettings.installing(into: nil, helper: helper)) ?? ""
    }

    // MARK: - The file

    /// Whether the file holds exactly cozydev's entries for `helper`. Reads only.
    public func state(helper: String) -> State {
        do {
            let real = try resolved()
            let (original, _, _) = try load(real)
            guard let original else { return .notInstalled }
            let plan = try Self.plan(.install(helper: helper), original: original, backupExists: true)
            return plan.text == nil ? .installed : .notInstalled
        } catch let r as Refusal {
            return .refused(r.reason)
        } catch {
            return .refused("\(error)")
        }
    }

    /// The status line's state for `helper`. Reads only.
    public func meter(helper: String) -> MeterState {
        do {
            let (original, _, _) = try load(try resolved())
            guard let text = try Self.decode(original).1 else { return .none }
            // The plan refuses what cozydev would not write: text that is not a JSON object, or a `statusLine` that is
            // not a command.
            _ = try Self.plan(.wrapStatusLine(helper: helper), original: original, backupExists: true)
            switch ClaudeSettings.statusLine(in: text, helper: helper) {
            case .none: return .none
            case .ours: return .ours
            case .other: return .other
            case .notACommand: return .refused(ClaudeSettings.notACommand.reason)
            }
        } catch let r as Refusal {
            return .refused(r.reason)
        } catch {
            return .refused("\(error)")
        }
    }

    /// Claude Code's `theme`, nil when none is set or there is no file. Reads only; throws the refusal a write would
    /// meet when the file cannot be read or is not a JSON object.
    public func theme() throws -> String? {
        let (original, _, _) = try load(try resolved())
        guard let text = try Self.decode(original).1 else { return nil }
        do { _ = try ClaudeSettings.settingTheme(nil, in: text) }
        catch let e as ClaudeSettings.EditError { throw Refusal(e.reason) }
        // A theme that is not a name would be lost when the colours are turned off again, so it is not touched.
        if ClaudeSettings.themeIsNotAName(in: text) { throw Refusal(Refusal.themeNotAName) }
        return ClaudeSettings.theme(in: text)
    }

    @discardableResult
    public func setTheme(_ value: String?) throws -> Outcome {
        try apply(.setTheme(value), beforeCommit: {})
    }

    @discardableResult
    public func install(helper: String) throws -> Outcome {
        try apply(.install(helper: helper), beforeCommit: {})
    }

    /// Whether every event cozydev reads has its entry for `helper`. Reads only; false for a file it cannot read.
    public func isComplete(helper: String) -> Bool {
        guard let original = (try? load(try resolved()))?.0 else { return false }
        return (try? Self.plan(.upgrade(helper: helper), original: original, backupExists: true))?.text == nil
    }

    /// The row's "Turn on" beside the new signals: every event cozydev reads is written, over hooks an older
    /// cozydev wrote.
    @discardableResult
    public func upgrade(helper: String) throws -> Outcome {
        try apply(.upgrade(helper: helper), beforeCommit: {})
    }

    @discardableResult
    public func uninstall() throws -> Outcome {
        try apply(.uninstall, beforeCommit: {})
    }

    @discardableResult
    public func wrapStatusLine(helper: String) throws -> Outcome {
        try apply(.wrapStatusLine(helper: helper), beforeCommit: {})
    }

    @discardableResult
    public func unwrapStatusLine() throws -> Outcome {
        try apply(.unwrapStatusLine, beforeCommit: {})
    }

    /// `beforeCommit` runs between the temporary file's write and the check, for the tests to change the file there.
    func install(helper: String, beforeCommit: () -> Void) throws -> Outcome {
        try apply(.install(helper: helper), beforeCommit: beforeCommit)
    }

    private func apply(_ change: Change, beforeCommit: () -> Void) throws -> Outcome {
        try apply(beforeCommit: beforeCommit) { try Self.plan(change, original: $0, backupExists: $1) }
    }

    /// Reads, decides with `plan` (the file's bytes or nil, and whether a backup is there) and writes, and when the
    /// file changed between the read and the rename, does it all once more.
    func apply(beforeCommit: () -> Void, plan decide: (Data?, Bool) throws -> Plan) throws -> Outcome {
        let real = try resolved()
        let folder = (real as NSString).deletingLastPathComponent
        let name = (real as NSString).lastPathComponent
        let backup = real + Self.backupSuffix

        for _ in 0..<2 {
            let (original, stamp, mode) = try load(real)
            var info = stat()
            let plan = try decide(original, lstat(backup, &info) == 0)
            guard let text = plan.text else { return .unchanged }
            // A rename would replace a read-only file without asking; the user made it read-only for a reason.
            if original != nil, access(real, W_OK) != 0 { throw Refusal("\(noun) is read-only") }
            if original == nil { try Self.makeFolder(folder) }

            // A new file is the user's alone; an existing one keeps its mode, and so does its backup.
            let fileMode = mode ?? 0o600
            let temp = try Self.writeTemporary(text, in: folder, beside: name, mode: fileMode)
            var backupTemp: String?
            if plan.backUp, let original {
                do { backupTemp = try Self.writeTemporary(original, in: folder, beside: name, mode: fileMode) }
                catch { unlink(temp); throw error }
            }

            beforeCommit()
            guard (try? Self.stamp(of: real)) == stamp else {
                unlink(temp)
                if let backupTemp { unlink(backupTemp) }
                continue
            }

            var backedUp = false
            if let backupTemp {
                // RENAME_EXCL: a backup that is already there is never replaced.
                if renamex_np(backupTemp, backup, UInt32(RENAME_EXCL)) == 0 {
                    backedUp = true
                } else {
                    let why = errno
                    unlink(backupTemp)
                    if why != EEXIST {
                        unlink(temp)
                        throw Refusal("cozydev could not back up \(noun): \(Self.describe(why))")
                    }
                }
            }
            guard rename(temp, real) == 0 else {
                let why = errno
                unlink(temp)
                throw Refusal("cozydev could not replace \(noun): \(Self.describe(why))")
            }
            return .wrote(backedUp: backedUp)
        }
        throw Refusal(Self.conflict(writer))
    }

    /// The real file behind the path: a symbolic link, as from a dotfiles folder, is followed, so the link stays a
    /// link to the updated file. A path with nothing at it is a file still to be made.
    func resolved() throws -> String {
        var info = stat()
        if lstat(path, &info) != 0 {
            if errno == ENOENT { return path }
            throw Refusal("cozydev cannot look at \(noun): \(Self.describe(errno))")
        }
        var real = path
        if info.st_mode & S_IFMT == S_IFLNK {
            guard let resolved = realpath(path, nil) else {
                throw Refusal("\(noun) is a symbolic link to a file that does not exist")
            }
            real = String(cString: resolved)
            free(resolved)
            guard stat(real, &info) == 0 else {
                throw Refusal("\(noun) is a symbolic link to a file that does not exist")
            }
        }
        guard info.st_mode & S_IFMT == S_IFREG else { throw Refusal("\(noun) is not a regular file") }
        return real
    }

    /// The file's bytes, stamp and mode, all nil when there is no file. The stamp is taken before the read, so a
    /// write during the read shows as a change at the check.
    func load(_ real: String) throws -> (Data?, Stamp?, mode_t?) {
        var info = stat()
        if stat(real, &info) != 0 {
            if errno == ENOENT { return (nil, nil, nil) }
            throw Refusal("cozydev cannot look at \(noun): \(Self.describe(errno))")
        }
        guard info.st_mode & S_IFMT == S_IFREG else { throw Refusal("\(noun) is not a regular file") }
        // The rename would leave the other name holding the old text.
        guard info.st_nlink <= 1 else {
            throw Refusal("\(noun) has another hard link, which replacing it would break")
        }
        guard let data = FileManager.default.contents(atPath: real) else {
            throw Refusal("cozydev cannot read \(noun)")
        }
        return (data, Self.stamp(info), info.st_mode & 0o777)
    }

    static func stamp(of path: String) throws -> Stamp? {
        var info = stat()
        if stat(path, &info) != 0 {
            if errno == ENOENT { return nil }
            throw Refusal("cozydev cannot look at the settings file: \(describe(errno))")
        }
        return stamp(info)
    }

    private static func stamp(_ info: stat) -> Stamp {
        Stamp(device: info.st_dev, inode: info.st_ino, size: info.st_size, modified: info.st_mtimespec)
    }

    /// The folder and any missing above it, each 0700.
    static func makeFolder(_ folder: String) throws {
        var info = stat()
        if stat(folder, &info) == 0 { return }
        do {
            try FileManager.default.createDirectory(
                atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw Refusal("cozydev cannot make the folder \(folder)")
        }
    }

    /// Writes `data` to a new file in `folder`, named after `name` and hidden, with `mode`, flushed to disk.
    /// Returns its path; the caller renames it into place or removes it.
    static func writeTemporary(_ data: Data, in folder: String, beside name: String, mode: mode_t) throws -> String {
        var template = Array("\(folder)/.\(name).cozydev-tmp-XXXXXX".utf8CString)
        let fd = mkstemp(&template)
        guard fd >= 0 else {
            let why = errno
            if why == EACCES || why == EPERM || why == EROFS { throw Refusal("cozydev cannot write in the folder \(folder)") }
            throw Refusal("cozydev cannot write in the folder \(folder): \(describe(why))")
        }
        let temp = String(cString: template)
        var failure: Int32 = 0
        data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let n = write(fd, raw.baseAddress! + offset, raw.count - offset)
                if n > 0 { offset += n } else if n < 0, errno == EINTR { continue } else { failure = errno; return }
            }
        }
        if failure == 0, fchmod(fd, mode) != 0 { failure = errno }
        if failure == 0, fsync(fd) != 0 { failure = errno }
        if close(fd) != 0, failure == 0 { failure = errno }
        guard failure == 0 else {
            unlink(temp)
            throw Refusal("cozydev cannot write in the folder \(folder): \(describe(failure))")
        }
        return temp
    }

    static func describe(_ code: Int32) -> String {
        String(cString: strerror(code))
    }
}

/// The copy of `cozydev-hook` that the hooks run. It lives outside the app, so moving or updating cozydev.app never
/// leaves Claude Code running a path that is gone, and the app puts it back whenever it is missing or differs.
public enum HelperCopy {
    public static let name = "cozydev-hook"

    /// `<COZYDEV_STATE_DIR>/bin/cozydev-hook` when that is set, so dev and smoke runs never touch the user's copy;
    /// else `~/.local/state/cozydev/bin/cozydev-hook`.
    public static func location(home: URL, environment: [String: String]) -> String {
        let state: URL
        if let folder = environment["COZYDEV_STATE_DIR"], !folder.isEmpty {
            state = URL(fileURLWithPath: folder, isDirectory: true)
        } else {
            state = home.appendingPathComponent(".local/state/cozydev", isDirectory: true)
        }
        return state.appendingPathComponent("bin").appendingPathComponent(name).path
    }

    /// Copies `source` to `copy`, mode 0755 in a 0700 folder, unless a copy with the same bytes and mode is already
    /// there. True when it copied.
    @discardableResult
    public static func refresh(from source: String, to copy: String) throws -> Bool {
        guard let bytes = FileManager.default.contents(atPath: source) else {
            throw ClaudeSettingsFile.Refusal("cozydev's hook helper is missing from the app")
        }
        let folder = (copy as NSString).deletingLastPathComponent
        try ClaudeSettingsFile.makeFolder(folder)
        chmod(folder, 0o700)

        var info = stat()
        if stat(copy, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_mode & 0o777 == 0o755,
           FileManager.default.contents(atPath: copy) == bytes {
            return false
        }
        let temp = try ClaudeSettingsFile.writeTemporary(bytes, in: folder, beside: name, mode: 0o755)
        guard rename(temp, copy) == 0 else {
            let why = errno
            unlink(temp)
            throw ClaudeSettingsFile.Refusal("cozydev could not put its hook helper in \(folder): \(ClaudeSettingsFile.describe(why))")
        }
        return true
    }
}
