import Testing
@testable import CozyCore

@Suite struct FirstStartTests {
    @Test func aRunWithItsOwnStateIsAskedOnlyWithTheSwitch() {
        #expect(FirstStart.asks(runOnly: false, switchOn: false))
        #expect(!FirstStart.asks(runOnly: true, switchOn: false))
        #expect(FirstStart.asks(runOnly: true, switchOn: true))
    }
}
