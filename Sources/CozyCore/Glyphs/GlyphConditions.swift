import Foundation

/// A word a glyph theme's `when` may use.
public enum GlyphAtom: Equatable, Sendable {
    case asking, urgent, done, working, compacting, agents, beckon, tool(ToolKind)
    /// A wait that is a failed turn (done too), a session resting against the usage limit, a session that works and
    /// has been quiet `SceneSignals.stalledAfter` minutes, and a plan of at least one step.
    case failed, limited, stalled, planned
    case day, dark, wet, rain, snow, storm, aurora, fullMoon, windAtLeast(Double)
    /// The feed has a Kp, which tells a quiet sky's Kp 0 from none (R15).
    case kpKnown
    /// The satellite is shown: the snapshot has it from fresh elements an orbit can have.
    case satellite(Satellite)
    /// `in:<number>:<from>:<to>`: the number lies in the span, both ends included.
    case within(GlyphNumber, from: Double, to: Double)

    /// "asking", "tool:edit", "windAtLeast:8", "in:waited:5:45", and "!" before any of them for not.
    public static func parse(_ text: String) -> (atom: GlyphAtom, negated: Bool)? {
        var word = Substring(text)
        var negated = false
        if word.hasPrefix("!") { negated = true; word = word.dropFirst() }
        let atom: GlyphAtom
        switch word {
        case "asking": atom = .asking
        case "urgent": atom = .urgent
        case "done": atom = .done
        case "working": atom = .working
        case "compacting": atom = .compacting
        case "agents": atom = .agents
        case "beckon": atom = .beckon
        case "day": atom = .day
        case "dark": atom = .dark
        case "wet": atom = .wet
        case "rain": atom = .rain
        case "snow": atom = .snow
        case "storm": atom = .storm
        case "aurora": atom = .aurora
        case "fullMoon": atom = .fullMoon
        case "failed": atom = .failed
        case "limited": atom = .limited
        case "stalled": atom = .stalled
        case "planned": atom = .planned
        case "kpKnown": atom = .kpKnown
        case "iss": atom = .satellite(.iss)
        case "hubble": atom = .satellite(.hubble)
        case "tiangong": atom = .satellite(.tiangong)
        default:
            let pair = word.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2 else { return nil }
            switch pair[0] {
            case "tool":
                guard let kind = ToolKind(rawValue: String(pair[1])) else { return nil }
                atom = .tool(kind)
            case "windAtLeast":
                guard let speed = Double(pair[1]), speed.isFinite else { return nil }
                atom = .windAtLeast(speed)
            case "in":
                // "waited:5:45": a number the engine knows and a span that does not run backwards.
                let parts = pair[1].split(separator: ":", omittingEmptySubsequences: false)
                guard parts.count == 3, let number = GlyphNumber(rawValue: String(parts[0])),
                    let from = Double(parts[1]), let to = Double(parts[2]), from.isFinite, to.isFinite, from <= to
                else { return nil }
                atom = .within(number, from: from, to: to)
            default: return nil
            }
        }
        return (atom, negated)
    }
}

/// An event the engine gives: the agent layer's, a meteor (R22) and one seen from above (R17), a new work day (R19), and a turn interrupted, a step
/// of the plan done and a session that went on after the limit. A theme's own events (`GlyphTimedEvent`) come beside
/// them.
public enum GlyphEvent: String, CaseIterable, Sendable {
    case commit, tenth, welcome, typed, meteor, meteorBelow, newDay, interrupted, stepDone, resumed
}
/// A count a layer lays copies of: the garden's, the fish, the subagents, the sessions by what they do (each held to
/// `TabAgent.agentCap`) and the plan's steps (held to `SceneSignals.stepCap`).
public enum GlyphCount: String, CaseIterable, Sendable {
    case commits, contextTenths, agents, sessions, sessionsWorking, sessionsAsking, sessionsDone, sessionsFailed,
        background, steps, stepsDone
}

/// What a glyph theme's layers ask: the world and the window's signals at a moment.
public struct GlyphConditions: Equatable, Sendable {
    public var world: WorldSnapshot
    public var signals: SceneSignals
    public var date: Date
    /// The theme's own events, whose stamps `stamp(named:)` gives by name.
    public var events: [GlyphTimedEvent]
    /// The share of the sky the theme sees, which thins its meteors.
    public var sky: Double

    public init(
        world: WorldSnapshot, signals: SceneSignals, at date: Date, events: [GlyphTimedEvent] = [], sky: Double = 1
    ) {
        self.world = world
        self.signals = signals
        self.date = date
        self.events = events
        self.sky = sky
    }

    /// How far back the events `meteor` and `meteorBelow` look for their latest meteor (R22).
    public static let meteorWithin: TimeInterval = 40

    /// Every atom holds. An atom the engine does not know is false, negated or not; one the signals pin
    /// (`SceneSignals.heldAtoms`) holds whatever the world says.
    public func holds(_ atoms: [String]) -> Bool {
        atoms.allSatisfy { text in
            guard let (atom, negated) = GlyphAtom.parse(text) else { return false }
            let held = !signals.heldAtoms.isEmpty && signals.heldAtoms.contains(negated ? String(text.dropFirst()) : text)
            return (held || value(of: atom)) != negated
        }
    }

    /// The number now: the one pinned by name in the signals when there is one, else the one the signals, the world
    /// and the moment give, held to its span. What is not a number is the span's lower end.
    public func number(_ number: GlyphNumber) -> Double {
        let span = number.span
        let value = signals.numbers[number.rawValue]
            ?? GlyphNumbers.value(number, world: world, signals: signals, at: date)
        guard value.isFinite else { return span.lowerBound }
        return min(max(value, span.lowerBound), span.upperBound)
    }

    /// The count now: the one pinned by name in the signals when there is one, else the signals' own, held to its cap.
    public func count(_ count: GlyphCount) -> Int {
        if let pinned = signals.counts[count.rawValue] { return min(max(pinned, 0), count.cap) }
        switch count {
        case .commits: return signals.commits
        case .contextTenths: return signals.contextTenths ?? 0
        case .agents: return signals.agents
        default: return min(max(GlyphNumbers.count(count, signals: signals), 0), count.cap)
        }
    }

    /// When the event last happened; a new stamp is a new event.
    public func stamp(_ event: GlyphEvent) -> Date? {
        switch event {
        case .commit: return signals.commitAt
        case .tenth: return signals.lastTenthAt
        case .welcome: return signals.welcomeAt
        case .typed: return signals.typedAt
        case .newDay: return signals.newDayAt
        case .interrupted: return signals.interruptedAt
        case .stepDone: return signals.stepDoneAt
        case .resumed: return signals.resumedAt
        case .meteorBelow:
            // Seen from above, by the showers and the sky's share alone, in the same slots and hash as `meteor` (R17).
            let sky = sky
            return Meteors.latest(at: date, within: Self.meteorWithin) { at in Meteors.rateBelow(at: at, sky: sky) }
        case .meteor:
            // A slot's rate is asked at its start, from the showers then and the night, the moon and the sky now (R22).
            let world = world, sky = sky, moonlight = number(.moonlight)
            return Meteors.latest(at: date, within: Self.meteorWithin) { at in
                Meteors.rate(
                    at: at, place: world.place, nightness: world.nightness, moonlight: moonlight, cover: world.cover,
                    sky: sky)
            }
        }
    }

    /// When the event of that name last happened: one the engine gives or one of the theme's own, and a moment fired
    /// under the name (`signals.fired`) when it is the later. Nil for a name nobody gives that was never fired.
    public func stamp(named name: String) -> Date? {
        let own = GlyphEvent(rawValue: name).map(stamp) ?? events.first { $0.name == name }?.stamp(at: date)
        guard let fired = signals.fired[name] else { return own }
        guard let own else { return fired }
        return max(own, fired)
    }

    /// Whether `word` is an atom, an event or a count.
    public static func knows(_ word: String) -> Bool {
        GlyphAtom.parse(word)?.negated == false || GlyphEvent(rawValue: word) != nil || GlyphCount(rawValue: word) != nil
    }

    private var beckonLight: AlarmLight? { signals.beckon?.light }

    private func value(of atom: GlyphAtom) -> Bool {
        switch atom {
        case .asking:
            signals.waiting == .asking || beckonLight == .asking || beckonLight == .urgent
        case .urgent:
            signals.isUrgent(at: date) || beckonLight == .urgent
        case .done: signals.waiting == .done
        case .working: signals.workingSince != nil
        case .compacting:
            // From the start of a compaction until it ends, as `Director.isCompacting` has it.
            if let since = signals.compactingSince { !(signals.compactedAt.map { $0 >= since } ?? false) } else { false }
        case .agents: signals.agents >= 1
        case .beckon: signals.beckon != nil
        // `signals.tool` is the tool as the agent holds it (`TabAgent.toolHold`), so it holds as long as that says.
        case .tool(let kind): signals.tool == kind
        case .windAtLeast(let speed): world.wind >= speed
        // Compared, not made a range: a hand-made atom may run backwards, and then it never holds.
        case .within(let number, let from, let to): from <= self.number(number) && self.number(number) <= to
        case .day: world.arc?.isDay ?? (world.sun.elevation > 0)
        case .dark: world.nightness > 0.6
        case .storm: world.storm
        case .wet: world.wet
        case .aurora: world.aurora > 0.3
        case .fullMoon: world.fullMoon
        case .rain: [.drizzle, .rain, .thunder].contains(world.sky)
        case .snow: world.sky == .snow
        // A failure is a finish too, so the mark alone on a wait that is no longer done is none.
        case .failed: signals.failed && signals.waiting == .done
        case .limited: signals.limitedSince != nil
        // Read through the number, so a pinned `quiet` moves it.
        case .stalled: number(.quiet) >= SceneSignals.stalledAfter
        case .planned: GlyphNumbers.count(.steps, signals: signals) >= 1
        case .kpKnown: world.kp != nil
        case .satellite(let satellite): world.satellites[satellite] != nil
        }
    }
}

extension GlyphCount {
    /// The most a layer lays: the garden's full count, ten fish, the subagents' and the sessions' cap, and a plan's.
    public var cap: Int {
        switch self {
        case .commits: GardenState.full
        case .contextTenths: 10
        case .agents, .sessions, .sessionsWorking, .sessionsAsking, .sessionsDone, .sessionsFailed, .background:
            TabAgent.agentCap
        case .steps, .stepsDone: SceneSignals.stepCap
        }
    }
}
