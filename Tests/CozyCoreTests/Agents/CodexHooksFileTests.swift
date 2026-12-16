import Darwin
import Foundation
import Testing
@testable import CozyCore

/// Codex's `hooks.json` on disk, written as Claude Code's settings are: through a link, with a backup, and never
/// when it is not what cozydev expects. Every file is a scratch copy.
@Suite struct CodexHooksFileTests {
    let helper = "/Users/someone/.local/state/cozydev/bin/cozydev-hook"
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-codex-file-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func read(_ path: String) -> String? {
        FileManager.default.contents(atPath: path).flatMap { String(data: $0, encoding: .utf8) }
    }

    func refusal(_ body: () throws -> Any) -> String? {
        do { _ = try body(); return nil } catch let r as ClaudeSettingsFile.Refusal { return r.reason } catch { return "\(error)" }
    }

    @Test func aFileBehindALinkIsWrittenThroughTheLinkOrRefusedAsClaudeCodesIs() throws {
        let home = folder.appendingPathComponent("codex").path
        let hooks = home + "/hooks.json"
        let real = folder.appendingPathComponent("dotfiles/codex/hooks.json").path
        try FileManager.default.createDirectory(atPath: (real as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try Data(CodexHooksTests.anothers.utf8).write(to: URL(fileURLWithPath: real))
        try FileManager.default.createSymbolicLink(atPath: hooks, withDestinationPath: "../dotfiles/codex/hooks.json")

        let file = CodexHooksFile(path: hooks)
        #expect(file.state(helper: helper) == .notInstalled)
        #expect(try file.install(helper: helper) == .wrote(backedUp: true))
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: hooks)) == "../dotfiles/codex/hooks.json")
        #expect(CodexHooks.isInstalled(in: read(real) ?? "", helper: helper))
        #expect(read(real + ClaudeSettingsFile.backupSuffix) == CodexHooksTests.anothers)
        #expect(file.state(helper: helper) == .installed)
        #expect(try file.uninstall() == .wrote(backedUp: false))
        #expect(read(real) == CodexHooksTests.anothers)

        // A link to nothing, and a second name for the file, are refused and left as they are.
        let dangling = folder.appendingPathComponent("dangling.json").path
        try FileManager.default.createSymbolicLink(atPath: dangling, withDestinationPath: "/nowhere/hooks.json")
        let reason = refusal { try CodexHooksFile(path: dangling).install(helper: helper) }
        #expect(reason?.contains("symbolic link to a file that does not exist") == true)
        #expect(!FileManager.default.fileExists(atPath: "/nowhere"))
        let second = folder.appendingPathComponent("second.json").path
        #expect(link(real, second) == 0)
        #expect(refusal { try CodexHooksFile(path: second).install(helper: helper) }?.contains("hard link") == true)
        #expect(read(real) == CodexHooksTests.anothers)
    }

    @Test func noFileIsANewFileAndRemovingItsOnlyEntriesLeavesNoHooks() throws {
        let hooks = folder.appendingPathComponent("new/hooks.json").path
        let file = CodexHooksFile(path: hooks)
        #expect(file.state(helper: helper) == .notInstalled)
        #expect(try file.uninstall() == .unchanged)
        #expect(!FileManager.default.fileExists(atPath: hooks))

        #expect(try file.install(helper: helper) == .wrote(backedUp: false))
        #expect(file.state(helper: helper) == .installed)
        #expect((try FileManager.default.attributesOfItem(atPath: hooks)[.posixPermissions] as? Int) == 0o600)
        #expect(try file.install(helper: helper) == .unchanged)

        // The first write over a file that is there keeps a backup, as Claude Code's settings do.
        #expect(try file.uninstall() == .wrote(backedUp: true))
        let left = try OrderedJSON.parse(read(hooks) ?? "")
        #expect(left == .object([]))
        #expect(file.state(helper: helper) == .notInstalled)
    }

    @Test func aRunWithItsOwnStateNeverNamesTheHomesHooks() {
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(CodexHooksFile.location(home: home, environment: [:]) == "/Users/someone/.codex/hooks.json")
        #expect(CodexHooksFile.location(home: home, environment: ["CODEX_HOME": "/tmp/ch"]) == "/tmp/ch/hooks.json")
        // A run with its own state and no Codex home of its own keeps the file in its state, which no Codex reads.
        let own = CodexHooksFile.location(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/state"])
        #expect(own.hasPrefix("/tmp/state/"))
        #expect(CodexHooksFile.location(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/state", "CODEX_HOME": "/tmp/ch"])
            == "/tmp/ch/hooks.json")
    }

    /// A Codex home in the scratch folder: `hooks.json` holding `hooks`, and `config.toml` holding `config`'s bytes.
    func home(_ hooks: String, config: Data?) throws -> (file: CodexHooksFile, hooks: String, config: String) {
        let dir = folder.appendingPathComponent("home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let h = dir.appendingPathComponent("hooks.json").path
        let c = dir.appendingPathComponent("config.toml").path
        try Data(hooks.utf8).write(to: URL(fileURLWithPath: h))
        if let config { try config.write(to: URL(fileURLWithPath: c)) }
        return (CodexHooksFile(path: h), h, c)
    }

    func trust(_ hooks: String, _ tables: [(String, String)]) -> String {
        "model = \"m\"\n\n" + tables.map { "[hooks.state.\"\(hooks):\($0.0)\"]\ntrusted_hash = \"\($0.1)\"\n" }.joined(separator: "\n")
    }

    @Test func turningOffWithAnothersGroupAfterOursMovesItsApprovalWithIt() throws {
        let ours = CodexHooks.command(helper: helper)
        let (file, hooks, config) = try home(CodexHooksTests.starting(ours, CodexHooksTests.rexLine), config: nil)
        try Data(trust(hooks, [("session_start:0:0", "sha256:ours"), ("session_start:1:0", "sha256:rex"), ("stop:0:0", "sha256:s")]).utf8)
            .write(to: URL(fileURLWithPath: config))
        try file.uninstall()
        #expect(try CodexHooksTests().commands(read(hooks) ?? "", "SessionStart") == [CodexHooksTests.rexLine])
        #expect(read(config) == trust(hooks, [("session_start:0:0", "sha256:rex"), ("stop:0:0", "sha256:s")]))
    }

    @Test func turningOffWithAnothersGroupBeforeOursLeavesTheConfigAlone() throws {
        let ours = CodexHooks.command(helper: helper)
        let (file, hooks, config) = try home(CodexHooksTests.starting(CodexHooksTests.rexLine, ours), config: nil)
        // A config that is not even text is not read when nothing of another's moves, and stays as it was.
        let before = Data([0xFF, 0xFE]) + Data(trust(hooks, [("session_start:0:0", "sha256:rex"), ("session_start:1:0", "sha256:ours")]).utf8)
        try before.write(to: URL(fileURLWithPath: config))
        try file.uninstall()
        #expect(try CodexHooksTests().commands(read(hooks) ?? "", "SessionStart") == [CodexHooksTests.rexLine])
        #expect(FileManager.default.contents(atPath: config) == before)
    }

    @Test func aConfigThatCannotBeReadSafelyRefusesTheRemovalWhole() throws {
        let ours = CodexHooks.command(helper: helper)
        let text = CodexHooksTests.starting(ours, CodexHooksTests.rexLine)
        let notText = Data([0xFF, 0xFE, 0x00, 0x5B])
        let (file, hooks, config) = try home(text, config: notText)
        let reason = refusal { try file.uninstall() }
        #expect(reason?.contains("config") == true, "\(String(describing: reason))")
        #expect(read(hooks) == text)
        #expect(FileManager.default.contents(atPath: config) == notText)
        #expect(try FileManager.default.contentsOfDirectory(atPath: (hooks as NSString).deletingLastPathComponent).sorted()
            == ["config.toml", "hooks.json"])
    }
}

extension CodexHooksFileTests {

    @Test func anInstallOverEntriesWithTheEarlierFieldsWritesTheNewOnesWhereTheyStood() throws {
        // The entries an earlier build of this pass wrote: the guarded line, async and five seconds for every event.
        let old = OrderedJSON.object([("type", .string("command")), ("command", .string(CodexHooks.command(helper: helper))),
                                      ("async", .bool(true)), ("timeout", .number("5"))])
        let rex = OrderedJSON.object([("hooks", .array([.object([("type", .string("command")), ("command", .string(CodexHooksTests.rexLine))])]))])
        let ours = OrderedJSON.object([("hooks", .array([old]))])
        let text = OrderedJSON.object([("hooks", .object(CodexHooks.events.map { ($0, .array($0 == "SessionEnd" ? [ours, rex] : [ours])) }))]).pretty()
        let (file, hooks, _) = try home(text, config: nil)
        #expect(file.state(helper: helper) == .notInstalled)
        #expect(try file.install(helper: helper) == .wrote(backedUp: true))
        #expect(file.state(helper: helper) == .installed)
        let ends = try CodexHooksTests().groups(read(hooks) ?? "", "SessionEnd")
        #expect(ends.count == 2 && ends.last == rex)
        #expect(!(read(hooks) ?? "").contains("\"timeout\": 5"))
    }

    @Test func aConfigThatCannotBeOpenedIsNotNeededWhenNoOtherApprovalMoves() throws {
        let ours = CodexHooks.command(helper: helper)
        // A dangling link: turning off with another's group before ours, and a fresh install, never open it.
        let (file, hooks, config) = try home(CodexHooksTests.starting(CodexHooksTests.rexLine, ours), config: nil)
        try FileManager.default.createSymbolicLink(atPath: config, withDestinationPath: "/nowhere/config.toml")
        #expect(try file.uninstall() == .wrote(backedUp: true))
        #expect(try CodexHooksTests().commands(read(hooks) ?? "", "SessionStart") == [CodexHooksTests.rexLine])
        #expect(try file.install(helper: helper) == .wrote(backedUp: false))
        #expect(file.state(helper: helper) == .installed)
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: config)) == "/nowhere/config.toml")

        // A config with a second name, beside no hooks file at all.
        let dir = folder.appendingPathComponent("fresh-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fresh = CodexHooksFile(path: dir.appendingPathComponent("hooks.json").path)
        let toml = dir.appendingPathComponent("config.toml").path
        try Data("model = \"m\"\n".utf8).write(to: URL(fileURLWithPath: toml))
        #expect(link(toml, dir.appendingPathComponent("again.toml").path) == 0)
        #expect(try fresh.install(helper: helper) == .wrote(backedUp: false))
        #expect(try fresh.uninstall() == .wrote(backedUp: true))
        #expect(read(toml) == "model = \"m\"\n")
    }

    @Test func aPutBackThatFailsSaysTheHooksChangedAndTheConfigDidNot() throws {
        let ours = CodexHooks.command(helper: helper)
        let text = CodexHooksTests.starting(ours, CodexHooksTests.rexLine)
        let (file, hooks, config) = try home(text, config: nil)
        let before = trust(hooks, [("session_start:0:0", "sha256:ours"), ("session_start:1:0", "sha256:rex")])
        try Data(before.utf8).write(to: URL(fileURLWithPath: config))
        let dir = (hooks as NSString).deletingLastPathComponent
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir) }
        let reason = refusal {
            try file.uninstall(betweenWrites: {
                // Neither file can be written any more: the config's write fails, and so does the put-back.
                try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: config)
                try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir)
            })
        }
        #expect(read(hooks) != text)
        #expect(read(config) == before)
        #expect(reason?.contains("changed Codex's hooks file") == true, "\(String(describing: reason))")
        #expect(reason?.contains("/hooks") == true, "\(String(describing: reason))")
        #expect(reason?.contains("as it was") == false, "\(String(describing: reason))")
    }

    @Test func anInstallOverTheBareLineWritesTheGuardedOneWhereItStood() throws {
        let bare = CodexHooks.bareCommand(helper: helper)
        let entry = OrderedJSON.object([("hooks", .array([.object([("type", .string("command")), ("command", .string(bare))])]))])
        let rex = OrderedJSON.object([("hooks", .array([.object([("type", .string("command")), ("command", .string(CodexHooksTests.rexLine))])]))])
        let text = OrderedJSON.object([("hooks", .object(CodexHooks.events.map { ($0, .array($0 == "SessionStart" ? [entry, rex] : [entry])) }))]).pretty()
        let (file, hooks, _) = try home(text, config: nil)
        #expect(file.state(helper: helper) == .notInstalled)
        #expect(try file.install(helper: helper) == .wrote(backedUp: true))
        #expect(try CodexHooksTests().commands(read(hooks) ?? "", "SessionStart") == [CodexHooks.command(helper: helper), CodexHooksTests.rexLine])
        #expect(file.state(helper: helper) == .installed)
    }
    @Test func aConfigThatCannotBeWrittenPutsTheHooksBackAsTheyWere() throws {
        let ours = CodexHooks.command(helper: helper)
        let text = CodexHooksTests.starting(ours, CodexHooksTests.rexLine)
        let (file, hooks, config) = try home(text, config: nil)
        let before = trust(hooks, [("session_start:0:0", "sha256:ours"), ("session_start:1:0", "sha256:rex")])
        try Data(before.utf8).write(to: URL(fileURLWithPath: config))
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: config)
        let reason = refusal { try file.uninstall() }
        #expect(reason?.contains("read-only") == true, "\(String(describing: reason))")
        #expect(read(hooks) == text)
        #expect(read(config) == before)
    }
}

@Suite struct AgentRowTests {
    @Test func codexWaitsForApprovalUntilALineIsHeardAfterTheSwitch() {
        let on = Date(timeIntervalSince1970: 1_000)
        #expect(AgentRow.codex(file: .notInstalled, turnedOnAt: on, heardAt: on + 5) == .off)
        #expect(AgentRow.codex(file: .refused("not JSON"), turnedOnAt: on, heardAt: nil) == .refused("not JSON"))
        #expect(AgentRow.codex(file: .installed, turnedOnAt: on, heardAt: nil) == .waitingForApproval)
        // A line from before the switch went on came from hooks that are not these.
        #expect(AgentRow.codex(file: .installed, turnedOnAt: on, heardAt: on - 5) == .waitingForApproval)
        #expect(AgentRow.codex(file: .installed, turnedOnAt: on, heardAt: on + 5) == .on)
        // Hooks put in where cozydev did not see the switch turned on wait for a line as well.
        #expect(AgentRow.codex(file: .installed, turnedOnAt: nil, heardAt: nil) == .waitingForApproval)
        #expect(AgentRow.codex(file: .installed, turnedOnAt: nil, heardAt: on) == .on)
    }
}
