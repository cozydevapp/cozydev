import Foundation
import CozyCore

/// The fields a glyph theme's stack can name, worked out by the engine at cell resolution: their numbers as the world
/// moves them, and each field's uniforms for its pass in `Glyphs.metal`.
public enum GlyphFields {
    /// Each followed number at the world's wind (m/s) and cover (0...1): `from` at `low` and below, `to` at `high` and
    /// above, linear between, rounded to two decimals so a wind that fades over seconds moves it in few steps.
    public static func followed(_ follows: [GlyphFollows], wind: Double, cover: Double) -> [String: Double] {
        var out: [String: Double] = [:]
        for follow in follows {
            let x = follow.of == .wind ? wind : cover
            let t = follow.high > follow.low ? min(max((x - follow.low) / (follow.high - follow.low), 0), 1) : 0
            let value = follow.from + (follow.to - follow.from) * (t.isFinite ? t : 0)
            out[follow.param] = (value * 100).rounded() / 100
        }
        return out
    }

    // MARK: waves@1

    /// The width of the strip the water is laid out in, in points: the probe's unit, so a window of any size shows
    /// more of the same water rather than the same water stretched.
    static let strip = 240.0
    /// How many `float4` `GlyphWavesField` in Glyphs.metal holds: 16 waves, 16 slopes, then caustic, place, look and
    /// inks.
    static let wavesUniforms = 2 * GlyphCaps.waves + 4

    /// Where a wave starts, by its number: the golden angle round, so no two of a field's waves start in step.
    static func phase(_ k: Int) -> Double { Double(k) * 2.399_963_229_728_653 }

    /// The uniforms of a waves field into `u`, which holds `wavesUniforms` of them: `flow` is the water's own seconds,
    /// its seconds times its liveliness summed as they passed (so a change of `live` changes the pace, not the place).
    static func waves(
        _ field: GlyphWaves, flow: Double, tick: Int, grid: GlyphGrid, width: Int, into u: inout [SIMD4<Float>]
    ) {
        let tau = 2 * Double.pi, n = min(field.waves.count, GlyphCaps.waves)
        func turn(_ speed: Double) -> Float { Float((speed * flow).truncatingRemainder(dividingBy: tau)) }
        for k in 0..<GlyphCaps.waves {
            guard k < n else {
                u[k] = .zero
                u[GlyphCaps.waves + k] = .zero
                continue
            }
            let w = field.waves[k]
            let phase = (phase(k) - w.speed * flow).truncatingRemainder(dividingBy: tau)
            u[k] = SIMD4(Float(w.kx), Float(w.ky), Float(phase), 0)
            let length = (w.kx * w.kx + w.ky * w.ky).squareRoot()
            let along = length > 0 ? w.slope / length : 0
            u[GlyphCaps.waves + k] = SIMD4(Float(w.kx * along), Float(w.ky * along), 0, 0)
        }
        func caustic(_ i: Int) -> Float { i < field.caustic.count ? turn(field.caustic[i]) : 0 }
        let base = 2 * GlyphCaps.waves
        u[base] = SIMD4(caustic(0), caustic(1), caustic(2), caustic(3))
        // Column 0's left edge counted from the strip's left edge, 240 pt left of the window's right edge; row 0's top
        // from the canvas's top, so the water keeps to the right edge and the canvas's anchor as the motifs do.
        let unit = GlyphGrid.cell / strip
        let x0 = (grid.left - (Double(width) - strip)) / strip
        let y0 = -Double(grid.canvasRow) * unit
        u[base + 1] = SIMD4(Float(x0), Float(unit), Float(y0), Float(n))
        // The sparks change eight times a second.
        u[base + 2] = SIMD4(
            Float(min(max(field.spark, 0), 1)), Float(field.dashBelow), Float((tick / 3) & 0xffffff),
            Float(grid.columns))
        u[base + 3] = SIMD4(Float(field.shallow), Float(field.middle), Float(field.deep), Float(field.glint))
    }
}
