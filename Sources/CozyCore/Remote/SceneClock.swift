import Foundation

/// The remote's hold on the scene's two clocks: the day the world is seen at (the sun, the weather's age, the
/// events, the man's hours), and the scene's own seconds, which move the flipbooks, the tracks and the man's walk.
///
/// Left alone it overrides nothing: the day is the world's own (the wall clock, or `COZYDEV_SCENE_DATE`'s pinned
/// moment) and the seconds are the engine's. `at` and `now` move the day, `speed` makes it run x times as fast as
/// real time from that moment, as solar-clawd's demo does, while the seconds keep their pace. `pause` holds both,
/// `step` moves both one tick (the day by a tick times the speed) and `play` lets them run on from where they stood.
///
/// Every call is given the moment as three readings: `real`, the wall clock; `live`, the world's own day at it;
/// and `engine`, the engine's seconds.
public struct SceneClock: Equatable, Sendable {
    /// The scene's day at a moment of the wall clock, from which it runs at `speed`; nil when the day is the world's.
    private var anchor: (real: Date, scene: Date)?
    public private(set) var speed = 1.0
    /// What both clocks show while paused.
    private var held: (date: Date, time: TimeInterval)?
    /// How far the scene's seconds are behind the engine's, from the pauses so far.
    private var behind: TimeInterval = 0

    public init() {}

    public static func == (a: SceneClock, b: SceneClock) -> Bool {
        a.anchor?.real == b.anchor?.real && a.anchor?.scene == b.anchor?.scene && a.speed == b.speed
            && a.held?.date == b.held?.date && a.held?.time == b.held?.time && a.behind == b.behind
    }

    public var isPaused: Bool { held != nil }

    /// Whether the day is the remote's rather than the world's.
    public var holdsDay: Bool { anchor != nil || held != nil }

    /// The scene's day, or nil when it is the world's own.
    public func date(real: Date) -> Date? {
        if let held { return held.date }
        guard let anchor else { return nil }
        return anchor.scene.addingTimeInterval(real.timeIntervalSince(anchor.real) * speed)
    }

    /// The scene's day, whoever holds it.
    public func date(real: Date, live: Date) -> Date {
        date(real: real) ?? live
    }

    /// The scene's seconds at the engine's.
    public func time(engine: TimeInterval) -> TimeInterval {
        held?.time ?? engine - behind
    }

    /// The day at `date`, held there while paused, and run on at the speed otherwise.
    public mutating func set(date: Date, real: Date) {
        if held != nil {
            held?.date = date
        } else {
            anchor = (real, date)
        }
    }

    /// The day back at the world's own: let go of altogether when it runs at real time, otherwise run on from the
    /// world's now at the speed.
    public mutating func now(real: Date, live: Date) {
        if held != nil {
            held?.date = live
        } else if speed == 1 {
            anchor = nil
        } else {
            anchor = (real, live)
        }
    }

    /// The day x times as fast as real time, from the day it shows now.
    public mutating func set(speed x: Double, real: Date, live: Date) {
        if held == nil { anchor = (real, date(real: real, live: live)) }
        speed = x
    }

    public mutating func pause(real: Date, live: Date, engine: TimeInterval) {
        guard held == nil else { return }
        held = (date(real: real, live: live), time(engine: engine))
    }

    public mutating func play(real: Date, engine: TimeInterval) {
        guard let held else { return }
        behind = engine - held.time
        anchor = (real, held.date)
        self.held = nil
    }

    /// The scene's seconds are 0 at this reading of the engine's: the held seconds while paused, else how far behind.
    public mutating func zero(engine: TimeInterval) {
        if held != nil {
            held?.time = 0
        } else {
            behind = engine
        }
    }

    /// One tick on, paused first if it was running.
    public mutating func step(real: Date, live: Date, engine: TimeInterval) {
        pause(real: real, live: live, engine: engine)
        let tick = 1 / Double(FrameSchedule.ticksPerSecond)
        held?.time += tick
        held?.date.addTimeInterval(tick * speed)
    }
}
