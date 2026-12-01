import Foundation
import Testing
@testable import ThemeKit

/// The planted fixture copied to a fresh temp folder, its theme.js changed by `change` and saved under `source`, which
/// the manifest names as its one source; not baked.
private func plantedCopy(source: String = "theme.js", _ change: (String) -> String = { $0 }) throws -> ThemeFolder {
    let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/planted")
    let theme = try String(contentsOf: fixture.appendingPathComponent("theme.js"), encoding: .utf8)
    let sources = String(data: try JSONEncoder().encode([source]), encoding: .utf8)!
    return try ThemeFolder(manifest: #"{"name": "planted", "sources": \#(sources)}"#, files: [source: change(theme)])
}

/// The planted theme with its rock's two lines, theme.js:38 and :39, replaced by `lines`.
private func replacingRock(_ lines: String) -> (String) -> String {
    { theme in
        theme.replacingOccurrences(
            of: "  const rock = t.plate(\"rock\", \"land\", 12, 8);\n  rock.box(0, 0, 12, 8, 1);\n", with: lines)
    }
}

@Test func aBakedThingIsFoundAtTheRowThatMadeIt() throws {
    let planted = try BakedPlanted.shared.get()
    let map = try SourceMap.read(forScene: planted.file)
    #expect(map.shown(chain: map.chain(kind: "plate", name: "rock")) == "theme.js:38")
    #expect(map.shown(chain: map.chain(kind: "layer", name: "land")) == "theme.js:67")
    // The hill's ellipse, box and line, each at its own row.
    #expect(map.plateShapes["hill"]?.map { map.shown(chain: $0) } == ["theme.js:28", "theme.js:29", "theme.js:30"])
    #expect(map.things(file: "theme.js", line: 38) == ["plate:rock"])
}

@Test func aThingMadeInAHelperCarriesItsCallers() throws {
    let folder = try plantedCopy(replacingRock("""
          function stone(name) { return t.plate(name, "land", 12, 8); }
          const rock = stone("rock");
          rock.box(0, 0, 12, 8, 1);
          stone("rockA").box(0, 0, 12, 8, 1);
          stone("rockB").box(0, 0, 12, 8, 1);

        """))
    let map = try SourceMap.read(forScene: URL(fileURLWithPath: try Bake.bake(folder: folder.url).outputPath))
    let a = map.chain(kind: "plate", name: "rockA"), b = map.chain(kind: "plate", name: "rockB")
    #expect(map.shown(chain: a) == "theme.js:38 ← theme.js:41")
    #expect(a.first == b.first && a.dropFirst().first != b.dropFirst().first)
    // The row inside the helper holds every stone made through it.
    #expect(map.things(file: "theme.js", line: 38) == ["plate:rock", "plate:rockA", "plate:rockB"])
}

@Test func theMapIsRefusedForAnotherScene() throws {
    let folder = try plantedCopy()
    let file = URL(fileURLWithPath: try Bake.bake(folder: folder.url).outputPath)
    _ = try SourceMap.read(forScene: file)
    let handle = try FileHandle(forWritingTo: file)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(" ".utf8))
    try handle.close()
    #expect {
        try SourceMap.read(forScene: file)
    } throws: { error in
        "\(error)".contains("bake again")
    }
}

@Test func aFunctionNamedLikeAFrameCannotPutAnotherFileInTheMap() throws {
    let folder = try plantedCopy(replacingRock("""
          const o = {["x (/etc/passwd:1:1)"]() { return t.plate("rock", "land", 12, 8); }};
          const rock = o["x (/etc/passwd:1:1)"]();
          rock.box(0, 0, 12, 8, 1);

        """))
    let map = try SourceMap.read(forScene: URL(fileURLWithPath: try Bake.bake(folder: folder.url).outputPath))
    let rows = map.things.values.flatMap { $0 } + map.plateShapes.values.flatMap { $0.flatMap { $0 } }
    #expect(!rows.isEmpty)
    for row in rows {
        #expect(map.sources.indices.contains(row.file), "\(row)")
        #expect(map.sources.indices.contains(row.file) && (1...map.sources[row.file].lines).contains(row.line), "\(row)")
    }
    #expect(map.shown(chain: map.chain(kind: "plate", name: "rock")) == "theme.js:38 ← theme.js:39")
}

@Test func aSourceWithAnAwkwardNameIsShownAsANumber() throws {
    let folder = try plantedCopy(source: "the theme.js")
    let map = try SourceMap.read(forScene: URL(fileURLWithPath: try Bake.bake(folder: folder.url).outputPath))
    let row = try #require(map.chain(kind: "plate", name: "rock").first)
    #expect(map.sources.map(\.name) == ["the theme.js"])
    #expect(map.shown(row) == "source 1:38")
}

@Test func watchingAFolderDoesNotBakeAgainForItsOwnMap() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let watch = ThemeWatch(folder: folder.url, quiet: 0)
    guard case .baked? = watch.poll(now: 0) else {
        Issue.record("the first look did not bake")
        return
    }
    #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("tiny.scene.map.json").path))
    #expect(watch.poll(now: 1) == nil)
}
