import Foundation
import Testing
@testable import CozyCore

/// Hook JSON in the shapes Claude Code's documentation gives. Written by hand: Task 0's probe log, which should
/// replace them, has not been recorded yet.
enum HookFixtures {
    static let tab = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!
    static let environment = ["COZYDEV_TAB": tab.uuidString, "HOME": "/Users/someone"]
    static let now = Date(timeIntervalSince1970: 1_762_500_000.25)

    static let preToolUse = #"""
        {"session_id":"abc123de-f456-4789-a012-3456789abcde","transcript_path":"/Users/someone/.claude/projects/x/abc123de.jsonl","cwd":"/Users/someone/code","permission_mode":"default","hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"/Users/someone/code/secret.txt"},"tool_use_id":"toolu_01ABCdefGHIjklMNOpqrSTU"}
        """#

    static let preToolUseInSubagent = #"""
        {"session_id":"abc123de-f456-4789-a012-3456789abcde","transcript_path":"/t.jsonl","cwd":"/c","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/x"},"tool_use_id":"toolu_02XYZ","agent_id":"a1b2c3d4"}
        """#

    static func json(_ event: String, _ fields: [String: Any] = [:]) -> Data {
        var object: [String: Any] = [
            "session_id": "abc123de-f456-4789-a012-3456789abcde", "transcript_path": "/t.jsonl", "cwd": "/c",
            "hook_event_name": event,
        ]
        object.merge(fields) { $1 }
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static func line(_ data: Data, environment: [String: String] = environment) -> HookLine? {
        HookLine(hookJSON: data, environment: environment, now: now)
    }
}

@Suite struct HookEventTests {

    @Test func aStatusLineBecomesAFill() throws {
        let tab = UUID()
        let env = ["COZYDEV_TAB": tab.uuidString]
        func line(_ window: String) -> HookLine? {
            HookLine(statusJSON: Data(#"{"session_id":"abc-1","model":{"id":"m"},"cwd":"/x","context_window":\#(window)}"#.utf8),
                     environment: env, now: Date(timeIntervalSince1970: 5))
        }
        #expect(line(#"{"used_percentage":37}"#)?.event == .status(session: "abc-1", percent: 37, usage: UsageWindows()))
        #expect(line(#"{"used_percentage":99.6}"#)?.event == .status(session: "abc-1", percent: 100, usage: UsageWindows()))
        #expect(line(#"{"used_percentage":250}"#)?.event == .status(session: "abc-1", percent: 100, usage: UsageWindows()))
        for none in [#"{"used_percentage":0}"#, #"{"used_percentage":0.4}"#, #"{"used_percentage":-3}"#,
                     #"{"used_percentage":null}"#, #"{"used_percentage":"37"}"#, #"{"used_percentage":true}"#, "{}", "null"] {
            #expect(line(none) == nil, "\(none)")
        }
        // Without a tab the fill is a line from outside one; a tab that is not one, or no session, is no line.
        #expect(HookLine(statusJSON: Data(#"{"session_id":"a","context_window":{"used_percentage":37}}"#.utf8),
                         environment: [:], now: Date())?.origin == .outside)
        #expect(HookLine(statusJSON: Data(#"{"session_id":"a","context_window":{"used_percentage":37}}"#.utf8),
                         environment: ["COZYDEV_TAB": "not-a-uuid"], now: Date()) == nil)
        #expect(HookLine(statusJSON: Data(#"{"context_window":{"used_percentage":37}}"#.utf8), environment: env, now: Date()) == nil)
    }

    @Test func aFillCrossesTheWire() throws {
        let tab = UUID()
        let sent = HookLine(tab: tab, time: Date(timeIntervalSince1970: 5), event: .status(session: "abc-1", percent: 37, usage: UsageWindows()))
        // The session is the line's, and the fill's percent follows the event's name.
        #expect(sent.line.hasSuffix(#""session":"abc-1","t":5.000,"e":"fill","pct":"37"}"#))
        #expect(HookLine(line: sent.line) == sent)
        let head = #"{"tab":"\#(tab.uuidString)","t":5.000,"e":"fill","session":"abc-1","#
        for wrong in [#""pct":"0"}"#, #""pct":"101"}"#, #""pct":"037"}"#, #""pct":"3.7"}"#, #""pct":37}"#, #""pct":""}"#] {
            #expect(HookLine(line: head + wrong) == nil, "\(wrong)")
        }
        // "pct" belongs to a fill alone, and a fill needs its session.
        #expect(HookLine(line: #"{"tab":"\#(tab.uuidString)","t":5.000,"e":"turnEnded","pct":"37"}"#) == nil)
        #expect(HookLine(line: #"{"tab":"\#(tab.uuidString)","t":5.000,"e":"fill","pct":"37"}"#) == nil)
    }

    typealias F = HookFixtures

    @Test func preToolUseBecomesToolStarted() throws {
        let line = try #require(F.line(Data(F.preToolUse.utf8)))
        #expect(line.tab == F.tab)
        #expect(line.time == F.now)
        #expect(line.event == .toolStarted(call: "toolu_01ABCdefGHIjklMNOpqrSTU", kind: .read))
        // Nothing of the call but its kind and id leaves the hook.
        for word in ["tool_input", "secret", "file_path", "Read", "/Users", "transcript", "cwd"] {
            #expect(!line.line.contains(word), "the line holds \(word): \(line.line)")
        }
    }

    @Test func aSubagentsCallCarriesItsAgent() throws {
        let line = try #require(F.line(Data(F.preToolUseInSubagent.utf8)))
        #expect(line.event == .toolStarted(call: "toolu_02XYZ", kind: .command, agent: "a1b2c3d4"))
        #expect(!line.line.contains("rm -rf"))
    }

    @Test func toolKinds() {
        let table: [(String, ToolKind)] = [
            ("Bash", .command), ("BashOutput", .command), ("KillShell", .command),
            ("Edit", .edit), ("Write", .edit), ("MultiEdit", .edit), ("NotebookEdit", .edit),
            ("Read", .read), ("Grep", .read), ("Glob", .read), ("LS", .read), ("NotebookRead", .read),
            ("ToolSearch", .read),
            ("WebFetch", .web), ("WebSearch", .web),
            ("mcp__x__y", .other), ("TodoWrite", .other), ("", .other), ("constructor", .other),
            ("Agent", .none), ("Task", .none), ("AskUserQuestion", .none),
        ]
        for (name, kind) in table {
            #expect(ToolKinds.kind(of: name) == kind, "\(name)")
        }
    }

    @Test func everyKeptEventHasItsLine() throws {
        let cases: [(Data, HookEvent)] = [
            (F.json("SessionStart", ["source": "startup"]), .sessionStart(session: "abc123de-f456-4789-a012-3456789abcde")),
            (F.json("SessionEnd", ["reason": "clear"]), .sessionEnd(session: "abc123de-f456-4789-a012-3456789abcde")),
            (F.json("UserPromptSubmit", ["prompt": "my secret plan"]), .promptSubmitted),
            (F.json("PostToolUse", ["tool_name": "Read", "tool_use_id": "toolu_1", "tool_response": "x"]),
             .toolEnded(call: "toolu_1")),
            (F.json("PostToolUseFailure", ["tool_name": "Bash", "tool_use_id": "toolu_2", "error": "x"]),
             .toolEnded(call: "toolu_2")),
            (F.json("SubagentStart", ["agent_id": "ag_1", "agent_type": "Explore"]), .agentStarted("ag_1")),
            (F.json("SubagentStop", ["agent_id": "ag_1", "agent_type": "Explore"]), .agentStopped("ag_1")),
            (F.json("PreCompact", ["trigger": "manual", "custom_instructions": ""]), .compactStarted),
            (F.json("PostCompact", ["trigger": "auto"]), .compactEnded),
            (F.json("Stop", ["stop_hook_active": false]), .turnEnded()),
            (F.json("StopFailure", ["error": "rate_limit"]), .turnFailed(limit: true)),
            (F.json("PermissionRequest", ["tool_name": "Bash", "tool_input": [:]]), .asked(kind: .command)),
        ]
        for (data, event) in cases {
            let line = try #require(F.line(data), "\(event)")
            #expect(line.event == event)
            #expect(!line.line.contains("secret"))
        }
    }

    @Test func notKeptEventsAreNil() {
        #expect(F.line(F.json("Notification", ["message": "Claude needs your permission"])) == nil)
        #expect(F.line(F.json("Unknown")) == nil)
        // A compaction inside a subagent, or ahead of time, is not the conversation's.
        #expect(F.line(F.json("PreCompact", ["trigger": "auto", "agent_id": "ag_1"])) == nil)
        #expect(F.line(F.json("PreCompact", ["trigger": "precompute"])) == nil)
        // A tool event without its call, or a subagent event without its agent, says nothing.
        #expect(F.line(F.json("PreToolUse", ["tool_name": "Read"])) == nil)
        #expect(F.line(F.json("SubagentStart", ["agent_type": "Explore"])) == nil)
    }

    @Test func withoutATabAndWithoutASessionIdIsNil() throws {
        let data = Data(F.preToolUse.utf8)
        var unnamed = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        unnamed["session_id"] = nil
        #expect(F.line(try JSONSerialization.data(withJSONObject: unnamed), environment: [:]) == nil)
        // With its session it is a line from outside any tab.
        #expect(F.line(data, environment: [:])?.origin == .outside)
        // A tab that is set but is not one is no line.
        #expect(F.line(data, environment: ["COZYDEV_TAB": ""]) == nil)
        #expect(F.line(data, environment: ["COZYDEV_TAB": "not-a-uuid"]) == nil)
    }

    @Test func lineRoundTrips() throws {
        let events: [HookEvent] = [
            .sessionStart(session: "s-1"), .sessionEnd(session: "s-1"), .promptSubmitted,
            .toolStarted(call: "toolu_1", kind: .edit), .toolStarted(call: "toolu_2", kind: .none, agent: "ag"),
            .toolEnded(call: "toolu_1"), .toolEnded(call: "toolu_3", commit: true), .agentStarted("ag"), .agentStopped("ag"), .compactStarted, .compactEnded,
            .turnEnded(), .turnEnded(rests: true),
        ]
        for event in events {
            let line = HookLine(tab: F.tab, time: F.now, event: event)
            #expect(!line.line.contains("\n"))
            let back = try #require(HookLine(line: line.line), "\(line.line)")
            #expect(back.tab == F.tab)
            #expect(abs(back.time.timeIntervalSince(F.now)) < 0.001)
            #expect(back.event == event)
        }
    }

    @Test func lineIsSmall() throws {
        let big = String(repeating: "x", count: 1_000_000)
        let data = try JSONSerialization.data(withJSONObject: [
            "session_id": String(repeating: "s", count: 5000), "hook_event_name": "PreToolUse",
            "tool_name": "Write", "tool_input": ["content": big],
            "tool_use_id": String(repeating: "\u{202E}\u{1}id", count: 2000),
            "agent_id": String(repeating: "\"\\", count: 2000),
        ])
        let line = try #require(F.line(data))
        #expect(line.line.utf8.count < 512)
        #expect(!line.line.contains("xxxx"))
        // Ids keep only plain characters, and only so many.
        for start in [F.json("SessionStart"), F.json("SessionEnd")] {
            var object = try JSONSerialization.jsonObject(with: start) as! [String: Any]
            object["session_id"] = String(repeating: "\u{1B}]52;", count: 1000)
            let l = try #require(F.line(try JSONSerialization.data(withJSONObject: object)))
            #expect(l.line.utf8.count < 512)
            #expect(!l.line.unicodeScalars.contains { $0.value < 0x20 || $0 == "\u{1B}" })
        }
    }

    /// A Bash call that ran `command`, as `event` reports it.
    static func bash(_ event: String, _ command: String, tool: String = "Bash") -> Data {
        F.json(event, ["tool_name": tool, "tool_use_id": "toolu_9", "tool_input": ["command": command]])
    }

    @Test func aCommitThatSucceededIsFlagged() throws {
        let line = try #require(F.line(Self.bash("PostToolUse", "git commit -m secret-words")))
        #expect(line.event == .toolEnded(call: "toolu_9", commit: true))
        // Any other command ends without the flag.
        let other = try #require(F.line(Self.bash("PostToolUse", "git status")))
        #expect(other.event == .toolEnded(call: "toolu_9", commit: false))
    }

    @Test func aFailedCommitIsNotFlagged() throws {
        let line = try #require(F.line(Self.bash("PostToolUseFailure", "git commit -m secret-words")))
        #expect(line.event == .toolEnded(call: "toolu_9", commit: false))
        // Nor is one that has only started.
        let started = try #require(F.line(Self.bash("PreToolUse", "git commit -m secret-words")))
        #expect(started.event == .toolStarted(call: "toolu_9", kind: .command))
        #expect(!started.line.contains("commit"))
    }

    @Test func anotherToolsInputIsNotRead() throws {
        let line = try #require(F.line(Self.bash("PostToolUse", "git commit -m secret-words", tool: "Write")))
        #expect(line.event == .toolEnded(call: "toolu_9", commit: false))
        // A command that is not text, or an input that is not an object, is no commit either.
        let odd: [Any] = [["command": ["git", "commit"]], ["command": 1], "git commit -m x", ["git commit -m x"]]
        for input in odd {
            let data = F.json("PostToolUse", ["tool_name": "Bash", "tool_use_id": "toolu_9", "tool_input": input])
            #expect(try #require(F.line(data)).event == .toolEnded(call: "toolu_9", commit: false))
        }
    }

    @Test func theLineNeverCarriesTheCommand() throws {
        let commands = [
            "git commit -m secret-words",
            "cd /secret-words && git -C secret-words commit -m 'secret-words' --author=secret-words",
            "git commit -m \"" + String(repeating: "secret-words ", count: 4_000) + "\"",
        ]
        for command in commands {
            let line = try #require(F.line(Self.bash("PostToolUse", command)))
            #expect(line.event == .toolEnded(call: "toolu_9", commit: true))
            #expect(!line.line.contains("secret-words"))
            #expect(!line.line.contains("git"))
            #expect(line.line.utf8.count <= 512)
            // The whole of it: the tab, the agent, the session, the time, the event, the call and the flag.
            #expect(line.line == #"{"tab":"\#(F.tab.uuidString)","k":"claude","session":"abc123de-f456-4789-a012-3456789abcde","t":1762500000.250,"e":"toolEnded","call":"toolu_9","commit":"1"}"#)
        }
    }

    @Test func theFlagComesBackFromTheLine() throws {
        let line = HookLine(tab: F.tab, time: F.now, event: .toolEnded(call: "toolu_1", commit: true))
        let back = try #require(HookLine(line: line.line), "\(line.line)")
        #expect(back.event == .toolEnded(call: "toolu_1", commit: true))
        #expect(back.tab == F.tab)
    }

    @Test func aFlagOnAnotherEventIsRefused() {
        let tab = F.tab.uuidString
        let lines = [
            #"{"tab":"\#(tab)","t":1,"e":"toolStarted","call":"c","kind":"command","commit":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"prompt","commit":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"turnEnded","commit":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"sessionStart","session":"s","commit":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"agentStopped","agent":"a","commit":"1"}"#,
            // On the event that takes it, the flag is "1" or it is not a line the helper made.
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","commit":"0"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","commit":1}"#,
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","commit":true}"#,
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","commit":"git commit -m x"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","commit":null}"#,
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","commit":"1"}"#,
        ]
        for text in lines {
            #expect(HookLine(line: text) == nil, "\(text)")
        }
        #expect(HookLine(line: #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","commit":"1"}"#) != nil)
    }

    @Test func aLineWithoutTheFlagIsNoCommit() throws {
        let text = #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"toolEnded","call":"c"}"#
        #expect(try #require(HookLine(line: text)).event == .toolEnded(call: "c", commit: false))
        let line = HookLine(tab: F.tab, time: F.now, event: .toolEnded(call: "c"))
        #expect(!line.line.contains("commit"))
    }

    @Test func garbageLineIsNil() {
        let good = HookLine(tab: F.tab, time: F.now, event: .compactStarted).line
        #expect(HookLine(line: good) != nil)
        let bad = [
            "", "not json", "[]", "{}", "null",
            #"{"tab":"nope","t":1,"e":"compactStarted"}"#,
            #"{"tab":"\#(F.tab.uuidString)","t":"1","e":"compactStarted"}"#,
            #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"explode"}"#,
            #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"toolStarted","call":"c","kind":"laser"}"#,
            #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"toolStarted","kind":"read"}"#,
            #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"agentStarted"}"#,
            #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"agentStarted","agent":"a\u001b"}"#,
            good + String(repeating: " ", count: 600),
        ]
        for text in bad {
            #expect(HookLine(line: text) == nil, "\(text.prefix(80))")
        }
    }

    @Test func rateAdmitsTwoHundredLinesASecond() {
        var rate = HookRate()
        let t = F.now
        let admitted = (0..<300).filter { rate.admit(at: t.addingTimeInterval(Double($0) * 0.001)) }.count
        #expect(admitted == 200)
        let nextSecond = rate.admit(at: t.addingTimeInterval(1.0))
        #expect(nextSecond)
    }

    @Test func socketPathIsInLocalState() {
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(AgentSocket.path(home: home) == "/Users/someone/.local/state/cozydev/agent.sock")
        #expect(AgentSocket.path(home: home, environment: [:]) == "/Users/someone/.local/state/cozydev/agent.sock")
        #expect(AgentSocket.path(home: home, environment: ["COZYDEV_STATE_DIR": ""])
            == "/Users/someone/.local/state/cozydev/agent.sock")
    }

    @Test func theStateFolderMovesTheSocket() {
        // As it moves remote.sock and the session, so a smoke or measurement run never takes the user's socket.
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(AgentSocket.path(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/smoke-x"]) == "/tmp/smoke-x/agent.sock")
    }

    /// A Stop as Claude Code 2.1.326 and later send it, with what still runs behind the turn.
    static func stop(_ tasks: Any) -> Data { F.json("Stop", ["stop_hook_active": false, "background_tasks": tasks]) }
    static func task(_ type: Any) -> [String: Any] {
        ["id": "bdu9jzj10", "type": type, "status": "running", "description": "secret-words", "command": "secret-words"]
    }

    @Test func aTurnThatEndsOnShellsAndMonitorsRests() throws {
        let lists = [([Self.task("shell")], 1), ([Self.task("monitor")], 1), ([Self.task("shell"), Self.task("monitor")], 2)]
        for (tasks, count) in lists {
            #expect(try #require(F.line(Self.stop(tasks))).event == .turnEnded(rests: true, background: count))
        }
    }

    @Test func anythingElseBehindTheTurnDoesNotRest() throws {
        // A subagent, a type the app does not know, an empty list, and lists the documentation does not show. Each
        // task listed still counts as one behind the turn; what is not a task counts as none.
        let lists: [(Any, Int)] = [
            ([Self.task("agent")], 1), ([Self.task("shell"), Self.task("workflow")], 2), ([Self.task("mcp_task")], 1),
            ([Any](), 0), ("shell", 0), (["type": "shell"], 0), (["shell"], 0), ([Self.task(1)], 1), ([["id": "b1"]], 1),
            (NSNull(), 0),
        ]
        for (tasks, count) in lists {
            #expect(try #require(F.line(Self.stop(tasks))).event == .turnEnded(background: count), "\(tasks)")
        }
        // An older Claude Code sends no list at all; a failed turn and a subagent's own stop never rest.
        #expect(try #require(F.line(F.json("Stop"))).event == .turnEnded())
        let failed = F.json("StopFailure", ["error": "rate_limit", "background_tasks": [Self.task("shell")]])
        #expect(try #require(F.line(failed)).event == .turnFailed(limit: true))
        #expect(F.line(F.json("Stop", ["agent_id": "ag_1", "background_tasks": [Self.task("shell")]])) == nil)
    }

    @Test func theRestCrossesTheWireAsOneBit() throws {
        let sent = try #require(F.line(Self.stop([Self.task("shell")])))
        #expect(sent.line == #"{"tab":"\#(F.tab.uuidString)","k":"claude","session":"abc123de-f456-4789-a012-3456789abcde","t":1762500000.250,"e":"turnEnded","bg":"1","n":"1"}"#)
        #expect(!sent.line.contains("secret-words") && !sent.line.contains("bdu9jzj10"))
        #expect(try #require(HookLine(line: sent.line)).event == .turnEnded(rests: true, background: 1))
        #expect(try #require(HookLine(line: HookLine(tab: F.tab, time: F.now, event: .turnEnded()).line)).event == .turnEnded())
    }

    @Test func aRestOnAnotherEventIsRefused() {
        let tab = F.tab.uuidString
        let lines = [
            #"{"tab":"\#(tab)","t":1,"e":"prompt","bg":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"toolEnded","call":"c","bg":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"agentStopped","agent":"a","bg":"1"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"turnEnded","bg":"0"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"turnEnded","bg":1}"#,
            #"{"tab":"\#(tab)","t":1,"e":"turnEnded","bg":true}"#,
            #"{"tab":"\#(tab)","t":1,"e":"turnEnded","bg":"shell"}"#,
            #"{"tab":"\#(tab)","t":1,"e":"turnEnded","bg":null}"#,
        ]
        for text in lines { #expect(HookLine(line: text) == nil, "\(text)") }
    }

    // MARK: The common line

    /// Every event a line can carry, with the session it names or, for the others, one of its own.
    static func everyEvent(id: String = "s-1", reset: Date = Date(timeIntervalSince1970: 1_762_510_000)) -> [(HookEvent, String)] {
        let both = UsageWindows(five: UsageWindow(used: 100, resetsAt: reset), week: UsageWindow(used: 100, resetsAt: reset))
        return [
            (.sessionStart(session: id), id), (.sessionEnd(session: id), id), (.promptSubmitted, id),
            (.toolStarted(call: id, kind: .edit), id), (.toolStarted(call: id, kind: .command, agent: id), id),
            (.toolEnded(call: id), id), (.toolEnded(call: id, commit: true), id),
            (.agentStarted(id), id), (.agentStopped(id), id), (.compactStarted, id), (.compactEnded, id),
            (.turnEnded(), id), (.turnEnded(rests: true), id), (.turnEnded(background: 3), id),
            (.turnEnded(rests: true, background: 7), id),
            (.asked(), id), (.asked(call: id, kind: .command), id), (.asked(kind: .web), id),
            (.turnFailed(limit: false), id), (.turnFailed(limit: true), id),
            (.requestEnded(failed: false), id), (.requestEnded(failed: true), id), (.requestEnded(failed: true, limit: true), id),
            (.interrupted, id), (.resumed, id),
            (.plan(steps: 0, done: 0), id), (.plan(steps: 5, done: 2), id), (.plan(steps: 99, done: 99), id),
            (.stepAdded, id), (.stepDone, id),
            (.status(session: id, percent: 37, usage: UsageWindows()), id),
            (.status(session: id, percent: nil, usage: UsageWindows(five: UsageWindow(used: 0, resetsAt: reset))), id),
            (.status(session: id, percent: 100, usage: UsageWindows(week: UsageWindow(used: 12))), id),
            (.status(session: id, percent: 100, usage: both), id),
        ]
    }

    @Test func everyEventComesBackFromItsLine() throws {
        for (event, session) in Self.everyEvent() {
            for origin in [HookLine.Origin.tab(F.tab), .outside] {
                for kind in AgentKind.allCases {
                    let sent = HookLine(origin: origin, kind: kind, session: session, time: F.now, event: event)
                    #expect(!sent.line.contains("\n"))
                    #expect(HookLine(line: sent.line) == sent, "\(sent.line)")
                }
            }
        }
    }

    @Test func aLineWithoutATabNeedsAKindAndASession() throws {
        for text in [#"{"t":1,"e":"prompt"}"#, #"{"k":"codex","t":1,"e":"prompt"}"#,
                     #"{"session":"s","t":1,"e":"prompt"}"#, #"{"k":"gemini","session":"s","t":1,"e":"prompt"}"#] {
            #expect(HookLine(line: text) == nil, "\(text)")
        }
        let line = try #require(HookLine(line: #"{"k":"codex","session":"s","t":1,"e":"prompt"}"#))
        #expect(line.origin == .outside && line.tab == nil)
        #expect(line.kind == .codex && line.session == "s")
    }

    @Test func aLineFromBeforeThePassIsClaudeCodes() throws {
        let line = try #require(HookLine(line: #"{"tab":"\#(F.tab.uuidString)","t":1,"e":"prompt"}"#))
        #expect(line.kind == .claude)
        #expect(line.origin == .tab(F.tab))
        #expect(line.session == nil)
    }

    @Test func theLongestLineOfAnyEventIsWithinTheBound() {
        let id = String(repeating: "x", count: 200)
        // The latest time and reset a line takes, and times past it, which the line holds to the latest.
        let latest = Date(timeIntervalSince1970: TimeInterval(HookLine.latestSecond))
        for time in [latest, Date(timeIntervalSince1970: 1e200), Date.distantFuture] {
            for (event, session) in Self.everyEvent(id: id, reset: Date(timeIntervalSince1970: 1e200)) {
                let sent = HookLine(origin: .tab(F.tab), kind: .claude, session: session, time: time, event: event)
                #expect(sent.line.utf8.count <= HookLine.longest, "\(sent.line.utf8.count): \(sent.line)")
                #expect(HookLine(line: sent.line) != nil, "\(sent.line)")
            }
        }
    }

    @Test func aTimeTheHelperCouldNotSendIsNoLine() {
        let head = #"{"tab":"\#(F.tab.uuidString)","e":"prompt","t":"#
        for wrong in ["-1", "-0.5", "1e300", "1000000000000", "999999999999.5"] {
            #expect(HookLine(line: head + wrong + "}") == nil, "\(wrong)")
        }
        for right in ["0", "1762500000.250", "999999999999"] {
            #expect(HookLine(line: head + right + "}") != nil, "\(right)")
        }
    }

    @Test func aLineWhoseSessionsDisagreeIsNoLine() {
        let events: [HookEvent] = [.sessionStart(session: "b"), .sessionEnd(session: "b"),
                                   .status(session: "b", percent: 37, usage: UsageWindows())]
        for event in events {
            for origin in [HookLine.Origin.tab(F.tab), .outside] {
                let wrong = HookLine(origin: origin, kind: .codex, session: "a", time: F.now, event: event)
                #expect(HookLine(line: wrong.line) == nil, "\(wrong.line)")
                let right = HookLine(origin: origin, kind: .codex, session: "b", time: F.now, event: event)
                #expect(HookLine(line: right.line) == right, "\(right.line)")
            }
        }
    }

    @Test func anEmptySessionIsNoLine() {
        #expect(HookLine(line: #"{"k":"codex","session":"","t":1,"e":"prompt"}"#) == nil)
        // A session with no plain character in it leaves nothing to key it by.
        let none = HookLine(origin: .outside, kind: .codex, session: "日本", time: F.now, event: .promptSubmitted)
        #expect(HookLine(line: none.line) == nil, "\(none.line)")
        #expect(HookLine(line: #"{"k":"codex","session":"s","t":1,"e":"prompt"}"#) != nil)
    }

    @Test func aRequestIsOnTheLimitOnlyWhenItFailed() throws {
        let line = HookLine(origin: .outside, kind: .codex, session: "s", time: F.now, event: .requestEnded(failed: false, limit: true))
        #expect(!line.line.contains("limit"), "\(line.line)")
        let failed = HookLine(origin: .outside, kind: .codex, session: "s", time: F.now, event: .requestEnded(failed: true, limit: true))
        #expect(try #require(HookLine(line: failed.line)) == failed)
    }

    @Test func aFieldOnAnEventItDoesNotBelongToIsNoLine() {
        let head = #"{"tab":"\#(F.tab.uuidString)","session":"s","t":1,"#
        // Each wrong line beside the right one it was made from, so the refusal is the field's alone.
        let pairs = [
            (#""e":"prompt","limit":"1"}"#, #""e":"prompt"}"#),
            (#""e":"toolEnded","call":"c","n":"2"}"#, #""e":"toolEnded","call":"c"}"#),
            (#""e":"turnEnded","n":"8"}"#, #""e":"turnEnded","n":"7"}"#),
            (#""e":"turnEnded","n":"0"}"#, #""e":"turnEnded","n":"1"}"#),
            (#""e":"turnFailed","failed":"1"}"#, #""e":"turnFailed","limit":"1"}"#),
            (#""e":"plan","steps":"3"}"#, #""e":"plan","steps":"3","done":"0"}"#),
            (#""e":"plan","steps":"3","done":"4"}"#, #""e":"plan","steps":"3","done":"3"}"#),
            (#""e":"plan","steps":"100","done":"4"}"#, #""e":"plan","steps":"99","done":"4"}"#),
            (#""e":"stepDone","done":"1"}"#, #""e":"stepDone"}"#),
            (#""e":"fill","u5":"101"}"#, #""e":"fill","u5":"100"}"#),
            (#""e":"fill","u5":"10","r5":"soon"}"#, #""e":"fill","u5":"10","r5":"1762510000"}"#),
            (#""e":"fill","r7":"1762510000"}"#, #""e":"fill","u7":"0","r7":"1762510000"}"#),
            (#""e":"asked","call":"c","kind":"laser"}"#, #""e":"asked","call":"c","kind":"read"}"#),
            (#""e":"request","limit":"1"}"#, #""e":"request","failed":"1","limit":"1"}"#),
        ]
        for (wrong, right) in pairs {
            #expect(HookLine(line: head + wrong) == nil, "\(wrong)")
            #expect(HookLine(line: head + right) != nil, "\(right)")
        }
    }
}
