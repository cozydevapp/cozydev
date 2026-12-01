import Foundation
import Testing
@testable import CozyCore

@Suite struct ProgressTimeoutTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func reportOlderThanFifteenSecondsIsExpired() {
        var timeout = ProgressTimeout<Int>()
        timeout.reported(1, at: start)
        #expect(!timeout.isExpired(1, at: start.addingTimeInterval(14.9)))
        #expect(timeout.isExpired(1, at: start.addingTimeInterval(15)))
        #expect(timeout.isExpired(1, at: start.addingTimeInterval(60)))
    }

    @Test func newReportStartsTheTimeAgain() {
        var timeout = ProgressTimeout<Int>()
        timeout.reported(1, at: start)
        timeout.reported(1, at: start.addingTimeInterval(10))
        #expect(!timeout.isExpired(1, at: start.addingTimeInterval(20)))
        #expect(timeout.isExpired(1, at: start.addingTimeInterval(25)))
        #expect(timeout.nextExpiry == start.addingTimeInterval(25))
    }

    @Test func expireTakesOutOnlyTheExpired() {
        var timeout = ProgressTimeout<Int>()
        timeout.reported(1, at: start)
        timeout.reported(2, at: start.addingTimeInterval(5))
        #expect(timeout.expire(at: start.addingTimeInterval(16)) == [1])
        #expect(timeout.nextExpiry == start.addingTimeInterval(20))
        #expect(timeout.expire(at: start.addingTimeInterval(16)).isEmpty)
        #expect(timeout.expire(at: start.addingTimeInterval(20)) == [2])
        #expect(timeout.nextExpiry == nil)
    }

    @Test func clearedReportNeverExpires() {
        var timeout = ProgressTimeout<Int>()
        timeout.reported(1, at: start)
        timeout.cleared(1)
        #expect(!timeout.isExpired(1, at: start.addingTimeInterval(60)))
        #expect(timeout.nextExpiry == nil)
        #expect(!timeout.isExpired(2, at: start))
    }
}
