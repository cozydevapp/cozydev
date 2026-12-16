import Foundation
import Testing
@testable import CozyCore

/// Claude Code's hooks as Claude Code 2.1.348 sent them (`Fixtures/hooks/claude/`, scrubbed; its README says which
/// one was made), and, where a hook never came in the recording, JSON made in the shape Claude Code's documentation
/// gives, which each test says.
enum ClaudeFixtures {
    static let folder = Bundle.module.resourceURL!.appendingPathComponent("hooks/claude")
    static let session = "6a01cd88-928f-72ce-5a07-005339439f70"

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: folder.appendingPathComponent(name + ".json"))
    }

    static func json(_ name: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data(name)) as? [String: Any])
    }

    static func event(_ name: String) throws -> HookEvent? { ClaudeAdapter.event(try json(name)) }

    /// A fixture with `fields` set, or removed where the value is nil.
    static func event(_ name: String, _ fields: [String: Any?]) throws -> HookEvent? {
        var object = try json(name)
        for (key, value) in fields { object[key] = value }
        return ClaudeAdapter.event(object)
    }

    /// Every hook the fixtures hold: one a file, and one a line of each recorded turn.
    static func all() throws -> [(String, [String: Any])] {
        var found: [(String, [String: Any])] = []
        for file in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() {
            let data = try Data(contentsOf: folder.appendingPathComponent(file))
            if file.hasSuffix(".json") {
                found.append((file, try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])))
            } else if file.hasSuffix(".jsonl") {
                for (n, line) in String(decoding: data, as: UTF8.self).split(separator: "\n").enumerated() {
                    let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
                    found.append(("\(file):\(n + 1)", try #require(object)))
                }
            }
        }
        return found
    }
}

@Suite struct ClaudeAdapterTests {
    typealias C = ClaudeFixtures

    @Test func aPermissionRequestAsksForItsToolsKind() throws {
        // Claude Code 2.1.348 sends no tool_use_id with it: the question names the kind of call alone.
        #expect(try C.event("PermissionRequest") == .asked(call: nil, kind: .command))
        // A question to the person asks for permission too, and its kind shows nothing of its own.
        #expect(try C.event("PermissionRequest-AskUserQuestion") == .asked(call: nil, kind: ToolKind.none))
        // A version that sends the call's id has the question name it.
        #expect(try C.event("PermissionRequest", ["tool_use_id": "toolu_20DDISnfvHZ3i5O2QRGaYz3H"])
            == .asked(call: "toolu_20DDISnfvHZ3i5O2QRGaYz3H", kind: .command))
    }

    @Test func aQuestionToThePersonAsksAndNamesItsCall() throws {
        #expect(try C.event("PreToolUse-AskUserQuestion") == .asked(call: "toolu_09Gm4nLo6HGgHVBvxyGLuzQ8"))
        // A dialog an MCP server opens asks too; it never came in the recording, so it is the recorded
        // notification with the type the documentation gives.
        #expect(try C.event("Notification-permission_prompt", ["notification_type": "elicitation_dialog"]) == .asked())
        // The permission prompt's notification always followed its PermissionRequest, and the idle one asks for
        // nothing: neither is an event.
        #expect(try C.event("Notification-permission_prompt") == nil)
        #expect(try C.event("Notification-idle_prompt") == nil)
    }

    @Test func aTurnHeldAtTheLimitResumesWhenItsWindowOpens() throws {
        // Made from the recorded notification with the type the documentation gives: a limit cannot be provoked.
        #expect(try C.event("Notification-idle_prompt", ["notification_type": "quota_auto_resume_fired"]) == .resumed)
    }

    @Test func aTurnThatFailedKeepsItsKind() throws {
        // The bug that was: a failed turn read as one that ended well.
        #expect(try C.event("StopFailure-rate_limit") == .turnFailed(limit: true))
        #expect(try C.event("StopFailure") == .turnFailed(limit: false))
        #expect(try C.event("StopFailure", ["error": nil]) == .turnFailed(limit: false))
    }

    @Test func aStopCountsWhatRunsBehindIt() throws {
        // A subagent and a shell: two behind the turn, and not only shells, so the turn does not rest.
        #expect(try C.event("Stop-background") == .turnEnded(rests: false, background: 2))
        #expect(try C.event("Stop") == .turnEnded())
        // Nine shells are held to seven, and a turn with only shells behind it rests.
        let shells = (0..<9).map { ["id": "t\($0)", "type": "shell", "status": "running", "command": "x"] }
        #expect(try C.event("Stop", ["background_tasks": shells]) == .turnEnded(rests: true, background: 7))
    }

    @Test func aSubagentsInterruptAndTasksAreNotTheConversations() throws {
        // A denial and an Esc both end the turn's work, and no Stop follows either.
        #expect(try C.event("Interrupt-permission_denied") == .interrupted)
        #expect(try C.event("Interrupt-stop") == .interrupted)
        // TaskCreated and TaskCompleted never came in an interactive session (no task tools): these are made in the
        // shape the documentation gives.
        let created: [String: Any] = [
            "session_id": C.session, "hook_event_name": "TaskCreated", "task_id": "1", "task_subject": "x",
        ]
        var completed = created
        completed["hook_event_name"] = "TaskCompleted"
        #expect(ClaudeAdapter.event(created) == .stepAdded)
        #expect(ClaudeAdapter.event(completed) == .stepDone)
        // In a subagent each of them is the subagent's own, and nothing of the conversation's.
        for name in ["Interrupt-stop", "StopFailure", "Stop"] {
            #expect(try C.event(name, ["agent_id": "6388ea43519798fbd"]) == nil, "\(name)")
        }
        for var task in [created, completed] {
            task["agent_id"] = "6388ea43519798fbd"
            #expect(ClaudeAdapter.event(task) == nil)
        }
        // The stop of a subagent that never started, which follows every turn, is a subagent's stop like any other.
        #expect(try C.event("SubagentStop-unstarted") == .agentStopped("2995bb3006d39abbd"))
    }

    @Test func aHookOutsideATabIsALineThatNamesItsSession() throws {
        let now = Date(timeIntervalSince1970: 1_762_500_000)
        let line = try #require(HookLine(kind: .claude, hookJSON: try C.data("PreToolUse"), environment: [:], now: now))
        #expect(line.origin == .outside)
        #expect(line.kind == .claude)
        #expect(line.session == C.session)
        #expect(line.event == .toolStarted(call: "toolu_20DDISnfvHZ3i5O2QRGaYz3H", kind: .command))
        #expect(HookLine(line: line.line) == line)
        // In a tab the line names its session too.
        let tab = UUID()
        let inTab = try #require(HookLine(hookJSON: try C.data("PreToolUse"), environment: ["COZYDEV_TAB": tab.uuidString], now: now))
        #expect(inTab.origin == .tab(tab) && inTab.session == C.session)
        // Outside a tab a hook without a session has nothing to be kept under.
        var unnamed = try C.json("PreToolUse")
        unnamed["session_id"] = nil
        let data = try JSONSerialization.data(withJSONObject: unnamed)
        #expect(HookLine(kind: .claude, hookJSON: data, environment: [:], now: now) == nil)
        // A tab that is not one is no line.
        #expect(HookLine(hookJSON: try C.data("PreToolUse"), environment: ["COZYDEV_TAB": "not-a-uuid"], now: now) == nil)
    }

    @Test func nothingOfTheWorkIsInAnyLine() throws {
        let now = Date(timeIntervalSince1970: 1_762_500_000)
        var lines = 0
        let fixtures = try C.all()
        for (name, json) in fixtures {
            let data = try JSONSerialization.data(withJSONObject: HookSweep.secret(json, key: "top"))
            for environment in [[:], ["COZYDEV_TAB": UUID().uuidString]] {
                guard let line = HookLine(kind: .claude, hookJSON: data, environment: environment, now: now) else {
                    // The notifications are the only hooks the fixtures hold that are no event.
                    #expect(json["hook_event_name"] as? String == "Notification", "\(name) made no line")
                    continue
                }
                lines += 1
                #expect(!line.line.contains("SECRET"), "\(name): \(line.line)")
                #expect(line.line.utf8.count <= HookLine.longest)
            }
        }
        #expect(lines > fixtures.count)
    }
}

/// The privacy sweep both adapters' tests make over every recorded hook.
enum HookSweep {
    /// The fields that carry the work or say where it is, which never leave the helper whatever they hold. The
    /// scrubbing left their recorded values in, so the sweep marks them itself.
    static let work: Set<String> = [
        "tool_name", "prompt_id", "turn_id", "request_id", "response_id", "thread_id", "transcript_path",
        "agent_transcript_path", "cwd", "model", "error", "agent_type", "permission_mode", "source",
    ]

    /// `value` with every string the scrubbing set to "x", and every string under a key of `work`, set to
    /// "SECRET-<its key>", each key its own so that a line that lets one through names it.
    static func secret(_ value: Any, key: String) -> Any {
        switch value {
        case let text as String: return text == "x" || work.contains(key) ? "SECRET-\(key)" : text
        case let object as [String: Any]: return object.reduce(into: [String: Any]()) { $0[$1.key] = secret($1.value, key: $1.key) }
        case let list as [Any]: return list.map { secret($0, key: key) }
        default: return value
        }
    }
}
