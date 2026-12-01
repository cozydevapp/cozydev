import Foundation
import Testing
@testable import CozyCore

/// Claude Code's theme made from cozydev's colours: which of its tokens it sets, and how.
@Suite struct ClaudeThemeTests {
    @Test func everyRoleGoesThroughItsOwnChannel() throws {
        let all = ClaudeTheme.overrides(.cozydev, ink: LookPalette.ink)
        let by = Dictionary(uniqueKeysWithValues: all.map { ($0.token, $0.value) })
        // Never exact: inline code, links and keywords take the palette's colour past the theme.
        for token in ["permission", "suggestion", "success", "warning", "error", "text", "planMode", "autoAccept", "bashBorder"] {
            #expect(by[token] == nil, "\(token)")
        }
        // Each diff role names its own row's number: a swap would paint added rows red.
        let r = LookPalette.rows
        for (token, number) in [("diffAdded", r.added), ("diffAddedWord", r.addedWord), ("diffAddedDimmed", r.addedDimmed),
                                ("diffRemoved", r.removed), ("diffRemovedWord", r.removedWord), ("diffRemovedDimmed", r.removedDimmed)] {
            #expect(by[token] == "ansi256(\(number))", "\(token)")
        }
        #expect(by["claude"] == LookColors.cozydev[.accent].hex && by["inactive"] == LookColors.cozydev[.dim].hex)
    }

    @Test func theFilesSixNumbersAreTheSixThePaletteGivesAColour() {
        let numbers = Set(ClaudeTheme.overrides(.cozydev, ink: LookPalette.ink).compactMap { pair -> Int? in
            guard pair.value.hasPrefix("ansi256("), pair.value.hasSuffix(")") else { return nil }
            return Int(pair.value.dropFirst(8).dropLast())
        })
        #expect(numbers == Set(LookPalette(.cozydev).colors.keys.filter { $0 > 15 }) && numbers.count == 6)
    }

    @Test func theFileIsOneClaudeCodeReads() throws {
        let object = try JSONSerialization.jsonObject(with: Data(ClaudeTheme.json(.cozydev, ink: LookPalette.ink).utf8)) as? [String: Any]
        #expect(object?["name"] as? String == "cozydev" && object?["base"] as? String == "dark-ansi")
        #expect((object?["overrides"] as? [String: String])?.count == ClaudeTheme.overrides(.cozydev, ink: LookPalette.ink).count)
    }
}
