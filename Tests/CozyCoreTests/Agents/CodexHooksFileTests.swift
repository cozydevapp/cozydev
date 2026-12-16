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
