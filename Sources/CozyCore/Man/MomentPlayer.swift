import Foundation

/// A moment's frame as he is drawn with it: the moment and which of its frames.
public struct MomentFrame: Hashable, Sendable {
    public var moment: ManMoment
    public var frame: Int

    public init(moment: ManMoment, frame: Int) {
        self.moment = moment
        self.frame = frame
    }
}

/// Plays one moment at a time from its start, each frame held for its hold in `ManSprites.momentHolds`, and shows
/// nothing once the holds are over. Starting another ends the one that plays.
public struct MomentPlayer {
    private var moment: ManMoment?
    private var start: TimeInterval = 0

    public init() {}

    /// A moment has been started and not stopped. Its frames may be over: `frame(at:)` says so.
    public var playing: Bool { moment != nil }

    /// The moment started and not stopped, over or not.
    public var current: ManMoment? { moment }

    public mutating func start(_ m: ManMoment, at t: TimeInterval) {
        moment = m
        start = t.isFinite ? t : 0
    }

    public mutating func stop() {
        moment = nil
    }

    /// The frame at `t`: the first before its start, nil once its holds are over or for a time that is not finite.
    public func frame(at t: TimeInterval) -> MomentFrame? {
        guard let moment, t.isFinite else { return nil }
        let holds = Self.holds(moment)
        var end = start
        for (i, hold) in holds.enumerated() {
            end += hold
            if t < end { return MomentFrame(moment: moment, frame: i) }
        }
        return nil
    }

    /// The seconds a moment lasts.
    public static func length(_ m: ManMoment) -> TimeInterval { holds(m).reduce(0, +) }

    /// The moment's holds, one for each of its frames in the sheet.
    static func holds(_ m: ManMoment) -> [Double] {
        let holds = ManSprites.momentHolds[m.rawValue] ?? []
        return Array(holds.prefix(ManSprites.moment(m).count)).map { $0.isFinite ? max($0, 0) : 0 }
    }
}
