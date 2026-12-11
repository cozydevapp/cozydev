import Foundation

/// A recipe for one moment of a theme, as its `moments.json` holds it: the scene's day, its world, where he starts,
/// the remote's own words at their seconds or when the state allows, what to watch and what should hold.
public struct Moment: Codable, Equatable {
    public var name: String
    public var about: String?
    /// "2026-10-26T13:00", in Europe/Stockholm: the scene's day at second 0.
    public var at: String?
    /// The words after the remote's `weather`: "95 14 95".
    public var weather: String?
    /// "59.33,18.07"
    public var place: String?
    public var speed: Double?
    /// "full", "light" or "still".
    public var motion: String?
    /// "960x600" or "full".
    public var sizes: [String]?
    /// The text's right edge in points, or `"none"` for a window with no text strip; without it, 720 at 960 × 600 and
    /// 1010 at full (`StudioRun.textRight`).
    public var textRight: TextRight?
    public var start: Start?
    public var steps: [Step]?
    public var watch: Watch?
    /// Several watches, in rising order, for an activity shown whole: the crest, the slope and the bottom. Not with
    /// `watch`.
    public var watches: [Watch]?
    public var expect: [Expectation]?
    public var reads: [String]?
    public var sets: [String]?
    /// Names of the theme's moments that show the same activity in another light or weather.
    public var siblings: [String]?
    /// Hooks, context and reports it is played as: an agent's, on the wall clock, in the app only.
    public var agent: [AgentStep]?
    /// "08-22": the Stockholm hours an agent moment may be staged in, from inclusive, to exclusive.
    public var hours: String?
    /// Why the moment waits, and which task rewrites it (1 to 200 printable characters): the whole `check` and the
    /// lint list it apart and do not run it; asked for by name it is run and drawn, and says that it waits. No shipped
    /// theme has one.
    public var pending: String?

    public init(
        name: String, about: String? = nil, at: String? = nil, weather: String? = nil, place: String? = nil,
        speed: Double? = nil, motion: String? = nil, sizes: [String]? = nil, textRight: TextRight? = nil,
        start: Start? = nil, steps: [Step]? = nil, watch: Watch? = nil, watches: [Watch]? = nil,
        expect: [Expectation]? = nil, reads: [String]? = nil, sets: [String]? = nil, siblings: [String]? = nil,
        agent: [AgentStep]? = nil, hours: String? = nil, pending: String? = nil
    ) {
        self.name = name
        self.about = about
        self.at = at
        self.weather = weather
        self.place = place
        self.speed = speed
        self.motion = motion
        self.sizes = sizes
        self.textRight = textRight
        self.start = start
        self.steps = steps
        self.watch = watch
        self.watches = watches
        self.expect = expect
        self.reads = reads
        self.sets = sets
        self.siblings = siblings
        self.agent = agent
        self.hours = hours
        self.pending = pending
    }

    /// The text's right edge a moment gives: a number of points (`720`), or `"none"`, no strip, so that nothing fades
    /// under the text, as a `shot` without `--text-right`.
    public enum TextRight: Codable, Equatable {
        case at(Double)
        case none

        public init(from decoder: Decoder) throws {
            let single = try decoder.singleValueContainer()
            if let points = try? single.decode(Double.self) {
                self = .at(points)
            } else if (try? single.decode(String.self)) == "none" {
                self = .none
            } else {
                throw DecodingError.dataCorruptedError(
                    in: single, debugDescription: "textRight is the text's right edge in points, or \"none\"")
            }
        }

        public func encode(to encoder: Encoder) throws {
            var single = encoder.singleValueContainer()
            switch self {
            case .at(let points): try single.encode(points)
            case .none: try single.encode("none")
            }
        }

        /// The edge in points, nil for none.
        public var points: Double? {
            if case .at(let points) = self { return points }
            return nil
        }
    }

    /// Whether it is played as an agent: staged in the app only, which the tool lints and leaves to it.
    public var isAgents: Bool { !(agent ?? []).isEmpty }

    /// The first step whose `when` waits on what is seen, and that sight atom as it is written: only the tool's run
    /// draws and reads its frames, so the app cannot play such a step. Nil when no step waits on one.
    public var firstSightInAWhen: (step: Int, atom: String)? {
        for (i, step) in (steps ?? []).enumerated() {
            if let atom = (step.when ?? []).first(where: { SightAtom.parse($0) != nil }) { return (i, atom) }
        }
        return nil
    }

    /// Whether a step's `when` waits on what is seen, so the moment can be played only in the tool's run.
    public var needsTheToolsSight: Bool { firstSightInAWhen != nil }

    /// The one `watch`, or `watches`; none when the moment has neither.
    public var allWatches: [Watch] { watches ?? watch.map { [$0] } ?? [] }

    /// What every reader that wants one watch takes: the last, where the activity ends.
    public var lastWatch: Watch? { allWatches.last }

    /// One thing an agent does, at a second after the play begins on the wall clock: a hook, a status line's context
    /// or an OSC 7501 report. Exactly one of `hook`, `context` and `report` is given.
    public struct AgentStep: Codable, Equatable {
        /// Seconds after the play begins, 0 to `Moments.longestAgentRun`.
        public var at: Double
        /// SessionStart, SessionEnd, UserPromptSubmit, PreToolUse, PostToolUse, PostToolUseFailure, SubagentStart,
        /// SubagentStop, PreCompact, PostCompact, Stop or StopFailure.
        public var hook: String?
        /// With a tool hook: the tool's name, plain as `Printable.name` allows, like "Bash".
        public var tool: String?
        /// A status line with the context at this percent, 1 to 100.
        public var context: Int?
        /// An OSC 7501 report's text.
        public var report: String?

        public init(at: Double, hook: String? = nil, tool: String? = nil, context: Int? = nil, report: String? = nil) {
            self.at = at
            self.hook = hook
            self.tool = tool
            self.context = context
            self.report = report
        }
    }

    /// Where he stands as the run begins, in a pose, and which way he faces; and the context's tenths laid out
    /// from the first frame.
    public struct Start: Codable, Equatable {
        public var place: String
        public var pose: String
        public var facingRight: Bool?
        /// 0 to 10: the context's tenths as `shot --signals fish=<n>` gives them, standing laid out from frame 0 with
        /// no run of the tenth's script. The tool's only, as the rest of `start` is.
        public var tenths: Int?
        /// At most `Moments.mostYields` atoms of the format's conditions: while one of them holds, the theme's own
        /// routine has him instead, so a step's weather takes him from the start as it would unstaged.
        public var yields: [String]?
        /// One of the theme's carried things he holds from the second tick: `pose` is then the pose it is held in, and
        /// a script of one step at the place has him carry it (`StudioRun.stage`).
        public var carry: String?

        public init(
            place: String, pose: String, facingRight: Bool? = nil, tenths: Int? = nil, yields: [String]? = nil,
            carry: String? = nil
        ) {
            self.place = place
            self.pose = pose
            self.facingRight = facingRight
            self.tenths = tenths
            self.yields = yields
            self.carry = carry
        }
    }

    /// One of the remote's words, given at a second or when the state allows.
    public struct Step: Codable, Equatable {
        /// At this second, or
        public var at: Double?
        /// when these atoms hold,
        public var when: [String]?
        /// waiting at most this long after the step before it (`Moments.defaultWait` unless given).
        public var within: Double?
        /// Only with `when`: the word is sent this many seconds (over 0, at most `Moments.longestStepWait`) after
        /// the tick its atoms first held on, whether they still hold then or not.
        public var wait: Double?
        /// One of the remote's words.
        public var `do`: String

        public init(at: Double? = nil, when: [String]? = nil, within: Double? = nil, wait: Double? = nil, do word: String) {
            self.at = at
            self.when = when
            self.within = within
            self.wait = wait
            self.do = word
        }
    }

    /// The seconds to look at, and where.
    public struct Watch: Codable, Equatable {
        public var from: Double
        public var to: Double
        public var regions: [Region]?

        public init(from: Double, to: Double, regions: [Region]? = nil) {
            self.from = from
            self.to = to
            self.regions = regions
        }
    }

    /// A part of the frame to look at: the man, an item, a place with a margin around it, a rectangle from the right
    /// edge and the horizon, or a box of the window's pixels.
    public enum Region: Codable, Equatable {
        /// "man"
        case man
        /// {"item": "isletPlank"}
        case item(String)
        /// {"place": "tea", "margin": 40}
        case place(String, margin: Int)
        /// {"fromRight": 300, "up": 120, "width": 200, "height": 100}: its left edge from the right edge, its top
        /// over the horizon.
        case rect(fromRight: Int, up: Int, width: Int, height: Int)
        /// {"x": 710, "y": 0, "width": 250, "height": 600}: in the window's pixels from its top left, as `look --zoom`
        /// counts them; it lies wholly inside the frame.
        case box(x: Int, y: Int, width: Int, height: Int)

        private enum Keys: String, CodingKey { case item, place, margin, fromRight, up, width, height, x, y }

        public init(from decoder: Decoder) throws {
            if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
                guard text == "man" else {
                    throw DecodingError.dataCorruptedError(
                        in: single,
                        debugDescription: "a region is \"man\", {\"item\": …}, {\"place\": …}, a rectangle or a box")
                }
                self = .man
                return
            }
            let keyed = try decoder.container(keyedBy: Keys.self)
            if let item = try keyed.decodeIfPresent(String.self, forKey: .item) {
                self = .item(item)
            } else if let place = try keyed.decodeIfPresent(String.self, forKey: .place) {
                self = .place(place, margin: try keyed.decodeIfPresent(Int.self, forKey: .margin) ?? 0)
            } else if keyed.contains(.x) {
                self = .box(
                    x: try keyed.decode(Int.self, forKey: .x), y: try keyed.decode(Int.self, forKey: .y),
                    width: try keyed.decode(Int.self, forKey: .width), height: try keyed.decode(Int.self, forKey: .height))
            } else {
                self = .rect(
                    fromRight: try keyed.decode(Int.self, forKey: .fromRight), up: try keyed.decode(Int.self, forKey: .up),
                    width: try keyed.decode(Int.self, forKey: .width), height: try keyed.decode(Int.self, forKey: .height))
            }
        }

        public func encode(to encoder: Encoder) throws {
            switch self {
            case .man:
                var single = encoder.singleValueContainer()
                try single.encode("man")
            case .item(let item):
                var keyed = encoder.container(keyedBy: Keys.self)
                try keyed.encode(item, forKey: .item)
            case .place(let place, let margin):
                var keyed = encoder.container(keyedBy: Keys.self)
                try keyed.encode(place, forKey: .place)
                try keyed.encode(margin, forKey: .margin)
            case .rect(let fromRight, let up, let width, let height):
                var keyed = encoder.container(keyedBy: Keys.self)
                try keyed.encode(fromRight, forKey: .fromRight)
                try keyed.encode(up, forKey: .up)
                try keyed.encode(width, forKey: .width)
                try keyed.encode(height, forKey: .height)
            case .box(let x, let y, let width, let height):
                var keyed = encoder.container(keyedBy: Keys.self)
                try keyed.encode(x, forKey: .x)
                try keyed.encode(y, forKey: .y)
                try keyed.encode(width, forKey: .width)
                try keyed.encode(height, forKey: .height)
            }
        }
    }

    /// Atoms that should hold: at one second, at some moment by a second, within a while of a step, or never.
    public struct Expectation: Codable, Equatable {
        /// Holds on the first sample at or after this second (in a run, the tick `look --time` lands on), or
        public var at: Double?
        /// at some moment at or before this second, or
        public var by: Double?
        /// within `within` seconds of this step (its index), or
        public var after: Int?
        public var within: Double?
        /// at no moment of the run,
        public var never: Bool?
        /// or, with `never`, at no moment from this second on.
        public var from: Double?
        /// The atoms: of a scene's state (`SceneState`) and the sight atoms, or, in a glyph theme's moment, of its
        /// conditions (`GlyphAtom`), `shows:<layer or field>` and `playing:<clip>`, each with `!` for not
        /// (`GlyphMoments`).
        public var holds: [String]

        public init(
            at: Double? = nil, by: Double? = nil, after: Int? = nil, within: Double? = nil, never: Bool? = nil,
            from: Double? = nil, holds: [String]
        ) {
            self.at = at
            self.by = by
            self.after = after
            self.within = within
            self.never = never
            self.from = from
            self.holds = holds
        }
    }
}
