import Testing
@testable import CozyCore

@Suite struct ConfigFileStarterTests {
    @Test func theConfigFileIsMadeOnlyForThePersonWhoAsked() {
        #expect(ConfigFileStarter.open(exists: true, runOnly: false) == .open)
        #expect(ConfigFileStarter.open(exists: false, runOnly: false) == .createThenOpen)
        #expect(ConfigFileStarter.open(exists: true, runOnly: true) == .open)
        #expect(ConfigFileStarter.open(exists: false, runOnly: true) == .sayMissing)
    }
}
