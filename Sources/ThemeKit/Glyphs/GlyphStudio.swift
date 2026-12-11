import CozyCore
import Foundation
import SceneEngine

/// The studio's commands for a glyph theme folder (a manifest whose kind is "glyphs"): `bake`, `shot`, `look`, `clip`,
/// `check`, `export` and `app start` have a way for one; every other command is refused here, in one place, before it
/// reads anything.
public enum GlyphStudio {
    /// The commands that take a glyph theme. `moments` and `stage` join when they have a way for one.
    public static let commands: Set<String> = ["bake", "shot", "look", "clip", "check", "export", "app"]
    /// Of those, the ones that take a glyph theme only as its folder, which they bake whole themselves.
    static let folderOnly: Set<String> = ["check", "export"]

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

    /// `cozydev-theme look <glyph theme folder>`: the frame at the options' moment (`GlyphShot`) as whole.png, and a
    /// ruled zoom of `region` (by default the core) at the largest whole scale that fits a picture. The rulers count the
    /// frame's pixels, two a point. A frame over `Pictures.longestSide` a side is written at one pixel a point.
    public static func look(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, region: String = "core", out: URL
    ) throws -> StudioOutput {
        let tick = GlyphShot.tick(of: options.seconds)
        let theme = try GlyphBake.theme(folder: folder, loopTicks: tick...tick)
        let rect = try GlyphShot.rect(region, theme: theme, options: options, tick: tick, scale: GlyphShot.scale)
        let image = try Shot.withRenderer { renderer in
            try GlyphShot.shot(theme: theme, options: options, signalsAt: signalsAt, renderer: renderer).image
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let frame = GlyphShot.raster(image)
        let landed = "landed: tick \(tick) (\(Check.seconds(Double(tick) / 24)) s), the world at \(stamp(options))"
        func picture(_ name: String, _ kind: String, _ rect: PixelRect?, _ scale: Int, _ line: String) -> Picture {
            Picture(
                path: out.appendingPathComponent(name).path, kind: kind, moment: "", ticks: [tick], hiddenTicks: [],
                rect: rect, scale: scale, staged: false, line: line)
        }
        var pictures: [Picture] = []
        let whole = frame.width <= Pictures.longestSide && frame.height <= Pictures.longestSide ? frame : halved(frame)
        try whole.write(out.appendingPathComponent("whole.png"))
        pictures.append(picture(
            "whole.png", "whole", nil, 1,
            "the frame, \(whole.width == frame.width ? "two pixels" : "one pixel") a point"))
        let scale = try Pictures.scale(for: rect)
        let ruled = Pictures.ruled(try Pictures.zoom(frame, rect: rect, scale: scale), rect: rect, scale: scale)
        try ruled.write(out.appendingPathComponent("zoom-1.png"))
        pictures.append(picture(
            "zoom-1.png", "zoom", rect, scale,
            "\(region) at \(rect) px of the frame (two a point), × \(scale); the rulers count the frame's pixels"))
        struct Output: Encodable { var landed: String, tick: Int, pictures: [Picture] }
        let lines = [landed] + pictures.map { "\($0.path)  \($0.line)" }
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try Studio.json(Output(landed: landed, tick: tick, pictures: pictures)), pictures: pictures,
            origin: Origin(scenes: []))
    }

    /// `cozydev-theme clip <glyph theme folder> --from <s> --to <s>`: `region` (by default the core) on every `every`th
    /// tick from `from` to `to`, as numbered cells on contact sheets of at most `Pictures.longestSide` a side; `every`
    /// is by default the smallest that fits `sheets` sheets. The options' `--at` is the world's moment at `from`.
    public static func clip(
        folder: URL, options: ShotOptions, signalsAt: Double = 0, from: Double, to: Double, every: Int? = nil,
        region: String = "core", sheets: Int? = nil, out: URL
    ) throws -> StudioOutput {
        guard from.isFinite, to.isFinite, from >= 0, from < to, to <= ShotOptions.longest else {
            throw StudioError(
                "--from and --to are seconds with 0 ≤ from < to ≤ \(Int(ShotOptions.longest)), not \(from) and \(to)")
        }
        let sheetCount = sheets ?? Pictures.mostSheets
        guard (1...Pictures.largestSheets).contains(sheetCount) else {
            throw StudioError("--sheets is 1 to \(Pictures.largestSheets), not \(sheetCount)")
        }
        if let every, every < 1 { throw StudioError("--every is a number of ticks from 1, not \(every)") }
        var options = options
        options.seconds = from
        let first = GlyphShot.tick(of: from), last = GlyphShot.tick(of: to)
        let theme = try GlyphBake.theme(folder: folder, loopTicks: first...last)
        let rect = try GlyphShot.rect(region, theme: theme, options: options, tick: first, scale: GlyphShot.scale)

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
        let images = try Shot.withRenderer { renderer in
            try GlyphShot.frames(theme: theme, options: options, signalsAt: signalsAt, ticks: ticks, renderer: renderer)
        }
        let cells = zip(ticks, images).map { tick, image -> (tick: Int, picture: Raster) in
            let cut = GlyphShot.raster(image).cropped(rect)
            return (tick, halve ? halved(cut) : cut)
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var pictures: [Picture] = []
        for (n, start) in stride(from: 0, to: cells.count, by: perSheet).enumerated() {
            let on = Array(cells[start..<min(start + perSheet, cells.count)])
            guard let sheet = try Pictures.sheets(on, columns: min(across, on.count)).first else { continue }
            let name = "sheet-\(n + 1).png"
            try sheet.write(out.appendingPathComponent(name))
            pictures.append(Picture(
                path: out.appendingPathComponent(name).path, kind: "sheet", moment: "", ticks: on.map(\.tick),
                hiddenTicks: [], rect: rect, scale: 1, staged: false,
                line: "\(region), ticks \(on.first!.tick)–\(on.last!.tick) every \(step), "
                    + "\(halve ? "one pixel" : "two pixels") a point"))
        }
        struct Output: Encodable { var ticks: [Int], every: Int, pictures: [Picture] }
        let lines = ["the world at \(stamp(options)) at \(Check.seconds(from)) s"] + pictures.map { "\($0.path)  \($0.line)" }
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: try Studio.json(Output(ticks: ticks, every: step, pictures: pictures)),
            pictures: pictures, origin: Origin(scenes: []))
    }

    /// The options' moment as `--at` takes it, in their zone.
    static func stamp(_ options: ShotOptions) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = options.timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.string(from: options.at)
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
