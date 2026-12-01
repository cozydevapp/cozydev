import Darwin
import Foundation
import Testing
@testable import CozyCore

@Suite(.serialized) struct HelperCopyTests {
    let folder: URL
    var source: String { folder.appendingPathComponent("app/Contents/Helpers/cozydev-hook").path }
    var copy: String { folder.appendingPathComponent("state/bin/cozydev-hook").path }

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-helper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            atPath: (source as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data("first build".utf8).write(to: URL(fileURLWithPath: source))
        chmod(source, 0o755)
    }

    func mode(_ path: String) -> mode_t {
        var s = stat()
        return stat(path, &s) == 0 ? s.st_mode & 0o7777 : 0
    }

    @Test func whereTheCopyLives() {
        let home = URL(fileURLWithPath: "/Users/v")
        #expect(HelperCopy.location(home: home, environment: [:]) == "/Users/v/.local/state/cozydev/bin/cozydev-hook")
        #expect(HelperCopy.location(home: home, environment: ["COZYDEV_STATE_DIR": "/tmp/s"]) == "/tmp/s/bin/cozydev-hook")
        #expect(HelperCopy.location(home: home, environment: ["COZYDEV_STATE_DIR": ""]) == "/Users/v/.local/state/cozydev/bin/cozydev-hook")
    }

    @Test func aMissingCopyIsMadeInAPrivateFolder() throws {
        #expect(try HelperCopy.refresh(from: source, to: copy))
        #expect(FileManager.default.contents(atPath: copy) == Data("first build".utf8))
        #expect(mode(copy) == 0o755)
        #expect(mode((copy as NSString).deletingLastPathComponent) == 0o700)
    }

    @Test func aCopyThatIsTheSameIsLeftAlone() throws {
        _ = try HelperCopy.refresh(from: source, to: copy)
        var before = stat()
        stat(copy, &before)
        #expect(try HelperCopy.refresh(from: source, to: copy) == false)
        var after = stat()
        stat(copy, &after)
        #expect(before.st_ino == after.st_ino)
    }

    @Test func aCopyThatDiffersIsReplaced() throws {
        _ = try HelperCopy.refresh(from: source, to: copy)
        try Data("second build".utf8).write(to: URL(fileURLWithPath: source))
        #expect(try HelperCopy.refresh(from: source, to: copy))
        #expect(FileManager.default.contents(atPath: copy) == Data("second build".utf8))
        #expect(mode(copy) == 0o755)
        let rest = try FileManager.default.contentsOfDirectory(atPath: (copy as NSString).deletingLastPathComponent)
        #expect(rest == ["cozydev-hook"])
    }

    @Test func aCopyWithTheWrongModeIsMadeRight() throws {
        _ = try HelperCopy.refresh(from: source, to: copy)
        chmod(copy, 0o644)
        #expect(try HelperCopy.refresh(from: source, to: copy))
        #expect(mode(copy) == 0o755)
    }

    @Test func aMissingSourceIsAPlainReason() {
        do {
            _ = try HelperCopy.refresh(from: folder.appendingPathComponent("none").path, to: copy)
            Issue.record("no error")
        } catch let r as ClaudeSettingsFile.Refusal {
            #expect(r.reason == "cozydev's hook helper is missing from the app")
        } catch {
            Issue.record("other: \(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: copy))
    }
}
