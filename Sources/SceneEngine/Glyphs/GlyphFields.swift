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
            let phase = (w.phase - w.speed * flow).truncatingRemainder(dividingBy: tau)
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

    // MARK: tone@1

    /// How many `float4` `GlyphToneField` in Glyphs.metal holds: its direction, its place, then one a ramp step.
    static let toneUniforms = 2 + GlyphCaps.rampSteps

    /// The uniforms of a tone into `u`, which holds `toneUniforms` of them. Its direction and its point are in canvas
    /// cells, so the tone keeps to the canvas as the motifs do; the shader finds each cell's canvas cell by the canvas's
    /// place in the grid.
    static func tone(_ field: GlyphTone, grid: GlyphGrid, into u: inout [SIMD4<Float>]) {
        switch field.from {
        case .top: u[0] = SIMD4(0, 0, 0, Float(field.length))
        case .left: u[0] = SIMD4(1, 0, 0, Float(field.length))
        case .point(let column, let row): u[0] = SIMD4(2, Float(column), Float(row), Float(field.length))
        }
        let n = min(field.ramp.count, GlyphCaps.rampSteps)
        u[1] = SIMD4(Float(grid.canvasColumn), Float(grid.canvasRow), Float(n), 0)
        for k in 0..<GlyphCaps.rampSteps {
            guard k < n else {
                u[2 + k] = .zero
                continue
            }
            let step = field.ramp[k]
            u[2 + k] = SIMD4(Float(step.at), Float(step.ink), Float(step.mark.rawValue), Float(step.size) / 63)
        }
    }

    // MARK: particles@1

    /// `GlyphParticleField` in Glyphs.metal: the grid's size, and the particles' mark, size and ink, and whether their
    /// lens is turned along their path.
    struct ParticleLook {
        var grid: SIMD4<Float>
        var look: SIMD4<Float>
    }

    /// The look of a particles field on `grid`.
    static func particleLook(_ field: GlyphParticles, grid: GlyphGrid) -> ParticleLook {
        ParticleLook(
            grid: SIMD4(Float(grid.columns), Float(grid.rows), 0, 0),
            look: SIMD4(
                Float(field.mark.rawValue), Float(field.size) / 63, Float(field.ink), field.along == true ? 1 : 0))
    }

    /// One particle at one of its places in a tick: where it is in grid cells, unrounded; its velocity in cells a
    /// second, its sway's in it; and how much it shows, 0...1, its fade's share times its tail's.
    struct ParticleAt {
        var x, y: Double
        var ux, uy: Double
        var shown: Double
    }

    /// Each particle's places at `tick`, handed to `body` particle by particle, a particle's in time order. A
    /// particle's place is a pure function of its number, the field's `salt` and the tick, so no state is kept: its
    /// number gives it a phase in its life, and each life (its generation) a birth place in the area, a velocity within
    /// `spread` of the field's and a phase of its sway. It moves from its birth place for `life` seconds and is born
    /// again; it goes round the area's edges, so the area keeps the same density everywhere and it never leaves the
    /// area. `count` and `speed` are the field's count and velocity as the world moves them (`follows`).
    ///
    /// A `tail` of n hands n places, at the tick and n - 1 before it, a tick / n apart, the earliest showing 1 / n and
    /// the latest whole; a `fade` grows it in from nothing over the first share of its life and out to nothing over the
    /// last; a `sway` moves it sideways to its velocity, or to x when it has none. Every number the file holds is
    /// bounded here again, so a field made by hand cannot trap the engine.
    static func walk(
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid,
        _ body: (ParticleAt) -> Void
    ) {
        let area: (column: Int, row: Int, columns: Int, rows: Int) = field.area.map {
            ($0.column + grid.canvasColumn, $0.row + grid.canvasRow, $0.columns, $0.rows)
        } ?? (0, 0, grid.columns, grid.rows)
        guard area.columns > 0, area.rows > 0, field.life > 0, field.life.isFinite else { return }
        let width = Double(area.columns), height = Double(area.rows)
        let left = Double(area.column), top = Double(area.row)
        let vx = field.velocity.count > 0 ? field.velocity[0] : 0, vy = field.velocity.count > 1 ? field.velocity[1] : 0
        // Within the span, never at its far edge, which a tiny negative number plus the span may round to.
        func wrap(_ x: Double, _ span: Double) -> Double {
            let r = x.truncatingRemainder(dividingBy: span)
            return min(r < 0 ? r + span : r, span.nextDown)
        }
        func share(_ value: Double) -> Double { value.isFinite ? min(max(value, 0), 1) : 0 }
        let tail = min(max(field.tail ?? 1, 1), GlyphCaps.tail)
        let fade = field.fade.map { $0.count == 2 ? (share($0[0]), share($0[1])) : (0, 0) } ?? (0, 0)
        let sway = field.sway.flatMap { sway -> (amount: Double, period: Double)? in
            guard sway.amount.isFinite, sway.period.isFinite else { return nil }
            let amount = min(max(sway.amount, GlyphCaps.swayAmount.lowerBound), GlyphCaps.swayAmount.upperBound)
            let period = min(max(sway.period, GlyphCaps.swayPeriod.lowerBound), GlyphCaps.swayPeriod.upperBound)
            return amount > 0 ? (amount, period) : nil
        }
        let seed = hash(UInt32(truncatingIfNeeded: salt) &* 0x9E37_79B1)
        for i in 0..<min(max(count, 0), GlyphCaps.particles) {
            let own = hash(UInt32(i) ^ seed)
            for k in 0..<tail {
                // The latest place at the tick itself, so a tail of one is the tick's place.
                let seconds = (Double(tick) - Double(tail - 1 - k) / Double(tail)) / Double(GlyphCaps.ticksASecond)
                let lived = seconds + unit(own) * field.life
                let generation = (lived / field.life).rounded(.down)
                guard generation.isFinite else { continue }
                let age = lived - generation * field.life
                // The generation folded to 32 bits in floating point, so no life however short can trap the engine.
                let folded = UInt32(generation.truncatingRemainder(dividingBy: 4_294_967_296).magnitude)
                let born = hash(own ^ hash(folded))
                var ux = (vx + field.spread * (2 * unit(hash(born &+ 2)) - 1)) * speed
                var uy = (vy + field.spread * (2 * unit(hash(born &+ 3)) - 1)) * speed
                var x = unit(born) * width + ux * age
                var y = unit(hash(born &+ 1)) * height + uy * age
                if let sway {
                    let length = (ux * ux + uy * uy).squareRoot()
                    let (sx, sy) = length > 1e-9 && length.isFinite ? (-uy / length, ux / length) : (1.0, 0.0)
                    let w = 2 * Double.pi / sway.period, phase = 2 * Double.pi * unit(hash(born &+ 4))
                    let off = sway.amount * sin(w * age + phase), pace = sway.amount * w * cos(w * age + phase)
                    x += sx * off
                    y += sy * off
                    ux += sx * pace
                    uy += sy * pace
                }
                guard x.isFinite, y.isFinite else { continue }
                let life = age / field.life
                let faded = (fade.0 > 0 ? min(1, life / fade.0) : 1) * (fade.1 > 0 ? min(1, (1 - life) / fade.1) : 1)
                body(ParticleAt(
                    x: left + wrap(x, width), y: top + wrap(y, height), ux: ux, uy: uy,
                    shown: share(faded) * Double(k + 1) / Double(tail)))
            }
        }
    }

    /// A place in grid cells as column | row << 16, or nil off the grid.
    private static func cell(_ x: Double, _ y: Double, grid: GlyphGrid) -> UInt32? {
        // Bounded before it is made a whole number.
        guard x >= 0, x < Double(grid.columns), y >= 0, y < Double(grid.rows) else { return nil }
        return UInt32(x.rounded(.down)) | UInt32(y.rounded(.down)) << 16
    }

    /// Each particle's cell on `grid` at `tick`, as column | row << 16, into `places`, as `walk` places it; those off
    /// the grid are left out. For a field that neither fades, trails, turns nor sways.
    static func particles(
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid,
        into places: inout [UInt32]
    ) {
        places.removeAll(keepingCapacity: true)
        walk(field, count: count, speed: speed, salt: salt, tick: tick, grid: grid) { p in
            if let place = cell(p.x, p.y, grid: grid) { places.append(place) }
        }
    }

    /// Each place of a field that fades, trails, turns or sways at `tick`, as (column | row << 16, look), into
    /// `points`: the look holds its lens's angle in bits 0–3 (as `GlyphMark.lensSize` gives it, its path's way on the
    /// screen when the field turns along its path) and how much it shows, 0...255, in bits 4–11. Those off the grid,
    /// and those that show nothing, are left out.
    static func particlePoints(
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid,
        into points: inout [SIMD2<UInt32>]
    ) {
        points.removeAll(keepingCapacity: true)
        let along = field.along == true
        walk(field, count: count, speed: speed, salt: salt, tick: tick, grid: grid) { p in
            guard let place = cell(p.x, p.y, grid: grid) else { return }
            let shown = UInt32((p.shown * 255).rounded())
            guard shown > 0 else { return }
            // Counter-clockwise on the screen, whose y runs down.
            let angle = along ? UInt32(GlyphMark.lensSize(angle: atan2(-p.uy, p.ux), weight: 0)) : 0
            points.append(SIMD2(place, angle | shown << 4))
        }
    }

    /// Glyphs.metal's `glyphHash`.
    static func hash(_ value: UInt32) -> UInt32 {
        var x = value
        x ^= x >> 16
        x &*= 0x7feb_352d
        x ^= x >> 15
        x &*= 0x846c_a68b
        x ^= x >> 16
        return x
    }

    /// A hash as a number in 0..<1.
    static func unit(_ value: UInt32) -> Double { Double(value >> 8) / 16_777_216 }
}
