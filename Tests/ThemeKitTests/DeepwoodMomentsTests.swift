import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Deepwood's own moments: his round on the ground, his tea through the tree, the cot through the hatch, the shelter in
/// rain and storm, each run as the app would draw it.
@Suite struct DeepwoodMomentsTests {
    static let deepwood = repo.appendingPathComponent("Themes/deepwood")
    static let file = deepwood.appendingPathComponent("deepwood.scene.json")      // the committed bake, so nothing is written

    /// Every test reads the committed scene file, so the suite first holds it to be the bake of the sources as they
    /// are: a stale one fails each test with that one line.
    init() throws { _ = try shipped("deepwood") }

    @Test func deepwoodsMomentsHold() throws {
        let doc = try Shot.doc(Self.file)
        let moments = try Moments.load(theme: Self.deepwood)
        #expect(moments.map(\.name) == [
            "noon", "round", "tea-break", "tea-then-asking", "asking-on-the-way-up", "evening", "to-bed", "asleep",
            "up-at-six", "asking-from-the-cot", "rain", "rain-tea", "evening-tea", "storm-at-tea", "storm", "rain-comes", "dusk-fast",
            "conjure", "night-flies", "seat", "shelter", "on-the-balcony", "in-the-cot", "at-the-garden", "at-the-block",
            "at-the-block-night", "at-the-pile",
            "logs-0", "logs-5", "logs-9", "chop", "chop-from-the-cot", "chop-in-rain", "chop-in-storm", "chop-at-tea",
            "chop-from-inside", "asking-mid-chop", "chop-under-the-alarm", "logs-jump", "chop-still", "chop-night",
            "rain-close", "owl-day", "owl-night", "squirrel", "night-asking", "night", "dawn",
            "still", "snow-day", "snow-night", "storm-night", "rain-evening", "carry-in", "compact-short",
            "compact-ends-mid-carry", "asking-mid-carry", "compact-mid-chop", "compact-empty", "carry-in-night",
            "deer-dusk", "deer-dawn", "agent-tenth-mid-chop", "agent-compaction-without-its-end",
        ])
        let taken = Set(try Moments.all(theme: Self.deepwood, doc: doc).filter { $0.origin != .theme }.map(\.moment.name))
        try Shot.withRenderer { renderer in
            for moment in moments {
                #expect(Moments.problems(moment, doc: doc, taken: taken).isEmpty, "\(moment.name)")
                if moment.isAgents { continue }            // the app's own player runs these
                let judged = try Expectations.check(moment, file: Self.file, renderer: renderer)
                #expect(judged.gaveUp.isEmpty, "\(moment.name)")
                for result in judged.results { #expect(result.holds, "\(moment.name): \(result.detail)") }
            }
        }
    }

    /// Every way he goes in or out at the root door, the balcony door and the hatch, the carrying's way in and out
    /// at the root door, a compaction that ends before he reaches the woodpile, and his ways to the chopping block from
    /// the day, the cot and the rail: `measure` finds no man appearing on a spot and no jump.
    @Test func deepwoodsWaysInAndOutShowNoFault() throws {
        let doc = try Shot.doc(Self.file)
        let names = ["tea-break", "to-bed", "up-at-six", "asking-from-the-cot", "asking-on-the-way-up",
            "carry-in", "compact-short", "chop", "chop-from-the-cot", "chop-at-tea"]
        let faults: Set<String> = ["appears", "jump"]
        try Shot.withRenderer { renderer in
            for name in names {
                let moment = try Moments.resolve(name, theme: Self.deepwood, doc: doc)
                let report = try MotionMeasures.report(
                    moment: moment, file: Self.file, options: MeasureOptions(), renderer: renderer)
                let found = report.findings.filter { faults.contains($0.kind) }
                #expect(found.isEmpty, "\(name): \(found.map { "\($0.kind) at \($0.seconds ?? -1) s: \($0.detail)" })")
            }
        }
    }

    /// The balcony is the tea's: over the round's whole loop no tick has him on its floor.
    @Test func hisDayIsNeverOnTheBalcony() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("round", theme: Self.deepwood, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            try run.advance(to: 600)
            #expect(run.ticks.count >= 600 * 24)
            let floor: Set<String> = ["balcony", "tea", "railMid", "railOut"]
            let on = run.ticks.filter { tick in tick.scene.man?.place.map { floor.contains($0) } ?? false }
            #expect(on.isEmpty, "on the balcony at \(on.prefix(5).map(\.seconds)) s")
        }
    }

    /// Places count from the right edge, so the day, the tea and the night hold in a narrow window and at full
    /// screen as they do at 960 × 600. A moment's `sizes` is judged only at its first, so this judges every one.
    @Test func deepwoodHoldsAtEverySize() throws {
        let moments = try Moments.load(theme: Self.deepwood)
        let sizes: [(width: Int, height: Int)] = [(960, 600), ShotOptions.fullSize, (640, 400)]
        try Shot.withRenderer { renderer in
            for name in ["noon", "tea-break", "asleep", "chop", "carry-in"] {
                let moment = try #require(moments.first { $0.name == name })
                for size in sizes {
                    let judged = try Expectations.check(moment, file: Self.file, size: size, renderer: renderer)
                    #expect(judged.gaveUp.isEmpty, "\(name) at \(size.width)x\(size.height)")
                    for result in judged.results {
                        #expect(result.holds, "\(name) at \(size.width)x\(size.height): \(result.detail)")
                    }
                }
            }
        }
    }

    /// R21 in the carrying: at a compaction the wood leaves the pile into his arms and leaves his arms into the basket,
    /// never in the air. Stepped tick by tick through `carry-in`: the armful first shows on the tick the pile's logs
    /// go, never while any of them is on the pile, and it goes on the tick the basket fills.
    @Test func theWoodGoesFromThePileIntoHisArmsAndIntoTheBasket() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("carry-in", theme: Self.deepwood, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            let front = try #require(run.layerNames.firstIndex(of: "front"))
            func logs() -> Int {
                run.items(layer: land).filter { $0.item.hasPrefix("logs") || $0.item.hasPrefix("top") }.count
            }
            func armful() -> Bool { run.items(layer: front).contains { $0.item.hasPrefix("armful") } }
            func basketFull() -> Bool { run.items(layer: land).contains { $0.item == "basketFull" } }
            var before = (logs: 0, armful: false)
            var taken: Double?, filled: Double?
            var wrong: [String] = []
            while filled == nil, (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                let seconds = run.ticks.last?.seconds ?? -1
                let now = (logs: logs(), armful: armful())
                if now.armful, now.logs > 0 { wrong.append("\(seconds) s: wood in his arms and \(now.logs) on the pile") }
                if now.armful, !before.armful, taken == nil {
                    taken = seconds
                    if before.logs == 0 { wrong.append("\(seconds) s: the armful came with no logs on the pile before") }
                }
                if basketFull() {
                    filled = seconds
                    if now.armful { wrong.append("\(seconds) s: the basket filled with the wood still in his arms") }
                    if !before.armful { wrong.append("\(seconds) s: the basket filled with nothing in his arms before") }
                }
                before = now
            }
            #expect(taken != nil, "he never took the wood")
            #expect(filled != nil, "the basket never filled")
            #expect(wrong.isEmpty, "\(wrong.prefix(5))")
        }
    }

    /// The woodpile is empty at no context, so that one sees it fill: between the stakes nothing in the wood's inks.
    /// The same count finds wood there once the context has tenths, so an empty count is not the count seeing nothing.
    @Test func atNoContextThePileShowsNoWood() throws {
        // A base stack would be drawn into the home's plate, so it is no item: the picture is what tells.
        try Self.through("logs-0", to: 3) { run in
            let frame = try run.frame()
            #expect(Self.woodPixels(in: frame, of: run) == 0)
        }
        try Self.through("logs-5", to: 3) { run in
            let frame = try run.frame()
            #expect(Self.woodPixels(in: frame, of: run) > 0)
        }
    }

    /// No wood in his arms that did not lie on the pile: a compaction with nothing on it shows no armful and never
    /// fills the basket.
    @Test func aCompactionWithNothingOnThePilePutsNoWoodInHisArmsOrInTheBasket() throws {
        try Self.everyTick("compact-empty", to: 76) { run in
            #expect(Self.items(run, "front").isDisjoint(with: ["armfulLeft", "armfulRight"]))
            #expect(!Self.items(run, "land").contains("basketFull"))
        }
    }

    /// The pile shows what lies on it, not the context: at a compaction the context falls before he reaches the
    /// pile, and the logs stay there until he takes them into his arms.
    @Test func woodThatLayOnThePileIsStillThereWhenHeComesForItThoughTheContextFell() throws {
        var took = false
        try Self.everyTick("compact-short", to: 45) { run in
            if !Self.items(run, "front").isDisjoint(with: ["armfulLeft", "armfulRight"]) { took = true }
            if !took {
                #expect(!Self.items(run, "land").isDisjoint(with: Self.logs), "\(run.ticks.last?.seconds ?? -1) s")
            }
        }
        #expect(took)
    }

    /// A context that falls while he carries does not empty his arms: in `carry-in` the context is at 0 from 20 s,
    /// while he is between the pile and the basket.
    @Test func aContextThatFallsWhileHeCarriesLeavesTheWoodInHisArms() throws {
        var carried = 0
        try Self.everyTick("carry-in", to: 30) { run in
            if !Self.items(run, "front").isDisjoint(with: ["armfulLeft", "armfulRight"]) { carried += 1 }
        }
        #expect(carried > 24 * 3)
    }

    // MARK: Helpers for the woodpile

    /// The pile's logs and their newest tops, every count's.
    static let logs = Set((1...10).flatMap { ["logs\($0)", "top\($0)"] })

    /// A moment run as the app draws it to `seconds`, then handed to `body`.
    static func through(_ name: String, to seconds: Double, _ body: (StudioRun) throws -> Void) throws {
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve(name, theme: deepwood, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: moment.source, renderer: renderer)
            while (run.ticks.last?.seconds ?? 0) < seconds { try run.advance() }
            try body(run)
        }
    }

    /// A moment run tick by tick to `seconds`, `body` after every tick.
    static func everyTick(_ name: String, to seconds: Double, _ body: (StudioRun) throws -> Void) throws {
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve(name, theme: deepwood, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: file, source: moment.source, renderer: renderer, draws: false)
            while (run.ticks.last?.seconds ?? 0) < seconds {
                try run.advance()
                try body(run)
            }
        }
    }

    /// The ids a layer shows at the last tick.
    static func items(_ run: StudioRun, _ layer: String) -> Set<String> {
        guard let index = run.layerNames.firstIndex(of: layer) else { return [] }
        return Set(run.items(layer: index).map(\.item))
    }

    /// The pixels of `frame` between the woodpile's stakes in the inks its logs are drawn with. The box is the one
    /// every count's log plates cover, read from the doc's items; the inks are those the plates' shapes use, blended
    /// from the doc's palette at the sun's elevation at the run's last tick, as the engine blends them (a step either
    /// way for its rounding).
    static func woodPixels(in frame: Raster, of run: StudioRun) -> Int {
        let doc = run.doc
        let plates = (1...10).flatMap { ["logs\($0)", "top\($0)"] }.compactMap { name in doc.plates[name].map { (name, $0) } }
        guard let (name, plate) = plates.first, let palette = doc.palettes[plate.palette],
            let item = doc.layers.lazy.flatMap(\.items).first(where: { $0.plate == name }), let anchor = item.anchor,
            let state = run.ticks.last?.scene
        else { return -1 }
        let x0 = anchor.fromRight ? run.width - anchor.x : anchor.x, y0 = run.horizonRow - anchor.y
        let inks = Set(plates.flatMap { $0.1.shapes.map(\.ink) })
        let e = Astro.sun(at: state.date, place: state.place).elevation
        let stops = palette.stops.sorted { $0.elevation < $1.elevation }
        func rgb(_ hex: String) -> SIMD3<Double> {
            let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
            return SIMD3(Double((v >> 16) & 0xFF), Double((v >> 8) & 0xFF), Double(v & 0xFF))
        }
        let colours: [SIMD3<Double>] = inks.map { ink in
            let at = { (stop: PaletteStop) in rgb(stop.colors[ink - 1]) }
            guard let first = stops.first, let last = stops.last else { return .zero }
            if e <= first.elevation { return at(first) }
            if e >= last.elevation { return at(last) }
            let j = stops.firstIndex { $0.elevation > e }!
            let f = (e - stops[j - 1].elevation) / (stops[j].elevation - stops[j - 1].elevation)
            return (at(stops[j - 1]) + (at(stops[j]) - at(stops[j - 1])) * f).rounded(.toNearestOrAwayFromZero)
        }
        var count = 0
        for y in max(y0, 0)..<min(y0 + plate.height, frame.height) {
            for x in max(x0, 0)..<min(x0 + plate.width, frame.width) {
                let i = 3 * (y * frame.width + x)
                let p = SIMD3(Double(frame.rgb[i]), Double(frame.rgb[i + 1]), Double(frame.rgb[i + 2]))
                if colours.contains(where: { c in (0..<3).allSatisfy { abs(c[$0] - p[$0]) <= 1 } }) { count += 1 }
            }
        }
        return count
    }

    /// The deer stands among the far trunks only at dawn and at dusk, its head grazing over the headless body, and
    /// not at noon or at night.
    @Test func theDeerStandsOnlyAtDawnAndDusk() throws {
        let doc = try Shot.doc(Self.file)
        try Shot.withRenderer { renderer in
            for (name, shown) in [("deer-dusk", true), ("deer-dawn", true), ("noon", false), ("night", false)] {
                let moment = try Moments.resolve(name, theme: Self.deepwood, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                try run.advance(to: 1)
                let back = try #require(run.layerNames.firstIndex(of: "back"))
                let props = try #require(run.layerNames.firstIndex(of: "props"))
                #expect(run.items(layer: back).contains { $0.item == "deer" } == shown, "\(name): the body")
                #expect(run.items(layer: props).contains { $0.item == "deerHead" } == shown, "\(name): the head")
            }
        }
    }

    /// The head is one book at a time over the headless body: at dusk it grazes until a slot lifts it, and the lift
    /// goes up, holds and comes down again. From the moment's start to the end of its first lift exactly one head is
    /// drawn at every tick, so the deer never has two and never none. The first lift is found, not assumed: within the
    /// longest run a moment has (600 s, still dusk from 17:01), in whatever slot the salt and the weights give it.
    @Test func theDeerLiftsItsOneHead() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("deer-dusk", theme: Self.deepwood, doc: doc)
        // The book stores each drawing once, in the order the lift first draws them, so its drawings run from the head
        // down (0) to the head highest (`top`), and the lift is a walk up through them and back down to 0.
        let top = try #require(doc.sprites["deerLift"]?.frames.count) - 1
        let whole = Array(0...top) + Array((0..<top).reversed())
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let back = try #require(run.layerNames.firstIndex(of: "back"))
            let props = try #require(run.layerNames.firstIndex(of: "props"))
            var books: [String] = []
            // The drawings of the first lift that began from the grazing head, each once as it comes; a lift already
            // playing when the moment starts is not counted, and one cut off by the grazing head is a fault.
            var walk: [Int]? = nil
            var wrong: [String] = []
            while !(walk?.contains(top) == true && walk?.last == 0), (run.ticks.last?.seconds ?? 0) < StudioRun.longest {
                try run.advance()
                let seconds = run.ticks.last?.seconds ?? -1
                let heads = run.items(layer: props).filter { $0.item == "deerHead" }
                if heads.count != 1 { wrong.append("\(seconds) s: \(heads.count) heads") }
                if !run.items(layer: back).contains(where: { $0.item == "deer" }) { wrong.append("\(seconds) s: no body") }
                for head in heads {
                    let before = books.last
                    if before != head.source { books.append(head.source) }
                    if head.source == "deerLift", before == "deerGraze", walk == nil { walk = [] }
                    if walk != nil, head.source == "deerGraze" { wrong.append("\(seconds) s: the lift was cut off"); walk = [] }
                    if head.source == "deerLift", walk != nil, walk?.last != head.frame { walk?.append(head.frame) }
                }
            }
            #expect(wrong.isEmpty, "\(wrong.prefix(5))")
            // The lift goes up through every drawing to the head highest, holds there, and comes down through every one
            // to the head down again, in order.
            #expect(walk == whole, "no whole lift within \(StudioRun.longest) s: \(walk.map { "\($0)" } ?? "none"), books \(books)")
        }
    }

    /// Deepwood's look is locked by its references, as Lighthouse's is: a change that alters how it looks fails here until they
    /// are recorded again on purpose.
    @Test func deepwoodLooksAsRecorded() throws {
        let results = try Reference.check(theme: Self.deepwood)
        #expect(results.map(\.name) == [
            "day", "dusk-asking", "night-done", "ref-flies", "ref-asleep", "rain-day", "tea", "ref-evening", "logs-full",
            "night-coarse", "ref-chop", "ref-stove", "ref-deer",
        ])
        for result in results {
            #expect(result.passes, "\(result.line)")
        }
    }
}
