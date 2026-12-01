import Foundation
import Testing
@testable import CozyCore

// Every test starts from minimal.scene.json and changes one thing in it, by a JSON path like the
// reader's own ("layers[2].items[0].plate"), so each rule is seen failing alone. Values are written
// as JSON text and parsed when the test runs: nested Swift literals of mixed types would make the
// type checker crawl.

private let minimalData: Data = {
    let url = Bundle.module.resourceURL!.appendingPathComponent("minimal.scene.json")
    return try! Data(contentsOf: url)
}()

/// A JSON value from its text.
func j(_ text: String) -> Any {
    try! JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)
}

/// A JSON array of the given values. It returns Any, and an array passed alone is wrapped as Any first:
/// Swift forwards a lone `[Any]` argument to `Any...` as the whole list, which would flatten it.
private func list(_ items: Any...) -> Any { items }

/// The minimal doc as a JSON tree. Setting a path to nil removes it; setting the index one past an
/// array's end appends.
struct Doc {
    private var root: Any = try! JSONSerialization.jsonObject(with: minimalData)

    private enum Step { case key(String), index(Int) }

    subscript(path: String) -> Any? {
        get { Doc.get(root, Doc.steps(path)[...]) }
        set { root = Doc.set(root, Doc.steps(path)[...], newValue) }
    }

    var data: Data { try! JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]) }

    /// The text with each placeholder number replaced by a literal JSONSerialization cannot write.
    func data(replacing literals: [String: String]) -> Data {
        var text = String(decoding: data, as: UTF8.self)
        for (placeholder, literal) in literals {
            text = text.replacingOccurrences(of: placeholder, with: literal)
        }
        return Data(text.utf8)
    }

    var errors: [SceneDocError] { errorsOf(data) }

    var doc: SceneDoc? { try? SceneDocReader.read(data).get() }

    private static func steps(_ path: String) -> [Step] {
        var steps: [Step] = []
        for part in path.split(separator: ".") {
            var rest = Substring(part)
            let key = rest.prefix { $0 != "[" }
            if !key.isEmpty { steps.append(.key(String(key))) }
            rest = rest.dropFirst(key.count)
            while let close = rest.firstIndex(of: "]") {
                let digits = rest[rest.index(after: rest.startIndex)..<close]
                steps.append(.index(Int(digits)!))
                rest = rest[rest.index(after: close)...]
            }
        }
        return steps
    }

    private static func get(_ node: Any, _ steps: ArraySlice<Step>) -> Any? {
        guard let step = steps.first else { return node }
        switch step {
        case .key(let key):
            guard let object = node as? [String: Any], let value = object[key] else { return nil }
            return get(value, steps.dropFirst())
        case .index(let index):
            guard let array = node as? [Any], index < array.count else { return nil }
            return get(array[index], steps.dropFirst())
        }
    }

    private static func set(_ node: Any, _ steps: ArraySlice<Step>, _ value: Any?) -> Any {
        let rest = steps.dropFirst()
        switch steps.first! {
        case .key(let key):
            var object = node as! [String: Any]
            if rest.isEmpty {
                object[key] = value
            } else {
                let child: Any = object[key] ?? [String: Any]()
                object[key] = set(child, rest, value)
            }
            return object
        case .index(let index):
            var array = node as! [Any]
            if !rest.isEmpty {
                array[index] = set(array[index], rest, value)
            } else if let value {
                if index == array.count { array.append(value) } else { array[index] = value }
            } else {
                array.remove(at: index)
            }
            return array
        }
    }
}

func errorsOf(_ data: Data) -> [SceneDocError] {
    switch SceneDocReader.read(data) {
    case .success: return []
    case .failure(let failure): return failure.errors
    }
}

func changed(_ base: Doc = Doc(), _ edit: (inout Doc) -> Void) -> Doc {
    var doc = base
    edit(&doc)
    return doc
}

/// Exactly one error, at `path`.
private func expectOne(_ doc: Doc, at path: String, sourceLocation: SourceLocation = #_sourceLocation) {
    let errors = doc.errors
    let paths: [String] = errors.map(\.path)
    #expect(paths == [path], "\(errors)", sourceLocation: sourceLocation)
}

/// Exactly one error, at `path`, saying `message`.
private func expectOne(
    _ doc: Doc, at path: String, saying message: String, sourceLocation: SourceLocation = #_sourceLocation
) {
    let errors = doc.errors
    let paths: [String] = errors.map(\.path)
    #expect(paths == [path], "\(errors)", sourceLocation: sourceLocation)
    #expect(errors.first?.message == message, sourceLocation: sourceLocation)
}

private func expectPasses(_ doc: Doc, sourceLocation: SourceLocation = #_sourceLocation) {
    let errors = doc.errors
    #expect(errors.isEmpty, "\(errors)", sourceLocation: sourceLocation)
}

private func numbers(_ values: [Double]) -> String {
    values.map { (value: Double) -> String in String(value) }.joined(separator: ", ")
}

private func box(_ x: Double = 0, _ y: Double = 0, _ w: Double = 10, _ h: Double = 10, ink: Int = 1) -> Any {
    j(##"{"kind": "box", "ink": \##(ink), "x": \##(x), "y": \##(y), "w": \##(w), "h": \##(h)}"##)
}

private func poly(_ points: [[Double]]) -> Any {
    let text = points.map { (point: [Double]) -> String in "[" + numbers(point) + "]" }.joined(separator: ", ")
    return j(##"{"kind": "poly", "ink": 1, "points": [\##(text)]}"##)
}

private func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, width: Double) -> Any {
    j(##"{"kind": "line", "ink": 1, "x0": \##(x0), "y0": \##(y0), "x1": \##(x1), "y1": \##(y1), "width": \##(width)}"##)
}

private func screen(pitch: Double = 4) -> Any {
    j(##"{"pitch": \##(pitch), "angle": 0, "level": 0.5}"##)
}

func flipbook(frames: [Any]? = nil, width: Int = 10, height: Int = 10) -> Any {
    var book: [String: Any] = [:]
    book["palette"] = "land"
    book["width"] = width
    book["height"] = height
    if let frames { book["frames"] = frames } else { book["frames"] = list(list(box())) }
    book["fps"] = 6
    return book
}

private func schedule(_ kind: String, seconds: Double = 60, windAtLeast: Double? = nil) -> Any {
    let when = windAtLeast.map { (wind: Double) -> String in ##"{"windAtLeast": \##(wind)}"## } ?? "{}"
    return j(
        ##"{"kind": "\##(kind)", "salt": 50, "slotSeconds": 3600, "chance": 1, "seconds": \##(seconds), "when": \##(when)}"##
    )
}

private func track(loop: Double, _ keys: String) -> Any {
    j(##"{"loop": \##(loop), "keys": \##(keys)}"##)
}

/// The minimal doc with flipbooks "a" and "b", places "spot" and "reef" from the left, and a sprites
/// layer "sea" (layers[4]) whose one item shows "a" at "spot".
func withSprites() -> Doc {
    changed {
        $0["sprites.a"] = flipbook()
        $0["sprites.b"] = flipbook()
        $0["places.spot"] = j(##"{"x": 200, "y": 0}"##)
        $0["places.reef"] = j(##"{"x": 220, "y": 0}"##)
        $0["layers[4]"] = j(
            ##"{"name": "sea", "kind": "sprites", "cadence": 1, "items": [{"id": "fish", "sprite": "a", "at": "spot"}]}"##)
    }
}

private func variantsItem() -> Any {
    j(
        ##"""
        {"id": "breakers", "variants": {"sprites": ["a", "b"],
          "stops": [{"wind": 9, "weights": [1, 0], "none": 0}, {"wind": 20, "weights": [0, 1], "none": 0}],
          "slotSeconds": 2.5, "salt": 3, "places": ["spot"]}}
        """##)
}

/// A cap: the doc at it reads, the doc past it gives an error at `path` (exactly that one error when
/// `alone`).
struct CapCase: Sendable, CustomTestStringConvertible {
    let name: String
    let path: String
    let alone: Bool
    let atCap: @Sendable () -> Data
    let pastCap: @Sendable () -> Data
    var testDescription: String { name }

    init(
        _ name: String, at path: String, alone: Bool, atCap: @escaping @Sendable () -> Data,
        pastCap: @escaping @Sendable () -> Data
    ) {
        self.name = name
        self.path = path
        self.alone = alone
        self.atCap = atCap
        self.pastCap = pastCap
    }

    /// `edit` sets the doc up with `n` of the capped thing; the case tries `cap` and `cap + 1`.
    init(
        _ name: String, at path: String, cap: Int, alone: Bool, base: @escaping @Sendable () -> Doc,
        _ edit: @escaping @Sendable (inout Doc, Int) -> Void
    ) {
        self.init(
            name, at: path, alone: alone,
            atCap: { changed(base()) { edit(&$0, cap) }.data },
            pastCap: { changed(base()) { edit(&$0, cap + 1) }.data })
    }
}

private func circle(_ n: Int) -> [[Double]] {
    (0..<n).map { (k: Int) -> [Double] in
        let a = Double(k) / Double(n) * 2 * Double.pi
        return [20 + 15 * cos(a), 15 + 14 * sin(a)]
    }
}

private func names(_ prefix: String, _ n: Int) -> [String] {
    (0..<n).map { (k: Int) -> String in "\(prefix)\(k)" }
}

private func variantsDoc(sprites: Int, weights: Int, stops: Int = 2, places: Int = 1) -> Doc {
    changed(withSprites()) { doc in
        for k in 0..<sprites { doc["sprites.v\(k)"] = flipbook() }
        for k in 0..<places { doc["places.p\(k)"] = j(##"{"x": \##(2 * k), "y": 0}"##) }
        let ones = Array(repeating: "1", count: weights).joined(separator: ", ")
        let stopTexts = (0..<stops).map { (k: Int) -> String in ##"{"wind": \##(k), "weights": [\##(ones)], "none": 0}"## }
        var mix: [String: Any] = [:]
        mix["sprites"] = names("v", sprites)
        mix["stops"] = j("[" + stopTexts.joined(separator: ", ") + "]")
        mix["slotSeconds"] = 2.5
        mix["salt"] = 3
        mix["places"] = names("p", places)
        var item: [String: Any] = [:]
        item["id"] = "breakers"
        item["variants"] = mix
        doc["layers[4].items[0]"] = item
    }
}

/// 64 plates of 256 shapes, the doc's whole budget, and with `sprite` one flipbook shape more.
private func manyShapes(sprite: Bool) -> Data {
    changed { doc in
        var plates: [String: Any] = [:]
        for k in 0..<64 {
            var plate: [String: Any] = [:]
            plate["palette"] = "land"
            plate["width"] = 10
            plate["height"] = 10
            plate["shapes"] = Array(repeating: box(), count: 256)
            plates["p\(k)"] = plate
        }
        doc["plates"] = plates
        doc["layers[2].items[0].plate"] = "p0"
        if sprite { doc["sprites.a"] = flipbook() }
    }.data
}

/// Eight flipbooks of 64 frames, the doc's whole budget, and with `extra` one frame more.
private func manyFrames(extra: Bool) -> Data {
    changed(withSprites()) { doc in
        let frames: [Any] = Array(repeating: list(box()), count: SceneDocReader.Caps.framesPerFlipbook)
        var sprites: [String: Any] = [:]
        sprites["a"] = flipbook(frames: frames)
        for k in 1..<(SceneDocReader.Caps.frames / SceneDocReader.Caps.framesPerFlipbook) { sprites["f\(k)"] = flipbook(frames: frames) }
        if extra { sprites["z"] = flipbook() }
        doc["sprites"] = sprites
    }.data
}

/// `n` plate items with ids from `prefix`, each the hill at an anchor.
private func plateItems(_ prefix: String, _ n: Int) -> Any {
    let items = (0..<n).map { (k: Int) -> String in
        ##"{"id": "\##(prefix)\##(k)", "plate": "hill", "anchor": {"x": 0, "y": 0}}"##
    }
    return j("[" + items.joined(separator: ", ") + "]")
}

/// Plates layers after the man's (layers[4] on), of 256 items each, then one of `rest` items.
private func manyItems(full: Int, rest: Int) -> Data {
    changed { doc in
        for k in 0..<full {
            var layer: [String: Any] = [:]
            layer["name"] = "extra\(k)"
            layer["kind"] = "plates"
            layer["cadence"] = 0
            layer["items"] = plateItems("e\(k)-", 256)
            doc["layers[\(4 + k)]"] = layer
        }
        var last: [String: Any] = [:]
        last["name"] = "rest"
        last["kind"] = "plates"
        last["cadence"] = 0
        last["items"] = plateItems("r", rest)
        doc["layers[\(4 + full)]"] = last
    }.data
}

/// The catch script with one step whose `list` ("show" or "hide") names the hill `n` times.
private func shownDoc(_ list: String, _ n: Int) -> Data {
    let ids = Array(repeating: ##""hill""##, count: n).joined(separator: ", ")
    return changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "\##(list)": [\##(ids)]}]}"##) }.data
}

/// A hidden edge from the rocks to a spot, lasting `seconds`.
private func hiddenEdge(seconds: Double) -> Data {
    changed {
        $0["places.spot"] = j(##"{"x": 200, "y": 0}"##)
        $0["paths"] = j(##"[{"from": "rocks", "to": "spot", "kind": "hidden", "seconds": \##(seconds)}]"##)
    }.data
}

/// The hill's screened band with a ramp from (0, 0) to (x1, 0).
private func rampTo(x1: Double) -> Data {
    changed {
        $0["plates.hill.shapes[1].screen.ramp"] = j(##"{"x0": 0, "y0": 0, "x1": \##(x1), "y1": 0, "to": 0.9}"##)
    }.data
}

/// A line across a 200 × 100 plate, wide as given.
private func wideLine(_ width: Double) -> Data {
    changed {
        $0["plates.hill.width"] = 200
        $0["plates.hill.height"] = 100
        $0["plates.hill.shapes[0]"] = line(40, 50, 160, 50, width: width)
    }.data
}

private let capCases: [CapCase] = {
    typealias Caps = SceneDocReader.Caps
    let plain: @Sendable () -> Doc = { Doc() }
    var cases: [CapCase] = []
    cases.append(
        CapCase(
            "fileBytes", at: "", alone: true,
            atCap: { minimalData + Data(repeating: 0x20, count: Caps.fileBytes - minimalData.count) },
            pastCap: { minimalData + Data(repeating: 0x20, count: Caps.fileBytes + 1 - minimalData.count) }))
    cases.append(
        CapCase("layers", at: "layers", cap: Caps.layers, alone: false, base: plain) { doc, n in
            for k in 0..<(n - 4) {
                doc["layers[\(4 + k)]"] = j(##"{"name": "clouds\##(k)", "kind": "clouds", "cadence": 24}"##)
            }
        })
    cases.append(
        CapCase("palettes", at: "palettes", cap: Caps.palettes, alone: false, base: plain) { doc, n in
            for k in 0..<(n - 1) {
                doc["palettes.p\(k)"] = j(##"{"stops": [{"elevation": 0, "colors": ["#000000"]}]}"##)
            }
        })
    cases.append(
        CapCase("colors", at: "palettes.land.stops[0].colors", cap: Caps.colors, alone: true, base: plain) { doc, n in
            let colors = Array(repeating: ##""#000000""##, count: n).joined(separator: ", ")
            doc["palettes.land.stops"] = j(##"[{"elevation": 0, "colors": [\##(colors)]}]"##)
        })
    cases.append(
        CapCase("paletteStops", at: "palettes.land.stops", cap: Caps.paletteStops, alone: false, base: plain) { doc, n in
            let stops = (0..<n).map { (k: Int) -> String in
                ##"{"elevation": \##(k - 40), "colors": ["#000000", "#ffffff"]}"##
            }
            doc["palettes.land.stops"] = j("[" + stops.joined(separator: ", ") + "]")
        })
    cases.append(
        CapCase("plates", at: "plates", cap: Caps.plates, alone: false, base: plain) { doc, n in
            for k in 0..<(n - 1) {
                doc["plates.p\(k)"] = j(
                    ##"{"palette": "land", "width": 10, "height": 10, "shapes": [{"kind": "box", "ink": 1, "x": 0, "y": 0, "w": 10, "h": 10}]}"##
                )
            }
        })
    cases.append(
        CapCase("plateSide", at: "plates.hill.width", cap: Caps.plateSide, alone: true, base: plain) { doc, n in
            doc["plates.hill.width"] = n
        })
    cases.append(
        CapCase("plate 100 000 wide", at: "plates.hill.width", alone: true, atCap: { minimalData }) {
            changed { $0["plates.hill.width"] = 100_000 }.data
        })
    cases.append(
        CapCase("shapesPerPlate", at: "plates.hill.shapes", cap: Caps.shapesPerPlate, alone: true, base: plain) {
            doc, n in doc["plates.hill.shapes"] = Array(repeating: box(), count: n)
        })
    cases.append(
        CapCase("plate of 100 000 shapes", at: "plates.hill.shapes", alone: true, atCap: { minimalData }) {
            let empty: Any = [String: Any]()
            return changed { $0["plates.hill.shapes"] = Array(repeating: empty, count: 100_000) }.data
        })
    cases.append(
        CapCase(
            "shapes", at: "sprites.a.frames[0]", alone: true,
            atCap: { manyShapes(sprite: false) }, pastCap: { manyShapes(sprite: true) }))
    cases.append(
        CapCase("polygonPoints", at: "plates.hill.shapes[0].points", cap: Caps.polygonPoints, alone: true, base: plain) {
            doc, n in doc["plates.hill.shapes[0]"] = poly(circle(n))
        })
    cases.append(
        CapCase("polygon of 100 000 points", at: "plates.hill.shapes[0].points", alone: true, atCap: { minimalData }) {
            changed { $0["plates.hill.shapes[0]"] = poly(Array(repeating: [1, 1], count: 100_000)) }.data
        })
    cases.append(
        CapCase(
            "lineWidth max", at: "plates.hill.shapes[0].width", alone: true,
            atCap: { wideLine(Caps.lineWidth.upperBound) }, pastCap: { wideLine(Caps.lineWidth.upperBound + 0.5) }))
    cases.append(
        CapCase(
            "lineWidth min", at: "plates.hill.shapes[0].width", alone: true,
            atCap: { wideLine(Caps.lineWidth.lowerBound) }, pastCap: { wideLine(Caps.lineWidth.lowerBound - 0.01) }))
    cases.append(
        CapCase(
            "screenPitch max", at: "plates.hill.shapes[1].screen.pitch", alone: true,
            atCap: { changed { $0["plates.hill.shapes[1].screen.pitch"] = 64.0 }.data },
            pastCap: { changed { $0["plates.hill.shapes[1].screen.pitch"] = 64.01 }.data }))
    cases.append(
        CapCase(
            "screenPitch min", at: "plates.hill.shapes[1].screen.pitch", alone: true,
            atCap: { changed { $0["plates.hill.shapes[1].screen.pitch"] = 3.0 }.data },
            pastCap: { changed { $0["plates.hill.shapes[1].screen.pitch"] = 2.99 }.data }))
    cases.append(
        CapCase("sprites", at: "sprites", cap: Caps.sprites, alone: true, base: plain) { doc, n in
            for k in 0..<n { doc["sprites.s\(k)"] = flipbook() }
        })
    cases.append(
        CapCase("frameSide", at: "sprites.a.width", cap: Caps.frameSide, alone: true, base: { withSprites() }) { doc, n in
            doc["sprites.a.width"] = n
        })
    cases.append(
        CapCase(
            "framesPerFlipbook", at: "sprites.a.frames", cap: Caps.framesPerFlipbook, alone: true, base: { withSprites() }
        ) { doc, n in doc["sprites.a.frames"] = Array(repeating: list(box()), count: n) })
    cases.append(
        CapCase("flipbook of 100 000 frames", at: "sprites.a.frames", alone: true, atCap: { withSprites().data }) {
            let empty: Any = [Any]()
            return changed(withSprites()) { $0["sprites.a.frames"] = Array(repeating: empty, count: 100_000) }.data
        })
    cases.append(
        CapCase("shapesPerFrame", at: "sprites.a.frames[0]", cap: Caps.shapesPerFrame, alone: true, base: { withSprites() }) {
            doc, n in
            let frame: Any = Array(repeating: box(), count: n)
            doc["sprites.a.frames"] = list(frame)
        })
    cases.append(
        CapCase("frames", at: "sprites.z.frames", alone: true, atCap: { manyFrames(extra: false) }) {
            manyFrames(extra: true)
        })
    cases.append(
        CapCase("places", at: "places", cap: Caps.places, alone: false, base: plain) { doc, n in
            for k in 0..<(n - 1) { doc["places.z\(k)"] = j(##"{"x": \##(2 * k), "y": 0}"##) }
        })
    cases.append(
        CapCase("paths", at: "paths", cap: Caps.paths, alone: true, base: { withSprites() }) { doc, n in
            doc["paths"] = Array(repeating: j(##"{"from": "rocks", "to": "spot", "kind": "walk"}"##), count: n)
        })
    cases.append(
        CapCase("tracks", at: "tracks", cap: Caps.tracks, alone: true, base: plain) { doc, n in
            for k in 0..<n { doc["tracks.t\(k)"] = track(loop: 10, ##"[{"t": 0, "place": "rocks"}]"##) }
        })
    cases.append(
        CapCase("trackKeys", at: "tracks.t.keys", cap: Caps.trackKeys, alone: true, base: plain) { doc, n in
            let keys = (0..<n).map { (k: Int) -> String in ##"{"t": \##(k), "place": "rocks"}"## }
            // A key a second, inside the longest loop whatever the cap on keys.
            doc["tracks.t"] = track(loop: Caps.trackLoop, "[" + keys.joined(separator: ", ") + "]")
        })
    cases.append(
        CapCase(
            "trackLoop", at: "tracks.t.loop", alone: true,
            atCap: { changed { $0["tracks.t"] = track(loop: 600, ##"[{"t": 0, "place": "rocks"}]"##) }.data },
            pastCap: { changed { $0["tracks.t"] = track(loop: 600.5, ##"[{"t": 0, "place": "rocks"}]"##) }.data }))
    cases.append(
        CapCase("schedules", at: "schedules", cap: Caps.schedules, alone: true, base: plain) { doc, n in
            doc["schedules"] = names("s", n).map { (kind: String) -> Any in schedule(kind, seconds: 1) }
        })
    cases.append(
        CapCase("routine", at: "routine", cap: Caps.routine, alone: true, base: plain) { doc, n in
            doc["routine"] = names("r", n).map { (name: String) -> Any in
                j(##"{"name": "\##(name)", "when": {"all": ["always"]}, "place": "rocks"}"##)
            }
        })
    cases.append(
        CapCase("scripts", at: "scripts", cap: Caps.scripts, alone: true, base: plain) { doc, n in
            doc["schedules"] = list(schedule("gust"))
            for k in 0..<n { doc["scripts.s\(k)"] = j(##"{"steps": [{"seconds": 1}], "schedules": ["gust"]}"##) }
        })
    cases.append(
        CapCase("scriptSteps", at: "scripts.catch.steps", cap: Caps.scriptSteps, alone: true, base: plain) { doc, n in
            let steps = Array(repeating: ##"{"seconds": 1}"##, count: n).joined(separator: ", ")
            doc["scripts.catch"] = j(##"{"steps": [\##(steps)]}"##)
        })
    cases.append(
        CapCase(
            "coordinate", at: "places.rocks.x", alone: true,
            atCap: { changed { $0["places.rocks.x"] = Caps.coordinate }.data },
            pastCap: { changed { $0["places.rocks.x"] = Caps.coordinate + 2 }.data }))
    cases.append(
        CapCase(
            "variants", at: "layers[4].items[0].variants.sprites", alone: true,
            atCap: { variantsDoc(sprites: 8, weights: 8).data }, pastCap: { variantsDoc(sprites: 9, weights: 8).data }))
    cases.append(
        CapCase(
            "mixStops", at: "layers[4].items[0].variants.stops", alone: true,
            atCap: { variantsDoc(sprites: 2, weights: 2, stops: 8).data },
            pastCap: { variantsDoc(sprites: 2, weights: 2, stops: 9).data }))
    cases.append(
        CapCase(
            "mixPlaces", at: "layers[4].items[0].variants.places", alone: true,
            atCap: { variantsDoc(sprites: 2, weights: 2, places: 8).data },
            pastCap: { variantsDoc(sprites: 2, weights: 2, places: 9).data }))
    cases.append(
        CapCase("itemsPerLayer", at: "layers[2].items", cap: Caps.itemsPerLayer, alone: true, base: plain) { doc, n in
            doc["layers[2].items"] = plateItems("h", n)
        })
    cases.append(
        CapCase(
            "items", at: "layers[7].items", alone: true,
            atCap: { manyItems(full: 3, rest: Caps.items - 1 - 3 * 256) },
            pastCap: { manyItems(full: 3, rest: Caps.items - 3 * 256) }))
    cases.append(
        CapCase(
            "shown", at: "scripts.catch.steps[0].show", alone: true,
            atCap: { shownDoc("show", Caps.shown) }, pastCap: { shownDoc("show", Caps.shown + 1) }))
    cases.append(
        CapCase(
            "hidden", at: "scripts.catch.steps[0].hide", alone: true,
            atCap: { shownDoc("hide", Caps.shown) }, pastCap: { shownDoc("hide", Caps.shown + 1) }))
    cases.append(
        CapCase("scriptSchedules", at: "scripts.gust.schedules", cap: Caps.scriptSchedules, alone: true, base: plain) {
            doc, n in
            doc["schedules"] = list(schedule("gust-9", windAtLeast: 9))
            let kinds = Array(repeating: ##""gust-9""##, count: n).joined(separator: ", ")
            doc["scripts.gust"] = j(##"{"steps": [{"seconds": 1}], "schedules": [\##(kinds)]}"##)
        })
    cases.append(
        CapCase("atoms", at: "routine[0].when.all", cap: Caps.atoms, alone: true, base: plain) { doc, n in
            let atoms = Array(repeating: ##""always""##, count: n).joined(separator: ", ")
            doc["routine"] = j(##"[{"name": "r", "when": {"all": [\##(atoms)]}, "place": "rocks"}]"##)
        })
    cases.append(
        CapCase(
            "stepSeconds in a step", at: "scripts.catch.steps[0].seconds", alone: true,
            atCap: { changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 600}]}"##) }.data },
            pastCap: { changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 600.5}]}"##) }.data }))
    cases.append(
        CapCase(
            "stepSeconds on an edge", at: "paths[0].seconds", alone: true,
            atCap: { hiddenEdge(seconds: Caps.stepSeconds) }, pastCap: { hiddenEdge(seconds: Caps.stepSeconds + 0.5) }))
    cases.append(
        CapCase(
            "anchor coordinate", at: "layers[2].items[0].anchor.x", alone: true,
            atCap: { changed { $0["layers[2].items[0].anchor.x"] = -Caps.coordinate }.data },
            pastCap: { changed { $0["layers[2].items[0].anchor.x"] = -Caps.coordinate - 1 }.data }))
    cases.append(
        CapCase(
            "ramp coordinate", at: "plates.hill.shapes[1].screen.ramp", alone: true,
            atCap: { rampTo(x1: Double(Caps.coordinate)) }, pastCap: { rampTo(x1: Double(Caps.coordinate) + 0.5) }))
    return cases
}()

@Suite struct SceneDocReaderTests {
    @Test func minimalReads() throws {
        let doc = try SceneDocReader.read(minimalData).get()
        #expect(doc.format == 1)
        #expect(doc.name == "minimal")
        #expect(doc.horizon == 0.4)
        #expect(doc.rim.map(\.elevation) == [-6, 15])
        #expect(doc.rim.map(\.alpha) == [0, 0.9])
        let colors: [[String]] = doc.palettes["land"]?.stops.map(\.colors) ?? []
        #expect(colors == [["#101820", "#203040"], ["#506070", "#8090a0"]])
        let ellipse = Shape(geometry: .ellipse(cx: 20, cy: 20, rx: 16, ry: 10), ink: 1, screen: nil)
        let screened = Screen(pitch: 4, angle: 45, level: 0.5, ramp: nil)
        let band = Shape(geometry: .box(x: 0, y: 20, w: 40, h: 10), ink: 2, screen: screened)
        #expect(doc.plates["hill"]?.shapes == [ellipse, band])
        #expect(doc.places == ["rocks": Anchor(x: 100, y: 0, fromRight: true)])
        #expect(doc.alarm == AlarmSpec(place: "rocks", pose: .lantern, beamLayer: "beam"))
        let kinds: [LayerKind] = doc.layers.map(\.kind)
        #expect(kinds == [.sky, .beam, .plates, .man])
        #expect(doc.layers[2].items.first?.plate == "hill")
        #expect(doc.layers[2].items.first?.anchor == Anchor(x: 0, y: 0, fromRight: false))
        let encoded = try JSONEncoder().encode(doc)
        #expect(try SceneDocReader.read(encoded).get() == doc)
    }

    @Test func encodedDocsReadBack() throws {
        let rich = changed(withSprites()) {
            $0["schedules"] = list(schedule("gust-9", windAtLeast: 9))
            $0["tracks.swim"] = track(loop: 10, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["layers[4].items[1]"] = j(##"{"id": "dolphin", "sprite": "b", "track": "swim", "schedule": "gust-9"}"##)
            $0["layers[4].items[2]"] = variantsItem()
            $0["layers[4].items[3]"] = j(
                ##"""
                {"id": "spray", "sprite": "a", "hidden": true, "when": {"all": ["storm", "windAtLeast:14"]},
                 "count": {"signal": "stormAmount", "from": "spot", "to": "reef", "max": 12}}
                """##)
            $0["layers[0].params"] = j(
                ##"{"stops": [{"elevation": 0, "top": "#000000", "middle": "#111111", "horizon": "#222222"}]}"##)
            $0["layers[1].params"] = j(##"{"origin": "rocks"}"##)
            $0["layers[5]"] = j(##"{"name": "weather", "kind": "weather", "cadence": 2, "params": {}}"##)
            $0["plates.hill.shapes[2]"] = j(
                ##"""
                {"kind": "taper", "ink": 1, "cx": 20, "top": 2, "bottom": 28, "topWidth": 4, "bottomWidth": 12,
                 "screen": {"pitch": 4, "angle": -30, "level": 0.2, "ramp": {"x0": 0, "y0": 0, "x1": 0, "y1": 30, "to": 0.9}}}
                """##)
            $0["plates.hill.shapes[3]"] = poly([[0, 0], [10, 0], [5, 8]])
            $0["plates.hill.shapes[4]"] = line(2, 2, 30, 20, width: 2)
            $0["scripts.gust"] = j(
                ##"{"steps": [{"seconds": 2, "pose": "brace", "show": ["spray"]}], "schedules": ["gust-9"]}"##)
            $0["paths"] = j(##"[{"from": "rocks", "to": "spot", "kind": "hidden", "seconds": 4}]"##)
            $0["routine"] = j(
                ##"[{"name": "fish", "when": {"all": ["day"]}, "place": "spot", "pose": "fish", "facingRight": true}]"##)
        }
        let doc = try #require(rich.doc, "\(rich.errors)")
        let stop = SkyStop(elevation: 0, top: "#000000", middle: "#111111", horizon: "#222222")
        #expect(doc.layers[0].params == .sky(SkyParams(stops: [stop])))
        let encoded = try JSONEncoder().encode(doc)
        #expect(try SceneDocReader.read(encoded).get() == doc)
    }

    @Test func docsBuildInCode() throws {
        // The public memberwise inits, as the walker's tests and DocScene's build docs.
        let land = Palette(stops: [PaletteStop(elevation: 0, colors: ["#101820", "#203040"])])
        let hill = Plate(palette: "land", width: 40, height: 30, shapes: [Shape(geometry: .box(x: 0, y: 0, w: 40, h: 30), ink: 1)])
        let wave = Flipbook(palette: "land", width: 10, height: 10, frames: [[Shape(geometry: .ellipse(cx: 5, cy: 5, rx: 4, ry: 4), ink: 2)]], fps: 6)
        let places = ["rocks": Anchor(x: 100, y: 0, fromRight: true), "spot": Anchor(x: 200, y: 0)]
        let swim = Track(loop: 10, keys: [TrackKey(t: 0, place: "rocks"), TrackKey(t: 5, place: "spot", walk: true)])
        let layers = [
            LayerDoc(name: "sky", kind: .sky, cadence: 240, params: .sky(SkyParams())),
            LayerDoc(name: "beam", kind: .beam, cadence: 1, params: .beam(BeamParams(origin: "rocks"))),
            LayerDoc(name: "land", kind: .plates, cadence: 0, coarsens: true, items: [LayerItem(id: "hill", plate: "hill", anchor: Anchor(x: 0, y: 0))]),
            LayerDoc(name: "sea", kind: .sprites, cadence: 1, items: [LayerItem(id: "wave", sprite: "wave", at: "spot")]),
            LayerDoc(name: "man", kind: .man, cadence: 1),
            LayerDoc(name: "sun", kind: .sun, cadence: 24, params: .sun(SunParams())),
        ]
        let doc = SceneDoc(
            name: "code", title: "Code", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4,
            rim: [RimStop(elevation: 0, alpha: 0.5)], palettes: ["land": land], plates: ["hill": hill],
            sprites: ["wave": wave], places: places, paths: [PathEdge(from: "rocks", to: "spot", kind: .walk)],
            tracks: ["swim": swim],
            routine: [RoutineEntry(name: "day", when: StateCondition(all: ["day"]), track: "swim")],
            alarm: AlarmSpec(place: "rocks", pose: .lantern, beamLayer: "beam"),
            scripts: ["catch": SceneScript(steps: [ScriptStep(seconds: 2.5, pose: .land, facingRight: false, show: ["wave"])])],
            layers: layers)
        #expect(doc.layers[2].coarsens == false, "a plates layer never coarsens, even when told to")
        let read = try SceneDocReader.read(JSONEncoder().encode(doc)).get()
        #expect(read == doc)
    }

    @Test func tooLargeFileIsRefusedBeforeDecoding() {
        // Not JSON at all: a decode would complain about the text, not the size.
        let errors = errorsOf(Data(repeating: UInt8(ascii: "["), count: SceneDocReader.Caps.fileBytes + 1))
        #expect(errors.count == 1)
        #expect(errors.first?.path == "")
        #expect(errors.first?.message.contains("4194304") == true)
    }

    @Test func nonFiniteNumbersAreRefused() {
        expectOne(changed { $0["horizon"] = 1e308 }, at: "horizon")
        let base = changed {
            $0["rim[0].alpha"] = 987_654_321
            $0["plates.hill.shapes[0].cx"] = 987_654_322
        }
        let alpha: [String] = errorsOf(base.data(replacing: ["987654321": "1e999"])).map(\.path)
        #expect(alpha == ["rim[0].alpha"])
        let negative: [String] = errorsOf(base.data(replacing: ["987654322": "-1e999"])).map(\.path)
        #expect(negative == ["plates.hill.shapes[0].cx"])
        let tiny: [String] = errorsOf(base.data(replacing: ["987654322": "1e-999"])).map(\.path)
        #expect(tiny == ["plates.hill.shapes[0].cx"])
        let nan: [String] = errorsOf(base.data(replacing: ["987654321": "NaN"])).map(\.path)
        #expect(nan == [""], "NaN is not JSON, so the text is refused as a whole")
        let both = errorsOf(base.data(replacing: ["987654321": "1e999", "987654322": "-1e999"]))
        #expect(Set(both.map(\.path)) == ["rim[0].alpha", "plates.hill.shapes[0].cx"])
        #expect(both.count == 2)
    }

    /// The sky's unit is optional, nil being solar-clawd's own from the height, and a given one is 4...64 scene pixels.
    @Test func skyUnitIsOptional() throws {
        #expect(try SceneDocReader.read(minimalData).get().unit == nil)
        let fixed = try #require(changed { $0["unit"] = 16.5 }.doc)
        #expect(fixed.unit == 16.5)
        #expect(try SceneDocReader.read(JSONEncoder().encode(fixed)).get() == fixed)
        expectPasses(changed { $0["unit"] = 4 })
        expectPasses(changed { $0["unit"] = 64 })
        expectOne(changed { $0["unit"] = 3.5 }, at: "unit")
        expectOne(changed { $0["unit"] = 65 }, at: "unit")
        expectOne(changed { $0["unit"] = 1e308 }, at: "unit")
        expectOne(changed { $0["unit"] = "big" }, at: "unit")
        // In cozy.js's words, so a theme's author reads one message from either.
        #expect(changed { $0["unit"] = 65 }.errors.first?.message == "the sky's unit is 4...64 scene pixels, not 65")
    }

    @Test func brokenTextIsOneError() {
        #expect(errorsOf(Data(#"{"format": 1"#.utf8)).map(\.path) == [""])
        #expect(errorsOf(Data("[]".utf8)).map(\.path) == [""])
        let brackets = String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)
        #expect(errorsOf(Data(brackets.utf8)).count == 1)
        let deep = String(repeating: "[", count: 32) + "1" + String(repeating: "]", count: 32)
        let nested = changed { $0["layers[2].items[0].anchor.x"] = j(deep) }
        #expect(nested.errors.count == 1)
    }

    @Test func everyErrorHasItsPath() {
        let doc = changed {
            $0["horizon"] = 0.9
            $0["plates.hill.colour"] = 3
            $0["layers[2].items[0].plate"] = "cliff"
        }
        let errors = doc.errors
        #expect(errors.count == 3)
        #expect(Set(errors.map(\.path)) == ["horizon", "plates.hill.colour", "layers[2].items[0].plate"])
        #expect(errors.allSatisfy { !$0.message.isEmpty })
    }

    @Test func referencesResolve() {
        expectOne(changed { $0["layers[2].items[0].plate"] = "cliff" }, at: "layers[2].items[0].plate")
        let scheduled = changed { $0["layers[2].items[0].schedule"] = "ufo" }
        expectOne(scheduled, at: "layers[2].items[0].schedule")
        expectPasses(changed(scheduled) { $0["schedules"] = list(schedule("ufo")) })
        expectOne(
            changed { $0["tracks.day"] = track(loop: 10, ##"[{"t": 0, "place": "nowhere"}]"##) },
            at: "tracks.day.keys[0].place")
        expectOne(
            changed { $0["routine"] = j(##"[{"name": "day", "when": {"all": ["day"]}, "track": "night"}]"##) },
            at: "routine[0].track")
        expectOne(changed { $0["alarm.beamLayer"] = "searchlight" }, at: "alarm.beamLayer")
        expectOne(changed { $0["alarm.beamLayer"] = "sky" }, at: "alarm.beamLayer")
        expectOne(changed { $0["alarm.place"] = "gallery" }, at: "alarm.place")
        let shown = changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "show": ["fish"]}]}"##) }
        expectOne(shown, at: "scripts.catch.steps[0].show[0]")
        expectPasses(changed(shown) { $0["scripts.catch.steps[0].show"] = ["hill"] })
        let hidden = changed(shown) {
            $0["scripts.catch.steps[0].show"] = ["hill"]
            $0["scripts.catch.steps[0].hide"] = ["x"]
        }
        expectOne(hidden, at: "scripts.catch.steps[0].hide[0]")
        let variants = changed(withSprites()) { $0["layers[4].items[0]"] = variantsItem() }
        expectPasses(variants)
        expectOne(
            changed(variants) { $0["layers[4].items[0].variants.sprites[1]"] = "shark" },
            at: "layers[4].items[0].variants.sprites[1]")
        expectOne(
            changed(variants) { $0["layers[4].items[0].variants.places[0]"] = "reefs" },
            at: "layers[4].items[0].variants.places[0]")
        expectOne(changed(withSprites()) { $0["layers[4].items[0].sprite"] = "c" }, at: "layers[4].items[0].sprite")
        expectOne(changed(withSprites()) { $0["layers[4].items[0].at"] = "c" }, at: "layers[4].items[0].at")
        expectOne(changed(withSprites()) { $0["sprites.a.palette"] = "sea" }, at: "sprites.a.palette")
        expectOne(changed { $0["plates.hill.palette"] = "sea" }, at: "plates.hill.palette")
        expectOne(
            changed(withSprites()) { $0["paths"] = j(##"[{"from": "rocks", "to": "pier", "kind": "walk"}]"##) },
            at: "paths[0].to")
    }

    @Test func namesAreUnique() {
        expectOne(
            changed { $0["layers[2].items[1]"] = j(##"{"id": "hill", "plate": "hill", "anchor": {"x": 50, "y": 0}}"##) },
            at: "layers[2].items[1].id")
        expectOne(
            changed { $0["layers[4]"] = j(##"{"name": "sky", "kind": "clouds", "cadence": 24}"##) },
            at: "layers[4].name")
        expectOne(changed { $0["schedules"] = list(schedule("ufo"), schedule("ufo")) }, at: "schedules[1].kind")
    }

    @Test func flipbooksAreFramesOfShapes() {
        expectPasses(withSprites())
        expectOne(changed(withSprites()) { $0["sprites.a.frames"] = [Any]() }, at: "sprites.a.frames")
        expectPasses(changed(withSprites()) { $0["sprites.a.frames"] = list(list(box()), list()) })
        expectOne(changed(withSprites()) { $0["sprites.a.fps"] = 0 }, at: "sprites.a.fps")
        expectOne(changed(withSprites()) { $0["sprites.a.fps"] = 25 }, at: "sprites.a.fps")
        expectOne(
            changed(withSprites()) { $0["sprites.a.frames"] = Array(repeating: list(box()), count: SceneDocReader.Caps.framesPerFlipbook + 1) },
            at: "sprites.a.frames")
        let crowded = list(list(box()), list(box()), list(box()), Array(repeating: box(), count: 70))
        expectOne(changed(withSprites()) { $0["sprites.a.frames"] = crowded }, at: "sprites.a.frames[3]")
        let inked = list(list(box()), list(box()), list(box()), list(box(), box(), box(), box(), box(), box(ink: 3)))
        expectOne(changed(withSprites()) { $0["sprites.a.frames"] = inked }, at: "sprites.a.frames[3][5].ink")
    }

    /// A flipbook whose drawings repeat stores each once, in `frames`, and plays them in the order of `play`, a
    /// drawing's index a frame, up to a minute of frames at 24 a second. Every drawing is played, and the doc's frames
    /// count the drawings stored [R50].
    @Test func aFlipbookPlaysItsDrawingsInItsOrder() throws {
        let played = changed(withSprites()) {
            $0["sprites.a.frames"] = list(list(box()), list(box(2, 2, 4, 4)))
            $0["sprites.a.play"] = list(0, 0, 0, 1, 1, 0)
        }
        expectPasses(played)
        let book = try #require(played.doc?.sprites["a"])
        #expect(book.frameCount == 6)
        #expect((0..<6).map { book.drawing(at: $0) } == [0, 0, 0, 1, 1, 0])
        let plain = try #require(withSprites().doc?.sprites["a"])
        #expect(plain.play == nil && plain.frameCount == 1 && plain.drawing(at: 0) == 0)

        expectOne(changed(played) { $0["sprites.a.play"] = list(0, 2, 1) }, at: "sprites.a.play[1]")
        expectOne(changed(played) { $0["sprites.a.play"] = list(0, -1, 1) }, at: "sprites.a.play[1]")
        expectOne(changed(played) { $0["sprites.a.play"] = list(0, 0) }, at: "sprites.a.play")
        expectOne(changed(played) { $0["sprites.a.play"] = [Any]() }, at: "sprites.a.play")
        let minute = SceneDocReader.Caps.playPerFlipbook
        #expect(minute == 1440)
        expectPasses(changed(played) { $0["sprites.a.play"] = Array(repeating: 0, count: minute - 1) + [1] })
        expectOne(
            changed(played) { $0["sprites.a.play"] = Array(repeating: 0, count: minute) + [1] }, at: "sprites.a.play")
        // The doc's frames count the drawings: a book of 64 drawings played 1440 times counts 64.
        let wide = changed(withSprites()) { doc in
            let drawings: [Any] = (0..<SceneDocReader.Caps.framesPerFlipbook).map { list(box(Double($0 % 8), 0, 2, 2)) }
            var sprites: [String: Any] = [:]
            for k in 0..<(SceneDocReader.Caps.frames / SceneDocReader.Caps.framesPerFlipbook) {
                var book = flipbook(frames: drawings) as! [String: Any]
                book["play"] = (0..<minute).map { $0 % SceneDocReader.Caps.framesPerFlipbook }
                sprites[k == 0 ? "a" : "f\(k)"] = book
            }
            doc["sprites"] = sprites
        }
        expectPasses(wide)
    }

    @Test func shapesAreWellFormed() {
        let first = "plates.hill.shapes[0]"
        let second = "plates.hill.shapes[1]"
        expectOne(changed { $0["\(first).ink"] = 0 }, at: "\(first).ink")
        expectOne(changed { $0["\(first).ink"] = 3 }, at: "\(first).ink")
        expectOne(changed { $0[first] = poly([[0, 0], [10, 10]]) }, at: "\(first).points")
        expectOne(changed { $0[first] = poly([[0, 0], [10, 0], [10, 10, 1]]) }, at: "\(first).points[2]")
        expectOne(changed { $0[first] = line(2, 5, 30, 5, width: 0.5) }, at: "\(first).width")
        let screenedLine = changed {
            $0[first] = line(2, 5, 30, 5, width: 2)
            $0["\(first).screen"] = screen()
        }
        expectOne(screenedLine, at: "\(first).screen")
        expectOne(changed { $0["\(second).screen.pitch"] = 2 }, at: "\(second).screen.pitch")
        expectOne(changed { $0["\(second).screen.level"] = 1.5 }, at: "\(second).screen.level")
        expectOne(changed { $0["\(second).screen.angle"] = 120 }, at: "\(second).screen.angle")
        expectOne(
            changed { $0["\(second).screen.ramp"] = j(##"{"x0": 5, "y0": 5, "x1": 5, "y1": 5, "to": 0.5}"##) },
            at: "\(second).screen.ramp")
        for to in [1.2, -0.1] {
            expectOne(
                changed { $0["\(second).screen.ramp"] = j(##"{"x0": 0, "y0": 0, "x1": 40, "y1": 0, "to": \##(to)}"##) },
                at: "\(second).screen.ramp.to")
        }
        expectOne(changed { $0["\(first).rx"] = -4 }, at: "\(first).rx")
        expectOne(changed { $0["\(second).w"] = -4 }, at: "\(second).w")
        expectOne(changed { $0[first] = j(##"{"kind": "star", "ink": 1, "cx": 5, "points": 5}"##) }, at: "\(first).kind")
        expectOne(
            changed {
                $0[first] = j(
                    ##"{"kind": "taper", "ink": 1, "cx": 20, "top": 20, "bottom": 10, "topWidth": 4, "bottomWidth": 8}"##)
            },
            at: "\(first).bottom")
        expectOne(changed(withSprites()) { $0["sprites.a.frames[0][0].ink"] = 0 }, at: "sprites.a.frames[0][0].ink")
        expectOne(
            changed(withSprites()) { $0["sprites.a.frames[0][0].screen"] = screen(pitch: 2) },
            at: "sprites.a.frames[0][0].screen.pitch")
    }

    @Test func shapesStayInTheirPlate() {
        expectOne(changed { $0["plates.hill.shapes[0].rx"] = 21 }, at: "plates.hill.shapes[0]")
        expectOne(
            changed(withSprites()) { $0["sprites.a.frames[0][0]"] = poly([[0, 0], [5, -1], [5, 5]]) },
            at: "sprites.a.frames[0][0].points[1]")
        expectOne(changed { $0["plates.hill.shapes[0]"] = line(0, 5, 20, 5, width: 2) }, at: "plates.hill.shapes[0]")
        let edges = list(
            box(0, 0, 40, 30),
            j(##"{"kind": "ellipse", "ink": 1, "cx": 20, "cy": 15, "rx": 20, "ry": 15}"##),
            line(1, 5, 39, 5, width: 2),
            j(##"{"kind": "taper", "ink": 2, "cx": 20, "top": 0, "bottom": 30, "topWidth": 0, "bottomWidth": 40}"##),
            poly([[0, 0], [40, 0], [40, 30], [0, 30]]))
        expectPasses(changed { $0["plates.hill.shapes"] = edges })
        expectOne(changed { $0["plates.hill.shapes[0]"] = box(0.5, 0, 40, 30) }, at: "plates.hill.shapes[0]")
    }

    /// Off his grid only while his pixels are more than a scene pixel; at 1 pt a pixel any whole pixel will do.
    @Test func placesAreOnTheMansGrid() {
        let odd = changed { $0["places.rocks.x"] = 101 }
        if SceneGrid.manScale > 1 {
            expectOne(odd, at: "places.rocks.x")
            #expect(odd.errors.first?.message.contains("rocks") == true)
            expectOne(changed { $0["places.rocks.y"] = 33 }, at: "places.rocks.y")
        } else {
            expectPasses(odd)
            expectPasses(changed { $0["places.rocks.y"] = 33 })
        }
        expectPasses(changed { $0["places.rocks.y"] = -20 })
        expectPasses(changed { $0["layers[2].items[0].anchor.x"] = 101 })
    }

    @Test(arguments: capCases) func capsHold(_ cap: CapCase) {
        let at = errorsOf(cap.atCap())
        #expect(at.isEmpty, "at the cap: \(at)")
        let past = errorsOf(cap.pastCap())
        let paths: [String] = past.map(\.path)
        if cap.alone {
            #expect(paths == [cap.path], "past the cap: \(past)")
        } else {
            #expect(paths.contains(cap.path), "past the cap: \(past)")
        }
    }

    /// Lighthouse with its visits needs about 960 frames, a flipbook box 620 scene pixels tall for the UFO's glide from over
    /// the full screen's top, and about 70 places [R45, R46]. None of the three costs texture memory: frames are
    /// shapes, held to `shapes`, which stays; a box is a scissor; places are anchors.
    @Test func capsHoldLighthousesVisits() {
        #expect(SceneDocReader.Caps.places == 96)
        #expect(SceneDocReader.Caps.frameSide == 1024)
        #expect(SceneDocReader.Caps.shapes == 16_384)
        #expect(SceneDocReader.Caps.layers == 16)
    }

    @Test func livelinessCap() {
        expectPasses(changed { $0["schedules"] = list(schedule("ufo", seconds: 288)) })
        expectOne(changed { $0["schedules"] = list(schedule("ufo", seconds: 291.6)) }, at: "schedules")
        expectOne(
            changed { $0["schedules"] = list(schedule("ufo", seconds: 144), schedule("kite", seconds: 147.6)) },
            at: "schedules")
    }

    /// An item that follows the man stands at his live spot every frame, its anchor an offset from it: an anchor from
    /// his left edge, not by the man's spot as a step began as well, in a layer drawn every tick.
    @Test func itemsThatFollowTheManAreAnchoredAndDrawnEveryTick() {
        let board = changed(withSprites()) {
            $0["layers[4].items[1]"] = j(##"{"id": "board", "sprite": "b", "followsMan": true, "anchor": {"x": 0, "y": -2}}"##)
        }
        expectPasses(board)
        #expect(board.doc?.layers[4].items[1].followsMan == true)
        expectOne(
            changed(board) { $0["layers[4].items[1].anchor"] = j(##"{"x": 0, "y": -2, "fromRight": true}"##) },
            at: "layers[4].items[1].followsMan")
        expectOne(
            changed(board) {
                $0["layers[4].items[1]"] = j(##"{"id": "board", "sprite": "b", "followsMan": true, "at": "spot"}"##)
            }, at: "layers[4].items[1].followsMan")
        expectOne(
            changed(board) {
                $0["layers[4].items[1]"] = j(
                    ##"{"id": "board", "sprite": "b", "followsMan": true, "byMan": true, "hidden": true, "anchor": {"x": 0, "y": 0}}"##)
            }, at: "layers[4].items[1].followsMan")
        expectOne(changed(board) { $0["layers[4].cadence"] = 2 }, at: "layers[4].cadence")
        // A door swings where it stands, so an item that goes with him is no door.
        expectOne(
            changed(board) {
                $0["paths"] = j(##"[{"from": "spot", "to": "reef", "kind": "door", "seconds": 4}]"##)
                $0["layers[4].items[1].door"] = "spot"
            }, at: "layers[4].items[1].followsMan")
        // A schedule and a condition say when it goes with him.
        expectPasses(changed(board) { $0["layers[4].items[1].when"] = j(##"{"all": ["storm"]}"##) })
        // Variants pick what goes with him: his spot is where, so they have no places of their own, and no mirror.
        expectPasses(
            changed(board) {
                $0["layers[4].items[1]"] = j(
                    ##"""
                    {"id": "board", "followsMan": true, "anchor": {"x": 0, "y": -2}, "variants": {"sprites": ["a", "b"],
                      "stops": [{"wind": 9, "weights": [1, 0], "none": 0}], "slotSeconds": 2.5, "salt": 3}}
                    """##)
            })
    }

    /// An item `byMan` stands where the man is when the step that shows it begins, its anchor an offset from his place:
    /// a hidden item with an anchor, counted from the left.
    @Test func byManItemsAreHiddenAndAnchored() {
        let saucer = changed(withSprites()) {
            $0["layers[4].items[1]"] = j(##"{"id": "saucer", "sprite": "b", "hidden": true, "byMan": true, "anchor": {"x": -40, "y": 90}}"##)
        }
        expectPasses(saucer)
        #expect(saucer.doc?.layers[4].items[1].byMan == true)
        expectOne(changed(saucer) { $0["layers[4].items[1].hidden"] = false }, at: "layers[4].items[1].byMan")
        expectOne(
            changed(saucer) { $0["layers[4].items[1].anchor"] = j(##"{"x": 40, "y": 90, "fromRight": true}"##) },
            at: "layers[4].items[1].byMan")
        expectOne(
            changed(saucer) {
                $0["layers[4].items[1]"] = j(##"{"id": "saucer", "sprite": "b", "hidden": true, "byMan": true, "at": "spot"}"##)
            }, at: "layers[4].items[1].byMan")
    }

    /// A schedule marked `activity` is the man's own, as his fishing is (his surf, R47): it starts one of his scripts
    /// and is left out of the events' 8 %, but its own share is held to 8 % as well, so the flag hides nothing; an
    /// item drawn by its event would be a sky event, so none may name it, and a script must.
    @Test func activitiesAreTheMans() {
        let surf = j(
            ##"{"kind": "surf", "salt": 51, "slotSeconds": 900, "chance": 1, "seconds": 40, "when": {}, "activity": true}"##)
        let script = j(##"{"steps": [{"seconds": 40, "pose": "surf"}], "schedules": ["surf"]}"##)
        // The events' 4.4 % and the surf's 4.4 % together pass 8 %, the surf outside the events'.
        let both = changed(withSprites()) {
            $0["schedules"] = list(schedule("ufo", seconds: 160), surf)
            $0["scripts.surf"] = script
        }
        expectPasses(both)
        #expect(both.doc?.schedules.map(\.activity) == [false, true])
        expectOne(changed(both) { $0["schedules[1].activity"] = false }, at: "schedules")
        // The man's activities are held to 8 % of their own.
        expectOne(changed(both) { $0["schedules[1].seconds"] = 73 }, at: "schedules")
        // A script starts it.
        expectOne(changed(both) { $0["scripts"] = [String: Any]() }, at: "schedules[1].activity")
        // No item is drawn by it.
        expectOne(
            changed(both) { $0["layers[4].items[1]"] = j(##"{"id": "wave", "sprite": "b", "at": "spot", "schedule": "surf"}"##) },
            at: "schedules[1].activity")
    }

    /// A quiet schedule's seconds in a 600 s slot, and one item drawn by it: a 30 x 20 sprite at a place.
    private func quietDoc(seconds: Double = 120) -> Doc {
        changed(withSprites()) {
            $0["sprites.fly"] = flipbook(width: 30, height: 20)
            $0["schedules"] = list(
                j(##"{"kind": "flies", "salt": 7, "slotSeconds": 600, "chance": 1, "seconds": \##(seconds), "when": {}, "quiet": true}"##))
            $0["layers[4].items[1]"] = j(##"{"id": "fly", "sprite": "fly", "at": "spot", "schedule": "flies"}"##)
        }
    }

    /// A schedule marked `quiet` is small still things (fireflies): up to a quarter of the time, counted apart from
    /// the events' 8 % and the man's activities' 8 %.
    @Test func aQuietScheduleMayBeUpAFifthOfTheTime() {
        let quiet = quietDoc()
        expectPasses(quiet)
        #expect(quiet.doc?.schedules.map(\.quiet) == [true])
    }

    @Test func theSameScheduleUnmarkedIsRefusedAsToday() {
        let plain = changed(quietDoc()) { $0["schedules[0].quiet"] = false }
        expectOne(plain, at: "schedules", saying: "the theme's events are up 20.0 % of the time, at most 8 %")
    }

    @Test func quietThingsAreHeldToAQuarter() {
        expectOne(
            quietDoc(seconds: 180), at: "schedules",
            saying: "the theme's quiet things are up 30.0 % of the time, at most 25 %")
        expectPasses(quietDoc(seconds: 150))
    }

    @Test func aQuietScheduleDrawsOnlySmallStillSprites() {
        let big = changed(quietDoc()) { $0["sprites.fly"] = flipbook(width: 64, height: 64) }
        expectOne(
            big, at: "layers[4].items[1]",
            saying: "a quiet schedule draws small still things: flipbook \"fly\" is 64 × 64, at most 32 × 32")
        let tall = changed(quietDoc()) { $0["sprites.fly"] = flipbook(width: 20, height: 33) }
        expectOne(tall, at: "layers[4].items[1]")
        let moving = changed(quietDoc()) {
            $0["tracks.t"] = track(loop: 10, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["layers[4].items[1]"] = j(##"{"id": "fly", "sprite": "fly", "track": "t", "schedule": "flies"}"##)
        }
        expectOne(moving, at: "layers[4].items[1]")
        let plated = changed(quietDoc()) {
            $0["plates.p"] = j(##"{"palette": "land", "width": 10, "height": 10, "shapes": [{"kind": "box", "x": 0, "y": 0, "w": 2, "h": 2, "ink": 1}]}"##)
            $0["layers[3]"] = j(
                ##"{"name": "back", "kind": "plates", "cadence": 1, "items": [{"id": "pl", "plate": "p", "at": "spot", "schedule": "flies"}]}"##)
        }
        #expect(plated.errors.contains { $0.message.contains("a quiet schedule draws small still things") }, "\(plated.errors)")
        // A variant's flipbooks are each held to it.
        let mixed = changed(quietDoc()) {
            $0["sprites.fat"] = flipbook(width: 40, height: 10)
            $0["layers[4].items[1]"] = j(
                ##"{"id": "fly", "at": "spot", "schedule": "flies", "variants": {"sprites": ["a", "fat"], "stops": [{"wind": 0, "weights": [1, 0], "none": 0}, {"wind": 20, "weights": [0, 1], "none": 0}], "slotSeconds": 2.5, "salt": 3}}"##)
        }
        expectOne(mixed, at: "layers[4].items[1]")
    }

    @Test func aQuietThingStaysWhereItIs() {
        for key in ["followsMan", "byMan"] {
            let moving = changed(quietDoc()) {
                $0["layers[4].items[1]"] = j("{\"id\": \"fly\", \"sprite\": \"fly\", \"at\": \"spot\", \"schedule\": \"flies\", \"\(key)\": true}")
            }
            #expect(
                moving.errors.contains {
                    $0.path == "layers[4].items[1]"
                        && $0.message == "a quiet schedule draws small still things: an item of it stands still, on no track and not with the man"
                }, "\(moving.errors)")
        }
    }

    @Test func anEngineEventIsNeverAQuietThing() {
        let fireworks = changed(quietDoc()) {
            $0["schedules[0].kind"] = "fireworks"
            $0["layers[4].items[1]"] = j(##"{"id": "fly", "sprite": "fly", "at": "spot", "schedule": "fireworks"}"##)
        }
        expectOne(
            fireworks, at: "schedules[0].quiet",
            saying: "\"fireworks\" is an event the engine draws, so it is a sky event, not a quiet thing")
    }

    @Test func aQuietScheduleStartsNothing() {
        let named = changed(quietDoc()) {
            $0["scripts.flit"] = j(##"{"steps": [{"seconds": 40, "pose": "surf"}], "schedules": ["flies"]}"##)
        }
        expectOne(named, at: "schedules[0].quiet")
        let both = changed(quietDoc()) {
            $0["schedules[0].activity"] = true
            $0["scripts.flit"] = j(##"{"steps": [{"seconds": 40, "pose": "surf"}], "schedules": ["flies"]}"##)
        }
        #expect(both.errors.contains { $0.path == "schedules[0].quiet" }, "\(both.errors)")
    }

    @Test func aQuietScheduleDrawsSomething() {
        let none = changed(quietDoc()) { $0["layers[4].items[1]"] = nil }
        expectOne(none, at: "schedules[0].quiet")
    }

    /// A step that hides the man hides him where he stands, so it names no place he would walk to unseen.
    @Test func hiddenStepsNameNoPlace() {
        let up = changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}, {"seconds": 20, "hidden": true}]}"##) }
        expectPasses(up)
        #expect(up.doc?.scripts["catch"]?.steps.map(\.hidden) == [false, true])
        expectOne(changed(up) { $0["scripts.catch.steps[1].place"] = "rocks" }, at: "scripts.catch.steps[1].hidden")
        // A hidden step lasts a minute at most.
        expectPasses(changed(up) { $0["scripts.catch.steps[1].seconds"] = 60 })
        expectOne(changed(up) { $0["scripts.catch.steps[1].seconds"] = 60.5 }, at: "scripts.catch.steps[1].hidden")
    }

    /// A step that lifts the man raises his feet over where he stands, 0...64 pt, so it names no place and does not
    /// hide him.
    @Test func liftStepsAreCheckedAndCapped() {
        let up = changed {
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}, {"seconds": 5, "lift": {"from": 0, "to": 64}}]}"##)
        }
        expectPasses(up)
        #expect(up.doc?.scripts["catch"]?.steps.map(\.lift) == [nil, ScriptLift(from: 0, to: 64)])
        expectOne(changed(up) { $0["scripts.catch.steps[1].lift.to"] = 65 }, at: "scripts.catch.steps[1].lift.to")
        expectOne(changed(up) { $0["scripts.catch.steps[1].lift.from"] = -1 }, at: "scripts.catch.steps[1].lift.from")
        expectOne(changed(up) { $0["scripts.catch.steps[1].place"] = "rocks" }, at: "scripts.catch.steps[1].lift")
        expectOne(changed(up) { $0["scripts.catch.steps[1].hidden"] = true }, at: "scripts.catch.steps[1].lift")
        // The reader knows its keys.
        expectOne(changed(up) { $0["scripts.catch.steps[1].lift.by"] = 2 }, at: "scripts.catch.steps[1].lift.by")
    }

    /// A flipbook's `hold` passes through, false when left out, and is a flag.
    @Test func flipbookHoldPassesThrough() {
        let held = changed(withSprites()) { $0["sprites.a.hold"] = true }
        expectPasses(held)
        #expect(held.doc?.sprites["a"]?.hold == true)
        #expect(held.doc?.sprites["b"]?.hold == false)
        expectOne(changed(withSprites()) { $0["sprites.a.hold"] = 1 }, at: "sprites.a.hold")
    }

    /// A step that rides a track keeps his feet on it from its first key, so it names no place, does not hide him and
    /// lifts nobody; its track must be there with at least two keys, and is held to a track's speed as an item's is.
    @Test func rideStepsAreChecked() {
        let ride = changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0, "fromRight": true}"##)
            $0["places.reef"] = j(##"{"x": 220, "y": 0, "fromRight": true}"##)
            $0["tracks.ride"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}, {"seconds": 5, "pose": "surf", "ride": "ride"}]}"##)
        }
        expectPasses(ride)
        #expect(ride.doc?.scripts["catch"]?.steps.map(\.rides) == [[], ["ride"]])
        expectOne(changed(ride) { $0["scripts.catch.steps[1].ride"] = "nowhere" }, at: "scripts.catch.steps[1].ride")
        expectOne(changed(ride) { $0["scripts.catch.steps[1].place"] = "rocks" }, at: "scripts.catch.steps[1].ride")
        expectOne(changed(ride) { $0["scripts.catch.steps[1].hidden"] = true }, at: "scripts.catch.steps[1].ride")
        expectOne(
            changed(ride) { $0["scripts.catch.steps[1].lift"] = j(##"{"from": 0, "to": 10}"##) },
            at: "scripts.catch.steps[1].ride")
        expectOne(
            changed(ride) { $0["tracks.ride"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}]"##) },
            at: "scripts.catch.steps[1].ride")
        // Too fast for him between its keys: spot to reef is 20 px, and a track moves at most 24 a second.
        expectOne(
            changed(ride) { $0["tracks.ride"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 0.5, "place": "reef"}]"##) },
            at: "tracks.ride.keys[1]")
    }

    /// A step that names several tracks may play any of them, so each is held as a ride's track is: to a track's speed,
    /// and to at least two keys, the refusal naming the track that breaks it.
    @Test func everyTrackOfAStepsListIsHeldAsARide() {
        let rides = changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0, "fromRight": true}"##)
            $0["places.reef"] = j(##"{"x": 220, "y": 0, "fromRight": true}"##)
            $0["tracks.slow"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["tracks.also"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}, {"seconds": 5, "pose": "surf", "ride": ["slow", "also", "slow"]}]}"##)
        }
        expectPasses(rides)
        #expect(rides.doc?.scripts["catch"]?.steps.map(\.rides) == [[], ["slow", "also", "slow"]])
        // Spot to reef, 20 px, in 10 ticks: 2 px a tick, twice a track's speed.
        expectOne(
            changed(rides) { $0["tracks.also"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 0.4166666666666667, "place": "reef"}, {"t": 5, "place": "reef"}]"##) },
            at: "tracks.also.keys[1]")
        expectOne(
            changed(rides) { $0["tracks.also"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}]"##) },
            at: "scripts.catch.steps[1].ride[1]")
        // What a ride shows is timed once for its list, so a track a second shorter than the first is refused by the
        // reader too, not only by the library (code review, the roof line).
        expectOne(
            changed(rides) { $0["tracks.also"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 4, "place": "reef"}]"##) },
            at: "scripts.catch.steps[1].ride[1]")
    }

    /// A step carries his skis at a place or where he stands, never on a ride or a hidden step, and carries nothing
    /// but his skis.
    @Test func aCarryIsAStepsAtAPlace() {
        let carry = changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0, "fromRight": true}"##)
            $0["places.reef"] = j(##"{"x": 220, "y": 0, "fromRight": true}"##)
            $0["tracks.ride"] = track(loop: 60, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}, {"seconds": 5, "place": "rocks", "carry": "skis"}]}"##)
        }
        expectPasses(carry)
        #expect(carry.doc?.scripts["catch"]?.steps.map(\.carry) == [nil, .skis])
        expectPasses(changed(carry) { $0["scripts.catch.steps[0].carry"] = "skis" })
        expectOne(
            changed(carry) { $0["scripts.catch.steps[0]"] = j(##"{"seconds": 5, "ride": "ride", "carry": "skis"}"##) },
            at: "scripts.catch.steps[0].carry")
        expectOne(
            changed(carry) { $0["scripts.catch.steps[0]"] = j(##"{"seconds": 5, "hidden": true, "carry": "skis"}"##) },
            at: "scripts.catch.steps[0].carry")
        expectOne(changed(carry) { $0["scripts.catch.steps[1].carry"] = "mug" }, at: "scripts.catch.steps[1].carry")
    }

    /// The minimal doc with two things he may carry in his arms: `box` (10 × 9 pt), set down at the rocks, and `bag`,
    /// with no set-down place; and the plate `wide`, 13 pt wide, more than his arms hold.
    private func withCarried(_ edit: (inout Doc) -> Void = { _ in }) -> Doc {
        changed {
            for (name, width) in [("box", 10), ("bag", 10), ("wide", 13)] {
                $0["plates.\(name)"] = j(
                    ##"{"palette": "land", "width": \##(width), "height": 9, "shapes": [{"kind": "box", "ink": 1, "x": 0, "y": 0, "w": \##(width), "h": 9}]}"##)
            }
            $0["carried"] = j(
                ##"{"box": {"plate": "box", "held": "arms", "grip": [9, 8], "setDown": "rocks"}, "##
                    + ##""bag": {"plate": "bag", "held": "arms", "grip": [0, 0]}}"##)
            edit(&$0)
        }
    }

    /// A carried thing may name the plate it stands down as (`CarriedThing.down`): a plate of the theme's, no larger
    /// than a thing held that way may be, since it is drawn where he set it down in place of the thing he held.
    @Test func aDownThatIsNoPlateIsRefused() {
        expectPasses(withCarried())
        let down = withCarried { $0["carried.box.down"] = "bag" }
        expectPasses(down)
        #expect(down.doc?.carried["box"]?.down == "bag")
        #expect(withCarried().doc?.carried["box"]?.down == nil)
        expectOne(withCarried { $0["carried.box.down"] = "nope" }, at: "carried.box.down", saying: #"no plate "nope""#)
        let wide = withCarried { $0["carried.box.down"] = "wide" }
        expectOne(wide, at: "carried.box.down")
        #expect(wide.errors.first?.message.contains("at most 12 × 12 pt") == true, "\(wide.errors)")
    }

    /// The alarm's script needs his hands: no step of a script the alarm names carries a thing or his skis.
    @Test func aStepOfTheAlarmsScriptThatCarriesIsRefused() {
        let launch = withCarried {
            $0["alarm.asking"] = "launch"
            $0["scripts.launch"] = j(
                ##"{"steps": [{"seconds": 1, "place": "rocks", "pose": "light"}, {"seconds": 2, "pose": "hold"}, "##
                    + ##"{"seconds": 1, "pose": "lantern", "alarm": "lit"}, {"seconds": 4, "pose": "lantern", "alarm": "held"}, "##
                    + ##"{"seconds": 1, "pose": "light", "alarm": "back"}]}"##)
        }
        expectPasses(launch)
        let carries: [Any] = [j(##"["box"]"##), "skis"]
        for carry in carries {
            expectOne(
                changed(launch) { $0["scripts.launch.steps[1].carry"] = carry }, at: "scripts.launch.steps[1].carry",
                saying: "the alarm's script needs his hands, and step 1 carries")
        }
    }

    /// The minimal doc with a sending's script `putBy` at the rocks: he sets his rod by, makes the gesture standing
    /// over the marked step, which lasts the gesture, and casts again.
    private func withSending(_ edit: (inout Doc) -> Void = { _ in }) -> Doc {
        withCarried {
            $0["send"] = "putBy"
            $0["scripts.putBy"] = j(
                ##"{"steps": [{"seconds": 0.4, "place": "rocks", "pose": "fish", "show": ["hill"]}, "##
                    + ##"{"seconds": \##(MomentPlayer.length(.send)), "place": "rocks", "pose": "stand", "send": true}, "##
                    + ##"{"seconds": 0.5, "place": "rocks", "pose": "cast"}]}"##)
            edit(&$0)
        }
    }

    /// The steps before the marked one free his hands within the lead, so the gesture is not late for the swarm: a
    /// script whose steps before its mark last longer is refused, in words that name it and the lead.
    @Test func aSendingsScriptLongerBeforeItsStepThanTheLeadIsRefused() {
        expectPasses(withSending())
        #expect(withSending().doc?.send == "putBy")
        #expect(withSending().doc?.scripts["putBy"]?.sendMark == 1)
        expectPasses(withSending { $0["scripts.putBy.steps[0].seconds"] = SceneDocReader.Caps.sendBefore })
        let long = withSending { $0["scripts.putBy.steps[0].seconds"] = SceneDocReader.Caps.sendBefore + 0.1 }
        expectOne(long, at: "scripts.putBy.steps")
        let message = long.errors.first?.message ?? ""
        #expect(message.contains("putBy") && message.contains("\(SceneDocReader.Caps.sendBefore)"), "\(message)")
    }

    /// The gesture is drawn over his standing: the marked step is in pose stand.
    @Test func aSendingsMarkOutsideStandIsRefused() {
        expectOne(withSending { $0["scripts.putBy.steps[1].pose"] = "fish" }, at: "scripts.putBy.steps[1].pose")
    }

    /// The mark is the sending's: on a script the doc does not name for it, it is refused at the step.
    @Test func aSendingsMarkOnAScriptTheDocDoesNotNameIsRefused() {
        expectOne(
            withCarried { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 2, "pose": "stand", "send": true}]}"##) },
            at: "scripts.catch.steps[0].send")
    }

    /// The rest of the sending's script's rules, each refused alone: started by a swarm alone, at one place, with his
    /// hands and his feet free, its one mark after its first step and as long as the gesture.
    @Test func aSendingsScriptIsHeldToItsRules() {
        let cases: [(String, (inout Doc) -> Void)] = [
            ("send", { $0["send"] = "nope" }),
            ("send", { $0["send"] = "catch"; $0["scripts.catch"] = j(##"{"steps": [{"seconds": 2}]}"##) }),
            ("send", { $0["scripts.putBy.waits"] = true }),
            ("send", {
                $0["tracks.day"] = j(##"{"loop": 10, "keys": [{"t": 0, "place": "rocks", "script": "putBy"}]}"##)
            }),
            ("send", { $0["scripts.putBy.steps[2].send"] = true }),
            ("send", { $0["scripts.putBy.steps[1].send"] = nil }),
            ("send", { $0["alarm.asking"] = "putBy" }),
            ("scripts.putBy.steps[0].send", {
                $0["scripts.putBy.steps[0].send"] = true
                $0["scripts.putBy.steps[0].pose"] = "stand"
                $0["scripts.putBy.steps[0].seconds"] = MomentPlayer.length(.send)
                $0["scripts.putBy.steps[1].send"] = nil
            }),
            ("scripts.putBy.steps[1].seconds", { $0["scripts.putBy.steps[1].seconds"] = MomentPlayer.length(.send) - 0.1 }),
            ("scripts.putBy.steps[2].place", { $0["scripts.putBy.steps[2].place"] = nil }),
            ("scripts.putBy.steps[2].hidden", {
                $0["scripts.putBy.steps[2].place"] = nil
                $0["scripts.putBy.steps[2].hidden"] = true
            }),
            ("scripts.putBy.steps[2].carry", { $0["scripts.putBy.steps[2].carry"] = j(##"["box"]"##) }),
        ]
        for (path, edit) in cases {
            let doc = withSending(edit)
            #expect(doc.errors.map(\.path).contains(path), "\(path): \(doc.errors)")
        }
    }

    /// A swarm alone starts the sending's script: a passage that plays it too is refused at the sending, in words
    /// that say so. (A finding of the branch's review.)
    @Test func aSendingsScriptAPassagePlaysIsRefused() {
        let doc = withSending {
            $0["paths"] = j(##"[{"from": "rocks", "to": "nest", "kind": "script", "scripts": {"into": "putBy", "out": "putBy"}}]"##)
        }
        let atSend = doc.errors.filter { $0.path == "send" }.map(\.message)
        #expect(atSend.contains { $0.contains("passage") }, "\(doc.errors)")
    }

    /// A theme baked before the sending opens as before: a doc without it reads, and writes neither the key nor a
    /// step's mark.
    @Test func aDocWithoutASendingReadsAndWritesAsBefore() throws {
        let plain = changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 2, "place": "rocks", "pose": "fish"}]}"##) }
        expectPasses(plain)
        let doc = try #require(plain.doc)
        #expect(doc.send == nil)
        let written = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as? [String: Any])
        #expect(written["send"] == nil)
        let scripts = try #require(written["scripts"] as? [String: Any])
        let step = try #require(((scripts["catch"] as? [String: Any])?["steps"] as? [[String: Any]])?.first)
        #expect(step["send"] == nil)
        #expect(Set(step.keys) == ["seconds", "place", "pose", "show", "hide", "hidden"])
    }

    /// A step that goes to where the run's thing is set down asks a set-down place only of the things the script's
    /// first carrying step names: that step chooses the run's thing, and a later one carries it on or another.
    @Test func onlyTheFirstCarryingStepsThingsNeedASetDown() {
        let steps = { (first: String, later: String) in
            j(
                ##"{"steps": [{"seconds": 1, "place": "rocks", "carry": ["\##(first)"]}, "##
                    + ##"{"seconds": 1, "carry": ["\##(later)"]}, {"seconds": 2, "place": "carried", "pose": "light"}]}"##)
        }
        expectPasses(withCarried { $0["scripts.catch"] = steps("box", "bag") })
        expectOne(
            withCarried { $0["scripts.catch"] = steps("bag", "box") }, at: "scripts.catch.steps[2].place",
            saying: #"a step goes to "carried", where the thing it carries is set down, and "bag" has no setDown"#)
    }

    /// A script a schedule starts lasts no longer than the shortest of its schedules' events, so that the share of
    /// the time its events take is the share it takes, and a hidden step cannot outlast its event.
    @Test func scheduledScriptsFitTheirEvents() {
        let ufo = changed {
            $0["schedules"] = list(schedule("ufo", seconds: 30), schedule("ufo-night", seconds: 31.5))
            $0["scripts.abduction"] = j(
                ##"{"steps": [{"seconds": 5}, {"seconds": 25, "hidden": true}], "schedules": ["ufo", "ufo-night"]}"##)
        }
        expectPasses(ufo)
        expectOne(changed(ufo) { $0["scripts.abduction.steps[1].seconds"] = 25.5 }, at: "scripts.abduction.steps")
        // The catch and the grill run from the signals, as long as they need.
        expectPasses(changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 500}]}"##) })
    }

    @Test func stormSchedulesAreWeather() {
        let gusts = changed {
            $0["schedules"] = list(schedule("gust-9", seconds: 900, windAtLeast: 9), schedule("ufo", seconds: 250))
        }
        expectPasses(gusts)
        expectOne(changed(gusts) { $0["schedules[0].when.windAtLeast"] = 8 }, at: "schedules")
    }

    @Test func schedulesAreWellFormed() {
        let one = changed { $0["schedules"] = list(schedule("ufo")) }
        expectPasses(one)
        expectOne(changed(one) { $0["schedules[0].chance"] = 1.5 }, at: "schedules[0].chance")
        expectOne(changed(one) { $0["schedules[0].seconds"] = 3601 }, at: "schedules[0].seconds")
        expectOne(changed(one) { $0["schedules[0].slotSeconds"] = 1e300 }, at: "schedules[0].slotSeconds")
        expectOne(changed(one) { $0["schedules[0].salt"] = -1 }, at: "schedules[0].salt")
        expectOne(changed(one) { $0["schedules[0].when.months"] = [5, 13] }, at: "schedules[0].when.months[1]")
        expectOne(changed(one) { $0["schedules[0].when.sun"] = "dusk" }, at: "schedules[0].when.sun")
        expectOne(changed(one) { $0["schedules[0].kind"] = "" }, at: "schedules[0].kind")
    }

    @Test func poseNamesAreTheMans() {
        let dance = changed { $0["alarm.pose"] = "dance" }
        expectOne(dance, at: "alarm.pose")
        let message = dance.errors.first?.message ?? ""
        #expect(message.contains("dance"))
        #expect(message.contains("stand"))
        #expect(message.contains("sleep"))
        expectOne(
            changed { $0["tracks.day"] = track(loop: 10, ##"[{"t": 0, "place": "rocks", "pose": "jump"}]"##) },
            at: "tracks.day.keys[0].pose")
    }

    /// `hang` is no pose of his any more (the klump hangs from a tab instead): a theme that names it is refused as
    /// for any unknown pose, and it is not offered among his poses.
    @Test func themeCannotNameHang() {
        let alarm = changed { $0["alarm.pose"] = "hang" }
        expectOne(alarm, at: "alarm.pose")
        let message = alarm.errors.first?.message ?? ""
        #expect(message.contains("one of the man's poses") && message.contains("sleep"), "\(message)")
        #expect(!message.contains("cozydev's own"), "\(message)")
        expectOne(
            changed { $0["routine[0]"] = j(##"{"name": "day", "when": {"all": ["day"]}, "place": "rocks", "pose": "hang"}"##) },
            at: "routine[0].pose")
        expectOne(
            changed { $0["tracks.day"] = track(loop: 10, ##"[{"t": 0, "place": "rocks", "pose": "hang"}]"##) },
            at: "tracks.day.keys[0].pose")
        expectOne(
            changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}, {"seconds": 1, "pose": "hang"}]}"##) },
            at: "scripts.catch.steps[1].pose")
        #expect(!ManPose.allCases.map(\.rawValue).contains("hang"))
    }

    @Test func exactlyOneManLayer() {
        expectOne(changed { $0["layers[3]"] = nil }, at: "layers")
        expectOne(
            changed { $0["layers[4]"] = j(##"{"name": "man2", "kind": "man", "cadence": 1}"##) }, at: "layers[4]")
    }

    @Test func layersTakeTheirKindsFields() {
        let item = ##"[{"id": "x", "plate": "hill", "at": "rocks"}]"##
        expectOne(changed { $0["layers[2].params"] = [String: Any]() }, at: "layers[2].params")
        expectOne(changed { $0["layers[0].items"] = j(item) }, at: "layers[0].items")
        expectOne(changed { $0["layers[3].items"] = j(item) }, at: "layers[3].items")
        expectOne(changed { $0["layers[0].kind"] = "volcano" }, at: "layers[0].kind")
        // A refused kind is the layer's one error: the alarm's beam and the man are not judged on the stand-in.
        expectOne(changed { $0["layers[1].kind"] = "beem" }, at: "layers[1].kind")
        expectOne(changed { $0["layers[3].kind"] = "mna" }, at: "layers[3].kind")
        expectOne(changed { $0["layers[0].cadence"] = 1441 }, at: "layers[0].cadence")
        expectOne(changed { $0["format"] = 2 }, at: "format")
        expectOne(changed { $0["inputs"] = ["hour"] }, at: "inputs")
        // Inputs are capped at 8 as well, though format 1 allows none: past the cap the error is the cap's.
        let eight = changed { $0["inputs"] = Array(repeating: "hour", count: SceneDocReader.Caps.inputs) }
        expectOne(eight, at: "inputs")
        let nine = changed { $0["inputs"] = Array(repeating: "hour", count: SceneDocReader.Caps.inputs + 1) }
        expectOne(nine, at: "inputs")
        #expect(nine.errors.first?.message.contains("at most 8") == true)
        expectOne(
            changed { $0["layers[2].items[0]"] = j(##"{"id": "hill", "sprite": "a", "anchor": {"x": 0, "y": 0}}"##) },
            at: "layers[2].items[0]")
        expectOne(changed { $0["layers[2].items[0].at"] = "rocks" }, at: "layers[2].items[0]")
        expectOne(changed { $0["layers[2].items[0].anchor"] = nil }, at: "layers[2].items[0]")
    }

    @Test func engineParamsAreChecked() {
        let unordered = ##"""
            {"stops": [{"elevation": 10, "top": "#000000", "middle": "#111111", "horizon": "#222222"},
                       {"elevation": 0, "top": "#000000", "middle": "#111111", "horizon": "#222222"}]}
            """##
        expectOne(changed { $0["layers[0].params"] = j(unordered) }, at: "layers[0].params.stops[1].elevation")
        let named = ##"{"stops": [{"elevation": 0, "top": "black", "middle": "#111111", "horizon": "#222222"}]}"##
        expectOne(changed { $0["layers[0].params"] = j(named) }, at: "layers[0].params.stops[0].top")
        expectOne(changed { $0["layers[1].params"] = j(##"{"origin": "lantern"}"##) }, at: "layers[1].params.origin")
        let sea = changed {
            $0["layers[4]"] = j(##"{"name": "sea", "kind": "sea", "cadence": 1, "params": {"lights": ["rocks"]}}"##)
        }
        expectPasses(sea)
        expectOne(
            changed(sea) { $0["layers[4].params.lights"] = Array(repeating: "rocks", count: 5) },
            at: "layers[4].params.lights")
        expectOne(changed(sea) { $0["layers[4].params.lights"] = ["pier"] }, at: "layers[4].params.lights[0]")
        expectPasses(
            changed { $0["layers[4]"] = j(##"{"name": "weather", "kind": "weather", "cadence": 2, "params": {}}"##) })
        #expect(SkyParams.defaultStops.count == 11)
        let last = SkyStop(elevation: 90, top: "#3e6ace", middle: "#4c77d3", horizon: "#a7afe1")
        #expect(SkyParams.defaultStops.last == last)
    }

    @Test func theSkysKindsReadTheirParams() throws {
        let given = changed {
            $0["layers[0].params"] = j(##"{"saturation": 1.35}"##)
            $0["layers[4]"] = j(##"{"name": "sun", "kind": "sun", "cadence": 24, "params": {"radius": 2.5, "pitch": 4}}"##)
            $0["layers[5]"] = j(##"{"name": "moon", "kind": "moon", "cadence": 24, "params": {"radius": 3}}"##)
            $0["layers[6]"] = j(##"{"name": "stars", "kind": "stars", "cadence": 2, "params": {"cell": 40, "lineWidth": 2}}"##)
            $0["layers[7]"] = j(##"{"name": "aurora", "kind": "aurora", "cadence": 2, "params": {}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[0].params == .sky(SkyParams(saturation: 1.35)))
        #expect(doc.layers[4].params == .sun(SunParams(radius: 2.5, pitch: 4)))
        #expect(doc.layers[5].params == .moon(MoonParams(radius: 3)))
        #expect(doc.layers[6].params == .stars(StarsParams(cell: 40, lineWidth: 2)))
        #expect(doc.layers[7].params == .aurora(AuroraParams()))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)

        // Absent, each is nil, which is solar-clawd's value, and the sky's stops as given.
        let bare = changed {
            $0["layers[4]"] = j(##"{"name": "sun", "kind": "sun", "cadence": 24, "params": {}}"##)
            $0["layers[5]"] = j(##"{"name": "stars", "kind": "stars", "cadence": 2, "params": {}}"##)
        }
        let plain = try #require(bare.doc, "\(bare.errors)")
        #expect(plain.layers[4].params == .sun(SunParams()))
        #expect(plain.layers[5].params == .stars(StarsParams()))
        #expect(SunParams.defaultRadius == 1.9 && SunParams.defaultPitch == 3)
        #expect(MoonParams.defaultRadius == 2)
        #expect(StarsParams.defaultCell == 37 && StarsParams.defaultLineWidth == 1)
        #expect(SkyParams.defaultSaturation == 1.35)
        #expect(MoonParams.radii == 0.5...8)

        expectOne(changed { $0["layers[0].params"] = j(##"{"saturation": 3}"##) }, at: "layers[0].params.saturation")
        let sun = ##"{"name": "sun", "kind": "sun", "cadence": 24, "params": "##
        expectOne(changed { $0["layers[4]"] = j(sun + ##"{"radius": 0.1}}"##) }, at: "layers[4].params.radius")
        expectOne(changed { $0["layers[4]"] = j(sun + ##"{"pitch": 2}}"##) }, at: "layers[4].params.pitch")
        let moon = ##"{"name": "moon", "kind": "moon", "cadence": 24, "params": {"radius": 9}}"##
        expectOne(changed { $0["layers[4]"] = j(moon) }, at: "layers[4].params.radius")
        let stars = ##"{"name": "stars", "kind": "stars", "cadence": 2, "params": "##
        expectOne(changed { $0["layers[4]"] = j(stars + ##"{"cell": 4}}"##) }, at: "layers[4].params.cell")
        expectOne(changed { $0["layers[4]"] = j(stars + ##"{"lineWidth": 0.5}}"##) }, at: "layers[4].params.lineWidth")
        expectOne(changed { $0["layers[4]"] = j(stars + ##"{"radius": 2}}"##) }, at: "layers[4].params.radius")
    }

    @Test func theWeathersKindsReadTheirParams() throws {
        let given = changed {
            $0["layers[1].params"] = j(
                ##"{"origin": "rocks", "size": 30, "asking": "#ff0000", "done": "#ffffff", "urgent": "#ff8800"}"##)
            $0["layers[4]"] = j(
                ##"{"name": "fire", "kind": "fire", "cadence": 2, "params": {"at": "rocks", "when": {"all": ["compacting"]}, "size": 20}}"##)
            $0["layers[5]"] = j(
                ##"{"name": "smoke", "kind": "smoke", "cadence": 1, "params": {"at": "rocks", "size": 20, "strength": 0.45}}"##)
            $0["layers[6]"] = j(##"{"name": "sea", "kind": "sea", "cadence": 1, "params": {"lights": ["rocks"]}}"##)
            $0["layers[7]"] = j(##"{"name": "clouds", "kind": "clouds", "cadence": 1, "params": {}}"##)
            $0["layers[8]"] = j(##"{"name": "rain", "kind": "weather", "cadence": 1, "params": {"lightning": false}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[1].params == .beam(BeamParams(origin: "rocks", size: 30, asking: "#ff0000", done: "#ffffff", urgent: "#ff8800")))
        #expect(doc.layers[4].params == .fire(FireParams(at: "rocks", when: StateCondition(all: ["compacting"]), size: 20)))
        #expect(doc.layers[5].params == .smoke(SmokeParams(at: "rocks", size: 20, strength: 0.45)))
        #expect(doc.layers[6].params == .sea(SeaParams(lights: ["rocks"])))
        #expect(doc.layers[7].params == .clouds(CloudParams()))
        #expect(doc.layers[8].params == .weather(WeatherParams(lightning: false)))
        #expect(WeatherParams().lightning == nil && WeatherParams.defaultLightning, "lightning is on unless a theme says not")
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)

        // Absent, each is nil, which is solar-clawd's value.
        #expect(BeamParams.defaultSize == 1.95 && SmokeParams.defaultStrength == 0.9)
        #expect(BeamParams.defaultAsking == "#ff6c2f" && BeamParams.defaultDone == "#fff7e6")
        #expect(BeamParams.defaultUrgent == "#f2352a", "redder than asking's orange (R26b)")

        expectOne(
            changed { $0["layers[4]"] = j(##"{"name": "rain", "kind": "weather", "cadence": 1, "params": {"lightning": "no"}}"##) },
            at: "layers[4].params.lightning")
        expectOne(changed { $0["layers[1].params"] = j(##"{"size": 1}"##) }, at: "layers[1].params.size")
        expectOne(changed { $0["layers[1].params"] = j(##"{"asking": "orange"}"##) }, at: "layers[1].params.asking")
        expectOne(changed { $0["layers[1].params"] = j(##"{"done": "#fff"}"##) }, at: "layers[1].params.done")
        expectOne(changed { $0["layers[1].params"] = j(##"{"urgent": "#12345g"}"##) }, at: "layers[1].params.urgent")
        let fire = ##"{"name": "fire", "kind": "fire", "cadence": 2, "params": "##
        expectOne(changed { $0["layers[4]"] = j(fire + ##"{"at": "nowhere"}}"##) }, at: "layers[4].params.at")
        expectOne(changed { $0["layers[4]"] = j(fire + ##"{"size": 600}}"##) }, at: "layers[4].params.size")
        expectOne(
            changed { $0["layers[4]"] = j(fire + ##"{"when": {"all": ["burning"]}}}"##) }, at: "layers[4].params.when.all[0]")
        let smoke = ##"{"name": "smoke", "kind": "smoke", "cadence": 1, "params": "##
        expectOne(changed { $0["layers[4]"] = j(smoke + ##"{"strength": 1.5}}"##) }, at: "layers[4].params.strength")
        expectOne(changed { $0["layers[4]"] = j(smoke + ##"{"at": "nowhere"}}"##) }, at: "layers[4].params.at")
        expectOne(changed { $0["layers[4]"] = j(smoke + ##"{"colour": "#ffffff"}}"##) }, at: "layers[4].params.colour")
    }

    /// A lights layer with the given params, as JSON text.
    private func lights(_ params: String) -> Any {
        j(##"{"name": "lights", "kind": "lights", "cadence": 2, "params": \##(params)}"##)
    }

    private func light(_ extra: String = "") -> String {
        ##"{"at": "rocks", "color": "#6bf2d1", "radius": 22, "strength": 0.36\##(extra)}"##
    }

    @Test func aLightsLayerReads() throws {
        let read = changed {
            $0["layers[4]"] = lights(
                ##"{"fade": 4, "lights": [{"at": "rocks", "color": "#6bf2d1", "radius": 22, "strength": 0.36, "breath": {"seconds": 18, "depth": 0.5, "late": 0.35}, "when": {"all": ["dark"]}}, {"at": "rocks", "color": "#ff9938", "radius": 20, "strength": 0.34, "breath": {"seconds": 13.5, "depth": 0.4}, "when": {"all": ["dark", "not-asleep"]}}]}"##)
        }
        let doc = try #require(read.doc, "\(read.errors)")
        #expect(doc.layers[4].kind == .lights && doc.layers[4].kind.isEngine)
        guard case .lights(let params)? = doc.layers[4].params else { Issue.record("not lights"); return }
        #expect(params.fade == 4 && params.lights.count == 2)
        #expect(params.lights[0].breath == Breath(seconds: 18, depth: 0.5, late: 0.35))
        #expect(params.lights[0].when == StateCondition(all: ["dark"]))
        #expect(params.lights[1].breath == Breath(seconds: 13.5, depth: 0.4, late: nil))
        #expect(params.lights[1].color == "#ff9938" && params.lights[1].radius == 20 && params.lights[1].strength == 0.34)
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        let bare = changed { $0["layers[4]"] = lights("{\"lights\": [\(light())]}") }
        let bareDoc = try #require(bare.doc, "\(bare.errors)")
        guard case .lights(let bareParams)? = bareDoc.layers[4].params else { Issue.record("not lights"); return }
        #expect(bareParams.fade == nil && bareParams.lights[0].breath == nil && bareParams.lights[0].when == nil)
    }

    @Test func aLightsLayerIsAskedOnACadenceAndHasItsLights() {
        let still = changed {
            $0["layers[4]"] = j("{\"name\": \"lights\", \"kind\": \"lights\", \"cadence\": 0, \"params\": {\"lights\": [\(self.light())]}}")
        }
        expectOne(still, at: "layers[4].cadence", saying: "a lights layer is asked on a cadence of 1...1440 ticks, not 0")
        let bare = changed { $0["layers[4]"] = j(##"{"name": "lights", "kind": "lights", "cadence": 2}"##) }
        expectOne(bare, at: "layers[4].params", saying: "a lights layer needs its lights, 1...16")
    }

    @Test func aLightsLayerNeedsOneToSixteenLights() {
        expectOne(changed { $0["layers[4]"] = lights(##"{"lights": []}"##) }, at: "layers[4].params.lights")
        let seventeen = Array(repeating: light(), count: 17).joined(separator: ", ")
        expectOne(changed { $0["layers[4]"] = lights("{\"lights\": [\(seventeen)]}") }, at: "layers[4].params.lights")
        let sixteen = Array(repeating: light(), count: 16).joined(separator: ", ")
        #expect(changed { $0["layers[4]"] = lights("{\"lights\": [\(sixteen)]}") }.errors.isEmpty)
    }

    @Test func aLightsRadiusStrengthFadeAndBreathAreHeldToTheirRanges() {
        func one(_ field: String, _ value: String, at path: String) {
            let text = light().replacingOccurrences(of: field, with: value)
            expectOne(changed { $0["layers[4]"] = lights("{\"lights\": [\(text)]}") }, at: "layers[4].params.lights[0]." + path)
        }
        one(##""radius": 22"##, ##""radius": 3.9"##, at: "radius")
        one(##""radius": 22"##, ##""radius": 64.1"##, at: "radius")
        one(##""strength": 0.36"##, ##""strength": -0.01"##, at: "strength")
        one(##""strength": 0.36"##, ##""strength": 0.61"##, at: "strength")
        for fade in ["-1", "30.5"] {
            expectOne(
                changed { $0["layers[4]"] = lights("{\"fade\": \(fade), \"lights\": [\(light())]}") },
                at: "layers[4].params.fade")
        }
        for (breath, path) in [
            (##"{"seconds": 3.9, "depth": 0.5}"##, "seconds"), (##"{"seconds": 601, "depth": 0.5}"##, "seconds"),
            (##"{"seconds": 18, "depth": 1.1}"##, "depth"), (##"{"seconds": 18, "depth": 0.5, "late": 1.1}"##, "late"),
        ] {
            let text = light(##", "breath": \##(breath)"##)
            expectOne(
                changed { $0["layers[4]"] = lights("{\"lights\": [\(text)]}") },
                at: "layers[4].params.lights[0].breath." + path)
        }
    }

    @Test func aLightsPlaceColourAndAtomsAreChecked() {
        func one(_ text: String, at path: String) {
            expectOne(changed { $0["layers[4]"] = lights("{\"lights\": [\(text)]}") }, at: "layers[4].params.lights[0]." + path)
        }
        one(light().replacingOccurrences(of: "rocks", with: "nowhere"), at: "at")
        one(light().replacingOccurrences(of: "#6bf2d1", with: "#12345"), at: "color")
        one(light().replacingOccurrences(of: "#6bf2d1", with: "teal"), at: "color")
        one(light(##", "when": {"all": ["no-such-atom"]}"##), at: "when.all[0]")
    }

    @Test func aLightsUnknownKeyIsRefused() {
        expectOne(
            changed { $0["layers[4]"] = lights("{\"lights\": [\(light(", \"glow\": 1"))]}") },
            at: "layers[4].params.lights[0].glow")
        let breath = light(##", "breath": {"seconds": 18, "depth": 0.5, "wobble": 2}"##)
        expectOne(
            changed { $0["layers[4]"] = lights("{\"lights\": [\(breath)]}") },
            at: "layers[4].params.lights[0].breath.wobble")
        expectOne(changed { $0["layers[4]"] = lights("{\"lights\": [\(light())], \"glow\": 1}") }, at: "layers[4].params.glow")
    }

    @Test func aLightsWhenThatNamesCompactingCounts() throws {
        let read = changed {
            $0["layers[4]"] = lights("{\"lights\": [\(light(##", "when": {"all": ["not-compacting"]}"##))]}")
        }
        let doc = try #require(read.doc, "\(read.errors)")
        #expect(doc.namesCompacting)
        let plain = changed { $0["layers[4]"] = lights("{\"lights\": [\(light())]}") }
        #expect(try #require(plain.doc, "\(plain.errors)").namesCompacting == false)
    }

    /// A weather layer with the given params, as JSON text.
    private func rain(_ params: String) -> Any {
        j(##"{"name": "rain", "kind": "weather", "cadence": 1, "params": \##(params)}"##)
    }

    /// A weather layer names the lines the rain lands hard on, each between two anchors, which may be any pixel.
    @Test func aWeatherLayerNamesWhereRainLands() throws {
        let read = changed {
            $0["layers[4]"] = rain(
                ##"{"lands": [{"from": {"x": 126, "y": 194, "fromRight": true}, "to": {"x": 103, "y": 194, "fromRight": true}}, {"from": {"x": 7, "y": -3}, "to": {"x": 7, "y": 21}}]}"##)
        }
        expectPasses(read)
        let lands = [
            RainLand(from: Anchor(x: 126, y: 194, fromRight: true), to: Anchor(x: 103, y: 194, fromRight: true)),
            RainLand(from: Anchor(x: 7, y: -3), to: Anchor(x: 7, y: 21)),
        ]
        let doc = try #require(read.doc)
        #expect(doc.layers[4].params == .weather(WeatherParams(lands: lands)))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        // Without them a weather layer reads as before, and is written without the key.
        #expect(WeatherParams().lands == nil)
        let bare = String(decoding: try JSONEncoder().encode(WeatherParams(lightning: false)), as: UTF8.self)
        #expect(bare == ##"{"lightning":false}"##)
        expectOne(
            changed { $0["layers[4]"] = rain(##"{"lands": [{"from": {"x": 1, "y": 2}}]}"##) }, at: "layers[4].params.lands[0].to")
        expectOne(
            changed { $0["layers[4]"] = rain(##"{"lands": [{"from": {"x": 1, "y": 2}, "to": {"x": 3, "y": 2}, "at": "rocks"}]}"##) },
            at: "layers[4].params.lands[0].at")
    }

    /// A weather layer may say that all that falls is snow; another name is refused, and a layer without the key
    /// lets fall what the weather says.
    @Test func aWeatherLayerMayTurnItsRainToSnow() throws {
        let read = changed { $0["layers[4]"] = rain(##"{"falls": "snow"}"##) }
        expectPasses(read)
        let doc = try #require(read.doc)
        #expect(doc.layers[4].params == .weather(WeatherParams(falls: .snow)))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        let hail = changed { $0["layers[4]"] = rain(##"{"falls": "hail"}"##) }
        expectOne(hail, at: "layers[4].params.falls")
        #expect(hail.errors.first?.message.contains(##""hail" is not"##) == true, "\(hail.errors)")
        let plain = try #require(changed { $0["layers[4]"] = rain(##"{"lightning": false}"##) }.doc)
        guard case .weather(let params)? = plain.layers[4].params else {
            Issue.record("not a weather layer")
            return
        }
        #expect(params.falls == nil)
    }

    @Test func nineLandsAreRefused() {
        func lands(_ count: Int) -> String {
            let each = (0..<count).map { ##"{"from": {"x": \##($0), "y": 0}, "to": {"x": \##($0), "y": 9}}"## }
            return ##"{"lands": [\##(each.joined(separator: ", "))]}"##
        }
        #expect(SceneDocReader.Caps.rainLands == 8)
        expectPasses(changed { $0["layers[4]"] = rain(lands(8)) })
        expectOne(changed { $0["layers[4]"] = rain(lands(9)) }, at: "layers[4].params.lands")
    }

    @Test func aLandOfNoLengthIsRefused() {
        expectOne(
            changed { $0["layers[4]"] = rain(##"{"lands": [{"from": {"x": 5, "y": 9}, "to": {"x": 5, "y": 9}}]}"##) },
            at: "layers[4].params.lands[0]")
        // The same point counted from the other side is another point.
        expectPasses(
            changed { $0["layers[4]"] = rain(##"{"lands": [{"from": {"x": 5, "y": 9}, "to": {"x": 5, "y": 9, "fromRight": true}}]}"##) })
    }

    @Test func aLandOutsideTheCoordinatesIsRefused() {
        expectOne(
            changed { $0["layers[4]"] = rain(##"{"lands": [{"from": {"x": 5000, "y": 9}, "to": {"x": 5, "y": 9}}]}"##) },
            at: "layers[4].params.lands[0].from.x")
        expectOne(
            changed { $0["layers[4]"] = rain(##"{"lands": [{"from": {"x": 5, "y": 9}, "to": {"x": 5, "y": -4097}}]}"##) },
            at: "layers[4].params.lands[0].to.y")
    }

    /// A fire layer may carry its own smoke, read and checked as a smoke layer's params are, so a grill's fire and
    /// smoke take one layer.
    @Test func aFireCarriesItsSmoke() throws {
        let fire = ##"{"name": "fire", "kind": "fire", "cadence": 1, "params": {"at": "rocks", "smoke": "##
        let read = changed { $0["layers[4]"] = j(fire + ##"{"at": "rocks", "when": {"all": ["compacting"]}, "strength": 0.45}}}"##) }
        expectPasses(read)
        #expect(
            read.doc?.layers[4].params
                == .fire(FireParams(
                    at: "rocks", smoke: SmokeParams(at: "rocks", when: StateCondition(all: ["compacting"]), strength: 0.45))))
        expectOne(changed { $0["layers[4]"] = j(fire + ##"{"strength": 1.5}}}"##) }, at: "layers[4].params.smoke.strength")
        expectOne(changed { $0["layers[4]"] = j(fire + ##"{"at": "nowhere"}}}"##) }, at: "layers[4].params.smoke.at")
        expectOne(changed { $0["layers[4]"] = j(fire + ##"{"size": 600}}}"##) }, at: "layers[4].params.smoke.size")
        expectOne(
            changed { $0["layers[4]"] = j(fire + ##"{"when": {"all": ["burning"]}}}}"##) },
            at: "layers[4].params.smoke.when.all[0]")
        expectOne(changed { $0["layers[4]"] = j(fire + ##"{"colour": "#ffffff"}}}"##) }, at: "layers[4].params.smoke.colour")
    }

    /// The lantern's glass (ruling R31): a rect from the beam's origin, or from a place of its own, which the beam's
    /// layer fills with the light while it is on.
    @Test func theBeamsLampIsRead() throws {
        let given = changed {
            $0["layers[1].params"] = j(##"{"origin": "rocks", "lamp": {"x": -6, "y": -8.5, "w": 12, "h": 10}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[1].params == .beam(BeamParams(origin: "rocks", lamp: BeamLamp(x: -6, y: -8.5, w: 12, h: 10))))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        let placed = changed {
            $0["layers[1].params"] = j(##"{"lamp": {"at": "rocks", "x": 0, "y": 0, "w": 1, "h": 512}}"##)
        }
        let atPlace = try #require(placed.doc, "\(placed.errors)")
        #expect(atPlace.layers[1].params == .beam(BeamParams(lamp: BeamLamp(at: "rocks", x: 0, y: 0, w: 1, h: 512))))

        func lamp(_ text: String) -> Doc { changed { $0["layers[1].params"] = j(##"{"lamp": \##(text)}"##) } }
        expectOne(lamp(##"{"at": "pier", "x": 0, "y": 0, "w": 4, "h": 4}"##), at: "layers[1].params.lamp.at")
        expectOne(lamp(##"{"x": 0, "y": 0, "w": 0.5, "h": 4}"##), at: "layers[1].params.lamp.w")
        expectOne(lamp(##"{"x": 0, "y": 0, "w": 4, "h": 600}"##), at: "layers[1].params.lamp.h")
        expectOne(lamp(##"{"x": -513, "y": 0, "w": 4, "h": 4}"##), at: "layers[1].params.lamp.x")
        expectOne(lamp(##"{"x": 0, "y": 600, "w": 4, "h": 4}"##), at: "layers[1].params.lamp.y")
        expectOne(lamp(##"{"x": 0, "y": 0, "w": 4, "h": 4, "colour": "#ffffff"}"##), at: "layers[1].params.lamp.colour")
        expectOne(lamp(##"{"x": 0, "y": 0, "w": 4}"##), at: "layers[1].params.lamp.h")
    }

    /// A beam layer with no ray (ruling R51): only its lamp lights, steadily in the alarm's colour, as a window does,
    /// so it needs a lamp; left out, the ray is there as solar-clawd's is.
    @Test func aBeamMayHaveNoRay() throws {
        let given = changed {
            $0["layers[1].params"] = j(##"{"ray": false, "lamp": {"x": -8, "y": -8, "w": 16, "h": 16}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[1].params == .beam(BeamParams(lamp: BeamLamp(x: -8, y: -8, w: 16, h: 16), ray: false)))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        #expect(BeamParams().ray == nil && BeamParams.defaultRay, "the ray is there unless a theme says not")

        expectOne(changed { $0["layers[1].params"] = j(##"{"ray": false}"##) }, at: "layers[1].params.ray")
        expectOne(changed { $0["layers[1].params"] = j(##"{"ray": "no"}"##) }, at: "layers[1].params.ray")
        let rayed = try #require(changed { $0["layers[1].params"] = j(##"{"ray": true}"##) }.doc)
        #expect(rayed.layers[1].params == .beam(BeamParams(ray: true)))
    }

    @Test func platesStandStill() {
        let tracked = changed {
            $0["tracks.drift"] = track(loop: 10, ##"[{"t": 0, "place": "rocks"}]"##)
            $0["layers[2].items[0].anchor"] = nil
            $0["layers[2].items[0].track"] = "drift"
        }
        expectOne(tracked, at: "layers[2].items[0].track")
        let counted = changed {
            $0["layers[2].items[0].anchor"] = nil
            $0["layers[2].items[0].count"] = j(##"{"signal": "contextTenths", "from": "rocks", "to": "rocks"}"##)
        }
        expectOne(counted, at: "layers[2].items[0].count")
    }

    @Test func spritesNeverCoarsen() throws {
        let coarse = changed(withSprites()) {
            $0["layers[2].coarsens"] = true
            $0["layers[3].coarsens"] = true
            $0["layers[4].coarsens"] = true
        }
        let doc = try #require(coarse.doc)
        let coarsens: [Bool] = doc.layers.map(\.coarsens)
        #expect(coarsens == [true, true, false, false, false])
        let quiet = try #require(changed { $0["layers[0].coarsens"] = false }.doc)
        #expect(quiet.layers[0].coarsens == false)
    }

    @Test func unknownKeysAreErrors() {
        let doc = changed {
            $0["horizn"] = 0.4
            $0["plates.hill.colour"] = 1
            $0["plates.hill.shapes[0].w"] = 3
            $0["layers[2].items[0].ancor"] = j(##"{"x": 0, "y": 0}"##)
            $0["layers[0].params"] = j(##"{"stopz": []}"##)
            $0["schedules"] = list(schedule("ufo"))
            $0["schedules[0].when.windAtleast"] = 9
            $0["alarm.posture"] = "stand"
        }
        let errors = doc.errors
        let expected: Set<String> = [
            "horizn", "plates.hill.colour", "plates.hill.shapes[0].w", "layers[2].items[0].ancor",
            "layers[0].params.stopz", "schedules[0].when.windAtleast", "alarm.posture",
        ]
        #expect(Set(errors.map(\.path)) == expected)
        #expect(errors.count == 7)
    }

    @Test func pathsConnectEveryPlaceTheManUses() {
        let lonely = changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0}"##)
            $0["routine"] = j(##"[{"name": "fish", "when": {"all": ["day"]}, "place": "spot"}]"##)
        }
        expectOne(lonely, at: "routine[0].place")
        expectPasses(changed(lonely) { $0["paths"] = j(##"[{"from": "spot", "to": "rocks", "kind": "walk"}]"##) })
        let scripted = changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0}"##)
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "place": "spot"}]}"##)
        }
        expectOne(scripted, at: "scripts.catch.steps[0].place")
        let tracked = changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0}"##)
            $0["tracks.day"] = track(loop: 90, ##"[{"t": 0, "place": "rocks"}, {"t": 44, "place": "spot", "walk": true}]"##)
            $0["routine"] = j(##"[{"name": "day", "when": {"all": ["day"]}, "track": "day"}]"##)
        }
        expectOne(tracked, at: "tracks.day.keys[1].place")
        expectOne(changed { $0["paths"] = j(##"[{"from": "rocks", "to": "rocks", "kind": "walk"}]"##) }, at: "paths[0]")
    }

    // MARK: The passages

    /// The minimal doc with a foot and a nest at one anchor and a place `far` a walk from the foot (paths[0]); a script
    /// edge (paths[1]) joins the foot to the nest and plays `in` going in, `out` or `outQuick` coming out.
    private func withPassage(_ edit: (inout Doc) -> Void = { _ in }) -> Doc {
        changed {
            $0["places.far"] = j(##"{"x": 300, "y": 0, "fromRight": true}"##)
            $0["places.foot"] = j(##"{"x": 200, "y": 0, "fromRight": true}"##)
            $0["places.nest"] = j(##"{"x": 200, "y": 0, "fromRight": true}"##)
            let scripts = ##"{"into": "in", "out": "out", "outQuick": "outQuick"}"##
            $0["paths"] = j(
                ##"[{"from": "far", "to": "foot", "kind": "walk"}, "##
                    + ##"{"from": "foot", "to": "nest", "kind": "script", "scripts": \##(scripts)}]"##)
            $0["scripts.in"] = j(##"{"steps": [{"seconds": 0.5, "pose": "sit"}, {"seconds": 0.5, "pose": "lie"}]}"##)
            $0["scripts.out"] = j(##"{"steps": [{"seconds": 1, "pose": "sit"}]}"##)
            $0["scripts.outQuick"] = j(##"{"steps": [{"seconds": 0.25, "pose": "sit"}]}"##)
            edit(&$0)
        }
    }

    /// Among the errors, one at `path` whose message names `named`.
    private func expectRefused(
        _ doc: Doc, at path: String, naming named: [String], sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let errors = doc.errors
        #expect(
            errors.contains { error in error.path == path && named.allSatisfy { error.message.contains($0) } },
            "\(errors)", sourceLocation: sourceLocation)
    }

    /// A script edge reads with the scripts it names, and a file baked before passages reads as it did: an edge
    /// without scripts has none, and writes none back.
    @Test func aScriptEdgeReadsWithItsScripts() throws {
        let passage = withPassage()
        expectPasses(passage)
        let doc = try #require(passage.doc)
        #expect(doc.paths[1].kind == .script)
        #expect(doc.paths[1].scripts == PathScripts(into: "in", out: "out", outQuick: "outQuick"))
        #expect(doc.passageScripts == ["in", "out", "outQuick"])
        #expect(doc.seconds(ofScript: "in") == 1)
        #expect(doc.paths[0].scripts == nil)
        let encoded = try JSONEncoder().encode(doc)
        #expect(try SceneDocReader.read(encoded).get() == doc)
        let paths = try #require((try JSONSerialization.jsonObject(with: encoded) as? [String: Any])?["paths"] as? [[String: Any]])
        #expect(paths[0]["scripts"] == nil)
        #expect(try #require(Doc().doc).passageScripts.isEmpty)
    }

    /// A passage's script plays in a moment: its steps take at most `Caps.passageSeconds` together.
    @Test func aPassageLongerThanItsCapIsRefused() {
        let cap = SceneDocReader.Caps.passageSeconds
        expectPasses(withPassage { $0["scripts.out.steps[0].seconds"] = cap })
        expectRefused(
            withPassage { $0["scripts.out.steps[0].seconds"] = cap + 0.25 }, at: "scripts.out.steps",
            naming: ["out", "foot", "nest"])
    }

    /// A passage's script has him where he stands, in sight, in its own poses: no step carries him off, rides, walks
    /// to a place, hides or lifts him, or carries a thing.
    @Test func aPassageThatCarriesOrMovesHimIsRefused() {
        expectRefused(withPassage { $0["scripts.in.steps[0].carry"] = "skis" }, at: "scripts.in.steps[0].carry", naming: ["in"])
        let ride = withPassage {
            $0["tracks.ride"] = track(loop: 60, ##"[{"t": 0, "place": "foot"}, {"t": 5, "place": "far"}]"##)
            $0["scripts.in.steps[0].ride"] = "ride"
        }
        expectRefused(ride, at: "scripts.in.steps[0].ride", naming: ["in"])
        expectRefused(withPassage { $0["scripts.in.steps[0].place"] = "far" }, at: "scripts.in.steps[0].place", naming: ["in"])
    }

    /// The foot and the nest share a pixel at every window size, so he never moves on a passage: same x, y and side.
    @Test func aPassageBetweenTwoPixelsIsRefused() {
        let step = SceneGrid.manScale
        let off = withPassage { $0["places.nest.x"] = 200 + step }
        expectRefused(off, at: "paths[1]", naming: ["foot", "nest"])
        let otherSide = withPassage { $0["places.nest.fromRight"] = false }
        expectRefused(otherSide, at: "paths[1]", naming: ["foot", "nest"])
    }

    /// The nest is reached by its passage alone, so he never walks into it or out of it.
    @Test func aNestWithAnotherEdgeIsRefused() {
        let walked = withPassage {
            $0["paths[2]"] = j(##"{"from": "far", "to": "nest", "kind": "walk"}"##)
        }
        expectRefused(walked, at: "paths[2]", naming: ["nest"])
    }

    /// A passage draws nothing in his hands, so a script step that carries a thing into a nest is refused: it would
    /// vanish at the foot in plain sight. (A bug the branch's review found.)
    @Test func aStepThatCarriesIntoANestIsRefused() {
        let fetch = withPassage {
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 5, "place": "nest", "carry": "skis"}]}"##)
            $0["paths[2]"] = j(##"{"from": "rocks", "to": "far", "kind": "walk"}"##)
        }
        expectRefused(fetch, at: "scripts.catch.steps[0].carry", naming: ["nest"])
        expectPasses(withPassage {
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": 5, "place": "foot", "carry": "skis"}]}"##)
            $0["paths[2]"] = j(##"{"from": "rocks", "to": "far", "kind": "walk"}"##)
        })
    }

    /// A passage's script is started by its passage alone: no key of a track names it and it names no schedule.
    @Test func aPassageScriptSomethingElseStartsIsRefused() {
        let keyed = withPassage {
            $0["tracks.day"] = track(loop: 90, ##"[{"t": 0, "place": "rocks"}, {"t": 10, "place": "rocks", "script": "in"}]"##)
            $0["routine"] = j(##"[{"name": "day", "when": {"all": ["day"]}, "track": "day"}]"##)
        }
        expectRefused(keyed, at: "paths[1].scripts.into", naming: ["in", "foot", "nest"])
        let scheduled = withPassage {
            $0["schedules"] = list(schedule("gust", seconds: 60))
            $0["scripts.out.schedules"] = j(##"["gust"]"##)
        }
        expectRefused(scheduled, at: "paths[1].scripts.out", naming: ["out", "foot", "nest"])
    }

    /// A script edge names the script that takes him in and the one that takes him out; without either it is refused.
    @Test func aScriptEdgeWithoutItsWayOutIsRefused() {
        let inOnly = withPassage { $0["paths[1].scripts"] = j(##"{"into": "in"}"##) }
        expectRefused(inOnly, at: "paths[1].scripts.out", naming: [])
        let none = withPassage { $0["paths[1].scripts"] = nil }
        expectRefused(none, at: "paths[1]", naming: ["foot", "nest"])
    }

    // MARK: The spots

    /// The minimal doc with a tea place a walk from the alarm's rocks and a garden 50 scene pixels long, all
    /// counted from the right edge, where the left end has the larger x.
    private func withSpots() -> Doc {
        changed {
            $0["places.tea"] = j(##"{"x": 130, "y": 0, "fromRight": true}"##)
            $0["places.gardenLeft"] = j(##"{"x": 300, "y": 2, "fromRight": true}"##)
            $0["places.gardenRight"] = j(##"{"x": 250, "y": 5, "fromRight": true}"##)
            $0["paths"] = j(##"[{"from": "rocks", "to": "tea", "kind": "walk"}]"##)
            $0["spots"] = j(##"{"tea": "tea", "garden": ["gardenLeft", "gardenRight"]}"##)
        }
    }

    @Test func spotsAreRead() throws {
        let read = withSpots()
        expectPasses(read)
        let doc = try #require(read.doc)
        #expect(doc.format == 1)
        #expect(doc.spots == Spots(tea: "tea", garden: ["gardenLeft", "gardenRight"]))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        #expect(Spots.gardenLength == 56)
        // Each of the two is optional, and so is having neither.
        #expect(changed(withSpots()) { $0["spots.garden"] = nil }.doc?.spots == Spots(tea: "tea"))
        #expect(changed(withSpots()) { $0["spots.tea"] = nil }.doc?.spots == Spots(garden: ["gardenLeft", "gardenRight"]))
        #expect(changed(withSpots()) { $0["spots"] = j("{}") }.doc?.spots == Spots())
        expectOne(changed(withSpots()) { $0["spots.coffee"] = "tea" }, at: "spots.coffee", saying: ##"unknown key "coffee""##)
    }

    /// The tea place with three rail spots, all joined to it by walk edges, the last one the tea place itself, and a door
    /// from the alarm's rocks to it: the rail's floor is left by a door only.
    private func withRail(_ edit: (inout Doc) -> Void = { _ in }) -> Doc {
        changed(withSpots()) {
            $0["places.railLeft"] = j(##"{"x": 150, "y": 0, "fromRight": true}"##)
            $0["places.railRight"] = j(##"{"x": 110, "y": 0, "fromRight": true}"##)
            $0["paths"] = j(
                ##"[{"from": "rocks", "to": "tea", "kind": "door", "seconds": 4}, {"from": "tea", "to": "railLeft", "kind": "walk"}, {"from": "railRight", "to": "tea", "kind": "walk"}]"##
            )
            $0["spots.teaFacingRight"] = true
            $0["spots.railTall"] = 6
            $0["spots.tableTall"] = 10
            $0["spots.rail"] = j(
                ##"[{"place": "railLeft", "facingRight": true}, {"place": "tea", "facingRight": false}, {"place": "railRight", "facingRight": true}]"##
            )
            edit(&$0)
        }
    }

    /// He may have his mug anywhere on the rail's floor, and a passage keeps him in sight in its own poses: a passage
    /// whose foot is on the floor is refused. (A bug the branch's review found.)
    @Test func aPassageFromTheTeasRailIsRefused() {
        let nested = withRail {
            $0["places.nest"] = j(##"{"x": 150, "y": 0, "fromRight": true}"##)
            $0["paths[3]"] = j(##"{"from": "railLeft", "to": "nest", "kind": "script", "scripts": {"into": "in", "out": "out"}}"##)
            $0["scripts.in"] = j(##"{"steps": [{"seconds": 0.5, "pose": "sit"}]}"##)
            $0["scripts.out"] = j(##"{"steps": [{"seconds": 0.5, "pose": "stand"}]}"##)
        }
        expectRefused(nested, at: "paths[3]", naming: ["nest", "rail"])
    }

    @Test func railSpotsAreRead() throws {
        let read = withRail()
        expectPasses(read)
        let doc = try #require(read.doc)
        #expect(
            doc.spots?.rail == [
                RailSpot(place: "railLeft", facingRight: true), RailSpot(place: "tea", facingRight: false),
                RailSpot(place: "railRight", facingRight: true),
            ])
        #expect(doc.spots?.teaFacingRight == true)
        #expect(Spots.railSpots == 3)
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        expectOne(
            withRail { $0["spots.rail[0].colour"] = "red" }, at: "spots.rail[0].colour", saying: ##"unknown key "colour""##)
    }

    @Test func aRailNeedsItsHeights() {
        // withRail gives railTall 6 and tableTall 10; each removed in turn is refused at its own path.
        expectOne(withRail { $0["spots.railTall"] = nil }, at: "spots.railTall", saying: "a rail needs its height: railTall, 6")
        expectOne(withRail { $0["spots.tableTall"] = nil }, at: "spots.tableTall", saying: "a rail needs its table's height: tableTall, 10")
    }

    @Test func aHeightHisFramesAreNotDrawnForIsRefused() {
        expectOne(
            withRail { $0["spots.railTall"] = 9 }, at: "spots.railTall",
            saying: "his frames are drawn for a rail 6 tall, and this one is 9")
        expectOne(
            withRail { $0["spots.tableTall"] = 11 }, at: "spots.tableTall",
            saying: "his frames are drawn for a table 10 tall, and this one is 11")
    }

    /// The base with a routine track whose one key holds him in `gaze` at the rocks, beyond the rail's door.
    private func withGaze(_ edit: (inout Doc) -> Void = { _ in }) -> Doc {
        changed(withRail()) {
            $0["tracks.stars"] = track(loop: 40, ##"[{"t": 0, "place": "rocks", "pose": "gaze"}]"##)
            $0["routine"] = j(##"[{"name": "stars", "when": {"all": ["day"]}, "track": "stars"}]"##)
            edit(&$0)
        }
    }

    @Test func gazeNeedsItsRailWithOrWithoutATeaRail() {
        expectOne(
            withGaze(), at: "spots.gazeTall", saying: "a pose gaze needs its rail's height: gazeTall, 8")
        expectPasses(withGaze { $0["spots.gazeTall"] = 8 })
        expectOne(
            withGaze { $0["spots.gazeTall"] = 7 }, at: "spots.gazeTall",
            saying: "his frames are drawn for the stars' rail 8 tall, and this one is 7")
        // Without a tea rail the stars' rail is still asked for, and the tea rail's heights are not.
        let railless = changed(withSpots()) {
            $0["tracks.stars"] = track(loop: 40, ##"[{"t": 0, "place": "tea", "pose": "gaze"}]"##)
            $0["routine"] = j(##"[{"name": "stars", "when": {"all": ["day"]}, "track": "stars"}]"##)
        }
        expectOne(railless, at: "spots.gazeTall")
        expectPasses(changed(railless) { $0["spots.gazeTall"] = 8 })
        // A routine entry, a script step and a way key in gaze ask for it as a track key does.
        expectOne(
            changed(withSpots()) {
                $0["routine"] = j(##"[{"name": "stars", "when": {"all": ["day"]}, "place": "tea", "pose": "gaze"}]"##)
            }, at: "spots.gazeTall")
        expectOne(
            changed(withSpots()) {
                $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "place": "tea", "pose": "gaze"}]}"##)
            }, at: "spots.gazeTall")
        // The alarm's pose in gaze asks for it too: he stands at the alarm's place in it.
        expectOne(changed(withSpots()) { $0["alarm.pose"] = "gaze" }, at: "spots.gazeTall")
        // A doc with no gaze and no heights reads as before; a height given with nothing to need it is still held.
        expectPasses(withSpots())
        expectOne(
            changed(withSpots()) { $0["spots.gazeTall"] = 9 }, at: "spots.gazeTall",
            saying: "his frames are drawn for the stars' rail 8 tall, and this one is 9")
        // A gaze with no spots at all is refused too.
        expectOne(
            changed {
                $0["places.tea"] = j(##"{"x": 130, "y": 0, "fromRight": true}"##)
                $0["paths"] = j(##"[{"from": "rocks", "to": "tea", "kind": "walk"}]"##)
                $0["routine"] = j(##"[{"name": "stars", "when": {"all": ["day"]}, "place": "tea", "pose": "gaze"}]"##)
            }, at: "spots.gazeTall")
    }

    @Test func railSpotsNeedATeaPlace() {
        let read = withRail { $0["spots.tea"] = nil }
        expectOne(read, at: "spots.rail")
        #expect(read.errors.first?.message.contains("spots.tea") == true)
    }

    @Test func aRailSpotThatIsNoPlaceIsRefused() {
        expectOne(
            withRail { $0["spots.rail[0].place"] = "balcony" }, at: "spots.rail[0].place", saying: ##"no place "balcony""##)
    }

    @Test func aRailSpotBehindADoorIsRefused() {
        let read = withRail {
            $0["paths"] = j(
                ##"[{"from": "rocks", "to": "tea", "kind": "door", "seconds": 4}, {"from": "tea", "to": "railLeft", "kind": "door", "seconds": 4}, {"from": "railRight", "to": "tea", "kind": "walk"}]"##
            )
        }
        expectOne(read, at: "spots.rail[0].place")
        let message = read.errors.first?.message ?? ""
        #expect(message.contains("railLeft") && message.contains("walk"), "\(message)")
    }

    /// The rail with a place "deck" walked to from the tea place, which is on the floor and is no spot, and a
    /// door way at each end of the door between the rocks and the tea place, `ways` being a way's keys' poses.
    private func withDeck(_ edit: (inout Doc) -> Void) -> Doc {
        withRail {
            $0["places.deck"] = j(##"{"x": 280, "y": 0, "fromRight": true}"##)
            $0["paths"] = j(
                ##"[{"from": "rocks", "to": "tea", "kind": "door", "seconds": 4}, {"from": "tea", "to": "railLeft", "kind": "walk"}, {"from": "railRight", "to": "tea", "kind": "walk"}, {"from": "tea", "to": "deck", "kind": "walk"}]"##
            )
            edit(&$0)
        }
    }

    private func expectMug(_ doc: Doc, at path: String, place: String = "deck", sourceLocation: SourceLocation = #_sourceLocation) {
        expectOne(doc, at: path, sourceLocation: sourceLocation)
        let message = doc.errors.first?.message ?? ""
        #expect(message.contains("\"\(place)\"") && message.contains("mug"), "\(message)", sourceLocation: sourceLocation)
    }

    @Test func nothingButTheTeaStandsHimOnTheRailsFloor() {
        expectPasses(withDeck { _ in })
        expectMug(
            withDeck { $0["routine"] = j(##"[{"name": "r", "when": {"all": ["always"]}, "place": "railLeft"}]"##) },
            at: "routine[0].place", place: "railLeft")
        expectMug(
            withDeck {
                $0["tracks.t"] = track(loop: 40, ##"[{"t": 0, "place": "deck"}]"##)
                $0["routine"] = j(##"[{"name": "r", "when": {"all": ["always"]}, "track": "t"}]"##)
            }, at: "tracks.t.keys[0].place")
        expectMug(
            withDeck { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "place": "deck"}]}"##) },
            at: "scripts.catch.steps[0].place")
        expectMug(withDeck { $0["alarm.place"] = "deck" }, at: "alarm.place")
        expectMug(withDeck { $0["spots.conjure"] = "deck" }, at: "spots.conjure")
        expectMug(withDeck { $0["spots.garden[0]"] = "deck" }, at: "spots.garden[0]")
        // A place beyond the door is his to be sent to.
        expectPasses(withDeck { $0["routine"] = j(##"[{"name": "r", "when": {"all": ["always"]}, "place": "rocks"}]"##) })
    }

    /// The rail with a door between the rocks and the tea place whose way at the tea end, the floor end, has one key
    /// in `pose`, and the way at the rocks end one in `other`.
    private func withWays(floor pose: String, other: String = "walk") -> Doc {
        func way(_ pose: String) -> String {
            ##"{"out": [{"t": 0, "dx": 40, "dy": 0, "pose": "\##(pose)", "facingRight": false}, {"t": 0.1666666667, "dx": 0, "dy": 0, "pose": "\##(pose)", "facingRight": false}], "clip": {"x": -10, "y": -30, "width": 30, "height": 40}}"##
        }
        return withRail {
            $0["paths[0].ways"] = j(##"{"from": \##(way(other)), "to": \##(way(pose))}"##)
        }
    }

    @Test func aWayOffTheFloorHasOnlyPosesThatHoldTheMug() {
        let refused = withWays(floor: "climb")
        expectOne(refused, at: "paths[0].ways.to")
        let message = refused.errors.first?.message ?? ""
        #expect(message.contains("climb") && message.contains("mug"), "\(message)")
        // The same pose at the other end, off the floor, is read, and so are the four that hold the mug.
        expectPasses(withWays(floor: "walk", other: "climb"))
        for pose in ["walk", "turn", "stand", "run"] { expectPasses(withWays(floor: pose)) }
    }

    @Test func lighthousesRailIsClosed() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
        _ = try SceneDocReader.read(Data(contentsOf: url)).get()
    }

    @Test func fourRailSpotsAreRefused() {
        let read = withRail {
            $0["spots.rail"] = j(
                ##"[{"place": "tea", "facingRight": true}, {"place": "railLeft", "facingRight": true}, {"place": "railRight", "facingRight": true}, {"place": "railRight", "facingRight": false}]"##
            )
        }
        #expect(read.errors.map(\.path) == ["spots.rail"], "\(read.errors)")
    }

    @Test func twoRailSpotsAtOnePlaceAreRefused() {
        let read = withRail { $0["spots.rail[2].place"] = "railLeft" }
        expectOne(read, at: "spots.rail")
        #expect(read.errors.first?.message.contains("railLeft") == true)
    }

    @Test func aRailSpotMayBeTheTeaPlace() {
        expectPasses(
            withRail { $0["spots.rail"] = j(##"[{"place": "tea", "facingRight": false}]"##) })
    }

    @Test func aDocWithoutRailReadsAsBefore() throws {
        let doc = try #require(withSpots().doc)
        #expect(doc.spots?.rail == nil)
        #expect(doc.spots?.teaFacingRight == nil)
        let written = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc.spots)) as? [String: Any])
        #expect(written["rail"] == nil && written["teaFacingRight"] == nil, "\(written.keys.sorted())")
    }

    @Test func pouringIsAnAtom() throws {
        expectPasses(
            changed { $0["routine"] = j(##"[{"name": "r", "when": {"all": ["not-pouring"]}, "place": "rocks"}]"##) })
        let parsed = try #require(StateCondition.parse("not-pouring"))
        #expect(parsed.atom == .flag("pouring") && parsed.negated)
    }

    /// A doc without spots reads as it did, and is written without the key.
    @Test func aDocWithoutSpotsReads() throws {
        let doc = try SceneDocReader.read(minimalData).get()
        #expect(doc.spots == nil)
        let written = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as? [String: Any])
        #expect(written["spots"] == nil)
        #expect(written.count == 20, "the minimal doc's twenty keys, and no more: \(written.keys.sorted())")
    }

    @Test func aSpotThatIsNoPlaceIsRefused() {
        expectOne(changed(withSpots()) { $0["spots.tea"] = "table" }, at: "spots.tea", saying: ##"no place "table""##)
        expectOne(
            changed(withSpots()) { $0["spots.garden[0]"] = "bed" }, at: "spots.garden[0]", saying: ##"no place "bed""##)
        expectOne(
            changed(withSpots()) { $0["spots.garden[1]"] = "hedge" }, at: "spots.garden[1]", saying: ##"no place "hedge""##)
    }

    /// The spots name where he conjures the garden's waiting mushrooms, a place as the tea's is: the doc holds it,
    /// writes it back, and an older file without it reads as it did.
    @Test func spotsReadAConjurePlace() throws {
        let read = changed(withSpots()) { $0["spots.conjure"] = "tea" }
        expectPasses(read)
        let doc = try #require(read.doc)
        #expect(doc.spots == Spots(tea: "tea", garden: ["gardenLeft", "gardenRight"], conjure: "tea"))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        // It is optional on its own, as the other two are.
        #expect(changed { $0["spots"] = j(##"{"conjure": "rocks"}"##) }.doc?.spots == Spots(conjure: "rocks"))
        expectOne(
            changed(withSpots()) { $0["spots.conjure"] = 7 }, at: "spots.conjure")
    }

    @Test func aConjurePlaceThatIsNoPlaceFails() {
        expectOne(
            changed(withSpots()) { $0["spots.conjure"] = "circle" }, at: "spots.conjure", saying: ##"no place "circle""##)
    }

    /// He runs to the lantern from where he conjures, so the place is reached from the alarm's, as the tea's is.
    @Test func aConjurePlaceTheAlarmCannotReachFails() {
        let apart = changed(withSpots()) {
            $0["places.stand"] = j(##"{"x": 400, "y": 0, "fromRight": true}"##)
            $0["spots.conjure"] = "stand"
        }
        expectOne(apart, at: "spots.conjure", saying: "no path from the alarm's place rocks to stand")
        expectOne(
            changed(apart) { $0["spots.tea"] = "stand"; $0["spots.conjure"] = "tea" }, at: "spots.tea",
            saying: "no path from the alarm's place rocks to stand")
        expectPasses(changed(apart) { $0["paths"] = j(##"[{"from": "rocks", "to": "tea", "kind": "walk"}, {"from": "tea", "to": "stand", "kind": "walk"}]"##) })
    }

    /// Step 3's docs, which name a tea place and a garden and nothing more, decode to what they did and are written
    /// without the new key.
    @Test func spotsWithoutConjureReadAsBefore() throws {
        let doc = try #require(withSpots().doc)
        #expect(doc.spots == Spots(tea: "tea", garden: ["gardenLeft", "gardenRight"]))
        #expect(doc.spots?.conjure == nil)
        let written = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as? [String: Any])
        let spots = try #require(written["spots"] as? [String: Any])
        #expect(spots.keys.sorted() == ["garden", "tea"])
    }

    @Test func aGardenNeedsTwoEnds() {
        expectOne(
            changed(withSpots()) { $0["spots.garden"] = j(##"["gardenLeft"]"##) }, at: "spots.garden",
            saying: "a garden has two ends, left then right, not 1")
        expectOne(
            changed(withSpots()) { $0["spots.garden"] = j("[]") }, at: "spots.garden",
            saying: "a garden has two ends, left then right, not 0")
        expectOne(
            changed(withSpots()) { $0["spots.garden"] = j(##"["gardenLeft", "gardenRight", "tea"]"##) }, at: "spots.garden",
            saying: "holds 3, at most 2")
        expectOne(
            changed(withSpots()) { $0["spots.garden"] = j(##"["gardenLeft", "gardenLeft"]"##) }, at: "spots.garden",
            saying: ##"a garden runs between two places, not "gardenLeft" twice"##)
    }

    /// The garden's sprite is one overlay's, so one of its ends stands at most 48 rows above or below the other.
    @Test func aGardenSteeperThan48IsRefused() {
        let level = changed(withSpots()) {
            $0["places.gardenLeft"] = j(##"{"x": 10, "y": 0}"##)
            $0["places.gardenRight"] = j(##"{"x": 60, "y": 48}"##)
        }
        expectPasses(level)
        expectOne(
            changed(level) { $0["places.gardenRight.y"] = 49 }, at: "spots.garden",
            saying: "a garden's ends stand at most 48 scene pixels apart in height, and gardenLeft to gardenRight is 49")
        // The right end may as well stand lower than the left.
        expectPasses(changed(level) { $0["places.gardenRight.y"] = -48 })
        expectOne(
            changed(level) { $0["places.gardenRight.y"] = -49 }, at: "spots.garden",
            saying: "a garden's ends stand at most 48 scene pixels apart in height, and gardenLeft to gardenRight is 49")
    }

    /// The garden's sprite is one overlay's, so its ends are at most 56 scene pixels apart in x, however they are
    /// counted; a rise between them is no part of the length.
    @Test func aGardenLongerThan56IsRefused() {
        expectPasses(changed(withSpots()) { $0["places.gardenLeft.x"] = 306 })
        expectOne(
            changed(withSpots()) { $0["places.gardenLeft.x"] = 307 }, at: "spots.garden",
            saying: "a garden is at most 56 scene pixels long, and gardenLeft to gardenRight is 57")
        // Counted from the left edge the right end has the larger x.
        let fromLeft = changed(withSpots()) {
            $0["places.gardenLeft"] = j(##"{"x": 10, "y": 0}"##)
            $0["places.gardenRight"] = j(##"{"x": 66, "y": 40}"##)
        }
        expectPasses(fromLeft)
        expectOne(
            changed(fromLeft) { $0["places.gardenRight.x"] = 67 }, at: "spots.garden",
            saying: "a garden is at most 56 scene pixels long, and gardenLeft to gardenRight is 57")
    }

    /// A garden's end outside the coordinates has its place's error and no other: its length is not worked out
    /// from numbers a file can set as large as an Int holds, whose difference no Int holds.
    @Test func aGardenEndOutsideTheCoordinatesIsItsPlacesError() {
        expectOne(
            changed(withSpots()) {
                $0["places.gardenLeft.x"] = Int.max
                $0["places.gardenRight.x"] = -2
            }, at: "places.gardenLeft.x",
            saying: "a coordinate is within ±4096 scene pixels, not 9223372036854775807")
        expectOne(
            changed(withSpots()) { $0["places.gardenRight.x"] = Int.min }, at: "places.gardenRight.x",
            saying: "a coordinate is within ±4096 scene pixels, not -9223372036854775808")
        // Counted from the left edge the subtraction runs the other way.
        expectOne(
            changed(withSpots()) {
                $0["places.gardenLeft"] = j(##"{"x": 9223372036854775807, "y": 0}"##)
                $0["places.gardenRight"] = j(##"{"x": -2, "y": 0}"##)
            }, at: "places.gardenLeft.x",
            saying: "a coordinate is within ±4096 scene pixels, not 9223372036854775807")
        // Just past the cap is the same one error, though its length would be in reach.
        expectOne(
            changed(withSpots()) {
                $0["places.gardenLeft.x"] = 4097
                $0["places.gardenRight.x"] = 4090
            }, at: "places.gardenLeft.x", saying: "a coordinate is within ±4096 scene pixels, not 4097")
    }

    @Test func aGardenWhoseRightEndIsLeftIsRefused() {
        let message = "a garden's ends are left then right, and gardenRight is not right of gardenLeft"
        expectOne(
            changed(withSpots()) { $0["spots.garden"] = j(##"["gardenRight", "gardenLeft"]"##) }, at: "spots.garden",
            saying: "a garden's ends are left then right, and gardenLeft is not right of gardenRight")
        // Straight above is not to the right either.
        expectOne(changed(withSpots()) { $0["places.gardenRight.x"] = 300 }, at: "spots.garden", saying: message)
        // Ends counted from different edges are no length at all: it would change with the window.
        expectOne(
            changed(withSpots()) { $0["places.gardenRight.fromRight"] = false }, at: "spots.garden",
            saying: "a garden's ends count from the same edge, and gardenLeft and gardenRight do not")
    }

    /// He walks to his tea, so its place is one he can reach from the alarm's, as every place he is sent to is.
    @Test func theTeaPlaceIsOnHisPaths() {
        expectOne(
            changed(withSpots()) { $0["paths"] = j("[]") }, at: "spots.tea",
            saying: "no path from the alarm's place rocks to tea")
        expectOne(
            changed(withSpots()) { $0["paths"] = j(##"[{"from": "gardenLeft", "to": "tea", "kind": "walk"}]"##) }, at: "spots.tea",
            saying: "no path from the alarm's place rocks to tea")
        // The alarm's own place needs no path, and the garden's ends are ground, not places he is sent to.
        expectPasses(changed(withSpots()) {
            $0["paths"] = j("[]")
            $0["spots.tea"] = "rocks"
        })
    }

    @Test func pathEdgesAreTimedWhenHidden() {
        let base = changed { $0["places.spot"] = j(##"{"x": 200, "y": 0}"##) }
        func edge(_ text: String) -> Doc { changed(base) { $0["paths"] = j("[" + text + "]") } }
        expectPasses(edge(##"{"from": "rocks", "to": "spot", "kind": "door", "seconds": 2}"##))
        // A door edge takes at least the door's swing.
        expectOne(edge(##"{"from": "rocks", "to": "spot", "kind": "door", "seconds": 1.5}"##), at: "paths[0].seconds")
        expectPasses(edge(##"{"from": "rocks", "to": "spot", "kind": "hidden", "seconds": 1.5}"##))
        expectOne(edge(##"{"from": "rocks", "to": "spot", "kind": "hidden"}"##), at: "paths[0].seconds")
        expectOne(edge(##"{"from": "rocks", "to": "spot", "kind": "walk", "seconds": 3}"##), at: "paths[0].seconds")
        expectOne(edge(##"{"from": "rocks", "to": "spot", "kind": "fly"}"##), at: "paths[0].kind")
        // A refused kind is the edge's one error: its seconds are not judged against the stand-in.
        expectOne(edge(##"{"from": "rocks", "to": "spot", "kind": "fly", "seconds": 3}"##), at: "paths[0].kind")
    }

    @Test func paletteStopsSorted() {
        expectOne(changed { $0["palettes.land.stops[0].elevation"] = 20 }, at: "palettes.land.stops[1].elevation")
        expectOne(changed { $0["rim[1].elevation"] = -10 }, at: "rim[1].elevation")
        expectPasses(
            changed { $0["palettes.land.stops"] = j(##"[{"elevation": 0, "colors": ["#000000", "#ffffff"]}]"##) })
        expectOne(changed { $0["palettes.land.stops[1].elevation"] = 91 }, at: "palettes.land.stops[1].elevation")
        expectOne(changed { $0["palettes.land.stops"] = [Any]() }, at: "palettes.land.stops")
        expectOne(changed { $0["rim"] = [Any]() }, at: "rim")
        expectOne(changed { $0["rim[0].alpha"] = 1.1 }, at: "rim[0].alpha")
        expectOne(changed { $0["palettes.land.stops[1].colors[0]"] = "#5060" }, at: "palettes.land.stops[1].colors[0]")
        expectOne(changed { $0["palettes.land.stops[1].colors[2]"] = "#ffffff" }, at: "palettes.land.stops[1].colors")
    }

    /// The ground's events stand at a place the theme names (ruling R31), or with none at 0.72 of the width.
    @Test func groundEventsTakeAPlace() throws {
        let given = changed {
            $0["layers[4]"] = j(##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {"ground": "rocks"}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[4].params == .events(EventsParams(ground: "rocks")))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        let bare = changed { $0["layers[4]"] = j(##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {}}"##) }
        #expect(bare.doc?.layers[4].params == .events(EventsParams()))
        expectOne(
            changed {
                $0["layers[4]"] = j(##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {"ground": "pier"}}"##)
            }, at: "layers[4].params.ground")
    }

    /// A front events layer may leave the ground's events out, by name, and keeps the list through a round trip.
    @Test func withoutIsRead() throws {
        let given = changed {
            $0["layers[4]"] = j(
                ##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {"without": ["flag", "maypole"]}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[4].params == .events(EventsParams(without: ["flag", "maypole"])))
        #expect(try SceneDocReader.read(JSONEncoder().encode(doc)).get() == doc)
        let empty = changed {
            $0["layers[4]"] = j(##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {"without": []}}"##)
        }
        expectPasses(empty)
    }

    /// Only the ground's events can be left out, each once.
    @Test func anUnknownNameInWithoutFails() {
        func without(_ names: String) -> Doc {
            changed {
                $0["layers[4]"] = j(
                    ##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {"without": "## + names + "}}")
            }
        }
        expectOne(without(#"["kite"]"#), at: "layers[4].params.without[0]")
        expectOne(without(#"["flag", "flag"]"#), at: "layers[4].params.without[1]")
        // A list longer than the ground's events is refused whole, as cozy.js refuses it, and its names not judged.
        expectOne(without(#"["kite", "kite", "flag"]"#), at: "layers[4].params.without")
    }

    /// Params with no `without` read as they always have: nothing is left out.
    @Test func paramsWithoutItReadAsBefore() throws {
        let given = changed {
            $0["layers[4]"] = j(##"{"name": "front", "kind": "eventsFront", "cadence": 1, "params": {"ground": "rocks"}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[4].params == .events(EventsParams(ground: "rocks")))
        #expect(EventsParams(ground: "rocks").without == nil)
        let encoded = String(decoding: try JSONEncoder().encode(EventsParams(ground: "rocks")), as: UTF8.self)
        #expect(!encoded.contains("without"), "\(encoded)")
    }

    /// "lit" (ruling R31), the lantern on, on an item and on a fire, and negated; "lights" is no atom.
    @Test func litIsAnAtom() throws {
        let given = changed {
            $0["layers[2].items[0].when"] = j(##"{"all": ["lit", "not-day"]}"##)
            $0["layers[4]"] = j(
                ##"{"name": "fire", "kind": "fire", "cadence": 2, "params": {"at": "rocks", "when": {"all": ["not-lit"]}}}"##)
        }
        let doc = try #require(given.doc, "\(given.errors)")
        #expect(doc.layers[2].items[0].when == StateCondition(all: ["lit", "not-day"]))
        #expect(StateCondition.parse("lit")?.atom == .flag("lit"))
        #expect(StateCondition.parse("not-lit")?.negated == true)
        expectOne(changed { $0["layers[2].items[0].when"] = j(##"{"all": ["lights"]}"##) }, at: "layers[2].items[0].when.all[0]")
    }

    @Test func windAtomsParse() {
        func routine(_ atoms: [String]) -> Doc {
            changed {
                var entry: [String: Any] = [:]
                entry["name"] = "storm"
                entry["when"] = ["all": atoms]
                entry["place"] = "rocks"
                $0["routine"] = list(entry)
            }
        }
        expectPasses(routine(["windAtLeast:9", "not-windBelow:14", "not-day", "always", "fullMoon"]))
        let wrong = [
            "windAtLeast:abc", "windAtLeast:1e308", "windAtLeast:61", "windAbove:9", "windAtLeast:nan", "not-not-day",
            "windAtLeast:0x10", "windBelow:inf", "windAtLeast:",
        ]
        for atom in wrong {
            let doc = routine([atom])
            expectOne(doc, at: "routine[0].when.all[0]")
            #expect(doc.errors.first?.message.contains(atom) == true)
        }
        expectOne(
            changed(withSprites()) { $0["layers[4].items[0].when"] = j(##"{"all": ["windAtLeast:-1"]}"##) },
            at: "layers[4].items[0].when.all[0]")
    }

    /// "tenths:<n>" holds while the window's context shows exactly n tenths, a whole number 0...10 in decimal.
    @Test func tenthsAtomsParse() {
        func item(_ atoms: [String]) -> Doc {
            changed(withSprites()) { $0["layers[4].items[0].when"] = ["all": atoms] }
        }
        expectPasses(item(["tenths:0", "not-tenths:10", "tenths:7"]))
        #expect(StateCondition.parse("tenths:7")?.atom == .tenths(7))
        let negated = StateCondition.parse("not-tenths:0")
        #expect(negated?.atom == .tenths(0) && negated?.negated == true)
        for atom in ["tenths:11", "tenths:-1", "tenths:2.5", "tenths:", "tenths:abc", "tenths:1e1", "tenths:+3", "tenths:03x"] {
            let doc = item([atom])
            expectOne(doc, at: "layers[4].items[0].when.all[0]")
            #expect(doc.errors.first?.message.contains("tenths:<0...10>") == true, "\(atom): \(doc.errors)")
        }
    }

    /// "laid:<n>" holds while exactly n of the tenths' things stand laid out, read as "tenths:<n>" is.
    @Test func laidReadsLikeTenths() {
        func item(_ atoms: [String]) -> Doc {
            changed(withSprites()) { $0["layers[4].items[0].when"] = ["all": atoms] }
        }
        for n in 0...10 { expectPasses(item(["laid:\(n)", "not-laid:3"])) }
        #expect(StateCondition.parse("laid:7")?.atom == .laid(7))
        let negated = StateCondition.parse("not-laid:3")
        #expect(negated?.atom == .laid(3) && negated?.negated == true)
        for atom in ["laid:11", "laid:", "laid:x"] {
            let doc = item([atom])
            expectOne(doc, at: "layers[4].items[0].when.all[0]")
            #expect(doc.errors.first?.message.contains("laid:<0...10>") == true, "\(atom): \(doc.errors)")
        }
    }

    /// Only the director knows what is laid, and an engine layer's condition is read without it.
    @Test func anEngineLayerCannotAskWhatIsLaid() {
        let fire = ##"{"name": "fire", "kind": "fire", "cadence": 2, "params": "##
        expectOne(
            changed { $0["layers[4]"] = j(fire + ##"{"when": {"all": ["laid:2"]}}}"##) }, at: "layers[4].params.when.all[0]")
    }

    @Test func stormCountNeedsMax() {
        func counted(_ count: String) -> Doc {
            changed(withSprites()) {
                $0["layers[4].items[0]"] = j(##"{"id": "spray", "sprite": "a", "count": \##(count)}"##)
            }
        }
        let path = "layers[4].items[0].count"
        expectPasses(counted(##"{"signal": "stormAmount", "from": "spot", "to": "reef", "max": 12}"##))
        expectPasses(counted(##"{"signal": "contextTenths", "from": "spot", "to": "reef"}"##))
        expectOne(counted(##"{"signal": "stormAmount", "from": "spot", "to": "reef"}"##), at: "\(path).max")
        expectOne(counted(##"{"signal": "stormAmount", "from": "spot", "to": "reef", "max": 65}"##), at: "\(path).max")
        expectOne(counted(##"{"signal": "contextTenths", "from": "spot", "to": "reef", "max": 3}"##), at: "\(path).max")
        let fish = counted(##"{"signal": "fish", "from": "spot", "to": "reef"}"##)
        expectOne(fish, at: "\(path).signal")
        let message = fish.errors.first?.message ?? ""
        #expect(message.contains("contextTenths"))
        #expect(message.contains("stormAmount"))
        expectOne(counted(##"{"signal": "contextTenths", "from": "spot", "to": "pier"}"##), at: "\(path).to")
    }

    @Test func variantsAreWellFormed() {
        let base = changed(withSprites()) { $0["layers[4].items[0]"] = variantsItem() }
        let v = "layers[4].items[0].variants"
        expectPasses(base)
        let single = changed(base) {
            $0["\(v).sprites"] = ["a"]
            $0["\(v).stops[0].weights"] = [1]
            $0["\(v).stops[1].weights"] = [1]
        }
        expectOne(single, at: "\(v).sprites")
        expectOne(changed(base) { $0["\(v).sprites[1]"] = "shark" }, at: "\(v).sprites[1]")
        expectOne(changed(base) { $0["\(v).stops[0].weights"] = [1] }, at: "\(v).stops[0].weights")
        expectOne(changed(base) { $0["\(v).stops[0].weights"] = [-1, 1] }, at: "\(v).stops[0].weights[0]")
        expectOne(changed(base) { $0["\(v).stops[0].weights"] = [0, 0] }, at: "\(v).stops[0]")
        expectOne(changed(base) { $0["\(v).stops[0].none"] = -1 }, at: "\(v).stops[0].none")
        expectPasses(changed(base) { $0["\(v).stops[0].weights"] = [1000, 0] })
        expectOne(changed(base) { $0["\(v).stops[0].weights"] = [1001, 0] }, at: "\(v).stops[0].weights[0]")
        expectOne(changed(base) { $0["\(v).stops[0].none"] = 1001 }, at: "\(v).stops[0].none")
        expectOne(changed(base) { $0["\(v).stops[1].wind"] = 5 }, at: "\(v).stops[1].wind")
        expectOne(changed(base) { $0["\(v).slotSeconds"] = 0 }, at: "\(v).slotSeconds")
        expectOne(changed(base) { $0["\(v).slotSeconds"] = 61 }, at: "\(v).slotSeconds")
        expectOne(changed(base) { $0["\(v).places"] = [String]() }, at: "\(v).places")
        expectOne(changed(base) { $0["layers[4].items[0].sprite"] = "a" }, at: "layers[4].items[0]")
        expectOne(changed(base) { $0["layers[4].items[0].at"] = "spot" }, at: "layers[4].items[0]")
        let counted = changed(base) {
            $0["\(v).places"] = nil
            $0["layers[4].items[0].count"] = j(##"{"signal": "stormAmount", "from": "spot", "to": "reef", "max": 4}"##)
        }
        expectPasses(counted)
    }

    @Test func variantsMirrorAtSomeOfTheirPlaces() {
        let base = changed(withSprites()) { $0["layers[4].items[0]"] = variantsItem() }
        let v = "layers[4].items[0].variants"
        let both = changed(base) { $0["\(v).places"] = ["spot", "reef"] }
        let mirrored = changed(both) { $0["\(v).mirror"] = ["reef"] }
        expectPasses(mirrored)
        expectPasses(changed(both) { $0["\(v).mirror"] = [String]() })
        #expect(mirrored.doc?.layers[4].items[0].variants?.mirror == ["reef"])
        #expect(both.doc?.layers[4].items[0].variants?.mirror == nil)
        // A place it does not pick from, or no places to pick from at all.
        expectOne(changed(base) { $0["\(v).mirror"] = ["reef"] }, at: "\(v).mirror[0]")
        let counted = changed(base) {
            $0["\(v).places"] = nil
            $0["\(v).mirror"] = ["spot"]
            $0["layers[4].items[0].count"] = j(##"{"signal": "stormAmount", "from": "spot", "to": "reef", "max": 4}"##)
        }
        expectOne(counted, at: "\(v).mirror")
    }

    @Test func scheduledScriptsNameASchedule() {
        let gusty = changed { $0["schedules"] = list(schedule("gust-9", windAtLeast: 9)) }
        func script(_ name: String, _ text: String) -> Doc { changed(gusty) { $0["scripts.\(name)"] = j(text) } }
        expectOne(script("gust", ##"{"steps": [{"seconds": 1}]}"##), at: "scripts.gust.schedules")
        let five = Array(repeating: ##""gust-9""##, count: 5).joined(separator: ", ")
        expectOne(script("gust", ##"{"steps": [{"seconds": 1}], "schedules": [\##(five)]}"##), at: "scripts.gust.schedules")
        expectOne(
            script("gust", ##"{"steps": [{"seconds": 1}], "schedules": ["calm"]}"##), at: "scripts.gust.schedules[0]")
        expectPasses(script("gust", ##"{"steps": [{"seconds": 1, "pose": "brace"}], "schedules": ["gust-9"]}"##))
        expectOne(script("catch", ##"{"steps": [{"seconds": 1}], "schedules": ["gust-9"]}"##), at: "scripts.catch.schedules")
        expectOne(script("grill", ##"{"steps": []}"##), at: "scripts.grill.steps")
        expectOne(script("grill", ##"{"steps": [{"seconds": 0}]}"##), at: "scripts.grill.steps[0].seconds")
    }

    @Test func movingLayersDrawEveryTick() {
        expectOne(changed { $0["layers[3].cadence"] = 2 }, at: "layers[3].cadence")
        let tracked = changed(withSprites()) {
            $0["tracks.swim"] = track(loop: 10, ##"[{"t": 0, "place": "spot"}, {"t": 5, "place": "reef"}]"##)
            $0["layers[4].items[0].at"] = nil
            $0["layers[4].items[0].track"] = "swim"
        }
        expectPasses(tracked)
        expectOne(changed(tracked) { $0["layers[4].cadence"] = 2 }, at: "layers[4].cadence")
        expectOne(changed(tracked) { $0["layers[4].cadence"] = 0 }, at: "layers[4].cadence")
        expectPasses(changed(withSprites()) { $0["layers[4].cadence"] = 2 })
    }

    /// A door's flipbook follows the man through the door at the first place of a door edge: its frame is how far
    /// the door stands open. It is a sprites item, its layer drawn every tick, and its place starts a door edge.
    @Test func doorsSwingWithTheMan() {
        let door = changed(withSprites()) {
            $0["paths"] = j(##"[{"from": "spot", "to": "reef", "kind": "door", "seconds": 4}]"##)
            $0["layers[4].items[0].door"] = "spot"
        }
        expectPasses(door)
        expectOne(changed(door) { $0["layers[4].cadence"] = 2 }, at: "layers[4].cadence")
        expectOne(changed(door) { $0["layers[4].items[0].door"] = "reef" }, at: "layers[4].items[0].door")
        expectOne(changed(door) { $0["layers[4].items[0].door"] = "nowhere" }, at: "layers[4].items[0].door")
        let variants = changed(door) {
            $0["layers[4].items[0]"] = variantsItem()
            $0["layers[4].items[0].door"] = "spot"
        }
        expectOne(variants, at: "layers[4].items[0].door")
    }

    /// "at:<place>" holds while the man stands at the place, so a thing of his (his lantern by his rod) shows only
    /// once he is there: an item's or an engine layer's atom, naming a place, never the routine's own.
    @Test func atomsCanAskWhereHeStands() {
        expectPasses(changed(withSprites()) { $0["layers[4].items[0].when"] = j(##"{"all": ["at:spot", "dark"]}"##) })
        expectOne(
            changed(withSprites()) { $0["layers[4].items[0].when"] = j(##"{"all": ["at:nowhere"]}"##) },
            at: "layers[4].items[0].when.all[0]")
        expectOne(
            changed(withSprites()) { $0["layers[4].items[0].when"] = j(##"{"all": ["at:"]}"##) },
            at: "layers[4].items[0].when.all[0]")
        let routine = changed(withSprites()) {
            $0["routine"] = j(##"[{"name": "r", "when": {"all": ["at:spot"]}, "place": "rocks"}]"##)
        }
        expectOne(routine, at: "routine[0].when.all[0]")
    }

    /// "by:<place>" holds while he is at the place, in sight or out of sight on a hidden step there (taken up into a
    /// UFO), so what stays by his spot (his lantern) stays while he is away from sight: an item's atom naming a place,
    /// never the routine's.
    @Test func atomsCanAskWhereHeIsSeenOrNot() {
        expectPasses(changed(withSprites()) { $0["layers[4].items[0].when"] = j(##"{"all": ["by:spot", "dark"]}"##) })
        #expect(StateCondition.parse("not-by:spot")?.atom == .by("spot"))
        expectOne(
            changed(withSprites()) { $0["layers[4].items[0].when"] = j(##"{"all": ["by:nowhere"]}"##) },
            at: "layers[4].items[0].when.all[0]")
        let routine = changed(withSprites()) {
            $0["routine"] = j(##"[{"name": "r", "when": {"all": ["by:spot"]}, "place": "rocks"}]"##)
        }
        expectOne(routine, at: "routine[0].when.all[0]")
    }

    @Test func tracksAreSlowEnough() {
        let base = changed(withSprites()) {
            $0["places.p0"] = j(##"{"x": 0, "y": 0}"##)
            $0["places.p48"] = j(##"{"x": 48, "y": 0}"##)
            $0["places.p50"] = j(##"{"x": 50, "y": 0}"##)
            $0["places.right"] = j(##"{"x": 48, "y": 0, "fromRight": true}"##)
            $0["layers[4].items[0].at"] = nil
            $0["layers[4].items[0].track"] = "leap"
        }
        func leap(_ keys: String, loop: Double) -> Doc {
            changed(base) { $0["tracks.leap"] = track(loop: loop, keys) }
        }
        func twoKeys(_ second: String) -> String {
            ##"[{"t": 0, "place": "p0"}, {"t": 2, "place": "\##(second)"}]"##
        }
        expectOne(leap(twoKeys("p50"), loop: 6), at: "tracks.leap.keys[1]")
        expectPasses(leap(twoKeys("p48"), loop: 4))
        expectOne(leap(twoKeys("p48"), loop: 3), at: "tracks.leap.keys[0]")
        expectOne(leap(twoKeys("right"), loop: 4), at: "tracks.leap.keys[1].place")
        expectOne(leap(##"[{"t": 2, "place": "p0"}, {"t": 1, "place": "p0"}]"##, loop: 4), at: "tracks.leap.keys[1].t")
        expectOne(leap(##"[{"t": 4, "place": "p0"}]"##, loop: 4), at: "tracks.leap.keys[0].t")
    }

    @Test func routineEntriesNameAPlaceOrATrack() {
        func routine(_ text: String) -> Doc {
            changed {
                $0["tracks.day"] = track(loop: 10, ##"[{"t": 0, "place": "rocks"}]"##)
                $0["routine"] = j("[" + text + "]")
            }
        }
        expectPasses(routine(##"{"name": "stand", "when": {"all": ["always"]}, "place": "rocks"}"##))
        expectOne(routine(##"{"name": "stand", "when": {"all": ["always"]}}"##), at: "routine[0]")
        expectOne(
            routine(##"{"name": "stand", "when": {"all": ["always"]}, "place": "rocks", "track": "day"}"##),
            at: "routine[0]")
    }

    // MARK: Held frames, offset and cut keys, keyed scripts

    /// A routine whose one entry follows the track `day`, at `rocks` unless the keys say otherwise.
    private func routineTrack(_ keys: String, loop: Double = 10) -> Doc {
        changed {
            $0["tracks.day"] = track(loop: loop, keys)
            $0["routine"] = j(##"[{"name": "day", "when": {"all": ["always"]}, "track": "day"}]"##)
        }
    }

    /// The catch rides the track `ride`, its keys given, between places `spot` (200, 0) and `reef` (230, 0) from the
    /// right, so the ride's distances keep to the window's right edge.
    private func rideTrack(_ keys: String, loop: Double = 60, seconds: Double = 5) -> Doc {
        changed {
            $0["places.spot"] = j(##"{"x": 200, "y": 0, "fromRight": true}"##)
            $0["places.reef"] = j(##"{"x": 230, "y": 0, "fromRight": true}"##)
            $0["tracks.ride"] = track(loop: loop, keys)
            $0["scripts.catch"] = j(##"{"steps": [{"seconds": \##(seconds), "pose": "walk", "ride": "ride"}]}"##)
        }
    }

    @Test func aStepAndAKeyHoldAFrame() {
        let step = changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "pose": "walk", "frame": 1}]}"##) }
        expectPasses(step)
        #expect(step.doc?.scripts["catch"]?.steps.first?.frame == 1)
        let key = routineTrack(##"[{"t": 0, "place": "rocks", "pose": "walk", "frame": 1}]"##)
        expectPasses(key)
        #expect(key.doc?.tracks["day"]?.keys.first?.frame == 1)
        // Left out, the clock's.
        #expect(changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "pose": "walk"}]}"##) }
            .doc?.scripts["catch"]?.steps.first?.frame == nil)
    }

    @Test func aFramePastThePosesLastIsRefused() {
        #expect(ManSprites.frames(.walk).count == 2)
        let step = changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "pose": "walk", "frame": 2}]}"##) }
        expectOne(step, at: "scripts.catch.steps[0].frame")
        #expect(step.errors.first?.message.contains("walk") == true, "\(step.errors)")
        expectOne(
            changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "pose": "walk", "frame": -1}]}"##) },
            at: "scripts.catch.steps[0].frame")
        let key = routineTrack(##"[{"t": 0, "place": "rocks", "pose": "walk", "frame": 2}]"##)
        expectOne(key, at: "tracks.day.keys[0].frame")
        #expect(key.errors.first?.message.contains("walk") == true, "\(key.errors)")
        // A ride's key that names a frame and no pose, before any key names one, holds a frame of the riding step's
        // pose, walk here.
        expectPasses(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "spot", "frame": 1, "jump": true}]"##))
        let ridden = rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "spot", "frame": 7, "jump": true}]"##)
        expectOne(ridden, at: "tracks.ride.keys[1].frame")
        #expect(ridden.errors.first?.message.contains("walk") == true, "\(ridden.errors)")
    }

    @Test func aFrameWithoutAPoseIsRefused() {
        expectOne(
            changed { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1, "frame": 0}]}"##) },
            at: "scripts.catch.steps[0].frame")
        expectOne(routineTrack(##"[{"t": 0, "place": "rocks", "frame": 0}]"##), at: "tracks.day.keys[0].frame")
    }

    @Test func aKeyMovesByAnOffsetAndCuts() {
        let track = Track(
            loop: 3,
            keys: [
                TrackKey(t: 0, place: "a"),
                TrackKey(t: 1, place: "a", by: TrackOffset(dx: 10, dy: 4)),
                TrackKey(t: 2, place: "a", pose: .walk, by: TrackOffset(dx: 30, dy: 0), jump: true),
            ])
        let place: (String) -> (x: Int, y: Int)? = { $0 == "a" ? (100, 50) : nil }
        #expect(track.spot(at: 0.5, place).map { [$0.x, $0.y] } == [105, 48])
        #expect(track.spot(at: 1.5, place).map { [$0.x, $0.y] } == [110, 46], "held: the next key cuts")
        #expect(track.spot(at: 2.0, place).map { [$0.x, $0.y] } == [130, 50])
        let read = rideTrack(
            ##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "spot", "by": {"dx": 10, "dy": 4}}]"##)
        expectPasses(read)
        #expect(read.doc?.tracks["ride"]?.keys[1].by == TrackOffset(dx: 10, dy: 4))
        #expect(read.doc?.tracks["ride"]?.keys[1].jump == false)
        expectOne(
            rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 3, "place": "spot", "by": {"dx": 65, "dy": 0}}]"##),
            at: "tracks.ride.keys[1].by.dx")
    }

    @Test func aTracksDrawingIsTheLastKeysThatNamesOne() {
        let track = Track(
            loop: 10,
            keys: [
                TrackKey(t: 0, place: "a", pose: .brace),
                TrackKey(t: 1, place: "a", pose: .walk, frame: 1),
                TrackKey(t: 2, place: "a"),
                TrackKey(t: 3, place: "a", pose: .blown),
            ])
        func drawing(_ clock: Double) -> String {
            let d = track.drawing(at: clock)
            return "\(d.pose?.rawValue ?? "nil") \(d.frame.map(String.init) ?? "nil")"
        }
        #expect(drawing(0.5) == "brace nil")
        #expect(drawing(1.5) == "walk 1")
        #expect(drawing(2.5) == "walk 1")
        #expect(drawing(3.5) == "blown nil")
    }

    @Test func aRidesTrackMovesAtMostAPixelATick() {
        // 30 px in 1 s, more than 24.
        let fast = rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "reef"}]"##)
        expectOne(fast, at: "tracks.ride.keys[1]")
        expectPasses(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "reef", "frame": 1, "jump": true}]"##))
        expectPasses(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "reef", "pose": "brace", "jump": true}]"##))
        expectOne(
            rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "reef", "jump": true}]"##),
            at: "tracks.ride.keys[1].jump")
        // An offset counts as a place does: 30 px by an offset is as fast.
        expectOne(
            rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "spot", "by": {"dx": 0, "dy": 30}}]"##),
            at: "tracks.ride.keys[1]")
        // A ride begins at its first key's place: an offset there would put him elsewhere without a cut.
        expectOne(
            rideTrack(##"[{"t": 0, "place": "spot", "by": {"dx": 5, "dy": 0}}, {"t": 1, "place": "reef", "frame": 0, "jump": true}]"##),
            at: "tracks.ride.keys[0].by")
        // Whole ticks: 0.5 s is 12, 0.51 s is not.
        expectPasses(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 2.5, "place": "reef"}]"##))
        expectOne(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 2.51, "place": "reef"}]"##), at: "tracks.ride.keys[1].t")
    }

    @Test func byAndJumpAreOnlyForRides() {
        let by = ##"[{"t": 0, "place": "rocks"}, {"t": 5, "place": "rocks", "by": {"dx": 2, "dy": 0}}]"##
        let jump = ##"[{"t": 0, "place": "rocks"}, {"t": 5, "place": "rocks", "pose": "walk", "jump": true}]"##
        expectOne(routineTrack(by), at: "tracks.day.keys[1].by")
        expectOne(routineTrack(jump), at: "tracks.day.keys[1].jump")
        func item(_ keys: String) -> Doc {
            changed(withSprites()) {
                $0["tracks.swim"] = track(loop: 10, keys)
                $0["layers[4].items[0].at"] = nil
                $0["layers[4].items[0].track"] = "swim"
            }
        }
        expectPasses(item(##"[{"t": 0, "place": "rocks"}, {"t": 5, "place": "rocks"}]"##))
        expectOne(item(by), at: "tracks.swim.keys[1].by")
        expectOne(item(jump), at: "tracks.swim.keys[1].jump")
    }

    /// A rigid track keeps a ride's shape: the reader takes it on a ride's track, and refuses it on an item's or the
    /// routine's track, and refuses a cut on a rigid track, which would break the shape.
    @Test func rigidIsARidesAlone() {
        let ride = changed(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 2, "place": "reef"}]"##)) {
            $0["tracks.ride.rigid"] = true
        }
        expectPasses(ride)
        #expect(ride.doc?.tracks["ride"]?.rigid == true)
        expectOne(
            changed(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 2, "place": "reef", "pose": "brace", "jump": true}]"##)) {
                $0["tracks.ride.rigid"] = true
            }, at: "tracks.ride.keys[1].jump")
        let routine = changed(routineTrack(##"[{"t": 0, "place": "rocks"}, {"t": 5, "place": "rocks"}]"##)) {
            $0["tracks.day.rigid"] = true
        }
        expectOne(routine, at: "tracks.day.rigid")
        let item = changed(withSprites()) {
            $0["tracks.swim"] = track(loop: 10, ##"[{"t": 0, "place": "rocks"}, {"t": 5, "place": "rocks"}]"##)
            $0["tracks.swim.rigid"] = true
            $0["layers[4].items[0].at"] = nil
            $0["layers[4].items[0].track"] = "swim"
        }
        expectOne(item, at: "tracks.swim.rigid")
    }

    /// A ride carved on whole ticks, its keys k ticks and k scene pixels apart, moves exactly 24 scene pixels a second,
    /// which the speed rule allows: k/24 − s/24 in doubles often falls a hair short of the true span, and that must
    /// not read as faster than the cap.
    @Test func aTrackAtExactlyTheSpeedCapIsRead() {
        var refused: [String] = []
        for k in 1...6 {
            for start in 0...200 {
                let a = Double(start) / 24, b = Double(start + k) / 24
                let doc = changed(rideTrack(##"[{"t": \##(a), "place": "spot"}, {"t": \##(b), "place": "near"}]"##)) {
                    $0["places.near"] = j(##"{"x": \##(200 + k), "y": 0, "fromRight": true}"##)
                }
                if !doc.errors.isEmpty { refused.append("\(k) px from tick \(start): \(doc.errors)") }
            }
        }
        #expect(refused.isEmpty, "\(refused.count) refused, the first \(refused.first ?? "")")
    }

    // MARK: His height in the air

    /// A rigid ride on the keys given as (tick, place, dx, dy, lift), from `spot` (200, 0) and `reef` (230, 0) and
    /// `snow` (199, −75), all from the right edge, so a key at `snow` stands a pixel right of `spot` and 75 under it.
    private func flight(_ keys: [(tick: Int, place: String, dx: Int, dy: Int, lift: Double)], seconds: Double = 5) -> Doc {
        let text = keys.map { k -> String in
            var key = ##"{"t": \##(Double(k.tick) / 24), "place": "\##(k.place)""##
            if k.dx != 0 || k.dy != 0 { key += ##", "by": {"dx": \##(k.dx), "dy": \##(k.dy)}"## }
            if k.lift != 0 { key += ##", "lift": \##(k.lift)"## }
            return key + "}"
        }.joined(separator: ", ")
        return changed(rideTrack("[" + text + "]", seconds: seconds)) {
            $0["tracks.ride.rigid"] = true
            $0["places.snow"] = j(##"{"x": 199, "y": -75, "fromRight": true}"##)
        }
    }

    /// In the air his height over the ground may change as a fall does, 5 px a tick here, while the ground under him
    /// still moves a pixel a tick; the ground at 2 px a tick sideways in the air is refused at that key.
    @Test func inTheAirOnlyHisHeightIsFaster() {
        let up = flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, 5), (2, "spot", 2, 0, 10), (3, "spot", 3, 0, 5), (4, "spot", 4, 0, 0)])
        expectPasses(up)
        #expect(up.doc?.tracks["ride"]?.keys.map(\.lift) == [0, 5, 10, 5, 0])
        let wide = flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, 5), (2, "spot", 3, 0, 10), (3, "spot", 4, 0, 5), (4, "spot", 5, 0, 0)])
        expectOne(wide, at: "tracks.ride.keys[2]")
        #expect(wide.errors.first?.message.contains("ground") == true, "\(wide.errors)")
    }

    /// Floating a pixel over the ground does not let a ride glide faster: the ground under him keeps to a pixel a tick.
    @Test func aRideCannotGlideFasterByFloatingAPixelUp() {
        expectOne(
            flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, 1), (2, "spot", 5, 0, 1), (3, "spot", 6, 0, 1), (4, "spot", 7, 0, 0)]),
            at: "tracks.ride.keys[2]")
    }

    /// His height changes at most as a fall does a tick, and is never under the ground.
    @Test func aHeightThatChangesFasterThanAFallIsRefused() {
        let step = SceneDocReader.Caps.airStep
        let keys = { (top: Double) in
            [(0, "spot", 0, 0, 0.0), (1, "spot", 1, 0, step), (2, "spot", 2, 0, top), (3, "spot", 3, 0, step + 1),
             (4, "spot", 4, 0, 1), (5, "spot", 5, 0, 0)]
        }
        expectPasses(flight(keys(2 * step)))
        expectOne(flight(keys(2 * step + 1)), at: "tracks.ride.keys[2]")
        expectOne(flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, -1), (2, "spot", 2, 0, 0)]), at: "tracks.ride.keys[1].lift")
    }

    /// A ride begins and ends on the ground: its first and its last key have no height.
    @Test func aRideThatEndsInTheAirIsRefused() {
        expectOne(flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, 5), (2, "spot", 2, 0, 10)]), at: "tracks.ride.keys[2].lift")
        expectOne(flight([(0, "spot", 0, 0, 5), (1, "spot", 1, 0, 0)]), at: "tracks.ride.keys[0].lift")
    }

    /// A ride step that has a height lasts at least as long as its track, so the step never ends with him in the air;
    /// a ride on the ground may still be cut short by its step.
    @Test func aRideStepShorterThanItsFlightIsRefused() {
        let keys = [(0, "spot", 0, 0, 0.0), (1, "spot", 1, 0, 5), (2, "spot", 2, 0, 10), (3, "spot", 3, 0, 5), (4, "spot", 4, 0, 0)]
        expectPasses(flight(keys, seconds: 0.2))
        expectOne(flight(keys, seconds: 0.125), at: "scripts.catch.steps[0].seconds")
        expectPasses(flight([(0, "spot", 0, 0, 0), (4, "spot", 4, 0, 0)], seconds: 0.125))
    }

    /// He is in the air at most `airSeconds` at a time, from the key he leaves the ground at to the one he lands at,
    /// so no theme holds the alarm off with a flight.
    @Test func aFlightLongerThanAThemeMayHoldHimUpIsRefused() {
        let keys = { (landing: Int) in
            [(0, "spot", 0, 0, 0.0), (1, "spot", 1, 0, 5), (landing - 1, "spot", 1, 0, 5), (landing, "spot", 2, 0, 0)]
        }
        let ticks = Int(SceneDocReader.Caps.airSeconds * 24)
        expectPasses(flight(keys(ticks)))
        expectOne(flight(keys(ticks + 1)), at: "tracks.ride.keys[1].lift")
    }

    /// Two flights, each short enough, cannot be joined at one key to hold him up for longer: the tick he lands on is
    /// still the ride's, so he stands on the ground a tick at least before he leaves it again (code review, the roof
    /// line).
    @Test func flightsJoinedWhereHeLandsAreRefused() {
        let joined = [(0, "spot", 0, 0, 0.0), (1, "spot", 1, 0, 5), (20, "spot", 2, 0, 0), (21, "spot", 3, 0, 5),
                      (40, "spot", 4, 0, 0)]
        expectOne(flight(joined), at: "tracks.ride.keys[3].lift")
        let apart = [(0, "spot", 0, 0, 0.0), (1, "spot", 1, 0, 5), (20, "spot", 2, 0, 0), (21, "spot", 2, 0, 0),
                     (22, "spot", 3, 0, 5), (41, "spot", 4, 0, 0)]
        expectPasses(flight(apart))
    }

    /// A height is a rigid ride's alone: a flipbook's track, the routine's and a ride that is not rigid take none.
    @Test func aFlipbooksTrackTakesNoHeight() {
        let keys = ##"[{"t": 0, "place": "rocks"}, {"t": 5, "place": "rocks", "lift": 4}, {"t": 6, "place": "rocks"}]"##
        let item = changed(withSprites()) {
            $0["tracks.swim"] = track(loop: 10, keys)
            $0["layers[4].items[0].at"] = nil
            $0["layers[4].items[0].track"] = "swim"
        }
        expectOne(item, at: "tracks.swim.keys[1].lift")
        expectOne(routineTrack(keys), at: "tracks.day.keys[1].lift")
        let loose = changed(flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, 5), (2, "spot", 2, 0, 0)])) {
            $0["tracks.ride.rigid"] = nil
        }
        expectOne(loose, at: "tracks.ride.keys[1].lift")
    }

    /// The ground under him may change its level only on the tick he leaves an edge, and only down, his drawn row then
    /// moving no more than a fall's tick: off the eave, 75 down to the snow, with his height taking it up. He never
    /// lands on a higher or a lower ground than the one he flew over, and no take-off lifts the ground.
    @Test func theGroundFallsAwayOnlyWhereHeLeavesAnEdge() {
        expectPasses(flight([(0, "spot", 0, 0, 0), (1, "snow", 0, 0, 75), (14, "snow", 0, 0, 0)]))
        // Between two keys in the air the ground keeps to a pixel a tick, though his height takes it up.
        expectOne(
            flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, 5), (14, "snow", 0, 0, 80), (28, "snow", 0, 0, 0)]),
            at: "tracks.ride.keys[2]")
        // Without a height the drop is a jump of the ground.
        expectOne(flight([(0, "spot", 0, 0, 0), (1, "snow", 0, 0, 0)]), at: "tracks.ride.keys[1]")
        // Only on the one tick: over two it is a slide down a wall.
        expectOne(flight([(0, "spot", 0, 0, 0), (2, "snow", 0, 0, 75), (15, "snow", 0, 0, 0)]), at: "tracks.ride.keys[1]")
        // On that tick his drawn row moves at most as a fall does.
        expectOne(flight([(0, "spot", 0, 0, 0), (1, "snow", 0, 0, 60), (12, "snow", 0, 0, 0)]), at: "tracks.ride.keys[1]")
        // A landing changes no level, though his drawn row would not move: the ground comes up to meet him.
        let step = Int(SceneDocReader.Caps.airStep)
        expectOne(
            flight([(0, "spot", 0, 0, 0), (1, "spot", 1, 0, Double(step)), (2, "spot", 2, step, 0)]),
            at: "tracks.ride.keys[2]")
        // A take-off does not raise the ground under him.
        expectOne(
            flight([(0, "spot", 0, 0, 0), (1, "spot", 1, step / 2, Double(step / 2)), (4, "spot", 2, 0, 0)]),
            at: "tracks.ride.keys[1]")
    }

    /// The ground falls away at take-offs by at most `airHeight` in all, so a track cannot glide down a stair of
    /// one-tick flights, each leaving an edge and landing a fall's tick lower; nor climb one, landing higher each time.
    @Test func aStairOfShortFlightsIsRefused() {
        let step = Int(SceneDocReader.Caps.airStep)
        let height = Int(SceneDocReader.Caps.airHeight)
        // Each stair 2 × step down, his height step on the tick after the edge and none the tick after that, and a tick
        // on the ground before the next edge (flights joined where he lands are refused on their own): the ground has
        // fallen more than airHeight on the stair after airHeight / (2 × step) of them.
        let stairs = height / (2 * step) + 2
        var down: [(tick: Int, place: String, dx: Int, dy: Int, lift: Double)] = [(0, "spot", 0, 0, 0)]
        for k in 0..<stairs {
            let ground = -2 * step * (k + 1)
            let (place, dy) = ground >= -60 ? ("spot", ground) : ("low", ground + 60)
            down.append((3 * k + 1, place, 0, dy, Double(step)))
            down.append((3 * k + 2, place, 0, dy, 0))
            down.append((3 * k + 3, place, 0, dy, 0))
        }
        let falling = changed(flight(down)) { $0["places.low"] = j(##"{"x": 200, "y": -60, "fromRight": true}"##) }
        let over = 3 * (height / (2 * step)) + 1
        expectOne(falling, at: "tracks.ride.keys[\(over)]")
        #expect(falling.errors.first?.message.contains("falls away") == true, "\(falling.errors)")
        // Climbing: up off the ground in place, and landing 2 × step higher.
        var up: [(tick: Int, place: String, dx: Int, dy: Int, lift: Double)] = [(0, "spot", 0, 0, 0)]
        for k in 0..<3 {
            up.append((3 * k + 1, "spot", 0, 2 * step * k, Double(step)))
            up.append((3 * k + 2, "spot", 0, 2 * step * (k + 1), 0))
            up.append((3 * k + 3, "spot", 0, 2 * step * (k + 1), 0))
        }
        let climbing = flight(up)
        #expect(climbing.errors.map(\.path) == ["tracks.ride.keys[2]", "tracks.ride.keys[5]", "tracks.ride.keys[8]"], "\(climbing.errors)")
        #expect(climbing.errors.allSatisfy { $0.message.contains("only down") }, "\(climbing.errors)")
    }

    /// A theme baked before heights opens as before: a ride without them reads, and a key writes no height.
    @Test func aDocWithoutHeightsReadsAndWritesAsBefore() throws {
        let plain = rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 2, "place": "reef", "by": {"dx": 1, "dy": 0}}]"##)
        expectPasses(plain)
        let doc = try #require(plain.doc)
        #expect(doc.tracks["ride"]?.keys.map(\.lift) == [0, 0])
        let written = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as? [String: Any])
        let keys = try #require(((written["tracks"] as? [String: Any])?["ride"] as? [String: Any])?["keys"] as? [[String: Any]])
        #expect(keys.allSatisfy { $0["lift"] == nil }, "\(keys)")
        #expect(Set(keys[1].keys) == ["t", "place", "by", "walk", "jump"], "\(keys[1])")
        // A key with a height writes it, and reads back the same.
        var lifted = try #require(doc.tracks["ride"])
        lifted.keys[1].lift = 12
        let again = try JSONDecoder().decode(Track.self, from: JSONEncoder().encode(lifted))
        #expect(again.keys.map(\.lift) == [0, 12])
    }

    @Test func aKeysScriptIsAScriptWithoutSchedules() {
        let keyed = changed(routineTrack(##"[{"t": 0, "place": "rocks", "script": "cast"}]"##)) {
            $0["scripts.cast"] = j(##"{"steps": [{"seconds": 2, "pose": "walk"}]}"##)
        }
        expectPasses(keyed)
        #expect(keyed.doc?.tracks["day"]?.keys.first?.script == "cast")
        // The cases below leave cast to a schedule, so only the key's script is wrong.
        let scheduled = changed(keyed) {
            $0["schedules"] = list(schedule("gust"))
            $0["scripts.cast.schedules"] = ["gust"]
        }
        expectOne(changed(scheduled) { $0["tracks.day.keys[0].script"] = "nowhere" }, at: "tracks.day.keys[0].script")
        expectOne(
            changed(scheduled) {
                $0["tracks.day.keys[0].script"] = "catch"
                $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}]}"##)
            }, at: "tracks.day.keys[0].script")
        expectOne(
            changed(scheduled) {
                $0["tracks.day.keys[0].script"] = "grill"
                $0["scripts.grill"] = j(##"{"steps": [{"seconds": 1}]}"##)
            }, at: "tracks.day.keys[0].script")
        expectOne(scheduled, at: "tracks.day.keys[0].script")
        // On a ride's track, and on an item's.
        let ride = changed(rideTrack(##"[{"t": 0, "place": "spot"}, {"t": 1, "place": "spot", "script": "cast"}]"##)) {
            $0["scripts.cast"] = j(##"{"steps": [{"seconds": 2}]}"##)
            $0["tracks.day"] = track(loop: 10, ##"[{"t": 0, "place": "rocks", "script": "cast"}]"##)
            $0["routine"] = j(##"[{"name": "day", "when": {"all": ["always"]}, "track": "day"}]"##)
        }
        expectOne(ride, at: "tracks.ride.keys[1].script")
        let item = changed(withSprites()) {
            $0["scripts.cast"] = j(##"{"steps": [{"seconds": 2}]}"##)
            $0["tracks.day"] = track(loop: 10, ##"[{"t": 0, "place": "rocks", "script": "cast"}]"##)
            $0["routine"] = j(##"[{"name": "day", "when": {"all": ["always"]}, "track": "day"}]"##)
            $0["tracks.swim"] = track(loop: 10, ##"[{"t": 0, "place": "spot", "script": "cast"}, {"t": 5, "place": "spot"}]"##)
            $0["layers[4].items[0].at"] = nil
            $0["layers[4].items[0].track"] = "swim"
        }
        expectOne(item, at: "tracks.swim.keys[0].script")
        // A script no schedule and no key starts is still refused.
        expectOne(changed(keyed) { $0["tracks.day.keys[0].script"] = nil }, at: "scripts.cast.schedules")
    }

    /// A script that says it starts on a tenth is the tenth's script, and needs no schedule and no key; without one,
    /// a catch is. Each of its mistakes is one error.
    @Test func aScriptCanStartOnATenth() throws {
        let chop = changed { $0["scripts.chop"] = j(##"{"steps": [{"seconds": 2}], "starts": "tenth"}"##) }
        expectPasses(chop)
        #expect(chop.doc?.scripts["chop"]?.starts == "tenth")
        #expect(chop.doc?.tenthScript == "chop")
        let lighthouse = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")
        #expect(try SceneDocReader.read(Data(contentsOf: lighthouse)).get().tenthScript == "catch")
        let neither = Doc()
        expectPasses(neither)
        #expect(neither.doc?.tenthScript == nil)

        expectOne(
            changed(chop) { $0["scripts.chop.starts"] = "commit" }, at: "scripts.chop.starts",
            saying: #"a script starts on "tenth", not "commit""#)
        for signalled in ["catch", "grill"] {
            expectOne(
                changed { $0["scripts.\(signalled)"] = j(##"{"steps": [{"seconds": 1}], "starts": "tenth"}"##) },
                at: "scripts.\(signalled).starts", saying: "\(signalled) runs from the signals and takes no starts")
        }
        expectOne(
            changed(chop) {
                $0["schedules"] = list(schedule("gust"))
                $0["scripts.chop.schedules"] = ["gust"]
            }, at: "scripts.chop.schedules", saying: "a script that starts on a tenth names no schedule")
        expectOne(
            changed(routineTrack(##"[{"t": 0, "place": "rocks", "script": "chop"}]"##)) {
                $0["scripts.chop"] = j(##"{"steps": [{"seconds": 2}], "starts": "tenth"}"##)
            }, at: "tracks.day.keys[0].script", saying: "chop starts on a tenth; a key starts a script that names none")
        expectOne(
            changed(chop) { $0["scripts.catch"] = j(##"{"steps": [{"seconds": 1}]}"##) }, at: "scripts.chop",
            saying: "one script starts on a tenth; catch and chop both do")
        expectOne(
            changed(chop) { $0["scripts.hew"] = j(##"{"steps": [{"seconds": 1}], "starts": "tenth"}"##) }, at: "scripts.hew",
            saying: "one script starts on a tenth; chop and hew both do")
    }

    /// A script without `starts` is written as it was before there was one, so a baked doc keeps its bytes.
    @Test func aScriptWithoutStartsIsWrittenWithoutIt() throws {
        let plain = SceneScript(steps: [ScriptStep(seconds: 1)])
        let tenth = SceneScript(steps: [ScriptStep(seconds: 1)], starts: "tenth")
        for (script, has) in [(plain, false), (tenth, true)] {
            let data = try JSONEncoder().encode(script)
            let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect((object["starts"] != nil) == has)
            #expect(try JSONDecoder().decode(SceneScript.self, from: data) == script)
        }
    }

    @Test func sixteenScriptsAreRead() {
        #expect(SceneDocReader.Caps.scripts == 16)
        func scripts(_ n: Int) -> Doc {
            changed {
                $0["schedules"] = list(schedule("gust"))
                for k in 0..<n { $0["scripts.s\(k)"] = j(##"{"steps": [{"seconds": 1}], "schedules": ["gust"]}"##) }
            }
        }
        expectPasses(scripts(16))
        expectOne(scripts(17), at: "scripts")
    }
}
