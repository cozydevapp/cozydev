import CozyCore
import Foundation
import SceneEngine

/// A glyph theme's moments: the recipes of its `moments.json`, in the format's own form (`Moment`), run on the player
/// with no drawing and judged against the scene's state as `GlyphScene.state` gives it, the same state the app's
/// `state` names.
///
/// A glyph moment has the day (`at`), the weather, the place and the motion of any recipe, steps of the remote's words
/// that move the signals or the world (`signal …`, `at …`, `weather …`, `commits n`, `agents n`, `compact on|off`,
/// `tool <kind>`, `number <name> <value|off>`, `count <name> <n|off>`, `limit <minutes|unknown|off>`, `fire <event>`
/// and their like) at a second or when its atoms hold, one
/// `watch` of seconds, and expectations whose atoms are the theme's conditions (`asking`, `dark`, `tool:edit`,
/// `windAtLeast:8`, `in:waited:5:45` …), `shows:<layer or field>` and
/// `playing:<clip>`, each with `!` before it for not. It has no man to start. A moment may be an agent's (`agent`, with
/// `hours`), checked as format 1 checks one; only `stage` plays it, in the app, and every other command refuses it by
/// name and passes over it among all the theme's moments.
public enum GlyphMoments {
    /// The rule `check` gives their findings under.
    public static let rule = "moments"

    // MARK: Atoms

    /// What a glyph moment's atom says.
    enum Atom: Equatable {
        case condition(GlyphAtom)
        case shows(String)
        case playing(String)
    }

    static let showsPrefix = "shows:", playingPrefix = "playing:"

    /// "asking", "!shows:lotus-lit", "playing:lotus-closes"; nil for anything else.
    static func parse(_ text: String) -> (atom: Atom, negated: Bool)? {
        if let (atom, negated) = GlyphAtom.parse(text) { return (.condition(atom), negated) }
        let negated = text.hasPrefix("!")
        let body = negated ? String(text.dropFirst()) : text
        for (prefix, make) in [(showsPrefix, Atom.shows), (playingPrefix, Atom.playing)] where body.hasPrefix(prefix) {
            let name = String(body.dropFirst(prefix.count))
            return name.isEmpty ? nil : (make(name), negated)
        }
        return nil
    }

    /// Whether every atom holds in a state as `GlyphScene.state` gives it; nil when one of them does not read.
    static func holds(_ atoms: [String], in state: [String]) -> Bool? {
        var all = true
        for text in atoms {
            guard let (atom, negated) = parse(text) else { return nil }
            let value: Bool
            switch atom {
            case .condition(.windAtLeast(let speed)):
                let wind = state.first { $0.hasPrefix(GlyphScene.windPrefix) }
                    .flatMap { Double($0.dropFirst(GlyphScene.windPrefix.count)) }
                value = wind.map { $0 >= speed } ?? false
            case .condition(.within(let number, let from, let to)):
                // Read from the state's `number:<name>=<value>` line, as the wind's atom is from its own.
                let line = GlyphScene.numberPrefix + number.rawValue + "="
                let seen = state.first { $0.hasPrefix(line) }.flatMap { Double($0.dropFirst(line.count)) }
                value = seen.map { from <= $0 && $0 <= to } ?? false
            case .condition:
                value = state.contains(negated ? String(text.dropFirst()) : text)
            case .shows(let name): value = state.contains(showsPrefix + name)
            case .playing(let name): value = state.contains(playingPrefix + name)
            }
            if value == negated { all = false }
        }
        return all
    }

    /// Whether a remote's word moves something a glyph theme reads: the signals, the day, the world, the motion, or
    /// a `mark` that moves nothing and only times an expectation.
    static func movesAGlyphTheme(_ command: RemoteCommand) -> Bool {
        switch command {
        case .at, .speed, .signal, .swarm, .swarmOff, .fish, .commits, .work, .typed, .welcome, .agents, .compact,
            .tool, .weather, .motion, .place, .mark, .number, .count, .limit, .fire:
            return true
        default:
            return false
        }
    }

    // MARK: Lint

    /// A finding for each thing wrong with the moment for this theme: a word the remote does not read or that moves
    /// nothing a glyph theme reads, an atom no glyph moment reads, a layer, field or clip the theme does not have, and
    /// what of the format's form a glyph moment does not take.
    public static func lint(_ moment: Moment, theme: GlyphTheme) -> [Finding] {
        problems(moment, theme: theme).map {
            Finding(rule: rule, severity: .fail, detail: "\(Printable.name(moment.name)): \($0)")
        }
    }

    /// A moment that names a form the theme lacks: the line that says so, naming the forms it has.
    struct NoForm: Error {
        var line: String
    }

    /// The form a moment is drawn in on a theme of `forms`: the one it names, else the one its window shows (a
    /// terminal's or the panel's the strip, any other the screen) when the theme has it, else the form the theme has. A
    /// form it names that the theme lacks is refused.
    static func form(_ moment: Moment, among forms: [GlyphForm]) -> Result<GlyphForm, NoForm> {
        if let named = moment.form {
            guard forms.contains(named) else {
                return .failure(NoForm(
                    line: "the theme has no \(named.rawValue) form; its forms are "
                        + (forms.isEmpty ? "none" : forms.map(\.rawValue).joined(separator: ", "))))
            }
            return .success(named)
        }
        // A size that does not read is the lint's to say; the window is then the strip's.
        let window = try? window(moment, forms: forms)
        let inStrip = window.map { GlyphShot.inStrip(width: $0.width, height: $0.height, text: $0.textRight != nil) } ?? true
        let order: [GlyphForm] = inStrip ? [.strip, .screen] : [.screen, .strip]
        return .success(order.first(where: forms.contains) ?? forms.first ?? .strip)
    }

    /// The names of the numbers a theme reads: those its conditions (`in:<number>:<from>:<to>`) and its follows name,
    /// `quiet` where it asks for a stall, which is read through it, and the moonlight where a meteor falls, which thins
    /// them (`GlyphConditions.stamp`).
    static func numbersRead(by theme: GlyphTheme) -> Set<String> {
        var numbers = Set<String>()
        func atoms(_ list: [String]) {
            for text in list {
                switch GlyphAtom.parse(text)?.atom {
                case .within(let number, _, _)?: numbers.insert(number.rawValue)
                case .stalled?: numbers.insert(GlyphNumber.quiet.rawValue)
                default: break
                }
            }
        }
        func source(_ source: GlyphSource) {
            switch source {
            case .number(let number): numbers.insert(number.rawValue)
            case .pulse(let event, _): if event == GlyphEvent.meteor.rawValue { numbers.insert(GlyphNumber.moonlight.rawValue) }
            case .holds(let list): atoms(list)
            }
        }
        for entry in theme.stack {
            atoms(entry.when)
            switch entry {
            case .field(_, _, _, let follows):
                for follow in follows { if let follow = follow.follow { source(follow.of) } }
            case .layer(let layer):
                if layer.on == GlyphEvent.meteor.rawValue { numbers.insert(GlyphNumber.moonlight.rawValue) }
                for follow in layer.follows { source(follow.follow.of) }
            }
        }
        return numbers
    }

    /// Why a lapse cannot be run, as the flag's refusal says it; nil for one from 1 to 86 400 (R18). A run takes 1,
    /// its wall clock's pace; a lapse a person gives is refused at 1 where it is given (`ShotOptions.wallClockLapse`).
    static func lapseProblem(_ lapse: Double) -> String? {
        guard !ShotOptions.lapses.contains(lapse) else { return nil }
        return "lapse: \(Moments.plain(lapse)) is not the world's seconds a scene second, from 1 to "
            + "\(Int(ShotOptions.lapses.upperBound))"
    }

    /// What is wrong with the moment, one line each; empty when nothing is.
    static func problems(_ moment: Moment, theme: GlyphTheme) -> [String] {
        var found: [String] = []
        let calendar = Moments.calendar
        func word(_ line: String) -> RemoteCommand? {
            do {
                return try RemoteCommand.parse(line, calendar: calendar)
            } catch let error as RemoteCommandError {
                found.append("the remote does not read it: \(Printable.quoted(error.message))")
            } catch {
                found.append("the remote does not read it: \(Printable.quoted("\(error)"))")
            }
            return nil
        }

        // The header. An agent's moment is played on the wall clock, so it has no day of its own.
        let agent = moment.isAgents
        if agent {
            found += Moments.wallClockProblems(moment)
        } else if let at = moment.at {
            let whole: Bool
            if case .at(.date(_))? = try? RemoteCommand.parse("at \(at)", calendar: calendar) { whole = true } else { whole = false }
            if !whole || ShotOptions.date(at, in: ShotOptions.stockholmZone) == nil {
                found.append("at: \(Printable.quoted(at)) is not a whole date and time like 2026-10-26T13:00, in Stockholm")
            }
        } else {
            found.append("no at: a recipe's day is a whole date and time like 2026-10-26T13:00, in Stockholm")
        }
        if let weather = moment.weather { _ = word("weather \(weather)") }
        if let place = moment.place, case .place(nil)? = word("place \(place)") {
            found.append("place: off would leave the place to the feed; a recipe's place is pinned")
        }
        if let speed = moment.speed, !agent { _ = word("speed \(Moments.plain(speed))") }
        if let motion = moment.motion { _ = word("motion \(motion)") }
        if let lapse = moment.lapse {
            if lapse == 1 { found.append(ShotOptions.wallClockLapse) }
            if let problem = lapseProblem(lapse) { found.append(problem) }
            if agent { found.append("lapse: an agent's moment is played on the wall clock, which has no lapse") }
        }
        if moment.start != nil { found.append("start: a glyph theme has no man to place") }
        found += Moments.agentAndHoursProblems(moment)
        if moment.pending != nil { found.append("pending: a glyph theme's moment does not wait") }

        // The atoms, wherever they are.
        var names = Set<String>(), clips = Set<String>()
        for entry in theme.stack {
            names.insert(entry.name)
            if case .layer(let layer) = entry, layer.kind == .clip { clips.insert(layer.name) }
        }
        func atoms(_ list: [String]) {
            for text in list {
                guard let (atom, _) = parse(text) else {
                    found.append(
                        "\(Printable.quoted(text)) is not an atom a glyph theme's moment reads: a condition, "
                            + "shows:<layer or field> or playing:<clip>, with ! for not")
                    continue
                }
                switch atom {
                case .condition: break
                case .shows(let name) where !names.contains(name):
                    found.append("the theme has no layer or field called \(Printable.name(name))")
                case .playing(let name) where !clips.contains(name):
                    found.append("the theme has no clip called \(Printable.name(name))")
                default: break
                }
            }
        }

        // What `fire` and `number` may name: the engine's events and the theme's own, and the numbers it reads.
        let builtIns = Set(GlyphEvent.allCases.map(\.rawValue)), ownEvents = Set(theme.events.map(\.name))
        let read = numbersRead(by: theme).intersection(SceneSignals.pinned)

        // The steps.
        let steps = moment.steps ?? []
        if steps.count > Moments.mostSteps { found.append("\(steps.count) steps, at most \(Moments.mostSteps)") }
        let runCap = agent ? Moments.longestAgentRun : Moments.longestRun
        for (i, step) in steps.enumerated() {
            switch (step.at, step.when) {
            case (nil, nil): found.append("steps[\(i)] has neither at nor when; give it one of them")
            case (.some, .some): found.append("steps[\(i)] has both at and when; give it one of them")
            default: break
            }
            if let at = step.at, !(0...runCap).contains(at) {
                found.append("steps[\(i)]: at \(Moments.plain(at)) is not from 0 to \(Moments.plain(runCap)) s")
            }
            if let within = step.within, !(0...runCap).contains(within) {
                found.append("steps[\(i)]: within \(Moments.plain(within)) is not from 0 to \(Moments.plain(runCap)) s")
            }
            if let wait = step.wait {
                if step.when == nil {
                    found.append("steps[\(i)]: wait goes only with when")
                } else if !(wait > 0 && wait <= Moments.longestStepWait) {
                    found.append(
                        "steps[\(i)]: wait \(Moments.plain(wait)) is not over 0 and at most \(Moments.plain(Moments.longestStepWait)) s")
                }
            }
            if let when = step.when { atoms(when) }
            if agent, let first = step.do.split(whereSeparator: \.isWhitespace).first, ["at", "now", "speed"].contains(first) {
                found.append("steps[\(i)]: \(first) sets the day or its pace, which an agent moment leaves to the wall clock")
            }
            guard let command = word(step.do) else { continue }
            let first = step.do.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? step.do
            if !command.isForRecipes {
                found.append("\(Printable.name(first)) is for the remote by hand, not for a recipe")
            } else if !movesAGlyphTheme(command) {
                found.append("steps[\(i)]: \(Printable.name(first)) moves nothing a glyph theme reads")
            }
            if case .place(nil) = command { found.append("place off would unpin the recipe's world") }
            switch command {
            case .fire(let event) where !builtIns.contains(event) && !ownEvents.contains(event):
                found.append(
                    "steps[\(i)]: fire \(Printable.name(event)): the theme has no event of that name; the engine's are "
                        + builtIns.sorted().joined(separator: ", ") + (ownEvents.isEmpty
                        ? ", and the theme has none of its own" : ", the theme's own are " + ownEvents.sorted().joined(separator: ", ")))
            case .number(let name, _) where !read.contains(name):
                found.append(
                    "steps[\(i)]: number \(Printable.name(name)): nothing in the theme reads it, so pinning it changes "
                        + "nothing; the theme reads " + (read.isEmpty ? "no number a moment can pin" : read.sorted().joined(separator: ", ")))
            default: break
            }
        }

        // What to watch.
        if moment.watches != nil { found.append("watches: a glyph theme's moment has one watch") }
        if let watch = moment.watch {
            if !(watch.from >= 0) { found.append("watch: from \(Moments.plain(watch.from)) is under 0") }
            if !(watch.to > watch.from) {
                found.append("watch: to \(Moments.plain(watch.to)) is not after from \(Moments.plain(watch.from))")
            }
            if watch.to > runCap { found.append("watch: to \(Moments.plain(watch.to)) is over the \(Moments.plain(runCap)) s a run may last") }
            if watch.regions != nil {
                found.append("watch: a glyph theme's watch takes no regions; clip's --region names one")
            }
        }

        // What should hold.
        let expectations = moment.expect ?? []
        if expectations.count > Moments.mostExpectations {
            found.append("\(expectations.count) expectations, at most \(Moments.mostExpectations)")
        }
        for (j, expectation) in expectations.enumerated() {
            let forms = [
                ("at", expectation.at != nil), ("by", expectation.by != nil), ("after", expectation.after != nil),
                ("never", expectation.never == true),
            ].filter(\.1).map(\.0)
            if forms.count != 1 { found.append("expect[\(j)] should have one of at, by, after and never") }
            for (name, value) in [("at", expectation.at), ("by", expectation.by), ("from", expectation.from)] {
                if let value, !(0...runCap).contains(value) {
                    found.append("expect[\(j)]: \(name) \(Moments.plain(value)) is not from 0 to \(Moments.plain(runCap)) s")
                }
            }
            if expectation.from != nil, expectation.never != true { found.append("expect[\(j)]: from goes only with never") }
            if agent, expectation.after != nil {
                found.append(
                    "expect[\(j)]: after counts from a step of the remote's words, which an agent moment is not played by; use by")
            } else if let after = expectation.after {
                if !steps.indices.contains(after) {
                    found.append(
                        steps.isEmpty
                            ? "expect[\(j)]: after \(after) is no step's index; the recipe has no steps"
                            : "expect[\(j)]: after \(after) is no step's index, 0 to \(steps.count - 1)")
                }
                if expectation.within == nil { found.append("expect[\(j)]: after needs a within") }
            }
            if expectation.holds.isEmpty { found.append("expect[\(j)] holds no atom") }
            atoms(expectation.holds)
        }

        for size in moment.sizes ?? [] where (try? ShotOptions.parse(["--size", size])) == nil {
            found.append("sizes: \(Printable.quoted(size)) is neither full nor points like 960x600")
        }
        if let about = moment.about, about.count > Moments.longestText {
            found.append("about is \(about.count) characters, at most \(Moments.longestText)")
        }
        var seen = Set<String>()
        return found.filter { seen.insert($0).inserted }
    }

    // MARK: Run

    /// Runs the moment on the player with no drawing: the steps' words (`signal …`, `at …`, `weather …`, `commits n`,
    /// `agents n`, `compact on|off`, `tool <kind>`) move the signals and the world, and each expectation is judged
    /// against the atoms that hold, `shows:<name>` and `playing:<name>`. One finding an expectation not met; a moment
    /// the lint refuses gives its lint lines and is not run.
    public static func run(_ moment: Moment, folder: URL) throws -> [Finding] {
        // Nothing is drawn, so a loop's frames need no cells: only tick 0's are drawn by the bake. The theme is baked
        // for the moment's window, so it is played in the form that window shows.
        let made = try baked(moment, folder: folder, loopTicks: 0...0)
        return try run(moment, theme: made.theme, forms: made.forms)
    }

    /// The moment run on `theme`, one of the theme's `forms`, which choose its window when it gives none.
    static func run(_ moment: Moment, theme: GlyphTheme, forms: [GlyphForm]) throws -> [Finding] {
        let lint = lint(moment, theme: theme)
        guard lint.isEmpty else { return lint }
        // An agent's moment is played by the app's own player: its lint is all the tool can say of it.
        if moment.isAgents { return [] }
        let run = try GlyphMomentRun(moment: moment, theme: theme, forms: forms)
        try run.advance(to: Expectations.seconds(moment))
        let results = judge(moment, samples: run.samples, applied: run.appliedSeconds)
        return results.filter { !$0.holds }.map {
            Finding(rule: rule, severity: .fail, detail: "\(Printable.name(moment.name)): expect[\($0.index)] \($0.detail)")
        }
    }

    /// The moment's expectations judged over states in time order: a run's ticks, or the app's states as `stage` polls
    /// them. `applied` is the second each step was applied at, nil for one that was not; `slack` is added to every
    /// deadline, as `Expectations.judge` adds it.
    static func judge(
        _ moment: Moment, samples: [(seconds: Double, state: [String])], applied: [Double?], slack: Double = 0
    ) -> [ExpectationResult] {
        let steps = moment.steps ?? []
        return (moment.expect ?? []).enumerated().map { index, expectation in
            let atoms = Printable.quoted(expectation.holds.joined(separator: " "))
            func result(_ holds: Bool, _ seconds: Double?, _ detail: String) -> ExpectationResult {
                ExpectationResult(index: index, holds: holds, seconds: seconds, detail: detail)
            }
            guard holds(expectation.holds, in: []) != nil else {
                return result(false, nil, "\(atoms) cannot be read: not every atom is one a glyph moment reads")
            }
            let window = Expectations.window(expectation, applied: applied, slack: slack)
            func held(_ i: Int) -> Bool {
                window?.contains(samples[i].seconds) == true && holds(expectation.holds, in: samples[i].state) == true
            }
            if let at = expectation.at {
                let what = "\(atoms) at \(Expectations.plain(at)) s"
                guard let i = samples.indices.first(where: { window?.contains(samples[$0].seconds) == true }) else {
                    return result(false, nil, "\(what) did not hold: no sample at \(Expectations.plain(at)) s")
                }
                if held(i) { return result(true, samples[i].seconds, "\(what), on the sample at \(Expectations.plain(samples[i].seconds)) s") }
                return result(false, nil, "\(what) did not hold; \(shown(at: samples[i].seconds, in: samples))")
            }
            let first = samples.indices.first(where: held).map { samples[$0].seconds }
            if expectation.never == true {
                let what = "never \(atoms)" + (expectation.from.map { " from \(Expectations.plain($0)) s" } ?? "")
                if let broken = first { return result(false, broken, "\(what) was broken; \(shown(at: broken, in: samples))") }
                return result(true, nil, what)
            }
            if let by = expectation.by {
                let what = "\(atoms) by \(Expectations.plain(by)) s"
                if let held = first { return result(true, held, "\(what), at \(Expectations.plain(held)) s") }
                return result(false, nil, "\(what) did not hold; \(shown(at: by + slack, in: samples))")
            }
            if let after = expectation.after, let within = expectation.within {
                let step = steps.indices.contains(after) ? " (\(Printable.quoted(steps[after].do)))" : ""
                let what = "\(atoms) within \(Expectations.plain(within)) s of step \(after)\(step)"
                guard applied.indices.contains(after), let start = applied[after] else {
                    return result(false, nil, "\(what) did not hold: the step was never applied")
                }
                if let held = first {
                    return result(true, held, "\(what), at \(Expectations.plain(held)) s, \(Expectations.plain(held - start)) s after it")
                }
                return result(
                    false, nil,
                    "\(what) did not hold; it was applied at \(Expectations.plain(start)) s, "
                        + shown(at: start + within + slack, in: samples))
            }
            return result(false, nil, "\(atoms): the expectation has none of at, by, after with within, and never")
        }
    }

    /// "at 3.5 s the scene held asking, shows:lotus-lit": the last sample at or before the second, or the first when
    /// none is, its wind and its numbers left out.
    static func shown(at seconds: Double, in samples: [(seconds: Double, state: [String])]) -> String {
        guard let sample = samples.last(where: { $0.seconds <= seconds }) ?? samples.first else { return "the run has no state" }
        let words = sample.state
            .filter { !$0.hasPrefix(GlyphScene.windPrefix) && !$0.hasPrefix(GlyphScene.numberPrefix) }
        return "at \(Expectations.plain(sample.seconds)) s the scene held "
            + (words.isEmpty ? "nothing" : words.map(Printable.atom).joined(separator: ", "))
    }

    /// What a moment pinned, as its landed line says it: each number a `number <name> <value>` step applied by then set
    /// and no later `number <name> off` let go, as the run's last sample holds it (`number:<name>=<v>`), and each
    /// `fire <event>` step applied by then as `fired:<event>@<s>`. The numbers the scene reads but the moment did not
    /// set are left out.
    static func pinned(_ run: GlyphMomentRun) -> [String] {
        var set: [String] = []
        var fired: [String] = []
        for step in run.appliedSteps {
            let words = step.word.split(whereSeparator: \.isWhitespace).map(String.init)
            if words.count == 2, words[0] == "fire" {
                fired.append("fired:\(words[1])@\(Expectations.plain(step.seconds))")
            } else if words.count == 3, words[0] == "number" {
                set.removeAll { $0 == words[1] }
                if words[2] != "off" { set.append(words[1]) }
            }
        }
        let state = run.samples.last?.state ?? []
        let numbers = set.compactMap { name in state.first { $0.hasPrefix(GlyphScene.numberPrefix + name + "=") } }
        return numbers + fired
    }

    // MARK: Finding them

    /// The theme folder's own moments; none when it has no file.
    public static func load(folder: URL) throws -> [Moment] {
        try Moments.load(theme: folder)
    }

    /// The moment called `name` in the folder's moments, or in the moments file `moments` when one is given, as it is
    /// written. An agent's moment is refused (`agentRefusal`) unless `agents` says the caller stages it in the app.
    static func find(_ name: String, folder: URL, moments: URL? = nil, agents: Bool = false) throws -> Moment {
        let all = try moments.map { try Moments.load(file: $0) } ?? load(folder: folder)
        guard let moment = all.first(where: { $0.name == name }) else {
            throw StudioError(
                moments.map { "no moment called \(Printable.name(name)) in \($0.path)" }
                    ?? "no moment called \(Printable.name(name)) in the theme's \(Moments.fileName) (cozydev-theme moments lists them)")
        }
        if !agents, let refusal = agentRefusal(moment) { throw StudioError(refusal) }
        return moment
    }

    /// Why a command that runs the moment in the tool cannot run it: it is an agent's, which only the app's player
    /// plays. Nil for any other moment.
    static func agentRefusal(_ moment: Moment) -> String? {
        guard moment.isAgents else { return nil }
        return "\(Printable.name(moment.name)) is played as an agent, which the tool's run has not: "
            + "cozydev-theme stage plays it in the app"
    }

    /// The moment called `name` in the folder's moments, refused with the lint's lines when the lint refuses it.
    static func resolve(
        _ name: String, folder: URL, moments: URL? = nil, theme: GlyphTheme, agents: Bool = false
    ) throws -> Moment {
        let moment = try find(name, folder: folder, moments: moments, agents: agents)
        let problems = problems(moment, theme: theme)
        guard problems.isEmpty else {
            throw StudioError(
                "the moment \(Printable.name(name)) is not run, as moments --lint refuses it: " + problems.joined(separator: "; "))
        }
        return moment
    }

    /// The size a glyph theme is drawn in when none is given: where it is shown. The panel for the strip and the whole
    /// screen for the screen form, the one `form` names (`--form`, else the moment's), else the screen's when the
    /// theme's `forms` have it.
    static func defaultSize(forms: [GlyphForm], form: GlyphForm? = nil) -> String {
        switch form {
        case .strip?: "panel"
        case .screen?: "full"
        case nil: forms.contains(.screen) ? "full" : "panel"
        }
    }

    /// The window a moment is run in: a `size` given (`--size`, "960x600", "full" or a surface's shape), else the
    /// moment's first size, else where the theme is shown (`defaultSize`, from the theme's `forms` and the form
    /// `form` or the moment names) unless a text edge is given or the moment's own, which asks for the terminal's
    /// 960 × 600, and the text's edge by the size's rule for a glyph theme (a `textRight` given,
    /// else the moment's own, else none in full or a surface's shape, else the app's in that window).
    static func window(
        _ moment: Moment, size given: String? = nil, textRight: Moment.TextRight? = nil, forms: [GlyphForm],
        form: GlyphForm? = nil
    ) throws -> (width: Int, height: Int, textRight: Double?) {
        let size: String, label: String
        if let given {
            (size, label) = (given, "--size")
        } else if let first = moment.sizes?.first {
            (size, label) = (first, "sizes")
        } else if case .at? = textRight ?? moment.textRight {
            (size, label) = ("960x600", "the text's edge")
        } else {
            (size, label) = (defaultSize(forms: forms, form: form ?? moment.form), "the default size")
        }
        guard let options = try? ShotOptions.parse(["--size", size]) else {
            throw StudioError("\(label): \(Printable.quoted(size)) is neither full nor points like 960x600")
        }
        return (
            options.width, options.height,
            StudioRun.textRight(
                width: options.width, height: options.height, given: textRight ?? moment.textRight, glyphs: true,
                surface: options.noText || options.shape == "full")
        )
    }

    /// Whether the moment's window is left to where the theme is shown: no size given and none of its own, so the
    /// theme's forms choose it (`defaultSize`).
    static func unsized(_ moment: Moment, size: String?) -> Bool {
        size == nil && moment.sizes?.first == nil
    }

    /// The scale the moment's window asks for (`GlyphFit.desired`), at which a bake runs the density a strip shows (R5).
    static func wanted(
        _ moment: Moment, size: String? = nil, textRight: Moment.TextRight? = nil, forms: [GlyphForm],
        form: GlyphForm? = nil
    ) throws -> Double {
        let window = try window(moment, size: size, textRight: textRight, forms: forms, form: form)
        return GlyphFit.desired(
            width: Double(window.width), height: Double(window.height), textRight: window.textRight)
    }

    /// The theme baked for the moment's window (`window`) in the form `form` names, else the moment's own, else the
    /// form the window shows, at the density that form's view shows (`GlyphShot.bake`), with its source rows and the
    /// forms the theme declares. A window left to the theme's forms is found by the bake itself
    /// (`GlyphShot.bake(window:)`), so they cost no run of their own.
    static func baked(
        _ moment: Moment, folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>, size: String? = nil,
        textRight: Moment.TextRight? = nil, form: GlyphForm? = nil, inStrip: Bool? = nil
    ) throws -> (theme: GlyphTheme, map: SourceMap, bakes: Int, forms: [GlyphForm]) {
        let named = form ?? moment.form
        let made = try GlyphShot.bake(
            folder: folder, values: values, loopTicks: loopTicks, form: named,
            unsized: unsized(moment, size: size) && named == nil, pixels: GlyphShot.scale
        ) { forms in
            let window = try window(moment, size: size, textRight: textRight, forms: forms, form: named)
            return (
                window.width, window.height, window.textRight,
                inStrip ?? GlyphShot.inStrip(width: window.width, height: window.height, text: window.textRight != nil)
            )
        }
        return (made.theme, made.map, made.bakes, made.forms)
    }
}

/// A glyph moment played tick by tick as the app would play it: one `SceneOverrides` the scene's world, day and
/// signals are seen through, as `DeveloperTools` plumbs them in the app, on a wall clock of its own that starts at
/// `StudioRun.wallStart` and moves a tick at a time. The header's words are applied before tick 0 and the steps from
/// tick 1 on, as the app takes no step before its scene's seconds are over 0. Each tick the scene's `revision` steps
/// the view's player, and its state is kept; a tick asked to be drawn is drawn two pixels a point.
final class GlyphMomentRun {
    static let view = 1

    /// The remote's overrides and the run's clocks, which the scene's closures read.
    private final class Plumbing {
        var overrides = SceneOverrides()
        var real = StudioRun.wallStart
        var engine: TimeInterval = 0
        var moment: RemoteMoment { RemoteMoment(real: real, live: real, engine: engine) }
        /// The satellites' elements the world has: the studio's when the moment sees them, else none.
        var satellites: [Satellite: OrbitElements] = [:]
        var day: Date { overrides.clock.date(real: real, live: real) }
        var inputs: WorldInputs {
            var feed = WorldInputs()
            feed.satellites = satellites
            return overrides.inputs(over: feed, day: day)
        }
    }

    let scene: GlyphScene
    /// The world's seconds a scene second the run plays, 1 when it has no lapse.
    let lapse: Double
    let width: Int, height: Int
    let textRight: Double?
    /// Whether the window is a terminal's or the panel's, in a strip: as given (a staged window's kind), else by
    /// `GlyphShot.inStrip`, one with text or the panel's size.
    let inStrip: Bool
    /// Each tick's seconds and the state after it.
    private(set) var samples: [(seconds: Double, state: [String])] = []
    /// For each step, the tick it was applied on; nil while it waits or after it gave up.
    private(set) var appliedAt: [Int?]
    /// The steps whose `when` did not hold within their wait.
    private(set) var gaveUp: [Int] = []
    var appliedSeconds: [Double?] { appliedAt.map { $0.map { Double($0) / StudioRun.perSecond } } }
    /// The steps applied so far, each as its word and the second it was applied.
    var appliedSteps: [(word: String, seconds: Double)] {
        zip(steps, appliedSeconds).compactMap { step, seconds in seconds.map { (step.do, $0) } }
    }

    private let plumbing: Plumbing
    private let steps: [Moment.Step]
    private let commands: [RemoteCommand]
    private let calendar = Moments.calendar
    private var nextStep = 0, waitFrom = 0.0
    private var heldOn: Int?
    private var prepared = false

    /// `forms` are the forms the theme declares, which choose the window when neither `size` nor the moment gives
    /// one (`GlyphMoments.window`), with `form` the one `--form` names.
    init(
        moment: Moment, theme: GlyphTheme, size: String? = nil, textRight: Moment.TextRight? = nil, forms: [GlyphForm],
        form: GlyphForm? = nil, inStrip: Bool? = nil, lapse: Double? = nil
    ) throws {
        (width, height, self.textRight) = try GlyphMoments.window(
            moment, size: size, textRight: textRight, forms: forms, form: form)
        self.inStrip = inStrip ?? GlyphShot.inStrip(width: width, height: height, text: self.textRight != nil)
        let plumbing = Plumbing(), calendar = Moments.calendar
        for word in Moments.header(moment) {
            plumbing.overrides.apply(try StudioRun.parse(word, calendar: calendar), at: plumbing.moment, calendar: calendar)
        }
        // A lapse given stands over the moment's. The world's clock runs that many times the pace the header left it
        // at, from its day at second 0; the scene's own seconds keep theirs. Without one the clock is left untouched.
        let lapse = lapse ?? moment.lapse ?? 1
        if let problem = GlyphMoments.lapseProblem(lapse) { throw StudioError(problem) }
        if lapse != 1 {
            let speed = plumbing.overrides.clock.speed
            plumbing.overrides.clock.set(speed: speed * lapse, real: plumbing.real, live: plumbing.real)
        }
        self.lapse = lapse
        // A moment that sees the satellites has the studio's elements in its world, as a shot with --iss has them.
        if moment.iss == true { plumbing.satellites = ShotOptions.satelliteElements }
        self.plumbing = plumbing
        steps = moment.steps ?? []
        for (i, step) in steps.enumerated() where (step.at == nil) == (step.when == nil) {
            throw StudioError("steps[\(i)] should have one of at and when")
        }
        commands = try steps.map { try StudioRun.parse($0.do, calendar: calendar) }
        appliedAt = Array(repeating: nil, count: steps.count)
        scene = GlyphScene(theme: theme, world: { plumbing.inputs }, pinnedDate: { plumbing.day })
    }

    /// The next tick: its steps applied, the scene asked, its state kept; drawn when `renderer` is given.
    @discardableResult func advance(drawing renderer: SceneRenderer? = nil) throws -> RGBAImage? {
        let tick = samples.count
        let seconds = Double(tick) / StudioRun.perSecond
        guard seconds <= StudioRun.longest else {
            throw StudioError("a run lasts at most \(Moments.plain(StudioRun.longest)) s")
        }
        plumbing.real = StudioRun.wallStart.addingTimeInterval(seconds)
        plumbing.engine = seconds
        if tick >= 1, applySteps(at: seconds, tick: tick) {
            // As the app's `refresh` after a word: the scene asks its world again on this tick.
            scene.worldChanged()
        }
        let overrides = plumbing.overrides
        let frame = SceneFrame(
            width: width, height: height, time: overrides.clock.time(engine: plumbing.engine), date: plumbing.day,
            still: overrides.motion == .still, light: overrides.motion == .moving(light: true), view: Self.view,
            signals: overrides.signals(over: SceneSignals()), textRight: textRight, inStrip: inStrip)
        _ = scene.revision(layer: 0, frame: frame)
        samples.append((seconds, scene.state(view: Self.view, frame: frame)))
        guard let renderer else { return nil }
        if !prepared {
            try scene.prepare(renderer)
            prepared = true
        }
        return try OffscreenRender.render(glyphs: scene, frame: frame, scale: GlyphShot.scale, renderer: renderer)
    }

    /// The window's size and the text's edge as a shot's options give them, for a region's box: no edge is a window
    /// without text.
    var options: ShotOptions {
        var options = ShotOptions()
        (options.width, options.height, options.textRight) = (width, height, textRight)
        options.noText = textRight == nil
        return options
    }

    /// The frames of `ticks`, in rising order, the run stepped on to each.
    func frames(_ ticks: [Int], renderer: SceneRenderer) throws -> [RGBAImage] {
        try ticks.sorted().map { try frame($0, renderer: renderer) }
    }

    /// The frame of `tick`, the run stepped on to it without drawing the ticks between: one frame held at a time, for
    /// a sheet or a film written as it is drawn.
    func frame(_ tick: Int, renderer: SceneRenderer) throws -> RGBAImage {
        guard tick >= samples.count else { throw StudioError("tick \(tick) is behind the run, which is at tick \(samples.count)") }
        while samples.count < tick { try advance() }
        return try advance(drawing: renderer)!
    }

    /// Ticks until the last tick's seconds reach `seconds`.
    func advance(to seconds: Double) throws {
        while (samples.last?.seconds ?? -1) < seconds { try advance() }
    }

    /// The steps due on this tick, in their order, as `StudioRun.applySteps` applies a recipe's; whether one was.
    private func applySteps(at seconds: Double, tick: Int) -> Bool {
        var applied = false
        while nextStep < steps.count {
            let i = nextStep
            let step = steps[i]
            if let at = step.at {
                guard seconds >= at else { break }
            } else if let held = heldOn {
                guard Double(tick - held) >= (step.wait ?? 0) * StudioRun.perSecond - 1e-9 else { break }
            } else if applied {
                // A `when` watches the scene react to the step before it: judged from the next tick on.
                break
            } else if GlyphMoments.holds(step.when ?? [], in: samples.last?.state ?? []) != true {
                guard seconds - waitFrom >= (step.within ?? Moments.defaultWait) else { break }
                gaveUp.append(i)
                waitFrom = seconds
                nextStep += 1
                continue
            } else if let wait = step.wait, wait > 0 {
                heldOn = tick
                break
            }
            heldOn = nil
            plumbing.overrides.apply(commands[i], at: plumbing.moment, calendar: calendar)
            appliedAt[i] = tick
            applied = true
            waitFrom = seconds
            nextStep += 1
        }
        return applied
    }
}

// MARK: Stage

extension GlyphMoments {
    /// The moment played against the live app through its remote, as `Stage.play` plays a recipe: the window made
    /// ready, the remote reset, the world pinned, the scene's seconds from 0 and a caption; the steps sent at their
    /// seconds, or when the window's glyph state holds their atoms; and the expectations judged on the glyph state the
    /// app's `state` gives (`AppState.WindowState.glyphs`), with the time between two polls as slack. No pictures are
    /// taken, and a window that stops drawing ends the play. With `options.end` the remote is reset after the play,
    /// and when it fails once the play has begun. An agent's moment is played as `Stage.play` plays one: it needs
    /// `options.app` and its hours, its play is written into the app's folder once the scene has restarted, and the
    /// record says when the player ran each of its steps.
    static func play(_ moment: Moment, transport: StageTransport, options: StageOptions) throws -> StageRecord {
        var sent: [String] = []
        let record: StageRecord
        do {
            record = try playing(moment, transport: transport, options: options, sent: &sent)
        } catch {
            guard options.end, sent.contains("reset") else { throw error }
            _ = try? transport.send("reset")
            if let error = error as? StageError { throw StageError(error.message + "; the remote is reset") }
            throw error
        }
        if options.end {
            // `reset` ends a running capture, so a shot asked near the play's end is let finish first.
            if let state = options.stateFolder ?? options.app?.url { Stage.waitForShots(record.shots, stateFolder: state, transport: transport) }
            let reply = try transport.send("reset")
            guard reply.hasPrefix("ok") else { throw StageError("cozydev answered \"reset\" with \(Printable.quoted(reply))") }
        }
        return record
    }

    private static func playing(
        _ moment: Moment, transport: StageTransport, options: StageOptions, sent: inout [String]
    ) throws -> StageRecord {
        let poll = options.poll
        if let refusal = Stage.lapseRefusal(moment) { throw StageError(refusal) }
        try Stage.checkAgent(moment, options: options)
        try Stage.checkShots(options.shots)
        let first = try Stage.state(transport)
        let view = try Stage.judgedView(first, options.window)
        let judged = view.number
        try options.judges?(view.kind.flatMap(SurfaceKind.init(rawValue:)))
        if let digest = options.digest, first.digest != digest {
            throw StageError(
                first.digest == nil
                    ? "cozydev does not say which scene file it shows: it is an older build"
                    : "cozydev shows another scene file than the app's last start baked: run app start again")
        }
        var notes: [String] = []
        if first.windows.count > 1, options.window == nil {
            notes.append("\(first.windows.count) windows: staged in all, judged in window \(judged)")
        }
        let (said, guiding) = try Stage.untouched(moment, first: first, options: options)
        notes += said
        let arranged = try Stage.arrangeSurface(moment, judged: judged, first: first)
            ?? Stage.arrange(moment, transport: transport, judged: judged, first: first, poll: poll, glyphs: true)
        sent += arranged.words
        let reloads = first.reloads

        @discardableResult func say(_ line: String) throws -> String {
            let reply = try transport.send(line)
            sent.append(line)
            guard reply.hasPrefix("ok") else {
                throw StageError("cozydev answered \(Printable.quoted(line)) with \(Printable.quoted(reply))")
            }
            return reply
        }
        var header = Moments.header(moment)
        if let at = moment.at {
            guard let date = ShotOptions.date(at, in: ShotOptions.stockholmZone) else {
                throw StageError("at: \(Printable.quoted(at)) is not a whole date and time like 2026-10-26T13:00")
            }
            header[0] = "at \(Stage.instant(date))"
        }
        let steps = moment.steps ?? []
        try say("reset")
        for word in header { try say(word) }
        try say("restart")
        // The player counts the steps from the restart's reply, so the play is written only once it has come.
        let play = try Stage.writePlay(moment, options: options)
        let forced = steps.isEmpty ? "nothing" : steps.map(\.do).joined(separator: " · ")
        try say("caption " + String("staged: \(moment.name) · forced: \(forced)".prefix(200)))

        let end = Expectations.seconds(moment)
        var samples: [(seconds: Double, state: [String])] = []
        var applied = [Double?](repeating: nil, count: steps.count)
        var afterTicks = [Int?](repeating: nil, count: steps.count)
        var gaveUp: [Int] = []
        var next = 0, waitFrom = 0.0
        var heldAt: Double?
        var size = [0, 0]
        var textRight: Double?
        var lastSeconds = -Double.infinity, stillFor = 0.0
        let shots = options.shots.sorted()
        var asked: [StageShot] = []
        while true {
            let app = try Stage.state(transport)
            guard let shown = app.windows.first(where: { $0.number == judged }) else {
                throw StageError("window \(judged) closed while it was staged")
            }
            if app.reloads != reloads {
                throw StageError(
                    "cozydev reloaded its scene file \(Expectations.plain(max(app.seconds, 0))) s into the play: stage it again")
            }
            if shown.motion == "hidden" {
                throw StageError(
                    "window \(judged) stopped drawing at \(Expectations.plain(max(app.seconds, 0))) s (hidden, or the screen "
                        + "is locked): bring it to the front, unlock and stage it again")
            }
            if shown.scene != nil {
                throw StageError("window \(judged) shows a scene that is not a glyph theme")
            }
            size = [shown.width, shown.height]
            textRight = shown.textRight
            if let glyphs = shown.glyphs, app.seconds > 0 {
                samples.append((app.seconds, glyphs))
                var sentNow = false
                while next < steps.count {
                    let step = steps[next]
                    if let at = step.at {
                        guard app.seconds >= at else { break }
                    } else if let held = heldAt {
                        guard app.seconds - held >= (step.wait ?? 0) else { break }
                    } else if sentNow {
                        // This state is from before a step sent on this poll: a `when` is judged from the next one.
                        break
                    } else if holds(step.when ?? [], in: glyphs) != true {
                        guard app.seconds - waitFrom >= (step.within ?? Moments.defaultWait) else { break }
                        gaveUp.append(next)
                        waitFrom = app.seconds
                        next += 1
                        continue
                    } else if let wait = step.wait, wait > 0 {
                        heldAt = app.seconds
                        break
                    }
                    heldAt = nil
                    let reply = try say(step.do)
                    afterTicks[next] = RemoteReply.afterTick(in: reply)
                    applied[next] = RemoteReply.seconds(in: reply) ?? app.seconds
                    waitFrom = app.seconds
                    next += 1
                    sentNow = true
                }
                // Each shot on the first poll at or past its second, asked again when the last shot's capture still runs.
                while asked.count < shots.count, app.seconds >= shots[asked.count] {
                    let word = Stage.framesWord(judged: judged, in: first)
                    let reply = try transport.send(word)
                    sent.append(word)
                    if reply.hasPrefix("error: a capture is running") { break }
                    guard reply.hasPrefix("ok frames "), let into = reply.range(of: " into ") else {
                        throw StageError("cozydev answered \(Printable.quoted(word)) with \(Printable.quoted(reply))")
                    }
                    asked.append(StageShot(asked: shots[asked.count], folder: String(reply[into.upperBound...])))
                }
            } else if shown.glyphs == nil, app.seconds > Stage.stillLimit {
                throw StageError(
                    "window \(judged) has not said what its glyph scene shows \(Expectations.plain(app.seconds)) s into the "
                        + "play: cozydev is an older build, or it shows no glyph theme")
            }
            if app.seconds > end { break }
            if app.seconds == lastSeconds {
                stillFor += poll
                if stillFor >= Stage.stillLimit {
                    throw StageError(
                        "the scene's seconds stood at \(Expectations.plain(app.seconds)) s for "
                            + "\(Moments.plain(Stage.stillLimit)) s of polls: is the scene paused?")
                }
            } else {
                (lastSeconds, stillFor) = (app.seconds, 0)
            }
            transport.wait(poll)
        }
        let (agentSent, playNotes) = Stage.readPlay(play, options: options)
        notes += playNotes
        return StageRecord(
            sent: sent, applied: applied, gaveUp: gaveUp, unsent: Array(next..<steps.count),
            expectations: judge(moment, samples: samples, applied: applied, slack: poll), window: arranged.line,
            guiding: guiding, size: size, notes: notes, route: [], doc: first.doc, held: [], textRight: textRight,
            afterTicks: afterTicks, shots: asked, agentSent: agentSent,
            kind: first.windows.first { $0.number == judged }?.kind)
    }
}
