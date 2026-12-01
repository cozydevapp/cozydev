import Foundation
import Testing
@testable import CozyCore

// Serialized: the look's keys are fixed, and a run-only store puts them in the process-wide argument domain, which
// every UserDefaults reads first.
@Suite(.serialized) struct LookValuesTests {
    let defaults: UserDefaults
    let store: SettingsStore

    init() {
        defaults = UserDefaults(suiteName: "cozydev-test-\(UUID())")!
        store = SettingsStore(defaults: defaults, runOnly: false)
    }

    private func forgetTheLooksKeys() {
        SettingsStore.mutateArgumentDomain { domain in
            for key in LookValues.colorKeys + LookValues.tuneKeys { domain[key] = nil }
        }
    }

    @Test func aStoredValueThatIsNotWhatItsKeyHoldsIsLeftOut() {
        // Review Focus 3.
        for bad: Any in ["blue", "#12", 7, true] {
            defaults.set(bad, forKey: "lookAccent")
            #expect(store.look.colors[.accent] == LookColors.cozydev[.accent], "\(bad)")
        }
        for bad: Any in ["much", -1.0, 7.0, Double.nan, true] {
            defaults.set(bad, forKey: "lookSkyDay")
            #expect(store.look.tune.isNeutral, "\(bad)")
        }
    }

    @Test func whatTheWindowChoseComesBackAndResetLeavesNothing() {
        var look = store.look
        look.chosen[.accent] = RGB(hex: "#ff8800")!
        look.tune.shadow[.night] = 0.5
        store.look = look
        #expect(store.look == look && defaults.string(forKey: "lookAccent") == "#ff8800" && defaults.double(forKey: "lookShadowNight") == 0.5)
        store.resetLook()
        #expect(store.look.colors == .cozydev && store.look.tune.isNeutral)
    }

    @Test func aRunWithItsOwnStateShadowsThePersonsColoursWhenItResets() {
        defer { forgetTheLooksKeys() }
        defaults.set("#ff8800", forKey: "lookAccent")                        // the person's
        let run = SettingsStore(defaults: defaults, runOnly: true)
        run.resetLook()
        #expect(run.look.colors[.accent] == LookColors.cozydev[.accent])
    }
}
