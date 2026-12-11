import Foundation

/// Where a glyph theme's grid of 3 pt cells lies in a window: counted from the right edge and from the
/// canvas's vertical anchor, so a motif keeps its distance to the edge it is anchored to.
public struct GlyphGrid: Equatable, Sendable {
    public static let cell = 3.0, widest = 512.0, fade = 160.0, core = (width: 240.0, height: 600.0)

    /// The cells drawn: the scene's area and the fade.
    public let columns: Int, rows: Int
    /// Points from the window's left edge to column 0's left edge.
    public let left: Double
    /// Points from the window's top to row 0's top; negative when a part row sticks out.
    public let top: Double
    /// Where the scene's area begins; the fade is the 160 pt left of it.
    public let sceneLeft: Double
    /// The grid cell of the canvas's top-left cell; may be negative.
    public let canvasColumn: Int, canvasRow: Int

    public init(width: Int, height: Int, textRight: Double?, canvas: GlyphCanvas) {
        let cell = GlyphGrid.cell
        let w = Double(max(0, width)), h = max(0, height)
        let sceneWidth = min(max(0, w - (textRight ?? 0)), GlyphGrid.widest)
        sceneLeft = w - sceneWidth

        if sceneWidth <= 0 {
            columns = 0
        } else {
            let fadeStart = max(0, sceneLeft - GlyphGrid.fade)
            columns = Int(((w - fadeStart) / cell).rounded(.up))
        }
        left = w - Double(columns) * cell
        canvasColumn = columns - canvas.columns

        if columns == 0 || h == 0 {
            rows = 0
            top = 0
            canvasRow = 0
            return
        }
        switch canvas.anchor {
        case .top:
            rows = (h + 2) / 3
            top = 0
            canvasRow = 0
        case .bottom:
            rows = (h + 2) / 3
            top = Double(h) - Double(rows) * cell
            canvasRow = rows - canvas.rows
        case .middle:
            let middle = h / 2
            let above = (middle + 2) / 3, below = (h - middle + 2) / 3
            rows = above + below
            top = Double(middle) - Double(above) * cell
            canvasRow = above - canvas.rows / 2
        }
    }
}
