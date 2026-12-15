import Foundation
import Testing
@testable import CozyCore

/// A follow (R24): a source read through a line, with an inertia, from hand-made worlds and signals.
@Suite struct GlyphFollowTests {
    static let now = GlyphNumbersTests.now

    static func line(_ points: [(Double, Double)]) -> [GlyphFollowPoint] {
        points.map { GlyphFollowPoint(at: $0.0, value: $0.1) }
    }

    static func conditions(_ signals: SceneSignals, at date: Date = now) -> GlyphConditions {
        GlyphConditions(world: GlyphNumbersTests.world(), signals: signals, at: date)
    }

    static let tick = 1.0 / Double(GlyphCaps.ticksASecond)

    @Test func aFollowsValueIsItsLineHeldFlatOutsideIt() {
        let follow = GlyphFollow(of: .number(.waited), line: Self.line([(5, 0), (15, 0.4), (45, 1)]))
        #expect(follow.target(0) == 0)
        #expect(abs(follow.target(10) - 0.2) < 1e-12)
        #expect(abs(follow.target(30) - 0.7) < 1e-12)
        #expect(follow.target(100) == 1)
    }

    @Test func aFollowWithInertiaDoesNotJumpWhenItsNumberFallsToNothing() {
        let follow = GlyphFollow(of: .number(.waited), line: Self.line([(0, 0), (45, 1)]), inertia: 20)
        var following = GlyphFollowing()
        var signals = SceneSignals()
        signals.waitedSince = Self.now.addingTimeInterval(-45 * 60)
        #expect(following.value(follow, key: 0, conditions: Self.conditions(signals), seconds: 100) == 1)

        signals.waitedSince = nil
        let gone = Self.conditions(signals)
        var values: [Double] = []
        for step in 1...(120 * GlyphCaps.ticksASecond) {
            values.append(following.value(follow, key: 0, conditions: gone, seconds: 100 + Double(step) * Self.tick))
        }
        #expect(values[0] > 0.99)
        #expect(zip(values, values.dropFirst()).allSatisfy { $1 <= $0 })
        #expect(abs(values[20 * GlyphCaps.ticksASecond - 1] - exp(-1)) < 0.02)
        #expect(values.last! < 0.01)
    }

    @Test func aFollowStandsAtItsValueWhenTheWorkDayTurns() {
        let worked = GlyphFollow(of: .number(.worked), line: Self.line([(0, 0), (6, 1)]), inertia: 60)
        let waited = GlyphFollow(of: .number(.waited), line: Self.line([(0, 0), (45, 1)]), inertia: 60)
        var following = GlyphFollowing()
        var signals = SceneSignals()
        signals.worked = 6 * 3600
        signals.workDay = "2026-12-14"
        signals.waitedSince = Self.now.addingTimeInterval(-45 * 60)
        let before = Self.conditions(signals)
        #expect(following.value(worked, key: 0, conditions: before, seconds: 10) == 1)
        #expect(following.value(waited, key: 1, conditions: before, seconds: 10) == 1)

        signals.worked = 0
        signals.workDay = "2026-12-15"
        signals.waitedSince = nil
        let after = Self.conditions(signals)
        #expect(following.value(worked, key: 0, conditions: after, seconds: 10 + Self.tick) == worked.target(0))
        #expect(following.value(waited, key: 1, conditions: after, seconds: 10 + Self.tick) > 0.99)
    }

    @Test func anEventsPulseIsOneAtItsMomentAndNothingAfterItsTime() {
        let pulse = GlyphSource.pulse(event: "commit", seconds: 2)
        var signals = SceneSignals()
        #expect(Self.conditions(signals).value(of: pulse) == 0)
        signals.commitAt = Self.now
        #expect(Self.conditions(signals).value(of: pulse) == 1)
        #expect(Self.conditions(signals, at: Self.now.addingTimeInterval(1)).value(of: pulse) == 0.5)
        #expect(Self.conditions(signals, at: Self.now.addingTimeInterval(2)).value(of: pulse) == 0)
        #expect(Self.conditions(signals, at: Self.now.addingTimeInterval(30)).value(of: pulse) == 0)
        // A stamp after now (a clock set back, or fired ahead) is the pulse's moment, never more than it.
        signals.commitAt = Self.now.addingTimeInterval(5)
        #expect(Self.conditions(signals).value(of: pulse) == 1)
        signals.fired["owl"] = Self.now.addingTimeInterval(1e9)
        #expect((0...1).contains(Self.conditions(signals).value(of: .pulse(event: "owl", seconds: 0))))
    }

    @Test func aConditionIsOneWhileItHolds() {
        var signals = SceneSignals()
        #expect(Self.conditions(signals).value(of: .holds(["urgent"])) == 0)
        signals.waiting = .asking
        signals.waitingSince = Self.now.addingTimeInterval(-SceneSignals.urgentAfter - 1)
        #expect(Self.conditions(signals).value(of: .holds(["urgent"])) == 1)
    }

    @Test func aFollowHandedWhatIsNotANumberStaysWithinItsLine() {
        let lines: [[GlyphFollowPoint]] = [
            [],
            Self.line([(3, 0.6)]),
            Self.line([(1, 0.2), (0, 0.9), (2, 0.5)]),
            Self.line([(0, .nan), (1, 0.8)]),
            Self.line([(0, 0.5), (1, 0.8)]),
            Self.line([(-.infinity, 0.3), (1, 0.7), (.nan, 0.1)]),
        ]
        var signals = SceneSignals()
        signals.numbers["waited"] = .infinity
        let pinned = Self.conditions(signals)
        let xs: [Double] = [-.infinity, -1e308, -1, 0, 0.5, 2, 1e308, .infinity, .nan]
        for (n, line) in lines.enumerated() {
            let values = line.map(\.value).filter(\.isFinite)
            let low = values.min() ?? 0, high = values.max() ?? 0
            for inertia in [0, 20, -5, .nan, .infinity] {
                let follow = GlyphFollow(of: .number(.waited), line: line, inertia: inertia)
                var following = GlyphFollowing()
                for x in xs {
                    let value = follow.target(x)
                    #expect(value.isFinite && low <= value && value <= high, "line \(n) at \(x): \(value)")
                }
                for seconds in [0, 1, .nan, -1, .infinity, 2] {
                    let value = following.value(follow, key: n, conditions: pinned, seconds: seconds)
                    #expect(value.isFinite && low <= value && value <= high, "line \(n), \(inertia) s at \(seconds) s")
                }
            }
        }
    }
}
