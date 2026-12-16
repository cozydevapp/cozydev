import Foundation

/// Codex's `hooks.json` on disk, changed the one way Claude Code's settings are (`ClaudeSettingsFile`): read,
/// decide, write a temporary file beside it, check that nobody wrote meanwhile, rename it into place, and keep a
/// backup of what was there at the first write. A link is followed; a file that is not what cozydev expects is
/// refused with one reason, and left as it was.
public struct CodexHooksFile {
    /// The path as the user knows it, which may be a symbolic link.
    public let path: String

    public let config: String

    public init(path: String) {
        self.init(path: path, config: (path as NSString).deletingLastPathComponent + "/config.toml")
    }

    public init(path: String, config: String) {
        self.path = path
        self.config = config
    }

    /// `$CODEX_HOME/hooks.json`, where Codex reads its hooks; else, in a run with its own state, a file in that
    /// state, which no Codex reads, so that such a run never writes the user's hooks with its temporary helper; else
    /// `~/.codex/hooks.json`.
    public static func location(home: URL, environment: [String: String]) -> String {
        if let folder = environment["CODEX_HOME"], !folder.isEmpty {
            return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("hooks.json").path
        }
        if ClaudeSettingsFile.usesOwnState(environment: environment), let folder = environment["COZYDEV_STATE_DIR"] {
            return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("codex-hooks.json").path
        }
        return home.appendingPathComponent(".codex/hooks.json").path
    }

    public enum Change: Equatable {
        case install(helper: String)
        case uninstall
    }

    /// The decision, with no file system, as `ClaudeSettingsFile.plan` makes it: nothing is written when the result
    /// says the same as the original, and the first write over a file keeps a backup.
    public static func plan(_ change: Change, original: Data?, backupExists: Bool) throws -> ClaudeSettingsFile.Plan {
        try decide(change, original: original, backupExists: backupExists).plan
    }

    /// The plan, and the hooks whose places it changes (`CodexHooks.Edit.moves`).
    static func decide(_ change: Change, original: Data?, backupExists: Bool)
        throws -> (plan: ClaudeSettingsFile.Plan, moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]]) {
        let none = (ClaudeSettingsFile.Plan(text: nil, backUp: false), [String: [CodexHooks.Slot: CodexHooks.Slot?]]())
        let (mark, text) = try ClaudeSettingsFile.decode(original, noun: CodexHooks.file)
        let edit: CodexHooks.Edit
        do {
            switch change {
            case .install(let helper):
                if let text, CodexHooks.isInstalled(in: text, helper: helper) { return none }
                edit = try CodexHooks.edit(text, helper: helper)
            case .uninstall:
                guard let text else { return none }
                edit = try CodexHooks.edit(text, helper: nil)
                // The same keys, values and order in another layout: there was nothing of ours to take out.
                if (try? OrderedJSON.parse(edit.text)) == (try? OrderedJSON.parse(text)) { return none }
            }
        } catch let e as ClaudeSettings.EditError {
            throw ClaudeSettingsFile.Refusal(e.reason)
        }
        let out = mark + Data(edit.text.utf8)
        if out == original { return none }
        return (ClaudeSettingsFile.Plan(text: out, backUp: original != nil && !backupExists), edit.moves)
    }

    /// The JSON to add by hand when cozydev may not: the hooks it would have written, as a whole file.
    public static func snippet(helper: String) -> String {
        (try? CodexHooks.installing(into: nil, helper: helper)) ?? ""
    }

    private var file: ClaudeSettingsFile {
        ClaudeSettingsFile(path: path, noun: CodexHooks.file, writer: "Codex")
    }

    /// Whether the file holds exactly cozydev's entries for `helper`. Reads only.
    public func state(helper: String) -> ClaudeSettingsFile.State {
        do {
            let file = file
            guard let original = try file.load(try file.resolved()).0 else { return .notInstalled }
            let plan = try Self.plan(.install(helper: helper), original: original, backupExists: true)
            return plan.text == nil ? .installed : .notInstalled
        } catch let r as ClaudeSettingsFile.Refusal {
            return .refused(r.reason)
        } catch {
            return .refused("\(error)")
        }
    }

    @discardableResult
    public func install(helper: String) throws -> ClaudeSettingsFile.Outcome {
        try write(.install(helper: helper))
    }

    @discardableResult
    public func uninstall() throws -> ClaudeSettingsFile.Outcome {
        try write(.uninstall)
    }

    /// `betweenWrites` runs after the hooks file is written and before the config is, for the tests to break the
    /// config's write there.
    func uninstall(betweenWrites: () throws -> Void) throws -> ClaudeSettingsFile.Outcome {
        try write(.uninstall, betweenWrites: betweenWrites)
    }

    /// Codex's `config.toml`, where its approvals are kept.
    private var configFile: ClaudeSettingsFile {
        ClaudeSettingsFile(path: config, noun: CodexTrust.file, writer: "Codex")
    }

    /// The names Codex may know the hooks file by in its approvals' keys: the path, and where it leads.
    private var names: [String] {
        var out = [path]
        if let real = realpath(path, nil) { out.append(String(cString: real)); free(real) }
        let folder = (path as NSString).deletingLastPathComponent
        if let real = realpath(folder, nil) { out.append(String(cString: real) + "/" + (path as NSString).lastPathComponent); free(real) }
        return Array(Set(out))
    }

    /// The hooks file written, and when hooks of another's move with it, their approvals in `config.toml` moved after
    /// it. Whether the config can be changed safely is settled before the hooks file is written: when it cannot, or
    /// its write fails after all, the hooks file is left or put back as it was, and the change is refused whole.
    private func write(_ change: Change, betweenWrites: () throws -> Void = {}) throws -> ClaudeSettingsFile.Outcome {
        let names = names
        var moves = [String: [CodexHooks.Slot: CodexHooks.Slot?]]()
        var before: Data?
        var written: Data?
        let outcome = try file.apply(beforeCommit: {}) { original, backupExists in
            let decided = try Self.decide(change, original: original, backupExists: backupExists)
            moves = decided.moves
            before = original
            written = decided.plan.text
            if decided.plan.text != nil {
                do { _ = try renamedConfig(names: names, moves: moves) } catch {
                    let why = (error as? ClaudeSettingsFile.Refusal)?.reason ?? "\(error)"
                    throw ClaudeSettingsFile.Refusal(why + "; cozydev left \(CodexHooks.file) and \(CodexTrust.file) as they were")
                }
            }
            return decided.plan
        }
        // The config is opened only when another's approval moves: a new install, one in place, or a removal with
        // nothing after ours never reads it.
        guard outcome != .unchanged, Self.othersMove(moves) else { return outcome }
        do {
            try betweenWrites()
            try configFile.apply(beforeCommit: {}) { original, backupExists in
                guard let original else { return ClaudeSettingsFile.Plan(text: nil, backUp: false) }
                let new = try Self.renaming(original, names: names, moves: moves)
                return ClaudeSettingsFile.Plan(text: new, backUp: new != nil && !backupExists)
            }
        } catch {
            let why = (error as? ClaudeSettingsFile.Refusal)?.reason ?? "\(error)"
            // The hooks file goes back as it was, unless someone has written it since.
            let putBack: Bool
            do {
                let back = try file.apply(beforeCommit: {}) { now, _ in
                    ClaudeSettingsFile.Plan(text: now == written ? before : nil, backUp: false)
                }
                putBack = back != .unchanged
            } catch {
                putBack = false
            }
            if putBack { throw ClaudeSettingsFile.Refusal(why + "; cozydev left \(CodexHooks.file) as it was") }
            throw ClaudeSettingsFile.Refusal(why + "; cozydev changed Codex's hooks file and could not put it back, "
                + "and did not change \(CodexTrust.file), so Codex may ask again for hooks that moved: approve them under "
                + "/hooks in Codex, or turn cozydev's hooks on again")
        }
        return outcome
    }

    /// Whether a hook moves to another place, so that its approval must move with it.
    static func othersMove(_ moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]]) -> Bool {
        moves.values.contains { $0.values.contains { $0 != nil } }
    }

    /// The config as it would be written, read now: nil when nothing in it changes. Throws the refusal of a config
    /// that cannot be read or changed safely.
    private func renamedConfig(names: [String], moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]]) throws -> Data? {
        guard Self.othersMove(moves) else { return nil }
        let file = configFile
        guard let original = try file.load(try file.resolved()).0 else { return nil }
        return try Self.renaming(original, names: names, moves: moves)
    }

    /// The config's bytes with the approvals moved, nil when nothing in it changes.
    private static func renaming(_ original: Data, names: [String], moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]]) throws -> Data? {
        guard othersMove(moves) else { return nil }
        let (mark, text) = try ClaudeSettingsFile.decode(original, noun: CodexTrust.file)
        guard let text else { return nil }
        let new = try CodexTrust.renaming(text, files: names, moves: moves)
        return new == text ? nil : mark + Data(new.utf8)
    }
}
