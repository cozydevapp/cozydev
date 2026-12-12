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

    // MARK: A strip that follows the scene's height

    @Test func theStripFollowsTheScenesHeightInSteps() {
        for height in stride(from: CGFloat(600), through: 3000, by: 7) {
            let factor = TextWidth.gapFactor(sceneHeight: height)
            let sixths = factor * 6
            #expect(sixths == sixths.rounded(), "\(height)")
            #expect(factor <= max(height / 600, 1), "\(height)")
            #expect(factor + 1.0 / 6 > height / 600 || factor + 1.0 / 6 > 4, "\(height)")
            // wide enough that neither 80 nor 120 columns bind (no column limit, window far wider than the gap)
            let rule = TextWidth(maxColumns: 0, sceneGap: 240)
            let width = rule.width(available: 6000, cell: 8, padding: 36, sceneHeight: height)
            #expect(6000 - width == (240 * factor).rounded(.up), "\(height)")
        }
    }

    @Test func aWindowSixHundredHighHasTodaysTextAtEveryWidth() {
        for cell in [CGFloat(7), 8, 8.25, 10] {
            for available in stride(from: CGFloat(300), through: 3000, by: 13) {
                #expect(
                    TextWidth().width(available: available, cell: cell, padding: 20, sceneHeight: 600)
                        == TextWidth().width(available: available, cell: cell, padding: 20), "\(available) \(cell)")
            }
        }
    }

    @Test func aLowWindowNeverNarrowsTheStrip() {
        for height in stride(from: CGFloat(1), through: 599, by: 1) {
            #expect(TextWidth.gapFactor(sceneHeight: height) == 1)
            #expect(
                TextWidth().width(available: 960, cell: cell, padding: padding, sceneHeight: height)
                    == TextWidth().width(available: 960, cell: cell, padding: padding), "\(height)")
        }
    }

    @Test func theTextIsNeverUnderEightyColumnsNorOverItsMost() {
        var heights = Array(stride(from: CGFloat(1), through: 3000, by: 37))
        heights += [.infinity, .nan]
        for height in heights {
            for available in stride(from: CGFloat(300), through: 3000, by: 41) {
                for cell in [CGFloat(7), 8, 9, 10] {
                    let width = TextWidth().width(available: available, cell: cell, padding: 20, sceneHeight: height)
                    let most = 20 + 120 * cell
                    let least = min(20 + CGFloat(TextWidth.minColumns) * cell, available)
                    #expect(width <= max(most, 0) && width >= least.rounded(.down) - 1, "\(height) \(available) \(cell)")
                }
            }
        }
    }

    @Test func aGapOfZeroIsOffAtEveryHeight() {
        for height in [CGFloat(300), 600, 900, 2400, .infinity] {
            #expect(TextWidth(sceneGap: 0).width(available: 960, cell: cell, padding: padding, sceneHeight: height) == 960)
        }
    }

    @Test func aHighWindowGivesTheSceneRoomInProportion() {
        let rule = TextWidth()
        // the app's text with the default font: 8 pt a column and 40 pt beside them
        let low = rule.width(available: 1200, cell: 8, padding: 40, sceneHeight: 600)
        let high = rule.width(available: 1200, cell: 8, padding: 40, sceneHeight: 900)
        #expect(1200 - low == 240 && 1200 - high == 360)
        #expect(rule.width(available: 960, cell: 8, padding: 40, sceneHeight: 900) == 680)
    }
}
