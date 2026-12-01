import CoreGraphics
import Foundation
import Testing
@testable import CozyCore

@Suite struct TextWidthTests {
    // 13 pt text: cells 8 pt wide, 18 pt of padding on each side
    let cell: CGFloat = 8
    let padding: CGFloat = 36

    func columns(_ width: CGFloat) -> Int { Int((width - padding) / cell) }

    @Test func aWideWindowGetsAHundredAndTwentyColumns() {
        // A MacBook's full window, 1512 pt
        let width = TextWidth().width(available: 1512, cell: cell, padding: padding)
        #expect(width == 996)
        #expect(columns(width) == 120)
    }

    @Test func aWindowOf960GetsSolarClawdsGap() {
        let width = TextWidth().width(available: 960, cell: cell, padding: padding)
        #expect(width == 720)
        #expect(columns(width) == 85)
    }

    @Test func aSmallWindowGivesUpItsGapBeforeEightyColumns() {
        let width = TextWidth().width(available: 760, cell: cell, padding: padding)
        #expect(columns(width) == 80)
        #expect(TextWidth().width(available: 600, cell: cell, padding: padding) == 600)
    }

    @Test func zeroTurnsEachLimitOff() {
        #expect(TextWidth(maxColumns: 0, sceneGap: 0).width(available: 1512, cell: cell, padding: padding) == 1512)
        #expect(TextWidth(maxColumns: 0).width(available: 1512, cell: cell, padding: padding) == 1272)
        #expect(TextWidth(sceneGap: 0).width(available: 960, cell: cell, padding: padding) == 960)
    }

    @Test func largerTextKeepsTheSameColumns() {
        // after ⌘+, cells 10 pt wide
        let width = TextWidth().width(available: 1512, cell: 10, padding: padding)
        #expect(Int((width - padding) / 10) == 120)
    }

    @Test func aLeftoverPartOfACellStillGivesTheWholeColumns() {
        // the terminal measured 36 pt of padding and 5 pt left over
        let width = TextWidth().width(available: 1512, cell: cell, padding: padding + 5)
        #expect(Int((width - padding) / cell) == 120)
    }

    @Test func withoutACellTheTextTakesTheWindow() {
        #expect(TextWidth().width(available: 1512, cell: 0, padding: 0) == 1512)
    }

    @Test func theDefaultsGiveTheSettings() throws {
        let defaults = try #require(UserDefaults(suiteName: "TextWidthTests-\(UUID().uuidString)"))
        #expect(TextWidth.current(defaults) == TextWidth())
        defaults.set(0, forKey: TextWidth.columnsKey)
        defaults.set(300, forKey: TextWidth.gapKey)
        #expect(TextWidth.current(defaults) == TextWidth(maxColumns: 0, sceneGap: 300))
        defaults.set(-5, forKey: TextWidth.columnsKey)
        #expect(TextWidth.current(defaults).maxColumns == 0)
    }
}
