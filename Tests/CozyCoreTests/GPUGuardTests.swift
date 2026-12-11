import Foundation
import Testing
@testable import CozyCore

@Suite struct GPUGuardTests {
    /// Drives a guard one second at a time: `second` feeds frames into the
    /// current second and closes it.
    struct Rig {
        var guardian: GPUGuard
        var now = 0

        init(firstStep: GPUGuard.FirstStep = .quarterPixels) {
            guardian = GPUGuard(firstStep: firstStep)
        }

        /// One window's n frames of ms each, spread evenly over the second,
        /// then a tick. A frame's scene tick is the 1/24 s it falls in, so
        /// a second feed into the same second is another window drawing on
        /// the same ticks.
        @discardableResult
        mutating func second(frames n: Int = 24, ms: Double, wantsMotion: Bool = true) -> GPUGuard.Level {
            feed(frames: n, ms: ms)
            return close(wantsMotion: wantsMotion)
        }

        mutating func feed(frames n: Int, ms: Double) {
            precondition(n <= 24, "one window draws at most 24 frames a second")
            for i in 0..<n {
                let t = Double(now) + (Double(i) + 0.5) / Double(n)
                guardian.record(gpuMs: ms, tick: Int(t * 24), at: t)
            }
        }

        @discardableResult
        mutating func close(wantsMotion: Bool = true) -> GPUGuard.Level {
            now += 1
            return guardian.tick(at: Double(now), wantsMotion: wantsMotion)
        }

        /// Seconds with no frames at all.
        @discardableResult
        mutating func empty(_ seconds: Int, wantsMotion: Bool = true) -> GPUGuard.Level {
            for _ in 0..<seconds { close(wantsMotion: wantsMotion) }
            return guardian.level
        }

        mutating func slow(_ seconds: Int) {
            for _ in 0..<seconds { second(ms: 3.0) }
        }
    }

    @Test func steadyCheapSceneNeverSteps() {
        var rig = Rig()
        for _ in 0..<120 {
            #expect(rig.second(ms: 1.0) == .full)
        }
    }

    @Test func oneSlowSecondDoesNotStepDown() {
        var rig = Rig()
        for _ in 0..<5 { rig.second(ms: 1.0) }
        #expect(rig.second(ms: 3.0) == .full)
        for _ in 0..<5 { #expect(rig.second(ms: 1.0) == .full) }
    }

    @Test func twoSlowSecondsStepDown() {
        var rig = Rig()
        #expect(rig.second(ms: 3.0) == .full)
        #expect(rig.second(ms: 3.0) == .coarse)
    }

    @Test func twoSlowSecondsWithACheapOneBetweenDoNot() {
        var rig = Rig()
        rig.second(ms: 3.0)
        rig.second(ms: 1.0)
        #expect(rig.second(ms: 3.0) == .full)
    }

    @Test func aSumAbove75MsTripsASecond() {
        // 24 x (2.8 + 0.45) ms = 78 ms.
        var rig = Rig()
        #expect(rig.second(ms: 2.8) == .full)
        #expect(rig.second(ms: 2.8) == .coarse)
    }

    @Test func theSumCountsEachTicksOverhead() {
        // 24 x 2.6 ms is 62.4 ms measured and 73.2 ms with 0.45 ms a
        // tick: under the budget.
        var rig = Rig()
        for _ in 0..<60 { #expect(rig.second(ms: 2.6) == .full) }

        // 24 x 2.7 ms is 64.8 ms measured but 75.6 ms with the overhead.
        rig = Rig()
        #expect(rig.second(ms: 2.7) == .full)
        #expect(rig.second(ms: 2.7) == .coarse)
    }

    @Test func longFramesNoLongerTrip() {
        // Ten frames of 3 ms and fourteen of 0.1 ms are 31.4 ms/s with the
        // overhead of 10.8, and every one of the ten is a long frame.
        var rig = Rig()
        for _ in 0..<10 {
            rig.feed(frames: 10, ms: 3.0)
            rig.feed(frames: 14, ms: 0.0)
            rig.close()
            #expect(rig.guardian.lastJudged?.longFrames == 10)
        }
        #expect(rig.guardian.level == .full)
    }

    @Test func stormStaysFull() {
        // The full-screen storm's seconds, 53.8 and 59.2 ms/s with the overhead.
        var rig = Rig()
        for total in [53.8, 59.2, 53.8, 59.2] {
            rig.feed(frames: 24, ms: (total - 24 * GPUGuard.tickOverheadMs) / 24)
            #expect(rig.close() == .full)
        }
    }

    @Test func brakeAtSeventyFive() {
        var rig = Rig()
        #expect(rig.second(ms: 2.8) == .full)
        #expect(rig.second(ms: 2.8) == .coarse)
        #expect(rig.second(ms: 2.8) == .coarse)
        #expect(rig.second(ms: 2.8) == .still)
    }

    @Test func justUnderSeventyFiveNeverBrakes() {
        // 24 x 2.6 ms + 24 x 0.45 ms = 73.2 ms.
        var rig = Rig()
        for _ in 0..<60 { #expect(rig.second(ms: 2.6) == .full) }
    }

    @Test func thirtyQuietSecondsStepUp() {
        var rig = Rig()
        rig.slow(2)
        #expect(rig.guardian.level == .coarse)
        // 4 x 7.2 + 24 x 0.45 = 39.6 ms: quiet.
        for _ in 0..<29 { rig.second(ms: 0.3) }
        #expect(rig.guardian.level == .coarse)
        #expect(rig.second(ms: 0.3) == .full)
    }

    @Test func notQuietEnoughStaysCoarse() {
        // 4 x 8.4 + 24 x 0.45 = 44.4 ms: not quiet.
        var rig = Rig()
        rig.slow(2)
        for _ in 0..<60 { #expect(rig.second(ms: 0.35) == .coarse) }
    }

    @Test func oneFrameAboveHalfAMillisecondIsNotQuiet() {
        // 4 x 2.9 + 24 x 0.45 = 22.4 ms, but one frame takes 0.6 ms.
        var rig = Rig()
        rig.slow(2)
        for _ in 0..<60 {
            rig.feed(frames: 1, ms: 0.6)
            rig.feed(frames: 23, ms: 0.1)
            rig.close()
        }
        #expect(rig.guardian.level == .coarse)
    }

    @Test func aBusySecondRestartsTheQuietCount() {
        var rig = Rig()
        rig.slow(2)
        for _ in 0..<29 { rig.second(ms: 0.3) }
        rig.second(ms: 0.6)
        for _ in 0..<29 { rig.second(ms: 0.3) }
        #expect(rig.guardian.level == .coarse)
        #expect(rig.second(ms: 0.3) == .full)
    }

    @Test func secondsWithoutFramesAreSkipped() {
        var rig = Rig()
        rig.second(ms: 3.0)
        rig.empty(10)
        #expect(rig.second(ms: 3.0) == .coarse)
    }

    @Test func secondsWithoutFramesDoNotCountAsQuiet() {
        var rig = Rig()
        rig.slow(2)
        rig.empty(100)
        #expect(rig.guardian.level == .coarse)
    }

    @Test func secondsWithoutWantedMotionAreSkipped() {
        var rig = Rig()
        rig.second(ms: 3.0)
        // Slow frames in seconds where nobody wanted motion neither trip nor
        // break the streak.
        for _ in 0..<5 { rig.second(ms: 3.0, wantsMotion: false) }
        #expect(rig.guardian.level == .full)
        #expect(rig.second(ms: 3.0) == .coarse)
    }

    @Test func framesFromTwoWindowsCountTogether() {
        var rig = Rig()
        for _ in 0..<2 {
            rig.feed(frames: 24, ms: 1.6)
            rig.feed(frames: 24, ms: 1.6)
            rig.close()
        }
        #expect(rig.guardian.level == .coarse)
    }

    @Test func windowsOnTheSameTicksPayTheOverheadOnce() {
        // Three windows, 24 x 0.85 ms each: 61.2 ms measured, and 24 x 0.45 ms
        // once for the ticks they share, 72 ms. Counted per window the
        // overhead would be 32.4 ms and the sum 93.6 ms, over the budget.
        var rig = Rig()
        for _ in 0..<60 {
            for _ in 0..<3 { rig.feed(frames: 24, ms: 0.85) }
            #expect(rig.close() == .full)
        }
    }

    @Test func framesOnTheirOwnTicksEachPayTheOverhead() {
        // Two windows of 12 frames on different ticks are 24 wake-ups:
        // 24 x 2.7 ms + 24 x 0.45 ms = 75.6 ms, as in one window.
        var g = GPUGuard()
        for s in 0..<2 {
            for i in 0..<12 {
                let t = Double(s) + Double(2 * i) / 24
                g.record(gpuMs: 2.7, tick: 24 * s + 2 * i, at: t)
                g.record(gpuMs: 2.7, tick: 24 * s + 2 * i + 1, at: t + 1.0 / 24)
            }
        }
        #expect(g.tick(at: 2, wantsMotion: true) == .coarse)
    }

    @Test func aGapClosesEverySecondInOrder() {
        var g = GPUGuard()
        g.record(gpuMs: 80, tick: 12, at: 0.5)
        g.record(gpuMs: 80, tick: 36, at: 1.5)
        // One tick much later closes seconds 0 and 1 together.
        #expect(g.tick(at: 10.2, wantsMotion: true) == .coarse)
    }

    @Test func theOpenSecondIsNotClosed() {
        var g = GPUGuard()
        g.record(gpuMs: 80, tick: 12, at: 0.5)
        g.record(gpuMs: 80, tick: 36, at: 1.5)
        #expect(g.tick(at: 1.9, wantsMotion: true) == .full)
        #expect(g.tick(at: 2.0, wantsMotion: true) == .coarse)
    }

    @Test func framesFromBeforeAStepDownAreDropped() {
        var g = GPUGuard()
        // Two slow seconds at full, and most of a third already recorded
        // when the tick at 2.7 closes the first two and steps down.
        for i in 0..<65 { g.record(gpuMs: 3.0, tick: i, at: Double(i) / 24) }
        #expect(g.tick(at: 2.7, wantsMotion: true) == .coarse)
        // The rest of second 2 on the coarse grid is cheap, so second 2
        // does not trip; second 3 does, which is a streak of one.
        for i in 65..<72 { g.record(gpuMs: 1.0, tick: i, at: Double(i) / 24) }
        for i in 72..<96 { g.record(gpuMs: 4.0, tick: i, at: Double(i) / 24) }
        #expect(g.tick(at: 3.7, wantsMotion: true) == .coarse)
        #expect(g.tick(at: 4.7, wantsMotion: true) == .coarse)
    }

    @Test func levelChangesResetTheStreak() {
        var rig = Rig()
        rig.slow(2)
        #expect(rig.guardian.level == .coarse)
        // One slow second after the step is a streak of one, not two.
        #expect(rig.second(ms: 3.0) == .coarse)
        #expect(rig.second(ms: 1.0) == .coarse)
        #expect(rig.second(ms: 3.0) == .coarse)
    }

    @Test func stillTriesAgainWithGrowingWaits() {
        var rig = Rig()
        rig.slow(4)
        #expect(rig.guardian.level == .still)

        // First wait: 60 s of wanted motion.
        #expect(rig.empty(59) == .still)
        #expect(rig.empty(1) == .coarse)

        // Trip twice again: still, now with a wait of 120 s.
        rig.slow(2)
        #expect(rig.guardian.level == .still)
        // Seconds where motion was not wanted do not count.
        #expect(rig.empty(500, wantsMotion: false) == .still)
        #expect(rig.empty(119) == .still)
        #expect(rig.empty(1) == .coarse)
    }

    @Test func theWaitStopsDoublingAt960() {
        var rig = Rig()
        rig.slow(4)
        for wait in [60, 120, 240, 480, 960, 960] {
            #expect(rig.empty(wait - 1) == .still)
            #expect(rig.empty(1) == .coarse)
            rig.slow(2)
            #expect(rig.guardian.level == .still)
        }
    }

    @Test func reachingFullResetsTheWait() {
        var rig = Rig()
        rig.slow(4)
        rig.empty(60)
        rig.slow(2)
        #expect(rig.guardian.level == .still)
        rig.empty(120)
        #expect(rig.guardian.level == .coarse)
        for _ in 0..<30 { rig.second(ms: 0.3) }
        #expect(rig.guardian.level == .full)
        rig.slow(4)
        #expect(rig.guardian.level == .still)
        #expect(rig.empty(59) == .still)
        #expect(rig.empty(1) == .coarse)
    }

    @Test func nothingIsMeasuredAtStill() {
        var rig = Rig()
        rig.slow(4)
        // Stray frames at still do not shorten or break the wait.
        for _ in 0..<59 { rig.second(ms: 5) }
        #expect(rig.guardian.level == .still)
        #expect(rig.empty(1) == .coarse)
    }

    @Test func levelsApplyToMotion() {
        #expect(GPUGuard.Level.coarse.applied(to: .moving(light: false)) == .moving(light: false))
        #expect(GPUGuard.Level.still.applied(to: .moving(light: true)) == .still)
        #expect(GPUGuard.Level.coarse.applied(to: .hidden) == .hidden)
        #expect(GPUGuard.Level.still.applied(to: .hidden) == .hidden)
        #expect(GPUGuard.Level.full.applied(to: .still) == .still)
    }

    @Test func theAlarmMovesThroughTheGuardsStill() {
        // The guard's still image is about the scene's cost, not the user's choice: a moving alarm still climbs.
        #expect(GPUGuard.Level.still.applied(to: .moving(light: false), alarmMoving: true) == .alarm)
        #expect(GPUGuard.Level.still.applied(to: .moving(light: true), alarmMoving: false) == .still)
        #expect(GPUGuard.Level.still.applied(to: .alarm, alarmMoving: true) == .alarm)
        #expect(GPUGuard.Level.coarse.applied(to: .alarm, alarmMoving: true) == .alarm)
        #expect(GPUGuard.Level.coarse.applied(to: .moving(light: false), alarmMoving: true) == .moving(light: false))
        #expect(GPUGuard.Level.still.applied(to: .still, alarmMoving: true) == .still)
        #expect(GPUGuard.Level.still.applied(to: .hidden, alarmMoving: true) == .hidden)
    }

    @Test func coarsensForCoarseAndStill() {
        #expect(!GPUGuard.Level.full.coarsens)
        #expect(GPUGuard.Level.coarse.coarsens)
        #expect(GPUGuard.Level.still.coarsens)
    }

    // MARK: A glyph scene's first step: half the frames

    @Test func aGuardThatHalvedTheFramesStepsUpWhenTwiceAsManyWouldFit() {
        // 12 frames of 0.64 ms: 2 × (7.68 + 12 × 0.45) = 26.16 ms and a frame under 4 × 0.5 ms, so twice the frames
        // fit; a quarter of the pixels would cost 4 × 7.68 + 5.4 = 36.12 ms, but each frame is over 0.5 ms.
        for (step, comesBack) in [(GPUGuard.FirstStep.halfFrames, true), (.quarterPixels, false)] {
            var rig = Rig(firstStep: step)
            rig.slow(2)
            #expect(rig.guardian.level == .coarse)
            for _ in 0..<GPUGuard.quietSecondsToStepUp { rig.second(frames: 12, ms: 0.64) }
            #expect(rig.guardian.level == (comesBack ? .full : .coarse), "\(step)")
        }
    }

    @Test func aGuardThatHalvedTheFramesStaysDownWhenTwiceAsManyWouldNotFit() {
        // 12 frames of 1.5 ms: 2 × (18 + 12 × 0.45) = 46.8 ms, over the quiet second.
        var rig = Rig(firstStep: .halfFrames)
        rig.slow(2)
        for _ in 0..<(2 * GPUGuard.quietSecondsToStepUp) { #expect(rig.second(frames: 12, ms: 1.5) == .coarse) }
    }
}
