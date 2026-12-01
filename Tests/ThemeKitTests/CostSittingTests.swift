import CozyCore
import Foundation
import Testing
@testable import ThemeKit

@Suite struct CostSittingTests {
    /// A report whose live run costs `msPerSecond`: a second of frames, no overhead.
    static func report(_ msPerSecond: Double) -> CostReport {
        let run = CostTests.fixture(coarse: false, firstStep: nil)
        var live = run.live
        live.seconds = 1
        live.ms = msPerSecond
        live.overheadMs = 0
        return CostReport(
            width: 960, height: 600,
            run: GridRun(coarse: false, layers: run.layers, compose: run.compose, live: live, ioregMsPerSecond: nil,
                withinBudget: true, firstStep: nil))
    }

    static let quiet = Quiet(builds: [], apps: [], tools: [], idleSeconds: 5)

    /// The theme's first moment, whatever it is called.
    static func moment() throws -> (theme: URL, name: String) {
        let tiny = try BakedTiny.shared.get()
        let doc = try Shot.doc(tiny.file)
        return (tiny.folder, try #require(Moments.all(theme: tiny.folder, doc: doc).first).moment.name)
    }

    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sitting-\(UUID().uuidString)")
        return url
    }

    @Test func aSittingAlternatesTheTwoThemesAndGivesTheMedianOfThePairs() throws {
        let (theme, name) = try Self.moment()
        let other = FileManager.default.temporaryDirectory
        let out = try Self.folder()
        defer { try? FileManager.default.removeItem(at: out) }
        var scenes: [URL] = []
        var given = [22.0, 20, 21, 20, 23, 20]
        let sitting = try CostSitting.run(
            theme: theme, against: other, moments: [name], runs: 3, anyway: false, out: out, quiet: Self.quiet
        ) { scene, options in
            scenes.append(scene)
            #expect(options.everyday, "a sitting measures in everyday motion")
            return Self.report(given.removeFirst())
        }
        #expect(scenes == [theme, other, theme, other, theme, other])
        #expect(sitting.cases.count == 1 && sitting.cases[0].theme == [22, 21, 23] && sitting.cases[0].against == [20, 20, 20])
        #expect(sitting.cases[0].ratios == [1.1, 1.05, 1.15] && sitting.cases[0].median == 1.1)
        #expect(!sitting.guiding)
        let written = try JSONDecoder().decode(SittingReport.self, from: Data(contentsOf: out.appendingPathComponent("sitting.json")))
        #expect(written == sitting)
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("\(name)-against-3.json").path))
    }

    @Test func aBusyMacIsRefusedAndNothingIsMeasured() throws {
        let (theme, name) = try Self.moment()
        let out = try Self.folder()
        let busy = Quiet(builds: ["swift-build"], apps: [], tools: [], idleSeconds: 5)
        var calls = 0
        do {
            _ = try CostSitting.run(
                theme: theme, against: theme, moments: [name], runs: 3, anyway: false, out: out, quiet: busy
            ) { _, _ in
                calls += 1
                return Self.report(1)
            }
            Issue.record("a busy Mac was measured")
        } catch let error as CostSittingError {
            #expect(error.message.contains("swift-build"))
        }
        #expect(calls == 0 && !FileManager.default.fileExists(atPath: out.path))
    }

    @Test func aSittingRunAnywayIsMarkedAsGuiding() throws {
        let (theme, name) = try Self.moment()
        let out = try Self.folder()
        defer { try? FileManager.default.removeItem(at: out) }
        let busy = Quiet(builds: ["swift-build"], apps: [], tools: [], idleSeconds: 5)
        let sitting = try CostSitting.run(
            theme: theme, against: theme, moments: [name], runs: 1, anyway: true, out: out, quiet: busy
        ) { _, _ in Self.report(1) }
        #expect(sitting.guiding)
    }

    @Test func aRunThatWroteNothingStopsTheSitting() throws {
        let (theme, name) = try Self.moment()
        let out = try Self.folder()
        defer { try? FileManager.default.removeItem(at: out) }
        struct Stopped: Error {}
        var calls = 0
        do {
            _ = try CostSitting.run(
                theme: theme, against: theme, moments: [name], runs: 3, anyway: false, out: out, quiet: Self.quiet
            ) { _, _ in
                calls += 1
                if calls == 3 { throw Stopped() }
                return Self.report(1)
            }
            Issue.record("the sitting went on past a failed run")
        } catch let error as CostSittingError {
            #expect(error.message.contains("run 2") && error.message.contains(name), "the third call is the theme's second run")
        }
        #expect(calls == 3 && !FileManager.default.fileExists(atPath: out.appendingPathComponent("sitting.json").path))
    }

    @Test func aMacLeftAloneTooLongIsAProblem() throws {
        #expect(Quiet(builds: [], apps: [], tools: [], idleSeconds: Quiet.longestIdle + 1).problems.count == 1)
        #expect(Quiet(builds: [], apps: [], tools: [], idleSeconds: 1).problems.isEmpty)
        let all = Quiet(builds: ["swiftc"], apps: ["cozydev"], tools: ["cozydev-theme"], idleSeconds: 1)
        #expect(all.problems.count == 3)
    }

    @Test func anIdleToolIsNotAProblemWhileABusyOneIs() {
        func sample(_ cpu: Double) -> Quiet.Sample { Quiet.Sample(name: "cozydev-theme", path: "/x/cozydev-theme", cpuSeconds: cpu) }
        let first: [pid_t: Quiet.Sample] = [10: sample(1), 11: sample(1)]
        // Over half a second, pid 10 used 0.01 s (an MCP server waiting) and pid 11 used 0.4 s.
        let idle = Quiet.read(first: first, second: [10: sample(1.01), 11: sample(1.01)], me: 1, checkout: "/c", gap: 0.5)
        #expect(idle.problems.isEmpty)
        let busy = Quiet.read(first: first, second: [10: sample(1.01), 11: sample(1.4)], me: 1, checkout: "/c", gap: 0.5)
        #expect(busy.tools == ["cozydev-theme"] && busy.problems.count == 1)
    }

    @Test func aPathThatDoesNotExistIsRefusedBeforeAnythingIsMeasured() throws {
        let (theme, name) = try Self.moment()
        var calls = 0
        do {
            _ = try CostSitting.run(
                theme: theme, against: URL(fileURLWithPath: "Themes/nowhere"), moments: [name], runs: 1, anyway: false,
                out: try Self.folder(), quiet: Self.quiet
            ) { _, _ in
                calls += 1
                return Self.report(1)
            }
            Issue.record("a missing --against was accepted")
        } catch let error as CostSittingError {
            #expect(error.message.contains("Themes/nowhere") && error.message.contains(FileManager.default.currentDirectoryPath))
        }
        #expect(calls == 0)
    }

    @Test func theCheckoutIsTheFolderThatHoldsPackageSwiftWhateverFolderItIsAskedFrom() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("root-\(UUID().uuidString)").standardizedFileURL
        let deep = root.appendingPathComponent("Sources/x")
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data().write(to: root.appendingPathComponent("Package.swift"))
        #expect(Quiet.checkoutRoot(from: deep).path == root.path)
    }

    @Test func aCaseThatWouldOutlastTheScreenWaitsForATouch() {
        #expect(Sitting.needsTouch(idle: 70, caseSeconds: 45, limit: 100), "it would end 115 s after the last input")
        #expect(!Sitting.needsTouch(idle: 10, caseSeconds: 45, limit: 100))
        var readings: [Double] = [500, 500, 0.5, 3, 6]
        var events: [String] = []
        Sitting.waitForTouch(
            idle: {
                let reading = readings.removeFirst()
                events.append("idle \(reading)")
                return reading
            },
            sleep: { _ in events.append("sleep") }, say: { events.append("say " + $0) }, front: { events.append("front") })
        #expect(readings.isEmpty, "it returns on the reading of 6 s still, and reads no more")
        #expect(events.filter { $0.hasPrefix("say") }.count == 1 && events.first?.contains("touch the mouse or a key") == true)
        #expect(events.filter { $0 == "front" }.count == 1)
        #expect(events.firstIndex(of: "front") == events.firstIndex(of: "idle 0.5").map { $0 + 1 }, "front comes after the touch")
        #expect(events.last == "idle 6.0")
    }

    @Test func theSittingIsAskedBeforeEveryRunARunAgainToo() throws {
        let (theme, name) = try Self.moment()
        let out = try Self.folder()
        defer { try? FileManager.default.removeItem(at: out) }
        var events: [String] = []
        _ = try CostSitting.run(
            theme: theme, against: theme, moments: [name], runs: 2, anyway: false, out: out.appendingPathComponent("cost"),
            quiet: Self.quiet, before: { events.append("before") }
        ) { _, _ in
            events.append("run")
            return Self.report(1)
        }
        #expect(events == Array(repeating: ["before", "run"], count: 4).flatMap { $0 })

        events = []
        var disturbed = true
        _ = try AppGates.sitting(
            cases: [GateCase.builtIn[0]], this: out, against: nil, runs: 1, anyway: false, quiet: Self.quiet,
            out: out.appendingPathComponent("gates"), idle: { 0 }, before: { events.append("before \($0.name)") }
        ) { _, _ in
            events.append("run")
            defer { disturbed = false }
            return GateRun(appGPU: 1, appCPU: 1, windowServerGPU: 0, sceneGPU: nil, fps: nil, front: [], disturbed: disturbed,
                why: disturbed ? ["another app was in front: Safari"] : [])
        }
        #expect(events == ["before a", "run", "before a", "run"], "the disturbed run is run again, and asked before too")
    }

    @Test func aSittingSaysWhatOfARecipeItSkips() throws {
        let walking = ResolvedMoment(Moment(
            name: "walk", start: .init(place: "pier", pose: "stand"), steps: [.init(at: 2, do: "agents 1")]))
        let line = try #require(try Sitting.passedOver(walking))
        #expect(line.contains("walk") && line.contains("its start and steps are passed over"))
        #expect(try Sitting.passedOver(ResolvedMoment(Moment(name: "noon", at: "2026-10-26T13:00"))) == nil)
    }

    @Test func theMainCheckoutHasNothingToRunAgainstWithoutAnother() throws {
        let main = URL(fileURLWithPath: "/tmp/cozydev"), worktree = URL(fileURLWithPath: "/tmp/cozydev/.claude/worktrees/x")
        #expect(try Sitting.against(given: nil, this: worktree, main: main) == main)
        #expect(throws: StudioError.self) { try Sitting.against(given: nil, this: main, main: main) }
        #expect(throws: StudioError.self) { try Sitting.against(given: worktree, this: worktree, main: main) }
        #expect(try Sitting.against(given: worktree, this: main, main: main) == worktree)
    }

    @Test func theSittingSaysHowManyTouchesItWillAskFor() {
        // Twelve runs of 60 s under one limit: the plan's touches are the times a walk with needsTouch asks.
        let limit = Sitting.longestSinceInput
        let runs = Array(repeating: (seconds: 60.0, limit: Optional(limit)), count: 12)
        var idle = 0.0, asked = 0
        for run in runs {
            if Sitting.needsTouch(idle: idle, caseSeconds: run.seconds, limit: limit) { asked += 1; idle = Sitting.stillAfterTouch }
            idle += run.seconds
        }
        #expect(Sitting.plan(runs: runs, idle: 0).touches == asked && asked > 0)
        #expect(Sitting.plan(runs: runs, idle: 0).seconds == 720)
    }

    @Test func aRunWithNoLimitNeverAsksForATouch() {
        #expect(!Sitting.needsTouch(idle: 10_000, caseSeconds: 10_000, limit: nil))
        let runs = Array(repeating: (seconds: 600.0, limit: Double?.none), count: 5)
        #expect(Sitting.plan(runs: runs, idle: 0).touches == 0)
    }

    @Test func withTheLockOffOnlyTheScenesOwnLimitAsks() throws {
        #expect(Sitting.limit(lockOff: true, saving: "full", offScreen: true) == nil)
        let full = try #require(Sitting.limit(lockOff: true, saving: "full", offScreen: false))
        let saver = try #require(Sitting.limit(lockOff: true, saving: "saver", offScreen: false))
        #expect(full < MotionPolicy.awayInFull && full > Sitting.longestSinceInput && saver < full)
        #expect(Sitting.limit(lockOff: false, saving: "full", offScreen: true) == Sitting.longestSinceInput)
        // With the lock on, a saver's scene still stops before the screen locks.
        #expect(try #require(Sitting.limit(lockOff: false, saving: "saver", offScreen: false)) < Sitting.longestSinceInput)
    }

    @Test func theScreenLocksUnlessTheStatusSaysItIsOff() {
        #expect(Sitting.lockIsOff(status: "screenLock is off"))
        #expect(!Sitting.lockIsOff(status: "2026-11-22 15:36:10.947 sysadminctl[6945:1] screenLock delay is immediate"))
        // What cannot be read counts as on: a touch asked for too often costs less than a locked screen.
        #expect(!Sitting.lockIsOff(status: nil) && !Sitting.lockIsOff(status: ""))
    }

    @Test func aLockReadingThatNeverEndsGivesNilInsteadOfHangingTheSitting() {
        // A command that would run for a minute is given 0.2 s; the test itself ends at once.
        #expect(Sitting.lockStatus(executable: "/bin/sleep", arguments: ["60"], deadline: 0.2) == nil)
        #expect(Sitting.lockStatus(executable: "/bin/echo", arguments: ["screenLock is off"], deadline: 5)?.contains("is off") == true)
    }

    @Test func everyLineOfTheSittingCarriesTheClock() throws {
        let (theme, _) = try Self.moment()
        let other = try Self.folder()
        try FileManager.default.createDirectory(at: other.appendingPathComponent("scripts"), withIntermediateDirectories: true)
        try Data().write(to: other.appendingPathComponent("scripts/bundle.sh"))
        defer { try? FileManager.default.removeItem(at: other) }
        var said: [String] = []
        // A moment the theme has not is refused after the origin's line: the lines said so far are all there is.
        #expect(throws: StudioError.self) {
            try Sitting.run(
                theme: theme, moments: ["no-such-moment"], against: other, file: nil, runs: 1,
                out: try Self.folder(), lockOff: true, say: { said.append($0) })
        }
        #expect(!said.isEmpty)
        for line in said { #expect(line.range(of: #"^\d\d:\d\d:\d\d "#, options: .regularExpression) != nil, "\(line)") }
    }
}
