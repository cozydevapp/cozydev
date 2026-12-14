import Foundation
import CozyCore

/// The engine probe's themes, made by hand before the file, the reader and the bake can carry tone (R14): with
/// `COZYDEV_DEV=1`, `COZYDEV_GLYPH_PROBE=<name>` shows one in place of `COZYDEV_THEME`'s, and `cozydev-theme probe`
/// shoots its frames. Each has a twin `<name>-plain`, the same theme with its tone entries taken out, so the toned
/// image's time is read as the compositor's line less the twin's (R13). Removed when the samples stand.
public enum GlyphProbe {
    /// The names the probe knows, twins included.
    public static var names: [String] { makers.keys.sorted() }

    /// The theme of `name`, or nil for a name the probe does not know.
    public static func theme(named name: String) -> GlyphTheme? { makers[name]?() }

    private static let makers: [String: () -> GlyphTheme] = [
        "block": { block(toned: true) },
        "block-plain": { block(toned: false) },
    ]

    // MARK: block

    /// Ink 0 the ground; 1 and 2 the dithered block's ramp; 3 and 4 its ramp where its light is mostly the glow's; 5
    /// and 6 the smooth block's.
    private enum Ink { static let ground = 0, dark = 1, light = 2, litDark = 3, litLight = 4, smoothDark = 5, smooth = 6 }

    /// The inks in the night, at dusk and by day, by the sun's elevation.
    private static let stops: [GlyphInks.Stop] = [
        GlyphInks.Stop(elevation: -18, side: .both, colours: [
            RGB(r: 8, g: 12, b: 20), RGB(r: 16, g: 24, b: 40), RGB(r: 70, g: 90, b: 130),
            RGB(r: 60, g: 40, b: 20), RGB(r: 250, g: 190, b: 90), RGB(r: 20, g: 30, b: 50), RGB(r: 230, g: 170, b: 80),
        ]),
        GlyphInks.Stop(elevation: -4, side: .both, colours: [
            RGB(r: 30, g: 24, b: 40), RGB(r: 60, g: 40, b: 60), RGB(r: 220, g: 130, b: 100),
            RGB(r: 90, g: 50, b: 30), RGB(r: 255, g: 210, b: 120), RGB(r: 70, g: 50, b: 70), RGB(r: 255, g: 190, b: 110),
        ]),
        GlyphInks.Stop(elevation: 10, side: .both, colours: [
            RGB(r: 150, g: 180, b: 200), RGB(r: 60, g: 80, b: 110), RGB(r: 230, g: 236, b: 240),
            RGB(r: 120, g: 90, b: 50), RGB(r: 255, g: 240, b: 190), RGB(r: 110, g: 130, b: 160), RGB(r: 255, g: 220, b: 150),
        ]),
    ]

    /// The common canvas of the engine's tone tests: 120 × 300 cells of 2 × 2 pt anchored top, a tone of 2, so the
    /// tone grid is 240 × 600 tone cells of 1 pt and lies in the strip right of the text.
    private static let canvas = GlyphCanvas(
        columns: 120, rows: 300, anchor: .top, cell: GlyphCellSize(width: 2, height: 2), densities: [1], tone: 2)

    /// A dithered block that breathes in a loop of 24 frames, 3 s a breath, beside a smooth block that glows: the
    /// smooth one feeds the near reach by its tone, and the dithered one takes that light, lighting more of its dots
    /// near it and turning to its lit ramp where the light is mostly the glow's. Without tone (`toned` false) it is the
    /// same theme with its two tone layers taken out.
    static func block(toned: Bool) -> GlyphTheme {
        let side = 56, row = 220
        let dithered = GlyphSurface(
            ramp: [Ink.dark, Ink.light], dither: 1, grain: 1, threshold: .bayer, takes: 2,
            lit: [Ink.litDark, Ink.litLight])
        let smooth = GlyphSurface(
            ramp: [Ink.smoothDark, Ink.smooth], dither: 0, emits: GlyphEmit(strength: 1, reach: .near))

        func square(tone: Int, surface: Int, column: Int) -> [GlyphToneCell] {
            (row..<row + side).flatMap { r in
                (column..<column + side).map { GlyphToneCell(column: $0, row: r, tone: tone, surface: surface) }
            }
        }
        let frames = 24
        let breath = (0..<frames).map { frame -> [GlyphToneCell] in
            // From a tone of 40 to 210 and back, a cosine over the loop so its seam does not jump.
            let phase = Double(frame) / Double(frames) * 2 * Double.pi
            let tone = Int((125 - 85 * cos(phase)).rounded())
            return square(tone: tone, surface: 0, column: 40)
        }
        let glowing = [square(tone: 220, surface: 1, column: 40 + side + 8)]

        let stack: [GlyphEntry] = toned
            ? [layer("breath", kind: .loop, every: 3, frames: breath), layer("glowing", kind: .still, every: 1, frames: glowing)]
            : []
        let name = toned ? "block" : "block-plain"
        return GlyphTheme(
            name: name, title: name, author: "probe", license: "MIT", version: "1", canvas: canvas,
            rim: [RimStop(elevation: 0, alpha: 0.5)], inks: GlyphInks(stops: stops), stack: stack,
            glow: GlyphGlow(near: .init(reach: 24, gain: 3)), surfaces: [dithered, smooth])
    }

    /// A tone layer of `kind` whose frames hold `frames`' tone cells, one after another.
    private static func layer(_ name: String, kind: GlyphLayer.Kind, every: Int, frames: [[GlyphToneCell]]) -> GlyphEntry {
        var data = Data(), laid: [GlyphFrame] = []
        for list in frames {
            laid.append(GlyphFrame(first: data.count / GlyphToneCell.recordBytes, shades: 0, puts: list.count))
            for cell in list { cell.append(to: &data) }
        }
        return .layer(GlyphLayer(
            name: name, kind: kind, every: every, frames: laid, cells: data, tone: GlyphToneLayer()))
    }
}
