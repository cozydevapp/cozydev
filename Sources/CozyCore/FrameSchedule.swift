import Foundation

/// How often a layer changes, in ticks of 1/24 s: 1 is every frame, 3 is
/// 8 times a second, 48 is every 2 s, 1440 is once a minute.
public enum LayerCadence: Equatable, Sendable {
    /// Redrawn every `n` ticks; `n` is at least 1.
    case everyTicks(Int)
    /// Drawn when its revision changes, looked at with every frame that draws anything (`layersToLook`), and
    /// when invalidated.
    case onChange
}

extension LayerCadence {
    /// The cadence for a day running `speed` times as fast as real time (the remote's `speed`): a cadence counts
    /// ticks of a day at real speed, so a layer drawn every n ticks is drawn every n / speed ticks, at least every
    /// tick, and the slow layers (the sky, the sun, the moon) keep in step with those drawn every tick (the clouds,
    /// the sea). At real speed or slower, and for an on-change layer, it is the cadence itself.
    public func atDaySpeed(_ speed: Double) -> LayerCadence {
        guard case .everyTicks(let n) = self, speed.isFinite, speed > 1 else { return self }
        return .everyTicks(max(1, Int((Double(n) / speed).rounded(.down))))
    }
}

/// Which scene layers are due for a redraw at a display-link tick.
///
/// Ticks and frame indices are counted from `origin`, not from the previous
/// frame, so a late tick never shifts the grid: the next layer to change
/// still changes on its own beat. A tick that comes a little early or late
/// (less than half a tick) lands on the same tick number.
public struct FrameSchedule {
    public static let ticksPerSecond = 24
    /// In still, a moving layer is redrawn once a minute.
    public static let stillTicks = 1440

    private let cadences: [LayerCadence]
    private let origin: TimeInterval
    private var lastDrawnTick: [Int?]
    private var invalid: [Bool]

    public init(cadences: [LayerCadence], origin: TimeInterval) {
        self.cadences = cadences
        self.origin = origin
        self.lastDrawnTick = Array(repeating: nil, count: cadences.count)
        self.invalid = Array(repeating: true, count: cadences.count)
    }

    /// The display link's rate when moving: 24 divided by the largest divisor
    /// of 24 that divides every moving layer's ticks; nil when no layer moves.
    /// With `only`, just those layers count, as in the alarm.
    public func linkRate(only: Set<Int>? = nil) -> Int? {
        let ticks = cadences.indices.compactMap { i -> Int? in
            if let only, !only.contains(i) { return nil }
            if case .everyTicks(let n) = cadences[i] { return max(n, 1) }
            return nil
        }
        guard !ticks.isEmpty else { return nil }
        let step = [24, 12, 8, 6, 4, 3, 2, 1].first { d in ticks.allSatisfy { $0 % d == 0 } } ?? 1
        return Self.ticksPerSecond / step
    }

    /// The indices of the layers to redraw at `t`. With `only`, just those
    /// layers move and the rest are due as in still, as in the alarm. An
    /// invalidated layer is due whatever moves.
    public func layersDue(at t: TimeInterval, moving: Bool, only: Set<Int>? = nil) -> [Int] {
        let now = tick(at: t)
        return cadences.indices.filter { i in
            if invalid[i] { return true }
            guard case .everyTicks(let n) = cadences[i], let last = lastDrawnTick[i] else { return false }
            let period = period(n, moving: moving && only?.contains(i) != false)
            return now / period > last / period
        }
    }

    /// The layers to look at t: the due ones and, whenever any layer is due, every on-change layer with them, so
    /// that its revision can say whether it changed (a plates layer's palette steps with the day, an item shows or
    /// goes as the man comes to its place). Moving, that is every due tick; still, once a minute. An on-change layer
    /// is drawn only when its revision is new, so looking at it costs its revision, never a pass.
    ///
    /// With `only`, the alarm: just those layers move (`layersDue`). The layers in `follows`, whose pixels can change
    /// with the man (a door he opens, the lantern's beam, an item a script shows), are watched with each of his
    /// frames as an on-change layer is: drawn on the tick their revision changes, costing their revision otherwise.
    /// Every other layer, on-change ones too, is looked at as in still, with the layers due once a minute. Without
    /// `only`, `follows` is not used.
    public func layersToLook(
        at t: TimeInterval, moving: Bool, only: Set<Int>? = nil, follows: Set<Int> = []
    ) -> [Int] {
        let due = layersDue(at: t, moving: moving, only: only)
        guard !due.isEmpty else { return [] }
        let dueSet = Set(due)
        // In the alarm the on-change layers wait for a layer due as in still, as they would in still.
        let stillDue = only.map { only in due.contains { !only.contains($0) } } ?? true
        let watched = cadences.indices.filter { i in
            guard !dueSet.contains(i) else { return false }
            if only != nil, follows.contains(i) { return true }
            return cadences[i] == .onChange && stillDue
        }
        return (due + watched).sorted()
    }

    /// The layers were drawn at `t`.
    public mutating func didDraw(_ layers: [Int], at t: TimeInterval) {
        let now = tick(at: t)
        for i in layers where cadences.indices.contains(i) {
            lastDrawnTick[i] = now
            invalid[i] = false
        }
    }

    /// Every layer is redrawn at the next tick.
    public mutating func invalidateAll() {
        invalid = Array(repeating: true, count: cadences.count)
    }

    /// These layers are redrawn at the next tick.
    public mutating func invalidate(_ layers: [Int]) {
        for i in layers where invalid.indices.contains(i) { invalid[i] = true }
    }

    /// In still: when the next once-a-minute redraw falls, or nil when no layer moves.
    public func nextStillRedraw(after t: TimeInterval) -> TimeInterval? {
        let now = tick(at: t)
        let next = cadences.compactMap { cadence -> Int? in
            guard case .everyTicks(let n) = cadence else { return nil }
            let period = period(n, moving: false)
            return (now / period + 1) * period
        }.min()
        return next.map { origin + TimeInterval($0) / TimeInterval(Self.ticksPerSecond) }
    }

    /// The tick number at t, counted from the origin. Every window's schedule
    /// has the engine's origin, so frames that windows draw on the same
    /// display refresh have the same tick.
    public func tick(at t: TimeInterval) -> Int {
        max(0, Int(((t - origin) * TimeInterval(Self.ticksPerSecond)).rounded()))
    }

    private func period(_ n: Int, moving: Bool) -> Int {
        moving ? max(n, 1) : max(n, Self.stillTicks)
    }
}
