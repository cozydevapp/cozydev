import Foundation

/// A tab whose alarm is not off, the selected one included.
public struct WaitingTab: Equatable, Sendable {
    public var id: UUID
    public var light: AlarmLight
    public var since: Date

    public init(id: UUID, light: AlarmLight, since: Date) {
        self.id = id
        self.light = light
        self.since = since
    }
}

/// What a tab's light shows now.
public enum TabLight: Equatable, Sendable {
    case none
    case answer(light: AlarmLight, start: Date, still: Bool)
    case faint(AlarmLight)
}

/// Decides which wait gets a swarm and when, and what light each tab shows.
public struct LightCues {
    private struct Key: Hashable {
        var id: UUID
        var since: Date
    }

    private let launch: Date
    private var played: Set<Key> = []
    private var urgencyPlayed: Set<Key> = []
    private var cueKey: Key?
    private var lights: [UUID: TabLight] = [:]
    private var waitLights: [UUID: AlarmLight] = [:]

    public private(set) var cue: LightCue?

    public init(launch: Date) {
        self.launch = launch
    }

    public mutating func update(
        waits: [WaitingTab], chosen: UUID?, selected: UUID?, visible: Bool, still: Bool, at now: Date
    ) {
        // 1. Keys no longer among the waits are forgotten.
        let keys = Set(waits.map { Key(id: $0.id, since: $0.since) })
        played.formIntersection(keys)
        urgencyPlayed.formIntersection(keys)

        // 2. A wait from before launch is played, and so is any wait in the selected tab of a visible
        // window at every update: the lantern or the user's own look was its event. Urgency follows.
        for w in waits {
            let key = Key(id: w.id, since: w.since)
            if w.since < launch || (w.id == selected && visible) {
                played.insert(key)
                if w.light == .urgent { urgencyPlayed.insert(key) }
            }
        }

        // 3. Dropping the cue.
        if let c = cue, c.tab == selected || cueKey.map({ !keys.contains($0) }) ?? true || chosen != c.tab {
            cue = nil
            cueKey = nil
        }

        // 4. Clearing the cue.
        if let c = cue, now >= LightTimeline.end(c) {
            cue = nil
            cueKey = nil
        }

        if let id = chosen, id != selected, visible, let w = waits.first(where: { $0.id == id }) {
            let key = Key(id: w.id, since: w.since)
            if !played.contains(key) {
                // 5. Starting a swarm.
                cue = LightCue(tab: id, kind: .swarm, start: now, light: w.light, still: still)
                cueKey = key
                played.insert(key)
                if w.light == .urgent { urgencyPlayed.insert(key) }
            } else if w.light == .urgent && !urgencyPlayed.contains(key) {
                // 6. Urgency.
                urgencyPlayed.insert(key)
                if var c = cue, c.tab == id, case .gesture = LightTimeline.phase(c, at: now) {
                    c.light = .urgent
                    cue = c
                } else if var c = cue, c.tab == id, case .flight = LightTimeline.phase(c, at: now) {
                    c.light = .urgent
                    cue = c
                } else {
                    cue = LightCue(tab: id, kind: .answerOnly, start: now, light: .urgent, still: still)
                    cueKey = key
                }
            }
        }

        // 7. Turning still.
        if still, var c = cue, !c.still {
            let answerStart = LightTimeline.answerStart(c)
            c.start = now >= answerStart ? answerStart : now
            c.kind = .answerOnly
            c.still = true
            cue = c
        }

        // 8. Tab lights.
        let previous = lights
        var next: [UUID: TabLight] = [:]
        for w in waits where w.id != selected {
            next[w.id] = .faint(w.light)
        }
        if let c = cue {
            if case .answer = LightTimeline.phase(c, at: now) {
                next[c.tab] = .answer(light: c.light, start: LightTimeline.answerStart(c), still: c.still)
            } else if case .faint? = previous[c.tab] {
                next[c.tab] = .faint(waits.first(where: { $0.id == c.tab })?.light ?? c.light)
            } else {
                next[c.tab] = TabLight.none
            }
        }
        lights = next
        waitLights = Dictionary(waits.map { ($0.id, $0.light) }, uniquingKeysWith: { $1 })
    }

    /// The light as of the last update, with the phase read at `now`.
    public func tabLight(_ id: UUID, at now: Date) -> TabLight {
        let stored = lights[id] ?? TabLight.none
        guard let c = cue, c.tab == id else { return stored }
        switch LightTimeline.phase(c, at: now) {
        case .answer:
            return .answer(light: c.light, start: LightTimeline.answerStart(c), still: c.still)
        case .faint:
            return .faint(waitLights[id] ?? c.light)
        case .gesture, .flight:
            if case .answer = stored { return TabLight.none }
            return stored
        }
    }

    /// The cue's answer start or end, whichever comes next.
    public func nextChange(after now: Date) -> Date? {
        guard let c = cue else { return nil }
        let answerStart = LightTimeline.answerStart(c)
        if now < answerStart { return answerStart }
        let end = LightTimeline.end(c)
        return now < end ? end : nil
    }
}
