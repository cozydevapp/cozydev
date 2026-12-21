import CozyCore
import CryptoKit
import Foundation

/// Turns a glyph theme's folder (a manifest whose kind is "glyphs") into its file of format 2: runs cozy.js and the
/// theme's sources once in the locked sandbox, calls generate({seed: 1}), whose result is what `g.doc()` returns (the
/// head, and each layer's cells as bytes), judges it as the reader does, writes the file, and reads it back.
public enum GlyphBake {
    /// Where the runs of glyph bakes and pictures in this task are told, for a caller that is not `bake` (whose report
    /// has its own); none unless the caller binds one.
    @TaskLocal public static var tally: RunTally?

    /// The runs told so far to the tally bound, none when there is none.
    public static var runs: [RunUse] { tally?.uses ?? [] }

    /// The densities a form is baked in beside density 1, told from its canvas (its form, size and the densities it
    /// lists) once the form's run at density 1 has made it, and from the forms the source declares.
    public typealias Shown = (GlyphCanvas, [GlyphForm]) -> [Double]

    /// Bakes <folder> to <folder>/<name>.scene.bin (format 2), or to `out`, with its source map beside it
    /// (`SourceMap`, each layer's and field's rows as "layer:<name>" and "field:<name>"). A bake with values writes
    /// only to an `out` outside the folder, as `Bake` does.
    ///
    /// The source runs once a form and density (R4): first in its first form at density 1, whose head lists the forms
    /// the source declares and whose canvas lists that form's densities, then at each further density, then each other
    /// form the same way, each run's budget scaled by its density's square times its canvas's area. `forms` keeps to
    /// those named (nil for every form the source declares), `densities` to those named in each form (1 always among
    /// them; nil for every density the form lists), and each form's canvas lists the densities it holds. Runs of a
    /// form that differ in what the file holds once are refused with a line naming what differs. One file holds every
    /// form kept (`GlyphFile.write(forms:)`); a file of the strip alone is the file a theme without a screen always
    /// had. The source map is the first run's. With `shown`, the density each form's views show is kept too (`app
    /// start`, R5). A theme that asks for characters is run as R5 has it (`asking`), and its characters are
    /// drawn from the tool's font.
    public static func bake(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], out: URL? = nil,
        densities: [Double]? = nil, forms: [GlyphForm]? = nil, shown: Shown? = nil
    ) throws -> BakeReport {
        try bake(
            folder: folder, budget: budget, values: values, out: out, densities: densities, forms: forms, shown: shown,
            draw: GlyphCharDraw.images)
    }

    /// The bake with the characters' images drawn by `draw` (the set, density 1's cell), as a test makes them by hand.
    static func bake(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], out: URL? = nil,
        densities: [Double]? = nil, forms: [GlyphForm]? = nil, shown: Shown? = nil,
        draw: (String, GlyphCellSize) throws -> Data
    ) throws -> BakeReport {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValues(values, out: out, folder: folder)
        // The bake's own tally for its report; what it told is told on to a tally the caller bound.
        let outer = tally, mine = RunTally()
        defer { outer?.add(mine.uses) }
        let made = try $tally.withValue(mine) {
            try whole(
                folder: folder, manifest: manifest, budget: budget, values: values, densities: densities, forms: forms,
                shown: shown, draw: draw)
        }
        let data: Data
        var parts: [GlyphForm: Data] = [:]
        do {
            data = try GlyphFile.write(forms: made.themes.mapValues { (theme: $0[0], denser: Array($0.dropFirst())) })
            // The file is read back as the app reads it, so what it refuses is refused here.
            for form in made.order {
                let part = try GlyphFile.part(data, form: form)
                parts[form] = part
                for one in made.themes[form] ?? [] {
                    guard try GlyphFile.read(part, density: one.density) == one else {
                        throw BakeError.glyphs(
                            made.named(form) + "the file read back at density \(GlyphFile.word(one.density)) is not the "
                                + "theme that was baked")
                    }
                }
            }
        } catch let error as GlyphFileError {
            throw BakeError.glyphs(error.description)
        }
        let map = try SourceMap.baked(rows: made.run.rows, scene: data, sources: made.run.sources)
        let output = out ?? folder.appendingPathComponent("\(manifest.name).scene.bin")
        do {
            try data.write(to: output, options: .atomic)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(map).write(to: SourceMap.url(forScene: output), options: .atomic)
        } catch {
            throw BakeError.manifest("cannot write \(output.path) and its map: \(error.localizedDescription)")
        }
        // Each form's caps against its own part, a later form's named by it.
        let caps = made.order.flatMap { form in
            Self.caps(of: made.themes[form] ?? [], fileBytes: parts[form]?.count ?? data.count).map { use in
                var use = use
                if form != made.order[0] { use.name = "\(form.rawValue) form: \(use.name)" }
                return use
            }
        }
        let first = made.themes[made.order[0]] ?? []
        return BakeReport(
            outputPath: output.path, ticks: made.run.ticks, heapPeak: made.run.heapPeak, bytes: data.count, caps: caps,
            densities: first.first?.canvas.densities ?? [], listed: made.listed, runs: mine.uses)
    }

    /// The theme whole in its first form, every frame of it, once a density it keeps (R4), density 1 first: what
    /// `check` judges. `densities` keeps to those named (1 always among them; nil for every density the form lists),
    /// and each theme's canvas lists the densities kept.
    static func themes(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], densities: [Double]? = nil
    ) throws -> [GlyphTheme] {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        let made = try whole(
            folder: folder, manifest: manifest, budget: budget, values: values, densities: densities, forms: nil,
            shown: nil, firstOnly: true, draw: GlyphCharDraw.images)
        return made.themes[made.order[0]] ?? []
    }

    /// The theme whole in each form it keeps, every frame of it, once a density each keeps, density 1 first: what a
    /// bake writes. `forms` keeps to those named (nil for every form the source declares) and `densities` to those
    /// named in each form, as `bake` keeps them.
    public static func forms(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], densities: [Double]? = nil,
        forms: [GlyphForm]? = nil
    ) throws -> [GlyphForm: [GlyphTheme]] {
        try made(folder: folder, budget: budget, values: values, densities: densities, forms: forms).themes
    }

    /// `forms`, with the forms the source declares beside those kept: what `check` judges, which tells a form passed
    /// over from one the theme does not have.
    public static func made(
        folder: URL, budget: JSBudget = .glyphs, values: [String: String] = [:], densities: [Double]? = nil,
        forms: [GlyphForm]? = nil
    ) throws -> (themes: [GlyphForm: [GlyphTheme]], declared: [GlyphForm]) {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        let made = try whole(
            folder: folder, manifest: manifest, budget: budget, values: values, densities: densities, forms: forms,
            shown: nil, draw: GlyphCharDraw.images)
        return (made.themes, made.declared)
    }

    /// The forms the source declares, as the bake's first run lists them: the run `bake` makes first (`firstRun`), so a
    /// cache that holds the bake's runs gives it without running the source again. `unfetched` is called once, before
    /// a run that is made rather than fetched, so a caller can say why it waits; this says nothing itself.
    public static func declaredForms(
        folder: URL, values: [String: String] = [:], unfetched: () -> Void = {}
    ) throws -> [String] {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        var told = false
        let (run, _) = try firstRun(
            folder: folder, manifest: manifest, budget: .glyphs, values: values, form: nil, draw: GlyphCharDraw.images
        ) {
            if !told { told = true; unfetched() }
        }
        return run.forms.map(\.rawValue)
    }

    /// The forms `--forms` names: "all" (nil, every form the source declares), "strip" or "screen".
    public static func forms(_ text: String) throws -> [GlyphForm]? {
        if text == "all" { return nil }
        guard let form = GlyphForm(rawValue: text) else {
            throw BakeError.manifest("--forms is strip, screen or all; not \(text)")
        }
        return [form]
    }

    /// The caps of the whole file and density 1, then the rows each further density has of its own.
    static func caps(of themes: [GlyphTheme], fileBytes: Int) -> [CapUse] {
        guard let first = themes.first else { return [] }
        var caps = GlyphCaps.use(of: first, fileBytes: fileBytes)
        for dense in themes.dropFirst() {
            let named = Set(caps.map(\.name))
            caps += GlyphCaps.use(of: dense, fileBytes: fileBytes).filter { !named.contains($0.name) }
        }
        return caps
    }

    /// What `whole` makes: the first run, the forms kept in the order a file holds them, each form's themes (density 1
    /// first), the first form's own list of densities, and whether a refusal names its form (a source that declares
    /// more than the strip).
    private struct Whole {
        var run: Run, order: [GlyphForm], themes: [GlyphForm: [GlyphTheme]], listed: [Double], naming: Bool
        /// The forms the source declares, whichever of them were kept.
        var declared: [GlyphForm]

        /// What begins a refusal of `form`'s: "the screen form: ", or nothing for a source of the strip alone.
        func named(_ form: GlyphForm) -> String { naming ? "the \(form.rawValue) form: " : "" }
    }

    /// The first run, in the first form kept at density 1 (twice for a theme that asks for characters, R5), whose head
    /// lists the forms the source declares; then, form by form, its run at density 1 (the first run, for the first
    /// form) and one run a further density kept, each given the same characters, each judged. With `firstOnly` only
    /// the first form is made.
    private static func whole(
        folder: URL, manifest: Bake.Manifest, budget: JSBudget, values: [String: String], densities: [Double]?,
        forms: [GlyphForm]?, shown: Shown?, firstOnly: Bool = false, draw: (String, GlyphCellSize) throws -> Data
    ) throws -> Whole {
        let asked = forms.map { named in GlyphForm.allCases.filter { named.contains($0) } }
        if asked?.isEmpty == true { throw BakeError.glyphs("forms: none is named; a bake keeps one form or more") }
        func once(_ form: GlyphForm?, density d: Double, area: Double?, chars: String?) throws -> Run {
            try first(form: form, budget: budget, density: d, area: area) { form, budget in
                try self.run(
                    folder: folder, manifest: manifest, budget: budget, values: values, loopTicks: nil, wanted: d,
                    form: form, chars: chars)
            }
        }
        let (run, given) = try firstRun(
            folder: folder, manifest: manifest, budget: budget, values: values, form: asked?.first, draw: draw)
        let declared = run.forms
        let firstForm = try formOf(run)
        let order = firstOnly ? [firstForm] : (asked ?? GlyphForm.allCases.filter { declared.contains($0) })
        for form in order where !declared.contains(form) {
            throw BakeError.glyphs(noForm(form, has: declared))
        }
        let naming = declared != [.strip]
        var themes: [GlyphForm: [GlyphTheme]] = [:]
        var listed: [Double] = []
        // The runs known so far, told to the progress: those done, and `more` still to come. Told first in the first
        // form, whose densities its first run lists, so that run is not taken for the whole bake.
        func known(_ more: Int) {
            if let progress = RexProgress.current { progress.found(progress.steps + more) }
        }
        // A form not yet run is guessed at the first form's count of densities kept: a guess over the truth only slows
        // the climb, one under it would reach 99 with a form still ahead.
        var guess = 1
        for (index, form) in order.enumerated() {
            let name = naming ? "the \(form.rawValue) form: " : ""
            do {
                let one = form == firstForm
                    ? run : try knowing(given) { chars in try once(form, density: 1, area: nil, chars: chars) }
                var theme = try judged(one, given: given)
                guard theme.canvas.form == form else {
                    throw BakeError.glyphs("the run for the \(form.rawValue) form built the \(theme.canvas.form.rawValue) form")
                }
                let list = theme.canvas.densities
                if form == order[0] { listed = list }
                let kept = try chosen(
                    densities.map { named in named + (shown.map { $0(theme.canvas, declared) } ?? []) },
                    of: list)
                theme.canvas.densities = kept
                // This form's further densities are known now, beside the guess for each form after it.
                if index == 0 { guess = max(1, kept.count) }
                known(kept.count - 1 + order[(index + 1)...].filter { $0 != firstForm }.count * guess)
                let area = GlyphCaps.area(of: theme.canvas)
                var each = [theme]
                for d in kept.dropFirst() {
                    let denser = try knowing(given) { chars in try once(form, density: d, area: area, chars: chars) }
                    var dense = try judged(denser, given: given)
                    guard GlyphFile.same(dense.density, d) else {
                        throw BakeError.glyphs(
                            "the run for density \(GlyphFile.word(d)) built density \(GlyphFile.word(dense.density))")
                    }
                    dense.canvas.densities = kept
                    each.append(dense)
                }
                themes[form] = each
            } catch BakeError.glyphs(let line) where naming {
                throw BakeError.glyphs(name + line)
            }
        }
        return Whole(run: run, order: order, themes: themes, listed: listed, naming: naming, declared: declared)
    }

    /// The bake's first run: in `form` (nil: the first form the theme has) at density 1, asked for its characters as
    /// R5 has it. `whole` and `declaredForms` both make it here, so their runs, and their keys in the cache, are one.
    /// `unfetched` is called before each run that is made rather than fetched.
    private static func firstRun(
        folder: URL, manifest: Bake.Manifest, budget: JSBudget, values: [String: String], form: GlyphForm?,
        draw: (String, GlyphCellSize) throws -> Data, unfetched: () -> Void = {}
    ) throws -> (run: Run, given: Given?) {
        try asking(draw: draw) { chars in
            try first(form: form, budget: budget, density: 1, area: nil) { form, budget in
                try self.run(
                    folder: folder, manifest: manifest, budget: budget, values: values, loopTicks: nil, wanted: 1,
                    form: form, chars: chars, unfetched: unfetched)
            }
        }
    }

    /// A run of the source in `form` at density `d`, its budget `base` scaled by d² times the canvas's area: `area`
    /// when it is known, 1 for the strip, and for a screen whose canvas is not yet known the largest a screen canvas
    /// may have. With no form, the run is of the first of `order` the theme has (by default its first: the strip, or
    /// the screen for a theme without a strip); a form it lacks is refused at once in cozy.glyphs and the run made in
    /// the next, so a theme of the screen alone runs with a screen's budget. `screen`, when given, is the screen
    /// form's own density for the budget, as a run of the screen form may want another density than the strip's.
    private static func first(
        form: GlyphForm?, order: [GlyphForm] = [.strip, .screen], budget base: JSBudget, density d: Double,
        screen: Double? = nil, area: Double?, _ attempt: (GlyphForm, JSBudget) throws -> Run
    ) throws -> Run {
        func budget(_ form: GlyphForm) -> JSBudget {
            let d = form == .screen ? screen ?? d : d
            return base.scaled(by: d * d * (area ?? (form == .strip ? 1 : GlyphCaps.largestArea)))
        }
        let tried = form.map { [$0] } ?? order
        for (i, each) in tried.enumerated() {
            do {
                return try attempt(each, budget(each))
            } catch let refused as NoForm where refused.has.contains(where: tried[(i + 1)...].contains) {
                continue
            } catch let refused as NoForm {
                throw BakeError.glyphs(noForm(refused.asked, has: refused.has))
            }
        }
        // Only an empty `order` comes here: there was no form to try.
        throw BakeError.glyphs("forms: no form was given to try")
    }

    /// The line that refuses a form the source does not declare.
    private static func noForm(_ form: GlyphForm?, has: [GlyphForm]) -> String {
        "forms: the theme has no \(form?.rawValue ?? "such") form; its forms are "
            + (has.isEmpty ? "none" : has.map(\.rawValue).joined(separator: ", "))
    }

    /// The form a run built, from its head.
    private static func formOf(_ run: Run) throws -> GlyphForm {
        guard let form = run.built else { throw BakeError.glyphs("head: the run does not say which form it built") }
        return form
    }

    /// The densities a bake keeps of those the theme lists: all of them for nil, else those named and 1; a named one
    /// the theme does not list is refused.
    static func chosen(_ named: [Double]?, of listed: [Double]) throws -> [Double] {
        guard let named else { return listed }
        for d in named where !listed.contains(where: { GlyphFile.same($0, d) }) {
            throw BakeError.glyphs(
                "density \(GlyphFile.word(d)) is not one of the theme's, which are "
                    + listed.map(GlyphFile.word).joined(separator: ", "))
        }
        return listed.enumerated().filter { i, d in i == 0 || named.contains { GlyphFile.same($0, d) } }.map(\.element)
    }

    /// The densities `--densities` names: "all" (nil, every density the theme lists) or numbers split by commas.
    public static func densities(_ text: String) throws -> [Double]? {
        if text == "all" { return nil }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.filter(\.isFinite)
        guard !parts.isEmpty, numbers.count == parts.count else {
            throw BakeError.manifest("--densities is all or a list of densities split by commas, like 1,1.5; not \(text)")
        }
        return numbers
    }

    /// The theme in memory, from one run in `form` (nil for the first of `order` the theme has, by default its first:
    /// the strip, else the screen) at the density `wanted` picks (the densest the form lists not over it, as `GlyphFit.density` picks), its budget scaled
    /// by the square of `wanted` held to 1...4 times the canvas's area (a screen's largest, since its canvas is not
    /// known before the run). With `loopTicks`, a loop's draw function is called only for the frames those ticks show
    /// (`GlyphPlayer.loopFrame`) and its other frames are empty; stills, parts and clips are always whole. A theme that
    /// asks for characters is run twice (R5). For a picture, never for a file that ships.
    public static func theme(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1,
        screenWanted: Double? = nil, form: GlyphForm? = nil, order: [GlyphForm] = [.strip, .screen]
    ) throws -> GlyphTheme {
        try mapped(
            folder: folder, values: values, loopTicks: loopTicks, wanted: wanted, screenWanted: screenWanted, form: form,
            order: order, draw: GlyphCharDraw.images
        ).theme
    }

    /// The theme for a picture with the characters' images drawn by `draw`, as a test makes them by hand.
    static func theme(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1,
        form: GlyphForm? = nil, draw: (String, GlyphCellSize) throws -> Data
    ) throws -> GlyphTheme {
        try mapped(folder: folder, values: values, loopTicks: loopTicks, wanted: wanted, form: form, draw: draw).theme
    }

    /// The theme for a picture as `theme` gives it, with the source rows its layers and fields were made on (the map a
    /// bake writes beside its file, here with no file: its scene digest is empty). `screenWanted`, when given, is the
    /// scale a run of the screen form is made for in place of `wanted` (its budget scaled the same way), so one call
    /// can try the screen at one density and fall to the strip at another without a second bake.
    static func mapped(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1,
        screenWanted: Double? = nil, form: GlyphForm? = nil, order: [GlyphForm] = [.strip, .screen],
        draw: (String, GlyphCellSize) throws -> Data = GlyphCharDraw.images
    ) throws -> (theme: GlyphTheme, map: SourceMap) {
        let made = try declaring(
            folder: folder, values: values, loopTicks: loopTicks, wanted: wanted, screenWanted: screenWanted, form: form,
            order: order, draw: draw)
        return (made.theme, made.map)
    }

    /// The theme in each form the source declares, from one run a form at density 1 with `loopTicks`, the first form's
    /// run saying which forms there are: what a theme's moments are linted against, never a file that ships.
    static func eachForm(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil
    ) throws -> [GlyphForm: GlyphTheme] {
        let first = try declaring(folder: folder, values: values, loopTicks: loopTicks)
        var themes = [first.theme.canvas.form: first.theme]
        for form in first.forms where themes[form] == nil {
            themes[form] = try mapped(folder: folder, values: values, loopTicks: loopTicks, form: form).theme
        }
        return themes
    }

    /// `mapped`, with the forms the source declares, as the run that made the theme lists them.
    static func declaring(
        folder: URL, values: [String: String] = [:], loopTicks: ClosedRange<Int>? = nil, wanted: Double = 1,
        screenWanted: Double? = nil, form: GlyphForm? = nil, order: [GlyphForm] = [.strip, .screen],
        draw: (String, GlyphCellSize) throws -> Data = GlyphCharDraw.images
    ) throws -> (theme: GlyphTheme, map: SourceMap, forms: [GlyphForm]) {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        try Bake.checkValueNames(values)
        func held(_ x: Double) -> Double { x.isFinite ? min(max(x, 1), GlyphCaps.densest) : 1 }
        func finite(_ x: Double) -> Double { x.isFinite ? x : 1 }
        let (run, given) = try asking(draw: draw) { chars in
            try first(
                form: form, order: order, budget: .glyphs, density: held(wanted), screen: screenWanted.map(held),
                area: nil
            ) { form, budget in
                try self.run(
                    folder: folder, manifest: manifest, budget: budget, values: values, loopTicks: loopTicks,
                    wanted: finite(form == .screen ? screenWanted ?? wanted : wanted), form: form, chars: chars)
            }
        }
        let theme: GlyphTheme
        do {
            theme = try judged(run, given: given)
        } catch BakeError.glyphs(let line) where run.forms != [.strip] {
            throw BakeError.glyphs("the \((try? formOf(run))?.rawValue ?? "first") form: " + line)
        }
        return (theme, try SourceMap.baked(rows: run.rows, scene: Data(), sources: run.sources), run.forms)
    }

    // MARK: Characters (R5)

    /// What a theme's source asked for and was given: the characters drawn, and the constant `COZY_GLYPH_CHARS` that
    /// tells a run of the source what they are, `{asked, set, cell, shapes, covers}` (`asked` is the ask's set, null
    /// for the standard characters; the shapes and covers are `GlyphChars`' of the images drawn).
    struct Given {
        var chars: GlyphChars
        var constant: String
    }

    /// What begins the message of the error a source throws to ask for its characters; JSON follows it,
    /// `{"set": <string or null>, "cell": [w, h]}`.
    static let marker = "COZY_WANTS_CHARS "

    /// The source run as R5 has it: once without characters; if that run asks for them, the ask held to the bounds a
    /// file's `chars` and cell have, the images drawn by `draw`, and the source run again with them. An ask in that
    /// second run is refused. A theme that asks for nothing is run once, and given nothing.
    private static func asking(
        draw: (String, GlyphCellSize) throws -> Data, _ attempt: (String?) throws -> Run
    ) throws -> (run: Run, given: Given?) {
        let ask: Substring
        do {
            return (try attempt(nil), nil)
        } catch BakeError.script(.exception(let message)) {
            guard let found = asked(in: message) else { throw BakeError.script(.exception(message)) }
            ask = found
        }
        let (set, cell) = try held(ask)
        let drawn = set ?? GlyphCharDraw.standard
        let images = try draw(drawn, cell)
        if let problem = GlyphChars.imagesProblem(images.count, count: drawn.unicodeScalars.count, cell: cell) {
            throw BakeError.glyphs(problem)
        }
        let chars = GlyphChars(set: drawn, images: images)
        let fields: [String: Any] = [
            "asked": set.map { $0 as Any } ?? NSNull(), "set": drawn, "cell": [cell.width, cell.height],
            "shapes": chars.shapes(cell: cell), "covers": chars.covers(cell: cell),
        ]
        // Sorted, so the constant's bytes, and with them the run cache's key, are the same in every bake.
        let constant = String(
            decoding: try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]), as: UTF8.self)
        let given = Given(chars: chars, constant: constant)
        return (try knowing(given, attempt), given)
    }

    /// A run of the source given the characters it asked for (or none), in which an ask is refused.
    private static func knowing(_ given: Given?, _ attempt: (String?) throws -> Run) throws -> Run {
        do {
            return try attempt(given?.constant)
        } catch BakeError.script(.exception(let message)) {
            guard let ask = asked(in: message) else { throw BakeError.script(.exception(message)) }
            guard let given else {
                throw BakeError.glyphs(
                    "chars: the source asked for characters (\(excerpt(ask))) in a later density's run, and for none in "
                        + "density 1's; a theme asks for the same characters in every run")
            }
            throw BakeError.glyphs(
                "chars: the source asked for characters again (\(excerpt(ask))) once it had "
                    + "\(Printable.quoted(given.chars.set)); a theme asks for one set of characters in one cell, the same in "
                    + "every run")
        }
    }

    /// A text a line quotes, its first 80 characters.
    private static func excerpt<S: StringProtocol>(_ text: S) -> String {
        Printable.quoted(text.count > 80 ? String(text.prefix(80)) + "…" : String(text))
    }

    /// The JSON of the ask in a script's error, from the marker to the end of its line; nil when there is none.
    static func asked(in message: String) -> Substring? {
        guard let at = message.range(of: marker) else { return nil }
        return message[at.upperBound...].prefix { $0 != "\n" }
    }

    /// The ask held to the bounds a file's `chars` and cell have: a set that `GlyphChars.problem` passes, or null for
    /// the standard characters, and a cell of whole points whose sides are within `GlyphCaps.cellSide`.
    static func held(_ ask: Substring) throws -> (set: String?, cell: GlyphCellSize) {
        let shape = "{\"set\": a string of characters or null, \"cell\": [width, height]}"
        guard let object = try? JSONSerialization.jsonObject(with: Data(ask.utf8)),
            let fields = object as? [String: Any], let given = fields["set"], let sides = fields["cell"] as? [Any]
        else {
            throw BakeError.glyphs("chars: the source's ask for characters is not \(shape): \(excerpt(ask))")
        }
        let set: String?
        switch given {
        case is NSNull: set = nil
        case let text as String:
            if let problem = GlyphChars.problem(text) { throw BakeError.glyphs(problem) }
            set = text
        default:
            throw BakeError.glyphs(
                "chars: the ask's set is a string of characters, or null for the standard ones, not "
                    + excerpt(String(describing: given)))
        }
        let bounds = GlyphCaps.cellSide
        let numbers = sides.compactMap { ($0 as? NSNumber).map(\.doubleValue) }
        guard numbers.count == 2, sides.count == 2,
            numbers.allSatisfy({ $0 == $0.rounded() && Double(bounds.lowerBound) <= $0 && $0 <= Double(bounds.upperBound) })
        else {
            let said = numbers.count == sides.count
                ? numbers.map(GlyphFile.word).joined(separator: " × ") + " pt"
                : excerpt(String(describing: sides))
            throw BakeError.glyphs(
                "chars: the ask's cell is \(said); it is [width, height], each side a whole "
                    + "\(bounds.lowerBound) to \(bounds.upperBound) pt")
        }
        return (set, GlyphCellSize(width: Int(numbers[0]), height: Int(numbers[1])))
    }

    /// SHA-256 (lower-case hex) of what a bake of the folder reads of it: the manifest's bytes, then each source's name
    /// and bytes in the manifest's order, each with its length before it. Two folders with the same digest bake the
    /// same theme with the same engine.
    public static func sourcesDigest(folder: URL) throws -> String {
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try glyphManifest(in: folder)
        var hasher = SHA256()
        func add(_ data: Data) {
            withUnsafeBytes(of: UInt64(data.count).littleEndian) { hasher.update(bufferPointer: $0) }
            hasher.update(data: data)
        }
        add(try Bake.readData(
            folder.appendingPathComponent("manifest.json"), cap: Bake.Caps.manifestBytes, label: "manifest.json"))
        for name in manifest.sources {
            add(Data(name.utf8))
            add(try Bake.readData(try Bake.source(name, in: folder), cap: Bake.Caps.sourceBytes, label: name))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Whether the folder's manifest says it holds a glyph theme.
    public static func isGlyphs(folder: URL) -> Bool {
        (try? Bake.readManifest(in: folder))?.kind == Bake.Manifest.glyphs
    }

    private static func glyphManifest(in folder: URL) throws -> Bake.Manifest {
        let manifest = try Bake.readManifest(in: folder)
        guard manifest.kind == Bake.Manifest.glyphs else {
            throw BakeError.glyphs("manifest.json's kind is not \"glyphs\": this folder holds a scene, which Bake bakes")
        }
        return manifest
    }

    /// What one run of the theme gave: the head as JSON, each layer's cells, the rows for the source map, the sources
    /// as they were read, and what the run spent.
    private struct Run {
        var head: String, cells: [Data], rows: String, sources: [(name: String, bytes: Data)]
        var ticks: Int, heapPeak: Int
        /// The forms the source declares, as the head lists them, and the form the run built (its canvas's).
        var forms: [GlyphForm], built: GlyphForm?
    }

    /// A form the bake asked a run for and the source does not declare: cozy.glyphs refuses it at once, with
    /// `formMarker` and `{asked, has}` as JSON.
    private struct NoForm: Error {
        var asked: GlyphForm?, has: [GlyphForm]
    }

    /// What begins the message of the error cozy.glyphs throws for a form the source does not declare.
    static let formMarker = "COZY_NO_FORM "

    /// One run of the source in `form`, given as the constant `COZY_GLYPH_FORM`; with `chars`, the constant
    /// `COZY_GLYPH_CHARS` (`Given`), without it none.
    private static func run(
        folder: URL, manifest: Bake.Manifest, budget: JSBudget, values: [String: String], loopTicks: ClosedRange<Int>?,
        wanted: Double, form: GlyphForm, chars: String?, unfetched: () -> Void = {}
    ) throws -> Run {
        guard let library = Bake.library else {
            throw BakeError.manifest("ThemeKit's cozy.js is missing from its resources")
        }
        let read = try manifest.sources.map { name in
            (name: name, bytes: try Bake.readData(try Bake.source(name, in: folder), cap: Bake.Caps.sourceBytes, label: name))
        }
        let sources = try read.map { (name: $0.name, source: try Bake.utf8($0.bytes, label: $0.name)) }
        let overrides = try JSONSerialization.data(withJSONObject: values.sorted { $0.key < $1.key }.map { [$0.key, $0.value] })
        let given = (name: "values.js", source: Bake.constantScript("COZY_VALUES", String(decoding: overrides, as: UTF8.self)))
        let shown = loopTicks.map { "[\($0.lowerBound), \($0.upperBound)]" } ?? "null"
        let ticks = (name: "ticks.js", source: Bake.constantScript("COZY_GLYPH_TICKS", shown))
        let scale = (name: "wanted.js", source: Bake.constantScript("COZY_GLYPH_WANTED", "\(wanted)"))
        let built = (name: "form.js", source: Bake.constantScript("COZY_GLYPH_FORM", "\"\(form.rawValue)\""))
        let known = chars.map { [(name: "chars.js", source: Bake.constantScript("COZY_GLYPH_CHARS", $0))] } ?? []

        let scripts = [library[0], given, ticks, scale, built] + known + [library[1]] + sources
        let call = "generate", argument = #"{"seed": 1}"#, also = "cozy.rows"
        func told(ticks: Int, fetched: Bool) {
            tally?.add(
                RunUse(form: form, density: wanted, ticks: ticks, budgetTicks: budget.interruptTicks, fetched: fetched))
            RexProgress.current?.step()
        }
        /// The run made in the sandbox; an ask for characters is told as a run and, with a cache, kept as one. A form
        /// refused is no run, and nothing that throws besides an ask is kept.
        func live(keeping key: String?, in cache: GlyphRunCache?) throws -> GlyphRunCache.Output {
            do {
                let made = try JSSandbox(budget: budget).run(scripts: scripts, call: call, argument: argument, also: also)
                let output = GlyphRunCache.Output(
                    json: made.json, ticks: made.ticks, heapPeak: made.heapPeak, also: made.also, bytes: made.bytes)
                // A store that fails leaves the run's result as good as before: it is used, only not kept.
                if let key, let cache { try? cache.store(key, .run(output)) }
                told(ticks: output.ticks, fetched: false)
                return output
            } catch JSSandboxError.exception(let message)
                where !message.contains(formMarker) && asked(in: message) != nil
            {
                if let key, let cache { try? cache.store(key, .ask(message)) }
                told(ticks: 0, fetched: false)
                throw JSSandboxError.exception(message)
            }
        }

        let result: GlyphRunCache.Output
        do {
            if let cache = GlyphRunCache.current {
                let key = cache.key(scripts: scripts, call: call, argument: argument, also: also, budget: budget)
                result = try cache.locked(key, label: "\(form.rawValue) \(GlyphFile.word(wanted))") {
                    switch cache.fetch(key) {
                    case .run(let output)?:
                        told(ticks: output.ticks, fetched: true)
                        return output
                    case .ask(let message)?:
                        // Thrown as the run threw it, so `asking` takes it as it takes a live one.
                        told(ticks: 0, fetched: true)
                        throw JSSandboxError.exception(message)
                    case nil:
                        unfetched()
                        return try live(keeping: key, in: cache)
                    }
                }
            } else {
                unfetched()
                result = try live(keeping: nil, in: nil)
            }
        } catch JSSandboxError.exception(let message) where message.contains(formMarker) {
            throw refusedForm(message)
        } catch let error as JSSandboxError {
            throw BakeError.script(error)
        }
        let rows = result.also ?? ""
        if let first = SourceMap.unread(rows: rows).sorted().first {
            let declared = (try? SourceMap.declaredNames(rows: rows)) ?? []
            throw BakeError.manifest(
                "no cozy.value call reads \(ThemeValue.printed(first)); the theme's values are "
                    + (declared.isEmpty ? "none" : declared.joined(separator: ", ")))
        }
        let (forms, form) = declared(head: result.json)
        return Run(
            head: result.json, cells: result.bytes, rows: rows, sources: read, ticks: result.ticks,
            heapPeak: result.heapPeak, forms: forms, built: form)
    }

    /// The form cozy.glyphs refused, from its message: `formMarker`, then `{asked, has}` as JSON to the end of the line.
    private static func refusedForm(_ message: String) -> NoForm {
        let at = message.range(of: formMarker)!
        let json = message[at.upperBound...].prefix { $0 != "\n" }
        let fields = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
        let has = (fields["has"] as? [String] ?? []).compactMap(GlyphForm.init(rawValue:))
        return NoForm(asked: (fields["asked"] as? String).flatMap(GlyphForm.init(rawValue:)), has: has)
    }

    /// The forms a run's head lists and the form its canvas is: the strip's, unless it says "screen".
    private static func declared(head: String) -> (forms: [GlyphForm], built: GlyphForm?) {
        guard let tree = try? JSONSerialization.jsonObject(with: Data(head.utf8)) as? [String: Any] else { return ([], nil) }
        let forms = (tree["forms"] as? [String] ?? []).compactMap(GlyphForm.init(rawValue:))
        let canvas = tree["canvas"] as? [String: Any]
        let built = canvas.map { ($0["form"] as? String).flatMap(GlyphForm.init(rawValue:)) ?? .strip }
        return (forms, built)
    }

    /// The theme the run's head and cells describe, with the characters' images it was given, judged as the reader
    /// judges a file; its characters must be those drawn.
    private static func judged(_ run: Run, given: Given?) throws -> GlyphTheme {
        let theme: GlyphTheme
        do {
            theme = try GlyphFile.theme(head: Data(run.head.utf8), cells: run.cells, chars: given?.chars.images)
        } catch let error as GlyphFileError {
            throw BakeError.glyphs(error.description)
        }
        if let given, theme.chars?.set != given.chars.set {
            throw BakeError.glyphs(
                "head: chars is \(Printable.quoted(theme.chars?.set ?? "")), and the characters drawn are "
                    + Printable.quoted(given.chars.set))
        }
        return theme
    }
}

/// One run of a glyph theme's source a bake or a picture asked for: its form, the density it was made for, the
/// ticks it spent (0 for a run that asked for characters) and its budget's, and whether the run cache gave it.
public struct RunUse: Sendable, Equatable {
    public var form: GlyphForm
    public var density: Double
    public var ticks: Int
    public var budgetTicks: Int
    public var fetched: Bool

    public init(form: GlyphForm, density: Double, ticks: Int, budgetTicks: Int, fetched: Bool) {
        self.form = form
        self.density = density
        self.ticks = ticks
        self.budgetTicks = budgetTicks
        self.fetched = fetched
    }
}

/// The runs told while it is bound as `GlyphBake.tally`, in order; safe to tell from several threads.
public final class RunTally: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [RunUse] = []

    public init() {}

    public var uses: [RunUse] {
        get { lock.withLock { kept } }
        set { lock.withLock { kept = newValue } }
    }

    func add(_ use: RunUse) { lock.withLock { kept.append(use) } }
    func add(_ uses: [RunUse]) { lock.withLock { kept += uses } }
}
