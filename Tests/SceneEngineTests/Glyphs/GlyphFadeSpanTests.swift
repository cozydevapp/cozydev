import Testing
import CozyCore
@testable import SceneEngine

/// The review of the branch: a screen form's grid has no fade, and the glow's lit pass weighed its leftmost column by
/// a fade zero points wide, so that column took no light (or a weight of NaN on the canvas's edge).
struct GlyphFadeSpanTests {
    /// `glyphFadeWeight` as the shaders read it (GlyphShared.h).
    static func weight(_ x: Float, _ span: SIMD4<Float>) -> Float {
        let w = (x - span.y) / span.z
        return w.isNaN ? .nan : min(max(w, 0), 1)
    }

    @Test func aScreenFormsLeftmostColumnIsWeighedWhole() {
        let canvas = GlyphCanvas(
            columns: 576, rows: 376, anchor: .bottom, densities: [1, 1.5], form: .screen,
            focus: GlyphFocus(x: 0.5, y: 0.45))
        for (w, h) in [(1512, 982), (420, 280), (3440, 1440)] {
            let grid = GlyphGrid(width: w, height: h, textRight: nil, inStrip: false, canvas: canvas, pixelsPerPoint: 2)
            let span = GlyphScene.fadeSpan(grid)
            for column in [0, 1, grid.columns - 1] {
                let x = span.x + Float(column) * span.w
                #expect(Self.weight(x, span) == 1, "\(w) × \(h), column \(column): \(span)")
            }
        }
    }

    @Test func aStripStillFadesTowardTheText() {
        let strip = GlyphCanvas(columns: 128, rows: 400, anchor: .top, densities: [1, 1.5])
        let grid = GlyphGrid(width: 960, height: 600, textRight: 720, inStrip: true, canvas: strip, pixelsPerPoint: 2)
        let span = GlyphScene.fadeSpan(grid)
        #expect(Self.weight(span.x, span) == 0 && Self.weight(span.x + Float(grid.columns - 1) * span.w, span) == 1)
    }
}
