import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// Every command that bakes a theme says, first, whose engine drew and whether it baked: `moments --lint` baked a
/// theme without a word, and through MCP the checkout that drew was not the one the working directory named.
@Suite struct OriginTests {
    /// The checkout the test bundle was built in, the engine these tests run.
    private var bundleCheckout: URL {
        Quiet.checkoutRoot(from: Bundle(for: ThemeFolder.self).bundleURL)
    }

    @Test func aCommandSaysWhenItBakedAndWhenItDidNot() throws {
        let folder = try themed(#"{"moments": []}"#)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try #require(try Studio.moments(theme: folder, lint: true).origin)
        #expect(first.baked?.hasSuffix("tiny.scene.json") == true)
        #expect(first.line.contains("; baked "))
        let second = try #require(try Studio.moments(theme: folder, lint: true).origin)
        #expect(second.baked == nil)
        #expect(second.line.hasSuffix("the bake was already the sources'"))
    }

    @Test func aCommandNamesTheCheckoutThatDrew() throws {
        let origin = Origin(scenes: [])
        #expect(origin.checkout == bundleCheckout.lastPathComponent)
        let commit = try #require(Origin.git(["rev-parse", "--short", "HEAD"], in: bundleCheckout))
        #expect(origin.commit == commit)
    }

    /// The tool run from a folder outside every checkout, as the MCP server runs a checkout's tool from its own root,
    /// names the checkout it was built in, not the folder it runs in; and its first line is that.
    @Test func theToolNamesItsOwnCheckoutNotTheFolderItRunsIn() throws {
        let folder = try themed(#"{"moments": []}"#)
        let elsewhere = FileManager.default.temporaryDirectory.appendingPathComponent("origin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        let tool = try themeTool()
        let process = Process()
        process.executableURL = tool
        // No glyph run of the suite's is kept in the user's cache.
        process.environment = ProcessInfo.processInfo.environment.merging(["COZYDEV_THEME_CACHE": "off"]) { $1 }
        process.arguments = ["moments", folder.path, "--lint"]
        process.currentDirectoryURL = elsewhere
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        let line = try #require(text.split(separator: "\n").first.map(String.init))
        let checkout = Quiet.checkoutRoot(from: tool.resolvingSymlinksInPath()).lastPathComponent
        #expect(line.hasPrefix("engine \(checkout) @ ") || line.hasPrefix("engine \(checkout) (not in git)"))
        #expect(line.contains("; baked "))
    }

    /// A command's JSON stays JSON with the origin in it, pretty or on one line; a list is left as it is.
    @Test func theJSONOfACommandHoldsItsOriginAndStaysJSON() throws {
        let origin = Origin(
            checkout: "cozydev", commit: "16cc7e7", changed: true,
            scenes: [Origin.Scene(file: "/t/x.scene.json", bake: .baked)])
        for json in [#"{\#n  "a" : 1\#n}"#, #"{"a":1}"#, "{\n\n}", "{}"] {
            let merged = origin.merged(into: json)
            let object = try #require(try JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [String: Any])
            let held = try #require(object["origin"] as? [String: Any])
            #expect(held["line"] as? String == origin.line)
            #expect(held["baked"] as? String == "/t/x.scene.json")
            if json.contains("\"a\"") { #expect(object["a"] as? Int == 1) }
        }
        #expect(origin.merged(into: "[1, 2]") == "[1, 2]")
        let output = StudioOutput(text: "moments: 0 hold their form", json: "{}", origin: origin)
        #expect(output.printout(json: false).split(separator: "\n").first.map(String.init) == origin.line)
    }

    /// A diff reads two scenes and says what each bake did; a scene file given as it is bakes nothing, and the line
    /// still names the engine.
    @Test func twoScenesAreEachNamedAndAGivenFileBakesNothing() throws {
        let both = Origin(
            checkout: "cozydev", commit: nil, changed: false,
            scenes: [
                Origin.Scene(file: "/t/a.scene.json", bake: .baked), Origin.Scene(file: "/t/b.scene.json", bake: .kept),
            ])
        #expect(both.line == "engine cozydev (not in git); baked /t/a.scene.json; /t/b.scene.json was already the sources' bake")
        let tiny = try BakedTiny.shared.get()
        let given = try #require(try Studio.moments(theme: tiny.file, lint: true).origin)
        #expect(given.scenes.map(\.bake) == [.given])
        #expect(given.line.hasPrefix("engine "))
        #expect(given.line.hasSuffix("a scene file given, nothing baked"))
    }

    /// A glyph command's origin names no scene file, and says after the engine what its bakes' runs did; through MCP
    /// the origin's line is all of the JSON a caller is shown first.
    @Test func aGlyphCommandsOriginSaysWhatItsRunsDid() throws {
        var origin = Origin(checkout: "cozydev", commit: "16cc7e7", changed: false, scenes: [])
        origin.glyph = "runs: 2, from the cache 2, run 0 (0.3 s)"
        #expect(origin.line == "engine cozydev @ 16cc7e7; runs: 2, from the cache 2, run 0 (0.3 s)")
        let merged = origin.merged(into: "{}")
        let object = try #require(try JSONSerialization.jsonObject(with: Data(merged.utf8)) as? [String: Any])
        #expect((object["origin"] as? [String: Any])?["line"] as? String == origin.line)
    }

    /// A scene file a bake wrote with every run from the cache is said so, not as baked, though it is new: nothing ran.
    @Test func aSceneWhoseRunsAllCameFromTheCacheIsSaidFetched() {
        let one = Origin(checkout: "cozydev", commit: nil, changed: false, scenes: [Origin.Scene(file: "/t/a.glyphs", bake: .fetched)])
        #expect(one.line == "engine cozydev (not in git); wrote /t/a.glyphs from the run cache")
        #expect(one.baked == "/t/a.glyphs")
    }
}
