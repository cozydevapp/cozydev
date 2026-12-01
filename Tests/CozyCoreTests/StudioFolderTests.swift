import Foundation
import Testing
@testable import CozyCore

@Suite struct StudioFolderTests {
    /// A stand-in bundle's studio (a skill of two files and a subfolder, sources for Lighthouse and Deepwood) and a home, both
    /// in a fresh temporary folder.
    struct Rig {
        let root: URL
        let resources: URL
        let home: URL
        let elsewhere: URL
        var folder: StudioFolder
        var tool: URL

        init(home name: String = "home") throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("studio-folder-\(UUID().uuidString)")
            resources = root.appendingPathComponent("cozydev.app/Contents/Resources", isDirectory: true)
            home = root.appendingPathComponent(name, isDirectory: true)
            elsewhere = root.appendingPathComponent("elsewhere", isDirectory: true)
            tool = root.appendingPathComponent("cozydev.app/Contents/MacOS/cozydev-theme")
            for made in [home, elsewhere] { try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true) }
            folder = StudioFolder(home: home, environment: [:])
            try lay("skill/SKILL.md", "the skill")
            try lay("skill/build.md", "how to build")
            try lay("skill/reading/one.md", "a reading")
            try lay("Themes/lighthouse/manifest.json", "{\"name\": \"lighthouse\"}")
            try lay("Themes/lighthouse/main.js", "lighthouse's code")
            try lay("Themes/deepwood/manifest.json", "{\"name\": \"deepwood\"}")
            try lay("Themes/deepwood/main.js", "deepwood's code")
        }

        var studio: URL { resources.appendingPathComponent("studio", isDirectory: true) }

        /// A file of the stand-in studio.
        func lay(_ relative: String, _ text: String) throws {
            let file = studio.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }

        func source(stamp: String = "first") throws -> StudioFolder.Source {
            try lay("stamp", stamp + "\n")
            return try #require(StudioFolder.Source(resources: resources, tool: tool, bundled: ["lighthouse", "deepwood"]))
        }

        func at(_ relative: String) -> URL { folder.url.appendingPathComponent(relative) }

        func text(_ relative: String) -> String? {
            FileManager.default.contents(atPath: at(relative).path).map { String(decoding: $0, as: UTF8.self) }
        }

        func exists(_ relative: String) -> Bool { StudioFolder.lkind(at(relative).path) != .missing }

        func modified(_ url: URL) throws -> Date {
            try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)
        }

        func write(_ relative: String, _ text: String) throws {
            let file = at(relative)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }

        func refusal(_ source: StudioFolder.Source) -> StudioFolder.Refusal? {
            do { _ = try folder.prepare(from: source); return nil } catch let refusal as StudioFolder.Refusal { return refusal } catch {
                Issue.record("not a refusal: \(error)")
                return nil
            }
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    @Test func aTranslocatedAppWritesNothingAndSaysToMoveIt() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.source()
        let moved = "/private/var/folders/8y/x/T/AppTranslocation/6F0C-11/d/cozydev.app/Contents/MacOS/cozydev-theme"
        let source = try #require(StudioFolder.Source(resources: rig.resources, tool: URL(fileURLWithPath: moved), bundled: ["lighthouse"]))
        let refusal = try #require(rig.refusal(source))
        #expect(refusal.why.contains("Applications"))
        #expect(!FileManager.default.fileExists(atPath: rig.folder.url.path))
    }

    /// Seen on the Mac mini (2026-12-01): a notarized disk image is not translocated, so an app opened straight from
    /// it ran from /Volumes and wrote a work folder whose .mcp.json named a tool that is gone once the image is ejected.
    @Test func anAppRunFromItsDiskImageWritesNothingAndSaysToMoveIt() throws {
        let rig = try Rig()
        defer { rig.remove() }
        var source = try rig.source()
        source.toolIsReadOnly = true
        let refusal = try #require(rig.refusal(source))
        #expect(refusal.why.contains("Applications"))
        #expect(!FileManager.default.fileExists(atPath: rig.folder.url.path))
    }

    @Test func aFirstPrepareLaysOutTheAppsPartAndSaysMade() throws {
        let rig = try Rig()
        defer { rig.remove() }
        let prepared = try rig.folder.prepare(from: rig.source())
        #expect(prepared == StudioFolder.Prepared(outcome: .made, left: []))
        #expect(rig.text(".claude/skills/cozydev-theme/SKILL.md") == "the skill")
        #expect(rig.text(".claude/skills/cozydev-theme/build.md") == "how to build")
        #expect(rig.text(".claude/skills/cozydev-theme/reading/one.md") == "a reading")
        let link = rig.at(".agents/skills/cozydev-theme")
        #expect(try !FileManager.default.destinationOfSymbolicLink(atPath: link.path).hasPrefix("/"))
        #expect(link.resolvingSymlinksInPath() == rig.at(".claude/skills/cozydev-theme").resolvingSymlinksInPath())
        #expect(rig.exists(".mcp.json"))
        #expect(rig.text("Themes/lighthouse/manifest.json") == "{\"name\": \"lighthouse\"}")
        #expect(rig.text("Themes/deepwood/main.js") == "deepwood's code")
    }

    @Test func thePersonsThemeIsUntouchedByARenewal() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        try rig.write("Themes/mine/main.js", "my own theme")
        let before = try rig.modified(rig.at("Themes/mine/main.js"))
        Thread.sleep(forTimeInterval: 0.02)
        #expect(try rig.folder.prepare(from: rig.source(stamp: "second")).outcome == .renewed)
        #expect(rig.text("Themes/mine/main.js") == "my own theme")
        #expect(try rig.modified(rig.at("Themes/mine/main.js")) == before)
    }

    @Test func whatThePersonPutInAFolderOfTheAppsStaysThroughARenewal() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        try rig.write("Themes/lighthouse/lighthouse.cost.json", "a cost")
        try rig.write("Themes/lighthouse/lighthouse.scene.json", "a bake")
        _ = try rig.folder.prepare(from: rig.source(stamp: "second"))
        #expect(rig.text("Themes/lighthouse/lighthouse.cost.json") == "a cost")
        #expect(rig.text("Themes/lighthouse/lighthouse.scene.json") == "a bake")
    }

    @Test func aNewerBundleRenewsTheSkillAndTakesAwayWhatItNoLongerHas() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        try FileManager.default.removeItem(at: rig.studio.appendingPathComponent("skill/reading"))
        try rig.lay("skill/build.md", "how to build, anew")
        let prepared = try rig.folder.prepare(from: rig.source(stamp: "second"))
        #expect(prepared.outcome == .renewed)
        #expect(rig.text(".claude/skills/cozydev-theme/build.md") == "how to build, anew")
        #expect(!rig.exists(".claude/skills/cozydev-theme/reading/one.md"))
        #expect(!rig.exists(".claude/skills/cozydev-theme/reading"))
    }

    @Test func aBundleThatMovedRenewsTheServersPath() throws {
        var rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        rig.tool = rig.root.appendingPathComponent("moved/cozydev.app/Contents/MacOS/cozydev-theme")
        #expect(try rig.folder.prepare(from: rig.source()).outcome == .renewed)
        let config = try JSONSerialization.jsonObject(with: try #require(FileManager.default.contents(atPath: rig.at(".mcp.json").path)))
        let server = (config as? [String: Any]).flatMap { ($0["mcpServers"] as? [String: Any])?["cozydev-theme"] as? [String: Any] }
        #expect(server?["command"] as? String == rig.tool.path)
    }

    @Test func anUnchangedBundleWritesNothing() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        let before = try rig.modified(rig.at(StudioFolder.marker))
        Thread.sleep(forTimeInterval: 0.02)
        #expect(try rig.folder.prepare(from: rig.source()).outcome == .current)
        #expect(try rig.modified(rig.at(StudioFolder.marker)) == before)
    }

    @Test func aPrepareThatWasCutShortIsFinishedByTheNext() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        // As the first writing leaves it: the stamp empty, and the skill half there.
        let markerFile = rig.at(StudioFolder.marker)
        var marker = try JSONDecoder().decode(StudioFolder.Marker.self, from: try Data(contentsOf: markerFile))
        marker.stamp = ""
        try JSONEncoder().encode(marker).write(to: markerFile)
        try FileManager.default.removeItem(at: rig.at(".claude/skills/cozydev-theme/build.md"))
        let prepared = try rig.folder.prepare(from: rig.source())
        #expect(prepared.outcome == .renewed)
        #expect(rig.text(".claude/skills/cozydev-theme/build.md") == "how to build")
        #expect(rig.text(".claude/skills/cozydev-theme/SKILL.md") == "the skill")
    }

    @Test func aBundledThemesFolderThatIsThePersonsIsLeftAloneAndNamed() throws {
        let rig = try Rig()
        defer { rig.remove() }
        try rig.write("Themes/lighthouse/main.js", "my lighthouse")
        let prepared = try rig.folder.prepare(from: rig.source())
        #expect(prepared.left == ["lighthouse"])
        #expect(rig.text("Themes/lighthouse/main.js") == "my lighthouse")
        #expect(try FileManager.default.contentsOfDirectory(atPath: rig.at("Themes/lighthouse").path) == ["main.js"])
        #expect(rig.text("Themes/deepwood/main.js") == "deepwood's code")
    }

    @Test func aLinkOnTheWayToTheAppsPartIsRefusedAndNothingIsWritten() throws {
        let rig = try Rig()
        defer { rig.remove() }
        try FileManager.default.createDirectory(at: rig.folder.url, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: rig.at(".claude"), withDestinationURL: rig.elsewhere)
        let refusal = try #require(rig.refusal(rig.source()))
        #expect(refusal.path == rig.at(".claude").path)
        #expect(try FileManager.default.contentsOfDirectory(atPath: rig.elsewhere.path).isEmpty)
        #expect(!rig.exists(StudioFolder.marker))
        #expect(!rig.exists(".mcp.json"))
    }

    @Test func aFolderOfTheAppsSwappedForALinkIsRefusedAtARenewal() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        let theirs = rig.elsewhere.appendingPathComponent("SKILL.md")
        try Data("their skill".utf8).write(to: theirs)
        try FileManager.default.removeItem(at: rig.at(".claude/skills/cozydev-theme"))
        try FileManager.default.createSymbolicLink(at: rig.at(".claude/skills/cozydev-theme"), withDestinationURL: rig.elsewhere)
        #expect(rig.refusal(try rig.source(stamp: "second")) != nil)
        #expect(String(decoding: try Data(contentsOf: theirs), as: UTF8.self) == "their skill")
        #expect(try FileManager.default.contentsOfDirectory(atPath: rig.elsewhere.path) == ["SKILL.md"])
    }

    @Test func aLinkInsideTheAppsSkillIsNeverWrittenThrough() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        let theirs = rig.elsewhere.appendingPathComponent("notes.md")
        try Data("their notes".utf8).write(to: theirs)
        try FileManager.default.removeItem(at: rig.at(".claude/skills/cozydev-theme/build.md"))
        try FileManager.default.createSymbolicLink(at: rig.at(".claude/skills/cozydev-theme/build.md"), withDestinationURL: theirs)
        let refusal = try #require(rig.refusal(try rig.source(stamp: "second")))
        #expect(refusal.path == rig.at(".claude/skills/cozydev-theme/build.md").path)
        #expect(String(decoding: try Data(contentsOf: theirs), as: UTF8.self) == "their notes")
    }

    @Test func thePersonsOwnServerFileIsRefusedNotReplaced() throws {
        let rig = try Rig()
        defer { rig.remove() }
        try rig.write(".mcp.json", "{\"mcpServers\": {}}")
        let refusal = try #require(rig.refusal(rig.source()))
        #expect(refusal.path == rig.at(".mcp.json").path)
        #expect(refusal.why.contains("Move it away"))
        #expect(rig.text(".mcp.json") == "{\"mcpServers\": {}}")
        #expect(!rig.exists(".claude/skills/cozydev-theme"))
    }

    @Test func aLostMarkerIsARefusalThatSaysWhatToMoveAway() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        try FileManager.default.removeItem(at: rig.at(StudioFolder.marker))
        let before = try FileManager.default.subpathsOfDirectory(atPath: rig.folder.url.path).sorted()
        let mcp = try rig.modified(rig.at(".mcp.json"))
        let refusal = try #require(rig.refusal(rig.source(stamp: "second")))
        #expect(refusal.why.contains("Move it away"))
        #expect(try FileManager.default.subpathsOfDirectory(atPath: rig.folder.url.path).sorted() == before)
        #expect(try rig.modified(rig.at(".mcp.json")) == mcp)
    }

    @Test func aFileWhereTheFolderGoesIsRefused() throws {
        let rig = try Rig()
        defer { rig.remove() }
        try Data("a file".utf8).write(to: rig.folder.url)
        let refusal = try #require(rig.refusal(rig.source()))
        #expect(refusal.path == rig.folder.url.path)
        #expect(String(decoding: try Data(contentsOf: rig.folder.url), as: UTF8.self) == "a file")
    }

    @Test func aMarkerThatNamesAPathOutsideTheAppsPlacesRemovesNothingThere() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        try rig.write("Themes/mine/main.js", "my own theme")
        try Data("beside the folder".utf8).write(to: rig.home.appendingPathComponent("x"))
        let markerFile = rig.at(StudioFolder.marker)
        var marker = try JSONDecoder().decode(StudioFolder.Marker.self, from: try Data(contentsOf: markerFile))
        marker.files += ["Themes/mine/main.js", "../x"]
        try JSONEncoder().encode(marker).write(to: markerFile)
        _ = try rig.folder.prepare(from: rig.source(stamp: "second"))
        #expect(rig.text("Themes/mine/main.js") == "my own theme")
        #expect(FileManager.default.contents(atPath: rig.home.appendingPathComponent("x").path) == Data("beside the folder".utf8))
    }

    @Test func aHomeWithASpaceAndAQuoteGivesAServerFileThatReads() throws {
        var rig = try Rig(home: "it's here")
        defer { rig.remove() }
        rig.tool = rig.home.appendingPathComponent("a \"quoted\" app/cozydev-theme")
        _ = try rig.folder.prepare(from: rig.source())
        let config = try JSONSerialization.jsonObject(with: try #require(FileManager.default.contents(atPath: rig.at(".mcp.json").path)))
        let server = (config as? [String: Any]).flatMap { ($0["mcpServers"] as? [String: Any])?["cozydev-theme"] as? [String: Any] }
        #expect(server?["command"] as? String == rig.tool.path)
    }

    @Test func aSourceWithNoStampIsNoSource() throws {
        let rig = try Rig()
        defer { rig.remove() }
        #expect(StudioFolder.Source(resources: rig.resources, tool: rig.tool, bundled: ["lighthouse"]) == nil)
    }

    @Test func aBundleWithoutItsSkillIsNoSource() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.source()
        try FileManager.default.removeItem(at: rig.studio.appendingPathComponent("skill/SKILL.md"))
        #expect(StudioFolder.Source(resources: rig.resources, tool: rig.tool, bundled: ["lighthouse"]) == nil)
    }

    @Test func aBundleThatLostItsSkillAfterItWasReadRemovesNothing() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        let installed = try FileManager.default.subpathsOfDirectory(atPath: rig.at(".claude/skills/cozydev-theme").path).sorted()
        let source = try rig.source(stamp: "second")
        try FileManager.default.removeItem(at: rig.studio.appendingPathComponent("skill"))
        #expect(rig.refusal(source) != nil)
        #expect(try FileManager.default.subpathsOfDirectory(atPath: rig.at(".claude/skills/cozydev-theme").path).sorted() == installed)
        let marker = try JSONDecoder().decode(StudioFolder.Marker.self, from: try Data(contentsOf: rig.at(StudioFolder.marker)))
        #expect(marker.stamp == "first")
    }

    @Test func aFolderOfTheSkillThatTheBundleCannotListRemovesNothing() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try rig.folder.prepare(from: rig.source())
        let reading = rig.studio.appendingPathComponent("skill/reading")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: reading.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: reading.path) }
        let refusal = try #require(rig.refusal(try rig.source(stamp: "second")))
        #expect(refusal.path == reading.path)
        #expect(rig.text(".claude/skills/cozydev-theme/reading/one.md") == "a reading")
    }

    @Test func theWorkFolderIsTheHomesUnlessTheDeveloperSwitchNamesAnother() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        let named = "/private/tmp/a work folder"
        let alone = StudioFolder(home: home, environment: [StudioFolder.workDirVariable: named])
        #expect(alone.url.path == home.appendingPathComponent(StudioFolder.name).path)
        let switched = StudioFolder(home: home, environment: [StudioFolder.workDirVariable: named, DeveloperSwitch.variable: "1"])
        #expect(switched.url.path == named)
    }
}
