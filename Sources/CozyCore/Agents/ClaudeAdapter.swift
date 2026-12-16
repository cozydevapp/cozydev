import Foundation

/// Claude Code's hooks read as cozydev's events. Of the hook's JSON it keeps the event's name, a tool call's id and
/// kind, a subagent's id, and flags and counts; the one look at a tool's input is `GitCommit.names`, whose answer is
/// a flag. The shapes are those Claude Code 2.1.348 sent (`Fixtures/hooks/claude/`), and for the hooks that never
/// came in the recording, those its documentation gives.
public enum ClaudeAdapter {
    /// The event a hook's JSON tells, or nil when it is not one cozydev keeps.
    public static func event(_ json: [String: Any]) -> HookEvent? {
        guard let name = json["hook_event_name"] as? String else { return nil }
        func id(_ key: String) -> String? { (json[key] as? String).flatMap(HookLine.plainID) }
        let agent = id("agent_id")
        // A turn's end, an interruption and a plan's steps are the conversation's alone: in a subagent they are its
        // own, and say nothing of the turn.
        let inConversation = json["agent_id"] == nil
        switch name {
        case "SessionStart", "SessionEnd":
            guard let session = id("session_id") else { return nil }
            return name == "SessionStart" ? .sessionStart(session: session) : .sessionEnd(session: session)
        case "UserPromptSubmit":
            return .promptSubmitted
        case "PreToolUse":
            guard let call = id("tool_use_id"), let tool = json["tool_name"] as? String else { return nil }
            // A question to the person is a wait, named by its call so that its end ends the wait.
            if tool == "AskUserQuestion" { return .asked(call: call) }
            return .toolStarted(call: call, kind: ToolKinds.kind(of: tool), agent: agent)
        case "PermissionRequest":
            // Claude Code sends no call's id with it: the question is bound to the newest open call of its kind.
            return .asked(call: id("tool_use_id"), kind: (json["tool_name"] as? String).map(ToolKinds.kind(of:)))
        case "Notification":
            // The permission prompt's notification always follows its PermissionRequest, and the idle one asks
            // for nothing; a dialog an MCP server opens asks, and a turn held at the usage limit goes on.
            switch json["notification_type"] as? String {
            case "elicitation_dialog": return .asked()
            case "quota_auto_resume_fired": return .resumed
            default: return nil
            }
        case "PostToolUse", "PostToolUseFailure":
            guard let call = id("tool_use_id") else { return nil }
            // The one place a tool's input is read: a Bash command that succeeded, for whether it was a commit.
            // The answer is all that is kept of it. A command that fails comes as PostToolUseFailure.
            var commit = false
            if name == "PostToolUse", json["tool_name"] as? String == "Bash",
               let command = (json["tool_input"] as? [String: Any])?["command"] as? String {
                commit = GitCommit.names(command)
            }
            return .toolEnded(call: call, commit: commit, agent: agent)
        case "SubagentStart", "SubagentStop":
            guard let agent else { return nil }
            return name == "SubagentStart" ? .agentStarted(agent) : .agentStopped(agent)
        case "PreCompact", "PostCompact":
            // As solar-clawd: a subagent's compaction, or one ahead of time, is not the conversation's.
            guard inConversation, json["trigger"] as? String != "precompute" else { return nil }
            return name == "PreCompact" ? .compactStarted : .compactEnded
        case "Interrupt":
            // A denial and an Esc alike; no Stop follows either.
            return inConversation ? .interrupted : nil
        case "TaskCreated":
            return inConversation ? .stepAdded : nil
        case "TaskCompleted":
            return inConversation ? .stepDone : nil
        case "Stop":
            guard inConversation else { return nil }
            let tasks = json["background_tasks"]
            return .turnEnded(rests: onlyShellsOrMonitors(tasks), background: behind(tasks))
        case "StopFailure":
            guard inConversation else { return nil }
            return .turnFailed(limit: json["error"] as? String == "rate_limit")
        default:
            return nil
        }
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

    /// How many tasks `background_tasks` lists, held to `TabAgent.agentCap` as every count a theme reads is held.
    /// Only an entry that is an object is a task.
    static func behind(_ value: Any?) -> Int {
        guard let tasks = value as? [Any] else { return 0 }
        return min(tasks.filter { $0 is [String: Any] }.count, TabAgent.agentCap)
    }
}
