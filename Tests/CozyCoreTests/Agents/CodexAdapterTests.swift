import Darwin
import Foundation
import Testing
@testable import CozyCore

/// Codex's hooks as codex-cli 0.178.0 sent them (`Fixtures/hooks/codex/`, scrubbed). Where a test changes a fixture
/// to make a case the recording did not hold, it says so.
enum CodexFixtures {
    static let folder = Bundle.module.resourceURL!.appendingPathComponent("hooks/codex")
    static let session = "26d21fde-ce2a-878b-2a81-08a2a70f6c23"
    static let call = "exec-ad0ffa7e-fd9f-b558-ea41-027ab17eeac9"
    static let subagent = "2e7d5f8a-fe42-9685-ac41-601a700c9ae6"

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: folder.appendingPathComponent(name + ".json"))
    }

    static func json(_ name: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data(name)) as? [String: Any])
    }

    static func event(_ name: String) throws -> HookEvent? { CodexAdapter.event(try json(name)) }

    /// A fixture with `fields` set, or removed where the value is nil.
    static func event(_ name: String, _ fields: [String: Any?]) throws -> HookEvent? {
        var object = try json(name)
        for (key, value) in fields { object[key] = value }
        return CodexAdapter.event(object)
    }

    /// The hooks of one recorded turn, in the order they ran.
    static func turn(_ name: String) throws -> [[String: Any]] {
        let data = try Data(contentsOf: folder.appendingPathComponent(name + ".jsonl"))
        return try String(decoding: data, as: UTF8.self).split(separator: "\n").map {
            try #require(try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
    }

    /// Every hook the fixtures hold: one a file, and one a line of each recorded turn.
    static func all() throws -> [(String, [String: Any])] {
        var found: [(String, [String: Any])] = []
        for file in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() {
            let name = (file as NSString).deletingPathExtension
            if file.hasSuffix(".json") {
                found.append((file, try json(name)))
            } else if file.hasSuffix(".jsonl") {
                for (n, hook) in try turn(name).enumerated() { found.append(("\(file):\(n + 1)", hook)) }
            }
        }
        return found
    }
}

@Suite struct CodexAdapterTests {
    typealias C = CodexFixtures

    @Test func aRequestThatFailedSaysSo() throws {
        #expect(try C.event("PostModelRequest-failed") == .requestEnded(failed: true, limit: false))
        #expect(try C.event("PostModelRequest") == .requestEnded(failed: false))
        // A request's start says nothing a theme reads.
        #expect(try C.event("PreModelRequest") == nil)
        // The recorded failed turn: ten failed requests and no success, so every request that ended failed.
        let ended = try C.turn("turn-failed").compactMap(CodexAdapter.event)
        #expect(ended.contains(.requestEnded(failed: true)))
        #expect(!ended.contains(.requestEnded(failed: false)))
    }

    @Test func aCancelledRequestSaysNothing() throws {
        // Made: the recording held no cancelled request, so this is the recorded one with the status Codex gives a
        // request it gave up itself. It neither failed nor ended well.
        #expect(try C.event("PostModelRequest", ["status": "cancelled"]) == nil)
    }

    @Test func aPermissionRequestAsks() throws {
        // Codex sends no call's id with it, and sends it before its call starts: the question names the kind.
        #expect(try C.event("PermissionRequest") == .asked(call: nil, kind: .command))
        let turn = try C.turn("turn-permission").compactMap(CodexAdapter.event)
        let asked = try #require(turn.firstIndex(of: .asked(call: nil, kind: .command)))
        let started = try #require(turn.firstIndex(of: .toolStarted(call: C.call, kind: .command)))
        #expect(asked < started)
        #expect(turn.last == .turnEnded())
    }

    @Test func aSubagentsRequestIsNotTheConversations() throws {
        // Made: no subagent's request came in the recording, so these are the recorded requests with the agent_id a
        // subagent's hooks carry. Neither its failure nor its success moves the conversation's request.
        #expect(try C.event("PostModelRequest-failed", ["agent_id": C.subagent]) == nil)
        #expect(try C.event("PostModelRequest", ["agent_id": C.subagent]) == nil)
    }

    @Test func aCompactionIsTheConversations() throws {
        // Made: no compaction came in the recording, so these are the recorded Stop under the compaction's names.
        #expect(try C.event("Stop", ["hook_event_name": "PreCompact"]) == .compactStarted)
        #expect(try C.event("Stop", ["hook_event_name": "PostCompact"]) == .compactEnded)
        #expect(try C.event("Stop", ["hook_event_name": "PreCompact", "agent_id": C.subagent]) == nil)
    }

    @Test func aDenialOrAnEscIsAnInterruption() throws {
        // Codex sends the same Interrupt for both, with no reason, and no Stop follows.
        #expect(try C.event("Interrupt") == .interrupted)
    }

    @Test func aPatchIsAnEditAndAShellACommand() throws {
        #expect(try C.event("PreToolUse") == .toolStarted(call: C.call, kind: .command))
        // Made: the recording held no patch, so this is the recorded call under the name Codex gives its edits.
        #expect(try C.event("PreToolUse", ["tool_name": "apply_patch"]) == .toolStarted(call: C.call, kind: .edit))
        // A subagent's start leaves the kind to what the subagent does, and its own calls carry its id.
        #expect(try C.event("PreToolUse-spawn_agent")
            == .toolStarted(call: "call_9734142444284ea26c747eb6c9e65f17", kind: ToolKind.none))
        #expect(CodexAdapter.kind(of: "collaborationwait_agent") == ToolKind.none)
        #expect(try C.event("PreToolUse-subagent")
            == .toolStarted(call: "exec-0ad8bc0e-3ab1-4e68-bdc4-e8fffe8484b7", kind: .command, agent: C.subagent))
        #expect(CodexAdapter.kind(of: "web_search") == .web)
        #expect(CodexAdapter.kind(of: "mcp__someserver__sometool") == .other)
    }

    /// A subagent's tool end says whose it is, as its start does, so the session never reads it as the person's
    /// answer (Made: the recording held no subagent's PostToolUse; it is the recorded one with the subagent's id).
    @Test func aSubagentsToolEndCarriesItsId() throws {
        #expect(try C.event("PostToolUse", ["agent_id": C.subagent]) == .toolEnded(call: C.call, commit: false, agent: C.subagent))
        let claude = try ClaudeFixtures.event("PostToolUse", ["agent_id": "a1b2c3"])
        guard case .toolEnded(_, _, let agent)? = claude else { Issue.record("\(String(describing: claude))"); return }
        #expect(agent == "a1b2c3")
    }

    @Test func aShellCommandThatCommittedSaysSo() throws {
        #expect(try C.event("PostToolUse") == .toolEnded(call: C.call, commit: false))
        #expect(try C.event("PostToolUse", ["tool_input": ["command": "git commit -m x"]])
            == .toolEnded(call: C.call, commit: true))
        // Made: every tool that runs a shell command is asked, not only the one the recording held.
        for shell in ["exec_command", "shell", "local_shell"] {
            #expect(try C.event("PostToolUse", ["tool_name": shell, "tool_input": ["command": "git commit -m x"]])
                == .toolEnded(call: C.call, commit: true), "\(shell)")
        }
        // Only the shell's command is read: a patch whose text names a commit is no commit.
        #expect(try C.event("PostToolUse", ["tool_name": "apply_patch", "tool_input": ["command": "git commit -m x"]])
            == .toolEnded(call: C.call, commit: false))
    }

    @Test func aSubagentIsTheConversationsAndHasItsOwnId() throws {
        #expect(try C.event("SubagentStart") == .agentStarted(C.subagent))
        #expect(try C.event("SubagentStop") == .agentStopped(C.subagent))
        // Its hooks carry the conversation's session, so the line is kept under the conversation.
        let line = try #require(HookLine(kind: .codex, hookJSON: try C.data("SubagentStart"), environment: [:], now: Date()))
        #expect(line.session == C.session && line.kind == .codex && line.origin == .outside)
        // A subagent's own end of work is not the conversation's.
        #expect(try C.event("Stop", ["agent_id": C.subagent]) == nil)
        #expect(try C.event("Interrupt", ["agent_id": C.subagent]) == nil)
        #expect(try C.event("SessionStart") == .sessionStart(session: C.session))
        #expect(try C.event("SessionEnd") == .sessionEnd(session: C.session))
        #expect(try C.event("UserPromptSubmit") == .promptSubmitted)
    }

    // A1: Codex 0.178 runs every session's hooks in one shared daemon, with the environment of the pane that started
    // it, so its COZYDEV_TAB names no tab of the session's. Its hooks run through the user's shell (`$SHELL -lc`).
    static let daemon = ProcessImage(
        path: "/opt/homebrew/lib/node_modules/@openai/codex/vendor/aarch64-apple-darwin/codex/codex",
        arguments: ["codex", "app-server", "--listen", "unix://"])
    static let tui = ProcessImage(
        path: "/opt/homebrew/lib/node_modules/@openai/codex/vendor/aarch64-apple-darwin/codex/codex",
        arguments: ["codex", "--no-daemon"])
    static let shell = ProcessImage(path: "/bin/zsh", arguments: ["/bin/zsh", "-lc", "'/x/cozydev-hook' codex"])

    @Test func aHookFromTheDaemonIsOutsideEvenInATab() throws {
        let tab = UUID()
        // A parent that could not be read, or only shells, may be the daemon, which is how Codex runs by default.
        for ancestors in [[Self.daemon], [Self.shell, Self.daemon], [], [Self.shell]] {
            let environment = CodexAdapter.environment(["COZYDEV_TAB": tab.uuidString], ancestors: ancestors)
            let line = try #require(HookLine(kind: .codex, hookJSON: try C.data("PreToolUse"), environment: environment, now: Date()))
            #expect(line.origin == .outside, "\(ancestors)")
        }
        // A daemon found by its own folder's name, whatever its arguments.
        #expect(CodexAdapter.runsInDaemon([ProcessImage(path: "/x/app-server-daemon/codex", arguments: ["codex"])]))
    }

    @Test func aHookFromTheTUIKeepsItsTab() throws {
        let tab = UUID()
        for ancestors in [[Self.tui], [Self.shell, Self.tui]] {
            let environment = CodexAdapter.environment(["COZYDEV_TAB": tab.uuidString], ancestors: ancestors)
            let line = try #require(HookLine(kind: .codex, hookJSON: try C.data("PreToolUse"), environment: environment, now: Date()))
            #expect(line.origin == .tab(tab), "\(ancestors)")
        }
        // A shell's command that names the daemon is still the shell's text, not the daemon.
        let text = ProcessImage(path: "/bin/sh", arguments: ["sh", "-c", "app-server"])
        #expect(!CodexAdapter.runsInDaemon([text, Self.tui]))
    }

    @Test func aProcessIsReadAsItWasStarted() throws {
        let me = try #require(ProcessImage.of(getpid()))
        #expect(me.arguments == CommandLine.arguments)
        #expect(FileManager.default.isExecutableFile(atPath: me.path))
        #expect(ProcessImage.of(-1) == nil)
    }

    @Test func nothingOfTheWorkIsInAnyLine() throws {
        let now = Date(timeIntervalSince1970: 1_762_500_000)
        var lines = 0
        let fixtures = try C.all()
        for (name, json) in fixtures {
            let data = try JSONSerialization.data(withJSONObject: HookSweep.secret(json, key: "top"))
            for environment in [[:], ["COZYDEV_TAB": UUID().uuidString]] {
                guard let line = HookLine(kind: .codex, hookJSON: data, environment: environment, now: now) else {
                    // A request's start is the only hook the fixtures hold that is no event.
                    #expect(json["hook_event_name"] as? String == "PreModelRequest", "\(name) made no line")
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
