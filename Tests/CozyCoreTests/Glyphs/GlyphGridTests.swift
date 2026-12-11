import Testing

@testable import CozyCore

@Suite struct GlyphGridTests {
    let canvas = GlyphCanvas(columns: 80, rows: 200, anchor: .top)
    @Test func aMotifKeepsItsDistanceToTheRightEdgeWhenTheWindowWidens() {
        let a = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: canvas)
        let b = GlyphGrid(width: 1200, height: 600, textRight: 960, canvas: canvas)
        func right(_ g: GlyphGrid, _ w: Double) -> Double { w - (g.left + Double(g.canvasColumn + 80) * 3) }
        #expect(right(a, 960) == 0 && right(b, 1200) == 0)
    }
    @Test func aBottomAnchoredCanvasKeepsItsDistanceToTheBottomWhenTheWindowGrowsTaller() {
        let low = GlyphCanvas(columns: 80, rows: 100, anchor: .bottom)
        for h in [600, 601, 982] {
            let g = GlyphGrid(width: 960, height: h, textRight: 720, canvas: low)
            #expect(g.top + Double(g.canvasRow + 100) * 3 == Double(h))
        }
    }
    @Test func aMiddleAnchoredCanvasStaysCentredWhenTheWindowGrowsTaller() {
        let mid = GlyphCanvas(columns: 80, rows: 100, anchor: .middle)
        for h in [600, 900] {
            let g = GlyphGrid(width: 960, height: h, textRight: 720, canvas: mid)
            #expect(g.top + Double(g.canvasRow + 50) * 3 == Double(h / 2))
        }
    }
    @Test func noCellLiesLeftOfTheFade() {
        let g = GlyphGrid(width: 960, height: 600, textRight: 720, canvas: canvas)
        #expect(g.left >= 720 - 160 - 3)
    }
    @Test func aVeryWideStripStopsAtItsWidestAndTheFadeLiesInTheStrip() {
        let g = GlyphGrid(width: 2560, height: 1440, textRight: 1000, canvas: canvas)
        #expect(g.sceneLeft == 2560 - 512)
        #expect(g.left >= 2560 - 512 - 160 - 3)
    }
    @Test func aWindowWithNoStripHasNoCells() {
        let g = GlyphGrid(width: 600, height: 400, textRight: 600, canvas: canvas)
        #expect(g.columns == 0)
    }
}
