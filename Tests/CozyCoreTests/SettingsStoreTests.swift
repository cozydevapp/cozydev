import Foundation
import Testing
@testable import CozyCore

// Serialized: windowValues uses fixed keys, which a run-only store puts in the process-wide argument domain.
@Suite(.serialized) struct SettingsStoreTests {
    private func fresh() -> (UserDefaults, String) {
        let name = "cozydev-test-\(UUID())"
        return (UserDefaults(suiteName: name)!, name)
    }
    private func giveAtLaunch(_ key: String, _ value: Any) {
        SettingsStore.mutateArgumentDomain { $0[key] = value }
    }
    private func forget(_ key: String) {
        SettingsStore.mutateArgumentDomain { $0[key] = nil }
    }

    @Test func aChoiceIsKeptForTheNextLaunch() {
        let (d, name) = fresh()
        SettingsStore(defaults: d, runOnly: false).set("still", for: "motion")
        #expect(d.persistentDomain(forName: name)?["motion"] as? String == "still")
    }

    @Test func aRunWithItsOwnStateKeepsItsChoicesToItself() {
        let (d, name) = fresh(); let key = "test-\(UUID())"
        defer { forget(key) }
        d.set("full", forKey: key)
        SettingsStore(defaults: d, runOnly: true).set("still", for: key)
        #expect(d.string(forKey: key) == "still")
        #expect(d.persistentDomain(forName: name)?[key] as? String == "full")
    }

    @Test func aRunWithItsOwnStateThatClearsAKeyDoesNotBringBackThePersonsValue() {
        // The bug the branch review found: Automatic in a smoke run brought back the person's own city.
        let (d, _) = fresh(); let key = "test-\(UUID())"
        defer { forget(key) }
        d.set("Uppsala", forKey: key)
        SettingsStore(defaults: d, runOnly: true).set(nil, for: key)
        #expect((d.string(forKey: key) ?? "").isEmpty)
    }

    @Test func aValueGivenAtLaunchIsSaidToBe() {
        let (d, _) = fresh(); let key = "test-\(UUID())"
        defer { forget(key) }
        giveAtLaunch(key, "full")
        #expect(SettingsStore(defaults: d, runOnly: false).setAtLaunch(key))
        #expect(!SettingsStore(defaults: d, runOnly: false).setAtLaunch("test-\(UUID())"))
        // In a run with its own state the window replaces it, so it is not locked.
        #expect(!SettingsStore(defaults: d, runOnly: true).setAtLaunch(key))
    }

    @Test func whatIsNotASizeOrAFamilyIsNoChoice() {
        let (d, _) = fresh()
        for odd: Any in ["13", 0, 500, -2, true, Double.nan, Double.infinity] {
            d.set(odd, forKey: "fontSize")
            #expect(SettingsStore(defaults: d, runOnly: false).windowValues.fontSize == nil, "\(odd)")
        }
        d.set(14.5, forKey: "fontSize"); d.set("", forKey: "fontFamily"); d.set("yes", forKey: "fontThicken")
        #expect(SettingsStore(defaults: d, runOnly: false).windowValues == WindowValues(fontSize: 14.5))
    }

    @Test func aWindowValuesRoundTripsAndANilFamilyShadowsTheStoredOne() {
        let (d, _) = fresh()
        d.set("Menlo", forKey: "fontFamily")
        let store = SettingsStore(defaults: d, runOnly: false)
        #expect(store.windowValues.fontFamily == "Menlo")
        store.windowValues = WindowValues(fontFamily: nil, fontSize: 16, fontThicken: true)
        #expect(store.windowValues == WindowValues(fontFamily: nil, fontSize: 16, fontThicken: true))
        #expect(d.string(forKey: "fontFamily") == "")
    }

    @Test func aRunWithItsOwnStateDoesNotLetTheStoredSizeOrThickeningShowThrough() {
        let (d, _) = fresh()
        // fontSize and fontThicken are process-wide in the argument domain: restore after.
        defer { forget("fontSize"); forget("fontThicken"); forget("fontFamily") }
        d.set(18.0, forKey: "fontSize"); d.set(true, forKey: "fontThicken"); d.set("Menlo", forKey: "fontFamily")
        let store = SettingsStore(defaults: d, runOnly: true)
        store.windowValues = WindowValues()
        #expect(store.windowValues == WindowValues())
    }

    @Test func whoeverWatchesAKeyHearsOfItInEitherKindOfRun() {
        let (d, _) = fresh(); let key = "test-\(UUID())"
        defer { forget(key) }
        for runOnly in [false, true] {
            let store = SettingsStore(defaults: d, runOnly: runOnly)
            var heard: [String] = []
            let token = store.observe([key]) { heard.append($0) }
            store.set("clear", for: key); store.set("other", for: "test-unwatched")
            #expect(heard == [key], "runOnly \(runOnly) heard \(heard)")
            _ = token
        }
        forget("test-unwatched")
    }
}
