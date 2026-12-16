import Foundation

/// The edit of Codex's `hooks.json` text that adds and removes cozydev's hook entries. Text in, text out; the file is
/// the user's, so everything but our own entries is kept as it was. The file has the shape of Claude Code's `hooks`
/// (an event's list of groups, each with its `hooks`), and is refused, with one reason, when it has another.
public enum CodexHooks {
    /// The events cozydev reads from Codex (`CodexAdapter`). A request's start says nothing, so it has none.
    public static let events = ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PermissionRequest",
        "PostToolUse", "PostModelRequest", "SubagentStart", "SubagentStop", "PreCompact", "PostCompact", "Interrupt",
        "Stop"]

    /// The file as a refusal names it.
    static let file = "Codex's hooks file"

    /// A hook's line. Codex runs it through the person's shell (`$SHELL -lc`), so the helper is one quoted word, and
    /// `codex` tells the helper whose hook it is.
    public static func command(helper: String) -> String {
        ClaudeSettings.shellQuoted(helper) + " codex"
    }

    /// The text with cozydev's entry for every event, replacing any earlier one; nil text is a new file. Each entry
    /// goes in a group of its own after the groups that are there, because Codex keeps its approval of a hook by the
    /// group's place: another's hooks keep theirs. The entry is the shape the probe saw Codex run without waiting.
    public static func installing(into text: String?, helper: String) throws -> String {
        var top = try ClaudeSettings.topLevel(of: text ?? "{}", file: file)
        let entry = OrderedJSON.object([("hooks", .array([.object([
            ("type", .string("command")), ("command", .string(command(helper: helper))),
            ("async", .bool(true)), ("timeout", .number("5"))])]))])

        var hooks = try ClaudeSettings.hooksObject(in: top, file: file) ?? []
        _ = try ClaudeSettings.strip(&hooks, dropEmpty: false, file: file, ours: ourHelper)
        for event in events {
            if let k = hooks.firstIndex(where: { $0.0 == event }) {
                guard case .array(var groups) = hooks[k].1 else { throw ClaudeSettings.notArray(event, file: file) }
                groups.append(entry)
                hooks[k].1 = .array(groups)
            } else {
                hooks.append((event, .array([entry])))
            }
        }
        ClaudeSettings.setHooks(&top, .object(hooks))
        return OrderedJSON.object(top).pretty()
    }

    /// The text without cozydev's entries. A group, an event or `hooks` that only we filled goes with them. Codex's
    /// approvals, kept in its `config.toml`, are not this file's and stay.
    public static func removing(from text: String) throws -> String {
        var top = try ClaudeSettings.topLevel(of: text, file: file)
        if var hooks = try ClaudeSettings.hooksObject(in: top, file: file),
           try ClaudeSettings.strip(&hooks, dropEmpty: true, file: file, ours: ourHelper) {
            if hooks.isEmpty { top.removeAll { $0.0 == "hooks" } } else { ClaudeSettings.setHooks(&top, .object(hooks)) }
        }
        return OrderedJSON.object(top).pretty()
    }

    /// True when every event has exactly one cozydev entry, and it runs `helper`.
    public static func isInstalled(in text: String, helper: String) -> Bool {
        guard let top = try? ClaudeSettings.topLevel(of: text, file: file),
              let hooks = (try? ClaudeSettings.hooksObject(in: top, file: file)) ?? nil else { return false }
        for event in events {
            guard case .array(let groups)? = hooks.first(where: { $0.0 == event })?.1 else { return false }
            var found = [String]()
            for group in groups {
                guard case .object(let g) = group, case .array(let hs)? = g.first(where: { $0.0 == "hooks" })?.1 else { continue }
                for h in hs { if let c = ourHelper(h) { found.append(c) } }
            }
            if found != [helper] { return false }
        }
        return true
    }

    /// The helper of an entry whose command is exactly the line `command(helper:)` writes for a helper ending in
    /// `/cozydev-hook`, else nil.
    static func ourHelper(_ entry: OrderedJSON) -> String? {
        guard case .object(let m) = entry, case .string(let line)? = m.first(where: { $0.0 == "command" })?.1 else {
            return nil
        }
        var words = Substring(line)
        guard let helper = ClaudeSettings.nextWord(&words), helper.hasSuffix("/cozydev-hook"),
              line == command(helper: helper) else { return nil }
        return helper
    }
}
