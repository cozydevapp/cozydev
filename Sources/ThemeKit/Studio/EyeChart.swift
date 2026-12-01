import CozyCore
import Foundation
import SceneEngine

/// The planted faults written out as blind packets of pictures, so that fresh eyes can be tried on them: each case
/// clean and planted, in each kind of picture the studio could give, under names that say neither.
///
/// `write` takes a renderer that its caller holds and never takes the hold itself.
public enum EyeChart {
    /// One planted fault: how it is planted in the planted scene, the part of the frame its pictures show, the seconds
    /// they cover (ticks 1 to `seconds` × 24) and the kinds of picture it is shown in.
    public struct Case {
        /// "uneven-steps", "held-layer", "stepped-blink", "jump" or "stray-change".
        public var name: String
        /// Makes the clean scene faulty. It fails loudly when the doc lacks what it changes, so a plant never changes
        /// nothing in silence.
        public var plant: (inout SceneDoc) -> Void
        public var region: Moment.Region
        public var seconds: Double
        /// Of "sheet", "crops", "crops-small", "path", "slice" and "pair".
        public var kinds: [String]
        /// The item whose centre the path follows, for a case with a moving item.
        var mover: String?
    }

    /// The cases on the planted scene (`Tests/ThemeKitTests/Fixtures/planted`). Its drift dot is at (200, 160) at
    /// tick 0 and goes a pixel a tick to the right, the held dot the same at (200, 200), the blinker stands at
    /// (300, 260) and the rock at (120, 360), the horizon's row, in a 960 × 600 frame.
    public static let cases: [Case] = [
        Case(
            name: "uneven-steps", plant: unevenSteps, region: .rect(fromRight: 768, up: 208, width: 32, height: 20),
            seconds: 0.5, kinds: ["sheet", "crops", "crops-small", "path", "slice"], mover: "drifter"),
        Case(
            name: "held-layer", plant: heldLayer, region: .rect(fromRight: 768, up: 168, width: 32, height: 20),
            seconds: 0.5, kinds: ["sheet", "crops", "slice"]),
        Case(
            name: "stepped-blink", plant: steppedBlink, region: .item("blinker"), seconds: 1,
            kinds: ["sheet", "crops", "slice"]),
        Case(
            name: "jump", plant: jump, region: .rect(fromRight: 768, up: 208, width: 64, height: 20), seconds: 2,
            kinds: ["sheet", "crops", "crops-small", "path", "slice"], mover: "drifter"),
        Case(name: "stray-change", plant: strayChange, region: .item("rock"), seconds: 1, kinds: ["pair"]),
    ]

    public static let question = """
        These pictures show one part of an animated scene over a short time. Each cell or file is one tick, 1/24 s, in order.
        First describe what moves and how.
        Then say whether anything about the motion or the picture looks wrong, and where and when.
        If you see nothing wrong, say "I see nothing wrong".
        """

    // MARK: The plants

    /// The `drift` track's far key 180 scene pixels from its first, not 240: three quarters of a pixel a tick.
    static let unevenSteps: (inout SceneDoc) -> Void = { doc in
        precondition(doc.places["driftTo"] != nil, "uneven-steps: the doc has no place driftTo")
        doc.places["driftTo"]!.x -= 60
    }

    /// The `held` layer looked at every fourth tick, not every tick.
    static let heldLayer: (inout SceneDoc) -> Void = { doc in
        guard let i = doc.layers.firstIndex(where: { $0.name == "held" }) else {
            preconditionFailure("held-layer: the doc has no layer held")
        }
        doc.layers[i].cadence = 4
    }

    /// The blink's flipbook cut to its frames 0, 3, 6 and 9 at 4 a second: the levels 0, 3 and 6.
    static let steppedBlink: (inout SceneDoc) -> Void = { doc in
        guard var book = doc.sprites["blinker"] else { preconditionFailure("stepped-blink: the doc has no flipbook blinker") }
        let play = book.play ?? Array(book.frames.indices)
        book.play = [0, 3, 6, 9].map { play[$0] }
        book.fps = 4
        doc.sprites["blinker"] = book
    }

    /// A key put into the `drift` track at 1 s, 12 scene pixels on from its first, that jumps: the dot stands for a
    /// second and is then 12 pixels on.
    static let jump: (inout SceneDoc) -> Void = { doc in
        guard var track = doc.tracks["drift"], let first = track.keys.first else {
            preconditionFailure("jump: the doc has no track drift with a key")
        }
        track.keys.insert(TrackKey(t: 1, place: first.place, by: TrackOffset(dx: 12, dy: 0), jump: true), at: 1)
        doc.tracks["drift"] = track
    }

    /// The `rock` plate's anchor moved 5 scene pixels.
    static let strayChange: (inout SceneDoc) -> Void = { doc in
        var moved = false
        for l in doc.layers.indices {
            for k in doc.layers[l].items.indices where doc.layers[l].items[k].id == "rock" && doc.layers[l].items[k].anchor != nil {
                doc.layers[l].items[k].anchor!.x += 5
                moved = true
            }
        }
        precondition(moved, "stray-change: the doc has no item rock with an anchor")
    }

    // MARK: The packets

    /// Writes one packet a case, a kind of picture and a planting (clean or planted) under neutral names, and
    /// key.json beside them, which says what each packet is.
    ///
    /// Each packet is a folder `p-<six hex digits>` with the pictures and `QUESTION.md`. `out` is made, and must be
    /// empty if it is there, so that no packet of an earlier chart stands among the new ones. It returns `out`.
    public static func write(scene: URL, out: URL, renderer: SceneRenderer) throws -> URL {
        let file = try Shot.sceneFile(scene)
        let doc = try Shot.doc(file)
        let missing = Self.missing(in: doc)
        guard missing.isEmpty else {
            throw StudioError(
                "the eye chart runs on the planted scene; \(file.lastPathComponent) has no \(missing.joined(separator: ", "))")
        }
        if let there = try? FileManager.default.contentsOfDirectory(atPath: out.path), !there.isEmpty {
            throw StudioError("\(out.path) is not empty: the eye chart writes into an empty folder")
        }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        struct Entry: Encodable { var `case`: String, kind: String, planting: String, ticks: [Int] }
        var key: [String: Entry] = [:]
        for chartCase in cases {
            for planted in [false, true] {
                let made = try pictures(chartCase, file: file, planted: planted, renderer: renderer)
                for kind in chartCase.kinds {
                    guard let files = made.byKind[kind] else {
                        throw StudioError("the eye chart has no picture of the kind \(kind) for \(chartCase.name)")
                    }
                    var name: String
                    repeat {
                        name = String(format: "p-%06x", UInt32.random(in: 0..<0x100_0000))
                    } while key[name] != nil
                    let packet = out.appendingPathComponent(name)
                    try FileManager.default.createDirectory(at: packet, withIntermediateDirectories: true)
                    for (fileName, picture) in files { try picture.write(packet.appendingPathComponent(fileName)) }
                    try Data(question.utf8).write(to: packet.appendingPathComponent("QUESTION.md"))
                    key[name] = Entry(
                        case: chartCase.name, kind: kind, planting: planted ? "planted" : "clean", ticks: made.ticks)
                }
            }
        }
        try Data(try Studio.json(key).utf8).write(to: out.appendingPathComponent("key.json"))
        return out
    }

    /// What the cases change that the doc does not have.
    static func missing(in doc: SceneDoc) -> [String] {
        var missing: [String] = []
        if doc.places["driftTo"] == nil { missing.append("place driftTo") }
        if doc.tracks["drift"]?.keys.isEmpty != false { missing.append("track drift") }
        if !doc.layers.contains(where: { $0.name == "held" }) { missing.append("layer held") }
        if doc.sprites["blinker"].map({ ($0.play?.count ?? $0.frames.count) >= 10 }) != true {
            missing.append("flipbook blinker of 10 frames or more")
        }
        if !doc.layers.contains(where: { $0.items.contains { $0.id == "rock" && $0.anchor != nil } }) {
            missing.append("item rock with an anchor")
        }
        return missing
    }

    /// The moment every case is run in: 13:00 on a day in late October, as the planted tests run it, the world pinned
    /// as a recipe pins it.
    static func moment() throws -> Moment {
        try JSONDecoder().decode(Moment.self, from: Data(#"{"name": "eye", "at": "2026-10-26T13:00"}"#.utf8))
    }

    /// A case's pictures, clean or planted, by kind: each a list of file names and pictures. And the ticks they show.
    static func pictures(
        _ chartCase: Case, file: URL, planted: Bool, renderer: SceneRenderer
    ) throws -> (byKind: [String: [(String, Raster)]], ticks: [Int]) {
        let last = Int((chartCase.seconds * StudioRun.perSecond).rounded())
        if chartCase.kinds == ["pair"] { return (try pair(chartCase, file: file, planted: planted, renderer: renderer), [last]) }

        let run = try StudioRun(
            file: file, source: .recipe(try moment()), renderer: renderer, change: planted ? chartCase.plant : nil)
        let ticks = Pictures.cellTicks(from: 1, to: last, every: nil)
        let wanted = Set(ticks)
        let mover = chartCase.mover.flatMap { id in run.doc.layers.firstIndex { $0.items.contains { $0.id == id } } }
        var rect: PixelRect?
        var crops: [Int: Raster] = [:]
        var rows: [(tick: Int, row: Raster)] = []
        var points: [(tick: Int, x: Int, y: Int)] = []
        while run.ticks.count <= last {
            let tick = try run.advance().tick
            guard tick >= 1 else { continue }
            // The region is fixed at the first tick, so the cells and the slice all show one part of the frame.
            if rect == nil { rect = try Pictures.rect(of: chartCase.region, run: run, last: nil) }
            guard let rect else { continue }
            // Only the region is read on each tick: a whole frame a tick is slow in a debug build.
            let crop = try run.frame(in: rect)
            if wanted.contains(tick) { crops[tick] = crop }
            rows.append((tick, crop.cropped(PixelRect(x: 0, y: rect.h / 2, w: rect.w, h: 1))))
            if let mover, let id = chartCase.mover {
                for state in run.items(layer: mover) where state.item == id {
                    guard let size = Pictures.sourceSize(state.source, doc: run.doc) else { continue }
                    points.append((tick, state.x + size.width / 2, state.y + size.height / 2))
                }
            }
        }
        guard let rect else { throw StudioError("\(chartCase.name): the run gave no tick") }

        var byKind: [String: [(String, Raster)]] = [:]
        let scale = try Pictures.scale(for: rect, columns: 4, rows: (ticks.count + 3) / 4)
        let cells = ticks.map { (tick: $0, picture: crops[$0]!) }
        byKind["sheet"] = [("sheet.png", try Pictures.sheets(cells.map { ($0.tick, $0.picture.magnified(scale)) }, columns: 4)[0])]
        func files(_ scale: Int) throws -> [(String, Raster)] {
            try cells.enumerated().map { k, cell in
                (String(format: "%02d.png", k + 1), try Pictures.sheets([(cell.tick, cell.picture.magnified(scale))], columns: 1)[0])
            }
        }
        byKind["crops"] = try files(scale)
        byKind["crops-small"] = try files(max(scale / 2, 1))
        if chartCase.mover != nil { byKind["path"] = [("path.png", Pictures.path(on: try run.frame(), points: points))] }
        byKind["slice"] = [("slice.png", try Pictures.slice(rows, width: rect.w))]
        return (byKind, ticks)
    }

    /// The stray change's pair: the region at the case's seconds in the clean scene on the left, and on the right in
    /// the planted scene, or for the clean packet in the clean scene again.
    static func pair(
        _ chartCase: Case, file: URL, planted: Bool, renderer: SceneRenderer
    ) throws -> [String: [(String, Raster)]] {
        let before = try StudioRun(file: file, source: .recipe(try moment()), renderer: renderer)
        try before.advance(to: chartCase.seconds)
        let after = try StudioRun(
            file: file, source: .recipe(try moment()), renderer: renderer, change: planted ? chartCase.plant : nil)
        try after.advance(to: chartCase.seconds)
        let rect = try Pictures.rect(of: chartCase.region, run: before, last: nil)
        return ["pair": [("pair.png", try SceneDiff.pair(try before.frame(), try after.frame(), rect: rect).picture)]]
    }
}
