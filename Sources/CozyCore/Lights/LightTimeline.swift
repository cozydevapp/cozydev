import Foundation

/// One event of light: a swarm that flies to a tab, or only the tab's answer.
public struct LightCue: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case swarm, answerOnly }

    public var tab: UUID
    public var kind: Kind
    public var start: Date
    public var light: AlarmLight
    /// Motion is not wanted: the answer stands still and starts at once.
    public var still: Bool

    public init(tab: UUID, kind: Kind, start: Date, light: AlarmLight, still: Bool) {
        self.tab = tab
        self.kind = kind
        self.start = start
        self.light = light
        self.still = still
    }
}

public enum LightPhase: Equatable, Sendable {
    /// Progress 0...1.
    case gesture(Double)
    /// Seconds into the flight.
    case flight(TimeInterval)
    /// Seconds into the answer.
    case answer(TimeInterval)
    case faint
}

public enum LightTimeline {
    /// The wait between a moving swarm's cue and his gesture, in which he can set down what he holds.
    public static let leadSeconds = 0.5
    public static let gestureSeconds = 0.8
    public static let flightSeconds = 4.0
    public static let answerSeconds = 5.0
    public static let tailSeconds = 0.6
    public static let fadeSeconds = 0.3
    public static let settleSeconds = 1.8
    /// How strong the tint and arc stand when the answer is over. It is set
    /// once, at launch (`COZYDEV_FAINT_STRENGTH`), before any light is shown.
    // Held by its use: written once on the main thread at launch, read only by the tabs' layers on the main thread;
    // a doc decoded off it (`DocScene.decode`) never touches it, and the fireflies pass their own faint.
    nonisolated(unsafe) public static var faintStrength = 0.45

    private static func hasSwarm(_ cue: LightCue) -> Bool { cue.kind == .swarm && !cue.still }

    /// When the gesture begins: the lead after the cue's start for a swarm that moves, the start itself otherwise.
    public static func gestureStart(_ cue: LightCue) -> Date {
        hasSwarm(cue) ? cue.start.addingTimeInterval(leadSeconds) : cue.start
    }

    public static func answerStart(_ cue: LightCue) -> Date {
        hasSwarm(cue) ? gestureStart(cue).addingTimeInterval(gestureSeconds + flightSeconds) : cue.start
    }

    public static func end(_ cue: LightCue) -> Date {
        answerStart(cue).addingTimeInterval(answerSeconds)
    }

    /// Until when the scene must move for the event: through the lead, the gesture, the flight and the swarm's tail,
    /// for the man and the cap's glow; nil for a cue with no swarm, whose answer is the tabs' own animation.
    public static func motionEnd(_ cue: LightCue) -> Date? {
        guard hasSwarm(cue) else { return nil }
        return answerStart(cue).addingTimeInterval(tailSeconds)
    }

    /// The phase at `now`; through the lead, as before the cue's start, the gesture stands at its beginning.
    public static func phase(_ cue: LightCue, at now: Date) -> LightPhase {
        let t = now.timeIntervalSince(gestureStart(cue))
        if hasSwarm(cue) {
            if t < 0 { return .gesture(0) }
            if t < gestureSeconds { return .gesture(t / gestureSeconds) }
            if t < gestureSeconds + flightSeconds { return .flight(t - gestureSeconds) }
        }
        let a = now.timeIntervalSince(answerStart(cue))
        return a < answerSeconds ? .answer(max(0, a)) : .faint
    }

    /// The scale's excess over 1: a push, then two weaker echoes, 1.6 s apart, each beat over well before the
    /// answer ends, so the last one dies away instead of being cut off.
    public static func heartbeat(_ t: TimeInterval) -> Double {
        let step = 1.6
        let strengths = [1.0, 0.45, 0.30]
        guard t >= 0, t < step * Double(strengths.count) else { return 0 }
        let n = Int(t / step)
        let u = t - Double(n) * step
        let b: Double
        if u < 0.18 {
            b = sin(u / 0.18 * .pi)
        } else if u > 0.3 && u < 0.48 {
            b = 0.6 * sin((u - 0.3) / 0.18 * .pi)
        } else {
            b = 0
        }
        return b * strengths[n] * 0.06
    }

    /// Turns of the arc, 240 degrees a second; it stands still from t = 5 on.
    public static func arcTurns(_ t: TimeInterval) -> Double {
        max(0, min(t, 5)) * 2 / 3
    }

    /// The tint's and arc's strength t seconds into the answer: it rises over 0.35 s, holds, and from
    /// `answerSeconds - settleSeconds` eases down to `faint` along a smoothstep, so it leaves full strength gently
    /// and arrives at the faint level without a corner. The glow behind the tab passes its own faint level.
    public static func strength(_ t: TimeInterval, faint: Double = faintStrength) -> Double {
        if t <= 0 { return 0 }
        if t < 0.35 { return t / 0.35 }
        let settleStart = answerSeconds - settleSeconds
        if t < settleStart { return 1 }
        if t < answerSeconds {
            let u = (t - settleStart) / settleSeconds
            return 1 - (1 - faint) * u * u * (3 - 2 * u)
        }
        return faint
    }
}
