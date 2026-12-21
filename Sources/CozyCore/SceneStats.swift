import Foundation

/// One window's scene, a second at a time, as one JSON line per second:
/// how many frames it drew, what they cost the GPU, and how evenly they
/// reached the screen. Written to `COZYDEV_SCENE_STATS` and read by
/// `scripts/scenestats.py`.
///
/// Present intervals are between consecutive presented times. The last
/// present of a second carries into the next one, so a hitch that straddles
/// the boundary is not lost, but only into the very next second: a still
/// window's frames a minute apart are not one long hitch.
public struct SceneStats {
    private let window: Int
    private var frames = 0
    private var gpuSumMs = 0.0
    private var gpuMaxMs = 0.0
    private var dropped = 0
    private var presents: [TimeInterval] = []
    /// The last present of the second before, if it had one.
    private var carried: TimeInterval?
    /// The second's timed passes, given by `timed`.
    private var passes: [Pass] = []
    /// The second's ticks that looked at due layers: those whose revisions all stood, and those that changed or
    /// were turned away while a frame was in the air.
    private var restedTicks = 0
    private var changedTicks = 0
    /// When the second before ended, the last moving tick of this second, and the longest this second went without
    /// one: a second is told as resting only when its moving ticks cover it, so a stalled main thread is not rest.
    private var opened: TimeInterval?
    private var lastLook: TimeInterval?
    private var widestGap: TimeInterval = 0

    /// The seconds between two moving ticks the link is set to, nil while it is paused with no layer to move (`pace`);
    /// 0, held to `restingGap` alone, until the view says.
    private var period: TimeInterval? = 0

    /// The longest a moving second may go without a tick, at its start, between two or at its end, and still be
    /// told as resting, at a link of four ticks a second or more; a slower link is given one and a half of its periods.
    public static let restingGap: TimeInterval = 0.25

    public init(window: Int) {
        self.window = window
    }

    /// A pass timed apart over the second (the developer view's lines): its key in the line, the mean GPU ms of a
    /// timed one, nil when none ran, and how many were timed.
    public struct Pass: Equatable, Sendable {
        public var key: String
        public var ms: Double?
        public var count: Int

        public init(key: String, ms: Double?, count: Int) {
            self.key = key
            self.ms = ms
            self.count = count
        }
    }

    /// The second's timed passes, written into its line by `close` after the others' keys, each that ran as
    /// `<key>_ms` (its mean) and `<key>_n` (how many were timed); a pass that did not run is left out.
    public mutating func timed(_ passes: [Pass]) { self.passes = passes }

    /// One finished command buffer and its GPU time.
    public mutating func frame(gpuMs: Double) {
        frames += 1
        gpuSumMs += gpuMs
        gpuMaxMs = max(gpuMaxMs, gpuMs)
    }

    /// The pace the view's link moves at: `period` seconds between ticks, or nil while it is paused because no layer
    /// moves, when the one look at the change is all there is and is not held to cover the second. Kept across seconds.
    public mutating func pace(_ period: TimeInterval?) { self.period = period }

    /// A moving tick at t, in the seconds `close` is given, whether or not it had a layer due.
    public mutating func looked(at t: TimeInterval) {
        widestGap = max(widestGap, t - (lastLook ?? opened ?? t))
        lastLook = t
    }

    /// A tick that looked at its due layers and found every revision as it stood: the scene rested by choice.
    public mutating func rested() { restedTicks += 1 }

    /// A tick whose due layers changed, or that was turned away while a frame was in the air.
    public mutating func changed() { changedTicks += 1 }

    /// A drawable's presentedTime; 0 counts as dropped.
    public mutating func presented(at t: TimeInterval) {
        if t == 0 {
            dropped += 1
        } else {
            presents.append(t)
        }
    }

    /// The JSON line for the second that ended at t, and a fresh second. A moving second is told as `resting` only
    /// when it is proven: it drew no frame, every tick that looked at its due layers found their revisions as they
    /// stood (a tick turned away while a frame was in the air counts as changed), and its moving ticks cover the
    /// second with no gap over `restingGap` or one and a half of the link's periods (a paused link's one look stands). A second with no such tick, with one that changed, or with a stall
    /// keeps the motion given, so a starved scene is never told as resting.
    public mutating func close(at t: TimeInterval, motion given: String, level: String) -> String {
        let gap = max(Self.restingGap, (period ?? 0) * 1.5)
        let paused = period == nil && lastLook != nil
        let covered = paused || (lastLook.map { widestGap <= gap && t - $0 <= gap } ?? false)
        let proven = frames == 0 && restedTicks > 0 && changedTicks == 0 && covered
        let motion = proven && given.hasPrefix("moving") ? "resting" : given
        // Sorted with the carried time, so a late present never gives a negative interval.
        let times = ((carried.map { [$0] } ?? []) + presents).sorted()
        let intervals = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }.sorted()

        let fields: [(String, String)] = [
            ("t", Self.number(t)),
            ("window", String(window)),
            ("frames", String(frames)),
            ("dropped", String(dropped)),
            ("gpu_ms", Self.number(gpuSumMs)),
            ("gpu_max_ms", Self.number(gpuMaxMs)),
            ("present_p50_ms", Self.number(Self.nearestRank(50, of: intervals))),
            ("present_p95_ms", Self.number(Self.nearestRank(95, of: intervals))),
            ("present_max_ms", Self.number(intervals.last)),
            ("motion", Self.string(motion)),
            ("level", Self.string(level)),
        ] + passes.flatMap { pass -> [(String, String)] in
            guard let ms = pass.ms, ms.isFinite else { return [] }
            return [("\(pass.key)_ms", Self.number(ms)), ("\(pass.key)_n", String(max(pass.count, 0)))]
        }

        carried = presents.max()
        frames = 0
        gpuSumMs = 0
        gpuMaxMs = 0
        dropped = 0
        presents = []
        passes = []
        restedTicks = 0
        changedTicks = 0
        opened = t
        lastLook = nil
        widestGap = 0
        return "{" + fields.map { "\"\($0.0)\":\($0.1)" }.joined(separator: ",") + "}"
    }

    /// The smallest value with at least p percent of the values at or below it.
    private static func nearestRank(_ p: Double, of sorted: [Double]) -> Double? {
        guard !sorted.isEmpty else { return nil }
        let rank = Int((p / 100 * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }

    private static func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "null" }
        return String(format: "%.3f", value)
    }

    /// The names the engine passes are plain words; quotes and backslashes
    /// are escaped all the same.
    private static func string(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
