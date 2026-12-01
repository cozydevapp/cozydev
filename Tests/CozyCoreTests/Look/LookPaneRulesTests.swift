import Testing
@testable import CozyCore

/// What the Look pane decides: the line a well's gate says, which wells the person's file locks, when the preview's
/// text must be printed again and whose colours the theme's line names.
struct LookPaneRulesTests {
    @Test func aColourThatWasMovedIsSaidWithItsRatioAndOneThatWasNotIsSilent() throws {
        let moved = LookGate.take(RGB(hex: "#4a4f6e")!, for: .dim, among: .cozydev, ink: LookPalette.ink)
        let said = try #require(LookPaneRules.note(moved, title: "Dim text"))
        #expect(said.hasPrefix("Dim text: ") && said.hasSuffix(":1 is too faint to read. Using the nearest that reaches 4.9:1."))
        // Text a shade darker reads 15:1 on the ink and is refused at 4.87, by its code on the added row's word: the
        // note must not say 4.9.
        let near = LookGate.take(RGB(hex: "#efece5")!, for: .text, among: .cozydev, ink: LookPalette.ink)
        #expect(near.moved && near.askedRatio > 4.85 && near.askedRatio < LookGate.bar)
        #expect(try #require(LookPaneRules.note(near, title: "Text")).hasPrefix("Text: 4.8:1 "))
        let fine = LookGate.take(RGB(hex: "#ff8800")!, for: .accent, among: .cozydev, ink: LookPalette.ink)
        #expect(LookPaneRules.note(fine, title: "Accent") == nil)
    }

    @Test func aWellIsLockedByTheColourItIsNamedFor() {
        let file = FileColors(foreground: RGB(hex: "#eeeeee")!, palette: [12: RGB(hex: "#111111")!, 4: RGB(hex: "#222222")!, 22: RGB(hex: "#003300")!])
        #expect(LookPaneRules.lock(.text, file: file) && LookPaneRules.lock(.blue, file: file) && LookPaneRules.lock(.added, file: file))
        #expect(!LookPaneRules.lock(.done, file: file) && !LookPaneRules.lock(.removed, file: file))
        // Claude Code's theme carries these two, which no config file reaches.
        #expect(!LookPaneRules.lock(.dim, file: FileColors(palette: [8: RGB(hex: "#333333")!])) && !LookPaneRules.lock(.accent, file: file))
        // A deeper colour of the file's alone does not lock the bright one's well.
        #expect(!LookPaneRules.lock(.done, file: FileColors(palette: [2: RGB(hex: "#444444")!])))
    }

    @Test func onlyAnExactColourAsksForTheTextToBePrintedAgain() {
        var next = LookColors.cozydev
        next[.blue] = RGB(hex: "#123456")!
        next[.added] = RGB(hex: "#0e462a")!
        #expect(!LookPaneRules.needsNewBytes(from: .cozydev, to: next))
        next[.dim] = RGB(hex: "#c0c0d0")!
        #expect(LookPaneRules.needsNewBytes(from: .cozydev, to: next))
    }

    @Test func theThemesLineSaysWhoseColoursTheSampleShows() {
        #expect(LookPaneRules.themeLine(title: "Lighthouse", claudeUsesCozydevs: true) == "Lighthouse")
        #expect(LookPaneRules.themeLine(title: "Lighthouse", claudeUsesCozydevs: false) == "Lighthouse, with cozydev's colors")
    }
}
