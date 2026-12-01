import Darwin
import Foundation
import Testing
@testable import CozyCore

/// The read-modify-write decision, with no file system.
@Suite struct ClaudeSettingsPlanTests {
    let helper = "/Users/v/.local/state/cozydev/bin/cozydev-hook"
    let compact = #"{"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":".claude/hooks/mirror.sh"}]}]},"env":{"A":"1"}}"#

    func data(_ s: String) -> Data { Data(s.utf8) }
    func text(_ d: Data?) -> String? { d.map { String(decoding: $0, as: UTF8.self) } }

    @Test func installIntoNoFileWritesANewOneWithoutBackup() throws {
        let plan = try ClaudeSettingsFile.plan(.install(helper: helper), original: nil, backupExists: false)
        #expect(plan.backUp == false)
        #expect(text(plan.text) == (try ClaudeSettings.installing(into: nil, helper: helper)))
    }

    @Test func installBacksUpOnlyWhenNoBackupExists() throws {
        let first = try ClaudeSettingsFile.plan(.install(helper: helper), original: data(compact), backupExists: false)
        #expect(first.backUp)
        #expect(text(first.text) == (try ClaudeSettings.installing(into: compact, helper: helper)))
        let later = try ClaudeSettingsFile.plan(.install(helper: helper), original: data(compact), backupExists: true)
        #expect(later.backUp == false)
        #expect(later.text == first.text)
    }

    @Test func installWhenAlreadyInstalledWritesNothing() throws {
        // Ours, exact, in a file that is not two-space JSON: rewriting it would only change its format.
        let installed = try ClaudeSettings.installing(into: compact, helper: helper)
        let squeezed = try #require(String(data: try JSONSerialization.data(
            withJSONObject: try JSONSerialization.jsonObject(with: data(installed))), encoding: .utf8))
        #expect(ClaudeSettings.isInstalled(in: squeezed, helper: helper))
        let plan = try ClaudeSettingsFile.plan(.install(helper: helper), original: data(squeezed), backupExists: false)
        #expect(plan == .init(text: nil, backUp: false))
    }

    @Test func uninstallWithNothingOfOursWritesNothing() throws {
        let plan = try ClaudeSettingsFile.plan(.uninstall, original: data(compact), backupExists: false)
        #expect(plan == .init(text: nil, backUp: false))
        let tabbed = "{\n\t\"model\": \"opus\"\n}\n"
        #expect(try ClaudeSettingsFile.plan(.uninstall, original: data(tabbed), backupExists: false).text == nil)
    }

    @Test func uninstallOfNoFileWritesNothing() throws {
        #expect(try ClaudeSettingsFile.plan(.uninstall, original: nil, backupExists: false) == .init(text: nil, backUp: false))
    }

    @Test func uninstallRemovesOurs() throws {
        let installed = try ClaudeSettings.installing(into: compact, helper: helper)
        let plan = try ClaudeSettingsFile.plan(.uninstall, original: data(installed), backupExists: true)
        #expect(plan.backUp == false)
        #expect(text(plan.text) == (try ClaudeSettings.removing(from: installed)))
        #expect(text(plan.text)?.contains("cozydev-hook") == false)
    }

    @Test func aResultIdenticalToTheOriginalIsNotWritten() throws {
        // A pretty file without our entries: removing gives back the very same text.
        let pretty = try ClaudeSettings.removing(from: compact)
        #expect(try ClaudeSettingsFile.plan(.uninstall, original: data(pretty), backupExists: false).text == nil)
    }

    @Test func aPrettyFileRoundTripsByteForByte() throws {
        let pretty = try ClaudeSettings.removing(from: compact)
        let on = try #require(try ClaudeSettingsFile.plan(.install(helper: helper), original: data(pretty), backupExists: false).text)
        let off = try #require(try ClaudeSettingsFile.plan(.uninstall, original: on, backupExists: true).text)
        #expect(off == data(pretty))
    }

    @Test func aByteOrderMarkIsKeptAndNotParsed() throws {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        let original = Data(bom) + data(compact)
        let plan = try ClaudeSettingsFile.plan(.install(helper: helper), original: original, backupExists: false)
        let written = try #require(plan.text)
        #expect(Array(written.prefix(3)) == bom)
        #expect(String(decoding: written.dropFirst(3), as: UTF8.self) == (try ClaudeSettings.installing(into: compact, helper: helper)))

        // Back out again: the mark is still there, and nothing of ours.
        let off = try #require(try ClaudeSettingsFile.plan(.uninstall, original: written, backupExists: true).text)
        #expect(Array(off.prefix(3)) == bom)
        #expect(String(decoding: off.dropFirst(3), as: UTF8.self) == (try ClaudeSettings.removing(from: compact)))

        // A marked file with nothing of ours is left alone, mark and all.
        #expect(try ClaudeSettingsFile.plan(.uninstall, original: original, backupExists: false).text == nil)
    }

    @Test func refusals() {
        func reason(_ original: Data) -> String? {
            do { _ = try ClaudeSettingsFile.plan(.install(helper: helper), original: original, backupExists: false); return nil }
            catch let r as ClaudeSettingsFile.Refusal { return r.reason }
            catch { return "other: \(error)" }
        }
        #expect(reason(Data([0x7B, 0xFF, 0x7D])) == "the settings file is not UTF-8 text")
        #expect(reason(data("{\"a\": 1,}"))?.hasPrefix("the settings file is not plain JSON") == true)
        #expect(reason(data("// comment\n{}"))?.hasPrefix("the settings file is not plain JSON") == true)
        #expect(reason(data("[]")) == "the settings file is not a JSON object at the top")
        #expect(reason(data("{\"hooks\": []}")) == "\"hooks\" in the settings file is not an object")
        #expect(reason(data("{\"a\": 1, \"a\": 2}"))?.hasPrefix("the settings file is not plain JSON") == true)
        // A byte order mark alone is no excuse for anything else being wrong after it.
        #expect(reason(Data([0xEF, 0xBB, 0xBF]) + data("{,}"))?.hasPrefix("the settings file is not plain JSON") == true)
    }

    @Test func theSnippetToAddByHand() throws {
        let snippet = ClaudeSettingsFile.snippet(helper: helper)
        #expect(snippet == (try ClaudeSettings.installing(into: nil, helper: helper)))
        #expect(ClaudeSettings.isInstalled(in: snippet, helper: helper))
    }

    @Test func stampsCompareEveryField() {
        let a = ClaudeSettingsFile.Stamp(device: 1, inode: 2, size: 3, modified: timespec(tv_sec: 4, tv_nsec: 5))
        #expect(a == a)
        #expect(a != ClaudeSettingsFile.Stamp(device: 1, inode: 2, size: 9, modified: timespec(tv_sec: 4, tv_nsec: 5)))
        #expect(a != ClaudeSettingsFile.Stamp(device: 1, inode: 2, size: 3, modified: timespec(tv_sec: 4, tv_nsec: 6)))
        #expect(a != ClaudeSettingsFile.Stamp(device: 1, inode: 7, size: 3, modified: timespec(tv_sec: 4, tv_nsec: 5)))
    }

    @Test func whereTheFileIs() {
        let home = URL(fileURLWithPath: "/Users/v")
        #expect(ClaudeSettingsFile.location(home: home, environment: [:]) == "/Users/v/.claude/settings.json")
        #expect(ClaudeSettingsFile.location(home: home, environment: ["COZYDEV_CLAUDE_SETTINGS": "/tmp/s.json"]) == "/tmp/s.json")
        #expect(ClaudeSettingsFile.location(home: home, environment: ["COZYDEV_CLAUDE_SETTINGS": ""]) == "/Users/v/.claude/settings.json")
        // A run with its own state never reaches the user's file unless it names a file itself.
        #expect(ClaudeSettingsFile.location(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/state"]) == "/tmp/state/claude-settings.json")
        #expect(ClaudeSettingsFile.location(home: home, environment: ["COZYDEV_STATE_DIR": ""]) == "/Users/v/.claude/settings.json")
        #expect(ClaudeSettingsFile.location(home: home, environment: [
            "COZYDEV_STATE_DIR": "/tmp/state", "COZYDEV_CLAUDE_SETTINGS": "/tmp/s.json"]) == "/tmp/s.json")
        #expect(ClaudeSettingsFile.usesOwnState(environment: ["COZYDEV_STATE_DIR": "/tmp/state"]))
        #expect(!ClaudeSettingsFile.usesOwnState(environment: ["COZYDEV_STATE_DIR": ""]))
        #expect(!ClaudeSettingsFile.usesOwnState(environment: [:]))
    }
}

/// The file itself, in a folder of its own for each test.
@Suite(.serialized) struct ClaudeSettingsFileTests {
    let helper = "/Users/v/.local/state/cozydev/bin/cozydev-hook"
    let compact = #"{"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":".claude/hooks/mirror.sh"}]}]},"env":{"A":"1"}}"#
    let folder: URL
    var settings: String { folder.appendingPathComponent(".claude/settings.json").path }
    var backup: String { settings + ClaudeSettingsFile.backupSuffix }

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-claude-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func put(_ text: String, at path: String, mode: mode_t = 0o644) throws {
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: URL(fileURLWithPath: path))
        chmod(path, mode)
    }

    func read(_ path: String) -> String? {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) }
    }

    func mode(_ path: String) -> mode_t {
        var s = stat()
        return lstat(path, &s) == 0 ? s.st_mode & 0o7777 : 0
    }

    func leftovers(in dir: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.contains(".cozydev-tmp") }
    }

    func refusal(_ body: () throws -> Any) -> String? {
        do { _ = try body(); return nil }
        catch let r as ClaudeSettingsFile.Refusal { return r.reason }
        catch { return "other: \(error)" }
    }

    @Test func installIntoNoFileMakesThePrivateFolderAndTheFile() throws {
        let file = ClaudeSettingsFile(path: settings)
        #expect(file.state(helper: helper) == .notInstalled)
        #expect(try file.install(helper: helper) == .wrote(backedUp: false))
        #expect(read(settings) == (try ClaudeSettings.installing(into: nil, helper: helper)))
        #expect(mode((settings as NSString).deletingLastPathComponent) == 0o700)
        #expect(mode(settings) == 0o600)
        #expect(!FileManager.default.fileExists(atPath: backup))
        #expect(file.state(helper: helper) == .installed)
    }

    @Test func installBacksUpTheOriginalOnceAndKeepsItsMode() throws {
        try put(compact, at: settings, mode: 0o640)
        let file = ClaudeSettingsFile(path: settings)
        #expect(try file.install(helper: helper) == .wrote(backedUp: true))
        #expect(read(backup) == compact)
        #expect(mode(backup) == 0o640)
        #expect(mode(settings) == 0o640)
        #expect(ClaudeSettings.isInstalled(in: read(settings) ?? "", helper: helper))

        // A second write, a different one, never touches the backup.
        #expect(try file.uninstall() == .wrote(backedUp: false))
        #expect(try file.install(helper: "/elsewhere/cozydev-hook") == .wrote(backedUp: false))
        #expect(read(backup) == compact)
        #expect(leftovers(in: (settings as NSString).deletingLastPathComponent).isEmpty)
    }

    @Test func nothingToChangeLeavesTheFileUntouched() throws {
        try put(compact, at: settings)
        var before = stat()
        stat(settings, &before)
        let file = ClaudeSettingsFile(path: settings)
        #expect(try file.uninstall() == .unchanged)
        var after = stat()
        stat(settings, &after)
        #expect(before.st_ino == after.st_ino)
        #expect(before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec)
        #expect(before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec)
        #expect(read(settings) == compact)
        #expect(!FileManager.default.fileExists(atPath: backup))

        _ = try file.install(helper: helper)
        let installed = read(settings)
        #expect(try file.install(helper: helper) == .unchanged)
        #expect(read(settings) == installed)
    }

    @Test func uninstallOfNoFileCreatesNothing() throws {
        #expect(try ClaudeSettingsFile(path: settings).uninstall() == .unchanged)
        #expect(!FileManager.default.fileExists(atPath: (settings as NSString).deletingLastPathComponent))
    }

    @Test func aSymlinkStaysASymlinkToTheUpdatedFile() throws {
        let real = folder.appendingPathComponent("dotfiles/claude/settings.json").path
        try put(compact, at: real)
        try FileManager.default.createDirectory(
            atPath: (settings as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        // Relative, as a dotfiles manager often makes them.
        try FileManager.default.createSymbolicLink(atPath: settings, withDestinationPath: "../dotfiles/claude/settings.json")
        let file = ClaudeSettingsFile(path: settings)
        #expect(try file.install(helper: helper) == .wrote(backedUp: true))
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: settings)) == "../dotfiles/claude/settings.json")
        #expect(ClaudeSettings.isInstalled(in: read(real) ?? "", helper: helper))
        #expect(read(real + ClaudeSettingsFile.backupSuffix) == compact)
        #expect(!FileManager.default.fileExists(atPath: backup))
        #expect(file.state(helper: helper) == .installed)
        #expect(try file.uninstall() == .wrote(backedUp: false))
        #expect(read(real) == (try ClaudeSettings.removing(from: compact)))
    }

    @Test func aDanglingSymlinkIsRefused() throws {
        try FileManager.default.createDirectory(
            atPath: (settings as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: settings, withDestinationPath: "/nowhere/settings.json")
        let file = ClaudeSettingsFile(path: settings)
        let reason = refusal { try file.install(helper: helper) }
        #expect(reason == "the settings file is a symbolic link to a file that does not exist")
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: settings)) == "/nowhere/settings.json")
        #expect(!FileManager.default.fileExists(atPath: "/nowhere"))
        if case .refused(let r) = file.state(helper: helper) { #expect(r == reason) } else { Issue.record("not refused") }
    }

    @Test func aFileThatDoesNotParseIsRefusedAndKept() throws {
        try put("{\"model\": \"opus\",}", at: settings)
        let file = ClaudeSettingsFile(path: settings)
        #expect(refusal { try file.install(helper: helper) }?.hasPrefix("the settings file is not plain JSON") == true)
        #expect(refusal { try file.uninstall() }?.hasPrefix("the settings file is not plain JSON") == true)
        #expect(read(settings) == "{\"model\": \"opus\",}")
        #expect(!FileManager.default.fileExists(atPath: backup))
        if case .refused = file.state(helper: helper) {} else { Issue.record("not refused") }
    }

    @Test func aReadOnlyFileIsRefused() throws {
        try put(compact, at: settings, mode: 0o444)
        let reason = refusal { try ClaudeSettingsFile(path: settings).install(helper: helper) }
        #expect(reason == "the settings file is read-only")
        #expect(read(settings) == compact)
        #expect(!FileManager.default.fileExists(atPath: backup))
    }

    @Test func aFolderCozydevCannotWriteIsRefused() throws {
        try put(compact, at: settings)
        let dir = (settings as NSString).deletingLastPathComponent
        chmod(dir, 0o500)
        defer { chmod(dir, 0o700) }
        let reason = refusal { try ClaudeSettingsFile(path: settings).install(helper: helper) }
        #expect(reason == "cozydev cannot write in the folder \(dir)")
        #expect(read(settings) == compact)
    }

    @Test func aChangeDuringTheWriteIsReadAgainOnce() throws {
        try put(compact, at: settings)
        var calls = 0
        let file = ClaudeSettingsFile(path: settings)
        let outcome = try file.install(helper: helper, beforeCommit: {
            calls += 1
            // Claude Code writes the file between cozydev's read and its rename, the first time only.
            if calls == 1 { try? Data(#"{"model":"opus"}"#.utf8).write(to: URL(fileURLWithPath: settings)) }
        })
        #expect(calls == 2)
        #expect(outcome == .wrote(backedUp: true))
        let now = read(settings) ?? ""
        #expect(ClaudeSettings.isInstalled(in: now, helper: helper))
        #expect(now.contains("\"model\": \"opus\""))
        #expect(!now.contains("mirror.sh"))
        // The backup is of what the file was when cozydev first wrote it, Claude Code's change included.
        #expect(read(backup) == #"{"model":"opus"}"#)
        #expect(leftovers(in: (settings as NSString).deletingLastPathComponent).isEmpty)
    }

    @Test func aFileThatKeepsChangingIsGivenUpOn() throws {
        try put(compact, at: settings)
        var calls = 0
        let file = ClaudeSettingsFile(path: settings)
        let reason = refusal {
            try file.install(helper: helper, beforeCommit: {
                calls += 1
                try? Data("{\"n\":\(calls)}".utf8).write(to: URL(fileURLWithPath: settings))
            })
        }
        #expect(reason == "Claude Code changed the file while cozydev was writing it; try again")
        #expect(calls == 2)
        #expect(read(settings) == "{\"n\":2}")
        #expect(leftovers(in: (settings as NSString).deletingLastPathComponent).isEmpty)
    }

    @Test func aFileThatAppearsDuringTheWriteIsAChange() throws {
        var calls = 0
        let file = ClaudeSettingsFile(path: settings)
        _ = try file.install(helper: helper, beforeCommit: {
            calls += 1
            if calls == 1 { try? Data(compact.utf8).write(to: URL(fileURLWithPath: settings)) }
        })
        #expect(calls == 2)
        let now = read(settings) ?? ""
        #expect(now.contains("mirror.sh"))
        #expect(ClaudeSettings.isInstalled(in: now, helper: helper))
        #expect(read(backup) == compact)
    }

    @Test func aHardLinkedFileIsRefused() throws {
        try put(compact, at: settings)
        let other = folder.appendingPathComponent("elsewhere.json").path
        #expect(link(settings, other) == 0)
        let reason = refusal { try ClaudeSettingsFile(path: settings).install(helper: helper) }
        #expect(reason == "the settings file has another hard link, which replacing it would break")
        #expect(read(settings) == compact)
        #expect(read(other) == compact)
        #expect(!FileManager.default.fileExists(atPath: backup))
    }

    @Test func aDirectoryInThePlaceOfTheFileIsRefused() throws {
        try FileManager.default.createDirectory(atPath: settings, withIntermediateDirectories: true)
        #expect(refusal { try ClaudeSettingsFile(path: settings).install(helper: helper) } == "the settings file is not a regular file")
    }

    @Test func wrappingWritesOnceAndBacksUpOnce() throws {
        let original = #"{"model":"opus","statusLine":{"type":"command","command":"npx -y ccstatusline"}}"#
        try put(original, at: settings)
        let file = ClaudeSettingsFile(path: settings)
        #expect(file.meter(helper: helper) == .other)
        #expect(try file.wrapStatusLine(helper: helper) == .wrote(backedUp: true))
        #expect(read(backup) == original)
        #expect(file.meter(helper: helper) == .ours)
        let wrapped = read(settings)
        #expect(try file.wrapStatusLine(helper: helper) == .unchanged)
        #expect(read(settings) == wrapped)
        #expect(try file.unwrapStatusLine() == .wrote(backedUp: false))
        #expect(file.meter(helper: helper) == .other)
        #expect(try OrderedJSON.parse(read(settings) ?? "") == OrderedJSON.parse(original))
        #expect(try file.unwrapStatusLine() == .unchanged)
        #expect(read(backup) == original)
    }

    @Test func aFileWithoutAStatusLineHasNoMeterAndUninstallUnwraps() throws {
        try put(#"{"model":"opus"}"#, at: settings)
        let file = ClaudeSettingsFile(path: settings)
        #expect(file.meter(helper: helper) == .none)
        #expect(ClaudeSettingsFile(path: folder.appendingPathComponent("nothing.json").path).meter(helper: helper) == .none)
        try file.install(helper: helper)
        try file.wrapStatusLine(helper: helper)
        #expect(try file.uninstall() == .wrote(backedUp: false))
        #expect(try OrderedJSON.parse(read(settings) ?? "") == OrderedJSON.parse(#"{"model":"opus"}"#))
    }

    @Test func aFileThatIsNotJSONIsRefusedForTheMeterToo() throws {
        try put("{ not json", at: settings)
        let file = ClaudeSettingsFile(path: settings)
        #expect(refusal { try file.wrapStatusLine(helper: helper) }?.hasPrefix("the settings file is not plain JSON") == true)
        #expect(read(settings) == "{ not json")
        #expect(!FileManager.default.fileExists(atPath: backup))
        if case .refused = file.meter(helper: helper) {} else { Issue.record("not refused") }
    }

    @Test func aStatusLineThatIsNotACommandIsRefusedForTheMeter() throws {
        try put(#"{"statusLine":"x"}"#, at: settings)
        let file = ClaudeSettingsFile(path: settings)
        let reason = "\"statusLine\" in the settings file is not a command"
        #expect(refusal { try file.wrapStatusLine(helper: helper) } == reason)
        #expect(file.meter(helper: helper) == .refused(reason))
        #expect(read(settings) == #"{"statusLine":"x"}"#)
    }

    // MARK: The theme

    /// A settings file holding `text`, in a folder of its own.
    func scratch(_ text: String) throws -> ClaudeSettingsFile {
        try put(text, at: settings)
        return ClaudeSettingsFile(path: settings)
    }

    func text(_ file: ClaudeSettingsFile) throws -> String {
        try #require(read(file.path))
    }

    @Test func theThemeIsSetAndPutBackAndTheRestOfTheFileStands() throws {
        let file = try scratch(#"{"model": "opus", "theme": "dark", "hooks": {}}"#)
        #expect(try file.theme() == "dark")
        #expect(try file.setTheme(ClaudeTheme.setting) == .wrote(backedUp: true))
        #expect(try file.theme() == "custom:cozydev" && text(file).contains(#""model": "opus""#))
        #expect(try file.setTheme(ClaudeTheme.setting) == .unchanged)
        try file.setTheme(nil)
        #expect(try file.theme() == nil && text(file).contains(#""hooks""#))
    }

    @Test func aSettingsFileThatDoesNotParseIsNotGivenATheme() throws {
        let file = try scratch("{ not json")
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try file.setTheme(ClaudeTheme.setting) }
        #expect(try text(file) == "{ not json")
    }
}
