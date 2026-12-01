import Testing
@testable import CozyCore

@Suite struct LookRolesTests {
    static let ink = LookPalette.ink

    @Test func cozydevsOwnColoursReachTheBarAndSoDoesAllThatIsMadeFromThem() {
        #expect(LookGate.holds(.cozydev, ink: Self.ink))
        let p = LookPalette(.cozydev)
        for index in 1...15 { #expect(ColorContrast.ratio(p.colors[index]!, Self.ink) >= LookGate.bar, "colour \(index)") }
        #expect(ColorContrast.ratio(p.foreground, Self.ink) >= LookGate.bar)
        let r = LookPalette.rows
        for row in [r.added, r.addedWord, r.addedDimmed, r.removed, r.removedWord, r.removedDimmed] {
            #expect(ColorContrast.ratio(p.colors[7]!, p.colors[row]!) >= LookGate.bar, "code on \(row)")
        }
        for behind in LookPalette.behindRows(ink: Self.ink) where behind.token != "selectionBg" {
            #expect(ColorContrast.ratio(p.foreground, behind.color) >= LookGate.bar, "\(behind.token)")
        }
    }

    @Test func aTextColourUnderTheBarIsNotTakenAndTheOneOfferedReachesIt() {
        let v = LookGate.take(RGB(hex: "#4a4f6e")!, for: .dim, among: .cozydev, ink: Self.ink)
        #expect(v.moved && v.askedRatio < LookGate.bar && ColorContrast.ratio(v.taken, Self.ink) >= LookGate.bar)
        let fine = LookGate.take(RGB(hex: "#ff8800")!, for: .accent, among: .cozydev, ink: Self.ink)
        #expect(!fine.moved && fine.taken == RGB(hex: "#ff8800")!)
    }

    @Test func aRowThatDoesNotCarryItsCodeIsNotTakenAndItsWordCounts() {
        let code = LookPalette(.cozydev).colors[7]!
        // Bright enough that the code on it fails outright.
        let bright = LookGate.take(RGB(hex: "#3fae72")!, for: .added, among: .cozydev, ink: Self.ink)
        #expect(bright.moved && ColorContrast.ratio(code, bright.taken) >= LookGate.bar)
        #expect(ColorContrast.ratio(code, LookPalette.word(bright.taken)) >= LookGate.bar)
        // A row the code reads on, whose word it does not read on, is refused too.
        let edge = RGB(hex: "#1d5236")!.lightness(shiftedBy: 0.03)
        #expect(ColorContrast.ratio(code, edge) >= LookGate.bar && ColorContrast.ratio(code, LookPalette.word(edge)) < LookGate.bar)
        #expect(LookGate.take(edge, for: .added, among: .cozydev, ink: Self.ink).moved)
    }

    @Test func aTextThatReadsOnTheInkButNotOnARowIsMovedUntilTheRowsCarryItsCodeAndTheRowsStand() {
        var colors = LookColors.cozydev
        let v = LookGate.take(RGB(hex: "#8f8fa8")!, for: .text, among: colors, ink: Self.ink)   // reads on the ink, not on a row
        #expect(ColorContrast.ratio(RGB(hex: "#8f8fa8")!, Self.ink) >= LookGate.bar && v.moved)
        colors[.text] = v.taken
        #expect(LookGate.holds(colors, ink: Self.ink))
        #expect(colors[.added] == LookColors.cozydev[.added] && colors[.removed] == LookColors.cozydev[.removed])
    }

    @Test func theGateMeasuresAgainstTheInkInUse() {
        let paper = RGB(hex: "#f4f1ea")!
        let v = LookGate.take(RGB(hex: "#b0c6ff")!, for: .blue, among: .cozydev, ink: paper)
        #expect(v.moved && ColorContrast.ratio(v.taken, paper) >= LookGate.bar)
    }

    @Test func aSetThatCameFromStorageIsHeldBeforeItIsUsed() {
        // A faint dim and a bright row, as a `defaults write` could leave them.
        let stored = LookColors([.dim: RGB(hex: "#4a4f6e")!, .added: RGB(hex: "#3fae72")!, .accent: RGB(hex: "#ff8800")!])
        let held = LookGate.held(stored, ink: Self.ink)
        #expect(LookGate.holds(held, ink: Self.ink) && !LookGate.holds(stored, ink: Self.ink))
        #expect(held[.accent] == stored[.accent] && held[.blue] == LookColors.cozydev[.blue])   // what reads is left alone
        #expect(held[.text] == stored[.text])   // a bad row is held itself; it does not move the text
        #expect(LookGate.held(.cozydev, ink: Self.ink) == .cozydev)
    }

    @Test func aWellThatWasNotChosenIsCozydevs() {
        #expect(LookColors([.accent: RGB(hex: "#ff8800")!])[.blue] == LookColors.cozydev[.blue])
    }
}
