import Foundation
import CozyCore

/// The fields a glyph theme's stack can name, worked out by the engine at cell resolution: their numbers as the world
/// moves them, and each field's uniforms for its pass in `Glyphs.metal`.
public enum GlyphFields {
    /// Each followed number, of any source (R24): its follow's line (`GlyphFollows.effective`, today's pair a line of
    /// two points) at what `values` reads its source as, held flat outside the line and linear between, rounded to two
    /// decimals so a wind that fades over seconds moves it in few steps.
    public static func followed(_ follows: [GlyphFollows], values: (GlyphSource) -> Double) -> [String: Double] {
        var out: [String: Double] = [:]
        for follow in follows {
            let line = follow.effective
            out[follow.param] = rounded(line.target(values(line.of)))
        }
        return out
    }

    /// Each followed number at the world's wind (m/s) and cover (0...1), as `followed(_:values:)` gives it, any other
    /// source read as 0.
    public static func followed(_ follows: [GlyphFollows], wind: Double, cover: Double) -> [String: Double] {
        followed(follows) { $0 == .wind ? wind : $0 == .cover ? cover : 0 }
    }

    /// A field's followed number as a frame holds it: two decimals, and 0 for one that is not finite.
    static func rounded(_ value: Double) -> Double {
        value.isFinite ? (value * 100).rounded() / 100 : 0
    }

    // MARK: waves@1

    /// The width of the strip the water is laid out in, in points: the probe's unit, so a window of any size shows
    /// more of the same water rather than the same water stretched.
    static let strip = 240.0
    /// How many `float4` `GlyphWavesField` in Glyphs.metal holds: 16 waves, 16 slopes, then caustic, place, look,
    /// inks, the drops' two and the cell's.
    static let wavesUniforms = 2 * GlyphCaps.waves + 7

    /// The longest a slot of the drops waits between two of its rings, in seconds: a day. A rate so low that a square
    /// would wait longer gets a drop a day there, which no one sees as rain; past it the shader's float would lose the
    /// rings' ages.
    static let longestRingPeriod = 86_400.0

    /// The drops' two uniforms at `tick`, both zero when the field has none. Each square of `coarse` cells holds
    /// `slots = min(4, ⌈life / period⌉)` slots, `period = 10 000 / (coarse² × rate)` the seconds between two of its
    /// drops; a slot lays a ring every `P = max(period × slots, life)` seconds at its own offset, so a square never
    /// holds more than four rings and none is cut short however hard it rains. The time is split in `Double` into
    /// `seconds mod P` and `⌊seconds / P⌋` folded to 24 bits, which a float holds exactly and the shader counts in
    /// round, so a slot's generation follows on across the fold and the rings never start over together. Every number
    /// is bounded here again, so drops made by hand cannot trap the engine; the rate is left unbounded above, since a
    /// harder rain only shortens `period`, which the slots and `P` already hold.
    static func rings(_ drops: GlyphWaves.Drops?, tick: Int) -> (SIMD4<Float>, SIMD4<Float>) {
        guard let drops else { return (.zero, .zero) }
        func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isNaN ? range.lowerBound : min(max(value, range.lowerBound), range.upperBound)
        }
        let strength = bounded(drops.strength, GlyphCaps.dropStrength)
        guard strength > 0, drops.rate > 0 else { return (.zero, .zero) }
        let life = bounded(drops.life, GlyphCaps.dropLife), speed = bounded(drops.speed, GlyphCaps.dropSpeed)
        let wavelength = bounded(drops.wavelength, GlyphCaps.dropWavelength)
        let coarse = GlyphWaves.Drops(rate: 0, life: life, speed: speed, wavelength: wavelength, strength: 0).coarse
        // Over 0 and possibly infinite (a rate too small) or 0 (a rate too large); both are held below.
        let period = 10_000 / (coarse * coarse * drops.rate)
        // In floating point before it is a whole number, so no rate can make it one past what an integer holds.
        let slots = min(Double(GlyphCaps.ringsAPlace), max(1, (life / period).rounded(.up)))
        let p = min(max(period * slots, life), longestRingPeriod)
        let seconds = Double(tick) / Double(GlyphCaps.ticksASecond)
        var now = seconds.truncatingRemainder(dividingBy: p)
        if now < 0 { now += p }
        if !(now < p) { now = 0 }
        // Whole periods: what is left once `now` is taken off is a whole number of them, so rounding finds it.
        let cycle = ((seconds - now) / p).rounded()
        var folded = cycle.isFinite ? cycle.truncatingRemainder(dividingBy: 16_777_216) : 0
        if folded < 0 { folded += 16_777_216 }
        return (
            SIMD4(Float(slots), Float(p), Float(life), Float(speed)),
            SIMD4(Float(wavelength), Float(strength), Float(now), Float(folded)))
    }

    /// The uniforms of a waves field into `u`, which holds `wavesUniforms` of them: `flow` is the water's own seconds,
    /// its seconds times its liveliness summed as they passed (so a change of `live` changes the pace, not the place).
    /// On a screen canvas (`canvas`'s form) the water and its sparks are laid from the canvas's left edge, as its rows
    /// are from its top, so they keep to the motifs however wide the view; a strip's keep to the window's right edge.
    /// The water deepens down a screen canvas's whole height, and down a strip's as it always has.
    static func waves(
        _ field: GlyphWaves, flow: Double, tick: Int, grid: GlyphGrid, canvas: GlyphCanvas? = nil,
        into u: inout [SIMD4<Float>]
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
        // Column 0's left edge counted from the strip's left edge, 240 of the theme's points left of the window's right
        // edge; row 0's top from the canvas's top, so the water keeps to the right edge and the canvas's anchor as the
        // motifs do, and is the same water, larger, at every scale.
        let unit = grid.cellWidth / strip
        let screen = canvas?.form == .screen
        let x0 = screen ? -Double(grid.canvasColumn) * unit : (grid.left - (grid.width - strip)) / strip
        // Row 0's top counts in rows, each the cell's height.
        let y0 = -Double(grid.canvasRow) * (grid.cellHeight / strip)
        u[base + 1] = SIMD4(Float(x0), Float(unit), Float(y0), Float(n))
        // The sparks change eight times a second. A spark's cell is numbered from this column's right, the grid's last
        // on a strip and the canvas's last on a screen.
        let rightmost = canvas.map { screen ? grid.canvasColumn + $0.columns(at: grid.fit.density) : grid.columns }
            ?? grid.columns
        u[base + 2] = SIMD4(
            Float(min(max(field.spark, 0), 1)), Float(field.dashBelow), Float((tick / 3) & 0xffffff),
            Float(rightmost))
        u[base + 3] = SIMD4(Float(field.shallow), Float(field.middle), Float(field.deep), Float(field.glint))
        (u[base + 4], u[base + 5]) = rings(field.drops, tick: tick)
        // The water deepens down the canvas: on a strip it is deepest 0.88 / 0.36 strip widths down, about 590 pt, and on
        // a screen canvas at its bottom edge, so the light fades over the whole screen and not in a line at the lotus.
        // The factor scales the depth's slope (`glyphWaterDepth`); it is exactly 1 on a strip canvas and on a screen
        // canvas with no height, so they deepen as before. A screen canvas shown in a strip (a theme with no strip form)
        // keeps its canvas's slope, as its water keeps the canvas's place (`x0`): the strip shows a part of that canvas.
        let height = screen ? Double(canvas.map { $0.rows(at: grid.fit.density) } ?? 0) * grid.cellHeight / strip : 0
        let slope = height.isFinite && height > 0 ? (0.88 / 0.36) / height : 1
        // A row's height in strip widths, which a cell that is not square has of its own, the drops' unit, 3 of the
        // theme's points, which their speed and wavelength are counted in, and the depth's slope factor.
        u[base + 6] = SIMD4(Float(grid.cellHeight / strip), Float(GlyphGrid.unit / strip), Float(slope), 0)
    }

    // MARK: tone@1

    /// How many `float4` `GlyphToneField` in Glyphs.metal holds: its direction, its place, one a ramp step, and the
    /// cell's sides.
    static let toneUniforms = 3 + GlyphCaps.rampSteps

    /// The uniforms of a tone into `u`, which holds `toneUniforms` of them. Its point is in density 1's canvas cells,
    /// so the tone keeps to the canvas as the motifs do; it is handed to the shader in the drawn density's, the
    /// middle of its cell where it lies in them. The shader finds each cell's canvas cell by the canvas's place in the
    /// grid and counts its distance in units of `GlyphGrid.unit` points, as its length is.
    static func tone(_ field: GlyphTone, grid: GlyphGrid, into u: inout [SIMD4<Float>]) {
        let d = grid.fit.density
        switch field.from {
        case .top: u[0] = SIMD4(0, 0, 0, Float(field.length))
        case .left: u[0] = SIMD4(1, 0, 0, Float(field.length))
        case .point(let column, let row):
            u[0] = SIMD4(2, Float((Double(column) + 0.5) * d - 0.5), Float((Double(row) + 0.5) * d - 0.5), Float(field.length))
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
        u[2 + GlyphCaps.rampSteps] = SIMD4(
            Float(grid.cellWidth / GlyphGrid.unit), Float(grid.cellHeight / GlyphGrid.unit), 0, 0)
    }

    /// How many `float4` `GlyphTonedField` in GlyphTone.metal holds: its direction, its place, its unit, and one a
    /// step of its tones.
    static let tonedUniforms = 3 + GlyphCaps.rampSteps

    /// Whether a tone field writes tone that can be drawn: a length over 0 and finite, and a tone at least, none of
    /// whose numbers is not a number. A field made by hand that cannot is not laid.
    static func lays(_ field: GlyphTone) -> Bool {
        guard let toned = field.toned, field.length > 0, field.length.isFinite else { return false }
        return !toned.steps.isEmpty && toned.steps.allSatisfy { !$0.at.isNaN && !$0.tone.isNaN }
    }

    /// The uniforms of a tone field that writes tone (R2) into `u`, which holds `tonedUniforms` of them, for the tone
    /// grid of `grid` at `tone` tone cells a cell's side, its cells naming `named`, its surface plus one; a field
    /// `lays` turns down is laid as tone 0. It is laid over the whole tone grid, each tone cell's distance taken from its middle, so it
    /// goes on past the canvas as a field of marks does; its point is in density 1's canvas cells, handed to the
    /// shader in tone cells from the canvas's top-left, and its distance is counted in units of `GlyphGrid.unit`
    /// points, as its length is. Every number is bounded here again, so a field made by hand cannot trap the engine.
    static func toned(
        _ field: GlyphTone, surface named: UInt32, grid: GlyphGrid, tone: Int, into u: inout [SIMD4<Float>]
    ) {
        let drawn = lays(field)
        let steps = drawn ? Array(field.toned?.steps.prefix(GlyphCaps.rampSteps) ?? []) : [.init(at: 0, tone: 0)]
        let length = drawn ? field.length : 1
        let side = Double(max(tone, 1)), d = grid.fit.density
        switch field.from {
        case .top: u[0] = SIMD4(0, 0, 0, Float(length))
        case .left: u[0] = SIMD4(1, 0, 0, Float(length))
        case .point(let column, let row):
            u[0] = SIMD4(
                2, Float((Double(column) + 0.5) * d * side), Float((Double(row) + 0.5) * d * side), Float(length))
        }
        u[1] = SIMD4(
            Float(Double(grid.canvasColumn) * side), Float(Double(grid.canvasRow) * side), Float(steps.count),
            Float(named) / 255)
        u[2] = SIMD4(
            Float(grid.cellWidth / side / GlyphGrid.unit), Float(grid.cellHeight / side / GlyphGrid.unit), 0, 0)
        for k in 0..<GlyphCaps.rampSteps {
            guard k < steps.count else {
                u[3 + k] = .zero
                continue
            }
            let step = steps[k]
            u[3 + k] = SIMD4(Float(min(max(step.at, 0), 1)), Float(min(max(step.tone, 0), 1)), 0, 0)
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

    /// One particle at one of its places in a tick: where it is in grid cells, unrounded; its velocity in units a
    /// second (`GlyphGrid.unit` of the theme's points), its sway's in it; and how much it shows, 0...1, its fade's share
    /// times its tail's.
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
    /// last; a `sway` moves it sideways to its velocity, or to x when it has none. Its area is in cells; its velocity,
    /// spread and sway are in units of `GlyphGrid.unit` points, so it walks in units over the area as wide and high as
    /// its cells are, and its place comes back in cells. Every number the file holds is bounded here again, so a field
    /// made by hand cannot trap the engine.
    ///
    /// In density *d* (`grid.fit.density`) its area is density 1's cells times *d*, it has `count × d²` particles,
    /// rounded and at most `GlyphCaps.particles(at:area:)` on a canvas of area factor `area`, so they are as dense on
    /// the screen, and a tail of n > 1 has `⌈n × d⌉` places, at most `GlyphCaps.tail(at:)`, so a streak that falls as
    /// fast in points is as unbroken in the smaller cells. A tail of one place is no streak and stays one.
    static func walk(
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid, area canvasArea: Double = 1,
        _ body: (ParticleAt) -> Void
    ) {
        let d = grid.fit.density
        guard let area = area(field, grid: grid), field.life > 0, field.life.isFinite else { return }
        // Units a cell, across and down.
        let kx = grid.cellWidth / GlyphGrid.unit, ky = grid.cellHeight / GlyphGrid.unit
        let width = area.columns * kx, height = area.rows * ky
        let left = area.column, top = area.row
        let lastColumn = area.columns.nextDown, lastRow = area.rows.nextDown
        let vx = field.velocity.count > 0 ? field.velocity[0] : 0, vy = field.velocity.count > 1 ? field.velocity[1] : 0
        // Within the span, never at its far edge, which a tiny negative number plus the span may round to.
        func wrap(_ x: Double, _ span: Double) -> Double {
            let r = x.truncatingRemainder(dividingBy: span)
            return min(r < 0 ? r + span : r, span.nextDown)
        }
        func share(_ value: Double) -> Double { value.isFinite ? min(max(value, 0), 1) : 0 }
        let given = min(max(field.tail ?? 1, 1), GlyphCaps.tail)
        let tail = given == 1 ? 1 : min(Int((Double(given) * d).rounded(.up)), GlyphCaps.tail(at: d))
        let fade = field.fade.map { $0.count == 2 ? (share($0[0]), share($0[1])) : (0, 0) } ?? (0, 0)
        let sway = field.sway.flatMap { sway -> (amount: Double, period: Double)? in
            guard sway.amount.isFinite, sway.period.isFinite else { return nil }
            let amount = min(max(sway.amount, GlyphCaps.swayAmount.lowerBound), GlyphCaps.swayAmount.upperBound)
            let period = min(max(sway.period, GlyphCaps.swayPeriod.lowerBound), GlyphCaps.swayPeriod.upperBound)
            return amount > 0 ? (amount, period) : nil
        }
        let seed = hash(UInt32(truncatingIfNeeded: salt) &* 0x9E37_79B1)
        for i in 0..<walked(count: count, density: d, area: canvasArea) {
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
                    x: left + min(wrap(x, width) / kx, lastColumn), y: top + min(wrap(y, height) / ky, lastRow),
                    ux: ux, uy: uy,
                    shown: share(faded) * Double(k + 1) / Double(tail)))
            }
        }
    }

    /// How many particles a field of `count` is walked with in density `density` on a canvas of area factor `area`:
    /// `count × d²`, rounded, at most `GlyphCaps.particles(at:area:)`.
    static func walked(count: Int, density d: Double, area: Double) -> Int {
        // Bounded in Double before it is made a whole number.
        Int(min((Double(max(count, 0)) * d * d).rounded(), Double(GlyphCaps.particles(at: d, area: area))))
    }

    /// A particles field's area in the drawn density's grid cells: density 1's cells of the canvas times the density,
    /// from the canvas's place in the grid; nil is the whole grid. Counted in Double, so no area made by hand
    /// overflows; nil for an area of no cells.
    static func area(_ field: GlyphParticles, grid: GlyphGrid)
        -> (column: Double, row: Double, columns: Double, rows: Double)?
    {
        let d = grid.fit.density
        let area = field.area.map {
            (Double($0.column) * d + Double(grid.canvasColumn), Double($0.row) * d + Double(grid.canvasRow),
                Double($0.columns) * d, Double($0.rows) * d)
        } ?? (0, 0, Double(grid.columns), Double(grid.rows))
        guard area.2 > 0, area.3 > 0, area.0.isFinite, area.1.isFinite, area.2.isFinite, area.3.isFinite else {
            return nil
        }
        return area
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
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid, area: Double = 1,
        into places: inout [UInt32]
    ) {
        places.removeAll(keepingCapacity: true)
        walk(field, count: count, speed: speed, salt: salt, tick: tick, grid: grid, area: area) { p in
            if let place = cell(p.x, p.y, grid: grid) { places.append(place) }
        }
    }

    /// Each place of a field that fades, trails, turns or sways at `tick`, as (column | row << 16, look), into
    /// `points`: the look holds its lens's angle in bits 0–3 (as `GlyphMark.lensSize` gives it, its path's way on the
    /// screen when the field turns along its path) and how much it shows, 0...255, in bits 4–11. Those off the grid,
    /// and those that show nothing, are left out.
    static func particlePoints(
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid, area: Double = 1,
        into points: inout [SIMD2<UInt32>]
    ) {
        points.removeAll(keepingCapacity: true)
        let along = field.along == true
        walk(field, count: count, speed: speed, salt: salt, tick: tick, grid: grid, area: area) { p in
            guard let place = cell(p.x, p.y, grid: grid) else { return }
            let shown = UInt32((p.shown * 255).rounded())
            guard shown > 0 else { return }
            // Counter-clockwise on the screen, whose y runs down.
            let angle = along ? UInt32(GlyphMark.lensSize(angle: atan2(-p.uy, p.ux), weight: 0)) : 0
            points.append(SIMD2(place, angle | shown << 4))
        }
    }

    // MARK: Free grains

    /// `GlyphGrainField` in GlyphShared.h: a free field's numbers for one frame, from which the grains' vertex stage
    /// places each grain by its number with `walk`'s arithmetic, so no grain is walked or uploaded on the CPU.
    struct GrainUniforms {
        /// x, y: the area's left column and top row in grid cells; z, w: its width and height in units.
        var area: SIMD4<Float> = .zero
        /// x, y: the velocity in units a second, the world's speed in it; z: the spread, the same; w: the life in s.
        var motion: SIMD4<Float> = .zero
        /// x: the tick's seconds into its cycle of lives, `phase`; y: the seconds between two places of a tail; z, w:
        /// the fade's in and out shares.
        var time: SIMD4<Float> = .zero
        /// x: the sway's amount in units, 0 for none; y: its period in s; z: a grain's size in points; w: its spread.
        var look: SIMD4<Float> = .zero
        /// x: a lens's angle in radians, counter-clockwise on the screen; y: 1 when it turns along its path; z, w: the
        /// grid's columns and rows.
        var turn: SIMD4<Float> = .zero
        /// x: the tick's whole lives, `cycle`, folded to 32 bits; y: the grains; z: the places a grain has, its tail;
        /// w: every how many grains one is drawn, 2 in light mode.
        var count: SIMD4<UInt32> = .zero
        /// x: the mark, its add and its weight as a free mark's high word holds them; y: the ink; z: the seed a grain's
        /// number is mixed with, as `walk`'s; w: the salt its number is kept or dropped by in the fade.
        var mark: SIMD4<UInt32> = .zero
        /// x, y: grid cells a unit, across and down.
        var unit: SIMD4<Float> = .zero

        /// The grains drawn, every `count.w`th of `count.y`.
        var drawn: Int { count.w == 0 ? 0 : (Int(count.y) + Int(count.w) - 1) / Int(count.w) }
        /// The quads the grains' draw makes: each drawn grain at each place of its tail.
        var instances: Int { drawn * Int(count.z) }
    }

    /// The most a grain's velocity or spread may be, in units a second, and the longest a life, in seconds: past them a
    /// float's place loses its grain, and no scene shows a difference.
    static let grainPace = 1e4, grainLife = 1e7

    /// A free particles field's uniforms at `tick` on `grid`: `count` and `speed` as the world moves them, `salt` its
    /// stack index, `light` light mode, which draws every second grain and no tail. The time is split in `Double`
    /// into `phase = seconds mod life` and `cycle = ⌊seconds / life⌋` folded to 32 bits, so the shader never holds
    /// the scene's seconds in a float and places its grains as exactly after days as at the start. Every number is
    /// bounded here again, so a field made by hand cannot trap the engine; a field that cannot draw has no grains.
    /// `canvasArea` is the canvas's area factor (`GlyphCaps.area(of:)`), which the grains' cap grows with (R12).
    static func grains(
        _ field: GlyphParticles, count: Int, speed: Double, salt: Int, tick: Int, grid: GlyphGrid, light: Bool,
        canvasArea: Double = 1
    ) -> GrainUniforms {
        var u = GrainUniforms()
        guard let free = field.free, let area = area(field, grid: grid), field.life > 0, field.life.isFinite else {
            return u
        }
        func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            value.isNaN ? 0 : min(max(value, range.lowerBound), range.upperBound)
        }
        func share(_ value: Double) -> Double { bounded(value, 0...1) }
        let life = min(field.life, grainLife)
        let seconds = Double(tick) / Double(GlyphCaps.ticksASecond)
        var phase = seconds.truncatingRemainder(dividingBy: life)
        if phase < 0 { phase += life }
        if !(phase < life) { phase = 0 }
        // Whole lives: what is left once the phase is taken off is a whole number of them, so rounding finds it.
        let cycle = ((seconds - phase) / life).rounded()
        // Folded to 32 bits in floating point, so no life however short and no tick however late can trap the engine.
        var folded = cycle.isFinite ? cycle.truncatingRemainder(dividingBy: 4_294_967_296) : 0
        if folded < 0 { folded += 4_294_967_296 }
        let pace = -grainPace...grainPace
        let vx = field.velocity.count > 0 ? field.velocity[0] : 0, vy = field.velocity.count > 1 ? field.velocity[1] : 0
        let tail = light ? 1 : min(max(field.tail ?? 1, 1), GlyphCaps.tail)
        let fade = field.fade.map { $0.count == 2 ? (share($0[0]), share($0[1])) : (0, 0) } ?? (0, 0)
        var sway = (amount: 0.0, period: 1.0)
        if let given = field.sway, given.amount.isFinite, given.period.isFinite {
            sway = (bounded(given.amount, GlyphCaps.swayAmount), bounded(given.period, GlyphCaps.swayPeriod))
        }
        let mark = GlyphFreeMark.marks.contains(field.mark) ? field.mark : .dot
        let weight = min(max(free.weight, 0), 7)
        // A lens's angle in its size's low four bits, sixteenths of a half turn, as GlyphMark.lensSize packs it; every
        // other mark's size byte holds no angle, so it stands square to the grid.
        let angle = mark == .lens ? Double(field.size & 15) * .pi / 16 : 0
        let salted = UInt32(truncatingIfNeeded: salt) &* 0x9E37_79B1

        // Units a cell, across and down.
        let kx = grid.cellWidth / GlyphGrid.unit, ky = grid.cellHeight / GlyphGrid.unit
        u.area = SIMD4(Float(area.column), Float(area.row), Float(area.columns * kx), Float(area.rows * ky))
        u.unit = SIMD4(Float(1 / kx), Float(1 / ky), 0, 0)
        u.motion = SIMD4(
            Float(bounded(vx * speed, pace)), Float(bounded(vy * speed, pace)),
            Float(bounded(field.spread * speed, 0...grainPace)), Float(max(life, 1e-3)))
        u.time = SIMD4(
            Float(phase), Float(1 / Double(tail * GlyphCaps.ticksASecond)), Float(fade.0), Float(fade.1))
        u.look = SIMD4(
            Float(sway.amount), Float(sway.period), Float(bounded(free.size, 0...GlyphCaps.freeMarkPoints)),
            Float(share(free.sizeSpread)))
        u.turn = SIMD4(Float(angle), field.along == true ? 1 : 0, Float(grid.columns), Float(grid.rows))
        u.count = SIMD4(
            UInt32(min(folded, 4_294_967_295)), UInt32(min(max(count, 0), GlyphCaps.grains(area: canvasArea))),
            UInt32(tail), light ? 2 : 1)
        u.mark = SIMD4(
            UInt32(mark.rawValue) | (free.add ? 1 << 28 : 0) | UInt32(weight) << 29,
            UInt32(min(max(field.ink, 0), GlyphCaps.inks - 1)), hash(salted), salted)
        return u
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
