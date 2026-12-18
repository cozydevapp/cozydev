import CozyCore
import Foundation
import SceneEngine

/// The question and the urgency, judged block by block in the canvas's core of a window with text, or in the whole of
/// a view without text, a block 3 points on the screen whatever the theme's cell and density: A1, that each shows in
/// enough blocks, A2, that the urgency is more than the question, A3, that the question shows soon after it arrives,
/// A4 (A1's question and urgency in each crop of a screen form) and A5, that the question shows clear of the
/// desktop's own things.
extension GlyphCheck {
    /// A1's and A3's least count of blocks that must differ in density 1's window.
    static let blocksAtOne = 40
    /// A block's side in the pixels of a shot: `GlyphGrid.unit` points on the screen, two pixels a point.
    static let blockSide = Int(GlyphGrid.unit) * GlyphShot.scale

    /// A1's and A3's least count of blocks that must differ in the window of `density`, whose core is `density` times
    /// as wide and as high on the screen: `blocksAtOne` times its square, rounded.
    static func cellsThatShow(at density: Double) -> Int {
        let d = density.isFinite ? min(max(density, 1), GlyphCaps.densest) : 1
        return Int((Double(blocksAtOne) * d * d).rounded())
    }
    /// A block differs when the mean of a channel over its pixels differs by more than this.
    static let channelStep: Float = 24
    /// A2: the urgency's summed difference must be at least this many times the question's.
    static let urgencyOverQuestion: Float = 1.3
    /// A3: the ticks after the question arrives at which it must show.
    static let showsWithin = 72

    /// A5: the bands of a 1512 × 982 desktop its own things cover, each its name, its edge and its width in points
    /// from that edge: the icons' column at the right, Stage Manager's strip at the left, the Dock at the bottom and
    /// the menu bar at the top. Measured on a 14-inch MacBook Pro with the Dock at the bottom: the menu bar and the
    /// Dock are the screen's frame less its visible frame. The icons' column is worked out from Finder's icon size
    /// and grid spacing, not seen; Stage Manager's strip is still an estimate.
    static let desktop: [(name: String, edge: Edge, points: Double)] = [
        ("the icons' column", .right, 120), ("Stage Manager", .left, 140), ("the Dock", .bottom, 53),
        ("the menu bar", .top, 33),
    ]

    enum Edge: String {
        case right, left, bottom, top
    }

    /// The region a view's blocks are counted in: the whole window without text, else the core.
    static func measured(theme: GlyphTheme, options: ShotOptions, tick: Int) throws -> PixelRect {
        if options.noText { return PixelRect(x: 0, y: 0, w: options.width * GlyphShot.scale, h: options.height * GlyphShot.scale) }
        return try GlyphShot.rect("core", theme: theme, options: options, tick: tick, scale: GlyphShot.scale)
    }

    /// Of the blocks the question changes in a view of `width` × `height` points (their numbers, row by row over
    /// `columns`), how many lie in each of `desktop`'s bands, and how many in none of them: a block lies in a band when
    /// its centre does, and a block in a corner, where two bands meet, is counted once, in the band whose edge is nearer.
    static func underTheDesktop(_ blocks: [Int], columns: Int, width: Int, height: Int) -> (bands: [Int], clear: Int) {
        var bands = [Int](repeating: 0, count: desktop.count), clear = 0
        for block in blocks {
            let x = (Double(block % columns) + 0.5) * GlyphGrid.unit, y = (Double(block / columns) + 0.5) * GlyphGrid.unit
            var nearest: (band: Int, distance: Double)?
            for (i, band) in desktop.enumerated() {
                let distance: Double
                switch band.edge {
                case .right: distance = Double(width) - x
                case .left: distance = x
                case .bottom: distance = Double(height) - y
                case .top: distance = y
                }
                if distance <= band.points, distance < nearest?.distance ?? .infinity { nearest = (i, distance) }
            }
            if let nearest { bands[nearest.band] += 1 } else { clear += 1 }
        }
        return (bands, clear)
    }

    /// Each block's mean colour over the core, row by row, as the window shows it over the ink: blocks `blockSide`
    /// pixels a side from the core's top left, a part block at its right or bottom edge left out.
    static func coreCells(_ image: RGBAImage, core: PixelRect) -> [SIMD3<Float>] {
        let side = blockSide
        let columns = core.w / side, rows = core.h / side
        let ink = SIMD3<Float>(Float(Contrast.ink.0), Float(Contrast.ink.1), Float(Contrast.ink.2))
        var cells = [SIMD3<Float>](repeating: .zero, count: columns * rows)
        let share = 1 / Float(side * side)
        image.pixels.withUnsafeBufferPointer { p in
            for row in 0..<rows {
                for column in 0..<columns {
                    var sum = SIMD3<Float>.zero
                    for dy in 0..<side {
                        var i = ((core.y + row * side + dy) * image.width + core.x + column * side) * 4
                        for _ in 0..<side {
                            let under = 1 - Float(p[i + 3]) / 255
                            sum += SIMD3(Float(p[i]), Float(p[i + 1]), Float(p[i + 2])) + ink * under
                            i += 4
                        }
                    }
                    cells[row * columns + column] = sum * share
                }
            }
        }
        return cells
    }

    /// How many blocks of two cores differ (by more than `channelStep` in a channel), and the summed largest channel
    /// difference over every block.
    static func difference(_ a: [SIMD3<Float>], _ b: [SIMD3<Float>]) -> (cells: Int, sum: Float) {
        var cells = 0, sum: Float = 0
        for (x, y) in zip(a, b) {
            let d = max(abs(x.x - y.x), abs(x.y - y.y), abs(x.z - y.z))
            sum += d
            if d > channelStep { cells += 1 }
        }
        return (cells, sum)
    }

    /// The numbers of the blocks two cores differ in, as `difference` counts them.
    static func differing(_ a: [SIMD3<Float>], _ b: [SIMD3<Float>]) -> [Int] {
        zip(a, b).enumerated().compactMap { i, pair in
            let (x, y) = pair
            return max(abs(x.x - y.x), abs(x.y - y.y), abs(x.z - y.z)) > channelStep ? i : nil
        }
    }

    /// The most ticks `weakestTick` looks over: ten seconds.
    static let weakestReach = 240

    /// The tick at which `signal` ("asking" or "urgent") shows least: its loops are the loop layers whose `when` holds
    /// the atom itself, and with none it is 0. Otherwise every tick from 0 to the least common multiple of their rounds
    /// (capped at `weakestReach`), in steps of the smallest `every` among them, is drawn still at the night moment,
    /// clear, with the signal and with what it is judged against (nothing for the question, the question for the
    /// urgency), and the tick whose cores differ least in sum is the weakest; the first of equals. In the window of the
    /// theme's density, or in `view` when one is given.
    static func weakestTick(_ signal: String, theme: GlyphTheme, view: View? = nil, renderer: SceneRenderer) throws -> Int {
        let loops = theme.stack.compactMap { entry -> GlyphLayer? in
            guard case .layer(let layer) = entry, layer.kind == .loop, !layer.frames.isEmpty,
                layer.when.contains(signal)
            else { return nil }
            return layer
        }
        guard !loops.isEmpty else { return 0 }
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        var round = 1
        for layer in loops {
            let own = layer.frames.count * max(layer.every, 1)
            round = min(round / gcd(round, own) * own, weakestReach)
        }
        let step = loops.map { max($0.every, 1) }.min() ?? 1
        let ticks = Array(stride(from: 0, to: round, by: step))
        guard ticks.count > 1, let last = ticks.last else { return 0 }  // a round of one tick has nothing to choose

        // One run a side, stepped through every candidate: the scene's clock is the same in both, so each pair of
        // frames is drawn at one moment of the world.
        let weather = Contrast.weathers[0].1
        let seconds = Double(last) / 24
        let against = signal == "urgent" ? "asking" : ""
        let d = theme.density
        let quiet = try options(at: night, weather: weather, seconds: seconds, still: true, density: d, view: view)
        let core = try measured(theme: theme, options: quiet, tick: 0)
        let shown = try GlyphShotRun(
            theme: theme,
            options: try options(
                at: night, weather: weather, signals: signal, seconds: seconds, still: true, density: d, view: view),
            signalsAt: 0)
        let base = try GlyphShotRun(
            theme: theme,
            options: try options(
                at: night, weather: weather, signals: against, seconds: seconds, still: true, density: d, view: view),
            signalsAt: 0)
        var weakest = 0, least = Float.infinity
        for tick in ticks {
            let a = coreCells(try shown.draw(tick: tick, still: true, renderer: renderer), core: core)
            let b = coreCells(try base.draw(tick: tick, still: true, renderer: renderer), core: core)
            let sum = difference(a, b).sum
            if sum < least { (weakest, least) = (tick, sum) }
        }
        return weakest
    }

    /// A1, A2, A5, R1 and R-strip, those of them in `rules`, at each of `Contrast.moments` × `Contrast.weathers`: a
    /// still frame with no signal, one asking at the question's weakest tick beside nothing at that tick, and one urgent
    /// at the urgency's weakest tick beside the question at that tick (`weakestTick`, or `weakest` when given, the
    /// question's tick and the urgency's). R1 and R-strip read the frame with no signal at tick 0. All in the window of
    /// the theme's density, or in `view` when one is given; with `tell`, A1 says what it found there as a note, the
    /// window it drew in among it when no view is given. A5, in a view without text, warns once, at the moment whose
    /// question shows least clear of the desktop's things (`desktop`), when fewer than A1's least lie clear of them.
    static func stills(
        theme: GlyphTheme, rules: Set<String>, tell: Bool = false, view: View? = nil, weakest: (Int, Int)? = nil,
        renderer: SceneRenderer
    ) throws -> [Finding] {
        var findings: [Finding] = []
        let d = theme.density
        let edge = view.map { $0.textRight } ?? window(at: d).textRight
        let least = cellsThatShow(at: d)
        let place = view?.textRight == nil && view != nil ? "the view" : "the core"
        var fewest: (asked: Int, urged: Int)?
        var drawnIn: (width: Int, height: Int)?
        var leastClear: (at: String, asked: Int, bands: [Int], clear: Int)?
        let clearOfTheDesktop = rules.contains("A5") && view != nil && view?.textRight == nil
        let asks = !rules.isDisjoint(with: ["A1", "A2"]) || clearOfTheDesktop
        let asksAt = asks ? try weakest?.0 ?? weakestTick("asking", theme: theme, view: view, renderer: renderer) : 0
        let urgesAt = asks ? try weakest?.1 ?? weakestTick("urgent", theme: theme, view: view, renderer: renderer) : 0
        for moment in Contrast.moments {
            for (name, weather) in Contrast.weathers {
                let at = "\(moment) \(name)"
                let quiet = try options(at: moment, weather: weather, still: true, density: d, view: view)
                let none = try GlyphShot.shot(theme: theme, options: quiet, signalsAt: 0, renderer: renderer)
                drawnIn = (none.image.width / GlyphShot.scale, none.image.height / GlyphShot.scale)
                if let edge, !rules.isDisjoint(with: ["R1", "R-strip"]) {
                    findings += reading(
                        none.image, rim: none.scene.textRim(at: quiet.at), at: at, rules: rules, textRight: edge)
                }
                guard asks else { continue }
                let core = try measured(theme: theme, options: quiet, tick: GlyphShot.tick(of: quiet.seconds))
                func cells(_ signals: String, at tick: Int) throws -> [SIMD3<Float>] {
                    if signals.isEmpty, tick == 0 { return coreCells(none.image, core: core) }
                    let shot = try GlyphShot.shot(
                        theme: theme,
                        options: try options(
                            at: moment, weather: weather, signals: signals, seconds: Double(tick) / 24, still: true,
                            density: d, view: view),
                        signalsAt: 0, renderer: renderer)
                    return coreCells(shot.image, core: core)
                }
                let nothing = try cells("", at: asksAt), asking = try cells("asking", at: asksAt)
                let asked = difference(asking, nothing)
                if clearOfTheDesktop, let view {
                    let under = underTheDesktop(
                        differing(asking, nothing), columns: core.w / blockSide, width: view.width, height: view.height)
                    if under.clear < leastClear?.clear ?? .max { leastClear = (at, asked.cells, under.bands, under.clear) }
                }
                guard !rules.isDisjoint(with: ["A1", "A2"]) else { continue }
                let urgedFrom = asksAt == urgesAt ? asking : try cells("asking", at: urgesAt)
                let urgedNothing = asksAt == urgesAt ? nothing : try cells("", at: urgesAt)
                let urgent = try cells("urgent", at: urgesAt)
                let urged = difference(urgent, urgedFrom)
                fewest = (min(fewest?.asked ?? .max, asked.cells), min(fewest?.urged ?? .max, urged.cells))
                if rules.contains("A1") {
                    if asked.cells < least {
                        findings.append(Finding(
                            rule: "A1", severity: .fail,
                            detail: "\(at): the question changes \(asked.cells) blocks of \(place), under \(least)"))
                    }
                    if urged.cells < least {
                        findings.append(Finding(
                            rule: "A1", severity: .fail,
                            detail: "\(at): the urgency changes \(urged.cells) blocks of \(place) from the question, "
                                + "under \(least)"))
                    }
                }
                if rules.contains("A2") {
                    let urgency = difference(urgent, urgedNothing).sum
                    if urgency < urgencyOverQuestion * asked.sum {
                        findings.append(Finding(
                            rule: "A2", severity: .fail,
                            detail: "\(at): the urgency differs from nothing by \(Int(urgency.rounded())), under "
                                + "\(Contrast.fixed(Double(urgencyOverQuestion))) times the question's "
                                + "\(Int(asked.sum.rounded()))"))
                    }
                }
            }
        }
        if tell, rules.contains("A1"), let fewest, let drawnIn {
            let within = view == nil
                ? "in a window of \(drawnIn.width) × \(drawnIn.height) pt with the text to \(GlyphFile.word(edge ?? 0)) pt, "
                : "in density \(GlyphFile.word(d)), "
            findings.append(Finding(
                rule: "A1", severity: .info,
                detail: within + "the question changes at least \(fewest.asked) blocks of \(place) and the urgency "
                    + "\(fewest.urged) from it, of \(least)"))
        }
        if let leastClear, leastClear.clear < least {
            let bands = zip(desktop, leastClear.bands).map { "\($0.name), \($0.edge.rawValue) \(GlyphFile.word($0.points)) pt: \($1)" }
            findings.append(Finding(
                rule: "A5", severity: .warn,
                detail: "\(leastClear.at): of the \(leastClear.asked) blocks the question changes, "
                    + "\(leastClear.asked - leastClear.clear) lie under the desktop's own things ("
                    + bands.joined(separator: "; ") + ") and \(leastClear.clear) clear of them, under \(least)"))
        }
        return findings
    }

    /// A3: moving, the question arriving one second in; `showsWithin` ticks after it, the core must differ in
    /// `cellsThatShow` blocks from the same tick without it, by day and by night, in the window of the theme's density
    /// or in `view` when one is given (the whole view without text).
    static func soon(theme: GlyphTheme, view: View? = nil, renderer: SceneRenderer) throws -> [Finding] {
        let arrives = 1.0
        let tick = GlyphShot.tick(of: arrives) + showsWithin
        let seconds = Double(tick) / 24
        var findings: [Finding] = []
        for moment in [day, night] {
            let quiet = try options(
                at: moment, weather: Contrast.weathers[0].1, seconds: seconds, density: theme.density, view: view)
            let asked = try options(
                at: moment, weather: Contrast.weathers[0].1, signals: "asking", seconds: seconds, density: theme.density,
                view: view)
            let core = try measured(theme: theme, options: quiet, tick: tick)
            func cells(_ options: ShotOptions) throws -> [SIMD3<Float>] {
                let image = try GlyphShot.frames(
                    theme: theme, options: options, signalsAt: arrives, ticks: [tick], renderer: renderer)[0]
                return coreCells(image, core: core)
            }
            let shown = difference(try cells(asked), try cells(quiet)).cells
            let least = cellsThatShow(at: theme.density)
            if shown < least {
                findings.append(Finding(
                    rule: "A3", severity: .fail,
                    detail: "\(moment): \(showsWithin) ticks after the question arrives it changes \(shown) blocks of "
                        + "\(view?.textRight == nil && view != nil ? "the view" : "the core"), under \(least)"))
            }
        }
        return findings
    }
}
