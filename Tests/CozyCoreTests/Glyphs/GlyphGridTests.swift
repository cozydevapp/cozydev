import Testing

@testable import CozyCore

@Suite struct GlyphGridTests {
    let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: .top)
    @Test func aMotifKeepsItsDistanceToTheRightEdgeWhenTheWindowWidens() {
        let a = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: canvas, fit: GlyphFit(desired: 1))
        let b = GlyphGrid(width: 1200, height: 600, textRight: 960, canvas: canvas, fit: GlyphFit(desired: 1))
        func right(_ g: GlyphGrid, _ w: Double) -> Double { w - (g.left + Double(g.canvasColumn + 80) * 3) }
        #expect(right(a, 960) == 0 && right(b, 1200) == 0)
    }
    @Test func aBottomAnchoredCanvasKeepsItsDistanceToTheBottomWhenTheWindowGrowsTaller() {
        let low = GlyphCanvas(columns: 80, rows: 100, anchor: .bottom)
        for h in [600, 601, 982] {
            let g = GlyphGrid(width: 960, height: h, textRight: 720, canvas: low, fit: GlyphFit(desired: 1))
            #expect(g.top + Double(g.canvasRow + 100) * 3 == Double(h))
        }
    }
    @Test func aMiddleAnchoredCanvasStaysCentredWhenTheWindowGrowsTaller() {
        let mid = GlyphCanvas(columns: 80, rows: 100, anchor: .middle)
        for h in [600, 900] {
            let g = GlyphGrid(width: 960, height: h, textRight: 720, canvas: mid, fit: GlyphFit(desired: 1))
            #expect(g.top + Double(g.canvasRow + 50) * 3 == Double(h / 2))
        }
    }
    @Test func noCellLiesLeftOfTheFade() {
        let g = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: canvas, fit: GlyphFit(desired: 1))
        #expect(g.left >= 720 - 160 - 3)
    }
    @Test func aVeryWideStripStopsAtItsWidestAndTheFadeLiesInTheStrip() {
        let g = GlyphGrid(width: 2560, height: 1440, textRight: 1000, canvas: canvas, fit: GlyphFit(desired: 1))
        #expect(g.sceneLeft == 2560 - 512)
        #expect(g.left >= 2560 - 512 - 160 - 3)
    }
    @Test func aStripsCanvasEndsAtTheViewsRightEdge() {
        for w in [700, 960, 2560] {
            let g = GlyphGrid(
                width: w, height: 600, textRight: Double(w) * 0.75, canvas: canvas, fit: GlyphFit(desired: 1.5))
            #expect(g.canvasRight == g.width, "a window \(w) pt wide")
        }
    }
    @Test func aScreenCanvasEndsWhereItsLastColumnDoes() throws {
        // 480 × 270 cells of 4 pt, 1 920 × 1 080 pt, round a focus at its middle, over a smaller view: half the canvas
        // stands right of the focus.
        let screen = GlyphCanvas(
            columns: 480, rows: 270, anchor: .bottom, cell: GlyphCellSize(width: 4, height: 4), densities: [1],
            form: .screen, focus: GlyphFocus(x: 0.5, y: 0.5))
        let g = GlyphGrid(width: 1440, height: 900, textRight: nil, inStrip: false, canvas: screen, pixelsPerPoint: 2)
        let focus = try #require(g.focus)
        #expect(g.canvasRight > g.width, "the canvas reaches past the view's right edge")
        #expect(abs(g.canvasRight * g.fit.scale - (focus.x + 960 * g.fit.scale)) < 1e-9)
    }
    @Test func aWindowWithNoStripHasNoCells() {
        let g = GlyphGrid(width: 600, height: 400, textRight: 600, canvas: canvas, fit: GlyphFit(desired: 1))
        #expect(g.columns == 0)
    }

    // MARK: The grid at the window's own fit

    /// Every grid of the windows, cells, screens and lists, with the window, cell, screen and list it was made of.
    static func grids(
        anchor: GlyphCanvas.Anchor = .top, drawnOther: Bool = false,
        _ body: (GlyphGrid, FitCases.Window, GlyphCanvas, Double) -> Void
    ) {
        for cell in FitCases.cells {
            for screen in FitCases.screens {
                for list in FitCases.lists {
                    let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: anchor, cell: cell, densities: list)
                    for w in FitCases.windows {
                        let wanted = GlyphGrid(
                            width: w.width, height: w.height, textRight: w.textRight, canvas: canvas,
                            pixelsPerPoint: screen)
                        guard drawnOther else {
                            body(wanted, w, canvas, screen)
                            continue
                        }
                        for drawn in list where drawn != wanted.fit.density {
                            let g = GlyphGrid(
                                width: w.width, height: w.height, textRight: w.textRight, canvas: canvas,
                                pixelsPerPoint: screen, drawn: drawn)
                            #expect(g.fit.density == drawn)
                            body(g, w, canvas, screen)
                        }
                    }
                }
            }
        }
    }

    /// That a grid's cells and edges are whole pixels on its screen.
    static func expectWholePixels(_ g: GlyphGrid, _ w: FitCases.Window, _ canvas: GlyphCanvas, _ screen: Double) {
        let s = g.fit.scale
        #expect(
            abs(g.cellWidth - Double(canvas.cell.width) / g.fit.density) < 1e-9
                && abs(g.cellHeight - Double(canvas.cell.height) / g.fit.density) < 1e-9,
            "\(w) d \(g.fit.density): a cell of \(g.cellWidth) × \(g.cellHeight) theme points for \(canvas.cell)")
        let x = g.cellWidth * s * screen, y = g.cellHeight * s * screen
        #expect(
            FitCases.whole(x) && FitCases.whole(y) && Int(x.rounded()) == g.fit.cellPixels.width
                && Int(y.rounded()) == g.fit.cellPixels.height,
            "\(w) d \(g.fit.density) @\(screen)x scale \(s): a cell of \(x) × \(y) px, \(g.fit.cellPixels)")
        #expect(
            FitCases.whole(g.left * s * screen) && FitCases.whole(g.top * s * screen),
            "\(w) d \(g.fit.density) @\(screen)x scale \(s): left \(g.left * s * screen) px, top \(g.top * s * screen) px")
    }

    @Test func theCoreLiesWhollyInTheStripAndTheHeight() {
        Self.grids { g, w, canvas, screen in
            let s = g.fit.scale
            let floor = GlyphFit.floor(cell: canvas.cell, density: g.fit.density, pixelsPerPoint: screen)
            guard s > floor + FitCases.eps else { return }
            #expect(
                GlyphGrid.core.width * s <= FitCases.strip(w) + FitCases.eps
                    && GlyphGrid.core.height * s <= Double(w.height) + FitCases.eps,
                "\(w) \(canvas.cell) d \(g.fit.density) @\(screen)x: scale \(s)")
        }
    }

    @Test func aCellIsWholePixelsOnEveryScreen() {
        Self.grids { g, w, canvas, screen in Self.expectWholePixels(g, w, canvas, screen) }
    }

    @Test func aDensityDrawnWhileAnotherIsWantedStillHasWholePixels() {
        Self.grids(drawnOther: true) { g, w, canvas, screen in Self.expectWholePixels(g, w, canvas, screen) }
    }

    @Test func aMotifKeepsItsPlaceAgainstTheRightEdgeAndItsAnchor() {
        for anchor in [GlyphCanvas.Anchor.top, .bottom, .middle] {
            Self.grids(anchor: anchor) { g, w, canvas, screen in
                guard g.columns > 0, g.rows > 0 else { return }
                let d = g.fit.density
                let at = "\(anchor) \(w) \(canvas.cell) d \(d) @\(screen)x scale \(g.fit.scale)"
                let right = g.left + Double(g.canvasColumn + canvas.columns(at: d)) * g.cellWidth
                #expect(abs(right - g.width) < 1e-6, "\(at): the canvas's right edge at \(right) of \(g.width)")
                let canvasTop = g.top + Double(g.canvasRow) * g.cellHeight
                switch anchor {
                case .top:
                    #expect(abs(canvasTop) < 1e-6, "\(at): the canvas's top at \(canvasTop)")
                case .bottom:
                    let bottom = canvasTop + Double(canvas.rows(at: d)) * g.cellHeight
                    #expect(abs(bottom - g.height) < 1e-6, "\(at): the canvas's bottom at \(bottom) of \(g.height)")
                case .middle:
                    let middle = canvasTop + Double(canvas.rows(at: d) / 2) * g.cellHeight
                    #expect(
                        abs(middle - g.height / 2) < g.cellHeight, "\(at): the canvas's middle at \(middle) of \(g.height)")
                }
            }
        }
    }

    @Test func underTheFloorTheCanvasIsCutFromTheEdgeFarthestFromItsAnchor() {
        for cell in [GlyphCellSize.standard, GlyphCellSize(width: 2, height: 2), GlyphCellSize(width: 4, height: 6)] {
            for screen in FitCases.screens {
                for anchor in [GlyphCanvas.Anchor.top, .bottom, .middle] {
                    let canvas = GlyphCanvas(columns: 80, rows: 400, anchor: anchor, cell: cell)
                    let g = GlyphGrid(width: 960, height: 300, textRight: 720, canvas: canvas, pixelsPerPoint: screen)
                    let at = "\(anchor) \(cell) @\(screen)x"
                    #expect(g.fit.scale == GlyphFit.floor(cell: cell, density: 1, pixelsPerPoint: screen), "\(at)")
                    // The canvas's rows that lie wholly in the window.
                    let shown = (0..<canvas.rows).filter { r in
                        let y = g.top + Double(g.canvasRow + r) * g.cellHeight
                        return y >= -1e-6 && y + g.cellHeight <= g.height + 1e-6
                    }
                    guard let first = shown.first, let last = shown.last else {
                        Issue.record("\(at): no row shows")
                        continue
                    }
                    #expect(shown.count < canvas.rows, "\(at): nothing is cut")
                    switch anchor {
                    case .top: #expect(first == 0, "\(at): rows from \(first) show")
                    case .bottom: #expect(last == canvas.rows - 1, "\(at): rows to \(last) show")
                    case .middle:
                        #expect(abs(first - (canvas.rows - 1 - last)) <= 1, "\(at): rows \(first)...\(last) show")
                    }
                }
            }
        }
    }

    @Test func theFadeIsAsWideOnTheScreenAtEveryScale() {
        Self.grids { g, w, canvas, screen in
            let at = "\(w) \(canvas.cell) d \(g.fit.density) @\(screen)x scale \(g.fit.scale)"
            #expect(abs(g.fade * g.fit.scale - GlyphGrid.fade) < 1e-6, "\(at): a fade of \(g.fade)")
            guard g.columns > 0 else { return }
            #expect(
                g.left > g.sceneLeft - g.fade - g.cellWidth + 1e-6,
                "\(at): the grid begins at \(g.left), the fade at \(g.sceneLeft - g.fade)")
        }
    }

    @Test func theSceneIsNoWiderThanTheStripAndGrowsOnlyWithTheCore() {
        Self.grids { g, w, canvas, screen in
            guard g.columns > 0 else { return }
            let s = g.fit.scale, strip = FitCases.strip(w)
            let shown = (g.width - g.sceneLeft) * s
            let wanted = strip < GlyphGrid.widest ? strip : max(GlyphGrid.widest, GlyphGrid.core.width * s)
            #expect(
                abs(shown - wanted) < 1e-6,
                "\(w) \(canvas.cell) d \(g.fit.density) @\(screen)x scale \(s): a scene \(shown) wide, not \(wanted)")
        }
    }
}
