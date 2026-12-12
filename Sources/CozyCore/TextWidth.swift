import CoreGraphics
import Foundation

/// How wide the terminal's text may be, so that the scene keeps room on the
/// right. The text area is the narrowest of three:
/// the window; `maxColumns` columns (120 by default), which leaves a wide
/// window's or a full screen's right part to the scene; and the window less
/// `sceneGap` points (240 by default, solar-clawd's stage strip), which
/// leaves a window of 960 points 85 columns, as solar-clawd's gap did. The
/// gap never leaves fewer than `minColumns` (80) columns, so a small window
/// gives up its gap before its text [mine]. A zero in either setting turns
/// that limit off.
///
/// The text area is the terminal view itself, made narrower; Ghostty's own
/// padding (`window-padding-x`) lies inside it as before. Plan 7's settings
/// window exposes the two settings; a window reads them when it lays out.
public struct TextWidth: Equatable, Sendable {
    public static let columnsKey = "textColumns"
    public static let gapKey = "sceneGap"
    public static let defaultColumns = 120
    public static let defaultGap: CGFloat = 240
    public static let minColumns = 80

    public var maxColumns: Int
    public var sceneGap: CGFloat

    public init(maxColumns: Int = defaultColumns, sceneGap: CGFloat = defaultGap) {
        self.maxColumns = max(maxColumns, 0)
        self.sceneGap = max(sceneGap, 0)
    }

    /// The settings as the `textColumns` and `sceneGap` defaults give them,
    /// each its default when unset.
    public static func current(_ defaults: UserDefaults = .standard) -> TextWidth {
        let columns = defaults.object(forKey: columnsKey) == nil ? defaultColumns : defaults.integer(forKey: columnsKey)
        let gap = defaults.object(forKey: gapKey) == nil ? defaultGap : CGFloat(defaults.double(forKey: gapKey))
        return TextWidth(maxColumns: columns, sceneGap: gap)
    }

    /// How many times `sceneGap` a scene `sceneHeight` points high is given: its height over 600 (the height the
    /// setting is for), taken down to a whole sixth, and held to 1...4. 1 for a height that is not finite.
    public static func gapFactor(sceneHeight: CGFloat) -> CGFloat {
        guard sceneHeight.isFinite else { return 1 }
        let sixths = (sceneHeight / 100).rounded(.down)
        return min(max(sixths / 6, 1), 4)
    }

    /// The text area's width in a window `available` points wide, for cells
    /// `cell` points wide. `padding` is what the terminal keeps beside its
    /// columns, left and right together: Ghostty's padding and the part of a
    /// cell left over, measured from the terminal as it stands. Without a
    /// cell width yet (no terminal laid out), the text takes the window.
    ///
    /// With `sceneHeight`, the scene's height in points (a glyph theme's, which grows with its window), the gap is
    /// `sceneGap` times `gapFactor(sceneHeight:)`, so the room for the scene grows with the scene as the text stays
    /// between `minColumns` and `maxColumns`. Without one, the gap is `sceneGap` as it always was.
    public func width(available: CGFloat, cell: CGFloat, padding: CGFloat, sceneHeight: CGFloat? = nil) -> CGFloat {
        guard cell > 0, available > 0 else { return max(available, 0) }
        let sceneGap = sceneHeight.map { self.sceneGap * Self.gapFactor(sceneHeight: $0) } ?? self.sceneGap
        var width = available
        if maxColumns > 0 {
            width = min(width, padding + CGFloat(maxColumns) * cell)
        }
        if sceneGap > 0 {
            let floor = padding + CGFloat(Self.minColumns) * cell
            width = min(width, max(available - sceneGap, floor))
        }
        return width.rounded(.down)
    }
}
