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
/// The drawn rules see the window a person sees by default, 960 × 600 pt, at two pixels a point as the app draws it on
/// a Retina screen, with the text to 720 pt: the canvas's core (`GlyphGrid.core`) then lies wholly in the strip.
public enum GlyphCheck {
    /// The rules in the order they are told.
    public static let rules = ["schema", "budget", "pure", "G1", "F1", "A1", "A2", "A3", "R1", "R-strip", GlyphMoments.rule]

    /// The window the drawn rules see: its size in points, and where the text ends.
    static let window = (width: 960, height: 600, textRight: 720.0)

    /// The night moment of A3 and F1, and the day moment of A3, in Stockholm.
    static let day = "2026-06-21T13:00", night = "2026-12-21T22:00"

    /// Every finding for a glyph theme folder. `schema` and `budget` always run; `only` names which of the other rules
    /// run (none when empty), and a note says the rest were passed over. A folder whose bake cannot start (no manifest,
    /// a source missing) throws, as `bake` does; a bake the theme's code or the reader refuses is a `schema` fail.
    public static func run(folder: URL, only: [String]? = nil) throws -> [Finding] {
        try checked(folder: folder, only: only).findings
    }

    /// `run`, with the file that would ship when the bake gave one (nil when `schema` or the file's size failed it):
    /// `export` writes these bytes, so a theme is baked once for both.
    static func checked(folder: URL, only: [String]?) throws -> (findings: [Finding], theme: GlyphTheme?, file: Data?) {
        if let only {
            let unknown = only.filter { !rules.contains($0) }
            guard unknown.isEmpty else {
                throw StudioError(
                    "a glyph theme has no rule called \(unknown.map(Printable.name).joined(separator: ", ")); its rules "
                        + "are \(rules.joined(separator: ", "))")
            }
        }
        let wanted = Set(only ?? rules)
        let theme: GlyphTheme
        do {
            theme = try GlyphBake.theme(folder: folder)
        } catch let error as BakeError {
            if case .manifest = error { throw error }
            let lines = Bake.messages(for: error, budget: .glyphs).map { $0.hasPrefix("bake: ") ? String($0.dropFirst(6)) : $0 }
            return ([Finding(rule: "schema", severity: .fail, detail: lines.joined(separator: "; "))], nil, nil)
        }
        let file: Data
        do {
            file = try GlyphFile.write(theme)
        } catch {
            return ([Finding(rule: "schema", severity: .fail, detail: "the theme cannot be written: \(error)")], theme, nil)
        }

        var findings = budget(theme: theme, fileBytes: file.count)
        if Check.fails(findings) {
            findings.append(Finding(
                rule: "budget", severity: .info,
                detail: "the app would not read a theme past a cap, so no other rule is run"))
            return (findings, theme, nil)
        }
        // The file is read back as the app reads it, so what it refuses is refused here.
        do {
            _ = try GlyphFile.read(file)
        } catch {
            findings.append(Finding(rule: "schema", severity: .fail, detail: "\(error)"))
            return (sorted(findings), theme, nil)
        }

        if wanted.contains("pure") { findings += try pure(folder: folder, whole: theme) }
        if wanted.contains("G1") { findings += seams(theme) }
        let drawn = wanted.intersection(["F1", "A1", "A2", "A3", "R1", "R-strip"])
        if !drawn.isEmpty {
            findings += try Shot.withRenderer { renderer in
                var found: [Finding] = []
                if drawn.contains("F1") { found += try flashes(theme: theme, renderer: renderer) }
                if !drawn.isDisjoint(with: ["A1", "A2", "R1", "R-strip"]) {
                    found += try stills(theme: theme, rules: drawn, renderer: renderer)
                }
                if drawn.contains("A3") { found += try soon(theme: theme, renderer: renderer) }
                return found
            }
        }
        if wanted.contains(GlyphMoments.rule) { findings += try moments(folder: folder, theme: theme) }
        if let only {
            let passed = rules.filter { !["schema", "budget"].contains($0) && !only.contains($0) }
            if !passed.isEmpty {
                findings.append(Finding(
                    rule: "schema", severity: .info,
                    detail: "only \(only.isEmpty ? "schema and budget" : only.joined(separator: ", ")) run: "
                        + "\(passed.joined(separator: ", ")) passed over"))
            }
        }
        return (sorted(findings), theme, file)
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
    static func moments(folder: URL, theme: GlyphTheme) throws -> [Finding] {
        let own: [Moment]
        do {
            own = try GlyphMoments.load(folder: folder)
        } catch let error as MomentsError {
            return [Finding(rule: GlyphMoments.rule, severity: .fail, detail: error.message)]
        }
        return try own.flatMap { try GlyphMoments.run($0, theme: theme) }
    }

    /// budget: a fail for each cap the theme passes, naming it with its use; otherwise one note a cap with its use.
    static func budget(theme: GlyphTheme, fileBytes: Int) -> [Finding] {
        let uses = GlyphCaps.use(of: theme, fileBytes: fileBytes)
        let over = uses.filter { $0.used > $0.cap }
        if !over.isEmpty {
            return over.map { Finding(rule: "budget", severity: .fail, detail: "\($0.text): over the cap") }
        }
        return uses.map { Finding(rule: "budget", severity: .info, detail: $0.text) }
    }

    // MARK: The window

    /// The drawn rules' options at a moment as `--at` takes it, with a weather as `--weather` takes it (none for the
    /// app's own with no feed), the signals, the seconds of the scene and whether the frame is still. The text ends at
    /// `textRight`.
    static func options(
        at moment: String, weather: String? = nil, signals: String = "", seconds: Double = 0, still: Bool = false,
        textRight: Double? = window.textRight
    ) throws -> ShotOptions {
        var options = try ShotOptions.parse(["--at", moment] + (weather.map { ["--weather", $0] } ?? []))
        (options.width, options.height, options.textRight) = (window.width, window.height, textRight)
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
                at: night, signals: signals, seconds: Double(first + ticks) / 24, textRight: nil)
            let grid = GlyphGrid(width: options.width, height: options.height, textRight: nil, canvas: theme.canvas,
                fit: GlyphFit(desired: 1))
            let scale = GlyphShot.scale
            // Left of the strip the scene draws only ink 0, which never flashes.
            let left = Int(grid.left.rounded(.down)) * scale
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
