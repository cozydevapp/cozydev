import Foundation

/// Where a glyph theme's grid of cells lies in a window, for a fit. A strip canvas's grid is counted from the right
/// edge and from the canvas's vertical anchor, so a motif keeps its distance to the edge it is anchored to. A screen
/// canvas's grid follows the canvas, which is laid round its focus: over the whole view it covers, or in a terminal
/// window's strip. Everything but the window's own size in screen points (`fit` turns them into the theme's) and the
/// focus is in the theme's points and the drawn density's cells, and every edge lies on a whole pixel.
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
    /// The canvas's right edge in the view's theme points, from its left edge: a strip canvas's is the view's right
    /// edge, `width` itself; a screen canvas's is where its last column ends. Free marks and clouds are placed from it.
    public let canvasRight: Double
    /// Where a screen canvas's focus stands, in the view's screen points from its left and its top; nil for a strip
    /// canvas and where no cell is drawn.
    public let focus: GlyphFocus?

    /// The grid the window asks for on a screen of `pixelsPerPoint`. In a strip (`inStrip`, and always for a strip
    /// canvas) it is the fit of `GlyphFit.desired`, in the density `GlyphFit.density` chooses from the canvas's; a
    /// screen canvas outside a strip takes the scale and density `GlyphFit.cover` gives it. `drawn` holds the density
    /// while another is the one drawn. The scale is stepped where the canvas's tone cell is whole pixels.
    public init(
        width: Int, height: Int, textRight: Double?, inStrip: Bool = true, canvas: GlyphCanvas, pixelsPerPoint: Double,
        drawn: Double? = nil
    ) {
        let fit: GlyphFit
        if canvas.form == .screen && !inStrip {
            let w = Double(width), h = Double(height)
            let cover: (scale: Double, density: Double)
            if let drawn {
                let scale = GlyphFit.cover(
                    width: w, height: h, canvas: canvas, pixelsPerPoint: pixelsPerPoint, drawn: drawn)
                cover = (scale, drawn)
            } else {
                cover = GlyphFit.cover(width: w, height: h, canvas: canvas, pixelsPerPoint: pixelsPerPoint)
            }
            fit = GlyphFit(
                desired: cover.scale, cell: canvas.cell, density: cover.density, pixelsPerPoint: pixelsPerPoint,
                tone: canvas.drawnTone)
        } else {
            let desired = GlyphFit.desired(width: Double(width), height: Double(height), textRight: textRight)
            let density = drawn ?? GlyphFit.density(desired: desired, of: canvas.densities)
            fit = GlyphFit(
                desired: desired, cell: canvas.cell, density: density, pixelsPerPoint: pixelsPerPoint,
                tone: canvas.drawnTone)
        }
        self.init(width: width, height: height, textRight: textRight, inStrip: inStrip, canvas: canvas, fit: fit)
    }

    /// The grid of a window `width` × `height` screen points, for `fit`; `inStrip` is read only for a screen canvas.
    public init(
        width: Int, height: Int, textRight: Double?, inStrip: Bool = true, canvas: GlyphCanvas, fit: GlyphFit
    ) {
        if canvas.form == .screen {
            self.init(screen: canvas, width: width, height: height, textRight: textRight, inStrip: inStrip, fit: fit)
        } else {
            self.init(strip: canvas, width: width, height: height, textRight: textRight, fit: fit)
        }
    }

    /// A strip canvas's grid: the scene's area right of the text, at most `widest`, and the fade left of it.
    private init(strip canvas: GlyphCanvas, width: Int, height: Int, textRight: Double?, fit: GlyphFit) {
        focus = nil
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
        canvasRight = self.width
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

    /// A screen canvas's grid. Outside a strip the whole view is the scene: of the canvas's surplus over the view the
    /// share `focus.x` lies left of it and `focus.y` above it, so the focus stands at the same share of the view as of
    /// the canvas; where the canvas does not reach (past the ceiling) the same rule centres it, and the cells go on
    /// past it. In a strip the scene, its widest and the fade are a strip canvas's (no fade without text), and the
    /// focus stands mid-core, 120 of the theme's points from the right edge, at its share of the height, the canvas
    /// held so that its edge stays out of the scene's area while it is wide enough. The canvas's edges lie on whole
    /// pixels and the grid's cells on the canvas's.
    private init(
        screen canvas: GlyphCanvas, width: Int, height: Int, textRight: Double?, inStrip: Bool, fit: GlyphFit
    ) {
        self.fit = fit
        let scale = fit.scale, pixels = fit.pixelsPerPoint
        let cellX = Double(fit.cellPixels.width), cellY = Double(fit.cellPixels.height)
        let pixel = 1 / (scale * pixels)
        cellWidth = Double(fit.cell.width) / fit.density
        cellHeight = Double(fit.cell.height) / fit.density

        let w = Double(max(0, width)), h = Double(max(0, height))
        self.width = w / scale
        self.height = h / scale
        let viewX = w * pixels, viewY = h * pixels
        // The canvas in the view's pixels, and its focus as shares; one that is not a number stands in the middle.
        let canvasX = Double(canvas.columns(at: fit.density)) * cellX
        let canvasY = Double(canvas.rows(at: fit.density)) * cellY
        func share(_ x: Double?) -> Double { x.map { $0.isNaN ? 0.5 : min(max($0, 0), 1) } ?? 0.5 }
        let focusX = share(canvas.focus?.x), focusY = share(canvas.focus?.y)

        // The canvas's left edge in the view's pixels, and where the drawn cells begin.
        let x0: Double, from: Double
        if inStrip {
            let edge = textRight.map { $0.isNaN ? w : min(max($0, 0), w) } ?? 0
            let sceneWidth = min(w - edge, max(GlyphGrid.widest, GlyphGrid.core.width * scale))
            let fadeWidth = textRight == nil ? 0 : GlyphGrid.fade
            fade = fadeWidth / scale
            sceneLeft = (w - sceneWidth) / scale
            guard sceneWidth > 0, h > 0 else {
                (columns, rows, left, top, canvasColumn, canvasRow, focus) = (0, 0, w / scale, 0, 0, 0, nil)
                canvasRight = w / scale
                return
            }
            from = max(0, w - sceneWidth - fadeWidth) * pixels
            let sceneStart = ((w - sceneWidth) * pixels).rounded(.down)
            var x = (viewX - GlyphGrid.core.width / 2 * scale * pixels - focusX * canvasX).rounded()
            if canvasX >= viewX - sceneStart { x = min(max(x, viewX - canvasX), sceneStart) }
            x0 = x
        } else {
            fade = 0
            sceneLeft = 0
            guard w > 0, h > 0 else {
                (columns, rows, left, top, canvasColumn, canvasRow, focus) = (0, 0, 0, 0, 0, 0, nil)
                canvasRight = w / scale
                return
            }
            from = 0
            x0 = -(focusX * (canvasX - viewX)).rounded()
        }
        let y0 = -(focusY * (canvasY - viewY)).rounded()

        // The grid's first column and row are the canvas's cells at the first edge drawn, or before the canvas.
        let firstColumn = ((from - x0) / cellX).rounded(.down), firstRow = ((0 - y0) / cellY).rounded(.down)
        let leftPixels = x0 + firstColumn * cellX, topPixels = y0 + firstRow * cellY
        columns = Int(((viewX - leftPixels) / cellX).rounded(.up))
        rows = Int(((viewY - topPixels) / cellY).rounded(.up))
        left = leftPixels * pixel
        top = topPixels * pixel
        canvasColumn = -Int(firstColumn)
        canvasRow = -Int(firstRow)
        canvasRight = left + Double(canvasColumn + canvas.columns(at: fit.density)) * cellWidth
        focus = GlyphFocus(x: (x0 + focusX * canvasX) / pixels, y: (y0 + focusY * canvasY) / pixels)
    }
}
