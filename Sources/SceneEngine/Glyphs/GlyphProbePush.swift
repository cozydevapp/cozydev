import Foundation
import CozyCore

extension GlyphProbe {
    /// The rungs of `push-<n>`: the end's measuring raises n until a frame takes over 2 ms in full screen.
    static let pushes = Array(1...8)

    /// The tone cells one of `push`'s loops lays a frame, R15's starting cap on what loops and clips lay.
    static let pushLoopCells = 32_000

    /// The scene pushed toward its limit, in three things that grow together with `n` (1 to 8), each in the grain of
    /// half a point:
    /// - `n` loops in step 1, each laying `pushLoopCells` tone cells a frame and changing every tick, half of each
    ///   feeding the glow's near reach;
    /// - `n` eighths of the tone grid's rows in a still of step 1 from the top, the rest in a still of step 4;
    /// - a cloud in tone of `n × 32 768` points on a sphere's shell that turns once in 30 s, so `push-8` holds
    ///   `GlyphCaps.charCloudPoints`.
    /// Its twin (`-plain`) is an empty stack, as every entry is tone.
    static func push(_ n: Int, toned: Bool) -> GlyphTheme {
        enum Ink { static let ground = 0, dark = 1, light = 2, litDark = 3, lit = 4, emberDark = 5, ember = 6 }
        let stops: [GlyphInks.Stop] = [
            GlyphInks.Stop(elevation: -18, side: .both, colours: [
                RGB(r: 4, g: 6, b: 12), RGB(r: 10, g: 14, b: 26), RGB(r: 100, g: 120, b: 160),
                RGB(r: 40, g: 20, b: 8), RGB(r: 250, g: 180, b: 90), RGB(r: 90, g: 30, b: 8), RGB(r: 255, g: 210, b: 130),
            ]),
            GlyphInks.Stop(elevation: -4, side: .both, colours: [
                RGB(r: 24, g: 16, b: 30), RGB(r: 40, g: 26, b: 46), RGB(r: 200, g: 140, b: 150),
                RGB(r: 70, g: 30, b: 14), RGB(r: 255, g: 190, b: 110), RGB(r: 110, g: 36, b: 10), RGB(r: 255, g: 220, b: 140),
            ]),
            GlyphInks.Stop(elevation: 10, side: .both, colours: [
                RGB(r: 130, g: 150, b: 160), RGB(r: 70, g: 90, b: 110), RGB(r: 210, g: 224, b: 232),
                RGB(r: 130, g: 90, b: 50), RGB(r: 255, g: 230, b: 170), RGB(r: 140, g: 60, b: 20), RGB(r: 255, g: 236, b: 170),
            ]),
        ]
        let field = 0, glowing = 1, shell = 2
        let surfaces = [
            GlyphSurface(
                ramp: [Ink.dark, Ink.light], dither: 1, grain: 0.5, threshold: .blue, takes: 2,
                lit: [Ink.litDark, Ink.lit]),
            GlyphSurface(
                ramp: [Ink.emberDark, Ink.ember], dither: 1, grain: 0.5, threshold: .blue,
                emits: GlyphEmit(strength: 1, reach: .near)),
            GlyphSurface(
                ramp: [Ink.dark, Ink.light], dither: 1, grain: 0.5, threshold: .bayer, takes: 1,
                gloss: GlyphSurface.Gloss(strength: 0.5, tightness: 16)),
        ]

        // The stills: n eighths of the rows in step 1 from the top, the rest in step 4.
        let fine = rows * n / 8
        let fineCells = (0..<fine).flatMap { r in
            (0..<columns).map { c in
                GlyphToneCell(
                    column: c, row: r, tone: tone(0.25 + 0.2 * sin(Double(c) / 17 + Double(r) / 41)), surface: field)
            }
        }
        let coarseCells = ((fine + 3) / 4..<rows / 4).flatMap { r in
            (0..<columns / 4).map { c in
                GlyphToneCell(
                    column: c, row: r, tone: tone(0.25 + 0.2 * sin(Double(c) / 4 + Double(r) / 10)), surface: field)
            }
        }
        var stack: [GlyphEntry] = [
            layer("fine", kind: .still, every: 1, frames: [fineCells]),
            layer("coarse", kind: .still, every: 1, frames: [coarseCells], step: 4),
        ]

        // The loops: 160 × 200 tone cells each, a band of tone sweeping across them, changing every tick; their left
        // half feeds the glow.
        let frames = 8, width = 160, height = pushLoopCells / 160
        for k in 0..<n {
            let left = (k % 2) * (columns - width), top = (k * 57) % (rows - height)
            let laid = (0..<frames).map { frame -> [GlyphToneCell] in
                let phase = Double(frame) / Double(frames) * 2 * Double.pi + Double(k)
                return (0..<height).flatMap { y in
                    (0..<width).map { x in
                        let level = 0.5 + 0.4 * sin(Double(x) / 13 + Double(y) / 29 + phase)
                        return GlyphToneCell(
                            column: left + x, row: top + y, tone: tone(level), surface: x < width / 2 ? glowing : field)
                    }
                }
            }
            stack.append(layer("loop-\(k)", kind: .loop, every: 1, frames: laid))
        }

        // The cloud: n × 32 768 points spread evenly over a shell 100 pt across at the canvas's middle, each with
        // its shell's normal, turning once in 30 s.
        let count = n * 32_768, unit = 1.0 / 2048, radius = 1.9
        var records = Data()
        let golden = Double.pi * (3 - 5.0.squareRoot())
        for i in 0..<count {
            let y = 1 - 2 * (Double(i) + 0.5) / Double(count), ring = (1 - y * y).squareRoot()
            let normal = SIMD3(cos(golden * Double(i)) * ring, y, sin(golden * Double(i)) * ring)
            let at = normal * radius
            func step(_ v: Double) -> Int { Int((v / unit).rounded()) }
            GlyphCloudPoint(
                x: step(at.x), y: step(at.y), z: step(at.z), light: 230, size: 8, ink: Ink.light,
                normal: GlyphCloudPoint.code(of: normal), material: shell
            ).append(to: &records)
        }
        let model = GlyphCloud(
            camera: GlyphCamera(
                eye: [0, 0, -10], look: [0, 0, 0], fov: 60, centre: [120, 300],
                motion: .turn(ticks: 30 * 24, pivot: [0, 0], reverse: false)),
            unit: unit, fog: [9, 8], sizeAt: 10, light: [-0.5, 0.7, -0.5], ambient: 0.15, back: 0.3, lit: 0,
            emitters: 0, tone: true)
        stack.append(.layer(GlyphLayer(
            name: "shell", kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: count)],
            cells: records, cloud: model)))

        return theme(
            "push-\(n)", toned: toned, stops: stops, stack: stack,
            glow: GlyphGlow(near: .init(reach: 16, gain: 2), wide: .init(reach: 64, gain: 2), haze: 0.1),
            surfaces: surfaces)
    }
}
