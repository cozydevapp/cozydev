import Foundation
import CozyCore

extension GlyphProbe {
    /// Twelve stills over each other, each a tone cell on every one of the canvas's 240 × 600, for R3's question
    /// whether the tone grid's standing part is worth keeping between frames: today every showing still is laid again
    /// each frame. The first is a full air of dots in blue noise; the ten after it are lifts, each a soft shaft of light
    /// at its own angle, which add up where they cross; the last is a mist in Bayer's dots that sinks in bands into what
    /// lies under it. A small core breathing in a loop over them keeps the scene drawn every frame and feeds the near
    /// reach, which the air and the mist take.
    static func stills(toned: Bool) -> GlyphTheme {
        enum Ink { static let ground = 0, air = 1, airLight = 2, mist = 3, mistLight = 4, coreDark = 5, core = 6 }
        let stops: [GlyphInks.Stop] = [
            GlyphInks.Stop(elevation: -18, side: .both, colours: [
                RGB(r: 4, g: 6, b: 12), RGB(r: 6, g: 10, b: 20), RGB(r: 110, g: 130, b: 170),
                RGB(r: 12, g: 16, b: 26), RGB(r: 150, g: 160, b: 186), RGB(r: 60, g: 30, b: 10), RGB(r: 255, g: 196, b: 110),
            ]),
            GlyphInks.Stop(elevation: -4, side: .both, colours: [
                RGB(r: 24, g: 16, b: 30), RGB(r: 34, g: 22, b: 42), RGB(r: 226, g: 150, b: 126),
                RGB(r: 46, g: 30, b: 50), RGB(r: 240, g: 196, b: 170), RGB(r: 90, g: 44, b: 20), RGB(r: 255, g: 214, b: 140),
            ]),
            GlyphInks.Stop(elevation: 10, side: .both, colours: [
                RGB(r: 130, g: 160, b: 180), RGB(r: 60, g: 84, b: 110), RGB(r: 226, g: 234, b: 236),
                RGB(r: 96, g: 120, b: 140), RGB(r: 246, g: 248, b: 244), RGB(r: 130, g: 96, b: 50), RGB(r: 255, g: 242, b: 196),
            ]),
        ]
        let air = 0, mist = 1, core = 2
        let surfaces = [
            GlyphSurface(ramp: [Ink.air, Ink.airLight], dither: 1, grain: 1, threshold: .blue, takes: 1),
            GlyphSurface(ramp: [Ink.mist, Ink.mistLight], dither: 1, grain: 1, threshold: .bayer, takes: 1),
            GlyphSurface(ramp: [Ink.coreDark, Ink.core], dither: 0, emits: GlyphEmit(strength: 1.2, reach: .near)),
        ]
        func full(_ cell: (Int, Int) -> GlyphToneCell) -> [GlyphToneCell] {
            (0..<rows).flatMap { y in (0..<columns).map { x in cell(x, y) } }
        }
        let base = full { x, y in
            GlyphToneCell(column: x, row: y, tone: tone(0.04 + 0.14 * Double(y) / Double(rows)), surface: air)
        }
        // Ten shafts falling steeply from the upper left, from 62 to 71 degrees under the level, each leaving the top
        // edge 32 pt right of the one before and of its own width.
        let shafts = (0..<10).map { k -> [GlyphToneCell] in
            let angle = (62 + Double(k)) * Double.pi / 180
            let through = (x: -100 + 32 * Double(k), y: 0.0)
            let normal = (x: -sin(angle), y: cos(angle)), width = 5 + 3 * Double(k % 4)
            return full { x, y in
                let d = (Double(x) - through.x) * normal.x + (Double(y) - through.y) * normal.y
                return GlyphToneCell(column: x, row: y, tone: tone(0.22 * exp(-pow(d / width, 2))), surface: air)
            }
        }
        let veil = full { x, y in
            let band = 0.5 + 0.5 * sin(Double(y) / 34 + Double(x) / 120)
            return GlyphToneCell(
                column: x, row: y, tone: tone(0.25 + 0.15 * band), surface: mist, coverage: coverage(0.1 + 0.45 * band))
        }
        let frames = 48
        let breath = (0..<frames).map { frame -> [GlyphToneCell] in
            let level = tone(0.55 - 0.4 * cos(Double(frame) / Double(frames) * 2 * Double.pi))
            return (470..<486).flatMap { y in
                (110..<134).map { GlyphToneCell(column: $0, row: y, tone: level, surface: core) }
            }
        }
        var stack = [layer("air", kind: .still, every: 1, frames: [base])]
        for (k, shaft) in shafts.enumerated() {
            stack.append(layer("shaft\(k)", kind: .still, every: 1, frames: [shaft], lift: true))
        }
        stack.append(layer("mist", kind: .still, every: 1, frames: [veil]))
        stack.append(layer("core", kind: .loop, every: 3, frames: breath))
        return theme(
            "stills", toned: toned, stops: stops, stack: stack, glow: GlyphGlow(near: .init(reach: 16, gain: 2)),
            surfaces: surfaces)
    }
}
