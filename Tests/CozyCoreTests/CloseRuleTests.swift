import Testing
@testable import CozyCore

@Suite struct CloseRuleTests {
    @Test func idleSurfacesCloseWithoutAsking() {
        #expect(CloseRule.needsConfirmation(surfacesNeedingConfirm: [false, false]) == false)
    }

    @Test func oneRunningProgramAsksFirst() {
        #expect(CloseRule.needsConfirmation(surfacesNeedingConfirm: [false, true]) == true)
    }

    @Test func nothingToCloseAsksNothing() {
        #expect(CloseRule.needsConfirmation(surfacesNeedingConfirm: []) == false)
    }
}
