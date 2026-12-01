import Foundation
import Testing
@testable import CozyCore

/// Claude Code's theme file on disk: where it lives, and the one way cozydev writes it.
@Suite struct ClaudeThemeFileTests {
    let scratchFolder: URL

    init() throws {
        scratchFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-claude-theme-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratchFolder, withIntermediateDirectories: true)
    }

    @Test func theThemeFileIsMadeWithItsFolderAndNotWrittenForNothing() throws {
        let file = ClaudeThemeFile(path: scratchFolder.appendingPathComponent("themes/cozydev.json").path)
        #expect(!file.isThere)
        #expect(try file.write("{}") && file.isThere)
        #expect(try file.write("{}") == false)
    }

    @Test func aThemeFileThatIsALinkOrAFolderIsLeftAlone() throws {
        // Review Focus 4.
        let folder = scratchFolder.appendingPathComponent("themes")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("cozydev.json"), withIntermediateDirectories: true)
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try ClaudeThemeFile(path: folder.appendingPathComponent("cozydev.json").path).write("{}") }
        let other = scratchFolder.appendingPathComponent("elsewhere.json")
        try "theirs".write(to: other, atomically: true, encoding: .utf8)
        let link = scratchFolder.appendingPathComponent("linked/cozydev.json")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: other)
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try ClaudeThemeFile(path: link.path).write("{}") }
        #expect(try String(contentsOf: other, encoding: .utf8) == "theirs")
    }

    @Test func aRunWithItsOwnStateKeepsItsThemeFileToItself() {
        let home = URL(fileURLWithPath: "/Users/someone")
        #expect(ClaudeThemeFile.location(home: home, environment: [:]) == "/Users/someone/.claude/themes/cozydev.json")
        #expect(ClaudeThemeFile.location(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/s"]) == "/tmp/s/claude-themes/cozydev.json")
        #expect(ClaudeThemeFile.location(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/s", "COZYDEV_CLAUDE_THEMES": "/tmp/t"]) == "/tmp/t/cozydev.json")
    }
}
