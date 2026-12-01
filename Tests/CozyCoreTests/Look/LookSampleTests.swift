import Foundation
import Testing
@testable import CozyCore

/// The codes taken out of a byte string, as a terminal would show it.
private func visible(_ bytes: String) -> String {
    bytes.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
}

@Suite struct LookSampleTests {
    static let ink = LookPalette.ink
    static func channels(_ lines: [[LookSample.Part]]) -> [LookSample.Channel] { lines.flatMap { $0.flatMap { [$0.ink] + ($0.ground.map { [$0] } ?? []) } } }

    @Test func everyWellHasSomethingDrawnInItsOwnChannel() {
        let got = Self.channels(LookSample.lines(.cozydev, ink: Self.ink))
        for index in [15, 12, 10, 11, 9, 14, 13, 7] { #expect(got.contains(.palette(index)), "palette \(index)") }
        let r = LookPalette.rows
        for number in [r.added, r.addedWord, r.removed, r.removedWord] { #expect(got.contains(.number(number)), "\(number)") }
        #expect(got.contains(.exact(LookColors.cozydev[.accent])) && got.contains(.exact(LookColors.cozydev[.dim])))
        #expect(got.contains(.plain))
        // Never a colour Claude Code would take from the palette written as an exact one, or the pane would show
        // something a tab does not.
        for role in [LookRole.blue, .done, .warning, .error, .plan, .accept, .text, .added, .removed] {
            #expect(!got.contains(.exact(LookColors.cozydev[role])), "\(role)")
        }
    }

    @Test func theBytesCarryEachChannelsOwnCode() {
        let bytes = LookSample.bytes(columns: 80, rows: 19, colors: .cozydev, ink: Self.ink)
        let accent = LookColors.cozydev[.accent]
        #expect(bytes.contains("\u{1B}[38;2;\(accent.r);\(accent.g);\(accent.b)m"))     // an exact colour
        #expect(bytes.contains("48;5;22") && bytes.contains("48;5;88"))                    // a number, as it stands
        #expect(bytes.contains("\u{1B}[94m") && !bytes.contains("38;5;12"))                // a palette colour by its own code
        #expect(!bytes.hasSuffix("\n"))
    }

    @Test func aRemovedRowsCodeIsFaintAsClaudeCodeWritesIt() {
        let removed = LookSample.lines(.cozydev, ink: Self.ink)[8]      // line 9
        #expect(removed.contains { $0.faint && $0.ink == .palette(7) && $0.ground == .number(LookPalette.rows.removed) })
        #expect(removed.contains { $0.faint && $0.ground == .number(LookPalette.rows.removedWord) })
        #expect(!LookSample.lines(.cozydev, ink: Self.ink)[9].contains { $0.faint })                                   // an added row's is not
    }

    @Test func aLineOfOnesOwnIsDrawnOnItsGroundFromTheFirstCell() {
        let own = LookSample.lines(.cozydev, ink: Self.ink)[0]
        #expect(own.allSatisfy { $0.ground != nil })
    }

    @Test func noLineIsWiderThanTheGridOrWraps() {
        // The sample holds only one-cell glyphs, so a Character count is a cell count.
        // Review Focus 5.
        for columns in [26, 40, 72, 120] {
            let text = visible(LookSample.bytes(columns: columns, rows: 19, colors: .cozydev, ink: Self.ink))   // the codes taken out
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) { #expect(line.count <= columns, "\(columns): \(line)") }
            #expect(text.split(separator: "\n", omittingEmptySubsequences: false).count <= 19)
        }
    }

    @Test func onAShortGridEveryWellStillHasALineDownToSixRows() {
        // Review Focus 5.
        let all = LookSample.lines(.cozydev, ink: Self.ink)
        for rows in 6...19 {
            let kept = LookSample.kept(rows: rows)
            #expect(kept.count == rows && kept == kept.sorted())
            let got = Self.channels(kept.map { all[$0 - 1] })
            for index in [15, 12, 10, 11, 9, 14, 13] { #expect(got.contains(.palette(index)), "\(rows) rows: palette \(index)") }
            #expect(got.contains(.number(LookPalette.rows.added)) && got.contains(.number(LookPalette.rows.removed)), "\(rows) rows")
            #expect(got.contains(.exact(LookColors.cozydev[.accent])) && got.contains(.exact(LookColors.cozydev[.dim])), "\(rows) rows")
            let bytes = LookSample.bytes(columns: 80, rows: rows, colors: .cozydev, ink: Self.ink)
            #expect(visible(bytes).split(separator: "\n", omittingEmptySubsequences: false).count == rows)
        }
        #expect(LookSample.kept(rows: 3) == [1, 3, 4])
    }

    @Test func aNewAccentChangesTheBytesAndANewBlueDoesNot() {
        var colors = LookColors.cozydev
        let before = LookSample.bytes(columns: 80, rows: 19, colors: colors, ink: Self.ink)
        colors[.blue] = RGB(hex: "#123456")!
        #expect(LookSample.bytes(columns: 80, rows: 19, colors: colors, ink: Self.ink) == before)   // the palette carries it
        colors[.accent] = RGB(hex: "#ff8800")!
        #expect(LookSample.bytes(columns: 80, rows: 19, colors: colors, ink: Self.ink) != before)   // an exact colour is in the bytes
    }
}
