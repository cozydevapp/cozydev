import Foundation
import Testing
@testable import CozyCore

/// When the saver's alarm motion moves (`AlarmMotion.read`): a wait for its first `Director.sweep`, and an alarm's
/// script for as long as its end and what it let go need (its tail), past the sweep only while he does more than hold
/// his light.
@Suite struct AlarmMotionTests {
    static let sweep = Director.sweep
    static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A wait of `w` asked `ago` seconds before `now`, or none.
    static func signals(_ w: SceneSignals.Waiting = .none, since ago: TimeInterval = 0) -> SceneSignals {
        var s = SceneSignals()
        s.waiting = w
        if w != .none { s.waitingSince = now.addingTimeInterval(-ago) }
        return s
    }

    static func near(_ a: Date?, _ b: Date) -> Bool {
        a.map { abs($0.timeIntervalSince(b)) < 1e-6 } ?? false
    }

    @Test func aWaitMovesForItsFirstFiveMinutes() {
        let young = AlarmMotion.read(signals: Self.signals(.asking, since: 10), tail: nil, canMove: true, now: Self.now, day: Self.now)
        #expect(young.moving)
        #expect(Self.near(young.again, Self.now.addingTimeInterval(Self.sweep - 10)), "at the sweep's end")
        let old = AlarmMotion.read(
            signals: Self.signals(.asking, since: Self.sweep + 1), tail: nil, canMove: true, now: Self.now, day: Self.now)
        #expect(!old.moving)
        #expect(old.again == nil)
    }

    @Test func theTailMovesAfterTheAnswer() {
        let long = AlarmMotion.read(signals: Self.signals(), tail: (60, false), canMove: true, now: Self.now, day: Self.now)
        #expect(long.moving)
        #expect(Self.near(long.again, Self.now.addingTimeInterval(AlarmMotion.tailCheck)))
        let short = AlarmMotion.read(signals: Self.signals(), tail: (2, false), canMove: true, now: Self.now, day: Self.now)
        #expect(short.moving)
        #expect(Self.near(short.again, Self.now.addingTimeInterval(2)))
    }

    @Test func theTailMovesPastTheFiveMinutesUntilHeRests() {
        let old = Self.signals(.asking, since: Self.sweep + 1)
        #expect(AlarmMotion.read(signals: old, tail: (20, false), canMove: true, now: Self.now, day: Self.now).moving)
        let resting = AlarmMotion.read(signals: old, tail: (20, true), canMove: true, now: Self.now, day: Self.now)
        #expect(!resting.moving)
        #expect(resting.again == nil)
    }

    /// The view's last output was made while the wait lasted and he rested; the answer comes before its next frame.
    @Test func anAnswerAfterHeRestedMovesItsTail() {
        #expect(AlarmMotion.read(signals: Self.signals(), tail: (27, true), canMove: true, now: Self.now, day: Self.now).moving)
    }

    @Test func noTailWhereNothingCouldMove() {
        let read = AlarmMotion.read(signals: Self.signals(), tail: (60, false), canMove: false, now: Self.now, day: Self.now)
        #expect(!read.moving)
        #expect(read.again == nil)
    }

    /// The remote pins the scene's day hours away from the wall clock: a beckon still moves for its own time on the
    /// wall clock, and a wait still sweeps on the scene's day.
    @Test func aPinnedDayTimesTheWaitAndTheWallTheBeckon() {
        let day = Self.now.addingTimeInterval(6 * 3600)
        var beckoning = SceneSignals()
        beckoning.beckon = Beckon(x: 600, light: .asking, since: Self.now.addingTimeInterval(-10), moving: true)
        let beckon = AlarmMotion.read(signals: beckoning, tail: nil, canMove: true, now: Self.now, day: day)
        #expect(beckon.moving)
        #expect(Self.near(beckon.again, Self.now.addingTimeInterval(Self.sweep - 10)), "\(String(describing: beckon.again))")
        var asked = SceneSignals()
        asked.waiting = .asking
        asked.waitingSince = day.addingTimeInterval(-10)
        let wait = AlarmMotion.read(signals: asked, tail: nil, canMove: true, now: Self.now, day: day)
        #expect(wait.moving)
        #expect(Self.near(wait.again, Self.now.addingTimeInterval(Self.sweep - 10)), "\(String(describing: wait.again))")
        // A beckon with a tail: the sooner of the beckon's end and the tail's check.
        let both = AlarmMotion.read(signals: beckoning, tail: (60, false), canMove: true, now: Self.now, day: day)
        #expect(both.moving && Self.near(both.again, Self.now.addingTimeInterval(AlarmMotion.tailCheck)))
    }

    @Test func duringTheWaitTheTailAsksForNoCheck() {
        let read = AlarmMotion.read(
            signals: Self.signals(.asking, since: 10), tail: (70, false), canMove: true, now: Self.now, day: Self.now)
        #expect(read.moving)
        #expect(Self.near(read.again, Self.now.addingTimeInterval(Self.sweep - 10)), "\(String(describing: read.again))")
    }
}
