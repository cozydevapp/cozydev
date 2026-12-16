import Foundation

/// What an agent's hook tells cozydev, once the helper has kept only what is needed: the event, the session's
/// id, a tool call's id and kind (never the tool's name or input), a subagent's id, and whether a command that
/// succeeded was a git commit (a yes or a no, never the command), whether a turn ended with only shells or
/// monitors behind it (a yes or a no, never what they run), and counts: of what still runs behind a turn, of a
/// plan's steps, and of the context and the usage windows spent.
public enum HookEvent: Equatable, Sendable {
    case sessionStart(session: String), sessionEnd(session: String)
    /// `agent` is the subagent the call was made in, nil in the main conversation.
    case promptSubmitted, toolStarted(call: String, kind: ToolKind, agent: String? = nil)
    /// `commit` says the call was a `git commit` that succeeded (`GitCommit`). It is the one thing kept from a
    /// tool's input, and it is a yes or a no.
    case toolEnded(call: String, commit: Bool = false)
    case agentStarted(String), agentStopped(String), compactStarted, compactEnded
    /// `rests` says the turn ended with only shells or monitors left in the background, which is all that is kept
    /// of `background_tasks`; `background` is how many tasks still run behind the turn, in 0...7.
    case turnEnded(rests: Bool = false, background: Int = 0)
    /// The agent waits on the person: a permission for a call, or a question.
    case asked(call: String? = nil, kind: ToolKind? = nil)
    /// The turn ended on an error; `limit` says the error was the plan's usage limit.
    case turnFailed(limit: Bool)
    /// One request to the model is over (Codex), and whether it failed, and on the limit.
    case requestEnded(failed: Bool, limit: Bool = false)
    case interrupted, resumed
    /// The whole plan as the agent wrote it: how many steps, in 0...99, and how many are done, never more.
    case plan(steps: Int, done: Int)
    /// One step more in the plan, or one step of it done.
    case stepAdded, stepDone
    /// What the agent says of its session: the context window's fill, a whole percent in 1...100 when it says
    /// one, and the usage windows it reports.
    case status(session: String, percent: Int?, usage: UsageWindows)
}

extension HookEvent {
    /// The session the event names, for those that name one.
    var session: String? {
        switch self {
        case .sessionStart(let session), .sessionEnd(let session), .status(let session, _, _): return session
        default: return nil
        }
    }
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

/// One line from the helper to the app: where it comes from, which agent and session, when, and what happened. On
/// the wire it is one line of JSON of at most 512 bytes, whatever the hook was given, since every id is cut to
/// plain characters and a length, and every count to its range.
public struct HookLine: Equatable, Sendable {
    /// A tab of the app's, or an agent outside any tab.
    public enum Origin: Equatable, Sendable { case tab(UUID), outside }
    public var origin: Origin
    public var kind: AgentKind
    public var session: String?
    public var time: Date
    public var event: HookEvent

    /// The longest line either side makes or takes.
    public static let longest = 512
    /// The longest id kept. Claude Code's are UUIDs and `toolu_` ids, well under this.
    static let longestID = 96

    public init(origin: Origin, kind: AgentKind, session: String?, time: Date, event: HookEvent) {
        self.origin = origin
        self.kind = kind
        self.session = session
        self.time = time
        self.event = event
    }

    /// A line from Claude Code in a tab, with the session its event names, if it names one.
    public init(tab: UUID, time: Date, event: HookEvent) {
        self.init(origin: .tab(tab), kind: .claude, session: event.session, time: time, event: event)
    }

    /// The tab the line comes from; nil from outside any tab.
    public var tab: UUID? {
        if case .tab(let tab) = origin { return tab }
        return nil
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
        self.init(tab: tab, time: now, event: .status(session: session, percent: percent, usage: UsageWindows()))
    }

    /// The fields each event may carry beside the line's own (`tab`, `k`, `session`, `t`, `e`). A field present on
    /// any other event is not one the helper could have sent, and the line is refused.
    static let fields: [String: Set<String>] = [
        "sessionStart": [], "sessionEnd": [], "prompt": [],
        "toolStarted": ["call", "kind", "agent"], "toolEnded": ["call", "commit"],
        "agentStarted": ["agent"], "agentStopped": ["agent"], "compactStarted": [], "compactEnded": [],
        "turnEnded": ["bg", "n"], "turnFailed": ["limit"], "request": ["failed", "limit"],
        "asked": ["call", "kind"], "interrupted": [], "resumed": [],
        "plan": ["steps", "done"], "stepAdded": [], "stepDone": [],
        "fill": ["pct", "u5", "u7", "r5", "r7"],
    ]
    static let anyField = fields.values.reduce(into: Set<String>()) { $0.formUnion($1) }

    /// The app's side: nil for anything but a line `line` would make.
    public init?(line: String) {
        guard line.utf8.count <= Self.longest,
            let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let number = json["t"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
            let name = json["e"] as? String, let allowed = Self.fields[name]
        else { return nil }
        let seconds = number.doubleValue
        // A time the helper could have sent: its own clock, from 1970 to the latest a line carries.
        guard seconds.isFinite, (0...Double(Self.latestSecond)).contains(seconds) else { return nil }
        guard json.keys.allSatisfy({ !Self.anyField.contains($0) || allowed.contains($0) }) else { return nil }
        // An id present must be one the helper could have sent.
        func id(_ key: String) -> String?? {
            guard let value = json[key] else { return .some(nil) }
            guard let text = value as? String, Self.plainID(text) == text else { return nil }
            return .some(text)
        }
        // A flag is "1", or it is not there.
        func flag(_ key: String) -> Bool? {
            guard let value = json[key] else { return false }
            return value as? String == "1" ? true : nil
        }
        // A count is the decimal text of a number in its range, without a leading zero.
        func count(_ key: String, _ range: ClosedRange<Int>) -> Int?? {
            guard let value = json[key] else { return .some(nil) }
            guard let text = value as? String, (1...12).contains(text.utf8.count),
                text.utf8.allSatisfy({ (48...57).contains($0) }), text == "0" || text.first != "0",
                let number = Int(text), range.contains(number)
            else { return nil }
            return .some(number)
        }
        guard let call = id("call"), let agent = id("agent"), let session = id("session"),
            let commit = flag("commit"), let rests = flag("bg"), let limit = flag("limit"), let failed = flag("failed"),
            let background = count("n", 1...7), let steps = count("steps", 0...99), let done = count("done", 0...99),
            let percent = count("pct", 1...100),
            let used5 = count("u5", 0...100), let used7 = count("u7", 0...100),
            let reset5 = count("r5", 0...Self.latestSecond), let reset7 = count("r7", 0...Self.latestSecond)
        else { return nil }
        // A window's reset belongs to a window that says how much of it is used.
        guard used5 != nil || reset5 == nil, used7 != nil || reset7 == nil else { return nil }
        // The origin: a tab, or outside any tab, where the line must say which agent and which session.
        let origin: Origin
        if let value = json["tab"] {
            guard let tab = (value as? String).flatMap(UUID.init(uuidString:)) else { return nil }
            origin = .tab(tab)
        } else {
            guard json["k"] != nil, session != nil else { return nil }
            origin = .outside
        }
        // A line from a helper of before the agent's kind was sent is Claude Code's.
        var kind = AgentKind.claude
        if let value = json["k"] {
            guard let named = (value as? String).flatMap(AgentKind.init(rawValue:)) else { return nil }
            kind = named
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
        case "turnEnded": event = .turnEnded(rests: rests, background: background ?? 0)
        case "turnFailed": event = .turnFailed(limit: limit)
        case "request":
            // A request is on the limit only when it failed.
            guard failed || !limit else { return nil }
            event = .requestEnded(failed: failed, limit: limit)
        case "asked":
            var tool: ToolKind?
            if let value = json["kind"] {
                guard let named = (value as? String).flatMap(ToolKind.init(rawValue:)) else { return nil }
                tool = named
            }
            event = .asked(call: call, kind: tool)
        case "interrupted": event = .interrupted
        case "resumed": event = .resumed
        case "plan":
            guard let steps, let done, done <= steps else { return nil }
            event = .plan(steps: steps, done: done)
        case "stepAdded": event = .stepAdded
        case "stepDone": event = .stepDone
        case "fill":
            guard let session else { return nil }
            let usage = UsageWindows(
                five: used5.map { UsageWindow(used: $0, resetsAt: reset5.map(Self.date)) },
                week: used7.map { UsageWindow(used: $0, resetsAt: reset7.map(Self.date)) })
            event = .status(session: session, percent: percent, usage: usage)
        default: return nil
        }
        self.init(origin: origin, kind: kind, session: session, time: Date(timeIntervalSince1970: seconds), event: event)
    }

    /// The latest time and reset a line carries, in seconds since 1970: twelve digits.
    public static let latestSecond = 999_999_999_999

    static func date(_ seconds: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(seconds)) }

    /// One line of JSON, without its newline. Every value is a plain id, a kind, a name, a number or a flag's "1",
    /// so nothing in it needs escaping.
    public var line: String {
        func clamped(_ value: Int, _ range: ClosedRange<Int>) -> String { String(min(max(value, range.lowerBound), range.upperBound)) }
        func reset(_ date: Date) -> String {
            let seconds = date.timeIntervalSince1970.rounded(.down)
            guard seconds.isFinite, seconds > 0 else { return "0" }
            return seconds >= Double(Self.latestSecond) ? String(Self.latestSecond) : String(Int(seconds))
        }
        var fields: [(String, String)] = []
        switch event {
        case .sessionStart: fields = [("e", "sessionStart")]
        case .sessionEnd: fields = [("e", "sessionEnd")]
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
        case .turnEnded(let rests, let background):
            fields = [("e", "turnEnded")]
            if rests { fields.append(("bg", "1")) }
            if background > 0 { fields.append(("n", clamped(background, 1...7))) }
        case .turnFailed(let limit):
            fields = [("e", "turnFailed")]
            if limit { fields.append(("limit", "1")) }
        case .requestEnded(let failed, let limit):
            fields = [("e", "request")]
            if failed { fields.append(("failed", "1")) }
            if failed, limit { fields.append(("limit", "1")) }
        case .asked(let call, let kind):
            fields = [("e", "asked")]
            if let call { fields.append(("call", call)) }
            if let kind { fields.append(("kind", kind.rawValue)) }
        case .interrupted: fields = [("e", "interrupted")]
        case .resumed: fields = [("e", "resumed")]
        case .plan(let steps, let done):
            let steps = min(max(steps, 0), 99)
            fields = [("e", "plan"), ("steps", String(steps)), ("done", clamped(done, 0...steps))]
        case .stepAdded: fields = [("e", "stepAdded")]
        case .stepDone: fields = [("e", "stepDone")]
        case .status(_, let percent, let usage):
            fields = [("e", "fill")]
            if let percent { fields.append(("pct", clamped(percent, 1...100))) }
            for (window, used, resets) in [(usage.five, "u5", "r5"), (usage.week, "u7", "r7")] {
                guard let window else { continue }
                fields.append((used, clamped(window.used, 0...100)))
                if let date = window.resetsAt { fields.append((resets, reset(date))) }
            }
        }
        // Ids made in code are cut here too, so the bound holds for any event. The kinds, names and counts are
        // written by this code alone.
        let plain: Set<String> = ["call", "agent"]
        let text = fields.map { key, value in "\"\(key)\":\"\(plain.contains(key) ? Self.plainID(value) ?? "" : value)\"" }
        var head: [String] = []
        if let tab { head.append("\"tab\":\"\(tab.uuidString)\"") }
        head.append("\"k\":\"\(kind.rawValue)\"")
        // The events that name a session read it from the line, so a line whose event names another session than
        // its own is written with an empty one, which no reader takes.
        if let named = event.session, let session, named != session {
            head.append("\"session\":\"\"")
        } else if let session = event.session ?? session {
            head.append("\"session\":\"\(Self.plainID(session) ?? "")\"")
        }
        // The time to the millisecond, held to the range a reader takes, so its text stays within the bound.
        let seconds = time.timeIntervalSince1970
        let milliseconds = seconds.isFinite ? min(max((seconds * 1000).rounded(), 0), Double(Self.latestSecond) * 1000) : 0
        head.append("\"t\":" + String(format: "%.3f", milliseconds / 1000))
        return "{" + (head + text).joined(separator: ",") + "}"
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
