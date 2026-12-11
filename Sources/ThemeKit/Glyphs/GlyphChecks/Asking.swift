import CozyCore
import Foundation
import SceneEngine

/// The question and the urgency, judged in the canvas's core cell by cell: A1, that each shows in enough cells, A2,
/// that the urgency is more than the question, and A3, that the question shows soon after it arrives.
extension GlyphCheck {
    /// A1's and A3's least count of cells that must differ.
    static let cellsThatShow = 40
    /// A cell differs when the mean of a channel over its pixels differs by more than this.
    static let channelStep: Float = 24
    /// A2: the urgency's summed difference must be at least this many times the question's.
    static let urgencyOverQuestion: Float = 1.3
    /// A3: the ticks after the question arrives at which it must show.
    static let showsWithin = 72

    /// Each cell's mean colour over the core, row by row, as the window shows it over the ink.
    static func coreCells(_ image: RGBAImage, core: PixelRect, scale: Int) -> [SIMD3<Float>] {
        let side = Int(GlyphGrid.cell) * scale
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

    /// How many cells of two cores differ (by more than `channelStep` in a channel), and the summed largest channel
    /// difference over every cell.
    static func difference(_ a: [SIMD3<Float>], _ b: [SIMD3<Float>]) -> (cells: Int, sum: Float) {
        var cells = 0, sum: Float = 0
        for (x, y) in zip(a, b) {
            let d = max(abs(x.x - y.x), abs(x.y - y.y), abs(x.z - y.z))
            sum += d
            if d > channelStep { cells += 1 }
        }
        return (cells, sum)
    }

    /// A1, A2, R1 and R-strip, those of them in `rules`, at each of `Contrast.moments` × `Contrast.weathers`: a still
    /// frame with no signal, one asking and one urgent. R1 and R-strip read the frame with no signal.
    static func stills(theme: GlyphTheme, rules: Set<String>, renderer: SceneRenderer) throws -> [Finding] {
        var findings: [Finding] = []
        let asks = !rules.isDisjoint(with: ["A1", "A2"])
        for moment in Contrast.moments {
            for (name, weather) in Contrast.weathers {
                let at = "\(moment) \(name)"
                let quiet = try options(at: moment, weather: weather, still: true)
                let none = try GlyphShot.shot(theme: theme, options: quiet, signalsAt: 0, renderer: renderer)
                if !rules.isDisjoint(with: ["R1", "R-strip"]) {
                    findings += reading(none.image, rim: none.scene.textRim(at: quiet.at), at: at, rules: rules)
                }
                guard asks else { continue }
                let core = try GlyphShot.rect(
                    "core", theme: theme, options: quiet, tick: GlyphShot.tick(of: quiet.seconds), scale: GlyphShot.scale)
                func cells(_ signals: String) throws -> [SIMD3<Float>] {
                    let shot = try GlyphShot.shot(
                        theme: theme, options: try options(at: moment, weather: weather, signals: signals, still: true),
                        signalsAt: 0, renderer: renderer)
                    return coreCells(shot.image, core: core, scale: GlyphShot.scale)
                }
                let nothing = coreCells(none.image, core: core, scale: GlyphShot.scale)
                let asking = try cells("asking"), urgent = try cells("urgent")
                let asked = difference(asking, nothing), urged = difference(urgent, asking)
                if rules.contains("A1") {
                    if asked.cells < cellsThatShow {
                        findings.append(Finding(
                            rule: "A1", severity: .fail,
                            detail: "\(at): the question changes \(asked.cells) cells of the core, under \(cellsThatShow)"))
                    }
                    if urged.cells < cellsThatShow {
                        findings.append(Finding(
                            rule: "A1", severity: .fail,
                            detail: "\(at): the urgency changes \(urged.cells) cells of the core from the question, "
                                + "under \(cellsThatShow)"))
                    }
                }
                if rules.contains("A2") {
                    let urgency = difference(urgent, nothing).sum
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
        return findings
    }

    /// A3: moving, the question arriving one second in; `showsWithin` ticks after it, the core must differ in
    /// `cellsThatShow` cells from the same tick without it, by day and by night.
    static func soon(theme: GlyphTheme, renderer: SceneRenderer) throws -> [Finding] {
        let arrives = 1.0
        let tick = GlyphShot.tick(of: arrives) + showsWithin
        let seconds = Double(tick) / 24
        var findings: [Finding] = []
        for moment in [day, night] {
            let quiet = try options(at: moment, weather: Contrast.weathers[0].1, seconds: seconds)
            let asked = try options(at: moment, weather: Contrast.weathers[0].1, signals: "asking", seconds: seconds)
            let core = try GlyphShot.rect("core", theme: theme, options: quiet, tick: tick, scale: GlyphShot.scale)
            func cells(_ options: ShotOptions) throws -> [SIMD3<Float>] {
                let image = try GlyphShot.frames(
                    theme: theme, options: options, signalsAt: arrives, ticks: [tick], renderer: renderer)[0]
                return coreCells(image, core: core, scale: GlyphShot.scale)
            }
            let shown = difference(try cells(asked), try cells(quiet)).cells
            if shown < cellsThatShow {
                findings.append(Finding(
                    rule: "A3", severity: .fail,
                    detail: "\(moment): \(showsWithin) ticks after the question arrives it changes \(shown) cells of the "
                        + "core, under \(cellsThatShow)"))
            }
        }
        return findings
    }
}
