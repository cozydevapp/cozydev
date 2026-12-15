import Foundation

/// A word a glyph theme's `when` may use.
public enum GlyphAtom: Equatable, Sendable {
    case asking, urgent, done, working, compacting, agents, beckon, tool(ToolKind)
    case day, dark, wet, rain, snow, storm, aurora, fullMoon, windAtLeast(Double)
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

/// An event the engine gives: the agent layer's, a meteor (R22) and a new work day (R19). A theme's own events
/// (`GlyphTimedEvent`) come beside them.
public enum GlyphEvent: String, CaseIterable, Sendable { case commit, tenth, welcome, typed, meteor, newDay }
public enum GlyphCount: String, Sendable { case commits, contextTenths, agents }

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

    /// How far back the event `meteor` looks for its latest meteor (R22).
    public static let meteorWithin: TimeInterval = 40

    /// Every atom holds. An atom the engine does not know is false, negated or not.
    public func holds(_ atoms: [String]) -> Bool {
        atoms.allSatisfy { text in
            guard let (atom, negated) = GlyphAtom.parse(text) else { return false }
            return value(of: atom) != negated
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

    public func count(_ count: GlyphCount) -> Int {
        switch count {
        case .commits: signals.commits
        case .contextTenths: signals.contextTenths ?? 0
        case .agents: signals.agents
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
        }
    }
}
