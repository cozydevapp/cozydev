import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// `cozydev-theme check` on the tiny fixture and on copies of it each made broken in one way.
@Suite struct CheckTests {
    let tiny: BakedTiny

    init() throws {
        tiny = try BakedTiny.shared.get()
    }

    /// Tiny's scene file as JSON objects, changed by `change` and written to a fresh file beside it.
    func variant(_ change: (inout [String: Any]) -> Void) throws -> URL {
        var doc = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: tiny.file)) as? [String: Any])
        change(&doc)
        let file = tiny.folder.appendingPathComponent("variant-\(UUID().uuidString).scene.json")
        try JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys]).write(to: file)
        return file
    }

    /// The rules found at a severity.
    static func rules(_ findings: [Finding], _ severity: Severity) -> Set<String> {
        Set(findings.filter { $0.severity == severity }.map(\.rule))
    }

    /// The findings that are not notes: what keeps a theme from being clean.
    static func problems(_ findings: [Finding]) -> [Finding] {
        findings.filter { $0.severity != .info }
    }

    /// Places 60 scene pixels apart, or `apart`, on the same edge, for tracks that move tiny's wave.
    static func addPlaces(_ doc: inout [String: Any], apart: Int) {
        var places = doc["places"] as! [String: Any]
        places["a"] = ["x": 300, "y": 50]
        places["b"] = ["x": 300 + apart, "y": 50]
        doc["places"] = places
    }

    /// Tiny's sea layer, drawn every tick, its items replaced.
    static func setSea(_ doc: inout [String: Any], items: [[String: Any]]) {
        var layers = doc["layers"] as! [[String: Any]]
        let i = layers.firstIndex { $0["name"] as? String == "sea" }!
        layers[i]["cadence"] = 1
        layers[i]["items"] = items
        doc["layers"] = layers
    }

    static func insertLayers(_ doc: inout [String: Any], after name: String, _ added: [[String: Any]]) {
        var layers = doc["layers"] as! [[String: Any]]
        let i = layers.firstIndex { $0["name"] as? String == name }!
        layers.insert(contentsOf: added, at: i + 1)
        doc["layers"] = layers
    }

    @Test func tinyIsClean() throws {
        let findings = try Check.run(scene: tiny.file)
        #expect(Self.problems(findings) == [])
        // The notes the check always gives: the longest run to the lantern and the stars by the text.
        #expect(Self.rules(findings, .info).isSuperset(of: ["A3", "R3"]), "\(findings)")
    }

    /// The budget says every cap the reader counts, each as "x of y", and whose it is when a container holds it: a
    /// flipbook at its cap is named, and the biggest flipbooks' bytes come last.
    @Test func theBudgetNamesEveryCountedCapAndTheFullestHolder() throws {
        let folder = try themed(framesInWash: SceneDocReader.Caps.framesPerFlipbook)
        let scene = try Data(contentsOf: URL(fileURLWithPath: try Bake.bake(folder: folder.url).outputPath))
        let doc = try SceneDocReader.read(scene).get()
        let budget = Check.budget(doc: doc, scene: scene)
        #expect(budget.rule == "budget" && budget.severity == .info)
        let rows = CapUses.of(doc, fileBytes: scene.count)
        #expect(rows.count > 30)
        for row in rows {
            #expect(budget.detail.contains(row.text), "\(row.text) in: \(budget.detail)")
        }
        #expect(budget.detail.contains("frames in a flipbook \(SceneDocReader.Caps.framesPerFlipbook) of \(SceneDocReader.Caps.framesPerFlipbook) (wash)"))
        let book = try #require(CapUses.largestBooks(in: scene).first)
        #expect(book.name == "wash" && budget.detail.hasSuffix("wash \(book.bytes) bytes"), "\(budget.detail)")
    }

    @Test func theCheckTellsTheBudget() throws {
        let budget = try #require(try Check.run(scene: tiny.file).first { $0.rule == "budget" })
        #expect(budget.detail.contains("layers 5 of 16"))
        #expect(budget.detail.contains("places 2 of 96"))
    }

    /// The events' share and the man's activities' are told side by side, and together, so the activity flag hides
    /// no liveliness from the reviewer.
    @Test func livelinessIsToldBesideTheActivities() throws {
        var doc = try SceneDocReader.read(Data(contentsOf: tiny.file)).get()
        doc.schedules = [
            SlotSchedule(kind: "ufo", salt: 1, slotSeconds: 3600, chance: 1, seconds: 160, when: EventCondition()),
            SlotSchedule(kind: "surf", salt: 2, slotSeconds: 900, chance: 1, seconds: 40, when: EventCondition(), activity: true),
        ]
        let found = Check.liveliness(doc: doc)
        #expect(found.rule == "lively" && found.severity == .info)
        #expect(found.detail.contains("events 4.4 % of 8 %"), "\(found.detail)")
        #expect(found.detail.contains("the man's activities 4.4 % of 8 %"), "\(found.detail)")
        #expect(found.detail.contains("8.9 % together"), "\(found.detail)")
    }

    @Test func livelyNamesTheThreeShares() throws {
        var doc = try SceneDocReader.read(Data(contentsOf: tiny.file)).get()
        doc.schedules = [
            SlotSchedule(kind: "ufo", salt: 1, slotSeconds: 3600, chance: 1, seconds: 72, when: EventCondition()),
            SlotSchedule(kind: "surf", salt: 2, slotSeconds: 3600, chance: 0, seconds: 40, when: EventCondition(), activity: true),
            SlotSchedule(kind: "flies", salt: 3, slotSeconds: 600, chance: 1, seconds: 120, when: EventCondition(), quiet: true),
        ]
        let found = Check.liveliness(doc: doc)
        #expect(
            found.detail
                == "events 2.0 % of 8 %, the man's activities 0.0 % of 8 %, quiet things 20.0 % of 25 %, 22.0 % together",
            "\(found.detail)")
    }

    @Test func teleportFails() throws {
        func hop(walkThere: Bool) throws -> [Finding] {
            try Check.run(scene: try variant { doc in
                var places = doc["places"] as! [String: Any]
                places["near"] = ["x": 100, "y": 0]
                places["far"] = ["x": 800, "y": 0]
                doc["places"] = places
                doc["paths"] = [
                    ["from": "rocks", "to": "far", "kind": "walk"], ["from": "far", "to": "near", "kind": "walk"],
                ]
                doc["routine"] = [["name": "hop", "when": ["all": ["always"]], "track": "hop"]]
                doc["tracks"] = [
                    "hop": [
                        "loop": 8,
                        "keys": [["t": 0, "place": "near", "walk": true], ["t": 4, "place": "far", "walk": walkThere]],
                    ]
                ]
            })
        }
        let jumped = try hop(walkThere: false)
        #expect(Self.rules(jumped, .fail) == ["M1"], "\(jumped)")
        #expect(jumped.contains { $0.rule == "M1" && $0.detail.contains("far") })
        let walked = try hop(walkThere: true)
        #expect(Self.problems(walked) == [], "\(walked)")
    }

    /// M1's doc check follows the director: a key without walk is where the last walk key round the loop sent him,
    /// at either size, else a fail. A track of several keys with no walk key poses him wherever he was left, a warn;
    /// a track of one key is nothing to compare.
    @Test func teleportsFollowTheDirectorAtBothSizes() throws {
        func hop(_ keys: [[String: Any]]) throws -> [Finding] {
            MotionChecks.m1Teleports(doc: try Shot.doc(try variant { doc in
                var places = doc["places"] as! [String: Any]
                // The same pixel in a 960-wide window, 552 apart in the full screen's 1512.
                places["left"] = ["x": 480, "y": 0]
                places["right"] = ["x": 480, "y": 0, "fromRight": true]
                doc["places"] = places
                doc["paths"] = [
                    ["from": "rocks", "to": "left", "kind": "walk"], ["from": "rocks", "to": "right", "kind": "walk"],
                ]
                doc["routine"] = [["name": "hop", "when": ["all": ["always"]], "track": "hop"]]
                doc["tracks"] = ["hop": ["loop": 8, "keys": keys]]
            }))
        }
        let wide = try hop([["t": 0, "place": "left", "walk": true], ["t": 4, "place": "right"]])
        #expect(wide.count == 1 && wide[0].severity == .fail && wide[0].detail.contains("1512 × 982"), "\(wide)")
        // The key before is a pose key at the same place as the walk key: still where the walk key sent him.
        let posed = try hop([
            ["t": 0, "place": "rocks", "walk": true], ["t": 2, "place": "rocks"], ["t": 4, "place": "left"],
        ])
        #expect(posed.count == 1 && posed[0].detail.contains("from rocks"), "\(posed)")
        let nowhere = try hop([["t": 0, "place": "left"], ["t": 4, "place": "left"]])
        #expect(nowhere.count == 1 && nowhere[0].severity == .warn && nowhere[0].detail.contains("no walk key"), "\(nowhere)")
        #expect(try hop([["t": 0, "place": "left"]]) == [], "one pose key")
        #expect(try hop([["t": 0, "place": "left", "walk": true], ["t": 4, "place": "left"]]) == [])
    }

    /// M1's detectors on placements made up a tick at a time: a jump of two of his pixels, a spot off his grid (while
    /// his pixels are more than a scene pixel), and a way out of sight that comes out where no hidden edge leads.
    @Test func manDetectorsCatchWhatTheyShould() {
        func at(_ x: Int, _ feet: Int, hidden: Bool = false) -> ManPlacement {
            ManPlacement(x: x, feetRow: feet, pose: .stand, frame: 0, facingRight: true, hidden: hidden)
        }
        let row = 400, g = SceneGrid.manScale
        let none: ((x: Int, y: Int), (x: Int, y: Int)) -> Bool = { _, _ in false }
        #expect(MotionChecks.m1Problems([at(100, row), at(100 + g, row), at(100 + g, row - g)], horizonRow: row, hiddenWay: none) == [])
        let jumped = MotionChecks.m1Problems([at(100, row), at(100 + 2 * g, row), at(100 + 4 * g, row)], horizonRow: row, hiddenWay: none)
        #expect(jumped.count == 1 && jumped[0].detail.contains("moves \(2 * g) scene pixels") && jumped[0].detail.contains("1 more"))
        let odd = MotionChecks.m1Problems([at(100, row), at(101, row)], horizonRow: row, hiddenWay: none)
        if g > 1 {
            #expect(odd.count == 1 && odd[0].detail.contains("off his grid"), "\(odd)")
        } else {
            #expect(odd == [], "at 1 pt a pixel every scene pixel is on his grid: \(odd)")
        }
        let inside = [at(100, row), at(100, row, hidden: true), at(300, row, hidden: true), at(300, row)]
        let wrong = MotionChecks.m1Problems(inside, horizonRow: row, hiddenWay: none)
        #expect(wrong.count == 1 && wrong[0].detail.contains("comes out at (300, 400)"), "\(wrong)")
        let door = MotionChecks.m1Problems(inside, horizonRow: row) { a, b in a == (100, row) && b == (300, row) }
        #expect(door == [])
    }

    /// On a way he may move 12 pt a tick: he climbs a ladder or crosses a balcony in one go, but 13 is a jump and
    /// off a way the old limit holds.
    @Test func m1AllowsTwelvePointsATickOnAWay() {
        func at(_ x: Int, way: Bool) -> ManPlacement {
            let box = SceneBox(x: 0, y: 0, width: 1, height: 1)
            return ManPlacement(
                x: x, feetRow: 400, pose: .stand, frame: 0, facingRight: true, hidden: false,
                way: way ? WayState(clip: box, extent: box, place: "hatch") : nil)
        }
        let none: ((x: Int, y: Int), (x: Int, y: Int)) -> Bool = { _, _ in false }
        let moving = { (step: Int, way: Bool) in
            MotionChecks.m1Problems(
                [at(100, way: way), at(100 + step, way: way), at(100 + 2 * step, way: way)], horizonRow: 400,
                hiddenWay: none)
        }
        #expect(moving(10, true) == [])
        #expect(moving(12, true) == [])
        #expect(moving(13, true).contains { $0.detail.contains("moves 13") })
        #expect(moving(2 * SceneGrid.manScale, false).count == 1)
        // The step a way out ends with, onto the place off the way, and the step from his rest onto a way in are the
        // way's own; two steps off a way are not.
        let ends = { (ways: [Bool], place: Int) in
            MotionChecks.m1Problems(
                zip([100, 110, 120], ways).map { at($0, way: $1) }, horizonRow: 400, hiddenWay: none,
                placeSpot: { $0 == "hatch" ? (place, 400) : nil })
        }
        #expect(ends([true, true, false], 120) == [])
        #expect(ends([false, true, true], 100) == [])
        #expect(ends([false, false, false], 100).count == 1)
        // Onto a way or off it from anywhere but its place is a jump.
        #expect(ends([true, true, false], 300).count == 1)
        #expect(ends([false, true, true], 300).count == 1)
    }

    /// A way's place says where he went in and came out, so the spots are the places' own, not his box's.
    @Test func m1TakesAWaysPlaceForWhereHeWentIn() {
        let box = SceneBox(x: 0, y: 0, width: 1, height: 1)
        func at(_ x: Int, _ feet: Int, place: String?, hidden: Bool = false) -> ManPlacement {
            ManPlacement(
                x: x, feetRow: feet, pose: .stand, frame: 0, facingRight: true, hidden: hidden,
                way: place.map { WayState(clip: box, extent: box, place: $0) })
        }
        let spots: [String: (x: Int, y: Int)] = ["hatch": (200, 300), "balcony": (500, 250)]
        let placements = [
            at(200, 338, place: "hatch"), at(200, 338, place: nil, hidden: true), at(500, 250, place: nil, hidden: true),
            at(523, 250, place: "balcony"),
        ]
        let linked: ((x: Int, y: Int), (x: Int, y: Int)) -> Bool = { a, b in
            a == spots["hatch"]! && b == spots["balcony"]!
        }
        let seen = MotionChecks.m1Problems(
            placements, horizonRow: 400, hiddenWay: linked, placeSpot: { spots[$0] })
        #expect(seen == [], "\(seen)")
        let without = MotionChecks.m1Problems(placements, horizonRow: 400, hiddenWay: linked)
        #expect(without.count == 1 && without[0].detail.contains("comes out at"), "\(without)")
    }

    /// R2's summed-area tables give each plate's means in four lookups: the same means as summing the box pixel by
    /// pixel on tiny, and a doc at the item cap, every item a full-window plate, judged in seconds.
    /// A ride's cut is the one move M1 lets through: a gust's ride that cuts 12 px to the right at its key, with the
    /// key's new drawing, passes; the same 12 px over two keys a tick apart, without the cut, fails. The step's pose is
    /// `stand`, which holds frame 0, so the only new drawing at the cut is the key's.
    @Test func m1LetsARidesJumpThroughWithItsNewDrawing() throws {
        let doc = try Shot.doc(try variant { doc in
            doc["schedules"] = [
                ["kind": "gust", "salt": 1, "slotSeconds": 600, "chance": 1, "seconds": 30, "when": [:]],
            ]
            // He stands at rocks, where the ride begins, so he never has to get there without a path.
            doc["routine"] = [["name": "home", "when": ["all": ["always"]], "place": "rocks"]]
            doc["scripts"] = ["gust": ["steps": [["seconds": 5, "pose": "stand", "ride": "blow"]], "schedules": ["gust"]]]
            doc["tracks"] = [
                "blow": [
                    "loop": 10,
                    "keys": [
                        ["t": 0, "place": "rocks"],
                        ["t": 2, "place": "rocks", "by": ["dx": 12, "dy": 0], "pose": "brace", "jump": true],
                    ],
                ]
            ]
        })
        // The cut table: from rocks, where the ride is held before its key, to 12 px right of it.
        let graph = MotionChecks.placeGraph(doc, MotionChecks.size)
        let rocks = try #require(graph.point("rocks"))
        let cuts = MotionChecks.rideCuts(doc, graph)
        #expect(cuts.count == 1)
        #expect(cuts.first.map { $0.from == (rocks.x, rocks.y) && $0.to == (rocks.x + 12, rocks.y) } == true, "\(cuts)")
        // The Director shows the jump key's brace on the cut's tick, so M1 lets the 12 px through.
        #expect(MotionChecks.m1Storm(doc: doc) == [])
        var held = doc
        held.tracks["blow"]!.keys = [
            TrackKey(t: 0, place: "rocks"),
            TrackKey(t: 2 - 1 / 24.0, place: "rocks"),
            TrackKey(t: 2, place: "rocks", pose: .brace, by: TrackOffset(dx: 12, dy: 0)),
        ]
        let moved = MotionChecks.m1Storm(doc: held)
        #expect(moved.contains { $0.detail.contains("moves 12 scene pixels") }, "\(moved)")
    }

    /// M1's cut on placements: 12 px between the cut's two spots with a new drawing passes; the same move in the same
    /// drawing, or elsewhere than the cut, fails.
    @Test func m1LetsACutThroughOnlyWithANewDrawing() {
        let row = 400
        let none: ((x: Int, y: Int), (x: Int, y: Int)) -> Bool = { _, _ in false }
        let cuts = [MotionChecks.Cut(from: (100, row), to: (112, row))]
        func at(_ x: Int, _ pose: ManPose) -> ManPlacement {
            ManPlacement(x: x, feetRow: row, pose: pose, frame: 0, facingRight: true, hidden: false)
        }
        #expect(MotionChecks.m1Problems([at(100, .stand), at(112, .brace)], horizonRow: row, cuts: cuts, hiddenWay: none) == [])
        #expect(MotionChecks.m1Problems([at(100, .stand), at(112, .stand)], horizonRow: row, cuts: cuts, hiddenWay: none).count == 1)
        #expect(MotionChecks.m1Problems([at(100, .stand), at(124, .brace)], horizonRow: row, cuts: cuts, hiddenWay: none).count == 1)
        #expect(MotionChecks.m1Problems([at(100, .stand), at(112, .brace)], horizonRow: row, hiddenWay: none).count == 1)
    }

    /// M1 measures him as he is drawn: in the air his row may move as a fall does, `airStep` a tick, and on the ground
    /// a pixel. A gust's rigid ride over 30 ticks, a pixel a tick to the right with his height a parabola to 20,
    /// passes; the same flight written as a move of the ground fails as it always has.
    @Test func inTheAirHisRowMayMoveAsAFallAndOnTheGroundAPixel() throws {
        let height = { (m: Int) in Int((20 * (1 - pow(Double(m - 15) / 15, 2))).rounded()) }
        let keys: [[String: Any]] = (0...30).map { m in
            var key: [String: Any] = ["t": Double(24 + m) / 24, "place": "rocks", "by": ["dx": m, "dy": 0]]
            if height(m) != 0 { key["lift"] = height(m) }
            return key
        }
        let doc = try Shot.doc(try variant { doc in
            doc["schedules"] = [
                ["kind": "gust", "salt": 1, "slotSeconds": 600, "chance": 1, "seconds": 30, "when": [:]],
            ]
            doc["routine"] = [["name": "home", "when": ["all": ["always"]], "place": "rocks"]]
            doc["scripts"] = ["gust": ["steps": [["seconds": 3, "pose": "stand", "ride": "fly"]], "schedules": ["gust"]]]
            doc["tracks"] = ["fly": ["loop": 10, "rigid": true, "keys": [["t": 0, "place": "rocks"]] + keys]]
        })
        #expect(doc.tracks["fly"]?.keys.map(\.lift).max() == 20)
        #expect(MotionChecks.m1Storm(doc: doc) == [])
        var ground = doc
        ground.tracks["fly"]!.keys = ground.tracks["fly"]!.keys.map { key in
            var key = key
            key.by = TrackOffset(dx: key.by?.dx ?? 0, dy: Int(key.lift))
            key.lift = 0
            return key
        }
        let moved = MotionChecks.m1Storm(doc: ground)
        #expect(moved.contains { $0.rule == "M1" && $0.detail.contains("in a tick, at most 1") }, "\(moved)")

        // On placements: his drawn row may move airStep a tick where he is in the air on either tick, never one more,
        // and his column a pixel there too.
        let row = 400
        let none: ((x: Int, y: Int), (x: Int, y: Int)) -> Bool = { _, _ in false }
        func at(_ x: Int, lift: Int) -> ManPlacement {
            ManPlacement(x: x, feetRow: row, pose: .stand, frame: 0, facingRight: true, hidden: false, lift: lift)
        }
        let flight = { (lifts: [Int], step: Int) in
            MotionChecks.m1Problems(lifts.enumerated().map { at(100 + step * $0.offset, lift: $0.element) }, horizonRow: row, hiddenWay: none)
        }
        let step = Int(SceneDocReader.Caps.airStep)
        #expect(flight([0, step, 2 * step, step, 0], 1) == [])
        #expect(flight([0, step, 2 * step + 1, step, 0], 1).contains { $0.detail.contains("moves \(step + 1)") })
        #expect(flight([0, step, 2 * step, step, 0], 2).count == 1)
        #expect(flight([0, 0, 0], 1) == [])
    }

    @Test func plateMeansCostTheSameForAThousandPlates() throws {
        /// Pixel by pixel, as R2 first had it.
        func naive(_ layer: RGBAImage, _ sky: RGBAImage, _ box: (plate: String, x: Int, y: Int, width: Int, height: Int))
            -> (plate: Double, sky: Double)?
        {
            let x0 = max(box.x, 0), y0 = max(box.y, 0)
            let x1 = min(box.x + box.width, layer.width), y1 = min(box.y + box.height, layer.height)
            guard x1 > x0, y1 > y0 else { return nil }
            var plate = 0.0, behind = 0.0, n = 0
            for y in y0..<y1 {
                for x in x0..<x1 {
                    let i = (y * layer.width + x) * 4
                    let a = Double(layer.pixels[i + 3])
                    guard a > 0 else { continue }
                    let p = layer.pixels
                    plate += Contrast.luminance(Double(p[i]) * 255 / a, Double(p[i + 1]) * 255 / a, Double(p[i + 2]) * 255 / a)
                    let s = Contrast.shown(sky, i)
                    behind += Contrast.luminance(Double(s.0), Double(s.1), Double(s.2))
                    n += 1
                }
            }
            return n > 0 ? (plate / Double(n), behind / Double(n)) : nil
        }
        let doc = try Shot.doc(tiny.file)
        let sky = try #require(doc.layers.firstIndex { $0.kind == .sky })
        let land = try #require(doc.layers.firstIndex { $0.kind == .plates })
        try Shot.withRenderer { renderer in
            for moment in [Check.day, Contrast.night] {
                let run = try ShotRun(file: tiny.file, options: try ShotOptions.parse(["--at", moment]), renderer: renderer)
                let skyImage = run.render(at: 20, still: false, layers: [sky])
                let layerImage = run.render(at: 20, still: false, layers: [land])
                let sums = Contrast.CoverSums(layer: layerImage, skyLuminance: Contrast.CoverSums.skyLuminance(skyImage))
                let boxes = run.scene.shownPlates(layer: land, frame: run.frame(at: 20))
                #expect(boxes.count == 2)
                for box in boxes {
                    let fast = try #require(sums.means(in: box)), slow = try #require(naive(layerImage, skyImage, box))
                    #expect(abs(fast.plate - slow.plate) < 1e-9 && abs(fast.sky - slow.sky) < 1e-9, "\(box.plate) at \(moment)")
                }
            }
        }

        // 1024 items, the doc's cap, in four layers of 256, each a plate over the whole window.
        let crowded = try variant { doc in
            var plates = doc["plates"] as! [String: Any]
            plates["wall"] = [
                "palette": "land", "width": 960, "height": 600,
                "shapes": [["kind": "box", "ink": 1, "x": 0, "y": 0, "w": 960, "h": 600]],
            ]
            doc["plates"] = plates
            var layers = doc["layers"] as! [[String: Any]]
            let after = layers.firstIndex { $0["name"] as? String == "sky" }! + 1
            for l in 0..<4 {
                let items = (0..<(l < 3 ? 256 : 256 - 3)).map { k -> [String: Any] in
                    ["id": "wall\(l)-\(k)", "plate": "wall", "anchor": ["x": 0, "y": 360]]
                }
                layers.insert(["name": "walls\(l)", "kind": "plates", "cadence": 0, "items": items], at: after + l)
            }
            doc["layers"] = layers
        }
        let crowdedDoc = try Shot.doc(crowded)
        #expect(crowdedDoc.layers.reduce(0) { $0 + $1.items.count } == SceneDocReader.Caps.items)
        let clock = ContinuousClock()
        let findings = try Shot.withRenderer { renderer -> [Finding] in
            // R2's own work at one moment, the renders made first: the sky's luminance, every plates layer's tables
            // and all 1024 boxes. Pixel by pixel this was 1024 × 576 000 pixels a moment.
            let run = try ShotRun(file: crowded, options: try ShotOptions.parse(["--at", Check.day]), renderer: renderer)
            let skyImage = run.render(at: 20, still: false, layers: [sky])
            let layers = crowdedDoc.layers.indices.filter { crowdedDoc.layers[$0].kind == .plates }
            let images = layers.map { run.render(at: 20, still: false, layers: [$0]) }
            let start = clock.now
            let skyLuminance = Contrast.CoverSums.skyLuminance(skyImage)
            var judged = 0
            for (layer, image) in zip(layers, images) {
                let sums = Contrast.CoverSums(layer: image, skyLuminance: skyLuminance)
                for box in run.scene.shownPlates(layer: layer, frame: run.frame(at: 20)) where sums.means(in: box) != nil {
                    judged += 1
                }
            }
            let tables = clock.now - start
            #expect(judged == SceneDocReader.Caps.items - 1, "every plate but tiny's sea item")
            // Against the pixel-by-pixel sum of one full-window box, timed on the same machine at the same load: the
            // old way paid that for each of the 1023 boxes; the tables cost a few boxes' worth, whatever the count.
            let wall = try #require(run.scene.shownPlates(layer: layers[1], frame: run.frame(at: 20)).first)
            let naiveStart = clock.now
            #expect(naive(images[1], skyImage, wall) != nil)
            let oneBox = clock.now - naiveStart
            #expect(tables < oneBox * 20, "R2 at one moment took \(tables), one box pixel by pixel \(oneBox)")
            return try Contrast.readability(file: crowded, doc: crowdedDoc, renderer: renderer)
        }
        // Each layer's wall is one finding at most, however many items show it.
        let r2 = findings.filter { $0.rule == "R2" }
        #expect(r2.count <= 4, "\(r2)")
        #expect(r2.allSatisfy { f in (1...10).contains { f.detail.contains(" at \($0) of 10 clear moments") } }, "\(r2)")
    }

    @Test func boilingAtTwentyFails() throws {
        func boiling(fps: Double) throws -> [Finding] {
            try Check.run(scene: try variant { doc in
                var sprites = doc["sprites"] as! [String: [String: Any]]
                sprites["wave"]!["boil"] = true
                sprites["wave"]!["fps"] = fps
                doc["sprites"] = sprites
            })
        }
        let fast = try boiling(fps: 20)
        #expect(Self.rules(fast, .fail) == ["M4"], "\(fast)")
        #expect(fast.contains { $0.rule == "M4" && $0.detail.contains("wave") })
        #expect(Self.problems(try boiling(fps: 12)) == [])
    }

    @Test func fastFlipbookFails() throws {
        func gliding(apart: Int) throws -> [Finding] {
            try Check.run(scene: try variant { doc in
                Self.addPlaces(&doc, apart: apart)
                doc["tracks"] = ["glide": ["loop": 2, "keys": [["t": 0, "place": "a"], ["t": 1, "place": "b"]]]]
                Self.setSea(&doc, items: [["id": "wave", "sprite": "wave", "track": "glide"]])
            })
        }
        let fast = try gliding(apart: 60)
        #expect(Self.rules(fast, .fail) == ["schema", "M8"], "\(fast)")
        #expect(fast.contains { $0.rule == "M8" && $0.detail.contains("glide") && $0.detail.contains("1512") })
        let slow = try gliding(apart: 24)
        #expect(Self.problems(slow) == [], "\(slow)")
    }

    /// A theme is the community's: the check stays bounded on its numbers. A scheduled flipbook's track is sampled a
    /// tick at a time through its event, and an event may last as long as its slot, a year at most, so the sampling
    /// stops after two of the track's loops; on a doc the reader refuses, where the length is anything, it is not
    /// sampled at all. A number no Double holds (1e400) never decodes, and JSON has no NaN or infinity.
    @Test func longEventsStayBounded() throws {
        func leaping(seconds: Double) throws -> URL {
            try variant { doc in
                Self.addPlaces(&doc, apart: 24)
                doc["tracks"] = ["glide": ["loop": 2, "keys": [["t": 0, "place": "a"], ["t": 1, "place": "b"]]]]
                doc["schedules"] = [
                    ["kind": "leap", "salt": 1, "slotSeconds": seconds, "chance": 0.05, "seconds": seconds, "when": [:]],
                ]
                Self.setSea(&doc, items: [["id": "wave", "sprite": "wave", "track": "glide", "schedule": "leap"]])
            }
        }
        // Past the reader's year-long slot: refused, and the rest of the doc-only rules finish at once.
        let clock = ContinuousClock()
        let refusedStart = clock.now
        let refused = try Check.run(scene: try leaping(seconds: 1e300))
        #expect(clock.now - refusedStart < .seconds(10))
        #expect(Self.rules(refused, .fail) == ["schema"], "\(refused)")

        // A year-long event the reader takes: sampled over two loops, not a year of ticks.
        let yearLong = try leaping(seconds: 366 * 86_400)
        let doc = try Shot.doc(yearLong)
        let sampledStart = clock.now
        #expect(MotionChecks.m7m8(doc: doc) == [])
        #expect(clock.now - sampledStart < .seconds(2))
        let taken = try Check.run(scene: yearLong)
        #expect(Self.problems(taken) == [], "\(taken)")

        // The sampler on its own refuses lengths and loops that are not positive finite numbers.
        let track = Track(loop: 2, keys: [TrackKey(t: 0, place: "a"), TrackKey(t: 1, place: "b")])
        let place = { (_: String) -> (x: Int, y: Int)? in (0, 0) }
        for length in [Double.nan, .infinity, -1, 0] { #expect(MotionChecks.fastestTick(track, length: length, place) == nil) }
        let endless = Track(loop: .infinity, keys: track.keys)
        #expect(MotionChecks.fastestTick(endless, length: 1e300, place) == nil)
    }

    @Test func equalLoopsFail() throws {
        let findings = try Check.run(scene: try variant { doc in
            Self.addPlaces(&doc, apart: 24)
            doc["tracks"] = [
                "out": ["loop": 8, "keys": [["t": 0, "place": "a"], ["t": 4, "place": "b"]]],
                "back": ["loop": 8, "keys": [["t": 0, "place": "b"], ["t": 4, "place": "a"]]],
            ]
            Self.setSea(&doc, items: [
                ["id": "wave", "sprite": "wave", "track": "out"], ["id": "wave2", "sprite": "wave", "track": "back"],
            ])
        })
        #expect(Self.rules(findings, .fail) == ["M5"], "\(findings)")
        #expect(findings.contains { $0.rule == "M5" && $0.detail.contains("out") && $0.detail.contains("back") })
    }

    /// A hidden item a script shows plays from the start of its step (DocScene.itemDraws), so one shown for no longer
    /// than its flipbook lasts never loops, and M5 leaves it out: a catch's landing and swings may each last their
    /// step. Shown longer, as in the grill's last step, which holds while the compaction lasts, it loops and counts.
    @Test func m5LeavesOutWhatAScriptShowsOnce() {
        func doc(landing: Double, grillShows: Bool = false) -> SceneDoc {
            let book = Flipbook(palette: "p", width: 4, height: 4, frames: Array(repeating: [], count: 12), fps: 12)
            return SceneDoc(
                name: "t", title: "t", author: "t", version: "1", license: "MIT", horizon: 0.4, rim: [],
                palettes: ["p": Palette(stops: [PaletteStop(elevation: 0, colors: ["#ffffff"])])],
                sprites: ["a": book, "b": book, "c": book], places: ["home": Anchor(x: 0, y: 0)],
                alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
                scripts: [
                    "catch": SceneScript(steps: [
                        ScriptStep(seconds: landing, show: ["landing"]),
                        ScriptStep(seconds: 1, show: ["swing"], hide: ["landing"]),
                    ]),
                    "grill": SceneScript(steps: [ScriptStep(seconds: 1, show: grillShows ? ["embers"] : [])]),
                ],
                layers: [
                    LayerDoc(name: "props", kind: .sprites, cadence: 1, items: [
                        LayerItem(id: "landing", sprite: "a", at: "home", hidden: true),
                        LayerItem(id: "swing", sprite: "b", at: "home", hidden: true),
                        LayerItem(id: "embers", sprite: "c", at: "home", hidden: true),
                    ]),
                    LayerDoc(name: "beam", kind: .beam, cadence: 1),
                ])
        }
        // Each shown for its 1 s step: neither loops.
        #expect(MotionChecks.m5(doc: doc(landing: 1)) == [])
        // The landing's 1.5 s step loops it, but it loops alone; the embers likewise, held by the grill.
        #expect(MotionChecks.m5(doc: doc(landing: 1.5)) == [])
        #expect(MotionChecks.m5(doc: doc(landing: 1, grillShows: true)) == [])
        // Both loop in 1 s: side by side alike. The swing, shown for its step, is left out still.
        let both = MotionChecks.m5(doc: doc(landing: 1.5, grillShows: true))
        #expect(both.count == 1, "\(both)")
        #expect(both.first?.detail.contains("flipbook a") == true && both.first?.detail.contains("flipbook c") == true)
    }

    /// A flipbook that plays its drawings through `play` loops in its played frames, not its drawings [R50]: two
    /// drawings played 12 times at 12 fps loop in 1 s, as a plain flipbook of 12 frames does, and the two clash.
    @Test func m5CountsAPlayedFlipbooksFrames() {
        let plain = Flipbook(palette: "p", width: 4, height: 4, frames: Array(repeating: [], count: 12), fps: 12)
        let played = Flipbook(
            palette: "p", width: 4, height: 4, frames: [[], []], play: [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1], fps: 12)
        let doc = SceneDoc(
            name: "t", title: "t", author: "t", version: "1", license: "MIT", horizon: 0.4, rim: [],
            palettes: ["p": Palette(stops: [PaletteStop(elevation: 0, colors: ["#ffffff"])])],
            sprites: ["a": plain, "b": played], places: ["home": Anchor(x: 0, y: 0)],
            alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "props", kind: .sprites, cadence: 1, items: [
                    LayerItem(id: "a", sprite: "a", at: "home"), LayerItem(id: "b", sprite: "b", at: "home"),
                ]),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
            ])
        let found = MotionChecks.m5(doc: doc)
        #expect(found.count == 1 && found.first?.detail.contains("flipbook b") == true, "\(found)")
    }

    /// The beam's light is the same colour asked, done and urgent: the three no longer read apart in a still (A1).
    /// Urgent's summed light is still 1 / 0.75 of asking's, since the hurried beam's strength is the engine's, not the
    /// theme's colour (ruling R25), so A2 holds.
    @Test func sameAlarmColoursFail() throws {
        let findings = try Check.run(scene: try variant { doc in
            var layers = doc["layers"] as! [[String: Any]]
            let i = layers.firstIndex { $0["name"] as? String == "beam" }!
            var params = layers[i]["params"] as! [String: Any]
            for light in ["asking", "done", "urgent"] { params[light] = "#ff6c2f" }
            layers[i]["params"] = params
            doc["layers"] = layers
        })
        #expect(Self.rules(findings, .fail) == ["A1"], "\(findings)")
        #expect(findings.filter { $0.rule == "A1" }.count == 3, "asking, done and urgent, pair by pair: \(findings)")
        #expect(findings.filter { $0.rule == "A1" }.allSatisfy { $0.detail.contains("`lamp`") }, "it names the fix")
        #expect(!findings.contains { $0.rule == "A2" }, "the wedge is there, and urgent's is stronger")
    }

    /// A lamp-only alarm (ruling R51): with no ray, the lit glass alone tells asking, done and urgent apart in a still.
    /// A window 16 × 16 is enough for A1; one 6 × 6 is not, and A1 says how much glass it wants. A2 has no wedge to
    /// compare and says so as a note, never a fail: urgent is told by its colour.
    @Test func aLampOnlyAlarmIsJudgedByItsGlass() throws {
        func window(_ side: Int) throws -> URL {
            try variant { doc in
                var layers = doc["layers"] as! [[String: Any]]
                let i = layers.firstIndex { $0["name"] as? String == "beam" }!
                layers[i]["params"] = [
                    "origin": "lamp", "ray": false,
                    "lamp": ["x": -side / 2, "y": -side / 2, "w": side, "h": side],
                ] as [String: Any]
                doc["layers"] = layers
            }
        }
        let big = try Check.run(scene: try window(16))
        #expect(!big.contains { $0.severity == .fail }, "\(big)")
        #expect(!big.contains { $0.rule == "A2" }, "urgent's lamp pulses, so A2 holds: \(big)")

        let small = try Check.run(scene: try window(6))
        #expect(Self.rules(small, .fail) == ["A1"], "\(small)")
        let a1 = small.filter { $0.rule == "A1" }
        #expect(a1.allSatisfy { $0.detail.contains("200") && $0.detail.contains("lamp") }, "\(small)")
        #expect(a1.allSatisfy { !$0.detail.contains("flash") }, "a beam with no ray has no flash to blame: \(a1)")
    }

    // MARK: An alarm's script, judged by its lights

    /// The alarm-script theme's scene file with `change` made to its JSON, and the doc the reader makes of it.
    static func alarmScript(_ change: (inout [String: Any]) -> Void) throws -> (file: URL, doc: SceneDoc) {
        let file = try ThemeKitTests.variant(of: try AlarmScriptTheme.baked().file, change)
        return (file, try SceneDocReader.read(Data(contentsOf: file)).get())
    }

    /// A theme whose alarm names a script tells its three states apart by the palettes of its lights: shot a second
    /// into the script's held step, the lantern in `glow`, `glowDone` and `glowUrgent` differs pair by pair. With done's
    /// palette made asking's, asking and done read the same, and A1 says the palettes are what tell them apart.
    @Test func anAlarmsScriptIsToldApartByItsLights() throws {
        let (file, doc) = try AlarmScriptTheme.baked()
        let apart = try Shot.withRenderer { try AlarmChecks.a1(file: file, doc: doc, renderer: $0) }
        #expect(apart == [], "\(apart)")

        let same = try Self.alarmScript { json in
            var palettes = json["palettes"] as! [String: Any]
            palettes["glowDone"] = palettes["glow"]
            json["palettes"] = palettes
        }
        let alike = try Shot.withRenderer { try AlarmChecks.a1(file: same.file, doc: same.doc, renderer: $0) }
        #expect(
            alike.contains { $0.severity == .fail && $0.detail.contains("asking and done") && $0.detail.contains("palettes") },
            "\(alike)")
    }

    /// A2 on an alarm's script: urgent's lights, summed over the boxes the things in the alarm's light are drawn at,
    /// pulse; the post as large as the lantern in the same layer, which never pulses, is not counted. With no thing in
    /// the alarm's light, nothing shows urgent to pulse, and A2 fails saying so.
    @Test func a2WantsAnAlarmsUrgentLightToPulse() throws {
        let (file, doc) = try AlarmScriptTheme.baked()
        let pulsing = try Shot.withRenderer { try AlarmChecks.a2(file: file, doc: doc, renderer: $0) }
        #expect(pulsing == [], "\(pulsing)")

        // A light on a thing out of the alarm's light needs a colour of its own.
        let plain = try Self.alarmScript { json in
            var layers = json["layers"] as! [[String: Any]]
            for i in layers.indices {
                if var items = layers[i]["items"] as? [[String: Any]] {
                    for k in items.indices { items[k]["alarmLight"] = nil }
                    layers[i]["items"] = items
                }
                if var params = layers[i]["params"] as? [String: Any], var lights = params["lights"] as? [[String: Any]] {
                    for k in lights.indices { lights[k]["color"] = "#ffb060" }
                    params["lights"] = lights
                    layers[i]["params"] = params
                }
            }
            json["layers"] = layers
        }
        let unlit = try Shot.withRenderer { try AlarmChecks.a2(file: plain.file, doc: plain.doc, renderer: $0) }
        #expect(
            unlit.contains { $0.rule == "A2" && $0.severity == .fail && $0.detail.contains("no alarm's light") },
            "\(unlit)")
    }

    /// A3 on an alarm's script notes each place from which the light is on before the script's lit step has begun:
    /// from 400 pt off, a run past `Director.lightDeadline`, the light stands at the alarm's place before he is there.
    /// From the alarm's place itself he lights it in the script.
    @Test func a3SaysWhereTheLightStandsBeforeHim() throws {
        let before = "the light stands there before him"
        let near = AlarmChecks.a3(doc: try AlarmScriptTheme.baked().doc)
        #expect(!near.contains { $0.detail.contains(before) }, "\(near)")
        #expect(!near.contains { $0.severity == .fail }, "\(near)")

        let far = AlarmChecks.a3(doc: try AlarmScriptTheme.baked(away: 400).doc)
        #expect(
            far.contains { $0.rule == "A3" && $0.severity == .info && $0.detail.contains("far") && $0.detail.contains(before) },
            "\(far)")
        #expect(!far.contains { $0.severity == .fail }, "\(far)")
    }

    /// A question that comes on the first tick of his way into a nest lets the way in finish before the quick way out
    /// plays, so it is later than one that finds him at rest there by what was left of the way in. A3 counts it: in
    /// the hammock theme it is the latest case, and the note says so.
    @Test func a3CountsAQuestionOnTheWayIn() throws {
        let doc = try AlarmScriptTheme.baked(nest: true).doc
        let graph = MotionChecks.placeGraph(doc, MotionChecks.size)
        let times = AlarmChecks.alarmTimes(doc: doc, graph: graph, places: AlarmChecks.a3Places(doc))
        let rest = try #require(times.first { $0.from == "nest" && !$0.onTheWayIn }?.seconds, "\(times)")
        let wayIn = try #require(times.first { $0.from == "nest" && $0.onTheWayIn }?.seconds, "\(times)")
        let left = try #require(doc.seconds(ofScript: "lieDown")) - MotionChecks.tick
        #expect(abs(wayIn - (rest + left)) <= 1e-6, "at rest \(rest) s, on the way in \(wayIn) s")

        let findings = AlarmChecks.a3(doc: doc)
        #expect(!findings.contains { $0.severity == .fail }, "\(findings)")
        #expect(
            findings.contains {
                $0.rule == "A3" && $0.detail.contains("the light was on by \(Contrast.fixed(wayIn)) s")
                    && $0.detail.contains("the latest from nest, asked on his way in")
            },
            "\(findings)")
    }

    /// A2 for a lamp-only beam (ruling R52): urgent's lamp summed at its brightest and half a pulse later must fall to
    /// 0.7 of itself or less, or A2 fails; a lamp that shows nothing urgent fails too.
    @Test func a2WantsALampOnlyUrgentToPulse() {
        #expect(AlarmChecks.lampPulse(bright: 1000, dim: 500) == nil)
        #expect(AlarmChecks.lampPulse(bright: 1000, dim: 700) == nil)
        let flat = AlarmChecks.lampPulse(bright: 1000, dim: 990)
        #expect(flat?.rule == "A2" && flat?.severity == .fail && flat?.detail.contains("pulse") == true, "\(String(describing: flat))")
        #expect(AlarmChecks.lampPulse(bright: 0, dim: 0)?.severity == .fail)
    }

    /// The lamp fills the glass in the alarm's colour (ruling R31). In A1's still the beam stands pointing right and
    /// its flash already tells asking from done within some scene pixels of the lantern, so a lamp adds pixels
    /// that read apart where it reaches past the flash. A2 sums the beam's light, not the lamp's: a lamp far wider
    /// than three lantern sizes, the same in both states, leaves the sums alone.
    @Test func theLampHelpsA1AndStaysOutOfA2() throws {
        func withLamp(_ lamp: [String: Any]?) throws -> URL {
            try variant { doc in
                var layers = doc["layers"] as! [[String: Any]]
                let i = layers.firstIndex { $0["name"] as? String == "beam" }!
                var params = layers[i]["params"] as! [String: Any]
                params["lamp"] = lamp
                layers[i]["params"] = params
                doc["layers"] = layers
            }
        }
        func differing(_ file: URL) throws -> Int {
            let images = try ["asking", "done"].map { signal -> RGBAImage in
                let options = try ShotOptions.parse(["--at", Check.day, "--signals", signal, "--still"])
                return try Shot.withRenderer {
                    try ShotRun(file: file, options: options, renderer: $0).render(at: options.seconds, still: true)
                }
            }
            return AlarmChecks.differing(images[0], images[1])
        }
        let bare = try differing(withLamp(nil))
        let lit = try differing(withLamp(["x": -60, "y": -10, "w": 120, "h": 20]))
        #expect(lit >= bare + 400, "\(lit) pixels read apart with the lamp, \(bare) without")

        func a2(_ file: URL) throws -> [Finding] {
            let doc = try SceneDocReader.read(Data(contentsOf: file)).get()
            return try Shot.withRenderer { try AlarmChecks.a2(file: file, doc: doc, renderer: $0) }
        }
        let wide = try a2(withLamp(["x": -250, "y": -10, "w": 500, "h": 20]))
        #expect(wide == (try a2(withLamp(nil))), "\(wide)")
        #expect(!wide.contains { $0.severity == .fail }, "\(wide)")
    }

    /// An item shown while the lantern is lit (ruling R31) keeps tiny clean: M2, M3 and M6 render it as they do any
    /// plate, hidden at DAY with no question, and A1's stills, asked, show it.
    @Test func aLitItemIsClean() throws {
        let file = try variant { doc in
            var layers = doc["layers"] as! [[String: Any]]
            let i = layers.firstIndex { $0["name"] as? String == "land" }!
            var items = layers[i]["items"] as! [[String: Any]]
            items.append(["id": "glazing", "plate": "tower", "anchor": ["x": 120, "y": 0], "when": ["all": ["lit"]]])
            layers[i]["items"] = items
            doc["layers"] = layers
        }
        let findings = try Check.run(scene: file)
        #expect(Self.problems(findings) == [], "\(findings)")
    }

    /// M2 knows a screen's inside (ruling R32b): fine screens at every level and turn, whose pixels between dots have
    /// no solid neighbour at pitch 3, pass, since inside a screened shape only the dots' edges are partly covered.
    @Test func fineScreensPassM2() throws {
        let file = try variant { doc in
            var shapes: [[String: Any]] = []
            for (row, angle) in [0, 15, 45].enumerated() {
                for (column, level) in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9].enumerated() {
                    shapes.append([
                        "kind": "box", "ink": 2, "x": column * 40, "y": row * 30, "w": 40, "h": 30,
                        "screen": ["pitch": 3, "angle": angle, "level": level],
                    ])
                }
            }
            var plates = doc["plates"] as! [String: Any]
            plates["tones"] = ["palette": "land", "width": 360, "height": 90, "shapes": shapes]
            doc["plates"] = plates
            var layers = doc["layers"] as! [[String: Any]]
            let i = layers.firstIndex { $0["name"] as? String == "land" }!
            var items = layers[i]["items"] as! [[String: Any]]
            items.append(["id": "tones", "plate": "tones", "anchor": ["x": 200, "y": 200]])
            layers[i]["items"] = items
            doc["layers"] = layers
        }
        let doc = try Shot.doc(file)
        let findings = try Shot.withRenderer { try MotionChecks.frames(file: file, doc: doc, renderer: $0) }
        #expect(!findings.contains { $0.rule == "M2" }, "\(findings)")
    }

    /// Tiny with a plate `hair` of dust, a dot on every pixel corner of a 6 × 6 block (each pixel holds four quarters of
    /// dots, about a fifth covered, and no pixel inside is empty or full: an unscreened fade), and beside it, not over
    /// it, a fine screen at half; shown `when` given. M2's findings on it.
    func dust(_ withDust: Bool = true, when: [String]? = nil) throws -> [Finding] {
        let file = try variant { doc in
            var shapes: [[String: Any]] = []
            if withDust {
                for i in 0...6 {
                    for j in 0...6 {
                        let cx: Double = 10 + Double(i), cy: Double = 10 + Double(j)
                        shapes.append(["kind": "ellipse", "ink": 2, "cx": cx, "cy": cy, "rx": 0.4, "ry": 0.4])
                    }
                }
            }
            let screen: [String: Any] = ["pitch": 3, "angle": 15, "level": 0.5]
            shapes.append(["kind": "box", "ink": 2, "x": 22, "y": 6, "w": 16, "h": 30, "screen": screen])
            var plates = doc["plates"] as! [String: Any]
            plates["hair"] = ["palette": "land", "width": 40, "height": 44, "shapes": shapes]
            doc["plates"] = plates
            var layers = doc["layers"] as! [[String: Any]]
            let i = layers.firstIndex { $0["name"] as? String == "land" }!
            var items = layers[i]["items"] as! [[String: Any]]
            var item: [String: Any] = ["id": "hair", "plate": "hair", "anchor": ["x": 200, "y": 200]]
            if let when { item["when"] = ["all": when] }
            items.append(item)
            layers[i]["items"] = items
            doc["layers"] = layers
        }
        let doc = try Shot.doc(file)
        #expect(MotionChecks.hasScreens(doc), "so M2 draws the screens-off run beside the real one")
        return try Shot.withRenderer { try MotionChecks.frames(file: file, doc: doc, renderer: $0) }
            .filter { $0.rule == "M2" }
    }

    /// End to end (ruling R32b): beside a screened shape, not over it, an unscreened fade still fails M2; the screen
    /// alone passes.
    @Test func aFadeBesideAScreenFailsM2() throws {
        let both = try dust()
        #expect(both.count == 1 && both[0].detail.contains("land") && both[0].detail.contains("DAY 20 s"), "\(both)")
        #expect(try dust(false) == [])
    }

    /// A sprites item that fades toward the text's edge is the engine's fade, as the rain's is, not a theme's alpha:
    /// M2 judges the theme as it is drawn without a text edge, where nothing fades, so the item's own inks are opaque.
    @Test func aFadingItemPassesTheOpaqueCheck() throws {
        let file = try variant { doc in
            var sprites = doc["sprites"] as! [String: Any]
            sprites["bar"] = [
                "palette": "land", "width": 200, "height": 20, "fps": 1, "boil": false,
                "frames": [[["kind": "box", "ink": 2, "x": 0, "y": 0, "w": 200, "h": 20]]],
            ]
            doc["sprites"] = sprites
            var layers = doc["layers"] as! [[String: Any]]
            let i = layers.firstIndex { $0["name"] as? String == "sea" }!
            // At 960 wide the bar spans x 640...840, across the ramp a text edge at 720 would give it.
            layers[i]["items"] = [[
                "id": "bar", "sprite": "bar", "anchor": ["x": 320, "y": 100, "fromRight": true],
                "fade": ["solid": 110, "gone": 0.1],
            ]]
            doc["layers"] = layers
        }
        let doc = try Shot.doc(file)
        let findings = try Shot.withRenderer { try MotionChecks.frames(file: file, doc: doc, renderer: $0) }
        #expect(!findings.contains { $0.rule == "M2" }, "\(findings)")
    }

    /// M2 also looks with a question waiting, so a plate shown only while the lantern is lit is judged. The screens-off
    /// run walks to that frame as the real one does, its lantern lit too: were it not, the dust would have nothing
    /// under it there, its neighbours would count as empty, and the fade would pass.
    @Test func m2SeesWhatIsLit() throws {
        let lit = try dust(when: ["lit"])
        #expect(lit.count == 1 && lit[0].detail.contains("with a question waiting"), "\(lit)")
        #expect(try dust(false, when: ["lit"]) == [])
    }

    /// A screens-off render of another size is a fail of its own, never a weaker rule.
    @Test func m2RefusesAMismatchedSolid() {
        let image = RGBAImage(width: 40, height: 40, pixels: [UInt8](repeating: 0, count: 40 * 40 * 4))
        let solid = RGBAImage(width: 20, height: 20, pixels: [UInt8](repeating: 0, count: 20 * 20 * 4))
        let finding = MotionChecks.m2(layer: "land", image: image, solid: solid, pixelArt: false)
        #expect(finding?.severity == .fail && finding?.detail.contains("20 × 20, not 40 × 40") == true, "\(String(describing: finding))")
    }

    /// A ground place on the events layer behind the clouds does nothing, and the check says so in a note.
    @Test func groundBehindIsNoted() throws {
        var doc = try Shot.doc(tiny.file)
        doc.layers.insert(
            LayerDoc(name: "behind", kind: .eventsBehind, cadence: 1, params: .events(EventsParams(ground: "rocks"))), at: 1)
        doc.layers.insert(
            LayerDoc(name: "front", kind: .eventsFront, cadence: 1, params: .events(EventsParams(ground: "rocks"))), at: 2)
        let notes = Check.groundBehind(doc: doc)
        #expect(notes.count == 1 && notes[0].severity == .info && notes[0].detail.contains("behind"), "\(notes)")
    }

    @Test func alphaFadeFailsM2() throws {
        // A plates layer with a 10 × 10 block faded by alpha.
        var faded = RGBAImage(width: 40, height: 40, pixels: [UInt8](repeating: 0, count: 40 * 40 * 4))
        for y in 10..<20 {
            for x in 10..<20 { faded.pixels.replaceSubrange((y * 40 + x) * 4..<(y * 40 + x) * 4 + 4, with: [64, 64, 64, 128]) }
        }
        let finding = try #require(MotionChecks.m2(layer: "land", image: faded, pixelArt: false))
        #expect(finding.rule == "M2" && finding.severity == .fail && finding.detail.contains("land"))
        // Lagoon's Task 7: it said how many pixels fade, not where. The block's inside, its edge's ring left out.
        #expect(finding.detail.contains("64 pixels") && finding.detail.contains("in x 11 y 11, 8 × 8"), "\(finding.detail)")
        // An unscreened shape faded inside: its screens-off render is the same faded block, so it still fails.
        #expect(MotionChecks.m2(layer: "land", image: faded, solid: faded, pixelArt: false)?.rule == "M2")

        // The man, opaque but for one pixel.
        var man = RGBAImage(width: 40, height: 40, pixels: [UInt8](repeating: 0, count: 40 * 40 * 4))
        for y in 10..<30 {
            for x in 10..<30 { man.pixels.replaceSubrange((y * 40 + x) * 4..<(y * 40 + x) * 4 + 4, with: [90, 60, 40, 255]) }
        }
        #expect(MotionChecks.m2(layer: "man", image: man, pixelArt: true) == nil)
        // The klump's glow beside him, its alpha, is meant to be seen through.
        #expect(MotionChecks.klumpGlow == [0x4C])
        man.pixels.replaceSubrange((5 * 40 + 5) * 4..<(5 * 40 + 5) * 4 + 4, with: [38, 67, 36, 0x4C])
        #expect(MotionChecks.m2(layer: "man", image: man, pixelArt: true) == nil)
        man.pixels.replaceSubrange((15 * 40 + 15) * 4..<(15 * 40 + 15) * 4 + 4, with: [70, 47, 31, 200])
        #expect(MotionChecks.m2(layer: "man", image: man, pixelArt: true)?.rule == "M2")
        #expect(MotionChecks.m2(layer: "man", image: man, pixelArt: true)?.detail.contains("in x 15 y 15, 1 × 1") == true)

        // Tiny's own layers, its screened plate and its flipbook among them, in frames across a second.
        let doc = try Shot.doc(tiny.file)
        try Shot.withRenderer { renderer in
            let run = try ShotRun(file: tiny.file, options: ShotOptions(), renderer: renderer)
            for t in [20.0, 20.25, 20.5] {
                for (i, layer) in doc.layers.enumerated() where !layer.kind.isEngine {
                    let image = run.render(at: t, still: false, layers: [i])
                    #expect(
                        MotionChecks.m2(layer: layer.name, image: image, pixelArt: layer.kind == .man) == nil,
                        "\(layer.name) at \(t)")
                }
            }
        }
    }

    /// A white plate over the whole window, with the rim off: tiny's rim of 0.9 would carry the text even over white,
    /// as R1 counts it.
    @Test func brightPlateWarns() throws {
        let findings = try Check.run(scene: try variant { doc in
            doc["rim"] = [["elevation": 0, "alpha": 0]]
            var palettes = doc["palettes"] as! [String: Any]
            palettes["white"] = ["stops": [["elevation": 0, "colors": ["#ffffff"]]]]
            doc["palettes"] = palettes
            var plates = doc["plates"] as! [String: Any]
            plates["wall"] = [
                "palette": "white", "width": 960, "height": 600,
                "shapes": [["kind": "box", "ink": 1, "x": 0, "y": 0, "w": 960, "h": 600]],
            ]
            doc["plates"] = plates
            // Its top left at the window's: 360 rows above the horizon of a 600-row window at horizon 0.4.
            Self.insertLayers(&doc, after: "sky", [
                ["name": "wall", "kind": "plates", "cadence": 0, "items": [
                    ["id": "wall", "plate": "wall", "anchor": ["x": 0, "y": 360]],
                ]],
            ])
        })
        #expect(Self.rules(findings, .fail).contains("R1"), "\(findings)")
        #expect(findings.contains { $0.rule == "R1" && $0.detail.contains("2026-06-21T13:00") })
        #expect(findings.contains { $0.rule == "R2" && $0.severity == .warn && $0.detail.contains("wall") })
    }

    /// The aurora mixes under the sky's bodies, which mix over it themselves; above them it would be applied twice.
    @Test func auroraAboveTheStarsWarns() throws {
        func ordered(_ kinds: [String]) throws -> [Finding] {
            try Check.run(scene: try variant { doc in
                Self.insertLayers(&doc, after: "sky", kinds.map { ["name": $0, "kind": $0, "cadence": 24] })
            })
        }
        let above = try ordered(["stars", "aurora"])
        #expect(Self.rules(above, .warn) == ["order"], "\(above)")
        #expect(above.contains { $0.rule == "order" && $0.detail.contains("stars") })
        #expect(!Self.rules(try ordered(["aurora", "stars"]), .warn).contains("order"))
    }

    /// contrast.py's worst() on this image, for #f4f1ea, by spike/readability/contrast.py run once (Python 3.14):
    /// 1.2084553038367118 without the rim, 2.6235811547417804 with a rim of 0.35; #999999 with it, 1.0738262360516786.
    @Test func contrastMatchesThePython() {
        let width = 37, height = 23
        var pixels: [UInt8] = []
        for y in 0..<height {
            for x in 0..<width {
                pixels += [UInt8((x * 37 + y * 11) % 256), UInt8((x * 5 + y * 53) % 256), UInt8((x * x + 3 * y) % 256), 255]
            }
        }
        let image = RGBAImage(width: width, height: height, pixels: pixels)
        let foreground = (244.0, 241.0, 234.0), grey = (153.0, 153.0, 153.0)
        #expect(abs(Contrast.fifthPercentile(text: foreground, over: image, rimAlpha: 0) - 1.2084553038367118) < 0.01)
        #expect(abs(Contrast.fifthPercentile(text: foreground, over: image, rimAlpha: 0.35) - 2.6235811547417804) < 0.01)
        #expect(abs(Contrast.fifthPercentile(text: grey, over: image, rimAlpha: 0.35) - 1.0738262360516786) < 0.01)
    }

    /// A moment that promises two things touch fails the check when the theme parts them, with the check's own run
    /// drawing what it needs to see it.
    @Test func aBrokenContactFailsTheCheck() throws {
        let fixture = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/contact")
        func theme(lift: Int) throws -> URL {
            let folder = try themed(#"{"moments": [{"name": "touch", "at": "2026-10-26T13:00", "expect": [{"by": 1, "holds": ["meets:mug:table"]}]}]}"#)
            for name in ["manifest.json", "theme.js"] {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
                try FileManager.default.copyItem(at: fixture.appendingPathComponent(name), to: folder.appendingPathComponent(name))
            }
            let source = folder.appendingPathComponent("theme.js")
            let text = try String(contentsOf: source, encoding: .utf8)
            try text.replacingOccurrences(of: #"cozy.value("mug.lift", 0)"#, with: #"cozy.value("mug.lift", \#(lift))"#)
                .write(to: source, atomically: true, encoding: .utf8)
            return folder
        }
        #expect(!Self.rules(try Check.run(scene: try theme(lift: 0)), .fail).contains("moments"))
        let fails = try Check.run(scene: try theme(lift: 6)).filter { $0.rule == "moments" && $0.severity == .fail }
        #expect(fails.count == 1 && fails[0].detail.hasPrefix("touch: "))
    }

    @Test func aMomentThatDoesNotHoldFailsTheCheck() throws {
        let holds = try themed(#"{"moments": [{"name": "asks", "at": "2026-10-26T22:00", "steps": [{"at": 1, "do": "signal asking"}], "expect": [{"by": 20, "holds": ["lit"]}]}]}"#)
        #expect(!Self.rules(try Check.run(scene: holds), .fail).contains("moments"))
        #expect(try Check.run(scene: holds).contains { $0.rule == "moments" && $0.severity == .info && $0.detail == "1 moments, 1 expectations hold" })

        let broken = try themed(#"{"moments": [{"name": "asks", "at": "2026-10-26T22:00", "expect": [{"by": 5, "holds": ["lit"]}]}]}"#)
        let fails = try Check.run(scene: broken).filter { $0.rule == "moments" && $0.severity == .fail }
        #expect(fails.count == 1 && fails[0].detail.hasPrefix("asks: "))

        let unknown = try themed(#"{"moments": [{"name": "a", "at": "2026-10-26T22:00", "steps": [{"when": ["at:nowhere"], "do": "signal done"}]}]}"#)
        #expect(Self.rules(try Check.run(scene: unknown), .fail).contains("moments"))

        let taken = try themed(#"{"moments": [{"name": "01-day-20", "at": "2026-10-26T13:00"}]}"#)       // the sheet's first
        #expect(Self.rules(try Check.run(scene: taken), .fail).contains("moments"))
    }

    @Test func aThemeWithoutMomentsHasNoSuchFinding() throws {
        #expect(!(try Check.run(scene: tiny.folder)).contains { $0.rule == "moments" })
        #expect(!(try Check.run(scene: tiny.file)).contains { $0.rule == "moments" })
    }

    /// A theme with a moment that holds and one that falls.
    static func holdsAndFalls() throws -> URL {
        try themed(#"{"moments": [{"name": "holds", "at": "2026-10-26T22:00", "steps": [{"at": 1, "do": "signal asking"}], "expect": [{"by": 20, "holds": ["lit"]}]}, {"name": "falls", "at": "2026-10-26T22:00", "expect": [{"by": 5, "holds": ["lit"]}]}]}"#)
    }

    /// A check of named moments runs those alone, and says that the other rules and moments were passed over.
    @Test func checkOfNamedMomentsRunsOnlyThem() throws {
        let folder = try Self.holdsAndFalls()
        #expect(Check.fails(try Check.run(scene: folder)))
        let findings = try Check.run(scene: folder, only: ["holds"])
        #expect(!Check.fails(findings) && findings.allSatisfy { $0.rule == "moments" }, "\(findings)")
        #expect(findings.contains {
            $0.severity == .info && $0.detail.contains("other rules") && $0.detail.contains("passed over")
                && $0.detail.contains("1 other moment")
        })
        #expect(Check.fails(try Check.run(scene: folder, only: ["falls"])))
    }

    @Test func aNameThatIsNoMomentIsRefused() throws {
        let folder = try Self.holdsAndFalls()
        do {
            _ = try Check.run(scene: folder, only: ["holds", "nope"])
            Issue.record("a check of a moment the theme does not have ran")
        } catch {
            #expect("\(error)".contains("nope"), "\(error)")
        }
    }

    // MARK: L1, the alarm is the strongest light

    /// Tiny with a lights layer of `spots`, each at a place of its own made at (200 + 20 i, 50).
    static func lit(_ doc: inout SceneDoc, _ spots: [(color: String, strength: Double)], asking: String? = nil) {
        var lights: [LightSpot] = []
        for (i, spot) in spots.enumerated() {
            doc.places["lamp\(i)"] = Anchor(x: 200 + 20 * i, y: 50)
            lights.append(LightSpot(at: "lamp\(i)", color: spot.color, radius: 20, strength: spot.strength))
        }
        if let asking, let beam = doc.layers.firstIndex(where: { $0.kind == .beam }),
            case .beam(var params)? = doc.layers[beam].params
        {
            params.asking = asking
            doc.layers[beam].params = .beam(params)
        }
        doc.layers.append(
            LayerDoc(name: "lights", kind: .lights, cadence: 2, params: .lights(LightsParams(lights: lights, fade: 4))))
    }

    static func l1(_ findings: [Finding]) -> [Finding] { findings.filter { $0.rule == "L1" } }

    @Test func aLightUnderSixTenthsOfTheAlarmPasses() throws {
        var doc = try Shot.doc(tiny.file)
        Self.lit(&doc, [("#6bf2d1", 0.36), ("#ff9938", 0.34)])
        #expect(LightChecks.l1(doc: doc) == [])
    }

    @Test func aLightOverSixTenthsOfTheAlarmFails() throws {
        var doc = try Shot.doc(tiny.file)
        Self.lit(&doc, [("#6bf2d1", 0.60)])
        let found = LightChecks.l1(doc: doc)
        #expect(found == [Finding(
            rule: "L1", severity: .fail,
            detail: "layer lights: the light at lamp0 peaks at 0.50, over 0.32, 0.6 of the alarm's asking light: "
                + "the alarm is the strongest light in a scene")])
        #expect(Check.order.firstIndex(of: "L1") == Check.order.firstIndex(of: "A3")! + 1)
    }

    @Test func theAlarmsOwnAskingColourSetsTheCap() throws {
        var doc = try Shot.doc(tiny.file)
        Self.lit(&doc, [("#6bf2d1", 0.60)], asking: "#ffffff")
        #expect(LightChecks.l1(doc: doc) == [])
        // A grey asking light of luma 0.50 caps at 0.30: the same light is now over it.
        var grey = try Shot.doc(tiny.file)
        Self.lit(&grey, [("#6bf2d1", 0.60)], asking: "#808080")
        let found = LightChecks.l1(doc: grey)
        #expect(found.count == 1 && found[0].detail.contains("peaks at 0.50, over 0.30, 0.6 of"), "\(found)")
    }

    /// L1 measures against the alarm's own beam, not another beam layer after it.
    @Test func l1TakesTheAlarmsOwnBeam() throws {
        var doc = try Shot.doc(tiny.file)
        Self.lit(&doc, [("#6bf2d1", 0.60)], asking: "#ffffff")
        let beam = try #require(doc.layers.first { $0.name == doc.alarm.beamLayer && $0.kind == .beam })
        guard case .beam(var other)? = beam.params else { Issue.record("no beam params"); return }
        other.asking = "#808080"
        doc.layers.append(LayerDoc(name: "otherBeam", kind: .beam, cadence: beam.cadence, params: .beam(other)))
        #expect(LightChecks.l1(doc: doc) == [])
    }

    /// The alarm's own lights stand outside L1: a light on a thing in the alarm's light shines in the alarm's colour,
    /// whatever its strength, while a light at a place as strong still fails.
    @Test func l1LeavesTheAlarmsOwnLightsOut() throws {
        var doc = try Shot.doc(tiny.file)
        Self.lit(&doc, [("#6bf2d1", 0.60)])
        let lantern = LayerItem(
            id: "lantern", sprite: "lantern", at: "lamp0", hidden: true,
            alarmLight: AlarmPalettes(done: "lanternDone", urgent: "lanternUrgent"))
        doc.layers.insert(LayerDoc(name: "lanterns", kind: .sprites, cadence: 1, items: [lantern]), at: 0)
        let last = doc.layers.count - 1
        guard case .lights(var params)? = doc.layers[last].params else { Issue.record("no lights"); return }
        // Given a white colour, as the reader would not take it, so only the rule itself keeps it out.
        params.lights.append(LightSpot(color: "#ffffff", radius: 20, strength: 0.6, on: "lantern"))
        doc.layers[last].params = .lights(params)
        let found = LightChecks.l1(doc: doc)
        #expect(found.count == 1 && found.first?.detail.contains("the light at lamp0") == true, "\(found)")
    }

    @Test func aDocWithoutABeamHasNoL1() throws {
        var doc = try Shot.doc(tiny.file)
        doc.layers.removeAll { $0.kind == .beam }
        Self.lit(&doc, [("#ffffff", 0.60)])
        #expect(LightChecks.l1(doc: doc) == [])
    }

    @Test func checkRunsL1() throws {
        var doc = try Shot.doc(tiny.file)
        Self.lit(&doc, [("#6bf2d1", 0.60)])
        let file = tiny.folder.appendingPathComponent("l1-\(UUID().uuidString).scene.json")
        try JSONEncoder().encode(doc).write(to: file)
        let findings = try Check.run(scene: file)
        #expect(Self.rules(findings, .fail).contains("L1"), "\(findings)")
    }

    /// R1 sees the window as it is shown, lights in it: sixteen strong pale lights lower the text's contrast.
    @Test func r1CountsALightUnderTheText() throws {
        let options = try ShotOptions.parse(["--at", "2026-12-21T22:00"])
        func fifth(_ change: ((inout SceneDoc) -> Void)?) throws -> Double {
            try Shot.withRenderer { renderer in
                let run = try ShotRun(file: tiny.file, options: options, renderer: renderer, change: change)
                return Contrast.fifthPercentile(
                    text: Contrast.foreground, over: run.render(at: options.seconds, still: false), rimAlpha: 0)
            }
        }
        let bare = try fifth(nil)
        let lit = try fifth { doc in
            Self.lit(&doc, Array(repeating: ("#ffffff", 0.6), count: 16))
            for i in 0..<16 { doc.places["lamp\(i)"] = Anchor(x: 60 + 50 * (i % 8), y: 40 + 60 * (i / 8)) }
            for i in doc.layers.indices where doc.layers[i].kind == .lights {
                if case .lights(var p)? = doc.layers[i].params {
                    for j in p.lights.indices { p.lights[j].radius = 64 }
                    doc.layers[i].params = .lights(p)
                }
            }
        }
        #expect(lit < bare, "\(lit) against \(bare)")
    }

    /// The friction that happened: `check` of a scene file taken out of the repository's history was done in a copy
    /// of the theme, since its bake and its moments lay in a folder it must not write in. A scene file alone in a
    /// folder nobody can write in is judged, whole or by a moment of a moments file elsewhere, and its folder is
    /// afterwards what it was.
    @Test func checkOfASceneFileLeavesItsFolderAsItWas() throws {
        let manager = FileManager.default
        let contact = try Baked.fixture("contact")
        let root = manager.temporaryDirectory.appendingPathComponent("check-ro-\(UUID().uuidString)")
        let folder = root.appendingPathComponent("loose")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? manager.removeItem(at: root)
        }
        let file = folder.appendingPathComponent(contact.file.lastPathComponent)
        try manager.copyItem(at: contact.file, to: file)
        let moments = root.appendingPathComponent("elsewhere.json")
        try Data(#"{"moments": [{"name": "noon", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 2}}]}"#.utf8)
            .write(to: moments)
        try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        let listing = try manager.contentsOfDirectory(atPath: folder.path).sorted()
        let bytes = try Data(contentsOf: file)

        let whole = try Check.run(scene: file)
        #expect(whole.contains { $0.rule == "budget" }, "\(whole)")
        let one = try Check.run(scene: file, only: ["noon"], moments: moments)
        #expect(one.contains { $0.rule == "moments" && $0.detail.contains("1 moments") }, "\(one)")
        #expect(!Check.fails(one), "\(one)")

        #expect(try manager.contentsOfDirectory(atPath: folder.path).sorted() == listing)
        #expect(try Data(contentsOf: file) == bytes)
        // Without a moments file the moments are the folder's, and a folder with none says so.
        #expect(throws: StudioError.self) { try Check.run(scene: file, only: ["noon"]) }
    }
}
