import CozyCore
import CryptoKit
import Darwin
import Foundation
import SceneEngine

/// What a studio command gives back: the text to print, the same as JSON, the pictures it wrote and the exit code.
public struct StudioOutput {
    public var text: String
    public var json: String
    /// Empty for a command that draws nothing.
    public var pictures: [Picture]
    public var exit: Int32
    /// Whose engine drew and what the command's bakes did; nil for a command that reads no theme.
    public var origin: Origin?

    public init(text: String, json: String, pictures: [Picture] = [], exit: Int32 = 0, origin: Origin? = nil) {
        self.text = text
        self.json = json
        self.pictures = pictures
        self.exit = exit
        self.origin = origin
    }

    /// What the command prints: the text with the origin's line first, or the JSON with the origin as its "origin".
    public func printout(json asJSON: Bool) -> String {
        guard let origin else { return asJSON ? json : text }
        if asJSON { return origin.merged(into: json) }
        return text.isEmpty ? origin.line : origin.line + "\n" + text
    }
}

/// A picture a command wrote.
public struct Picture: Codable, Equatable {
    public var path: String
    /// "whole", "zoom", "sheet", "strip", "slice", "map", "clip", "film", "film-region", "outline", "pair", "mask", "board" or
    /// "sibling".
    public var kind: String
    public var moment: String
    public var ticks: [Int]
    /// The ticks among them on which he was out of sight.
    public var hiddenTicks: [Int]
    /// In scene pixels of the frame; nil for the whole frame, except in a page, where a whole frame's is his box (nil
    /// while he is out of sight), so that the page can ring him.
    public var rect: PixelRect?
    public var scale: Int
    /// The moment stands him somewhere.
    public var staged: Bool
    /// The one line of text that goes with it.
    public var line: String
    /// On a clip's first sheet, why the clip has no moving picture and what fits.
    public var note: String?

    public init(
        path: String, kind: String, moment: String, ticks: [Int], hiddenTicks: [Int], rect: PixelRect?, scale: Int,
        staged: Bool, line: String, note: String? = nil
    ) {
        self.path = path
        self.kind = kind
        self.moment = moment
        self.ticks = ticks
        self.hiddenTicks = hiddenTicks
        self.rect = rect
        self.scale = scale
        self.staged = staged
        self.line = line
        self.note = note
    }
}

/// A studio command that could not do its work.
public struct StudioError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// The studio's commands, one public function each, which the executable and the MCP face both call.
public enum Studio {
    /// A theme folder, baked first as `check` bakes it, with its scene file; or a scene file, whose theme is its
    /// folder. With `values` and a folder, the scene file is a variant baked into a folder of the system's temporary
    /// directory named by a digest of the folder's path and the values, so the same call reuses its place; `folder`
    /// stays the theme's, so its moments are found. Values with a scene file are refused. `scene` says what the bake
    /// did, for the command's origin (`Origin.baking`).
    static func theme(_ url: URL, values: [String: String] = [:]) throws -> (folder: URL, file: URL, scene: Origin.Scene) {
        var isFolder: ObjCBool = false
        let isTheme = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue
        guard !values.isEmpty else {
            if isTheme {
                let (file, scene) = try Origin.baking(try Bake.sceneFile(in: url)) { try Shot.sceneFile(url) }
                return (url, file, scene)
            }
            return (url.deletingLastPathComponent(), url, Origin.Scene(file: url.path, bake: .given))
        }
        guard isTheme else { throw StudioError("values go with a theme folder, not a scene file") }
        let (file, scene) = try variant(of: url, values: values)
        return (url, file, scene)
    }

    /// The scene file of the theme baked with `values`, in its place under the temporary directory. It is baked into
    /// a fresh folder first and its scene file and map moved into place, so that two runs never read a half-written
    /// file.
    private static func variant(of folder: URL, values: [String: String]) throws -> (file: URL, scene: Origin.Scene) {
        let manager = FileManager.default
        let real = folder.standardizedFileURL.resolvingSymlinksInPath()
        let text = ([real.path] + values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }).joined(separator: "\n")
        let digest = SHA256.hash(data: Data(text.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let place = manager.temporaryDirectory.appendingPathComponent("cozydev-theme-variants")
            .appendingPathComponent(digest)
        let name = URL(fileURLWithPath: try Bake.sceneFile(in: real).path).lastPathComponent
        return try Origin.baking(place.appendingPathComponent(name)) {
            let work = place.appendingPathComponent(".work-\(UUID().uuidString)")
            try manager.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? manager.removeItem(at: work) }
            let report = try Bake.bake(folder: real, values: values, out: work.appendingPathComponent(name))
            let baked = URL(fileURLWithPath: report.outputPath)
            let file = place.appendingPathComponent(baked.lastPathComponent)
            for (from, to) in [(SourceMap.url(forScene: baked), SourceMap.url(forScene: file)), (baked, file)] {
                // A run that baked the same values at the same time may have put its file there since the check: the
                // move that finds it replaces it, the files being the same bake.
                if !manager.fileExists(atPath: to.path) {
                    do { try manager.moveItem(at: from, to: to); continue } catch where manager.fileExists(atPath: to.path) {}
                }
                _ = try manager.replaceItemAt(to, withItemAt: from)
            }
            return file
        }
    }

    /// The marker file a command writes first into a folder it makes, and the line in it: a name and a text no
    /// other program writes, so a folder that merely holds an index.html or a review.json is never taken for the
    /// tool's own.
    static func marker(_ command: String) -> (name: String, text: String) {
        (".cozydev-theme-\(command)", "made by cozydev-theme \(command); its pictures are cleared on the next run\n")
    }

    /// The folder a page or a packet is written into: one that is missing or empty, or one that holds the command's own
    /// earlier output, known by the marker (`marker(_:)`) with its exact text. Anything else is refused before
    /// anything runs, so that the tool never clears a folder it did not make. Only in the known case are the tool's
    /// own `subfolders` cleared. The folder is made and the marker written before anything else, so a run that fails
    /// halfway leaves a folder the next run takes as its own.
    static func prepare(out: URL, subfolders: [String], command: String) throws {
        let manager = FileManager.default
        let (name, text) = marker(command)
        let file = out.appendingPathComponent(name)
        var isFolder: ObjCBool = false
        if manager.fileExists(atPath: out.path, isDirectory: &isFolder) {
            guard isFolder.boolValue else { throw StudioError("--out \(out.path) is a file, not a folder") }
            let held = try manager.contentsOfDirectory(atPath: out.path).filter { $0 != ".DS_Store" }
            if !held.isEmpty {
                guard (try? String(contentsOf: file, encoding: .utf8)) == text else {
                    throw StudioError(
                        "--out \(out.path) holds other things and is not an earlier \(command)'s (no \(name)); "
                            + "give a folder that is missing, empty or the \(command)'s own (a \(command) an older "
                            + "build wrote has no \(name): delete that folder by hand)")
                }
                for sub in subfolders { try? manager.removeItem(at: out.appendingPathComponent(sub)) }
            }
        }
        try manager.createDirectory(at: out, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    /// JSON as the commands give it: pretty, keys sorted, dates ISO 8601 with their milliseconds as the app's
    /// `state` reply writes them (`AppState.line()`).
    static func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var container = encoder.singleValueContainer()
            try container.encode(formatter.string(from: date))
        }
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    /// A moment by its name among every moment the theme's names can mean, refused as `Moments.resolve` refuses it.
    /// One played as an agent is refused too, unless `agents` says the caller stages it in the app.
    static func moment(
        _ name: String, folder: URL, doc: SceneDoc, agents: Bool = false, file: URL? = nil
    ) throws -> ResolvedMoment {
        let resolved: ResolvedMoment
        do {
            resolved = try Moments.resolve(name, theme: folder, doc: doc, file: file)
        } catch let error as MomentsError {
            throw StudioError(error.message)
        }
        if !agents { try refuseAgents(resolved) }
        return resolved
    }

    /// The refusal of every command that draws or runs a moment, for one that is played as an agent.
    static func refuseAgents(_ moment: ResolvedMoment) throws {
        if moment.moment.isAgents {
            throw StudioError("\(Printable.name(moment.moment.name)) is played as an agent: it is staged in the app only")
        }
    }

    /// A `--zoom`, `<x>,<y>,<w>,<h>@<scale>` in scene pixels of the frame, or nil when it is not one.
    public static func zoom(_ text: String) -> (rect: PixelRect, scale: Int)? {
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        let numbers = parts.first?.split(separator: ",", omittingEmptySubsequences: false).compactMap { Int($0) } ?? []
        guard parts.count == 2, numbers.count == 4, let scale = Int(parts[1]), scale >= 1, numbers[2] > 0, numbers[3] > 0
        else { return nil }
        return (PixelRect(x: numbers[0], y: numbers[1], w: numbers[2], h: numbers[3]), scale)
    }

    /// A `--region` or `--inside`, `man`, `item:<id>`, `place:<name>:<margin>`, a watch's rectangle
    /// `right:<n>,up:<n>,<w>x<h>` or a box of the window's pixels `<x>,<y>,<w>,<h>` (as `--zoom`), or nil when it is
    /// not one.
    public static func region(_ text: String) -> Moment.Region? {
        let fields = text.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        if fields.count == 4 {
            let numbers = fields.compactMap { Int($0) }
            guard numbers.count == 4, numbers[2] > 0, numbers[3] > 0 else { return nil }
            return .box(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
        }
        if fields.count == 3 {
            let size = fields[2].split(separator: "x", omittingEmptySubsequences: false).compactMap { Int($0) }
            guard fields[0].hasPrefix("right:"), fields[1].hasPrefix("up:"), let fromRight = Int(fields[0].dropFirst(6)),
                let up = Int(fields[1].dropFirst(3)), size.count == 2, fields[2].filter({ $0 == "x" }).count == 1,
                size[0] > 0, size[1] > 0
            else { return nil }
            return .rect(fromRight: fromRight, up: up, width: size[0], height: size[1])
        }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        switch parts.first {
        case "man" where parts.count == 1: return .man
        case "item" where parts.count == 2 && !parts[1].isEmpty: return .item(parts[1])
        case "place" where parts.count == 3 && !parts[1].isEmpty:
            if let margin = Int(parts[2]), margin >= 0 { return .place(parts[1], margin: margin) }
            return nil
        default: return nil
        }
    }

    /// A `--size`: points like 960x600, or full.
    static func window(_ size: String?) throws -> (width: Int, height: Int)? {
        guard let size else { return nil }
        guard let options = try? ShotOptions.parse(["--size", size]) else {
            throw StudioError("--size: \(Printable.quoted(size)) is not full or points like 960x600")
        }
        return (options.width, options.height)
    }

    /// `cozydev-theme measure`: a moment run and measured (`MotionMeasures.report`), its table as text, exit 1 when a
    /// finding is a fail. It takes the renderer's hold.
    public static func measure(scene: URL, moment name: String, size: String?, options: MeasureOptions,
        values: [String: String] = [:], findingsOnly: Bool = false
    ) throws -> StudioOutput {
        let (folder, file, baked) = try theme(scene, values: values)
        let resolved = try moment(name, folder: folder, doc: try Shot.doc(file))
        let points = try window(size)
        let report = try Shot.withRenderer { renderer in
            try MotionMeasures.report(moment: resolved, file: file, size: points, options: options, renderer: renderer)
        }
        if findingsOnly {
            struct Findings: Encodable { var ok: Bool, findings: [MotionFinding] }
            return StudioOutput(
                text: report.findingsText(), json: try json(Findings(ok: report.ok, findings: report.findings)),
                exit: report.ok ? 0 : 1, origin: Origin(scenes: [baked]))
        }
        return StudioOutput(
            text: report.table(), json: try json(report), exit: report.ok ? 0 : 1, origin: Origin(scenes: [baked]))
    }

    /// `cozydev-theme look`: the moment run to `time` (else a recipe's watch's `to`, else the run its expectations
    /// need, and a shot's own seconds), landing on the first tick at or after it (⌈24 t⌉, as an expectation's `at`
    /// is judged), or run to the tick `tick` outright; then the whole frame, a ruled zoom of each of the watch's regions
    /// and of `zoom`, and with `map` the map. Its text is the tick it landed on, the pictures' lines and the tick's
    /// state as JSON. It takes the renderer's hold.
    public static func look(
        scene: URL, moment name: String, size: String?, time: Double?, tick asked: Int? = nil,
        zoom: (rect: PixelRect, scale: Int)?, map: Bool, out: URL, values: [String: String] = [:]
    ) throws -> StudioOutput {
        try checkTick(asked, time: time)
        let (folder, file, baked) = try theme(scene, values: values)
        let resolved = try moment(name, folder: folder, doc: try Shot.doc(file))
        let points = try window(size)
        let seconds = Pictures.seconds(of: resolved, time: time)
        let (pictures, state, gaveUp, tooLarge) = try Shot.withRenderer { renderer -> ([Picture], TickState?, [Int], String?) in
            let run = try StudioRun(file: file, source: resolved.source, size: points, renderer: renderer)
            try advance(run, tick: asked, seconds: seconds)
            let pictures = try Pictures.look(run: run, moment: resolved.moment, zoom: zoom, map: map, out: out)
            return (pictures, run.ticks.last, run.gaveUp, Pictures.wholeTooLarge(width: run.width, height: run.height))
        }
        let tick = state?.tick ?? 0
        let landed = "landed: tick \(tick) (\(Check.seconds(Double(tick) / StudioRun.perSecond)) s), "
            + (asked.map { "as --tick \($0) asked" } ?? "the first tick at or after \(Check.seconds(seconds)) s")
        struct Output: Encodable { var landed: String, pictures: [Picture], state: TickState?, gaveUp: [Int] }
        let lines = waitsLines(resolved) + [landed] + (tooLarge.map { [$0] } ?? []) + pictures.map { "\($0.path)  \($0.line)" }
            + gaveUpLines(gaveUp)
        return StudioOutput(
            text: (lines + [try json(state)]).joined(separator: "\n"),
            json: try json(Output(landed: landed, pictures: pictures, state: state, gaveUp: gaveUp)), pictures: pictures,
            origin: Origin(scenes: [baked]))
    }

    /// A `--tick` asked beside `--time`, below 0 or past a run's longest is refused before a tick is run.
    static func checkTick(_ asked: Int?, time: Double?) throws {
        guard let asked else { return }
        guard time == nil else { throw StudioError("--tick and --time both say where to look: give one of them") }
        guard asked >= 0 else { throw StudioError("--tick is a tick from 0, not \(asked)") }
        // Refused before a tick is run, in the words `StudioRun.advance` refuses a run past its longest with.
        guard Double(asked) <= StudioRun.longest * StudioRun.perSecond else {
            throw StudioError("a run lasts at most \(Moments.plain(StudioRun.longest)) s, not tick \(asked)")
        }
    }

    /// The run to the tick asked, or else to the first tick at or after `seconds`.
    static func advance(_ run: StudioRun, tick asked: Int?, seconds: Double) throws {
        if let asked {
            while run.ticks.count <= asked { try run.advance() }
        } else {
            try run.advance(to: seconds)
        }
    }

    /// `waits: <name>: <why>` for one of the theme's own moments that waits (`pending`): asked for by name it is drawn
    /// all the same, and the line says that what is drawn is to be rewritten.
    static func waitsLines(_ resolved: ResolvedMoment) -> [String] {
        guard resolved.origin == .theme, let why = Moments.waits(resolved.moment) else { return [] }
        return ["waits: \(Printable.name(resolved.moment.name)): \(why)"]
    }

    /// A line for each of the recipe's steps that waited for its `when` and gave up, numbered from 0 as `check`,
    /// `measure` and the review packet number them: such a step set nothing, and the pictures show the scene without it.
    static func gaveUpLines(_ gaveUp: [Int]) -> [String] {
        gaveUp.map { "step \($0) gave up waiting for its when: nothing of it was applied" }
    }

    /// `cozydev-theme clip`: the moment run over its watch, or from `from` to `to` (both needed for a moment
    /// without a watch), and its region (the watch's first, else `man`) as sheets of numbered cells, a slice
    /// of one row of it a tick, a moving picture (a moving PNG, over 30 s an mp4) and with `around` a strip of five
    /// cells. Its text is the pictures' lines and the
    /// cells' states as JSON. It takes the renderer's hold.
    public static func clip(
        scene: URL, moment name: String, size: String?, from: Double?, to: Double?, every: Int?,
        region: Moment.Region?, around: Int?, sheets: Int? = nil, out: URL, values: [String: String] = [:]
    ) throws -> StudioOutput {
        let (folder, file, baked) = try theme(scene, values: values)
        let resolved = try moment(name, folder: folder, doc: try Shot.doc(file))
        let points = try window(size)
        let watch = resolved.moment.lastWatch
        guard let start = from ?? watch?.from, let end = to ?? watch?.to else {
            throw StudioError(
                "the moment \(Printable.name(name)) has no watch: give --from and --to")
        }
        let region = region ?? watch?.regions?.first ?? .man
        let (pictures, states, gaveUp) = try Shot.withRenderer { renderer -> ([Picture], [TickState], [Int]) in
            let run = try StudioRun(file: file, source: resolved.source, size: points, renderer: renderer)
            let pictures = try Pictures.clip(
                run: run, moment: resolved.moment, from: start, to: end, every: every, region: region, around: around,
                sheets: sheets, out: out)
            let cells = pictures.filter { $0.kind == "sheet" }.flatMap(\.ticks)
            return (pictures, cells.compactMap { run.ticks.indices.contains($0) ? run.ticks[$0] : nil }, run.gaveUp)
        }
        // An item that comes round more slowly than the clip runs is not seen to come round.
        var rounds: [String] = []
        if case .item(let id) = region, let period = MotionMeasures.declaredPeriod(item: id, doc: try Shot.doc(file)),
            Double(period) / StudioRun.perSecond > end - start
        {
            rounds = [
                "\(Printable.name(id)) comes round every \(Check.seconds(Double(period) / StudioRun.perSecond)) s and the "
                    + "clip is \(Check.seconds(end - start)) s: watch at least one round"
            ]
        }
        struct Output: Encodable { var pictures: [Picture], states: [TickState], gaveUp: [Int], notes: [String]? }
        let lines = waitsLines(resolved) + pictures.map { "\($0.path)  \($0.line)" } + gaveUpLines(gaveUp) + rounds
        return StudioOutput(
            text: (lines + [try json(states)]).joined(separator: "\n"),
            json: try json(Output(pictures: pictures, states: states, gaveUp: gaveUp, notes: rounds.isEmpty ? nil : rounds)),
            pictures: pictures, origin: Origin(scenes: [baked]))
    }

    /// `cozydev-theme pixels`: a PNG read as text (`PixelText.answer`): the colour and alpha at one point or several,
    /// a box of at most `PixelText.largestBox` a side as rows of `rrggbb` words or, with `grid`, as a sign a colour
    /// with a legend, the number of pixels of a colour, or with `stats` a box's or the whole picture's colours,
    /// lightest and darkest pixel and mean luma. It draws nothing and takes no lock.
    public static func pixels(
        png: URL, at: [(x: Int, y: Int)], box: PixelRect?, count: String?, grid: Bool = false, stats: Bool = false
    ) throws -> StudioOutput {
        try PixelText.answer(png: png, at: at, box: box, count: count, grid: grid, stats: stats)
    }

    /// `cozydev-theme pixels --diff`: two PNGs of one size compared pixel by pixel (`PixelText.diff`), within `box`
    /// when one is given; exit 1 when a pixel differs. With `out` it writes one picture, a, b and the difference marked;
    /// it bakes nothing and takes no lock.
    public static func pixelsDiff(a: URL, b: URL, box: PixelRect?, out: URL?) throws -> StudioOutput {
        try PixelText.diff(a: a, b: b, box: box, out: out)
    }

    /// `cozydev-theme diff`: the moment, found among the first theme's (a scene file's are its folder's) and then the
    /// second's, or with `moments` among that file's and its folder's references', and the sheet's, run in both scenes
    /// to the tick `look` would run it to or, with `tick`, to exactly that one (`SceneDiff.compare`), with `inside`
    /// where the change was meant. Its text is the verdict, the regions, where the measures differ and the pictures'
    /// lines; exit 1 when a region is outside `inside`. It takes the renderer's hold.
    public static func diff(
        a: URL, b: URL, moment name: String, size: String?, time: Double?, tick: Int? = nil, inside: Moment.Region?,
        out: URL, valuesA: [String: String] = [:], valuesB: [String: String] = [:], moments: URL? = nil
    ) throws -> StudioOutput {
        if let moments { try checkMomentsFile(moments) }
        try checkTick(tick, time: time)
        let (folder, fileA, bakedA) = try theme(a, values: valuesA)
        let (folderB, fileB, bakedB) = try theme(b, values: valuesB)
        let resolved: ResolvedMoment
        if moments != nil {
            resolved = try moment(name, folder: folder, doc: try Shot.doc(fileA), file: moments)
        } else {
            let docA = try Shot.doc(fileA)
            if try Moments.all(theme: folder, doc: docA).contains(where: { $0.moment.name == name }) {
                resolved = try moment(name, folder: folder, doc: docA)
            } else {
                let docB = try Shot.doc(fileB)
                guard try Moments.all(theme: folderB, doc: docB).contains(where: { $0.moment.name == name }) else {
                    throw StudioError(
                        "no moment called \(Printable.name(name)) in \(folder.path) or \(folderB.path); "
                            + "--moments <file> reads them from elsewhere")
                }
                resolved = try moment(name, folder: folderB, doc: docB)
            }
        }
        let points = try window(size)
        let report = try Shot.withRenderer { renderer in
            try SceneDiff.compare(
                a: fileA, b: fileB, moment: resolved, size: points, time: time, tick: tick, inside: inside,
                renderer: renderer, out: out)
        }
        return StudioOutput(
            text: report.text(), json: try json(report), pictures: report.pictures,
            exit: report.regions.contains { $0.outside } ? 1 : 0, origin: Origin(scenes: [bakedA, bakedB]))
    }

    /// A `--moments` that is a file, as a theme's own moments file is; a refusal when it is not.
    static func checkMomentsFile(_ url: URL) throws {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), !isFolder.boolValue else {
            throw StudioError("--moments \(url.path) is no file: give a moments file, as a theme's \(Moments.fileName)")
        }
    }

    /// `cozydev-theme eyechart`: the planted faults as blind packets of pictures in `out` (`EyeChart.write`), with
    /// key.json beside them. It is the build's own tool, left out of the usage. Its text says where the packets are and
    /// how many, never what any one is. It takes the renderer's hold.
    public static func eyechart(scene: URL, out: URL) throws -> StudioOutput {
        let (_, file, _) = try theme(scene)
        let folder = try Shot.withRenderer { renderer in try EyeChart.write(scene: file, out: out, renderer: renderer) }
        let packets = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("p-") }.count
        struct Output: Encodable { var folder: String, packets: Int, key: String }
        let key = folder.appendingPathComponent("key.json").path
        return StudioOutput(
            text: "eyechart: \(packets) packets in \(folder.path), what each is in \(key)",
            json: try json(Output(folder: folder.path, packets: packets, key: key)))
    }

    /// `cozydev-theme page`: the page of variants by moments the spec at `spec` asks for (`Page.make`), its scenes
    /// from the spec's own folder, written to `out`; with `open`, opened in the browser. Its text is `pageLines`. It
    /// takes the renderer's hold, piece by piece.
    public static func page(spec: URL, out: URL, cost: Bool, open: Bool, size: String? = nil) throws -> StudioOutput {
        let points = try window(size)
        let read: PageSpec
        let bytes: Data
        do {
            bytes = try Data(contentsOf: spec)
            read = try JSONDecoder().decode(PageSpec.self, from: bytes)
        } catch let error as Moment.UnknownField {
            throw StudioError("\(spec.lastPathComponent): \(error)")
        } catch {
            throw StudioError(
                "\(spec.path) is not a page's spec ({\"title\": …, \"columns\": [{\"title\": …, \"scene\": …}], "
                    + "\"rows\": [{\"moment\": …}]}): \(Printable.quoted("\(error)"))")
        }
        var timings = PageTimings()
        let result = try Page.make(
            read, base: spec.deletingLastPathComponent(), out: out, cost: cost, open: open, size: points,
            specBytes: bytes, timings: &timings)
        struct Output: Encodable { var page: PageResult, seconds: PageTimings }
        return StudioOutput(
            text: pageLines(result, timings: timings, cost: cost).joined(separator: "\n"),
            json: try json(Output(page: result, seconds: timings)),
            pictures: result.pictures, origin: Origin(scenes: result.scenes))
    }

    /// What `page` prints: where the two pages are, the cells' labels, each clip it could not make and why, and the
    /// seconds each part took.
    static func pageLines(_ result: PageResult, timings: PageTimings, cost: Bool) -> [String] {
        func s(_ seconds: Double) -> String { String(format: "%.1f s", locale: Locale(identifier: "en_US_POSIX"), seconds) }
        return [
            "page: \(result.index)",
            "page: \(result.standalone) (every picture inside it)",
            "cells: \(result.labels.joined(separator: " "))",
        ] + result.notes + [
            "seconds: the runs and their pictures \(s(timings.runs)), the checks \(s(timings.checks)), the costs "
                + (cost ? s(timings.costs) : "left out"),
        ]
    }

    /// `cozydev-theme review`: a packet for a reviewer agent (`ReviewPacket.make`) of the named moments, or of the
    /// theme's own in `set`, or of all the theme's own; with `against`, the pairs of a comparison. Its text says
    /// where PACKET.md and review.json are and how many moments and pairs, never which pair is which. It takes the
    /// renderer's hold, piece by piece.
    public static func review(
        theme url: URL, moments names: [String], set: String?, against: URL?, size: String? = nil, out: URL,
        values: [String: String] = [:], runs: Bool = false
    ) throws -> StudioOutput {
        var chosen = names
        if names.isEmpty {
            // Only the theme's own folder is needed to read its moments, so nothing is baked here: the packet bakes
            // the theme itself, and its origin says what that bake did.
            var isFolder: ObjCBool = false
            let folder = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue
                ? url : url.deletingLastPathComponent()
            let own = try Moments.load(theme: folder)
            chosen = own.filter { moment in !moment.isAgents && set.map { (moment.sets ?? []).contains($0) } ?? true }.map(\.name)
            guard !chosen.isEmpty else {
                throw StudioError(
                    set.map { "the theme has no moment in the set \(Printable.name($0))" }
                        ?? "the theme has no moments of its own; name them with --moments")
            }
        }
        var scenes: [Origin.Scene] = []
        let folder = try ReviewPacket.make(
            theme: url, moments: chosen, against: against, size: size, out: out, values: values, contact: true,
            runs: runs, scenes: &scenes)
        let review = folder.appendingPathComponent("PACKET.md").path
        let data = folder.appendingPathComponent("review.json").path
        let pairs = against == nil ? 0 : 2 * chosen.count + 1
        struct Output: Encodable { var folder: String, review: String, json: String, moments: [String], pairs: Int }
        return StudioOutput(
            text: "review: \(review)\nreview: \(data)\nreview: \(chosen.count) moments, \(pairs) pairs",
            json: try json(Output(folder: folder.path, review: review, json: data, moments: chosen, pairs: pairs)),
            origin: Origin(scenes: scenes))
    }

    /// `cozydev-theme stage`: the app listening on `socket` staged in the moment (`Stage.play`), each word sent, each
    /// step's second and the expectations as the app held them, then his route. With `compare` the moment is run in
    /// the tool too, at the judged window's size and without drawing, and where the routes differ is said; with
    /// `end` the remote is reset afterwards. A moment the app cannot be staged in is refused before anything is sent.
    /// Exit 1 when an expectation the app judged does not hold or a step gave up; one it cannot judge is said, not counted. It takes the renderer's hold, piece by piece, and
    /// never while it waits on the app.
    ///
    /// The play is of the scene the app shows: the theme is baked with the values (with `app`, the ones the app was
    /// started with; a `values` that differs from them is refused) and the app must show a scene file with the same
    /// sha-256.
    ///
    /// With `shots`, the app keeps three frames at each of those seconds of the play, and after it the tool composes
    /// the app's picture (`AppFrames.shot`) and runs the moment as the app was given it (`Stage.aligned`) at the
    /// window's size and text edge to the frame's tick: `app-<s>.png`, `tool-<s>.png`, `outline-<s>.png` (the app's,
    /// each region where they differ boxed) and a `pair-<s>-<n>.png` for the largest regions go into `out`, or a fresh
    /// folder of the system's temporary directory.
    public static func stage(
        theme url: URL, moment name: String, socket: String, window: ViewPick?, compare: Bool, end: Bool,
        values: [String: String] = [:], app: String? = nil, shots: [Double] = [], out: URL? = nil, anyway: Bool = false,
        idle: @escaping () -> Double = { Quiet.idleSeconds() }
    ) throws -> StudioOutput {
        var bakeValues = values
        var appFolder: AppFolder?
        if let app {
            let folder = try AppFolder(name: app)
            appFolder = folder
            guard let record = AppCommands.read(folder) else {
                throw StudioError("no app called \(Printable.name(app)) has been started: app start it first")
            }
            if !values.isEmpty, values != record.values {
                throw StudioError(
                    "the app shows the theme with \(describe(record.values)): app start it with these values")
            }
            bakeValues = record.values
        }
        let (folder, file, baked) = try theme(url, values: bakeValues)
        let digest = try AppCommands.digest(of: file)
        let resolved = try moment(name, folder: folder, doc: try Shot.doc(file), agents: true)
        if let refusal = Stage.refusal(resolved) { throw StudioError(refusal) }
        let moment = resolved.moment
        if compare, moment.isAgents {
            throw StudioError("\(Printable.name(moment.name)) is played as an agent, which the tool's run has not: --compare has nothing to compare")
        }
        let transport = SocketTransport(socket: socket)
        let played = Expectations.seconds(moment)
        if let shot = shots.first(where: { !$0.isFinite || $0 < 0 || $0 > played }) {
            throw StudioError(
                "a shot at \(Moments.plain(shot)) s lies outside the play, which runs 0 to \(Expectations.plain(played)) s")
        }

        // An app just started or reloaded may not listen yet (Sea Railway's end stop said "nothing listens" right after
        // app start): its socket is waited for before that is said.
        try waitForListener(socket)

        // His spots in the judged window, from a run of the theme at its size that draws nothing.
        var spotsError: Error?
        let record: StageRecord
        do {
            var options = StageOptions()
            options.window = window
            options.digest = digest
            options.end = end
            options.shots = shots
            options.app = appFolder
            options.stateFolder = URL(fileURLWithPath: socket).deletingLastPathComponent()
            options.anyway = anyway
            options.idle = idle
            // The player runs on the wall clock, so the window must stay on screen for the whole play.
            let awake = moment.isAgents ? DisplayAwake("cozydev-theme stage of an agent's moment") : nil
            defer { awake?.release() }
            record = try Stage.play(moment, transport: transport, options: options) { width, height in
                do {
                    return try Shot.withRenderer { renderer in
                        try StudioRun(
                            file: file, source: .recipe(moment), size: (width, height), renderer: renderer, draws: false
                        ).placeSpots
                    }
                } catch {
                    spotsError = error
                    return [:]
                }
            }
        } catch let error as StageError {
            throw StudioError(error.message)
        }
        if let spotsError { throw spotsError }

        var differences: [String]?
        if compare {
            let run = try Shot.withRenderer { renderer -> [RouteStop] in
                let run = try StudioRun(
                    file: file, source: .recipe(moment), size: (record.size[0], record.size[1]), renderer: renderer,
                    draws: false)
                try run.advance(to: Expectations.seconds(moment))
                return MotionMeasures.route(run.ticks.map { ($0.seconds, $0.scene) }, spots: run.placeSpots)
            }
            differences = MotionMeasures.routeDifferences(record.route, run)
        }

        // The words sent before the play's `reset` arranged the window: said on the first line with it.
        let arranged = record.sent.prefix { $0 != "reset" }
        var lines = [
            "stage: \(Printable.name(moment.name)) in \(record.window)"
                + (arranged.isEmpty ? "" : " (sent first: \(arranged.joined(separator: ", ")))")
                + (record.guiding ? ", guiding only" : "") + ", the app showing \(Printable.quoted(record.doc))"
        ]
        lines += record.notes
        lines += record.sent.map { "sent \(Printable.quoted($0))" }
        let steps = moment.steps ?? []
        for (i, at) in record.applied.enumerated() {
            guard let at else { continue }
            lines.append("step \(i) sent at \(Expectations.plain(at)) s: \(Printable.quoted(steps[i].do))")
        }
        lines += gaveUpLines(record.gaveUp)
        lines += agentLines(record, moment: moment)
        lines += record.unsent.map { "step \($0) was not sent: the play ended first" }
        lines += record.expectations.map { "expect[\($0.index)] \($0.verdict): \($0.detail)" }
        let route = record.route.map { "\($0.printed) \(Expectations.plain($0.arrived)) s" }
        lines.append("route: " + (route.isEmpty ? "he stood nowhere" : route.joined(separator: " → ")))
        if let differences {
            lines += differences.isEmpty ? ["compare: the app and the run agree"] : differences.map { "compare: \($0)" }
            if !record.unsent.isEmpty, !differences.isEmpty {
                lines.append("compare: the run applied steps the app was never sent, which may be why they differ")
            }
            lines.append(
                "compare: what the app's feed knows and the tool does not (the last rain, an ISS pass) is not pinned")
        }
        var verdicts: [ShotVerdict] = []
        var pictures: [Picture] = []
        if !shots.isEmpty {
            let folder = out ?? FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-theme-stage")
                .appendingPathComponent(UUID().uuidString.prefix(8).lowercased())
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let state = URL(fileURLWithPath: socket).deletingLastPathComponent()
            if moment.isAgents { lines.append("shots: \(Self.agentShots)") }
            for shot in record.shots {
                let (verdict, made) = try Self.shot(
                    shot, moment: moment, record: record, file: file, stateFolder: state, out: folder)
                verdicts.append(verdict)
                pictures += made
                lines.append(verdict.line)
            }
            for asked in shots.sorted() where !record.shots.contains(where: { $0.asked == asked }) {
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
            var record: StageRecord, differences: [String]?, ended: Bool, shots: [ShotVerdict], pictures: [Picture]
        }
        let failed = record.expectations.contains { $0.judged && !$0.holds } || !record.gaveUp.isEmpty || !record.unsent.isEmpty
            || record.agentSent.contains { $0 == nil }
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try json(Output(record: record, differences: differences, ended: end, shots: verdicts, pictures: pictures)),
            pictures: pictures, exit: failed ? 1 : 0, origin: Origin(scenes: [baked]))
    }

    /// A line for each of an agent's steps: the second the player ran it at, or that the play ended first. A glyph
    /// theme's stage says them alike.
    static func agentLines(_ record: StageRecord, moment: Moment) -> [String] {
        let agentSteps = moment.agent ?? []
        return record.agentSent.enumerated().map { i, at in
            let step = Player.describe(agentSteps[i])
            return at.map { "agent step \(i) played at \(Expectations.plain($0)) s: \(step)" }
                ?? "agent step \(i) was not played: the play ended first"
        }
    }

    /// Wall seconds `stage` waits for the app's socket to answer before it says nothing listens.
    static let listenWait = 5.0

    /// Returns once `state` on the socket is answered at all; throws the last error after `listenWait`.
    static func waitForListener(_ socket: String) throws {
        let end = Date().addingTimeInterval(listenWait)
        while true {
            do {
                _ = try RemoteClient.send("state", to: socket)
                return
            } catch {
                guard Date() < end else { throw error }
                Thread.sleep(forTimeInterval: 0.2)
            }
        }
    }

    /// One shot of a staging judged: the app's picture beside the tool's at the same tick.
    public struct ShotVerdict: Encodable {
        public var asked: Double
        public var folder: String
        /// The frame the shot used, nil when the capture kept none that could be composed.
        public var index: Int?
        public var tick: Int?
        public var motion: String?
        /// The frames had nothing new: the shot is of what the window last drew.
        public var nothingNew: Bool
        /// Within the reference frames' tolerance; nil when nothing was compared.
        public var within: Bool?
        public var meanDeltaE: Double?
        public var worstTileDeltaE: Double?
        public var regions: Int?
        public var line: String
    }

    /// How long the tool waits after a play for a capture to end.
    static let captureWait = Stage.captureWait

    /// A shot read, composed, run in the tool and compared, and its pictures written.
    /// Said once for the shots of an agent's moment.
    static let agentShots = "an agent's moment is not run in the tool: the app's pictures only"

    static func shot(
        _ shot: StageShot, moment: Moment, record: StageRecord, file: URL, stateFolder: URL, out: URL
    ) throws -> (ShotVerdict, [Picture]) {
        try Self.shot(shot, moment: moment, record: record, stateFolder: stateFolder, out: out, tool: { aligned, tick in
            try Shot.withRenderer { renderer -> Raster in
                let run = try StudioRun(
                    file: file, source: .recipe(aligned), size: (record.size[0], record.size[1]), renderer: renderer)
                try run.advance(to: Double(tick) / StudioRun.perSecond)
                return try run.frame()
            }
        })
    }

    /// One shot of a staging, for a scene or a glyph theme: the capture read and composed, the moment as the app was
    /// given it (`Stage.aligned`, with the window's text edge) drawn by `tool` to the frame's tick, and the two
    /// compared (`compared`). `tool` is not asked for an agent's moment.
    static func shot(
        _ shot: StageShot, moment: Moment, record: StageRecord, stateFolder: URL, out: URL,
        tool: (_ aligned: Moment, _ tick: Int) throws -> Raster
    ) throws -> (ShotVerdict, [Picture]) {
        let label = Moments.plain(shot.asked)
        var verdict = ShotVerdict(asked: shot.asked, folder: shot.folder, nothingNew: false, line: "")
        let inside = try AppFrames.inside(URL(fileURLWithPath: shot.folder), stateFolder: stateFolder)
        let began = Date()
        while !AppFrames.ended(inside), Date().timeIntervalSince(began) < captureWait { Thread.sleep(forTimeInterval: 0.1) }
        guard AppFrames.ended(inside) else {
            verdict.line = "shot \(label) s: the capture had not ended \(Moments.plain(captureWait)) s after the play "
                + "(\(Printable.name(shot.folder))); read it later with frames"
            return (verdict, [])
        }
        let frames = try AppFrames.read(inside, stateFolder: stateFolder)
        guard let frame = AppFrames.shot(frames) else {
            verdict.line = "shot \(label) s: the app kept no frame that could be composed (\(Printable.name(shot.folder)))"
            return (verdict, [])
        }
        let row = frame.row
        verdict.index = row.index
        let tick = AppFrames.directorTick(row)
        verdict.tick = tick
        verdict.motion = row.motion
        verdict.nothingNew = frames.allSatisfy { $0.new.isEmpty }
        let new = frame.new.isEmpty ? "nothing new" : frame.new.joined(separator: ", ")
        var head = "shot \(label) s: tick \(tick) (\(Check.seconds(Double(tick) / StudioRun.perSecond)) s), "
            + "\(Printable.name(row.motion)), frame \(row.index) of \(frames.count) (\(new))"
        if row.presented == 0 { head += ", dropped by the display (presented 0)" }
        if verdict.nothingNew { head += "; the app's frames had nothing new" }

        // An agent's moment is not run in the tool: a tool's picture of it would lack the agent, and so would differ.
        if moment.isAgents {
            return try compared(
                app: frame.picture, tool: nil, label: label, moment: moment, tick: tick, head: head, verdict: verdict, out: out)
        }
        var aligned = Stage.aligned(moment, applied: record.applied, afterTicks: record.afterTicks)
        // A surface's view has no text: its tool picture is drawn with none, not with the edge of a window its size.
        aligned.textRight = record.textRight.map(Moment.TextRight.at) ?? (record.isSurface ? Moment.TextRight.none : nil)
        let drawn = try tool(aligned, tick)
        return try compared(
            app: frame.picture, tool: drawn, label: label, moment: moment, tick: tick, head: head, verdict: verdict, out: out)
    }

    /// The app's picture of a shot written, and with the tool's picture of the same tick set beside it: both written,
    /// the two compared by the perceptual measure (mean and worst-tile ΔE), the app's picture outlined where they
    /// differ and the largest regions paired. Without a tool picture only the app's is written. `head` is the shot's
    /// line so far and `verdict` the verdict it starts from; the verdict's line is `head` and what was found.
    static func compared(
        app: Raster, tool: Raster?, label: String, moment: Moment, tick: Int, head: String, verdict start: ShotVerdict, out: URL
    ) throws -> (ShotVerdict, [Picture]) {
        var verdict = start
        func picture(_ name: String, _ kind: String, _ rect: PixelRect?, _ scale: Int, _ note: String) -> Picture {
            let whole = PixelRect(x: 0, y: 0, w: app.width, h: app.height)
            return Picture(
                path: out.appendingPathComponent(name).path, kind: kind, moment: moment.name, ticks: [tick],
                hiddenTicks: [], rect: rect, scale: scale, staged: false,
                line: Pictures.line(moment, ticks: [tick], rect: rect ?? whole, scale: scale) + " · " + note)
        }
        var pictures: [Picture] = []
        try app.write(out.appendingPathComponent("app-\(label).png"))
        pictures.append(picture("app-\(label).png", "whole", nil, 1, "the app's"))
        guard let tool else {
            verdict.line = head + ": the app's picture only"
            return (verdict, pictures)
        }
        try tool.write(out.appendingPathComponent("tool-\(label).png"))
        pictures.append(picture("tool-\(label).png", "whole", nil, 1, "the tool's"))
        guard (app.width, app.height) == (tool.width, tool.height) else {
            verdict.line = head + ": the app's picture is \(app.width) × \(app.height) px and the tool's "
                + "\(tool.width) × \(tool.height): not compared"
            return (verdict, pictures)
        }
        let difference = Perceptual.compare(
            PerceptualImage(width: app.width, height: app.height, srgb: app.rgb, channels: 3),
            PerceptualImage(width: tool.width, height: tool.height, srgb: tool.rgb, channels: 3))
        let regions = SceneDiff.regions(app, tool)
        verdict.within = difference.within(.standard)
        verdict.meanDeltaE = difference.mean
        verdict.worstTileDeltaE = difference.worstTile
        verdict.regions = regions.count
        try SceneDiff.outlined(app, regions).write(out.appendingPathComponent("outline-\(label).png"))
        let boxes = regions.isEmpty ? "no region" : "\(regions.count) region\(regions.count == 1 ? "" : "s") boxed"
        pictures.append(picture("outline-\(label).png", "outline", nil, 1, "the app's, \(boxes)"))
        for (n, region) in regions.prefix(SceneDiff.mostPairs).enumerated() {
            let rect = SceneDiff.pairRect(region, width: app.width, height: app.height)
            let (pair, scale, across) = try SceneDiff.pair(app, tool, rect: rect)
            let name = "pair-\(label)-\(n + 1).png"
            try pair.write(out.appendingPathComponent(name))
            pictures.append(picture(
                name, "pair", rect, scale,
                (across ? "the app's left, the tool's right" : "the app's above, the tool's below")
                    + " · \(region.pixels) px differ, mean ΔE " + String(format: "%.2f", region.meanDeltaE)))
        }
        verdict.line = head + ": "
            + (verdict.within == true ? "within the reference's tolerance" : "\(difference)")
            + ", \(regions.isEmpty ? "no pixel differs" : boxes.replacingOccurrences(of: " boxed", with: " differ"))"
        return (verdict, pictures)
    }

    /// `cozydev-theme frames`: a capture of the app's (`frames` on the remote) composed, each frame as
    /// `frame-<index>.png` in `out`, and its row as a line. The folder is read only inside the state folder of the app
    /// `app` names, or of the one the environment names.
    public static func frames(folder: URL, app: String?, out: URL) throws -> StudioOutput {
        let target = try remoteTarget(app: app)
        let state = URL(fileURLWithPath: target.socket).deletingLastPathComponent()
        let frames = try AppFrames.read(folder, stateFolder: state)
        // The layers' names from the scene file the app was started on, when the tool started it.
        let layers = target.app.flatMap { name in
            (try? Shot.doc(AppFolder.root.appendingPathComponent(name).appendingPathComponent("theme.scene.json")))?
                .layers.map(\.name)
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var lines: [String] = []
        var pictures: [Picture] = []
        for (k, frame) in frames.enumerated() {
            let name = "frame-\(frame.row.index).png"
            try frame.picture.write(out.appendingPathComponent(name))
            let line = AppFrames.line(frame, before: k > 0 ? frames[k - 1] : nil, layers: layers)
            let path = out.appendingPathComponent(name).path
            pictures.append(Picture(
                path: path, kind: "whole", moment: folder.lastPathComponent, ticks: [frame.row.tick], hiddenTicks: [],
                rect: nil, scale: 1, staged: false, line: line))
            lines.append("\(path)  \(line)")
        }
        if frames.isEmpty { lines.append("frames: the capture has no frame that could be composed") }
        lines.append("frames: " + AppFrames.lacks)
        struct Output: Encodable { var folder: String, pictures: [Picture] }
        return StudioOutput(
            text: lines.joined(separator: "\n"), json: try json(Output(folder: folder.path, pictures: pictures)),
            pictures: pictures)
    }

    /// Values as `name=value` words, for a refusal.
    private static func describe(_ values: [String: String]) -> String {
        values.isEmpty
            ? "no values"
            : values.sorted { $0.key < $1.key }.map { Printable.quoted("\($0.key)=\($0.value)") }.joined(separator: " ")
    }

    /// The app a command talks to, in this order: the one named; the one whose state folder `COZYDEV_STATE_DIR`
    /// names, when it is set and not empty; the one `app start` started under `AppFolder.defaultName`, when its
    /// record's process still runs; the person's own state folder, as before. `app` is the name the socket belongs
    /// to, when it belongs to a named app. Nothing is made on the way: the record is read where it would lie. A bad
    /// name is refused before anything is looked up.
    public static func remoteTarget(
        app: String?, environment: [String: String] = ProcessInfo.processInfo.environment, root: URL = AppFolder.root
    ) throws -> (socket: String, app: String?) {
        if let app {
            guard AppFolder.isName(app) else {
                throw StudioError("\(Printable.name(app)) is not an app's name: lower-case letters, digits and -, 1 to \(AppFolder.longestName)")
            }
            return (AppFolder.socketPath(name: app, root: root), app)
        }
        let own = DeveloperSwitch.socketURL(environment: environment, home: FileManager.default.homeDirectoryForCurrentUser).path
        if let dir = environment["COZYDEV_STATE_DIR"], !dir.isEmpty { return (own, nil) }
        // The root and the folder are judged as `AppFolder` judges them, and the record is read only as a plain file
        // of this user's: another user may have made the root first.
        let folder = root.appendingPathComponent(AppFolder.defaultName, isDirectory: true)
        let record = folder.appendingPathComponent("app.json")
        var info = stat()
        if AppFolder.isOwnFolder(root), AppFolder.isOwnFolder(folder),
            lstat(record.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
            let data = try? Data(contentsOf: record), let started = try? JSONDecoder().decode(AppRecord.self, from: data),
            AppLaunch.isRunning(started)
        {
            return (AppFolder.socketPath(name: AppFolder.defaultName, root: root), AppFolder.defaultName)
        }
        return (own, nil)
    }

    /// `cozydev-theme moment save`: what the app listening on `socket` shows in its window (`Stage.saved`), written
    /// into the theme's `moments.json` as `name`, in place of a moment of that name or last. A name `moments --lint`
    /// would refuse, or a recipe it would, is refused before anything is written. It draws nothing.
    public static func saveMoment(theme url: URL, name: String, socket: String, window: Int?) throws -> StudioOutput {
        guard Moments.isName(name) else {
            throw StudioError("\(Printable.name(name)) is not a moment's name: lower-case letters, digits, - and _, at most 64")
        }
        let (folder, file, baked) = try theme(url)
        let doc = try Shot.doc(file)
        let taken = Set(try Moments.all(theme: folder, doc: doc).filter { $0.origin != .theme }.map(\.moment.name))
        let saved: Moment
        do {
            saved = try Stage.saved(name: name, from: try Stage.state(SocketTransport(socket: socket)), window: window)
        } catch let error as StageError {
            throw StudioError(error.message)
        }
        let problems = Moments.problems(saved, doc: doc, taken: taken)
        guard problems.isEmpty else {
            throw StudioError("the saved moment would not hold its form: " + problems.joined(separator: "; "))
        }
        let replaced = try write(saved, into: folder)
        let lost = replaced.map { ($0.steps ?? []).count + ($0.expect ?? []).count > 0 } ?? false
        let path = folder.appendingPathComponent(Moments.fileName).path
        let forced = Moments.forced(saved).map(Printable.quoted).joined(separator: " ")
        // A save over one of the theme's own recipes takes its steps and expectations away, so it is said.
        let how = replaced == nil ? "last" : lost
            ? "in place of the moment of that name, whose steps and expectations are gone"
            : "in place of the moment of that name"
        struct Output: Encodable { var file: String, moment: Moment, replaced: Bool }
        return StudioOutput(
            text: "moment: saved \(name) in \(path), \(how)\nmoment: \(forced)\n"
                + "moment: for the tool only, since it stands him",
            json: try json(Output(file: path, moment: saved, replaced: replaced != nil)), origin: Origin(scenes: [baked]))
    }

    /// The moment written into the theme's `moments.json`, in place of one of its name or last, the file's other
    /// moments and keys as they were in content (the file is laid out again). The moment it took the place of, if any.
    @discardableResult static func write(_ moment: Moment, into folder: URL) throws -> Moment? {
        let url = folder.appendingPathComponent(Moments.fileName)
        let existing: [Moment]
        do {
            existing = try Moments.load(theme: folder)
        } catch let error as MomentsError {
            throw StudioError(error.message)
        }
        var root: [String: Any] = [:]
        if FileManager.default.fileExists(atPath: url.path) {
            root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
        }
        var list = root["moments"] as? [Any] ?? []
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(moment))
        let replaced: Moment?
        if let i = existing.firstIndex(where: { $0.name == moment.name }), list.indices.contains(i) {
            list[i] = encoded
            replaced = existing[i]
        } else {
            replaced = nil
            guard existing.count < Moments.mostMoments else {
                throw StudioError("\(Moments.fileName) holds \(existing.count) moments already, at most \(Moments.mostMoments)")
            }
            list.append(encoded)
        }
        root["moments"] = list
        let data = try JSONSerialization.data(
            withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        guard data.count <= Moments.fileBytes else {
            throw StudioError("\(Moments.fileName) would be \(data.count) bytes, at most \(Moments.fileBytes)")
        }
        try data.write(to: url, options: .atomic)
        return replaced
    }

    /// `cozydev-theme moments`: every moment the theme's names can mean, one line each (`<name>  <origin>  <about>`);
    /// with `lint`, what is wrong with the theme's own, one line a problem as `<name>: <problem>`, exit 1 when there
    /// is any, else `moments: <n> hold their form`; a moment that waits (`pending`) is not linted and is listed apart
    /// as `waits: <name>: <why>`. With `values`, of the variant, so that a moment forcing an event only the variant has
    /// is not refused. It draws nothing, so it holds no renderer.
    public static func moments(theme url: URL, lint: Bool, values: [String: String] = [:]) throws -> StudioOutput {
        let (folder, file, baked) = try theme(url, values: values)
        let origin = Origin(scenes: [baked])
        let doc = try Shot.doc(file)
        let all = try Moments.all(theme: folder, doc: doc)
        if lint {
            struct Problem: Encodable { var moment: String, problem: String }
            struct Waiting: Encodable { var moment: String, pending: String }
            let taken = Set(all.filter { $0.origin != .theme }.map(\.moment.name))
            let own = all.filter { $0.origin == .theme }.map(\.moment)
            let waiting = own.compactMap { moment in Moments.waits(moment).map { Waiting(moment: moment.name, pending: $0) } }
            let linted = own.filter { Moments.waits($0) == nil }
            let problems = linted.flatMap { moment in
                Moments.problems(moment, doc: doc, taken: taken, own: Set(own.map(\.name))).map { Problem(moment: moment.name, problem: $0) }
            }
            let lines = (problems.isEmpty
                ? ["moments: \(linted.count) hold their form"]
                : problems.map { "\(Printable.name($0.moment)): \($0.problem)" })
                + waiting.map { "waits: \(Printable.name($0.moment)): \($0.pending)" }
            struct Lint: Encodable { var moments: Int, problems: [Problem], waiting: [Waiting] }
            return StudioOutput(
                text: lines.joined(separator: "\n"),
                json: try json(Lint(moments: linted.count, problems: problems, waiting: waiting)),
                exit: problems.isEmpty ? 0 : 1, origin: origin)
        }
        struct Line: Encodable { var name: String, origin: Moments.Origin, about: String? }
        let lines = all.map { resolved -> String in
            let about = resolved.moment.about.map { "  " + Printable.quoted($0) } ?? ""
            return "\(Printable.name(resolved.moment.name))  \(resolved.origin.rawValue)\(about)"
        }
        return StudioOutput(
            text: lines.joined(separator: "\n"),
            json: try json(all.map { Line(name: $0.moment.name, origin: $0.origin, about: $0.moment.about) }), origin: origin)
    }

    /// `cozydev-theme values`: bakes the folder and lists the values its theme declares, a line a name sorted by
    /// name, `<name>  <default>  <row>`, the row as the theme's source and line.
    public static func values(theme url: URL) throws -> StudioOutput {
        let folder = try themeFolder(url)
        let map = try bakedMap(folder)
        struct Line: Encodable { var name: String, value: ThemeValue, row: String? }
        let lines = map.values.sorted { $0.key < $1.key }.enumerated().map { index, entry in
            // A name is printed raw only when plain; the map is the theme's claim, so a name that is not is its number.
            let name = ThemeValue.isName(entry.key) ? entry.key : "value \(index + 1)"
            return Line(name: name, value: entry.value.value, row: entry.value.row.map { map.shown($0) })
        }
        let text = lines.isEmpty
            ? "values: the theme declares none"
            : lines.map { "\($0.name)  \($0.value.shown)  \($0.row ?? "-")" }.joined(separator: "\n")
        return StudioOutput(text: text, json: try json(lines))
    }

    /// `cozydev-theme value keep`: writes the value `name=value` into the one `cozy.value` call that declares it,
    /// bakes the folder again, and says the row and the old and new default.
    public static func keepValue(theme url: URL, argument: String) throws -> StudioOutput {
        let folder = try themeFolder(url)
        let (name, raw) = try ThemeValue.parse(argument)
        let map = try bakedMap(folder)
        guard let declared = map.values[name] else {
            let names = map.values.keys.filter(ThemeValue.isName).sorted()
            throw StudioError(
                "the theme declares no value \(ThemeValue.printed(name)); its values are \(names.isEmpty ? "none" : names.joined(separator: ", "))")
        }
        let new = try ThemeValue.read(raw, like: declared.value)
        let sources = try Bake.sourceNames(in: folder).map { source in
            (name: source, text: try Bake.readText(try Bake.source(source, in: folder), cap: Bake.Caps.sourceBytes, label: source))
        }
        let changed: (name: String, text: String)
        do {
            changed = try ValueKeep.rewrite(sources: sources, name: name, to: new)
        } catch let error as ThemeValueError {
            throw StudioError("\(error)")
        }
        // The value is baked as a variant first, so a value the theme cannot bake never reaches its source; and should
        // the folder's own bake still fail, the source is given back its old text.
        _ = try theme(folder, values: [name: raw])
        let file = try Bake.source(changed.name, in: folder)
        let old = sources.first { $0.name == changed.name }!.text
        try Data(changed.text.utf8).write(to: file, options: .atomic)
        do {
            _ = try Bake.bake(folder: folder)
        } catch {
            try Data(old.utf8).write(to: file, options: .atomic)
            throw error
        }
        struct Kept: Encodable { var name: String, old: ThemeValue, new: ThemeValue, row: String? }
        let row = declared.row.map { map.shown($0) }
        return StudioOutput(
            text: "\(name)  \(row ?? "-")  \(declared.value.shown) -> \(new.shown)",
            json: try json(Kept(name: name, old: declared.value, new: new, row: row)))
    }

    /// The theme folder a value command names: a folder, not a scene file, since it bakes and rewrites sources.
    private static func themeFolder(_ url: URL) throws -> URL {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw StudioError("\(url.lastPathComponent) is not a theme folder")
        }
        return url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// The folder baked, and the map beside its scene file.
    private static func bakedMap(_ folder: URL) throws -> SourceMap {
        let report = try Bake.bake(folder: folder)
        return try SourceMap.read(forScene: URL(fileURLWithPath: report.outputPath))
    }
}

// MARK: what

extension Studio {
    /// `cozydev-theme what`: with `at`, the things that drew the pixel there at the moment's tick, front to back, each
    /// with the rows of the source that made it; with `row`, the things the map has pass through that row, the items
    /// that show them at the tick and, with `out`, `row.png` with each such item's box outlined; with `rests` (`man` or
    /// `item:<id>`), for each column of the thing's lowest pixels what lies in the row under it, front to back as `at`
    /// gives it; with `pixels` (`man`, `item:<id>` or `carried`), the thing's own pixels as `whatPixels` gives them. With
    /// `moments`, the moment is found among that file's, as `diff` has it. A
    /// row no thing passes through, and a thing not drawn, is exit 1, the row with the nearest rows that do. The tick
    /// is `look`'s: the first at or after `time`, or `tick` outright. When a source changed since the bake the first
    /// line says the rows may have moved. It takes the renderer's hold.
    public static func what(
        scene: URL, moment name: String, size: String?, time: Double?, tick asked: Int? = nil, at: (x: Int, y: Int)?,
        row: (file: String, line: Int)?, rests: String? = nil, pixels: String? = nil, values: [String: String], out: URL?,
        moments: URL? = nil
    ) throws -> StudioOutput {
        guard [at != nil, row != nil, rests != nil, pixels != nil].filter({ $0 }).count == 1 else {
            throw StudioError("what takes exactly one of --at, --row, --rests and --pixels")
        }
        try checkTick(asked, time: time)
        if let moments { try checkMomentsFile(moments) }
        let side = try rests.map(restingSide)
        let subject = try pixels.map(PixelSubject.init)
        let (folder, file, baked) = try theme(scene, values: values)
        let origin = Origin(scenes: [baked])
        let map = try SourceMap.read(forScene: file)
        let changed = map.changedSources(in: folder).map { shownFile($0, map) }
        let resolved = try moment(name, folder: folder, doc: try Shot.doc(file), file: moments)
        let points = try window(size)
        let seconds = Pictures.seconds(of: resolved, time: time)
        let notice = changed.isEmpty
            ? [] : ["\(changed.joined(separator: ", ")) changed since the bake: its rows may have moved, bake again"]
        if let row { try checkRow(row, map: map) }
        var output = try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: resolved.source, size: points, renderer: renderer)
            try advance(run, tick: asked, seconds: seconds)
            if let at { return try whatAt(at, run: run, map: map, notice: notice, changed: changed) }
            if let side { return try whatRests(side, run: run, notice: notice, changed: changed) }
            if let subject { return try whatPixels(subject, run: run, notice: notice, changed: changed) }
            return try whatRow(
                row!, run: run, map: map, notice: notice, changed: changed, moment: resolved.moment, out: out)
        }
        output.origin = origin
        return output
    }

    /// A source's name as a person reads it, by the map's own rule: raw when plain, else "source N" by its place in the
    /// manifest.
    private static func shownFile(_ name: String, _ map: SourceMap) -> String {
        if SourceMap.isPlain(name) { return name }
        return "source \((map.sources.firstIndex { $0.name == name } ?? -1) + 1)"
    }

    private static func checkRow(_ row: (file: String, line: Int), map: SourceMap) throws {
        guard let source = map.sources.first(where: { $0.name == row.file }) else {
            let plain = map.sources.map(\.name).filter { SourceMap.isPlain($0) }
            throw StudioError("\(Printable.quoted(row.file)) is no source of the theme; its sources are \(plain.joined(separator: ", "))")
        }
        guard row.line >= 1, row.line <= source.lines else {
            throw StudioError("\(shownFile(source.name, map)) has \(source.lines) lines, so no line \(row.line)")
        }
    }

    private static func whatAt(
        _ at: (x: Int, y: Int), run: StudioRun, map: SourceMap, notice: [String], changed: [String]
    ) throws -> StudioOutput {
        let things = try Sight.at(x: at.x, y: at.y, run: run)
        struct Line: Encodable {
            var kind: String, name: String, layer: String
            var source: String?, chain: String?, shape: Int?, shapeChain: String?, layerRow: String?, man: String?
        }
        let state = run.ticks.last?.scene
        let lines = things.map { thing -> Line in
            let layerRow = map.shown(chain: map.chain(kind: "layer", name: thing.layer))
            var line = Line(
                kind: thing.kind, name: thing.name, layer: thing.layer, layerRow: layerRow.isEmpty ? nil : layerRow)
            switch thing.kind {
            case "item":
                guard let source = thing.source else { break }
                let kind = run.doc.plates[source] != nil ? "plate" : "flipbook"
                line.source = "\(kind) \(Printable.name(source))"
                line.chain = nonEmpty(map.shown(chain: map.chain(kind: kind, name: source)))
                if let shape = Sight.shape(of: thing, x: at.x, y: at.y, doc: run.doc) {
                    line.shape = shape
                    let chains = map.plateShapes[source] ?? []
                    if chains.indices.contains(shape) { line.shapeChain = nonEmpty(map.shown(chain: chains[shape])) }
                }
            case "man":
                line.man = state?.man.map { manLine($0, map: map) }
            case "layer":
                line.chain = nonEmpty(map.shown(chain: map.chain(kind: "layer", name: thing.name)))
            default: break
            }
            return line
        }
        let head = "(\(at.x), \(at.y)) at \(Check.seconds(Double(run.ticks.last?.tick ?? 0) / StudioRun.perSecond)) s"
        let body = lines.isEmpty
            ? ["nothing drew a pixel there"]
            : lines.map { line -> String in
                var parts = ["\(line.kind) \(Printable.name(line.name))"]
                if let man = line.man { parts.append(man) }
                if let source = line.source { parts.append(source + (line.chain.map { " \($0)" } ?? "")) }
                if let shape = line.shape { parts.append("shape \(shape)" + (line.shapeChain.map { " \($0)" } ?? "")) }
                if line.kind == "layer" {
                    if let chain = line.chain { parts.append(chain) }
                } else {
                    parts.append("layer \(Printable.name(line.layer))" + (line.layerRow.map { " \($0)" } ?? ""))
                }
                return parts.joined(separator: "  ")
            }
        let text = (notice + [head] + body + ["a row is where the thing was made: look at or above it"]).joined(separator: "\n")
        struct Output: Encodable { var changed: [String], at: [Int], things: [Line] }
        return StudioOutput(text: text, json: try json(Output(changed: changed, at: [at.x, at.y], things: lines)))
    }

    private static func nonEmpty(_ text: String) -> String? { text.isEmpty ? nil : text }

    /// The thing `--rests` names: `man`, or `item:` and an item's id.
    private static func restingSide(_ text: String) throws -> SightAtom.Side {
        if text == "man" { return .man }
        let id = text.hasPrefix("item:") ? String(text.dropFirst("item:".count)) : ""
        guard !id.isEmpty, Printable.name(id) == id else {
            throw StudioError("--rests is man or item:<id>, not \(Printable.quoted(text))")
        }
        return .item(id)
    }

    /// Under each column of the thing's lowest pixels, what lies in the row below them, front to back: what a
    /// `rests:<a>:<b>` atom reads, the front-most of them, in one call.
    private static func whatRests(
        _ side: SightAtom.Side, run: StudioRun, notice: [String], changed: [String]
    ) throws -> StudioOutput {
        struct Hit: Encodable { var kind: String, name: String, layer: String }
        struct Column: Encodable { var x: Int, things: [Hit] }
        struct Output: Encodable { var changed: [String], subject: String, row: Int?, under: Int?, columns: [Column] }
        let subject = side == .man ? "man" : "item:\(side.text)"
        let shownSubject = side == .man ? "man" : "item \(Printable.name(side.text))"
        let seconds = Check.seconds(Double(run.ticks.last?.tick ?? 0) / StudioRun.perSecond)
        guard let (row, xs) = SightAtom.lowest(try SightView(run: run).region(side)) else {
            return StudioOutput(
                text: (notice + ["\(shownSubject) is not drawn at \(seconds) s"]).joined(separator: "\n"),
                json: try json(Output(changed: changed, subject: subject, row: nil, under: nil, columns: [])), exit: 1)
        }
        let under = row + 1
        var columns: [Column] = []
        for x in xs {
            let things = under < run.height ? try Sight.at(x: x, y: under, run: run) : []
            columns.append(Column(x: x, things: things.map { Hit(kind: $0.kind, name: $0.name, layer: $0.layer) }))
        }
        let head = "\(shownSubject)'s lowest pixels lie in row \(row) at \(seconds) s; under each, in row \(under), front to back"
        let body = columns.map { column -> String in
            guard under < run.height else { return "  \(column.x)  below the frame" }
            let names = column.things.map { hit in
                hit.kind == "layer"
                    ? "layer \(Printable.name(hit.name))" : "\(hit.kind) \(Printable.name(hit.name)) in \(Printable.name(hit.layer))"
            }
            return "  \(column.x)  " + (names.isEmpty ? "nothing" : names.joined(separator: ", "))
        }
        return StudioOutput(
            text: (notice + [head] + body).joined(separator: "\n"),
            json: try json(Output(changed: changed, subject: subject, row: row, under: under, columns: columns)))
    }

    /// The thing `--pixels` names: `man`, `item:` and an item's id, or `carried`, what he carries.
    enum PixelSubject: Equatable {
        case man, item(String), carried

        init(_ text: String) throws {
            switch text {
            case "man": self = .man
            case "carried": self = .carried
            default:
                let id = text.hasPrefix("item:") ? String(text.dropFirst("item:".count)) : ""
                guard !id.isEmpty, Printable.name(id) == id else {
                    throw StudioError("--pixels is man, item:<id> or carried, not \(Printable.quoted(text))")
                }
                self = .item(id)
            }
        }
    }

    /// The thing's own pixels at the run's last tick, with nothing in front of it or behind it, in the window's
    /// pixels: its box, its colours, lightest and darkest pixel and mean luma (`PixelText.stats`), and its box as a
    /// grid with its legend (`PixelText.grid`) when the box is at most `PixelText.largestBox` a side and of no more
    /// colours than the grid has signs, else the line that says why there is none. An item is drawn again alone
    /// (`StudioRun.itemPixels(id:region:)`) and its colours made straight; `man` is his figure as his overlay draws
    /// it, what he carries laid in it, with the hand point of his pose (`ManHold.hand`, `ManLead.hand`, turned as he
    /// faces), the pixel a carried thing's grip is laid on; `carried` is only the pixels of what he carries in that
    /// figure, named by his state's `carries`. A thing not drawn, and `carried` while he carries nothing, are exit 1.
    private static func whatPixels(
        _ subject: PixelSubject, run: StudioRun, notice: [String], changed: [String]
    ) throws -> StudioOutput {
        struct Point: Encodable { var x: Int, y: Int }
        struct Legend: Encodable { var sign: String, colour: String, alpha: Int, count: Int }
        struct Output: Encodable {
            var changed: [String], subject: String, tick: Int, carries: String?
            var box: PixelRect? = nil, hand: Point? = nil, stats: PixelText.Stats? = nil
            var rows: [String]? = nil, legend: [Legend]? = nil, noGrid: String? = nil
        }
        let tick = run.ticks.last?.tick ?? 0
        let state = run.ticks.last?.scene.man
        let carries = state?.carries
        let on = "tick \(tick) (\(Check.seconds(Double(tick) / StudioRun.perSecond)) s)"
        let name: String
        switch subject {
        case .man: name = "man"
        case .item(let id): name = "item:\(id)"
        case .carried: name = "carried"
        }
        var output = Output(changed: changed, subject: name, tick: tick, carries: carries)
        func refused(_ line: String) throws -> StudioOutput {
            StudioOutput(text: (notice + [line]).joined(separator: "\n"), json: try json(output), exit: 1)
        }

        var head: [String]
        let box: PixelRect
        // The thing's pixels over `box`, straight, a row of the box after another.
        var image: RGBAImage
        switch subject {
        case .item(let id):
            guard let thing = Sight.things(run: run).first(where: { $0.kind == "item" && $0.name == id }) else {
                return try refused("item \(Printable.name(id)) is not drawn on \(on)")
            }
            box = thing.rect
            image = PixelText.straight(try run.itemPixels(id: id, region: box))
            head = ["item \(Printable.name(id)) in \(Printable.name(thing.layer)) on \(on)"]
        case .man, .carried:
            if subject == .carried, carries == nil { return try refused("he carries nothing on \(on)") }
            guard let thing = Sight.things(run: run).first(where: { $0.kind == "man" }),
                let figure = try run.figures().first(where: { $0.label == "man" })
            else { return try refused("he is not drawn on \(on)") }
            // What he carries is laid into his sprite past his own palette's entries (`CarriedSprites.compose`).
            let own = ManPalette.man(elevation: 0, azimuth: 0).count
            let rect = thing.rect
            var pixels = [UInt8](repeating: 0, count: rect.w * rect.h * 4)
            var found: PixelRect?
            for y in rect.y..<rect.maxY {
                for x in rect.x..<rect.maxX {
                    let index = Sight.figureIndex(figure.draw, x: x, y: y)
                    guard index != 0, figure.draw.paletteRGBA.indices.contains(index), subject == .man || index >= own else {
                        continue
                    }
                    let rgba = figure.draw.paletteRGBA[index]
                    let i = 4 * ((y - rect.y) * rect.w + (x - rect.x))
                    pixels[i] = UInt8(rgba >> 24)
                    pixels[i + 1] = UInt8((rgba >> 16) & 255)
                    pixels[i + 2] = UInt8((rgba >> 8) & 255)
                    pixels[i + 3] = UInt8(rgba & 255)
                    let one = PixelRect(x: x, y: y, w: 1, h: 1)
                    if pixels[i + 3] > 0 { found = found.map { $0.union(one) } ?? one }
                }
            }
            image = RGBAImage(width: rect.w, height: rect.h, pixels: pixels)
            if subject == .carried {
                guard let found else { return try refused("what he carries, \(Printable.name(carries!)), is not drawn on \(on)") }
                image = crop(image, from: rect, to: found)
                box = found
                head = ["what he carries, \(Printable.name(carries!)), on \(on)"]
            } else {
                box = rect
                var line = "man on \(on): pose \(Printable.name(state?.pose ?? "-")), frame \(state?.frame ?? 0), facing "
                    + ((state?.facingRight ?? true) ? "right" : "left")
                if let carries { line += ", carries \(Printable.name(carries))" }
                head = [line]
                if let state, let spot = run.manBox() {
                    let hands = state.pose == ManPose.hold.rawValue
                        ? ManHold.hand : state.pose == ManPose.lead.rawValue ? ManLead.hand : []
                    if hands.indices.contains(state.frame) {
                        let hand = state.facingRight ? hands[state.frame] : ManSprites.mirrored(hands[state.frame])
                        output.hand = Point(x: spot.x + hand.x, y: spot.y + hand.y)
                    }
                }
            }
        }
        output.box = box
        head.append("box x \(box.x) y \(box.y), \(box.w) × \(box.h) in the window's pixels")
        if subject == .man {
            head.append(
                output.hand.map {
                    "hand \($0.x),\($0.y): the pixel a carried thing's grip is laid on, as his pose and frame have it"
                } ?? "no hand point: his pose \(Printable.name(state?.pose ?? "-")) holds nothing")
        }
        let whole = PixelRect(x: 0, y: 0, w: box.w, h: box.h)
        var stats = PixelText.stats(image, box: whole)
        func shifted(_ p: PixelText.Stats.Point?) -> PixelText.Stats.Point? {
            p.map { var q = $0; q.x += box.x; q.y += box.y; return q }
        }
        (stats.lightest, stats.darkest) = (shifted(stats.lightest), shifted(stats.darkest))
        output.stats = stats
        var lines = head + PixelText.statsLines(stats)
        if max(box.w, box.h) > PixelText.largestBox {
            output.noGrid = "no grid: the box is over \(PixelText.largestBox) a side; look, and pixels --grid a part of it"
            lines.append(output.noGrid!)
        } else {
            do {
                let (rows, legend) = try PixelText.grid(image, box: whole)
                output.rows = rows
                output.legend = legend.map { Legend(sign: String($0.sign), colour: $0.colour, alpha: $0.alpha, count: $0.count) }
                lines += PixelText.gridLines(rows: rows, legend: legend)
            } catch let error as StudioError {
                output.noGrid = "no grid: \(error.message)"
                lines.append(output.noGrid!)
            }
        }
        return StudioOutput(text: (notice + lines).joined(separator: "\n"), json: try json(output))
    }

    /// The part `to` of an image that covers `from`.
    private static func crop(_ image: RGBAImage, from: PixelRect, to: PixelRect) -> RGBAImage {
        var pixels = [UInt8](repeating: 0, count: to.w * to.h * 4)
        for y in 0..<to.h {
            for x in 0..<to.w {
                let a = 4 * ((to.y - from.y + y) * from.w + (to.x - from.x + x)), b = 4 * (y * to.w + x)
                for c in 0..<4 { pixels[b + c] = image.pixels[a + c] }
            }
        }
        return RGBAImage(width: to.w, height: to.h, pixels: pixels)
    }

    /// The man's line: his pose and place, and what has him (a script, a routine, one of cozydev's own, a moment), each
    /// with its row when the map has one.
    private static func manLine(_ man: ManState, map: SourceMap) -> String {
        var parts = ["pose \(Printable.name(man.pose))"]
        func rows(_ kind: String, _ name: String) -> String {
            let chain = map.shown(chain: map.chain(kind: kind, name: name))
            return chain.isEmpty ? "" : " \(chain)"
        }
        if let place = man.place { parts.append("place \(Printable.name(place))" + rows("place", place)) }
        if let script = man.script { parts.append("script \(Printable.name(script))" + rows("script", script)) }
        // A routine's entry is the director's own name, not a schedule's kind, so the map has no row for it.
        if let routine = man.routine { parts.append("routine \(Printable.name(routine))") }
        if let own = man.own { parts.append("own \(Printable.name(own))") }
        if let moment = man.moment { parts.append("moment \(Printable.name(moment))") }
        return parts.joined(separator: " ")
    }

    private static func whatRow(
        _ row: (file: String, line: Int), run: StudioRun, map: SourceMap, notice: [String], changed: [String],
        moment: Moment, out: URL?
    ) throws -> StudioOutput {
        let shownRow = "\(shownFile(row.file, map)):\(row.line)"
        let keys = map.things(file: row.file, line: row.line)
        struct Output: Encodable {
            var changed: [String], row: String, things: [String], items: [String], nearest: [String], pictures: [Picture]
        }
        func shownKey(_ key: String) -> String {
            let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
            return parts.count == 2 ? "\(Printable.name(parts[0])):\(Printable.name(parts[1]))" : Printable.name(key)
        }
        guard !keys.isEmpty else {
            // The nearest rows of this file that make something, above and below.
            let index = map.sources.firstIndex { $0.name == row.file }!
            let all = (map.things.values.flatMap { $0 } + map.plateShapes.values.flatMap { $0.flatMap { $0 } })
                .filter { $0.file == index }.map(\.line)
            var near: [String] = []
            if let above = all.filter({ $0 < row.line }).max() {
                near.append("\(shownFile(row.file, map)):\(above) above (\(map.things(file: row.file, line: above).map(shownKey).joined(separator: ", ")))")
            }
            if let below = all.filter({ $0 > row.line }).min() {
                near.append("\(shownFile(row.file, map)):\(below) below (\(map.things(file: row.file, line: below).map(shownKey).joined(separator: ", ")))")
            }
            let text = (notice + ["no thing passes through \(shownRow)"]
                + (near.isEmpty ? ["no row of \(shownFile(row.file, map)) makes anything"] : ["the nearest rows that make something: " + near.joined(separator: "; ")]))
                .joined(separator: "\n")
            return StudioOutput(
                text: text, json: try json(Output(changed: changed, row: shownRow, things: [], items: [], nearest: near, pictures: [])),
                exit: 1)
        }
        // The items that show any of the things: a plate or flipbook by the source an item shows, a layer by the layer.
        var shown: [Thing] = []
        for thing in Sight.things(run: run) where thing.kind == "item" {
            let hit = keys.contains { key in
                let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return false }
                switch parts[0] {
                case "plate", "flipbook": return thing.source == parts[1]
                case "layer": return thing.layer == parts[1]
                default: return false
                }
            }
            if hit { shown.append(thing) }
        }
        let items = shown.map { "item \(Printable.name($0.name)) in \(Printable.name($0.layer))" }
        var picture: Picture?
        if let out {
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            let scale = Pictures.overlayScale(try run.frame())
            var raster = try run.frame().magnified(scale)
            var labels: [(String, Int, Int)] = []
            for thing in shown {
                Pictures.outline(&raster, Pictures.scaled(thing.box.clipped(run.width, run.height), scale), SIMD3(90, 230, 120))
                labels.append((Printable.name(thing.name), thing.rect.x * scale, thing.rect.maxY * scale + 1))
            }
            raster = Pictures.labelledOnGround(raster, labels, size: 9)
            let path = out.appendingPathComponent("row.png")
            try raster.write(path)
            let tick = run.ticks.last?.tick ?? 0
            picture = Picture(
                path: path.path, kind: "outline", moment: moment.name, ticks: [tick], hiddenTicks: [], rect: nil,
                scale: scale, staged: moment.start != nil,
                line: "\(shownRow): \(shown.count) item\(shown.count == 1 ? "" : "s") outlined")
        }
        let text = (notice + ["\(shownRow) made " + keys.map(shownKey).joined(separator: ", ")]
            + (items.isEmpty ? ["no item shows any of it at this tick"] : items)
            + (picture.map { ["\($0.path)  \($0.line)"] } ?? [])).joined(separator: "\n")
        return StudioOutput(
            text: text,
            json: try json(Output(changed: changed, row: shownRow, things: keys.map(shownKey), items: items, nearest: [], pictures: picture.map { [$0] } ?? [])),
            pictures: picture.map { [$0] } ?? [])
    }
}
