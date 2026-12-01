import Foundation
import Testing
@testable import CozyCore

@Suite struct ThemeCatalogTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func fill(_ dir: URL, rows: [(String, String)], files: [String]) throws {
        let list = rows.map { "{\"id\": \(json($0.0)), \"title\": \(json($0.1))}" }.joined(separator: ",")
        try Data("{\"themes\": [\(list)]}".utf8).write(to: dir.appendingPathComponent(ThemeCatalog.listName))
        for name in files { try Data("{}".utf8).write(to: dir.appendingPathComponent("\(name).scene.json")) }
    }

    private func json(_ s: String) -> String {
        String(data: (try? JSONEncoder().encode(s)) ?? Data(), encoding: .utf8) ?? "\"\""
    }

    @Test func aRowWithoutItsFileAndAFileWithoutItsRowAreNotInTheMenu() throws {
        let dir = try folder()
        try fill(dir, rows: [("a", "A"), ("b", "B")], files: ["a", "c"])
        #expect(ThemeCatalog(folder: dir).entries.map(\.id) == ["a"])
    }

    @Test func theMenuKeepsTheListsOrder() throws {
        let dir = try folder()
        try fill(dir, rows: [("b", "B"), ("a", "A")], files: ["a", "b"])
        #expect(ThemeCatalog(folder: dir).entries.map(\.id) == ["b", "a"])
    }

    @Test func aTitleIsCutAndLosesItsControlCharacters() throws {
        let dir = try folder()
        let title = String(repeating: "x", count: 5) + "\n" + String(repeating: "y", count: ThemeCatalog.titleLimit + 5) + "\u{7}"
        try fill(dir, rows: [("a", title)], files: ["a"])
        let entry = try #require(ThemeCatalog(folder: dir).entry("a"))
        #expect(entry.title.count == ThemeCatalog.titleLimit)
        #expect(entry.title.unicodeScalars.allSatisfy { $0.properties.generalCategory != .control })
    }

    @Test func anIdThatIsAPathIsNotATheme() throws {
        let owned = try folder()
        defer { try? FileManager.default.removeItem(at: owned) }
        let dir = owned.appendingPathComponent("themes")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ids = ["../x", "a/b", "A", "", String(repeating: "a", count: 41)]
        try fill(dir, rows: ids.map { ($0, "T") }, files: ["A", String(repeating: "a", count: 41)])
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("a"), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: dir.appendingPathComponent("a/b.scene.json"))
        try Data("{}".utf8).write(to: owned.appendingPathComponent("x.scene.json"))
        #expect(ThemeCatalog(folder: dir).entries.isEmpty)
    }

    @Test func aMissingOrBrokenListGivesNoThemes() throws {
        let dir = try folder()
        #expect(ThemeCatalog(folder: dir).entries.isEmpty)
        #expect(ThemeCatalog(folder: nil).entries.isEmpty)
        let list = dir.appendingPathComponent(ThemeCatalog.listName)
        try Data("not json".utf8).write(to: list)
        try Data("{}".utf8).write(to: dir.appendingPathComponent("a.scene.json"))
        #expect(ThemeCatalog(folder: dir).entries.isEmpty)
        let pad = String(repeating: " ", count: 64 * 1024)
        try Data("{\"themes\": [{\"id\": \"a\", \"title\": \"A\"}]}\(pad)".utf8).write(to: list)
        #expect(ThemeCatalog(folder: dir).entries.isEmpty)
    }

    @Test func aPickIsRefusedWhileTheEnvironmentNamesTheDoc() throws {
        let dir = try folder()
        try fill(dir, rows: [("a", "A")], files: ["a"])
        let catalog = ThemeCatalog(folder: dir)
        guard case .refuse(let line) = catalog.pick("a", environment: ["COZYDEV_THEME": "/x/y.scene.json"]) else {
            Issue.record("expected a refusal"); return
        }
        #expect(line.contains("COZYDEV_THEME"))
        #expect(catalog.pick("a", environment: [:]) == .take(try #require(catalog.entry("a"))))
        guard case .refuse(let missing) = catalog.pick("nosuch", environment: [:]) else {
            Issue.record("expected a refusal"); return
        }
        #expect(missing.contains("nosuch"))
        #expect(catalog.pick("a", environment: ["COZYDEV_THEME": ""]) == .take(try #require(catalog.entry("a"))))
    }

    @Test func everyThemeOnTheCheckedInListHasItsSceneFile() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Themes/bundled.json"))
        let rows = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])["themes"] as? [[String: Any]]
        #expect(rows?.isEmpty == false)
        for row in rows ?? [] {
            let id = try #require(row["id"] as? String)
            #expect(ThemeCatalog.isID(id))
            #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Themes/\(id)/\(id).scene.json").path))
        }
    }

    @Test func aPickTakesAnOwnThemeAndABundledThemeWinsItsId() throws {
        let dir = try folder()
        try fill(dir, rows: [("a", "A")], files: ["a"])
        var catalog = ThemeCatalog(folder: dir)
        let file = dir.appendingPathComponent("x.cozytheme")
        catalog.own = [ThemeEntry(id: "b", title: "B", file: file, own: true),
                       ThemeEntry(id: "a", title: "Other A", file: file, own: true)]
        #expect(catalog.pick("b", environment: [:]) == .take(catalog.own[0]))
        #expect(catalog.entry("a")?.own == false)
        guard case .refuse = catalog.pick("b", environment: ["COZYDEV_THEME": "a"]) else {
            Issue.record("a pick was taken while COZYDEV_THEME names the theme")
            return
        }
    }

    private let reordering: [UInt32] = [0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
                                        0x2066, 0x2067, 0x2068, 0x2069, 0x2028, 0x2029]

    @Test func aTitleCannotReorderOrBreakALine() {
        let shown = ThemeCatalog.shown("ab\u{202E}cd\u{2028}ef\u{2066}")
        #expect(shown == "abcdef")
        #expect(!shown.unicodeScalars.contains { reordering.contains($0.value) })
    }

    @Test func aTitleOfStackedMarksIsCut() {
        let title = "a" + String(repeating: "\u{0301}", count: 100_000) + String(repeating: "b", count: ThemeCatalog.titleLimit)
        let shown = ThemeCatalog.shown(title)
        #expect(shown.unicodeScalars.count <= 4 * ThemeCatalog.titleLimit)
        #expect(shown.count <= ThemeCatalog.titleLimit)
    }

    @Test func whatIsSaidOfAFileIsShortAndOnOneLine() {
        let text = (0..<1000).map { _ in String(repeating: "x", count: 97) + "\n\u{202E}\u{2028}" }.joined()
        let said = ThemeCatalog.said(text)
        #expect(!said.contains("\n"))
        #expect(!said.unicodeScalars.contains { reordering.contains($0.value) })
        #expect(said.count <= Printable.longestText && !said.isEmpty)
    }

    /// A list whose rows are written as they stand, each its own JSON object, with an empty scene file for each id.
    private func fill(_ dir: URL, rows: [String], files: [String]) throws {
        try Data("{\"themes\": [\(rows.joined(separator: ","))]}".utf8).write(to: dir.appendingPathComponent(ThemeCatalog.listName))
        for name in files { try Data("{}".utf8).write(to: dir.appendingPathComponent("\(name).scene.json")) }
    }

    @Test func aSharedThemesRowGivesItsAuthor() throws {
        let dir = try folder()
        try fill(dir, rows: [
            #"{"id": "lighthouse", "title": "Lighthouse"}"#,
            #"{"id":"sjoboden","title":"Sjöboden","community":true,"author":"Anna"}"#,
        ], files: ["lighthouse", "sjoboden"])
        let catalog = ThemeCatalog(folder: dir)
        let shared = try #require(catalog.entry("sjoboden"))
        #expect(shared.community && shared.author == "Anna")
        let lighthouse = try #require(catalog.entry("lighthouse"))
        #expect(!lighthouse.community && lighthouse.author == nil)
    }

    @Test func aListWithoutTheNewFieldsReadsAsBefore() throws {
        let dir = try folder()
        try fill(dir, rows: [("lighthouse", "Lighthouse"), ("deepwood", "Deepwood")], files: ["lighthouse", "deepwood"])
        let entries = ThemeCatalog(folder: dir).entries
        #expect(entries.map(\.id) == ["lighthouse", "deepwood"])
        #expect(entries.allSatisfy { !$0.community && $0.author == nil })
    }

    /// Review Focus 3: the author stands in a menu row, on the list and as git's author, so it is one line that
    /// reads in order, has no address's brackets, is short, and is a name and not only punctuation.
    @Test func anAuthorCannotBreakTheMenusLineOrGitsAuthor() {
        let cleaned = ThemeCatalog.author("An\nna\u{202E} <x@y>")
        #expect(!cleaned.contains("\n") && !cleaned.unicodeScalars.contains { $0.value == 0x202E })
        #expect(!cleaned.contains("<") && !cleaned.contains(">"))
        #expect(cleaned.contains("Anna"))
        let long = ThemeCatalog.author(String(repeating: "a", count: 200))
        #expect(long.count < 200 && long.count <= ThemeCatalog.authorLimit && !long.isEmpty)
        #expect(ThemeCatalog.author("   ") == "")
        #expect(ThemeCatalog.author("...") == "")
        #expect(ThemeCatalog.author("\"") == "")
    }

    @Test func aSharedThemeWithoutAnAuthorIsLeftOutAndNamed() throws {
        let dir = try folder()
        try fill(dir, rows: [
            #"{"id": "lighthouse", "title": "Lighthouse"}"#,
            #"{"id": "nobody", "title": "Nobody", "community": true}"#,
            #"{"id": "blank", "title": "Blank", "community": true, "author": "  "}"#,
        ], files: ["lighthouse", "nobody", "blank"])
        let catalog = ThemeCatalog(folder: dir)
        #expect(catalog.entries.map(\.id) == ["lighthouse"])
        #expect(catalog.dropped == ["nobody", "blank"])
    }

    @Test func communityHasItsHeaderOnlyWhenThereIsSuchATheme() {
        let file = URL(fileURLWithPath: "/nowhere/x.scene.json")
        let a = ThemeEntry(id: "a", title: "A", file: file)
        let b = ThemeEntry(id: "b", title: "B", file: file)
        let shared = ThemeEntry(id: "s", title: "S", file: file, community: true, author: "Anna")
        let own = ThemeEntry(id: "o", title: "O", file: file, own: true)
        #expect(ThemeCatalog.menuRows(bundled: [a, b, shared], own: [])
            == [.theme(a), .theme(b), .separator, .communityHeader, .theme(shared)])
        #expect(ThemeCatalog.menuRows(bundled: [a, b], own: []) == [.theme(a), .theme(b)])
        #expect(ThemeCatalog.menuRows(bundled: [a, b, shared], own: [own])
            == [.theme(a), .theme(b), .separator, .communityHeader, .theme(shared), .separator, .ownHeader, .theme(own)])
        #expect(ThemeCatalog.menuRows(bundled: [a, b], own: [own]) == [.theme(a), .theme(b), .separator, .ownHeader, .theme(own)])
    }
}
