import Foundation
import Testing
@testable import CozyCore

@Suite struct MotionPolicyTests {
    private func inputs(_ change: (inout MotionInputs) -> Void = { _ in }) -> MotionInputs {
        var i = MotionInputs()
        change(&i)
        return i
    }

    @Test func defaultsMove() {
        #expect(MotionPolicy.decide(MotionInputs()) == .moving(light: false))
    }

    @Test func stillAndPauseGiveStill() {
        #expect(MotionPolicy.decide(inputs { $0.motion = .still }) == .still)
        #expect(MotionPolicy.decide(inputs { $0.paused = true }) == .still)
    }

    @Test func invisibleIsHiddenWhatever() {
        #expect(MotionPolicy.decide(inputs { $0.windowVisible = false }) == .hidden)
        #expect(MotionPolicy.decide(inputs { $0.windowVisible = false; $0.motion = .still }) == .hidden)
        #expect(MotionPolicy.decide(inputs { $0.windowVisible = false; $0.paused = true }) == .hidden)
    }

    @Test func saverStopsBehindOnBatteryOrAway() {
        #expect(MotionPolicy.decide(inputs { $0.windowInFront = false }) == .still)
        #expect(MotionPolicy.decide(inputs { $0.onBattery = true }) == .still)
        #expect(MotionPolicy.decide(inputs { $0.idleSeconds = 299 }) == .moving(light: false))
        #expect(MotionPolicy.decide(inputs { $0.idleSeconds = 300 }) == .still)
    }

    @Test func fullMovesBehindAndOnBattery() {
        #expect(MotionPolicy.decide(inputs { $0.saving = .full; $0.windowInFront = false }) == .moving(light: false))
        #expect(MotionPolicy.decide(inputs { $0.saving = .full; $0.onBattery = true }) == .moving(light: true))
        #expect(MotionPolicy.decide(inputs { $0.saving = .full; $0.idleSeconds = 1199 }) == .moving(light: false))
        #expect(MotionPolicy.decide(inputs { $0.saving = .full; $0.idleSeconds = 1200 }) == .still)
    }

    @Test func onlySeriousHeatStops() {
        for saving in SavingMode.allCases {
            #expect(MotionPolicy.decide(inputs { $0.saving = saving; $0.thermal = .fair }) == .moving(light: false))
            #expect(MotionPolicy.decide(inputs { $0.saving = saving; $0.thermal = .serious }) == .still)
            #expect(MotionPolicy.decide(inputs { $0.saving = saving; $0.thermal = .critical }) == .still)
        }
    }

    @Test func lowPowerModeIsStill() {
        for saving in SavingMode.allCases {
            #expect(MotionPolicy.decide(inputs { $0.saving = saving; $0.lowPowerMode = true }) == .still)
        }
    }

    // The alarm: the man's layer may move while the saving mode holds the rest still, and only then.

    @Test func alarmMovesInSaverBehind() {
        #expect(MotionPolicy.decide(inputs { $0.windowInFront = false; $0.alarmMoving = true }) == .alarm)
        #expect(MotionPolicy.decide(inputs { $0.windowInFront = false; $0.alarmMoving = false }) == .still)
    }

    /// The saving mode's stillness gives way to a playing event; the user's own does not.
    @Test func savingHoldsStillButTheAlarmMoves() {
        #expect(MotionPolicy.decide(inputs { $0.saving = .saver; $0.windowInFront = false; $0.alarmMoving = true }) == .alarm)
        #expect(MotionPolicy.decide(inputs { $0.motion = .still; $0.alarmMoving = true }) == .still)
    }

    @Test func alarmMovesOnBatteryAndAway() {
        #expect(MotionPolicy.decide(inputs { $0.onBattery = true; $0.alarmMoving = true }) == .alarm)
        #expect(MotionPolicy.decide(inputs { $0.idleSeconds = 300; $0.alarmMoving = true }) == .alarm)
        #expect(MotionPolicy.decide(inputs { $0.saving = .full; $0.idleSeconds = 1200; $0.alarmMoving = true }) == .alarm)
    }

    @Test func stillStaysStill() {
        for saving in SavingMode.allCases {
            func decide(_ change: (inout MotionInputs) -> Void) -> SceneMotion {
                MotionPolicy.decide(inputs { $0.saving = saving; $0.windowInFront = false; $0.alarmMoving = true; change(&$0) })
            }
            #expect(decide { $0.motion = .still } == .still)
            #expect(decide { $0.paused = true } == .still)
            #expect(decide { $0.thermal = .serious } == .still)
            #expect(decide { $0.lowPowerMode = true } == .still)
        }
    }

    @Test func hiddenStaysHidden() {
        #expect(MotionPolicy.decide(inputs { $0.windowVisible = false; $0.alarmMoving = true }) == .hidden)
    }

    @Test func movingStaysMoving() {
        #expect(MotionPolicy.decide(inputs { $0.alarmMoving = true }) == .moving(light: false))
        #expect(MotionPolicy.decide(inputs { $0.saving = .full; $0.onBattery = true; $0.alarmMoving = true }) == .moving(light: true))
    }

    /// Only a moving scene draws a change of signals by itself; in still and in the alarm (the alarm that ends
    /// with the change too) the view looks at every layer again.
    @Test func onlyMovingMovesEveryLayer() {
        #expect(SceneMotion.moving(light: false).movesEveryLayer)
        #expect(SceneMotion.moving(light: true).movesEveryLayer)
        #expect(!SceneMotion.alarm.movesEveryLayer)
        #expect(!SceneMotion.still.movesEveryLayer)
        #expect(!SceneMotion.hidden.movesEveryLayer)
    }

    @Test func storedMotionWinsOverReduceMotion() {
        #expect(MotionPolicy.motion(stored: nil, reduceMotion: false) == .full)
        #expect(MotionPolicy.motion(stored: nil, reduceMotion: true) == .still)
        #expect(MotionPolicy.motion(stored: "full", reduceMotion: true) == .full)
        #expect(MotionPolicy.motion(stored: "still", reduceMotion: false) == .still)
        #expect(MotionPolicy.motion(stored: "calm", reduceMotion: false) == .full)
        #expect(MotionPolicy.motion(stored: "bogus", reduceMotion: false) == .full)
    }

    @Test func savingDefaultsToSaver() {
        #expect(MotionPolicy.saving(stored: nil) == .saver)
        #expect(MotionPolicy.saving(stored: "full") == .full)
        #expect(MotionPolicy.saving(stored: "bogus") == .saver)
    }

    /// A commit waits for the man only where everyday motion can be counted on to come back: where the window
    /// not being in front is all that keeps the scene from it.
    @Test func everydayCanReturnOnlyWhenTheWindowBeingBehindIsAllThatStopsIt() {
        func canReturn(
            reduceMotion: Bool = false, forced: SceneMotion? = nil, level: GPUGuard.Level = .full,
            _ change: (inout MotionInputs) -> Void = { _ in }
        ) -> Bool {
            MotionPolicy.everydayCanReturn(inputs(change), reduceMotion: reduceMotion, forced: forced, level: level)
        }
        // In front and in everyday motion; behind, hidden or both, and otherwise in everyday motion.
        #expect(canReturn())
        #expect(canReturn { $0.windowInFront = false })
        #expect(canReturn { $0.windowVisible = false })
        #expect(canReturn { $0.windowVisible = false; $0.windowInFront = false })
        // Moving behind and on battery in `full`, the lighter scene included: it is everyday motion now.
        #expect(canReturn { $0.saving = .full; $0.windowInFront = false; $0.onBattery = true })
        // Everything else that holds a scene still, each with the window in front.
        #expect(!canReturn { $0.lowPowerMode = true })
        #expect(!canReturn { $0.thermal = .serious })
        #expect(!canReturn { $0.onBattery = true })
        #expect(!canReturn { $0.idleSeconds = MotionPolicy.awayInSaver })
        #expect(!canReturn { $0.saving = .full; $0.idleSeconds = MotionPolicy.awayInFull })
        #expect(!canReturn { $0.motion = .still })
        #expect(!canReturn { $0.paused = true })
        #expect(!canReturn(reduceMotion: true))
        #expect(!canReturn(forced: .still))
        #expect(!canReturn(level: .still))
        // A moving alarm moves the man alone: that is not everyday motion.
        #expect(!canReturn { $0.onBattery = true; $0.alarmMoving = true })
        // Behind, and something else holds it too.
        #expect(!canReturn { $0.windowInFront = false; $0.lowPowerMode = true })
        #expect(!canReturn { $0.windowVisible = false; $0.thermal = .critical })
        #expect(!canReturn { $0.windowInFront = false; $0.onBattery = true })
        #expect(!canReturn(reduceMotion: true) { $0.windowInFront = false })
        // The remote's motion and the guard's coarse grid leave it everyday.
        #expect(canReturn(forced: .moving(light: true)) { $0.onBattery = true })
        #expect(canReturn(level: .coarse) { $0.windowInFront = false })
    }

    /// A surface outside the terminal follows `full` whatever the saving mode says: the saver a fresh install has
    /// does not hold it still behind another app or on battery.
    @Test func aSurfaceOutsideTheTerminalMovesOnBatteryAndBehindAnotherApp() {
        var inputs = MotionInputs()          // the saver, as a fresh install has it
        inputs.outside = true
        inputs.windowInFront = false
        #expect(MotionPolicy.decide(inputs) == .moving(light: false))
        inputs.onBattery = true
        #expect(MotionPolicy.decide(inputs) == .moving(light: true))
    }

    /// What holds `full` still holds a surface still: twenty minutes away, Low Power Mode and the user's own
    /// still; a moving alarm still moves past the twenty minutes.
    @Test func aSurfaceStandsStillAfterTwentyMinutesAwayInLowPowerModeAndWithMotionStill() {
        var inputs = MotionInputs()
        inputs.outside = true
        inputs.idleSeconds = 20 * 60 - 1
        #expect(MotionPolicy.decide(inputs) == .moving(light: false))
        inputs.idleSeconds = 20 * 60
        #expect(MotionPolicy.decide(inputs) == .still)
        inputs.alarmMoving = true
        #expect(MotionPolicy.decide(inputs) == .alarm)
        var low = MotionInputs(); low.outside = true; low.lowPowerMode = true
        #expect(MotionPolicy.decide(low) == .still)
        var still = MotionInputs(); still.outside = true; still.motion = .still
        #expect(MotionPolicy.decide(still) == .still)
    }

    /// A surface nobody can see draws nothing, as a hidden terminal window does.
    @Test func aSurfaceNobodyCanSeeDrawsNothing() {
        var inputs = MotionInputs()
        inputs.outside = true
        inputs.windowVisible = false
        #expect(MotionPolicy.decide(inputs) == .hidden)
    }
}
