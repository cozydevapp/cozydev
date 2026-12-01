import Foundation

/// Where the rain gives way to the text: it falls only right of the text's right edge, thinning out over a short
/// stretch beside it. Lengths are in points from the window's left edge.
public enum RainEdge {
    /// The points right of the text's edge over which the rain thins out.
    public static let fade = 56.0

    /// The share of the rain left at x: 1 with no edge; 0 at and left of it; a smoothstep up to 1 at edge + fade.
    /// A place or an edge that is not a number has no rain.
    public static func kept(atX x: Double, textRight: Double?) -> Double {
        guard x.isFinite else { return 0 }
        guard let edge = textRight else { return 1 }
        guard edge.isFinite else { return 0 }
        let t = min(max((x - edge) / fade, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The first column where rain may fall: nil with no edge (the whole window), else the edge held to 0...width.
    /// An edge between two columns gives the one it lies in, and one that is not a number gives the width: no column.
    public static func left(textRight: Double?, width: Int) -> Int? {
        guard let edge = textRight else { return nil }
        let width = max(width, 0)
        guard edge.isFinite else { return width }
        return Int(min(max(edge.rounded(.down), 0), Double(width)))
    }
}
