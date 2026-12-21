import CozyCore
import Darwin
import Foundation

/// One of the app's measuring gates: a launch of cozydev.app on its own state folder, set up as the case says, and a
/// window of seconds in which its GPU and CPU are counted.
public struct GateCase: Codable, Equatable {
    /// Plain, as `Printable.name` allows.
    public var name: String
    public var about: String
    /// COZYDEV_SCENE_DATE.
    public var date: String
    /// COZYDEV_WEATHER.
    public var weather: String?
    /// "<seconds>:<word>", the remote's words at their seconds after launch; any makes the launch COZYDEV_DEV=1.
    public var remote: [String]?
    /// What the tab's player plays from launch, as an agent in the tab would.
    public var agent: [Moment.AgentStep]?
    /// The measured window, seconds after launch.
    public var from: Double
    public var seconds: Double
    /// The app is asked to quit then, and killed at `end` + `AppGates.grace`.
    public var end: Double
    /// Run for this checkout alone: a case another checkout cannot run, such as one that asks for `frames`.
    public var thisOnly: Bool?
    /// A scene file the app is launched on (COZYDEV_THEME): absolute, or from the checkout's root. Nil is the bundle's own.
    public var theme: String?
    /// The saving mode the app is launched in, "full" or "saver"; nil is "full".
    public var saving: String?
    /// More of the app's environment, set last, so it wins over what the other fields set: COZYDEV_DEV for a case
    /// that sends no remote word, COZYDEV_MENU to go full screen.
    public var env: [String: String]?
    /// Another app's window the scene stands beside as a panel: a second cozydev of the same checkout, on a state
    /// folder of its own, whose window the first follows; nil for a case with no panel.
    public var beside: Beside?
    /// A window over the whole screen from `coverFrom` seconds before the measured window to its end, as another app's
    /// window lies over the scene: "blur" (a behind-window visual effect); nil for none (`GateCover`).
    public var cover: String?

    /// The window beside the panel, and how often a second it is resized back and forth through the measured seconds
    /// (nil or 0: it stands still), so the panel's following is measured as a drag would make it. With `panel` false
    /// the measured app is never made its panel: the control a panel is measured against, two apps running in both,
    /// its window resized or moved as the panel's case is, so the difference is the panel's own.
    public struct Beside: Codable, Equatable, Sendable {
        public var resizes: Double?
        public var panel: Bool?
        /// How often a second the window beside is moved there and back through the measured seconds, its size kept.
        public var moves: Double?
        public init(resizes: Double? = nil, panel: Bool? = nil, moves: Double? = nil) {
            self.resizes = resizes
            self.panel = panel
            self.moves = moves
        }
    }

    /// How many seconds before the measured window the cover comes, so WindowServer has settled under it.
    public static let coverFrom = 4.0

    /// One `size` word sent to the window beside, at its second after launch.
    public struct Resize: Equatable, Sendable {
        public var at: Double
        public var word: String
    }

    /// The `size` words the window beside is sent through the measured seconds from `from`: `perSecond` of them a
    /// second, the widths taking turns.
    public static func resizes(from: Double, seconds: Double, perSecond: Double) -> [Resize] {
        guard perSecond > 0, seconds > 0, perSecond.isFinite, seconds.isFinite else { return [] }
        let count = Int((seconds * perSecond).rounded(.down))
        return (0..<count).map { k in
            let (width, height) = k % 2 == 0 ? besideWidths.narrow : besideWidths.wide
            return Resize(at: from + Double(k) / perSecond, word: "size \(width)x\(height)")
        }
    }

    /// The `move` words the window beside is sent through the measured seconds from `from`: `perSecond` of them a
    /// second, `moveBy` points to the left and back, so it ends where it began and never changes size. Leftwards,
    /// because the panel stands right of that window with only a little screen to spare: moved right, the panel no
    /// longer fits there and goes over to the left side, which no title-bar drag along one side does.
    public static func moves(from: Double, seconds: Double, perSecond: Double) -> [Resize] {
        guard perSecond > 0, seconds > 0, perSecond.isFinite, seconds.isFinite else { return [] }
        let count = Int((seconds * perSecond).rounded(.down))
        return (0..<count).map { k in
            Resize(at: from + Double(k) / perSecond, word: "move \(k % 2 == 0 ? -moveBy : moveBy),0")
        }
    }

    /// How far the window beside is moved there and back, in points: the 200 pt a resize's edge goes.
    static let moveBy = 200

    /// The two sizes the window beside takes turns at, in points: a drag of its right edge by 200 pt.
    static let besideWidths = (narrow: (760, 600), wide: (960, 600))

    public init(
        name: String, about: String, date: String, weather: String? = nil, remote: [String]? = nil,
        agent: [Moment.AgentStep]? = nil, from: Double, seconds: Double, end: Double, thisOnly: Bool? = nil,
        theme: String? = nil, saving: String? = nil, env: [String: String]? = nil, beside: Beside? = nil,
        cover: String? = nil
    ) {
        self.name = name
        self.about = about
        self.date = date
        self.weather = weather
        self.remote = remote
        self.agent = agent
        self.from = from
        self.seconds = seconds
        self.end = end
        self.thisOnly = thisOnly
        self.theme = theme
        self.saving = saving
        self.env = env
        self.beside = beside
        self.cover = cover
    }

    /// (a) and (d0), as the follow-up pass's gates.sh and tab.py ran them.
    public static let builtIn: [GateCase] = [
        GateCase(
            name: "a", about: "a resting tab in front at night", date: "2026-11-07T20:00:00+01:00",
            agent: [.init(at: 1, report: "state=idle:app=claude-code"), .init(at: 1, hook: "SessionStart")],
            from: 3, seconds: 8, end: 14),
        GateCase(
            name: "d0", about: "a day with nothing of his own", date: "2026-11-07T13:00:00+01:00", weather: "0,15,2,10",
            remote: ["5:agents 0"], from: 5, seconds: 8, end: 16),
    ]
}

/// What one run measured over its window.
public struct GateRun: Codable, Equatable {
    /// ms a second: ioreg's accumulatedGPUTime of the app's pid over the window.
    public var appGPU: Double
    /// Percent of a core.
    public var appCPU: Double
    public var windowServerGPU: Double
    /// The median of the scene stats' gpu_ms over the window, as run.py's summarize; nil when it wrote none.
    public var sceneGPU: Double?
    /// The median of the scene stats' frames a second over the window.
    public var fps: Double?
    /// `lsappinfo front`'s name at the window's start and end.
    public var front: [String]
    /// Another app was in front at either end, the scene went still or wrote no stats, or a remote word was not ok.
    public var disturbed: Bool
    /// Why it was disturbed: another app in front, a scene that went still or wrote no stats, a remote word not ok.
    public var why: [String]

    public init(
        appGPU: Double, appCPU: Double, windowServerGPU: Double, sceneGPU: Double?, fps: Double?, front: [String], disturbed: Bool,
        why: [String] = []
    ) {
        self.why = why
        self.appGPU = appGPU
        self.appCPU = appCPU
        self.windowServerGPU = windowServerGPU
        self.sceneGPU = sceneGPU
        self.fps = fps
        self.front = front
        self.disturbed = disturbed
    }
}

/// A sitting of gates, `gates.json`.
public struct GatesReport: Codable, Equatable {
    /// The runs of one checkout, and the medians of the undisturbed ones: app GPU, and (nil in a report written
    /// before they were kept) app CPU and WindowServer's GPU.
    public struct Side: Codable, Equatable {
        public var runs: [GateRun]
        public var median: Double?
        public var cpuMedian: Double? = nil
        public var windowServerMedian: Double? = nil
    }
    public struct Case: Codable, Equatable { public var name: String; public var this: Side; public var against: Side? }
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
    /// Why the sitting ended before its last run: a run whose scene went still on a Mac nobody had touched for
    /// longer than the app's limit, which every run after it would repeat. Nil for a sitting run to its end.
    public var stopped: String? = nil
}


/// The app's measuring gates as one command: each case launched on this checkout's cozydev.app and on another's in
/// turn, in one sitting, on a quiet Mac with the display held awake.
public enum AppGates {
    /// Seconds after `end` that an app which has not quit is killed.
    public static let grace = 30.0
    /// The longest a case may run, launch to `end`.
    public static let longestCase = 600.0

    /// GPU nanoseconds per pid from `ioreg -l -w0 -r -c AGXDeviceUserClient`'s text, as run.py read it: each block's
    /// "IOUserClientCreator" = "pid <n>, …" and the sum of its "accumulatedGPUTime"=<n>.
    public static func gpu(ioreg text: String) -> [Int32: UInt64] {
        let creator = #/"IOUserClientCreator" = "pid (\d+),/#
        let time = #/"accumulatedGPUTime"=(\d+)/#
        var found: [Int32: UInt64] = [:]
        for block in text.split(separator: "+-o AGXDeviceUserClient", omittingEmptySubsequences: false).dropFirst() {
            guard let match = block.firstMatch(of: creator), let pid = Int32(match.1) else { continue }
            let sum = block.matches(of: time).reduce(UInt64(0)) { $0 + (UInt64($1.1) ?? 0) }
            found[pid, default: 0] += sum
        }
        return found
    }

    /// Each case's problems, one line each, before anything runs: its name, its window, its date and weather, every
    /// remote word through RemoteCommand.parse and every agent step through the moments' lint.
    public static func problems(_ cases: [GateCase]) -> [String] {
        var lines: [String] = []
        if cases.isEmpty { lines.append("no case to run") }
        var names: Set<String> = []
        for gate in cases {
            let name = Printable.name(gate.name)
            guard name == gate.name else {
                lines.append("the case \(name) is not named by letters, digits, - and _")
                continue
            }
            if !names.insert(gate.name).inserted { lines.append("the case \(name) is given twice") }
            if !(gate.end > 0 && gate.end <= longestCase) {
                lines.append("\(name): end is not above 0 and at most \(Moments.plain(longestCase)) s")
            }
            if !(gate.from >= 0 && gate.seconds > 0 && gate.from + gate.seconds <= gate.end) {
                lines.append("\(name): the window from \(Moments.plain(gate.from)) for \(Moments.plain(gate.seconds)) s "
                    + "does not lie between launch and end")
            }
            if ISO8601DateFormatter().date(from: gate.date) == nil {
                lines.append("\(name): date \(Printable.quoted(gate.date)) is not like 2026-11-07T20:00:00+01:00")
            }
            if let weather = gate.weather, WorldFeedParsing.weatherOverride(weather) == nil {
                lines.append("\(name): weather \(Printable.quoted(weather)) is not code,°C,wind,cover")
            }
            for item in gate.remote ?? [] {
                let parts = item.split(separator: ":", maxSplits: 1).map(String.init)
                guard parts.count == 2, let at = Double(parts[0]), at.isFinite, at >= 0, at <= gate.end else {
                    lines.append("\(name): remote \(Printable.quoted(item)) is not <seconds>:<word> within the case")
                    continue
                }
                do {
                    _ = try RemoteCommand.parse(parts[1])
                } catch {
                    lines.append("\(name): remote \(Printable.quoted(item)): \(Printable.quoted("\(error)"))")
                }
            }
            if let saving = gate.saving, !["full", "saver"].contains(saving) {
                lines.append("\(name): saving \(Printable.quoted(saving)) is not full or saver")
            }
            for line in Moments.agentProblems(gate.agent ?? []) { lines.append("\(name): agent \(line)") }
            if let resizes = gate.beside?.resizes, !(resizes.isFinite && resizes >= 0 && resizes <= 60) {
                lines.append("\(name): beside's resizes \(Moments.plain(resizes)) is not 0 to 60 a second")
            }
            if let moves = gate.beside?.moves, !(moves.isFinite && moves >= 0 && moves <= 60) {
                lines.append("\(name): beside's moves \(Moments.plain(moves)) is not 0 to 60 a second")
            }
            if (gate.beside?.resizes ?? 0) > 0, (gate.beside?.moves ?? 0) > 0 {
                lines.append("\(name): beside moves and resizes its window, so neither is measured alone")
            }
            if let cover = gate.cover {
                if !GateCover.modes.contains(cover) {
                    lines.append("\(name): cover \(Printable.quoted(cover)) is not blur")
                } else if gate.from < GateCase.coverFrom {
                    lines.append("\(name): a cover needs \(Moments.plain(GateCase.coverFrom)) s before the measured window")
                }
            }
        }
        return lines
    }

    /// One line for each case whose `theme` names a file that is not there, as `launchSettings` resolves it against
    /// `checkout`: launched, the app would show plain ink and the case would measure nothing.
    public static func missingThemes(_ cases: [GateCase], checkout: URL) -> [String] {
        cases.compactMap { gate in
            guard let theme = gate.theme else { return nil }
            let file = URL(fileURLWithPath: theme, relativeTo: checkout).standardizedFileURL
            guard !FileManager.default.fileExists(atPath: file.path) else { return nil }
            var line = "\(Printable.name(gate.name)): the theme file \(Printable.quoted(file.path)) is not there"
            let folder = file.deletingLastPathComponent()
            if file.lastPathComponent.hasSuffix(".scene.bin"), GlyphBake.isGlyphs(folder: folder) {
                line += "; bake it first: scripts/theme bake \(folder.path)"
            }
            return line
        }
    }

    /// One line for each case whose glyph file, there as `launchSettings` resolves it against `checkout`, is not the
    /// whole of its folder as it is: a file that lacks a form the source declares (a case of the screen would measure
    /// the strip), or whose map was not written for it or names other sources than the folder's, by name and SHA-256.
    /// The forms declared are the bake's first run's (`GlyphBake.declaredForms`), made once a folder; `running` is told
    /// the folder before that run is made rather than fetched. Without `judgingForms` (another checkout's files, whose
    /// source would run on this checkout's engine) a file is judged by its map and sources alone. Each line names the
    /// case, what is wrong and the bake that makes the file whole.
    public static func unfitThemes(
        _ cases: [GateCase], checkout: URL, judgingForms: Bool = true, running: (URL) -> Void = { _ in }
    ) -> [String] {
        var found: [URL: String?] = [:]
        return cases.compactMap { gate in
            guard let theme = gate.theme, theme.hasSuffix(".scene.bin") else { return nil }
            let file = URL(fileURLWithPath: theme, relativeTo: checkout).standardizedFileURL
            let folder = file.deletingLastPathComponent()
            guard FileManager.default.fileExists(atPath: file.path), GlyphBake.isGlyphs(folder: folder) else { return nil }
            let why: String?
            if let known = found[file] {
                why = known
            } else {
                why = unfit(file, folder: folder, judgingForms: judgingForms) { running(folder) }
                found[file] = why
            }
            return why.map {
                "\(Printable.name(gate.name)): the glyph file \(Printable.quoted(file.path)) \($0); "
                    + "bake it whole: scripts/theme bake \(folder.path)"
            }
        }
    }

    /// What makes `file` unfit for its folder, or nil when it is the whole of it. Its map is read first, so a file baked
    /// from other sources is refused without running the source; the forms are asked only of a file whose map is the
    /// folder's, whose bake's first run the run cache then holds when the file was baked with it.
    private static func unfit(_ file: URL, folder: URL, judgingForms: Bool, running: () -> Void) -> String? {
        let map: SourceMap
        do {
            map = try SourceMap.read(forScene: file)
        } catch {
            return "has no map of its own: \(error)"
        }
        let names: [String]
        do {
            names = try Bake.sourceNames(in: folder)
        } catch {
            return "cannot be judged, as the folder's sources cannot be read: \(error)"
        }
        // A source the map does not name, names with another SHA-256 or that cannot be read differs, as does one the
        // map names that the folder no longer has.
        let baked = Dictionary(map.sources.map { ($0.name, $0.sha256) }, uniquingKeysWith: { first, _ in first })
        var differ = names.filter { name in
            guard let url = try? Bake.source(name, in: folder),
                let data = try? Bake.readData(url, cap: Bake.Caps.sourceBytes, label: name)
            else { return true }
            return baked[name] != SourceMap.digest(data)
        }
        differ += map.sources.map(\.name).filter { !names.contains($0) }
        guard differ.isEmpty else {
            return "was baked from other sources than the folder's (" + differ.joined(separator: ", ") + " differ)"
        }
        guard judgingForms else { return nil }
        let held: [GlyphForm]
        do {
            held = try GlyphFile.forms(of: Data(contentsOf: file))
        } catch {
            return "cannot be read: \(error)"
        }
        let declared: [String]
        do {
            declared = try GlyphBake.declaredForms(folder: folder, unfetched: running)
        } catch {
            return "cannot be judged, as its source does not run: \(error)"
        }
        let lacking = declared.filter { form in !held.contains { $0.rawValue == form } }
        if !lacking.isEmpty {
            return "lacks the " + lacking.joined(separator: " and ") + " form its source declares"
        }
        return nil
    }

    /// Checks every case before anything runs, refuses a Mac that is not quiet unless `anyway`, then runs each case
    /// `runs` times, this checkout then the other, alternating; a disturbed run is run once more, and both are kept,
    /// the disturbed one out of the median. A run whose scene went still while `idle` (seconds since the Mac's last
    /// input, read as it comes back) was past the limit ends the sitting: `stopped` says why, and the runs so far are
    /// kept. `before` is called before every run, a run again too, with the case it is about to run. Writes gates.json
    /// and gates.txt into `out`.
    public static func sitting(
        cases: [GateCase], this: URL, against: URL?, runs: Int, anyway: Bool, quiet: Quiet, out: URL, flags: [String] = [],
        idle: () -> Double = { Quiet.idleSeconds() }, before: (GateCase) throws -> Void = { _ in },
        run: (GateCase, URL) throws -> GateRun
    ) throws -> GatesReport {
        guard (1...CostSitting.mostRuns).contains(runs) else {
            throw StudioError("--runs: \(runs) is not a number of runs from 1 to \(CostSitting.mostRuns)")
        }
        let wrong = problems(cases)
        guard wrong.isEmpty else {
            throw StudioError("nothing was run:\n" + wrong.map { "  " + $0 }.joined(separator: "\n"))
        }
        let notQuiet = quiet.problems
        guard notQuiet.isEmpty || anyway else {
            throw StudioError(
                "the Mac is not quiet, nothing was measured:\n" + notQuiet.map { "  " + $0 }.joined(separator: "\n")
                    + "\n(--anyway measures it as guiding only)")
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        // The display is held awake for the sitting's length: a locked screen stills the scene.
        let awake = DisplayAwake("cozydev-theme gates")
        defer { awake.release() }

        var done: [GatesReport.Case] = []
        var stopped: String?
        // Every case's runs on each of its sides are known from the start; a disturbed run run again adds one.
        let progress = RexProgress.current
        var planned = cases.reduce(0) { $0 + runs * (($1.thisOnly == true || against == nil) ? 1 : 2) }
        progress?.found(planned)
        cases: for gate in cases {
            let sides = [this] + (gate.thisOnly == true ? [] : against.map { [$0] } ?? [])
            var measured = Array(repeating: [GateRun](), count: sides.count)
            let side = { (runs: [GateRun]) in Self.side(runs) }
            let measuredCase = { GatesReport.Case(name: gate.name, this: side(measured[0]), against: sides.count > 1 ? side(measured[1]) : nil) }
            for number in 1...runs {
                for (index, checkout) in sides.enumerated() {
                    let label = index == 0 ? "this" : "against"
                    do {
                        try before(gate)
                        var result = try run(gate, checkout)
                        measured[index].append(result)
                        progress?.step()
                        if let reason = untouched(result, idle: idle) {
                            stopped = "run \(number) of \(gate.name) (\(label)): \(reason)"
                        } else if result.disturbed {
                            planned += 1
                            progress?.found(planned)
                            try before(gate)
                            result = try run(gate, checkout)
                            measured[index].append(result)
                            progress?.step()
                            if let reason = untouched(result, idle: idle) {
                                stopped = "run \(number) of \(gate.name) (\(label)), run again: \(reason)"
                            } else if let reason = result.why.first(where: { $0.hasPrefix(noRegistryNumber) }) {
                                stopped = "run \(number) of \(gate.name) (\(label)), run again: \(reason)"
                            }
                        }
                    } catch {
                        throw StudioError("run \(number) of \(gate.name) (\(label)) failed: \(error)")
                    }
                    if stopped != nil {
                        done.append(measuredCase())
                        break cases
                    }
                }
            }
            done.append(measuredCase())
        }
        let report = GatesReport(
            flags: flags, machine: CostSitting.machine(), power: CostSitting.power(),
            beside: quiet.beside.filter { Printable.name($0) == $0 }, guiding: !notQuiet.isEmpty, cases: done,
            stopped: stopped)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: out.appendingPathComponent("gates.json"))
        try Data(table(report).utf8).write(to: out.appendingPathComponent("gates.txt"))
        return report
    }

    /// What a run says when its scene stopped redrawing. `summarize` writes it and `untouched` reads it, from here,
    /// so a rewording cannot part the two.
    static let wentStill = "the scene went still"
    /// Why a window in which the moving scene drew no frame at all measures nothing.
    static let drewNothing = "the scene drew no frame in most of the measured seconds"
    /// Why a window with seconds missing from its stats measures what was not drawn: hidden for a while.
    static let statsGap = "the scene wrote no stats for seconds (its window was hidden)"

    /// What a run says when the registry had no GPU time for the app's own process, before or after the window. The
    /// run writes it (with the pid after it) and the sitting's stop reads it by this start, so a rewording cannot
    /// part the two.
    static let noRegistryNumber = "the registry has no GPU time for the app's process"

    /// GPU milliseconds per second of one process over a window, from the registry's counters (nanoseconds) read
    /// before and after it. Nil when there is no pid, either reading has no entry for it, or the counter went
    /// backwards: a missing number is not 0 ms/s.
    static func gpuPerSecond(pid: Int32?, before: [Int32: UInt64], after: [Int32: UInt64], span: Double) -> Double? {
        guard let pid, let b = before[pid], let a = after[pid], a >= b else { return nil }
        return Double(a - b) / span / 1e6
    }

    /// Why a run that went still cannot be run again to any use: the Mac had been untouched past the limit of the
    /// saving mode the gates launch in (`full`), and the scene stands still until someone touches it. Nil for a run
    /// that did not go still, or went still on a Mac in use.
    static func untouched(_ run: GateRun, idle: () -> Double) -> String? {
        guard run.why.contains(wentStill) else { return nil }
        let seconds = idle()
        guard seconds >= MotionPolicy.awayInFull else { return nil }
        return "the scene went still with the Mac untouched for \(Int(seconds / 60)) min; it stands still until "
            + "someone touches it, so nothing more was run"
    }

    /// A checkout's runs and their medians over the undisturbed ones.
    static func side(_ runs: [GateRun]) -> GatesReport.Side {
        // A missing CPU or WindowServer reading is written as 0 in an undisturbed run (`measure`): it is no reading,
        // and stays out of its median.
        let kept = runs.filter { !$0.disturbed }
        func of(_ values: [Double]) -> Double? {
            let read = values.filter { $0 > 0 }
            return read.isEmpty ? nil : CostSitting.median(read)
        }
        return GatesReport.Side(runs: runs, median: median(runs), cpuMedian: of(kept.map(\.appCPU)),
            windowServerMedian: of(kept.map(\.windowServerGPU)))
    }

    /// The cases with a side whose every run was disturbed, so that it has no median: the sitting measured nothing
    /// there, and the command says so after writing its report.
    public static func unmeasured(_ report: GatesReport) -> [String] {
        report.cases.filter { each in ([each.this] + (each.against.map { [$0] } ?? [])).contains { $0.median == nil } }
            .map(\.name)
    }

    /// The cases with a side that has an app GPU median but no CPU or WindowServer reading in any undisturbed run:
    /// the drag's cost is read in WindowServer and the swarm's in the app's CPU, so such a sitting did not measure
    /// what the pass asks of it, and the command fails after its report as it does for a case without a median.
    public static func unread(_ report: GatesReport) -> [String] {
        report.cases.filter { each in
            ([each.this] + (each.against.map { [$0] } ?? [])).contains {
                $0.median != nil && ($0.cpuMedian == nil || $0.windowServerMedian == nil)
            }
        }.map(\.name)
    }

    /// The median of the undisturbed runs' app GPU; nil when every run was disturbed.
    static func median(_ runs: [GateRun]) -> Double? {
        let values = runs.filter { !$0.disturbed }.map(\.appGPU)
        return values.isEmpty ? nil : CostSitting.median(values)
    }

    /// The sitting as text: the machine, power, flags and what ran beside, then per case each side's runs and median.
    public static func table(_ report: GatesReport) -> String {
        func number(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "-" }
        var lines = ["gates: \(report.machine), \(report.power)" + (report.guiding ? ", guiding only (not quiet)" : "")]
        if !report.flags.isEmpty { lines.append("flags: " + report.flags.map(Printable.quoted).joined(separator: " ")) }
        lines.append("beside: " + (report.beside.isEmpty ? "nothing over a quarter of a core" : report.beside.joined(separator: ", ")))
        if let stopped = report.stopped { lines.append("stopped: " + stopped) }
        for each in report.cases {
            lines.append("")
            lines.append(Printable.name(each.name))
            for (label, side) in [("this", each.this)] + (each.against.map { [("against", $0)] } ?? []) {
                for (index, run) in side.runs.enumerated() {
                    let scene = run.sceneGPU.map { "scene \(number($0)) ms/s at \(number(run.fps)) fps" } ?? "no scene stats"
                    let front = run.front.map(Printable.name).joined(separator: "/")
                    lines.append("  \(label.padding(toLength: 8, withPad: " ", startingAt: 0)) run \(index + 1): app GPU "
                        + "\(number(run.appGPU)) ms/s, CPU \(number(run.appCPU)) %, WindowServer GPU \(number(run.windowServerGPU)) ms/s, "
                        + scene + ", front \(front)" + (run.disturbed ? " (disturbed, out of the median: "
                            + (run.why.isEmpty ? "another app was in front" : run.why.joined(separator: "; ")) + ")" : ""))
                }
                // A median read in fewer runs than were undisturbed says how many it rests on.
                let kept = side.runs.filter { !$0.disturbed }
                let fewer = [("CPU", kept.filter { $0.appCPU > 0 }.count), ("WindowServer", kept.filter { $0.windowServerGPU > 0 }.count)]
                    .filter { $0.1 < kept.count }.map { "\($0.0) read in \($0.1) of \(kept.count) undisturbed runs" }
                lines.append("  \(label.padding(toLength: 8, withPad: " ", startingAt: 0)) median app GPU \(number(side.median)) ms/s, "
                    + "CPU \(number(side.cpuMedian)) %, WindowServer GPU \(number(side.windowServerMedian)) ms/s"
                    + fewer.map { "; " + $0 }.joined())
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The built-in cases and then a pass's own from `file`, a list of GateCases. A case of the file named like one
    /// already known would be shadowed by it, and measured as the other: such a file is refused.
    public static func known(file: URL?) throws -> [GateCase] {
        var known = GateCase.builtIn
        guard let file else { return known }
        let own: [GateCase]
        do {
            own = try JSONDecoder().decode([GateCase].self, from: Data(contentsOf: file))
        } catch {
            throw StudioError("\(Printable.quoted(file.path)) is not a list of cases: \(Printable.quoted("\(error)"))")
        }
        for clash in own.map(\.name) where known.contains(where: { $0.name == clash }) || own.filter({ $0.name == clash }).count > 1 {
            throw StudioError("\(Printable.quoted(file.path)) names case \(Printable.name(clash)) twice or as a built-in one")
        }
        known += own
        return known
    }

    /// The run a sitting of gates is given on the Mac: `measure` into `folder`/<case>-<this|against>-<n>, a line said as
    /// each ends, and a pause of 3 s after it, as gates.sh kept, so one app is gone before the next starts.
    public static func runner(
        this: URL, folder: URL, tool: URL, say: @escaping (String) -> Void
    ) -> (GateCase, URL) throws -> GateRun {
        var counts: [String: Int] = [:]
        return { gate, checkout in
            let label = "\(gate.name)-\(checkout == this ? "this" : "against")"
            counts[label, default: 0] += 1
            let run = try measure(gate, checkout: checkout, tool: tool, folder: folder.appendingPathComponent("\(label)-\(counts[label]!)"))
            say("\(label) \(counts[label]!): app GPU \(String(format: "%.1f", run.appGPU)) ms/s"
                + (run.disturbed ? " (disturbed: \(run.why.joined(separator: "; ")))" : ""))
            Thread.sleep(forTimeInterval: 3)
            return run
        }
    }

    /// Each checkout's bundle built by its scripts/bundle.sh when it is older than its sources (AppLaunch.isStale).
    public static func build(_ checkouts: [URL], saying say: (URL) -> Void) throws {
        for checkout in checkouts where AppLaunch.isStale(checkout: checkout) {
            say(checkout)
            try AppCommands.rebuild(checkout, for: "gates")
        }
    }

    // MARK: - One run on the Mac

    /// What the case sets in the app's environment besides its state folder and stats files, and the saving mode it is
    /// launched in: the date, the weather, COZYDEV_DEV when it sends remote words, stands beside a window or names a glyph file, COZYDEV_THEME when it names a
    /// theme (an absolute path, or from the checkout's root), and last its env, which wins over all of these. The per-pass timer
    /// stays off, so a cost run is measured as the runs before it were; a case that wants each pass's time asks for it
    /// in its env with COZYDEV_PASS_STATS=1. A saving that is neither "full" nor "saver" is refused.
    public static func launchSettings(for gate: GateCase, checkout: URL) throws -> (set: [String: String], saving: String) {
        let saving = gate.saving ?? "full"
        guard ["full", "saver"].contains(saving) else {
            throw StudioError("\(Printable.name(gate.name)): saving \(Printable.quoted(saving)) is not full or saver")
        }
        var set = ["COZYDEV_WORLD": "offline", "COZYDEV_SCENE_DATE": gate.date]
        if let weather = gate.weather { set["COZYDEV_WEATHER"] = weather }
        if let theme = gate.theme {
            let file = URL(fileURLWithPath: theme, relativeTo: checkout).standardizedFileURL
            set["COZYDEV_THEME"] = file.path
            // The app shows a glyph file only with the developer's switch (SceneFile), told by its first bytes.
            if let head = PlainFile.head(file, count: GlyphFile.magic.count, followsLinks: true), GlyphFile.isGlyphFile(head) {
                set["COZYDEV_DEV"] = "1"
            }
        }
        if (gate.remote ?? []).contains(where: { item in
            let parts = item.split(separator: ":", maxSplits: 1)
            return parts.count == 2 && Double(parts[0]) != nil
        }) || gate.beside != nil { set["COZYDEV_DEV"] = "1" }
        for (key, value) in gate.env ?? [:] { set[key] = value }
        return (set, saving)
    }

    /// One run of `gate` on `checkout`'s bundle: a fresh state folder, the app launched through AppLaunch with the
    /// case's date, weather and stats files in `folder`, the tab's player given the case's agent steps from launch, the
    /// remote's words sent at their seconds, the app's and WindowServer's GPU and the app's CPU counted over the window,
    /// the app asked to quit at `end` (SIGTERM) and killed at `end` + `grace`. `tool` is this cozydev-theme, the tab's
    /// player. Writes scene.jsonl, agents.json, remote.txt, app.log and run.json into `folder`.
    public static func measure(_ gate: GateCase, checkout: URL, tool: URL, folder: URL) throws -> GateRun {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let binary = AppLaunch.binary(in: checkout)
        let state = try AppFolder(name: "gate-" + String(UUID().uuidString.lowercased().prefix(8)))
        defer { try? manager.removeItem(at: state.url) }
        let stats = folder.appendingPathComponent("scene.jsonl"), agents = folder.appendingPathComponent("agents.json")
        try? manager.removeItem(at: stats)
        var (set, saving) = try launchSettings(for: gate, checkout: checkout)
        set["COZYDEV_STATE_DIR"] = state.url.path
        set["COZYDEV_SCENE_STATS"] = stats.path
        set["COZYDEV_AGENT_STATS"] = agents.path
        let words = (gate.remote ?? []).compactMap { item -> (at: Double, word: String)? in
            let parts = item.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let at = Double(parts[0]) else { return nil }
            return (at, parts[1])
        }.sorted { $0.at < $1.at }
        let environment = AppLaunch.environment(base: ProcessInfo.processInfo.environment, set: set)

        // The window beside a panel: a second app of the same checkout on a state folder of its own, started first so
        // that its own start is over before the measured app's, and stopped at the case's end.
        var beside: (pid: Int32, folder: AppFolder)?
        if gate.beside != nil {
            let folder = try AppFolder(name: "gate-" + String(UUID().uuidString.lowercased().prefix(8)))
            let environment = AppCommands.environment(state: folder.url.path, scene: nil, cut: false)
            let pid = try AppLaunch.launch(
                binary: binary, state: folder.url, environment: environment,
                tabProgram: [tool.path, "player", folder.url.path], saving: "full", size: besideSize,
                extraArguments: ["--quit-after-last-window-closed=true"])
            beside = (pid, folder)
            do {
                try AppLaunch.waitForSocket(folder.socket, seconds: 20)
            } catch {
                stopBeside(pid, folder: folder)
                throw StudioError("the window beside did not start: \(error)")
            }
        }
        defer { if let beside { stopBeside(beside.pid, folder: beside.folder) } }

        // The play is written before the launch, from the launch's instant, so the player takes it as it starts.
        let launched = Date()
        if let steps = gate.agent, !steps.isEmpty {
            let play = Play(session: UUID().uuidString, restarted: launched, steps: steps)
            try JSONEncoder().encode(play).write(to: state.url.appendingPathComponent(Player.playFile), options: .atomic)
        }
        let pid = try AppLaunch.launch(
            binary: binary, state: state.url, environment: environment,
            tabProgram: [tool.path, "player", state.url.path], saving: saving, size: (960, 600),
            extraArguments: ["--quit-after-last-window-closed=true"])
        var reaped = false
        defer {
            if !reaped {
                kill(pid, SIGKILL)
                var status: Int32 = 0
                waitpid(pid, &status, 0)
            }
        }
        // The player finds the app's hook helper through the record.
        try AppCommands.write(
            AppRecord(pid: pid, binary: binary.path, checkout: checkout.standardizedFileURL.path, theme: "", values: [:],
                      digest: "", started: launched),
            to: state)

        func until(_ seconds: Double) {
            let wait = launched.addingTimeInterval(seconds).timeIntervalSinceNow
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        }
        func exited() -> Bool {
            var status: Int32 = 0
            if waitpid(pid, &status, WNOHANG) == pid { reaped = true }
            return reaped
        }

        // The remote's words go at their seconds from a thread of their own, each reply a line in remote.txt.
        let sent = DispatchGroup()
        let replies = Replies()
        if !words.isEmpty {
            sent.enter()
            Thread.detachNewThread {
                defer { sent.leave() }
                for (at, word) in words {
                    let wait = launched.addingTimeInterval(at).timeIntervalSinceNow
                    if wait > 0 { Thread.sleep(forTimeInterval: wait) }
                    let reply: String
                    do { reply = try RemoteClient.send(word, to: state.socket) } catch { reply = "error \(error)" }
                    replies.add(String(format: "%.2f", -launched.timeIntervalSinceNow) + " " + word + " -> " + reply)
                    if !reply.hasPrefix("ok") {
                        replies.refuse("the remote's word \(Printable.quoted(word)) was answered \(Printable.quoted(reply))")
                    }
                }
            }
        }

        // The panel is put beside the second app's window as soon as the measured app answers, and that window is
        // resized or moved through the measured seconds from a thread of its own; the control's window is resized or
        // moved the same, with no panel to follow it.
        let besideWords = Self.besideWords(for: gate)
        if let beside = beside, besideWords.panel != nil || !besideWords.moments.isEmpty {
            sent.enter()
            let resizes = besideWords.moments
            Thread.detachNewThread {
                defer { sent.leave() }
                if let panel = besideWords.panel {
                    let word = panel + "\(beside.pid)"
                    let reply: String
                    do {
                        try AppLaunch.waitForSocket(state.socket, seconds: 20)
                        reply = try RemoteClient.send(word, to: state.socket)
                    } catch { reply = "error \(error)" }
                    replies.add(String(format: "%.2f", -launched.timeIntervalSinceNow) + " " + word + " -> " + reply)
                    if !reply.hasPrefix("ok") {
                        replies.refuse("the remote's word \(Printable.quoted(word)) was answered \(Printable.quoted(reply))")
                        return
                    }
                }
                for resize in resizes {
                    let wait = launched.addingTimeInterval(resize.at).timeIntervalSinceNow
                    if wait > 0 { Thread.sleep(forTimeInterval: wait) }
                    let reply = (try? RemoteClient.send(resize.word, to: beside.folder.socket, timeout: 1)) ?? "no reply"
                    if !reply.hasPrefix("ok") {
                        replies.refuse("the window beside answered \(Printable.quoted(resize.word)) with \(Printable.quoted(reply))")
                        return
                    }
                }
            }
        }

        // The cover lies over the screen from a few seconds before the measured window to its end, in a process of its
        // own, which ends by itself and is stopped with the case.
        var cover: Process?
        if let mode = gate.cover {
            until(gate.from - GateCase.coverFrom)
            let process = Process()
            process.executableURL = tool
            process.arguments = ["cover", mode, Moments.plain(GateCase.coverFrom + gate.seconds + 2)]
            try process.run()
            cover = process
        }
        defer { if let cover, cover.isRunning { cover.terminate() } }

        until(gate.from)
        guard !exited() else { throw StudioError("the app quit before its window (its stderr is in \(folder.path)/app.log)") }
        let windowServer = Quiet.pids(named: "WindowServer").first
        let frontBefore = front()
        let cpuBefore = Quiet.cpuSeconds(pid: pid)
        let gpuBefore = gpu(ioreg: ioreg())
        let start = Date()
        until(gate.from + gate.seconds)
        // A cover that ended before the window did, or never came, would leave the run measured in the open. Read
        // before the readings, which take their time, so a cover that held is never taken for one that ended.
        let coverHeld = cover.map(\.isRunning)
        let cpuAfter = Quiet.cpuSeconds(pid: pid)
        let gpuAfter = gpu(ioreg: ioreg())
        let span = -start.timeIntervalSinceNow
        let frontAfter = front()

        until(gate.end)
        if !exited() { kill(pid, SIGTERM) }
        while !exited(), -launched.timeIntervalSinceNow < gate.end + grace { Thread.sleep(forTimeInterval: 0.1) }
        sent.wait()
        try? manager.removeItem(at: folder.appendingPathComponent("app.log"))
        try? manager.copyItem(at: state.url.appendingPathComponent("app.log"), to: folder.appendingPathComponent("app.log"))
        try? Data(replies.text.utf8).write(to: folder.appendingPathComponent("remote.txt"))

        let appGPU = gpuPerSecond(pid: pid, before: gpuBefore, after: gpuAfter, span: span)
        // WindowServer's own missing entry stays 0: it is a side number, not the gate.
        let windowServerGPU = gpuPerSecond(pid: windowServer, before: gpuBefore, after: gpuAfter, span: span) ?? 0
        let cpu = cpuBefore.flatMap { b in cpuAfter.map { ($0 - b) / span * 100 } } ?? 0
        let scene = summarize(stats: (try? String(contentsOf: stats, encoding: .utf8)) ?? "", from: gate.from, seconds: gate.seconds, saving: saving)
        let besidePid = gate.beside?.panel != false ? beside?.pid : nil
        var why: [String] = []
        for front in [frontBefore, frontAfter]
        where !Self.inFrontAsMeant(gate, front: front.name, frontPid: front.pid, app: pid, beside: besidePid) {
            let line = "another app was in front: \(Printable.name(front.name))"
            if !why.contains(line) { why.append(line) }
        }
        why += scene.why + replies.notOk
        if coverHeld == false { why.append(Self.coverGone) }
        if appGPU == nil { why.append("\(noRegistryNumber) (pid \(pid))") }
        let result = GateRun(
            appGPU: appGPU ?? 0, appCPU: cpu, windowServerGPU: windowServerGPU, sceneGPU: scene.gpu, fps: scene.fps,
            front: [frontBefore.name, frontAfter.name], disturbed: !why.isEmpty, why: why)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(result).write(to: folder.appendingPathComponent("run.json"))
        return result
    }

    /// Whether the app in front is the one the case means there, so a run with it in front is not disturbed: the
    /// measured app; the window a panel follows, where its user works; and the desktop's owner, Finder, for a case
    /// that shows the scene as the background and closes the terminal, since no window of cozydev's is left to come
    /// to the front. A front without a pid counts when it is named cozydev.
    static func inFrontAsMeant(_ gate: GateCase, front name: String, frontPid: Int32?, app: Int32, beside: Int32?) -> Bool {
        if let frontPid, frontPid == app || frontPid == beside { return true }
        if frontPid == nil, name == "cozydev" { return true }
        let words = (gate.remote ?? []).compactMap { $0.split(separator: ":", maxSplits: 1).last.map(String.init) }
        let backgroundAlone = words.contains { $0.hasPrefix("surface background") } && words.contains("close now")
        return backgroundAlone && name == "Finder"
    }

    /// Why a covered run is disturbed when its cover was not over the screen to the window's end.
    static let coverGone = "the cover was not over the screen to the end of the measured window"

    /// What a case with a window beside sends: the word that makes the measured app its panel (completed with the
    /// window's pid), nil for the control, and the size or move words the window is sent through the measured
    /// seconds, the same for the control as for the panel's case.
    static func besideWords(for gate: GateCase) -> (panel: String?, moments: [GateCase.Resize]) {
        guard let beside = gate.beside else { return (nil, []) }
        let moments = GateCase.resizes(from: gate.from, seconds: gate.seconds, perSecond: beside.resizes ?? 0)
            + GateCase.moves(from: gate.from, seconds: gate.seconds, perSecond: beside.moves ?? 0)
        return (beside.panel == false ? nil : "surface panel pid:", moments)
    }

    /// The window beside's size at its start, in points.
    static let besideSize = (960, 600)

    /// The window beside stopped as `AppCommands.terminate` stops an app (SIGTERM, then SIGKILL after 5 s), reaped,
    /// and its state folder removed.
    static func stopBeside(_ pid: Int32, folder: AppFolder) {
        kill(pid, SIGTERM)
        let end = Date().addingTimeInterval(5)
        var status: Int32 = 0
        while Date() < end, waitpid(pid, &status, WNOHANG) == 0 { Thread.sleep(forTimeInterval: 0.1) }
        if waitpid(pid, &status, WNOHANG) == 0 {
            kill(pid, SIGKILL)
            waitpid(pid, &status, 0)
        }
        try? FileManager.default.removeItem(at: folder.url)
    }

    /// The remote's replies, gathered from the thread that sends the words.
    private final class Replies: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        private var refused: [String] = []
        func add(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
        func refuse(_ reason: String) { lock.lock(); refused.append(reason); lock.unlock() }
        var notOk: [String] { lock.lock(); defer { lock.unlock() }; return refused }
        var text: String { lock.lock(); defer { lock.unlock() }; return lines.map { $0 + "\n" }.joined() }
    }

    /// The scene stats' lines with from < t <= from + seconds, as run.py's summarize took them: the median of gpu_ms
    /// and of frames, and why the window cannot count: no stats line in it, a second the scene was held still
    /// (an idle Mac stills the scene, and its low cost is no measure of the case), a window missing seconds of lines
    /// (hidden), or a moving scene without a frame in most of its seconds.
    static func summarize(stats text: String, from: Double, seconds: Double, saving: String = "full") -> (gpu: Double?, fps: Double?, why: [String]) {
        var gpu: [Double] = [], frames: [Double] = []
        var still = false
        // Each window's seconds the scene moved and drew no frame: a few are frames skipped as the same as the last, most of the
        // window a starved renderer or a scene that drew nothing. A second the scene rested by choice (every due tick found
        // its revisions as they stood) is written `resting` and is neither still nor frameless, so a resting scene gets a
        // median; a `moving` second without a frame is one the stats could not prove at rest. The saver's alarm may go
        // without a frame as it is meant to, and is not counted.
        var frameless: [Int: Int] = [:]
        // Each window's lines: a scene writes none while its window is hidden.
        var lines: [Int: Int] = [:]
        for line in text.split(separator: "\n") {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                let t = (json["t"] as? NSNumber)?.doubleValue, t > from, t <= from + seconds + 0.001
            else { continue }
            if let value = (json["gpu_ms"] as? NSNumber)?.doubleValue { gpu.append(value) }
            let motion = json["motion"] as? String
            let window = (json["window"] as? NSNumber)?.intValue ?? 0
            lines[window, default: 0] += 1
            if let value = (json["frames"] as? NSNumber)?.doubleValue {
                frames.append(value)
                // A second without a frame is still only where the stats give no motion to tell by: a moving scene
                // may draw no frame that is the same as the last, and the saver's alarm redraws as it needs to.
                if value == 0, motion == nil { still = true }
                if value == 0, motion?.hasPrefix("moving") == true { frameless[window, default: 0] += 1 }
            }
            // The scene's own word for the second: held still (an idle Mac, the pause key, the heat), or the alarm
            // outside the saver, where it stands for the still image the full mode would not show.
            if motion == "still" || (motion == "alarm" && saving != "saver") { still = true }
        }
        let whole = Int(seconds.rounded(.down))
        let gap = lines.values.contains { $0 < whole - 1 }
        let why = frames.isEmpty ? ["no scene stats"] : still ? [wentStill] : gap ? [statsGap]
            : frameless.contains { window, count in count * 2 > lines[window, default: 0] } ? [drewNothing] : []
        return (gpu.isEmpty ? nil : CostSitting.median(gpu), frames.isEmpty ? nil : CostSitting.median(frames), why)
    }

    /// The front app's name and pid, by `lsappinfo front` and `lsappinfo info -only name` (and `-only pid`), as run.py's
    /// front_app read it.
    static func front() -> (name: String, pid: Int32?) {
        let asn = output("/usr/bin/lsappinfo", ["front"]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asn.isEmpty else { return ("unknown", nil) }
        let named = output("/usr/bin/lsappinfo", ["info", "-only", "name", asn])
        let name = (named.firstMatch(of: #/"LSDisplayName"="([^"]*)"/#).map { String($0.1) }
            ?? named.firstMatch(of: #/"([^"]+)"/#).map { String($0.1) }) ?? "unknown"
        let numbered = output("/usr/bin/lsappinfo", ["info", "-only", "pid", asn])
        let pid = numbered.firstMatch(of: #/"?pid"?\s*=\s*(\d+)/#).flatMap { Int32($0.1) }
        return (name, pid)
    }

    static func ioreg() -> String {
        output("/usr/sbin/ioreg", ["-l", "-w0", "-r", "-c", "AGXDeviceUserClient"])
    }

    private static func output(_ path: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
