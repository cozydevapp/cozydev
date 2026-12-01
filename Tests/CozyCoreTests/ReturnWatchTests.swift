import Foundation
import Testing
@testable import CozyCore

/// When the user is back after twenty minutes away, from the Mac's idle seconds as they are sampled.
@Suite struct ReturnWatchTests {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// Feeds the samples, each the idle seconds and the time it is taken at, and says which of them were a return.
    static func returns(_ samples: [(idle: TimeInterval, at: TimeInterval)], away: TimeInterval? = nil) -> [Bool] {
        var watch = away.map { ReturnWatch(away: $0) } ?? ReturnWatch()
        return samples.map { watch.sample($0.idle, at: start.addingTimeInterval($0.at)) }
    }

    @Test func aShorterAbsenceIsNoReturn() {
        // Away from −10 s to 1189 s: a second short of twenty minutes between two inputs.
        #expect(Self.returns([(10, 0), (600, 590), (1199, 1189), (4, 1193)]) == [false, false, false, false])
    }

    @Test func twentyMinutesBetweenTwoInputsIsAReturn() {
        // The last input was at −10 s and the next at 1190 s: twenty minutes to the second.
        #expect(Self.returns([(10, 0), (600, 590), (1199, 1189), (3, 1193)]) == [false, false, false, true])
        #expect(Self.returns([(1200, 0), (1201, 1), (2, 3)]) == [false, false, true])
        // It is said once: the samples after it know of the new input.
        #expect(Self.returns([(1200, 0), (2, 3), (3, 4), (0, 5)]) == [false, true, false, false])
    }

    @Test func aShutLidIsTimeAwayToo() {
        // No sample came for two hours: the gap between the two inputs is what counts.
        #expect(Self.returns([(600, 0), (2, 7200)]) == [false, true])
    }

    @Test func steadyInputIsNeverAReturn() {
        #expect(Self.returns([(0, 0), (0, 10), (0, 20)]) == [false, false, false])
    }

    @Test func aSampleThatIsNotFiniteIsIgnored() {
        // It says nothing and is not taken for an input.
        #expect(Self.returns([(10, 0), (.nan, 600), (.infinity, 900), (1210, 1200), (1, 1201)])
            == [false, false, false, false, true])
        #expect(Self.returns([(.nan, 0), (5, 10)]) == [false, false])
        // Nor is an idle time no Mac has: taken for an input ages ago, the next sample would be a return.
        #expect(Self.returns([(10, 0), (1e15, 5), (3, 10)]) == [false, false, false])
        #expect(Self.returns([(10, 0), (ReturnWatch.longestIdle + 1, 5), (3, 10)]) == [false, false, false])
        #expect(Self.returns([(10, 0), (-5, 5), (3, 10)]) == [false, false, false])
    }

    @Test func theAbsenceIsTheOneGiven() {
        #expect(Self.returns([(0, 0), (1, 61)], away: 60) == [false, true])
        #expect(Self.returns([(0, 0), (1, 60)], away: 60) == [false, false])
    }
}
