import Foundation

/// What of the day's garden a window shows: `up` commits stand grown, and the commits after them up to
/// `rising.to` come up one by one, commit `up + k` (k from 1) from `rising.since + (k - 1) * rising.step`.
/// Every time here is on the scene's clock (`SceneFrame.time`), never a `Date`.
public struct GardenShow: Equatable, Sendable {
    public var up: Int
    public var rising: Rising?
    /// When his gesture began, while it lasts: the sparks' frames count from it. Nil with no conjuring.
    public var sparksSince: TimeInterval?

    public init(up: Int, rising: Rising? = nil, sparksSince: TimeInterval? = nil) {
        self.up = up
        self.rising = rising
        self.sparksSince = sparksSince
    }

    /// The commits that come up after the ones that stand: up to commit `to`, the first from `since` and the
    /// next every `step` after it; `conjured` when he brought them up and they did not come of themselves. Nothing
    /// is drawn by `conjured`: it is what a test or a tool tells the two ways of coming up apart by.
    public struct Rising: Equatable, Sendable {
        public var to: Int
        public var since: TimeInterval
        public var step: TimeInterval
        public var conjured: Bool

        public init(to: Int, since: TimeInterval, step: TimeInterval, conjured: Bool) {
            self.to = to
            self.since = since
            self.step = step
            self.conjured = conjured
        }
    }

    /// A commit in its sprout, and the sprout's frame it is in.
    public struct Sprout: Equatable, Hashable, Sendable {
        public var commit: Int
        public var frame: Int

        public init(commit: Int, frame: Int) {
            self.commit = commit
            self.frame = frame
        }
    }

    /// How many commits have begun to show at `t`, and which of them are in their sprout: the commit and its
    /// sprouting frame (`frameSeconds` each, `frames` of them). Before the rising began only what is up shows,
    /// and at a time that is no number everything does, grown.
    public func state(at t: TimeInterval, frameSeconds: TimeInterval, frames: Int)
        -> (commits: Int, sprouting: [GardenShow.Sprout]) {
        guard let rising, rising.to > up else { return (up, []) }
        let elapsed = t - rising.since
        guard elapsed.isFinite else { return (rising.to, []) }
        guard elapsed >= 0 else { return (up, []) }
        let count = rising.to - up
        // A step that is no time brings them all up together.
        let step = rising.step > 0 ? rising.step : 0
        let begun = step > 0 ? Int(min(elapsed / step, Double(count - 1)).rounded(.down)) + 1 : count
        guard frameSeconds > 0, frames > 0 else { return (up + begun, []) }
        // From the last one begun and back: each one before it is further into its sprout, so the first one
        // that has grown ends the search.
        var sprouting: [Sprout] = []
        for k in stride(from: begun, through: 1, by: -1) {
            // The one that begins on this very tick can come out a hair before its beginning, by the sums'
            // rounding: it is in its first frame.
            let frame = max(0, ((elapsed - Double(k - 1) * step) / frameSeconds).rounded(.down))
            guard frame < Double(frames) else { break }
            sprouting.append(Sprout(commit: up + k, frame: Int(frame)))
        }
        return (up + begun, sprouting.reversed())
    }

    /// When the last of the rising stands grown; nil with nothing rising.
    public func settledAt(frameSeconds: TimeInterval, frames: Int) -> TimeInterval? {
        guard let rising else { return nil }
        let after = Double(max(rising.to - up - 1, 0)) * max(rising.step, 0)
        return rising.since + after + frameSeconds * Double(frames)
    }
}
