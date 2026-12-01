import CozyCore
import Foundation

/// The sitting that counts, as one command: the app's gates, this checkout's app against another's (by default the
/// main checkout's), and then the cost sitting of a theme against lighthouse. It refuses a Mac that is not quiet at its start,
/// as `gates` and `cost --sitting` do. Before every run it counts whether the run would end after the screen locks; if
/// it would, it asks for a touch, waits for one and then for the Mac to be still again, and goes on.
public enum Sitting {
    /// The longest a case may end after the last input: the screen locks at about ten minutes.
    static let longestSinceInput = 480.0
    /// How long the Mac is to have been still after a touch before the next run starts.
    static let stillAfterTouch = 5.0
    /// The seconds between two readings of the time since input while it waits.
    static let poll = 0.5
    /// The live seconds of each cost run, as `cost --sitting` runs them.
    static let costSeconds = 10.0

    /// How long before the scene would stop a run is to have ended.
    static let beforeTheSceneStops = 60.0

    /// The longest a run may end after the last input: the least of what holds. With the screen's lock on,
    /// `longestSinceInput`; for a run on screen, `beforeTheSceneStops` short of when the scene stops for want of input
    /// in that saving (`MotionPolicy`), whether the lock is on or off; nil when neither holds (off screen, lock off).
    static func limit(lockOff: Bool, saving: String, offScreen: Bool) -> Double? {
        var holding: [Double] = []
        if !lockOff { holding.append(longestSinceInput) }
        if !offScreen {
            let away = saving == "saver" ? MotionPolicy.awayInSaver : MotionPolicy.awayInFull
            holding.append(away - beforeTheSceneStops)
        }
        return holding.min()
    }

    /// Whether a run of `caseSeconds`, started now with the Mac untouched for `idle`, would end past `limit`; a run with
    /// no limit never does.
    static func needsTouch(idle: Double, caseSeconds: Double, limit: Double? = longestSinceInput) -> Bool {
        guard let limit else { return false }
        return idle + caseSeconds > limit
    }

    /// The runs in order, each with its seconds and its limit, walked with the Mac untouched from `idle`: how long the
    /// sitting takes and how many touches it will ask for. A touch leaves the Mac still for `stillAfterTouch`.
    static func plan(runs: [(seconds: Double, limit: Double?)], idle: Double) -> (seconds: Double, touches: Int) {
        var idle = idle, touches = 0, seconds = 0.0
        for run in runs {
            if needsTouch(idle: idle, caseSeconds: run.seconds, limit: run.limit) {
                touches += 1
                idle = stillAfterTouch
            }
            idle += run.seconds
            seconds += run.seconds
        }
        return (seconds, touches)
    }

    /// Whether `status`, what `sysadminctl -screenLock status` printed, says the screen does not lock. It can be read
    /// without root. What cannot be read counts as on: a touch asked for too often costs less than a locked screen.
    static func lockIsOff(status: String?) -> Bool {
        status?.lowercased().contains("screenlock is off") == true
    }

    /// What `sysadminctl -screenLock status` prints, with no input and no password ever given; nil when it cannot be run.
    /// A command that has not ended within `deadline` seconds is terminated and gives nil, which counts as lock on.
    static func lockStatus(
        executable: String = "/usr/sbin/sysadminctl", arguments: [String] = ["-screenLock", "status"], deadline: Double = 5
    ) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        guard (try? process.run()) != nil else { return nil }
        guard ended.wait(timeout: .now() + deadline) == .success else {
            process.terminate()
            return nil
        }
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
    }

    /// The wall clock as the sitting's lines begin with it.
    static func clock(_ date: Date = Date()) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }

    /// The first line after the origin's.
    static func planLine(runs: Int, plan: (seconds: Double, touches: Int)) -> String {
        let touches: String
        switch plan.touches {
        case 0: touches = "it will ask for no touch"
        case 1: touches = "it will ask for a touch once"
        default: touches = "it will ask for a touch \(plan.touches) times"
        }
        return "sitting: \(runs) runs, about \(Int((plan.seconds / 60).rounded(.up))) min, and \(touches)"
    }

    /// Says "touch the mouse or a key", waits until idle falls, then until it has been 5 s; `front` is called between.
    /// A reading under a second is a touch: the readings come every half second, so a touch is never read past one.
    static func waitForTouch(
        idle: () -> Double, limit: Double = longestSinceInput, sleep: (Double) -> Void, say: (String) -> Void,
        front: () -> Void
    ) {
        say(String(format: "sitting: touch the mouse or a key: the next run would end more than %.0f min after the last "
            + "input, and the screen locks or the scene stops by then; it goes on when the Mac has been still for %.0f s "
            + "after it",
            limit / 60, stillAfterTouch))
        while idle() >= 1 { sleep(poll) }
        front()
        while true {
            let still = idle()
            if still >= stillAfterTouch { return }
            sleep(max(poll, stillAfterTouch - still))
        }
    }

    /// The line that says a recipe's start and steps are not part of its cost; nil for a moment that has neither.
    static func passedOver(_ moment: ResolvedMoment) throws -> String? {
        guard try Moments.costOptions(moment).withoutSteps else { return nil }
        return "\(Printable.name(moment.moment.name)): its start and steps are passed over; the cost runs its day, "
            + "weather and place as a shot does"
    }

    /// The checkout the gates run against: `given`, else `main`. Refused when that is this checkout itself, or when no
    /// main checkout was found and none is given.
    static func against(given: URL?, this: URL, main: URL?) throws -> URL {
        let same = { (a: URL, b: URL) in
            a.standardizedFileURL.resolvingSymlinksInPath().path == b.standardizedFileURL.resolvingSymlinksInPath().path
        }
        if let given {
            guard !same(given, this) else {
                throw StudioError("--against \(Printable.quoted(given.path)) is this checkout itself: its app would be "
                    + "measured against itself")
            }
            return given
        }
        guard let main else {
            throw StudioError("this checkout is in no git repository, so there is no main checkout to run the gates "
                + "against: name one with --against <checkout>")
        }
        guard !same(main, this) else {
            throw StudioError("this is the main checkout, and the gates run a checkout's app against the main one's: run "
                + "the sitting from a worktree, or name the other checkout with --against <checkout>")
        }
        return main
    }

    /// The main checkout of the repository `this` is in: the folder above `git rev-parse --git-common-dir`, which a
    /// worktree shares with it. `Quiet.checkoutRoot` gives this checkout, never that one.
    static func mainCheckout(of this: URL) -> URL? {
        Origin.git(["rev-parse", "--path-format=absolute", "--git-common-dir"], in: this)
            .map { URL(fileURLWithPath: $0, isDirectory: true).deletingLastPathComponent().standardizedFileURL }
    }

    /// What the command wrote, as JSON.
    struct Summary: Codable {
        var origin: Origin
        var gates: String
        var cost: String?
        var lines: [String]
    }

    /// The sitting, from this checkout's root (the working directory's): every built-in gate and those of `file`, `runs`
    /// times on each side, into `out`/gates; then each of `moments` for `theme` and Themes/lighthouse in turn, `runs` times,
    /// into `out`/cost. The origin's line is said first, and every run's line as it ends; what it returns is a line a
    /// gate. Exit 1 when the gates stopped on a Mac nobody touched; the cost is then not run.
    public static func run(
        theme: URL, moments: [String], against: URL?, file: URL?, runs: Int, out: URL, flags: [String] = [],
        lockOff: Bool? = nil, say plain: @escaping (String) -> Void = { print($0); fflush(stdout) }
    ) throws -> StudioOutput {
        // Every line, said or kept, begins with the wall clock.
        let stamped = { (line: String) in clock() + " " + line }
        let say = { (line: String) in plain(stamped(line)) }
        // Everything that can be refused is, before anything is built or run.
        guard (1...CostSitting.mostRuns).contains(runs) else {
            throw StudioError("--runs: \(runs) is not a number of runs from 1 to \(CostSitting.mostRuns)")
        }
        guard !moments.isEmpty else { throw StudioError("a sitting needs at least one moment") }
        let this = Quiet.checkoutRoot(from: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        let other = try Self.against(given: against, this: this, main: mainCheckout(of: this))
        guard FileManager.default.fileExists(atPath: other.appendingPathComponent("scripts/bundle.sh").path) else {
            throw StudioError("\(Printable.quoted(other.path)) is not a checkout of cozydev (no scripts/bundle.sh)")
        }
        let cases = try AppGates.known(file: file)
        let wrong = AppGates.problems(cases)
        guard wrong.isEmpty else { throw StudioError("nothing was run:\n" + wrong.map { "  " + $0 }.joined(separator: "\n")) }

        let lighthouse = this.appendingPathComponent("Themes/lighthouse")
        let (_, themeFile, themeScene) = try Studio.theme(theme)
        let (_, _, lighthouseScene) = try Studio.theme(lighthouse)
        let origin = Origin(scenes: [themeScene, lighthouseScene])
        say(origin.line)
        // Whether the screen locks is read, not asked: `sysadminctl -screenLock status` needs no root.
        let lockOff = lockOff ?? lockIsOff(status: lockStatus())
        var lines: [String] = []
        let doc = try Shot.doc(themeFile)
        let resolved: [ResolvedMoment]
        do {
            resolved = try CostSitting.resolve(moments: moments, theme: theme, doc: doc)
        } catch let error as CostSittingError {
            throw StudioError(error.message)
        }
        for each in resolved {
            if let line = try passedOver(each) {
                say(line)
                lines.append(stamped(line))
            }
        }

        // The plan: the gates' runs, then the cost's, walked from how long the Mac has been still now.
        func gateLimit(_ gate: GateCase) -> Double? {
            limit(lockOff: lockOff, saving: gate.saving ?? "full", offScreen: false)
        }
        let costLimit = limit(lockOff: lockOff, saving: "full", offScreen: true)
        var planned: [(seconds: Double, limit: Double?)] = []
        for gate in cases {
            let sides = gate.thisOnly == true ? 1 : 2
            planned += Array(repeating: (seconds: gate.end, limit: gateLimit(gate)), count: sides * runs)
        }
        planned += Array(repeating: (seconds: costSeconds, limit: costLimit), count: resolved.count * runs * 2)
        let walked = plan(runs: planned, idle: Quiet.idleSeconds())
        let planText = planLine(runs: planned.count, plan: walked) + (lockOff ? " (the screen's lock is off)" : "")
        say(planText)
        lines.append(stamped(planText))

        // Before every run: a run that would end past the limit waits for a touch, then for the Mac to be still.
        func touch(_ seconds: Double, limit: Double?, front: () -> Void) {
            guard let limit, needsTouch(idle: Quiet.idleSeconds(), caseSeconds: seconds, limit: limit) else { return }
            waitForTouch(
                idle: { Quiet.idleSeconds() }, limit: limit, sleep: { Thread.sleep(forTimeInterval: $0) }, say: say, front: front)
        }

        // The Mac is asked whether it is quiet before the bundles are built: a build of a minute or more with nobody
        // at the Mac would otherwise put it past `Quiet.longestIdle` and the sitting would refuse itself.
        var early = Quiet.now(checkout: this)
        early.apps += Quiet.now(checkout: other).apps
        guard early.problems.isEmpty else {
            throw StudioError(
                "the Mac is not quiet, nothing was built or measured:\n" + early.problems.map { "  " + $0 }.joined(separator: "\n"))
        }
        // The gates. Both bundles are built first, so the build is over before anything is measured. After it the
        // count before every run stands where the idle rule stood, as it does for the cost below.
        try AppGates.build([this, other]) { say("sitting: building the bundle in \($0.path)") }
        var quiet = Quiet.now(checkout: this)
        quiet.apps += Quiet.now(checkout: other).apps
        quiet.idleSeconds = 0
        let gatesFolder = out.appendingPathComponent("gates")
        let tool = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).standardizedFileURL
        let gates = try AppGates.sitting(
            cases: cases, this: this, against: other, runs: runs, anyway: false, quiet: quiet, out: gatesFolder, flags: flags,
            before: { gate in
                // No app runs between two runs: each run launches its own, which comes to the front as it starts
                // (the app activates itself at launch), so there is no app here to send `front` to.
                touch(gate.end, limit: gateLimit(gate)) { say("sitting: touched; the next run's app should come to the front as it launches, and a run where it did not counts as disturbed") }
            },
            run: AppGates.runner(this: this, folder: gatesFolder, tool: tool, say: say))
        for each in gates.cases {
            func median(_ side: GatesReport.Side?) -> String {
                side.map { $0.median.map { String(format: "%.1f ms/s", $0) } ?? "every run disturbed" } ?? "not run"
            }
            lines.append(stamped("gate \(Printable.name(each.name)): app GPU \(median(each.this)) in \(Printable.name(this.lastPathComponent)), "
                + "\(median(each.against)) in \(Printable.name(other.lastPathComponent))"))
        }
        let gatesFile = gatesFolder.appendingPathComponent("gates.json").path
        if let stopped = gates.stopped {
            lines.append(stamped("sitting: the gates stopped, and the cost was not run: \(stopped)"))
            lines.append(stamped("sitting: wrote \(gatesFile)"))
            return StudioOutput(
                text: lines.joined(separator: "\n"),
                json: try Studio.json(Summary(origin: origin, gates: gatesFile, cost: nil, lines: lines)), exit: 1)
        }

        // The cost. The Mac was quiet at the start, and the time since input is counted before every run instead,
        // so it is not refused for it here; a build or another tool that began since is.
        var costQuiet = Quiet.now(checkout: this)
        costQuiet.idleSeconds = 0
        let costFolder = out.appendingPathComponent("cost")
        let cost: SittingReport
        do {
            cost = try CostSitting.run(
                theme: theme, against: lighthouse, moments: moments, runs: runs, anyway: false, out: costFolder, quiet: costQuiet,
                flags: flags,
                before: {
                    // The cost draws off screen: nothing of it needs to be in front.
                    touch(costSeconds, limit: costLimit) { say("sitting: touched; the cost draws off screen, so nothing needs to be in front") }
                }
            ) { scene, options in
                let report = try Cost.measure(scene: scene, options: options, seconds: costSeconds)
                say(String(format: "%@: %.3f ms/s", Printable.name(scene.lastPathComponent), report.run.live.msPerSecond))
                return report
            }
        } catch let error as CostSittingError {
            throw StudioError("the gates were written to \(gatesFile); the cost: \(error.message)")
        }
        for each in cost.cases {
            lines.append(stamped("\(Printable.name(each.moment)) against lighthouse: median \(String(format: "%.3f", each.median)) of "
                + each.ratios.map { String(format: "%.3f", $0) }.joined(separator: ", ")))
        }
        let costFile = costFolder.appendingPathComponent("sitting.json").path
        lines.append(stamped("sitting: \(cost.machine), \(cost.power)" + (cost.beside.isEmpty ? "" : ", beside: " + cost.beside.joined(separator: ", "))))
        lines.append(stamped("sitting: wrote \(gatesFile) and \(costFile)"))
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Summary(origin: origin, gates: gatesFile, cost: costFile, lines: lines)))
    }
}
