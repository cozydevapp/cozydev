import Foundation
import Testing
@testable import CozyCore

@Suite struct TabRowStyleTests {
    private func defaults() -> UserDefaults {
        let suite = "cozydev.test.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return d
    }

    @Test func absentMeansTabsOnTheScene() {
        #expect(TabRowStyle.current(defaults()) == .onScene)
    }

    @Test func trueGivesTheGlassRow() {
        let d = defaults()
        d.set(true, forKey: TabRowStyle.glassKey)
        #expect(TabRowStyle.current(d) == .glassRow)
    }

    @Test func falseKeepsTabsOnTheScene() {
        let d = defaults()
        d.set(false, forKey: TabRowStyle.glassKey)
        #expect(TabRowStyle.current(d) == .onScene)
    }

    @Test func theKeyIsTabRowGlass() {
        #expect(TabRowStyle.glassKey == "tabRowGlass")
    }

    @Test func theSelectedTabIsLighterByDefault() {
        #expect(TabLook.current(defaults()) == .lighter)
    }

    @Test func eachLookHasItsWord() {
        let d = defaults()
        for (word, look) in [("lighter", TabLook.lighter), ("light", .light), ("outline", .outline), ("nameOnly", .nameOnly), ("clear", .clear)] {
            d.set(word, forKey: TabLook.key)
            #expect(TabLook.current(d) == look)
        }
    }

    @Test func anUnknownWordGivesTheDefault() {
        let d = defaults()
        d.set("sparkly", forKey: TabLook.key)
        #expect(TabLook.current(d) == .lighter)
        d.set(3, forKey: TabLook.key)
        #expect(TabLook.current(d) == .lighter)
    }

    @Test func theKeyIsTabLook() {
        #expect(TabLook.key == "tabLook")
    }
}
