import Testing
@testable import CozyCore

@Suite struct SearchCounterTests {
    // Ghostty numbers the selected match from 0; people count from 1.
    @Test func selectedOfTotal() {
        #expect(SearchCounter.text(selected: 0, total: 3) == "1/3")
        #expect(SearchCounter.text(selected: 2, total: 3) == "3/3")
    }

    @Test func nothingSelectedYet() {
        #expect(SearchCounter.text(selected: nil, total: 5) == "-/5")
        #expect(SearchCounter.text(selected: nil, total: 0) == "-/0")
    }

    @Test func totalStillCounting() {
        #expect(SearchCounter.text(selected: 1, total: nil) == "2/?")
    }

    @Test func nothingKnown() {
        #expect(SearchCounter.text(selected: nil, total: nil) == "")
    }
}
