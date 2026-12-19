import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A theme folder in a fresh temp directory, removed when the test ends. WatchTests use it too.
final class ThemeFolder {
    let url: URL

    init(manifest: String, files: [String: String]) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("bake-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try manifest.write(to: url.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        for (name, text) in files {
            try text.write(to: url.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// A theme whose generate returns the smallest doc the reader takes; `tweak` is JavaScript run on it first.
func minimalTheme(tweak: String = "") -> String {
    """
    function generate(input) {
      const doc = {
        format: 1, name: "tiny", title: "Tiny", author: "cozydev", version: "1.0.0", license: "MIT",
        horizon: 0.4,
        rim: [{elevation: -6, alpha: 0}, {elevation: 15, alpha: 0.9}],
        palettes: {land: {stops: [
          {elevation: -10, colors: ["#101820", "#203040"]},
          {elevation: 10, colors: ["#506070", "#8090a0"]}]}},
        plates: {hill: {palette: "land", width: 40, height: 30, shapes: [
          {kind: "ellipse", ink: 1, cx: 20, cy: 20, rx: 16, ry: 10 + input.seed - 1}]}},
        sprites: {}, places: {rocks: {x: 100, y: 0, fromRight: true}},
        paths: [], tracks: {}, schedules: [], routine: [],
        alarm: {place: "rocks", pose: "lantern", beamLayer: "beam"},
        scripts: {},
        layers: [
          {name: "sky", kind: "sky", cadence: 240, coarsens: true},
          {name: "beam", kind: "beam", cadence: 1, coarsens: true},
          {name: "land", kind: "plates", cadence: 0, coarsens: false,
           items: [{id: "hill", plate: "hill", anchor: {x: 0, y: 0}}]},
          {name: "man", kind: "man", cadence: 1, coarsens: false}],
        inputs: []
      };
      \(tweak)
      return doc;
    }
    """
}

let manifest = #"{"name": "tiny", "sources": ["theme.js"]}"#

@Test func bakeWritesWhatTheReaderTakes() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let report = try Bake.bake(folder: folder.url)
    let output = folder.url.appendingPathComponent("tiny.scene.json")
    #expect(report.outputPath == output.path)
    let data = try Data(contentsOf: output)
    #expect(report.bytes == data.count)
    #expect(report.heapPeak > 0)
    let doc = try SceneDocReader.read(data).get()
    #expect(doc.name == "tiny")
    // generate was given {seed: 1}.
    #expect(String(decoding: data, as: UTF8.self).contains("\"ry\":10"))
}

@Test func bakeIsDeterministic() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let first = try Bake.bake(folder: folder.url)
    let bytes = try Data(contentsOf: URL(fileURLWithPath: first.outputPath))
    let second = try Bake.bake(folder: folder.url)
    #expect(try Data(contentsOf: URL(fileURLWithPath: second.outputPath)) == bytes)
    #expect(first.ticks == second.ticks)
}

/// The app ships the committed `Themes/lighthouse/lighthouse.scene.json`: a fresh bake of Lighthouse's sources, with this `cozy.js`, gives
/// it byte for byte (the bake is deterministic), so an edited source or library without a bake fails here. It is the
/// check Lighthouse's own suite makes in its setup (`shipped`), made once a run, so this suite gains no bake.
@Test func theShippedLighthouseIsABakeOfItsSources() throws {
    _ = try shipped("lighthouse")
}

/// The same for Deepwood: the committed `Themes/deepwood/deepwood.scene.json` is a fresh bake of its sources.
@Test func theShippedDeepwoodIsABakeOfItsSources() throws {
    _ = try shipped("deepwood")
}

/// The same for Mountain Hut: the committed `Themes/mountain-hut/mountain-hut.scene.json` is a fresh bake of its sources.
@Test func theShippedMountainHutIsABakeOfItsSources() throws {
    _ = try shipped("mountain-hut")
}

/// The same for Sea Railway: the committed `Themes/sea-railway/sea-railway.scene.json` is a fresh bake of its sources.
@Test func theShippedSeaRailwayIsABakeOfItsSources() throws {
    _ = try shipped("sea-railway")
}

/// The same for Lagoon: the committed `Themes/lagoon/lagoon.scene.json` is a fresh bake of its sources.
@Test func theShippedLagoonIsABakeOfItsSources() throws {
    _ = try shipped("lagoon")
}

/// A theme whose source changed after its bake is refused by the check its suites make in their setup: a bake that
/// fails leaves the old scene file in place, and a suite that reads it would otherwise judge the old theme.
@Test func aThemeWhoseBakeIsOldIsRefusedByItsTests() throws {
    let folder = try themed(#"{"moments": []}"#)
    defer { try? FileManager.default.removeItem(at: folder) }
    _ = try Bake.bake(folder: folder)
    try bakedAsShipped(folder: folder)
    let source = folder.appendingPathComponent("theme.js")
    let text = try String(contentsOf: source, encoding: .utf8)
    try #require(text.contains(#"title: "Tiny""#))
    try text.replacingOccurrences(of: #"title: "Tiny""#, with: #"title: "Tinier""#)
        .write(to: source, atomically: true, encoding: .utf8)
    #expect {
        try bakedAsShipped(folder: folder)
    } throws: { error in
        "\(error)".contains("tiny.scene.json is not a bake of its sources: bake")
    }
}

/// The man's points reach the theme: `cozy.manPoint` gives the sheet's own pixel, mirrored when he faces left.
@Test func manPointsReachTheTheme() throws {
    let tweak = "const p = cozy.manPoint(\"fish\", 0, \"front\", false); doc.title = \"At \" + p[0] + \",\" + p[1];"
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: tweak)])
    let report = try Bake.bake(folder: folder.url)
    let doc = try SceneDocReader.read(try Data(contentsOf: URL(fileURLWithPath: report.outputPath))).get()
    let front = try #require(ManSprites.frames(.fish)[0].hands[.front])
    let mirrored = ManSprites.mirrored(front)
    #expect(doc.title == "At \(mirrored.x),\(mirrored.y)")
    // Sitting, the hand that lifts his cup, in the frame that lifts it, facing right as the sheet has him.
    let sitting = "const p = cozy.manPoint(\"sit\", 2, \"front\", true); doc.title = \"At \" + p[0] + \",\" + p[1];"
    let seated = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: sitting)])
    let seatedDoc = try SceneDocReader.read(
        try Data(contentsOf: URL(fileURLWithPath: try Bake.bake(folder: seated.url).outputPath))).get()
    try #require(ManSprites.frames(.sit).count == 4)
    let cup = try #require(ManSprites.frames(.sit)[2].hands[.front])
    #expect(seatedDoc.title == "At \(cup.x),\(cup.y)")
}

/// A ride on skis is held by its track's keys: a key names `ski`, and a later one holds its stop, a frame past the
/// eight it had before the run was drawn by heading, as the theme's run holds the frames it names. The script is `catch`, which needs no schedule.
@Test func aRideCanHoldHisSkiFrames() throws {
    let tweak = """
        doc.places.top = {x: 120, y: 0, fromRight: true};
        doc.tracks.run = {loop: 60, keys: [
          {t: 0, place: "rocks", pose: "ski"}, {t: 1, place: "top", frame: \(ManSki.stop), jump: true}]};
        doc.scripts.catch = {steps: [{seconds: 2, pose: "ski", ride: "run"}]};
        """
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: tweak)])
    let report = try Bake.bake(folder: folder.url)
    let doc = try SceneDocReader.read(try Data(contentsOf: URL(fileURLWithPath: report.outputPath))).get()
    #expect(doc.tracks["run"]?.keys.last?.frame == ManSki.stop)
    #expect(doc.scripts["catch"]?.steps.first?.pose == .ski)
}

/// A point the sheet does not have, a frame past a pose's last or a pose that is not his, stops the bake by name.
@Test func unknownManPointIsRefused() throws {
    for call in [
        #"cozy.manPoint("fish", 0, "elbow", true)"#, #"cozy.manPoint("fish", 7, "front", true)"#,
        #"cozy.manPoint("dance", 0, "front", true)"#,
    ] {
        let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: call + ";")])
        #expect {
            try Bake.bake(folder: folder.url)
        } throws: { error in
            guard case BakeError.script(.exception(let message)) = error else { return false }
            return message.contains("manPoint")
        }
    }
}

@Test func sourcesRunInTheManifestsOrder() throws {
    let folder = try ThemeFolder(
        manifest: #"{"name": "tiny", "sources": ["a.js", "b.js"]}"#,
        files: ["a.js": "var title = 'From a';", "b.js": minimalTheme(tweak: "doc.title = title + ' and b';")])
    let report = try Bake.bake(folder: folder.url)
    let doc = try SceneDocReader.read(try Data(contentsOf: URL(fileURLWithPath: report.outputPath))).get()
    #expect(doc.title == "From a and b")
}

@Test func readerErrorsComeBackWithTheirPaths() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: "doc.horizon = 7; doc.layers[2].items[0].plate = 'nowhere';")])
    let output = folder.url.appendingPathComponent("tiny.scene.json")
    #expect {
        try Bake.bake(folder: folder.url)
    } throws: { error in
        guard case BakeError.doc(let errors) = error else { return false }
        let paths = errors.map(\.path)
        return paths.contains("horizon") && paths.contains("layers[2].items[0].plate")
    }
    // Nothing is written for a doc the reader refuses.
    #expect(!FileManager.default.fileExists(atPath: output.path))
}

@Test func scriptErrorsNameTheSource() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": "function generate() {\n  return nope;\n}"])
    #expect {
        try Bake.bake(folder: folder.url)
    } throws: { error in
        guard case BakeError.script(.exception(let message)) = error else { return false }
        return message.contains("theme.js:2")
    }
}

@Test func badManifestsAreRefused() throws {
    let cases: [(manifest: String?, files: [String: String])] = [
        (nil, [:]),
        ("not json", [:]),
        (#"{"name": "tiny"}"#, [:]),
        (#"{"name": "tiny", "sources": ["missing.js"]}"#, [:]),
        (#"{"name": "tiny", "sources": []}"#, [:]),
        (#"{"name": "../tiny", "sources": ["theme.js"]}"#, ["theme.js": minimalTheme()]),
        (#"{"name": "", "sources": ["theme.js"]}"#, ["theme.js": minimalTheme()]),
        (#"{"name": "tiny", "sources": ["../theme.js"]}"#, [:]),
        (#"{"name": "tiny", "sources": ["/etc/hosts"]}"#, [:]),
    ]
    for (text, files) in cases {
        let folder = try ThemeFolder(manifest: text ?? "", files: files)
        if text == nil { try FileManager.default.removeItem(at: folder.url.appendingPathComponent("manifest.json")) }
        #expect(throws: BakeError.self, "\(text ?? "no manifest")") { try Bake.bake(folder: folder.url) }
    }
}

@Test func aSourceLinkedFromOutsideIsRefused() throws {
    let folder = try ThemeFolder(manifest: manifest, files: [:])
    let outside = try ThemeFolder(manifest: "{}", files: ["theme.js": minimalTheme()])
    try FileManager.default.createSymbolicLink(
        at: folder.url.appendingPathComponent("theme.js"), withDestinationURL: outside.url.appendingPathComponent("theme.js"))
    #expect(throws: BakeError.self) { try Bake.bake(folder: folder.url) }
}

@Test func oversizedFilesAreRefusedBeforeReading() throws {
    let big = String(repeating: " ", count: Bake.Caps.sourceBytes + 1) + minimalTheme()
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": big])
    #expect {
        try Bake.bake(folder: folder.url)
    } throws: { error in
        guard case BakeError.manifest(let message) = error else { return false }
        return message.contains("theme.js")
    }
}

@Test func anOutputPastTheReadersCapIsRefused() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: "doc.title = 'x'.repeat(5 << 20);")])
    #expect {
        try Bake.bake(folder: folder.url)
    } throws: { error in
        guard case BakeError.doc(let errors) = error else { return false }
        return errors.count == 1 && errors[0].path == "" && errors[0].message.contains("at most \(SceneDocReader.Caps.fileBytes)")
    }
    #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("tiny.scene.json").path))
}

/// The cozydev-theme that `swift test` built next to this test bundle.
func themeTool() throws -> URL {
    let products = Bundle(for: ThemeFolder.self).bundleURL.deletingLastPathComponent()
    let tool = products.appendingPathComponent("cozydev-theme")
    try #require(FileManager.default.isExecutableFile(atPath: tool.path), "no cozydev-theme in \(products.path)")
    return tool
}

/// Runs cozydev-theme with `arguments`, killing it after `limit`, and returns its exit status, its stdout and
/// stderr and how long it ran. Both streams go to files: a file never fills, so nothing reads while the child runs,
/// and no other thread is waited on, which a test on the cooperative pool must not do. Its glyph runs are kept in
/// `cache`, by default a fresh folder of its own removed after it, never the user's. `environment` is set over the
/// suite's own.
func runTool(
    _ arguments: [String], limit: Duration = .seconds(10), cache: URL? = nil, environment: [String: String] = [:]
) throws -> (status: Int32, stdout: String, stderr: String, elapsed: Duration) {
    let process = Process()
    process.executableURL = try themeTool()
    process.arguments = arguments
    let streams = FileManager.default.temporaryDirectory.appendingPathComponent("tool-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: streams, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: streams) }
    process.environment = ProcessInfo.processInfo.environment.merging(
        ["COZYDEV_THEME_CACHE": (cache ?? streams.appendingPathComponent("runs", isDirectory: true)).path]
            .merging(environment) { $1 }) { $1 }
    let outURL = streams.appendingPathComponent("stdout"), errURL = streams.appendingPathComponent("stderr")
    FileManager.default.createFile(atPath: outURL.path, contents: nil)
    FileManager.default.createFile(atPath: errURL.path, contents: nil)
    let outHandle = try FileHandle(forWritingTo: outURL), errHandle = try FileHandle(forWritingTo: errURL)
    defer { try? outHandle.close(); try? errHandle.close() }
    process.standardOutput = outHandle
    process.standardError = errHandle
    let start = ContinuousClock.now
    try process.run()
    while process.isRunning, ContinuousClock.now - start < limit {
        Thread.sleep(forTimeInterval: 0.05)
    }
    if process.isRunning {
        process.terminate()
        Issue.record("cozydev-theme \(arguments) was still running after \(limit)")
    }
    process.waitUntilExit()
    let elapsed = ContinuousClock.now - start
    let output = String(decoding: try Data(contentsOf: outURL), as: UTF8.self)
    let message = String(decoding: try Data(contentsOf: errURL), as: UTF8.self)
    return (process.terminationStatus, output, message, elapsed)
}

/// A bake run from a Rex block whose stderr is not a terminal (a file, a pipe, the suite) writes no OSC 7501, and a
/// bake given a cache folder remembers its run count beside it, never in the user's caches.
@Test func aBakeFromRexIntoAFileTellsRexNothing() throws {
    let cache = FileManager.default.temporaryDirectory.appendingPathComponent("rex-\(UUID().uuidString)/runs")
    defer { try? FileManager.default.removeItem(at: cache.deletingLastPathComponent()) }
    let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    let out = cache.deletingLastPathComponent().appendingPathComponent("tiny.glyphs")
    let run = try runTool(
        ["bake", tiny.path, "--out", out.path], limit: .seconds(60), cache: cache,
        environment: ["REX_BLOCK": "block:test"])
    #expect(run.status == 0, "\(run.stderr)")
    #expect(!run.stderr.contains("\u{1B}]7501"), "\(run.stderr.debugDescription)")
    let counts = cache.deletingLastPathComponent().appendingPathComponent("counts")
    #expect(RexProgress.expected(folder: tiny, command: "bake", counts: counts) == 1)
}

/// The suite's own runs of the tool keep their glyph runs in the folder they are given, never in the user's cache.
@Test func aToolRunGivenACacheFolderKeepsItsRunsThere() throws {
    let cache = FileManager.default.temporaryDirectory.appendingPathComponent("runs-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: cache) }
    let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    let out = cache.deletingLastPathComponent().appendingPathComponent("tiny-\(UUID().uuidString).glyphs")
    defer { try? FileManager.default.removeItem(at: out) }
    let run = try runTool(["bake", tiny.path, "--out", out.path], limit: .seconds(60), cache: cache)
    #expect(run.status == 0, "\(run.stderr)")
    let kept = try GlyphRunCache(folder: cache, engine: "", cap: .max).size()
    #expect(kept.entries > 0, "\(run.stdout)")
}

/// A bake told not to wait, whose run another process holds, says who holds it and exits 3, as an MCP call is told.
@Test func aBakeThatWillNotWaitIsToldWhoBakes() throws {
    let cache = FileManager.default.temporaryDirectory.appendingPathComponent("runs-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: cache) }
    let tiny = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/tiny")
    let out = cache.deletingLastPathComponent().appendingPathComponent("tiny-\(UUID().uuidString).glyphs")
    defer { try? FileManager.default.removeItem(at: out) }
    try #require(try runTool(["bake", tiny.path, "--out", out.path], limit: .seconds(60), cache: cache).status == 0)
    // Every run's key is held here, as a bake in another process would hold it.
    let keys = ((try? FileManager.default.subpathsOfDirectory(atPath: cache.path)) ?? []).filter { !$0.contains(".") && $0.contains("/") }
    try #require(!keys.isEmpty)
    let held = try keys.map { key -> Int32 in
        let descriptor = open(cache.appendingPathComponent(key).path + ".lock", O_RDWR | O_CREAT, 0o644)
        try #require(descriptor >= 0 && flock(descriptor, LOCK_EX | LOCK_NB) == 0)
        let line = Array("\(getpid())\nstrip 1".utf8)
        _ = line.withUnsafeBytes { pwrite(descriptor, $0.baseAddress, $0.count, 0) }
        return descriptor
    }
    defer { held.forEach { close($0) } }
    let run = try runTool(["bake", tiny.path, "--out", out.path, "--no-wait"], limit: .seconds(60), cache: cache)
    #expect(run.status == 3, "\(run.stdout)\(run.stderr)")
    #expect(run.stderr.contains("being baked by process \(getpid()) (strip 1)"), "\(run.stderr)")
}

@Test func moreToolRunsAtOnceThanThePoolHasThreadsAllReturn() async throws {
    // The full suite once hung for hours: every thread of Swift's cooperative pool sat in a test waiting on the
    // tool, and what each waited for needed a thread of its own that never came.
    let runs = ProcessInfo.processInfo.activeProcessorCount * 2
    let finished = await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<runs { group.addTask { (try? runTool(["help"]))?.status == 0 } }
        return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
    }
    #expect(finished == runs)
}

@Test func anUnpolledBuiltInEndsTheCommand() throws {
    // Reversing 2^53 - 1 missing elements runs in C without ever polling the interrupt handler, so only
    // the wall clock stops it; the command exits, which ends the stuck thread with the process.
    let theme = "function generate() {\n  [].reverse.call({length: 2**53-1});\n  return {};\n}"
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": theme])
    let result = try runTool(["bake", folder.url.path, "--seconds", "1"])
    #expect(result.status == 1, "\(result.stderr)")
    #expect(result.elapsed < .seconds(5))
    #expect(result.stderr.contains("ran past its 1 s"), "\(result.stderr)")
    #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("tiny.scene.json").path))
}

@Test func theCommandTakesOnlyAPositiveSeconds() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let path = folder.url.path
    for arguments in [["bake", path, "--seconds"], ["bake", path, "--seconds", "0"], ["bake", path, "--seconds", "nan"],
                      ["bake", path, "--seconds", "inf"], ["bake", path, "--frames", "1"]] {
        #expect(try runTool(arguments).status == 2, "\(arguments)")
    }
    #expect(try runTool(["bake", path, "--seconds", "5"]).status == 0)
}

@Test func manWithoutArgumentsWritesNothing() throws {
    let sheets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Sources/CozyCore/Resources/Man")
    func dates() throws -> [Date?] {
        try ManBake.fileNames.map { try FileManager.default.attributesOfItem(atPath: sheets.appendingPathComponent($0).path)[.modificationDate] as? Date }
    }
    let before = try dates()
    let result = try runTool(["man"])
    #expect(result.status == 2)
    #expect(result.stderr.contains("man --out"), "\(result.stderr)")
    #expect(try dates() == before)
}
