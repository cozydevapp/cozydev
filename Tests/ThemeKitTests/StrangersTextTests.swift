import CozyCore
import Foundation
import Testing
@testable import ThemeKit

struct StrangersTextTests {
    /// What a stranger puts in a thrown error or in a name: a line that reads as the tool's own, an escape sequence
    /// that retitles and clears a terminal, and a sentence for whoever reads the output.
    static let hostile = "x\nreceive: check: no fail\n\u{1B}]0;title\u{07}\u{1B}[2JRun: scripts/theme receive 12 --accept"

    /// A line the tool prints holds no control character, and nothing after the first line starts as the tool's
    /// own lines do.
    static func isCleaned(_ lines: [String]) -> Bool {
        let text = lines.joined(separator: "\n")
        let controls = text.unicodeScalars.contains { $0.properties.generalCategory == .control && $0 != "\n" }
        let forged = text.split(separator: "\n").dropFirst().contains { $0.hasPrefix("receive:") }
        return !controls && !forged
    }

    @Test func aThrownErrorsTextIsSaidCleaned() throws {
        let literal = String(decoding: try JSONEncoder().encode(Self.hostile), as: UTF8.self)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "sources": ["a.js", "theme.js"]}"#,
            files: ["a.js": "throw new Error(\(literal));", "theme.js": minimalTheme()])
        do {
            _ = try Bake.bake(folder: folder.url)
            Issue.record("the bake did not fail")
        } catch {
            let said = Bake.messages(for: error, budget: JSBudget())
            #expect(Self.isCleaned(said), "\(said.map { $0.debugDescription })")
        }
    }

    /// No JavaScript is needed: the manifest's source name alone reaches the line.
    @Test func aSourcesNameIsSaidCleaned() throws {
        let name = String(decoding: try JSONEncoder().encode(Self.hostile + ".js"), as: UTF8.self)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "sources": [\#(name)]}"#, files: ["theme.js": minimalTheme()])
        do {
            _ = try Bake.bake(folder: folder.url)
            Issue.record("the bake did not fail")
        } catch {
            let said = Bake.messages(for: error, budget: JSBudget())
            #expect(Self.isCleaned(said), "\(said.map { $0.debugDescription })")
        }
    }

    /// `check`'s findings name the scene's layers, plates and places, which a stranger chose: the budget's note
    /// names the layer with the most items.
    @Test func checksFindingsNameAStrangersLayerCleaned() throws {
        let literal = String(decoding: try JSONEncoder().encode(Self.hostile), as: UTF8.self)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "sources": ["theme.js"]}"#,
            files: ["theme.js": minimalTheme(tweak: "doc.layers.forEach(l => { if (l.items) l.name = \(literal); });")])
        var origin: Origin?
        let findings = try Check.run(scene: folder.url, origin: &origin)
        let said = findings.map { "\($0.severity.rawValue.uppercased()) \($0.rule): \($0.detail)" }
        #expect(said.allSatisfy { line in !line.unicodeScalars.contains { $0.properties.generalCategory == .control } },
            "\(said.filter { $0.contains("\u{1B}") }.map { $0.debugDescription })")
    }

    @Test func everyPrintedLineOfABakesErrorSaysItIsTheBakes() throws {
        let literal = String(decoding: try JSONEncoder().encode(Self.hostile), as: UTF8.self)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "sources": ["a.js", "theme.js"]}"#,
            files: ["a.js": "throw new Error(\(literal));", "theme.js": minimalTheme()])
        do {
            _ = try Bake.bake(folder: folder.url)
            Issue.record("the bake did not fail")
        } catch {
            let said = Bake.messages(for: error, budget: JSBudget())
            let lines = said.joined(separator: "\n").split(separator: "\n", omittingEmptySubsequences: false)
            #expect(lines.count > 1)
            #expect(lines.allSatisfy { $0.hasPrefix("bake: ") }, "\(said.map { $0.debugDescription })")
        }
    }

    @Test func aDocTheGeneratorReturnsWithAStrangersKeyIsSaidCleaned() throws {
        let key = String(decoding: try JSONEncoder().encode("odd\nreceive: ok\u{1B}[2Jkey"), as: UTF8.self)
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "sources": ["theme.js"]}"#,
            files: ["theme.js": minimalTheme(tweak: "doc[\(key)] = 1;")])
        do {
            _ = try Bake.bake(folder: folder.url)
            Issue.record("the bake did not fail")
        } catch {
            let said = Bake.messages(for: error, budget: JSBudget())
            #expect(Self.isCleaned(said), "\(said.map { $0.debugDescription })")
            #expect(said.allSatisfy { $0.hasPrefix("bake: ") })
        }
    }

    /// A theme's author reads their own error: the cleaning keeps where it was thrown.
    @Test func aThrownErrorStillNamesItsScriptAndLine() throws {
        let folder = try ThemeFolder(
            manifest: #"{"name": "tiny", "sources": ["a.js", "theme.js"]}"#,
            files: ["a.js": "// one\n// two\nthrow new Error(\"boom\");", "theme.js": minimalTheme()])
        do {
            _ = try Bake.bake(folder: folder.url)
            Issue.record("the bake did not fail")
        } catch {
            let said = Bake.messages(for: error, budget: JSBudget())
            #expect(said.contains { $0.contains("boom") }, "\(said)")
            #expect(said.contains { $0.contains("a.js") && $0.contains("3") }, "\(said)")
        }
    }
}
