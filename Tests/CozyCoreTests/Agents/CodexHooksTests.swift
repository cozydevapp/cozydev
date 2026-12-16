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
        #expect(try commands(installed, "SessionStart").last == CodexHooks.command(helper: helper))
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

    @Test func everyEntryIsOneCodexRunsWithoutAWarning() throws {
        // Codex 0.178 clamps a hook's timeout above 3 s, and runs SessionEnd's hook in step whatever it says, with a
        // warning at every start for either.
        let installed = try CodexHooks.installing(into: Self.anothers, helper: helper)
        for event in CodexHooks.events {
            let entries = try groups(installed, event).compactMap { g -> OrderedJSON? in
                guard case .array(let hs)? = member(g, "hooks") else { return nil }
                return hs.first { if case .string(let c)? = member($0, "command") { return c == CodexHooks.command(helper: helper) } else { return false } }
            }
            #expect(entries.count == 1, "\(event)")
            // Codex warns above 3 s; any timeout up to that runs without a warning.
            if case .number(let n)? = member(entries.first, "timeout"), let seconds = Double(n) {
                #expect(seconds > 0 && seconds <= 3, "\(event)")
            } else {
                Issue.record("no timeout for \(event)")
            }
            #expect(member(entries.first, "async") == (event == "SessionEnd" ? nil : .bool(true)), "\(event)")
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
                // The shell reads the helper back as one word, run with `codex`.
                var words = Substring(ours.first ?? "")
                let all = Array(sequence(state: words) { _ in ClaudeSettings.nextWord(&words) })
                #expect(all == ["test", "-x", helper, "&&", "exec", helper, "codex", ";", "true"], "\(event)")
            }
        }
    }

    /// The JSON of a hook with every field an adapter looks at, so that any event it keeps gives one.
    static func hook(_ name: String) -> [String: Any] {
        ["hook_event_name": name, "session_id": "s1", "tool_use_id": "c1", "tool_name": "Bash",
         "tool_input": ["command": "ls"], "notification_type": "elicitation_dialog", "status": "completed",
         "trigger": "manual"]
    }

    /// Whether an adapter keeps the hook `name`, in the conversation or within a subagent: a subagent's start and
    /// stop are kept only with the subagent's id, so a name counts when either form is kept.
    static func reads(_ name: String, _ event: ([String: Any]) -> HookEvent?) -> Bool {
        var withAgent = hook(name)
        withAgent["agent_id"] = "a1"
        return event(hook(name)) != nil || event(withAgent) != nil
    }

    /// Hook names Claude Code and Codex document or sent, and some they may add.
    static let names = ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PermissionRequest",
        "PostToolUse", "PostToolUseFailure", "Notification", "SubagentStart", "SubagentStop", "Stop", "StopFailure",
        "PreCompact", "PostCompact", "Interrupt", "TaskCreated", "TaskCompleted", "PreModelRequest",
        "PostModelRequest", "Setup", "ConfigChange", "Elicitation", "TeammateIdle", "WorktreeCreate"]

    @Test func everyCodexEventCozydevReadsHasItsEntry() throws {
        let installed = try CodexHooks.installing(into: nil, helper: helper)
        for name in Self.names where Self.reads(name, CodexAdapter.event) {
            #expect(CodexHooks.events.contains(name), "\(name)")
            #expect(try commands(installed, name) == [CodexHooks.command(helper: helper)], "\(name)")
        }
    }

    // MARK: - The line, and the places of the groups

    /// A file whose `SessionStart` holds `first`'s group, then `second`'s, each with one entry running its command.
    static func starting(_ first: String, _ second: String) -> String {
        func group(_ c: String) -> OrderedJSON {
            .object([("hooks", .array([.object([("type", .string("command")), ("command", .string(c))])]))])
        }
        return OrderedJSON.object([("hooks", .object([("SessionStart", .array([group(first), group(second)]))]))]).pretty()
    }

    static let rexLine = "/bin/sh -c 'rex __internal session-start --agent codex 2>/dev/null || true'"

    /// The line run as Codex runs it, through a shell's `-c`, with no standard input.
    func runs(_ line: String, shell: String, in dir: URL) throws -> (out: String, err: String, code: Int32) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: shell)
        p.arguments = ["-c", line]
        p.currentDirectoryURL = dir
        p.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        let o = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let e = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (o, e, p.terminationStatus)
    }

    @Test func aCodexLineWhoseHelperIsGoneEndsWithZeroAndOneThatIsThereRunsWithCodex() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cx-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let gone = dir.appendingPathComponent("it's gone/cozydev-hook").path
        let there = dir.appendingPathComponent("it's here/cozydev-hook")
        try FileManager.default.createDirectory(at: there.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\nprintf '%s|' \"$@\"\nexit 3\n".write(to: there, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: there.path)
        for shell in ["/bin/sh", "/bin/zsh", "/bin/bash"] {
            let missing = try runs(CodexHooks.command(helper: gone), shell: shell, in: dir)
            #expect(missing.code == 0 && missing.out.isEmpty && missing.err.isEmpty, "\(shell): \(missing)")
            let ran = try runs(CodexHooks.command(helper: there.path), shell: shell, in: dir)
            #expect(ran.out == "codex|" && ran.code == 3, "\(shell): \(ran)")
        }
    }

    @Test func anEarlierBareLineIsStillOursAndIsReplacedWhereItStands() throws {
        let bare = ClaudeSettings.shellQuoted("/old/cozydev-hook") + " codex"
        let text = Self.starting(bare, Self.rexLine)
        // The bare line an earlier build wrote is ours but not installed, so turning the switch on writes the guarded
        // line where it stood.
        func json(_ s: String) -> String { OrderedJSON.string(s).pretty().trimmingCharacters(in: .newlines) }
        let oldInstall = try CodexHooks.installing(into: "{}", helper: "/old/cozydev-hook")
            .replacingOccurrences(of: json(CodexHooks.command(helper: "/old/cozydev-hook")), with: json(bare))
        #expect(!CodexHooks.isInstalled(in: oldInstall, helper: "/old/cozydev-hook"))
        #expect(CodexHooks.isInstalled(in: try CodexHooks.installing(into: oldInstall, helper: "/old/cozydev-hook"), helper: "/old/cozydev-hook"))
        let edit = try CodexHooks.edit(text, helper: helper)
        #expect(try commands(edit.text, "SessionStart") == [CodexHooks.command(helper: helper), Self.rexLine])
        #expect(edit.moves["SessionStart", default: [:]].isEmpty)
        #expect(CodexHooks.isInstalled(in: edit.text, helper: helper))
        let removed = try CodexHooks.edit(edit.text, helper: nil)
        #expect(try commands(removed.text, "SessionStart") == [Self.rexLine])
    }

    @Test func removingOursBeforeAnothersSaysWhereItsApprovalGoes() throws {
        let ours = CodexHooks.command(helper: helper)
        let before = try CodexHooks.edit(Self.starting(ours, Self.rexLine), helper: nil)
        let s = CodexHooks.Slot.init(group:hook:)
        #expect(before.moves["SessionStart"] == [s(0, 0): nil, s(1, 0): s(0, 0)])
        let after = try CodexHooks.edit(Self.starting(Self.rexLine, ours), helper: nil)
        #expect(after.moves["SessionStart"] == [s(1, 0): nil])
        // Installing over ours where it stands moves nothing.
        let again = try CodexHooks.edit(Self.starting(ours, Self.rexLine), helper: helper)
        #expect(again.moves.values.allSatisfy { $0.isEmpty })
    }
}

@Suite struct CodexTrustTests {
    let file = "/x/codex/hooks.json"

    func config(_ tables: [(String, String)]) -> String {
        "model = \"m\"\n\n[hooks.state]\n\n" + tables.map { "[hooks.state.\"\($0.0)\"]\n\($0.1)\n" }.joined(separator: "\n")
    }

    @Test func theApprovalOfAGroupThatMovesKeepsItsTableAndNothingElseChanges() throws {
        let s = CodexHooks.Slot.init(group:hook:)
        let before = config([
            ("\(file):session_start:0:0", "trusted_hash = \"sha256:ours\""),
            ("\(file):session_start:1:0", "trusted_hash = \"sha256:rex\"\n# rex's own"),
            ("\(file):stop:0:0", "trusted_hash = \"sha256:stop\""),
            ("/elsewhere/hooks.json:session_start:1:0", "trusted_hash = \"sha256:other\""),
        ])
        let after = try CodexTrust.renaming(before, files: [file], moves: ["SessionStart": [s(0, 0): nil, s(1, 0): s(0, 0)]])
        let expected = config([
            ("\(file):session_start:0:0", "trusted_hash = \"sha256:rex\"\n# rex's own"),
            ("\(file):stop:0:0", "trusted_hash = \"sha256:stop\""),
            ("/elsewhere/hooks.json:session_start:1:0", "trusted_hash = \"sha256:other\""),
        ])
        #expect(after == expected)
        // Ours removed with nothing after it: its approval is left in Codex, and nothing changes.
        #expect(try CodexTrust.renaming(before, files: [file], moves: ["Stop": [s(0, 0): nil]]) == before)
    }

    @Test func approvalsInAFormCozydevDoesNotWriteRefuseTheMove() {
        let s = CodexHooks.Slot.init(group:hook:)
        let moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]] = ["SessionStart": [s(0, 0): nil, s(1, 0): s(0, 0)]]
        let ours = ("\(file):session_start:0:0", "trusted_hash = \"sha256:ours\"")
        let rex = ("\(file):session_start:1:0", "trusted_hash = \"sha256:rex\"")
        let strange = [
            // A key in literal quotes, which cozydev would not see move.
            "literal": config([ours]) + "\n[hooks.state.'\(file):session_start:1:0']\ntrusted_hash = \"sha256:rex\"\n",
            // Keys inside the state table, inline.
            "inline": "[hooks.state]\n\"\(file):session_start:1:0\" = { trusted_hash = \"sha256:rex\" }\n",
            // The destination already stands as a dotted key.
            "destination": config([rex]) + "\nhooks.state.\"\(file):session_start:0:0\".trusted_hash = \"sha256:x\"\n",
            // Our own table holds more than its approval, which dropping it would lose.
            "our table holds more": config([("\(file):session_start:0:0", "trusted_hash = \"sha256:ours\"\nenabled = false"), rex]),
        ]
        for (what, text) in strange {
            #expect(throws: ClaudeSettingsFile.Refusal.self, "\(what)") { try CodexTrust.renaming(text, files: [file], moves: moves) }
        }
        // Our approval with blank lines after it is still only ours.
        let plain = config([("\(file):session_start:0:0", "trusted_hash = \"sha256:a\"\n\n"), rex])
        #expect((try? CodexTrust.renaming(plain, files: [file], moves: moves)) != nil)
    }

    @Test func aConfigThatNamesAMovingKeyOtherwiseThanAsATableIsRefused() {
        let s = CodexHooks.Slot.init(group:hook:)
        let moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]] = ["SessionStart": [s(0, 0): nil, s(1, 0): s(0, 0)]]
        let dotted = "hooks.state.\"\(file):session_start:1:0\".trusted_hash = \"sha256:rex\"\n"
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try CodexTrust.renaming(dotted, files: [file], moves: moves) }
        let twice = config([("\(file):session_start:1:0", "a = 1"), ("\(file):session_start:1:0", "a = 2")])
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try CodexTrust.renaming(twice, files: [file], moves: moves) }
    }

    /// The second reader's cases: TOML lets a header's dots stand among spaces and a key's characters be escaped,
    /// so a table cozydev does not read as ours could be the very key a rename lands on, and the file would then
    /// hold it twice and no longer load in Codex.
    @Test func aHeaderSpelledWithSpacesOrEscapesIsRefusedRatherThanMovedOnto() {
        let s = CodexHooks.Slot.init(group:hook:)
        let moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]] = ["SessionStart": [s(0, 0): nil, s(1, 0): s(0, 0)]]
        let rex = "[hooks.state.\"\(file):session_start:1:0\"]\ntrusted_hash = \"sha256:two\"\n"
        let spelled = [
            "spaces and an escape": "[hooks . state . \"\(file):session_start:\\u0030:0\"]\ntrusted_hash = \"sha256:one\"\n\n" + rex,
            "spaces and literal quotes": "[hooks . state . '\(file):session_start:1:0']\ntrusted_hash = \"sha256:two\"\n",
            "quoted parts": "[\"hooks\".\"state\".\"\(file):session_start:0:0\"]\ntrusted_hash = \"sha256:one\"\n\n" + rex,
        ]
        for (what, text) in spelled {
            #expect(throws: ClaudeSettingsFile.Refusal.self, "\(what)") { try CodexTrust.renaming(text, files: [file], moves: moves) }
        }
    }

    /// The second round: three quotes in a comment or inside a one-line string open no multi-line string, so the
    /// approvals after them are still read and moved.
    @Test func threeQuotesInACommentOrAOneLineStringOpenNoString() throws {
        let s = CodexHooks.Slot.init(group:hook:)
        let moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]] = ["SessionStart": [s(0, 0): nil, s(1, 0): s(0, 0)]]
        let tables = config([("\(file):session_start:0:0", "trusted_hash = \"sha256:ours\""),
                             ("\(file):session_start:1:0", "trusted_hash = \"sha256:rex\"")])
        for above in ["# use \"\"\" for prompts\n", "note = \"it's '''\"\n", "note = 'say \"\"\"'\n"] {
            let after = try CodexTrust.renaming(above + tables, files: [file], moves: moves)
            #expect(after.contains("[hooks.state.\"\(file):session_start:0:0\"]\ntrusted_hash = \"sha256:rex\""), "\(above)")
        }
    }

    /// A header written inside a multi-line string, as an example in someone's instructions, is the string's text
    /// and not a table: it is never renamed.
    @Test func aHeaderInsideAMultiLineStringIsNeverRenamed() throws {
        let s = CodexHooks.Slot.init(group:hook:)
        let moves: [String: [CodexHooks.Slot: CodexHooks.Slot?]] = ["SessionStart": [s(0, 0): nil, s(1, 0): s(0, 0)]]
        let example = "developer_instructions = \"\"\"\nA hook's approval looks like\n[hooks.state.\"\(file):session_start:1:0\"]\n\"\"\"\n\n"
        let text = example + config([("\(file):session_start:0:0", "trusted_hash = \"sha256:ours\"")])
        do {
            let after = try CodexTrust.renaming(text, files: [file], moves: moves)
            #expect(after.hasPrefix(example))
        } catch {
            // Refusing whole is as safe: neither file changes.
            #expect(error is ClaudeSettingsFile.Refusal)
        }
    }
}
