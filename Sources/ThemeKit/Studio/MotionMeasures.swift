import CozyCore
import Foundation
import SceneEngine

/// How a thing moved over a run: the sizes of its moves, the ticks between them, and how long it held still.
public struct StepStats: Equatable {
    /// A move's size in scene pixels, the larger of its two axes, and how many moves had it.
    public var sizes: [Int: Int]
    /// Ticks from one move to the next, and how many times.
    public var intervals: [Int: Int]
    public var moves: Int
    public var largest: Int
    /// The most ticks in a row without a move, after the first move.
    public var longestHold: Int
    /// At most one size and at most one interval.
    public var isEven: Bool { sizes.count <= 1 && intervals.count <= 1 }

    public init(sizes: [Int: Int] = [:], intervals: [Int: Int] = [:], moves: Int = 0, largest: Int = 0, longestHold: Int = 0) {
        self.sizes = sizes
        self.intervals = intervals
        self.moves = moves
        self.largest = largest
        self.longestHold = longestHold
    }
}

/// How often a layer was redrawn over a run.
public struct CadenceStats: Equatable {
    public var changes: Int
    public var intervals: [Int: Int]
    public var modal: Int?
    /// 24 over the modal interval; nil with fewer than two changes.
    public var perSecond: Double?
    public var longestHold: Int
}

/// A place on his route: one he stood at, or one he went by.
public struct RouteStop: Codable, Equatable {
    /// The place's name, or the names of the places that share its spot joined by "/".
    public var place: String
    /// The place for print, through `Printable.name` as a whole: the "/" between two names that share a spot is
    /// escaped with them, since splitting on it would print a name that holds a "/" of its own unescaped.
    var printed: String { Printable.name(place) }
    public var arrived: Double
    /// Nil when the run ended there.
    public var left: Double?
    /// He was out of sight for all of it.
    public var hidden: Bool
    /// He went by without standing there.
    public var passed: Bool

    public init(place: String, arrived: Double, left: Double?, hidden: Bool, passed: Bool) {
        self.place = place
        self.arrived = arrived
        self.left = left
        self.hidden = hidden
        self.passed = passed
    }
}

public struct Span: Codable, Equatable {
    public var from: Double
    public var to: Double

    public init(from: Double, to: Double) {
        self.from = from
        self.to = to
    }
}

/// One showing of an event the recipe's remote forced: its kind, and its first and last second in the run. An event
/// forced on shows again each time it ends, and each time is a showing of its own.
public struct ForcedShowing: Codable, Equatable {
    public var kind: String
    public var from: Double
    public var to: Double

    public init(kind: String, from: Double, to: Double) {
        self.kind = kind
        self.from = from
        self.to = to
    }
}

/// A condition of the format (`day`, `dark`, `asleep`, `lit` …) and the spans of the run it held over, each from
/// the first tick it held to the last.
public struct ConditionSpans: Codable, Equatable {
    public var condition: String
    public var spans: [Span]

    public init(condition: String, spans: [Span]) {
        self.condition = condition
        self.spans = spans
    }
}

public struct PoseStop: Codable, Equatable {
    public var pose: String
    public var from: Double

    public init(pose: String, from: Double) {
        self.pose = pose
        self.from = from
    }
}

/// One thing a measure saw.
public struct MotionFinding: Codable, Equatable {
    /// "jump", "uneven-steps", "repeat", "pop", "light-steps", "colour-drift", "size-shift", "klump-alone",
    /// "klump-far", "appears", or for a recipe's step that set nothing "gave-up" or "not-applied".
    public var kind: String
    /// "man", "frame", "layer:<name>", "item:<id>" or "step:<n>".
    public var subject: String
    public var tick: Int?
    public var seconds: Double?
    /// The ticks it stands for: 1 for a pop, a run's length for uneven steps.
    public var lasted: Int
    /// In the frame's scene pixels.
    public var rect: PixelRect?
    public var value: Double
    public var floor: Double?
    /// "note" or "fail".
    public var severity: String
    public var detail: String
}

public struct LayerRow: Codable, Equatable {
    public var name: String
    public var cadence: Int
    public var changes: Int
    public var perSecond: Double?
    public var modalTicks: Int?
    public var longestHold: Int
}

public struct ItemRow: Codable, Equatable {
    public var item: String
    public var layer: String
    public var moves: Int
    public var sizes: [String: Int]
    public var intervals: [String: Int]
    public var even: Bool
}

/// A drawing held for `ticks` ticks from tick `from`, as "<source>/<frame>" for an item and "<pose>/<frame>" for him.
public struct FrameRun: Codable, Equatable {
    public var drawing: String
    public var from: Int
    public var ticks: Int
}

/// One subject's drawings over a run, counted: how long each was held, and how fast and how often they come round.
public struct RunRow: Codable, Equatable {
    /// "man" or "item:<id>".
    public var subject: String
    public var runs: [FrameRun]
    public var longestHold: Int
    public var changesPerSecond: Double
    /// A drawing that comes back after another that was held under `MotionMeasures.returnWithin` ticks.
    public var returns: Int
    /// In ticks: the declared one when the item has it, else the one found in the run.
    public var period: Int?
}

/// A step of the moment's recipe as the run applied it: its word, and the tick and second it was applied on; none
/// of them for a step the run never applied (it gave up, or the run ended first).
public struct StepRow: Codable, Equatable {
    public var index: Int
    public var word: String
    public var tick: Int?
    public var seconds: Double?

    public init(index: Int, word: String, tick: Int?, seconds: Double?) {
        self.index = index
        self.word = word
        self.tick = tick
        self.seconds = seconds
    }
}

/// One step of light in a cell: how much the cell's mean light changed from the tick before. Information, never a
/// finding: no threshold has been calibrated yet.
public struct LightStep: Codable, Equatable {
    public var tick: Int
    public var seconds: Double
    /// The 12 × 12 cell in the window's points (the frames the measure reads are a pixel a point), as `x,y w×h`;
    /// a cell at the frame's edge is the part that is inside.
    public var cell: PixelRect
    /// The change in the cell's mean luma from the tick before, 0–1, as a magnitude.
    public var step: Double

    public init(tick: Int, seconds: Double, cell: PixelRect, step: Double) {
        self.tick = tick
        self.seconds = seconds
        self.cell = cell
        self.step = step
    }
}

/// A moment measured: his route, when he was out of sight, his poses, each layer's redraws and each item's steps,
/// and what the measures saw.
public struct MotionReport: Codable, Equatable {
    public var moment: String
    public var seconds: Double
    /// No finding is a fail.
    public var ok: Bool
    /// The fails first, then those that lasted longest.
    public var findings: [MotionFinding]
    public var route: [RouteStop]
    /// When he was out of sight.
    public var hidden: [Span]
    /// When his klump was in sight while he was inside.
    public var klump: [Span]
    /// Each showing of an event the steps forced, the whole moment's.
    public var forced: [ForcedShowing] = []
    /// When each condition that held at some tick held, the whole moment's, from the run's states.
    public var conditions: [ConditionSpans] = []
    /// His pose at the first tick, then each change of it, with its second.
    public var poses: [PoseStop]
    public var layers: [LayerRow]
    public var items: [ItemRow]
    /// Who covers him, what appears in the open and what stands on nothing; only with `--contact`.
    public var contact: ContactReport? = nil
    /// Each subject that changes its drawing or moves: his drawings and each item's, held and returning.
    public var runs: [RunRow] = []
    /// The seconds whose frames the pops, pixels and contact read, when the measure was given a span; nil for the
    /// whole moment.
    public var span: Span? = nil
    /// Each step of the moment's recipe with the tick and second the run applied it on, in the recipe's order.
    public var steps: [StepRow] = []
    /// The three largest steps of light in a cell, largest first, one a tick; only with `--pops`, and no finding.
    public var lightSteps: [LightStep] = []

    /// The route first, then the spans out of sight, one line a layer, one a moving item, then the findings.
    public func table() -> String {
        func s(_ seconds: Double?) -> String { seconds.map { String(format: "%.2f", $0) } ?? "-" }
        let read = span.map { "  frames read from \(s($0.from)) s to \(s($0.to)) s" } ?? ""
        var lines = ["\(Printable.name(moment))  \(s(seconds)) s  \(ok ? "ok" : "fails")\(read)", "route  (place  arrived  left)"]
        for stop in route {
            var marks: [String] = []
            if stop.passed { marks.append("passed") }
            if stop.hidden { marks.append("hidden") }
            let mark = marks.isEmpty ? "" : "  " + marks.joined(separator: " ")
            lines.append("  \(stop.printed)  \(s(stop.arrived))  \(s(stop.left))\(mark)")
        }
        lines.append("out of sight" + (hidden.isEmpty ? "  never" : ""))
        for span in hidden { lines.append("  \(s(span.from))  \(s(span.to))") }
        lines.append("klump in sight alone" + (klump.isEmpty ? "  never" : ""))
        for span in klump { lines.append("  \(s(span.from))  \(s(span.to))") }
        lines.append("forced  (kind  first  last)" + (forced.isEmpty ? "  none" : ""))
        for showing in forced { lines.append("  \(Printable.name(showing.kind))  \(s(showing.from))  \(s(showing.to))") }
        lines.append("conditions  (condition  from  to)" + (conditions.isEmpty ? "  none" : ""))
        for held in conditions {
            for span in held.spans { lines.append("  \(held.condition)  \(s(span.from))  \(s(span.to))") }
        }
        lines.append("layers  (name  cadence  changes  per second  modal ticks  longest hold)")
        for row in layers {
            let rate = row.perSecond.map { String(format: "%.2f", $0) } ?? "-"
            lines.append(
                "  \(Printable.name(row.name))  \(row.cadence)  \(row.changes)  \(rate)  \(row.modalTicks.map(String.init) ?? "-")  \(row.longestHold)")
        }
        let moving = items.filter { $0.moves > 0 }
        lines.append("items that move  (item  layer  moves  sizes  intervals)" + (moving.isEmpty ? "  none" : ""))
        func counts(_ table: [String: Int]) -> String {
            table.sorted { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }.map { "\($0.key)×\($0.value)" }.joined(separator: ",")
        }
        for row in moving {
            lines.append(
                "  \(MotionMeasures.printable(item: row.item))  \(Printable.name(row.layer))  \(row.moves)  \(counts(row.sizes))  "
                    + "\(counts(row.intervals))\(row.even ? "  even" : "  uneven")")
        }
        if !runs.isEmpty { lines += runLines() }
        if !lightSteps.isEmpty {
            let said = lightSteps.map { "\(String(format: "%.2f", $0.step)) at \(String(format: "%.1f", $0.seconds)) s in \($0.cell)" }
            lines.append("light steps (no threshold yet): " + said.joined(separator: "; "))
        }
        if let contact { lines += contact.lines() }
        return (lines + findingsLines()).joined(separator: "\n")
    }

    /// The findings alone, as the table ends with them: a line of the heading, then one a finding.
    public func findingsLines() -> [String] {
        func s(_ seconds: Double?) -> String { seconds.map { String(format: "%.2f", $0) } ?? "-" }
        var lines = ["findings" + (findings.isEmpty ? "  none" : "")]
        for finding in findings {
            let at = finding.seconds.map { "  at \(s($0)) s" } ?? ""
            lines.append(
                "  \(finding.severity) \(finding.kind) \(MotionMeasures.printable(subject: finding.subject))\(at): "
                    + finding.detail)
        }
        return lines
    }

    /// With `--findings`: the moment's name and whether it holds, then the findings.
    public func findingsText() -> String {
        (["\(Printable.name(moment))  \(ok ? "ok" : "fails")"] + findingsLines()).joined(separator: "\n")
    }

    /// One line a subject: its first `MotionMeasures.mostRuns` runs, then how long it held, how often it changed,
    /// how often a drawing came straight back and its period.
    func runLines() -> [String] {
        func drawing(_ text: String) -> String {
            guard let slash = text.lastIndex(of: "/") else { return Printable.name(text) }
            return Printable.name(String(text[..<slash])) + String(text[slash...])
        }
        var lines = ["runs  (subject  drawings × ticks  longest hold  changes a second  returns  period)"]
        for row in runs.prefix(MotionMeasures.mostRunSubjects) {
            let shown = row.runs.prefix(MotionMeasures.mostRuns).map { "\(drawing($0.drawing)) × \($0.ticks)" }
            let more = row.runs.count - shown.count
            let period = row.period.map { String(format: "%.2f s", Double($0) / MotionMeasures.perSecond) } ?? "none"
            lines.append(
                "  \(MotionMeasures.printable(subject: row.subject))  " + shown.joined(separator: ", ")
                    + (more > 0 ? ", … and \(more) more" : "") + "  hold \(row.longestHold)  "
                    + "\(String(format: "%.2f", row.changesPerSecond)) a second  returns \(row.returns)  period \(period)")
        }
        if runs.count > MotionMeasures.mostRunSubjects {
            lines.append("  and \(runs.count - MotionMeasures.mostRunSubjects) more")
        }
        return lines
    }
}

/// What a measure reads beyond the always: pixels cost a frame read a tick.
public struct MeasureOptions: Equatable {
    public var pops = false
    /// Layers whose pixels are measured: repeats and light steps.
    public var pixels: [String] = []
    public var drift = false
    public var sizes = false
    /// Who covers him, which items appear in the open and what stands on nothing: each tick draws him and a few items.
    public var contact = false
    /// The seconds whose frames the pops, pixels and contact read, both or neither: the ticks before `from` are drawn
    /// and not read, and those after `to` are run and not read. The route, the layers and the runs stay the whole
    /// moment's.
    public var from: Double?
    public var to: Double?

    public init(
        pops: Bool = false, pixels: [String] = [], drift: Bool = false, sizes: Bool = false, contact: Bool = false,
        from: Double? = nil, to: Double? = nil
    ) {
        self.contact = contact
        self.pops = pops
        self.pixels = pixels
        self.drift = drift
        self.sizes = sizes
        self.from = from
        self.to = to
    }

    /// The span inside a run of `seconds`, or nil without one; refused with both numbers when only one is given, when
    /// `from` is not before `to`, or when either lies outside the run.
    func span(in seconds: Double) throws -> Span? {
        switch (from, to) {
        case (nil, nil): return nil
        case (let from?, nil): throw StudioRunError("--from \(Moments.plain(from)) needs --to as well")
        case (nil, let to?): throw StudioRunError("--to \(Moments.plain(to)) needs --from as well")
        case (let from?, let to?):
            guard from.isFinite, to.isFinite, from < to else {
                throw StudioRunError("--from \(Moments.plain(from)) is not before --to \(Moments.plain(to))")
            }
            guard from >= 0, to <= seconds else {
                throw StudioRunError(
                    "--from \(Moments.plain(from)) to --to \(Moments.plain(to)) is outside the run, from 0 to "
                        + "\(Moments.plain(seconds)) s")
            }
            return Span(from: from, to: to)
        }
    }
}

/// The measures of a moment's motion, as pure functions of what a run kept, and the report that runs a moment and
/// applies them. Nothing here takes the renderer's hold: a caller that passes a renderer holds it.
public enum MotionMeasures {
    static let perSecond = Double(FrameSchedule.ticksPerSecond)

    // MARK: The pure measures

    /// Nil positions (out of sight) break the series; a move is a tick whose position differs from the tick before.
    public static func steps(_ positions: [SIMD2<Int>?]) -> StepStats {
        var stats = StepStats()
        var last: SIMD2<Int>?
        var lastMove: Int?
        var hold = 0
        var moved = false
        for (k, position) in positions.enumerated() {
            guard let position else {
                last = nil
                lastMove = nil
                hold = 0
                continue
            }
            if let last {
                if position != last {
                    let size = max(abs(position.x - last.x), abs(position.y - last.y))
                    stats.sizes[size, default: 0] += 1
                    stats.moves += 1
                    stats.largest = max(stats.largest, size)
                    if let lastMove { stats.intervals[k - lastMove, default: 0] += 1 }
                    lastMove = k
                    hold = 0
                    moved = true
                } else if moved {
                    hold += 1
                    stats.longestHold = max(stats.longestHold, hold)
                }
            }
            last = position
        }
        return stats
    }

    /// `changed[k]` is whether the layer was redrawn on tick `k`. The ticks in `breaks` are not the layer's own (the
    /// app redraws every layer on them): the series breaks there, so no interval or hold spans one, and the ticks
    /// after keep their own numbers rather than moving up into its place.
    public static func cadence(_ changed: [Bool], breaks: Set<Int> = []) -> CadenceStats {
        var intervals: [Int: Int] = [:]
        var last: Int?
        var changes = 0, hold = 0, longest = 0
        for (k, redrawn) in changed.enumerated() {
            if breaks.contains(k) {
                last = nil
                hold = 0
            } else if redrawn {
                changes += 1
                if let last { intervals[k - last, default: 0] += 1 }
                last = k
                hold = 0
            } else if last != nil {
                hold += 1
                longest = max(longest, hold)
            }
        }
        // The commonest interval, the shorter of two as common.
        let modal = intervals.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
        return CadenceStats(
            changes: changes, intervals: intervals, modal: modal,
            perSecond: changes >= 2 ? modal.map { perSecond / Double($0) } : nil, longestHold: longest)
    }

    /// The ticks whose changed area is over `factor` times the median of the non-zero areas.
    public static func pops(_ areas: [Int], times factor: Double = 8) -> [Int] {
        guard let median = median(areas) else { return [] }
        return areas.indices.filter { Double(areas[$0]) > factor * median }
    }

    /// The median of the non-zero areas; nil when every one is 0.
    static func median(_ areas: [Int]) -> Double? {
        let sorted = areas.filter { $0 > 0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        let n = sorted.count
        return n % 2 == 1 ? Double(sorted[n / 2]) : Double(sorted[n / 2 - 1] + sorted[n / 2]) / 2
    }

    /// Of the ticks a layer was redrawn on, the share on which no pixel of it changed, and the longest such run.
    public static func repeats(redrawn: [Bool], changedPixels: [Int]) -> (share: Double, longest: Int) {
        var drawn = 0, same = 0, run = 0, longest = 0
        for (k, redrawn) in redrawn.enumerated() where redrawn {
            drawn += 1
            if k < changedPixels.count, changedPixels[k] == 0 {
                same += 1
                run += 1
                longest = max(longest, run)
            } else {
                run = 0
            }
        }
        return (drawn == 0 ? 0 : Double(same) / Double(drawn), longest)
    }

    /// The distinct levels (to three decimals), and the largest step between one tick's level and the next over the
    /// series' range; 0 for a flat series.
    public static func lightSteps(_ levels: [Double]) -> (levels: Int, largestShare: Double) {
        let rounded = levels.map { ($0 * 1000).rounded() / 1000 }
        guard let low = rounded.min(), let high = rounded.max(), high > low else { return (Set(rounded).count, 0) }
        let largest = zip(rounded, rounded.dropFirst()).map { abs($1 - $0) }.max() ?? 0
        return (Set(rounded).count, largest / (high - low))
    }

    /// From states in time order, a run's ticks or the app's samples, and where he stands at each place. A stop for
    /// each run of samples with the same place; between stops, a place whose spot is where he is is a stop he passed,
    /// several places on one spot named together joined by `/`. A spot he has not yet left, or already reached, of
    /// the stop beside it is that stop, not one he passed.
    public static func route(_ samples: [(seconds: Double, state: SceneState)], spots: [String: ManSpot]) -> [RouteStop] {
        let seen = samples.compactMap { sample in sample.state.man.map { (seconds: sample.seconds, man: $0) } }
        // The runs of one place, nil for on his way.
        var runs: [(place: String?, from: Int, to: Int)] = []
        for (i, sample) in seen.enumerated() {
            if let last = runs.last, last.place == sample.man.place {
                runs[runs.count - 1].to = i
            } else {
                runs.append((sample.man.place, i, i))
            }
        }
        func left(after i: Int) -> Double? { i + 1 < seen.count ? seen[i + 1].seconds : nil }
        func names(_ i: Int) -> [String] {
            let here = ManSpot(x: seen[i].man.x, feetRow: seen[i].man.feetRow)
            return spots.filter { $0.value == here }.keys.sorted()
        }
        var stops: [RouteStop] = []
        for (r, run) in runs.enumerated() {
            if let place = run.place {
                stops.append(RouteStop(
                    place: place, arrived: seen[run.from].seconds, left: left(after: run.to),
                    hidden: (run.from...run.to).allSatisfy { seen[$0].man.hidden }, passed: false))
                continue
            }
            // On his way: the spots he goes by, each run of samples on one spot a stop he passed.
            var passed: [(names: [String], from: Int, to: Int)] = []
            for i in run.from...run.to {
                let here = names(i)
                if let last = passed.last, last.to == i - 1, last.names == here {
                    passed[passed.count - 1].to = i
                } else if !here.isEmpty {
                    passed.append((here, i, i))
                }
            }
            let before = r > 0 ? runs[r - 1].place : nil
            let after = r + 1 < runs.count ? runs[r + 1].place : nil
            for group in passed {
                if group.from == run.from, let before, group.names.contains(before) { continue }
                if group.to == run.to, let after, group.names.contains(after) { continue }
                stops.append(RouteStop(
                    place: group.names.joined(separator: "/"), arrived: seen[group.from].seconds,
                    left: left(after: group.to), hidden: (group.from...group.to).allSatisfy { seen[$0].man.hidden },
                    passed: true))
            }
        }
        return stops
    }

    /// Each showing of an event the recipe's steps forced, from the first tick it was up to the last: a new one where
    /// the event is forced again by a word or, forced on, shows again after its length.
    static func forced(_ run: StudioRun) -> [ForcedShowing] {
        var showings: [ForcedShowing] = []
        var last: StudioRun.ForcedTick?
        for (tick, forced) in zip(run.ticks, run.forcedTicks) {
            if let forced, forced == last {
                showings[showings.count - 1].to = tick.seconds
            } else if let forced {
                showings.append(ForcedShowing(kind: forced.kind, from: tick.seconds, to: tick.seconds))
            }
            last = forced
        }
        return showings
    }

    /// When he was out of sight: from the first sample hidden to the first in sight again, or to the last sample.
    /// Each condition that held at some tick, sorted by name, with the spans it held over: from the first tick it held
    /// to the last before it stopped, or to the run's last.
    public static func conditions(_ samples: [(seconds: Double, state: SceneState)]) -> [ConditionSpans] {
        var spans: [String: [Span]] = [:]
        var open: [String: Span] = [:]
        for sample in samples {
            let held = Set(sample.state.flags)
            for (condition, span) in open where !held.contains(condition) {
                spans[condition, default: []].append(span)
                open[condition] = nil
            }
            for condition in held {
                open[condition] = Span(from: open[condition]?.from ?? sample.seconds, to: sample.seconds)
            }
        }
        for (condition, span) in open { spans[condition, default: []].append(span) }
        return spans.keys.sorted().map { ConditionSpans(condition: $0, spans: spans[$0]!) }
    }

    public static func hidden(_ samples: [(seconds: Double, state: SceneState)]) -> [Span] {
        var spans: [Span] = []
        var from: Double?
        for sample in samples {
            guard let man = sample.state.man else { continue }
            if man.hidden, from == nil { from = sample.seconds }
            if !man.hidden, let start = from {
                spans.append(Span(from: start, to: sample.seconds))
                from = nil
            }
        }
        if let from, let last = samples.last { spans.append(Span(from: from, to: last.seconds)) }
        return spans
    }

    /// The klump's span in sight while he is inside, from the first sample to the first without it, or the last.
    public static func klumpAlone(_ samples: [(seconds: Double, state: SceneState)]) -> [Span] {
        var spans: [Span] = []
        var from: Double?
        for sample in samples {
            let alone = sample.state.man?.inside == true && sample.state.klump.map { !$0.hidden } == true
            if alone, from == nil { from = sample.seconds }
            if !alone, let start = from {
                spans.append(Span(from: start, to: sample.seconds))
                from = nil
            }
        }
        if let from, let last = samples.last { spans.append(Span(from: from, to: last.seconds)) }
        return spans
    }

    /// How far the klump's feet may be from the top of his cap on a way, above or below it, in scene pixels.
    static let klumpReach = 16

    /// His box is this many rows tall, so the top of his cap is this far over his feet.
    static let capHeight = ManSprites.pointSize.height

    /// A klump in sight while he is inside (`klump-alone`), and one more than `klumpReach` from his cap's top while
    /// he is in sight on a way (`klump-far`), each run of ticks one finding. A script's hidden step is neither.
    public static func klump(_ samples: [(seconds: Double, state: SceneState)]) -> [MotionFinding] {
        var found: [MotionFinding] = []
        var alone: (start: Int, count: Int)?
        var far: (start: Int, count: Int, worst: Int)?
        func close(alone run: (start: Int, count: Int)) {
            found.append(MotionFinding(
                kind: "klump-alone", subject: "klump", tick: run.start, seconds: samples[run.start].seconds,
                lasted: run.count, rect: nil, value: Double(run.count), floor: 0, severity: "fail",
                detail: "his klump is in sight for \(run.count) ticks while he is inside; it is carried hidden"))
        }
        func close(far run: (start: Int, count: Int, worst: Int)) {
            found.append(MotionFinding(
                kind: "klump-far", subject: "klump", tick: run.start, seconds: samples[run.start].seconds,
                lasted: run.count, rect: nil, value: Double(run.worst), floor: Double(klumpReach), severity: "fail",
                detail: "his klump's feet are \(run.worst) pt from his cap's top on a way for \(run.count) ticks; "
                    + "at most \(klumpReach)"))
        }
        for (k, sample) in samples.enumerated() {
            let man = sample.state.man
            let klump = sample.state.klump.flatMap { $0.hidden ? nil : $0 }
            if man?.inside == true, klump != nil {
                alone = (alone?.start ?? k, (alone?.count ?? 0) + 1)
            } else if let run = alone {
                close(alone: run)
                alone = nil
            }
            var distance = 0
            if let man, let klump, man.onWay, !man.hidden {
                distance = abs(klump.feetRow - (man.feetRow - capHeight))
            }
            if distance > klumpReach {
                far = (far?.start ?? k, (far?.count ?? 0) + 1, max(far?.worst ?? 0, distance))
            } else if let run = far {
                close(far: run)
                far = nil
            }
        }
        if let alone { close(alone: alone) }
        if let far { close(far: far) }
        return found
    }

    /// A man who shows whole where he was inside, or goes inside whole from sight, with no door open and no way
    /// on either tick (`appears`). A script's hidden step is not inside, so it gives none.
    public static func appearances(_ samples: [(seconds: Double, state: SceneState)]) -> [MotionFinding] {
        var found: [MotionFinding] = []
        for k in samples.indices.dropFirst() {
            guard let last = samples[k - 1].state.man, let man = samples[k].state.man else { continue }
            let showed = last.inside && !man.inside && !man.hidden
            let vanished = !last.hidden && !last.inside && man.inside
            guard showed || vanished else { continue }
            let covered = last.onWay || man.onWay || (last.door ?? 0) > 0 || (man.door ?? 0) > 0
            guard !covered else { continue }
            let at = samples[k].seconds
            found.append(MotionFinding(
                kind: "appears", subject: "man", tick: k, seconds: at, lasted: 1, rect: nil, value: 1, floor: nil,
                severity: "fail",
                detail: "he \(showed ? "shows" : "goes") whole at (\(man.x), \(man.feetRow)) in one tick with no "
                    + "door and no way"))
        }
        return found
    }

    /// His pose at the first sample, then each change of it.
    public static func poses(_ samples: [(seconds: Double, state: SceneState)]) -> [PoseStop] {
        var poses: [PoseStop] = []
        for sample in samples {
            guard let man = sample.state.man, poses.last?.pose != man.pose else { continue }
            poses.append(PoseStop(pose: man.pose, from: sample.seconds))
        }
        return poses
    }

    /// Where two routes differ: another order of places, or an arrival more than `slack` seconds apart. One line each.
    /// Only the stops where he stood are compared; a place he passed is for reading.
    public static func routeDifferences(_ a: [RouteStop], _ b: [RouteStop], slack: Double = 1) -> [String] {
        let stoodA = a.filter { !$0.passed }, stoodB = b.filter { !$0.passed }
        func order(_ stops: [RouteStop]) -> String { stops.map(\.printed).joined(separator: " → ") }
        guard stoodA.map(\.place) == stoodB.map(\.place) else {
            return ["the places differ: \(order(stoodA)) against \(order(stoodB))"]
        }
        return zip(stoodA, stoodB).compactMap { x, y in
            guard abs(x.arrived - y.arrived) > slack else { return nil }
            return "\(x.printed): arrived at \(Moments.plain(x.arrived)) s against "
                + "\(Moments.plain(y.arrived)) s, more than \(Moments.plain(slack)) s apart"
        }
    }

    /// For each item present at both sizes: its distance to the left edge or to the right edge is the same at both,
    /// and its distance to the horizon's row; otherwise one line naming the item and the shift.
    public static func sizeShift(
        _ a: [ItemState], width aWidth: Int, horizon aHorizon: Int, _ b: [ItemState], width bWidth: Int, horizon bHorizon: Int
    ) -> [String] {
        var lines: [String] = []
        for one in a {
            guard let other = b.first(where: { $0.item == one.item && $0.copy == one.copy }) else { continue }
            let keepsLeft = one.x == other.x
            let keepsRight = aWidth - one.x == bWidth - other.x
            let keepsHorizon = aHorizon - one.y == bHorizon - other.y
            guard !(keepsLeft || keepsRight) || !keepsHorizon else { continue }
            let copy = one.copy > 0 ? " copy \(one.copy)" : ""
            lines.append(
                "\(Printable.name(one.item))\(copy) stands at (\(one.x), \(one.y)) at \(aWidth) wide and at "
                    + "(\(other.x), \(other.y)) at \(bWidth) wide: \(one.x) and \(other.x) from the left, "
                    + "\(aWidth - one.x) and \(bWidth - other.x) from the right, \(aHorizon - one.y) and "
                    + "\(bHorizon - other.y) above the horizon")
        }
        return lines
    }

    // MARK: Held drawings

    /// A drawing that comes back after another held under this many ticks is a return: a flicker rather than a pose.
    public static let returnWithin = 6
    /// The most runs of a subject the table writes.
    static let mostRuns = 24
    /// The most subjects the runs table writes, his row included; the JSON keeps every row.
    static let mostRunSubjects = 10

    /// The runs of equal drawings in a series, one a stretch; nil ends a run and makes none.
    public static func runs(_ drawings: [String?]) -> [FrameRun] {
        var runs: [FrameRun] = []
        var open = false
        for (k, drawing) in drawings.enumerated() {
            guard let drawing else {
                open = false
                continue
            }
            if open, runs[runs.count - 1].drawing == drawing {
                runs[runs.count - 1].ticks += 1
            } else {
                runs.append(FrameRun(drawing: drawing, from: k, ticks: 1))
                open = true
            }
        }
        return runs
    }

    /// The runs whose drawing is the one two runs back, straight after a run held under `returnWithin` ticks that
    /// itself came straight after it: no tick out of sight between.
    public static func returns(_ runs: [FrameRun]) -> Int {
        guard runs.count >= 3 else { return 0 }
        return (2..<runs.count).filter { i in
            let (a, b, c) = (runs[i - 2], runs[i - 1], runs[i])
            return c.drawing == a.drawing && b.ticks < returnWithin && a.from + a.ticks == b.from && b.from + b.ticks == c.from
        }.count
    }

    /// He first, then the rest by what is worth reading: the most returns, then a longest hold under `returnWithin`,
    /// then a period; ties in the order found.
    static func sortedByInterest(_ rows: [RunRow]) -> [RunRow] {
        func rank(_ row: RunRow) -> (Int, Int, Int) {
            (row.returns, row.longestHold < returnWithin ? 1 : 0, row.period != nil ? 1 : 0)
        }
        let man = rows.filter { $0.subject == "man" }
        let rest = rows.enumerated().filter { $0.element.subject != "man" }.sorted { a, b in
            let (x, y) = (rank(a.element), rank(b.element))
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
        return man + rest
    }

    /// How often the drawing changed from one run to the one straight after it, a second of the `length` ticks.
    static func changes(_ runs: [FrameRun], of length: Int) -> Double {
        guard length > 0, runs.count > 1 else { return 0 }
        let changed = (1..<runs.count).filter { runs[$0 - 1].from + runs[$0 - 1].ticks == runs[$0].from }.count
        return Double(changed) / (Double(length) / perSecond)
    }

    /// The smallest lag from 2 at which the series equals itself over at least two whole cycles; nil for a series
    /// that never changes or never repeats. A rounded sway lands a pixel either way on a value halfway between two
    /// from one cycle to the next, so one in twenty of the series' changes may differ.
    public static func period(_ series: [Int]) -> Int? {
        guard let first = series.first, series.contains(where: { $0 != first }) else { return nil }
        let changes = zip(series, series.dropFirst()).filter { $0 != $1 }.count
        let slack = changes / 20
        var lag = 2
        while 2 * lag <= series.count {
            var off = 0
            for i in 0..<(series.count - lag) where series[i] != series[i + lag] {
                off += 1
                if off > slack { break }
            }
            if off <= slack { return lag }
            lag += 1
        }
        return nil
    }

    /// The period of what is drawn and where it stands together: a tick out of sight is a value of its own.
    static func period(_ drawings: [String?], _ positions: [SIMD2<Int>?]) -> Int? {
        var ids: [String: Int] = [:]
        let series = zip(drawings, positions).map { drawing, position -> Int in
            let key = drawing.map { "\($0)@\(position?.x ?? 0),\(position?.y ?? 0)" } ?? ""
            if let id = ids[key] { return id }
            ids[key] = ids.count
            return ids.count - 1
        }
        return period(series)
    }

    /// An item's own period in ticks: its track's loop, or its flipbook's frames over its rate, the longer of the
    /// two; nil without either. A flipbook that holds on its last frame, or has one frame, has no round.
    public static func declaredPeriod(item: String, doc: SceneDoc) -> Int? {
        var id = item
        if let mark = id.lastIndex(of: "#"), Int(id[id.index(after: mark)...]) != nil { id = String(id[..<mark]) }
        guard let found = doc.layers.lazy.flatMap(\.items).first(where: { $0.id == id }) else { return nil }
        var ticks: [Int] = []
        if let name = found.track, let track = doc.tracks[name], track.loop > 0 {
            ticks.append(Int((track.loop * perSecond).rounded()))
        }
        if let name = found.sprite, let book = doc.sprites[name], !book.hold, book.frameCount > 1, book.fps > 0 {
            ticks.append(Int((Double(book.frameCount) / book.fps * perSecond).rounded()))
        }
        return ticks.max()
    }

    // MARK: Runs

    /// The mean colour of each layer at `at` in a run that starts there, against the same layer in a run that starts
    /// 20 scene minutes earlier at `speed` and reaches `at`, both on the same tick; CIE76 ΔE by layer name. The man's layer is left out:
    /// he stands where each run's own walk left him. `followSpeed: false` leaves the cadences as at real speed, the
    /// planted fault this measure must see.
    public static func colourDrift(
        file: URL, at: String, renderer: SceneRenderer, speed: Double = 1800, followSpeed: Bool = true
    ) throws -> [String: Double] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = ShotOptions.stockholmZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        guard let target = formatter.date(from: at) else {
            throw StudioRunError("drift: \(Printable.quoted(at)) is not a time like 2026-10-26T16:30")
        }
        guard speed.isFinite, speed > 0 else { throw StudioRunError("drift: a speed above 0, not \(speed)") }
        let earlier = formatter.string(from: target.addingTimeInterval(-20 * 60))
        let there = try StudioRun(file: file, source: .recipe(Moment(name: "drift", at: at)), renderer: renderer)
        // A light's fade runs on the scene's seconds, which the sped run covers in a moment: both runs draw each
        // light settled, so only what a layer shows by its own clock is compared.
        there.scene.lightsSettled = true
        try there.advance()
        let sped = try StudioRun(
            file: file,
            source: .recipe(Moment(name: "drift", at: earlier, steps: [Moment.Step(at: 0, do: "speed \(Moments.plain(speed))")])),
            renderer: renderer)
        sped.cadencesFollowSpeed = followSpeed
        sped.scene.lightsSettled = true
        // 20 scene minutes at `speed` take 1200 / speed seconds and the tick that applies it; a run never hangs, so it
        // stops at four times that and says so.
        let cap = 4 * (Int((20 * 60 / speed * perSecond).rounded(.up)) + 2)
        while (sped.ticks.last?.scene.date ?? .distantPast) < target {
            guard sped.ticks.count < cap else {
                throw StudioRunError(
                    "drift: the sped run did not reach \(Printable.quoted(at)) in \(cap) ticks at speed \(Moments.plain(speed))")
            }
            try sped.advance()
        }
        // The run that starts there is taken to the same tick, so what moves with the scene's seconds (clouds,
        // flipbooks, rain) is at the same phase in both; its day moves on by under a second of real time.
        while there.ticks.count < sped.ticks.count { try there.advance() }
        var drift: [String: Double] = [:]
        for (i, name) in there.layerNames.enumerated() where there.doc.layers[i].kind != .man {
            drift[name] = Colour.deltaE(mean(try there.layerImage(i)), mean(try sped.layerImage(i)))
        }
        return drift
    }

    static func mean(_ raster: Raster) -> SIMD3<Double> {
        var sum = SIMD3<Double>.zero
        for i in 0..<(raster.width * raster.height) {
            sum += SIMD3(Double(raster.rgb[3 * i]), Double(raster.rgb[3 * i + 1]), Double(raster.rgb[3 * i + 2]))
        }
        return sum / Double(max(raster.width * raster.height, 1))
    }

    /// A moment run for `moment.seconds` from `moment.source` and measured. It draws only when an option needs
    /// pixels.
    public static func report(
        moment: ResolvedMoment, file: URL, size: (width: Int, height: Int)? = nil, options: MeasureOptions,
        renderer: SceneRenderer, change: ((inout SceneDoc) -> Void)? = nil
    ) throws -> MotionReport {
        let span = try options.span(in: moment.seconds)
        let draws = options.pops || !options.pixels.isEmpty || options.contact
        let run = try StudioRun(file: file, source: moment.source, size: size, renderer: renderer, draws: draws, change: change)
        let layers = run.doc.layers
        let theme = layers.indices.filter { !layers[$0].kind.isEngine && layers[$0].kind != .man }
        var measured: [(name: String, index: Int)] = []
        for name in options.pixels {
            guard let index = run.layerNames.firstIndex(of: name) else {
                throw StudioRunError("--pixels: the scene has no layer called \(Printable.name(name))")
            }
            measured.append((name, index))
        }

        var tracks = ItemTracks()
        var pixels = measured.map { _ in LayerPixels() }
        var frames = FrameChanges()
        var light = LightTracker()
        var contact = ContactTracker()
        // The ticks whose frames were read, in order: every tick without a span.
        var read: [Int] = []
        let seconds = moment.seconds
        while (run.ticks.last?.seconds ?? -1) < seconds {
            let tick = try run.advance()
            for layer in theme { tracks.add(run.items(layer: layer), layer: layers[layer].name) }
            tracks.close()
            if let span, tick.seconds < span.from || tick.seconds > span.to { continue }
            read.append(tick.tick)
            for (k, layer) in measured.enumerated() { pixels[k].add(try run.layerPixels(layer.index), adds: layers[layer.index].kind == .lights) }
            if options.pops {
                let frame = try run.frame()
                frames.add(frame)
                light.add(frame, tick: tick.tick, seconds: tick.seconds)
            }
            if options.contact { try contact.add(run: run, tick: tick) }
        }

        var findings: [MotionFinding] = []
        // His jumps, as the check's own M1 finds them.
        let graph = MotionChecks.placeGraph(run.doc, (run.width, run.height))
        let jumps = MotionChecks.m1Problems(
            run.placements, horizonRow: run.horizonRow, cuts: MotionChecks.rideCuts(run.doc, graph),
            hiddenWay: { MotionChecks.hiddenWay(run.doc, graph, from: $0, to: $1) },
            placeSpot: { name in graph.point(name).map { (x: $0.x, y: $0.y) } })
        for jump in jumps {
            findings.append(MotionFinding(
                kind: "jump", subject: "man", tick: nil, seconds: nil, lasted: 1, rect: nil, value: 1, floor: nil,
                severity: "fail", detail: jump.detail))
        }
        // The klump seen with him, and a man who shows or goes whole on a spot.
        let sampled = run.ticks.map { (seconds: $0.seconds, state: $0.scene) }
        findings += klump(sampled) + appearances(sampled)
        // The recipe's steps that set nothing: one that waited for its `when` and gave up, and one the run never
        // reached. Each is said, so a recipe never sets the scene other than it reads without a word.
        for (i, applied) in run.appliedAt.enumerated() where applied == nil {
            let gaveUp = run.gaveUp.contains(i)
            findings.append(MotionFinding(
                kind: gaveUp ? "gave-up" : "not-applied", subject: "step:\(i)", tick: nil, seconds: nil, lasted: 1,
                rect: nil, value: 1, floor: nil, severity: "note",
                detail: gaveUp
                    ? "the recipe's step \(i) waited for its when and gave up: nothing of it was applied"
                    : "the recipe's step \(i) was not applied by the run's last tick"))
        }

        // The app's own redraws of every layer, on tick 0 and when a step refreshes, are not a layer's cadence nor its
        // repeats: its series breaks on them.
        let appsOwn = Set(run.ticks.filter { $0.tick == 0 || $0.refreshed }.map(\.tick))
        let rows = run.layerNames.enumerated().map { i, name -> LayerRow in
            let stats = cadence(run.ticks.map { $0.drawn.contains(i) }, breaks: appsOwn)
            return LayerRow(
                name: name, cadence: layers[i].cadence, changes: stats.changes, perSecond: stats.perSecond,
                modalTicks: stats.modal, longestHold: stats.longestHold)
        }

        var items: [ItemRow] = []
        for (key, track) in tracks.order.map({ ($0, tracks.series[$0]!) }) {
            let stats = steps(track.positions)
            func text(_ table: [Int: Int]) -> [String: Int] {
                Dictionary(uniqueKeysWithValues: table.map { (String($0.key), $0.value) })
            }
            items.append(ItemRow(
                item: key, layer: track.layer, moves: stats.moves, sizes: text(stats.sizes),
                intervals: text(stats.intervals), even: stats.isEven))
            guard !stats.isEven else { continue }
            let kinds = max(stats.sizes.count, stats.intervals.count)
            let first = track.positions.firstIndex { $0 != nil }
            findings.append(MotionFinding(
                kind: "uneven-steps", subject: "item:\(key)", tick: first, seconds: first.map { Double($0) / perSecond },
                lasted: track.positions.filter { $0 != nil }.count, rect: nil, value: Double(kinds), floor: 1,
                severity: "note",
                detail: "\(printable(item: key)) in \(Printable.name(track.layer)) moves \(stats.moves) times in sizes "
                    + "\(listed(stats.sizes)) scene pixels and intervals \(listed(stats.intervals)) ticks; even steps "
                    + "have one of each"))
        }

        // Each drawing held and returning, and the period of what moves or changes its drawing.
        let seen = run.ticks.map(\.scene.man)
        var subjects: [(subject: String, drawings: [String?], positions: [SIMD2<Int>?], declared: Int?)] = [(
            "man", seen.map { $0.flatMap { $0.hidden ? nil : "\($0.pose)/\($0.frame)" } },
            seen.map { $0.flatMap { $0.hidden ? nil : SIMD2($0.x, $0.feetRow) } }, nil)]
        for key in tracks.order {
            subjects.append((
                "item:\(key)", tracks.drawings[key]!, tracks.series[key]!.positions,
                declaredPeriod(item: key, doc: run.doc)))
        }
        var runRows: [RunRow] = []
        var periods: [String: Int] = [:]
        for one in subjects {
            let found = runs(one.drawings)
            let varies = Set(found.map(\.drawing)).count > 1
            let own = one.declared ?? period(one.drawings, one.positions)
            if let own { periods[one.subject] = own }
            // He is shown when he changes his drawing or moves; a thing only when its drawing changes: one that only
            // moves has no flipbook to count.
            guard varies || (one.subject == "man" && steps(one.positions).moves > 0) else { continue }
            runRows.append(RunRow(
                subject: one.subject, runs: found, longestHold: found.map(\.ticks).max() ?? 0,
                changesPerSecond: changes(found, of: one.drawings.count), returns: returns(found), period: own))
        }
        // The JSON keeps every row, sorted as the table shows them. A watch shorter than a motion's period shows less
        // than one round of it, a thing that only moves too.
        runRows = sortedByInterest(runRows)
        if let watch = moment.moment.lastWatch {
            let length = watch.to - watch.from
            for region in watch.regions ?? [] {
                let subject: String
                switch region {
                case .man: subject = "man"
                case .item(let id): subject = "item:\(id)"
                default: continue
                }
                guard let ticks = periods[subject], Double(ticks) / perSecond > length else { continue }
                findings.append(MotionFinding(
                    kind: "short-watch", subject: subject, tick: nil, seconds: nil, lasted: 1, rect: nil,
                    value: Double(ticks) / perSecond, floor: length, severity: "note",
                    detail: "\(printable(subject: subject)) has a period of \(Moments.plain(Double(ticks) / perSecond)) s "
                        + "and the watch is \(Moments.plain(length)) s: it shows less than one round"))
            }
        }

        // The pops and the pixels count only the ticks read: `frames` and `pixels` hold one entry for each of `read`.
        if options.pops {
            let median = Self.median(frames.areas) ?? 0
            for k in pops(frames.areas) {
                let tick = read[k]
                let redrawn = run.ticks[tick].drawn.map { Printable.name(run.layerNames[$0]) }.joined(separator: ", ")
                findings.append(MotionFinding(
                    kind: "pop", subject: "frame", tick: tick, seconds: run.ticks[tick].seconds, lasted: 1,
                    rect: frames.rects[k], value: Double(frames.areas[k]), floor: 8 * median, severity: "note",
                    detail: "\(frames.areas[k]) pixels change in one tick, over 8 times the run's median; redrawn: "
                        + (redrawn.isEmpty ? "none" : redrawn)))
            }
        }

        for (k, layer) in measured.enumerated() {
            let redrawn = read.map { !appsOwn.contains($0) && run.ticks[$0].drawn.contains(layer.index) }
            let repeated = repeats(redrawn: redrawn, changedPixels: pixels[k].changed)
            let subject = "layer:\(layer.name)"
            if repeated.share > 0 {
                findings.append(MotionFinding(
                    kind: "repeat", subject: subject, tick: nil, seconds: nil, lasted: repeated.longest, rect: nil,
                    value: repeated.share, floor: 0, severity: "note",
                    detail: "\(Printable.name(layer.name)) is redrawn without a pixel changing on "
                        + "\(String(format: "%.0f", repeated.share * 100)) % of its redraws, at most "
                        + "\(repeated.longest) in a row"))
            }
            let levels = pixels[k].levels
            let light = lightSteps(levels)
            findings.append(MotionFinding(
                kind: "light-steps", subject: subject, tick: nil, seconds: nil, lasted: levels.count,
                rect: pixels[k].box, value: Double(light.levels), floor: nil, severity: "note",
                detail: "\(Printable.name(layer.name))'s light takes \(light.levels) levels, its largest step "
                    + "\(String(format: "%.0f", light.largestShare * 100)) % of its range"))
        }

        var contactReport: ContactReport?
        if options.contact {
            let (table, found) = contact.report()
            contactReport = table
            findings += found
        }

        if options.drift {
            guard let at = moment.moment.at else {
                throw StudioRunError("--drift: the moment \(Printable.name(moment.moment.name)) gives no at")
            }
            let drift = try colourDrift(file: file, at: at, renderer: renderer)
            for name in drift.keys.sorted() where drift[name]! > 1 {
                findings.append(MotionFinding(
                    kind: "colour-drift", subject: "layer:\(name)", tick: nil, seconds: nil, lasted: 1, rect: nil,
                    value: drift[name]!, floor: 1, severity: "fail",
                    detail: "\(Printable.name(name)) at \(Printable.quoted(at)) reached at speed 1800 is ΔE "
                        + "\(String(format: "%.2f", drift[name]!)) from the same minute at real speed; at most 1"))
            }
        }

        if options.sizes {
            var ends: [StudioRun] = []
            for window in [(width: 960, height: 600), ShotOptions.fullSize] {
                let sized = try StudioRun(
                    file: file, source: moment.source, size: window, renderer: renderer, draws: false, change: change)
                try sized.advance(to: seconds)
                ends.append(sized)
            }
            for layer in theme {
                let lines = sizeShift(
                    ends[0].items(layer: layer), width: ends[0].width, horizon: ends[0].horizonRow,
                    ends[1].items(layer: layer), width: ends[1].width, horizon: ends[1].horizonRow)
                for line in lines {
                    findings.append(MotionFinding(
                        kind: "size-shift", subject: "layer:\(layers[layer].name)", tick: nil, seconds: seconds,
                        lasted: 1, rect: nil, value: 1, floor: nil, severity: "fail", detail: line))
                }
            }
        }

        // The fails first, then those that lasted longest, otherwise in the order found.
        let ordered = findings.enumerated().sorted { a, b in
            let (x, y) = (a.element, b.element)
            if (x.severity == "fail") != (y.severity == "fail") { return x.severity == "fail" }
            if x.lasted != y.lasted { return x.lasted > y.lasted }
            return a.offset < b.offset
        }.map(\.element)
        let samples = run.ticks.map { (seconds: $0.seconds, state: $0.scene) }
        return MotionReport(
            moment: moment.moment.name, seconds: seconds, ok: !ordered.contains { $0.severity == "fail" },
            findings: ordered, route: route(samples, spots: run.placeSpots), hidden: hidden(samples),
            klump: klumpAlone(samples), forced: forced(run), conditions: conditions(samples), poses: poses(samples), layers: rows, items: items, contact: contactReport, runs: runRows,
            span: span, steps: stepRows(run), lightSteps: light.largest)
    }

    /// Each step of the recipe with the tick and second the run applied it on.
    static func stepRows(_ run: StudioRun) -> [StepRow] {
        run.stepWords.enumerated().map { i, word in
            let tick = i < run.appliedAt.count ? run.appliedAt[i] : nil
            return StepRow(index: i, word: word, tick: tick, seconds: tick.map { Double($0) / perSecond })
        }
    }

    /// An item's key as the table prints it: its id through `Printable.name`, and a copy past the first as `#<n>`.
    static func printable(item key: String) -> String {
        if let mark = key.lastIndex(of: "#"), let copy = Int(key[key.index(after: mark)...]), copy > 0 {
            return Printable.name(String(key[..<mark])) + "#\(copy)"
        }
        return Printable.name(key)
    }

    /// A finding's subject as the table prints it: `layer:` and `item:` with the theme's name through
    /// `Printable.name`; the tool's own words ("man", "frame") as they are.
    static func printable(subject: String) -> String {
        if subject.hasPrefix("layer:") { return "layer:" + Printable.name(String(subject.dropFirst(6))) }
        if subject.hasPrefix("item:") { return "item:" + printable(item: String(subject.dropFirst(5))) }
        if subject.hasPrefix("down:") { return "down:" + Printable.name(String(subject.dropFirst(5))) }
        // "step:<n>" is the tool's own, a number.
        if subject.hasPrefix("step:"), Int(subject.dropFirst(5)) != nil { return subject }
        return subject == "man" || subject == "frame" ? subject : Printable.name(subject)
    }

    static func listed(_ table: [Int: Int]) -> String {
        table.keys.sorted().map { "\($0) (\(table[$0]!)×)" }.joined(separator: ", ")
    }

    /// Each theme item's position a tick, nil while it is not drawn, by its id (and its copy, past the first).
    struct ItemTracks {
        var series: [String: (layer: String, positions: [SIMD2<Int>?])] = [:]
        var order: [String] = []
        /// Each key's drawing a tick, "<source>/<frame>", nil while it is not drawn.
        var drawings: [String: [String?]] = [:]
        var ticks = 0

        mutating func add(_ states: [ItemState], layer: String) {
            for state in states {
                let key = state.copy > 0 ? "\(state.item)#\(state.copy)" : state.item
                if series[key] == nil {
                    series[key] = (layer, Array(repeating: nil, count: ticks))
                    drawings[key] = Array(repeating: nil, count: ticks)
                    order.append(key)
                }
                if drawings[key]!.count == ticks { drawings[key]!.append("\(state.source)/\(state.frame)") }
                // The first state of a key on a tick is its position.
                if series[key]!.positions.count == ticks { series[key]!.positions.append(SIMD2(state.x, state.y)) }
            }
        }

        /// The tick is over: a key not seen on it was not drawn.
        mutating func close() {
            ticks += 1
            for key in order where series[key]!.positions.count < ticks {
                series[key]!.positions.append(nil)
                drawings[key]!.append(nil)
            }
        }
    }

    /// A layer's pixels a tick: how many changed from the tick before, and its light, summed now and divided at the
    /// end by the box that holds all it drew.
    struct LayerPixels {
        var changed: [Int] = []
        var sums: [Double] = []
        var last: [UInt8]?
        var bounds: (x0: Int, y0: Int, x1: Int, y1: Int)?

        /// `adds` is a layer that adds light to what lies under it: its pixels carry alpha 0, so a pixel is drawn when
        /// any channel is above 0, and its light is its colour's, at whole alpha.
        mutating func add(_ image: RGBAImage, adds: Bool = false) {
            let n = min(image.width * image.height, image.pixels.count / 4)
            let width = max(image.width, 1)
            let p = image.pixels
            let previous = last ?? [UInt8](repeating: 0, count: p.count)
            var differing = 0
            var sum = 0.0
            var bounds = self.bounds
            // A pixel at a time as one word, which a debug build also runs fast enough for a frame a tick.
            p.withUnsafeBytes { now in
                previous.withUnsafeBytes { before in
                    let words = now.bindMemory(to: UInt32.self), old = before.bindMemory(to: UInt32.self)
                    for i in 0..<n {
                        let word = words[i]
                        if word != old[i] { differing += 1 }
                        guard word != 0 else { continue }
                        let o = 4 * i
                        let a = adds ? 255 : p[o + 3]
                        guard a != 0 else { continue }
                        let alpha = Double(a) / 255
                        // Unpremultiplied, decoded to linear light, weighed as luminance, times its alpha.
                        func channel(_ c: UInt8) -> Double { Colour.decode(min(255, Double(c) / alpha)) }
                        sum += (0.2126 * channel(p[o]) + 0.7152 * channel(p[o + 1]) + 0.0722 * channel(p[o + 2])) * alpha
                        let x = i % width, y = i / width
                        if let b = bounds {
                            bounds = (min(b.x0, x), min(b.y0, y), max(b.x1, x), max(b.y1, y))
                        } else {
                            bounds = (x, y, x, y)
                        }
                    }
                }
            }
            self.bounds = bounds
            changed.append(differing)
            sums.append(sum)
            last = p
        }

        var box: PixelRect? { bounds.map { PixelRect(x: $0.x0, y: $0.y0, w: $0.x1 - $0.x0 + 1, h: $0.y1 - $0.y0 + 1) } }

        /// Each tick's light over the box's area: never a mean over the whole frame, where a small lamp vanishes.
        var levels: [Double] {
            let area = Double(max(box.map { $0.w * $0.h } ?? 1, 1))
            return sums.map { $0 / area }
        }
    }

    /// The mean luma (Rec. 709 over the 0–1 channels) of each `size` × `size` pixel cell of a raster, row by row;
    /// a cell at the edge is the part inside. Also the cells' pixel extents, for naming one.
    static func cellMeans(_ raster: Raster, size: Int) -> [Double] {
        let columns = (raster.width + size - 1) / size, rows = (raster.height + size - 1) / size
        var sums = [Double](repeating: 0, count: columns * rows)
        raster.rgb.withUnsafeBufferPointer { rgb in
            for y in 0..<raster.height {
                let row = (y / size) * columns
                for cx in 0..<columns {
                    // One cell's run of this pixel row, summed in integers.
                    var red = 0, green = 0, blue = 0
                    var o = 3 * (y * raster.width + cx * size)
                    for _ in 0..<min(size, raster.width - cx * size) {
                        red += Int(rgb[o])
                        green += Int(rgb[o + 1])
                        blue += Int(rgb[o + 2])
                        o += 3
                    }
                    sums[row + cx] += 0.2126 * Double(red) + 0.7152 * Double(green) + 0.0722 * Double(blue)
                }
            }
        }
        for cy in 0..<rows {
            for cx in 0..<columns {
                let w = min(size, raster.width - cx * size), h = min(size, raster.height - cy * size)
                sums[cy * columns + cx] /= 255 * Double(w * h)
            }
        }
        return sums
    }

    /// The cell at index `i` of a raster's grid, in points: `scale` pixels a point, `cell` points a side.
    static func cellRect(_ i: Int, width: Int, height: Int, cell: Int, scale: Int) -> PixelRect {
        let size = cell * scale
        let columns = (width + size - 1) / size
        let x = (i % columns) * size, y = (i / columns) * size
        return PixelRect(
            x: x / scale, y: y / scale, w: (min(size, width - x) + scale - 1) / scale,
            h: (min(size, height - y) + scale - 1) / scale)
    }

    /// The change in mean light in each `cell` × `cell` point cell from `previous` to `now`, as a magnitude 0–1,
    /// the cells in points and row by row. `scale` is the pixels a point of the rasters.
    static func lightSteps(previous: Raster, now: Raster, cell: Int = 12, scale: Int = 1) -> [(cell: PixelRect, step: Double)] {
        guard previous.width == now.width, previous.height == now.height else { return [] }
        let before = cellMeans(previous, size: cell * scale), after = cellMeans(now, size: cell * scale)
        return after.indices.map { i in
            (cellRect(i, width: now.width, height: now.height, cell: cell, scale: scale), abs(after[i] - before[i]))
        }
    }

    /// The largest step of light in a cell at each tick read, kept as the means of the frame before; the three
    /// largest ticks are `largest`.
    struct LightTracker {
        var previous: [Double]?
        var best: [LightStep] = []

        mutating func add(_ frame: Raster, tick: Int, seconds: Double) {
            // The frames are a pixel a point.
            let means = MotionMeasures.cellMeans(frame, size: 12)
            defer { previous = means }
            guard let previous, previous.count == means.count else { return }
            var top = 0
            for i in means.indices where abs(means[i] - previous[i]) > abs(means[top] - previous[top]) { top = i }
            let step = abs(means[top] - previous[top])
            guard step > 0 else { return }
            best.append(LightStep(
                tick: tick, seconds: seconds,
                cell: MotionMeasures.cellRect(top, width: frame.width, height: frame.height, cell: 12, scale: 1), step: step))
        }

        var largest: [LightStep] { Array(best.sorted { $0.step > $1.step }.prefix(3)) }
    }

    /// The composed frame's changed pixels a tick, and their box; 0 and nil on the first tick.
    struct FrameChanges {
        var areas: [Int] = []
        var rects: [PixelRect?] = []
        var last: Raster?

        mutating func add(_ frame: Raster) {
            defer { last = frame }
            guard let last, last.width == frame.width, last.height == frame.height else {
                areas.append(0)
                rects.append(nil)
                return
            }
            var count = 0
            var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
            for i in 0..<(frame.width * frame.height) {
                let o = 3 * i
                guard last.rgb[o] != frame.rgb[o] || last.rgb[o + 1] != frame.rgb[o + 1] || last.rgb[o + 2] != frame.rgb[o + 2]
                else { continue }
                count += 1
                let x = i % frame.width, y = i / frame.width
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
            }
            areas.append(count)
            rects.append(count > 0 ? PixelRect(x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1) : nil)
        }
    }
}
