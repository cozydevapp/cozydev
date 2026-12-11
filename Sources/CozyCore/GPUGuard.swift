import Foundation

/// Watches what the scene itself costs the GPU, a second at a time. It is
/// an emergency brake: it lets the scene run, a
/// full-screen storm at 1 pt included, and steps down only when a second
/// runs away, past `secondBudgetMs` two seconds in a row: first to the 2-pt
/// grid (a quarter of the pixels), then to a still image. At a still image
/// it tries again after a wait that grows each time. Long frames are counted
/// for the developer view but do not trip it; the budget of 2 ms a frame and
/// 50 ms/s is a target that later savings aim at, not a limit it enforces.
///
/// A pure value type: the engine feeds it the GPU time and scene tick of
/// each finished command buffer (`record`) and calls `tick` about once a
/// second. For a layered scene there is no step with a lower rate: it runs
/// at 24 frames a second or stands still. A scene that draws itself (a glyph
/// scene) has no layers to coarsen, so its first step is half the frames
/// instead (`FirstStep.halfFrames`), and the step back up is judged by it.
///
/// The budget is what macOS charges the process (`ioreg`'s
/// `accumulatedGPUTime`), which is more than a buffer's own
/// `gpuEndTime − gpuStartTime`: so the second's sum has `tickOverheadMs`
/// added once for each scene tick it drew on. Windows that draw on the same
/// tick pay it once between them: two windows cost about 3 ms/s more than
/// one, not the 11 that a second overhead per buffer would add, as measured
/// when the engine was built. A long frame is about how
/// long one pass holds the GPU, so it is judged on the measured time alone.
public struct GPUGuard {
    public enum Level: Int, Comparable, CaseIterable, Sendable {
        case full, coarse, still

        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    /// A frame above this is a long frame, by its measured time. Only counted,
    /// for the developer view: a long frame does not trip the guard.
    public static let frameBudgetMs = 2.0
    /// The design's budget for a scene, in ms/s with the overhead. It is what
    /// `cozydev-theme cost` holds themes to, together with `frameBudgetMs`; the
    /// guard itself brakes only at `secondBudgetMs`.
    public static let targetSecondMs = 50.0
    /// A second whose frames add up to more than this, with
    /// `tickOverheadMs` added for each of its ticks, trips: the brake.
    public static let secondBudgetMs = 75.0
    /// What `accumulatedGPUTime` charges for each tick the scene draws on,
    /// beyond the buffers' own timestamps. Task 10 measured 0.35–0.55 ms a
    /// buffer at 24 buffers a second in one window, even for an empty clear
    /// that is never shown, and this is the middle of that, as measured when the engine was built.
    public static let tickOverheadMs = 0.45

    /// Two tripping seconds in a row step the level down [mitt].
    static let tripsToStepDown = 2
    /// A second is quiet when four times its measured time plus the overhead
    /// of its ticks is at most this, and no frame is above `quietFrameMs`
    /// (with `FirstStep.halfFrames`, `isQuiet` says how).
    /// That is what the second would cost on the base grid, which has four
    /// times the pixels, if the cost were all in coarse layers; 40 leaves
    /// room under the old budget of 50, and 4 × 0.5 is the frame budget [mitt].
    static let quietSecondMs = 40.0
    static let quietFrameMs = 0.5
    /// Quiet seconds in a row before `coarse` steps up to `full` [mitt].
    static let quietSecondsToStepUp = 30
    static let firstWait = 60
    static let longestWait = 960

    public private(set) var level: Level = .full

    /// The last second the guard judged, which the developer view shows: its frames' measured time with the
    /// overhead of its ticks, against `secondBudgetMs`, its long frames and its longest frame. Nil before the first.
    public struct Judged: Equatable, Sendable {
        public var ms: Double
        public var longFrames: Int
        public var maxMs: Double

        public init(ms: Double, longFrames: Int, maxMs: Double) {
            self.ms = ms
            self.longFrames = longFrames
            self.maxMs = maxMs
        }
    }

    public private(set) var lastJudged: Judged?

    private struct Second {
        /// The frames' own GPU time, without the overhead.
        var measuredMs = 0.0
        /// The scene ticks its frames were drawn on, of every window.
        var ticks: Set<Int> = []
        var longFrames = 0
        var maxMs = 0.0

        var overheadMs: Double { Double(ticks.count) * GPUGuard.tickOverheadMs }

        mutating func add(gpuMs: Double, tick: Int) {
            measuredMs += gpuMs
            ticks.insert(tick)
            if gpuMs > GPUGuard.frameBudgetMs { longFrames += 1 }
            maxMs = max(maxMs, gpuMs)
        }
    }

    /// Frames of seconds not yet closed, by `floor(t)`.
    private var open: [Int: Second] = [:]
    /// The next second to close; nil until the first record or tick.
    private var cursor: Int?
    private var tripStreak = 0
    private var quietSeconds = 0
    /// Counted seconds at `still` since it was reached.
    private var stillSeconds = 0
    /// How long the current or next stay at `still` lasts, in counted seconds.
    private var wait = GPUGuard.firstWait
    private var hasBeenStill = false

    /// What the guard's first step down took away, which says what a second must leave room for to step back up.
    public enum FirstStep: Sendable {
        /// The 2-pt grid: a quarter of the pixels in the layers that coarsen.
        case quarterPixels
        /// Every second frame: a scene that draws itself (a glyph scene) at 12 frames a second.
        case halfFrames
    }

    public let firstStep: FirstStep

    public init(firstStep: FirstStep = .quarterPixels) {
        self.firstStep = firstStep
    }

    /// One command buffer of any window's scene, drawn on scene tick `tick`
    /// (`FrameSchedule.tick(at:)`) and finished at t.
    public mutating func record(gpuMs: Double, tick: Int, at t: TimeInterval) {
        let second = Int(t.rounded(.down))
        if let cursor, second < cursor { return }  // its second is already closed
        if cursor == nil { cursor = second }
        // In place, so the set of ticks is not copied for every frame.
        open[second, default: Second()].add(gpuMs: gpuMs, tick: tick)
    }

    /// Closes every whole second before t. `wantsMotion` is whether any
    /// window's policy wants the scene to move, before the guard.
    @discardableResult
    public mutating func tick(at t: TimeInterval, wantsMotion: Bool) -> Level {
        let end = Int(t.rounded(.down))
        var next = cursor ?? end
        while next < end {
            close(open.removeValue(forKey: next), wantsMotion: wantsMotion)
            next += 1
        }
        cursor = max(next, cursor ?? next)
        return level
    }

    // A skipped second (no frames, or motion not wanted) neither trips, nor
    // breaks a streak, nor counts as quiet [mitt].
    private mutating func close(_ second: Second?, wantsMotion: Bool) {
        guard wantsMotion else { return }

        if level == .still {
            // Nothing is measured here: the wait counts seconds.
            stillSeconds += 1
            if stillSeconds >= wait { move(to: .coarse) }
            return
        }

        guard let second else { return }
        lastJudged = Judged(ms: second.measuredMs + second.overheadMs, longFrames: second.longFrames, maxMs: second.maxMs)
        let trips = second.measuredMs + second.overheadMs > GPUGuard.secondBudgetMs
        if trips {
            tripStreak += 1
            quietSeconds = 0
            if tripStreak >= GPUGuard.tripsToStepDown, let down = Level(rawValue: level.rawValue + 1) {
                move(to: down)
            }
            return
        }
        tripStreak = 0
        guard level == .coarse else { return }
        if isQuiet(second) {
            quietSeconds += 1
            if quietSeconds >= GPUGuard.quietSecondsToStepUp { move(to: .full) }
        } else {
            quietSeconds = 0
        }
    }

    /// Whether a second at `coarse` would fit at `full`. On the 2-pt grid a frame has a quarter of the pixels, so the
    /// second is judged at four times its measured time and each frame at `quietFrameMs`. At half the frames, the
    /// second comes back twice, overhead and all, and each frame as long as it was, held to the frame budget.
    private func isQuiet(_ second: Second) -> Bool {
        switch firstStep {
        case .quarterPixels:
            4 * second.measuredMs + second.overheadMs <= GPUGuard.quietSecondMs
                && second.maxMs <= GPUGuard.quietFrameMs
        case .halfFrames:
            2 * (second.measuredMs + second.overheadMs) <= GPUGuard.quietSecondMs
                && second.maxMs <= 4 * GPUGuard.quietFrameMs
        }
    }

    /// Every frame recorded so far was drawn at the old level, the ones in
    /// the second still open too. They are dropped, so the next counted
    /// second holds only frames drawn at the new one.
    private mutating func move(to new: Level) {
        level = new
        open.removeAll()
        tripStreak = 0
        quietSeconds = 0
        stillSeconds = 0
        switch new {
        case .still:
            if hasBeenStill { wait = min(wait * 2, GPUGuard.longestWait) }
            hasBeenStill = true
        case .full:
            wait = GPUGuard.firstWait
            hasBeenStill = false
        case .coarse:
            break
        }
    }
}

extension GPUGuard.Level {
    /// still turns moving into still, or into the alarm while one moves: the
    /// guard's still image is about what the scene costs, and the man's layer
    /// alone is one small layer. full and coarse leave the motion as it is.
    /// Hidden stays hidden, and the alarm stays the alarm.
    public func applied(to motion: SceneMotion, alarmMoving: Bool = false) -> SceneMotion {
        guard self == .still else { return motion }
        if case .moving = motion { return alarmMoving ? .alarm : .still }
        return motion
    }

    /// The layers that allow it draw on the 2-pt grid.
    public var coarsens: Bool { self >= .coarse }
}
