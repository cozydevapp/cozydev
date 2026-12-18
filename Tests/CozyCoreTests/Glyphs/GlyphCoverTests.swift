import Testing

@testable import CozyCore

/// A screen canvas covers the view it is drawn in, at the least whole step, and is cut by its focus; in a terminal
/// window it keeps to the strip, and a strip canvas is laid as it was before forms.
@Suite struct GlyphCoverTests {
    /// The pond's screen canvas: 576 × 376 cells of 3 pt, densities 1 and 1.5, its focus at 0.61, 0.38.
    static func pond(focus: GlyphFocus = GlyphFocus(x: 0.61, y: 0.38)) -> GlyphCanvas {
        GlyphCanvas(columns: 576, rows: 376, anchor: .bottom, densities: [1, 1.5], form: .screen, focus: focus)
    }
    /// The pond's strip canvas.
    static let strip = GlyphCanvas(columns: 128, rows: 400, anchor: .top, densities: [1, 1.5])

    /// The canvas's rectangle in the view's pixels, read from the grid.
    static func canvasPixels(_ g: GlyphGrid, _ canvas: GlyphCanvas) -> (x: Double, y: Double, w: Double, h: Double) {
        let toPixels = g.fit.scale * g.fit.pixelsPerPoint
        let x = (g.left + Double(g.canvasColumn) * g.cellWidth) * toPixels
        let y = (g.top + Double(g.canvasRow) * g.cellHeight) * toPixels
        return (
            x, y, Double(canvas.columns(at: g.fit.density) * g.fit.cellPixels.width),
            Double(canvas.rows(at: g.fit.density) * g.fit.cellPixels.height)
        )
    }

    static func covers(_ g: GlyphGrid, _ canvas: GlyphCanvas, width: Int, height: Int) -> Bool {
        let c = canvasPixels(g, canvas), p = g.fit.pixelsPerPoint, e = 1e-6
        return c.x <= e && c.y <= e && c.x + c.w >= Double(width) * p - e && c.y + c.h >= Double(height) * p - e
    }

    static func whole(_ x: Double) -> Bool { abs(x - x.rounded()) < 1e-6 }

    @Test func theCanvasCoversEachViewOfTheTable() {
        let canvas = Self.pond()
        let table: [(Int, Int, Double, Double)] = [
            (1512, 982, 1, 1), (1728, 1117, 1, 1), (1920, 1080, 7.0 / 6, 1), (2560, 1440, 1.5, 1.5),
            (3440, 1440, 2, 1.5), (756, 982, 1, 1), (756, 874, 5.0 / 6, 1), (420, 280, 2.0 / 3, 1),
        ]
        for (w, h, scale, density) in table {
            let cover = GlyphFit.cover(width: Double(w), height: Double(h), canvas: canvas, pixelsPerPoint: 2)
            #expect(abs(cover.scale - scale) < 1e-9 && cover.density == density, "\(w) × \(h): \(cover)")
            let g = GlyphGrid(width: w, height: h, textRight: nil, inStrip: false, canvas: canvas, pixelsPerPoint: 2)
            #expect(abs(g.fit.scale - scale) < 1e-9 && g.fit.density == density, "\(w) × \(h): \(g.fit)")
            #expect(Self.covers(g, canvas, width: w, height: h), "\(w) × \(h): \(Self.canvasPixels(g, canvas))")
        }
    }

    /// The review of the branch: a denser density whose steps stop short of the ceiling was taken though its canvas no
    /// longer covered, where density 1 would have.
    @Test func aDensityWhoseStepsFallShortOfTheCeilingGivesWayToOneThatCovers() {
        let canvas = GlyphCanvas(
            columns: 160, rows: 100, anchor: .bottom, densities: [1, 2.5], form: .screen, focus: GlyphFocus(x: 0.5, y: 0.5))
        for p in [1.0, 2, 3] {
            let g = GlyphGrid(width: 1920, height: 1080, textRight: nil, inStrip: false, canvas: canvas, pixelsPerPoint: p)
            #expect(Self.covers(g, canvas, width: 1920, height: 1080), "\(p) px/pt: \(g.fit) \(Self.canvasPixels(g, canvas))")
        }
    }

    @Test func theDensityFollowsTheScaleThatIsDrawn() {
        let cover = GlyphFit.cover(width: 2400, height: 1440, canvas: Self.pond(), pixelsPerPoint: 2)
        #expect(cover.scale == 1.5 && cover.density == 1.5)
        #expect(GlyphFit.cover(width: 2400, height: 1440, canvas: Self.pond(), pixelsPerPoint: 2, drawn: 1) == 1.5)
    }

    @Test func theFocusKeepsItsShareOfTheViewInEveryProportion() {
        for (w, h) in [(1920, 1080), (3440, 1440), (756, 982)] {
            let g = GlyphGrid(
                width: w, height: h, textRight: nil, inStrip: false, canvas: Self.pond(), pixelsPerPoint: 2)
            let focus = g.focus ?? GlyphFocus(x: -1000, y: -1000)
            #expect(abs(focus.x - 0.61 * Double(w)) <= 0.5 && abs(focus.y - 0.38 * Double(h)) <= 0.5, "\(w) × \(h)")
        }
    }

    @Test func aCellIsWholePixelsAndTheCropOnWholePixels() {
        for pixels in [1.0, 2, 3] {
            for focus in [GlyphFocus(x: 0, y: 0), GlyphFocus(x: 1, y: 1), GlyphFocus(x: 0.61, y: 0.38)] {
                let canvas = Self.pond(focus: focus)
                for (w, h) in [(1512, 982), (1920, 1080), (2560, 1440), (756, 874), (420, 280)] {
                    let g = GlyphGrid(
                        width: w, height: h, textRight: nil, inStrip: false, canvas: canvas, pixelsPerPoint: pixels)
                    let toPixels = g.fit.scale * pixels
                    #expect(Self.whole(g.left * toPixels) && Self.whole(g.top * toPixels), "\(w) × \(h) at \(pixels)")
                    #expect(Self.whole(g.cellWidth * toPixels) && Self.whole(g.cellHeight * toPixels))
                    #expect(Self.covers(g, canvas, width: w, height: h), "\(w) × \(h) at \(pixels), \(focus)")
                    // The surplus is cut by the focus: its share x left of the view and y above it, to a pixel.
                    let c = Self.canvasPixels(g, canvas)
                    let surplus = (x: c.w - Double(w) * pixels, y: c.h - Double(h) * pixels)
                    #expect(Self.whole(c.x) && Self.whole(c.y))
                    #expect(
                        abs(-c.x - focus.x * surplus.x) <= 0.5 && abs(-c.y - focus.y * surplus.y) <= 0.5,
                        "\(w) × \(h) at \(pixels), \(focus): \(c)")
                }
            }
        }
    }

    @Test func aViewPastTheCeilingIsDrawnAtTheCeilingWithTheCanvasInsideIt() {
        let canvas = Self.pond()
        let g = GlyphGrid(width: 8000, height: 5000, textRight: nil, inStrip: false, canvas: canvas, pixelsPerPoint: 2)
        #expect(g.fit.scale == 4)
        #expect(g.left <= 0 && g.top <= 0)
        #expect(g.left + Double(g.columns) * g.cellWidth >= g.width)
        #expect(g.top + Double(g.rows) * g.cellHeight >= g.height)
        let c = Self.canvasPixels(g, canvas)
        #expect(c.x >= 0 && c.y >= 0 && c.x + c.w <= 16000 && c.y + c.h <= 10000, "\(c)")
    }

    @Test func aScreenCanvasInATerminalKeepsToTheStrip() {
        let screen = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Self.pond(), pixelsPerPoint: 2)
        let strip = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: Self.strip, pixelsPerPoint: 2)
        #expect(screen.sceneLeft == strip.sceneLeft && screen.fade == strip.fade)
        #expect(screen.columns == strip.columns && screen.fit.scale == strip.fit.scale)
        #expect(abs((screen.focus?.x ?? 0) - (960 - 120)) <= 0.5)
    }

    @Test func aScreenCanvasInAWindowWithNoStripDrawsNothing() {
        let g = GlyphGrid(width: 680, height: 600, textRight: 680, canvas: Self.pond(), pixelsPerPoint: 2)
        #expect(g.columns == 0 && g.rows == 0)
    }

    @Test func aPanelDrawsAScreenCanvasAsAStripWithoutAFade() {
        let panel = GlyphGrid(width: 320, height: 876, textRight: nil, canvas: Self.pond(), pixelsPerPoint: 2)
        let strip = GlyphGrid(width: 320, height: 876, textRight: nil, canvas: Self.strip, pixelsPerPoint: 2)
        #expect(panel.fade == 0)
        #expect(panel.fit.scale == strip.fit.scale && panel.fit.scale == 4.0 / 3)
    }

    /// The pond's strip canvas at 2 px/pt, each window's grid as `main` laid it before forms.
    @Test func aStripCanvasIsLaidAsBefore() {
        struct Pinned {
            let width: Int, height: Int, textRight: Double?
            let scale: Double, density: Double, cellPixels: Int, cellWidth: Double, cellHeight: Double
            let gridWidth: Double, gridHeight: Double, fade: Double, columns: Int, rows: Int
            let left: Double, top: Double, sceneLeft: Double, canvasColumn: Int, canvasRow: Int
        }
        let pinned = [
            Pinned(
                width: 960, height: 600, textRight: 720, scale: 1, density: 1, cellPixels: 6, cellWidth: 3,
                cellHeight: 3, gridWidth: 960, gridHeight: 600, fade: 160, columns: 134, rows: 200, left: 558, top: 0,
                sceneLeft: 720, canvasColumn: 6, canvasRow: 0),
            Pinned(
                width: 1512, height: 982, textRight: 1000, scale: 1.5, density: 1.5, cellPixels: 6, cellWidth: 2,
                cellHeight: 2, gridWidth: 1008, gridHeight: 654.6666666666666, fade: 106.66666666666667, columns: 224,
                rows: 328, left: 560, top: 0, sceneLeft: 666.6666666666666, canvasColumn: 32, canvasRow: 0),
            Pinned(
                width: 320, height: 876, textRight: nil, scale: 1.3333333333333333, density: 1, cellPixels: 8,
                cellWidth: 3, cellHeight: 3, gridWidth: 240, gridHeight: 657, fade: 120, columns: 80, rows: 219,
                left: 0, top: 0, sceneLeft: 0, canvasColumn: -48, canvasRow: 0),
        ]
        for p in pinned {
            let g = GlyphGrid(
                width: p.width, height: p.height, textRight: p.textRight, canvas: Self.strip, pixelsPerPoint: 2)
            #expect(g.fit.scale == p.scale && g.fit.density == p.density, "\(p.width) × \(p.height)")
            #expect(g.fit.cellPixels == GlyphCellSize(width: p.cellPixels, height: p.cellPixels))
            #expect(g.cellWidth == p.cellWidth && g.cellHeight == p.cellHeight)
            #expect(g.width == p.gridWidth && g.height == p.gridHeight && g.fade == p.fade)
            #expect(g.columns == p.columns && g.rows == p.rows, "\(p.width) × \(p.height)")
            #expect(g.left == p.left && g.top == p.top && g.sceneLeft == p.sceneLeft, "\(p.width) × \(p.height)")
            #expect(g.canvasColumn == p.canvasColumn && g.canvasRow == p.canvasRow, "\(p.width) × \(p.height)")
            #expect(g.focus == nil)
            // A strip canvas does not read whether the view is a strip.
            let outside = GlyphGrid(
                width: p.width, height: p.height, textRight: p.textRight, inStrip: false, canvas: Self.strip,
                pixelsPerPoint: 2)
            #expect(outside == g)
        }
    }
}
