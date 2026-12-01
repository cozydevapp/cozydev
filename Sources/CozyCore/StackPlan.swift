import Foundation

/// What the compositor stacks each frame, and when it keeps a composite of the layers that stand still.
///
/// A layer is stacked once it has been drawn, unless its last draw was blank: a layer that draws nothing is never
/// stacked, stops being stacked on the frame it is drawn blank, and is stacked again on the frame it is drawn with
/// something. A layer not drawn since the plan was made or invalidated holds undefined bytes and is not stacked
/// either.
///
/// The cache. Premultiplied source-over is associative, so stacking the layers under some layer into a texture of
/// their own and stacking the rest over a copy of it gives what stacking every layer gives. It gives the same
/// bytes, too, when the cache has the target's pixel format and is composed onto the same clear colour in the
/// same order: after those layers the target would hold exactly the bytes the cache holds.
///
/// The split is the lowest moving layer, and the cache holds the layers under it that are stacked. A layer is
/// moving when it was redrawn within the last second (`window` ticks) and redraws more often than every
/// `slowTicks`: by the gap between its last two redraws, or, before it has one (or when that gap is older than
/// `staleTicks`), by its cadence. Until a layer has been redrawn since the plan was invalidated, it counts as
/// moving for a second when it is stacked and its cadence is fast. So a slow layer under the split, such as a sky
/// redrawn every 10 s or stars once a second, does not lower the split when it is redrawn: the cache is rebuilt in
/// place with it, one pass of the cached layers. The cache is also rebuilt when the split moves: down, when a
/// layer under it starts moving, and up, once the lowest moving layer has stood still for a second.
///
/// It is only used when it holds at least `leastCached` layers, since copying it costs one layer's pass, and only
/// while frames come at least once a second: a still image, drawn about once a minute, would rebuild it each time
/// and never use it. The frame after `invalidate()` (a resize, the guard's level, a change of look) redraws every
/// layer, which says nothing about what moves: those draws do not count as redraws, and that frame builds no cache.
public struct StackPlan {
    public struct Frame: Equatable, Sendable {
        /// The layers to compose into the cache, in order onto the clear colour, before the frame; nil keeps the
        /// cache as it is.
        public var rebuild: [Int]?
        /// Whether the frame starts from a copy of the cache rather than from the clear colour.
        public var fromCache: Bool
        /// The layers stacked onto that start, in order.
        public var stacked: [Int]

        public init(rebuild: [Int]?, fromCache: Bool, stacked: [Int]) {
            self.rebuild = rebuild
            self.fromCache = fromCache
            self.stacked = stacked
        }
    }

    /// A layer not redrawn within this many ticks stands still.
    public static let window = FrameSchedule.ticksPerSecond
    /// A layer redrawn this many ticks apart or more, twice a second or less, is slow: its redraws rebuild the
    /// cache in place.
    public static let slowTicks = 12
    /// A gap between redraws this long says nothing about how often the layer moves now.
    public static let staleTicks = 10 * FrameSchedule.ticksPerSecond
    /// The fewest layers worth a cache.
    public static let leastCached = 2

    /// Each layer's cadence in ticks; nil for a layer drawn on change only.
    private let cadences: [Int?]
    /// Each layer's last draw: nil when not drawn since the plan was made or invalidated, else whether it drew
    /// something.
    private var shows: [Bool?]
    /// The tick each layer was last redrawn on, and the ticks between its last two redraws.
    private var lastDrawn: [Int?]
    private var gaps: [Int?]
    /// The layers under this index are in the cache; nil when there is no cache.
    public private(set) var cachedBelow: Int?
    private var lastFrame: Int?
    private var fresh = true
    /// The tick of the frame after the last invalidation.
    private var freshAt: Int?

    public init(cadences: [LayerCadence]) {
        self.cadences = cadences.map { cadence in
            if case .everyTicks(let n) = cadence { return max(n, 1) }
            return nil
        }
        shows = Array(repeating: nil, count: cadences.count)
        lastDrawn = Array(repeating: nil, count: cadences.count)
        gaps = Array(repeating: nil, count: cadences.count)
    }

    public var count: Int { shows.count }

    /// The frame at `tick`, in which `drawn` were redrawn, each blank or not.
    public mutating func frame(drawn: [(layer: Int, blank: Bool)], tick: Int) -> Frame {
        let wasFresh = fresh
        for (layer, blank) in drawn where shows.indices.contains(layer) {
            shows[layer] = !blank
            guard !wasFresh else { continue }
            if let last = lastDrawn[layer], last != tick { gaps[layer] = tick - last }
            lastDrawn[layer] = tick
        }
        let moving = !wasFresh && lastFrame.map { tick - $0 < Self.window } == true
        if wasFresh { freshAt = tick }
        fresh = false
        lastFrame = tick

        let stacked = shows.indices.filter { shows[$0] == true }
        let split = shows.indices.first { isMoving($0, at: tick) } ?? count
        let below = stacked.filter { $0 < split }
        guard moving, below.count >= Self.leastCached else {
            cachedBelow = nil
            return Frame(rebuild: nil, fromCache: false, stacked: stacked)
        }
        // A slow layer under the split redrawn now is in the cache: it is rebuilt in place.
        let changedBelow = drawn.contains { $0.layer < split && shows.indices.contains($0.layer) }
        let rebuild = cachedBelow == split && !changedBelow ? nil : below
        cachedBelow = split
        return Frame(rebuild: rebuild, fromCache: true, stacked: stacked.filter { $0 >= split })
    }

    /// Whether the layer counts as moving at `tick`.
    private func isMoving(_ layer: Int, at tick: Int) -> Bool {
        let cadence = cadences[layer] ?? Int.max
        guard let last = lastDrawn[layer] else {
            // Not redrawn since the invalidation: it may move, if it shows and its cadence is fast, for a second.
            guard shows[layer] == true, let freshAt, tick - freshAt < Self.window else { return false }
            return cadence < Self.slowTicks
        }
        guard tick - last < Self.window else { return false }
        if let gap = gaps[layer], gap < Self.staleTicks { return gap < Self.slowTicks }
        return cadence < Self.slowTicks
    }

    /// Every layer is redrawn before it is stacked again, and the next frame builds no cache: after a change of
    /// size, of the guard's level or of look.
    public mutating func invalidate() {
        self = StackPlan(cadences: cadences.map { $0.map(LayerCadence.everyTicks) ?? .onChange })
    }

    /// The cache is rebuilt before it is used again: after a frame that did not complete, which may have left it
    /// half written.
    public mutating func dropCache() {
        cachedBelow = nil
    }
}
