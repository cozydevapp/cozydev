import Foundation
import CozyCore

extension GlyphProbe {
    /// The light through the dots: two of the same small scene, one over the other, each a warm core breathing on a
    /// stone among cold surfaces that take its light (a dotted air in blue noise, a stone half dotted, two smooth
    /// stems). In the upper one the cold surfaces have `lit` ramps, so they turn warm where their light is mostly the
    /// glow's; in the lower one the same surfaces have none, so the light only raises their tone. Each core is an outer
    /// part that feeds the wide reach and a hot inner part that feeds the near one, breathing together over 6 s.
    static func light(toned: Bool) -> GlyphTheme {
        enum Ink {
            static let ground = 0, air = 1, airLight = 2, airLitDark = 3, airLit = 4
            static let stoneDark = 5, stone = 6, stoneLight = 7, stoneLitDark = 8, stoneLit = 9, stoneLitLight = 10
            static let barkDark = 11, bark = 12, barkLitDark = 13, barkLit = 14
            static let coreDark = 15, core = 16, coreHot = 17
        }
        let stops: [GlyphInks.Stop] = [
            GlyphInks.Stop(elevation: -18, side: .both, colours: [
                RGB(r: 4, g: 6, b: 12),
                RGB(r: 6, g: 9, b: 18), RGB(r: 90, g: 110, b: 150), RGB(r: 40, g: 20, b: 8), RGB(r: 255, g: 180, b: 90),
                RGB(r: 8, g: 10, b: 18), RGB(r: 36, g: 46, b: 66), RGB(r: 110, g: 128, b: 160),
                RGB(r: 50, g: 26, b: 10), RGB(r: 170, g: 96, b: 40), RGB(r: 255, g: 200, b: 120),
                RGB(r: 10, g: 12, b: 20), RGB(r: 54, g: 64, b: 86), RGB(r: 60, g: 30, b: 12), RGB(r: 230, g: 150, b: 70),
                RGB(r: 120, g: 50, b: 10), RGB(r: 255, g: 170, b: 70), RGB(r: 255, g: 244, b: 200),
            ]),
            GlyphInks.Stop(elevation: -4, side: .both, colours: [
                RGB(r: 24, g: 16, b: 30),
                RGB(r: 30, g: 22, b: 40), RGB(r: 170, g: 120, b: 150), RGB(r: 70, g: 30, b: 14), RGB(r: 255, g: 190, b: 100),
                RGB(r: 26, g: 18, b: 30), RGB(r: 80, g: 60, b: 80), RGB(r: 190, g: 150, b: 160),
                RGB(r: 80, g: 36, b: 14), RGB(r: 200, g: 110, b: 50), RGB(r: 255, g: 214, b: 140),
                RGB(r: 22, g: 14, b: 24), RGB(r: 90, g: 64, b: 80), RGB(r: 90, g: 40, b: 16), RGB(r: 240, g: 160, b: 80),
                RGB(r: 140, g: 60, b: 14), RGB(r: 255, g: 180, b: 80), RGB(r: 255, g: 246, b: 210),
            ]),
            GlyphInks.Stop(elevation: 10, side: .both, colours: [
                RGB(r: 130, g: 156, b: 176),
                RGB(r: 70, g: 92, b: 116), RGB(r: 200, g: 216, b: 228), RGB(r: 140, g: 96, b: 50), RGB(r: 255, g: 226, b: 160),
                RGB(r: 50, g: 60, b: 72), RGB(r: 110, g: 124, b: 140), RGB(r: 200, g: 210, b: 220),
                RGB(r: 120, g: 80, b: 40), RGB(r: 210, g: 150, b: 80), RGB(r: 255, g: 232, b: 170),
                RGB(r: 40, g: 40, b: 44), RGB(r: 100, g: 100, b: 104), RGB(r: 120, g: 70, b: 30), RGB(r: 240, g: 180, b: 100),
                RGB(r: 170, g: 90, b: 30), RGB(r: 255, g: 200, b: 110), RGB(r: 255, g: 250, b: 226),
            ]),
        ]
        // The three cold surfaces with their lit ramps (0, 1, 2), the same three without (3, 4, 5), and the core's
        // outer and inner parts (6, 7).
        func cold(lit: Bool) -> [GlyphSurface] {
            [
                GlyphSurface(
                    ramp: [Ink.air, Ink.airLight], dither: 1, grain: 1, threshold: .blue, takes: 2,
                    lit: lit ? [Ink.airLitDark, Ink.airLit] : nil),
                GlyphSurface(
                    ramp: [Ink.stoneDark, Ink.stone, Ink.stoneLight], dither: 0.6, grain: 1, threshold: .blue, takes: 2,
                    lit: lit ? [Ink.stoneLitDark, Ink.stoneLit, Ink.stoneLitLight] : nil),
                GlyphSurface(
                    ramp: [Ink.barkDark, Ink.bark], dither: 0, takes: 1.5, lit: lit ? [Ink.barkLitDark, Ink.barkLit] : nil),
            ]
        }
        let outer = 6, inner = 7
        let surfaces = cold(lit: true) + cold(lit: false) + [
            GlyphSurface(ramp: [Ink.coreDark, Ink.core], dither: 0, emits: GlyphEmit(strength: 2, reach: .wide)),
            GlyphSurface(ramp: [Ink.core, Ink.coreHot], dither: 0, emits: GlyphEmit(strength: 1.5, reach: .near)),
        ]

        // One half of the scene, 290 pt tall from `top`, in the cold surfaces from `first`.
        let height = 290, halves = [(top: 0, first: 0), (top: 310, first: 3)]
        let core = (x: 120.0, y: 196.0)
        func stoneTop(_ x: Int) -> Double { 206 + 14 * sin(Double(x) / 31) + 6 * sin(Double(x) / 11 + 1) }
        var still: [GlyphToneCell] = []
        for half in halves {
            let air = half.first, stone = half.first + 1, bark = half.first + 2
            for y in 0..<height {
                for x in 0..<columns {
                    let row = half.top + y
                    if Double(y) >= stoneTop(x) {
                        // Lit from above: light at its top edge, darker into it.
                        let depth = (Double(y) - stoneTop(x)) / Double(height - 200)
                        still.append(GlyphToneCell(column: x, row: row, tone: tone(0.42 - 0.34 * depth), surface: stone))
                    } else if let stem = [(72, 6), (160, 9)].first(where: { x >= $0.0 && x < $0.0 + $0.1 }), y >= 16 {
                        let u = Double(x - stem.0) / Double(stem.1 - 1)
                        still.append(GlyphToneCell(column: x, row: row, tone: tone(0.32 - 0.22 * u), surface: bark))
                    } else {
                        // A dark air, a little lighter toward its top.
                        still.append(GlyphToneCell(
                            column: x, row: row, tone: tone(0.16 - 0.1 * Double(y) / Double(height)), surface: air))
                    }
                }
            }
        }
        // The cores breathe from a glow to a blaze and back, a cosine over the loop so its seam does not jump.
        let frames = 48
        let breath = (0..<frames).map { frame -> [GlyphToneCell] in
            let swell = 0.5 - 0.5 * cos(Double(frame) / Double(frames) * 2 * Double.pi)
            return halves.flatMap { half -> [GlyphToneCell] in
                (-14..<14).flatMap { dy -> [GlyphToneCell] in
                    (-20..<20).compactMap { dx -> GlyphToneCell? in
                        let e = pow((Double(dx) + 0.5) / 20, 2) + pow((Double(dy) + 0.5) / 14, 2)
                        guard e < 1 else { return nil }
                        let hot = e < 0.3
                        let level = hot ? 0.55 + 0.45 * swell : 0.3 + 0.5 * swell * (1 - e)
                        return GlyphToneCell(
                            column: Int(core.x) + dx, row: half.top + Int(core.y) + dy, tone: tone(level),
                            surface: hot ? inner : outer)
                    }
                }
            }
        }
        return theme(
            "light", toned: toned, stops: stops,
            stack: [
                layer("scene", kind: .still, every: 1, frames: [still]),
                layer("cores", kind: .loop, every: 3, frames: breath),
            ],
            glow: GlyphGlow(near: .init(reach: 16, gain: 3), wide: .init(reach: 64, gain: 3), haze: 0.1),
            surfaces: surfaces)
    }
}
