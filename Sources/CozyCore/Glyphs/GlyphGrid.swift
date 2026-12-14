import Foundation

/// Where a glyph theme's grid of cells lies in a window, for a fit: counted from the right edge and from the canvas's
/// vertical anchor, so a motif keeps its distance to the edge it is anchored to. Everything but the window's own size
/// in screen points (`fit` turns them into the theme's) is in the theme's points and the drawn density's cells, and
/// every edge lies on a whole pixel.
public struct GlyphGrid: Equatable, Sendable {
    /// The field's unit, 3 of the theme's points.
    public static let unit = 3.0
    /// In the screen's points: the scene's least widest, measured from the right edge, and the fade toward the text.
    public static let widest = 512.0, fade = 160.0
    /// In the theme's points: what a theme must show, nearest its anchor at the right edge.
    public static let core = (width: 240.0, height: 600.0)

    public let fit: GlyphFit
    /// The drawn density's cell, in the theme's points.
    public let cellWidth: Double, cellHeight: Double
    /// The window, in the theme's points.
    public let width: Double, height: Double
    /// The fade toward the text, 160 screen points, in the theme's points.
    public let fade: Double
    /// The cells drawn: the scene's area and the fade.
    public let columns: Int, rows: Int
    /// Theme points from the window's left edge to column 0's left edge.
    public let left: Double
    /// Theme points from the window's top to row 0's top; negative when a part row sticks out.
    public let top: Double
    /// Where the scene's area begins, in theme points; the fade is the `fade` left of it.
    public let sceneLeft: Double
    /// The grid cell of the canvas's top-left cell, in the drawn density's cells; may be negative.
    public let canvasColumn: Int, canvasRow: Int

    /// The grid the window asks for on a screen of `pixelsPerPoint`: the fit of `GlyphFit.desired`, in the density
    /// `GlyphFit.density` chooses from the canvas's, or `drawn` while another density is the one drawn, stepped where
    /// the canvas's tone cell is whole pixels.
    public init(
        width: Int, height: Int, textRight: Double?, canvas: GlyphCanvas, pixelsPerPoint: Double, drawn: Double? = nil
    ) {
        let desired = GlyphFit.desired(width: Double(width), height: Double(height), textRight: textRight)
        let density = drawn ?? GlyphFit.density(desired: desired, of: canvas.densities)
        let fit = GlyphFit(
            desired: desired, cell: canvas.cell, density: density, pixelsPerPoint: pixelsPerPoint, tone: canvas.drawnTone)
        self.init(width: width, height: height, textRight: textRight, canvas: canvas, fit: fit)
    }

    /// The grid of a window `width` × `height` screen points, for `fit`.
    public init(width: Int, height: Int, textRight: Double?, canvas: GlyphCanvas, fit: GlyphFit) {
        self.fit = fit
        let scale = fit.scale, pixels = fit.pixelsPerPoint
        let cellX = Double(fit.cellPixels.width), cellY = Double(fit.cellPixels.height)
        // A pixel in the theme's points.
        let pixel = 1 / (scale * pixels)
        cellWidth = Double(fit.cell.width) / fit.density
        cellHeight = Double(fit.cell.height) / fit.density
        fade = GlyphGrid.fade / scale

        let w = Double(max(0, width)), h = max(0, height)
        self.width = w / scale
        self.height = Double(h) / scale
        // The text's edge within the window; one that is not a number leaves no strip.
        let edge = textRight.map { $0.isNaN ? w : min(max($0, 0), w) } ?? 0
        let strip = w - edge
        // In screen points: at most the widest, or the core's width on the screen when that is wider.
        let sceneWidth = min(strip, max(GlyphGrid.widest, GlyphGrid.core.width * scale))
        sceneLeft = (w - sceneWidth) / scale

        if sceneWidth <= 0 {
            columns = 0
        } else {
            let fadeStart = max(0, w - sceneWidth - GlyphGrid.fade)
            columns = Int(((w - fadeStart) * pixels / cellX).rounded(.up))
        }
        left = (w * pixels - Double(columns) * cellX) * pixel
        canvasColumn = columns - canvas.columns(at: fit.density)

        if columns == 0 || h == 0 {
            rows = 0
            top = 0
            canvasRow = 0
            return
        }
        // Rows and the anchor in whole pixels.
        let tall = Double(h) * pixels
        switch canvas.anchor {
        case .top:
            rows = Int((tall / cellY).rounded(.up))
            top = 0
            canvasRow = 0
        case .bottom:
            rows = Int((tall / cellY).rounded(.up))
            top = (tall - Double(rows) * cellY) * pixel
            canvasRow = rows - canvas.rows(at: fit.density)
        case .middle:
            let middle = Double(h / 2) * pixels
            let above = Int((middle / cellY).rounded(.up)), below = Int(((tall - middle) / cellY).rounded(.up))
            rows = above + below
            top = (middle - Double(above) * cellY) * pixel
            canvasRow = above - canvas.rows(at: fit.density) / 2
        }
    }
}
