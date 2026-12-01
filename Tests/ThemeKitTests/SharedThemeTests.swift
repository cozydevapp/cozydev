import Foundation
import Testing
@testable import ThemeKit

/// A theme shared as one JSON file: read under caps, names that cannot leave the folder, written only into a new one.
struct SharedThemeTests {
    private func sample(files: [String: String]? = nil) -> SharedTheme {
        SharedTheme(
            files: files ?? ["manifest.json": #"{"name": "t", "sources": ["a.js"]}"#, "a.js": "cozy.theme('t')\n"],
            scene: #"{"name": "t", "quote": "\"q\""}"#,
            report: .init(stamp: nil, warnings: ["a line"]))
    }

    private func message(_ data: Data) -> String? {
        do {
            _ = try SharedTheme.read(data)
            return nil
        } catch { return "\(error)" }
    }

    @Test func aFileRoundTripsToTheSameTheme() throws {
        let theme = sample()
        let data = try theme.encoded()
        #expect(try SharedTheme.read(data) == theme)
        #expect(try theme.encoded() == data)
    }

    @Test(arguments: ["../x.js", "/tmp/x.js", "a/b.js", ".hidden.js", "x.sh", ""])
    func aNameThatIsAPathFellsTheWholeFile(name: String) throws {
        let theme = sample(files: ["manifest.json": "{}", name: "x"])
        let said = try #require(message(try theme.encoded()))
        #expect(said.contains(name.isEmpty ? "\"\"" : name))
    }

    @Test func twoNamesThatDifferOnlyInCaseFellTheWholeFile() throws {
        let theme = sample(files: ["manifest.json": "{}", "A.js": "1", "a.js": "2"])
        let said = try #require(message(try theme.encoded()))
        #expect(said.contains("A.js") && said.contains("a.js"))
    }

    @Test func aFileOverACapIsRefusedBeforeItIsDecoded() throws {
        let over = message(Data(repeating: 0x78, count: SharedTheme.allBytes + 1))
        #expect(try #require(over).contains("\(SharedTheme.allBytes)"))

        var big = sample()
        big.files["b.js"] = String(repeating: "x", count: SharedTheme.fileBytes + 1)
        #expect(try #require(message(try big.encoded())).contains("b.js"))

        var many = sample()
        for n in 0...SharedTheme.mostFiles { many.files["f\(n).js"] = "" }
        #expect(try #require(message(try many.encoded())).contains("\(SharedTheme.mostFiles)"))
    }

    @Test func anUnknownFormatIsRefused() throws {
        var theme = sample()
        theme.format = 2
        let said = try #require(message(try theme.encoded()))
        #expect(said.contains("format \(SharedTheme.format)"))
    }

    @Test func writingMakesTheFolderAndOnlyTheFiles() throws {
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: parent) }
        let theme = sample()
        let folder = parent.appendingPathComponent("t")
        try theme.write(into: folder)
        let held = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(Set(held) == Set(theme.files.keys))
        for (name, text) in theme.files {
            #expect(try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) == text)
        }
        // A folder that exists is left as it is.
        #expect(throws: StudioError.self) { try sample(files: ["manifest.json": "{}"]).write(into: folder) }
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)) == Set(theme.files.keys))
        #expect(try String(contentsOf: folder.appendingPathComponent("a.js"), encoding: .utf8) == "cozy.theme('t')\n")
    }

    @Test func everyShippedThemeFitsInAFile() throws {
        // The five, whose size set the caps; a shared theme on the list came in such a file already.
        let ids = AppLaunch.shippedRows(repo.appendingPathComponent("Themes/bundled.json")).filter { !$0.community }.map(\.id)
        #expect(!ids.isEmpty)
        for id in ids {
            let folder = repo.appendingPathComponent("Themes/\(id)")
            let manifest = try String(contentsOf: folder.appendingPathComponent("manifest.json"), encoding: .utf8)
            let parsed = try #require(JSONSerialization.jsonObject(with: Data(manifest.utf8)) as? [String: Any])
            var files = ["manifest.json": manifest]
            files["moments.json"] = try? String(contentsOf: folder.appendingPathComponent("moments.json"), encoding: .utf8)
            for source in try #require(parsed["sources"] as? [String]) {
                files[source] = try String(contentsOf: folder.appendingPathComponent(source), encoding: .utf8)
            }
            let scene = try String(contentsOf: folder.appendingPathComponent("\(id).scene.json"), encoding: .utf8)
            let theme = SharedTheme(files: files, scene: scene, report: .init())
            #expect(try SharedTheme.read(theme.encoded()) == theme, "\(id)")
        }
    }
}
