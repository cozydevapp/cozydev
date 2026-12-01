import Foundation
import Testing
@testable import CozyCore

/// Each test gets its own temp folder, removed afterwards.
@Suite final class SessionStoreTests {
    let folder: URL
    var file: URL { folder.appendingPathComponent("session.json") }
    let fixedNow = Date(timeIntervalSince1970: 1_793_800_000)
    var badName: String { "session.json.bad-1793800000" }

    let fresh = SessionState(windows: [
        WindowState(frame: nil, tabs: [TabState(title: "zsh", customName: nil, pwd: "/tmp")], selectedIndex: 0),
    ])

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-session-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        // An unreadable file left by a test must not stop the folder going.
        if let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
            for name in names {
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0o644], ofItemAtPath: folder.appendingPathComponent(name).path)
            }
        }
        try? FileManager.default.removeItem(at: folder)
    }

    func store() -> SessionStore {
        let store = SessionStore(directory: folder, saves: true, now: { [fixedNow] in fixedNow })
        store.snapshot = { [fresh] in fresh }
        return store
    }

    func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    func contents(_ name: String) throws -> Data {
        try Data(contentsOf: folder.appendingPathComponent(name))
    }

    @Test func missingFileIsNoSessionAndSavingStaysOn() throws {
        let store = store()
        #expect(store.load() == nil)
        #expect(store.saves)
        store.saveNow()
        #expect(SessionState.decode(try contents("session.json")) == fresh)
    }

    @Test func halfWrittenFileIsMovedAsideAndKept() throws {
        let half = Data(#"{"version": 1, "windows": [{"tabs"#.utf8)
        try half.write(to: file)
        let store = store()
        #expect(store.load() == nil)
        #expect(store.saves)
        #expect(try names() == [badName])

        store.saveNow()
        #expect(try names() == ["session.json", badName])
        #expect(try contents(badName) == half)
        #expect(SessionState.decode(try contents("session.json")) == fresh)
    }

    @Test func asideNameTakenInTheSameSecondGetsANumber() throws {
        let earlier = Data("first bad".utf8)
        try earlier.write(to: folder.appendingPathComponent(badName))
        let second = Data("second bad".utf8)
        try second.write(to: file)

        let store = store()
        #expect(store.load() == nil)
        #expect(try names() == [badName, badName + "-1"])
        #expect(try contents(badName) == earlier)
        #expect(try contents(badName + "-1") == second)
    }

    @Test func laterVersionIsMovedAsideAndKept() throws {
        let later = Data(#"{"version": 2, "windows": [], "somethingNew": true}"#.utf8)
        try later.write(to: file)
        let store = store()
        #expect(store.load() == nil)
        #expect(try names() == [badName])
        #expect(try contents(badName) == later)
        store.saveNow()
        #expect(try contents(badName) == later)
    }

    @Test func unreadableFileIsNeverWrittenOver() throws {
        let original = fresh.encoded()
        try original.write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        // Running as root would read it anyway, and the test would mean nothing.
        try #require(!FileManager.default.isReadableFile(atPath: file.path))

        let store = store()
        store.snapshot = { SessionState(windows: []) }
        #expect(store.load() == nil)
        #expect(!store.saves)
        store.setNeedsSave()
        store.saveNow()

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try names() == ["session.json"])
        #expect(try contents("session.json") == original)
    }

    @Test func folderInPlaceOfTheFileTurnsSavingOff() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        let store = store()
        #expect(store.load() == nil)
        #expect(!store.saves)
        store.saveNow()
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }

    @Test func refusedFileThatCannotBeMovedIsKeptAndSavingTurnsOff() throws {
        let half = Data("{".utf8)
        try half.write(to: file)
        // A folder that cannot be written to: the file stays, readable, but
        // cannot be moved out of it.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        try #require(!FileManager.default.isWritableFile(atPath: folder.path))

        let store = store()
        #expect(store.load() == nil)
        #expect(!store.saves)
        store.saveNow()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        #expect(try names() == ["session.json"])
        #expect(try contents("session.json") == half)
    }

    @Test func launchThatDoesNotSaveWritesNothing() throws {
        let store = SessionStore(directory: folder, saves: false)
        store.snapshot = { [fresh] in fresh }
        store.saveNow()
        #expect(try names().isEmpty)
    }
}
