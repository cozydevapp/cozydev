import Testing
@testable import TerminalKit

@Suite struct LinkTests {
    @Test func version() {
        #expect(TerminalKit.ghosttyVersion().hasPrefix("1.4.0"))
    }
}
