import Foundation
import Testing
@testable import CozyCore

@Suite struct ReloadPaceTests {
    @Test func aDraggedControlReloadsAFewTimesASecondAndEndsOnItsLastValue() {
        var pace = ReloadPace(least: 0.2)
        let t = Date(timeIntervalSince1970: 1_000)
        #expect(pace.ask(at: t) == t)
        pace.fired(at: t)
        #expect(pace.ask(at: t.addingTimeInterval(0.05)) == t.addingTimeInterval(0.2))
        // A second ask before it fires schedules nothing more, and does not push the first later.
        #expect(pace.ask(at: t.addingTimeInterval(0.15)) == nil)
        pace.fired(at: t.addingTimeInterval(0.2))
        #expect(pace.ask(at: t.addingTimeInterval(1)) == t.addingTimeInterval(1))
    }
}
