import Testing
@testable import CozyCore

@Suite struct InputThrottleTests {
    @Test func theFirstInputFiresAtOnce() {
        var t = InputThrottle()
        let first = t.input(at: 100)
        #expect(first == .fire)
        #expect(!t.hasPending)
    }

    @Test func aSecondInputWithinTheIntervalWaitsForTheEndOfIt() {
        var t = InputThrottle()
        _ = t.input(at: 100)
        let second = t.input(at: 100.4)
        let third = t.input(at: 100.6)
        let early = t.expire(at: 100.9)
        let due = t.expire(at: 101)
        #expect(second == .wait(until: 101))
        #expect(third == .covered)
        #expect(!early)
        #expect(due)
        #expect(!t.hasPending)
    }

    @Test func nothingPendingMeansNothingFires() {
        var t = InputThrottle()
        _ = t.input(at: 100)
        let fired = t.expire(at: 105)
        #expect(!fired)
    }

    @Test func theHeldInputCountsAsTheLastFire() {
        var t = InputThrottle()
        _ = t.input(at: 100)
        _ = t.input(at: 100.5)
        _ = t.expire(at: 101)
        let next = t.input(at: 101.5)
        #expect(next == .wait(until: 102))
    }

    @Test func aLateInputFiresAtOnce() {
        var t = InputThrottle()
        _ = t.input(at: 100)
        let late = t.input(at: 101.2)
        #expect(late == .fire)
    }

    @Test func cancelDropsTheHeldInput() {
        var t = InputThrottle()
        _ = t.input(at: 100)
        _ = t.input(at: 100.2)
        t.cancel()
        let fired = t.expire(at: 101)
        #expect(!fired)
    }
}
