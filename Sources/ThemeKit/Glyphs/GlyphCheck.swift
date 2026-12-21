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
/// Every rule runs once a form the theme has, and when it has a screen form each line begins with the form's name
/// (`screen: `); a theme of the strip alone is told as it always was. Within a form the file's rules (`schema`,
/// `budget`) and `moments` run once; the others once a density the bake keeps, on that density's theme, a finding
/// naming its density when the form has more than one.
///
/// The drawn rules are judged where the app shows a theme (`CheckView.shown`), and neither the panel nor the
/// background has text. The strip's F1 and A1 to A3 see density *d* in its panel (`panel(at:)`): 240 × 657 pt times
/// *d*, at two pixels a point, without text, so the panel asks for that density; density 4/3's is the app's 320 × 876.
/// A screen form's see views (`View`), each in the density it shows (`GlyphFit.cover`): F1, A1 to A3 and `A5` (the
/// question clear of the desktop's things) the whole of a 1512 × 982 view without text, and `A4` the question in each
/// crop of `View.crops`. Each line of a view begins with it. R1 and R-strip read the text, so where a theme is shown
/// they are passed over with one note a form saying why.
///
/// `check --view terminal` (`CheckView.terminal`) judges as check did before the panel: the strip's drawn rules see
/// density *d* in its own window (`window(at:)`), 960 × 600 pt times *d* with the text to the width less 240 × *d* pt,
/// so the core (`GlyphGrid.core`) lies wholly in the strip at scale *d*, R1 and R-strip among them; and a theme with no
/// strip, whose screen form a terminal shows, has A1 to A3, R1 and R-strip judged in 960 × 600 with the text to 720 as
/// well. A view without text has no text to read, so R1 is never judged in one. A moment is run on the form it names,
/// else on the form its window shows.
public enum GlyphCheck {
    /// The rules in the order they are told.
    public static let rules = [
        "schema", "budget", "layers", "pure", "G1", "F1", "A1", "A2", "A3", "A4", "A5", "R1", "R-strip", GlyphMoments.rule,
    ]

    /// The window the drawn rules see a density in: 960 × 600 pt times the density, each rounded up, with the text's
    /// edge the width less 240 times the density rounded up, so the window always shows that density.
    static func window(at density: Double) -> (width: Int, height: Int, textRight: Double) {
        let d = density.isFinite ? min(max(density, 1), GlyphCaps.densest) : 1
        // Rounded up past a last bit's error: 960 × 4/3 is 1280, not 1281.
        func up(_ points: Double) -> Int { Int((points - 1e-9).rounded(.up)) }
        let width = up(960 * d), height = up(600 * d)
        return (width, height, Double(width - up(GlyphGrid.core.width * d)))
    }

    /// Where a check judges a theme's drawn rules: `shown`, where the app shows it (the strip in the panel, the screen
    /// form as the background, neither with text), or `terminal`, the terminal's window with its text as check judged
    /// every theme before the panel and the background (`check --view terminal`).
    public enum CheckView: String, Sendable {
        case shown, terminal
    }

    /// The line a check of where a theme is shown gives once a form for R1 and R-strip, which read the text.
    static let noTextToRead =
        "R1 and R-strip passed over: the panel and the background have no text (check --view terminal judges them)"

    /// The panel a strip of `density` is judged in where it is shown: the app's panel (320 × 876 pt, the strip at 4/3)
    /// at that density's scale, the core's width times the density by the panel's height for it, each rounded up as
    /// `window(at:)` rounds, without text, so the panel asks for that density (`GlyphFit.desired`).
    static func panel(at density: Double) -> View {
        let d = density.isFinite ? min(max(density, 1), GlyphCaps.densest) : 1
        func up(_ points: Double) -> Int { Int((points - 1e-9).rounded(.up)) }
        let app = ShotOptions.shapes.first { $0.name == "panel" }!
        let height = Double(app.height) * GlyphGrid.core.width / Double(app.width)
        return View(width: up(GlyphGrid.core.width * d), height: up(height * d), textRight: nil)
    }

    /// A view a screen form's drawn rules see: `width` × `height` points with the text to `textRight`, nil for a
    /// view without text, the screen form over the whole of it and every block of it judged.
    struct View: Equatable {
        var width: Int, height: Int
        var textRight: Double?

        /// The view as a line tells it: "1512 × 982 pt without text" or "960 × 600 pt with the text to 720 pt".
        var told: String {
            "\(width) × \(height) pt " + (textRight.map { "with the text to \(GlyphFile.word($0)) pt" } ?? "without text")
        }

        /// The whole screen of a 14-inch MacBook Pro, the view the screen form is composed for.
        static let screen = View(width: 1512, height: 982, textRight: nil)
        /// The terminal window `check --view terminal` judges a theme's screen form in when it has no strip.
        static let terminal = View(width: 960, height: 600, textRight: 720)
        /// The crops A4 judges: a wide screen and an ultra-wide one, the app's halves of a 14-inch screen (whole, and
        /// within its visible area) and the corner window.
        static let crops = [(1920, 1080), (3440, 1440), (756, 982), (756, 874), (420, 280)].map {
            View(width: $0.0, height: $0.1, textRight: nil)
        }
    }

    /// The theme of the density `view` shows of a form's `themes` (density 1 first): over a view without text the one
    /// its canvas covers the view in, in a terminal's strip the densest not over the scale the window asks for, as the
    /// app picks them; density 1's when the bake kept no such density.
    static func shown(_ themes: [GlyphTheme], in view: View) -> GlyphTheme {
        let first = themes[0]
        let density = view.textRight == nil
            ? GlyphFit.cover(
                width: Double(view.width), height: Double(view.height), canvas: first.canvas,
                pixelsPerPoint: Double(GlyphShot.scale)
            ).density
            : GlyphFit.density(
                desired: GlyphFit.desired(width: Double(view.width), height: Double(view.height), textRight: view.textRight),
                of: first.canvas.densities)
        return themes.first { GlyphFile.same($0.density, density) } ?? first
    }

    /// The night moment of A3 and F1, and the day moment of A3, in Stockholm.
    static let day = "2026-06-21T13:00", night = "2026-12-21T22:00"

    /// Every finding for a glyph theme folder. `schema` and `budget` always run; `only` names which of the other rules
    /// run (none when empty), and a note says the rest were passed over. A folder whose bake cannot start (no manifest,
    /// a source missing) throws, as `bake` does; a bake the theme's code or the reader refuses is a `schema` fail.
    ///
    /// `densities` names the densities judged, as `bake --densities` names them (1 always among them; nil for every one
    /// the theme lists), and `forms` the forms, as `bake --forms` names them (nil for every one the source declares). A
    /// form the source does not declare is the bake's refusal, a `schema` fail. A check of fewer forms than the source
    /// declares tells each line's form as a whole check would, judges a screen form in a terminal (with `view`
    /// terminal) only when the source declares no strip, passes over each moment drawn in a form it did not bake
    /// (`GlyphMoments.form` among the forms declared), and ends with a note that names the forms passed over and how
    /// many moments with them.
    ///
    /// `values` bakes the theme with those `cozy.value` overrides, as `bake --value` does. `moments` is a moments file
    /// to run in place of the theme's own, and `momentNames` the names of the moments of the `moments` rule that run (every
    /// one when nil); a name the file does not hold is refused. `view` is where the drawn rules are judged: where the
    /// app shows the theme, or the terminal's window as `check --view terminal` asks.
    public static func run(
        folder: URL, only: [String]? = nil, densities: [Double]? = nil, forms: [GlyphForm]? = nil,
        values: [String: String] = [:], moments: URL? = nil, momentNames: [String]? = nil, view: CheckView = .shown
    ) throws -> [Finding] {
        try checked(
            folder: folder, only: only, densities: densities, forms: forms, values: values, moments: moments,
            momentNames: momentNames, view: view
        ).findings
    }

    /// `run`, with density 1's theme and the file that would ship when the bake gave one (nil when `schema` or the
    /// file's size failed it): `export` writes these bytes, so a theme is baked once for both.
    static func checked(
        folder: URL, only: [String]?, densities: [Double]? = nil, forms asked: [GlyphForm]? = nil,
        values: [String: String] = [:], moments momentsFile: URL? = nil, momentNames: [String]? = nil,
        view: CheckView = .shown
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
        let made: [GlyphForm: [GlyphTheme]], declared: [GlyphForm]
        do {
            (made, declared) = try GlyphBake.made(folder: folder, values: values, densities: densities, forms: asked)
        } catch let error as BakeError {
            if case .manifest = error { throw error }
            let lines = Bake.messages(for: error, budget: .glyphs).map { $0.hasPrefix("bake: ") ? String($0.dropFirst(6)) : $0 }
            return ([Finding(rule: "schema", severity: .fail, detail: lines.joined(separator: "; "))], nil, nil)
        }
        let forms = GlyphForm.allCases.filter { made[$0]?.isEmpty == false }
        guard let firstForm = forms.first, let theme = made[firstForm]?.first else {
            return ([Finding(rule: "schema", severity: .fail, detail: "the bake made no form")], nil, nil)
        }
        // A theme with a screen form tells each line's form, whichever forms are judged; one of the strip alone is told
        // as it always was.
        let screened = declared.contains(.screen)
        func told(_ form: GlyphForm, _ found: [Finding]) -> [Finding] {
            screened ? found.map { named(form, $0) } : found
        }
        let file: Data
        var parts: [GlyphForm: Data] = [:]
        do {
            file = try GlyphFile.write(forms: made.mapValues { (theme: $0[0], denser: Array($0.dropFirst())) })
            for form in forms { parts[form] = try GlyphFile.part(file, form: form) }
        } catch {
            return ([Finding(rule: "schema", severity: .fail, detail: "the theme cannot be written: \(error)")], theme, nil)
        }

        // Each form's caps against its own part of the file.
        var findings = forms.flatMap { told($0, budget(themes: made[$0] ?? [], fileBytes: parts[$0]?.count ?? file.count)) }
        if Check.fails(findings) {
            findings.append(Finding(
                rule: "budget", severity: .info,
                detail: "the app would not read a theme past a cap, so no other rule is run"))
            return (findings, theme, nil)
        }
        findings += forms.flatMap { told($0, layers(themes: made[$0] ?? [])) }
        // The file is read back as the app reads it, a form and a density at a time, so what it refuses is refused here.
        for form in forms {
            do {
                for one in made[form] ?? [] { _ = try GlyphFile.read(parts[form] ?? file, density: one.density) }
            } catch {
                findings += told(form, [Finding(rule: "schema", severity: .fail, detail: "\(error)")])
                return (sorted(findings), theme, nil)
            }
        }

        let drawn = wanted.intersection(["F1", "A1", "A2", "A3", "A4", "A5", "R1", "R-strip"])
        for form in forms {
            let themes = made[form] ?? []
            // The rules of the drawn theme, once a density; the strip's each in its own window.
            let several = themes.count > 1
            var found: [Finding] = []
            for one in themes {
                var each: [Finding] = []
                if wanted.contains("pure") { each += try pure(folder: folder, whole: one, values: values) }
                if wanted.contains("G1") { each += seams(one) }
                if form == .strip, !drawn.isEmpty, view == .terminal {
                    each += try Shot.withRenderer { renderer in
                        var each: [Finding] = []
                        if drawn.contains("F1") { each += try flashes(theme: one, renderer: renderer) }
                        if !drawn.isDisjoint(with: ["A1", "A2", "R1", "R-strip"]) {
                            each += try stills(theme: one, rules: drawn, tell: several, renderer: renderer)
                        }
                        if drawn.contains("A3") { each += try soon(theme: one, renderer: renderer) }
                        return each
                    }
                }
                if form == .strip, view == .shown, !drawn.isDisjoint(with: ["F1", "A1", "A2", "A3"]) {
                    each += try panel(theme: one, rules: drawn, tell: several)
                }
                found += several ? each.map { named(one.density, $0) } : each
            }
            // The screen form's, once a view, each in the density that view shows.
            if form == .screen, !drawn.isEmpty {
                found += try screen(
                    themes: themes, rules: drawn, inTerminal: view == .terminal && !declared.contains(.strip))
            }
            // Where a theme is shown there is no text to read: said once a form.
            if view == .shown, !drawn.isDisjoint(with: ["R1", "R-strip"]) {
                found.append(Finding(rule: "R1", severity: .info, detail: noTextToRead))
            }
            findings += told(form, found)
        }
        // A moment's expectations are of the theme's structure, the same in every density: run once, on density 1's of
        // the form it is drawn in.
        var passedMoments = 0
        if wanted.contains(GlyphMoments.rule) {
            let ran = try moments(
                folder: folder, themes: made.compactMapValues(\.first), declared: declared, file: momentsFile,
                momentNames: momentNames, view: view)
            findings += ran.findings
            passedMoments = ran.passed
        }
        if let only {
            // The screen form's own rules are passed over only in a theme that has one.
            let own = screened ? [] : ["A4", "A5"]
            let passed = rules.filter { !["schema", "budget", "layers"].contains($0) && !own.contains($0) && !only.contains($0) }
            if !passed.isEmpty {
                findings.append(Finding(
                    rule: "schema", severity: .info,
                    detail: "only schema, budget, layers\(only.isEmpty ? "" : ", " + only.joined(separator: ", ")) run: "
                        + "\(passed.joined(separator: ", ")) passed over"))
            }
        }
        var result = sorted(findings)
        // A check of fewer forms than the source declares says so last, with the moments it passed over.
        let passedForms = declared.filter { !forms.contains($0) }
        if !passedForms.isEmpty {
            let moments = wanted.contains(GlyphMoments.rule)
                ? ", and \(passedMoments) moment\(passedMoments == 1 ? "" : "s") drawn in \(passedForms.count == 1 ? "it" : "them")"
                : ""
            result.append(Finding(
                rule: "schema", severity: .info,
                detail: "only the \(forms.map(\.rawValue).joined(separator: " and ")) form judged: the "
                    + "\(passedForms.map(\.rawValue).joined(separator: " and ")) form passed over" + moments))
        }
        return (result, theme, file)
    }

    /// A screen form's drawn rules of those in `rules`, each line beginning with the view it was judged in: F1, A1 to
    /// A3 and A5 over the whole of `View.screen`, A4 in each of `View.crops`, and with `inTerminal` (a theme with no
    /// strip, whose screen form a terminal shows) A1 to A3, R1 and R-strip in `View.terminal`. Each view finds the
    /// question's and the urgency's weakest ticks in itself: what moves or grows past a crop's edge is weakest there at
    /// another tick than over the whole screen.
    static func screen(themes: [GlyphTheme], rules: Set<String>, inTerminal: Bool) throws -> [Finding] {
        try Shot.withRenderer { renderer in
            var found: [Finding] = []
            func at(_ view: View, _ list: [Finding]) -> [Finding] {
                list.map { var f = $0; f.detail = "\(view.told): " + f.detail; return f }
            }
            let whole = View.screen, one = shown(themes, in: whole)
            if rules.contains("F1") { found += at(whole, try flashes(theme: one, view: whole, renderer: renderer)) }
            let asks = !rules.isDisjoint(with: ["A1", "A2", "A5"])
            let weakest = asks
                ? (try weakestTick("asking", theme: one, view: whole, renderer: renderer),
                    try weakestTick("urgent", theme: one, view: whole, renderer: renderer))
                : (0, 0)
            let onWhole = rules.intersection(["A1", "A2", "A5"])
            if !onWhole.isEmpty {
                found += at(
                    whole, try stills(theme: one, rules: onWhole, tell: true, view: whole, weakest: weakest, renderer: renderer))
            }
            if rules.contains("A3") { found += at(whole, try soon(theme: one, view: whole, renderer: renderer)) }
            if rules.contains("A4") {
                for crop in View.crops {
                    let cropped = try stills(
                        theme: shown(themes, in: crop), rules: ["A1"], view: crop, renderer: renderer)
                    found += at(crop, cropped.map { var f = $0; f.rule = "A4"; return f })
                }
            }
            if inTerminal {
                let terminal = View.terminal, one = shown(themes, in: terminal)
                let inIt = rules.intersection(["A1", "A2", "R1", "R-strip"])
                if !inIt.isEmpty {
                    found += at(
                        terminal, try stills(theme: one, rules: inIt, tell: true, view: terminal, renderer: renderer))
                }
                if rules.contains("A3") { found += at(terminal, try soon(theme: one, view: terminal, renderer: renderer)) }
            }
            return found
        }
    }

    /// A strip's drawn rules of those in `rules` where it is shown, in the panel of its density (`panel(at:)`) without
    /// text, each line beginning with that panel as `screen` begins its lines: F1 over the whole panel, A1 and A2 at
    /// the question's and the urgency's weakest ticks in it, A3 there; with `tell`, A1's note. R1 and R-strip have no
    /// text to read in it.
    static func panel(theme: GlyphTheme, rules: Set<String>, tell: Bool) throws -> [Finding] {
        let view = panel(at: theme.density)
        return try Shot.withRenderer { renderer in
            var found: [Finding] = []
            if rules.contains("F1") { found += try flashes(theme: theme, view: view, renderer: renderer) }
            let asks = rules.intersection(["A1", "A2"])
            if !asks.isEmpty {
                found += try stills(theme: theme, rules: asks, tell: tell, view: view, renderer: renderer)
            }
            if rules.contains("A3") { found += try soon(theme: theme, view: view, renderer: renderer) }
            return found.map { var f = $0; f.detail = "\(view.told): " + f.detail; return f }
        }
    }

    /// The finding, its line naming the form it was found in.
    static func named(_ form: GlyphForm, _ finding: Finding) -> Finding {
        var finding = finding
        finding.detail = "\(form.rawValue): " + finding.detail
        return finding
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

    /// moments: each of the folder's own moments run on density 1's theme of the form it is drawn in (`GlyphMoments.form`),
    /// a fail for each lint line and each expectation not met, its line beginning with that form when the theme has a
    /// screen form; a moment naming a form the theme lacks is one fail naming the forms it has, and a file that does not
    /// read is one fail. A theme with no moments has none. `file` is a
    /// moments file in place of the folder's own, `momentNames` the moments of it that run. A moment's form is found
    /// among the forms the source `declared` (those of `themes` when nil), and a moment drawn in a declared form
    /// `themes` lacks, which a check of fewer forms did not bake, is passed over and counted in `passed`. With
    /// `view` `.terminal` a moment that names neither a size nor a form runs in the terminal's 960 × 600 window, as
    /// check ran it before the panel, so the old way judges the same moments it did.
    static func moments(
        folder: URL, themes: [GlyphForm: GlyphTheme], declared: [GlyphForm]? = nil, file: URL? = nil,
        momentNames: [String]? = nil, view: CheckView = .shown
    ) throws -> (findings: [Finding], passed: Int) {
        var own: [Moment]
        if let file, !FileManager.default.fileExists(atPath: file.path) {
            return ([Finding(rule: GlyphMoments.rule, severity: .fail, detail: "\(file.path): no such moments file")], 0)
        }
        do {
            own = try file.map { try Moments.load(file: $0) } ?? GlyphMoments.load(folder: folder)
        } catch let error as MomentsError {
            return ([Finding(rule: GlyphMoments.rule, severity: .fail, detail: error.message)], 0)
        }
        if let momentNames { own = try chosen(own, momentNames, file: file) }
        if view == .terminal {
            own = own.map { moment in
                var moment = moment
                if moment.sizes == nil, moment.form == nil { moment.sizes = ["960x600"] }
                return moment
            }
        }
        let has = declared ?? GlyphForm.allCases.filter { themes[$0] != nil }
        var passed = 0
        let findings = try own.flatMap { moment -> [Finding] in
            switch GlyphMoments.form(moment, among: has) {
            case .failure(let refusal):
                return [Finding(rule: GlyphMoments.rule, severity: .fail, detail: "\(Printable.name(moment.name)): \(refusal.line)")]
            case .success(let form):
                guard let theme = themes[form] else {
                    passed += 1
                    return []
                }
                // A theme with a screen form tells each line's form, as its other rules do.
                let found = try GlyphMoments.run(moment, theme: theme, forms: has)
                return has.contains(.screen) ? found.map { named(form, $0) } : found
            }
        }
        return (findings, passed)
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
    /// within it for no text, the strip still drawn). A `view` given is the window instead, with its text or none, a
    /// view without text drawn as a surface the scene has to itself.
    static func options(
        at moment: String, weather: String? = nil, signals: String = "", seconds: Double = 0, still: Bool = false,
        textRight: Double?? = nil, density: Double = 1, view: View? = nil
    ) throws -> ShotOptions {
        var options = try ShotOptions.parse(["--at", moment] + (weather.map { ["--weather", $0] } ?? []))
        let window = window(at: density)
        (options.width, options.height, options.sized) = (window.width, window.height, true)
        options.textRight = textRight ?? window.textRight
        if let view {
            (options.width, options.height, options.textRight) = (view.width, view.height, view.textRight)
            options.noText = view.textRight == nil
        }
        options.signals = signals
        options.seconds = seconds
        options.still = still
        return options
    }

    // MARK: F1

    /// F1: at the night moment, the 240 ticks after the question arrives one second into the scene, and the 240 ticks
    /// from a question already urgent, each judged by `FlashFrames` over the strip of the widest window a 960 pt window
    /// gives a scene (no text), or over the whole of a `view` without text, the frames read as they are drawn.
    static func flashes(theme: GlyphTheme, view: View? = nil, renderer: SceneRenderer) throws -> [Finding] {
        let ticks = 240
        var findings: [Finding] = []
        for (what, signals, at) in [("after the question arrives", "asking", 1.0), ("of an urgent question", "urgent", 0)] {
            let first = GlyphShot.tick(of: at)
            let options = try options(
                at: night, signals: signals, seconds: Double(first + ticks) / 24, textRight: .some(nil),
                density: theme.density, view: view)
            let scale = GlyphShot.scale
            let grid = GlyphShot.grid(theme: theme, options: options, scale: scale)
            // Left of the strip the scene draws only ink 0, which never flashes; the grid's left edge in screen points.
            // A view without text is the scene's whole.
            let left = view == nil ? Int((grid.left * grid.fit.scale).rounded(.down)) * scale : 0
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
