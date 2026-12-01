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
        #expect(line(#"{"used_percentage":37}"#)?.event == .contextFill(session: "abc-1", percent: 37))
        #expect(line(#"{"used_percentage":99.6}"#)?.event == .contextFill(session: "abc-1", percent: 100))
        #expect(line(#"{"used_percentage":250}"#)?.event == .contextFill(session: "abc-1", percent: 100))
        for none in [#"{"used_percentage":0}"#, #"{"used_percentage":0.4}"#, #"{"used_percentage":-3}"#,
                     #"{"used_percentage":null}"#, #"{"used_percentage":"37"}"#, #"{"used_percentage":true}"#, "{}", "null"] {
            #expect(line(none) == nil, "\(none)")
        }
        // No tab, or no session: no line.
        #expect(HookLine(statusJSON: Data(#"{"session_id":"a","context_window":{"used_percentage":37}}"#.utf8),
                         environment: [:], now: Date()) == nil)
        #expect(HookLine(statusJSON: Data(#"{"context_window":{"used_percentage":37}}"#.utf8), environment: env, now: Date()) == nil)
    }

    @Test func aFillCrossesTheWire() throws {
        let sent = HookLine(tab: UUID(), time: Date(timeIntervalSince1970: 5), event: .contextFill(session: "abc-1", percent: 37))
        #expect(sent.line.hasSuffix(#""e":"fill","session":"abc-1","pct":"37"}"#))
        #expect(HookLine(line: sent.line) == sent)
        let head = #"{"tab":"\#(sent.tab.uuidString)","t":5.000,"e":"fill","session":"abc-1","#
        for wrong in [#""pct":"0"}"#, #""pct":"101"}"#, #""pct":"037"}"#, #""pct":"3.7"}"#, #""pct":37}"#, #""pct":""}"#] {
            #expect(HookLine(line: head + wrong) == nil, "\(wrong)")
        }
        // "pct" belongs to a fill alone, and a fill needs its session.
        #expect(HookLine(line: #"{"tab":"\#(sent.tab.uuidString)","t":5.000,"e":"turnEnded","pct":"37"}"#) == nil)
        #expect(HookLine(line: #"{"tab":"\#(sent.tab.uuidString)","t":5.000,"e":"fill","pct":"37"}"#) == nil)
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
            (F.json("StopFailure", ["error": "rate_limit"]), .turnEnded()),
        ]
        for (data, event) in cases {
            let line = try #require(F.line(data), "\(event)")
            #expect(line.event == event)
            #expect(!line.line.contains("secret"))
        }
    }

    @Test func notKeptEventsAreNil() {
        #expect(F.line(F.json("Notification", ["message": "Claude needs your permission"])) == nil)
        #expect(F.line(F.json("PermissionRequest", ["tool_name": "Bash", "tool_input": [:]])) == nil)
        #expect(F.line(F.json("Unknown")) == nil)
        // A compaction inside a subagent, or ahead of time, is not the conversation's.
        #expect(F.line(F.json("PreCompact", ["trigger": "auto", "agent_id": "ag_1"])) == nil)
        #expect(F.line(F.json("PreCompact", ["trigger": "precompute"])) == nil)
        // A tool event without its call, or a subagent event without its agent, says nothing.
        #expect(F.line(F.json("PreToolUse", ["tool_name": "Read"])) == nil)
        #expect(F.line(F.json("SubagentStart", ["agent_type": "Explore"])) == nil)
    }

    @Test func noTabIsNil() {
        let data = Data(F.preToolUse.utf8)
        #expect(F.line(data, environment: [:]) == nil)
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
            // The whole of it: the tab, the time, the event, the call and the flag.
            #expect(line.line == #"{"tab":"\#(F.tab.uuidString)","t":1762500000.250,"e":"toolEnded","call":"toolu_9","commit":"1"}"#)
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
        for tasks in [[Self.task("shell")], [Self.task("monitor")], [Self.task("shell"), Self.task("monitor")]] {
            #expect(try #require(F.line(Self.stop(tasks))).event == .turnEnded(rests: true))
        }
    }

    @Test func anythingElseBehindTheTurnDoesNotRest() throws {
        // A subagent, a type the app does not know, an empty list, and lists the documentation does not show.
        let lists: [Any] = [
            [Self.task("agent")], [Self.task("shell"), Self.task("workflow")], [Self.task("mcp_task")], [Any](),
            "shell", ["type": "shell"], ["shell"], [Self.task(1)], [["id": "b1"]], NSNull(),
        ]
        for tasks in lists {
            #expect(try #require(F.line(Self.stop(tasks))).event == .turnEnded(), "\(tasks)")
        }
        // An older Claude Code sends no list at all; a failed turn and a subagent's own stop never rest.
        #expect(try #require(F.line(F.json("Stop"))).event == .turnEnded())
        let failed = F.json("StopFailure", ["error": "rate_limit", "background_tasks": [Self.task("shell")]])
        #expect(try #require(F.line(failed)).event == .turnEnded())
        #expect(F.line(F.json("Stop", ["agent_id": "ag_1", "background_tasks": [Self.task("shell")]])) == nil)
    }

    @Test func theRestCrossesTheWireAsOneBit() throws {
        let sent = try #require(F.line(Self.stop([Self.task("shell")])))
        #expect(sent.line == #"{"tab":"\#(F.tab.uuidString)","t":1762500000.250,"e":"turnEnded","bg":"1"}"#)
        #expect(!sent.line.contains("secret-words") && !sent.line.contains("bdu9jzj10"))
        #expect(try #require(HookLine(line: sent.line)).event == .turnEnded(rests: true))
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
}
