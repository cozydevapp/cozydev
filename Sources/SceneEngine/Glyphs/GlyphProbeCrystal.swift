import Foundation
import CozyCore
import simd

extension GlyphProbe {
    /// The crystal that turns once in 40 s about its own root.
    static func crystalTurn(toned: Bool) -> GlyphTheme {
        crystal("crystal-turn", toned: toned, motion: .turn(ticks: 40 * 24, pivot: [0, 0], reverse: false))
    }

    /// The crystal seen by a camera that sways 8 degrees to each side over 20 s.
    static func crystalSway(toned: Bool) -> GlyphTheme {
        crystal("crystal-sway", toned: toned, motion: .sway(ticks: 20 * 24, degrees: 8))
    }

    /// A rough quartz druse on a stone in a dark wood: five thick shafts leaning outward and six small ones at their
    /// foot, each a hexagonal prism with a six-faced tip, drawn as a cloud in tone of about 30 000 points on its flat
    /// facets, every point of a facet sharing the facet's normal, so a facet has one even tone that changes as the form
    /// is turned. The thick shafts' lower quarter is a warm heart that feeds the glow, so the stone and the air near it
    /// take its light and turn to their lit ramps, and the cold facets take it and lighten (a `lit` ramp on them dotted
    /// warm ink over the smooth facets, so they have none); the cold facets have a gloss, so a facet glints as it turns
    /// toward the moon. The points lie in the order they grew, from the root out, so the front (the last
    /// drawn) is the shafts' tips, lifted and sparking. Behind it a still air in step 4 and a stone in step 1, and at
    /// the root a small ember breathing over 6 s, which keeps the frame drawn when the crystal stands. Its twin
    /// (`-plain`) has none of these, since every entry is tone.
    static func crystal(_ name: String, toned: Bool, motion: GlyphCloudMotion) -> GlyphTheme {
        enum Ink {
            static let ground = 0, airDark = 1, airLight = 2, airLitDark = 3, airLit = 4
            static let stoneDark = 5, stone = 6, stoneLight = 7, stoneLitDark = 8, stoneLit = 9, stoneLitLight = 10
            static let crystal = [11, 12, 13, 14, 15]  // 16–20: a warm ramp the facets do not use
            static let heartDark = 21, heart = 22, heartHot = 23, spark = 24
        }
        let stops: [GlyphInks.Stop] = [
            GlyphInks.Stop(elevation: -18, side: .both, colours: [
                RGB(r: 4, g: 6, b: 12),
                RGB(r: 5, g: 8, b: 16), RGB(r: 34, g: 46, b: 70), RGB(r: 36, g: 18, b: 8), RGB(r: 150, g: 84, b: 40),
                RGB(r: 8, g: 10, b: 16), RGB(r: 40, g: 48, b: 64), RGB(r: 110, g: 124, b: 150),
                RGB(r: 50, g: 26, b: 12), RGB(r: 170, g: 96, b: 44), RGB(r: 255, g: 196, b: 120),
                RGB(r: 8, g: 14, b: 30), RGB(r: 22, g: 40, b: 72), RGB(r: 50, g: 90, b: 140), RGB(r: 110, g: 170, b: 214),
                RGB(r: 214, g: 240, b: 255),
                RGB(r: 40, g: 16, b: 8), RGB(r: 110, g: 46, b: 18), RGB(r: 196, g: 100, b: 40), RGB(r: 250, g: 170, b: 80),
                RGB(r: 255, g: 232, b: 170),
                RGB(r: 90, g: 30, b: 8), RGB(r: 230, g: 120, b: 40), RGB(r: 255, g: 220, b: 140),
                RGB(r: 220, g: 244, b: 255),
            ]),
            GlyphInks.Stop(elevation: -4, side: .both, colours: [
                RGB(r: 24, g: 16, b: 30),
                RGB(r: 26, g: 18, b: 34), RGB(r: 110, g: 72, b: 100), RGB(r: 70, g: 30, b: 16), RGB(r: 200, g: 110, b: 60),
                RGB(r: 22, g: 14, b: 24), RGB(r: 84, g: 58, b: 74), RGB(r: 190, g: 140, b: 150),
                RGB(r: 80, g: 34, b: 14), RGB(r: 200, g: 110, b: 50), RGB(r: 255, g: 210, b: 140),
                RGB(r: 24, g: 16, b: 40), RGB(r: 60, g: 44, b: 90), RGB(r: 120, g: 96, b: 160), RGB(r: 200, g: 170, b: 220),
                RGB(r: 250, g: 236, b: 255),
                RGB(r: 50, g: 18, b: 10), RGB(r: 130, g: 50, b: 24), RGB(r: 214, g: 110, b: 50), RGB(r: 255, g: 180, b: 100),
                RGB(r: 255, g: 236, b: 190),
                RGB(r: 110, g: 36, b: 10), RGB(r: 240, g: 130, b: 50), RGB(r: 255, g: 226, b: 150),
                RGB(r: 255, g: 240, b: 230),
            ]),
            GlyphInks.Stop(elevation: 10, side: .both, colours: [
                RGB(r: 130, g: 152, b: 150),
                RGB(r: 74, g: 96, b: 96), RGB(r: 170, g: 192, b: 186), RGB(r: 130, g: 96, b: 60), RGB(r: 230, g: 200, b: 150),
                RGB(r: 46, g: 52, b: 50), RGB(r: 110, g: 116, b: 108), RGB(r: 196, g: 200, b: 188),
                RGB(r: 110, g: 76, b: 40), RGB(r: 200, g: 150, b: 90), RGB(r: 255, g: 230, b: 180),
                RGB(r: 30, g: 50, b: 70), RGB(r: 70, g: 110, b: 140), RGB(r: 130, g: 176, b: 200), RGB(r: 196, g: 226, b: 240),
                RGB(r: 246, g: 252, b: 255),
                RGB(r: 80, g: 40, b: 20), RGB(r: 150, g: 80, b: 40), RGB(r: 220, g: 140, b: 70), RGB(r: 255, g: 200, b: 130),
                RGB(r: 255, g: 244, b: 210),
                RGB(r: 140, g: 60, b: 20), RGB(r: 250, g: 150, b: 60), RGB(r: 255, g: 236, b: 170),
                RGB(r: 255, g: 255, b: 240),
            ]),
        ]
        let air = 0, stone = 1, crystal = 2, heart = 3, ember = 4
        let surfaces = [
            GlyphSurface(
                ramp: [Ink.airDark, Ink.airLight], dither: 1, grain: 1, threshold: .blue, takes: 1.5,
                lit: [Ink.airLitDark, Ink.airLit]),
            GlyphSurface(
                ramp: [Ink.stoneDark, Ink.stone, Ink.stoneLight], dither: 0.6, grain: 1, threshold: .blue, takes: 2,
                lit: [Ink.stoneLitDark, Ink.stoneLit, Ink.stoneLitLight]),
            GlyphSurface(
                ramp: Ink.crystal, dither: 0, takes: 0.8,
                gloss: GlyphSurface.Gloss(strength: 0.7, tightness: 24)),
            GlyphSurface(
                ramp: [Ink.heartDark, Ink.heart, Ink.heartHot], dither: 0,
                emits: GlyphEmit(strength: 1.4, reach: .wide)),
            GlyphSurface(
                ramp: [Ink.heart, Ink.heartHot], dither: 0, emits: GlyphEmit(strength: 1.5, reach: .near)),
        ]

        // The camera: 30 degrees over the canvas's height, 20 world units from the crystal and a little above it,
        // looking 10 degrees down at a point 70 pt up its middle, which lands at (120, 422) pt. A world unit is then
        // `scale` points at the crystal, and the crystal is drawn in points and divided by it.
        let fov = 30.0, distance = 20.0, pitch = 10.0 * Double.pi / 180
        let focal = Double(rows) / 2 / tan(fov / 2 * Double.pi / 180)
        let scale = focal / distance
        let look = SIMD3<Double>(0, 70 / scale, 0)
        let eye = look + distance * SIMD3(0, sin(pitch), -cos(pitch))
        let base = 492.0

        // The crystal's points, in the order they grew.
        // Drawn at `size` of its shafts' points, its facets' rows 0.75 pt apart where it stands: close enough that a
        // facet turned at any angle leaves almost no tone cell without a point of its own (R30's note).
        let size = 0.85
        let druse = Druse.points(spacing: 0.75 / size)
        var records = Data()
        let unit = 1.0 / 2048
        for p in druse.points {
            func step(_ v: Double) -> Int { Int((v * size / scale / unit).rounded()) }
            let surface = p.heart ? heart : crystal
            GlyphCloudPoint(
                x: step(p.at.x), y: step(p.at.y), z: step(p.at.z), light: p.light, size: 8,
                ink: p.front ? Ink.spark : Ink.crystal[3], normal: GlyphCloudPoint.code(of: p.normal),
                material: surface
            ).append(to: &records)
        }
        let model = GlyphCloud(
            camera: GlyphCamera(
                eye: [eye.x, eye.y, eye.z], look: [look.x, look.y, look.z], fov: fov, centre: [120, base - 70],
                motion: motion),
            unit: unit, fog: [distance - 1, 8], sizeAt: distance, light: [-0.5, 0.75, -0.45], ambient: 0.16,
            back: 0.35, lit: 0, emitters: 0, tone: true,
            front: GlyphFront(points: druse.front, lift: 0.25, emit: GlyphEmit(strength: 0.2, reach: .near)))
        let cloud = GlyphEntry.layer(GlyphLayer(
            name: "crystal", kind: .still, every: 1,
            frames: [GlyphFrame(first: 0, shades: 0, puts: druse.points.count)], cells: records, cloud: model))

        // The air in step 4: dark at the top, lighter and mistier toward the stone, a little lighter behind the
        // crystal, dotted in blue noise.
        let airCells = (0..<rows / 4).flatMap { r -> [GlyphToneCell] in
            let y = Double(r * 4) + 2
            return (0..<columns / 4).map { c in
                let x = Double(c * 4) + 2
                let low = pow(y / Double(rows), 1.6)
                let behind = exp(-pow((x - 120) / 90, 2) - pow((y - 400) / 160, 2))
                return GlyphToneCell(column: c, row: r, tone: tone(0.04 + 0.32 * low + 0.1 * behind), surface: air)
            }
        }
        // The stone in step 1: a lumpy boulder low in the strip, lit from the upper left and from the crystal above
        // it, its top a little flattened where the crystal stands, sinking at its foot into the dark ground.
        func stoneTop(_ x: Double) -> Double {
            let u = (x - 120) / 96
            guard abs(u) < 1 else { return .infinity }
            return 560 - 78 * pow(1 - u * u, 0.55) + 5 * sin(x / 13) + 3 * sin(x / 5 + 1)
        }
        var stoneCells: [GlyphToneCell] = []
        for x in 0..<columns {
            let top = stoneTop(Double(x) + 0.5)
            guard top.isFinite else { continue }
            for y in max(0, Int(top.rounded())) ..< rows {
                let depth = (Double(y) - top) / 60
                let left = 0.5 - 0.5 * (Double(x) - 120) / 96
                let level = 0.14 + 0.36 * left * exp(-depth) + 0.14 * exp(-depth * 4)
                let sink = (Double(y) - 560) / 30
                stoneCells.append(GlyphToneCell(
                    column: x, row: y, tone: tone(level), surface: stone, coverage: coverage(1 - sink)))
            }
        }
        // The ember at the crystal's root, breathing from a glow to a blaze and back over 6 s.
        let frames = 48
        let breath = (0..<frames).map { frame -> [GlyphToneCell] in
            let swell = 0.5 - 0.5 * cos(Double(frame) / Double(frames) * 2 * Double.pi)
            return (-5..<5).flatMap { dy -> [GlyphToneCell] in
                (-12..<12).compactMap { dx -> GlyphToneCell? in
                    let e = pow((Double(dx) + 0.5) / 12, 2) + pow((Double(dy) + 0.5) / 5, 2)
                    guard e < 1 else { return nil }
                    return GlyphToneCell(
                        column: 120 + dx, row: Int(base) + 2 + dy, tone: tone((0.35 + 0.6 * swell) * (1 - 0.6 * e)),
                        surface: ember)
                }
            }
        }
        return theme(
            name, toned: toned, stops: stops,
            stack: [
                layer("air", kind: .still, every: 1, frames: [airCells], step: 4),
                layer("stone", kind: .still, every: 1, frames: [stoneCells]),
                layer("ember", kind: .loop, every: 3, frames: breath),
                cloud,
            ],
            glow: GlyphGlow(near: .init(reach: 16, gain: 2.5), wide: .init(reach: 64, gain: 2.5), haze: 0.08),
            surfaces: surfaces)
    }
}

/// The probe's quartz druse, drawn in points at the crystal (a world unit is made of them by the camera): shafts that
/// stand on a root at the origin, y up, each a hexagonal prism and a six-faced tip, its facets laid with points in
/// rows `spacing` apart, so a facet seen face on puts a point in every tone cell.
private enum Druse {
    struct Point {
        var at: SIMD3<Double>, normal: SIMD3<Double>, light: Int, heart: Bool, front: Bool
        /// How far it grew along its shaft, 0 at the root and 1 at the tip.
        var grown: Double
    }

    struct Shaft {
        /// Where it stands, its axis's lean from upright and the side it leans to, in degrees, its circumradius and
        /// its prism's length in points, the turn of its faces about its axis in degrees, and how far its tip's apex
        /// lies off its axis, a share of its radius in the plane of its faces.
        var root: SIMD3<Double>, lean: Double, toward: Double, radius: Double, length: Double, twist: Double
        var off: SIMD2<Double>
        /// Whether its lower part is the warm heart.
        var heart: Bool

        var axis: SIMD3<Double> {
            let l = lean * Double.pi / 180, t = toward * Double.pi / 180
            return SIMD3(sin(l) * cos(t), cos(l), sin(l) * sin(t))
        }
        /// Two directions across the axis.
        var across: (SIMD3<Double>, SIMD3<Double>) {
            let a = axis
            let u = simd_normalize(simd_cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 0, 1)))
            return (u, simd_cross(a, u))
        }
        var apothem: Double { radius * cos(Double.pi / 6) }
        /// The tip's height over the prism: quartz's rhombohedral faces lean about 38 degrees from the axis.
        var tip: Double { apothem / tan(38.2 * Double.pi / 180) }
        var whole: Double { length + tip }

        /// Whether `p` lies inside the shaft by more than `margin` points.
        func holds(_ p: SIMD3<Double>, margin: Double) -> Bool {
            let d = p - root, t = simd_dot(d, axis)
            guard t > 0, t < whole else { return false }
            let r = simd_length(d - axis * t)
            let room = t <= length ? apothem : apothem * (1 - (t - length) / tip)
            return r < room - margin
        }
    }

    // Seven thick shafts leaning out from the root, the tallest nearly upright, and five small ones at their foot.
    static let shafts: [Shaft] = [
        Shaft(root: [0, -6, 0], lean: 6, toward: 250, radius: 15, length: 100, twist: 8, off: [0.1, 0.04], heart: true),
        Shaft(root: [-12, -6, 5], lean: 22, toward: 190, radius: 12, length: 78, twist: 31, off: [-0.1, 0.1], heart: true),
        Shaft(root: [11, -6, -4], lean: 26, toward: 340, radius: 11, length: 70, twist: 17, off: [0.08, -0.12], heart: true),
        Shaft(root: [4, -6, 13], lean: 30, toward: 80, radius: 10, length: 58, twist: 44, off: [0.12, 0], heart: true),
        Shaft(root: [-7, -6, -12], lean: 30, toward: 275, radius: 9.5, length: 48, twist: 5, off: [-0.05, -0.1], heart: true),
        Shaft(root: [-16, -6, -6], lean: 44, toward: 225, radius: 7, length: 34, twist: 52, off: [0.1, 0.1], heart: true),
        Shaft(root: [15, -6, 9], lean: 40, toward: 30, radius: 6.5, length: 30, twist: 21, off: [-0.1, 0], heart: true),
        Shaft(root: [-24, -3, 4], lean: 58, toward: 170, radius: 4, length: 18, twist: 12, off: [0, 0], heart: false),
        Shaft(root: [22, -3, -6], lean: 55, toward: 350, radius: 3.5, length: 16, twist: 40, off: [0, 0], heart: false),
        Shaft(root: [8, -3, -20], lean: 50, toward: 290, radius: 3, length: 13, twist: 22, off: [0, 0], heart: false),
        Shaft(root: [-14, -3, 18], lean: 55, toward: 120, radius: 2.6, length: 11, twist: 3, off: [0, 0], heart: false),
        Shaft(root: [24, -3, 12], lean: 62, toward: 20, radius: 2.5, length: 10, twist: 50, off: [0, 0], heart: false),
    ]

    /// A hash of three numbers to 0..<1.
    static func hash(_ a: Double, _ b: Double, _ c: Double) -> Double {
        let x = sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453
        return x - x.rounded(.down)
    }

    /// The druse's points in the order they grew, and how many of the last are its front (its shafts' tips).
    static func points(spacing: Double) -> (points: [Point], front: Int) {
        var all: [Point] = []
        for (n, shaft) in shafts.enumerated() {
            let a = shaft.axis, (u, w) = shaft.across
            func corner(_ k: Int, at t: Double) -> SIMD3<Double> {
                let angle = (shaft.twist + Double(k) * 60) * Double.pi / 180
                return shaft.root + a * t + shaft.radius * (cos(angle) * u + sin(angle) * w)
            }
            let apex = shaft.root + a * shaft.whole + shaft.radius * (shaft.off.x * u + shaft.off.y * w)
            func add(_ p: SIMD3<Double>, _ normal: SIMD3<Double>, facet: Int) {
                // Out of the stone only, and not inside another shaft.
                guard p.y >= 0 else { return }
                for (m, other) in shafts.enumerated() where m != n && other.holds(p, margin: 0.4) { return }
                let grown = min(max(simd_dot(p - shaft.root, a) / shaft.whole, 0), 1)
                // Each facet a little lighter or darker than its neighbours; the shaft darker toward its root.
                let facetLight = 0.86 + 0.14 * hash(Double(n), Double(facet), 3)
                let light = Int((255 * facetLight * (0.72 + 0.28 * grown)).rounded())
                // The heart: the lower quarter of a thick shaft, cut straight across as a phantom is.
                let heart = shaft.heart && grown < 0.24
                all.append(Point(at: p, normal: normal, light: min(light, 255), heart: heart, front: false, grown: grown))
            }
            for k in 0..<6 {
                let p0 = corner(k, at: 0), p1 = corner(k + 1, at: 0)
                let mid = (Double(k) + 0.5) * 60
                let angle = (shaft.twist + mid) * Double.pi / 180
                let normal = cos(angle) * u + sin(angle) * w
                // The prism's face, in rows across and along.
                let across = Int((shaft.radius / spacing).rounded(.up)), along = Int((shaft.length / spacing).rounded(.up))
                for i in 0..<across {
                    for j in 0..<along {
                        let s = (Double(i) + 0.5) / Double(across), t = (Double(j) + 0.5) / Double(along)
                        add(p0 + (p1 - p0) * s + a * (t * shaft.length), normal, facet: k)
                    }
                }
                // The tip's face, a triangle from the prism's top edge to the apex, in rows that narrow toward it.
                let q0 = corner(k, at: shaft.length), q1 = corner(k + 1, at: shaft.length)
                var tipNormal = simd_normalize(simd_cross(q1 - q0, apex - q0))
                if simd_dot(tipNormal, normal) < 0 { tipNormal = -tipNormal }
                let height = simd_length(apex - (q0 + q1) / 2)
                let rowsUp = Int((height / spacing).rounded(.up))
                for m in 0..<rowsUp {
                    let s = (Double(m) + 0.5) / Double(rowsUp)
                    let width = simd_length(q1 - q0) * (1 - s)
                    let count = max(1, Int((width / spacing).rounded(.up)))
                    for q in 0..<count {
                        let from = q0 + (apex - q0) * s
                        add(from + (q1 - q0) * (1 - s) * ((Double(q) + 0.5) / Double(count)), tipNormal, facet: 6 + k)
                    }
                }
            }
        }
        all.sort { $0.grown < $1.grown }
        // The front: what grew last, the tips' upper part.
        let front = all.filter { $0.grown > 0.97 }.count
        for i in (all.count - front)..<all.count { all[i].front = true }
        return (all, front)
    }
}
