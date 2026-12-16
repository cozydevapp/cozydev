import Foundation

/// The edit of Codex's `hooks.json` text that adds and removes cozydev's hook entries. Text in, text out; the file is
/// the user's, so everything but our own entries is kept as it was. The file has the shape of Claude Code's `hooks`
/// (an event's list of groups, each with its `hooks`), and is refused, with one reason, when it has another.
///
/// Codex keeps its approval of a hook under the hook's place, `<file>:<event>:<group>:<hook>` (probe P6), so the edit
/// says which places changed (`Edit.moves`): `CodexTrust` moves another's approval with its hook.
public enum CodexHooks {
    /// The events cozydev reads from Codex (`CodexAdapter`). A request's start says nothing, so it has none.
    public static let events = ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PermissionRequest",
        "PostToolUse", "PostModelRequest", "SubagentStart", "SubagentStop", "PreCompact", "PostCompact", "Interrupt",
        "Stop"]

    /// The file as a refusal names it.
    static let file = "Codex's hooks file"

    /// A hook's place in an event's list: its group's index and its index in that group.
    public struct Slot: Hashable, Sendable {
        public var group: Int
        public var hook: Int
        public init(group: Int, hook: Int) { self.group = group; self.hook = hook }
    }

    /// The text after an edit, and for each event the hooks whose place changed: to their new place, or to nil for
    /// cozydev's own that were taken out. A hook whose place stays is not named.
    public struct Edit {
        public var text: String
        public var moves: [String: [Slot: Slot?]]
    }

    /// A hook's line, `test -x H && exec H codex ; true`. Codex runs it through the person's shell (`$SHELL -lc`), so
    /// the helper is one quoted word and the line reads the same in sh, bash, zsh and fish. Where the helper is gone
    /// (another Mac, a cleaned state folder) it writes nothing and exits 0, as Claude Code's line does.
    public static func command(helper: String) -> String {
        let h = ClaudeSettings.shellQuoted(helper)
        return "test -x \(h) && exec \(h) codex ; true"
    }

    /// The entry cozydev writes under `event`. Codex 0.178 clamps a hook's timeout to 3 s and runs SessionEnd's hook
    /// in step whatever it says, warning at every start for either; so every entry has 3 s, and SessionEnd's runs in
    /// step without being told otherwise. The rest run without Codex waiting for them.
    static func entry(_ event: String, helper: String) -> OrderedJSON {
        var members: [(String, OrderedJSON)] = [("type", .string("command")), ("command", .string(command(helper: helper)))]
        if event != "SessionEnd" { members.append(("async", .bool(true))) }
        members.append(("timeout", .number("3")))
        return .object(members)
    }

    /// The bare line an earlier build of this pass wrote, still known as ours so that it is found and replaced.
    static func bareCommand(helper: String) -> String {
        ClaudeSettings.shellQuoted(helper) + " codex"
    }

    /// The text with cozydev's entry for every event; nil text is a new file. An entry of ours that is there is
    /// replaced where it stands; a new one goes in a group of its own after the groups that are there. Each entry is
    /// `entry(_:helper:)`'s.
    public static func installing(into text: String?, helper: String) throws -> String {
        try edit(text, helper: helper).text
    }

    /// The text without cozydev's entries. A group, an event or `hooks` that only we filled goes with them. Codex's
    /// approvals, kept in its `config.toml`, are not this file's (`CodexTrust`).
    public static func removing(from text: String) throws -> String {
        try edit(text, helper: nil).text
    }

    /// Installs for `helper`, or removes for nil, and says which hooks moved.
    public static func edit(_ text: String?, helper: String?) throws -> Edit {
        var top = try ClaudeSettings.topLevel(of: text ?? "{}", file: file)
        let found = try ClaudeSettings.hooksObject(in: top, file: file)
        var hooks = found ?? []
        var moves = [String: [Slot: Slot?]]()
        var removedAny = false
        var k = 0
        while k < hooks.count {
            let event = hooks[k].0
            guard case .array(let groups) = hooks[k].1 else { throw ClaudeSettings.notArray(event, file: file) }
            // Ours goes back where the first of ours stood, in an event cozydev still reads.
            var placing = events.contains(event) ? helper.map { entry(event, helper: $0) } : nil
            var kept = [OrderedJSON]()
            var moved = [Slot: Slot?]()
            var changed = false
            for (g, group) in groups.enumerated() {
                // A group of another shape holds no hook Codex runs; it is kept whole.
                guard case .object(var members) = group, let h = members.firstIndex(where: { $0.0 == "hooks" }),
                      case .array(let entries) = members[h].1 else { kept.append(group); continue }
                let to = kept.count
                var rest = [OrderedJSON]()
                var removed = [Int]()
                func record(_ i: Int) {
                    let from = Slot(group: g, hook: i), at = Slot(group: to, hook: rest.count - 1)
                    if from != at { moved[from] = at }
                }
                for (i, e) in entries.enumerated() {
                    if ourHelper(e) == nil {
                        rest.append(e)
                        record(i)
                    } else if let new = placing {
                        placing = nil
                        if new != e { changed = true }
                        rest.append(new)
                        record(i)
                    } else {
                        changed = true
                        removed.append(i)
                    }
                }
                for i in removed { moved[Slot(group: g, hook: i)] = .some(nil) }
                // A group only we filled goes, and the groups after it move up a place.
                if rest.isEmpty, !removed.isEmpty { continue }
                if rest == entries { kept.append(group); continue }
                members[h].1 = .array(rest)
                kept.append(.object(members))
            }
            if let new = placing {
                kept.append(.object([("hooks", .array([new]))]))
                changed = true
            }
            if !moved.isEmpty { moves[event] = moved }
            removedAny = removedAny || changed
            if helper == nil, kept.isEmpty, !groups.isEmpty {
                hooks.remove(at: k)
            } else {
                hooks[k].1 = .array(kept)
                k += 1
            }
        }
        if let helper {
            for event in events where !hooks.contains(where: { $0.0 == event }) {
                hooks.append((event, .array([.object([("hooks", .array([entry(event, helper: helper)]))])])))
            }
            ClaudeSettings.setHooks(&top, .object(hooks))
        } else if found != nil, removedAny {
            if hooks.isEmpty { top.removeAll { $0.0 == "hooks" } } else { ClaudeSettings.setHooks(&top, .object(hooks)) }
        }
        return Edit(text: OrderedJSON.object(top).pretty(), moves: moves)
    }

    /// True when every event has exactly one cozydev entry, and it is the entry `entry` writes for `helper`. The
    /// earlier bare line is ours but not installed, so turning the switch on writes the guarded one where it stood.
    public static func isInstalled(in text: String, helper: String) -> Bool {
        guard let top = try? ClaudeSettings.topLevel(of: text, file: file),
              let hooks = (try? ClaudeSettings.hooksObject(in: top, file: file)) ?? nil else { return false }
        for event in events {
            guard case .array(let groups)? = hooks.first(where: { $0.0 == event })?.1 else { return false }
            var found = [OrderedJSON]()
            for group in groups {
                guard case .object(let g) = group, case .array(let hs)? = g.first(where: { $0.0 == "hooks" })?.1 else { continue }
                for h in hs where ourHelper(h) != nil { found.append(h) }
            }
            if found != [entry(event, helper: helper)] { return false }
        }
        return true
    }

    /// The helper of an entry whose command is exactly a line cozydev writes, `command(helper:)` or the earlier
    /// `bareCommand(helper:)`, for a helper ending in `/cozydev-hook`; else nil.
    static func ourHelper(_ entry: OrderedJSON) -> String? {
        guard case .object(let m) = entry, case .string(let line)? = m.first(where: { $0.0 == "command" })?.1 else {
            return nil
        }
        var words = Substring(line)
        guard var helper = ClaudeSettings.nextWord(&words) else { return nil }
        if helper == "test", ClaudeSettings.nextWord(&words) == "-x", let h = ClaudeSettings.nextWord(&words) { helper = h }
        guard helper.hasSuffix("/cozydev-hook"),
              line == command(helper: helper) || line == bareCommand(helper: helper) else { return nil }
        return helper
    }
}
