import CozyCore
import Foundation

/// A moments file that could not be read, or a name no moment has.
public struct MomentsError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// A name's meaning for a theme: a recipe of its own, or a shot of its references' or of the contact sheet's.
public struct ResolvedMoment {
    /// For a shot: its name and an `about` that shows its flags.
    public var moment: Moment
    public var origin: Moments.Origin
    /// Set for a reference's or the sheet's: the tool's only.
    public var shot: ShotOptions?

    public init(moment: Moment, origin: Moments.Origin, shot: ShotOptions?) {
        self.moment = moment
        self.origin = origin
        self.shot = shot
    }

    /// One of a theme's own recipes.
    public init(_ recipe: Moment) {
        self.init(moment: recipe, origin: .theme, shot: nil)
    }
}

/// A theme's moments: its own recipes in `moments.json` (`{"moments": [ … ]}`), read with their caps, what is
/// wrong with one, and what a recipe forces; and every name a moment can go by, the references' and the contact
/// sheet's after the theme's own.
public enum Moments {
    public static let fileName = "moments.json"
    public static let fileBytes = 512 << 10, mostMoments = 128, mostSteps = 32, mostExpectations = 16
    public static let mostReads = 8, longestText = 200, longestRun = 600.0, longestAgentRun = 900.0, defaultWait = 60.0, mostWatches = 6
    /// The longest a step's `wait` may hold its word back after its atoms held.
    public static let longestStepWait = 60.0
    /// The most of the context's tenths a start lays, as `shot --signals fish=` takes them.
    public static let mostTenths = 10
    /// The most atoms a start yields to.
    public static let mostYields = 4
    public static let defaultWeather = "0 3 30", defaultPlace = "59.3293,18.0686"

    public static let agentHooks: Set<String> = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
        "SubagentStart", "SubagentStop", "PreCompact", "PostCompact", "Stop", "StopFailure",
    ]
    public static let toolHooks: Set<String> = ["PreToolUse", "PostToolUse", "PostToolUseFailure"]

    public enum Origin: String, Codable { case theme, reference, sheet }

    /// The calendar a recipe's words are read in: Stockholm's, whatever the machine's.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ShotOptions.stockholmZone
        return calendar
    }

    /// The first row's moment as a shot, for `Cost.measure`: a reference's or the sheet's own options; for a recipe,
    /// its `at`, its place, its weather (code, the remote's 10 °C, wind, cloudiness, and Kp) and its size with the
    /// text's edge by the size's rule. `withoutSteps` says that a recipe's start and steps are not part of it.
    public static func costOptions(_ moment: ResolvedMoment) throws -> (options: ShotOptions, withoutSteps: Bool) {
        if let shot = moment.shot { return (shot, false) }
        let recipe = moment.moment
        var flags: [String] = []
        if let at = recipe.at { flags += ["--at", at] }
        flags += ["--place", recipe.place ?? defaultPlace]
        let words = "weather " + (recipe.weather ?? defaultWeather)
        guard case .weather(let code, let wind, let cloudiness, let kp) = try StudioRun.parse(words, calendar: calendar)
        else { throw StudioError("\(Printable.quoted(words)) is not the remote's weather") }
        let weather = [
            Double(code), Page.fallbackWeather.temperature, wind ?? Page.fallbackWeather.wind, cloudiness ?? Page.fallbackWeather.cloudiness,
        ]
        flags += ["--weather", weather.map(plain).joined(separator: ",")]
        if let kp { flags += ["--kp", plain(kp)] }
        if let size = recipe.sizes?.first { flags += ["--size", size] }
        var options: ShotOptions
        do {
            options = try ShotOptions.parse(flags)
        } catch let error as ShotOptionsError {
            throw StudioError(
                "the moment \(Printable.name(recipe.name)) cannot be costed as a shot: \(Printable.quoted(error.message))")
        }
        options.textRight = StudioRun.textRight(width: options.width, height: options.height, given: recipe.textRight)
        return (options, recipe.start != nil || !(recipe.steps ?? []).isEmpty)
    }

    // MARK: Reading

    /// The theme's own moments; none when it has no file.
    public static func load(theme: URL) throws -> [Moment] {
        try load(file: theme.appendingPathComponent(fileName))
    }

    /// The moments of a moments file, the theme's or another (`diff --moments`); none when there is no such file.
    public static func load(file url: URL) throws -> [Moment] {
        try read(file: url).moments
    }

    /// True inside `Moments.leniently`: a moments file is read as a stranger's, an unknown field a note and not a
    /// refusal. Only the receive path sets it.
    @TaskLocal static var lenient = false

    /// Runs `body` with every moments file read leniently (`Moment.lenient`).
    static func leniently<T>(_ body: () throws -> T) rethrows -> T {
        try $lenient.withValue(true, operation: body)
    }

    /// `load`, with the notes a lenient read leaves, the unknown fields it passed over, each with the file named.
    static func read(file url: URL) throws -> (moments: [Moment], notes: [String]) {
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], []) }
        // Read as a bake reads a theme's files: a regular file of at most the cap, before a byte is read.
        let text: String
        do {
            text = try Bake.readText(url, cap: fileBytes, label: url.lastPathComponent)
        } catch BakeError.manifest(let message) {
            throw MomentsError("\(message), in \(url.deletingLastPathComponent().path)")
        }
        struct File: Decodable { var moments: [Moment] }
        let moments: [Moment]
        let decoder = JSONDecoder()
        let notes = Moment.Notes()
        if lenient {
            decoder.userInfo[Moment.lenient] = true
            decoder.userInfo[Moment.notes] = notes
        }
        do {
            moments = try decoder.decode(File.self, from: Data(text.utf8)).moments
        } catch let error as Moment.UnknownField {
            throw MomentsError("\(url.lastPathComponent): \(error)")
        } catch {
            throw MomentsError("\(url.lastPathComponent) is not {\"moments\": [{\"name\": \"…\", \"at\": \"…\", …}]}: \(Printable.quoted("\(error)"))")
        }
        guard moments.count <= mostMoments else {
            throw MomentsError("\(url.lastPathComponent) holds \(moments.count) moments, at most \(mostMoments)")
        }
        var seen = Set<String>()
        for moment in moments {
            guard isName(moment.name) else {
                throw MomentsError(
                    "the moment \(Printable.name(moment.name)) should be named by lower-case letters, digits, - and _, "
                        + "at most 64")
            }
            guard seen.insert(moment.name).inserted else {
                throw MomentsError("two moments are called \(moment.name)")
            }
        }
        return (moments, notes.lines.map { "\(url.lastPathComponent): \($0)" })
    }

    /// Whether a moment may be called this: lower-case letters, digits, - and _, at most 64.
    static func isName(_ name: String) -> Bool {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_".unicodeScalars)
        return (1...64).contains(name.count) && name.unicodeScalars.allSatisfy(allowed.contains)
    }

    /// Every moment a name can mean for the theme: its own, then its references', then the contact sheet's. With
    /// `file`, the own moments are that file's and the references those of the folder it lies in.
    public static func all(theme: URL, doc: SceneDoc, file: URL? = nil) throws -> [ResolvedMoment] {
        var all = try (file.map { try load(file: $0) } ?? load(theme: theme)).map(ResolvedMoment.init)
        let folder = file?.deletingLastPathComponent() ?? theme
        // `Reference.moments(in:)` throws when the file is missing, so a theme without one has none.
        let references = folder.appendingPathComponent(Reference.folderName).appendingPathComponent(Reference.momentsName)
        if FileManager.default.fileExists(atPath: references.path) {
            do {
                for reference in try Reference.moments(in: folder) {
                    let about = reference.flags.joined(separator: " ")
                    all.append(ResolvedMoment(
                        moment: Moment(name: reference.name, about: about), origin: .reference,
                        shot: try ShotOptions.parse(reference.flags)))
                }
            } catch let error as CompareError {
                throw MomentsError("reference/\(Reference.momentsName): \(Printable.quoted(error.message))")
            }
        }
        for frame in try ContactSheet.frames(of: doc) {
            all.append(ResolvedMoment(
                moment: Moment(name: frame.name, about: flags(of: frame.options)), origin: .sheet, shot: frame.options))
        }
        return all
    }

    public static func resolve(_ name: String, theme: URL, doc: SceneDoc, file: URL? = nil) throws -> ResolvedMoment {
        try resolve([name], theme: theme, doc: doc, file: file)[0]
    }

    /// The moments by their names, as every command that runs one finds them. A theme's own recipe that
    /// `moments --lint` refuses is refused here too, with the same problems, so no command runs a recipe that
    /// would set the scene wrong without saying so.
    public static func resolve(_ names: [String], theme: URL, doc: SceneDoc, file: URL? = nil) throws -> [ResolvedMoment] {
        let every = try all(theme: theme, doc: doc, file: file)
        let taken = Set(every.filter { $0.origin != .theme }.map(\.moment.name))
        return try names.map { name in
            guard let found = every.first(where: { $0.moment.name == name }) else {
                throw MomentsError(
                    "no moment called \(Printable.name(name)): neither the theme's own, its references' nor the sheet's "
                        + "(cozydev-theme moments lists them)")
            }
            if found.origin == .theme {
                let problems = Moments.problems(
                    found.moment, doc: doc, taken: taken, own: Set(every.filter { $0.origin == .theme }.map(\.moment.name)))
                guard problems.isEmpty else {
                    throw MomentsError(
                        "the moment \(Printable.name(name)) is not run, as moments --lint refuses it: "
                            + problems.joined(separator: "; "))
                }
            }
            return found
        }
    }

    /// A shot's options as the flags that give them, for a person to read.
    static func flags(of options: ShotOptions) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = options.timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        var at = formatter.string(from: options.at)
        if at.hasSuffix(":00") { at.removeLast(3) }
        var flags = ["--at", at]
        if options.timeZone != ShotOptions.stockholmZone { flags += ["--tz", options.timeZone.identifier] }
        if options.place != Astro.stockholm {
            flags += ["--place", "\(plain(options.place.latitude)),\(plain(options.place.longitude))"]
        }
        if let weather = options.weather {
            flags += [
                "--weather",
                [Double(weather.code), weather.temperature, weather.wind, weather.cloudCover].map(plain)
                    .joined(separator: ","),
            ]
        }
        if let kp = options.kp { flags += ["--kp", plain(kp)] }
        if !options.signals.isEmpty { flags += ["--signals", options.signals] }
        if !options.events.isEmpty {
            flags += ["--event", options.events.joined(separator: ","), "--event-age", plain(options.eventAge)]
        }
        if let rained = options.rainedMinutes { flags += ["--rained", plain(rained)] }
        if options.iss { flags.append("--iss") }
        if options.seconds != ShotOptions().seconds { flags += ["--time", plain(options.seconds)] }
        if (options.width, options.height) == ShotOptions.fullSize {
            flags += ["--size", "full"]
        } else if (options.width, options.height) != (960, 600) {
            flags += ["--size", "\(options.width)x\(options.height)"]
        }
        for (on, flag) in [
            (options.still, "--still"), (options.coarse, "--coarse"), (options.light, "--light"),
            (options.text, "--text"), (options.everyday, "--everyday"),
        ] where on { flags.append(flag) }
        if let right = options.textRight { flags += ["--text-right", plain(right)] }
        if options.noText { flags += ["--text-right", "none"] }
        return flags.joined(separator: " ")
    }

    /// A number as a person writes it: 1800, not 1800.0.
    static func plain(_ value: Double) -> String {
        value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : "\(value)"
    }

    // MARK: What a recipe forces

    /// The kinds the remote's `event` can force in this theme: the engine's, the doc's schedules', those a script
    /// names among its schedules, and the three the remote forces by its own means, `rainbow`, `shootingStar` and
    /// `satellite` (`ForcedEvents.swift:14-17`).
    public static func eventKinds(doc: SceneDoc) -> Set<String> {
        var kinds = Set(SkyEvents.engine.map(\.kind) + doc.schedules.map(\.kind))
        for script in doc.scripts.values { kinds.formUnion(script.schedules) }
        kinds.formUnion(["rainbow", "shootingStar", "satellite"])
        return kinds
    }

    /// The header's words in the order they are applied: `at`, `weather`, `place`, then `speed` and `motion` when
    /// given.
    public static func header(_ moment: Moment) -> [String] {
        var words: [String] = []
        if let at = moment.at { words.append("at \(at)") }
        words.append("weather \(moment.weather ?? defaultWeather)")
        words.append("place \(moment.place ?? defaultPlace)")
        if let speed = moment.speed { words.append("speed \(plain(speed))") }
        if let motion = moment.motion { words.append("motion \(motion)") }
        return words
    }

    /// What the recipe forces, as the words that do it, in order.
    public static func forced(_ moment: Moment) -> [String] {
        var words = header(moment)
        if let start = moment.start {
            words.append(
                "start \(start.place) \(start.pose)" + (start.tenths.map { " tenths \($0)" } ?? "")
                    + (start.yields.map { $0.isEmpty ? "" : " yields \($0.joined(separator: ","))" } ?? "")
                    + (start.carry.map { " carry \($0)" } ?? ""))
        }
        words += (moment.steps ?? []).map(\.do)
        return words
    }

    // MARK: What is wrong

    /// What is wrong with one of the theme's own moments for this doc, one line each; empty when nothing is.
    /// `taken` are the names its references and the sheet already use; `own` are the theme's own moments, which its
    /// siblings must be among (not checked when nil).
    public static func problems(_ moment: Moment, doc: SceneDoc, taken: Set<String> = [], own: Set<String>? = nil) -> [String] {
        var found: [String] = []
        let calendar = calendar
        let kinds = eventKinds(doc: doc)
        let agent = moment.isAgents
        let runCap = agent ? longestAgentRun : longestRun

        // The header.
        if agent {
            found += wallClockProblems(moment)
            if moment.start != nil { found.append("start: an agent moment has no man to place; leave it out") }
        } else if let at = moment.at {
            let read = try? RemoteCommand.parse("at \(at)", calendar: calendar)
            let whole: Bool
            if case .at(.date(_)) = read { whole = true } else { whole = false }
            // As a local time in Stockholm, the way the run and `stage` give it its offset.
            if !whole || ShotOptions.date(at, in: ShotOptions.stockholmZone) == nil {
                found.append("at: \(Printable.quoted(at)) is not a whole date and time like 2026-10-26T13:00, in Stockholm")
            }
        } else if !agent {
            found.append("no at: a recipe's day is a whole date and time like 2026-10-26T13:00, in Stockholm")
        }
        func word(_ line: String) -> RemoteCommand? {
            do {
                return try RemoteCommand.parse(line, calendar: calendar)
            } catch let error as RemoteCommandError {
                // The remote's message echoes the theme's words, so it is printed as free text.
                found.append("the remote does not read it: \(Printable.quoted(error.message))")
            } catch {
                found.append("the remote does not read it: \(Printable.quoted("\(error)"))")
            }
            return nil
        }
        if let weather = moment.weather { _ = word("weather \(weather)") }
        if let place = moment.place, case .place(nil) = word("place \(place)") {
            found.append("place: off would leave the place to the feed; a recipe's place is pinned")
        }
        if let speed = moment.speed, !agent { _ = word("speed \(plain(speed))") }
        if let motion = moment.motion { _ = word("motion \(motion)") }
        if moment.iss != nil { found.append("iss: the man's themes have no satellites in a moment's world; leave it out") }

        if taken.contains(moment.name) { found.append("\(Printable.name(moment.name)) is also a reference's or the sheet's name") }

        // The atoms, wherever they are.
        let items = Set(doc.layers.flatMap { $0.items.map(\.id) })
        func atoms(_ list: [String], sights allowed: Bool = true) {
            for atom in list {
                if let (seen, _) = SightAtom.parse(atom) {
                    if !allowed {
                        found.append("\(Printable.quoted(atom)) is seen only in the tool's run, which an agent moment never gets, so no step can wait on it")
                    }
                    for item in seen.items where !items.contains(item) {
                        found.append("no layer has an item called \(Printable.name(item))")
                    }
                    if seen.namesDown, items.contains("down") {
                        found.append(
                            "\(Printable.quoted(atom)) names the thing he set down, and the theme has an item called down too")
                    }
                    for place in seen.places where doc.places[place] == nil {
                        found.append("the scene has no place called \(Printable.name(place))")
                    }
                    continue
                }
                guard SceneState.readable(atom) else {
                    found.append("\(Printable.quoted(atom)) is not an atom the state reads")
                    continue
                }
                let body = atom.hasPrefix("not-") ? String(atom.dropFirst(4)) : atom
                if body.hasPrefix("event:") {
                    let kind = String(body.dropFirst("event:".count))
                    if !kinds.contains(kind) { found.append("the theme has no event called \(Printable.name(kind))") }
                }
                for prefix in ["carries:", "down:"] where body.hasPrefix(prefix) {
                    let thing = String(body.dropFirst(prefix.count))
                    if doc.carried[thing] == nil { found.append("the theme carries no thing called \(Printable.name(thing))") }
                }
            }
            for place in SceneState.places(in: list) where doc.places[place] == nil {
                found.append("the scene has no place called \(Printable.name(place))")
            }
        }

        // Where he starts.
        if let start = moment.start {
            if doc.places[start.place] == nil {
                found.append("start: the scene has no place called \(Printable.name(start.place))")
            }
            if ManPose(rawValue: start.pose) == nil {
                found.append("start: \(Printable.name(start.pose)) is no pose of the man's")
            }
            if ManPose(rawValue: start.pose) != nil, let problem = carryProblem(start, doc: doc) {
                found.append("start: \(problem)")
            }
            if let tenths = start.tenths, !(0...mostTenths).contains(tenths) {
                found.append("start: tenths \(tenths) is not from 0 to \(mostTenths)")
            }
            if let yields = start.yields {
                if yields.count > mostYields { found.append("start: yields \(yields.count) atoms, at most \(mostYields)") }
                for atom in yields {
                    guard let (read, _) = StateCondition.parse(atom) else {
                        found.append("start: yields to \(Printable.quoted(atom)), which is no atom of the format's conditions")
                        continue
                    }
                    switch read {
                    case .at(let place), .by(let place):
                        if doc.places[place] == nil {
                            found.append("start: yields to \(Printable.quoted(atom)), and the scene has no place called "
                                + Printable.name(place))
                        }
                    default: break
                    }
                }
            }
        }

        // The steps.
        let steps = moment.steps ?? []
        if steps.count > mostSteps { found.append("\(steps.count) steps, at most \(mostSteps)") }
        for (i, step) in steps.enumerated() {
            switch (step.at, step.when) {
            case (nil, nil): found.append("steps[\(i)] has neither at nor when; give it one of them")
            case (.some, .some): found.append("steps[\(i)] has both at and when; give it one of them")
            default: break
            }
            if let at = step.at, !(0...runCap).contains(at) {
                found.append("steps[\(i)]: at \(plain(at)) is not from 0 to \(plain(runCap)) s")
            }
            if let within = step.within, !(0...runCap).contains(within) {
                found.append("steps[\(i)]: within \(plain(within)) is not from 0 to \(plain(runCap)) s")
            }
            if let wait = step.wait {
                if step.when == nil {
                    found.append("steps[\(i)]: wait goes only with when")
                } else if !(wait > 0 && wait <= longestStepWait) {
                    found.append("steps[\(i)]: wait \(plain(wait)) is not over 0 and at most \(plain(longestStepWait)) s")
                }
            }
            // A `when` may wait on what is seen, in the tool's run; `stage` refuses such a moment, and an agent moment,
            // which is played in the app alone, may not have one.
            if let when = step.when { atoms(when, sights: !agent) }
            if agent, let first = step.do.split(whereSeparator: \.isWhitespace).first, ["at", "now", "speed"].contains(first) {
                found.append("steps[\(i)]: \(first) sets the day or its pace, which an agent moment leaves to the wall clock")
            }
            guard let command = word(step.do) else { continue }
            if !command.isForRecipes {
                let first = step.do.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? step.do
                found.append("\(Printable.name(first)) is for the remote by hand, not for a recipe")
            }
            // A recipe's world is always pinned: a step may pin it again, never let it go.
            switch command {
            case .now: found.append("now would unpin the recipe's world")
            case .place(nil): found.append("place off would unpin the recipe's world")
            case .number, .fire:
                let first = step.do.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? step.do
                found.append(
                    "steps[\(i)]: \(first) is a glyph theme's word: a scene has no numbers to pin and no events to fire "
                        + "by name; its own are the remote's event words")
            case .count, .limit:
                let first = step.do.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? step.do
                found.append("steps[\(i)]: \(first) is a glyph theme's word: a scene reads no sessions, plan or limit")
            default: break
            }
            switch command {
            case .event(let kind?, _), .eventOnce(let kind):
                if !kinds.contains(kind) { found.append("the theme has no event called \(Printable.name(kind))") }
            default: break
            }
        }

        // What to watch.
        if moment.watch != nil, moment.watches != nil { found.append("watch and watches both given: use one") }
        let watching = moment.allWatches
        if let many = moment.watches {
            if many.count > mostWatches { found.append("watches: \(many.count) watches, at most \(mostWatches)") }
            for (i, pair) in zip(many, many.dropFirst()).enumerated() where !(pair.1.from >= pair.0.to) {
                found.append("watches[\(i + 1)]: from \(plain(pair.1.from)) is not after the end of the one before, \(plain(pair.0.to))")
            }
        }
        for (i, watch) in watching.enumerated() {
            let name = moment.watches == nil ? "watch" : "watches[\(i)]"
            if !(watch.from >= 0) { found.append("\(name): from \(plain(watch.from)) is under 0") }
            if !(watch.to > watch.from) { found.append("\(name): to \(plain(watch.to)) is not after from \(plain(watch.from))") }
            if watch.to > runCap {
                found.append("\(name): to \(plain(watch.to)) is over the \(plain(runCap)) s a run may last")
            }
            for region in watch.regions ?? [] {
                switch region {
                case .man, .rect: break
                case .item(let item) where !items.contains(item):
                    found.append("\(name): no layer has an item called \(Printable.name(item))")
                case .place(let place, _) where doc.places[place] == nil:
                    found.append("\(name): the scene has no place called \(Printable.name(place))")
                default: break
                }
            }
        }
        for sibling in moment.siblings ?? [] {
            if sibling == moment.name {
                found.append("siblings: \(Printable.name(sibling)) is the moment itself")
            } else if let own, !own.contains(sibling) {
                found.append("siblings: the theme has no moment called \(Printable.name(sibling))")
            }
        }

        // What should hold.
        let expectations = moment.expect ?? []
        if expectations.count > mostExpectations {
            found.append("\(expectations.count) expectations, at most \(mostExpectations)")
        }
        for (j, expectation) in expectations.enumerated() {
            let forms = [
                ("at", expectation.at != nil), ("by", expectation.by != nil), ("after", expectation.after != nil),
                ("never", expectation.never == true),
            ].filter(\.1).map(\.0)
            if forms.isEmpty {
                found.append("expect[\(j)] should have one of at, by, after and never")
            } else if forms.count > 1 {
                found.append(
                    "expect[\(j)] has \(forms.dropLast().joined(separator: ", ")) and \(forms.last!); "
                        + "it should have one of at, by, after and never")
            }
            if let at = expectation.at, !(0...longestRun).contains(at) {
                found.append("expect[\(j)]: at \(plain(at)) is not from 0 to \(plain(longestRun)) s")
            }
            if let from = expectation.from {
                if expectation.never != true { found.append("expect[\(j)]: from goes only with never") }
                if !(0...longestRun).contains(from) {
                    found.append("expect[\(j)]: from \(plain(from)) is not from 0 to \(plain(longestRun)) s")
                }
            }
            if agent, expectation.after != nil {
                found.append("expect[\(j)]: after counts from a step of the remote's words, which an agent moment is not played by; use by")
            }
            if let after = expectation.after, !agent {
                if !steps.indices.contains(after) {
                    found.append(
                        steps.isEmpty
                            ? "expect[\(j)]: after \(after) is no step's index; the recipe has no steps"
                            : "expect[\(j)]: after \(after) is no step's index, 0 to \(steps.count - 1)")
                }
                if expectation.within == nil { found.append("expect[\(j)]: after needs a within") }
            }
            if agent {
                for atom in expectation.holds where SightAtom.parse(atom) != nil {
                    found.append("expect[\(j)]: \(Printable.quoted(atom)) is seen only in the tool's run, which an agent moment never gets")
                }
                atoms(expectation.holds.filter { SightAtom.parse($0) == nil })
            } else {
                atoms(expectation.holds)
            }
        }

        // What an agent does.
        found += agentAndHoursProblems(moment)

        // Sizes, text and form.
        if moment.form != nil { found.append("form is a glyph theme's: a scene has one form") }
        for size in moment.sizes ?? [] where (try? ShotOptions.parse(["--size", size])) == nil {
            found.append(
                "sizes: \(Printable.quoted(size)) is neither full nor points like 960x600, at most "
                    + "\(ShotOptions.largest.width)x\(ShotOptions.largest.height)")
        }
        let reads = moment.reads ?? []
        if reads.count > mostReads { found.append("\(reads.count) lines in reads, at most \(mostReads)") }
        for (k, line) in reads.enumerated() where line.count > longestText {
            found.append("reads[\(k)] is \(line.count) characters, at most \(longestText)")
        }
        if let about = moment.about, about.count > longestText {
            found.append("about is \(about.count) characters, at most \(longestText)")
        }
        if let pending = moment.pending, let problem = pendingProblem(pending) { found.append("pending: \(problem)") }

        // One line a problem, each once.
        var seen = Set<String>()
        return found.filter { seen.insert($0).inserted }
    }

    /// What is wrong with a start's `carry`: a thing the theme does not carry, or a pose other than the one it is held
    /// in, in which the staged step would draw nothing in his hands. Nil when it carries nothing, or does it right.
    static func carryProblem(_ start: Moment.Start, doc: SceneDoc) -> String? {
        guard let name = start.carry else { return nil }
        guard let thing = doc.carried[name] else { return "the theme carries no thing called \(Printable.name(name))" }
        let held = thing.held.pose.rawValue
        guard start.pose == held else {
            let how = thing.held == .arms ? "in his arms" : "led beside him"
            return "\(Printable.name(name)) is held \(how), in pose \(held), not \(Printable.name(start.pose))"
        }
        return nil
    }

    /// Why a moment's `pending` is not 1 to 200 printable characters, or nil when it is. It is printed as it is, so
    /// no character in it may move or hide the line.
    static func pendingProblem(_ pending: String) -> String? {
        if pending.trimmingCharacters(in: .whitespaces).isEmpty {
            return "says nothing; say why the moment waits and which task rewrites it"
        }
        if pending.count > longestText { return "\(pending.count) characters, at most \(longestText)" }
        let hidden = pending.unicodeScalars.contains { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .unassigned, .privateUse, .surrogate: return true
            default: return false
            }
        }
        return hidden ? "holds a character that is not printable" : nil
    }

    /// Why the moment waits, when it is marked so in a form that may be printed; nil when it does not wait.
    public static func waits(_ moment: Moment) -> String? {
        moment.pending.flatMap { pendingProblem($0) == nil ? $0 : nil }
    }

    /// An agent moment is played on the wall clock: what in it pins the day or runs it faster, one line each. A glyph
    /// theme's lint says the same.
    static func wallClockProblems(_ moment: Moment) -> [String] {
        var found: [String] = []
        if moment.at != nil { found.append("at: an agent moment is played on the wall clock; leave the day out") }
        if moment.speed != nil { found.append("speed: an agent moment is played on the wall clock; leave it out") }
        return found
    }

    /// What is wrong with what an agent does and the hours it may be staged in: the agent's steps (`agentProblems`),
    /// hours on a moment that is not an agent's, and hours that do not read. A glyph theme's lint says the same.
    static func agentAndHoursProblems(_ moment: Moment) -> [String] {
        var found: [String] = []
        if moment.isAgents { found += agentProblems(moment.agent ?? []) }
        if let hours = moment.hours {
            if !moment.isAgents {
                found.append("hours: only an agent moment has hours")
            } else if let problem = hoursProblem(hours) {
                found.append("hours: \(problem)")
            }
        }
        return found
    }

    /// What is wrong with an agent moment's steps, by their index. A report's text is never repeated here: it is what
    /// is checked, and it is the part that could reach the tab's title or the terminal.
    static func agentProblems(_ steps: [Moment.AgentStep]) -> [String] {
        var found: [String] = []
        var before = 0.0
        for (i, step) in steps.enumerated() {
            let name = "step \(i)"
            if !(0...longestAgentRun).contains(step.at) {
                found.append("\(name): at is not from 0 to \(plain(longestAgentRun)) s")
            } else if step.at < before {
                found.append("\(name): at \(plain(step.at)) is before the step before it, \(plain(before)) s")
            } else {
                before = step.at
            }
            let given = [step.hook != nil, step.context != nil, step.report != nil].filter { $0 }.count
            if given != 1 { found.append("\(name): give exactly one of hook, context and report") }
            if let hook = step.hook, !agentHooks.contains(hook) {
                found.append("\(name): \(Printable.name(hook)) is no hook the app reads")
            }
            if let tool = step.tool {
                if !toolHooks.contains(step.hook ?? "") {
                    found.append("\(name): tool goes only with PreToolUse, PostToolUse or PostToolUseFailure")
                } else if Printable.name(tool) != tool {
                    found.append("\(name): tool is not a plain name of letters, digits, - and _, at most 64")
                }
            }
            if let context = step.context, !(1...100).contains(context) {
                found.append("\(name): context \(context) is not from 1 to 100")
            }
            if let report = step.report {
                let scalars = report.unicodeScalars
                if scalars.count > longestText { found.append("\(name): report is \(scalars.count) characters, at most \(longestText)") }
                if !scalars.allSatisfy({ (0x20...0x7E).contains($0.value) }) {
                    found.append("\(name): report holds a character that is not printable ASCII (space to ~)")
                }
            }
        }
        return found
    }

    /// Why `hours` is not "HH-HH" (from 00 to 23, to 00 to 24, two different hours), or nil when it is.
    static func hoursProblem(_ hours: String) -> String? {
        let parts = hours.split(separator: "-", omittingEmptySubsequences: false)
        let digits = Set("0123456789")
        guard parts.count == 2, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(digits.contains) }),
            let from = Int(parts[0]), let to = Int(parts[1]), from <= 23, to <= 24
        else { return "\(Printable.quoted(hours)) is not HH-HH like 08-22, from 00 to 23 and to 00 to 24" }
        return from == to ? "from and to are the same hour" : nil
    }
}
