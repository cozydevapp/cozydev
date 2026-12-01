import Foundation
import Testing
@testable import ThemeKit

/// A command's own usage, and a refusal as JSON.
@Suite struct UsageTests {
    @Test func aCommandsUsageIsItsOwnLinesAlone() {
        let clip = Usage.of("clip")
        #expect(clip.contains("cozydev-theme clip ") && clip.contains("--around"))
        #expect(!clip.contains("cozydev-theme measure ") && !clip.contains("cozydev-theme bake "))
    }

    @Test func everyCommandTheWholeUsageNamesHasLinesOfItsOwn() {
        let named = Set(Usage.commands.map(\.name))
        var words = Set<String>()
        for line in Usage.all.split(separator: "\n") {
            guard let at = line.range(of: "cozydev-theme "), line.prefix(upTo: at.lowerBound).allSatisfy({ $0 == " " || $0 == ":" || "usage".contains($0) }) else { continue }
            if let word = line[at.upperBound...].split(separator: " ").first { words.insert(String(word)) }
        }
        #expect(!words.isEmpty && words.isSubset(of: named), "\(words.subtracting(named))")
        for name in named { #expect(Usage.of(name).count < Usage.all.count, "\(name)") }
    }

    @Test func aTwoWordCommandIsUnderItsFirstWord() {
        for first in ["app", "cost", "moment", "value"] { #expect(Usage.commands.contains { $0.name == first }, "\(first)") }
        #expect(Usage.of("cost").contains("cost --sitting"))
    }

    @Test func aRefusalIsOneJSONObjectWithTheErrorAndTheExit() throws {
        let object = try #require(try JSONSerialization.jsonObject(with: Data(Usage.refusal("a \"quoted\" word", exit: 2).utf8)) as? [String: Any])
        #expect(object["error"] as? String == "a \"quoted\" word" && object["exit"] as? Int == 2)
    }

    @Test func anUnknownFlagIsNamedWithItsCommandsUsage() throws {
        let run = try runTool(["what", "x.scene.json", "--nope"])
        #expect(run.status == 2 && run.stderr.contains("--nope") && run.stderr.contains("cozydev-theme what "))
        #expect(!run.stderr.contains("cozydev-theme bake "))
    }

    /// A misspelt command was told an argument was missing, which sends one to mend the arguments.
    @Test func anUnknownCommandIsNamedAsOne() throws {
        let run = try runTool(["mesure", "Themes/x", "--moment", "a"])
        #expect(run.status == 2 && run.stderr.contains("no command called") && run.stderr.contains("mesure"))
        #expect(!run.stderr.contains("missing or misplaced"))
    }

    @Test func helpOfACommandPrintsItsLinesAndHelpAlonePrintsAll() throws {
        let one = try runTool(["help", "clip"])
        #expect(one.status == 0 && one.stdout.contains("cozydev-theme clip ") && !one.stdout.contains("cozydev-theme bake "))
        let all = try runTool(["help"])
        #expect(all.status == 0 && all.stdout.contains("cozydev-theme clip ") && all.stdout.contains("cozydev-theme bake "))
    }

    /// Review Focus 5: nothing but the one object is on stdout, so a pipe into a JSON reader never meets other input.
    @Test func aRefusalWithJSONIsOneObjectOnStdout() throws {
        let run = try runTool(["clip", "nowhere", "--moment", "m", "--json", "--out", NSTemporaryDirectory()])
        let object = try #require(try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        #expect(object["error"] is String && (object["exit"] as? Int).map(Int32.init) == run.status && run.status != 0)
    }

    /// export is a command of its own: a misuse names export's lines alone, and with --json its refusal is JSON.
    @Test func exportMisusedSaysItsOwnLinesAndJSON() throws {
        let run = try runTool(["export", "x", "--nope", "--json"])
        #expect(run.status == 2 && run.stderr.contains("cozydev-theme export ") && !run.stderr.contains("cozydev-theme bake "), "\(run.stderr)")
        let object = try #require(try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        #expect((object["error"] as? String)?.contains("--nope") == true && object["exit"] as? Int == 2)
    }

    /// share is a command of its own: a misuse names share's lines alone, and with --json its refusal is JSON.
    @Test func shareMisusedSaysItsOwnLinesAndJSON() throws {
        let run = try runTool(["share", "x", "--nope", "--json"])
        #expect(run.status == 2 && run.stderr.contains("cozydev-theme share ") && !run.stderr.contains("cozydev-theme export "), "\(run.stderr)")
        let object = try #require(try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        #expect((object["error"] as? String)?.contains("--nope") == true && object["exit"] as? Int == 2)
    }

    @Test func aMisuseWithJSONIsJSONToo() throws {
        let run = try runTool(["clip", "x.scene.json", "--nope", "--json"])
        let object = try #require(try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        #expect(run.status == 2 && (object["error"] as? String)?.contains("--nope") == true && object["exit"] as? Int == 2)
    }
}
