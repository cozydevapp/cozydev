import Foundation

// What a scene is doing, as data a tool and the app's `state` reply both read: where the man stands and what has
// him, the signals as the scene sees them, the flags that hold and the events that are up. Nothing here is drawn;
// it is read off what the director and the world already said.

/// The man as the director last placed him.
public struct ManState: Codable, Equatable, Sendable {
    public var x: Int, feetRow: Int
    /// `ManPose`'s raw value.
    public var pose: String
    public var frame: Int
    public var facingRight: Bool
    public var hidden: Bool
    /// `DirectorOutput.leaving`: true while one of cozydev's own has him at rest, so `at:` does not hold then.
    public var leaving: Bool
    public var place: String?
    /// The name of a moment that plays over his pose.
    public var moment: String?
    public var lift: Int
    /// `DirectorOutput.routine`.
    public var routine: String?
    /// `DirectorOutput.script`.
    public var script: String?
    /// `OwnScript`'s raw value.
    public var own: String?
    /// "off", "asking", "done" or "urgent".
    public var light: String
    /// The items a running script shows, sorted.
    public var shown: [String]
    /// The small klumps in sight.
    public var smalls: Int
    /// The commits that stand grown in the garden.
    public var gardenUp: Int
    /// He is on a way at an end of a hidden or door edge (`ManPlacement.way`).
    public var onWay: Bool
    /// The way's place: where he goes in or comes out; nil off a way.
    public var wayPlace: String?
    /// The walker has him out of sight on a door or hidden edge; false under a script's hidden step.
    public var inside: Bool
    /// How far a door stands open, 0...1; nil while no door swings.
    public var door: Double?
    /// `DirectorOutput.laid`; nil from an app built before it, where `laid:` reads the tenths.
    public var laid: Int?
    /// The things aloft, of every item together (`DirectorOutput.aloft`); nil from an app built before it, where
    /// `aloft:<n>` holds for no n.
    public var aloft: Int?
    /// The id of the theme's thing in his hands (`DirectorOutput.carried`); nil while he carries nothing, and from an
    /// app built before it.
    public var carries: String?
    /// The theme's thing he set down when the alarm found him carrying it, and where it stands
    /// (`DirectorOutput.down`); nil while none stands down, and from an app built before it.
    public var down: Down?
    /// The two places he is between, in the order he goes (`ManPlacement.between`): on a walk, the one he comes from
    /// and the one he goes to; on a ride, the places of the track's keys either side of where he is; at rest along an
    /// edge, its two places. Nil at a place, off the graph, and from an app built before it.
    public var between: [String]?
    /// The track he rides (`DirectorOutput.ride`): of a step that names several, the one its script's number picked.
    /// Nil off a ride, and from an app built before it.
    public var ride: String?

    /// A thing set down: its name in the theme's carried things, his left edge and his feet's row as he stood
    /// setting it down, in scene pixels.
    public struct Down: Codable, Equatable, Sendable {
        public var thing: String
        public var x: Int, feetRow: Int

        public init(thing: String, x: Int, feetRow: Int) {
            self.thing = thing
            self.x = x
            self.feetRow = feetRow
        }
    }

    public init(
        x: Int, feetRow: Int, pose: String, frame: Int, facingRight: Bool, hidden: Bool, leaving: Bool,
        place: String?, moment: String?, lift: Int, routine: String?, script: String?, own: String?, light: String,
        shown: [String], smalls: Int, gardenUp: Int, onWay: Bool = false, wayPlace: String? = nil,
        inside: Bool = false, door: Double? = nil, laid: Int? = nil, aloft: Int? = nil,
        carries: String? = nil, down: Down? = nil, between: [String]? = nil, ride: String? = nil
    ) {
        self.x = x
        self.feetRow = feetRow
        self.pose = pose
        self.frame = frame
        self.facingRight = facingRight
        self.hidden = hidden
        self.leaving = leaving
        self.place = place
        self.moment = moment
        self.lift = lift
        self.routine = routine
        self.script = script
        self.own = own
        self.light = light
        self.shown = shown
        self.smalls = smalls
        self.gardenUp = gardenUp
        self.onWay = onWay
        self.wayPlace = wayPlace
        self.inside = inside
        self.door = door
        self.laid = laid
        self.aloft = aloft
        self.carries = carries
        self.down = down
        self.between = between
        self.ride = ride
    }

    public init(_ output: DirectorOutput) {
        let man = output.man
        self.init(
            x: man.x, feetRow: man.feetRow, pose: man.pose.rawValue, frame: man.frame, facingRight: man.facingRight,
            hidden: man.hidden, leaving: output.leaving, place: man.place, moment: man.moment?.moment.rawValue,
            lift: man.lift, routine: output.routine, script: output.script, own: output.own?.rawValue,
            light: Self.name(output.light), shown: output.shown.sorted(), smalls: output.smalls.count,
            gardenUp: output.garden.up, onWay: man.way != nil, wayPlace: man.way?.place, inside: man.inside,
            door: man.door?.open, laid: output.laid, aloft: output.aloft.values.reduce(0) { $0 + $1.count },
            carries: output.carried?.id,
            down: output.down.map { Down(thing: $0.id, x: $0.x, feetRow: $0.feetRow) },
            between: man.between.map { [$0.from, $0.to] }, ride: output.ride)
    }

    static func name(_ light: AlarmLight) -> String {
        switch light {
        case .off: "off"
        case .asking: "asking"
        case .done: "done"
        case .urgent: "urgent"
        }
    }
}

extension ManState {
    /// The fields about ways and doors are read when they are there, so the studio still reads the state of an app
    /// built before them: off a way, not inside, no door.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            x: try c.decode(Int.self, forKey: .x), feetRow: try c.decode(Int.self, forKey: .feetRow),
            pose: try c.decode(String.self, forKey: .pose), frame: try c.decode(Int.self, forKey: .frame),
            facingRight: try c.decode(Bool.self, forKey: .facingRight), hidden: try c.decode(Bool.self, forKey: .hidden),
            leaving: try c.decode(Bool.self, forKey: .leaving), place: try c.decodeIfPresent(String.self, forKey: .place),
            moment: try c.decodeIfPresent(String.self, forKey: .moment), lift: try c.decode(Int.self, forKey: .lift),
            routine: try c.decodeIfPresent(String.self, forKey: .routine),
            script: try c.decodeIfPresent(String.self, forKey: .script),
            own: try c.decodeIfPresent(String.self, forKey: .own), light: try c.decode(String.self, forKey: .light),
            shown: try c.decode([String].self, forKey: .shown), smalls: try c.decode(Int.self, forKey: .smalls),
            gardenUp: try c.decode(Int.self, forKey: .gardenUp),
            onWay: try c.decodeIfPresent(Bool.self, forKey: .onWay) ?? false,
            wayPlace: try c.decodeIfPresent(String.self, forKey: .wayPlace),
            inside: try c.decodeIfPresent(Bool.self, forKey: .inside) ?? false,
            door: try c.decodeIfPresent(Double.self, forKey: .door),
            laid: try c.decodeIfPresent(Int.self, forKey: .laid),
            aloft: try c.decodeIfPresent(Int.self, forKey: .aloft),
            carries: try c.decodeIfPresent(String.self, forKey: .carries),
            down: try c.decodeIfPresent(Down.self, forKey: .down),
            between: try c.decodeIfPresent([String].self, forKey: .between),
            ride: try c.decodeIfPresent(String.self, forKey: .ride))
    }
}

/// His klump as the director last placed it.
public struct KlumpState: Codable, Equatable, Sendable {
    public var x: Int, feetRow: Int
    /// `KlumpPose`'s raw value.
    public var pose: String
    public var hidden: Bool

    public init(x: Int, feetRow: Int, pose: String, hidden: Bool) {
        self.x = x
        self.feetRow = feetRow
        self.pose = pose
        self.hidden = hidden
    }
}

/// The window's signals as the scene sees them on its own day.
public struct SignalsState: Codable, Equatable, Sendable {
    /// "none", "asking", "urgent" or "done".
    public var waiting: String
    /// The seconds it has waited, on the scene's day.
    public var waited: Double?
    public var tenths: Int?
    public var commits: Int
    /// The minutes the agent has worked without a break, on the scene's day: negative when the work began in the
    /// scene's future, as signals timed on another clock can have it.
    public var worked: Double?
    public var agents: Int
    public var compacting: Bool
    /// `ToolKind`'s raw value.
    public var tool: String

    public init(
        waiting: String, waited: Double?, tenths: Int?, commits: Int, worked: Double?, agents: Int, compacting: Bool,
        tool: String
    ) {
        self.waiting = waiting
        self.waited = waited
        self.tenths = tenths
        self.commits = commits
        self.worked = worked
        self.agents = agents
        self.compacting = compacting
        self.tool = tool
    }

    /// The signals at `date`, the scene's day.
    public init(_ signals: SceneSignals, at date: Date) {
        let waiting = signals.isUrgent(at: date) ? "urgent" : signals.waiting.rawValue
        self.init(
            waiting: waiting,
            waited: signals.waiting == .none ? nil : signals.waitingSince.map { date.timeIntervalSince($0) },
            tenths: signals.contextTenths, commits: signals.commits,
            worked: signals.workingSince.map { date.timeIntervalSince($0) / 60 }, agents: signals.agents,
            compacting: Director.isCompacting(signals), tool: signals.tool.rawValue)
    }
}

/// The weather the scene is given, as the remote's `weather` names it.
public struct WeatherState: Codable, Equatable, Sendable {
    /// The WMO code.
    public var code: Int
    /// m/s, before the scene fades it.
    public var wind: Double
    /// Percent.
    public var cloudiness: Double
    public var kp: Double?

    public init(code: Int, wind: Double, cloudiness: Double, kp: Double?) {
        self.code = code
        self.wind = wind
        self.cloudiness = cloudiness
        self.kp = kp
    }
}

/// One view's scene at its last frame.
public struct SceneState: Codable, Equatable, Sendable {
    /// The scene's day.
    public var date: Date
    /// The format's flags that hold, sorted, "always" left out.
    public var flags: [String]
    /// The kinds of the events that are up, sorted.
    public var events: [String]
    /// The faded wind the wind atoms read, m/s.
    public var wind: Double
    /// Nil before the view's first frame.
    public var man: ManState?
    public var klump: KlumpState?
    public var signals: SignalsState
    /// Nil while the scene has no weather that is fresh.
    public var weather: WeatherState?
    public var place: Place

    public init(
        date: Date, flags: [String], events: [String], wind: Double, man: ManState?, klump: KlumpState?,
        signals: SignalsState, weather: WeatherState?, place: Place
    ) {
        self.date = date
        self.flags = flags
        self.events = events
        self.wind = wind
        self.man = man
        self.klump = klump
        self.signals = signals
        self.weather = weather
        self.place = place
    }

    /// The state of a view whose director said `output` (nil before its first frame), in a world seen as `world`
    /// from `inputs`, with the view's signals. Each flag is asked of `StateCondition` itself, so its meaning here is
    /// the format's.
    public init(output: DirectorOutput?, world: WorldSnapshot, inputs: WorldInputs, signals: SceneSignals) {
        let lit = output.map { $0.light != .off } ?? false
        let pouring = output?.pouring ?? false
        let flags = StateCondition.flags.subtracting(["always"])
            .filter { StateCondition(all: [$0]).holds(world: world, signals: signals, lit: lit, pouring: pouring) }
            .sorted()
        var weather: WeatherState?
        // A weather the world no longer reads, gone stale, is none here either.
        if let given = inputs.weather,
            inputs.weatherAt.map({ world.date.timeIntervalSince($0) <= WorldTracker.staleWeather }) ?? true
        {
            weather = WeatherState(code: given.code, wind: given.wind, cloudiness: given.cloudCover, kp: inputs.kp)
        }
        self.init(
            date: world.date, flags: flags, events: Set(world.events.map(\.kind)).sorted(), wind: world.wind,
            man: output.map(ManState.init),
            klump: output.map {
                KlumpState(x: $0.klump.x, feetRow: $0.klump.feetRow, pose: $0.klump.pose.rawValue, hidden: $0.klump.hidden)
            },
            signals: SignalsState(signals, at: world.date), weather: weather, place: inputs.place)
    }

    // MARK: The atoms

    /// An atom the state reads: one of the format's, or one added for the studio about him or the events.
    private enum Atom {
        case format(StateCondition.Atom)
        case pose(String), routine(String), script(String), own(String), event(String)
        /// The theme's thing in his hands, by its name (`ManState.carries`).
        case carries(String)
        /// The theme's thing he set down, standing on the ground, by its name (`ManState.down`).
        case down(String)
        case hidden
        case aloft(Int)
    }

    /// The studio's atoms that take a name, by their prefix.
    private static let named: [(prefix: String, make: (String) -> Atom)] = [
        ("pose:", Atom.pose), ("routine:", Atom.routine), ("script:", Atom.script), ("own:", Atom.own),
        ("event:", Atom.event), ("carries:", Atom.carries), ("down:", Atom.down),
    ]

    private static func parse(_ text: String) -> (atom: Atom, negated: Bool)? {
        if let (atom, negated) = StateCondition.parse(text) { return (.format(atom), negated) }
        let negated = text.hasPrefix("not-")
        let body = negated ? String(text.dropFirst(4)) : text
        if body == "hidden" { return (.hidden, negated) }
        if body.hasPrefix("aloft:") {
            // A whole number of digits only: "+1" and " 1" are none.
            let digits = body.dropFirst(6)
            guard !digits.isEmpty, digits.count <= 2, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber),
                let n = Int(digits)
            else { return nil }
            return (.aloft(n), negated)
        }
        for (prefix, make) in named where body.hasPrefix(prefix) {
            let name = String(body.dropFirst(prefix.count))
            return name.isEmpty ? nil : (make(name), negated)
        }
        return nil
    }

    /// Whether every atom holds; nil when one of them cannot be read.
    public func holds(_ atoms: [String]) -> Bool? {
        var parsed: [(atom: Atom, negated: Bool)] = []
        for text in atoms {
            guard let one = Self.parse(text) else { return nil }
            parsed.append(one)
        }
        return parsed.allSatisfy { value(of: $0.atom) != $0.negated }
    }

    private func value(of atom: Atom) -> Bool {
        switch atom {
        case .format(let atom):
            switch atom {
            // "pouring" follows his frame, in sight, as `DirectorOutput.pouring` does.
            case .flag("pouring"):
                return man.map { !$0.hidden && ManPose(rawValue: $0.pose)?.holdsThePot(frame: $0.frame) == true } ?? false
            case .flag(let flag): return flag == "always" || flags.contains(flag)
            case .windAtLeast(let speed): return wind >= speed
            case .windBelow(let speed): return wind < speed
            case .tenths(let n): return (signals.tenths ?? 0) == n
            case .laid(let n): return (man?.laid ?? signals.tenths ?? 0) == n
            // As `DocScene.stands`: arrived, in sight, and not leaving his props behind.
            case .at(let place): return man.map { $0.place == place && !$0.hidden && !$0.leaving } ?? false
            case .by(let place): return man?.place == place
            }
        case .pose(let name): return man?.pose == name
        case .routine(let name): return man?.routine == name
        case .script(let name): return man?.script == name
        case .own(let name): return man?.own == name
        case .carries(let name): return man?.carries == name
        case .down(let name): return man?.down?.thing == name
        case .hidden: return man?.hidden ?? false
        case .aloft(let n): return man?.aloft == n
        case .event(let kind): return events.contains(kind)
        }
    }

    /// Whether `holds` can read the atom.
    public static func readable(_ atom: String) -> Bool { parse(atom) != nil }

    /// The places the atoms name (`at:` and `by:`), each once, in the order they are first named.
    public static func places(in atoms: [String]) -> [String] {
        var places: [String] = []
        for text in atoms {
            guard let (atom, _) = parse(text), case .format(let format) = atom else { continue }
            switch format {
            case .at(let place), .by(let place):
                if !places.contains(place) { places.append(place) }
            default: continue
            }
        }
        return places
    }
}

/// A window as the app last drew it. It is `AppState`'s own, since CozyCore's `WindowState` is the saved session's
/// window (`SessionState.swift`).
extension AppState {
    public struct WindowState: Codable, Equatable, Sendable {
        public var number: Int
        /// The scene's base grid: points.
        public var width: Int, height: Int
        public var textRight: Double?
        /// "hidden", "still", "moving", "moving-light" or "alarm".
        public var motion: String
        public var scene: SceneState?
        /// The form the tab row's update mark takes, "full" or "compact"; nil while no mark shows, and from a build
        /// that does not say.
        public var mark: String?
        /// A glyph scene's state as of its last frame (`GlyphScene.state(view:)`): the atoms of its conditions that
        /// hold, the wind, and `shows:` and `playing:` for its layers. Nil for any other scene, before the first frame,
        /// and from a build that does not say.
        public var glyphs: [String]?
        /// What carries the view, "terminal", "window", "panel" or "background" (`SurfaceKind`), and the system's
        /// number of its window; both nil from a build that does not say, and the number for a view in no window.
        public var kind: String?
        public var window: Int?
        /// The system's number of the other app's window a panel follows; nil for any other view, while the panel
        /// follows none, and from a build that does not say.
        public var follows: Int?

        public init(
            number: Int, width: Int, height: Int, textRight: Double?, motion: String, scene: SceneState?,
            mark: String? = nil, glyphs: [String]? = nil, kind: String? = nil, window: Int? = nil, follows: Int? = nil
        ) {
            self.number = number
            self.width = width
            self.height = height
            self.textRight = textRight
            self.motion = motion
            self.scene = scene
            self.mark = mark
            self.glyphs = glyphs
            self.kind = kind
            self.window = window
            self.follows = follows
        }
    }
}

/// The app's answer to the remote's `state`.
public struct AppState: Codable, Equatable, Sendable {
    /// The scene's seconds.
    public var seconds: Double
    public var day: Date
    public var level: String, guards: String
    public var caption: String?
    public var doc: String
    public var reloads: Int
    public var windows: [WindowState]
    /// The sha-256 (lower-case hex) of the scene file's bytes as the app last showed them (at launch, a reload or a
    /// restart); nil from a build that does not say.
    public var digest: String?
    /// The saving mode, "full" or "saver": a still scene stops after 20 minutes without input in `full` and 5 in
    /// `saver`. Nil from a build that does not say.
    public var saving: String?
    /// A reload the app refused: the sha-256 of the bytes it refused, and why it kept the last scene.
    public struct Refusal: Codable, Equatable, Sendable {
        public var digest: String
        public var why: String
        public init(digest: String, why: String) {
            self.digest = digest
            self.why = why
        }
    }
    /// The last reload that was refused; nil when none was, or from a build that does not say.
    public var refused: Refusal?
    /// The catalogue id of the theme shown; nil for `COZYDEV_THEME`'s doc, for ink, and from a build that does not
    /// say.
    public var theme: String?
    /// True when the theme shown is the user's own; nil otherwise, and from a build that does not say.
    public var own: Bool?
    /// How many of the app's own terminals would end a running program if it quit now; nil from a build that does
    /// not say.
    public var quitAsks: Int?
    /// The look's stored colour and tune keys that are set, by key, as text; nil from a build that does not say.
    public var look: [String: String]?
    /// The update mark's word (`UpdateMark.word`: "available 1.0.1", "ready 1.0.1", "move"); nil while none shows,
    /// and from a build that does not say.
    public var update: String?

    public init(
        seconds: Double, day: Date, level: String, guards: String, caption: String?, doc: String, reloads: Int,
        windows: [WindowState], digest: String? = nil, saving: String? = nil, refused: Refusal? = nil,
        theme: String? = nil, own: Bool? = nil, quitAsks: Int? = nil,
        look: [String: String]? = nil, update: String? = nil
    ) {
        self.seconds = seconds
        self.day = day
        self.level = level
        self.guards = guards
        self.caption = caption
        self.doc = doc
        self.reloads = reloads
        self.windows = windows
        self.digest = digest
        self.saving = saving
        self.refused = refused
        self.theme = theme
        self.own = own
        self.quitAsks = quitAsks
        self.look = look
        self.update = update
    }

    /// How a number JSON cannot hold (a wind a feed or a doc made infinite) is written, and read back.
    private static let nonFinite = (positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")

    /// JSON on one line, keys sorted, dates ISO 8601 with their milliseconds, and a number that is not finite as
    /// the string "inf", "-inf" or "nan".
    public func line() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: Self.nonFinite.positiveInfinity, negativeInfinity: Self.nonFinite.negativeInfinity,
            nan: Self.nonFinite.nan)
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.formatter(fractional: true).string(from: date))
        }
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    /// A line `line()` wrote; a date with or without its fraction of a second.
    public static func read(_ line: String) throws -> AppState {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: nonFinite.positiveInfinity, negativeInfinity: nonFinite.negativeInfinity, nan: nonFinite.nan)
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = formatter(fractional: true).date(from: text) ?? formatter(fractional: false).date(from: text)
            else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "not an ISO 8601 date: \(text)")
            }
            return date
        }
        return try decoder.decode(AppState.self, from: Data(line.utf8))
    }

    static func formatter(fractional: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return formatter
    }
}

/// Text from a theme's files or the app, made safe to print on one line.
public enum Printable {
    /// The longest name printed raw.
    static let longestName = 64
    /// The most characters of free text printed.
    static let longestText = 200

    /// The name as it is when it is letters, digits, - and _ and at most 64 long; otherwise in quotes, with every
    /// other character written as \u{…}.
    public static func name(_ text: String) -> String {
        let plain: (Unicode.Scalar) -> Bool = { $0.isASCII && (isLetterOrDigit($0) || $0 == "-" || $0 == "_") }
        if !text.isEmpty, text.count <= longestName, text.unicodeScalars.allSatisfy(plain) { return text }
        return "\"" + text.unicodeScalars.map { plain($0) ? String($0) : escaped($0) }.joined() + "\""
    }

    /// An expectation's atom as it is written: `rests:man:deck`, `meets:mug:@tabletop`, `by:tea`. Letters, digits and
    /// `- _ : @ , .` are printed as they are, so that the colons stay; any other atom is a `name`.
    public static func atom(_ text: String) -> String {
        let plain: (Unicode.Scalar) -> Bool = { $0.isASCII && (isLetterOrDigit($0) || "-_:@,.".unicodeScalars.contains($0)) }
        if !text.isEmpty, text.count <= longestText, text.unicodeScalars.allSatisfy(plain) { return text }
        return name(text)
    }

    /// Free text in quotes, at most 200 characters of it, quotes and control characters written as \u{…}. A
    /// backslash, and the format and separator characters that move or hide text (a right-to-left override), are
    /// written so too, so what is printed reads back one way only.
    public static func quoted(_ text: String) -> String {
        let shown = String(text.prefix(longestText))
        return "\"" + shown.unicodeScalars.map { needsEscape($0) ? escaped($0) : String($0) }.joined() + "\""
    }

    private static func isLetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar)
    }

    private static func needsEscape(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "\"" || scalar == "\\" { return true }
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator: return true
        default: return false
        }
    }

    private static func escaped(_ scalar: Unicode.Scalar) -> String {
        "\\u{" + String(scalar.value, radix: 16) + "}"
    }
}
