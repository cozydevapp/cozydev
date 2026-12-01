import CoreGraphics
import CozyCore
import Darwin
import Foundation
import IOKit.pwr_mgt
import IOKit.ps

/// What the Mac is doing as a sitting begins: the builds, apps and tools running and how long it has been left
/// alone. A sitting is the measuring ritual, the theme and Lighthouse in turn on a quiet Mac, and a Mac that is not quiet
/// gives numbers that cannot be compared.
public struct Quiet: Equatable {
    /// A Mac left alone longer than this is about to lock its screen, and the scene goes still [verktyg-och-matning].
    public static let longestIdle = 60.0
    /// A process using more than this share of a core when the sitting begins is named beside it.
    static let busyShare = 0.25

    /// Names of compiler and build processes running.
    public var builds: [String]
    /// The cozydev processes started from this checkout.
    public var apps: [String]
    /// Other cozydev-theme processes that are busy: an idle one, such as an MCP server, does not count.
    public var tools: [String]
    public var idleSeconds: Double
    /// Other processes over a quarter of a core as the sitting began, plain names only.
    public var beside: [String]

    public init(builds: [String], apps: [String], tools: [String], idleSeconds: Double, beside: [String] = []) {
        self.builds = builds
        self.apps = apps
        self.tools = tools
        self.idleSeconds = idleSeconds
        self.beside = beside
    }

    /// One line each; empty when the Mac is quiet.
    public var problems: [String] {
        var lines: [String] = []
        for name in builds { lines.append("a build is running: \(Printable.name(name))") }
        for name in apps { lines.append("an app from this checkout is running: \(Printable.name(name))") }
        for name in tools { lines.append("another cozydev-theme is running: \(Printable.name(name))") }
        if idleSeconds > Self.longestIdle {
            lines.append(
                String(format: "the Mac has been left alone for %.0f s, over %.0f: the screen locks at about 10 minutes "
                    + "and the scene goes still at 20; touch it and start within a minute", idleSeconds, Self.longestIdle))
        }
        return lines
    }

    static let buildNames: Set<String> = [
        "swift-build", "swift-frontend", "swift-driver", "swift-test", "swiftc", "swift-package", "swiftpm-testing-helper",
        "xcodebuild", "clang", "clang++", "cc", "ld", "ninja", "make", "cmake", "zig", "cargo", "rustc",
    ]

    /// The folder that holds Package.swift, walking up from `start`; `start` itself when none does.
    public static func checkoutRoot(from start: URL) -> URL {
        var folder = start.standardizedFileURL
        while true {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("Package.swift").path) { return folder }
            let parent = folder.deletingLastPathComponent()
            if parent.path == folder.path { return start.standardizedFileURL }
            folder = parent
        }
    }

    /// One process as the sample saw it.
    struct Sample: Equatable {
        var name: String
        var path: String
        var cpuSeconds: Double
    }

    /// The machine as it is: its processes by `proc_listallpids` and `proc_pidpath`, its idle time from the session's
    /// last input. Two samples of each process's CPU time, half a second apart, name those over a quarter of a core.
    public static func now(checkout: URL) -> Quiet {
        let gap = 0.5
        let first = processes()
        Thread.sleep(forTimeInterval: gap)
        var quiet = read(first: first, second: processes(), me: getpid(), checkout: checkout.standardizedFileURL.path, gap: gap)
        quiet.idleSeconds = idleSeconds()
        return quiet
    }

    /// Seconds since the session's last input of any kind: what the app's motion policy reads as time away.
    public static func idleSeconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Two samples `gap` seconds apart read as a Quiet (its idle time left at 0). A cozydev-theme counts as a tool only
    /// when it used over a quarter of a core between them: every Claude session keeps an idle `cozydev-theme mcp`.
    static func read(first: [pid_t: Sample], second: [pid_t: Sample], me: pid_t, checkout: String, gap: Double) -> Quiet {
        var builds: [String] = [], apps: [String] = [], tools: [String] = [], beside: [String] = []
        for (pid, process) in first.sorted(by: { $0.key < $1.key }) where pid != me {
            if buildNames.contains(process.name) {
                builds.append(process.name)
            } else if process.name == "cozydev", process.path.hasPrefix(checkout + "/") {
                apps.append(process.name)
            }
        }
        for (pid, process) in second.sorted(by: { $0.key < $1.key }) where pid != me {
            guard let before = first[pid], process.name == before.name else { continue }
            guard (process.cpuSeconds - before.cpuSeconds) / gap > busyShare else { continue }
            if process.name == "cozydev-theme" { tools.append(process.name) }
            if Printable.name(process.name) == process.name, !beside.contains(process.name) { beside.append(process.name) }
        }
        return Quiet(builds: builds, apps: apps, tools: tools, idleSeconds: 0, beside: beside)
    }

    private static func processes() -> [pid_t: Sample] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [:] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 32)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard filled > 0 else { return [:] }
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let toSeconds = Double(timebase.numer) / Double(max(timebase.denom, 1)) / 1e9
        var found: [pid_t: Sample] = [:]
        var buffer = [CChar](repeating: 0, count: 4 * 1024)
        for pid in pids.prefix(Int(filled)) where pid > 0 {
            let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
            guard length > 0 else { continue }
            let path = String(cString: buffer)
            found[pid] = Sample(name: (path as NSString).lastPathComponent, path: path, cpuSeconds: cpuSeconds(pid, toSeconds) ?? 0)
        }
        return found
    }

    /// A process's CPU time so far, user and system, in seconds; nil when it cannot be read.
    static func cpuSeconds(pid: pid_t) -> Double? {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return cpuSeconds(pid, Double(timebase.numer) / Double(max(timebase.denom, 1)) / 1e9)
    }

    private static func cpuSeconds(_ pid: pid_t, _ toSeconds: Double) -> Double? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        return Double(info.pti_total_user + info.pti_total_system) * toSeconds
    }

    /// The pids whose executable is named `name`.
    static func pids(named name: String) -> [pid_t] {
        processes().filter { $0.value.name == name }.map(\.key).sorted()
    }
}

/// A sitting's write-up, `sitting.json`.
public struct SittingReport: Codable, Equatable {
    public struct Case: Codable, Equatable {
        public var moment: String
        /// The live ms a second of each run of the theme, and of `against`, in the order they were measured.
        public var theme: [Double]
        public var against: [Double]
        /// Each pair's theme over against.
        public var ratios: [Double]
        public var median: Double

        public init(moment: String, theme: [Double], against: [Double], ratios: [Double], median: Double) {
            self.moment = moment
            self.theme = theme
            self.against = against
            self.ratios = ratios
            self.median = median
        }
    }

    /// The command line as run.
    public var flags: [String]
    /// `hw.model`, and "mains" or "battery <n> %".
    public var machine: String
    public var power: String
    /// Other processes over a quarter of a core when it began, plain names only.
    public var beside: [String]
    /// True when run with --anyway on a Mac that was not quiet: the numbers guide and do not count.
    public var guiding: Bool
    public var cases: [Case]

    public init(flags: [String], machine: String, power: String, beside: [String], guiding: Bool, cases: [Case]) {
        self.flags = flags
        self.machine = machine
        self.power = power
        self.beside = beside
        self.guiding = guiding
        self.cases = cases
    }
}

public struct CostSittingError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// The measuring ritual as one command: each moment for the theme and for `against` in turn, `runs` times, on a Mac
/// that is quiet, the display held awake. `before` is called before every run.
public enum CostSitting {
    public static let defaultRuns = 3
    public static let mostRuns = 9

    public static func run(
        theme: URL, against: URL, moments: [String], runs: Int, anyway: Bool, out: URL, quiet: Quiet,
        flags: [String] = [], before: () throws -> Void = {}, measure: (URL, ShotOptions) throws -> CostReport
    ) throws -> SittingReport {
        guard !moments.isEmpty else { throw CostSittingError("a sitting needs at least one moment") }
        guard (1...mostRuns).contains(runs) else {
            throw CostSittingError("--runs: \(runs) is not a number of runs from 1 to \(mostRuns)")
        }
        // Both scenes are found before the display is held and before anything is measured.
        let here = FileManager.default.currentDirectoryPath
        for scene in [theme, against] where !FileManager.default.fileExists(atPath: scene.path) {
            throw CostSittingError("\(Printable.quoted(scene.path)) does not exist (a relative path is read from \(Printable.quoted(here)))")
        }
        let problems = quiet.problems
        guard problems.isEmpty || anyway else {
            throw CostSittingError(
                "the Mac is not quiet, nothing was measured:\n" + problems.map { "  " + $0 }.joined(separator: "\n")
                    + "\n(--anyway measures it as guiding only)")
        }
        // Each moment's shot is the theme's, for both scenes: the same minute, weather and text edge.
        let file = try Shot.sceneFile(theme)
        let doc = try Shot.doc(file)
        var shots: [(name: String, options: ShotOptions)] = []
        for (name, resolved) in zip(moments, try resolve(moments: moments, theme: theme, doc: doc)) {
            var options = try Moments.costOptions(resolved).options
            // costOptions has set the text edge already, and a reference or sheet shot keeps its own.
            options.everyday = true
            shots.append((name, options))
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        // The display is held awake for the sitting's length: a locked screen stills the scene.
        let awake = DisplayAwake("cozydev-theme cost --sitting")
        defer { awake.release() }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var cases: [SittingReport.Case] = []
        for shot in shots {
            var mine: [Double] = [], theirs: [Double] = []
            for run in 1...runs {
                for (label, scene) in [("theme", theme), ("against", against)] {
                    let name = "\(shot.name)-\(label)-\(run).json"
                    let url = out.appendingPathComponent(name)
                    let report: CostReport
                    do {
                        try before()
                        report = try measure(scene, shot.options)
                        try encoder.encode(report).write(to: url)
                    } catch {
                        throw CostSittingError("run \(run) of \(shot.name) (\(label)) failed: \(error)")
                    }
                    guard FileManager.default.fileExists(atPath: url.path) else {
                        throw CostSittingError("run \(run) of \(shot.name) (\(label)) wrote no \(name)")
                    }
                    if label == "theme" { mine.append(report.run.live.msPerSecond) } else { theirs.append(report.run.live.msPerSecond) }
                }
            }
            let ratios = zip(mine, theirs).map { $1 > 0 ? $0 / $1 : ($0 > 0 ? Double.infinity : 1) }
            cases.append(SittingReport.Case(
                moment: shot.name, theme: mine, against: theirs, ratios: ratios, median: median(ratios)))
        }
        let report = SittingReport(
            flags: flags, machine: machine(), power: power(), beside: quiet.beside.filter { Printable.name($0) == $0 },
            guiding: !problems.isEmpty, cases: cases)
        try encoder.encode(report).write(to: out.appendingPathComponent("sitting.json"))
        return report
    }

    /// Each moment as a sitting accepts it: named plainly, one of the theme's, and not an agent's, which is staged in
    /// the app only. The first that is not is refused.
    static func resolve(moments: [String], theme: URL, doc: SceneDoc) throws -> [ResolvedMoment] {
        try moments.map { name in
            guard Printable.name(name) == name else {
                throw CostSittingError("the moment \(Printable.name(name)) is not named by letters, digits, - and _")
            }
            let resolved: ResolvedMoment
            do {
                resolved = try Moments.resolve(name, theme: theme, doc: doc)
            } catch let error as MomentsError {
                throw CostSittingError(error.message)
            }
            if resolved.moment.isAgents {
                throw CostSittingError("\(Printable.name(name)) is played as an agent: it is staged in the app only")
            }
            return resolved
        }
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    }

    /// `hw.model`.
    static func machine() -> String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "unknown" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return "unknown" }
        return String(cString: bytes)
    }

    /// "mains", or "battery <n> %".
    static func power() -> String {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let kind = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        else { return "unknown" }
        if kind == kIOPSACPowerValue { return "mains" }
        let sources = (IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]) ?? []
        for source in sources {
            if let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                let percent = description[kIOPSCurrentCapacityKey] as? Int
            {
                return "battery \(percent) %"
            }
        }
        return "battery"
    }
}

/// The display held awake, as long as a run of the tool needs the window on screen: a locked screen stills the scene.
/// The cost sitting and the play of an agent's moment take it.
struct DisplayAwake {
    private var assertion = IOPMAssertionID(0)
    private let made: Bool

    init(_ reason: String) {
        var assertion = IOPMAssertionID(0)
        made = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString, &assertion) == kIOReturnSuccess
        self.assertion = assertion
    }

    func release() {
        if made { IOPMAssertionRelease(assertion) }
    }
}
