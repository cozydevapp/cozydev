import Darwin
import Foundation
import Testing
@testable import CozyCore

/// Bundles here are folders with a file or two; identity, validity and the trash are the test's own.
@Suite final class AppMoverTests {
    let fm = FileManager.default
    let root: URL
    let source: URL
    let folder: URL
    let trashFolder: URL
    let running = CodeIdentity(identifier: "app.cozydev", team: "TEAM123456", cdhash: "aa11", build: 11, version: "1.1")

    init() throws {
        root = fm.temporaryDirectory.appendingPathComponent("mover-\(UUID().uuidString)")
        source = root.appendingPathComponent("Volume/cozydev.app")
        folder = root.appendingPathComponent("Applications")
        trashFolder = root.appendingPathComponent("Trash")
        try fm.createDirectory(at: trashFolder, withIntermediateDirectories: true)
        try makeBundle(at: source, holding: "new")
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func makeBundle(at url: URL, holding text: String) throws {
        try fm.createDirectory(at: url.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url.appendingPathComponent("Contents/MacOS/cozydev"))
        try Data("plist".utf8).write(to: url.appendingPathComponent("Contents/Info.plist"))
    }

    func held(_ app: URL) -> String? {
        (try? Data(contentsOf: app.appendingPathComponent("Contents/MacOS/cozydev"))).map { String(decoding: $0, as: UTF8.self) }
    }

    func names(_ url: URL) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: url.path)) ?? []).sorted()
    }

    /// The trash moves what it is given into the test's own trash folder, as Finder's would.
    func mover(valid: Bool = true,
               move: @escaping (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) },
               trash: ((URL) throws -> Void)? = nil) -> AppMover {
        let into = trashFolder
        return AppMover(identity: { _ in nil }, isValid: { _, _ in valid }, move: move,
                        trash: trash ?? { try FileManager.default.moveItem(at: $0, to: into.appendingPathComponent(UUID().uuidString)) })
    }

    struct Refused: Error {}

    @Test func theCopyGetsItsNameOnlyWhenItIsTheRunningCode() throws {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var checked: [URL] = []
        let m = AppMover(identity: { _ in nil }, isValid: { url, _ in checked.append(url); return false },
                         trash: { _ in Issue.record("nothing is trashed") })
        #expect(throws: AppMover.Failure.signature) { try m.install(source, into: folder, as: running, replacing: false) }
        #expect(names(folder) == [])
        #expect(checked.count == 1 && checked.first?.lastPathComponent != "cozydev.app")
        #expect(held(source) == "new")
    }

    @Test func aCopyThatCannotBeMadeLeavesNothingBehind() throws {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let missing = root.appendingPathComponent("Gone/cozydev.app")
        #expect(throws: AppMover.Failure.copy) { try mover().install(missing, into: folder, as: running, replacing: false) }
        #expect(names(folder) == [])
    }

    @Test func aLeftoverFromAnAttemptThatDiedIsNotInTheWay() throws {
        let leftover = folder.appendingPathComponent(AppMover.partialName)
        try fm.createDirectory(at: leftover.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try Data("half".utf8).write(to: leftover.appendingPathComponent("Contents/half"))
        let copy = try mover().install(source, into: folder, as: running, replacing: false)
        #expect(copy.path == folder.appendingPathComponent("cozydev.app").path)
        #expect(names(folder) == ["cozydev.app"])
        #expect(held(copy) == "new")
        #expect(!fm.fileExists(atPath: copy.appendingPathComponent("Contents/half").path))
    }

    @Test func anOlderCopyGoesToTheTrashAndTheNewTakesItsPlace() throws {
        let installed = folder.appendingPathComponent("cozydev.app")
        try makeBundle(at: installed, holding: "old")
        let copy = try mover().install(source, into: folder, as: running, replacing: true)
        #expect(held(copy) == "new")
        #expect(names(folder) == ["cozydev.app"])
        let trashed = names(trashFolder)
        #expect(trashed.count == 1)
        #expect(trashed.first.map { held(trashFolder.appendingPathComponent($0)) } == "old")
    }

    @Test func anOlderCopyStaysAsItWasWhenTheNewOneIsNotTheRunningCode() throws {
        let installed = folder.appendingPathComponent("cozydev.app")
        try makeBundle(at: installed, holding: "old")
        let m = mover(valid: false, trash: { _ in Issue.record("nothing is trashed") })
        #expect(throws: AppMover.Failure.signature) { try m.install(source, into: folder, as: running, replacing: true) }
        #expect(names(folder) == ["cozydev.app"])
        #expect(held(installed) == "old")
    }

    @Test func anOlderCopyIsBackInItsPlaceWhenTheNewCannotTakeIt() throws {
        let installed = folder.appendingPathComponent("cozydev.app")
        try makeBundle(at: installed, holding: "old")
        // The new one's rename fails.
        let renameFails = mover(move: { from, to in
            if from.lastPathComponent == AppMover.partialName { throw Refused() }
            try FileManager.default.moveItem(at: from, to: to)
        }, trash: { _ in Issue.record("nothing is trashed") })
        #expect(throws: AppMover.Failure.rename) { try renameFails.install(source, into: folder, as: running, replacing: true) }
        #expect(names(folder) == ["cozydev.app"])
        #expect(held(installed) == "old")
        // The new one takes the name, and then the trash refuses the old.
        let trashFails = mover(trash: { _ in throw Refused() })
        #expect(throws: AppMover.Failure.replace) { try trashFails.install(source, into: folder, as: running, replacing: true) }
        #expect(names(folder) == ["cozydev.app"])
        #expect(held(installed) == "old")
        // Moving the old one aside fails.
        let asideFails = mover(move: { from, to in
            if from.lastPathComponent == "cozydev.app" { throw Refused() }
            try FileManager.default.moveItem(at: from, to: to)
        }, trash: { _ in Issue.record("nothing is trashed") })
        #expect(throws: AppMover.Failure.replace) { try asideFails.install(source, into: folder, as: running, replacing: true) }
        #expect(names(folder) == ["cozydev.app"])
        #expect(held(installed) == "old")
    }

    @Test func theCopyCarriesNoQuarantineAndTheSourceKeepsIts() throws {
        let mark = "0083;00000000;Safari;"
        let files = [source.path, source.appendingPathComponent("Contents").path,
                     source.appendingPathComponent("Contents/MacOS/cozydev").path,
                     source.appendingPathComponent("Contents/Info.plist").path]
        for path in files {
            #expect(setxattr(path, "com.apple.quarantine", mark, mark.utf8.count, 0, XATTR_NOFOLLOW) == 0)
        }
        let copy = try mover().install(source, into: folder, as: running, replacing: false)
        let copied = [copy.path, copy.appendingPathComponent("Contents").path,
                      copy.appendingPathComponent("Contents/MacOS").path,
                      copy.appendingPathComponent("Contents/MacOS/cozydev").path,
                      copy.appendingPathComponent("Contents/Info.plist").path]
        for path in copied {
            #expect(fm.fileExists(atPath: path))
            #expect(getxattr(path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) == -1, "\(path)")
        }
        for path in files {
            #expect(getxattr(path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) > 0, "\(path)")
        }
    }

    @Test func aFolderThatDoesNotExistYetIsMade() throws {
        let home = root.appendingPathComponent("Home o'neil \"x\"")
        let own = home.appendingPathComponent("Applications")
        #expect(!fm.fileExists(atPath: own.path))
        let copy = try mover().install(source, into: own, as: running, replacing: false)
        #expect(copy.path == own.appendingPathComponent("cozydev.app").path)
        #expect(held(copy) == "new")
    }

    /// A trash that records what it was handed before moving it into the test's trash folder.
    func recordingMover(_ handed: @escaping (URL) -> Void) -> AppMover {
        let into = trashFolder
        return AppMover(identity: { _ in nil }, isValid: { _, _ in true },
                        trash: { handed($0); try FileManager.default.moveItem(at: $0, to: into.appendingPathComponent(UUID().uuidString)) })
    }

    @Test func theOldCopyGoesToTheTrashUnderANameFinderShows() throws {
        try makeBundle(at: folder.appendingPathComponent("cozydev.app"), holding: "old")
        var handed: [URL] = []
        _ = try recordingMover { handed.append($0) }.install(source, into: folder, as: running, replacing: true)
        #expect(handed.count == 1)
        #expect(handed.allSatisfy { !$0.lastPathComponent.hasPrefix(".") && $0.pathExtension == "app" })
        #expect(names(folder) == ["cozydev.app"])
    }

    @Test func anOldCopyLeftAsideByAnAttemptThatDiedDoesNotStayHiddenInApplications() throws {
        // A replace died after the old one was moved aside and before the new one took the name.
        try makeBundle(at: folder.appendingPathComponent(AppMover.asideName), holding: "old")
        var handed: [URL] = []
        let copy = try recordingMover { handed.append($0) }.install(source, into: folder, as: running, replacing: false)
        #expect(held(copy) == "new")
        #expect(names(folder) == ["cozydev.app"])
        #expect(handed.count == 1 && handed.allSatisfy { !$0.lastPathComponent.hasPrefix(".") })
        #expect(names(trashFolder).map { held(trashFolder.appendingPathComponent($0)) } == ["old"])
    }

    @Test func aReadOnlyFileOfTheCopyLosesItsQuarantineToo() throws {
        let mark = "0083;00000000;Safari;"
        let binary = source.appendingPathComponent("Contents/MacOS/cozydev")
        #expect(setxattr(binary.path, "com.apple.quarantine", mark, mark.utf8.count, 0, XATTR_NOFOLLOW) == 0)
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: binary.path)
        let copy = try mover().install(source, into: folder, as: running, replacing: false)
        let copied = copy.appendingPathComponent("Contents/MacOS/cozydev").path
        #expect(getxattr(copied, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) == -1)
        #expect((try fm.attributesOfItem(atPath: copied)[.posixPermissions] as? Int) == 0o444)
    }

    @Test func anOldCopyWhoseVersionIsNoFileNameStillGoesToTheTrashUnderANameFinderShows() throws {
        try makeBundle(at: folder.appendingPathComponent("cozydev.app"), holding: "old")
        var handed: [URL] = []
        let into = trashFolder
        let odd = CodeIdentity(identifier: "app.cozydev", team: "TEAM123456", cdhash: "00", build: 10, version: "1.0/beta")
        let m = AppMover(identity: { _ in odd }, isValid: { _, _ in true },
                         trash: { handed.append($0); try FileManager.default.moveItem(at: $0, to: into.appendingPathComponent(UUID().uuidString)) })
        _ = try m.install(source, into: folder, as: running, replacing: true)
        #expect(handed.count == 1 && handed.allSatisfy { !$0.lastPathComponent.hasPrefix(".") })
        #expect(names(folder) == ["cozydev.app"])
    }
}
