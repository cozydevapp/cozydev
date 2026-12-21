import Foundation

// A follow (R24): something of a theme that moves with a number, an event's pulse or a condition, through a line of
// points and with an inertia. The model and its worked-out value live here; what a follow moves is the player's (a
// parts layer's count and pick) and the scene's (everything else).

/// What a follow reads: a number by its name, an event's pulse, or a condition as 1 while it holds and 0 otherwise.
public enum GlyphSource: Equatable, Sendable, Codable {
    case number(GlyphNumber)
    /// 1 at the event's latest stamp, falling in a line to 0 over `seconds`; 0 before any stamp.
    case pulse(event: String, seconds: Double)
    /// 1 while every atom holds, as a `when` does; 0 otherwise.
    case holds([String])

    /// The world's wind, in m/s: what today's pairs of a field follow.
    public static let wind: GlyphSource = .number(.wind)
    /// The world's cover, 0...1: the other source of today's pairs.
    public static let cover: GlyphSource = .number(.cover)

    /// Whether the source reads only the world and the moment, never the window's signals: the moon's numbers, the
    /// wind and the cover. A waves field's `live` follows only such a source (F7).
    public var isWorlds: Bool {
        guard case .number(let number) = self else { return false }
        return number.isWorlds
    }
}

/// One point of a follow's line: at `at` of the source, the value `value`.
public struct GlyphFollowPoint: Equatable, Sendable, Codable {
    public var at: Double
    public var value: Double

    public init(at: Double, value: Double) {
        self.at = at
        self.value = value
    }
}

/// A source, a line of 2 to `GlyphCaps.followPoints` points whose `at` rises (the value is held flat outside it and
/// linear between), and an inertia of `GlyphCaps.followInertia` seconds (R24).
public struct GlyphFollow: Equatable, Sendable, Codable {
    public var of: GlyphSource
    public var line: [GlyphFollowPoint]
    /// Seconds: with an inertia the value nears its target as `1 − e^(−dt / inertia)` a step; 0 is none.
    public var inertia: Double

    public init(of: GlyphSource, line: [GlyphFollowPoint], inertia: Double = 0) {
        self.of = of
        self.line = line
        self.inertia = inertia
    }

    /// The line's value at `x`: held flat before its first point and after its last, linear between. A line made by
    /// hand that does not fit is read so that the value is always finite and within its points' lowest and highest
    /// value: points that are not numbers are left out, a step whose `at` does not rise holds its first value, and a
    /// line of no point is 0. An `x` that is not a number is the line's first value.
    public func target(_ x: Double) -> Double {
        let points = line.filter { $0.at.isFinite && $0.value.isFinite }
        guard let first = points.first else { return 0 }
        let low = points.map(\.value).min()!, high = points.map(\.value).max()!
        guard !x.isNaN, x > first.at else { return first.value }
        var value = points.last!.value
        for i in 1..<points.count where x < points[i].at {
            let a = points[i - 1], b = points[i]
            if b.at > a.at {
                let t = min(max((x - a.at) / (b.at - a.at), 0), 1)
                value = a.value + (b.value - a.value) * t
            } else {
                value = a.value
            }
            break
        }
        return min(max(value, low), high)
    }

    /// The inertia as the engine uses it: within `GlyphCaps.followInertia`, and 0 for one that is not a number.
    public var heldInertia: Double {
        inertia.isFinite ? min(max(inertia, GlyphCaps.followInertia.lowerBound), GlyphCaps.followInertia.upperBound) : 0
    }

    /// Whether it stands at its value again when the work day turns (R24): a follow of `worked` or `weekday`.
    var turnsWithTheDay: Bool { of == .number(.worked) || of == .number(.weekday) }
}

/// What a layer's follow moves (R24), and what its value means: `cover` a tone layer's cells' coverage times 0…1;
/// `lift` a lift layer's tone times 0…1; `emit` the strength of what a layer or cloud feeds the glow times 0…4; `light`,
/// `gloss` and `front` a cloud's points' light times 0…4, its surfaces' gloss times 0…4 and its front's strength 0…1;
/// `count` a parts layer's first so many parts and `pick` that one alone, from 0; `points` a cloud's first share 0…1 of
/// its points; `column` and `row` a tone layer of step 1 moved by so many of the theme's cells; `turn` and `tilt` a
/// cloud turned about the vertical axis and tilted about the horizontal one through its pivot, in degrees, with no
/// inertia; and `lightElevation` the elevation of a cloud's light over its horizontal bearing, in degrees.
public enum GlyphFollowTarget: String, CaseIterable, Sendable, Codable {
    case cover, lift, emit, light, gloss, front, count, pick, points, column, row, turn, tilt, lightElevation
}

/// One of a layer's follows: what it moves, and the follow.
public struct GlyphLayerFollow: Equatable, Sendable, Codable {
    public var what: GlyphFollowTarget
    public var follow: GlyphFollow

    public init(what: GlyphFollowTarget, follow: GlyphFollow) {
        self.what = what
        self.follow = follow
    }
}

extension GlyphConditions {
    /// What a source reads now: a number as `number(_:)` gives it; a pulse 1 at its event's latest stamp and falling
    /// in a line to 0 over its seconds (held to `GlyphCaps.pulseSeconds`), 0 before any stamp, and 1 for a stamp after
    /// now, which `stamp(named:)` leaves where it lies; a condition 1 while it holds.
    public func value(of source: GlyphSource) -> Double {
        switch source {
        case .number(let number):
            return self.number(number)
        case .pulse(let event, let seconds):
            guard let stamp = stamp(named: event) else { return 0 }
            let span = GlyphCaps.pulseSeconds
            let length = seconds.isFinite ? min(max(seconds, span.lowerBound), span.upperBound) : span.lowerBound
            let age = max(date.timeIntervalSince(stamp), 0)
            guard age.isFinite else { return 0 }
            return max(0, 1 - age / length)
        case .holds(let atoms):
            return holds(atoms) ? 1 : 0
        }
    }
}

/// The inertia's state of a view's or a player's follows: a value a key, stepped by the seconds it is asked at. A
/// follow without inertia keeps none, so a theme that follows nothing with an inertia keeps nothing.
public struct GlyphFollowing: Sendable {
    private struct State: Sendable {
        var value: Double
        var seconds: Double
        var day: String?
    }

    private var states: [Int: State] = [:]

    public init() {}

    /// Whether it holds no state.
    public var isEmpty: Bool { states.isEmpty }

    /// The follow's value now, for `key`: its target at once on its first asking, when it has no inertia, when the
    /// seconds run backwards or are not a number, and for a follow of `worked` or `weekday` when the work day has
    /// turned; else nearer its target by `1 − e^(−dt / inertia)` since the last asking.
    public mutating func value(_ follow: GlyphFollow, key: Int, conditions: GlyphConditions, seconds: Double) -> Double {
        let target = follow.target(conditions.value(of: follow.of))
        let inertia = follow.heldInertia
        guard inertia > 0, seconds.isFinite else {
            states[key] = nil
            return target
        }
        let day = conditions.signals.workDay
        guard let state = states[key], seconds >= state.seconds, !follow.turnsWithTheDay || state.day == day else {
            states[key] = State(value: target, seconds: seconds, day: day)
            return target
        }
        let step = 1 - exp(-(seconds - state.seconds) / inertia)
        let value = state.value + (target - state.value) * step
        states[key] = State(value: value, seconds: seconds, day: day)
        return value
    }

    /// The key of a layer's follow of `what`, by the layer's stack index: one a target.
    public static func key(entry: Int, _ what: GlyphFollowTarget) -> Int {
        entry * GlyphFollowTarget.allCases.count + GlyphFollowTarget.allCases.firstIndex(of: what)!
    }

    /// Forgets every state: the scene opens again.
    public mutating func reset() { states = [:] }
}
