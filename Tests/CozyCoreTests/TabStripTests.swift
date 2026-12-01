import Foundation
import Testing
@testable import CozyCore

@Suite struct TabStripTests {
    func tab(_ title: String) -> Tab { Tab(id: UUID(), title: title) }

    /// A strip of tabs titled by `titles`, with the tab at `selected` selected.
    func strip(_ titles: [String], selected: Int? = nil) -> (TabStrip, [Tab]) {
        let tabs = titles.map(tab)
        return (TabStrip(tabs: tabs, selectedID: selected.map { tabs[$0].id }), tabs)
    }

    func titles(_ s: TabStrip) -> [String] { s.tabs.map(\.title) }

    @Test func addGoesAfterSelected() {
        var (s, _) = strip(["A", "B"], selected: 0)
        let c = tab("C")
        s.add(c)
        #expect(titles(s) == ["A", "C", "B"])
        #expect(s.selectedID == c.id)
    }

    @Test func addToEmptyOrUnselectedGoesLast() {
        var (s, _) = strip(["A", "B"])
        let c = tab("C")
        s.add(c)
        #expect(titles(s) == ["A", "B", "C"])
        #expect(s.selectedID == c.id)
    }

    @Test func closeSelectedPicksRightThenLeft() {
        var (s, t) = strip(["A", "B", "C"], selected: 1)
        #expect(s.close(t[1].id) == t[2].id)
        #expect(s.selectedID == t[2].id)

        var (s2, t2) = strip(["A", "B"], selected: 1)
        #expect(s2.close(t2[1].id) == t2[0].id)
        #expect(s2.selectedID == t2[0].id)
    }

    @Test func closeUnselectedKeepsSelection() {
        var (s, t) = strip(["A", "B", "C"], selected: 1)
        #expect(s.close(t[0].id) == t[1].id)
        #expect(titles(s) == ["B", "C"])
    }

    @Test func closeLastGivesNil() {
        var (s, t) = strip(["A"], selected: 0)
        #expect(s.close(t[0].id) == nil)
        #expect(s.tabs.isEmpty)
        #expect(s.selectedID == nil)
    }

    @Test func nineIsLast() {
        var (s, t) = strip(["A", "B", "C"], selected: 0)
        s.select(number: 9)
        #expect(s.selectedID == t[2].id)
    }

    @Test func numbersAreOneBasedPositions() {
        var (s, t) = strip(["A", "B", "C"], selected: 0)
        s.select(number: 2)
        #expect(s.selectedID == t[1].id)
    }

    @Test func outOfRangeNumberIsIgnored() {
        var (s, t) = strip(["A", "B", "C"], selected: 1)
        s.select(number: 5)
        s.select(number: 0)
        s.select(number: 10)
        #expect(s.selectedID == t[1].id)
    }

    @Test func nextWraps() {
        var (s, t) = strip(["A", "B", "C"], selected: 2)
        s.selectNext()
        #expect(s.selectedID == t[0].id)
    }

    @Test func previousWraps() {
        var (s, t) = strip(["A", "B", "C"], selected: 0)
        s.selectPrevious()
        #expect(s.selectedID == t[2].id)
    }

    @Test func moveClamps() {
        var (s, t) = strip(["A", "B", "C"], selected: 0)
        s.move(t[0].id, to: 99)
        #expect(titles(s) == ["B", "C", "A"])
        s.move(t[0].id, to: -5)
        #expect(titles(s) == ["A", "B", "C"])
    }

    @Test func moveByOffsetClamps() {
        var (s, t) = strip(["A", "B", "C"], selected: 0)
        s.move(t[0].id, by: 1)
        #expect(titles(s) == ["B", "A", "C"])
        s.move(t[0].id, by: 50)
        #expect(titles(s) == ["B", "C", "A"])
        s.move(t[0].id, by: -50)
        #expect(titles(s) == ["A", "B", "C"])
    }

    @Test func initWithUnknownSelectionSelectsTheFirstTab() {
        let tabs = [tab("A"), tab("B")]
        let s = TabStrip(tabs: tabs, selectedID: UUID())
        #expect(s.selectedID == tabs[0].id)
        #expect(TabStrip(tabs: [], selectedID: UUID()).selectedID == nil)
        // No selection stays no selection.
        #expect(TabStrip(tabs: tabs, selectedID: nil).selectedID == nil)
    }

    @Test func selectUnknownIDDoesNothing() {
        var (s, t) = strip(["A", "B"], selected: 1)
        s.select(UUID())
        #expect(s.selectedID == t[1].id)
    }

    @Test func renameTrimsAndEmptyClears() {
        var (s, t) = strip(["A"], selected: 0)
        s.rename(t[0].id, to: "  x ")
        #expect(s.tabs[0].customName == "x")
        s.rename(t[0].id, to: "   ")
        #expect(s.tabs[0].customName == nil)
    }

    @Test func updateLeavesNilArgumentsUnchanged() {
        var (s, t) = strip(["A"], selected: 0)
        s.update(t[0].id, title: "T", pwd: "/a/b")
        s.update(t[0].id, title: "U")
        #expect(s.tabs[0].title == "U")
        #expect(s.tabs[0].pwd == "/a/b")
        s.update(t[0].id, pwd: "/c")
        #expect(s.tabs[0].title == "U")
        #expect(s.tabs[0].pwd == "/c")
    }

    @Test func displayNameFallbacks() {
        var t = Tab(id: UUID(), title: "", customName: nil, pwd: nil)
        #expect(t.displayName == "~")
        t.pwd = "/a/b"
        #expect(t.displayName == "b")
        t.title = "vim"
        #expect(t.displayName == "vim")
        t.customName = "mine"
        #expect(t.displayName == "mine")
    }
}
