import Foundation

/// The moment a remote command is given or the scene is drawn at, as three readings: the wall clock, the world's
/// own day at it (the wall clock, or `COZYDEV_SCENE_DATE`'s pinned moment), and the engine's seconds.
public struct RemoteMoment: Sendable {
    public var real: Date
    public var live: Date
    public var engine: TimeInterval

    public init(real: Date, live: Date, engine: TimeInterval) {
        self.real = real
        self.live = live
        self.engine = engine
    }
}

/// What the remote holds the scene at, over what the world feed and the signals give, until `reset`.
///
/// The times it keeps (since when the agent asks, when the fish were caught, when the garden grew, since when the
/// agent has worked, the last key, a welcome, a yawn and a conjuring asked for, a compaction's start and end, since
/// when the limit has held and when it lets go, when a forced event began) are on the
/// scene's day, so the man answers them as he answers the hooks' own. When `at` or `now` moves the day, they move
/// with it, so a question asked a minute ago is still a minute old at the new moment.
public struct SceneOverrides: Equatable, Sendable {
    public struct Waiting: Equatable, Sendable {
        public var waiting: SceneSignals.Waiting
        public var since: Date
        /// Set by `signal urgent`: the overrides have no clock, so a wait is urgent only by its word.
        public var urgent = false
        /// Set by `signal failed`: the wait is done, and a failed turn.
        public var failed = false

        /// How much the wait weighs in who goes first, as `AlarmChoice` ranks them.
        var weight: Int { waiting == .none ? 0 : urgent ? 3 : waiting == .asking ? 2 : 1 }
    }

    /// A swarm the remote holds: where it flies, its light, the wall-clock moment it was given (the cue's start,
    /// which a move of the scene's day leaves alone) and the same moment on the scene's day, by which it is ordered
    /// against a wait.
    public struct Swarm: Equatable, Sendable {
        public var x: Double
        public var light: AlarmLight
        public var start: Date
        public var since: Date

        var weight: Int { light == .urgent ? 3 : light == .asking ? 2 : 1 }
    }

    public struct Fish: Equatable, Sendable {
        public var count: Int
        public var caughtAt: Date
    }

    /// The garden's count, and the moment it rose to it: nil when it fell there, or is 0.
    public struct Garden: Equatable, Sendable {
        public var commits: Int
        public var roseAt: Date?
    }

    /// Since when a session has rested against the usage limit, nil for `limit off`, and when it lets go, nil when
    /// nobody knows.
    public struct Limit: Equatable, Sendable {
        public var since: Date?
        public var resetAt: Date?
    }

    /// Since when the agent has worked without a break; nil for `work off`, an agent not at work.
    public struct Work: Equatable, Sendable {
        public var since: Date?
    }

    /// A compaction: since when, nil for one nobody saw begin, and when it ended, nil while it lasts.
    public struct Compaction: Equatable, Sendable {
        public var since: Date?
        public var endedAt: Date?
    }

    /// The weather's code, and the wind, the cloudiness and Kp where given; what is not given is the feed's.
    public struct WeatherOverride: Equatable, Sendable {
        public var code: Int
        public var wind: Double?
        public var cloudiness: Double?
        public var kp: Double?
    }

    public enum EventOverride: Equatable, Sendable {
        /// No event at all: none of the schedules', no shooting star, rainbow or comet.
        case nothing
        /// The kind, forced from `since` and again each time it ends; or, `once`, forced from `since` for its length
        /// and then no event at all, as `nothing`. Its slot is `slot` when the word gave one, else its forcing's number.
        case forced(kind: String, since: Date, once: Bool, slot: Int? = nil)
    }

    public var clock = SceneClock()
    /// The signal, or nil for the feed's; `signal off` is a signal of none.
    public var waiting: Waiting?
    /// The swarm, if one is held: it goes before a lighter or younger wait, and gives way to a heavier or older one.
    public var swarm: Swarm?
    public var fish: Fish?
    public var garden: Garden?
    public var work: Work?
    /// The last key in cozydev, when he was last asked to welcome you, and when a yawn was asked for: moments,
    /// each in place of the feed's own.
    public var typed: Date?
    public var welcome: Date?
    public var yawn: Date?
    /// When a conjuring was last asked for: the man's ten minutes between two are forgotten at it. He is told by
    /// the moment changing, so it stays where it was asked when the day jumps.
    public var conjure: Date?
    /// The selected tab's subagents, in place of the feed's count.
    public var agents: Int?
    public var compaction: Compaction?
    public var tool: ToolKind?
    public var weather: WeatherOverride?
    public var event: EventOverride?
    /// How many times an event has been forced. A forced event's slot is its forcing's number, from 0: each forcing
    /// is a new event, and scripts that share its schedule take turns over them. Not an override: `reset` keeps the
    /// count.
    public var forcings = 0
    /// The motion every window applies in place of the policy's, unless the window is hidden.
    public var motion: SceneMotion?
    /// The guard's level, held; nil leaves the guard its judgement.
    public var guardLevel: GPUGuard.Level?
    /// The most frames a second the scene asks for; nil leaves its layers' cadences.
    public var rate: Int?
    /// The place the sky is seen from, in place of the feed's.
    public var place: Place?
    /// A line of text over the scene.
    public var caption: String?
    /// The developer view. Not an override of the world: `reset` leaves it as it is.
    public var hud = false
    /// Numbers a glyph theme asks, pinned by name (`number waited 12`), over the signals' own.
    public var numbers: [String: Double] = [:]
    /// Events fired by name (`fire meteor`), each at the moment on the scene's day it was fired.
    public var fired: [String: Date] = [:]
    /// The usage limit, in place of the feed's.
    public var limit: Limit?
    /// Counts a glyph theme reads, pinned by name (`count steps 5`), over the signals' own.
    public var counts: [String: Int] = [:]

    public init() {}

    /// The weather's temperature, wind and cloudiness when the feed has none, as the world reads no weather.
    static let fallback = (temperature: 10.0, wind: 3.0, cloudiness: 30.0)

    // MARK: Commands

    /// Applies the command at the moment and says what it did, in a short phrase. `status` changes nothing and
    /// returns an empty phrase: the app writes the status line, which knows the guard and the scene.
    @discardableResult
    public mutating func apply(_ command: RemoteCommand, at moment: RemoteMoment, calendar: Calendar = .current) -> String {
        let day = clock.date(real: moment.real, live: moment.live)
        switch command {
        case .at(let time):
            let target: Date
            switch time {
            case .date(let date): target = date
            case .timeOfDay(let seconds): target = calendar.startOfDay(for: day).addingTimeInterval(seconds)
            }
            clock.set(date: target, real: moment.real)
            shift(by: target.timeIntervalSince(day))
            return "at \(Self.format(target, calendar: calendar))"
        case .now:
            clock.now(real: moment.real, live: moment.live)
            shift(by: clock.date(real: moment.real, live: moment.live).timeIntervalSince(day))
            return "now"
        case .speed(let x):
            clock.set(speed: x, real: moment.real, live: moment.live)
            return "speed \(Self.number(x))"
        case .pause:
            clock.pause(real: moment.real, live: moment.live, engine: moment.engine)
            return "paused"
        case .play:
            clock.play(real: moment.real, engine: moment.engine)
            return "playing"
        case .step:
            clock.step(real: moment.real, live: moment.live, engine: moment.engine)
            return "stepped to \(Self.format(clock.date(real: moment.real, live: moment.live), calendar: calendar))"
        case .signal(let waiting, let urgent, let ago, let failed):
            let since = urgent ? day.addingTimeInterval(-SceneSignals.urgentAfter) : day.addingTimeInterval(-ago)
            // A wait staged as old as the alarm is urgent by its age, as the app ranks it.
            let urgentNow = urgent || (waiting == .asking && ago >= SceneSignals.urgentAfter)
            self.waiting = Waiting(waiting: waiting, since: since, urgent: urgentNow, failed: failed && waiting == .done)
            return "signal \(urgent ? "urgent" : failed ? "failed" : waiting == .none ? "off" : waiting.rawValue)"
        case .swarm(let x, let light):
            swarm = Swarm(x: x, light: light, start: moment.real, since: day)
            return "swarm \(Self.number(x)) \(Self.name(light))"
        case .swarmOff:
            swarm = nil
            return "swarm off"
        case .fish(let n):
            fish = Fish(count: n, caughtAt: day)
            return "fish \(n)"
        case .commits(let n):
            // The first count rises from an empty garden. The same count again is no new commit.
            let before = garden?.commits ?? 0
            garden = Garden(commits: n, roseAt: n > before ? day : n == before ? garden?.roseAt : nil)
            return "commits \(n)"
        case .work(let minutes):
            work = Work(since: minutes.map { day.addingTimeInterval(-$0 * 60) })
            return "work \(minutes.map(Self.number) ?? "off")"
        case .typed:
            typed = day
            return "typed"
        case .welcome:
            welcome = day
            return "welcome"
        case .yawn:
            yawn = day
            return "yawn"
        case .conjure:
            conjure = day
            return "conjure"
        case .agents(let n):
            agents = n
            return "agents \(n)"
        case .compact(let on):
            compaction = on ? Compaction(since: day, endedAt: nil) : Compaction(since: compaction?.since, endedAt: day)
            return "compact \(on ? "on" : "off")"
        case .tool(let kind):
            tool = kind
            return "tool \(kind.rawValue)"
        case .weather(let code, let wind, let cloudiness, let kp):
            weather = WeatherOverride(code: code, wind: wind, cloudiness: cloudiness, kp: kp)
            return weatherReply()
        case .event(let kind, let slot):
            event = kind.map { .forced(kind: $0, since: day, once: false, slot: slot) } ?? EventOverride.nothing
            if kind != nil { forcings += 1 }
            return "event \(kind ?? "off")" + (slot.map { " \($0)" } ?? "")
        case .eventOnce(let kind):
            event = .forced(kind: kind, since: day, once: true)
            forcings += 1
            return "event \(kind) once"
        case .motion(let motion):
            self.motion = motion
            return "motion \(Self.name(motion))"
        case .guardLevel(let level):
            guardLevel = level
            return "guard \(level.map(Self.name) ?? "auto")"
        case .rate(let rate):
            self.rate = rate
            return "rate \(rate.map(String.init) ?? "auto")"
        case .hud(let on):
            hud = on
            return "hud \(on ? "on" : "off")"
        case .reset:
            let hud = self.hud, forcings = self.forcings
            self = SceneOverrides()
            self.hud = hud
            self.forcings = forcings
            return "reset"
        case .status, .state, .front, .size, .move, .theme, .themeAdd, .themeMake, .themeShare, .config, .setting, .settings, .update, .dialog, .diskLook,
             .surface, .close, .closeNow:
            // The app answers these itself; nothing here changes.
            return ""
        case .frames(let count, _):
            // The app keeps the frames itself; nothing here changes.
            return "frames \(count)"
        case .restart:
            forcings = 0
            // A forced event is forgotten with the count; `event off`, which forces none, stays.
            if case .forced = event { event = nil }
            clock.zero(engine: moment.engine)
            return "restarted"
        case .place(let place):
            self.place = place
            return place.map { "place \(Self.number($0.latitude)),\(Self.number($0.longitude))" } ?? "place off"
        case .caption(let text):
            caption = text
            return "caption"
        case .limit(let word):
            switch word {
            case .resetIn(let minutes):
                limit = Limit(since: day, resetAt: day.addingTimeInterval(minutes * 60))
                return "limit \(Self.number(minutes))"
            case .unknown:
                limit = Limit(since: day, resetAt: nil)
                return "limit unknown"
            case .off:
                limit = Limit(since: nil, resetAt: nil)
                return "limit off"
            }
        case .count(let name, let value):
            counts[name] = value
            return "count \(name) \(value.map(String.init) ?? "off")"
        case .number(let name, let value):
            numbers[name] = value
            return "number \(name) \(value.map(Self.number) ?? "off")"
        case .fire(let name):
            fired[name] = day
            return "fire \(name)"
        case .mark(let name):
            // Nothing changes: the word is there so that a recipe's `after` has a step to count from.
            return "mark \(name)"
        }
    }

    /// The weather as it was taken, its four values with `-` for what is left to the feed:
    /// `weather 1 wind 15 cloudiness 20 kp -`. The reply to `weather`.
    public func weatherReply() -> String {
        guard let weather else { return "weather -" }
        let given = { (x: Double?) in x.map(Self.number) ?? "-" }
        return "weather \(weather.code) wind \(given(weather.wind)) cloudiness \(given(weather.cloudiness)) kp \(given(weather.kp))"
    }

    /// Moves the times kept on the scene's day with a jump of it.
    private mutating func shift(by delta: TimeInterval) {
        guard delta != 0 else { return }
        waiting?.since.addTimeInterval(delta)
        swarm?.since.addTimeInterval(delta)
        fish?.caughtAt.addTimeInterval(delta)
        garden?.roseAt?.addTimeInterval(delta)
        work?.since?.addTimeInterval(delta)
        typed?.addTimeInterval(delta)
        welcome?.addTimeInterval(delta)
        yawn?.addTimeInterval(delta)
        compaction?.since?.addTimeInterval(delta)
        compaction?.endedAt?.addTimeInterval(delta)
        limit?.since?.addTimeInterval(delta)
        limit?.resetAt?.addTimeInterval(delta)
        fired = fired.mapValues { $0.addingTimeInterval(delta) }
        if case .forced(let kind, let since, let once, let slot) = event {
            event = .forced(kind: kind, since: since.addingTimeInterval(delta), once: once, slot: slot)
        }
    }

    // MARK: What the scene reads

    /// The signals a window's scene is drawn with: the feed's, with the overridden ones in their place.
    public func signals(over feed: SceneSignals) -> SceneSignals {
        var signals = feed
        // The swarm goes before the overrides' own wait when it weighs more, or equally and has waited as long or
        // longer; then the wait is none, as the selected tab's is when the man goes to another tab.
        let swarmGoes = swarm.map { swarm in
            guard let waiting, waiting.waiting != .none else { return true }
            return swarm.weight > waiting.weight || (swarm.weight == waiting.weight && swarm.since <= waiting.since)
        } ?? false
        if let waiting {
            signals.waiting = swarmGoes ? .none : waiting.waiting
            signals.waitingSince = swarmGoes || waiting.waiting == .none ? nil : waiting.since
            signals.failed = !swarmGoes && waiting.failed
        }
        if swarmGoes, let swarm {
            signals.waiting = .none
            signals.waitingSince = nil
            signals.failed = false
            signals.beckon = Beckon(
                x: swarm.x, light: swarm.light, since: swarm.start, moving: true, top: Beckon.tabBottom,
                cue: LightCue(
                    tab: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), kind: .swarm, start: swarm.start,
                    light: swarm.light, still: false))
        }
        if let fish {
            signals.contextTenths = fish.count
            signals.lastTenthAt = fish.caughtAt
        }
        if let garden {
            signals.commits = garden.commits
            signals.commitAt = garden.roseAt
        }
        if let work { signals.workingSince = work.since }
        if let typed { signals.typedAt = typed }
        if let welcome { signals.welcomeAt = welcome }
        if let yawn { signals.yawnAt = yawn }
        if let conjure { signals.conjureAskedAt = conjure }
        if let agents { signals.agents = agents }
        if let compaction {
            signals.compactingSince = compaction.since
            signals.compactedAt = compaction.endedAt
        }
        if let tool { signals.tool = tool }
        signals.numbers.merge(numbers) { _, pinned in pinned }
        signals.fired.merge(fired) { _, given in given }
        if let limit {
            signals.limitedSince = limit.since
            signals.limitResetAt = limit.resetAt
        }
        signals.counts.merge(counts) { _, pinned in pinned }
        return signals
    }

    /// The world's inputs with the weather and Kp overridden. The weather counts as fresh at the scene's day, so it
    /// never goes stale however far `at` moves the clock.
    public func inputs(over feed: WorldInputs, day: Date) -> WorldInputs {
        var inputs = feed
        if let place { inputs.place = place }
        guard let weather else { return inputs }
        let base = feed.weather
        inputs.weather = Weather(
            temperature: base?.temperature ?? Self.fallback.temperature, code: weather.code,
            cloudCover: weather.cloudiness ?? base?.cloudCover ?? Self.fallback.cloudiness,
            wind: weather.wind ?? base?.wind ?? Self.fallback.wind)
        inputs.weatherAt = day
        if let kp = weather.kp { inputs.kp = kp }
        return inputs
    }

    /// The snapshot with the forced event in place of whatever of its kind was up, as old as the time since it
    /// was forced, round its length (or, forced once, up to its length and then no event at all); or with no event
    /// at all.
    public func adjust(_ world: inout WorldSnapshot, doc: SceneDoc, place: Place) {
        switch event {
        case nil:
            return
        case .nothing?:
            Self.clear(&world)
        case .forced(let kind, let since, let once, let slot)?:
            let elapsed = world.date.timeIntervalSince(since)
            let length = SkyEvents.forcedLength(of: kind, doc: doc)
            // Once is over when its length has passed; a rainbow's is the length a forced rainbow would have.
            if once, elapsed >= length {
                Self.clear(&world)
                return
            }
            if kind == "rainbow" {
                world.rainbow = true
                return
            }
            var age = once ? max(elapsed, 0) : elapsed.truncatingRemainder(dividingBy: length)
            if age < 0 { age += length }
            let seed = SkyEvents.forcedSeed(kind)
            world.events.removeAll { $0.kind == kind }
            world.events.append(ActiveEvent(kind: kind, seed: seed, age: age, length: length, slot: slot ?? max(forcings - 1, 0)))
            if kind == "comet" { world.comet = SkyEvents.cometPosition(seed: seed, at: world.date, place: place) }
        }
    }

    /// No event at all: none of the schedules', no shooting star, rainbow or comet.
    private static func clear(_ world: inout WorldSnapshot) {
        world.events = []
        world.rainbow = false
        world.comet = nil
    }

    // MARK: Status

    /// The overrides as `key=value` words, `-` for the feed's own.
    public func status(at moment: RemoteMoment, calendar: Calendar = .current) -> String {
        let day = clock.date(real: moment.real)
        var words: [String] = []
        words.append("at=\(day.map { Self.format($0, calendar: calendar) } ?? "-")")
        words.append("speed=\(Self.number(clock.speed))")
        words.append("paused=\(clock.isPaused ? "yes" : "no")")
        let signal: String
        if let waiting {
            let urgent = waiting.waiting == .asking
                && clock.date(real: moment.real, live: moment.live).timeIntervalSince(waiting.since) >= SceneSignals.urgentAfter
            signal = urgent ? "urgent" : waiting.failed ? "failed" : waiting.waiting == .none ? "off" : waiting.waiting.rawValue
        } else {
            signal = "-"
        }
        words.append("signal=\(signal)")
        words.append("swarm=\(swarm.map { "\(Self.name($0.light))@\(Self.number($0.x))" } ?? "-")")
        words.append("fish=\(fish.map { String($0.count) } ?? "-")")
        words.append("commits=\(garden.map { String($0.commits) } ?? "-")")
        // The whole minutes worked at the moment, as the scene's day has them.
        let worked = work.map { work in
            work.since.map { since in
                let seconds = clock.date(real: moment.real, live: moment.live).timeIntervalSince(since)
                return String(Int(min(max(seconds / 60, 0), 1e9).rounded(.down)))
            } ?? "off"
        }
        words.append("work=\(worked ?? "-")")
        words.append("agents=\(agents.map { String($0) } ?? "-")")
        words.append("compact=\(compaction.map { $0.endedAt == nil ? "on" : "off" } ?? "-")")
        words.append("tool=\(tool?.rawValue ?? "-")")
        if let weather {
            let parts = [String(weather.code)] + [weather.wind, weather.cloudiness, weather.kp].map { $0.map(Self.number) ?? "-" }
            words.append("weather=\(parts.joined(separator: ","))")
        } else {
            words.append("weather=-")
        }
        switch event {
        case nil: words.append("event=-")
        case .nothing?: words.append("event=off")
        case .forced(let kind, _, let once, let slot)?:
            words.append("event=\(kind)\(once ? ",once" : "")\(slot.map { ",slot:\($0)" } ?? "")")
        }
        words.append("motion=\(motion.map(Self.name) ?? "-")")
        words.append("guard=\(guardLevel.map(Self.name) ?? "auto")")
        if let rate { words.append("rate=\(rate)") }
        words.append("hud=\(hud ? "on" : "off")")
        words.append("place=\(place.map { "\(Self.number($0.latitude)),\(Self.number($0.longitude))" } ?? "-")")
        return words.joined(separator: " ")
    }

    public static func name(_ motion: SceneMotion) -> String {
        switch motion {
        case .hidden: return "hidden"
        case .still: return "still"
        case .moving(light: false): return "full"
        case .moving(light: true): return "light"
        case .alarm: return "alarm"
        }
    }

    public static func name(_ light: AlarmLight) -> String {
        switch light {
        case .off: return "off"
        case .asking: return "asking"
        case .done: return "done"
        case .urgent: return "urgent"
        }
    }

    public static func name(_ level: GPUGuard.Level) -> String {
        switch level {
        case .full: return "1pt"
        case .coarse: return "2pt"
        case .still: return "still"
        }
    }

    /// A local date and time with its offset, to the second.
    static func format(_ date: Date, calendar: Calendar) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = calendar.timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    /// 1800, or 0.5, whatever the locale.
    static func number(_ x: Double) -> String {
        x == x.rounded() && abs(x) < 1e15 ? String(Int(x)) : String(x)
    }
}
