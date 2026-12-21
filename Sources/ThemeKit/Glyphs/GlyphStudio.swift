import CozyCore
import Foundation
import SceneEngine

/// The studio's commands for a glyph theme folder (a manifest whose kind is "glyphs"): `bake`, `shot`, `look`, `clip`,
/// `check`, `export`, `moments`, `stage`, `what` and `app start` have a way for one; every other command is refused here, in
/// one place, before it reads anything.
public enum GlyphStudio {
    /// The commands that take a glyph theme.
    public static let commands: Set<String> = ["bake", "shot", "look", "clip", "check", "export", "moments", "stage", "app", "jobs", "what", "events"]
    /// Of those, the ones that take a glyph theme only as its folder, which they bake whole themselves or whose
    /// moments they read.
    static let folderOnly: Set<String> = ["check", "export", "moments", "stage"]

    /// The refusal of a command that has no way for a glyph theme yet, when one of its arguments names a glyph theme
    /// folder or a glyph scene file (`<name>.scene.bin`), or of one that takes only the folder, when one names such a
    /// file; nil otherwise.
    public static func refusal(command: String, arguments: [String]) -> String? {
        guard !commands.contains(command) || folderOnly.contains(command) else { return nil }
        let manager = FileManager.default
        for argument in arguments where !argument.hasPrefix("--") {
            var isFolder: ObjCBool = false
            guard manager.fileExists(atPath: argument, isDirectory: &isFolder) else { continue }
            let url = URL(fileURLWithPath: argument)
            if isFolder.boolValue {
                if !commands.contains(command), GlyphBake.isGlyphs(folder: url) { return "\(command): not for a glyph theme yet" }
            } else if url.lastPathComponent.hasSuffix(".scene.bin") {
                return folderOnly.contains(command)
                    ? "\(command): give the glyph theme's folder, not its scene file"
                    : "\(command): not for a glyph theme yet"
            }
        }
        return nil
    }

    /// What a glyph `look` or `clip` writes into a folder of its own when no `--out` is given.
    public static func freshFolder(_ command: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-theme-\(command)-\(UUID().uuidString)")
    }

    /// `cozydev-theme look <glyph theme folder>`: the frame at the options' moment (`GlyphShot`) as whole.png, beside it
    /// whole-lowpass.png (the frame low-passed, to judge tone from), and a ruled zoom of `region` (by default the core, or the focus for a screen form drawn without text) at the largest
    /// whole scale that fits a picture. The rulers count the frame's pixels, two a point. A frame over
    /// `Pictures.longestSide` a side is written at one pixel a point. The window is drawn as the app draws it
    /// (`GlyphShot.window`) in the options' form, else the form it shows (`GlyphShot.baked`), and the text says its
    /// form, scale, density and text edge.
    public static func look(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, region given: String? = nil,
        values: [String: String] = [:], map: Bool = false, out: URL
    ) throws -> StudioOutput {
        let tick = GlyphShot.tick(of: options.seconds)
        let (theme, options, _) = try GlyphShot.baked(
            folder: folder, options: options, values: values, loopTicks: tick...tick)
        let region = GlyphShot.region(given, theme: theme, options: options)
        let rect = try GlyphShot.rect(region, theme: theme, options: options, tick: tick, scale: GlyphShot.scale)
        let image = try Shot.withRenderer { renderer in
            try GlyphShot.shot(theme: theme, options: options, signalsAt: signalsAt, renderer: renderer).image
        }
        let landed = "landed: tick \(tick) (\(Check.seconds(Double(tick) / 24)) s), the world at \(stamp(options)); "
            + GlyphShot.said(theme: theme, options: options)
        let boxes = map ? try GlyphShot.mapped(theme: theme, options: options, tick: tick) : nil
        return try looked(
            image, rect: rect, tick: tick, region: region, form: theme.canvas.form, moment: "", landed: landed,
            map: boxes, pixelsPerPoint: GlyphShot.pixels(options), out: out)
    }

    /// `cozydev-theme look <glyph theme folder> --moment <name>`: the moment run to `tick`, or to the tick `time` lands
    /// on (by default its watch's end, else what its expectations need), and drawn as `look` draws a shot's: in the
    /// window `size` and `textRight` give, else the moment's, and in the form `form` names, else the moment's, else the
    /// form the window shows. A `lapse` given stands over the moment's.
    public static func look(
        folder: URL, moment name: String, moments: URL? = nil, tick: Int? = nil, time: Double? = nil,
        size: String? = nil, textRight: Moment.TextRight? = nil, form: GlyphForm? = nil, zoom: String? = nil,
        region given: String? = nil, values: [String: String] = [:], map: Bool = false, lapse: Double? = nil, out: URL
    ) throws -> StudioOutput {
        let found = try GlyphMoments.find(name, folder: folder, moments: moments)
        if let time, !(time.isFinite && time >= 0) { throw StudioError("--time takes seconds from 0, not \(time)") }
        let tick = tick ?? GlyphShot.tick(of: time ?? found.watch?.to ?? Expectations.seconds(found))
        guard tick >= 0, Double(tick) / StudioRun.perSecond <= StudioRun.longest else {
            throw StudioError("--tick \(tick) is not from 0 to \(Int(StudioRun.longest * StudioRun.perSecond))")
        }
        let zoomed = try zoom.map { try zoomBox($0) }
        let baked = try GlyphMoments.baked(
            found, folder: folder, values: values, loopTicks: tick...tick, size: size, textRight: textRight, form: form)
        let theme = baked.theme
        let moment = try GlyphMoments.resolve(name, folder: folder, moments: moments, theme: theme)
        let run = try GlyphMomentRun(
            moment: moment, theme: theme, size: size, textRight: textRight, forms: baked.forms, form: form, lapse: lapse)
        let region = GlyphShot.region(given, theme: theme, options: run.options)
        let rect = try GlyphShot.rect(region, theme: theme, options: run.options, tick: tick, scale: GlyphShot.scale)
        let image = try Shot.withRenderer { renderer in try run.frames([tick], renderer: renderer)[0] }
        let boxes = map ? try GlyphShot.mapped(theme: theme, options: run.options, tick: tick) : nil
        return try looked(
            image, rect: rect, tick: tick, region: region, form: theme.canvas.form, moment: moment.name,
            landed: landed(run, tick: tick, moment: moment, theme: theme), zoom: zoomed, map: boxes,
            pixelsPerPoint: GlyphShot.pixels(run.options), out: out)
    }

    /// A moment's landed line on the tick its run was last stepped to: what the scene held, what the moment pinned,
    /// and how the window is drawn.
    static func landed(_ run: GlyphMomentRun, tick: Int, moment: Moment, theme: GlyphTheme) -> String {
        let state = run.samples.last?.state
            .filter { !$0.hasPrefix(GlyphScene.windPrefix) && !$0.hasPrefix(GlyphScene.numberPrefix) } ?? []
        return "landed: tick \(tick) (\(Check.seconds(Double(tick) / 24)) s) of \(Printable.name(moment.name)), "
            + "the scene holding " + (state.isEmpty ? "nothing" : state.map(Printable.atom).joined(separator: ", "))
            + "; " + pinnedText(run) + GlyphShot.said(theme: theme, options: run.options)
    }

    /// "lapse 4320; pinned number:worked=300, fired:visit@1; ": the run's lapse when it has one, then what the moment
    /// pinned; nothing when it has neither.
    static func pinnedText(_ run: GlyphMomentRun) -> String {
        let pinned = GlyphMoments.pinned(run)
        let lapse = run.lapse == 1 ? "" : "lapse \(Moments.plain(run.lapse)); "
        return lapse + (pinned.isEmpty ? "" : "pinned " + pinned.joined(separator: ", ") + "; ")
    }

    /// A `--zoom` as `<x>,<y>,<w>,<h>@<scale>` in the window's pixels (two a point), or the refusal that says so.
    static func zoomBox(_ text: String) throws -> (rect: PixelRect, scale: Int) {
        guard let zoom = Studio.zoom(text) else {
            throw StudioError("--zoom is <x>,<y>,<w>,<h>@<scale> in the window's pixels (two a point), not \(text)")
        }
        return zoom
    }

    /// The side in points of the box a look's low-passed frame is blurred over: the coarsest tone cell.
    static let lowpassPoints = GlyphCaps.tones.max() ?? 4

    /// A look's pictures written into `out`: the whole frame and the ruled zoom of `rect`, with `zoom` a second ruled
    /// zoom (zoom-2.png) of its box at its scale, and with `map` the map (map.png): the whole frame as whole.png has
    /// it, each layer's box outlined and named over it, halved with the frame when the frame is. With `pixelsPerPoint`,
    /// the image's, also whole-lowpass.png: the frame box-blurred over `lowpassPoints`, the size whole.png is, for a
    /// model to read tone from. Its state names the `form` drawn.
    static func looked(
        _ image: RGBAImage, rect: PixelRect, tick: Int, region: String, form: GlyphForm, moment: String, landed: String,
        zoom: (rect: PixelRect, scale: Int)? = nil, map: GlyphShot.Mapped? = nil, pixelsPerPoint: Int? = nil, out: URL
    ) throws -> StudioOutput {
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let frame = GlyphShot.raster(image)
        if let zoom {
            let r = zoom.rect
            // Compared without adding, so a box near Int's end is refused rather than overflowing.
            guard r.x >= 0, r.y >= 0, r.w > 0, r.h > 0, r.w <= frame.width, r.x <= frame.width - r.w,
                r.h <= frame.height, r.y <= frame.height - r.h
            else {
                throw StudioError("--zoom's box \(r) is not inside the frame, which is \(frame.width) × \(frame.height) pixels (two a point)")
            }
        }
        func picture(_ name: String, _ kind: String, _ rect: PixelRect?, _ scale: Int, _ line: String) -> Picture {
            Picture(
                path: out.appendingPathComponent(name).path, kind: kind, moment: moment, ticks: [tick], hiddenTicks: [],
                rect: rect, scale: scale, staged: false, line: line)
        }
        var pictures: [Picture] = []
        let whole = frame.width <= Pictures.longestSide && frame.height <= Pictures.longestSide ? frame : halved(frame)
        try whole.write(out.appendingPathComponent("whole.png"))
        pictures.append(picture(
            "whole.png", "whole", nil, 1,
            "the frame, \(whole.width == frame.width ? "two pixels" : "one pixel") a point"))
        if let pixelsPerPoint {
            // The frame low-passed for a model to judge tone from, as 1-pt dither reads to one as false blocks; it
            // is halved when the whole is, so the two are the same size.
            let blurred = GlyphShot.raster(image.boxBlurred(points: lowpassPoints, pixelsPerPoint: pixelsPerPoint))
            try (whole.width == frame.width ? blurred : halved(blurred)).write(out.appendingPathComponent("whole-lowpass.png"))
            pictures.append(picture(
                "whole-lowpass.png", "lowpass", nil, 1,
                "the frame low-passed over \(lowpassPoints) pt, as whole.png is drawn: judge tone from it, not dither"))
        }
        // A region over what fits at a pixel a pixel (a whole window at full screen) is drawn at half, as the whole is.
        if let scale = try? Pictures.scale(for: rect) {
            let ruled = Pictures.ruled(try Pictures.zoom(frame, rect: rect, scale: scale), rect: rect, scale: scale)
            try ruled.write(out.appendingPathComponent("zoom-1.png"))
            pictures.append(picture(
                "zoom-1.png", "zoom", rect, scale,
                "\(region) at \(rect) px of the frame (two a point), × \(scale); the rulers count the frame's pixels"))
        } else {
            let half = halved(frame.cropped(rect))
            guard max(half.width, half.height) + Pictures.rulerBand <= Pictures.longestSide else {
                throw PicturesError(
                    "\(region) at \(rect) px of the frame is over the \(Pictures.longestSide) px a picture has at most a side "
                        + "even at half: give a smaller region")
            }
            try Pictures.ruled(half, rect: rect, scale: 1, halved: true).write(out.appendingPathComponent("zoom-1.png"))
            pictures.append(picture(
                "zoom-1.png", "zoom", rect, 1,
                "\(region) at \(rect) px of the frame (two a point), at half: one pixel a point; the rulers count the frame's pixels"))
        }
        if let map {
            let drawn = Self.map(on: whole, boxes: map.boxes, halved: whole.width != frame.width)
            try drawn.write(out.appendingPathComponent("map.png"))
            let unboxed = map.unboxed.isEmpty ? "" : "; no box: " + map.unboxed.joined(separator: ", ")
            pictures.append(picture(
                "map.png", "map", nil, 1,
                "the map: each layer's box outlined and named over the frame, \(whole.width == frame.width ? "two pixels" : "one pixel") a point"
                    + unboxed))
        }
        if let zoom {
            let ruled = Pictures.ruled(try Pictures.zoom(frame, rect: zoom.rect, scale: zoom.scale), rect: zoom.rect, scale: zoom.scale)
            try ruled.write(out.appendingPathComponent("zoom-2.png"))
            pictures.append(picture(
                "zoom-2.png", "zoom", zoom.rect, zoom.scale,
                "the box \(zoom.rect) px of the frame (two a point), × \(zoom.scale); the rulers count the frame's pixels"))
        }
        struct Output: Encodable { var landed: String, tick: Int, form: GlyphForm, pictures: [Picture] }
        let lines = [landed] + pictures.map { "\($0.path)  \($0.line)" }
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Output(landed: landed, tick: tick, form: form, pictures: pictures)), pictures: pictures,
            origin: Origin(scenes: []))
    }

    /// `cozydev-theme clip <glyph theme folder> --from <s> --to <s>`: `region` (by default as `look` has it) on every
    /// `every`th tick from `from` to `to`, as numbered cells on contact sheets of at most `Pictures.longestSide` a
    /// side; `every` is by default the smallest that fits `sheets` sheets. The options' `--at` is the world's moment at
    /// `from`, and the form drawn is `look`'s.
    public static func clip(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, from: Double, to: Double, every: Int? = nil,
        region given: String? = nil, sheets: Int? = nil, values: [String: String] = [:], out: URL
    ) throws -> StudioOutput {
        try clipBounds(from: from, to: to, every: every, sheets: sheets)
        var options = options
        options.seconds = from
        let first = GlyphShot.tick(of: from), last = GlyphShot.tick(of: to)
        let (theme, windowed, _) = try GlyphShot.baked(
            folder: folder, options: options, values: values, loopTicks: first...last)
        options = windowed
        let region = GlyphShot.region(given, theme: theme, options: options)
        let rect = try GlyphShot.rect(region, theme: theme, options: options, tick: first, scale: GlyphShot.scale)
        return try contactSheets(
            region: region, rect: rect, first: first, last: last, every: every, sheets: sheets, form: theme.canvas.form,
            moment: "",
            head: "the world at \(stamp(options)) at \(Check.seconds(from)) s; "
                + GlyphShot.said(theme: theme, options: options),
            out: out
        ) { ticks, each in
            try Shot.withRenderer { renderer in
                let run = try GlyphShotRun(theme: theme, options: options, signalsAt: signalsAt)
                for tick in ticks { try each(tick, try run.draw(tick: tick, still: false, renderer: renderer)) }
            }
        }
    }

    /// `cozydev-theme clip <glyph theme folder> --moment <name>`: the moment's watch (or `from` to `to`, by default
    /// the watch's) drawn as `clip` draws a shot's, in the window and form `look` gives a moment, the moment's steps
    /// played on the way as `GlyphMoments.run` plays them. A `lapse` given stands over the moment's.
    public static func clip(
        folder: URL, moment name: String, moments: URL? = nil, from: Double? = nil, to: Double? = nil,
        every: Int? = nil, size: String? = nil, textRight: Moment.TextRight? = nil, form: GlyphForm? = nil,
        region given: String? = nil, sheets: Int? = nil, values: [String: String] = [:], lapse: Double? = nil, out: URL
    ) throws -> StudioOutput {
        let found = try GlyphMoments.find(name, folder: folder, moments: moments)
        let watch = found.watch
        guard let from = from ?? watch?.from, let to = to ?? watch?.to else {
            throw StudioError("the moment \(Printable.name(name)) has no watch: give --from and --to")
        }
        try clipBounds(from: from, to: to, every: every, sheets: sheets)
        let first = GlyphShot.tick(of: from), last = GlyphShot.tick(of: to)
        let baked = try GlyphMoments.baked(
            found, folder: folder, values: values, loopTicks: first...last, size: size, textRight: textRight, form: form)
        let theme = baked.theme
        let moment = try GlyphMoments.resolve(name, folder: folder, moments: moments, theme: theme)
        let run = try GlyphMomentRun(
            moment: moment, theme: theme, size: size, textRight: textRight, forms: baked.forms, form: form, lapse: lapse)
        let region = GlyphShot.region(given, theme: theme, options: run.options)
        let rect = try GlyphShot.rect(region, theme: theme, options: run.options, tick: first, scale: GlyphShot.scale)
        return try contactSheets(
            region: region, rect: rect, first: first, last: last, every: every, sheets: sheets, form: theme.canvas.form,
            moment: moment.name,
            head: "the moment \(Printable.name(moment.name)) from \(Check.seconds(from)) s; "
                + pinnedText(run) + GlyphShot.said(theme: theme, options: run.options),
            out: out
        ) { ticks, each in
            try Shot.withRenderer { renderer in
                for tick in ticks { try each(tick, try run.frame(tick, renderer: renderer)) }
            }
        }
    }

    /// Refuses a clip's seconds, its sheets and its every when they do not read.
    static func clipBounds(from: Double, to: Double, every: Int?, sheets: Int?) throws {
        guard from.isFinite, to.isFinite, from >= 0, from < to, to <= ShotOptions.longest else {
            throw StudioError(
                "--from and --to are seconds with 0 ≤ from < to ≤ \(Int(ShotOptions.longest)), not \(from) and \(to)")
        }
        let sheetCount = sheets ?? Pictures.mostSheets
        guard (1...Pictures.largestSheets).contains(sheetCount) else {
            throw StudioError("--sheets is 1 to \(Pictures.largestSheets), not \(sheetCount)")
        }
        if let every, every < 1 { throw StudioError("--every is a number of ticks from 1, not \(every)") }
    }

    /// The moment `stage` plays, refused with the lint's lines as `moments --lint` refuses it, against the one form it
    /// is drawn in: the form it names, else the form the judged window shows when `window` names its kind (a terminal
    /// and the panel the strip, any other surface the screen, as the app routes them), else the form `moments --lint`
    /// picks by its window.
    static func stagedMoment(
        _ name: String, folder: URL, window: ViewPick? = nil, themes baked: [GlyphForm: GlyphTheme]? = nil
    ) throws -> Moment {
        let themes = try baked ?? GlyphBake.eachForm(folder: folder, loopTicks: 0...0)
        let moment = try GlyphMoments.find(name, folder: folder, agents: true)
        let has = GlyphForm.allCases.filter { themes[$0] != nil }
        func refused(_ lines: [String]) -> StudioError {
            StudioError(
                "the moment \(Printable.name(name)) is not run, as moments --lint refuses it: " + lines.joined(separator: "; "))
        }
        var form: GlyphForm
        switch GlyphMoments.form(moment, among: has) {
        case .success(let picked): form = picked
        case .failure(let no): throw refused([no.line])
        }
        if moment.form == nil, case .kind(let kind)? = window {
            let fits: GlyphForm = kind == .terminal || kind == .panel ? .strip : .screen
            if has.contains(fits) { form = fits }
        }
        guard let theme = themes[form] else { throw refused(["the theme has no \(form.rawValue) form"]) }
        let problems = GlyphMoments.problems(moment, theme: theme)
        guard problems.isEmpty else { throw refused(problems) }
        return moment
    }

    /// The region `rect` of the frames `draw` gives, on every `every`th tick from `first` to `last`, as numbered cells
    /// on contact sheets written into `out`. `draw` is given the ticks in rising order and hands each frame to `each` as
    /// it is drawn, which keeps only its cell. The head is read after the frames are drawn, as a moment's run says what
    /// it pinned only then. Its state names the `form` drawn.
    static func contactSheets(
        region: String, rect: PixelRect, first: Int, last: Int, every: Int?, sheets: Int?, form: GlyphForm, moment: String,
        head: @autoclosure () -> String, out: URL,
        draw: ([Int], _ each: (Int, RGBAImage) throws -> Void) throws -> Void
    ) throws -> StudioOutput {
        let sheetCount = sheets ?? Pictures.mostSheets
        // A cell is the region at two pixels a point, or at one when two would not fit a sheet.
        let fits = { (w: Int, h: Int) in w <= Pictures.longestSide && h + Pictures.labelBand <= Pictures.longestSide }
        let halve = !fits(rect.w, rect.h)
        let (cellW, cellH) = halve ? ((rect.w + 1) / 2, (rect.h + 1) / 2) : (rect.w, rect.h)
        guard fits(cellW, cellH) else {
            throw StudioError("\(region) is \(rect.w) × \(rect.h) px, too large for a sheet even at one pixel a point")
        }
        let across = max(1, Pictures.longestSide / cellW)
        let down = max(1, Pictures.longestSide / (cellH + Pictures.labelBand))
        let perSheet = min(Pictures.mostCells, across * down)
        let span = last - first + 1
        let step = every ?? max(1, (span + perSheet * sheetCount - 1) / (perSheet * sheetCount))
        let ticks = Array(stride(from: first, through: last, by: step))
        guard ticks.count <= perSheet * sheetCount else {
            throw StudioError(
                "\(ticks.count) cells would take more than \(sheetCount) sheets of \(perSheet); give a larger --every "
                    + "or more --sheets")
        }
        var cells: [(tick: Int, picture: Raster)] = []
        try draw(ticks) { tick, image in
            let cut = GlyphShot.raster(image).cropped(rect)
            cells.append((tick, halve ? halved(cut) : cut))
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var pictures: [Picture] = []
        for (n, start) in stride(from: 0, to: cells.count, by: perSheet).enumerated() {
            let on = Array(cells[start..<min(start + perSheet, cells.count)])
            guard let sheet = try Pictures.sheets(on, columns: min(across, on.count)).first else { continue }
            let name = "sheet-\(n + 1).png"
            try sheet.write(out.appendingPathComponent(name))
            pictures.append(Picture(
                path: out.appendingPathComponent(name).path, kind: "sheet", moment: moment, ticks: on.map(\.tick),
                hiddenTicks: [], rect: rect, scale: 1, staged: false,
                line: "\(region), ticks \(on.first!.tick)–\(on.last!.tick) every \(step), "
                    + "\(halve ? "one pixel" : "two pixels") a point"))
        }
        // The head goes into the JSON too: the MCP asks for JSON alone, and the head is where a lapse is said.
        struct Output: Encodable { var head: String, ticks: [Int], every: Int, form: GlyphForm, pictures: [Picture] }
        let said = head()
        let lines = [said] + pictures.map { "\($0.path)  \($0.line)" }
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Output(head: said, ticks: ticks, every: step, form: form, pictures: pictures)),
            pictures: pictures, origin: Origin(scenes: []))
    }

    /// `cozydev-theme moments <glyph theme folder> [--lint] [--value <name>=<value>]…`: the theme's own moments, a line
    /// each with its `about`; with `--lint`, what is wrong with each for the theme (`GlyphMoments.lint`), which bakes
    /// each form of the theme with its `values` to know its layers, fields and clips, and lints a moment against the
    /// form it is drawn in (`GlyphMoments.form`); a moment naming a form the theme lacks is a line naming the forms it has.
    public static func moments(folder: URL, lint: Bool, values: [String: String] = [:]) throws -> StudioOutput {
        let own = try GlyphMoments.load(folder: folder)
        if lint {
            // Each moment is linted against the form it is drawn in.
            let themes = try GlyphBake.eachForm(folder: folder, values: values, loopTicks: 0...0)
            let has = GlyphForm.allCases.filter { themes[$0] != nil }
            struct Problem: Encodable { var moment: String, problem: String }
            let problems = own.flatMap { moment -> [Problem] in
                switch GlyphMoments.form(moment, among: has) {
                case .failure(let refusal): return [Problem(moment: moment.name, problem: refusal.line)]
                case .success(let form):
                    guard let theme = themes[form] else { return [] }
                    return GlyphMoments.problems(moment, theme: theme).map { Problem(moment: moment.name, problem: $0) }
                }
            }
            let lines = problems.isEmpty
                ? ["moments: \(own.count) hold their form"]
                : problems.map { "\(Printable.name($0.moment)): \($0.problem)" }
            struct Lint: Encodable { var moments: Int, problems: [Problem] }
            return StudioOutput(
                text: lines.joined(separator: "\n"), json: try Studio.json(Lint(moments: own.count, problems: problems)),
                exit: problems.isEmpty ? 0 : 1, origin: Origin(scenes: []))
        }
        // A list needs no bake; values given are still held to the names the theme's cozy.value calls read.
        if !values.isEmpty { _ = try GlyphBake.theme(folder: folder, values: values, loopTicks: 0...0) }
        struct Line: Encodable { var name: String, origin: Moments.Origin, about: String? }
        let lines = own.map { moment -> String in
            "\(Printable.name(moment.name))  theme" + (moment.about.map { "  " + Printable.quoted($0) } ?? "")
        }
        return StudioOutput(
            text: lines.isEmpty ? "moments: the theme has none" : lines.joined(separator: "\n"),
            json: try Studio.json(own.map { Line(name: $0.name, origin: .theme, about: $0.about) }), origin: Origin(scenes: []))
    }

    /// The most hours `events` looks ahead for a glyph theme: two weeks, as a scene's `--days` does.
    public static let mostEventHours = Events.mostDays * 24
    /// How many whole seconds before an event the `--at` that `events` suggests lies.
    static let leadSeconds = 2.0

    /// `cozydev-theme events <glyph theme folder> [--at <time>] [--hours <n>] [--form strip|screen]
    /// [--value <name>=<value>]…`: each of the theme's own timed events (`g.event(name, {every})`) in `form` (nil for
    /// its first) from `at` for `hours` hours, a line each with its Stockholm clock time and the scene second at which
    /// it comes when second 0 is `at` (a film from 0 with `--at`): the first tick the scene's date reaches it. The
    /// times are `GlyphTimedEvent.comes`, the engine's own hash. A form the theme lacks is the bake's refusal.
    public static func events(
        folder: URL, at: String? = nil, hours: Double = 24, values: [String: String] = [:], form: GlyphForm? = nil
    ) throws -> StudioOutput {
        let start: Date
        if let at {
            guard let date = ShotOptions.date(at, in: ShotOptions.stockholmZone) else {
                throw StudioError("--at is a Stockholm time like 2026-10-26T13:00, not \(Printable.quoted(at))")
            }
            start = date
        } else {
            start = ShotOptions().at
        }
        guard hours.isFinite, hours > 0, hours <= Double(mostEventHours) else {
            throw StudioError("--hours is more than 0 and at most \(mostEventHours), not \(Moments.plain(hours))")
        }
        let theme = try GlyphBake.theme(folder: folder, values: values, loopTicks: 0...0, form: form)
        let end = start.addingTimeInterval(hours * 3600)
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = ShotOptions.stockholmZone
        clock.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        struct Line: Encodable { var world: String, second: Double, tick: Int, pin: String, pinSecond: Double }
        struct Event: Encodable { var name: String, every: Double, comes: [Line] }
        var found: [Event] = []
        var text: [String] = []
        for event in theme.events {
            let lines = event.comes(from: start, through: end).map { date -> Line in
                let tick = Int((date.timeIntervalSince(start) * Double(FrameSchedule.ticksPerSecond) - 1e-6).rounded(.up))
                // A shot far from `at` would run a very long film from 0: `pin` is a whole second two before the event,
                // at which a film from 0 reaches it in a few seconds.
                let pin = Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down) - leadSeconds)
                let pinTick = Int((date.timeIntervalSince(pin) * Double(FrameSchedule.ticksPerSecond) - 1e-6).rounded(.up))
                return Line(
                    world: clock.string(from: date), second: Double(tick) / Double(FrameSchedule.ticksPerSecond), tick: tick,
                    pin: clock.string(from: pin), pinSecond: Double(pinTick) / Double(FrameSchedule.ticksPerSecond))
            }
            found.append(Event(name: event.name, every: event.every, comes: lines))
            let name = Printable.name(event.name)
            if lines.isEmpty { text.append("\(name): none in \(Moments.plain(hours)) h from \(clock.string(from: start))") }
            for line in lines {
                text.append("\(name)  \(line.world)  scene second \(Moments.plain((line.second * 1000).rounded() / 1000)) (tick \(line.tick)); --at \(line.pin) has it at second \(Moments.plain((line.pinSecond * 1000).rounded() / 1000))")
            }
        }
        if theme.events.isEmpty { text.append("the theme has no timed events") }
        else {
            text.append("(scene seconds count from \(clock.string(from: start)), as a film from 0 with --at that time counts them)")
        }
        struct Report: Encodable { var from: String, hours: Double, events: [Event] }
        return StudioOutput(
            text: text.joined(separator: "\n"),
            json: try Studio.json(Report(from: clock.string(from: start), hours: hours, events: found)), origin: Origin(scenes: []))
    }

    /// `cozydev-theme stage <glyph theme folder> <moment> [--app <name>]`: the moment played in the app through its
    /// remote and judged on the glyph state the app's `state` gives (`GlyphMoments.play`). Nothing is baked: a glyph
    /// theme is read once, when the app starts, so with `--app` the app is held to the scene its last start baked from
    /// this folder, and the moment is linted against that bake's theme as the folder bakes it now.
    ///
    /// With `shots` (needs `app`), the app keeps three frames at each of those seconds of the play, and after it the
    /// tool draws the moment as the app was given it (`Stage.aligned`) at the window's size to each frame's tick with
    /// `GlyphMomentRun`, and sets the two side by side as a scene's shot is (`Studio.compared`): `app-<s>.png`,
    /// `tool-<s>.png`, `outline-<s>.png` and the largest regions' `pair-<s>-<n>.png` go into `out`, or a fresh folder.
    public static func stage(
        folder: URL, moment name: String, socket: String, app: String?, window: ViewPick?, end: Bool, anyway: Bool,
        shots: [Double] = [], out: URL? = nil, idle: @escaping () -> Double = { Quiet.idleSeconds() }
    ) throws -> StudioOutput {
        if !shots.isEmpty, app == nil {
            throw StudioError("--shots needs an app started with app start: its frames are kept by the app's own state folder")
        }
        var digest: String?
        var notes: [String] = []
        if let app {
            if let refusal = try stageRefusal(folder: folder, app: app) { throw StudioError(refusal) }
            digest = AppCommands.read(try AppFolder(name: app))?.digest
        } else {
            notes.append("no --app: the scene the app shows is not checked against the theme's bake")
        }
        let themes = try GlyphBake.eachForm(folder: folder, loopTicks: 0...0)
        let moment = try stagedMoment(name, folder: folder, window: window, themes: themes)
        // Before the app is waited for: a lapse is never played there, and a moment with the station needs an app
        // that has the satellites.
        if let refusal = Stage.lapseRefusal(moment) { throw StudioError(refusal) }
        if let app, let refusal = satelliteRefusal(moment, app: app, record: AppCommands.read(try AppFolder(name: app))) {
            throw StudioError(refusal)
        }
        let played = Expectations.seconds(moment)
        if let shot = shots.first(where: { !$0.isFinite || $0 < 0 || $0 > played }) {
            throw StudioError(
                "a shot at \(Moments.plain(shot)) s lies outside the play, which runs 0 to \(Expectations.plain(played)) s")
        }
        try Studio.waitForListener(socket)
        let record: StageRecord
        do {
            var options = StageOptions()
            options.shots = shots
            options.app = try app.map { try AppFolder(name: $0) }
            options.stateFolder = URL(fileURLWithPath: socket).deletingLastPathComponent()
            options.window = window
            options.digest = digest
            options.end = end
            options.anyway = anyway
            options.idle = idle
            options.judges = judging(name, folder: folder, window: window, themes: themes)
            // The player runs on the wall clock, so the window must stay on screen for the whole play.
            let awake = moment.isAgents ? DisplayAwake("cozydev-theme stage of an agent's moment") : nil
            defer { awake?.release() }
            record = try GlyphMoments.play(moment, transport: SocketTransport(socket: socket), options: options)
        } catch let error as StageError {
            throw StudioError(error.message)
        }
        let arranged = record.sent.prefix { $0 != "reset" }
        var lines = [
            "stage: \(Printable.name(moment.name)) in \(record.window)"
                + (arranged.isEmpty ? "" : " (sent first: \(arranged.joined(separator: ", ")))")
                + (record.guiding ? ", guiding only" : "") + ", the app showing \(Printable.quoted(record.doc))"
        ]
        lines += notes + record.notes
        lines += record.sent.map { "sent \(Printable.quoted($0))" }
        let steps = moment.steps ?? []
        for (i, at) in record.applied.enumerated() {
            guard let at else { continue }
            lines.append("step \(i) sent at \(Expectations.plain(at)) s: \(Printable.quoted(steps[i].do))")
        }
        lines += Studio.gaveUpLines(record.gaveUp)
        lines += Studio.agentLines(record, moment: moment)
        lines += record.unsent.map { "step \($0) was not sent: the play ended first" }
        lines += record.expectations.map { "expect[\($0.index)] \($0.verdict): \($0.detail)" }
        var into: URL?
        if !shots.isEmpty {
            into = out ?? GlyphStudio.freshFolder("stage")
            try FileManager.default.createDirectory(at: into!, withIntermediateDirectories: true)
        }
        let state = URL(fileURLWithPath: socket).deletingLastPathComponent()
        let size = "\(record.size[0])x\(record.size[1])"
        return try staged(record: record, moment: moment, lines: lines, notes: notes, shots: shots, end: end) { shot in
            try Studio.shot(shot, moment: moment, record: record, stateFolder: state, out: into!) { aligned, tick in
                // The form follows the window's kind, as the app's does: the panel shows the strip at any height.
                let baked = try GlyphMoments.baked(
                    aligned, folder: folder, loopTicks: tick...tick, size: size, textRight: aligned.textRight,
                    inStrip: record.inStrip)
                let run = try GlyphMomentRun(
                    moment: aligned, theme: baked.theme, size: size, textRight: aligned.textRight, forms: baked.forms,
                    inStrip: record.inStrip)
                return GlyphShot.raster(try Shot.withRenderer { renderer in try run.frame(tick, renderer: renderer) })
            }
        }
    }

    /// A glyph staging's answer once the play is over: `lines` so far (the play and its expectations), then each shot
    /// the play kept, taken by `take`, the shots asked that the play ended before, and whether the remote was reset.
    /// The exit is 1 when an expectation failed, a step gave up or was not sent, an agent's step did not run, or a
    /// shot could not be taken.
    static func staged(
        record: StageRecord, moment: Moment, lines start: [String], notes: [String], shots: [Double], end: Bool,
        take: (StageShot) throws -> (Studio.ShotVerdict, [Picture])
    ) throws -> StudioOutput {
        var lines = start
        var verdicts: [Studio.ShotVerdict] = []
        var pictures: [Picture] = []
        var shotFailed = false
        if !shots.isEmpty {
            // An agent's moment is not run in the tool, so `Studio.shot` never asks the tool for its picture.
            if moment.isAgents { lines.append("shots: \(Studio.agentShots)") }
            for shot in record.shots {
                // A shot that cannot be taken or compared is its own line and fails the play; the expectations judged
                // above and the other shots stay.
                do {
                    let (verdict, made) = try take(shot)
                    // A shot asked for and never compared (the capture had not ended, no frame, pictures of two sizes)
                    // judged nothing: it fails the play as a thrown one does. An agent's moment has no tool picture.
                    if verdict.meanDeltaE == nil, !moment.isAgents { shotFailed = true }
                    verdicts.append(verdict)
                    pictures += made
                    lines.append(verdict.line)
                } catch let busy as GlyphRunCache.Busy {
                    // Another process bakes the theme: this shot fails and says who bakes, and the play, its
                    // expectations and the other shots are kept.
                    shotFailed = true
                    let line = "shot \(Moments.plain(shot.asked)) s: not compared: \(busy)"
                    verdicts.append(Studio.ShotVerdict(
                        asked: shot.asked, folder: shot.folder, index: nil, tick: nil, motion: nil, nothingNew: false,
                        within: nil, meanDeltaE: nil, worstTileDeltaE: nil, regions: nil, line: line))
                    lines.append(line)
                } catch {
                    shotFailed = true
                    let line = "shot \(Moments.plain(shot.asked)) s: could not be compared: \(error) (was the app started "
                        + "with app start --surface for the surface it shows? it holds only the densities that start baked)"
                    verdicts.append(Studio.ShotVerdict(
                        asked: shot.asked, folder: shot.folder, index: nil, tick: nil, motion: nil, nothingNew: false,
                        within: nil, meanDeltaE: nil, worstTileDeltaE: nil, regions: nil, line: line))
                    lines.append(line)
                }
            }
            for asked in shots.sorted() where !record.shots.contains(where: { $0.asked == asked }) {
                shotFailed = true
                lines.append("shot \(Moments.plain(asked)) s: not asked: the play ended first")
            }
            lines += pictures.map { "\($0.path)  \($0.line)" }
            lines.append(
                "shots: a shot's tick is the app's scene seconds × 24 rounded down, the tick its director stood at"
                    + (moment.isAgents ? "" : ", and the tool is run to it"))
            lines.append("shots: " + AppFrames.lacks)
        }
        lines.append(end ? "stage: the remote is reset" : "stage: the scene stays as staged (--end resets it)")
        struct Output: Encodable {
            var record: StageRecord, ended: Bool, notes: [String], shots: [Studio.ShotVerdict], pictures: [Picture]
        }
        let failed = record.expectations.contains { $0.judged && !$0.holds } || !record.gaveUp.isEmpty || !record.unsent.isEmpty
            || record.agentSent.contains { $0 == nil } || shotFailed
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Output(record: record, ended: end, notes: notes, shots: verdicts, pictures: pictures)),
            pictures: pictures, exit: failed ? 1 : 0, origin: Origin(scenes: []))
    }

    /// Why `stage` cannot play the folder's moments in the app `app` names, or nil when it can: no such app was
    /// started, it shows another theme, or the theme's manifest and sources differ from what it was started with
    /// (`AppRecord.sources`), so its scene is not the folder's. A glyph theme is read once, when the app starts, and the
    /// stage bakes nothing, so only app start again brings an edit in.
    public static func stageRefusal(folder: URL, app: String, root: URL = AppFolder.root) throws -> String? {
        guard let record = AppCommands.read(try AppFolder(name: app, root: root)) else {
            return "no app called \(Printable.name(app)) has been started: app start it first"
        }
        let theme = folder.standardizedFileURL.lastPathComponent
        guard record.theme == theme else {
            return "app \(Printable.name(app)) shows \(record.theme.isEmpty ? "the bundle's themes" : Printable.name(record.theme)), "
                + "not \(Printable.name(theme)): app start it with this folder"
        }
        guard record.values.isEmpty else {
            return "app \(Printable.name(app)) was started with --value, and a glyph stage plays the theme as it is: "
                + "app start it without --value"
        }
        guard let started = record.sources else {
            return "app \(Printable.name(app)) was started before app start kept a glyph theme's sources: run app start again"
        }
        guard try GlyphBake.sourcesDigest(folder: folder) == started else {
            return "the theme changed since app start: run app start again"
        }
        return nil
    }

    /// The lint `stage` runs once the judged view's kind is known: a moment that names no form, staged without
    /// `--window` naming a kind, is linted again against the form that view shows (a terminal and the panel the strip,
    /// any other the screen), so a moment the default window put on the screen is not played and judged in a strip
    /// (Codex, 2026-12-21).
    static func judging(
        _ name: String, folder: URL, window: ViewPick?, themes: [GlyphForm: GlyphTheme]
    ) -> (SurfaceKind?) throws -> Void {
        { kind in
            guard let kind else { return }
            if case .kind? = window { return }
            _ = try stagedMoment(name, folder: folder, window: .kind(kind), themes: themes)
        }
    }

    /// A moment with the station (`"iss": true`) staged in an app started without the studio's satellites: the app
    /// reads them only at launch, so the play would fail its expectations with nothing saying why.
    static func satelliteRefusal(_ moment: Moment, app: String, record: AppRecord?) -> String? {
        guard moment.iss == true, record?.satellites != true else { return nil }
        return "the moment \(Printable.name(moment.name)) has the station (\"iss\": true) and app \(Printable.name(app)) "
            + "was started without the satellites: app start it with --satellites"
    }

    /// The options' moment as `--at` takes it, in their zone.
    static func stamp(_ options: ShotOptions) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = options.timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let lapse = options.lapse == 1 ? "" : ", its clock \(Moments.plain(options.lapse)) times the scene's"
        return formatter.string(from: options.at) + lapse
    }

    /// The colours a map's boxes take in turn, front to back: bright beside one another, so neighbours read apart.
    static let mapColours: [SIMD3<Double>] = [
        SIMD3(90, 230, 120), SIMD3(255, 214, 64), SIMD3(90, 200, 255), SIMD3(230, 110, 230), SIMD3(255, 120, 80),
    ]

    /// The size of a map's labels: smaller on a frame halved to a pixel a point.
    static func mapLabelSize(halved: Bool) -> Double { halved ? 9 : 12 }

    /// `whole` with each box outlined in its colour and its layer's name, in the same colour, on a dark ground near
    /// it (`labelGrounds`); with `halved` the boxes, counted in the frame's pixels, are halved as the frame was.
    static func map(on whole: Raster, boxes: [(name: String, box: PixelRect)], halved: Bool) -> Raster {
        var out = whole
        var drawn: [(name: String, rect: PixelRect, colour: SIMD3<Double>)] = []
        for (i, (name, box)) in boxes.enumerated() {
            let half = halved
                ? PixelRect(x: box.x / 2, y: box.y / 2, w: (box.maxX + 1) / 2 - box.x / 2, h: (box.maxY + 1) / 2 - box.y / 2)
                : box
            let r = half.clipped(out.width, out.height)
            guard !r.isEmpty else { continue }
            drawn.append((Printable.name(name), r, mapColours[i % mapColours.count]))
            Pictures.outline(&out, r, mapColours[i % mapColours.count])
        }
        let size = mapLabelSize(halved: halved)
        let grounds = labelGrounds(
            drawn.map { ($0.name, $0.rect) }, width: out.width, height: out.height, size: size)
        for ground in grounds { Pictures.fill(&out, ground, Pictures.ground) }
        return CompareImages.drawLabels(
            out, zip(drawn, grounds).map { ($0.name, $1.x, $1.y) }, size: size, colours: drawn.map(\.colour))
    }

    /// Where each label's ground lies, in order: under its box (over it at the frame's foot), inside the frame, and
    /// moved on by a label's height while it would cover an earlier label's ground.
    static func labelGrounds(_ labels: [(name: String, box: PixelRect)], width: Int, height: Int, size: Double) -> [PixelRect] {
        let h = Int(size * 1.45)
        var placed: [PixelRect] = []
        for (name, r) in labels {
            let w = Int(Double(name.count) * size * 0.62) + 5
            let x = max(min(r.x, width - w), 0)
            func free(_ y: Int) -> Bool {
                let ground = PixelRect(x: x, y: y, w: w, h: h)
                return !placed.contains { $0.x < ground.maxX && ground.x < $0.maxX && $0.y < ground.maxY && ground.y < $0.maxY }
            }
            // Down from under the box while there is room; then up from over it; failing both, under it regardless.
            let under = r.maxY + 1
            var y = under
            while y + h <= height, !free(y) { y += h }
            if y + h > height {
                y = r.y - h - 1
                while y >= 0, !free(y) { y -= h }
                if y < 0 { y = max(min(under, height - h), 0) }
            }
            placed.append(PixelRect(x: x, y: y, w: w, h: h))
        }
        return placed
    }

    /// Every second pixel of every second row: a picture drawn at two pixels a point, at one.
    static func halved(_ picture: Raster) -> Raster {
        var out = Raster(width: (picture.width + 1) / 2, height: (picture.height + 1) / 2)
        for y in 0..<out.height {
            for x in 0..<out.width { out[x, y] = picture[2 * x, 2 * y] }
        }
        return out
    }
}

// MARK: what

extension GlyphStudio {
    /// `cozydev-theme what <glyph theme folder> --moment <name> (--at <x>,<y> | --pixels layer:<name>)`, the moment run
    /// to `tick` (or the tick `time` lands on, by default as `look` has it), in the window and form `look` gives a
    /// moment; the head says the form the point was drawn from.
    ///
    /// With `at`, a point of the frame in the window's pixels (two a point): the stack's layers and fields that draw
    /// something there, front to back (the stack's last entry is the front), each with its kind, the frame it shows,
    /// the colour it draws there and the source row that made it. A layer draws at the point when the frame with that
    /// entry alone differs there from the frame with none: the run is the same each time (a layer's frames, events and
    /// conditions are kept), and only the cells of the entries left out are emptied and its fields hidden. That is
    /// exact for every kind of layer, free marks, tone and clouds, and for a glow a layer's lights spread, which a read
    /// of the cells would miss; it costs a frame for each entry. A layer hidden under a nearer one is still
    /// named, as "buried"; one whose leaving out changes the frame's pixel (the ruling's test, drawn once more for each
    /// entry named) says "changes the frame here".
    ///
    /// With `pixels` (`layer:<name>`), that layer's own pixels in its box (`GlyphShot.rect`), as `PixelText` gives a
    /// scene's: the box, the colours and a grid of a sign a colour, where a pixel the frame holds alike with nothing
    /// drawing (the canvas's ground) is left blank. A layer too large for a grid (`PixelText.layer`) is drawn instead
    /// as `pixels.png` in `out`, or without one in a fresh folder. A glyph theme has no `man`, items or `carried`.
    public static func what(
        folder: URL, moment name: String, moments: URL? = nil, tick: Int? = nil, time: Double? = nil,
        size: String? = nil, textRight: Moment.TextRight? = nil, form: GlyphForm? = nil, at: (x: Int, y: Int)? = nil,
        pixels: String? = nil, values: [String: String] = [:], out: URL? = nil
    ) throws -> StudioOutput {
        guard (at != nil) != (pixels != nil) else {
            throw StudioError("what takes exactly one of --at and --pixels for a glyph theme")
        }
        let found = try GlyphMoments.find(name, folder: folder, moments: moments)
        if let time, !(time.isFinite && time >= 0) { throw StudioError("--time takes seconds from 0, not \(time)") }
        let tick = tick ?? GlyphShot.tick(of: time ?? found.watch?.to ?? Expectations.seconds(found))
        guard tick >= 0, Double(tick) / StudioRun.perSecond <= StudioRun.longest else {
            throw StudioError("--tick \(tick) is not from 0 to \(Int(StudioRun.longest * StudioRun.perSecond))")
        }
        let (theme, map, _, forms) = try GlyphMoments.baked(
            found, folder: folder, values: values, loopTicks: tick...tick, size: size, textRight: textRight, form: form)
        let moment = try GlyphMoments.resolve(name, folder: folder, moments: moments, theme: theme)
        let base = try GlyphMomentRun(
            moment: moment, theme: theme, size: size, textRight: textRight, forms: forms, form: form)
        let head = "tick \(tick) (\(Check.seconds(Double(tick) / 24)) s) of \(Printable.name(moment.name)), "
            + "drawn from the \(theme.canvas.form.rawValue) form"
        return try Shot.withRenderer { renderer in
            func frame(keeping kept: Set<Int>) throws -> (image: RGBAImage, state: [String]) {
                let run = try GlyphMomentRun(
                    moment: moment, theme: only(kept, of: theme), size: size, textRight: textRight, forms: forms, form: form)
                let image = try run.frame(tick, renderer: renderer)
                return (PixelText.straight(image), run.samples.last?.state ?? [])
            }
            if let pixels {
                guard pixels.hasPrefix("layer:") else {
                    _ = try GlyphShot.rect(pixels, theme: theme, options: base.options, tick: tick, scale: GlyphShot.scale)
                    throw StudioError("--pixels is layer:<name> for a glyph theme, not \(Printable.quoted(pixels))")
                }
                let layer = String(pixels.dropFirst("layer:".count))
                let box = try GlyphShot.rect(pixels, theme: theme, options: base.options, tick: tick, scale: GlyphShot.scale)
                let index = theme.stack.firstIndex { if case .layer(let l) = $0 { l.name == layer } else { false } }!
                // Only what the layer adds: a pixel the frame with nothing drawing holds alike is left blank.
                var alone = try frame(keeping: [index]).image
                let nothing = try frame(keeping: []).image
                for i in stride(from: 0, to: alone.pixels.count, by: 4)
                where alone.pixels[i..<i + 4].elementsEqual(nothing.pixels[i..<i + 4]) {
                    alone.pixels.replaceSubrange(i..<i + 4, with: [0, 0, 0, 0])
                }
                return try layerPixels(
                    alone, box: box, layer: layer, head: head,
                    source: map.shown(chain: map.chain(kind: "layer", name: layer)), moment: moment.name, tick: tick,
                    out: out ?? freshFolder("what"))
            }
            let (x, y) = (at!.x, at!.y)
            let whole = try frame(keeping: Set(theme.stack.indices))
            guard x >= 0, y >= 0, x < whole.image.width, y < whole.image.height else {
                throw StudioError(
                    "(\(x), \(y)) is outside the frame, which is \(whole.image.width) × \(whole.image.height) pixels (two a point)")
            }
            let empty = colour(try frame(keeping: []).image, x, y)
            var found: [Drawing] = []
            // Front to back: the stack's last entry is drawn last.
            for index in theme.stack.indices.reversed() {
                let alone = try frame(keeping: [index])
                let drawn = colour(alone.image, x, y)
                guard drawn != empty else { continue }
                found.append(drawing(theme.stack[index], tick: tick, state: whole.state, map: map, drawn: drawn))
            }
            // Of those, the ones whose leaving out changes the frame's pixel; the others lie under a nearer layer.
            let shown = colour(whole.image, x, y)
            for (n, drawing) in found.enumerated() {
                let index = theme.stack.firstIndex { $0.name == drawing.name }!
                found[n].changes = colour(try frame(keeping: Set(theme.stack.indices).subtracting([index])).image, x, y) != shown
            }
            return try atPoint(found, x: x, y: y, shown: shown, empty: empty, form: theme.canvas.form, head: head)
        }
    }

    /// The theme with only the stack entries `kept` drawing: another layer's cells are emptied, its frames and its
    /// conditions, events and follows left as they are so the run goes as it goes, and another field is hidden.
    static func only(_ kept: Set<Int>, of theme: GlyphTheme) -> GlyphTheme {
        var theme = theme
        for (i, entry) in theme.stack.enumerated() where !kept.contains(i) {
            switch entry {
            case .field(let name, let field, _, let follows):
                // Two conditions no world holds together.
                theme.stack[i] = .field(name: name, field, when: ["day", "!day"], follows: follows)
            case .layer(var layer):
                layer.frames = layer.frames.map {
                    GlyphFrame(first: 0, shades: 0, puts: 0, tiles: $0.tiles.map { _ in GlyphFrame.Tile(shades: 0, puts: 0) })
                }
                layer.cells = Data()
                layer.emit = nil
                theme.stack[i] = .layer(layer)
            }
        }
        return theme
    }

    /// One stack entry that draws at a point.
    struct Drawing: Encodable {
        var kind: String, name: String, frame: String?, colour: String, source: String?
        /// Whether the frame's pixel changes when the entry is left out; else a nearer entry hides it there.
        var changes = false
    }

    private static func drawing(
        _ entry: GlyphEntry, tick: Int, state: [String], map: SourceMap, drawn: String
    ) -> Drawing {
        switch entry {
        case .field(let name, _, _, _):
            let row = map.shown(chain: map.chain(kind: "field", name: name))
            return Drawing(kind: "field", name: name, frame: nil, colour: drawn, source: row.isEmpty ? nil : row)
        case .layer(let layer):
            let row = map.shown(chain: map.chain(kind: "layer", name: layer.name))
            var kind = layer.kind.rawValue
            if layer.cloud != nil { kind += " cloud" } else if layer.tone != nil { kind += " tone" } else if layer.free { kind += " free" }
            let frame: String?
            if layer.kind == .loop {
                frame = "frame \(GlyphPlayer.loopFrame(of: layer, tick: tick)) of \(layer.frames.count)"
            } else if state.contains("playing:" + layer.name) {
                frame = "playing"
            } else {
                frame = nil
            }
            return Drawing(kind: kind, name: layer.name, frame: frame, colour: drawn, source: row.isEmpty ? nil : row)
        }
    }

    private static func atPoint(
        _ found: [Drawing], x: Int, y: Int, shown: String, empty: String, form: GlyphForm, head: String
    ) throws -> StudioOutput {
        let lines = found.map { drawing -> String in
            var line = "\(drawing.kind == "field" ? "field" : "layer") \(Printable.name(drawing.name))  \(drawing.kind)"
            if let frame = drawing.frame { line += "  \(frame)" }
            line += "  draws \(drawing.colour)" + (drawing.changes ? "  changes the frame here" : "  buried here")
            if let source = drawing.source { line += "  \(source)" }
            return line
        }
        let text = ["(\(x), \(y)) at \(head): the frame shows \(shown), with no entry drawing \(empty)"]
            + (lines.isEmpty ? ["nothing drew a pixel there"] : lines + [
                "front to back; an entry is named when it alone draws there; \"changes the frame here\" when leaving it out changes the pixel, "
                    + "\"buried\" when a nearer entry hides it"
            ])
        struct Output: Encodable { var at: [Int], form: GlyphForm, shown: String, empty: String, layers: [Drawing] }
        return StudioOutput(
            text: text.joined(separator: "\n"),
            json: try Studio.json(Output(at: [x, y], form: form, shown: shown, empty: empty, layers: found)),
            origin: Origin(scenes: []))
    }

    /// A pixel as `#rrggbb`, with its alpha as `/aa` when it is not whole.
    private static func colour(_ image: RGBAImage, _ x: Int, _ y: Int) -> String {
        let i = 4 * (y * image.width + x), p = image.pixels
        let hex = String(format: "#%02x%02x%02x", p[i], p[i + 1], p[i + 2])
        return p[i + 3] == 255 ? hex : p[i + 3] == 0 ? "nothing" : hex + String(format: "/%02x", p[i + 3])
    }

    /// A layer's own pixels in `box`, as `PixelText` writes a scene's, or as a picture in `out` when they are too
    /// large for a grid.
    private static func layerPixels(
        _ frame: RGBAImage, box: PixelRect, layer: String, head: String, source: String, moment: String, tick: Int,
        out: URL
    ) throws -> StudioOutput {
        struct Legend: Encodable { var sign: String, colour: String, alpha: Int, count: Int }
        struct Output: Encodable {
            var layer: String, box: PixelRect, source: String?, stats: PixelText.Stats
            var rows: [String]? = nil, legend: [Legend]? = nil, noGrid: String? = nil, pictures: [Picture]? = nil
        }
        let image = GlyphShot.crop(frame, to: box)
        let whole = PixelRect(x: 0, y: 0, w: image.width, h: image.height)
        var stats = PixelText.stats(image, box: whole)
        func shifted(_ p: PixelText.Stats.Point?) -> PixelText.Stats.Point? {
            p.map { var q = $0; q.x += box.x; q.y += box.y; return q }
        }
        (stats.lightest, stats.darkest) = (shifted(stats.lightest), shifted(stats.darkest))
        var output = Output(layer: layer, box: box, source: source.isEmpty ? nil : source, stats: stats)
        var lines = [
            "layer \(Printable.name(layer)) on \(head)" + (source.isEmpty ? "" : "  \(source)"),
            "box x \(box.x) y \(box.y), \(box.w) × \(box.h) in the window's pixels",
        ] + PixelText.statsLines(stats)
        var pictures: [Picture] = []
        switch try PixelText.layer(image, out: out) {
        case .grid(let rows, let legend):
            output.rows = rows
            output.legend = legend.map { Legend(sign: String($0.sign), colour: $0.colour, alpha: $0.alpha, count: $0.count) }
            lines += PixelText.gridLines(rows: rows, legend: legend)
        case .picture(let path, let line, let scale):
            output.noGrid = line
            pictures = [Picture(
                path: path.path, kind: "whole", moment: moment, ticks: [tick], hiddenTicks: [], rect: box, scale: scale,
                staged: false, line: line)]
            output.pictures = pictures
            lines.append("\(path.path)  \(line)")
        }
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: try Studio.json(output), pictures: pictures, origin: Origin(scenes: []))
    }
}

extension RGBAImage {
    /// The image low-passed: each pixel, each of its four bytes, the mean of a box `points` × `points` around it at
    /// `pixelsPerPoint` (a box of an even side reaches one pixel further up and left than down and right), a pixel past
    /// the edge read as the edge's own. Run a row then a column, the row's sums kept whole, so only the last division
    /// rounds. A box over 257 pixels a side is held to 257, so a row's sum fits its 16 bits.
    public func boxBlurred(points: Int, pixelsPerPoint: Int) -> RGBAImage {
        let n = min(max(points, 1) * max(pixelsPerPoint, 1), 257)
        guard n > 1, width > 0, height > 0, pixels.count >= width * height * 4 else { return self }
        let before = n / 2, after = n - n / 2 - 1
        // A row: each pixel's sum over the box's columns, with the edge's pixel standing for what lies past it.
        var rows = [UInt16](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let row = y * width
            for c in 0..<4 {
                func at(_ x: Int) -> Int { Int(pixels[4 * (row + min(max(x, 0), width - 1)) + c]) }
                var sum = 0
                for x in -before...after { sum += at(x) }
                for x in 0..<width {
                    rows[4 * (row + x) + c] = UInt16(sum)
                    sum += at(x + after + 1) - at(x - before)
                }
            }
        }
        var out = [UInt8](repeating: 0, count: width * height * 4)
        let area = n * n
        for x in 0..<width {
            for c in 0..<4 {
                func at(_ y: Int) -> Int { Int(rows[4 * (min(max(y, 0), height - 1) * width + x) + c]) }
                var sum = 0
                for y in -before...after { sum += at(y) }
                for y in 0..<height {
                    out[4 * (y * width + x) + c] = UInt8((sum + area / 2) / area)
                    sum += at(y + after + 1) - at(y - before)
                }
            }
        }
        return RGBAImage(width: width, height: height, pixels: out)
    }
}
