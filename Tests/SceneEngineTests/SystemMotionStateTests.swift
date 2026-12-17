import Foundation
import Testing
import CozyCore
@testable import SceneEngine

/// The settings and the pause key, on a `UserDefaults` suite of its own that
/// each test removes afterwards. The power, heat and Reduce Motion fields are
/// the Mac's own and stay as they are while a test runs.
@MainActor
@Suite(.serialized) struct SystemMotionStateTests {
    /// A fresh suite, the state on it, and a count of `onChange` calls.
    ///
    /// The suite is named by an absolute path in a temporary directory of
    /// its own, so its file never lands in ~/Library/Preferences. A named
    /// suite there leaves an empty plist behind, written by cfprefsd some
    /// time after the test, which `defaults domains` lists and `defaults
    /// delete` will not remove. Key-value observing sees writes to a path
    /// suite, from this process and from `defaults write <path>`, all the same.
    final class Rig {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-motionstate-\(UUID().uuidString)")
        let suite: String
        let defaults: UserDefaults
        let state: SystemMotionState
        var changes = 0
        /// The idle time the state reads, set by the test.
        let idle = IdleClock()

        final class IdleClock {
            var seconds: TimeInterval = 0
        }

        init() throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            suite = directory.appendingPathComponent("settings").path
            defaults = try #require(UserDefaults(suiteName: suite))
            state = SystemMotionState(defaults: defaults, idleSeconds: { [idle] in idle.seconds })
            state.onChange = { [unowned self] in self.changes += 1 }
        }

        /// One idle poll, as the timer makes it, with this idle time.
        func poll(idle seconds: TimeInterval) {
            idle.seconds = seconds
            state.pollIdle()
        }

        /// Runs on every way out of a test, a failed one too.
        deinit {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// Runs `/usr/bin/defaults` with these arguments and waits for it.
    nonisolated static func runDefaults(_ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @Test func storedStillStopsTheScene() throws {
        let rig = try Rig()
        rig.defaults.set("still", forKey: "motion")
        #expect(rig.changes == 1)
        #expect(rig.state.inputs.motion == .still)
    }

    @Test func storedFullSavingIsRead() throws {
        let rig = try Rig()
        #expect(rig.state.inputs.saving == .saver)
        rig.defaults.set("full", forKey: "saving")
        #expect(rig.changes == 1)
        #expect(rig.state.inputs.saving == .full)
    }

    @Test func pausingTellsOnChange() throws {
        let rig = try Rig()
        rig.state.paused = true
        #expect(rig.changes == 1)
        #expect(rig.state.inputs.paused)
        rig.state.paused = true
        #expect(rig.changes == 1)
    }

    @Test func writingTheSameValueAgainChangesNothing() throws {
        let rig = try Rig()
        rig.defaults.set("full", forKey: "saving")
        rig.defaults.set("full", forKey: "saving")
        #expect(rig.changes == 1)
    }

    @Test func theIdlePollTellsOnlyWhenTheThresholdIsCrossed() throws {
        let rig = try Rig()
        // In saver the scene stops after 5 minutes without input.
        rig.poll(idle: 10)
        rig.poll(idle: 299)
        #expect(rig.changes == 0)
        // The policy still reads a fresh idle time.
        #expect(rig.state.inputs.idleSeconds == 299)
        rig.poll(idle: 300)
        #expect(rig.changes == 1)
        rig.poll(idle: 301)
        rig.poll(idle: 900)
        #expect(rig.changes == 1)
        #expect(rig.state.inputs.idleSeconds == 900)
        rig.poll(idle: 0.5)
        #expect(rig.changes == 2)
    }

    @Test func theIdleThresholdFollowsTheSavingMode() throws {
        let rig = try Rig()
        rig.defaults.set("full", forKey: "saving")
        #expect(rig.changes == 1)
        // In full the scene stops after 20 minutes, not 5.
        rig.poll(idle: 300)
        rig.poll(idle: 1199)
        #expect(rig.changes == 1)
        rig.poll(idle: 1200)
        #expect(rig.changes == 2)
    }

    /// Under the saver the user is already away at five minutes; the scenes are told again when twenty pass, since
    /// a surface outside the terminal stops only then.
    @Test func theScenesAreToldWhenTwentyMinutesPassWhileTheSaverIsChosen() throws {
        let rig = try Rig()
        rig.poll(idle: 19 * 60)
        let before = rig.changes
        rig.poll(idle: 20 * 60 + 1)
        #expect(rig.changes == before + 1)
    }

    /// The idle poll feeds `ReturnWatch`: an input twenty minutes after the last one says the user is back, once,
    /// and only after `onChange` has told the scenes they may move again.
    @Test func theIdlePollSaysWhenYouAreBack() throws {
        let rig = try Rig()
        var returns = 0, changesAtReturn: [Int] = []
        rig.state.onReturn = { [unowned rig] in
            returns += 1
            changesAtReturn.append(rig.changes)
        }
        rig.poll(idle: 10)
        rig.poll(idle: 400)
        rig.poll(idle: 3)
        // Away for under seven minutes: the scene stopped and moves again, and there is no welcome.
        #expect(rig.changes == 2 && returns == 0)
        rig.poll(idle: 1300)
        #expect(rig.changes == 3 && returns == 0)
        rig.poll(idle: 1)
        #expect(returns == 1 && changesAtReturn == [4])
        rig.poll(idle: 2)
        rig.poll(idle: 11)
        #expect(returns == 1)
    }

    /// `defaults write` from another process, as a person sets their own `full`.
    @Test func writeFromAnotherProcessArrives() async throws {
        let rig = try Rig()
        #expect(try Self.runDefaults(["write", rig.suite, "saving", "full"]) == 0)

        let deadline = Date().addingTimeInterval(3)
        while rig.changes == 0, Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(rig.changes == 1)
        #expect(rig.state.inputs.saving == .full)
    }
}
