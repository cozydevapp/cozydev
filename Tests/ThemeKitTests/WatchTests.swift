import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The scene file a watch's bake writes, and what it holds now.
private func doc(in folder: ThemeFolder) throws -> SceneDoc {
    let data = try Data(contentsOf: folder.url.appendingPathComponent("tiny.scene.json"))
    guard case .success(let doc) = SceneDocReader.read(data) else { throw ShotError("tiny.scene.json does not read") }
    return doc
}

private func save(_ text: String, in folder: ThemeFolder) throws {
    try text.write(to: folder.url.appendingPathComponent("theme.js"), atomically: true, encoding: .utf8)
}

@Test func theFirstLookBakesAndASaveBakesOnceTheFolderIsQuiet() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let watch = ThemeWatch(folder: folder.url, quiet: 0.3)
    guard case .baked(let report, _)? = watch.poll(now: 0) else {
        Issue.record("the first look did not bake")
        return
    }
    #expect(report.outputPath == folder.url.appendingPathComponent("tiny.scene.json").resolvingSymlinksInPath().path)
    #expect(try doc(in: folder).horizon == 0.4)
    // Nothing changed: no bake, and the bake's own output is not a change.
    #expect(watch.poll(now: 1) == nil)

    try save(minimalTheme(tweak: "doc.horizon = 0.5;"), in: folder)
    // Seen, but the folder has not been quiet for long enough yet.
    #expect(watch.poll(now: 2) == nil)
    #expect(watch.poll(now: 2.1) == nil)
    #expect(try doc(in: folder).horizon == 0.4)
    guard case .baked? = watch.poll(now: 2.35) else {
        Issue.record("the save did not bake")
        return
    }
    #expect(try doc(in: folder).horizon == 0.5)
    #expect(watch.poll(now: 3) == nil)
}

@Test func aBakeStuckPastItsTimeEndsWatch() throws {
    // As bake's own test: a built-in that never polls, which only the wall clock stops, and whose thread watch
    // can end only by exiting.
    let theme = "function generate() {\n  [].reverse.call({length: 2**53-1});\n  return {};\n}"
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": theme])
    let result = try runTool(["watch", folder.url.path, "--seconds", "1"])
    #expect(result.status == 1, "\(result.stderr)")
    #expect(result.elapsed < .seconds(6))
    #expect(result.stderr.contains("Start watch again"), "\(result.stderr)")
    #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("tiny.scene.json").path))
}

@Test func aBrokenSaveKeepsTheLastGoodDoc() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: "doc.horizon = 0.45;")])
    let watch = ThemeWatch(folder: folder.url, quiet: 0)
    _ = watch.poll(now: 0)
    let good = try Data(contentsOf: folder.url.appendingPathComponent("tiny.scene.json"))

    // JavaScript that does not parse.
    try save(minimalTheme(tweak: "doc.horizon = ;"), in: folder)
    guard case .failed(let error)? = watch.poll(now: 1) else {
        Issue.record("a broken save did not fail")
        return
    }
    #expect(Bake.messages(for: error, budget: JSBudget()).first?.hasPrefix("bake: ") == true)
    #expect(try Data(contentsOf: folder.url.appendingPathComponent("tiny.scene.json")) == good)

    // A doc the reader refuses writes nothing either.
    try save(minimalTheme(tweak: "doc.horizon = 7;"), in: folder)
    guard case .failed(BakeError.doc)? = watch.poll(now: 2) else {
        Issue.record("a refused doc did not fail")
        return
    }
    #expect(try Data(contentsOf: folder.url.appendingPathComponent("tiny.scene.json")) == good)

    // The next good save bakes again.
    try save(minimalTheme(tweak: "doc.horizon = 0.3;"), in: folder)
    guard case .baked? = watch.poll(now: 3) else {
        Issue.record("the good save after did not bake")
        return
    }
    #expect(try doc(in: folder).horizon == 0.3)
}

/// export writes `<id>.cozytheme` beside the sources: a watch that took it for a save would bake on every export.
@Test func aThemeFileWrittenBesideTheSourcesStartsNoBake() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let watch = ThemeWatch(folder: folder.url, quiet: 0.3)
    guard case .baked? = watch.poll(now: 0) else {
        Issue.record("the first look did not bake")
        return
    }
    try Data("{}".utf8).write(to: folder.url.appendingPathComponent("tiny.cozytheme"))
    #expect(watch.poll(now: 1) == nil)
    #expect(watch.poll(now: 2) == nil)
}
