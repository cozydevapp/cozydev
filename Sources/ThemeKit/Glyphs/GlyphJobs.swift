import CozyCore
import Foundation
import SceneEngine

/// One picture job for a glyph theme, as a jobs file lists it: a moment (named, of the theme's `moments.json` or of
/// the `--moments` file, or written in the job in `moments.json`'s form), what is drawn of it, and the window it is
/// drawn in. The keys lie flat in the job:
///
///     {"name": "noon", "moment": "workday", "draw": "still", "ticks": [24, 240]}
///     {"name": "eye", "moment": "workday", "draw": "zoom", "time": 10, "zoom": "1500,300,200,120@4"}
///     {"name": "visit", "moment": "visit", "draw": "sheet", "from": 0, "to": 6, "every": 6, "region": "layer:visit"}
///     {"name": "dusk", "moment": {"name": "dusk", "at": "2026-12-21T15:30"}, "draw": "film", "from": 0, "to": 5}
///
/// `size` and `rim` (the text's right edge in points) stand before the moment's `sizes` and `textRight`, and `form`
/// ("strip" or "screen") before the moment's `form`; `values` stand over the call's, key by key. A moment's `lapse` is
/// played in every draw. A key the job does not know, or one its `draw` does not take, is refused by name.
public struct GlyphJob: Decodable, Equatable {
    /// The moment a job plays: named, or written in the job.
    public enum MomentRef: Equatable {
        case named(String)
        case inline(Moment)
    }

    /// What a job draws: stills (a look each), a look with a zoom, contact sheets (as `clip`) or a film (one PNG a tick,
    /// as `shot --film`).
    public enum Draw: Equatable {
        case still(ticks: [Int])
        case zoom(tick: Int, zoom: String)
        case sheet(from: Double, to: Double, every: Int?, sheets: Int?)
        case film(from: Double, to: Double, every: Int?)
    }

    public var name: String
    public var moment: MomentRef
    public var draw: Draw
    public var size: String?
    public var rim: Double?
    public var region: String?
    public var values: [String: String]?
    /// The form drawn, "strip" or "screen"; it stands before the moment's `form`, and without either the form the
    /// window shows.
    public var form: GlyphForm?

    public init(
        name: String, moment: MomentRef, draw: Draw, size: String? = nil, rim: Double? = nil, region: String? = nil,
        values: [String: String]? = nil, form: GlyphForm? = nil
    ) {
        self.name = name
        self.moment = moment
        self.draw = draw
        self.size = size
        self.rim = rim
        self.region = region
        self.values = values
        self.form = form
    }

    enum Key: String, CodingKey, CaseIterable {
        case name, moment, draw, size, rim, region, values, form, ticks, times, tick, time, zoom, from, to, every, sheets
    }

    /// Any key, for naming one the job does not know.
    struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    /// The keys each draw takes beside the ones every job has.
    static let drawKeys: [String: Set<Key>] = [
        "still": [.ticks, .times], "zoom": [.tick, .time, .zoom], "sheet": [.from, .to, .every, .sheets],
        "film": [.from, .to, .every],
    ]
    static let common: Set<Key> = [.name, .moment, .draw, .size, .rim, .region, .values, .form]

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let jobName = try c.decode(String.self, forKey: .name)
        name = jobName
        func refuse(_ why: String) -> StudioError { StudioError("job \(Printable.name(jobName)): \(why)") }
        let kind = try c.decode(String.self, forKey: .draw)
        guard let taken = Self.drawKeys[kind] else {
            throw refuse("draw is still, zoom, sheet or film, not \(Printable.quoted(kind))")
        }
        for key in try decoder.container(keyedBy: AnyKey.self).allKeys {
            guard let known = Key(stringValue: key.stringValue) else {
                throw refuse(
                    "it has no key \(Printable.quoted(key.stringValue)); a job's keys are "
                        + Key.allCases.map(\.rawValue).joined(separator: ", "))
            }
            guard Self.common.contains(known) || taken.contains(known) else {
                throw refuse("a \(kind) job takes no \(Printable.quoted(known.rawValue))")
            }
        }
        if let named = try? c.decode(String.self, forKey: .moment) {
            moment = .named(named)
        } else {
            // Moment's own decoder, so what it refuses in moments.json it refuses here.
            moment = .inline(try c.decode(Moment.self, forKey: .moment))
        }
        size = try c.decodeIfPresent(String.self, forKey: .size)
        rim = try c.decodeIfPresent(Double.self, forKey: .rim)
        region = try c.decodeIfPresent(String.self, forKey: .region)
        values = try c.decodeIfPresent([String: String].self, forKey: .values)
        if let text = try c.decodeIfPresent(String.self, forKey: .form) {
            guard let named = GlyphForm(rawValue: text) else {
                throw refuse("form is strip or screen, not \(Printable.quoted(text))")
            }
            form = named
        } else {
            form = nil
        }

        func seconds(_ key: Key) throws -> Double? {
            guard let value = try c.decodeIfPresent(Double.self, forKey: key) else { return nil }
            guard value.isFinite, (0...StudioRun.longest).contains(value) else {
                throw refuse("\(key.rawValue) is seconds from 0 to \(Moments.plain(StudioRun.longest)), not \(value)")
            }
            return value
        }
        func one(_ tickKey: Key, _ timeKey: Key) throws -> Int {
            let tick = try c.decodeIfPresent(Int.self, forKey: tickKey), time = try seconds(timeKey)
            guard (tick == nil) != (time == nil) else { throw refuse("a \(kind) job has one of \(tickKey.rawValue) and \(timeKey.rawValue)") }
            return tick ?? GlyphShot.tick(of: time!)
        }
        func span() throws -> (Double, Double) {
            guard let from = try seconds(.from), let to = try seconds(.to) else { throw refuse("a \(kind) job has from and to") }
            return (from, to)
        }
        switch kind {
        case "still":
            let ticks = try c.decodeIfPresent([Int].self, forKey: .ticks)
            let times = try c.decodeIfPresent([Double].self, forKey: .times)
            guard (ticks == nil) != (times == nil) else { throw refuse("a still job has one of ticks and times") }
            if let times, let bad = times.first(where: { !($0.isFinite && (0...StudioRun.longest).contains($0)) }) {
                throw refuse("times are seconds from 0 to \(Moments.plain(StudioRun.longest)), not \(bad)")
            }
            let all = ticks ?? times!.map { GlyphShot.tick(of: $0) }
            guard !all.isEmpty else { throw refuse("a still job has at least one tick") }
            draw = .still(ticks: all)
        case "zoom":
            draw = .zoom(tick: try one(.tick, .time), zoom: try c.decode(String.self, forKey: .zoom))
        case "sheet":
            let (from, to) = try span()
            draw = .sheet(
                from: from, to: to, every: try c.decodeIfPresent(Int.self, forKey: .every),
                sheets: try c.decodeIfPresent(Int.self, forKey: .sheets))
        default:
            let (from, to) = try span()
            draw = .film(from: from, to: to, every: try c.decodeIfPresent(Int.self, forKey: .every))
        }
    }
}

/// Many pictures of a glyph theme from a list of jobs, on one bake a group: every job is checked before anything is
/// baked, then the jobs are grouped by their values, the form they ask for and the density their window shows in it
/// (`GlyphShot.bake`'s rule: the strip's at the window's desired scale, a screen over the whole view at the density
/// that covers it), each group baked once over the union of its jobs' ticks (a loop's frames outside them are left
/// empty, which no job draws), and each job played on its own run of that bake and drawn as `look`, `clip` or `shot
/// --film` draws.
public enum GlyphJobs {
    /// What a run did: how many bakes it took, and each job's pictures, landed lines and judged expectations, or the
    /// error it stopped on.
    public struct Report: Encodable {
        public var bakes: Int
        public var jobs: [JobResult]

        /// How many jobs failed: one with an error, or one with an expectation that was judged and did not hold.
        public var failed: Int {
            jobs.filter { $0.error != nil || $0.expectations.contains { $0.judged && !$0.holds } }.count
        }
    }

    public struct JobResult: Encodable {
        public var name: String
        public var pictures: [Picture] = []
        public var landed: [String] = []
        public var expectations: [ExpectationResult] = []
        public var error: String?
    }

    /// The jobs a file lists, as a JSON array; a job that does not read is refused by its name.
    public static func load(_ file: URL) throws -> [GlyphJob] {
        let text: String
        do {
            text = try Bake.readText(file, cap: Moments.fileBytes, label: file.lastPathComponent)
        } catch BakeError.manifest(let message) {
            throw StudioError(message)
        }
        do {
            return try JSONDecoder().decode([GlyphJob].self, from: Data(text.utf8))
        } catch let error as StudioError {
            throw error
        } catch let error as Moment.UnknownField {
            throw StudioError("\(file.lastPathComponent): \(error)")
        } catch {
            throw StudioError(
                "\(file.lastPathComponent) is not a list of jobs [{\"name\": \"…\", \"moment\": …, \"draw\": \"still\", …}]: "
                    + Printable.quoted("\(error)"))
        }
    }

    /// A job checked and ready to bake: its moment, the window it is drawn in, its values, the form it names (nil for
    /// the one its window shows) and the ticks it draws.
    struct Planned {
        var job: GlyphJob
        var moment: Moment
        var values: [String: String]
        var wanted: Double
        var ticks: ClosedRange<Int>
        var window: (width: Int, height: Int, textRight: Double?)
        var form: GlyphForm?
        /// The theme's forms, which chose the window of a job that gives none; none when the job's window is given.
        var forms: [GlyphForm] = []
        var textRight: Moment.TextRight? { job.rim.map { .at($0) } }
        var inStrip: Bool { GlyphShot.inStrip(width: window.width, height: window.height, text: window.textRight != nil) }
        /// The forms tried in turn: the one named, else the window's own first.
        var order: [GlyphForm] { form.map { [$0] } ?? (inStrip ? [.strip, .screen] : [.screen, .strip]) }

        /// The density the job's window shows of a theme with `canvas`: a screen over the whole view the one that
        /// covers it, any other the densest not over its desired scale.
        func density(_ canvas: GlyphCanvas) -> Double {
            guard canvas.form == .screen, !inStrip else { return GlyphFit.density(desired: wanted, of: canvas.densities) }
            return GlyphFit.cover(
                width: Double(window.width), height: Double(window.height), canvas: canvas,
                pixelsPerPoint: Double(GlyphShot.scale)
            ).density
        }
    }

    /// Runs the jobs on `folder`, writing each job's pictures under `out/<name>/`. A job that cannot be run is refused
    /// with its name before anything is baked or written; a job that fails while it is drawn gets its error and the
    /// others run on, and a bake that is refused is the error of every job of its group.
    public static func run(
        folder: URL, jobs: [GlyphJob], moments: URL?, values: [String: String], out: URL
    ) throws -> Report {
        try run(folder: folder, jobs: jobs, moments: moments, values: values, out: out) {
            folder, values, ticks, wanted, screenWanted, order in
            try GlyphBake.theme(
                folder: folder, values: values, loopTicks: ticks, wanted: wanted, screenWanted: screenWanted, order: order)
        }
    }

    /// `run` with the bake given (the folder, values, ticks, wanted scale, the screen form's own wanted scale when it
    /// has one, and forms tried in turn), as a test makes a bake that shows another density than the one asked for.
    static func run(
        folder: URL, jobs: [GlyphJob], moments: URL?, values: [String: String], out: URL,
        bake: (URL, [String: String], ClosedRange<Int>, Double, Double?, [GlyphForm]) throws -> GlyphTheme
    ) throws -> Report {
        // A name is a folder, and the Mac's folders do not tell "Noon" from "noon".
        var seen = Set<String>()
        for job in jobs where !seen.insert(job.name.lowercased()).inserted {
            throw StudioError("two jobs are called \(Printable.name(job.name)): a job's name is its folder, and case does not tell two apart")
        }
        // The theme's forms, asked once a set of values and only by a job that gives no size (`plan`), the screen form
        // tried first as look's bake tries it, so a two-form theme is not run in its strip to find its screen. A run
        // that fails gives none: its group's bake fails the same way, and every job of it says so.
        var declared: [[String: String]: [GlyphForm]] = [:]
        let planned = try jobs.map { job in
            try plan(job, folder: folder, moments: moments, values: values) { merged in
                if let known = declared[merged] { return known }
                let forms: [GlyphForm]
                do {
                    forms = try GlyphBake.declaring(folder: folder, values: merged, loopTicks: 0...0, order: [.screen, .strip]).forms
                } catch let busy as GlyphRunCache.Busy {
                    throw busy
                } catch {
                    forms = []
                }
                declared[merged] = forms
                return forms
            }
        }
        var results = Dictionary(uniqueKeysWithValues: jobs.map { ($0.name, JobResult(name: $0.name)) })
        var bakes = 0
        // The jobs of one set of values and one order of forms, in the order they first appear.
        var sets: [(values: [String: String], order: [GlyphForm])] = []
        for job in planned where !sets.contains(where: { $0 == (job.values, job.order) }) {
            sets.append((job.values, job.order))
        }
        for set in sets {
            var pending = planned.filter { ($0.values, $0.order) == set }
            // The theme's canvas is known only once it has run: the first bake is at the largest wanted (a screen form
            // over the whole view at density 1, which covers most views) and over every pending job's ticks, and
            // the jobs whose window shows its density are drawn on it; the next bakes are in the form it built.
            var built: GlyphCanvas?
            while !pending.isEmpty {
                let group: [Planned], wanted: Double
                var screenWanted: Double?
                if let built {
                    let density = pending.map { $0.density(built) }.max()!
                    group = pending.filter { GlyphFile.same($0.density(built), density) }
                    // A strip's group is baked at its largest desired scale, as before; a screen's over the whole view
                    // at the density that covers it.
                    wanted = group.map { built.form == .screen && !$0.inStrip ? density : $0.wanted }.max()!
                } else {
                    group = pending
                    wanted = group.map(\.wanted).max()!
                    // Over the whole view a screen form is tried at density 1 and a strip at its desired scale.
                    if group.allSatisfy({ !$0.inStrip }) { screenWanted = 1 }
                }
                let theme: GlyphTheme
                do {
                    bakes += 1
                    theme = try bake(
                        folder, set.values, union(group.map(\.ticks)), wanted, screenWanted,
                        built.map { [$0.form] } ?? set.order)
                } catch let busy as GlyphRunCache.Busy {
                    // Another process bakes these runs, and the caller would not wait: no job is drawn, and the
                    // caller is told who bakes, as a bake of its own is.
                    throw busy
                } catch {
                    for job in group { results[job.job.name]!.error = said(error) }
                    pending.removeAll { job in group.contains { $0.job.name == job.job.name } }
                    continue
                }
                let first = built == nil
                built = theme.canvas
                let drawn = group.filter { GlyphFile.same($0.density(theme.canvas), theme.density) }
                // The first bake may show a density no job's window shows once its canvas is known (a screen over the
                // whole view covers it in another): the jobs are baked again at theirs.
                if drawn.isEmpty, first { continue }
                guard !drawn.isEmpty else {
                    // A bake that shows none of its group's densities would be asked for again for ever.
                    for job in group {
                        results[job.job.name]!.error =
                            "the bake showed density \(GlyphFile.word(theme.density)), which no job of its group is drawn at"
                    }
                    pending.removeAll { job in group.contains { $0.job.name == job.job.name } }
                    continue
                }
                try Shot.withRenderer { renderer in
                    for job in drawn {
                        do {
                            results[job.job.name] = try draw(job, theme: theme, renderer: renderer, out: out)
                        } catch {
                            results[job.job.name]!.error = "\(error)"
                        }
                    }
                }
                pending.removeAll { job in drawn.contains { $0.job.name == job.job.name } }
            }
        }
        return Report(bakes: bakes, jobs: jobs.map { results[$0.name]! })
    }

    /// `cozydev-theme jobs <glyph theme folder> <jobs file>`: the jobs run and said. A line a picture ("<path>  <landed
    /// line>"), a line a failed job, and a last line with the counts; exit 1 when a job failed or an expectation did
    /// not hold. A folder that is not a glyph theme's, or a job that is refused, is a `StudioError` (exit 2).
    public static func command(
        folder: URL, jobs file: URL, moments: URL?, values: [String: String], out: URL
    ) throws -> StudioOutput {
        guard GlyphBake.isGlyphs(folder: folder) else {
            throw StudioError("jobs: \(folder.path) is not a glyph theme's folder: jobs is a glyph theme's")
        }
        let report = try run(folder: folder, jobs: try load(file), moments: moments, values: values, out: out)
        var lines: [String] = []
        for job in report.jobs {
            for picture in job.pictures {
                let landed = picture.ticks.first.flatMap { tick in job.landed.first { $0.contains("tick \(tick) ") } } ?? job.landed.first ?? ""
                lines.append("\(picture.path)  \(landed)")
            }
            if let error = job.error { lines.append("job \(Printable.name(job.name)) failed: \(error)") }
            for expectation in job.expectations where expectation.judged && !expectation.holds {
                lines.append("job \(Printable.name(job.name)) failed: expectation \(expectation.index): \(expectation.detail)")
            }
        }
        let pictures = report.jobs.reduce(0) { $0 + $1.pictures.count }
        lines.append("jobs: \(pictures) pictures, \(report.failed) failed, \(report.bakes) bake\(report.bakes == 1 ? "" : "s")")
        // The pictures stand together at the top, where a long answer keeps them whole; each job keeps its own account.
        struct Summary: Encodable {
            var name: String, landed: [String], expectations: [ExpectationResult], error: String?
        }
        struct Output: Encodable { var bakes: Int, failed: Int, pictures: [Picture], jobs: [Summary] }
        let all = report.jobs.flatMap(\.pictures)
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Output(
                bakes: report.bakes, failed: report.failed, pictures: all,
                jobs: report.jobs.map { Summary(name: $0.name, landed: $0.landed, expectations: $0.expectations, error: $0.error) })),
            pictures: all, exit: report.failed == 0 ? 0 : 1, origin: Origin(scenes: []))
    }

    /// The span of ticks every range in `ranges` lies in.
    static func union(_ ranges: [ClosedRange<Int>]) -> ClosedRange<Int> {
        ranges.map(\.lowerBound).min()!...ranges.map(\.upperBound).max()!
    }

    /// The job checked as far as it can be before a bake: its name, its moment found, its steps read, one window, its
    /// ticks within a run, its zoom within the window and a picture, a sheet's or a film's span and step, and its
    /// values' names. What needs the theme (the moment's lint, a region's layer) is judged on its bake. A job whose
    /// window neither it, its moment nor a form it names gives is drawn where the theme is shown, which the theme's
    /// forms say: `forms` gives them for the job's values, from a run of tick 0.
    static func plan(
        _ job: GlyphJob, folder: URL, moments: URL?, values: [String: String],
        forms: ([String: String]) throws -> [GlyphForm]
    ) throws -> Planned {
        func refuse(_ why: String) -> StudioError { StudioError("job \(Printable.name(job.name)): \(why)") }
        guard !job.name.isEmpty, !job.name.contains("/"), job.name != ".", job.name != ".." else {
            throw refuse("a job's name is its folder, so it is not empty, \".\", \"..\" or has a \"/\"")
        }
        let moment: Moment
        do {
            switch job.moment {
            case .named(let name): moment = try GlyphMoments.find(name, folder: folder, moments: moments)
            case .inline(let written):
                if let refusal = GlyphMoments.agentRefusal(written) { throw StudioError(refusal) }
                moment = written
            }
            if let sizes = moment.sizes, sizes.count > 1, job.size == nil {
                throw StudioError(
                    "the moment \(Printable.name(moment.name)) has the sizes \(sizes.joined(separator: ", ")): "
                        + "give the job a size")
            }
            for (i, step) in (moment.steps ?? []).enumerated() {
                guard (step.at == nil) != (step.when == nil) else { throw StudioError("steps[\(i)] should have one of at and when") }
                _ = try StudioRun.parse(step.do, calendar: Moments.calendar)
            }
            for word in Moments.header(moment) { _ = try StudioRun.parse(word, calendar: Moments.calendar) }
            if moment.lapse == 1 { throw StudioError(ShotOptions.wallClockLapse) }
            if let problem = moment.lapse.flatMap(GlyphMoments.lapseProblem) { throw StudioError(problem) }
        } catch let error as StudioError {
            throw refuse(error.message)
        } catch {
            throw refuse("\(error)")
        }
        let textRight = job.rim.map { Moment.TextRight.at($0) }
        let form = job.form ?? moment.form
        if let rim = job.rim, !(rim.isFinite && rim >= 0) { throw refuse("rim is points from 0, not \(rim)") }
        let merged = values.merging(job.values ?? [:]) { _, own in own }
        do { try Bake.checkValueNames(merged) } catch { throw refuse(said(error)) }
        let window: (width: Int, height: Int, textRight: Double?)
        let wanted: Double, declared: [GlyphForm]
        do {
            declared = GlyphMoments.unsized(moment, size: job.size) && form == nil ? try forms(merged) : []
            window = try GlyphMoments.window(moment, size: job.size, textRight: textRight, forms: declared, form: form)
            wanted = try GlyphMoments.wanted(moment, size: job.size, textRight: textRight, forms: declared, form: form)
        } catch let error as StudioError {
            throw refuse(error.message)
        } catch let busy as GlyphRunCache.Busy {
            throw busy
        } catch {
            throw refuse(said(error))
        }
        let longest = Int(StudioRun.longest * StudioRun.perSecond)
        func within(_ tick: Int) throws {
            guard (0...longest).contains(tick) else {
                throw refuse("tick \(tick) is not from 0 to \(longest), the ticks of a run of \(Moments.plain(StudioRun.longest)) s")
            }
        }
        let ticks: ClosedRange<Int>
        switch job.draw {
        case .still(let all):
            guard !all.isEmpty else { throw refuse("a still job has at least one tick") }
            for tick in all { try within(tick) }
            ticks = all.min()!...all.max()!
        case .zoom(let tick, let text):
            try within(tick)
            ticks = tick...tick
            guard let zoom = Studio.zoom(text) else {
                throw refuse("zoom is <x>,<y>,<w>,<h>@<scale> in the window's pixels (two a point), not \(text)")
            }
            let (w, h) = (window.width * GlyphShot.scale, window.height * GlyphShot.scale)
            let r = zoom.rect  // compared without adding, so a box near Int's end is refused rather than overflowing
            guard r.x >= 0, r.y >= 0, r.w <= w, r.x <= w - r.w, r.h <= h, r.y <= h - r.h else {
                throw refuse("the zoom's box \(zoom.rect) is not inside the window, which is \(w) × \(h) pixels (two a point)")
            }
            let (side, over) = max(zoom.rect.w, zoom.rect.h).multipliedReportingOverflow(by: zoom.scale)
            guard !over, side <= Pictures.longestSide else {
                throw refuse(
                    "the zoom's box at × \(zoom.scale) would be over the \(Pictures.longestSide) px a picture has at most a side")
            }
        case .sheet(let from, let to, let every, let sheets):
            for second in [from, to] where !(second.isFinite && (0...StudioRun.longest).contains(second)) {
                throw refuse("seconds are from 0 to \(Moments.plain(StudioRun.longest)), not \(second)")
            }
            do { try GlyphStudio.clipBounds(from: from, to: to, every: every, sheets: sheets) } catch let error as StudioError {
                throw refuse(error.message)
            }
            ticks = GlyphShot.tick(of: from)...GlyphShot.tick(of: to)
            try within(ticks.upperBound)
        case .film(let from, let to, let every):
            for second in [from, to] where !(second.isFinite && (0...StudioRun.longest).contains(second)) {
                throw refuse("seconds are from 0 to \(Moments.plain(StudioRun.longest)), not \(second)")
            }
            guard to >= from else { throw refuse("to \(to) is before from \(from)") }
            if let every, every < 1 { throw refuse("every is a number of ticks from 1, not \(every)") }
            ticks = GlyphFilm(from: from, to: to, every: every ?? 1).ticks
            try within(ticks.upperBound)
        }
        return Planned(
            job: job, moment: moment, values: merged, wanted: wanted, ticks: ticks, window: window, form: form,
            forms: declared)
    }

    /// The job drawn on its group's bake: its moment linted against the theme, played on a run of its own, and drawn;
    /// its expectations judged over the run, stepped on to what they need when the drawing ended before.
    static func draw(_ planned: Planned, theme: GlyphTheme, renderer: SceneRenderer, out: URL) throws -> JobResult {
        let job = planned.job, moment = planned.moment
        let problems = GlyphMoments.problems(moment, theme: theme)
        guard problems.isEmpty else {
            throw StudioError(
                "the moment \(Printable.name(moment.name)) is not run, as moments --lint refuses it: "
                    + problems.joined(separator: "; "))
        }
        let run = try GlyphMomentRun(
            moment: moment, theme: theme, size: job.size, textRight: planned.textRight, forms: planned.forms,
            form: planned.form)
        let folder = out.appendingPathComponent(job.name)
        let region = GlyphShot.region(job.region, theme: theme, options: run.options)
        var result = JobResult(name: job.name)
        func rect(_ tick: Int) throws -> PixelRect {
            try GlyphShot.rect(region, theme: theme, options: run.options, tick: tick, scale: GlyphShot.scale)
        }
        // A glyph region is always read in the window's pixels, never in points; a line that read one says so.
        let unit = "; region \(region) in window pixels (two a point)"
        func look(_ tick: Int, zoom: (rect: PixelRect, scale: Int)?, into: URL) throws {
            let image = try run.frame(tick, renderer: renderer)
            let landed = GlyphStudio.landed(run, tick: tick, moment: moment, theme: theme) + unit
            let output = try GlyphStudio.looked(
                image, rect: try rect(tick), tick: tick, region: region, form: theme.canvas.form, moment: moment.name,
                landed: landed, zoom: zoom, out: into)
            result.pictures += output.pictures
            result.landed.append(landed)
        }
        switch job.draw {
        case .still(let ticks):
            for tick in Array(Set(ticks)).sorted() {
                try look(tick, zoom: nil, into: folder.appendingPathComponent("tick-\(tick)"))
            }
        case .zoom(let tick, let text):
            try look(tick, zoom: try GlyphStudio.zoomBox(text), into: folder)
        case .sheet(let from, let to, let every, let sheets):
            let first = GlyphShot.tick(of: from), last = GlyphShot.tick(of: to)
            let head = { "the moment \(Printable.name(moment.name)) from \(Check.seconds(from)) s; "
                + GlyphStudio.pinnedText(run) + GlyphShot.said(theme: theme, options: run.options) + unit }
            let output = try GlyphStudio.contactSheets(
                region: region, rect: try rect(first), first: first, last: last, every: every, sheets: sheets,
                form: theme.canvas.form, moment: moment.name, head: head(), out: folder
            ) { ticks, each in
                for tick in ticks { try each(tick, try run.frame(tick, renderer: renderer)) }
            }
            result.pictures += output.pictures
            result.landed.append(head())
        case .film(let from, let to, let every):
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var written = 0
            let shown = GlyphFilm(from: from, to: to, every: every ?? 1).shown
            // With a region the film is also cut to it: one box for the whole span, the union of the region's box over
            // the shown ticks, so what moves moves within the frame and the frames stack into a film. A tick where the
            // region has no box (a layer blank or out of the window then) adds nothing; a region with a box on no tick
            // (a misspelt layer, a word the form does not know) is refused with the first tick's reason.
            var cutBox: PixelRect?
            if job.region != nil {
                var first: Error?
                for tick in shown {
                    do {
                        let box = try rect(tick)
                        cutBox = cutBox.map { $0.union(box) } ?? box
                    } catch { first = first ?? error }
                }
                if cutBox == nil, let first { throw first }
            }
            for tick in shown {
                do {
                    let image = try run.frame(tick, renderer: renderer)
                    let file = folder.appendingPathComponent("tick-\(tick).png")
                    let whole = GlyphShot.raster(image)
                    try whole.write(file)
                    result.pictures.append(Picture(
                        path: file.path, kind: "film", moment: moment.name, ticks: [tick], hiddenTicks: [], rect: nil,
                        scale: 1, staged: false, line: "tick \(tick) of the film, two pixels a point"))
                    if let box = cutBox {
                        let cut = folder.appendingPathComponent("region/tick-\(tick).png")
                        try whole.cropped(box).write(cut)
                        result.pictures.append(Picture(
                            path: cut.path, kind: "film-region", moment: moment.name, ticks: [tick], hiddenTicks: [], rect: box,
                            scale: 1, staged: false,
                            line: "tick \(tick) of the film, the region \(region) at \(box), two pixels a point"))
                    }
                } catch {
                    throw StudioError("film: tick \(tick) failed after \(written) frame\(written == 1 ? "" : "s") written: \(error)")
                }
                written += 1
            }
            result.landed.append(
                "the moment \(Printable.name(moment.name)) filmed from \(Check.seconds(from)) s to \(Check.seconds(to)) s; "
                    + GlyphStudio.pinnedText(run) + GlyphShot.said(theme: theme, options: run.options)
                    + (job.region != nil ? unit : ""))
        }
        if !(moment.expect ?? []).isEmpty {
            try run.advance(to: Expectations.seconds(moment))
            result.expectations = GlyphMoments.judge(moment, samples: run.samples, applied: run.appliedSeconds)
        }
        return result
    }

    /// A failed bake as one line, the way `bake` says it, without its "bake: " heads; any other error as it describes itself.
    static func said(_ error: Error) -> String {
        guard error is BakeError else { return "\(error)" }
        return Bake.messages(for: error, budget: .glyphs)
            .map { $0.hasPrefix("bake: ") ? String($0.dropFirst(6)) : $0 }.joined(separator: "; ")
    }
}
