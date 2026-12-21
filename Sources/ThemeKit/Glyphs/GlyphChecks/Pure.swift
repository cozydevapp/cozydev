import CozyCore
import Foundation

/// pure: a draw function is a pure function of its frame's number. The studio bakes only the frames a picture needs
/// (`GlyphBake.theme(loopTicks:)`), so a draw that keeps something between its calls would show the studio another
/// theme than the app's. Each loop's first, middle and last frames are baked alone, and every layer of those bakes is
/// held to the whole bake's: a loop on the frame the tick shows, a clip on its first, middle and last frames, a still
/// and parts whole (a draw may keep state that another layer's reads).
///
/// Cells are compared by what they draw, never by their ink's number (ruling 8): inks are numbered in the order they
/// are first used, which a bake of fewer frames changes without any draw keeping state. A tone layer's frame is held
/// to the whole bake's by its tone cells at their places (R28), each by its tone, coverage and what its surface draws;
/// a point of a cloud in tone by what its surface draws too.
extension GlyphCheck {
    /// What a cell draws: a shade and its factor, a light's strength, whether it lays, the reach it feeds and its
    /// ink's colour at every stop, or a put's mark, size, through, ground, tile, whether it emits and its ink's colour
    /// at every stop.
    struct Drawn: Equatable {
        var shade: Bool, factor: Int, mark: Int, size: Int, through: Int, ground: Int, tile: Bool, emits: Bool
        var strength: Int, lays: Bool, feeds: GlyphReach?
        var colours: [RGB]
    }

    static func drawn(_ cell: GlyphCell, inks: GlyphInks) -> Drawn {
        let ink: Int? = cell.isLight ? cell.lightInk : cell.isShade ? nil : cell.ink
        let colours = ink.map { ink in
            inks.stops.map { $0.colours.indices.contains(ink) ? $0.colours[ink] : RGB(r: 0, g: 0, b: 0) }
        } ?? []
        return Drawn(
            shade: cell.isShade, factor: cell.factor, mark: cell.markNumber, size: cell.size, through: cell.through,
            ground: cell.ground, tile: cell.tile, emits: cell.emits, strength: cell.strength, lays: cell.lays,
            feeds: cell.feeds, colours: colours)
    }

    /// What a free mark draws: everything its bits hold but its ink's number, and its ink's colour at every stop.
    struct FreeDrawn: Equatable {
        var raw: UInt64, high: UInt32
        var colours: [RGB]
    }

    static func drawn(_ mark: GlyphFreeMark, inks: GlyphInks) -> FreeDrawn {
        FreeDrawn(
            raw: mark.raw & ~(UInt64(0xfff) << 44), high: mark.high,
            colours: inks.stops.map { $0.colours.indices.contains(mark.ink) ? $0.colours[mark.ink] : RGB(r: 0, g: 0, b: 0) })
    }

    /// What a cloud's point draws: its place, light, size, normal and ink's colour at every stop, never the ink's number,
    /// and in a cloud in characters what its material draws (its characters, gain, dim and its ground's colour at every
    /// stop), never the material's number; in a cloud in tone what its surface draws, never the surface's number.
    struct CloudDrawn: Equatable {
        var x: Int, y: Int, z: Int, light: Int, size: Int, normal: Int?
        var colours: [RGB]
        var material: MaterialDrawn?
        var surface: SurfaceDrawn? = nil
    }

    /// What a surface draws: everything it says but its inks' numbers, and its ramp's and lit's colours at every stop.
    struct SurfaceDrawn: Equatable {
        var rest: GlyphSurface
        var ramp: [[RGB]], lit: [[RGB]]?
    }

    static func drawn(surface index: Int, theme: GlyphTheme) -> SurfaceDrawn? {
        guard theme.surfaces.indices.contains(index) else { return nil }
        var rest = theme.surfaces[index]
        let ramp = rest.ramp.map { colours(of: $0, in: theme.inks) }
        let lit = rest.lit.map { $0.map { colours(of: $0, in: theme.inks) } }
        rest.ramp = []
        rest.lit = nil
        return SurfaceDrawn(rest: rest, ramp: ramp, lit: lit)
    }

    /// What a tone cell draws: its tone, its coverage and what its surface draws.
    struct ToneDrawn: Equatable {
        var tone: Int, coverage: Int
        var surface: SurfaceDrawn?
    }

    /// What a material draws: its characters, darkest first, its gain and dim, and its ground's colour at every stop
    /// (none without a ground).
    struct MaterialDrawn: Equatable {
        var among: [Unicode.Scalar], gain: Double, dim: Double
        var ground: [RGB]?
    }

    static func colours(of ink: Int, in inks: GlyphInks) -> [RGB] {
        inks.stops.map { $0.colours.indices.contains(ink) ? $0.colours[ink] : RGB(r: 0, g: 0, b: 0) }
    }

    static func drawn(_ point: GlyphCloudPoint, chars: Bool, toned: Bool = false, theme: GlyphTheme) -> CloudDrawn {
        var material: MaterialDrawn?
        if chars, theme.materials.indices.contains(point.material) {
            let m = theme.materials[point.material]
            let set = Array((theme.chars?.set ?? "").unicodeScalars)
            material = MaterialDrawn(
                among: m.among.map { set.indices.contains($0) ? set[$0] : Unicode.Scalar(0) }, gain: m.gain, dim: m.dim,
                ground: m.ground.map { colours(of: $0, in: theme.inks) })
        }
        return CloudDrawn(
            x: point.x, y: point.y, z: point.z, light: point.light, size: point.size, normal: point.normal,
            colours: colours(of: point.ink, in: theme.inks), material: material,
            surface: toned ? drawn(surface: point.material, theme: theme) : nil)
    }

    /// How many of a cloud's points differ between two bakes, by their number, and one more if its head (camera, light,
    /// fog, emitters) does. A cloud is held whole: its points move, so no cell or place stands for one.
    static func cloudChanged(_ a: GlyphLayer, _ b: GlyphLayer, themes: (GlyphTheme, GlyphTheme)) -> Int {
        changed(cloudDrawn(a, theme: themes.0), cloudDrawn(b, theme: themes.1)) + (a.cloud == b.cloud ? 0 : 1)
    }

    /// What each of a cloud's points draws, by its number; a point in tone read with its surface's sixth bit (R9).
    static func cloudDrawn(_ layer: GlyphLayer, theme: GlyphTheme) -> [Int: CloudDrawn] {
        var out: [Int: CloudDrawn] = [:]
        let chars = layer.cloud?.chars ?? false, toned = layer.cloud?.tone ?? false
        for i in 0..<(layer.cells.count / GlyphCloudPoint.bytes) {
            let point = GlyphCloudPoint.at(i, in: layer.cells, inTone: toned)
            out[i] = drawn(point, chars: chars, toned: toned, theme: theme)
        }
        return out
    }

    /// The first, middle and last frame of a layer.
    static func ends(_ layer: GlyphLayer) -> [Int] {
        let n = layer.frames.count
        return n == 0 ? [] : Array(Set([0, n / 2, n - 1])).sorted()
    }

    /// `values` are the ones the whole was baked with, so each tick alone is baked as the same variant.
    static func pure(folder: URL, whole: GlyphTheme, values: [String: String] = [:]) throws -> [Finding] {
        let loops = whole.layers.filter { $0.kind == .loop }
        guard !loops.isEmpty else { return [] }
        let ticks = Set(loops.flatMap { loop in ends(loop).map { $0 * loop.every } }).sorted()
        var found: [String: Finding] = [:]
        var order: [String] = []
        for tick in ticks {
            // Baked alone in the whole bake's form and density, its cells compared by their places in that density's canvas.
            let alone = try GlyphBake.theme(
                folder: folder, values: values, loopTicks: tick...tick, wanted: whole.density, form: whole.canvas.form)
            for layer in whole.layers where found[layer.name] == nil {
                guard let other = alone.layers.first(where: { $0.name == layer.name }) else { continue }
                let frames: [Int]
                switch layer.kind {
                case .loop: frames = [GlyphPlayer.loopFrame(of: layer, tick: tick)]
                case .clip: frames = ends(layer)
                case .still, .parts: frames = Array(layer.frames.indices)
                }
                for frame in frames {
                    func tones(_ layer: GlyphLayer, _ theme: GlyphTheme) -> [Int: ToneDrawn] {
                        toneCells(layer, frame: frame).mapValues {
                            ToneDrawn(tone: $0.tone, coverage: $0.coverage, surface: drawn(surface: $0.surface, theme: theme))
                        }
                    }
                    let differs = layer.cloud != nil
                        ? cloudChanged(layer, other, themes: (whole, alone))
                        : layer.tone != nil
                        ? changed(tones(layer, whole), tones(other, alone))
                        : layer.free
                        ? changed(
                            records(layer, frame: frame, form: whole.canvas.form) { drawn($0, inks: whole.inks) },
                            records(other, frame: frame, form: alone.canvas.form) { drawn($0, inks: alone.inks) })
                        : changed(
                            places(layer, frame: frame, columns: whole.columns, rows: whole.rows) {
                                drawn($0, inks: whole.inks)
                            },
                            places(other, frame: frame, columns: whole.columns, rows: whole.rows) {
                                drawn($0, inks: alone.inks)
                            })
                    guard differs > 0 else { continue }
                    order.append(layer.name)
                    found[layer.name] = Finding(
                        rule: "pure", severity: .fail,
                        detail: "\(layer.kind.rawValue) \(layer.name): frame \(frame), baked with the loops drawn only "
                            + "on tick \(tick), differs from the whole bake's in \(differs) \(layer.cloud != nil ? "points" : layer.tone != nil ? "tone cells" : "cells"); a draw must not keep "
                            + "anything between its calls")
                    break
                }
            }
        }
        return order.compactMap { found[$0] }
    }
}
