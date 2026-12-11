import CozyCore
import Foundation
import SceneEngine

/// What became of one of a moment's expectations over a run.
public struct ExpectationResult: Codable, Equatable {
    public var index: Int
    public var holds: Bool
    /// When it first held; for `never`, when it was broken.
    public var seconds: Double?
    /// What was expected, and what the state was where it failed.
    public var detail: String
    /// False for an expectation that was not judged here (the app cannot see what a sight atom asks): `holds` is then
    /// false and it is not a failure.
    public var judged: Bool

    public init(index: Int, holds: Bool, seconds: Double?, detail: String, judged: Bool = true) {
        self.index = index
        self.holds = holds
        self.seconds = seconds
        self.detail = detail
        self.judged = judged
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        index = try values.decode(Int.self, forKey: .index)
        holds = try values.decode(Bool.self, forKey: .holds)
        seconds = try values.decodeIfPresent(Double.self, forKey: .seconds)
        detail = try values.decode(String.self, forKey: .detail)
        judged = try values.decodeIfPresent(Bool.self, forKey: .judged) ?? true
    }

    /// How a line says what became of it: "holds", "does not hold" or "is not judged".
    public var verdict: String { !judged ? "is not judged" : holds ? "holds" : "does not hold" }
}

/// A moment's `expect` judged over the states of a run: its own run's ticks, or the app's states as `stage` samples
/// them.
public enum Expectations {
    /// The run a moment needs to be judged: its watch, its steps' waits and its expectations, a second more, at
    /// most `Moments.longestRun`, or `Moments.longestAgentRun` for a moment played as an agent.
    public static func seconds(_ moment: Moment) -> Double {
        // The latest second each step can come at: its own `at`, not before the step before it, or the step before
        // it, the whole of its `within` and then its `wait`.
        var stepTime = 0.0
        for step in moment.steps ?? [] {
            if let at = step.at {
                stepTime = max(stepTime, at)
            } else {
                stepTime += (step.within ?? Moments.defaultWait) + (step.wait ?? 0)
            }
        }
        // An agent's steps are played on the same seconds, and the play runs until the last of them.
        for step in moment.agent ?? [] { stepTime = max(stepTime, step.at) }
        let expectations = moment.expect ?? []
        let afterWithin = expectations.filter { $0.after != nil }.compactMap(\.within).max() ?? 0
        var longest = max(moment.lastWatch?.to ?? 0, stepTime + afterWithin)
        for expectation in expectations {
            if let by = expectation.by { longest = max(longest, by) }
            if let at = expectation.at { longest = max(longest, at) }
        }
        let seconds = longest + 1
        // A number that is not one (NaN) is no run at all; `problems` names it.
        let cap = moment.isAgents ? Moments.longestAgentRun : Moments.longestRun
        guard seconds.isFinite else { return cap }
        return min(seconds, cap)
    }

    /// The seconds over which a sample can decide the expectation: from `at` to the most a sample can come after it
    /// (twice the `slack`, or a tick when that is less: the app's polls come a little further apart than the slack
    /// names, by the socket's round trip and the sleep's overshoot, so a window one poll wide would sometimes lie
    /// between two samples), up to `by`, from its step's second to the end of its `within`, or the
    /// whole run for `never`, each deadline with `slack`. Nil when no sample can: its step was not applied (yet), or
    /// it has none of the four. An `at` is decided by the first sample of its window alone. `judge` and the run's
    /// read-back of sight both ask this, so what is read back and what is judged cannot drift apart.
    static func window(_ expectation: Moment.Expectation, applied: [Double?], slack: Double) -> Window? {
        if expectation.never == true { return Window(from: expectation.from ?? -.infinity, to: .infinity) }
        if let at = expectation.at { return Window(from: at, to: at + max(2 * slack, 1 / StudioRun.perSecond)) }
        if let by = expectation.by { return Window(from: -.infinity, to: by + slack) }
        if let after = expectation.after, let within = expectation.within {
            guard applied.indices.contains(after), let start = applied[after] else { return nil }
            return Window(from: start, to: start + within + slack)
        }
        return nil
    }

    /// Seconds from and to, both counted in. A window whose `to` is before its `from`, or not a number, holds none.
    struct Window {
        var from: Double, to: Double
        func contains(_ seconds: Double) -> Bool { seconds >= from && seconds <= to }
    }

    /// Whether an expectation can still be decided on a tick: its state atoms hold in the tick's state, the tick is
    /// inside its window, and its verdict is still open (`decided` is false: a `by` or `after` not yet held, a
    /// `never` not yet broken, an `at` whose window has had no tick yet). Only then are its sight atoms worth reading
    /// back on that tick.
    static func live(
        _ expectation: Moment.Expectation, at seconds: Double, state: SceneState, applied: [Double?], slack: Double,
        decided: Bool
    ) -> Bool {
        guard !decided, window(expectation, applied: applied, slack: slack)?.contains(seconds) == true else { return false }
        let stateAtoms = expectation.holds.filter { SightAtom.parse($0) == nil }
        return state.holds(stateAtoms) == true
    }

    /// Whether a sample holds the expectation: it is live there, and each of its sight atoms was asked on the sample
    /// (`seen`) and answered as the atom says. An atom nobody asked holds nothing, with or without its `not-`.
    static func held(
        _ expectation: Moment.Expectation, at seconds: Double, state: SceneState, applied: [Double?], slack: Double,
        seen: [String: Bool]
    ) -> Bool {
        guard live(expectation, at: seconds, state: state, applied: applied, slack: slack, decided: false) else { return false }
        return expectation.holds.compactMap { SightAtom.parse($0) }.allSatisfy { atom in
            seen[atom.atom.text].map { $0 != atom.negated } ?? false
        }
    }

    /// `samples` are states in time order; `applied` the second each step was applied at, nil for one that was not.
    /// `slack` is added to every deadline: 0 for a run, whose samples are its ticks, and the time between two
    /// samples for the app, where the sample that shows a thing can come that much late. `sights` is one dictionary a
    /// sample, from each sight atom's text (without its `not-`) to whether it held; without them, an expectation that
    /// names a sight atom is not judged. A sample on which one of the expectation's sight atoms was not asked does
    /// not hold it, whatever the atom's `not-`.
    public static func judge(
        _ moment: Moment, samples: [(seconds: Double, state: SceneState)], applied: [Double?], slack: Double = 0,
        sights: [[String: Bool]]? = nil
    ) -> [ExpectationResult] {
        let steps = moment.steps ?? []
        return (moment.expect ?? []).enumerated().map { index, expectation in
            let atoms = Printable.quoted(expectation.holds.joined(separator: " "))
            func result(_ holds: Bool, _ seconds: Double?, _ detail: String) -> ExpectationResult {
                ExpectationResult(index: index, holds: holds, seconds: seconds, detail: detail)
            }
            let sightAtoms = expectation.holds.compactMap { SightAtom.parse($0) }
            let stateAtoms = expectation.holds.filter { SightAtom.parse($0) == nil }
            guard stateAtoms.allSatisfy(SceneState.readable) else {
                return result(false, nil, "\(atoms) cannot be read: not every atom is one the state reads")
            }
            if !sightAtoms.isEmpty, sights == nil {
                let named = Printable.quoted(sightAtoms.map { ($0.negated ? "not-" : "") + $0.atom.text }.joined(separator: " "))
                return ExpectationResult(
                    index: index, holds: false, seconds: nil,
                    detail: "not judged in the app: \(named) are seen only in the tool's run", judged: false)
            }
            func heldOn(_ i: Int) -> Bool {
                let seen = sights.flatMap { $0.indices.contains(i) ? $0[i] : nil } ?? [:]
                return held(
                    expectation, at: samples[i].seconds, state: samples[i].state, applied: applied, slack: slack, seen: seen)
            }
            // The atoms of an expectation of several that did not hold on the sample that decided it (the one
            // `whereHeWas` reads at `seconds`), by name, when some of its atoms held there; nil otherwise, and the
            // whole of it is named. A sight atom nobody asked on that sample is not said to have fallen.
            func fell(at seconds: Double) -> String? {
                guard expectation.holds.count > 1,
                    let i = samples.lastIndex(where: { $0.seconds <= seconds }) ?? (samples.isEmpty ? nil : 0)
                else { return nil }
                let seen = sights.flatMap { $0.indices.contains(i) ? $0[i] : nil } ?? [:]
                let fallen = expectation.holds.filter { text in
                    if let sight = SightAtom.parse(text) { return seen[sight.atom.text].map { $0 == sight.negated } ?? false }
                    return samples[i].state.holds([text]) == false
                }
                guard !fallen.isEmpty, fallen.count < expectation.holds.count else { return nil }
                return fallen.map(Printable.atom).joined(separator: " and ")
            }
            if let at = expectation.at {
                let what = "\(atoms) at \(plain(at)) s"
                // The first sample of its window is the second's, and no later one is.
                let window = window(expectation, applied: applied, slack: slack)
                guard let i = samples.indices.first(where: { window?.contains(samples[$0].seconds) == true }) else {
                    return result(false, nil, "\(what) did not hold: no sample at \(plain(at)) s; \(whereHeWas(at: at, in: samples))")
                }
                let seconds = samples[i].seconds
                if heldOn(i) { return result(true, seconds, "\(what), on the sample at \(plain(seconds)) s") }
                let fallen = fell(at: seconds).map { "\($0) did not hold at \(plain(at)) s" } ?? "\(what) did not hold"
                return result(false, nil, "\(fallen); \(whereHeWas(at: seconds, in: samples))")
            }
            // When it first held: for `never`, when it was broken.
            let first = samples.indices.first(where: heldOn).map { samples[$0].seconds }

            if expectation.never == true {
                let what = "never \(atoms)" + (expectation.from.map { " from \(plain($0)) s" } ?? "")
                if let broken = first {
                    return result(false, broken, "\(what) was broken; \(whereHeWas(at: broken, in: samples))")
                }
                return result(true, nil, what)
            }
            if let by = expectation.by {
                let what = "\(atoms) by \(plain(by)) s"
                if let held = first { return result(true, held, "\(what), at \(plain(held)) s") }
                // Named from the deadline's sample alone: the atom may have held earlier, only not with the rest.
                let fallen = fell(at: by + slack).map { "\($0) did not hold at the deadline (\(plain(by)) s)" } ?? "\(what) did not hold"
                return result(false, nil, "\(fallen); \(whereHeWas(at: by + slack, in: samples))")
            }
            if let after = expectation.after, let within = expectation.within {
                let step = steps.indices.contains(after) ? " (\(Printable.quoted(steps[after].do)))" : ""
                let what = "\(atoms) within \(plain(within)) s of step \(after)\(step)"
                guard applied.indices.contains(after), let start = applied[after] else {
                    let last = samples.last?.seconds ?? 0
                    return result(false, nil, "\(what) did not hold: the step was never applied; \(whereHeWas(at: last, in: samples))")
                }
                if let held = first {
                    return result(true, held, "\(what), at \(plain(held)) s, \(plain(held - start)) s after it")
                }
                let fallen = fell(at: start + within + slack).map {
                    "\($0) did not hold at the end of the \(plain(within)) s after step \(after)\(step)"
                } ?? "\(what) did not hold"
                return result(
                    false, nil,
                    "\(fallen); it was applied at \(plain(start)) s, " + whereHeWas(at: start + within + slack, in: samples))
            }
            return result(false, nil, "\(atoms): the expectation has none of at, by, after with within, and never")
        }
    }

    /// A moment judged over its own run.
    public struct Checked {
        public var results: [ExpectationResult]
        public var gaveUp: [Int]
        /// Sight atoms read back, a tick an atom.
        public var asked: Int
    }

    /// Runs the moment without drawing and judges it.
    public static func check(
        _ moment: Moment, file: URL, size: (width: Int, height: Int)? = nil, renderer: SceneRenderer
    ) throws -> (results: [ExpectationResult], gaveUp: [Int]) {
        let checked = try checked(moment, file: file, size: size, renderer: renderer)
        return (checked.results, checked.gaveUp)
    }

    /// Runs the moment, drawing it only when an expectation or a step's `when` names a sight atom, and judges it. A
    /// step's sight atoms are the run's own to read (`StudioRun.applySteps`); an expectation's sight atom is read
    /// back on a tick only for the expectations live on it (`live`), since no other tick can change a verdict;
    /// `everyTick` reads every one back on every tick, as the tests that hold the two to the same verdicts need.
    public static func checked(
        _ moment: Moment, file: URL, size: (width: Int, height: Int)? = nil, renderer: SceneRenderer,
        everyTick: Bool = false
    ) throws -> Checked {
        let sightAtoms = StudioRun.sightAtoms(moment)
        let run = try StudioRun(
            file: file, source: .recipe(moment), size: size, renderer: renderer, draws: !sightAtoms.isEmpty)
        func appliedSeconds() -> [Double?] { run.appliedAt.map { $0.map { Double($0) / StudioRun.perSecond } } }
        var sights: [[String: Bool]]?
        var count = 0
        if sightAtoms.isEmpty {
            try run.advance(to: seconds(moment))
        } else {
            let expectations = moment.expect ?? []
            let named = expectations.map { $0.holds.compactMap { SightAtom.parse($0)?.atom } }
            // An expectation once held (or, for `never`, broken) is decided: no later tick changes its verdict.
            var decided = Array(repeating: false, count: expectations.count)
            var asked: [[String: Bool]] = []
            let end = seconds(moment)
            while (run.ticks.last?.seconds ?? -1) < end {
                let tick = try run.advance()
                let applied = appliedSeconds()
                let due = expectations.indices.filter { i in
                    everyTick
                        || live(expectations[i], at: tick.seconds, state: tick.scene, applied: applied, slack: 0, decided: decided[i])
                }
                // Each atom is asked once a tick, on what the run drew at that tick, however many expectations name it.
                var seen: [String: Bool] = [:]
                var view: SightView?
                for atom in sightAtoms where everyTick || due.contains(where: { named[$0].contains(atom) }) {
                    let made = view ?? SightView(run: run)
                    view = made
                    seen[atom.text] = try atom.holds(made)
                    count += 1
                }
                asked.append(seen)
                for i in due where !decided[i] {
                    decided[i] = held(expectations[i], at: tick.seconds, state: tick.scene, applied: applied, slack: 0, seen: seen)
                }
                // An `at` is decided on the first tick of its window, held or not: `judge` looks at no later one.
                for i in expectations.indices where expectations[i].at != nil
                    && window(expectations[i], applied: applied, slack: 0)?.contains(tick.seconds) == true {
                    decided[i] = true
                }
            }
            sights = asked
        }
        let samples = run.ticks.map { (seconds: $0.seconds, state: $0.scene) }
        let results = judge(moment, samples: samples, applied: appliedSeconds(), sights: sights)
        return Checked(results: results, gaveUp: run.gaveUp, asked: count)
    }

    /// "at 20 s he was on his way, stand": the last sample at or before the second, or the first when none is.
    static func whereHeWas(at seconds: Double, in samples: [(seconds: Double, state: SceneState)]) -> String {
        guard let sample = samples.last(where: { $0.seconds <= seconds }) ?? samples.first else {
            return "the run has no state"
        }
        guard let man = sample.state.man else { return "at \(plain(sample.seconds)) s he was not yet placed" }
        var parts = [man.place.map(Printable.name) ?? "on his way", Printable.name(man.pose)]
        if man.hidden { parts.append("out of sight") }
        // What has him: one of cozydev's own, a script, or the routine's entry.
        if let own = man.own {
            parts.append("cozydev's own \(Printable.name(own))")
        } else if let script = man.script {
            parts.append("script \(Printable.name(script))")
        } else if let routine = man.routine {
            parts.append("routine \(Printable.name(routine))")
        }
        return "at \(plain(sample.seconds)) s he was " + parts.joined(separator: ", ")
    }

    /// Seconds to two decimals at most: a tick is 1/24 s.
    static func plain(_ seconds: Double) -> String {
        Moments.plain((seconds * 100).rounded() / 100)
    }
}

extension ResolvedMoment {
    /// How long a run of it is: `Expectations.seconds(moment)` for a recipe, and the shot's own seconds for a
    /// shot, so that its run ends on the picture the shot takes.
    public var seconds: Double {
        shot?.seconds ?? Expectations.seconds(moment)
    }
}
