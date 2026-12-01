import Foundation

/// What a Claude Code hook tells cozydev, once the helper has kept only what is needed: the event, the session's
/// id, a tool call's id and kind (never the tool's name or input), a subagent's id, and whether a command that
/// succeeded was a git commit (a yes or a no, never the command), and whether a turn ended with only shells or
/// monitors behind it (a yes or a no, never what they run).
public enum HookEvent: Equatable, Sendable {
    case sessionStart(session: String), sessionEnd(session: String)
    /// `agent` is the subagent the call was made in, nil in the main conversation.
    case promptSubmitted, toolStarted(call: String, kind: ToolKind, agent: String? = nil)
    /// `commit` says the call was a `git commit` that succeeded (`GitCommit`). It is the one thing kept from a
    /// tool's input, and it is a yes or a no.
    case toolEnded(call: String, commit: Bool = false)
    case agentStarted(String), agentStopped(String), compactStarted, compactEnded
    /// `rests` says the turn ended with only shells or monitors left in the background, which is all that is kept
    /// of `background_tasks`.
    case turnEnded(rests: Bool = false)
    /// The context window's fill, a whole percent in 1...100, from the status line.
    case contextFill(session: String, percent: Int)
}

/// The kind a tool's call shows, as solar-clawd's `activityKindOf` (`hooks/activity.ts:15-42`) gives it. An Agent
/// call leaves the kind to what its subagent does, and a question to the person shows as a wait already, so both
/// are `none`. Any other tool, an MCP server's among them, is `other`.
public enum ToolKinds {
    static let kinds: [String: ToolKind] = [
        "Bash": .command, "BashOutput": .command, "KillShell": .command,
        "Edit": .edit, "Write": .edit, "MultiEdit": .edit, "NotebookEdit": .edit,
        "Read": .read, "Grep": .read, "Glob": .read, "LS": .read, "NotebookRead": .read, "ToolSearch": .read,
        "WebFetch": .web, "WebSearch": .web,
    ]

    public static func kind(of toolName: String) -> ToolKind {
        if toolName == "Agent" || toolName == "Task" || toolName == "AskUserQuestion" { return .none }
        return kinds[toolName] ?? .other
    }
}

/// One line from the helper to the app: which tab, when, and what happened. On the wire it is one line of JSON
/// of at most 512 bytes, whatever the hook was given, since every id is cut to plain characters and a length.
public struct HookLine: Equatable, Sendable {
    public var tab: UUID
    public var time: Date
    public var event: HookEvent

    /// The longest line either side makes or takes.
    public static let longest = 512
    /// The longest id kept. Claude Code's are UUIDs and `toolu_` ids, well under this.
    static let longestID = 96

    public init(tab: UUID, time: Date, event: HookEvent) {
        self.tab = tab
        self.time = time
        self.event = event
    }

    /// From Claude Code's stdin JSON and the environment; nil when it is not one cozydev keeps or COZYDEV_TAB is missing.
    public init?(hookJSON: Data, environment: [String: String], now: Date) {
        guard let tab = environment["COZYDEV_TAB"].flatMap(UUID.init(uuidString:)),
            let json = try? JSONSerialization.jsonObject(with: hookJSON) as? [String: Any],
            let name = json["hook_event_name"] as? String
        else { return nil }
        func id(_ key: String) -> String? { (json[key] as? String).flatMap(Self.plainID) }
        let agent = id("agent_id")
        let event: HookEvent
        switch name {
        case "SessionStart", "SessionEnd":
            guard let session = id("session_id") else { return nil }
            event = name == "SessionStart" ? .sessionStart(session: session) : .sessionEnd(session: session)
        case "UserPromptSubmit":
            event = .promptSubmitted
        case "PreToolUse":
            guard let call = id("tool_use_id"), let tool = json["tool_name"] as? String else { return nil }
            event = .toolStarted(call: call, kind: ToolKinds.kind(of: tool), agent: agent)
        case "PostToolUse", "PostToolUseFailure":
            guard let call = id("tool_use_id") else { return nil }
            // The one place a tool's input is read: a Bash command that succeeded, for whether it was a commit.
            // The answer is all that is kept of it. A command that fails comes as PostToolUseFailure.
            var commit = false
            if name == "PostToolUse", json["tool_name"] as? String == "Bash",
               let command = (json["tool_input"] as? [String: Any])?["command"] as? String {
                commit = GitCommit.names(command)
            }
            event = .toolEnded(call: call, commit: commit)
        case "SubagentStart", "SubagentStop":
            guard let agent else { return nil }
            event = name == "SubagentStart" ? .agentStarted(agent) : .agentStopped(agent)
        case "PreCompact", "PostCompact":
            // As solar-clawd: a subagent's compaction, or one ahead of time, is not the conversation's.
            guard json["agent_id"] == nil, json["trigger"] as? String != "precompute" else { return nil }
            event = name == "PreCompact" ? .compactStarted : .compactEnded
        case "Stop", "StopFailure":
            guard json["agent_id"] == nil else { return nil }
            event = .turnEnded(rests: name == "Stop" && Self.onlyShellsOrMonitors(json["background_tasks"]))
        default:
            return nil
        }
        self.init(tab: tab, time: now, event: event)
    }

    /// From Claude Code's status line JSON: the session's id and the context's fill, and nothing else of it. Nil
    /// without COZYDEV_TAB, a session id, or a fill that is a reading (`StatusLine.percent`).
    public init?(statusJSON: Data, environment: [String: String], now: Date) {
        guard let tab = environment["COZYDEV_TAB"].flatMap(UUID.init(uuidString:)),
            let json = try? JSONSerialization.jsonObject(with: statusJSON) as? [String: Any],
            let session = (json["session_id"] as? String).flatMap(Self.plainID),
            let percent = StatusLine.percent(in: json)
        else { return nil }
        self.init(tab: tab, time: now, event: .contextFill(session: session, percent: percent))
    }

    /// The app's side: nil for anything but a line `line` would make.
    public init?(line: String) {
        guard line.utf8.count <= Self.longest,
            let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let tab = (json["tab"] as? String).flatMap(UUID.init(uuidString:)),
            let number = json["t"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
            let name = json["e"] as? String
        else { return nil }
        let seconds = number.doubleValue
        guard seconds.isFinite else { return nil }
        // An id present must be one the helper could have sent.
        func id(_ key: String) -> String?? {
            guard let value = json[key] else { return .some(nil) }
            guard let text = value as? String, Self.plainID(text) == text else { return nil }
            return .some(text)
        }
        guard let call = id("call"), let agent = id("agent"), let session = id("session") else { return nil }
        // The commit flag is "1" on a tool's end, or it is not there.
        let commit = json["commit"] != nil
        if commit { guard name == "toolEnded", json["commit"] as? String == "1" else { return nil } }
        // So is the rest's flag on a turn's end.
        let rests = json["bg"] != nil
        if rests { guard name == "turnEnded", json["bg"] as? String == "1" else { return nil } }
        // The fill's percent is the decimal text of 1...100, and belongs to a fill alone.
        var percent: Int?
        if json["pct"] != nil {
            guard name == "fill", let text = json["pct"] as? String, (1...3).contains(text.utf8.count),
                text.utf8.allSatisfy({ (48...57).contains($0) }), text.first != "0",
                let value = Int(text), value <= 100
            else { return nil }
            percent = value
        }
        let event: HookEvent
        switch name {
        case "sessionStart", "sessionEnd":
            guard let session else { return nil }
            event = name == "sessionStart" ? .sessionStart(session: session) : .sessionEnd(session: session)
        case "prompt": event = .promptSubmitted
        case "toolStarted":
            guard let call, let kind = (json["kind"] as? String).flatMap(ToolKind.init(rawValue:)) else { return nil }
            event = .toolStarted(call: call, kind: kind, agent: agent)
        case "toolEnded":
            guard let call else { return nil }
            event = .toolEnded(call: call, commit: commit)
        case "agentStarted", "agentStopped":
            guard let agent else { return nil }
            event = name == "agentStarted" ? .agentStarted(agent) : .agentStopped(agent)
        case "compactStarted": event = .compactStarted
        case "compactEnded": event = .compactEnded
        case "turnEnded": event = .turnEnded(rests: rests)
        case "fill":
            guard let session, let percent else { return nil }
            event = .contextFill(session: session, percent: percent)
        default: return nil
        }
        self.init(tab: tab, time: Date(timeIntervalSince1970: seconds), event: event)
    }

    /// One line of JSON, without its newline. Every value is a plain id, a kind, a name, a number or a flag's "1",
    /// so nothing in it needs escaping.
    public var line: String {
        var fields: [(String, String)] = []
        switch event {
        case .sessionStart(let session): fields = [("e", "sessionStart"), ("session", session)]
        case .sessionEnd(let session): fields = [("e", "sessionEnd"), ("session", session)]
        case .promptSubmitted: fields = [("e", "prompt")]
        case .toolStarted(let call, let kind, let agent):
            fields = [("e", "toolStarted"), ("call", call), ("kind", kind.rawValue)]
            if let agent { fields.append(("agent", agent)) }
        case .toolEnded(let call, let commit):
            fields = [("e", "toolEnded"), ("call", call)]
            if commit { fields.append(("commit", "1")) }
        case .agentStarted(let agent): fields = [("e", "agentStarted"), ("agent", agent)]
        case .agentStopped(let agent): fields = [("e", "agentStopped"), ("agent", agent)]
        case .compactStarted: fields = [("e", "compactStarted")]
        case .compactEnded: fields = [("e", "compactEnded")]
        case .turnEnded(let rests):
            fields = [("e", "turnEnded")]
            if rests { fields.append(("bg", "1")) }
        case .contextFill(let session, let percent): fields = [("e", "fill"), ("session", session), ("pct", String(percent))]
        }
        // Ids made in code are cut here too, so the bound holds for any event.
        let text = fields.map { key, value in "\"\(key)\":\"\(key == "e" ? value : Self.plainID(value) ?? "")\"" }
        let time = String(format: "%.3f", time.timeIntervalSince1970)
        return "{\"tab\":\"\(tab.uuidString)\",\"t\":\(time)," + text.joined(separator: ",") + "}"
    }

    /// Whether `background_tasks` lists at least one task and every one is a shell or a monitor. Anything the
    /// documentation does not show, or a type the app does not know, is a no: the tab then works as it did.
    static func onlyShellsOrMonitors(_ value: Any?) -> Bool {
        guard let tasks = value as? [Any], !tasks.isEmpty else { return false }
        return tasks.allSatisfy { task in
            let type = (task as? [String: Any])?["type"] as? String
            return type == "shell" || type == "monitor"
        }
    }

    /// The id with only letters, digits and `_ - . :` kept, cut to `longestID`; nil when nothing is left.
    static func plainID(_ text: String) -> String? {
        var kept = ""
        for scalar in text.unicodeScalars {
            guard kept.utf8.count < longestID else { break }
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", "_", "-", ".", ":": kept.unicodeScalars.append(scalar)
            default: continue
            }
        }
        return kept.isEmpty ? nil : kept
    }
}
