import Foundation
import Testing
@testable import ThemeKit

private let valuedTheme: String = {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/valued/theme.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}()

/// The valued theme with `change` made to its source, in a fresh folder, not baked.
private func valuedCopy(_ change: (String) -> String = { $0 }) throws -> ThemeFolder {
    try ThemeFolder(manifest: #"{"name": "valued", "sources": ["theme.js"]}"#, files: ["theme.js": change(valuedTheme)])
}

private func scratchFile(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("values-\(UUID().uuidString)-\(name).scene.json")
}

/// A baked scene's JSON.
private func scene(_ file: URL) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
}

private func plateWidth(_ file: URL, _ name: String) throws -> Int? {
    ((try scene(file)["plates"] as? [String: Any])?[name] as? [String: Any])?["width"] as? Int
}

private func anchorX(_ file: URL, item: String) throws -> Int? {
    let layers = try #require(scene(file)["layers"] as? [[String: Any]])
    let items = layers.compactMap { $0["items"] as? [[String: Any]] }.flatMap { $0 }
    return (items.first { $0["id"] as? String == item }?["anchor"] as? [String: Any])?["x"] as? Int
}

/// The valued theme with each cozy.value("…", d) written out as d.
private func withoutValues(_ text: String) -> String {
    text.replacingOccurrences(of: #"cozy.value("rock.w", 12)"#, with: "12")
        .replacingOccurrences(of: #"cozy.value("tower.side", "left")"#, with: #""left""#)
        .replacingOccurrences(of: #"cozy.value("drift.farX", 440)"#, with: "440")
}

@Test func aBakeWithoutValuesIsTheBakeOfTheSameThemeWithoutThem() throws {
    let valued = try valuedCopy()
    let plain = try valuedCopy(withoutValues)
    #expect(!plain.url.path.isEmpty && withoutValues(valuedTheme).contains("cozy.value") == false)
    let a = try Bake.bake(folder: valued.url)
    let b = try Bake.bake(folder: plain.url)
    #expect(try Data(contentsOf: URL(fileURLWithPath: a.outputPath)) == Data(contentsOf: URL(fileURLWithPath: b.outputPath)))
}

@Test func aNumberMakesTheRockWiderAndNothingInTheFolderChanges() throws {
    let valued = try Baked.fixture("valued")
    let own = try Data(contentsOf: valued.file)
    let out = scratchFile("wide")
    _ = try Bake.bake(folder: valued.folder, values: ["rock.w": "20"], out: out)
    #expect(try plateWidth(out, "rock") == 20)
    #expect(try plateWidth(valued.file, "rock") == 12)
    #expect(try Data(contentsOf: valued.file) == own)
    // Its map sits beside it and keeps the declared values.
    #expect(try SourceMap.read(forScene: out).values["rock.w"]?.value == .number(12))
}

@Test func aTextChoosesWhereTheTowerStands() throws {
    let valued = try Baked.fixture("valued")
    let out = scratchFile("right")
    _ = try Bake.bake(folder: valued.folder, values: ["tower.side": "right"], out: out)
    #expect(try anchorX(out, item: "tower") == 90)
    #expect(try anchorX(valued.file, item: "tower") == 50)
}

@Test func aBakeWithValuesNeedsAFileOutsideTheTheme() throws {
    let valued = try Baked.fixture("valued")
    #expect(throws: (any Error).self) { try Bake.bake(folder: valued.folder, values: ["rock.w": "20"]) }
    #expect(throws: (any Error).self) {
        try Bake.bake(folder: valued.folder, values: ["rock.w": "20"], out: valued.folder.appendingPathComponent("x.scene.json"))
    }
    #expect(throws: (any Error).self) {
        try Bake.bake(folder: valued.folder, values: ["rock.w": "20"], out: valued.folder.appendingPathComponent("sub/../x.scene.json"))
    }
}

@Test func aValueNothingReadsStopsTheBake() throws {
    let valued = try Baked.fixture("valued")
    let out = scratchFile("typo")
    do {
        _ = try Bake.bake(folder: valued.folder, values: ["rock.width": "20"], out: out)
        Issue.record("the bake took a value no call reads")
    } catch {
        let message = Bake.messages(for: error, budget: JSBudget()).joined(separator: "\n")
        #expect(message.contains("rock.width"))
        #expect(message.contains("drift.farX, rock.w, tower.side"))
    }
    #expect(!FileManager.default.fileExists(atPath: out.path))
}

@Test func aValueOfTheWrongSortStopsTheBake() throws {
    let valued = try Baked.fixture("valued")
    let out = scratchFile("wrong")
    #expect(throws: (any Error).self) { try Bake.bake(folder: valued.folder, values: ["rock.w": "wide"], out: out) }
    #expect(throws: (any Error).self) { try Bake.bake(folder: valued.folder, values: ["rock.w": ""], out: out) }
    #expect(!FileManager.default.fileExists(atPath: out.path))
}

@Test func oneNameWithTwoDefaultsStopsTheBake() throws {
    let folder = try valuedCopy {
        $0.replacingOccurrences(of: "  t.flipbook(\"wave\"", with: "  cozy.value(\"rock.w\", 14);\n  t.flipbook(\"wave\"")
    }
    #expect(throws: (any Error).self) { try Bake.bake(folder: folder.url) }
}

@Test func aValuesTextIsReadByItsDefaultsSort() throws {
    #expect(try ThemeValue.parse("a=b=c").raw == "b=c")
    #expect(try ThemeValue.parse("n=").raw == "")
    #expect(throws: (any Error).self) { try ThemeValue.parse("=3") }
    #expect(throws: (any Error).self) { try ThemeValue.parse("rock w=3") }
    #expect(throws: (any Error).self) { try ThemeValue.parse("noequals") }
    #expect(try ThemeValue.read("3", like: .text("left")) == .text("3"))
    #expect(try ThemeValue.read("3", like: .number(1)) == .number(3))
    #expect(try ThemeValue.read("false", like: .flag(true)) == .flag(false))
    #expect(throws: (any Error).self) { try ThemeValue.read("", like: .flag(true)) }
    #expect(throws: (any Error).self) { try ThemeValue.read("", like: .number(1)) }
    #expect(throws: (any Error).self) { try ThemeValue.read("nan", like: .number(1)) }
}

@Test func theThemesValuesAreListedWithTheirDefaultsAndRows() throws {
    let valued = try Baked.fixture("valued")
    let lines = try Studio.values(theme: valued.folder).text.split(separator: "\n").map(String.init)
    #expect(lines.count == 3)
    #expect(lines.map { $0.split(separator: " ").first.map(String.init) } == ["drift.farX", "rock.w", "tower.side"])
    #expect(lines[1] == "rock.w  12  theme.js:38")
}

@Test func keepingAValueRewritesItsDefaultAndNothingElse() throws {
    let sources = [(name: "theme.js", text: valuedTheme)]
    let (name, text) = try ValueKeep.rewrite(sources: sources, name: "rock.w", to: .number(20))
    #expect(name == "theme.js" && text.contains(#"cozy.value("rock.w", 20)"#))
    #expect(text.replacingOccurrences(of: #"cozy.value("rock.w", 20)"#, with: #"cozy.value("rock.w", 12)"#) == valuedTheme)
    // Single quotes, a text and a flag are literals too; a value of another sort is refused.
    let quoted = [(name: "a.js", text: "x = cozy.value( 'k' ,\n  'old' );")]
    #expect(try ValueKeep.rewrite(sources: quoted, name: "k", to: .text("new")).text == #"x = cozy.value( 'k' ,\n  "new" );"#
        .replacingOccurrences(of: "\\n", with: "\n"))
    #expect(throws: (any Error).self) { try ValueKeep.rewrite(sources: quoted, name: "k", to: .number(3)) }
}

@Test func aComputedDefaultIsNotRewritten() throws {
    let computed = valuedTheme.replacingOccurrences(of: #"cozy.value("rock.w", 12)"#, with: #"cozy.value("rock.w", BASE * 2)"#)
    #expect(throws: (any Error).self) { try ValueKeep.rewrite(sources: [(name: "theme.js", text: computed)], name: "rock.w", to: .number(20)) }
}

@Test func aValueCalledTwiceOrNeverInTheSourcesIsNotRewritten() throws {
    let twice = [(name: "a.js", text: #"cozy.value("k", 1); "#), (name: "b.js", text: #"cozy.value("k", 1)"#)]
    #expect(throws: (any Error).self) { try ValueKeep.rewrite(sources: twice, name: "k", to: .number(2)) }
    #expect(throws: (any Error).self) { try ValueKeep.rewrite(sources: twice, name: "other", to: .number(2)) }
}

@Test func keepingAValueRewritesTheSourceAndBakesIt() throws {
    let folder = try valuedCopy()
    let output = try Studio.keepValue(theme: folder.url, argument: "rock.w=20")
    #expect(output.text == "rock.w  theme.js:38  12 -> 20")
    let file = try Bake.sceneFile(in: folder.url)
    #expect(try plateWidth(file, "rock") == 20)
    #expect(try SourceMap.read(forScene: file).values["rock.w"]?.value == .number(20))
    #expect(throws: (any Error).self) { try Studio.keepValue(theme: folder.url, argument: "rock.w=wide") }
    #expect(throws: (any Error).self) { try Studio.keepValue(theme: folder.url, argument: "nothing=1") }
}

/// `value keep` wrote the source before it knew the value would bake, and left a theme that no longer baked.
@Test func aValueTheThemeCannotBakeLeavesTheSourceAsItWas() throws {
    let folder = try valuedCopy()
    let source = folder.url.appendingPathComponent("theme.js")
    let before = try Data(contentsOf: source)
    #expect(throws: (any Error).self) { try Studio.keepValue(theme: folder.url, argument: "rock.w=100000") }
    #expect(try Data(contentsOf: source) == before)
    _ = try Bake.bake(folder: folder.url)
}
