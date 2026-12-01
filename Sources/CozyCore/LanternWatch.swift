import Foundation

/// Which layers that read the lantern to look at in an alarm frame.
///
/// In the alarm a layer that reads the lantern but does not otherwise follow the man (Lighthouse's sea, its glow on the
/// lens) would cost a pass a tick as a follower, since it moves with the day too. The lantern itself changes seldom:
/// lit when he gets there or after 15 s, urgent after 120 s, out at the end. So such a layer is looked at only on the
/// tick the view's lantern differs from the last tick's, and then drawn only if its revision changed.
public struct LanternWatch {
    /// The lantern at the last tick; nil before the first.
    private var last: Int??

    public init() {}

    /// The readers to look at this tick, given the view's lantern now (nil when the content has none): every reader
    /// when the lantern differs from the last tick's, or on the first tick, since it may have changed while the scene
    /// stood still; none otherwise. The lantern is noted either way.
    public mutating func readers(_ readers: Set<Int>, lantern: Int?) -> [Int] {
        defer { last = .some(lantern) }
        if let last, last == lantern { return [] }
        return readers.sorted()
    }
}
