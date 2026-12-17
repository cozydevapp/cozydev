import Testing
import Foundation
import CozyCore
@testable import SceneEngine

/// Which scene a launch shows: the environment's doc, the stored choice, then Lighthouse, and always some content.
@Suite struct ThemeLaunchTests {
    private struct Bench {
        let resources: URL
        /// A state folder of its own, whose `themes` folder is the user's own.
        let state: URL
        var own: ThemeFolder { ThemeFolder(stateDirectory: state) }
        var themes: URL { resources.appendingPathComponent("themes") }
        func file(_ id: String) -> URL { themes.appendingPathComponent("\(id).scene.json") }
        func cleanUp() {
            try? FileManager.default.removeItem(at: resources)
            try? FileManager.default.removeItem(at: state)
        }

        /// A copy of `source` where the own theme `id` lies.
        func layOwn(_ id: String, from source: URL) throws {
            let file = try #require(own.file(id))
            try FileManager.default.createDirectory(at: own.url, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.copyItem(at: source, to: file)
        }
    }

    private func bench(list: Bool = true) throws -> Bench {
        let resources = FileManager.default.temporaryDirectory.appendingPathComponent("launch-\(UUID().uuidString)")
        let state = FileManager.default.temporaryDirectory.appendingPathComponent("launch-state-\(UUID().uuidString)")
        let bench = Bench(resources: resources, state: state)
        try FileManager.default.createDirectory(at: bench.themes, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: LighthouseLoadsTests.lighthouse, to: bench.file("lighthouse"))
        try FileManager.default.copyItem(at: DeepwoodLoadsTests.deepwood, to: bench.file("deepwood"))
        if list {
            let json = #"{"themes":[{"id":"lighthouse","title":"Lighthouse"},{"id":"deepwood","title":"Deepwood"},{"id":"tidepool","title":"Tidepool"}]}"#
            try Data(json.utf8).write(to: bench.themes.appendingPathComponent(ThemeCatalog.listName))
        }
        return bench
    }

    private func launch(
        _ bench: Bench, environment: [String: String] = [:], chosen: String?, own: Bool = true,
        waitsForDoc: Bool = false, lines: inout [String]
    ) -> SceneFile.Launch {
        var logged: [String] = []
        let result = SceneFile.launch(
            environment: environment, resources: bench.resources, catalog: ThemeCatalog(folder: bench.themes),
            chosen: chosen,
            own: own ? bench.own : nil, preview: nil, waitsForDoc: waitsForDoc, make: { DocScene(doc: $0, world: { WorldInputs() }) },
            makeGlyphs: { theme, denser in GlyphScene(theme: theme, world: { WorldInputs() }, denser: denser) },
            log: { logged.append($0) })
        lines = logged
        return result
    }

    private func spoil(_ url: URL) throws { try Data("{}".utf8).write(to: url) }

    @Test func theStoredChoiceIsWhatALaunchShows() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, chosen: "deepwood", lines: &lines)
        #expect((result.content as? DocScene)?.doc.name == "deepwood")
        #expect(result.shown == "deepwood")
        #expect(result.missed == nil)
        #expect(result.bytes == (try Data(contentsOf: bench.file("deepwood"))))
    }

    @Test func withNoChoiceALaunchShowsLighthouse() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, chosen: nil, lines: &lines)
        #expect((result.content as? DocScene)?.doc.name == "lighthouse")
        #expect(result.shown == "lighthouse")
    }

    @Test func theEnvironmentsDocWinsOverTheChoice() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, environment: ["COZYDEV_THEME": bench.file("lighthouse").path], chosen: "deepwood", lines: &lines)
        #expect((result.content as? DocScene)?.doc.name == "lighthouse")
        #expect(result.shown == nil)
    }

    @Test func aChoiceNotOnTheListIsNoChoice() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        var lines: [String] = []
        // "tidepool" is a row, but its file is not there, so the catalogue does not list it.
        let result = launch(bench, chosen: "tidepool", lines: &lines)
        #expect(result.shown == "lighthouse")
        #expect(result.missed == nil)
        #expect(result.forget)
        #expect(lines.isEmpty)
    }

    @Test func aChoiceWhoseFileIsGoneShowsLighthouseAndIsForgotten() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, chosen: "skogen", lines: &lines)
        #expect(result.shown == "lighthouse")
        #expect(result.missed == nil)
        #expect(result.forget)
        #expect(lines.isEmpty)

        // A path out of the stored choice never becomes a file: a good scene file where "../outside" would lead is
        // not shown.
        try FileManager.default.createDirectory(at: bench.own.url, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: DeepwoodLoadsTests.deepwood,
            to: bench.own.url.appendingPathComponent("../outside.\(ThemeFolder.fileExtension)"))
        let outside = launch(bench, chosen: "../outside", lines: &lines)
        #expect((outside.content as? DocScene)?.doc.name == "lighthouse")
        #expect(outside.own == nil)
    }

    @Test func aStoredChoiceOfAnOwnThemeIsWhatALaunchShows() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        try bench.layOwn("skogen", from: DeepwoodLoadsTests.deepwood)
        var lines: [String] = []
        let result = launch(bench, chosen: "skogen", lines: &lines)
        let doc = try #require((result.content as? DocScene)?.doc)
        #expect(doc.name == "deepwood")
        #expect(result.shown == "skogen")
        #expect(result.own?.id == "skogen")
        #expect(result.own?.own == true)
        #expect(result.own?.title == ThemeCatalog.shown(doc.title))
        #expect(result.bytes == (try Data(contentsOf: DeepwoodLoadsTests.deepwood)))
        #expect(result.file == bench.own.file("skogen"))
        #expect(!result.forget)
        #expect(result.missed == nil)
    }

    @Test func aBundleWithoutItsListDoesNotForgetTheChoice() throws {
        let bench = try bench(list: false)
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, chosen: "skogen", lines: &lines)
        #expect(!result.forget)
    }

    @Test func anOwnChoiceTheReaderRefusesShowsLighthouseAndSaysWhich() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        try bench.layOwn("skogen", from: DeepwoodLoadsTests.deepwood)
        try spoil(try #require(bench.own.file("skogen")))
        var lines: [String] = []
        let result = launch(bench, chosen: "skogen", lines: &lines)
        #expect((result.content as? DocScene)?.doc.name == "lighthouse")
        #expect(result.shown == "lighthouse")
        #expect(result.missed?.id == "skogen")
        #expect(!result.forget)
        #expect(lines.count == 1)
        #expect(lines.first?.contains("skogen.\(ThemeFolder.fileExtension)") == true)
    }

    @Test func anOwnChoiceIsNeverReadThroughALink() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        try FileManager.default.createDirectory(at: bench.own.url, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: try #require(bench.own.file("skogen")), withDestinationURL: DeepwoodLoadsTests.deepwood)
        var lines: [String] = []
        let result = launch(bench, chosen: "skogen", lines: &lines)
        #expect(result.shown == "lighthouse")
        #expect((result.content as? DocScene)?.doc.name == "lighthouse")
        #expect(result.own == nil)
    }

    @Test func aBundledThemeWinsItsIdAtLaunch() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        try bench.layOwn("deepwood", from: LighthouseLoadsTests.lighthouse)
        var lines: [String] = []
        let result = launch(bench, chosen: "deepwood", lines: &lines)
        #expect((result.content as? DocScene)?.doc.name == "deepwood")
        #expect(result.own == nil)
    }

    @Test func theEnvironmentsDocLeavesTheStoredChoiceAlone() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, environment: ["COZYDEV_THEME": bench.file("lighthouse").path], chosen: "skogen", lines: &lines)
        #expect(result.shown == nil)
        #expect(!result.forget)
        #expect(result.own == nil)
    }

    @Test func aChoiceThatDoesNotLoadGivesLighthouseAndSaysWhich() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        try spoil(bench.file("deepwood"))
        var lines: [String] = []
        let result = launch(bench, chosen: "deepwood", lines: &lines)
        #expect(result.shown == "lighthouse")
        #expect(result.missed?.id == "deepwood")
        #expect(lines.count == 1)
        #expect(lines.first?.contains(bench.file("deepwood").lastPathComponent) == true)
    }

    @Test func whenNothingLoadsTheLaunchStillHasContent() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        try spoil(bench.file("lighthouse"))
        try spoil(bench.file("deepwood"))
        var lines: [String] = []
        let result = launch(bench, chosen: "deepwood", lines: &lines)
        #expect(result.content is InkContent)
        #expect(result.shown == nil)
        #expect(lines.filter { $0.hasPrefix("cozydev: no scene, the windows show plain ink: ") }.count == 1)

        let engine = try SceneEngine(renderer: try SceneRenderer.make(), content: result.content, system: SystemMotionState())
        let good = try DocScene.load(LighthouseLoadsTests.lighthouse, world: { WorldInputs() })
        try engine.replace(content: good)
    }

    @Test func withoutAListTheLaunchShowsLighthouse() throws {
        let bench = try bench(list: false)
        defer { bench.cleanUp() }
        var lines: [String] = []
        let result = launch(bench, chosen: "deepwood", lines: &lines)
        #expect((result.content as? DocScene)?.doc.name == "lighthouse")
        #expect(result.shown == nil)
    }

    @Test func aBrokenEnvironmentDocIsInkNotLighthouse() throws {
        let bench = try bench()
        defer { bench.cleanUp() }
        let broken = bench.resources.appendingPathComponent("broken.scene.json")
        try spoil(broken)
        for waits in [true, false] {
            var lines: [String] = []
            let result = launch(bench, environment: ["COZYDEV_THEME": broken.path], chosen: nil, waitsForDoc: waits, lines: &lines)
            #expect(result.content is InkContent)
            #expect(result.shown == nil)
            if waits {
                #expect(lines.count == 2)
                #expect(lines.last == "cozydev: the scene waits for a good doc at \(broken.path): plain ink until then")
            } else {
                #expect(lines.count == 1)
            }
        }
    }
}
