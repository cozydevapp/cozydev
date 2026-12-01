import Testing
import Foundation
@testable import CozyCore
@testable import SceneEngine

/// Lighthouse as the app loads it, and a scene file that does not load.
@Suite struct LighthouseLoadsTests {
    /// The repository's root, from this file's place in it.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let lighthouse = root.appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")

    @Test func bundledLighthouseReads() throws {
        let scene = try DocScene.load(Self.lighthouse, world: { WorldInputs() })
        #expect(scene.doc.name == "lighthouse")
        #expect(scene.layers.count == scene.doc.layers.count)
        #expect(scene.doc.layers.contains { $0.kind == .man })
        // As the app finds it: `themes/lighthouse.scene.json` under the bundle's resources, with no COZYDEV_THEME.
        let resources = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let themes = resources.appendingPathComponent("themes")
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: resources) }
        try FileManager.default.copyItem(at: Self.lighthouse, to: themes.appendingPathComponent("lighthouse.scene.json"))
        var lines: [String] = []
        let found = SceneFile.load(environment: [:], resources: resources, world: { WorldInputs() }) { lines.append($0) }
        #expect(found?.doc.name == "lighthouse")
        #expect(lines.isEmpty)
    }

    @Test func lighthouseNamesTheMansLayer() throws {
        let scene = try DocScene.load(Self.lighthouse, world: { WorldInputs() })
        let man = scene.doc.layers.indices.filter { scene.doc.layers[$0].kind == .man }
        #expect(!man.isEmpty)
        #expect(scene.layers.indices.filter { scene.layers[$0].isMan } == man)
        #expect(!InkContent().layers.contains { $0.isMan })
    }

    /// The layers whose pixels can change with the man, which the alarm looks at with each of his frames: the
    /// lantern's beam and the props (the door he opens, the board under him, what scripts show), never the sky,
    /// the clouds or the sea, nor the man's own layer.
    @Test func lighthouseNamesTheLayersThatFollowTheMan() throws {
        let scene = try DocScene.load(Self.lighthouse, world: { WorldInputs() })
        let following = Set(scene.layers.filter(\.followsMan).map(\.name))
        #expect(following.isSuperset(of: ["beam", "props"]), "\(following)")
        #expect(following.isDisjoint(with: ["sky", "sun", "moon", "stars", "aurora", "clouds", "sea", "weather", "man"]),
                "\(following)")
        #expect(!InkContent().layers.contains { $0.followsMan })
        // The sea's glow on the lens reads the lantern: looked at when the lantern changes, never a follower.
        let readers = Set(scene.layers.filter(\.readsLantern).map(\.name))
        #expect(readers == ["sea"], "\(readers)")
        #expect(!InkContent().layers.contains { $0.readsLantern })
    }

    /// Lighthouse raises no flag on the national day and no maypole at Midsummer: its front events
    /// layer leaves both out.
    @Test func lighthouseRaisesNoFlagAndNoMaypole() throws {
        let scene = try DocScene.load(Self.lighthouse, world: { WorldInputs() })
        let front = scene.doc.layers.filter { $0.kind == .eventsFront }
        try #require(front.count == 1)
        guard case .events(let params)? = front[0].params else {
            Issue.record("lighthouse's front events layer has no events params")
            return
        }
        #expect(Set(params.without ?? []) == ["flag", "maypole"])
    }

    @Test func brokenThemeGivesInk() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("broken-\(UUID().uuidString).scene.json")
        try Data(#"{"format": 1, "name": "broken", "layers": [{"kind": "nonsense"}]}"#.utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        var lines: [String] = []
        let scene = SceneFile.load(
            environment: ["COZYDEV_THEME": file.path], resources: nil, world: { WorldInputs() }
        ) { lines.append($0) }
        #expect(scene == nil)
        try #require(lines.count == 1)
        #expect(lines[0].contains(file.path))
        #expect(!lines[0].contains("\n"))

        // A path to nothing says so in the same way.
        lines = []
        let missing = file.deletingLastPathComponent().appendingPathComponent("missing-\(UUID().uuidString).json")
        #expect(SceneFile.load(environment: ["COZYDEV_THEME": missing.path], resources: nil, world: { WorldInputs() }) {
            lines.append($0)
        } == nil)
        #expect(lines.count == 1 && lines[0].contains(missing.path))
    }

    /// COZYDEV_SCENE_LOAD's layer goes on top of Lighthouse's, drawn every tick, and every other layer is Lighthouse's.
    @Test func loadLayerGoesOnTop() throws {
        let scene = try DocScene.load(Self.lighthouse, world: { WorldInputs() })
        let loaded = LoadedScene(scene, iterations: 100)
        #expect(loaded.layers.count == scene.layers.count + 1)
        #expect(loaded.layers.dropLast().map(\.name) == scene.layers.map(\.name))
        #expect(loaded.layers.last?.name == "load")
        #expect(loaded.layers.last?.cadence == .everyTicks(1))
        // One moment for both: in the twilight the rim moves from one call's Date() to the next.
        let now = Date()
        #expect(loaded.textRim(at: now) == scene.textRim(at: now))
    }

    /// With no COZYDEV_THEME and no resources folder there is nothing to load: nil and one line saying so.
    @Test func noResourcesFolderGivesInk() {
        var lines: [String] = []
        let scene = SceneFile.load(environment: [:], resources: nil, world: { WorldInputs() }) { lines.append($0) }
        #expect(scene == nil)
        #expect(lines == ["cozydev: no scene, the windows show plain ink: no theme to load (no resources folder)"])
    }

    /// The pinned date (COZYDEV_SCENE_DATE, or COZYDEV_SCENE_HOUR's moment today, as the app's Debug gives it)
    /// reaches the scene SceneFile loads: its rim follows the pinned moment, not the date it is asked at.
    @Test func pinnedDateReachesTheDoc() throws {
        let resources = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let themes = resources.appendingPathComponent("themes")
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: resources) }
        try FileManager.default.copyItem(at: Self.lighthouse, to: themes.appendingPathComponent("lighthouse.scene.json"))
        // Stockholm, midsummer at 13:00 (the sun about 54° up) and midwinter at 01:00 (far below the horizon).
        let noon = try #require(ISO8601DateFormatter().date(from: "2026-06-21T13:00:00+02:00"))
        let night = try #require(ISO8601DateFormatter().date(from: "2026-12-21T01:00:00+01:00"))
        func rim(pinned: Date?, askedAt: Date) throws -> Double {
            let scene = try #require(SceneFile.load(
                environment: [:], resources: resources, world: { WorldInputs() },
                pinnedDate: pinned.map { date in { date } }, log: { _ in }))
            return scene.textRim(at: askedAt)
        }
        #expect(try rim(pinned: noon, askedAt: night) == 0.9)
        #expect(try rim(pinned: night, askedAt: noon) == 0)
        #expect(try rim(pinned: nil, askedAt: night) == 0)
    }

    /// Lighthouse's weather layer names eight lines its rain lands hard on, its roof, its deck, four chords of its rocks, and
    /// the islet's top and the balcony's floor, so none of the format's eight is left. In the default window each lies inside
    /// it and right of column 720, the text's edge its rain's reference frames are shot with.
    @Test func lighthouseNamesWhereItsRainLands() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let weather = try #require(doc.layers.first { $0.kind == .weather })
        guard case .weather(let params) = weather.params else {
            Issue.record("the weather layer has no weather params")
            return
        }
        let lands = params.lands ?? []
        #expect(lands.count == SceneDocReader.Caps.rainLands, "\(lands.count) lands")
        let horizonRow = 600 - Int((600 * doc.horizon).rounded())
        for (k, land) in lands.enumerated() {
            for (end, anchor) in [("from", land.from), ("to", land.to)] {
                let spot = DocScene.spot(anchor, width: 960, horizonRow: horizonRow)
                #expect(spot.x > 720 && spot.x < 960, "land \(k) \(end) at column \(spot.x)")
                #expect(spot.y >= 0 && spot.y < 600, "land \(k) \(end) at row \(spot.y)")
            }
        }
    }

    /// The shortest way between two places by edges, each place after the first with the edge that reached it; nil
    /// when there is none.
    static func way(_ doc: SceneDoc, from start: String, to end: String) -> [(place: String, edge: PathEdge)]? {
        var from: [String: PathEdge] = [:]
        var reached: Set<String> = [start], queue = [start]
        while !queue.isEmpty {
            let here = queue.removeFirst()
            for edge in doc.paths where edge.from == here || edge.to == here {
                let there = edge.from == here ? edge.to : edge.from
                if reached.insert(there).inserted {
                    from[there] = edge
                    queue.append(there)
                }
            }
        }
        var way: [(place: String, edge: PathEdge)] = []
        var at = end
        while let edge = from[at] {
            way.insert((at, edge), at: 0)
            at = edge.from == at ? edge.to : edge.from
        }
        return at == start && !way.isEmpty ? way : nil
    }

    static func graph(_ doc: SceneDoc) -> PlaceGraph {
        PlaceGraph(
            doc: doc, width: 960, height: 600,
            horizonRow: 600 - Int((600 * doc.horizon).rounded()))
    }

    /// Lighthouse fills all of the format's 96 places, with no layer, flipbook or drawing added for the balcony; the
    /// gallery's hatch adds one flipbook of five drawings. The seat on the deck's edge went with his binoculars, and
    /// with it the UFO beam's head drawn for it (one sprite, one drawing); the place it left is the balcony railing's
    /// middle spot's.
    @Test func lighthouseFillsItsPlaces() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        #expect(doc.places.count == 96)
        #expect(doc.places.count == SceneDocReader.Caps.places)
        #expect(doc.layers.count == 16)
        #expect(doc.sprites.count <= 64)
    }

    /// His tea is on the balcony at the tower's lower window: the tea place stands at least 40 rows over the horizon,
    /// the balcony's own place is where he steps out of the tower onto it, and from the alarm's place there is a way to
    /// the tea (and so back to the lantern when Claude asks), through the railing's middle spot. He leans at the
    /// railing at three spots, right at the table, then left where he came out, then in the middle.
    @Test func lighthouseHasItsBalcony() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        #expect(doc.spots?.tea == "tea")
        #expect(doc.spots?.teaFacingRight == true)
        #expect(doc.spots?.rail == [
            RailSpot(place: "tea", facingRight: true), RailSpot(place: "balcony", facingRight: false),
            RailSpot(place: "railMid", facingRight: false),
        ])
        let graph = Self.graph(doc)
        let horizonRow = 600 - Int((600 * doc.horizon).rounded())
        let tea = try #require(graph.point("tea"))
        #expect(horizonRow - tea.y >= 40, "the tea is \(horizonRow - tea.y) rows over the horizon")
        let balcony = try #require(graph.point("balcony")), middle = try #require(graph.point("railMid"))
        #expect(balcony.y == tea.y && middle.y == tea.y, "he steps out on the tea's row")
        #expect(balcony.x < middle.x && middle.x < tea.x)
        let way = try #require(Self.way(doc, from: doc.alarm.place, to: "tea"), "no way from the lantern to the tea")
        #expect(way.suffix(3).map(\.place) == ["balcony", "railMid", "tea"], "\(way.map(\.place))")
        #expect(way.suffix(3).map(\.edge.kind) == [.door, .walk, .walk])
        #expect(doc.plates["balcony"] != nil && doc.plates["balconyRail"] != nil)
        #expect(doc.plates["teaTable"] != nil && doc.plates["teaPot"] != nil)
    }

    /// Whatever rests on a railing lies over its top rail: at each of the balcony's rail spots, every column of his
    /// `cup` and `sip` frames, the mug and his elbow too, as he faces there, is over the railing's plate.
    @Test func hisMugIsOverTheRailingAtEverySpot() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let rail = try #require(doc.layers.flatMap(\.items).first { $0.id == "balconyRail" })
        let anchor = try #require(rail.anchor), plate = try #require(doc.plates["balconyRail"])
        #expect(anchor.fromRight)
        // Counted from the window's right edge to a column's left edge, as the anchors and places are.
        let railFrom = anchor.x, railTo = anchor.x - plate.width + 1
        for spot in try #require(doc.spots?.rail) {
            let place = try #require(doc.places[spot.place])
            #expect(place.fromRight)
            for pose in [ManPose.cup, .sip] {
                for (k, frame) in ManSprites.frames(pose).enumerated() {
                    var columns: [Int] = []
                    for x in 0..<frame.sprite.width {
                        let lit = (0..<frame.sprite.height).contains { frame.sprite.pixels[$0 * frame.sprite.width + x] != 0 }
                        if !lit { continue }
                        let box = frame.origin.x + x
                        columns.append(place.x - (spot.facingRight ? box : ManSprites.pointSize.width - 1 - box))
                    }
                    let outside = columns.filter { $0 > railFrom || $0 < railTo }
                    #expect(outside.isEmpty, "\(spot.place) \(pose) \(k): \(outside.count) columns past the railing")
                }
            }
        }
    }

    /// Every place he is seen at, tick by tick, as the walker takes him from one place to another, running or
    /// walking, with the seconds it took; nil if he does not get there within a minute.
    static func walk(_ doc: SceneDoc, from start: String, to end: String, run: Bool)
        -> (seen: [(x: Int, row: Int)], seconds: Double, doors: Set<String>)?
    {
        var walker = Walker(graph: Self.graph(doc), at: start)
        _ = walker.step(to: 0)
        guard walker.go(to: end, run: run) else { return nil }
        var seen: [(x: Int, row: Int)] = [], doors: Set<String> = []
        for tick in 1...(60 * Int(Walker.ticksPerSecond)) {
            let t = Double(tick) / Walker.ticksPerSecond
            let p = walker.step(to: t)
            if !p.hidden { seen.append((p.x, p.feetRow)) }
            if let door = p.door { doors.insert(door.place) }
            if walker.restingAt == end { return (seen, t, doors) }
        }
        return nil
    }

    /// From his tea to the lantern he takes the stairs inside from the balcony to the hatch, not down to the door and
    /// up again: he is never seen at the door, and the ground's door does not swing. From the door to the hatch he
    /// still takes the door's own way, never out on the balcony, at either pace.
    @Test func lighthouseGoesFromTheBalconyStraightUp() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let graph = Self.graph(doc)
        let door = try #require(graph.point("door")), balcony = try #require(graph.point("balcony"))
        let up = try #require(Self.walk(doc, from: "tea", to: doc.alarm.place, run: true))
        #expect(!up.seen.contains { $0.row == door.y }, "seen on the ground on his way up from the balcony")
        #expect(!up.doors.contains("door"), "the door below swings on his way up from the balcony")
        #expect(up.seconds < 9, "\(up.seconds) s from the tea to the lantern")
        for run in [true, false] {
            let climb = try #require(Self.walk(doc, from: "door", to: "hatch", run: run))
            #expect(!climb.seen.contains { $0.row == balcony.y }, "out on the balcony on the way up, run \(run)")
        }
    }

    /// He conjures the garden's waiting mushrooms on the islet's end, at the jetty's foot (the pick at the look; the place
    /// keeps the plank's name): from the alarm's place there is a way to it, whose last edge he walks down the jetty.
    @Test func lighthouseNamesWhereHeConjures() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        #expect(doc.spots?.conjure == "plankFoot")
        #expect(doc.places["plankFoot"] != nil)
        let way = try #require(Self.way(doc, from: doc.alarm.place, to: "plankFoot"), "no way from the lantern to it")
        #expect(way.suffix(2).map(\.place) == ["plankTop", "plankFoot"], "\(way.map(\.place))")
        #expect(way.last?.edge.kind == .walk)
    }

    /// The sparks of his conjuring were picked as pixels in a box 60 × 21, the garden Lighthouse had when its ground was 54
    /// long and fell 5 rows. The jetty took the islet's left end, so Lighthouse's garden is 40 long and falls 3 rows, its box
    /// 46 × 19 with the sparks' rows still over the mushrooms: `GardenSparks` draws the ring fitted to that box, its
    /// rows as picked and its columns drawn in, every spark inside it.
    @Test func lighthousesGardenHoldsTheSparksFittedToIt() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let scene = DocScene(doc: doc, world: { WorldInputs() })
        for (width, height) in [(960, 600), (1440, 900), (640, 400)] {
            let horizonRow = DocScene.horizonRow(height: height, horizon: doc.horizon)
            let line = try #require(scene.gardenLine(width: width, horizonRow: horizonRow))
            #expect(line.length == 40 && line.rise == -3)
            let box = try #require(DocScene.gardenBox(line))
            #expect(box.width == 46 && box.height == 19)
            #expect(box.width < GardenSparks.drawn.width && box.height < GardenSparks.drawn.height)
            #expect(box.x == line.x - 3)
        }
    }

    /// The jetty runs down the picture: the islet lies lower than the rock, so nearer, and the way between them is a
    /// walk into depth (`.claude/skills/cozydev-theme/perspective.md`). Its far end is on the rock's lower edge, below
    /// the line he walks along the rock, and from there he goes at least 8 rows down and at most a point sideways.
    @Test func theJettyRunsDownThePicture() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let graph = Self.graph(doc)
        let top = try #require(graph.point("plankTop")), foot = try #require(graph.point("plankFoot"))
        let griller = try #require(graph.point("griller"))
        #expect(foot.y - top.y >= 8, "the jetty goes \(foot.y - top.y) rows down")
        #expect(abs(foot.x - top.x) <= 1, "the jetty goes \(foot.x - top.x) points sideways")
        #expect(top.y > griller.y, "the jetty's far end is \(top.y - griller.y) rows under his walk line on the rock")
    }

    /// The garden is clear of the jetty: its left end is at least 10 points right of the middle of his feet as he
    /// stands at the jetty's foot, so no mushroom comes up on a board or before him; its ground is still a garden the
    /// format takes; and the way to it is still walked from his grill on.
    @Test func theGardenIsClearOfTheJetty() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let graph = Self.graph(doc)
        let horizonRow = 600 - Int((600 * doc.horizon).rounded())
        let foot = try #require(graph.point("plankFoot"))
        let left = DocScene.spot(try #require(doc.places["gardenLeft"]), width: 960, horizonRow: horizonRow)
        let right = DocScene.spot(try #require(doc.places["gardenRight"]), width: 960, horizonRow: horizonRow)
        let feet = Double(foot.x) + Double(ManSprites.pointSize.width) / 2
        // The deck with its key ends 8.5 points right of his feet's middle, and a mushroom reaches 3 left of the
        // garden's end.
        #expect(Double(left.x) - feet >= 12, "the garden begins \(Double(left.x) - feet) points right of his feet")
        #expect((1...Spots.gardenLength).contains(right.x - left.x), "\(right.x - left.x) long")
        #expect(abs(left.y - right.y) <= Spots.gardenRise, "\(left.y - right.y) rows")
        let way = try #require(Self.way(doc, from: "griller", to: "plankFoot"), "no way from his grill to the jetty's foot")
        #expect(way.map(\.place) == ["plankTop", "plankFoot"], "\(way.map(\.place))")
        #expect(way.allSatisfy { $0.edge.kind == .walk })
    }

    /// Lighthouse's islet without its tea: the jetty's two ends (the places keep the plank's names) and the garden's two,
    /// which `spots` names; no table and no bench; a way from his rod down to the jetty's foot that from the island's
    /// last place on is walked, never hidden and never a door.
    @Test func theIsletHasNoTable() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        for name in ["plankTop", "plankFoot", "gardenLeft", "gardenRight"] {
            #expect(doc.places[name] != nil, "\(name)")
        }
        #expect(doc.spots?.garden == ["gardenLeft", "gardenRight"] && doc.spots?.conjure == "plankFoot")
        #expect(doc.plates["isletTable"] == nil && doc.plates["isletBench"] == nil)
        #expect(doc.plates["isletRock"] != nil && doc.plates["isletPlank"] != nil)

        // The shortest way from his rod to the jetty's foot, by edges: it leaves the island at the grill's place, and
        // from there on every edge is a walk.
        let way = try #require(Self.way(doc, from: "fish", to: "plankFoot"), "no way from fish to plankFoot")
        let places = ["fish"] + way.map(\.place)
        let last = try #require(places.firstIndex(of: "griller"), "\(places)")
        #expect(Array(places[last...]) == ["griller", "plankTop", "plankFoot"], "\(places)")
        for step in way[last...] { #expect(step.edge.kind == .walk, "\(step.place) by \(step.edge.kind)") }

        // The garden's ends, left then right, 40 px apart, since its left end stands clear of the jetty; and the way
        // down to the jetty falls at most a pixel for every two across, so he walks down the rocks' foot and does not
        // drop down their face.
        let graph = Self.graph(doc)
        let left = try #require(doc.places["gardenLeft"]), right = try #require(doc.places["gardenRight"])
        #expect(left.fromRight && right.fromRight && left.x - right.x == 40, "\(left.x - right.x)")
        let top = try #require(graph.point("plankTop")), griller = try #require(graph.point("griller"))
        #expect(abs(top.y - griller.y) * 2 <= abs(top.x - griller.x), "the way down to the jetty is a walk, not a drop")
    }

    /// Lighthouse's man in a storm, as the app runs him: the world from Lighthouse's schedules at 22 m/s over Stockholm on
    /// 2026-10-26 from `start`, his director asked once a tick.
    struct Storm {
        let doc: SceneDoc
        let graph: PlaceGraph
        var director: Director
        var tracker = WorldTracker()
        let start: Date
        var t = 0.0
        var signals = SceneSignals()
        var out: DirectorOutput?
        /// In everyday motion, as the app runs him: he looks ahead before he sets off, and his eyes wander.
        var everyday = false
        let calendar: Calendar = {
            var c = Calendar(identifier: .gregorian)
            c.timeZone = TimeZone(identifier: "Europe/Stockholm")!
            return c
        }()

        let weather: Weather

        init(start: Date, weather: Weather = Weather(temperature: 8, code: 3, cloudCover: 90, wind: 22)) throws {
            self.weather = weather
            doc = try SceneDocReader.read(Data(contentsOf: LighthouseLoadsTests.lighthouse)).get()
            graph = PlaceGraph(
                doc: doc, width: 960, height: 600,
                horizonRow: 600 - Int((600 * doc.horizon).rounded()))
            director = Director(doc: doc, graph: graph)
            self.start = start
        }

        var world: WorldSnapshot {
            mutating get {
                let date = start.addingTimeInterval(t)
                let inputs = WorldInputs().overridden(
                    weather: weather, kp: nil, freshAt: date)
                return tracker.snapshot(inputs, at: date, calendar: calendar, themeSchedules: doc.schedules)
            }
        }

        /// On a tick at a time to `end`, each tick's output handed to `each`; the scene time each gust began, by its
        /// slot, noted as it is first seen.
        var gusts: [Int: Double] = [:]
        mutating func run(to end: Double, _ each: (Double, DirectorOutput) -> Void = { _, _ in }) {
            while t < end - 1e-9 {
                t += 1.0 / 24
                let w = world
                for e in w.events where e.kind.hasPrefix("gust-") && gusts[e.slot] == nil { gusts[e.slot] = t - e.age }
                let o = director.update(world: w, signals: signals, at: t, everyday: everyday)
                out = o
                each(t, o)
            }
        }

        /// Claude asks from now on: the alarm has him.
        mutating func ask() {
            signals.waiting = .asking
            signals.waitingSince = start.addingTimeInterval(t)
        }
    }

    /// 13:00 in Stockholm on 2026-10-26, where gust-20's slots of 15 s hold a gust from 1.1, 19.4, 35.1 and 45.4 s on,
    /// slots 0, 1, 2 and 0 mod 3: A, B, C and A again.
    static let stormStart = ISO8601DateFormatter().date(from: "2026-10-26T13:00:00+01:00")!

    /// His box's left edge is right of the railing's end when it is more than the railing's half (RAIL_HALF, 19 at
    /// s = 32) right of the tower's middle, where the lens is.
    static func outsideTheRailing(_ man: ManPlacement, _ graph: PlaceGraph) -> Bool {
        guard let middle = graph.point("lens")?.x else { return false }
        return man.x >= middle + 19
    }

    /// The gust is three scripts on the three bands' schedules, a ride each, 9.5 s in all whichever way; the place
    /// the old gust walked to is gone.
    @Test func lighthouseHasThreeGustsThatTakeTurns() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        #expect(doc.places["hang"] == nil)
        #expect(!doc.paths.contains { $0.from == "hang" || $0.to == "hang" })
        #expect(doc.scripts["gust"] == nil)
        for name in ["gustA", "gustB", "gustC"] {
            let script = try #require(doc.scripts[name], "\(name)")
            #expect(script.schedules == ["gust-9", "gust-14", "gust-20"], "\(name)")
            #expect(abs(script.steps.reduce(0) { $0 + $1.seconds } - 9.5) < 1e-9, "\(name)")
            #expect(script.steps.contains { $0.rides.contains(name) }, "\(name)")
            #expect(doc.tracks[name] != nil, "\(name)")
        }
        for kind in ["gust-9", "gust-14", "gust-20"] {
            #expect(doc.schedules.first { $0.kind == kind }?.seconds == 9.5, "\(kind)")
        }
    }

    /// In a gale the gusts come B, C, A by their slots: inside each one's hang he hangs from the post, both hands in A
    /// and C and one in B, his box outside the railing; C ends sitting on the deck; each ends with him braced at his
    /// watch, never walking off it; the klump stays hidden under his cap throughout.
    /// Both as shots and the motion fuzz run him and in everyday motion, as the app does: there he looks ahead
    /// before he sets off, and a gust that sets him down on his own watch must not look ahead in the ride's pose.
    @Test(arguments: [false, true]) func eachGustHangsHimOutsideTheRailing(everyday: Bool) throws {
        var storm = try Storm(start: Self.stormStart)
        storm.everyday = everyday
        var seen: [(Double, ManPlacement)] = []
        var klump: [(Double, KlumpPlacement)] = []
        storm.run(to: 56) { t, o in
            seen.append((t, o.man))
            klump.append((t, o.klump))
        }
        // B, C and A, the gusts that begin once he stands braced at his watch.
        let starts = storm.gusts.values.filter { $0 > 5 }.sorted()
        try #require(starts.count == 3, "\(storm.gusts)")
        func man(at time: Double) -> ManPlacement? { seen.last { $0.0 <= time + 1e-9 }?.1 }
        // The ride starts after the half second braced; tick 60 of it is inside every hang.
        let ride = 0.5, hang = 60.0 / 24
        for ((start, pose), ticks) in zip(zip(starts, [ManPose.flail, .blown, .blown]), [190.0, 183, 164]) {
            // The klump stays under his cap through the whole ride, its jumps included: the storm keeps it there.
            for (t, k) in klump where t >= start && t <= start + ride + ticks / 24 + 0.1 {
                #expect(k.hidden, "the klump shows at \(t): \(k)")
            }
            let m = try #require(man(at: start + ride + hang))
            #expect(m.pose == pose, "\(m.pose) at \(start)")
            #expect(Self.outsideTheRailing(m, storm.graph), "\(m.x) at \(start)")
            // From the tick after the ride's end to the gust's he is braced at his watch's own spot, never walked off
            // it and never shown in a pose of the ride.
            let watch = try #require(storm.graph.point("watch"))
            for (t, m) in seen where t > start + ride + (ticks + 0.5) / 24 && t < start + 9.5 {
                #expect(m.place == "watch" && m.pose == .brace, "\(m.place ?? "-") \(m.pose) at \(t)")
                #expect(m.x == watch.x && m.feetRow == watch.y, "\(m.x),\(m.feetRow) at \(t)")
            }
        }
        // C's tumble ends with him sitting on the deck, setting his cap right.
        let sits = try #require(man(at: starts[1] + ride + 175.0 / 24))
        #expect(sits.pose == .roll && sits.frame == 3, "\(sits.pose) \(sits.frame)")
    }

    /// The alarm cuts a gust short while he hangs outside the railing: he is set down where he was drawn, walks back
    /// onto the gallery and round to the lantern, a pixel a tick, and lights it there, never hanging at it; the
    /// gust's curl goes with the gust.
    @Test(arguments: [false, true]) func aGustCutByTheAlarmEndsAtTheLantern(everyday: Bool) throws {
        var storm = try Storm(start: Self.stormStart)
        storm.everyday = everyday
        storm.run(to: 19.434 + 0.5 + 60.0 / 24)
        let hanging = try #require(storm.out?.man)
        try #require(hanging.pose == .flail && Self.outsideTheRailing(hanging, storm.graph), "\(hanging.pose)")
        storm.ask()
        var prev = hanging
        var largest = 0
        storm.run(to: storm.t + 30) { t, o in
            let m = o.man
            if !m.hidden && !prev.hidden { largest = max(largest, max(abs(m.x - prev.x), abs(m.feetRow - prev.feetRow))) }
            prev = m
            #expect(!o.shown.contains("gustCurl"), "the curl at \(t)")
            if m.place == "lamp" { #expect(m.pose != .blown && m.pose != .flail, "\(m.pose) at the lantern at \(t)") }
        }
        #expect(largest <= 2, "a step of \(largest) px")
        let done = try #require(storm.out)
        #expect(done.routine == "alarm")
        #expect(done.man.place == "lamp" && done.man.pose == .lantern, "\(done.man.place ?? "-") \(done.man.pose)")
    }

    /// Lighthouse's fishing: three scripts that keys of his day and of the full moon's night start, none on a schedule; his
    /// day two passes of 90 s in turn, the full moon's night its own track; the lengths of the three in seconds stand
    /// whatever rate they are drawn at.
    @Test func lighthouseFishesWithThreeKeyedScripts() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        for (name, seconds) in [("cast", 1.75), ("bite", 2.875), ("reel", 1.25)] {
            let script = try #require(doc.scripts[name], "\(name)")
            #expect(script.schedules.isEmpty, "\(name)")
            #expect(abs(script.steps.reduce(0) { $0 + $1.seconds } - seconds) < 1e-9, "\(name)")
            #expect(script.steps.allSatisfy { $0.place == "fish" && $0.facingRight == false }, "\(name)")
            #expect(!script.steps.contains { $0.show.contains("rod") }, "\(name)")
            #expect(script.steps.first?.hide == ["rod"], "\(name)")
        }
        #expect(doc.tracks["day"]?.loop == 180)
        #expect(doc.tracks["moonFish"]?.loop == 120)
        #expect(doc.routine.first { $0.name == "moon" }?.track == "moonFish")
    }

    /// What holds his rod at a tick: the rod while he stands at it (unless a script hid it), the laid rod while he is
    /// away or looking ahead to leave, and what a script shows in his hands in its place.
    static func rods(_ o: DirectorOutput) -> [String] {
        let there = !o.man.hidden && o.man.place == "fish" && !o.leaving
        var held = ["castAgain", "biting", "reeling", "landing", "cast"].filter { o.shown.contains($0) }
            // The swing's ten flipbooks, one for each count, of which only the count's shows.
            + (o.shown.contains { $0.hasPrefix("swing") } ? ["swing"] : [])
        if there && !o.hiddenItems.contains("rod") { held.append("rod") }
        if !there { held.append("rodLaid") }
        return held
    }

    /// The scene time each of Lighthouse's fishing flipbooks is first shown after each time it was not.
    static func starts(_ seen: [(Double, DirectorOutput)], _ item: String) -> [Double] {
        var out: [Double] = []
        var was = false
        for (t, o) in seen {
            let now = o.shown.contains(item)
            if now && !was { out.append(t) }
            was = now
        }
        return out
    }

    static let calm = Weather(temperature: 8, code: 0, cloudCover: 10, wind: 2)

    /// A calm noon, as the app runs him: one rod at every tick; the bite at 17 s into the first pass and 28 s into the
    /// second, the reel at 38.5, the cast as he comes back at 86; stance A in the first pass and B in the second, held
    /// through the bite's and the reel's steps in `fish`.
    @Test func hisDayFishesTwoPassesInTurn() throws {
        var day = try Storm(start: Self.stormStart, weather: Self.calm)
        day.everyday = true
        var seen: [(Double, DirectorOutput)] = []
        day.run(to: 182) { t, o in seen.append((t, o)) }
        // Between a reel and the next cast the bob is never back in the water: the look before he sets off for the
        // door has the rod laid on the rocks. Only as he arrives back at his rod does it show for the tick or two
        // before the cast takes it up, since a key's script starts on the update after he is there (handoff).
        let arriving = [86.0, 176.0].map { ($0 - 3.0 / 24 - 1e-6)...($0 + 1.0 / 24 + 1e-6) }
        var reeled = false
        for (t, o) in seen {
            #expect(Self.rods(o).count == 1, "\(Self.rods(o)) at \(t)")
            #expect(o.routine == "day")
            if o.shown.contains("reeling") { reeled = true }
            if o.shown.contains("castAgain") { reeled = false }
            if reeled, !arriving.contains(where: { $0.contains(t) }) {
                #expect(!Self.rods(o).contains("rod"), "the bob back in the water at \(t)")
            }
        }
        func man(at time: Double) -> ManPlacement? { seen.last { $0.0 <= time + 1e-9 }?.1.man }
        let a = try #require(man(at: 10)), b = try #require(man(at: 100))
        #expect(a.pose == .fish && a.frame == 0, "\(a.pose) \(a.frame)")
        #expect(b.pose == .fish && b.frame == 1, "\(b.pose) \(b.frame)")
        let tick = 1.0 / 24 + 1e-6
        for (item, times) in [("biting", [17.0, 118]), ("reeling", [38.5, 128.5]), ("castAgain", [86.0, 176])] {
            let got = Self.starts(seen, item)
            #expect(got.count == times.count, "\(item) \(got)")
            for (g, want) in zip(got, times) { #expect(g >= want - 1e-6 && g <= want + tick, "\(item) at \(g)") }
        }
        // In the bite's and the reel's `fish` steps he keeps the pass's stance.
        for (t, o) in seen where o.man.pose == .fish && (o.shown.contains("biting") || o.shown.contains("reeling")) {
            // The reel's last tick may fall where the door's key has taken over (a stance B frame 0 for a tick).
            if o.shown.contains("reeling"), t > 129.7 && t < 129.8 { continue }
            #expect(o.man.frame == (t < 90 ? 0 : 1), "frame \(o.man.frame) at \(t)")
        }
    }

    /// A full moon's night: he fishes all night, casting about once a minute in turn in A and B. Each reel is
    /// followed at once by the next cast, the one at the loop's end included, so the bob is never back in the water
    /// between them; one rod at every tick.
    @Test func byAFullMoonHeCastsAboutOnceAMinute() throws {
        let start = try #require(ISO8601DateFormatter().date(from: "2026-10-25T21:00:00+01:00"))
        var night = try Storm(start: start, weather: Self.calm)
        night.everyday = true
        var seen: [(Double, DirectorOutput)] = []
        night.run(to: 245) { t, o in seen.append((t, o)) }
        var reeled = false
        for (t, o) in seen {
            #expect(o.routine == "moon", "\(o.routine ?? "-") at \(t)")
            #expect(Self.rods(o).count == 1, "\(Self.rods(o)) at \(t)")
            if o.shown.contains("reeling") { reeled = true }
            if o.shown.contains("castAgain") { reeled = false }
            if reeled { #expect(!Self.rods(o).contains("rod"), "the bob back in the water at \(t)") }
        }
        let casts = Self.starts(seen, "castAgain")
        #expect(casts.count == 5, "\(casts)")
        for (g, want) in zip(casts.dropFirst(), [60.0, 120, 180, 240]) {
            #expect(g >= want - 1e-6 && g <= want + 2.0 / 24 + 1e-6, "cast at \(g)")
        }
        let reels = Self.starts(seen, "reeling")
        for (g, want) in zip(reels, [58.75, 118.75, 178.75, 238.75]) {
            #expect(g >= want - 1e-6 && g <= want + 1.0 / 24 + 1e-6, "reel at \(g)")
        }
        // Stance B through the second minute, A through the third.
        func man(at time: Double) -> ManPlacement? { seen.last { $0.0 <= time + 1e-9 }?.1.man }
        #expect(man(at: 90)?.frame == 1)
        #expect(man(at: 150)?.frame == 0)
    }

    /// 23:00 in Stockholm on 2026-11-12, three days after the new moon: a dark night with no full moon, no aurora
    /// and no storm, so nothing but the stars has him.
    static let starsStart = ISO8601DateFormatter().date(from: "2026-11-12T23:00:00+01:00")!

    /// At night with nothing else on he stands at the lantern's railing, at `lamp`, facing left, and looks up at the
    /// stars in `gaze`: frame 0 with both hands on the rail, and from 28 s into the track's 40 s frame 1, pointing at
    /// one, for 1.6 s. The seat on the deck's edge and his binoculars are gone.
    @Test func lighthouseLooksAtTheStarsFromTheLanternsRail() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        #expect(doc.places["seat"] == nil)
        #expect(doc.plates["binoculars"] == nil)
        #expect(!doc.layers.flatMap(\.items).contains { $0.id == "binoculars" })
        #expect(doc.routine.first { $0.name == "stars" }?.track == "stars")
        let track = try #require(doc.tracks["stars"])
        #expect(track.loop == 40)
        #expect(track.keys.allSatisfy { $0.place == "lamp" && $0.walk && $0.pose == .gaze && $0.facingRight == false })

        var night = try Storm(start: Self.starsStart, weather: Self.calm)
        night.everyday = true
        var seen: [(Double, DirectorOutput)] = []
        night.run(to: 70) { t, o in seen.append((t, o)) }
        func man(at time: Double) -> ManPlacement? { seen.last { $0.0 <= time + 1e-9 }?.1.man }
        for (t, o) in seen where t >= 20 {
            #expect(o.routine == "stars", "\(o.routine ?? "-") at \(t)")
            #expect(o.man.place == "lamp" && o.man.pose == .gaze && !o.man.facingRight,
                    "\(o.man.place ?? "-") \(o.man.pose) at \(t)")
        }
        for (time, frame) in [(20.0, 0), (28.5, 1), (29.5, 1), (30, 0), (60, 0), (68.5, 1)] {
            #expect(man(at: time)?.frame == frame, "frame \(man(at: time)?.frame ?? -1) at \(time)")
        }
    }

    /// Asked at night while he looks at the stars, he lights the lantern where he stands: he is at the alarm's place
    /// already, so the lantern is lit at once and he neither walks nor moves a pixel.
    @Test func atNightTheLanternIsLitWhereHeStands() throws {
        var night = try Storm(start: Self.starsStart, weather: Self.calm)
        night.everyday = true
        night.run(to: 20)
        let gazing = try #require(night.out?.man)
        try #require(gazing.place == "lamp" && gazing.pose == .gaze, "\(gazing.place ?? "-") \(gazing.pose)")
        night.ask()
        var litAt: Double?
        let asked = night.t
        night.run(to: night.t + 3) { t, o in
            #expect(o.man.x == gazing.x && o.man.feetRow == gazing.feetRow && !o.man.hidden,
                    "he moved to \(o.man.x),\(o.man.feetRow) at \(t)")
            if litAt == nil, o.light != .off { litAt = t }
        }
        let lit = try #require(litAt, "the lantern was not lit")
        #expect(lit - asked <= 0.5, "lit \(lit - asked) s after the question")
        let done = try #require(night.out)
        #expect(done.routine == "alarm" && done.man.place == "lamp" && done.man.pose == .lantern,
                "\(done.routine ?? "-") \(done.man.place ?? "-") \(done.man.pose)")
    }

    /// A fish caught 0.2 s into a bite's first frame: the landing takes over at once, the bite's flipbook goes, and
    /// the bite does not come back after the catch.
    @Test func aCatchCutsInOnABite() throws {
        var day = try Storm(start: Self.stormStart, weather: Self.calm)
        day.everyday = true
        day.run(to: 17.2)
        try #require(day.out?.shown.contains("biting") == true)
        day.signals.contextTenths = 3
        day.signals.lastTenthAt = Self.stormStart.addingTimeInterval(day.t)
        var seen: [(Double, DirectorOutput)] = []
        day.run(to: 30) { t, o in seen.append((t, o)) }
        let first = try #require(seen.first?.1)
        #expect(first.shown.contains("landing") && !first.shown.contains("biting"), "\(first.shown)")
        for (t, o) in seen {
            #expect(!o.shown.contains("biting"), "the bite back at \(t)")
            #expect(o.man.pose != .bite, "bite at \(t)")
            #expect(Self.rods(o).count == 1, "\(Self.rods(o)) at \(t)")
        }
    }
}
