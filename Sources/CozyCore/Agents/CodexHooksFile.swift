import Foundation

/// Codex's `hooks.json` on disk, changed the one way Claude Code's settings are (`ClaudeSettingsFile`): read,
/// decide, write a temporary file beside it, check that nobody wrote meanwhile, rename it into place, and keep a
/// backup of what was there at the first write. A link is followed; a file that is not what cozydev expects is
/// refused with one reason, and left as it was.
public struct CodexHooksFile {
    /// The path as the user knows it, which may be a symbolic link.
    public let path: String

    public init(path: String) {
        self.path = path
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
        let none = ClaudeSettingsFile.Plan(text: nil, backUp: false)
        let (mark, text) = try ClaudeSettingsFile.decode(original, noun: CodexHooks.file)
        let edited: String
        do {
            switch change {
            case .install(let helper):
                if let text, CodexHooks.isInstalled(in: text, helper: helper) { return none }
                edited = try CodexHooks.installing(into: text, helper: helper)
            case .uninstall:
                guard let text else { return none }
                edited = try CodexHooks.removing(from: text)
                // The same keys, values and order in another layout: there was nothing of ours to take out.
                if (try? OrderedJSON.parse(edited)) == (try? OrderedJSON.parse(text)) { return none }
            }
        } catch let e as ClaudeSettings.EditError {
            throw ClaudeSettingsFile.Refusal(e.reason)
        }
        let out = mark + Data(edited.utf8)
        if out == original { return none }
        return ClaudeSettingsFile.Plan(text: out, backUp: original != nil && !backupExists)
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
        try file.apply(beforeCommit: {}) { try Self.plan(.install(helper: helper), original: $0, backupExists: $1) }
    }

    @discardableResult
    public func uninstall() throws -> ClaudeSettingsFile.Outcome {
        try file.apply(beforeCommit: {}) { try Self.plan(.uninstall, original: $0, backupExists: $1) }
    }
}
