import Foundation
import Testing
@testable import CozyCore

@Suite struct ThemeFolderTests {
    private static let minimal: Data = {
        try! Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("minimal.scene.json"))
    }()

    private func state() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("themes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url.appendingPathComponent(ThemeFolder.folderName), withIntermediateDirectories: true)
        return url
    }

    private func sceneData(title: String) -> Data {
        let text = String(decoding: Self.minimal, as: UTF8.self)
        let encoded = String(decoding: try! JSONEncoder().encode(title), as: UTF8.self)
        return Data(text.replacingOccurrences(of: "\"title\": \"Minimal\"", with: "\"title\": \(encoded)").utf8)
    }

    @discardableResult
    private func lay(_ folder: ThemeFolder, _ id: String, title: String) throws -> URL {
        let file = try #require(folder.file(id))
        try sceneData(title: title).write(to: file)
        return file
    }

    @Test func aFileNamedByAnIdIsAThemeWithItsFilesTitle() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        try lay(folder, "skogen", title: "Skogen")
        for name in ["Berget.cozytheme", "a b.cozytheme", "skogen.json", "x.cozytheme.bak",
                     String(repeating: "a", count: ThemeCatalog.idLimit + 1) + ".cozytheme"] {
            try sceneData(title: "Other").write(to: folder.url.appendingPathComponent(name))
        }
        let listing = folder.list(bundled: [])
        #expect(listing.entries.count == 1)
        let entry = try #require(listing.entries.first)
        #expect(entry.id == "skogen" && entry.title == "Skogen" && entry.own)
        #expect(entry.file == folder.file("skogen"))
        #expect(listing.notes.isEmpty)
    }

    @Test func aLinkAPipeAndAFileOverTheCapAreNotThemes() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        let outside = folder.url.deletingLastPathComponent().appendingPathComponent("outside.scene.json")
        try Self.minimal.write(to: outside)
        try FileManager.default.createSymbolicLink(at: folder.file("l")!, withDestinationURL: outside)
        #expect(mkfifo(folder.file("p")!.path, 0o600) == 0)
        try Data(count: SceneDocReader.Caps.fileBytes + 1).write(to: folder.file("big")!)
        let listing = folder.list(bundled: [])
        #expect(listing.entries.isEmpty)
        for name in ["l.cozytheme", "p.cozytheme", "big.cozytheme"] {
            #expect(listing.notes.contains { $0.contains(name) }, "no note for \(name)")
        }
    }

    @Test func aFileTheReaderRefusesIsNotShownAndSaysWhy() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        try Data("{}".utf8).write(to: folder.file("bad")!)
        let first = try #require(SceneDocReader.read(Data("{}".utf8)).failureErrors.first)
        let listing = folder.list(bundled: [])
        #expect(listing.entries.isEmpty)
        #expect(listing.notes.count == 1)
        #expect(listing.notes.first?.contains("bad.cozytheme") == true)
        #expect(listing.notes.first?.contains(first.message) == true)
    }

    @Test func aBundledThemesIdIsNotShownFromTheFolder() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        try lay(folder, "lighthouse", title: "Lighthouse")
        let listing = folder.list(bundled: ["lighthouse"])
        #expect(listing.entries.isEmpty)
        #expect(listing.notes.count == 1 && listing.notes.first?.contains("lighthouse.cozytheme") == true)
        #expect(listing.read == 0)
    }

    @Test func theFolderShowsAtMostItsCapInIdOrder() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        let ids = (0..<(ThemeFolder.most + 2)).map { String(format: "t-%03d", $0) }
        for id in ids.reversed() { try lay(folder, id, title: id) }
        let listing = folder.list(bundled: [])
        #expect(listing.entries.map(\.id) == Array(ids.prefix(ThemeFolder.most)))
        #expect(listing.left == 2)
        let unnamed = listing.notes.filter { !$0.contains(".cozytheme") }
        #expect(unnamed.count == 1 && unnamed.first?.contains("\(listing.left)") == true)
    }

    @Test func aThemePastTheCapIsShownOnceThereIsRoom() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        let ids = (0...ThemeFolder.most).map { String(format: "t-%03d", $0) }
        for id in ids { try lay(folder, id, title: id) }
        let first = folder.list(bundled: [])
        #expect(!first.entries.contains { $0.id == ids.last })
        try FileManager.default.removeItem(at: folder.file(ids[0])!)
        let second = folder.list(known: first, bundled: [])
        #expect(second.entries.contains { $0.id == ids.last })
        #expect(second.read == 1)
    }

    @Test func anUnchangedFolderIsNotReadAgain() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        try lay(folder, "a", title: "A")
        try lay(folder, "b", title: "B")
        let first = folder.list(bundled: [])
        #expect(first.read == 2)
        let second = folder.list(known: first, bundled: [])
        #expect(second.read == 0 && second.entries == first.entries && second.notes.isEmpty)
        try lay(folder, "b", title: "B with a longer title")
        let third = folder.list(known: second, bundled: [])
        #expect(third.read == 1)
        #expect(third.entries.first { $0.id == "b" }?.title == "B with a longer title")
    }

    @Test func aTitleThatShowsNothingShowsTheId() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        try lay(folder, "empty", title: "")
        try lay(folder, "spaces", title: "   ")
        try lay(folder, "format", title: "\u{200B}\u{200B}")
        let listing = folder.list(bundled: [])
        #expect(listing.entries.count == 3)
        for entry in listing.entries { #expect(entry.title == entry.id) }
    }

    @Test func aRunOnItsOwnStateFolderSeesNoThemesOfTheHomeFolders() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("home-\(UUID().uuidString)")
        let homeState = SessionPolicy.directory(environment: [:], home: home)
        let homeFolder = ThemeFolder(stateDirectory: homeState)
        try FileManager.default.createDirectory(at: homeFolder.url, withIntermediateDirectories: true)
        try lay(homeFolder, "mine", title: "Mine")
        let other = try state()
        let own = SessionPolicy.directory(environment: ["COZYDEV_STATE_DIR": other.path], home: home)
        #expect(ThemeFolder(stateDirectory: own).list(bundled: []).entries.isEmpty)
        let plain = SessionPolicy.directory(environment: [:], home: home)
        #expect(ThemeFolder(stateDirectory: plain).list(bundled: []).entries.map(\.id) == ["mine"])
    }

    @Test func nothingButAnIdBecomesAFileInTheFolder() throws {
        let folder = ThemeFolder(stateDirectory: try state())
        #expect(folder.file("../x") == nil && folder.file("a/b") == nil && folder.file("") == nil)
        #expect(folder.entry("../x", title: "X") == nil)
    }
}

private extension Result where Failure == SceneDocErrors {
    var failureErrors: [SceneDocError] {
        if case .failure(let errors) = self { return errors.errors }
        return []
    }
}
