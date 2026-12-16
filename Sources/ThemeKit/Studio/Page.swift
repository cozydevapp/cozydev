import CozyCore
import CryptoKit
import Foundation
import ImageIO

/// A page of variants by moments, as `cozydev-theme page` reads it from a JSON file: columns of scenes and rows of
/// moments, with the text around them.
public struct PageSpec: Codable, Equatable {
    public var title: String
    public var intro: [String]?
    /// 1 to 4.
    public var columns: [Column]
    /// 1 to 16.
    public var rows: [Row]
    /// What I saw and what I am unsure of.
    public var closing: [String]?
    /// The page's own moments, beside the theme's, without a copy of the theme; a name of the theme's is refused.
    public var moments: [Moment]?
    /// "960x600" or "full": the window every cell is run in; `--size` wins over it.
    public var size: String?
    /// `false`: no baseline column is put first when columns carry values, and the variants stand as equals.
    public var baseline: Bool?

    public init(
        title: String, intro: [String]?, columns: [Column], rows: [Row], closing: [String]?, moments: [Moment]? = nil,
        size: String? = nil, baseline: Bool? = nil
    ) {
        self.title = title
        self.intro = intro
        self.columns = columns
        self.rows = rows
        self.closing = closing
        self.moments = moments
        self.size = size
        self.baseline = baseline
    }

    public struct Column: Codable, Equatable {
        public var title: String
        /// A theme folder or a scene file, from the spec's own folder.
        public var scene: String
        public var tag: String?
        /// Pairs of a word and what it is.
        public var facts: [[String]]?
        public var text: String?
        /// The theme's values this column sets, {"tea.pot": 3, "door": "a13", "lit": true}: the column is the theme
        /// baked with them, shown beside its baseline.
        public var values: [String: ThemeValue]?

        public init(
            title: String, scene: String, tag: String?, facts: [[String]]?, text: String?,
            values: [String: ThemeValue]? = nil
        ) {
            self.title = title
            self.scene = scene
            self.tag = tag
            self.facts = facts
            self.text = text
            self.values = values
        }
    }

    public struct Row: Codable, Equatable {
        public var moment: String
        public var label: String?
        public var note: String?
        /// A second moment, shown by the page's Dag/Natt switch.
        public var night: String?
        /// A moving picture over the moment's watch.
        public var clip: Bool?
        /// One line the row asks.
        public var question: String?
        /// The row's own options, in place of the columns: text only.
        public var options: [Option]?
        /// An option's id, a column's letter, or `baseline` for the baseline put first.
        public var proposal: String?
        /// Close views beside the whole frame, at most `Page.mostViews`.
        public var views: [Moment.Region]?

        public struct Option: Codable, Equatable {
            public var id: String
            public var text: String

            public init(id: String, text: String) {
                self.id = id
                self.text = text
            }
        }

        /// Whether the row proposes the baseline put first, by its name and not by a letter.
        var proposesBaseline: Bool { options == nil && proposal == "baseline" }

        public init(
            moment: String, label: String?, note: String?, night: String?, clip: Bool?, question: String? = nil,
            options: [Option]? = nil, proposal: String? = nil, views: [Moment.Region]? = nil
        ) {
            self.moment = moment
            self.label = label
            self.note = note
            self.night = night
            self.clip = clip
            self.question = question
            self.options = options
            self.proposal = proposal
            self.views = views
        }
    }
}

/// What `Page.make` wrote: the page with its pictures beside it, the page with every picture inside it, the cells'
/// labels by column and then by row, and every picture it wrote.
public struct PageResult: Codable, Equatable {
    public var index: String, standalone: String
    /// "A1", "A2", … "B1", …
    public var labels: [String]
    public var pictures: [Picture]
    /// What the page's script needs to answer, as it is written into the page.
    public var key: PageAnswerKey
    /// Each clip the page could not make, `A2: <why>` (`A2 natt: …` for a night's), as its cell says it.
    public var notes: [String] = []
    /// What the bakes of the columns' scenes did, each scene once, for the command's origin.
    public var scenes: [Origin.Scene] = []
}

/// What the page's script needs, written into the page as JSON: the spec's checksum, and for each row its number
/// (from 1, as the cells' labels count), its moment, its question, its options and the proposal.
public struct PageAnswerKey: Codable, Equatable {
    /// The SHA-256 of the spec's bytes, in hex.
    public var page: String

    public struct Row: Codable, Equatable {
        public var row: Int
        public var moment: String
        public var question: String?
        public var options: [PageSpec.Row.Option]
        public var proposal: String?
    }

    public var rows: [Row]
}

/// The seconds each part of a page took.
struct PageTimings: Codable, Equatable {
    var runs = 0.0, checks = 0.0, costs = 0.0
}

/// A page of variants by moments, for the reviewer's eye: for each column the whole frame of the first row's moment, a
/// grid of each row's region in each column, each column's gates, and the spec's own text around them.
public enum Page {
    public static let mostColumns = 4, mostRows = 16, mostViews = 3
    /// A clip on a page is stored at a pixel a point: a moving PNG, an mp4 past the PNG's length, none past the
    /// longest.
    public static let clipLimits = Pictures.ClipLimits.standard
    /// The difference row compares every this many ticks of the watch, and the last.
    static let differenceStep = 6
    /// The seconds of a column's `Cost.measure`.
    static let costSeconds = 5.0
    /// The temperature a recipe's weather has in its cost's shot, as the remote's forced weather has it without a
    /// feed (`SceneOverrides.fallback`), and its wind and cloudiness when the recipe gives none.
    static let fallbackWeather = (temperature: 10.0, wind: 3.0, cloudiness: 30.0)

    /// "A1" for the first column's first row: the column a letter, the row a number from 1.
    public static func label(column: Int, row: Int) -> String {
        "\(letter(column: column))\(row + 1)"
    }

    /// "A" for the first column.
    static func letter(column: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return letters.indices.contains(column) ? String(letters[column]) : "C\(column + 1)-"
    }

    /// A column's whole frame against the reference column's, by `SceneDiff`'s regions: none when no pixel differs;
    /// otherwise the column's frame with the regions boxed and the largest region's pair, each with its line for the
    /// page. Only rasters are compared here, so no renderer is needed and no lock is taken.
    static func difference(
        reference: (frame: Raster, picture: Picture), whole: Picture, moment: Moment, letter: String, out: URL
    ) throws -> [(picture: Picture, text: String)] {
        let frame = try Raster.load(URL(fileURLWithPath: whole.path))
        guard (frame.width, frame.height) == (reference.frame.width, reference.frame.height) else {
            throw StudioError(
                "the whole frames are \(reference.frame.width) × \(reference.frame.height) and \(frame.width) × \(frame.height): "
                    + "a difference needs one size")
        }
        let regions = SceneDiff.regions(reference.frame, frame)
        guard let largest = regions.first else { return [] }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let ticks = whole.ticks
        let hiddenEither = (reference.picture.hiddenTicks + whole.hiddenTicks).isEmpty ? [] : ticks
        func picture(_ name: String, _ kind: String, _ rect: PixelRect, _ scale: Int, hidden: [Int], _ note: String) -> Picture {
            Picture(
                path: out.appendingPathComponent(name).path, kind: kind, moment: moment.name, ticks: ticks,
                hiddenTicks: hidden, rect: rect, scale: scale, staged: moment.start != nil,
                line: Pictures.line(moment, ticks: ticks, rect: rect, scale: scale) + " · " + note)
        }

        let all = PixelRect(x: 0, y: 0, w: frame.width, h: frame.height)
        try SceneDiff.outlined(frame, regions).write(out.appendingPathComponent("outline.png"))
        let boxes = "\(regions.count) region\(regions.count == 1 ? "" : "s") boxed"
        let outline = picture("outline.png", "outline", all, 1, hidden: whole.hiddenTicks, "\(letter) against A, \(boxes)")
        let pixels = regions.reduce(0) { $0 + $1.pixels }
        let r = largest.rect
        let outlineText = (regions.count == 1 ? "1 område skiljer" : "\(regions.count) områden skiljer")
            + ", \(pixels) px; störst vid x \(r.x)–\(r.maxX - 1), y \(r.y)–\(r.maxY - 1)"

        let rect = SceneDiff.pairRect(largest, width: frame.width, height: frame.height)
        let (pair, scale, across) = try SceneDiff.pair(reference.frame, frame, rect: rect)
        try pair.write(out.appendingPathComponent("pair-1.png"))
        let pairPicture = picture(
            "pair-1.png", "pair", rect, scale, hidden: hiddenEither,
            (across ? "A left, \(letter) right" : "A above, \(letter) below")
                + " · \(largest.pixels) px differ, mean ΔE " + String(format: "%.2f", largest.meanDeltaE))
        let pairText = "Största området, \(largest.pixels) px, förstorat \(scale)×: "
            + (across ? "A till vänster, \(letter) till höger" : "A överst, \(letter) under")
        return [(outline, outlineText), (pairPicture, pairText)]
    }

    /// Takes the renderer's hold itself, piece by piece: it also runs the check and, with `cost`, the cost.
    public static func make(
        _ spec: PageSpec, base: URL, out: URL, cost: Bool, open: Bool, size: (width: Int, height: Int)? = nil,
        specBytes: Data? = nil, clipLimits: Pictures.ClipLimits = Page.clipLimits
    ) throws -> PageResult {
        var timings = PageTimings()
        return try make(
            spec, base: base, out: out, cost: cost, open: open, size: size, specBytes: specBytes,
            clipLimits: clipLimits, timings: &timings)
    }

    static func make(
        _ spec: PageSpec, base: URL, out: URL, cost: Bool, open: Bool, size given: (width: Int, height: Int)? = nil,
        specBytes: Data? = nil, clipLimits: Pictures.ClipLimits = Page.clipLimits, timings: inout PageTimings
    ) throws -> PageResult {
        // A page takes scenes: a column that is a glyph theme is refused first, before anything is read or baked.
        for column in spec.columns {
            let url = sceneURL(column.scene, base: base)
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue,
                GlyphBake.isGlyphs(folder: url)
            {
                throw StudioError(
                    "the column \(Printable.quoted(column.title)) is a glyph theme; a page takes scenes, "
                        + "and jobs takes a glyph theme's pictures")
            }
        }
        // A page that cannot be made is refused before anything runs, a baseline column counted.
        var page = spec
        page.columns = try columns(of: spec, base: base)
        guard (1...mostRows).contains(spec.rows.count) else {
            throw StudioError("a page has 1 to \(mostRows) rows, not \(spec.rows.count)")
        }
        let size = try given ?? Studio.window(spec.size)
        // The spec's author wrote a proposal by the letters of the columns they wrote; a baseline put first moves
        // each of them one on, so a letter is checked against the author's columns and then moved with them. The
        // baseline itself is proposed by its name, and only on a page that puts one first.
        let proposesBaseline = spec.rows.indices.filter { spec.rows[$0].proposesBaseline }
        if let r = proposesBaseline.first, page.columns.count == spec.columns.count {
            throw StudioError(
                "row \(r + 1) proposes the baseline, and this page puts none first: "
                    + (spec.baseline == false ? "its spec says \"baseline\": false" : "none of its columns has values"))
        }
        var asWritten = spec
        for r in proposesBaseline { asWritten.rows[r].proposal = nil }
        try validate(asWritten, base: base)
        page.rows = moved(spec.rows, written: spec.columns.count, shown: page.columns.count)
        // And again as shown, so the page's own moments are checked against the shown first column's theme too.
        try validate(page, base: base)
        let spec = page
        // A folder of anything but an earlier page is refused before anything runs; an earlier page's pictures go.
        try Studio.prepare(out: out, subfolders: ["pictures"], command: "page")

        // The columns' scenes, each baked once however many columns name it with the same values. A value the theme
        // does not declare stops at its column's bake.
        var scenes: [Origin.Scene] = []
        var themes: [String: (folder: URL, file: URL, scene: Origin.Scene)] = [:]
        var columns: [(url: URL, folder: URL, file: URL, valued: Bool)] = []
        for column in spec.columns {
            let url = sceneURL(column.scene, base: base)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw StudioError("the column \(Printable.quoted(column.title)) has no scene at \(url.path)")
            }
            let values = (column.values ?? [:]).mapValues(\.raw)
            let key = ([url.path] + values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }).joined(separator: "\n")
            let known = themes[key]
            let theme = try known ?? Studio.theme(url, values: values)
            themes[key] = theme
            if known == nil { scenes.append(theme.scene) }
            columns.append((url, theme.folder, theme.file, !values.isEmpty))
        }

        // The rows' moments, resolved against the first column's theme and the page's own; every column runs the same.
        let doc = try Shot.doc(columns[0].file)
        let own = Dictionary(uniqueKeysWithValues: (spec.moments ?? []).map { ($0.name, $0) })
        func resolve(_ name: String) throws -> ResolvedMoment {
            guard let moment = own[name] else {
                let found = try Moments.resolve([name], theme: columns[0].folder, doc: doc)[0]
                try Studio.refuseAgents(found)
                return found
            }
            let every = try Moments.all(theme: columns[0].folder, doc: doc)
            guard !every.contains(where: { $0.moment.name == name }) else {
                throw StudioError("the page's own moment \(Printable.name(name)) is also a name the theme's references or sheet use")
            }
            let problems = Moments.problems(
                moment, doc: doc, taken: Set(every.filter { $0.origin != .theme }.map(\.moment.name)),
                own: Set(every.filter { $0.origin == .theme }.map(\.moment.name)).union(own.keys))
            guard problems.isEmpty else {
                throw StudioError(
                    "the page's moment \(Printable.name(name)) is not run, as moments --lint would refuse it: "
                        + problems.joined(separator: "; "))
            }
            let resolved = ResolvedMoment(moment)
            try Studio.refuseAgents(resolved)
            return resolved
        }
        let rows = try spec.rows.map { row -> (day: ResolvedMoment, night: ResolvedMoment?, clip: Bool, views: [Moment.Region]) in
            let day = try resolve(row.moment)
            let night = try row.night.map(resolve)
            let clip = row.clip == true
            if clip {
                for moment in [day] + (night.map { [$0] } ?? []) where moment.moment.lastWatch == nil {
                    throw StudioError(
                        "the row's moment \(Printable.name(moment.moment.name)) has no watch, so it cannot be a clip")
                }
            }
            return (day, night, clip, row.views ?? [])
        }

        let pictures = out.appendingPathComponent("pictures")
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)

        // The runs and their pictures: a cell each, its night beside it, and what each column's moments hold.
        var written: [Picture] = []
        var labels: [String] = []
        var notes: [String] = []
        var movies: [String: PageHTML.Movie] = [:]
        // A clip row whose moving picture could not be made shows its first sheet, whose note says why; an mp4 is
        // kept with its first sheet, which the copy with every picture inside shows in its place.
        func clipped(_ shown: Picture, _ all: [Picture], _ label: String) {
            if shown.kind == "sheet", let note = shown.note { notes.append("\(label): \(note)") }
            if shown.path.hasSuffix(".mp4"), let sheet = all.first(where: { $0.kind == "sheet" }) {
                let name = String(shown.path.dropFirst(out.path.count + 1))
                movies[shown.path] = PageHTML.Movie(sheet: sheet, name: name)
            }
        }
        var wholes: [Picture] = []
        var stills: [String: StillThings] = [:]
        var cells: [[PageHTML.Cell]] = Array(repeating: [], count: rows.count)
        var expectations: [(held: Int, of: Int)] = []
        var findings: [(fails: Int, notes: Int)] = []
        let distinct: [ResolvedMoment] = {
            var seen = Set<String>()
            return rows.flatMap { [$0.day] + ($0.night.map { [$0] } ?? []) }.filter { seen.insert($0.moment.name).inserted }
        }()
        var started = Date()
        for (c, column) in columns.enumerated() {
            for (r, row) in rows.enumerated() {
                let label = Self.label(column: c, row: r)
                labels.append(label)
                let day = try cell(
                    row.day, clip: row.clip, views: row.views, file: column.file, size: size, clipLimits: clipLimits,
                    out: pictures.appendingPathComponent(label))
                written += day.all
                stills.merge(day.stills) { $1 }
                clipped(day.shown, day.all, label)
                if r == 0, let whole = day.all.first(where: { $0.kind == "whole" }) { wholes.append(whole) }
                var night: Picture?
                if let moment = row.night {
                    let made = try cell(
                        moment, clip: row.clip, views: [], file: column.file, size: size, clipLimits: clipLimits,
                        out: pictures.appendingPathComponent(label + "-natt"))
                    written += made.all
                    stills.merge(made.stills) { $1 }
                    clipped(made.shown, made.all, label + " natt")
                    night = made.shown
                }
                var cell = PageHTML.Cell(label: label, day: day.shown, night: night, views: day.views)
                if c > 0 {
                    cell.mask = try mask(of: day.shown, against: cells[r][0].day, out: pictures.appendingPathComponent(label))
                    if let mask = cell.mask { written.append(mask) }
                }
                cells[r].append(cell)
            }
            if wholes.count == c {
                // The first row is a clip, which writes no whole frame: a look of its moment gives it.
                let made = try cell(
                    rows[0].day, clip: false, views: [], file: column.file, size: size,
                    out: pictures.appendingPathComponent(Self.label(column: c, row: 0) + "-hel"))
                written += made.all
                stills.merge(made.stills) { $1 }
                guard let whole = made.all.first(where: { $0.kind == "whole" }) else {
                    throw StudioError("the look of the first row's moment wrote no whole frame")
                }
                wholes.append(whole)
            }
            let (held, of, fails, notes) = try Shot.withRenderer { renderer -> (Int, Int, Int, Int) in
                var held = 0, of = 0, fails = 0, notes = 0
                for moment in distinct {
                    if moment.origin == .theme, !(moment.moment.expect ?? []).isEmpty {
                        let results = try Expectations.check(
                            moment.moment, file: column.file, size: size, renderer: renderer
                        ).results
                        held += results.filter(\.holds).count
                        of += results.filter(\.judged).count
                    }
                    let report = try MotionMeasures.report(
                        moment: moment, file: column.file, size: size, options: MeasureOptions(), renderer: renderer)
                    fails += report.findings.filter { $0.severity == "fail" }.count
                    notes += report.findings.filter { $0.severity != "fail" }.count
                }
                return (held, of, fails, notes)
            }
            expectations.append((held, of))
            findings.append((fails, notes))
        }
        timings.runs = Date().timeIntervalSince(started)

        // The difference row: each later column held against the first over the first row's last watch, or at the
        // one tick of the whole frames when it has none.
        var differences: [PageHTML.Difference] = []
        if columns.count > 1 {
            let made = try differenceRow(
                moment: rows[0].day, files: columns.map(\.file), wholes: wholes, size: size, columns: spec.columns,
                out: pictures)
            written += made.pictures
            differences = made.cells
        }

        // The checks, each scene once.
        started = Date()
        var checked: [String: [Finding]] = [:]
        // A column of values is checked on its own scene file, which has no moments beside it; the baseline's column,
        // the theme's folder, holds the moments' checks.
        for column in columns where checked[checkKey(column)] == nil {
            checked[checkKey(column)] = try Check.run(scene: column.valued ? column.file : column.url)
        }
        timings.checks = Date().timeIntervalSince(started)

        // The costs: the first row's moment as a shot, for 5 seconds.
        started = Date()
        var costs: [Double] = []
        let costShot = cost ? try Moments.costOptions(rows[0].day) : nil
        if let costShot {
            for column in columns {
                costs.append(try Cost.measure(scene: column.file, options: costShot.options, seconds: costSeconds).run.live.msPerSecond)
            }
        }
        timings.costs = Date().timeIntervalSince(started)

        // The gates.
        var gates: [PageHTML.Gates] = []
        for (c, column) in columns.enumerated() {
            let found = checked[checkKey(column)] ?? []
            var lines: [(String, String)] = []
            let fails = found.filter { $0.severity == .fail }.count, warns = found.filter { $0.severity == .warn }.count
            // The theme's moments are checked with the first column when it is the theme without values.
            let momentsWith = columns[0].valued ? "" : ": de hör till \(spec.columns[0].title)"
            lines.append((
                "check",
                "\(fails) FAIL, \(warns) WARN"
                    + (column.valued ? ", på variantens scenfil, utan temats ögonblick" + momentsWith : "")))
            if let budget = found.first(where: { $0.rule == "budget" }) { lines.append(("budget", budget.detail)) }
            let (held, of) = expectations[c]
            lines.append(("förväntningar", of == 0 ? "inga i raderna" : "\(held) av \(of) håller"))
            lines.append(("mätningarna", "\(findings[c].fails) fail, \(findings[c].notes) note"))
            if let costShot {
                let posix = Locale(identifier: "en_US_POSIX")
                var text = String(format: "%.3f ms/s, ", locale: posix, costs[c])
                    + String(format: "%.2f × A", locale: posix, costs[c] / max(costs[0], 1e-9))
                if costShot.withoutSteps { text += ", kostnad utan förloppet" }
                lines.append(("kostnad", text))
            } else {
                lines.append(("kostnad", "inte mätt"))
            }
            gates.append(PageHTML.Gates(title: spec.columns[c].title, lines: lines))
        }

        // The rows' text.
        let htmlRows = zip(spec.rows, rows).enumerated().map { r, pair -> PageHTML.Row in
            let (row, moments) = pair
            return PageHTML.Row(
                heading: row.label ?? Printable.name(moments.day.moment.name), moment: Printable.name(moments.day.moment.name),
                night: moments.night.map { Printable.name($0.moment.name) }, note: row.note,
                waits: moments.day.origin == .theme ? Moments.waits(moments.day.moment) : nil,
                staged: moments.day.moment.start != nil,
                reads: moments.day.moment.reads ?? [], forced: forced(moments.day),
                nightForced: moments.night.map(forced), cells: cells[r], question: row.question,
                options: options(of: row, columns: spec.columns), proposal: row.proposal,
                showOptions: row.question != nil || row.options != nil || row.proposal != nil)
        }
        let key = PageAnswerKey(
            page: SHA256.hash(data: specBytes ?? ((try? Self.canonical(spec)) ?? Data())).map { String(format: "%02x", $0) }
                .joined(),
            rows: zip(spec.rows, rows).enumerated().map { r, pair in
                PageAnswerKey.Row(
                    row: r + 1, moment: Printable.name(pair.1.day.moment.name), question: pair.0.question,
                    options: options(of: pair.0, columns: spec.columns), proposal: pair.0.proposal)
            })
        let model = PageHTML.Model(
            spec: spec, wholes: wholes, firstMoment: Printable.name(rows[0].day.moment.name), rows: htmlRows, gates: gates,
            differences: differences, key: key, stills: stills, movies: movies)

        let index = out.appendingPathComponent("index.html")
        let standalone = out.appendingPathComponent("index-standalone.html")
        let beside = try PageHTML.page(model, movies: true) { picture in
            let path = picture.path
            guard path.hasPrefix(out.path + "/") else {
                throw StudioError("the picture \(path) lies outside the page's folder \(out.path)")
            }
            return PageHTML.escape(String(path.dropFirst(out.path.count + 1)).split(separator: "/").map {
                String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0)
            }.joined(separator: "/"))
        }
        try Data(beside.utf8).write(to: index, options: .atomic)
        let inside = try PageHTML.page(model, movies: false) { picture in
            guard !picture.path.hasSuffix(".mp4") else {
                throw StudioError("the movie \(picture.path) is not put inside the page")
            }
            let data = try Data(contentsOf: URL(fileURLWithPath: picture.path))
            return "data:image/png;base64," + data.base64EncodedString()
        }
        try Data(inside.utf8).write(to: standalone, options: .atomic)

        if open {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = [index.path]
            try process.run()
            process.waitUntilExit()
        }
        return PageResult(
            index: index.path, standalone: standalone.path, labels: labels, pictures: written, key: key, notes: notes,
            scenes: scenes)
    }

    /// The key a column's check is kept under: a value column's own scene file, else the scene the spec names.
    private static func checkKey(_ column: (url: URL, folder: URL, file: URL, valued: Bool)) -> String {
        column.valued ? column.file.path : column.url.path
    }

    /// The spec as bytes that are the same for the same spec, for a page made from a value and not from a file.
    private static func canonical(_ spec: PageSpec) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(spec)
    }

    /// A row's options: its own, or one a column, the column's letter its id and its title the text.
    static func options(of row: PageSpec.Row, columns: [PageSpec.Column]) -> [PageSpec.Row.Option] {
        row.options ?? columns.enumerated().map { PageSpec.Row.Option(id: letter(column: $0.offset), text: $0.element.title) }
    }

    /// The rows with each proposal that names a column by its letter moved along with the columns, when a baseline put
    /// first makes `shown` one more than the `written` columns the author lettered; a proposal of the baseline is then
    /// the first column's letter.
    static func moved(_ rows: [PageSpec.Row], written: Int, shown: Int) -> [PageSpec.Row] {
        let shift = shown - written
        guard shift > 0 else { return rows }
        return rows.map { row in
            var row = row
            if row.proposesBaseline {
                row.proposal = letter(column: 0)
            } else if row.options == nil, let proposal = row.proposal,
                let c = (0..<written).first(where: { letter(column: $0) == proposal })
            {
                row.proposal = letter(column: c + shift)
            }
            return row
        }
    }

    /// The page's columns as it shows them: the spec's 1 to `mostColumns`, with a baseline first when any has values,
    /// unless the spec says `"baseline": false`.
    static func columns(of spec: PageSpec, base: URL) throws -> [PageSpec.Column] {
        guard (1...mostColumns).contains(spec.columns.count) else {
            throw StudioError("a page has 1 to \(mostColumns) columns, not \(spec.columns.count)")
        }
        return spec.baseline == false ? spec.columns : withBaseline(spec.columns, base: base)
    }

    /// The columns with a baseline first when any has values: the same theme without values, unless the first column
    /// already is that. The baseline is not one of the spec's columns, so it does not count towards `mostColumns`.
    static func withBaseline(_ columns: [PageSpec.Column], base: URL) -> [PageSpec.Column] {
        guard let valued = columns.first(where: { $0.values?.isEmpty == false }) else { return columns }
        let first = columns[0]
        if first.values?.isEmpty != false, sceneURL(first.scene, base: base) == sceneURL(valued.scene, base: base) {
            return columns
        }
        return [PageSpec.Column(title: "Baseline", scene: valued.scene, tag: nil, facts: nil, text: nil)] + columns
    }

    /// What makes a page impossible, found before anything is baked or written: too many views, a row's options with
    /// an id twice, a proposal that is none of the row's options, a page's own moment that is not plainly its own.
    static func validate(_ spec: PageSpec, base: URL) throws {
        for (r, row) in spec.rows.enumerated() {
            let name = "row \(r + 1)"
            if let views = row.views {
                guard views.count <= mostViews else {
                    throw StudioError("\(name) has \(views.count) close views, at most \(mostViews)")
                }
                guard row.clip != true || views.isEmpty else {
                    throw StudioError("\(name) is a clip, which has no close views: its region is its picture")
                }
            }
            var seen = Set<String>()
            for option in row.options ?? [] {
                guard !option.id.isEmpty else { throw StudioError("an option of \(name) has no id") }
                guard seen.insert(option.id).inserted else {
                    throw StudioError("\(name) has the option id \(Printable.quoted(option.id)) twice")
                }
            }
            if let proposal = row.proposal {
                let ids = options(of: row, columns: spec.columns).map(\.id)
                guard ids.contains(proposal) else {
                    throw StudioError(
                        "the proposal \(Printable.quoted(proposal)) of \(name) names none of its options: \(ids.map(Printable.quoted).joined(separator: ", "))")
                }
            }
        }
        // The page's own moments: plain names, none twice, none the theme's.
        let url = sceneURL(spec.columns[0].scene, base: base)
        var isFolder: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        let theme = exists && !isFolder.boolValue ? url.deletingLastPathComponent() : url
        let theirs = Set(try Moments.load(theme: theme).map(\.name))
        var seen = Set<String>()
        for moment in spec.moments ?? [] {
            guard Moments.isName(moment.name) else {
                throw StudioError("the page's moment \(Printable.name(moment.name)) should be named by lower-case letters, digits, - and _, at most 64")
            }
            guard seen.insert(moment.name).inserted else {
                throw StudioError("two of the page's own moments are called \(moment.name)")
            }
            guard !theirs.contains(moment.name) else {
                throw StudioError("the page's own moment \(moment.name) is also one of the theme's own moments")
            }
        }
    }

    /// The difference row: the first column's frames of the moment held against each later column's, over the moment's
    /// last watch at every `differenceStep`th tick and the last, the tick that differs most shown. A moment without a
    /// watch is compared at the one tick of the whole frames, which are already written. The frames of the first column
    /// are kept in files while the others run, so that a long watch holds none in memory.
    static func differenceRow(
        moment: ResolvedMoment, files: [URL], wholes: [Picture], size: (width: Int, height: Int)?,
        columns: [PageSpec.Column], out: URL
    ) throws -> (cells: [PageHTML.Difference], pictures: [Picture]) {
        let first = PageHTML.Difference(letter: letter(column: 0), title: columns[0].title, reference: true, pictures: [])
        var cells = [first]
        var written: [Picture] = []
        guard let watch = moment.moment.lastWatch else {
            let reference = try Raster.load(URL(fileURLWithPath: wholes[0].path))
            for c in 1..<files.count {
                let made = try difference(
                    reference: (reference, wholes[0]), whole: wholes[c], moment: moment.moment, letter: letter(column: c),
                    out: out.appendingPathComponent(letter(column: c) + "-skillnad"))
                written += made.map(\.picture)
                cells.append(PageHTML.Difference(letter: letter(column: c), title: columns[c].title, reference: false, pictures: made))
            }
            return (cells, written)
        }
        let begin = Int((watch.from * StudioRun.perSecond).rounded()), end = Int((watch.to * StudioRun.perSecond).rounded())
        var ticks = Array(stride(from: begin, to: end, by: differenceStep))
        ticks.append(end)

        let manager = FileManager.default
        let kept = manager.temporaryDirectory.appendingPathComponent("page-reference-\(UUID().uuidString)")
        try manager.createDirectory(at: kept, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: kept) }
        var referenceHidden = Set<Int>()
        try sample(moment, file: files[0], size: size, ticks: ticks) { tick, frame, hidden in
            try frame.write(kept.appendingPathComponent("\(tick).png"))
            if hidden { referenceHidden.insert(tick) }
        }
        for c in 1..<files.count {
            var best: (pixels: Int, tick: Int, frame: Raster, hidden: Bool)?
            try sample(moment, file: files[c], size: size, ticks: ticks) { tick, frame, hidden in
                let reference = try Raster.load(kept.appendingPathComponent("\(tick).png"))
                guard (frame.width, frame.height) == (reference.width, reference.height) else {
                    throw StudioError(
                        "the frames are \(reference.width) × \(reference.height) and \(frame.width) × \(frame.height): a difference needs one size")
                }
                let pixels = differing(reference, frame)
                if pixels > (best?.pixels ?? 0) { best = (pixels, tick, frame, hidden) }
            }
            let title = columns[c].title
            guard let best else {
                cells.append(PageHTML.Difference(letter: letter(column: c), title: title, reference: false, pictures: [], compared: ticks.count))
                continue
            }
            // The two frames at the tick that differs most, written where the difference's own pictures go.
            let folder = out.appendingPathComponent(letter(column: c) + "-skillnad")
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            func still(_ name: String, _ frame: Raster, hidden: Bool) throws -> Picture {
                let url = folder.appendingPathComponent(name)
                try frame.write(url)
                return Picture(
                    path: url.path, kind: "whole", moment: moment.moment.name, ticks: [best.tick],
                    hiddenTicks: hidden ? [best.tick] : [], rect: nil, scale: 1, staged: moment.moment.start != nil,
                    line: Pictures.line(
                        moment.moment, ticks: [best.tick], rect: PixelRect(x: 0, y: 0, w: frame.width, h: frame.height), scale: 1))
            }
            let reference = try Raster.load(kept.appendingPathComponent("\(best.tick).png"))
            let made = try difference(
                reference: (reference, try still("first.png", reference, hidden: referenceHidden.contains(best.tick))),
                whole: try still("at.png", best.frame, hidden: best.hidden), moment: moment.moment,
                letter: letter(column: c), out: folder)
            written += made.map(\.picture)
            cells.append(PageHTML.Difference(
                letter: letter(column: c), title: title, reference: false, pictures: made, tick: best.tick,
                compared: ticks.count))
        }
        return (cells, written)
    }

    /// The moment's frames at the ticks, one at a time, under the renderer's hold for this one run; `hidden` says he is
    /// out of sight at the tick.
    private static func sample(
        _ moment: ResolvedMoment, file: URL, size: (width: Int, height: Int)?, ticks: [Int],
        visit: (Int, Raster, Bool) throws -> Void
    ) throws {
        guard let last = ticks.last else { return }
        let wanted = Set(ticks)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: moment.source, size: size, renderer: renderer)
            while run.ticks.count <= last {
                let tick = try run.advance().tick
                if wanted.contains(tick) { try visit(tick, try run.frame(), run.manBox() == nil) }
            }
        }
    }

    /// The pixels of a still that differ from the first column's still of the same row, white on transparent, written as
    /// `mask.png` in the still's own folder; nil for a picture that is not a still, or that is not the first's size.
    static func mask(of shown: Picture, against first: Picture, out: URL) throws -> Picture? {
        let stills = ["whole", "zoom"]
        guard stills.contains(shown.kind), stills.contains(first.kind) else { return nil }
        let a = try Raster.load(URL(fileURLWithPath: first.path)), b = try Raster.load(URL(fileURLWithPath: shown.path))
        guard (a.width, a.height) == (b.width, b.height) else { return nil }
        var rgba = [UInt8](repeating: 0, count: a.width * a.height * 4)
        for i in 0..<(a.width * a.height)
        where a.rgb[3 * i] != b.rgb[3 * i] || a.rgb[3 * i + 1] != b.rgb[3 * i + 1] || a.rgb[3 * i + 2] != b.rgb[3 * i + 2] {
            for k in 0..<4 { rgba[4 * i + k] = 255 }
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
            let image = CGImage(
                width: a.width, height: a.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: a.width * 4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw StudioError("no \(a.width) × \(a.height) mask") }
        let url = out.appendingPathComponent("mask.png")
        try Shot.encode(image).write(to: url, options: .atomic)
        var picture = shown
        picture.path = url.path
        picture.kind = "mask"
        picture.line = "the pixels that differ from the first column's, white on transparent"
        return picture
    }

    /// How many pixels of two frames of one size differ.
    static func differing(_ a: Raster, _ b: Raster) -> Int {
        var count = 0
        for i in 0..<(a.width * a.height) where a.rgb[3 * i] != b.rgb[3 * i] || a.rgb[3 * i + 1] != b.rgb[3 * i + 1] || a.rgb[3 * i + 2] != b.rgb[3 * i + 2] {
            count += 1
        }
        return count
    }

    /// A cell's pictures, under the renderer's hold for this one run: with `clip`, the moving picture over the watch,
    /// at a pixel a point and within `clipLimits` (its first sheet, which says why, when none could be made);
    /// otherwise `Pictures.look`: the whole frame with a close view each of `views` beside it, or the first region's
    /// zoom shown (the whole frame for a moment without regions). A whole frame records his box, so the page can ring him.
    static func cell(
        _ moment: ResolvedMoment, clip: Bool, views: [Moment.Region], file: URL, size: (width: Int, height: Int)? = nil,
        clipLimits: Pictures.ClipLimits = Page.clipLimits, out: URL
    ) throws -> (shown: Picture, views: [Picture], all: [Picture], stills: [String: StillThings]) {
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: moment.source, size: size, renderer: renderer)
            var pictures: [Picture]
            var shown: Picture?
            var close: [Picture] = []
            if clip, let watch = moment.moment.lastWatch {
                pictures = try Pictures.clip(
                    run: run, moment: moment.moment, from: watch.from, to: watch.to, every: nil,
                    region: watch.regions?.first ?? .man, around: nil, scale: 1, limits: clipLimits, out: out)
                shown = pictures.first { $0.kind == "clip" } ?? pictures.first { $0.kind == "sheet" }
            } else {
                try run.advance(to: Pictures.seconds(of: moment, time: nil))
                var looked = moment.moment
                if !views.isEmpty {
                    if var watch = looked.lastWatch {
                        watch.regions = views
                        if var all = looked.watches {
                            all[all.count - 1] = watch
                            looked.watches = all
                        } else {
                            looked.watch = watch
                        }
                    } else {
                        looked.watch = Moment.Watch(from: 0, to: 0, regions: views)
                    }
                }
                pictures = try Pictures.look(run: run, moment: looked, zoom: nil, map: false, out: out)
                let box = run.manBox()?.clipped(run.width, run.height)
                for k in pictures.indices where pictures[k].kind == "whole" {
                    pictures[k].rect = box.flatMap { $0.isEmpty ? nil : $0 }
                }
                let zooms = pictures.filter { $0.kind == "zoom" }
                if views.isEmpty {
                    shown = zooms.first ?? pictures.first { $0.kind == "whole" }
                } else if let whole = pictures.first(where: { $0.kind == "whole" }) {
                    shown = whole
                    close = zooms
                } else {
                    shown = zooms.first
                    close = Array(zooms.dropFirst())
                }
            }
            guard let shown else {
                throw StudioError("the moment \(Printable.name(moment.moment.name)) gave no picture to show")
            }
            // The things of each whole frame's tick, as the run drew them last, for the page's clicks.
            var stills: [String: StillThings] = [:]
            // A zoom of the same look is a part of that frame, so it takes the same things.
            let framed = pictures.filter { $0.kind == "whole" || $0.kind == "zoom" }
            if let first = framed.first {
                let map = try? SourceMap.read(forScene: file)
                let things = StillThings.read(run: run, tick: first.ticks.last ?? 0, map: map)
                for picture in framed { stills[picture.path] = things }
            }
            return (shown, close, pictures, stills)
        }
    }

    /// What a moment forces: a recipe's words, or a shot's flags.
    static func forced(_ moment: ResolvedMoment) -> [String] {
        moment.shot != nil ? [moment.moment.about ?? ""] : Moments.forced(moment.moment)
    }

    /// A column's scene from the spec's folder: a path from it, an absolute one, or one from the home folder.
    static func sceneURL(_ scene: String, base: URL) -> URL {
        let expanded = (scene as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") { return URL(fileURLWithPath: expanded).standardizedFileURL }
        return base.appendingPathComponent(scene).standardizedFileURL
    }
}
