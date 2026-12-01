import Testing
@testable import CozyCore

@Suite struct ConfigTroubleTests {
    @Test func troubleIsSaidOnceAndAgainOnlyWhenItChanges() {
        var t = ConfigTrouble()
        #expect(t.toSay([], sheets: true) == nil)
        #expect(t.toSay(["a"], sheets: true) == ["a"])
        #expect(t.toSay(["a"], sheets: true) == nil)
        #expect(t.toSay(["a", "b"], sheets: true) == ["a", "b"])
        // Mended and broken again in the same way is said again.
        #expect(t.toSay([], sheets: true) == nil && t.toSay(["a", "b"], sheets: true) == ["a", "b"])
    }

    @Test func aLaunchThatSaysNothingInSheetsStaysQuiet() {
        var t = ConfigTrouble()
        #expect(t.toSay(["a"], sheets: false) == nil)
    }
}
