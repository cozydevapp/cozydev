import Foundation
import CozyCore

extension GlyphProbe {
    /// The edges: a boulder and thin stems drawn smooth in step 1 against a mist in step 4. The mist is dotted in blue
    /// noise, drifts in a loop of 8 s, and sinks upward into the dark over its top 160 pt. The stems, 1 to 9 pt wide and
    /// one branching off at a slant, are full low down and sink upward into the mist; the boulder is smooth on top, with
    /// a lit rim of 1 pt along its upper edge, and sinks downward into the mist. A small warm glint on the boulder feeds
    /// the near reach, which the stems and the stone take.
    static func edges(toned: Bool) -> GlyphTheme {
        enum Ink {
            static let ground = 0, mistDark = 1, mistLight = 2, barkDark = 3, bark = 4, barkLight = 5
            static let stoneDark = 6, stone = 7, stoneLight = 8, glintDark = 9, glint = 10
        }
        let stops: [GlyphInks.Stop] = [
            GlyphInks.Stop(elevation: -18, side: .both, colours: [
                RGB(r: 4, g: 6, b: 12), RGB(r: 8, g: 12, b: 22), RGB(r: 84, g: 100, b: 132),
                RGB(r: 2, g: 3, b: 6), RGB(r: 8, g: 10, b: 16), RGB(r: 40, g: 48, b: 66),
                RGB(r: 10, g: 12, b: 18), RGB(r: 40, g: 48, b: 64), RGB(r: 130, g: 146, b: 176),
                RGB(r: 60, g: 34, b: 12), RGB(r: 255, g: 196, b: 110),
            ]),
            GlyphInks.Stop(elevation: -4, side: .both, colours: [
                RGB(r: 24, g: 16, b: 30), RGB(r: 40, g: 26, b: 44), RGB(r: 214, g: 140, b: 120),
                RGB(r: 10, g: 5, b: 8), RGB(r: 36, g: 20, b: 26), RGB(r: 120, g: 70, b: 60),
                RGB(r: 26, g: 16, b: 24), RGB(r: 92, g: 60, b: 66), RGB(r: 236, g: 170, b: 130),
                RGB(r: 90, g: 44, b: 20), RGB(r: 255, g: 214, b: 140),
            ]),
            GlyphInks.Stop(elevation: 10, side: .both, colours: [
                RGB(r: 120, g: 150, b: 140), RGB(r: 70, g: 96, b: 90), RGB(r: 214, g: 228, b: 214),
                RGB(r: 22, g: 18, b: 14), RGB(r: 60, g: 50, b: 38), RGB(r: 132, g: 116, b: 90),
                RGB(r: 50, g: 56, b: 52), RGB(r: 116, g: 124, b: 112), RGB(r: 214, g: 220, b: 204),
                RGB(r: 130, g: 96, b: 50), RGB(r: 255, g: 242, b: 196),
            ]),
        ]
        let mist = 0, bark = 1, stone = 2, glint = 3
        let surfaces = [
            GlyphSurface(ramp: [Ink.mistDark, Ink.mistLight], dither: 1, grain: 1, threshold: .blue, takes: 1),
            GlyphSurface(ramp: [Ink.barkDark, Ink.bark, Ink.barkLight], dither: 0, takes: 1.5),
            GlyphSurface(ramp: [Ink.stoneDark, Ink.stone, Ink.stoneLight], dither: 0, takes: 1.5),
            GlyphSurface(ramp: [Ink.glintDark, Ink.glint], dither: 0, emits: GlyphEmit(strength: 1.2, reach: .near)),
        ]

        // The mist, in step 4: 60 × 150 of its cells over the canvas. It is full from 240 pt down, and over the 160 pt
        // above it its coverage falls to nothing, so it sinks upward into the dark. Its tone is brightest low down and
        // ripples across in two slow waves whose phases turn once over the loop.
        let mistFrames = 48
        let drift = (0..<mistFrames).map { frame -> [GlyphToneCell] in
            let phase = Double(frame) / Double(mistFrames) * 2 * Double.pi
            return (20..<150).flatMap { r -> [GlyphToneCell] in
                let y = Double(r * 4) + 2
                let cover = coverage((y - 80) / 160)
                guard cover > 0 else { return [] }
                return (0..<60).map { c in
                    let x = Double(c * 4) + 2
                    let swell = 0.26 + 0.3 * exp(-pow((y - 450) / 130, 2))
                    let ripple = 0.07 * sin(x / 38 + y / 90 + phase) + 0.05 * sin(x / 21 - y / 57 - 2 * phase)
                    return GlyphToneCell(column: c, row: r, tone: tone(swell + ripple), surface: mist, coverage: cover)
                }
            }
        }

        // The stems: full from 460 pt down, sinking upward to nothing at 260 pt, where the mist is still full, so they
        // sink into the mist and not into the dark (a sinking cell over the mist's own sinking cells would replace
        // them, R3). Lit from the left across their width.
        func stemCover(_ y: Int) -> Int { coverage(Double(y - 260) / 200) }
        func across(_ u: Double) -> Int { tone(0.78 - 0.6 * u) }
        var stems: [GlyphToneCell] = []
        for (centre, width) in [(30, 1), (52, 2), (86, 5), (150, 9), (204, 3)] {
            let first = centre - width / 2
            for y in 250..<600 where stemCover(y) > 0 {
                for x in first..<first + width {
                    let u = width == 1 ? 0.3 : Double(x - first) / Double(width - 1)
                    stems.append(GlyphToneCell(column: x, row: y, tone: across(u), surface: bark, coverage: stemCover(y)))
                }
            }
        }
        // A branch of 2 pt off the widest stem, rising to the right at a slant.
        for y in 290..<400 {
            let x = 154 + (400 - y) * 70 / 110
            for (i, column) in [x, x + 1].enumerated() where column < columns && stemCover(y) > 0 {
                stems.append(GlyphToneCell(
                    column: column, row: y, tone: across(Double(i)), surface: bark, coverage: stemCover(y)))
            }
        }

        // The boulder: a lumpy ellipse lit from the upper left, smooth above 540 pt and sinking downward below it, with
        // a lit rim of 1 pt where the cell above lies outside it.
        let centre = (x: 132.0, y: 540.0), axes = (a: 92.0, b: 62.0)
        func inside(_ x: Int, _ y: Int) -> Bool {
            let dx = (Double(x) + 0.5 - centre.x) / axes.a, dy = (Double(y) + 0.5 - centre.y) / axes.b
            let angle = atan2(dy, dx)
            let radius = 1 + 0.06 * sin(3 * angle) + 0.04 * sin(5 * angle + 1)
            return dx * dx + dy * dy < radius * radius
        }
        let light = { () -> (Double, Double, Double) in
            let l = (-0.5, -0.7, 0.5), n = (l.0 * l.0 + l.1 * l.1 + l.2 * l.2).squareRoot()
            return (l.0 / n, l.1 / n, l.2 / n)
        }()
        var boulder: [GlyphToneCell] = []
        for y in 460..<600 {
            for x in 30..<236 where inside(x, y) {
                let dx = (Double(x) + 0.5 - centre.x) / axes.a, dy = (Double(y) + 0.5 - centre.y) / axes.b
                let nz = max(1 - dx * dx - dy * dy, 0).squareRoot()
                let shade = max(dx * light.0 + dy * light.1 + nz * light.2, 0)
                let rim = !inside(x, y - 1)
                let cover = y < 540 ? 15 : coverage(Double(600 - y) / 60)
                guard cover > 0 else { continue }
                boulder.append(GlyphToneCell(
                    column: x, row: y, tone: rim ? tone(0.97) : tone(0.12 + 0.8 * shade), surface: stone,
                    coverage: cover))
            }
        }
        let glintCells = (482..<488).flatMap { y in
            (104..<116).map { GlyphToneCell(column: $0, row: y, tone: tone(0.9), surface: glint) }
        }

        return theme(
            "edges", toned: toned, stops: stops,
            stack: [
                layer("mist", kind: .loop, every: 4, frames: drift, step: 4),
                layer("stems", kind: .still, every: 1, frames: [stems]),
                layer("boulder", kind: .still, every: 1, frames: [boulder]),
                layer("glint", kind: .still, every: 1, frames: [glintCells]),
            ],
            glow: GlyphGlow(near: .init(reach: 16, gain: 2)), surfaces: surfaces)
    }
}
