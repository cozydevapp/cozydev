import Foundation

/// The caps a glyph theme is held to. The reader refuses a file past any of them; `use` says how near a theme stands.
public enum GlyphCaps {
    public static let fileBytes = 6 << 20
    public static let headBytes = 1 << 20
    /// The sum of every block's unpacked length.
    public static let decodedBytes = 16 << 20
    /// Cells and free marks drawn a frame: the sum of each loop's and clip's largest frame and of each free layer's
    /// largest frame, a free still's too.
    public static let cellsAFrame = 8000
    public static let columns = 128
    public static let rows = 512
    public static let stack = 24
    public static let inks = 4096
    public static let inkStops = 8
    public static let ticksASecond = 24
    public static let loopTicks = 120 * ticksASecond
    public static let clipTicks = 30 * ticksASecond
    public static let waves = 16
    public static let particles = 512
    /// A grid particle's places a tick (its `tail`), its sway's reach in cells and its sway's period in seconds.
    public static let tail = 4
    public static let swayAmount: ClosedRange<Double> = 0...16
    public static let swayPeriod: ClosedRange<Double> = 0.5...120
    public static let rampSteps = 8
    /// What the free marks may cover a frame, in square points: the sum over the free layers of the largest summed
    /// `GlyphFreeMark.area` of any of a layer's frames. Four times a strip of 240 × 600 pt.
    public static let freeArea = 576_000
    /// The largest a free mark may be, in points across.
    public static let freeMarkPoints: Double = 32
    /// The glow's bounds: a near reach and a wide one in points, a reach's gain, the haze, and a layer's emit strength.
    public static let nearReach: ClosedRange<Double> = 3...16
    public static let wideReach: ClosedRange<Double> = 16...64
    public static let glowGain: ClosedRange<Double> = 0...16
    public static let haze: ClosedRange<Double> = 0...1
    public static let emitStrength: ClosedRange<Double> = 0...4

    /// The bounds of a reach of the glow, in points.
    public static func reach(_ reach: GlyphReach) -> ClosedRange<Double> { reach == .near ? nearReach : wideReach }

    /// What a theme's free marks may cover a frame, in square points: each free layer's largest summed area of a
    /// frame, added up. A frame reaching past its layer's records counts only those it holds.
    public static func freeArea(of theme: GlyphTheme) -> Double {
        theme.layers.filter(\.free).reduce(0) { sum, layer in
            let held = layer.cells.count / GlyphFreeMark.bytes
            return sum + (layer.frames.map { frame in
                let first = max(0, min(frame.first, held))
                return (first..<max(first, min(frame.first + frame.cells, held))).reduce(0) {
                    $0 + GlyphFreeMark.at($1, in: layer.cells).area
                }
            }.max() ?? 0)
        }
    }

    /// What the theme uses of each counted cap, the whole scene's first.
    public static func use(of theme: GlyphTheme, fileBytes: Int) -> [CapUse] {
        func whole(_ name: String, _ used: Int, _ cap: Int) -> CapUse {
            CapUse(name: name, used: used, cap: cap, wholeScene: true)
        }
        var fullest: [String: (used: Int, holder: String?)] = [:]
        func see(_ cap: String, _ used: Int, _ holder: String) {
            if used > fullest[cap, default: (0, nil)].used { fullest[cap] = (used, holder) }
        }
        func held(_ name: String, _ cap: Int) -> CapUse {
            let seen = fullest[name] ?? (0, nil)
            return CapUse(name: name, used: seen.used, cap: cap, holder: seen.holder)
        }

        let layers = theme.layers
        let drawn = layers.filter { $0.free || $0.kind == .loop || $0.kind == .clip }
        for layer in layers {
            let ticks = layer.frames.count * layer.every
            if layer.kind == .loop { see("ticks a loop plays", ticks, layer.name) }
            if layer.kind == .clip { see("ticks a clip plays", ticks, layer.name) }
        }
        for entry in theme.stack {
            guard case .field(let name, let field, _, _) = entry else { continue }
            switch field {
            case .waves(let waves): see("waves in a field", waves.waves.count, name)
            case .tone(let tone): see("steps in a ramp", tone.ramp.count, name)
            case .particles(let particles): see("particles in a field", particles.count, name)
            }
        }
        return [
            whole("file bytes", fileBytes, Self.fileBytes),
            whole("head bytes", GlyphFile.headBytes(of: theme), headBytes),
            whole("decoded bytes", layers.reduce(0) { $0 + $1.cells.count }, decodedBytes),
            whole("cells a frame", drawn.reduce(0) { $0 + ($1.frames.map(\.cells).max() ?? 0) }, cellsAFrame),
            whole("free marks' area a frame", Int(freeArea(of: theme).rounded(.up)), freeArea),
            whole("canvas columns", theme.canvas.columns, columns),
            whole("canvas rows", theme.canvas.rows, rows),
            whole("stack entries", theme.stack.count, stack),
            whole("inks", theme.inks.count, inks),
            whole("ink stops", theme.inks.stops.count, inkStops),
            held("ticks a loop plays", loopTicks),
            held("ticks a clip plays", clipTicks),
            held("waves in a field", waves),
            held("steps in a ramp", rampSteps),
            held("particles in a field", particles),
        ]
    }
}
