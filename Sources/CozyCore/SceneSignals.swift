import Foundation

public enum ToolKind: String, CaseIterable, Sendable { case none, command, edit, read, web, other }

public struct SceneSignalsError: Error, Equatable {
    public var word: String
    public init(word: String) { self.word = word }
}

/// A background tab that waits, which the man glances up at: under its middle, `x` points from the scene view's left
/// edge, its bottom edge `top` points down from the scene's top edge.
public struct Beckon: Equatable, Sendable {
    /// A tab's bottom edge when the tab row is as macOS 27 draws it in a window: the 26-pt tab centred 20 pt from the
    /// top, beside the window's buttons. The `top` a beckon has when nothing says otherwise (`COZYDEV_SCENE_SIGNALS`);
    /// the window gives each tab's own.
    public static let tabBottom = 33.0

    public var x: Double
    public var light: AlarmLight
    public var since: Date
    /// The alarm's first 5 minutes.
    public var moving: Bool
    /// The points from the scene's top edge down to the tab's own bottom edge.
    public var top: Double
    /// The event of light that plays for this tab now, if any: a swarm from the man's cap, or only the answer.
    public var cue: LightCue?

    public init(
        x: Double, light: AlarmLight, since: Date, moving: Bool, top: Double = Beckon.tabBottom, cue: LightCue? = nil
    ) {
        self.x = x
        self.light = light
        self.since = since
        self.moving = moving
        self.top = top
        self.cue = cue
    }
}

/// What this window's tabs say to the scene: what the agent in the selected tab is doing, and which other
/// tab beckons. Empty, or what COZYDEV_SCENE_SIGNALS says, until the app fills it.
public struct SceneSignals: Equatable, Sendable {
    public enum Waiting: String, Sendable { case none, asking, done }

    public var waiting: Waiting = .none
    /// Urgent 120 s after, while asking.
    public var waitingSince: Date?
    public var tool: ToolKind = .none
    /// The selected tab's subagents, 0...7: each is a small klump away from his cap.
    public var agents = 0
    /// The selected tab, which `agents` is counted in: a change of tab changes the count with no trip. Nil when
    /// nobody says (`COZYDEV_SCENE_SIGNALS`, a shot), which is one tab throughout.
    public var selected: UUID?
    /// The moment the subagents are done, for a run that walks the scene past it (`cozydev-theme shot` and `cost`):
    /// the run tells the scene `agents` until then and none after, and never this. Nothing in the app sets it and
    /// the director does not read it.
    public var agentsHomeAt: Date?
    /// 0...10.
    public var contextTenths: Int?
    /// A new tenth: the catch is shown 2.5 s.
    public var lastTenthAt: Date?
    /// Grill, then embers 3 s.
    public var compactingSince: Date?
    public var compactedAt: Date?
    /// Confetti 20 s.
    public var milestoneAt: Date?
    /// A background tab that waits; the man glances up at it.
    public var beckon: Beckon?
    /// The commits in the day's garden that show, 0...24 (`GardenState.full`). The app's, the same in every window.
    public var commits = 0
    /// When the newest commit came, for its sprout; nil for a garden that only stands there.
    public var commitAt: Date?
    /// Since when the selected tab's agent has worked without a break (`TabAgent.workingSince`); nil when it is
    /// not at work. His tea breaks are counted from it.
    public var workingSince: Date?
    /// The last key or click in cozydev, in any window, to within `typedStep`: a time only, never what was typed.
    /// He yawns after midnight while it is fresh.
    public var typedAt: Date?
    /// When he was last asked to welcome you: the day's first window opened, or you came back to the Mac after
    /// `MotionPolicy.awayInFull` away.
    public var welcomeAt: Date?
    /// A yawn asked for at this moment, by the remote or a shot, whatever the hour.
    public var yawnAt: Date?
    /// How many of `commits` stood in the garden before the run, 0...`commits`, for a shot of the conjuring: the
    /// rest wait for him. A window's first count takes it and nothing after does; the app never sets it.
    public var gardenUp: Int?
    /// When the remote last asked for a conjuring: his ten minutes between two are forgotten at that moment.
    public var conjureAskedAt: Date?
    /// Since when the window has waited for you, whether or not its alarm still lives (`AlarmChoice.waited`).
    public var waitedSince: Date?
    /// The latest tool, subagent or prompt event among the window's tabs (`TabAgent.eventAt`): the time alone.
    public var activityAt: Date?
    /// Whether any of the window's tabs is at work.
    public var tabsWorking = false
    /// The work day's seconds, summed up to `workedSince` (`WorkDay`): the app's, the same in every window.
    public var worked = 0.0
    /// Since when the work day counts on, while a tab of the app works; nil while none does.
    public var workedSince: Date?
    /// The work day's name, as `GardenDay` gives it; nil before any work.
    public var workDay: String?
    /// The work day's weekday, 1 Monday … 7 Sunday; 0 for none.
    public var weekday = 0
    /// When the work day last turned: the first start of work after 06:00.
    public var newDayAt: Date?
    /// Numbers pinned by name (`GlyphNumber`), for the studio and the remote: a pinned number wins over the one the
    /// signals and the world give.
    public var numbers: [String: Double] = [:]
    /// Events fired by name, at the moment the studio or the remote fired them.
    public var fired: [String: Date] = [:]

    public init() {}

    /// Whether these signals are `other` but for the stamps a glyph theme's numbers alone are worked out from, which
    /// move on every hook event: the wait's, the activity's, whether a tab works, and the work day's sum and since when
    /// it counts, both folded again at every event while work runs. A window whose scene reads no number need not ask
    /// it again for such a change.
    public func differsOnlyInNumbers(from other: SceneSignals) -> Bool {
        var same = self
        same.waitedSince = other.waitedSince
        same.activityAt = other.activityAt
        same.tabsWorking = other.tabsWorking
        same.worked = other.worked
        same.workedSince = other.workedSince
        return same == other
    }

    /// How much newer a key or a click must be than the `typedAt` the windows have before they are told again: the
    /// scene needs to know only that you typed in the last minutes, and is not signalled for every key.
    public static let typedStep: TimeInterval = 60

    /// Whether a key or a click at `now` is told to the windows, whose `typedAt` is `told`.
    public static func tellsTyped(at now: Date, after told: Date?) -> Bool {
        guard let told else { return true }
        // A clock set back tells too, so the scene never waits for the old time to come round again.
        return now < told || now.timeIntervalSince(told) >= typedStep
    }

    /// The moment of a new tenth as the window passes it on: none for a tenth that came before the tab was
    /// selected, so a change of tab changes the stack with no catch.
    public static func tenthSeen(_ at: Date?, selectedSince: Date?) -> Date? {
        guard let at else { return nil }
        if let selectedSince, at < selectedSince { return nil }
        return at
    }

    /// The numbers the studio's words pin by name (`waited=12`); any other number is refused as an unknown word is.
    public static let pinned: Set<String> = Set(
        [GlyphNumber.waited, .worked, .activity, .moonlight, .moonPhase, .moonBearing, .moonElevation, .weekday]
            .map(\.rawValue))

    /// How long a question waits before it is urgent.
    public static let urgentAfter: TimeInterval = 120
    /// The longest work `work=` and the remote's `work` take, in minutes: a day.
    public static let longestWork = 1440.0

    /// The minutes of work in `text`, a number from 0 to `longestWork`; nil for anything else.
    public static func workMinutes(_ text: String) -> Double? {
        guard let minutes = Double(text), minutes.isFinite, (0...longestWork).contains(minutes) else { return nil }
        return minutes
    }

    public func isUrgent(at date: Date) -> Bool {
        guard waiting == .asking, let since = waitingSince else { return false }
        return date.timeIntervalSince(since) >= Self.urgentAfter
    }

    /// "asking", "urgent", "done", "fish=6", "catch", "grill", "embers", "milestone", "tool=edit", "agents=3", "beckon=300",
    /// "swarm", "commits=5", "sprout", "up=0", "work=4", "typed", "welcome", "yawn", "compacted=25", "home=6", comma-separated; times are relative to
    /// `now`. Unknown words are
    /// errors. A beckon is a tab whose bottom edge is where a window's are, `Beckon.tabBottom`. "swarm", wherever
    /// it stands, gives the beckon a swarm that starts at `now`, for the tab with the all-zero id; without a beckon
    /// it is an error. "commits" is the garden's count, 0...24, and "sprout" says its newest commit came at `now`.
    /// "up" is how many of the commits stood before the run, 0...24 and at most the commits (more is an error):
    /// with "commits=12,up=0,sprout" twelve wait for him from `now`, and he walks down and conjures them.
    /// "work" is the minutes the agent has worked without a break at `now`, 0...1440, a decimal if wanted: at 3 a
    /// tea break is due at once, and for two minutes more. "typed" is a key in cozydev at `now`, "welcome" asks
    /// him to welcome you at `now`, and "yawn" asks for a yawn at `now`, whatever the hour. "compacted=25" is a
    /// compaction's end 25 s after `now`, over 0 and at most 3600 (an end at `now` is "embers"), for a run that walks the scene past it (`cozydev-theme shot`
    /// and `cost`, which show each signal from its own moment): with "grill" he grills until then, the embers
    /// glow for 3 s, and he packs. Signals that are not walked (`COZYDEV_SCENE_SIGNALS`) read a compaction with
    /// an end as over. "home=6" is the subagents done 6 s after `now`, over 0 and at most 3600, for such a run
    /// too: with "agents=7" the small klumps leave from `now` and come home from then. Signals that are not
    /// walked keep the count as it is. "waited=12" pins a number a glyph theme asks (`pinned`, any finite value; the
    /// theme holds it to its span), and "on=meteor" fires the event of that name at `now`.
    public static func parse(_ text: String, now: Date) throws -> SceneSignals {
        var signals = SceneSignals()
        var swarm = false
        var up: String?
        for part in text.split(separator: ",") {
            let word = part.trimmingCharacters(in: .whitespaces)
            if word.isEmpty { continue }
            switch word {
            case "asking", "done":
                signals.waiting = word == "asking" ? .asking : .done
                signals.waitingSince = now
            case "urgent":
                signals.waiting = .asking
                signals.waitingSince = now.addingTimeInterval(-urgentAfter)
            case "catch": signals.lastTenthAt = now
            case "embers": signals.compactedAt = now
            case "milestone": signals.milestoneAt = now
            case "grill": signals.compactingSince = now
            case "swarm": swarm = true
            case "sprout": signals.commitAt = now
            case "typed": signals.typedAt = now
            case "welcome": signals.welcomeAt = now
            case "yawn": signals.yawnAt = now
            default:
                let pair = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2 else { throw SceneSignalsError(word: word) }
                let value = pair[1].trimmingCharacters(in: .whitespaces)
                switch pair[0].trimmingCharacters(in: .whitespaces) {
                case "fish":
                    guard let n = Int(value), (0...10).contains(n) else { throw SceneSignalsError(word: word) }
                    signals.contextTenths = n
                case "agents":
                    guard let n = Int(value), (0...7).contains(n) else { throw SceneSignalsError(word: word) }
                    signals.agents = n
                case "home":
                    guard let seconds = Double(value), seconds.isFinite, seconds > 0, seconds <= 3600 else {
                        throw SceneSignalsError(word: word)
                    }
                    signals.agentsHomeAt = now.addingTimeInterval(seconds)
                case "commits":
                    guard let n = Int(value), (0...GardenState.full).contains(n) else {
                        throw SceneSignalsError(word: word)
                    }
                    signals.commits = n
                case "up":
                    guard let n = Int(value), (0...GardenState.full).contains(n) else {
                        throw SceneSignalsError(word: word)
                    }
                    signals.gardenUp = n
                    up = word
                case "work":
                    guard let minutes = workMinutes(value) else { throw SceneSignalsError(word: word) }
                    signals.workingSince = now.addingTimeInterval(-minutes * 60)
                case "compacted":
                    guard let seconds = Double(value), seconds.isFinite, seconds > 0, seconds <= 3600 else {
                        throw SceneSignalsError(word: word)
                    }
                    signals.compactedAt = now.addingTimeInterval(seconds)
                case "tool":
                    guard let tool = ToolKind(rawValue: value) else { throw SceneSignalsError(word: word) }
                    signals.tool = tool
                case "beckon":
                    guard let x = Double(value), x.isFinite else { throw SceneSignalsError(word: word) }
                    signals.beckon = Beckon(x: x, light: .asking, since: now, moving: true, top: Beckon.tabBottom)
                case "on":
                    guard !value.isEmpty else { throw SceneSignalsError(word: word) }
                    signals.fired[value] = now
                case let name where pinned.contains(name):
                    guard let number = Double(value), number.isFinite else { throw SceneSignalsError(word: word) }
                    signals.numbers[name] = number
                default: throw SceneSignalsError(word: word)
                }
            }
        }
        // More standing than there are commits is no garden, wherever the two words stand.
        if let up, let stood = signals.gardenUp, stood > signals.commits { throw SceneSignalsError(word: up) }
        if swarm {
            guard var beckon = signals.beckon else { throw SceneSignalsError(word: "swarm") }
            beckon.cue = LightCue(
                tab: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), kind: .swarm, start: now,
                light: beckon.light, still: false)
            signals.beckon = beckon
        }
        return signals
    }
}
