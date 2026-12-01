import Foundation
import Testing
@testable import CozyCore

/// What a window shows of the garden at a moment on the scene's clock.
@Suite struct GardenShowTests {
    typealias Sprout = GardenShow.Sprout

    /// A sprout of two frames, a quarter of a second each.
    static func state(_ show: GardenShow, at t: TimeInterval) -> (commits: Int, sprouting: [Sprout]) {
        show.state(at: t, frameSeconds: 0.25, frames: 2)
    }

    /// Two up and three more rising from 0, 0.3 s apart.
    static let three = GardenShow(up: 2, rising: .init(to: 5, since: 0, step: 0.3, conjured: true))

    @Test func nothingRisingShowsWhatIsUp() {
        let show = GardenShow(up: 5)
        for t in [-10, 0, 0.3, 1e9, TimeInterval.infinity, .nan] {
            let state = Self.state(show, at: t)
            #expect(state.commits == 5)
            #expect(state.sprouting == [])
        }
        #expect(show.settledAt(frameSeconds: 0.25, frames: 2) == nil)
    }

    @Test func theyRiseOneByOne() {
        let expected: [(t: TimeInterval, commits: Int, sprouting: [Sprout])] = [
            (0.01, 3, [Sprout(commit: 3, frame: 0)]),
            (0.31, 4, [Sprout(commit: 3, frame: 1), Sprout(commit: 4, frame: 0)]),
            (0.51, 4, [Sprout(commit: 4, frame: 0)]),
            (0.61, 5, [Sprout(commit: 4, frame: 1), Sprout(commit: 5, frame: 0)]),
            (1.11, 5, []),
        ]
        for step in expected {
            let state = Self.state(Self.three, at: step.t)
            #expect(state.commits == step.commits, "at \(step.t)")
            #expect(state.sprouting == step.sprouting, "at \(step.t)")
        }
        // The last begins at 0.6 and its sprout takes 0.5.
        let settled = Self.three.settledAt(frameSeconds: 0.25, frames: 2)
        #expect(abs((settled ?? 0) - 1.1) < 1e-9)
    }

    @Test func allAreUpWhenHisArmsGoDown() {
        #expect(abs(OwnScripts.conjureStep(waiting: 1) - 0.3) < 1e-9)
        #expect(abs(OwnScripts.conjureStep(waiting: 4) - 0.3) < 1e-9)
        #expect(abs(OwnScripts.conjureStep(waiting: 5) - 0.275) < 1e-9)
        #expect(abs(OwnScripts.conjureStep(waiting: 12) - 0.1) < 1e-9)
        for n in 1...GardenState.full {
            let rising = GardenShow.Rising(
                to: n, since: OwnScripts.conjureRiseAfter, step: OwnScripts.conjureStep(waiting: n), conjured: true)
            let settled = GardenShow(up: 0, rising: rising)
                .settledAt(frameSeconds: OwnScripts.conjureSprout / 2, frames: 2)
            #expect(settled != nil, "\(n) waiting")
            #expect((settled ?? .infinity) <= OwnScripts.conjureArms + 1e-9, "\(n) waiting")
        }
        // Twelve: 0.4 + 11 × 0.1 + 0.5.
        let twelve = GardenShow(up: 0, rising: .init(to: 12, since: 0.4, step: 0.1, conjured: true))
        #expect(abs((twelve.settledAt(frameSeconds: 0.25, frames: 2) ?? 0) - 2.0) < 1e-9)
    }

    @Test func aTimeBeforeTheRiseShowsOnlyWhatIsUp() {
        let show = GardenShow(up: 2, rising: .init(to: 5, since: 10, step: 0.3, conjured: false))
        for t in [-1, 0, 9.99] {
            let state = Self.state(show, at: t)
            #expect(state.commits == 2, "at \(t)")
            #expect(state.sprouting == [], "at \(t)")
        }
        #expect(Self.state(show, at: 10.01).commits == 3)
    }

    @Test func aNonFiniteTimeShowsEverything() {
        for t in [TimeInterval.nan, .infinity, -.infinity] {
            let state = Self.state(Self.three, at: t)
            #expect(state.commits == 5, "at \(t)")
            #expect(state.sprouting == [], "at \(t)")
        }
    }

    /// A mushroom that begins on the very tick it is asked about is in its first frame, also when the sums'
    /// rounding puts the tick a hair before its beginning.
    @Test func aSproutsFrameIsNeverBeforeItsFirst() {
        let show = GardenShow(
            up: 0, rising: .init(to: 21, since: 1.5166666666666666, step: 1.1 / 20, conjured: true))
        let state = show.state(at: 2.4516666666666667, frameSeconds: 0.25, frames: 2)
        #expect(state.commits == 18)
        #expect(state.sprouting.last == Sprout(commit: 18, frame: 0))
        #expect(state.sprouting.allSatisfy { (0..<2).contains($0.frame) })

        // Every tick of a 60 Hz clock through risings of every size.
        for n in 1...GardenState.full {
            let step = OwnScripts.conjureStep(waiting: n)
            for start in 0..<60 {
                let since = Double(start) / 60 + 1
                let rising = GardenShow(up: 0, rising: .init(to: n, since: since, step: step, conjured: true))
                for tick in 0...150 {
                    let sprouting = rising.state(at: since + Double(tick) / 60, frameSeconds: 0.25, frames: 2).sprouting
                    #expect(sprouting.allSatisfy { (0..<2).contains($0.frame) }, "\(n) from \(since), tick \(tick)")
                }
            }
        }
    }

    /// A step that is no time at all brings them all up together, and a sprout of no frames shows none.
    @Test func aStepOfNothingBringsThemUpTogether() {
        let show = GardenShow(up: 2, rising: .init(to: 5, since: 0, step: 0, conjured: true))
        let state = Self.state(show, at: 0.26)
        #expect(state.commits == 5)
        #expect(state.sprouting == [3, 4, 5].map { Sprout(commit: $0, frame: 1) })
        #expect(Self.three.state(at: 0.01, frameSeconds: 0, frames: 2).sprouting == [])
        #expect(Self.three.state(at: 0.01, frameSeconds: 0.25, frames: 0).sprouting == [])
    }
}
