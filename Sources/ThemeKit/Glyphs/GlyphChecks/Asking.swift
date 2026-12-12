import CozyCore
import Foundation
import SceneEngine

/// The question and the urgency, judged in the canvas's core block by block, a block 3 points on the screen whatever
/// the theme's cell and density: A1, that each shows in enough blocks, A2, that the urgency is more than the question,
/// and A3, that the question shows soon after it arrives.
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

    /// The most ticks `weakestTick` looks over: ten seconds.
    static let weakestReach = 240

    /// The tick at which `signal` ("asking" or "urgent") shows least: its loops are the loop layers whose `when` holds
    /// the atom itself, and with none it is 0. Otherwise every tick from 0 to the least common multiple of their rounds
    /// (capped at `weakestReach`), in steps of the smallest `every` among them, is drawn still at the night moment,
    /// clear, with the signal and with what it is judged against (nothing for the question, the question for the
    /// urgency), and the tick whose cores differ least in sum is the weakest; the first of equals.
    static func weakestTick(_ signal: String, theme: GlyphTheme, renderer: SceneRenderer) throws -> Int {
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
        let quiet = try options(at: night, weather: weather, seconds: seconds, still: true, density: d)
        let core = try GlyphShot.rect("core", theme: theme, options: quiet, tick: 0, scale: GlyphShot.scale)
        let shown = try GlyphShotRun(
            theme: theme,
            options: try options(at: night, weather: weather, signals: signal, seconds: seconds, still: true, density: d),
            signalsAt: 0)
        let base = try GlyphShotRun(
            theme: theme,
            options: try options(at: night, weather: weather, signals: against, seconds: seconds, still: true, density: d),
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

    /// A1, A2, R1 and R-strip, those of them in `rules`, at each of `Contrast.moments` × `Contrast.weathers`: a still
    /// frame with no signal, one asking at the question's weakest tick beside nothing at that tick, and one urgent at
    /// the urgency's weakest tick beside the question at that tick (`weakestTick`). R1 and R-strip read the frame with
    /// no signal at tick 0. All in the window of the theme's density; with `tell`, A1 says what it found there as a
    /// note, the window it drew in among it, for a theme of several densities.
    static func stills(theme: GlyphTheme, rules: Set<String>, tell: Bool = false, renderer: SceneRenderer) throws
        -> [Finding]
    {
        var findings: [Finding] = []
        let d = theme.density, edge = window(at: d).textRight
        let least = cellsThatShow(at: d)
        var fewest: (asked: Int, urged: Int)?
        var drawnIn: (width: Int, height: Int)?
        let asks = !rules.isDisjoint(with: ["A1", "A2"])
        let asksAt = asks ? try weakestTick("asking", theme: theme, renderer: renderer) : 0
        let urgesAt = asks ? try weakestTick("urgent", theme: theme, renderer: renderer) : 0
        for moment in Contrast.moments {
            for (name, weather) in Contrast.weathers {
                let at = "\(moment) \(name)"
                let quiet = try options(at: moment, weather: weather, still: true, density: d)
                let none = try GlyphShot.shot(theme: theme, options: quiet, signalsAt: 0, renderer: renderer)
                drawnIn = (none.image.width / GlyphShot.scale, none.image.height / GlyphShot.scale)
                if !rules.isDisjoint(with: ["R1", "R-strip"]) {
                    findings += reading(
                        none.image, rim: none.scene.textRim(at: quiet.at), at: at, rules: rules, textRight: edge)
                }
                guard asks else { continue }
                let core = try GlyphShot.rect(
                    "core", theme: theme, options: quiet, tick: GlyphShot.tick(of: quiet.seconds), scale: GlyphShot.scale)
                func cells(_ signals: String, at tick: Int) throws -> [SIMD3<Float>] {
                    if signals.isEmpty, tick == 0 { return coreCells(none.image, core: core) }
                    let shot = try GlyphShot.shot(
                        theme: theme,
                        options: try options(
                            at: moment, weather: weather, signals: signals, seconds: Double(tick) / 24, still: true,
                            density: d),
                        signalsAt: 0, renderer: renderer)
                    return coreCells(shot.image, core: core)
                }
                let nothing = try cells("", at: asksAt), asking = try cells("asking", at: asksAt)
                let urgedFrom = asksAt == urgesAt ? asking : try cells("asking", at: urgesAt)
                let urgedNothing = asksAt == urgesAt ? nothing : try cells("", at: urgesAt)
                let urgent = try cells("urgent", at: urgesAt)
                let asked = difference(asking, nothing), urged = difference(urgent, urgedFrom)
                fewest = (min(fewest?.asked ?? .max, asked.cells), min(fewest?.urged ?? .max, urged.cells))
                if rules.contains("A1") {
                    if asked.cells < least {
                        findings.append(Finding(
                            rule: "A1", severity: .fail,
                            detail: "\(at): the question changes \(asked.cells) blocks of the core, under \(least)"))
                    }
                    if urged.cells < least {
                        findings.append(Finding(
                            rule: "A1", severity: .fail,
                            detail: "\(at): the urgency changes \(urged.cells) blocks of the core from the question, "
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
            findings.append(Finding(
                rule: "A1", severity: .info,
                detail: "in a window of \(drawnIn.width) × \(drawnIn.height) pt with the text to \(GlyphFile.word(edge)) pt, "
                    + "the question changes at least \(fewest.asked) blocks of the core and the urgency \(fewest.urged) "
                    + "from it, of \(least)"))
        }
        return findings
    }

    /// A3: moving, the question arriving one second in; `showsWithin` ticks after it, the core must differ in
    /// `cellsThatShow` blocks from the same tick without it, by day and by night, in the window of the theme's density.
    static func soon(theme: GlyphTheme, renderer: SceneRenderer) throws -> [Finding] {
        let arrives = 1.0
        let tick = GlyphShot.tick(of: arrives) + showsWithin
        let seconds = Double(tick) / 24
        var findings: [Finding] = []
        for moment in [day, night] {
            let quiet = try options(
                at: moment, weather: Contrast.weathers[0].1, seconds: seconds, density: theme.density)
            let asked = try options(
                at: moment, weather: Contrast.weathers[0].1, signals: "asking", seconds: seconds, density: theme.density)
            let core = try GlyphShot.rect("core", theme: theme, options: quiet, tick: tick, scale: GlyphShot.scale)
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
                    detail: "\(moment): \(showsWithin) ticks after the question arrives it changes \(shown) blocks of the "
                        + "core, under \(least)"))
            }
        }
        return findings
    }
}
