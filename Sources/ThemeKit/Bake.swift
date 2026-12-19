import CozyCore
import Foundation

/// What a bake wrote and what it spent.
public struct BakeReport: Sendable {
    public var outputPath: String
    public var ticks: Int
    public var heapPeak: Int
    public var bytes: Int
    /// What the doc uses of each counted cap the reader holds it to; `CapUses.line` says those near.
    public var caps: [CapUse]
    /// A glyph theme's densities the file holds, and those its source lists; empty for a scene.
    public var densities: [Double] = []
    public var listed: [Double] = []
    /// A glyph bake's runs, made or fetched from the run cache, in the order it asked for them; empty for a scene.
    public var runs: [RunUse] = []
}

public enum BakeError: Error {
    /// The folder, its manifest or a source it names is missing, too large or not allowed.
    case manifest(String)
    /// The theme's JavaScript failed in the sandbox.
    case script(JSSandboxError)
    /// The reader refused what generate returned; nothing was written.
    case doc([SceneDocError])
    /// A glyph theme (format 2) that cannot be baked: the line says why.
    case glyphs(String)
}

/// Turns a theme folder into its scene file: runs the theme's JavaScript once in a locked QuickJS-ng and
/// writes what generate returned, if the reader takes it. The app only ever reads the result.
public enum Bake {
    public enum Caps {
        /// The manifest and each source are checked against these before they are read [mitt].
        public static let manifestBytes = 64 << 10
        public static let sourceBytes = 4 << 20
    }

    /// The theme library, cozy.js from ThemeKit's resources, run before the theme's own sources; nil when
    /// the resource cannot be read, which the bake reports. Before it, one line gives it the man's grid,
    /// `SceneGrid.manScale`, as `COZY_MAN_GRID`, so cozy.js checks places as the reader does and the number
    /// lives in one place, and his hands and eyes in every pose as `COZY_MAN_POINTS` (`manPoints`), which cozy.manPoint
    /// reads, the heights his frames are drawn for as `COZY_REACH` (`ManReach`), which `cozy.reach` gives, and his frames
    /// by heading and lean and `ski`'s other frames as `COZY_HEADINGS` (`headings`), which `cozy.headings` and
    /// `cozy.skiFrame` give.
    static let library: [(name: String, source: String)]? = {
        guard let url = Bundle.module.url(forResource: "cozy", withExtension: "js"),
            let source = try? String(contentsOf: url, encoding: .utf8)
        else { return nil }
        // And the man's walking pace, Walker.walkSpeed, his pixels a second, as `COZY_WALK_SPEED`, so a theme that
        // times things by his walks (Lighthouse's surf) takes the engine's own number.
        let constant = constantScript
        let grid = constant("COZY_MAN_GRID", "\(SceneGrid.manScale)") + "\n"
            + constant("COZY_WALK_SPEED", "\(Walker.walkSpeed)") + "\n"
            + constant("COZY_MAN_POINTS", manPoints) + "\n"
            + constant(
                "COZY_REACH",
                "{teaRail: \(ManReach.teaRail), starRail: \(ManReach.starRail), teaTable: \(ManReach.teaTable)}") + "\n"
            + constant("COZY_HEADINGS", headings)
        return [(name: "grid.js", source: grid), (name: "cozy.js", source: source)]
    }()

    /// A script that gives the library a frozen global.
    static func constantScript(_ name: String, _ value: String) -> String {
        "Object.defineProperty(globalThis, \"\(name)\", {value: \(value), writable: false, enumerable: false, configurable: false});"
    }

    /// The man's hands and eyes in every frame of every pose, from his baked sheet, as a JavaScript object
    /// `{<pose>: [{front: [x, y], back: [x, y], eyes: [x, y]}, ...]}` in pixels of his box facing right, so a theme
    /// holds its props where he holds them (cozy.manPoint). A frame leaves out a point it does not have.
    static var manPoints: String {
        let poses = ManPose.allCases.map { pose in
            let frames = ManSprites.frames(pose).map { frame in
                var points: [String] = []
                for hand in ManHand.allCases {
                    if let p = frame.hands[hand] { points.append("\(hand.rawValue): [\(p.x), \(p.y)]") }
                }
                if let p = frame.eyes { points.append("eyes: [\(p.x), \(p.y)]") }
                return "{" + points.joined(separator: ", ") + "}"
            }
            return "\(pose.rawValue): [" + frames.joined(separator: ", ") + "]"
        }
        return "{" + poses.joined(separator: ", ") + "}"
    }

    /// Every pose's frames by heading and lean (`ManHeadings`), and `ski`'s frames outside its table with the lift
    /// rod's top (`ManSki`), and `skiCarry`'s, `skiBack`'s, `hold`'s and `lead`'s named frames (`ManSkiCarry`,
    /// `ManSkiBack`, `ManHold`, `ManLead`), as a JavaScript object `{table: {<pose>: [{frame, heading, lean}, ...]},
    /// skiFrame: {tuck, air, ..., rodTop: {x, y}}, skiCarryFrame: {walk, ...}, skiBackFrame: {walk, ...}, holdFrame:
    /// {walk, stand, turn}, leadFrame: {walk, stand, turn}}`.
    static var headings: String {
        let poses = ManPose.allCases.map { pose in
            let rows = ManHeadings.table(pose).map { "{frame: \($0.frame), heading: \($0.heading), lean: \($0.lean)}" }
            return "\(pose.rawValue): [" + rows.joined(separator: ", ") + "]"
        }
        let frames = ManSki.named.map { "\($0.name): \($0.frame)" }
            + ["rodTop: {x: \(ManSki.rodTop.x), y: \(ManSki.rodTop.y)}"]
        func named(_ frames: [(name: String, frame: Int)]) -> String {
            "{" + frames.map { "\($0.name): \($0.frame)" }.joined(separator: ", ") + "}"
        }
        return "{table: {" + poses.joined(separator: ", ") + "}, skiFrame: {" + frames.joined(separator: ", ")
            + "}, skiCarryFrame: " + named(ManSkiCarry.named) + ", skiBackFrame: " + named(ManSkiBack.named)
            + ", holdFrame: " + named(ManHold.named)
            + ", leadFrame: " + named(ManLead.named) + "}"
    }

    /// Reads <folder>/manifest.json {"name", "sources": [...]}, runs the library then the sources, calls generate({seed: 1}),
    /// lays its result out as cozy.text does (compact JSON, each object of a list and each entry of a map of objects on
    /// a line of its own), reads that text with SceneDocReader and writes it to <folder>/<name>.scene.json. `budget` is
    /// the default one (`JSBudget()`) except in tests and cozydev-theme's own `--seconds`. A folder whose manifest's
    /// kind is "glyphs" is baked by `GlyphBake` instead, with `JSBudget.glyphs` unless a budget is given, in the
    /// `densities` named (every one its source lists for nil) and those `shown` gives each form's views, in the
    /// `forms` named (every one its source declares for nil); a scene takes none.
    public static func bake(
        folder: URL, budget: JSBudget? = nil, values: [String: String] = [:], out: URL? = nil,
        densities: [Double]? = nil, forms: [GlyphForm]? = nil, shown: GlyphBake.Shown? = nil
    ) throws -> BakeReport {
        guard let library else { throw BakeError.manifest("ThemeKit's cozy.js is missing from its resources") }
        let folder = folder.standardizedFileURL.resolvingSymlinksInPath()
        let manifest = try readManifest(in: folder)
        if manifest.kind == Manifest.glyphs {
            return try GlyphBake.bake(
                folder: folder, budget: budget ?? .glyphs, values: values, out: out, densities: densities, forms: forms,
                shown: shown)
        }
        let budget = budget ?? JSBudget()
        try checkValues(values, out: out, folder: folder)
        let read = try manifest.sources.map { name in
            (name: name, bytes: try readData(try source(name, in: folder), cap: Caps.sourceBytes, label: name))
        }
        let sources = try read.map { (name: $0.name, source: try utf8($0.bytes, label: $0.name)) }
        let overrides = try JSONSerialization.data(withJSONObject: values.sorted { $0.key < $1.key }.map { [$0.key, $0.value] })
        let given = (name: "values.js", source: constantScript("COZY_VALUES", String(decoding: overrides, as: UTF8.self)))

        let result: (json: String, ticks: Int, heapPeak: Int, also: String?, bytes: [Data])
        do {
            result = try JSSandbox(budget: budget).run(
                scripts: [library[0], given, library[1]] + sources, call: "generate", argument: #"{"seed": 1}"#,
                layout: "cozy.text", also: "cozy.rows")
        } catch let error as JSSandboxError {
            throw BakeError.script(error)
        }

        let unread = SourceMap.unread(rows: result.also ?? "")
        if let first = unread.sorted().first {
            let declared = (try? SourceMap.declaredNames(rows: result.also ?? "")) ?? []
            throw BakeError.manifest(
                "no cozy.value call reads \(ThemeValue.printed(first)); the theme's values are "
                    + (declared.isEmpty ? "none" : declared.joined(separator: ", ")))
        }
        let data = Data((result.json + "\n").utf8)
        let doc: SceneDoc
        switch SceneDocReader.read(data) {
        case .failure(let errors): throw BakeError.doc(errors.errors)
        case .success(let read): doc = read
        }
        let map = try SourceMap.baked(rows: result.also ?? "", scene: data, sources: read)
        let output = out ?? folder.appendingPathComponent("\(manifest.name).scene.json")
        let mapOutput = SourceMap.url(forScene: output)
        do {
            try data.write(to: output, options: .atomic)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(map).write(to: mapOutput, options: .atomic)
        } catch {
            throw BakeError.manifest("cannot write \(output.path) and its map: \(error.localizedDescription)")
        }
        return BakeReport(outputPath: output.path, ticks: result.ticks, heapPeak: result.heapPeak, bytes: data.count,
            caps: CapUses.of(doc, fileBytes: data.count))
    }

    /// The scene file a bake of the folder writes, by the name in its manifest: <folder>/<name>.scene.json, or for a
    /// glyph theme <folder>/<name>.scene.bin.
    public static func sceneFile(in folder: URL) throws -> URL {
        let manifest = try readManifest(in: folder)
        return folder.appendingPathComponent("\(manifest.name).scene.\(manifest.kind == Manifest.glyphs ? "bin" : "json")")
    }

    /// A bake with values writes a variant, never the theme's own scene file: its file is named and lies outside.
    static func checkValues(_ values: [String: String], out: URL?, folder: URL) throws {
        guard !values.isEmpty else { return }
        guard let out else { throw BakeError.manifest("a bake with values needs --out, a file outside the theme folder") }
        let parent = out.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        guard parent.path != folder.path, !parent.path.hasPrefix(folder.path + "/") else {
            throw BakeError.manifest("a bake with values writes outside the theme folder, not to \(out.path)")
        }
        try checkValueNames(values)
    }

    static func checkValueNames(_ values: [String: String]) throws {
        for name in values.keys where !ThemeValue.isName(name) {
            throw BakeError.manifest("\(ThemeValue.printed(name)) is not a value's name: letters, digits, - _ and ., at most 64")
        }
    }

    /// A manifest: its name, its sources, and its kind, absent for a scene (format 1) or "glyphs" for a glyph theme.
    struct Manifest: Decodable {
        static let glyphs = "glyphs"
        var name: String
        var sources: [String]
        var kind: String?
    }

    /// The sources the folder's manifest names, in its order.
    static func sourceNames(in folder: URL) throws -> [String] {
        try readManifest(in: folder).sources
    }

    static func readManifest(in folder: URL) throws -> Manifest {
        let url = folder.appendingPathComponent("manifest.json")
        let text = try readText(url, cap: Caps.manifestBytes, label: "manifest.json")
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: Data(text.utf8))
        } catch {
            throw BakeError.manifest("manifest.json is not {\"name\": \"…\", \"sources\": [\"…\", …]}: \(error)")
        }
        // The name becomes a file name in the folder.
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-_")
        guard !manifest.name.isEmpty, manifest.name.unicodeScalars.allSatisfy(allowed.contains) else {
            throw BakeError.manifest("manifest.json's name \"\(manifest.name)\" should be lower-case letters, digits, - and _")
        }
        guard !manifest.sources.isEmpty else { throw BakeError.manifest("manifest.json names no sources") }
        if let kind = manifest.kind, kind != Manifest.glyphs {
            throw BakeError.glyphs("manifest.json's kind \"\(kind)\" is not one cozydev has: leave it out, or \"glyphs\"")
        }
        return manifest
    }

    /// The source `name` in `folder`: a relative path that stays inside the folder once links are followed.
    static func source(_ name: String, in folder: URL) throws -> URL {
        let parts = name.split(separator: "/", omittingEmptySubsequences: false)
        guard !name.isEmpty, !name.hasPrefix("/"), !parts.contains(".."), !parts.contains("") else {
            throw BakeError.manifest("the source \"\(name)\" should be a path inside the theme folder")
        }
        let url = folder.appendingPathComponent(name).resolvingSymlinksInPath()
        guard url.path.hasPrefix(folder.path + "/") else {
            throw BakeError.manifest("the source \"\(name)\" leads outside the theme folder")
        }
        return url
    }

    /// The UTF-8 text of a regular file, refused unread when it is larger than `cap`.
    static func readText(_ url: URL, cap: Int, label: String) throws -> String {
        try utf8(try readData(url, cap: cap, label: label), label: label)
    }

    /// The bytes of a regular file, refused unread when it is larger than `cap`.
    static func readData(_ url: URL, cap: Int, label: String) throws -> Data {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard let values, values.isRegularFile == true, let size = values.fileSize else {
            throw BakeError.manifest("\(label) is missing or not a file")
        }
        guard size <= cap else { throw BakeError.manifest("\(label) is \(size) bytes, at most \(cap)") }
        guard let data = try? Data(contentsOf: url) else { throw BakeError.manifest("\(label) cannot be read as UTF-8") }
        return data
    }

    static func utf8(_ data: Data, label: String) throws -> String {
        guard let text = String(data: data, encoding: .utf8) else { throw BakeError.manifest("\(label) cannot be read as UTF-8") }
        return text
    }
}

extension Bake {
    /// A failed bake as `cozydev-theme` says it, one line a problem, each starting "bake: ".
    public static func messages(for error: Error, budget: JSBudget) -> [String] {
        func said(_ text: String) -> [String] { SaidLines.of(text, each: "bake: ") }
        switch error {
        case BakeError.manifest(let message):
            return said(message)
        case BakeError.script(let error):
            switch error {
            case .budget(let ticks): return said("the theme ran past its budget of \(ticks) ticks")
            case .time(let seconds): return said("the theme ran past its \(shown(seconds)) s")
            case .memory: return said("the theme ran past its heap of \(budget.heapBytes) bytes")
            case .exception(let message): return said(message)
            case .notAnObject: return said("generate did not return an object")
            }
        case BakeError.glyphs(let message):
            return said(message)
        case BakeError.doc(let errors):
            return said(errors.map { "\($0.path.isEmpty ? "(the file)" : $0.path): \($0.message)" }.joined(separator: "\n"))
                + said("\(errors.count) error\(errors.count == 1 ? "" : "s"), nothing written")
        default:
            return said("\(error)")
        }
    }

    /// Seconds as a person writes them: 30, or 0.5, whatever the locale.
    static func shown(_ seconds: Double) -> String {
        seconds == seconds.rounded() && abs(seconds) < 1e15 ? String(Int(seconds)) : String(seconds)
    }
}
