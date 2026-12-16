import Foundation
import Testing
@testable import CozyCore

/// Codex's `hooks.json` as cozydev edits it: text in, text out, every entry that is not cozydev's kept as it was.
@Suite struct CodexHooksTests {
    let helper = "/Users/someone/.local/state/cozydev/bin/cozydev-hook"

    /// The shape of a hooks file another tool wrote first: a terminal app's `SessionStart` entry, byte for byte as it
    /// stands on the Mac the probes ran on.
    static let anothers = """
    {
      "hooks": {
        "SessionStart": [
          {
            "hooks": [
              {
                "type": "command",
                "command": "/bin/sh -c 'rex __internal session-start --agent codex 2>/dev/null || true'",
                "timeout": 5,
                "statusMessage": "Loading Rex terminal context"
              }
            ]
          }
        ]
      }
    }

    """

    /// The other tool's group as it stands in the file, indented as it is there.
    static let anothersGroup = """
          {
            "hooks": [
              {
                "type": "command",
                "command": "/bin/sh -c 'rex __internal session-start --agent codex 2>/dev/null || true'",
                "timeout": 5,
                "statusMessage": "Loading Rex terminal context"
              }
            ]
          }
    """

    func member(_ v: OrderedJSON?, _ key: String) -> OrderedJSON? {
        guard case .object(let m)? = v else { return nil }
        return m.first { $0.0 == key }?.1
    }

    func groups(_ text: String, _ event: String) throws -> [OrderedJSON] {
        guard case .array(let g)? = member(member(try OrderedJSON.parse(text), "hooks"), event) else { return [] }
        return g
    }

    /// The commands of every entry under `event`.
    func commands(_ text: String, _ event: String) throws -> [String] {
        try groups(text, event).flatMap { g -> [String] in
            guard case .array(let hs)? = member(g, "hooks") else { return [] }
            return hs.compactMap { if case .string(let c)? = member($0, "command") { return c } else { return nil } }
        }
    }

    @Test func anothersEntryIsTheSameBytesAfterInstallingAndAfterRemoving() throws {
        let installed = try CodexHooks.installing(into: Self.anothers, helper: helper)
        // Ours is added after it, so the other's group keeps its place, and Codex's approval of it, which is kept by
        // the group's index.
        let starts = try groups(installed, "SessionStart")
        #expect(starts.count == 2)
        #expect(starts.first == (try groups(Self.anothers, "SessionStart")).first)
        #expect(installed.contains(Self.anothersGroup + ","))
        #expect(try commands(installed, "SessionStart").last == ClaudeSettings.shellQuoted(helper) + " codex")
        let removed = try CodexHooks.removing(from: installed)
        #expect(removed == Self.anothers)
    }

    @Test func removingGivesBackTheFileAsItWas() throws {
        let withMatcher = """
        {
          "version": 1,
          "hooks": {
            "PreToolUse": [
              {
                "matcher": "Bash",
                "hooks": [
                  {
                    "type": "command",
                    "command": "my-guard.sh"
                  }
                ]
              }
            ],
            "Notification": []
          },
          "other": {
            "a": "1.0"
          }
        }

        """
        let empty = "{}\n"
        for text in [Self.anothers, withMatcher, empty] {
            let installed = try CodexHooks.installing(into: text, helper: helper)
            #expect(installed != text)
            #expect(CodexHooks.isInstalled(in: installed, helper: helper))
            #expect(try CodexHooks.removing(from: installed) == text, "\(text)")
        }
    }

    @Test func aFileThatIsNotWhatCodexWritesIsRefusedWithAReasonAndNotWritten() throws {
        let strange = [
            "not json": "{\"hooks\": ",
            "a list at the top": "[]",
            "hooks of another shape": #"{"hooks": ["Stop"]}"#,
            "an event that is not a list": #"{"hooks": {"Stop": {"hooks": []}}}"#,
        ]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-codex-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (what, text) in strange {
            var reasons = [String]()
            do { _ = try CodexHooks.installing(into: text, helper: helper); Issue.record("installed into \(what)") }
            catch let e as ClaudeSettings.EditError { reasons.append(e.reason) }
            do { _ = try CodexHooks.removing(from: text); Issue.record("removed from \(what)") }
            catch let e as ClaudeSettings.EditError { reasons.append(e.reason) }
            #expect(reasons.allSatisfy { $0.contains("Codex's hooks file") }, "\(what): \(reasons)")

            let path = folder.appendingPathComponent("\(UUID().uuidString).json")
            try Data(text.utf8).write(to: path)
            let file = CodexHooksFile(path: path.path)
            guard case .refused = file.state(helper: helper) else { Issue.record("\(what) not refused"); continue }
            #expect(throws: ClaudeSettingsFile.Refusal.self) { try file.install(helper: helper) }
            #expect(throws: ClaudeSettingsFile.Refusal.self) { try file.uninstall() }
            #expect(try Data(contentsOf: path) == Data(text.utf8), "\(what)")
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [path.lastPathComponent])
            try FileManager.default.removeItem(at: path)
        }
    }

    @Test func installingTwiceLeavesOneEntryAnEvent() throws {
        // A path with a blank and a quote still reaches the helper as one word, before `codex`.
        let odd = "/Users/some one/it's/cozydev-hook"
        for helper in [helper, odd] {
            let once = try CodexHooks.installing(into: Self.anothers, helper: helper)
            let twice = try CodexHooks.installing(into: once, helper: helper)
            #expect(once == twice)
            #expect(CodexHooks.isInstalled(in: twice, helper: helper))
            #expect(!CodexHooks.isInstalled(in: twice, helper: "/elsewhere/cozydev-hook"))
            for event in CodexHooks.events {
                let ours = try commands(twice, event).filter { $0.contains("cozydev-hook") }
                #expect(ours.count == 1, "\(event)")
                var words = Substring(ours.first ?? "")
                #expect([ClaudeSettings.nextWord(&words), ClaudeSettings.nextWord(&words), ClaudeSettings.nextWord(&words)]
                    == [helper, "codex", nil], "\(event)")
            }
        }
    }

    /// The JSON of a hook with every field an adapter looks at, so that any event it keeps gives one.
    static func hook(_ name: String) -> [String: Any] {
        ["hook_event_name": name, "session_id": "s1", "tool_use_id": "c1", "tool_name": "Bash",
         "tool_input": ["command": "ls"], "notification_type": "elicitation_dialog", "status": "completed",
         "trigger": "manual"]
    }

    /// Hook names Claude Code and Codex document or sent, and some they may add.
    static let names = ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PermissionRequest",
        "PostToolUse", "PostToolUseFailure", "Notification", "SubagentStart", "SubagentStop", "Stop", "StopFailure",
        "PreCompact", "PostCompact", "Interrupt", "TaskCreated", "TaskCompleted", "PreModelRequest",
        "PostModelRequest", "Setup", "ConfigChange", "Elicitation", "TeammateIdle", "WorktreeCreate"]

    @Test func everyCodexEventCozydevReadsHasItsEntry() throws {
        let installed = try CodexHooks.installing(into: nil, helper: helper)
        for name in Self.names where CodexAdapter.event(Self.hook(name)) != nil {
            #expect(CodexHooks.events.contains(name), "\(name)")
            #expect(try commands(installed, name) == [ClaudeSettings.shellQuoted(helper) + " codex"], "\(name)")
        }
    }
}
