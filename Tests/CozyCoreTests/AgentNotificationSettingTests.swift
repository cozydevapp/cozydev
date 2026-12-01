import Foundation
import Testing
@testable import CozyCore

@Suite struct AgentNotificationSettingTests {
    private func defaults() -> UserDefaults {
        let suite = "cozydev.test.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return d
    }

    @Test func absentMeansOff() {
        #expect(AgentNotificationSetting.isOn(defaults()) == false)
    }

    @Test func trueTurnsItOn() {
        let d = defaults()
        d.set(true, forKey: AgentNotificationSetting.key)
        #expect(AgentNotificationSetting.isOn(d))
    }

    @Test func falseKeepsItOff() {
        let d = defaults()
        d.set(false, forKey: AgentNotificationSetting.key)
        #expect(AgentNotificationSetting.isOn(d) == false)
    }

    @Test func theKeyIsAgentNotifications() {
        #expect(AgentNotificationSetting.key == "agentNotifications")
    }
}
