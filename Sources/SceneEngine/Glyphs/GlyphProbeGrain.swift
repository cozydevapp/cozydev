import Foundation
import CozyCore

extension GlyphProbe {
    /// The grain: four bands side by side, each the same two inks far apart in a surface of its own, from the left
    /// Bayer at 0.5 pt, Bayer at 1 pt, blue noise at 0.5 pt and blue noise at 1 pt. Each band holds a still of one slow
    /// gradient from tone 0 at its top to 1 low down, and under it a block that breathes from dark to light and back
    /// over 6 s, so the dots are seen lighting and going out in their threshold's order. A small smooth patch under the
    /// bands feeds the near reach, and the bands take a little of it, so that light is reachable.
    static func grain(toned: Bool) -> GlyphTheme {
        enum Ink { static let ground = 0, dark = 1, light = 2, emberDark = 3, ember = 4 }
        let stops: [GlyphInks.Stop] = [
            GlyphInks.Stop(elevation: -18, side: .both, colours: [
                RGB(r: 6, g: 8, b: 14), RGB(r: 10, g: 14, b: 26), RGB(r: 150, g: 170, b: 210),
                RGB(r: 40, g: 24, b: 10), RGB(r: 255, g: 190, b: 100),
            ]),
            GlyphInks.Stop(elevation: -4, side: .both, colours: [
                RGB(r: 28, g: 20, b: 34), RGB(r: 40, g: 26, b: 46), RGB(r: 244, g: 172, b: 120),
                RGB(r: 80, g: 40, b: 20), RGB(r: 255, g: 210, b: 130),
            ]),
            GlyphInks.Stop(elevation: 10, side: .both, colours: [
                RGB(r: 140, g: 170, b: 190), RGB(r: 46, g: 64, b: 90), RGB(r: 236, g: 240, b: 236),
                RGB(r: 120, g: 90, b: 50), RGB(r: 255, g: 240, b: 190),
            ]),
        ]
        let bands: [(GlyphSurface.Threshold, Double)] = [(.bayer, 0.5), (.bayer, 1), (.blue, 0.5), (.blue, 1)]
        var surfaces = bands.map { threshold, grain in
            GlyphSurface(ramp: [Ink.dark, Ink.light], dither: 1, grain: grain, threshold: threshold, takes: 1)
        }
        surfaces.append(GlyphSurface(
            ramp: [Ink.emberDark, Ink.ember], dither: 0, emits: GlyphEmit(strength: 1, reach: .near)))
        let ember = surfaces.count - 1

        let width = 55, gap = 4, left = 4
        let gradientTop = 16, gradientRows = 360, breathTop = 396, breathRows = 120
        func band(_ index: Int, rows: Range<Int>, tone: (Int) -> Int) -> [GlyphToneCell] {
            let column = left + index * (width + gap)
            return rows.flatMap { row in
                (column..<column + width).map { GlyphToneCell(column: $0, row: row, tone: tone(row), surface: index) }
            }
        }
        let gradient = (0..<bands.count).flatMap { index in
            band(index, rows: gradientTop..<gradientTop + gradientRows) {
                tone(Double($0 - gradientTop) / Double(gradientRows - 1))
            }
        }
        // From nearly nothing to nearly full and back, a cosine over the loop so its seam does not jump.
        let frames = 48
        let breath = (0..<frames).map { frame -> [GlyphToneCell] in
            let level = tone(0.5 - 0.46 * cos(Double(frame) / Double(frames) * 2 * Double.pi))
            return (0..<bands.count).flatMap { band($0, rows: breathTop..<breathTop + breathRows) { _ in level } }
        }
        let patch = (540..<556).flatMap { row in
            (100..<140).map { GlyphToneCell(column: $0, row: row, tone: tone(0.9), surface: ember) }
        }
        return theme(
            "grain", toned: toned, stops: stops,
            stack: [
                layer("gradient", kind: .still, every: 1, frames: [gradient]),
                layer("breath", kind: .loop, every: 3, frames: breath),
                layer("ember", kind: .still, every: 1, frames: [patch]),
            ],
            glow: GlyphGlow(near: .init(reach: 16, gain: 2)), surfaces: surfaces)
    }
}
