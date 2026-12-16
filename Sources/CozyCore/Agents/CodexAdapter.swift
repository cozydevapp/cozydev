import Foundation

/// Codex's hooks read as cozydev's events, in the same words as Claude Code's (`ClaudeAdapter`). Of the hook's JSON
/// it keeps the event's name, a tool call's id and kind, a subagent's id, and flags; the one look at a tool's input
/// is `GitCommit.names`, whose answer is a flag. The shapes are those codex-cli 0.178.0 sent
/// (`Fixtures/hooks/codex/`).
public enum CodexAdapter {
    /// The event a hook's JSON tells, or nil when it is not one cozydev keeps.
    public static func event(_ json: [String: Any]) -> HookEvent? {
        guard let name = json["hook_event_name"] as? String else { return nil }
        func id(_ key: String) -> String? { (json[key] as? String).flatMap(HookLine.plainID) }
        let agent = id("agent_id")
        // A subagent's hooks carry the conversation's session and an agent_id of their own; a turn's end, an
        // interruption, a compaction and a model request in a subagent are its own, and say nothing of the turn.
        let inConversation = json["agent_id"] == nil
        let tool = json["tool_name"] as? String
        switch name {
        case "SessionStart", "SessionEnd":
            guard let session = id("session_id") else { return nil }
            return name == "SessionStart" ? .sessionStart(session: session) : .sessionEnd(session: session)
        case "UserPromptSubmit":
            return .promptSubmitted
        case "PreToolUse":
            guard let call = id("tool_use_id"), let tool else { return nil }
            return .toolStarted(call: call, kind: kind(of: tool), agent: agent)
        case "PermissionRequest":
            // Codex sends it before its call starts and with no call's id: the question names the kind of call,
            // and is bound to the next call of that kind to start.
            return .asked(call: id("tool_use_id"), kind: tool.map(kind(of:)))
        case "PostToolUse":
            guard let call = id("tool_use_id") else { return nil }
            // The one place a tool's input is read: a command of any tool that runs one, for whether it was a commit. The answer is all
            // that is kept of it. Codex's hook gives the command's output alone, with no exit code, so a commit that
            // failed is counted as one too.
            var commit = false
            if let tool, kinds[tool] == .command, let command = (json["tool_input"] as? [String: Any])?["command"] as? String {
                commit = GitCommit.names(command)
            }
            return .toolEnded(call: call, commit: commit, agent: agent)
        case "PostModelRequest":
            // A subagent's request is its own: neither its failure nor its success moves the conversation's.
            guard inConversation else { return nil }
            // A request that Codex gave up itself (`cancelled`) neither failed nor ended well, so it says nothing.
            // Whether a failed one met the usage limit is read from the session's rollout, not from here.
            switch json["status"] as? String {
            case "completed": return .requestEnded(failed: false)
            case "failed": return .requestEnded(failed: true, limit: false)
            default: return nil
            }
        case "SubagentStart", "SubagentStop":
            guard let agent else { return nil }
            return name == "SubagentStart" ? .agentStarted(agent) : .agentStopped(agent)
        case "PreCompact", "PostCompact":
            guard inConversation else { return nil }
            return name == "PreCompact" ? .compactStarted : .compactEnded
        case "Interrupt":
            // A denial and an Esc alike, with no reason given; no Stop follows either.
            return inConversation ? .interrupted : nil
        case "Stop":
            return inConversation ? .turnEnded() : nil
        default:
            // PreModelRequest among them: a request's start says nothing a theme reads.
            return nil
        }
    }

    static let kinds: [String: ToolKind] = [
        "Bash": .command, "exec_command": .command, "write_stdin": .command, "shell": .command, "local_shell": .command,
        "apply_patch": .edit,
        "read_file": .read, "list_dir": .read, "grep_files": .read, "view_image": .read, "tool_search": .read,
        "web_search": .web,
    ]

    /// A subagent's tools under the names Codex's source gives them without the namespace 0.178 sent.
    static let subagentTools: Set<String> = ["spawn_agent", "wait_agent", "send_input", "close_agent", "resume_agent"]

    /// The kind a Codex tool's call shows. A subagent's tools (in 0.178 named under `collaboration`, as
    /// `collaborationspawn_agent`) leave the kind to what the subagent does, so they are `none`; any other tool,
    /// an MCP server's among them, is `other`.
    public static func kind(of toolName: String) -> ToolKind {
        if toolName.hasPrefix("collaboration") || subagentTools.contains(toolName) { return .none }
        return kinds[toolName] ?? .other
    }

    /// The shells a hook's command may run through (Codex runs it as `$SHELL -lc <command>`), by their name.
    static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish", "tcsh", "csh"]

    /// Whether a process is a shell, by its executable's name.
    public static func isShell(_ image: ProcessImage) -> Bool {
        shells.contains((image.path as NSString).lastPathComponent)
    }

    /// The most processes above the helper that are read for the daemon: the shell or two between, and the one
    /// that ran it.
    public static let ancestorsRead = 4

    /// Whether a hook ran in Codex's shared daemon (`codex app-server`), from the processes above the helper,
    /// nearest first: the first that is not a shell is the one that ran the hook. A daemon is known by the word
    /// `app-server` among its arguments or by `app-server-daemon` in its path. When no such process was read, it
    /// may be the daemon, as Codex runs by default, and the answer is yes.
    public static func runsInDaemon(_ ancestors: [ProcessImage]) -> Bool {
        guard let runner = ancestors.first(where: { !isShell($0) }) else {
            return true
        }
        return runner.arguments.dropFirst().contains("app-server") || runner.path.contains("app-server-daemon")
    }

    /// The environment a Codex hook's line is read in. The daemon runs every session's hooks with the environment
    /// of the pane that started it, so its COZYDEV_TAB names no tab of the session's, and is dropped: its lines
    /// come from outside any tab.
    public static func environment(_ environment: [String: String], ancestors: [ProcessImage]) -> [String: String] {
        guard runsInDaemon(ancestors) else { return environment }
        var outside = environment
        outside["COZYDEV_TAB"] = nil
        return outside
    }
}
