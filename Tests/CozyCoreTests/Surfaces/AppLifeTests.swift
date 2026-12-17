import Testing
@testable import CozyCore

private func chosen(_ place: SurfaceChoice.Place) -> SurfaceChoice { var c = SurfaceChoice(); c.place = place; return c }

/// How cozydev starts, when its Dock icon shows and when closing the last terminal window quits it, beside the
/// scene's places outside the terminal.
@Suite struct AppLifeTests {
    @Test func cozydevThatEndedWithAPanelAndNoTerminalWindowStartsSo() {
        #expect(AppLife.start(offered: true, choice: chosen(.panel), savedWindows: 0, glyphs: true)
            == .init(statusItem: true, opensTerminal: false))
    }

    @Test func aStartWithTerminalWindowsToBringBackOpensThemBesideThePlace() {
        #expect(AppLife.start(offered: true, choice: chosen(.background), savedWindows: 2, glyphs: true).opensTerminal)
    }

    @Test func withNoPlaceChosenAStartOpensATerminalWindowAsBefore() {
        #expect(AppLife.start(offered: true, choice: chosen(.off), savedWindows: 0, glyphs: true)
            == .init(statusItem: true, opensTerminal: true))
    }

    @Test func withoutThePreviewAndTheSwitchThereIsNoIconAndATerminalWindowOpens() {
        // A place left in the file by a run that had the preview changes nothing.
        #expect(AppLife.start(offered: false, choice: chosen(.panel), savedWindows: 0, glyphs: true)
            == .init(statusItem: false, opensTerminal: true))
    }

    @Test func underAThemeOfTheMansAStartOpensATerminalWindowThoughAPlaceIsKept() {
        #expect(AppLife.start(offered: true, choice: chosen(.panel), savedWindows: 0, glyphs: false).opensTerminal)
    }

    @Test func theDockIconGoesWhenOnlyTheMenuBarAPanelOrABackgroundIsLeft() {
        #expect(!AppLife.dockIcon(ordinaryWindows: 0, switchIsClean: true))
        #expect(AppLife.dockIcon(ordinaryWindows: 1, switchIsClean: true))
        // Where the switch back loses the menu bar, cozydev keeps its icon always.
        #expect(AppLife.dockIcon(ordinaryWindows: 0, switchIsClean: false))
    }

    @Test func closingTheLastTerminalWindowQuitsOnlyWhenNoPlaceIsChosen() {
        #expect(AppLife.quitsAfterLastWindow(setting: true, placeChosen: false))
        #expect(!AppLife.quitsAfterLastWindow(setting: true, placeChosen: true))
        #expect(!AppLife.quitsAfterLastWindow(setting: false, placeChosen: false))
    }
}
