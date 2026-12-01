import Testing
@testable import CozyCore

@Suite struct TabRowLayoutTests {
    /// The room the tabs have in a window of this width: what is left after
    /// the window's buttons, the `+` button and the empty part that moves the
    /// window.
    func room(_ width: Double, leading: Double = 84) -> Double {
        width - leading - TabRowLayout.spacing - TabRowLayout.plusSize - TabRowLayout.minEmptyWidth
            - TabRowLayout.trailingInset
    }

    @Test func fewTabsTakeTheirWidestWidth() {
        let l = TabRowLayout(width: 1200, leading: 84, count: 2)
        #expect(l.tabWidth == TabRowLayout.maxTabWidth)
        #expect(l.rowWidth == 2 * TabRowLayout.maxTabWidth + TabRowLayout.spacing)
        #expect(l.visibleWidth == l.rowWidth)
        #expect(!l.scrolls)
    }

    @Test func tabsShareTheRoomBeforeTheEmptyPartShrinks() {
        let l = TabRowLayout(width: 960, leading: 84, count: 4)
        let share = (room(960) - 3 * TabRowLayout.spacing) / 4
        #expect(l.tabWidth == share)
        #expect(l.visibleWidth == room(960))
        // the empty part keeps its smallest width to the right of the + button
        #expect(960 - (84 + l.visibleWidth + TabRowLayout.spacing + TabRowLayout.plusSize) - TabRowLayout.trailingInset
                == TabRowLayout.minEmptyWidth)
        #expect(!l.scrolls)
    }

    @Test func tooManyTabsScrollAtTheirNarrowestWidth() {
        let l = TabRowLayout(width: 960, leading: 84, count: 12)
        #expect(l.tabWidth == TabRowLayout.minTabWidth)
        #expect(l.visibleWidth == room(960))
        #expect(l.rowWidth > l.visibleWidth && l.scrolls)
    }

    @Test func fullScreenStartsAtTheLeftEdge() {
        let windowed = TabRowLayout(width: 960, leading: 84, count: 4)
        let full = TabRowLayout(width: 960, leading: TabRowLayout.trailingInset, count: 4)
        #expect(full.tabWidth > windowed.tabWidth)
    }

    @Test func theNarrowestWindowStillHasRoomForOneTab() {
        let l = TabRowLayout(width: 360, leading: 84, count: 1)
        #expect(l.tabWidth == TabRowLayout.minTabWidth)
        #expect(l.visibleWidth >= 0)
    }

    @Test func noTabsNoRow() {
        let l = TabRowLayout(width: 960, leading: 84, count: 0)
        #expect(l.rowWidth == 0 && l.visibleWidth == 0 && !l.scrolls)
    }

    @Test func slotsStepByTheTabWidthAndTheSpacing() {
        let l = TabRowLayout(width: 960, leading: 84, count: 3)
        #expect(l.slotX(0) == 0)
        #expect(l.slotX(2) == 2 * (l.tabWidth + TabRowLayout.spacing))
        // the place whose middle is under a dragged tab's middle
        #expect(l.index(forLeft: l.slotX(1) + l.tabWidth * 0.4) == 1)
        #expect(l.index(forLeft: l.slotX(1) + l.tabWidth * 0.6) == 2)
        #expect(l.index(forLeft: -50) == 0 && l.index(forLeft: 5000) == 2)
    }

    @Test func theMarkFoldsBeforeTheTabsNarrow() {
        let folded = TabRowLayout(width: 960, leading: 84, count: 4, markFull: 180, markCompact: 24)
        #expect(folded.markForm == .compact)
        // The tabs share the room that is left once the compact mark has its 24 and one spacing.
        #expect(folded.tabWidth == (room(960) - 24 - TabRowLayout.spacing - 3 * TabRowLayout.spacing) / 4)
        let wide = TabRowLayout(width: 1600, leading: 84, count: 2, markFull: 180, markCompact: 24)
        #expect(wide.markForm == .full)
        #expect(wide.tabWidth == TabRowLayout.maxTabWidth)
    }
    @Test func aLongVersionFoldsTheMark() {
        #expect(TabRowLayout(width: 960, leading: 84, count: 2, markFull: 400, markCompact: 24).markForm == .compact)
    }
    @Test func aWindowTooSmallForAnyMarkShowsNone() {
        #expect(TabRowLayout(width: 380, leading: 84, count: 1, markFull: 180, markCompact: 24).markForm == .none)
        #expect(TabRowLayout(width: 420, leading: 84, count: 1, markFull: 180, markCompact: 24).markForm == .compact)
    }
    @Test func aRowWithoutTabsStillKeepsThePartThatMovesTheWindow() {
        let l = TabRowLayout(width: 400, leading: 84, count: 0, markFull: 180, markCompact: 24)
        #expect(l.markForm == .compact)
        #expect(400 - 84 - TabRowLayout.spacing - TabRowLayout.plusSize - TabRowLayout.trailingInset
            - l.markWidth - TabRowLayout.spacing >= TabRowLayout.minEmptyWidth)
    }
    @Test func thePartThatMovesTheWindowKeepsItsWidthWithAMark() {
        for width in stride(from: 400.0, through: 2000, by: 37) {
            for (leading, count) in [(84.0, 1), (84.0, 4), (84.0, 12), (8.0, 4)] {
                let l = TabRowLayout(width: width, leading: leading, count: count, markFull: 180, markCompact: 24)
                let mark = l.markWidth > 0 ? l.markWidth + TabRowLayout.spacing : 0
                let empty = width - leading - l.visibleWidth - TabRowLayout.spacing - TabRowLayout.plusSize
                    - TabRowLayout.trailingInset - mark
                #expect(empty >= TabRowLayout.minEmptyWidth, "width \(width), \(count) tabs")
            }
        }
    }
}
