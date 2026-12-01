import CozyCore
import Foundation

/// What a scene uses of one counted cap. For a cap a container, `holder` is the fullest one's name.
public struct CapUse: Equatable, Codable, Sendable {
    /// As the line says it: "shapes", "frames in a flipbook", "colours in a palette", …
    public var name: String
    public var used: Int
    public var cap: Int
    public var holder: String?
    /// A cap on the whole scene (its layers, shapes, places, file), which stops the theme when reached; the others
    /// hold one container each (a palette, a flipbook, a condition), and the next thing can take a new one.
    public var wholeScene: Bool

    public init(name: String, used: Int, cap: Int, holder: String? = nil, wholeScene: Bool = false) {
        self.name = name
        self.used = used
        self.cap = cap
        self.holder = holder
        self.wholeScene = wholeScene
    }

    /// The share of the cap used; 1 at the cap.
    public var share: Double { cap > 0 ? Double(used) / Double(cap) : 0 }

    /// "frames in a flipbook 64 of 128 (wash)"
    public var text: String { "\(name) \(used) of \(cap)" + (holder.map { " (\($0))" } ?? "") }
}

/// How near a scene stands to the caps the reader holds it to. Every cap is read from `SceneDocReader.Caps`.
public enum CapUses {
    /// The fullest container so far of a cap a container, by name; the first of equals, by name, wins.
    private struct Fullest {
        var used = 0
        var holder: String?

        mutating func see(_ count: Int, _ name: @autoclosure () -> String) {
            if count > used {
                used = count
                holder = name()
            }
        }
    }

    /// Every counted cap of `SceneDocReader.Caps`, in the reader's order: the 39 that count something in the doc.
    /// The rest of its names are ranges, shares of the time, speeds and seconds.
    public static func of(_ doc: SceneDoc, fileBytes: Int) -> [CapUse] {
        typealias Caps = SceneDocReader.Caps
        var colours = Fullest(), stops = Fullest(), plateSide = Fullest(), shapesInPlate = Fullest()
        var points = Fullest(), frameSide = Fullest(), framesIn = Fullest(), played = Fullest()
        var shapesInFrame = Fullest(), trackKeys = Fullest(), wayKeys = Fullest(), steps = Fullest()
        var shown = Fullest(), scriptSchedules = Fullest(), carryNames = Fullest(), itemsIn = Fullest()
        var lights = Fullest(), rainLands = Fullest(), variants = Fullest(), mixStops = Fullest()
        var mixPlaces = Fullest(), aloft = Fullest()
        var shapes = 0, frames = 0, items = 0

        stops.see(doc.rim.count, "rim")
        for name in doc.palettes.keys.sorted() {
            let palette = doc.palettes[name]!
            stops.see(palette.stops.count, name)
            for stop in palette.stops { colours.see(stop.colors.count, name) }
        }
        func seePoints(_ list: [Shape], in name: String) {
            for shape in list { if case .poly(let corners) = shape.geometry { points.see(corners.count, name) } }
        }
        for name in doc.plates.keys.sorted() {
            let plate = doc.plates[name]!
            shapes += plate.shapes.count
            plateSide.see(max(plate.width, plate.height), name)
            shapesInPlate.see(plate.shapes.count, name)
            seePoints(plate.shapes, in: name)
        }
        for name in doc.sprites.keys.sorted() {
            let book = doc.sprites[name]!
            frames += book.frames.count
            frameSide.see(max(book.width, book.height), name)
            framesIn.see(book.frames.count, name)
            played.see(book.play?.count ?? 0, name)
            for frame in book.frames {
                shapes += frame.count
                shapesInFrame.see(frame.count, name)
                seePoints(frame, in: name)
            }
        }
        for name in doc.tracks.keys.sorted() { trackKeys.see(doc.tracks[name]!.keys.count, name) }
        for edge in doc.paths {
            for way in [edge.ways?.from, edge.ways?.to].compactMap({ $0 }) {
                wayKeys.see(max(way.out.count, way.into?.count ?? 0), "\(edge.from) to \(edge.to)")
            }
        }
        for name in doc.scripts.keys.sorted() {
            let script = doc.scripts[name]!
            steps.see(script.steps.count, name)
            scriptSchedules.see(script.schedules.count, name)
            for step in script.steps {
                shown.see(max(step.show.count, step.hide.count), name)
                if case .things(let names)? = step.carry { carryNames.see(names.count, name) }
            }
        }
        for layer in doc.layers {
            items += layer.items.count
            itemsIn.see(layer.items.count, layer.name)
            switch layer.params {
            case .lights(let params)?: lights.see(params.lights.count, layer.name)
            case .weather(let params)?: rainLands.see(params.lands?.count ?? 0, layer.name)
            default: break
            }
            for item in layer.items {
                aloft.see(item.tracks?.count ?? 0, item.id)
                guard let mix = item.variants else { continue }
                variants.see(mix.sprites.count, item.id)
                mixStops.see(mix.stops.count, item.id)
                mixPlaces.see(max(mix.places?.count ?? 0, mix.mirror?.count ?? 0), item.id)
            }
        }

        func use(_ name: String, _ used: Int, _ cap: Int) -> CapUse {
            CapUse(name: name, used: used, cap: cap, wholeScene: true)
        }
        func use(_ name: String, _ fullest: Fullest, _ cap: Int) -> CapUse {
            CapUse(name: name, used: fullest.used, cap: cap, holder: fullest.used > 0 ? fullest.holder : nil)
        }
        return [
            use("file bytes", fileBytes, Caps.fileBytes),
            use("layers", doc.layers.count, Caps.layers),
            use("palettes", doc.palettes.count, Caps.palettes),
            use("colours in a palette", colours, Caps.colors),
            use("stops in a palette", stops, Caps.paletteStops),
            use("plates", doc.plates.count, Caps.plates),
            use("plate side", plateSide, Caps.plateSide),
            use("shapes in a plate", shapesInPlate, Caps.shapesPerPlate),
            use("shapes", shapes, Caps.shapes),
            use("points in a polygon", points, Caps.polygonPoints),
            use("flipbooks", doc.sprites.count, Caps.sprites),
            use("flipbook side", frameSide, Caps.frameSide),
            use("frames in a flipbook", framesIn, Caps.framesPerFlipbook),
            use("frames a flipbook plays", played, Caps.playPerFlipbook),
            use("shapes in a frame", shapesInFrame, Caps.shapesPerFrame),
            use("frames", frames, Caps.frames),
            use("places", doc.places.count, Caps.places),
            use("lights in a layer", lights, Caps.lights),
            use("paths", doc.paths.count, Caps.paths),
            use("tracks", doc.tracks.count, Caps.tracks),
            use("keys in a track", trackKeys, Caps.trackKeys),
            use("keys in a way", wayKeys, Caps.wayKeys),
            use("schedules", doc.schedules.count, Caps.schedules),
            use("routine entries", doc.routine.count, Caps.routine),
            use("scripts", doc.scripts.count, Caps.scripts),
            use("steps in a script", steps, Caps.scriptSteps),
            use("flipbooks in a variant mix", variants, Caps.variants),
            use("stops in a variant mix", mixStops, Caps.mixStops),
            use("places in a variant mix", mixPlaces, Caps.mixPlaces),
            use("items in a layer", itemsIn, Caps.itemsPerLayer),
            use("items", items, Caps.items),
            use("inputs", doc.inputs.count, Caps.inputs),
            use("ids in a step's show or hide", shown, Caps.shown),
            use("schedules in a script", scriptSchedules, Caps.scriptSchedules),
            CapUse(name: "atoms in a condition", used: atoms(in: doc), cap: Caps.atoms),
            use("rain lands in a layer", rainLands, Caps.rainLands),
            use("carried things", doc.carried.count, Caps.carried),
            use("names in a carry", carryNames, Caps.carryNames),
            use("tracks aloft", aloft, Caps.aloft),
        ]
    }

    /// The most atoms any condition of the doc lists: a condition is an object with an `all` list, wherever it stands.
    private static func atoms(in doc: SceneDoc) -> Int {
        guard let data = try? JSONEncoder().encode(doc), let tree = try? JSONSerialization.jsonObject(with: data)
        else { return 0 }
        func most(_ value: Any) -> Int {
            if let object = value as? [String: Any] {
                let own = (object["all"] as? [Any])?.count ?? 0
                return object.values.reduce(own) { max($0, most($1)) }
            }
            if let list = value as? [Any] { return list.reduce(0) { max($0, most($1)) } }
            return 0
        }
        return most(tree)
    }

    /// Those at `share` of their cap or more: the whole scene's caps first, then the containers', each the fullest
    /// first; at an equal share, the reader's order.
    public static func near(_ uses: [CapUse], share: Double = 0.9) -> [CapUse] {
        uses.enumerated().filter { $0.element.share >= share }
            .sorted { a, b in
                if a.element.wholeScene != b.element.wholeScene { return a.element.wholeScene }
                return a.element.share != b.element.share ? a.element.share > b.element.share : a.offset < b.offset
            }
            .map(\.element)
    }

    /// "caps: shapes 15843 of 16384, frames in a flipbook 64 of 128 (wash), …": those near, at most `most` of them,
    /// and then "and <n> more (check lists all)"; nil when none is near.
    public static func line(_ uses: [CapUse], most: Int = 6) -> String? {
        let close = near(uses)
        guard !close.isEmpty else { return nil }
        var parts = close.prefix(most).map(\.text)
        if close.count > most { parts.append("and \(close.count - most) more (check lists all)") }
        return "caps: " + parts.joined(separator: ", ")
    }

    /// The largest flipbooks by the bytes they take in the file, largest first. The text a bake writes puts a flipbook's
    /// header on a line of its own, its shapes a line each, and the next flipbook's header after them.
    public static func largestBooks(in scene: Data, count: Int = 3) -> [(name: String, bytes: Int)] {
        let newline = UInt8(ascii: "\n")
        let lines = scene.split(separator: newline, omittingEmptySubsequences: false)
        guard let open = lines.firstIndex(where: { $0.suffix(11).elementsEqual(Array(#""sprites":{"#.utf8)) }) else {
            return []
        }
        let header = Array(#"":{"palette":"#.utf8)
        let close = Array(#"}},""#.utf8)
        func headerName(_ line: Data.SubSequence) -> String? {
            guard line.first == UInt8(ascii: "\"") else { return nil }
            let bytes = Array(line)
            guard bytes.count > header.count, let at = (1...(bytes.count - header.count)).first(where: {
                bytes[$0...].starts(with: header) && bytes[$0 - 1] != UInt8(ascii: "\\")
            }) else { return nil }
            return try? JSONDecoder().decode(String.self, from: Data(bytes[0...at]))
        }
        var books: [(name: String, bytes: Int)] = []
        var current: (name: String, bytes: Int)?
        for line in lines[(open + 1)...] {
            if let name = headerName(line) {
                if let current { books.append(current) }
                current = (name, 0)
            }
            guard current != nil else { continue }
            let bytes = Array(line)
            if let end = (0..<max(0, bytes.count - close.count + 1)).first(where: { bytes[$0...].starts(with: close) }) {
                current!.bytes += end + 1
                books.append(current!)
                current = nil
                break
            }
            current!.bytes += line.count + 1
        }
        if let current { books.append(current) }
        return books.enumerated()
            .sorted { $0.element.bytes != $1.element.bytes ? $0.element.bytes > $1.element.bytes : $0.offset < $1.offset }
            .prefix(count).map(\.element)
    }
}
