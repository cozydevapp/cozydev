import CozyCore
import Foundation
import SceneEngine

/// `cozydev-theme check <glyph theme folder>`: the gate a glyph theme passes before it is exported or shared. The
/// theme is baked whole once, in memory, and written as the file that would ship; then its rules, in this order:
/// `schema` (the bake or the reader refuses), `budget` (the caps), `pure` (a frame drawn alone is the whole bake's),
/// `G1` (no loop jumps at its seam), `F1` (no flash), `A1`–`A3` (the question and the urgency show, and soon), `R1`
/// (the text stays readable), `R-strip` (a warn over the strip, for a narrow window) and `moments` (the theme's own
/// moments hold their form and what they expect, `GlyphMoments`).
///
/// The file's rules (`schema`, `budget`) and `moments` run once; the others once a density the bake keeps, on that
/// density's theme, a finding naming its density when the theme has more than one. The drawn rules see density *d* in
/// its own window (`window(at:)`): 960 × 600 pt times *d*, at two pixels a point as the app draws it on a Retina
/// screen, with the text to the width less 240 × *d* pt, so the core (`GlyphGrid.core`) lies wholly in the strip at
/// scale *d* and the window shows that density. Density 1's is today's: 960 × 600 with the text to 720.
public enum GlyphCheck {
    /// The rules in the order they are told.
    public static let rules = ["schema", "budget", "layers", "pure", "G1", "F1", "A1", "A2", "A3", "R1", "R-strip", GlyphMoments.rule]

    /// The window the drawn rules see a density in: 960 × 600 pt times the density, each rounded up, with the text's
    /// edge the width less 240 times the density rounded up, so the window always shows that density.
    static func window(at density: Double) -> (width: Int, height: Int, textRight: Double) {
        let d = density.isFinite ? min(max(density, 1), GlyphCaps.densest) : 1
        // Rounded up past a last bit's error: 960 × 4/3 is 1280, not 1281.
        func up(_ points: Double) -> Int { Int((points - 1e-9).rounded(.up)) }
        let width = up(960 * d), height = up(600 * d)
        return (width, height, Double(width - up(GlyphGrid.core.width * d)))
    }

    /// The night moment of A3 and F1, and the day moment of A3, in Stockholm.
    static let day = "2026-06-21T13:00", night = "2026-12-21T22:00"

    /// Every finding for a glyph theme folder. `schema` and `budget` always run; `only` names which of the other rules
    /// run (none when empty), and a note says the rest were passed over. A folder whose bake cannot start (no manifest,
    /// a source missing) throws, as `bake` does; a bake the theme's code or the reader refuses is a `schema` fail.
    ///
    /// `densities` names the densities judged, as `bake --densities` names them (1 always among them; nil for every one
    /// the theme lists).
    ///
    /// `values` bakes the theme with those `cozy.value` overrides, as `bake --value` does. `moments` is a moments file
    /// to run in place of the theme's own, and `momentNames` the names of the moments of the `moments` rule that run (every
    /// one when nil); a name the file does not hold is refused.
    public static func run(
        folder: URL, only: [String]? = nil, densities: [Double]? = nil, values: [String: String] = [:],
        moments: URL? = nil, momentNames: [String]? = nil
    ) throws -> [Finding] {
        try checked(folder: folder, only: only, densities: densities, values: values, moments: moments, momentNames: momentNames).findings
    }

    /// `run`, with density 1's theme and the file that would ship when the bake gave one (nil when `schema` or the
    /// file's size failed it): `export` writes these bytes, so a theme is baked once for both.
    static func checked(
        folder: URL, only: [String]?, densities: [Double]? = nil, values: [String: String] = [:], moments momentsFile: URL? = nil,
        momentNames: [String]? = nil
    ) throws
        -> (findings: [Finding], theme: GlyphTheme?, file: Data?)
    {
        if let only {
            let unknown = only.filter { !rules.contains($0) }
            guard unknown.isEmpty else {
                throw StudioError(
                    "a glyph theme has no rule called \(unknown.map(Printable.name).joined(separator: ", ")); its rules "
                        + "are \(rules.joined(separator: ", "))")
            }
        }
        let wanted = Set(only ?? rules)
        // A moment name the file does not hold is refused before the bake. A file that does not read is the rule's to say.
        if let momentNames, let all = try? momentsFile.map({ try Moments.load(file: $0) }) ?? GlyphMoments.load(folder: folder) {
            _ = try chosen(all, momentNames, file: momentsFile)
        }
        let themes: [GlyphTheme]
        do {
            themes = try GlyphBake.themes(folder: folder, values: values, densities: densities)
        } catch let error as BakeError {
            if case .manifest = error { throw error }
            let lines = Bake.messages(for: error, budget: .glyphs).map { $0.hasPrefix("bake: ") ? String($0.dropFirst(6)) : $0 }
            return ([Finding(rule: "schema", severity: .fail, detail: lines.joined(separator: "; "))], nil, nil)
        }
        let theme = themes[0]
        let file: Data
        do {
            file = try GlyphFile.write(theme, denser: Array(themes.dropFirst()))
        } catch {
            return ([Finding(rule: "schema", severity: .fail, detail: "the theme cannot be written: \(error)")], theme, nil)
        }

        var findings = budget(themes: themes, fileBytes: file.count)
        if Check.fails(findings) {
            findings.append(Finding(
                rule: "budget", severity: .info,
                detail: "the app would not read a theme past a cap, so no other rule is run"))
            return (findings, theme, nil)
        }
        findings += layers(themes: themes)
        // The file is read back as the app reads it, so what it refuses is refused here.
        do {
            for one in themes { _ = try GlyphFile.read(file, density: one.density) }
        } catch {
            findings.append(Finding(rule: "schema", severity: .fail, detail: "\(error)"))
            return (sorted(findings), theme, nil)
        }

        // The rules of the drawn theme, once a density, each in its own window.
        let several = themes.count > 1
        let drawn = wanted.intersection(["F1", "A1", "A2", "A3", "R1", "R-strip"])
        for one in themes {
            var found: [Finding] = []
            if wanted.contains("pure") { found += try pure(folder: folder, whole: one, values: values) }
            if wanted.contains("G1") { found += seams(one) }
            if !drawn.isEmpty {
                found += try Shot.withRenderer { renderer in
                    var found: [Finding] = []
                    if drawn.contains("F1") { found += try flashes(theme: one, renderer: renderer) }
                    if !drawn.isDisjoint(with: ["A1", "A2", "R1", "R-strip"]) {
                        found += try stills(theme: one, rules: drawn, tell: several, renderer: renderer)
                    }
                    if drawn.contains("A3") { found += try soon(theme: one, renderer: renderer) }
                    return found
                }
            }
            findings += several ? found.map { named(one.density, $0) } : found
        }
        // A moment's expectations are of the theme's structure, the same in every density: run once, on density 1's.
        if wanted.contains(GlyphMoments.rule) {
            findings += try moments(folder: folder, theme: theme, file: momentsFile, momentNames: momentNames)
        }
        if let only {
            let passed = rules.filter { !["schema", "budget", "layers"].contains($0) && !only.contains($0) }
            if !passed.isEmpty {
                findings.append(Finding(
                    rule: "schema", severity: .info,
                    detail: "only \(only.isEmpty ? "schema and budget" : only.joined(separator: ", ")) run: "
                        + "\(passed.joined(separator: ", ")) passed over"))
            }
        }
        return (sorted(findings), theme, file)
    }

    /// The finding, its line naming the density it was found in.
    static func named(_ density: Double, _ finding: Finding) -> Finding {
        var finding = finding
        finding.detail = "density \(GlyphFile.word(density)): " + finding.detail
        return finding
    }

    /// By rule in `rules`, the order found kept within a rule.
    static func sorted(_ findings: [Finding]) -> [Finding] {
        let rank = Dictionary(uniqueKeysWithValues: rules.enumerated().map { ($0.element, $0.offset) })
        return findings.enumerated().sorted { a, b in
            let ra = rank[a.element.rule] ?? rules.count, rb = rank[b.element.rule] ?? rules.count
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)
    }

    /// moments: each of the folder's own moments run on the whole bake's theme, a fail for each lint line and each
    /// expectation not met; a file that does not read is one fail. A theme with no moments has none.
    /// `file` is a moments file in place of the folder's own, `momentNames` the moments of it that run.
    static func moments(folder: URL, theme: GlyphTheme, file: URL? = nil, momentNames: [String]? = nil) throws -> [Finding] {
        var own: [Moment]
        if let file, !FileManager.default.fileExists(atPath: file.path) {
            return [Finding(rule: GlyphMoments.rule, severity: .fail, detail: "\(file.path): no such moments file")]
        }
        do {
            own = try file.map { try Moments.load(file: $0) } ?? GlyphMoments.load(folder: folder)
        } catch let error as MomentsError {
            return [Finding(rule: GlyphMoments.rule, severity: .fail, detail: error.message)]
        }
        if let momentNames { own = try chosen(own, momentNames, file: file) }
        return try own.flatMap { try GlyphMoments.run($0, theme: theme) }
    }

    /// The moments called `names`, in the file's order; a name it does not hold is refused.
    static func chosen(_ all: [Moment], _ names: [String], file: URL?) throws -> [Moment] {
        let missing = names.filter { name in !all.contains { $0.name == name } }
        guard missing.isEmpty else {
            throw StudioError(
                "no moment called \(missing.map(Printable.name).joined(separator: ", ")) in "
                    + (file?.path ?? "the theme's \(Moments.fileName) (cozydev-theme moments lists them)"))
        }
        return all.filter { names.contains($0.name) }
    }

    /// layers: one note a layer with the bytes its cells decode to and its largest frame in cells, as the app holds
    /// them; a density's lines name it when the theme has more than one.
    static func layers(themes: [GlyphTheme]) -> [Finding] {
        themes.flatMap { one in
            one.layers.map { layer in
                let finding = Finding(
                    rule: "layers", severity: .info,
                    detail: "\(layer.name): \(layer.cells.count) bytes decoded, largest frame "
                        + "\(layer.frames.map(\.cells).max() ?? 0) cells")
                return themes.count > 1 ? named(one.density, finding) : finding
            }
        }
    }

    /// budget: a fail for each cap the theme passes, naming it with its use; otherwise one note a cap with its use. The
    /// caps are the whole file's and density 1's, then those each further density has of its own, as `bake` tells them.
    static func budget(themes: [GlyphTheme], fileBytes: Int) -> [Finding] {
        let uses = GlyphBake.caps(of: themes, fileBytes: fileBytes)
        let over = uses.filter { $0.used > $0.cap }
        if !over.isEmpty {
            return over.map { Finding(rule: "budget", severity: .fail, detail: "\($0.text): over the cap") }
        }
        return uses.map { Finding(rule: "budget", severity: .info, detail: $0.text) }
    }

    // MARK: The window

    /// The drawn rules' options at a moment as `--at` takes it, with a weather as `--weather` takes it (none for the
    /// app's own with no feed), the signals, the seconds of the scene and whether the frame is still, in the window of
    /// `density` (`window(at:)`). The text ends where that window's does, or at `textRight` when one is given (nil
    /// within it for no text).
    static func options(
        at moment: String, weather: String? = nil, signals: String = "", seconds: Double = 0, still: Bool = false,
        textRight: Double?? = nil, density: Double = 1
    ) throws -> ShotOptions {
        var options = try ShotOptions.parse(["--at", moment] + (weather.map { ["--weather", $0] } ?? []))
        let window = window(at: density)
        (options.width, options.height) = (window.width, window.height)
        options.textRight = textRight ?? window.textRight
        options.signals = signals
        options.seconds = seconds
        options.still = still
        return options
    }

    // MARK: F1

    /// F1: at the night moment, the 240 ticks after the question arrives one second into the scene, and the 240 ticks
    /// from a question already urgent, each judged by `FlashFrames` over the strip of the widest window a 960 pt window
    /// gives a scene (no text), the frames read as they are drawn.
    static func flashes(theme: GlyphTheme, renderer: SceneRenderer) throws -> [Finding] {
        let ticks = 240
        var findings: [Finding] = []
        for (what, signals, at) in [("after the question arrives", "asking", 1.0), ("of an urgent question", "urgent", 0)] {
            let first = GlyphShot.tick(of: at)
            let options = try options(
                at: night, signals: signals, seconds: Double(first + ticks) / 24, textRight: .some(nil),
                density: theme.density)
            let scale = GlyphShot.scale
            let grid = GlyphShot.grid(theme: theme, options: options, scale: scale)
            // Left of the strip the scene draws only ink 0, which never flashes; the grid's left edge in screen points.
            let left = Int((grid.left * grid.fit.scale).rounded(.down)) * scale
            let strip = PixelRect(x: left, y: 0, w: options.width * scale - left, h: options.height * scale)
            let run = try GlyphShotRun(theme: theme, options: options, signalsAt: at)
            var watch = FlashFrames.Watch(width: strip.w / scale, height: strip.h / scale, scale: scale, perSecond: 24)
            for tick in first..<(first + ticks) {
                watch.add(GlyphShot.crop(try run.draw(tick: tick, still: false, renderer: renderer), to: strip))
            }
            if let line = watch.verdict {
                findings.append(Finding(rule: "F1", severity: .fail, detail: "\(night), the \(ticks) ticks \(what): \(line)"))
            }
        }
        return findings
    }
}
