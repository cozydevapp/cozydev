import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Lagoon's own moments: his round on the spit in two halves (the bench under the eave, the boulders, the hammock),
/// the trip in at the hut's door for a bundle of lanterns he lays on the basket, the bench in rain, the corner post in
/// a storm, the hammock asleep, his tea and his evening on the bench, and the lantern when Claude asks from each part
/// of his day, each run as the app would draw it.
@Suite struct LagoonMomentsTests {
    static let lagoon = repo.appendingPathComponent("Themes/lagoon")
    static let file = lagoon.appendingPathComponent("lagoon.scene.json")   // the committed bake, so nothing is written

    /// Every test reads the committed scene file, so the suite first holds it to be the bake of the sources as they
    /// are: a stale one fails each test with that one line.
    init() throws { _ = try shipped("lagoon") }

    /// Every moment the theme has is well formed, and every expectation that can fail holds: his round, the hammock,
    /// the trip for the bundle, the lantern asked for from each part of his day (lit within 15 s, and never the bundle
    /// in his arms at the basket where the lantern should be), the bundle and the bucket set down within a second of
    /// the question and fetched after the answer, the trip then going to its end (`carrying`), and asked again before
    /// and after he has the bucket back, rain, storm, sleep, tea and the evening, and the alarm's
    /// own moments from the probe; thunder without a storm's wind on the bench, not braced; asleep in real snow on the
    /// bench's plank, as in rain; the window and the palm's lantern out at dawn. The moments staged at a place, `noon`,
    /// `dusk`, `night`, the weather's other looks and the still window are only looked at.
    @Test func lagoonsMomentsHold() throws {
        let doc = try Shot.doc(Self.file)
        let moments = try Moments.load(theme: Self.lagoon)
        let day = [
            "round-a", "round-b", "rest", "stock", "asked-on-the-bench", "asked-at-the-rocks", "asked-in-the-hammock",
            "asked-at-the-door", "asked-with-the-bundle", "rain", "storm", "asleep", "tea", "dusk-reading",
            "sunset", "evening", "night-asleep", "night-asking", "night-done", "night-urgent", "thunder", "snow-asleep",
            "dawn", "asked-asleep", "asked-lying-down", "to-bed",
        ] + Self.carrying
        let names = Set(moments.map(\.name))
        for name in day { #expect(names.contains(name), "\(name) is missing") }
        let judged = moments.filter { !($0.expect ?? []).isEmpty }.map(\.name)
        for name in day { #expect(judged.contains(name), "\(name) expects nothing") }
        let taken = Set(try Moments.all(theme: Self.lagoon, doc: doc).filter { $0.origin != .theme }.map(\.moment.name))
        try Shot.withRenderer { renderer in
            for moment in moments {
                #expect(Moments.problems(moment, doc: doc, taken: taken).isEmpty, "\(moment.name)")
            }
            for moment in moments where judged.contains(moment.name) {
                let result = try Expectations.check(moment, file: Self.file, renderer: renderer)
                #expect(result.gaveUp.isEmpty, "\(moment.name)")
                for r in result.results { #expect(r.holds, "\(moment.name): \(r.detail)") }
            }
        }
    }

    /// Places count from the right edge, so his round, the lantern asked for from the hammock and by day, and the
    /// bench in rain hold in a narrow window and at full screen as they do at 960 × 600. A moment's `sizes` is judged
    /// only at its first, and each of these is judged at 960 × 600 in `lagoonsMomentsHold` (three name it first,
    /// asked-day has none and runs at the default), so this judges the other two.
    @Test func lagoonHoldsAtEverySize() throws {
        let moments = try Moments.load(theme: Self.lagoon)
        let sizes: [(width: Int, height: Int)] = [ShotOptions.fullSize, (640, 400)]
        try Shot.withRenderer { renderer in
            for name in ["round-a", "asked-in-the-hammock", "asked-day", "rain"] {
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

    /// R8 and line 11: he goes in at the hut's door and comes out again with the bundle, through the door and not
    /// round it on foot, and when asked as he turns to go in he finishes the door and runs to the basket: `measure`
    /// finds no man appearing on a spot and no jump in either, and in `stock` he is out of sight once, inside the
    /// hut, for less than the door edge's seconds.
    @Test func lagoonsWayInAndOutShowsNoFault() throws {
        let doc = try Shot.doc(Self.file)
        let faults: Set<String> = ["appears", "jump"]
        let door = try #require(doc.paths.first { $0.kind == .door }?.seconds, "the scene has no door edge")
        try Shot.withRenderer { renderer in
            for name in ["stock", "asked-at-the-door"] {
                let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
                let report = try MotionMeasures.report(
                    moment: moment, file: Self.file, options: MeasureOptions(), renderer: renderer)
                let found = report.findings.filter { faults.contains($0.kind) }
                #expect(found.isEmpty, "\(name): \(found.map { "\($0.kind) at \($0.seconds ?? -1) s: \($0.detail)" })")
                #expect(report.hidden.count == 1, "\(name): out of sight \(report.hidden.map { "\($0.from)–\($0.to) s" }), not once")
                for span in report.hidden {
                    #expect(span.to - span.from < door, "\(name): out of sight \(span.from)–\(span.to) s")
                }
            }
        }
    }

    /// R8 and the ruling that the basket always shows a bundle: he lays the bundle he carried out of the hut where the
    /// basket's own bundle (`stock`) lies, so on the tick his arms let it go nothing changes over the basket's box but
    /// his own drawing. Stepped through `stock` at 960 × 600: on the tick he goes from `hold` to the next step's pose
    /// at `stockDown`, every pixel of the box round the basket and its bundle that his drawing leaves bare on both
    /// ticks is the same colour on both.
    @Test func theBundleLandsOnTheBasketsOwnPixels() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("stock", theme: Self.lagoon, doc: doc)
        let land = try #require(doc.layers.firstIndex { $0.name == "land" })
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let spot = try #require(run.placeSpots["stockDown"])
            var rect: PixelRect?
            var last: (man: ManState, picture: Raster)?
            var letGo: [Double] = []
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 52 {
                let tick = try run.advance()
                guard let man = tick.scene.man else { last = nil; continue }
                if rect == nil {
                    // The basket's plate and the stock's on it, in the window's pixels, and a pixel round them.
                    let shown = run.items(layer: land)
                    let boxes = try ["basket", "stock"].map { id -> PixelRect in
                        let item = try #require(shown.first { $0.item == id }, "\(id) is not shown")
                        let plate = try #require(doc.plates[item.source])
                        return PixelRect(x: item.x - 1, y: item.y - 1, w: plate.width + 2, h: plate.height + 2)
                    }
                    rect = boxes.dropFirst().reduce(boxes[0]) { $0.union($1) }
                }
                let picture = try run.frame(in: rect!)
                defer { last = (man, picture) }
                guard let last, last.man.pose == ManPose.hold.rawValue, man.pose != ManPose.hold.rawValue,
                    man.x == spot.x, man.feetRow == spot.feetRow
                else { continue }
                letGo.append(tick.seconds)
                let a = Self.painted(last.man), b = Self.painted(man)
                var off: [String] = []
                for y in 0..<picture.height {
                    for x in 0..<picture.width {
                        let at = [rect!.x + x, rect!.y + y]
                        guard a[at] == nil, b[at] == nil else { continue }
                        let i = 3 * (y * picture.width + x)
                        let d = (0..<3).map { abs(Int(picture.rgb[i + $0]) - Int(last.picture.rgb[i + $0])) }.max() ?? 0
                        if d > 3 { off.append("\(at[0]),\(at[1])") }
                    }
                }
                if !off.isEmpty {
                    faults.append("\(Moments.plain(tick.seconds)) s: \(off.count) pixels change as he lets the bundle go, \(off.prefix(12))")
                }
            }
            #expect(letGo.count == 1, "he let the bundle go at the basket on \(letGo) s")
            #expect(faults.isEmpty, "\(faults)")
        }
    }

    /// Line 12: the hammock he lies in is the one that swings, loaded with him: through `rest`, into it and out of it
    /// again, on every tick the layers' textures hold exactly one drawing of its cloth (the swinging `hammock` in
    /// `life`, or in `land` the sat-on `hammockSit` or the sunk one, `hammockSunk` at `hammock` or `restSunk` while a
    /// script has him on the spot), never two and never none, and each loaded drawing with its own near edge in front.
    @Test func theHammockIsOneHammockAsHeGetsInAndOut() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("rest", theme: Self.lagoon, doc: doc)
        let lips = ["hammockSit": "hammockSitLip", "hammockSunk": "hammockLip", "restSunk": "restLip"]
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            var changes: [String] = []
            var was: Bool?
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 137 {
                let tick = try run.advance()
                let drawn = try Self.hammockDrawn(run, doc: doc)
                let cloth = drawn.filter { $0 == "hammock" || lips[$0] != nil }
                if cloth.count != 1 { faults.append("\(Moments.plain(tick.seconds)) s: the cloth drawn is \(cloth.sorted())") }
                for (body, lip) in lips where drawn.contains(body) != drawn.contains(lip) {
                    faults.append("\(Moments.plain(tick.seconds)) s: \(body) \(drawn.contains(body)), its lip \(drawn.contains(lip))")
                }
                let swinging = cloth.contains("hammock")
                if let was, was != swinging { changes.append("\(Moments.plain(tick.seconds)) s: swinging \(swinging)") }
                was = swinging
            }
            #expect(changes.count == 2, "the hammock was taken and left at \(changes), not once each")
            #expect(faults.isEmpty, "\(faults.prefix(5))")
        }
    }

    /// Line 12, judge 1's one-tick cut (rest 1319→1320) and the cuts the end's list had for whatever else took him or
    /// bedded him (the question, sleep, the rain, the storm, the dark, a tenth): he gets into the hammock and out of it
    /// a change at a time, whoever sends him. Over each moment's watch, on no tick do both his pose and the drawing of
    /// the cloth (swinging, sat on, sunk) change: each seam is his pose or the cloth, never the two at once into a new
    /// shape; and he never lies at `hammock` with the swinging cloth drawn.
    @Test(arguments: [
        "rest", "asked-in-the-hammock", "asked-asleep", "asked-lying-down", "rain", "storm", "dusk-reading",
        "tenth-in-the-hammock", "to-bed",
    ]) func hisPoseAndTheClothNeverChangeOnOneTick(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let watches = moment.moment.allWatches
        let end = try #require(watches.map(\.to).max(), "\(name) has no watch")
        // The sunk cloth has one drawing whether a script or `at:hammock` shows it.
        let drawing = ["hammock": "swinging", "hammockSit": "sat on", "hammockSunk": "sunk", "restSunk": "sunk"]
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            var last: (pose: String?, cloth: Set<String>)?
            var seams: [String] = []
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < end {
                let tick = try run.advance()
                guard watches.contains(where: { tick.seconds >= $0.from && tick.seconds <= $0.to }) else {
                    last = nil
                    continue
                }
                let cloth = Set(try Self.hammockDrawn(run, doc: doc).compactMap { drawing[$0] })
                let pose = tick.scene.man?.pose
                defer { last = (pose, cloth) }
                if tick.scene.man?.place == "hammock", cloth.contains("swinging") {
                    faults.append("\(Moments.plain(tick.seconds)) s: he is at the hammock with the swinging cloth drawn")
                }
                guard let last, last.cloth != cloth else { continue }
                seams.append("\(Moments.plain(tick.seconds)) s: \(last.cloth.sorted()) to \(cloth.sorted())")
                if last.pose != pose {
                    faults.append("\(Moments.plain(tick.seconds)) s: he goes from \(last.pose ?? "none") to \(pose ?? "none") as the cloth goes from \(last.cloth.sorted()) to \(cloth.sorted())")
                }
            }
            #expect(!seams.isEmpty, "\(name): the cloth never changed in its watch: he did not get into or out of the hammock")
            #expect(faults.isEmpty, "\(name): \(faults)")
        }
    }

    /// The design's choice B: the question takes him out of the hammock by its short way out,
    /// `getUpQuick`, while the rain, which is in no hurry, takes him by the whole `getUp`; neither plays the other's.
    @Test func theQuestionTakesTheQuickWayOutAndRainTheCalmOne() throws {
        let doc = try Shot.doc(Self.file)
        try Shot.withRenderer { renderer in
            var played: [String: Set<String>] = [:]
            for name in ["asked-in-the-hammock", "rain"] {
                let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
                let end = try #require(moment.moment.allWatches.map(\.to).max(), "\(name) has no watch")
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                var scripts: Set<String> = []
                while (run.ticks.last?.seconds ?? 0) < end {
                    if let script = try run.advance().scene.man?.script { scripts.insert(script) }
                }
                played[name] = scripts
            }
            let asked = played["asked-in-the-hammock"] ?? [], rain = played["rain"] ?? []
            #expect(asked.contains("getUpQuick") && !asked.contains("getUp"), "the question played \(asked.sorted())")
            #expect(rain.contains("getUp") && !rain.contains("getUpQuick"), "the rain played \(rain.sorted())")
        }
    }

    /// The ids of the hammock's drawings and their near edges drawn this tick, from whichever layers hold them.
    static func hammockDrawn(_ run: StudioRun, doc: SceneDoc) throws -> Set<String> {
        let ids: Set<String> = ["hammock", "hammockSit", "hammockSitLip", "hammockSunk", "hammockLip", "restSunk", "restLip"]
        let layers = Set(doc.layers.indices.filter { doc.layers[$0].items.contains { ids.contains($0.id) } })
        var drawn: Set<String> = []
        for layer in layers { drawn.formUnion(try run.drawnItems(layer: layer).map(\.item).filter(ids.contains)) }
        return drawn
    }

    /// Lines 4 and 5 where the light is due before him: in a still scene the lit lantern stands on the basket alone,
    /// and asking, done and urgent must still read apart there. The three stills at 5 s differ pair by pair in at
    /// least A1's 200 scene pixels, counted as `check` A1 counts them (more than 24 in a channel).
    @Test func theStillLanternSaysWhichLightItIs() throws {
        let doc = try Shot.doc(Self.file)
        let names = ["asked-still", "asked-still-done", "asked-still-urgent"]
        try Shot.withRenderer { renderer in
            let stills = try names.map { name -> RGBAImage in
                let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                try run.advance(to: 5)
                let frame = try run.frame()
                var pixels = [UInt8](repeating: 255, count: frame.width * frame.height * 4)
                for i in 0..<(frame.width * frame.height) {
                    for c in 0..<3 { pixels[4 * i + c] = frame.rgb[3 * i + c] }
                }
                return RGBAImage(width: frame.width, height: frame.height, pixels: pixels)
            }
            for i in names.indices {
                for j in names.indices where j > i {
                    let n = AlarmChecks.differing(stills[i], stills[j])
                    #expect(n >= AlarmChecks.pixels, "\(names[i]) and \(names[j]) differ in \(n) scene pixels at 5 s")
                }
            }
        }
    }

    /// R8 and line 7: the lantern is one lantern from the basket to the sky. The folded one he takes is the basket's
    /// own top, so the tick `prep` is first shown changes no pixel it draws over the basket's box; and each
    /// hand-over between the lantern's books (`prep` to `raise` as he lights it, `raise` to `full` once it is full,
    /// `full` to `risen` as he lets it go) is drawn on the same pixels: the lanterns' layer alone, over the two
    /// books' boxes, is the same on the tick of the hand-over as on the tick before, outside his drawing on either.
    @Test func theLanternChangesHandsOnTheSamePixels() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("asked-dusk", theme: Self.lagoon, doc: doc)
        let life = try Self.layer(holding: "prep", in: doc), land = try Self.layer(holding: "basket", in: doc)
        let handovers: [(from: String, to: String)] = [("prep", "raise"), ("raise", "full"), ("full", "risen")]
        try Shot.withRenderer { renderer in
            // The ticks to look at, from the director's items alone (nothing drawn): the tick `prep` is first shown,
            // and the tick each book first takes over from the one before it.
            var due: [(tick: Int, kind: String)] = []
            do {
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                var last: Set<String> = []
                while (run.ticks.last?.seconds ?? 0) < 40, due.count < 4 {
                    let tick = try run.advance()
                    let shown = Set(run.items(layer: life).map(\.item))
                    defer { last = shown }
                    let seen = Set(due.map(\.kind))
                    if !seen.contains("prep"), shown.contains("prep"), !last.contains("prep") { due.append((tick.tick, "prep")) }
                    for (from, to) in handovers where !seen.contains(to) && last.contains(from) && shown.contains(to) && !last.contains(to) {
                        due.append((tick.tick, to))
                    }
                }
            }
            #expect(due.map(\.kind) == ["prep", "raise", "full", "risen"], "the hand-overs seen: \(due.map(\.kind))")
            // Then the run again, each of those ticks and the one before it drawn.
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            func box(_ item: ItemState) throws -> PixelRect {
                let book = try #require(doc.sprites[item.source])
                return PixelRect(x: item.x, y: item.y, w: book.width, h: book.height)
            }
            var faults: [String] = []
            for (tick, kind) in due {
                while run.ticks.count < tick { try run.advance() }
                let before = (man: run.ticks.last?.scene.man, frame: try run.frame(), life: try run.layerPixels(life),
                    boxes: try Dictionary(run.drawnItems(layer: life).map { ($0.item, try box($0)) }) { a, _ in a })
                let now = try run.advance()
                let after = (man: now.scene.man, frame: try run.frame(), life: try run.layerPixels(life),
                    boxes: try Dictionary(run.drawnItems(layer: life).map { ($0.item, try box($0)) }) { a, _ in a })
                let mine = (before.man.map(Self.painted) ?? [:]).merging(after.man.map(Self.painted) ?? [:]) { a, _ in a }
                // Over `rect`, the pixels his drawing leaves bare on both ticks (and, with `only`, that it holds) that
                // differ by more than 3 in a channel.
                func changed(_ rect: PixelRect, _ a: (Int, Int) -> [Int], _ b: (Int, Int) -> [Int],
                    only: (Int, Int) -> Bool = { _, _ in true }) -> [String] {
                    var off: [String] = []
                    for y in rect.y..<(rect.y + rect.h) {
                        for x in rect.x..<(rect.x + rect.w) where mine[[x, y]] == nil && only(x, y) {
                            if zip(a(x, y), b(x, y)).contains(where: { abs($0 - $1) > 3 }) { off.append("\(x),\(y)") }
                        }
                    }
                    return off
                }
                let when = "\(Moments.plain(now.seconds)) s"
                if kind == "prep" {
                    // The basket's plate and the stock's on it, and a pixel round them, on the composed frame.
                    let shown = run.items(layer: land)
                    let boxes = try ["basket", "stock"].map { id -> PixelRect in
                        let item = try #require(shown.first { $0.item == id }, "\(id) is not shown")
                        let plate = try #require(doc.plates[item.source])
                        return PixelRect(x: item.x - 1, y: item.y - 1, w: plate.width + 2, h: plate.height + 2)
                    }
                    let rect = boxes.dropFirst().reduce(boxes[0]) { $0.union($1) }
                    let rgb = { (r: Raster) in { (x: Int, y: Int) -> [Int] in (0..<3).map { Int(r.rgb[3 * (y * r.width + x) + $0]) } } }
                    // Where the take's first drawing lies (the sea's glitter at the strip's edge moves every tick).
                    let painted = { (x: Int, y: Int) in after.life.pixels[4 * (y * after.life.width + x) + 3] > 0 }
                    let off = changed(rect, rgb(before.frame), rgb(after.frame), only: painted)
                    if !off.isEmpty { faults.append("\(when): \(off.count) pixels over the basket change as prep shows, \(off.prefix(12))") }
                } else {
                    // The lanterns' layer alone over the two books' boxes: the drawing, not the light under it.
                    let from = handovers.first { $0.to == kind }!.from
                    let a = try #require(before.boxes[from]), b = try #require(after.boxes[kind])
                    let rgba = { (r: RGBAImage) in { (x: Int, y: Int) -> [Int] in (0..<4).map { Int(r.pixels[4 * (y * r.width + x) + $0]) } } }
                    let off = changed(a.union(b), rgba(before.life), rgba(after.life))
                    if !off.isEmpty { faults.append("\(when): \(off.count) pixels change as \(kind) takes over from \(from), \(off.prefix(12))") }
                }
            }
            #expect(faults.isEmpty, "\(faults)")
        }
    }

    /// Lagoon's list (its tasks 5, 9 and 15): `measure --contact` called every hand-over between the lantern's books
    /// an `item-pop` both ways, so `asked-dusk` carried 13 notes that only the pixel tests above could dismiss. Judged
    /// on the frame's pixels, every showing of the lantern's books in the open, through both rounds, is a handover,
    /// every other showing in the open on their ticks too, and no `item-pop` stands at those ticks.
    @Test func theAlarmsHandoversAreNoPops() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("asked-dusk", theme: Self.lagoon, doc: doc)
        let books: Set<String> = ["prep", "raise", "full", "risen"]
        let report = try Shot.withRenderer { renderer in
            try MotionMeasures.report(moment: moment, file: Self.file, options: MeasureOptions(contact: true), renderer: renderer)
        }
        let showings = try #require(report.contact).showings
        func book(_ showing: ContactReport.Showing) -> String {
            String(showing.item.dropFirst("item:".count).prefix { $0 != "#" })
        }
        let lantern = showings.filter { $0.open && books.contains(book($0)) }
        #expect(Set(lantern.map(book)) == books, "the books seen in the open: \(Set(lantern.map(book)))")
        let ticks = Set(lantern.map(\.tick))
        let there = showings.filter { $0.open && ticks.contains($0.tick) }
        let popped = there.filter { !$0.handover }.map { "\($0.item) at tick \($0.tick): \($0.changed) of \($0.pixels)" }
        #expect(popped.isEmpty, "\(popped)")
        let notes = report.findings.filter { $0.kind == "item-pop" && $0.tick.map(ticks.contains) == true }
        #expect(notes.isEmpty, "\(notes.map(\.detail))")
    }

    /// Line 5 and judge 1's correction 4: a done lantern is never lit in asking's colour and then turned white. What
    /// he readies before the light comes on is drawn in its book's own palette, asking's, whatever the light will be;
    /// so through `done`, on every tick before the light is on that draws the lantern, its drawing paints no lit ink
    /// (one the asking, done and urgent palettes colour differently), and the light is on before he lifts it.
    @Test func aDoneLanternIsNotRecolouredAsItIsLit() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("done", theme: Self.lagoon, doc: doc)
        let life = try Self.layer(holding: "raise", in: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            var readied = 0
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 20 {
                let tick = try run.advance()
                if tick.scene.man?.light != "off" { break }
                let lantern = run.items(layer: life).filter { ["prep", "raise", "full"].contains($0.item) }
                #expect(!lantern.contains { $0.item == "raise" }, "\(Moments.plain(tick.seconds)) s: lifted before the light is on")
                guard !lantern.isEmpty else { continue }
                readied += 1
                for state in lantern where try Self.paintsLitInk(state, doc: doc) {
                    faults.append("\(Moments.plain(tick.seconds)) s: \(state.item) \(state.frame)")
                }
            }
            #expect(readied > 0, "he never readied the done lantern by 20 s")
            #expect(faults.isEmpty, "lit ink drawn in asking's palette before the light is on: \(faults.prefix(6))")
        }
    }

    /// Line 7 and judge 1's correction 5 ("the lantern lifts itself"): he lifts it by its ring. Through `asked-dusk`,
    /// on every tick from the one its light comes on until its ring has risen to his front hand's row in `lantern`
    /// (the pose he holds it up over himself in), the ring (the lowest row `raise` paints) lies within a pixel of his
    /// hand: of a pixel his drawing paints within two of his frame's front hand.
    @Test func heLiftsTheLitLanternByItsRing() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("asked-dusk", theme: Self.lagoon, doc: doc)
        let life = try Self.layer(holding: "raise", in: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            var judged = 0
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 20 {
                let tick = try run.advance()
                guard run.items(layer: life).contains(where: { $0.item == "raise" }) else {
                    if judged > 0 { break } else { continue }
                }
                let items = try run.drawnItems(layer: life)
                let index = try #require(items.firstIndex { $0.item == "raise" })
                let book = try #require(doc.sprites[items[index].source])
                let rect = PixelRect(x: items[index].x, y: items[index].y, w: book.width, h: book.height)
                let pixels = try run.itemPixels(layer: life, item: index, region: rect)
                let paints = { (x: Int, y: Int) in pixels.pixels[4 * (y * pixels.width + x) + 3] > 0 }
                guard let low = (0..<pixels.height).reversed().first(where: { y in (0..<pixels.width).contains { paints($0, y) } }),
                    let man = tick.scene.man, let hand = MountainHutMomentsTests.hand(of: man)
                else { continue }
                let ring = (0..<pixels.width).filter { paints($0, low) }.map { [rect.x + $0, rect.y + low] }
                let (hx, hy) = (Int(hand.x.rounded(.down)), Int(hand.y.rounded(.down)))
                if man.pose == ManPose.lantern.rawValue, rect.y + low <= hy { break }
                judged += 1
                let mine = Self.painted(man).keys.filter { max(abs($0[0] - hx), abs($0[1] - hy)) <= 2 }
                let gap = ring.flatMap { r in mine.map { max(abs($0[0] - r[0]), abs($0[1] - r[1])) } }.min() ?? 99
                if gap > 1 {
                    faults.append("\(Moments.plain(tick.seconds)) s (\(man.pose)): ring \(ring.first![0])–\(ring.last![0]) at row \(rect.y + low), hand \(hx),\(hy), \(gap) px apart")
                }
            }
            #expect(judged > 0, "the ring never rose to his hand after the lantern was lit")
            #expect(faults.isEmpty, "\(faults)")
        }
    }

    /// Lines 5 and 8 and judge 1b's correction 1: a lantern already lit never goes dark. Where the light stood on the
    /// basket before he came (`urgent`, `asked-had-waited`), from the first tick the lantern is drawn glowing until he
    /// lets it go, every tick that draws it draws it glowing: one of `prep`, `raise` and `full` paints an ink its
    /// palette and the alarm's done and urgent palettes give different colours (a lit ink, not the unlit paper, the
    /// ring or the flame they share).
    @Test func aLanternAlreadyLitStaysLitAsHeTakesItUp() throws {
        let doc = try Shot.doc(Self.file)
        let life = try Self.layer(holding: "raise", in: doc)
        let books = ["prep", "raise", "full"]
        try Shot.withRenderer { renderer in
            for name in ["urgent", "asked-had-waited"] {
                let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                var glowed: Double?
                var faults: [String] = []
                while (run.ticks.last?.seconds ?? 0) < 40 {
                    let tick = try run.advance()
                    let items = run.items(layer: life)
                    if items.contains(where: { $0.item == "risen" }) { break }
                    let lantern = items.filter { books.contains($0.item) }
                    guard !lantern.isEmpty else { continue }
                    let glowing = try lantern.contains { try Self.paintsLitInk($0, doc: doc) }
                    if glowing, glowed == nil { glowed = tick.seconds }
                    if !glowing, glowed != nil {
                        faults.append("\(Moments.plain(tick.seconds)) s: \(lantern.map { "\($0.item) \($0.frame)" }) unlit")
                    }
                }
                #expect(glowed != nil, "\(name): the lantern never glowed before it was let go")
                #expect(faults.isEmpty, "\(name): lit from \(glowed.map(Moments.plain) ?? "never") s, then \(faults.prefix(5))")
            }
        }
    }

    /// Whether the drawing an item shows paints a lit ink: one whose colour its flipbook's palette and its alarm
    /// palettes (done, urgent) do not all share.
    static func paintsLitInk(_ state: ItemState, doc: SceneDoc) throws -> Bool {
        let book = try #require(doc.sprites[state.source])
        let spec = try #require(doc.layers.flatMap(\.items).first { $0.id == state.item })
        let alarm = try #require(spec.alarmLight, "\(state.item) is not in the alarm's light")
        let palettes = try [book.palette, alarm.done, alarm.urgent].map { try #require(doc.palettes[$0]) }
        let lit = { (ink: Int) in
            Set(palettes.map { p in p.stops.map { $0.colors.indices.contains(ink - 1) ? $0.colors[ink - 1] : "" } }).count > 1
        }
        return book.frames[state.frame].contains { lit($0.ink) }
    }

    /// Lines 4, 5 and 16: at night the lantern he lights is the strongest light, and the palm's lit lantern is soft
    /// beside it. Asked, done and urgent at 23:30, 14 s in, with the alarm's lantern lit in his hands: the brightest
    /// pixel of the palm's lit paper in the frame is darker (by Rec. 709 luma) than the middle pixel of the asking
    /// lantern in `night-asking` at that tick, each found by the pixels its own item paints. Asking's is the reference,
    /// as in `check` L1: done's white lantern is lighter than it, and urgent's red darker by its hue, which A2 holds
    /// apart from the palm's amber.
    @Test func thePalmsLanternIsSofterThanTheAlarmsAtNight() throws {
        let doc = try Shot.doc(Self.file)
        let land = try Self.layer(holding: "palmLit", in: doc)
        let life = try Self.layer(holding: "full", in: doc)
        try Shot.withRenderer { renderer in
            var reference: Double?
            for name in ["night-asking", "night-done", "night-urgent"] {
                let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                try run.advance(to: 14)
                let frame = try run.frame()
                // The frame's lumas where the items of a layer paint.
                func painted(_ layer: Int, _ ids: [String]) throws -> [Double] {
                    var out: [Double] = []
                    for (k, item) in try run.drawnItems(layer: layer).enumerated() where ids.contains(item.item) {
                        let own = try run.itemPixels(layer: layer, item: k)
                        out += (0..<(own.width * own.height)).filter { own.pixels[4 * $0 + 3] > 0 }.map { i in
                            (0.2126 * Double(frame.rgb[3 * i]) + 0.7152 * Double(frame.rgb[3 * i + 1])
                                + 0.0722 * Double(frame.rgb[3 * i + 2])) / 255
                        }
                    }
                    return out
                }
                let palm = try painted(land, ["palmLit"])
                try #require(!palm.isEmpty, "\(name): the palm's lantern is not lit at 14 s")
                if reference == nil {
                    let lantern = try painted(life, ["prep", "raise", "full"]).sorted()
                    try #require(!lantern.isEmpty, "\(name): no lantern of the alarm's is drawn at 14 s")
                    reference = lantern[lantern.count / 2]
                }
                let brightest = palm.max()!, middle = reference!
                #expect(brightest < middle,
                        "\(name): the palm's lit paper peaks at luma \(String(format: "%.3f", brightest)), the asking lantern's middle pixel is \(String(format: "%.3f", middle))")
            }
        }
    }

    /// Line 7 and judge 1's "it hovers on his cap for 3 s": a lantern he lets go is seen to leave his hands. Two seconds
    /// after `risen` is first shown, the lowest row it paints is at least 10 rows over the lowest row `full` painted on
    /// the tick before the let-go.
    @Test func aLanternLetGoIsSeenToHaveLeftHisHands() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("asked-day", theme: Self.lagoon, doc: doc)
        let life = try Self.layer(holding: "full", in: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            // The lowest row an item paints this tick, in the window's pixels.
            func lowest(_ id: String) throws -> Int? {
                let items = try run.drawnItems(layer: life)
                guard let index = items.firstIndex(where: { $0.item == id }) else { return nil }
                let book = try #require(doc.sprites[items[index].source])
                let rect = PixelRect(x: items[index].x, y: items[index].y, w: book.width, h: book.height).clipped(run.width, run.height)
                let pixels = try run.itemPixels(layer: life, item: index, region: rect)
                for y in stride(from: pixels.height - 1, through: 0, by: -1) {
                    if (0..<pixels.width).contains(where: { pixels.pixels[4 * (y * pixels.width + $0) + 3] > 0 }) { return rect.y + y }
                }
                return nil
            }
            var held: Int?, letGo: Double?
            while (run.ticks.last?.seconds ?? 0) < 45 {
                let tick = try run.advance()
                if letGo == nil {
                    if try lowest("risen") != nil { letGo = tick.seconds } else { held = try lowest("full") ?? held }
                } else if tick.seconds >= letGo! + 2 {
                    let risen = try #require(try lowest("risen"), "risen is not drawn 2 s after the let-go")
                    let full = try #require(held, "full was not drawn before the let-go")
                    #expect(full - risen >= 10, "2 s after the let-go at \(Moments.plain(letGo!)) s it is \(full - risen) rows over where he held it")
                    return
                }
            }
            Issue.record("no lantern was let go by 45 s (let go at \(letGo.map(Moments.plain) ?? "never"))")
        }
    }

    /// M2 (line 10) and the fix round's specks: the palm's crown is printed, and nothing of it stands alone in the sky.
    /// Its three books swing at 6 a second with 22, 18 and 14 drawings, so they meet in every way they can over the
    /// least common multiple of the three. Each book's drawings are drawn alone once, and every meeting of the period
    /// laid over each other back to front: in none is a pixel partly covered with no neighbour empty or whole (M2's
    /// rule), nor a whole pixel with at most one neighbour that is not sky (a speck, as a shade pixel left over from
    /// a slit between two fronds that has swung away).
    @Test func thePalmsCrownIsPrintedAndLeavesNoSpeck() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("noon", theme: Self.lagoon, doc: doc)
        let sway = try Self.layer(holding: "crown0", in: doc)
        // The crown's books and whatever the theme lays with them (their shade), in the layer's order.
        let ids = doc.layers[sway].items.map(\.id).filter { $0.hasPrefix("crown") }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            // A book plays its frames at 6 a second from the scene's start (a drawing played more than once is stored
            // once, and `play` lists them), so each is sampled half a frame into each of its frames in turn, from 20 s.
            let lengths = try ids.map { id -> Int in
                let item = try #require(doc.layers[sway].items.first { $0.id == id })
                let book = try #require(doc.sprites[item.sprite ?? id])
                return book.play?.count ?? book.frames.count
            }
            func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
            let period = lengths.reduce(1) { $0 / gcd($0, $1) * $1 }
            var box: PixelRect?
            var drawn: [String: [Int: String]] = [:], cache: [String: RGBAImage] = [:]
            for n in 0..<lengths.max()! {
                try run.advance(to: 20 + (Double(n) + 0.5) / 6)
                let items = try run.drawnItems(layer: sway)
                if box == nil {
                    // The boxes of all of them, in the window's pixels, as one.
                    let boxes = try ids.map { id -> PixelRect in
                        let state = try #require(items.first { $0.item == id }, "\(id) is not drawn")
                        let book = try #require(doc.sprites[state.source])
                        return PixelRect(x: state.x, y: state.y, w: book.width, h: book.height)
                    }
                    box = boxes.dropFirst().reduce(boxes[0]) { $0.union($1) }
                }
                for (id, length) in zip(ids, lengths) where n < length {
                    let index = try #require(items.firstIndex { $0.item == id }, "\(id) is not drawn")
                    let key = "\(id) \(items[index].frame)"
                    if cache[key] == nil { cache[key] = try run.itemPixels(layer: sway, item: index, region: box) }
                    drawn[id, default: [:]][n] = key
                }
            }
            let width = box!.w, height = box!.h
            var faded: [String] = [], specks: [String] = []
            // Each meeting of drawings once: a book in step with another meets nothing new.
            var met = Set<[String]>()
            for n in 0..<period {
                let keys = zip(ids, lengths).map { drawn[$0]![n % $1]! }
                guard met.insert(keys).inserted else { continue }
                var alpha = [Int](repeating: 0, count: width * height)
                for key in keys {
                    let image = cache[key]!
                    for i in 0..<(width * height) {
                        let a = Int(image.pixels[4 * i + 3])
                        alpha[i] = a + alpha[i] * (255 - a) / 255
                    }
                }
                func at(_ x: Int, _ y: Int) -> Int { x < 0 || y < 0 || x >= width || y >= height ? 0 : alpha[y * width + x] }
                for y in 0..<height {
                    for x in 0..<width where at(x, y) != 0 {
                        let around = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)].map { at(x + $0.0, y + $0.1) }
                        let place = "\(box!.x + x),\(box!.y + y) at drawing \(n)"
                        if at(x, y) != 255, !around.contains(where: { $0 == 0 || $0 == 255 }) { faded.append(place) }
                        if at(x, y) == 255, around.filter({ $0 != 0 }).count <= 1 { specks.append(place) }
                    }
                }
            }
            #expect(faded.isEmpty, "\(faded.count) pixels of the crown faded by alpha: \(faded.prefix(8))")
            #expect(specks.isEmpty, "\(specks.count) whole pixels of the crown alone in the sky: \(specks.prefix(8))")
        }
    }

    // MARK: The sandcastle

    /// R14: each part of the castle is a bucket of sand he carries there, and is not seen on the sand until he has
    /// emptied the bucket on it. Two runs of `build-3` in step, the theme's own and one in which three parts laid out
    /// draw as two (the item `castle3` draws `castle2`'s plate), compared over the castle's box. They are the same on
    /// every judged tick before the part is laid out, and on every tick after it while the tipping book is down on the
    /// castle (any drawing but its first and its last, the bucket upright in his hands, full and then empty): the
    /// bucket, or the sand tipped out of it, covers every pixel of the new part. Only the tick the part is laid out may
    /// differ (the engine lays it out as the tipping step begins, and that tick the book is on the carried bucket's
    /// pixels for the hand-over). Once the book is back upright, the bucket lifted off, they differ while he stands
    /// there.
    @Test func theNewestPartIsNotOnTheSandUntilHeEmptiesTheBucket() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("build-3", theme: Self.lagoon, doc: doc)
        let land = try Self.layer(holding: "castle3", in: doc)
        let tipping = try #require(doc.scripts["build"]?.steps.first { !$0.show.isEmpty }, "build shows nothing")
        let books = Set(tipping.show.filter { !$0.hasPrefix("castle") })
        let life = try Self.layer(holding: try #require(books.first, "the tipping step shows no bucket"), in: doc)
        let pose = try #require(tipping.pose?.rawValue)
        try Shot.withRenderer { renderer in
            let with = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let without = try StudioRun(file: Self.file, source: moment.source, renderer: renderer) { doc in
                guard let k = doc.layers[land].items.firstIndex(where: { $0.id == "castle3" }) else { return }
                doc.layers[land].items[k].plate = "castle2"
            }
            var box: PixelRect?
            var laid: Int?
            var revealed = false
            var judged = (before: 0, covered: 0, after: 0)
            var faults: [String] = []
            while (with.ticks.last?.seconds ?? 0) < 30 {
                let tick = try with.advance()
                try without.advance()
                guard let man = tick.scene.man else { continue }
                if box == nil, let item = with.items(layer: land).first(where: { $0.item == "castle2" }), let plate = doc.plates[item.source] {
                    box = PixelRect(x: item.x, y: item.y, w: plate.width, h: plate.height)
                }
                let there = man.script == "build" && man.pose == pose && man.laid == 3
                if laid == nil, there { laid = tick.tick }
                let book = with.items(layer: life).first { books.contains($0.item) }
                // Down is any drawing but the first (full in his hands) and the last (empty in his hands).
                let down = book.map { item in
                    let play = doc.sprites[item.source]?.play ?? []
                    return item.frame != (play.first ?? 0) && item.frame != (play.last ?? 0)
                } ?? false
                if laid != nil, tick.tick > laid!, !down { revealed = true }
                guard let box else { continue }
                let when = "\(Moments.plain(tick.seconds)) s"
                if laid == nil {
                    guard tick.tick % 4 == 0 else { continue }
                    judged.before += 1
                    if try with.frame(in: box) != without.frame(in: box) { faults.append("\(when): the new part is on the sand before he tips the bucket") }
                } else if tick.tick == laid! {
                    continue
                } else if !revealed {
                    judged.covered += 1
                    if try with.frame(in: box) != without.frame(in: box) { faults.append("\(when): the new part shows while the bucket is down on it") }
                } else if there {
                    judged.after += 1
                    if try with.frame(in: box) == without.frame(in: box) { faults.append("\(when): the new part is not on the sand once the bucket is lifted") }
                } else {
                    break
                }
            }
            #expect(laid != nil, "he never stood at the castle tipping the bucket")
            #expect(judged.before > 12 && judged.covered > 4 && judged.after > 4,
                "judged \(judged.before) ticks before, \(judged.covered) under the bucket and \(judged.after) after")
            #expect(faults.isEmpty, "\(faults.prefix(6))")
        }
    }

    /// R14 and "slottet stämmer med kontexten": with no script playing, the castle shows a part for each tenth laid
    /// out. The stills `castle-<n>` stand him a step back from it with n tenths laid; on their first tick, with the
    /// wash at the same drawing in both, each differs from the still of a tenth less inside the castle's box, and
    /// nowhere else.
    @Test func theCastleMatchesTheContextWhenNoScriptPlays() throws {
        let doc = try Shot.doc(Self.file)
        let land = try Self.layer(holding: "castle1", in: doc)
        try Shot.withRenderer { renderer in
            var last: Raster?
            for n in 0...10 {
                let moment = try Moments.resolve("castle-\(n)", theme: Self.lagoon, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                try run.advance(to: 0)
                let image = try run.frame()
                defer { last = image }
                guard n > 0, let last else { continue }
                let item = try #require(run.items(layer: land).first { $0.item == "castle\(n)" }, "castle\(n) is not shown at \(n) tenths")
                let plate = try #require(doc.plates[item.source])
                let box = PixelRect(x: item.x, y: item.y, w: plate.width, h: plate.height)
                var inside = 0
                var outside: [String] = []
                for y in 0..<image.height {
                    for x in 0..<image.width {
                        let i = 3 * (y * image.width + x)
                        guard image.rgb[i..<(i + 3)] != last.rgb[i..<(i + 3)] else { continue }
                        if x >= box.x, x < box.x + box.w, y >= box.y, y < box.y + box.h { inside += 1 } else { outside.append("\(x),\(y)") }
                    }
                }
                #expect(inside > 0, "at \(n) tenths the castle is as at \(n - 1)")
                #expect(outside.isEmpty, "at \(n) tenths the frame differs outside the castle's box \(box): \(outside.count) pixels, \(outside.prefix(6))")
            }
        }
    }

    /// R8 and the skis' way: the bucket changes hands on the same pixels. Through `build-3` (the wall, tipped from the
    /// castle's left) and `build-7` (the front right tower, from its right, facing left), its four hand-overs (he takes
    /// it from where it rests, `bucketRest` hidden; it tips, the part's tipping book shown on the carried bucket's
    /// pixels; he takes it back, the book hidden; he sets it back, `bucketRest` shown): over the bucket's box, every
    /// pixel his drawing leaves bare on the tick before and the tick of the hand-over is the same colour on both.
    @Test(arguments: ["build-3", "build-7"]) func theBucketChangesHandsOnTheSamePixels(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let land = try Self.layer(holding: "bucketRest", in: doc)
        let books = try Self.tippingBooks(doc)
        let life = try Self.layer(holding: try #require(books.first), in: doc)
        try Shot.withRenderer { renderer in
            let due = try Self.bucketHandOvers(moment, doc: doc, renderer: renderer)
            #expect(due.ticks.map(\.kind) == ["take", "tip", "back", "set"], "the hand-overs seen: \(due.ticks.map(\.kind))")
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            var faults: [String] = []
            for (tick, kind) in due.ticks {
                while run.ticks.count < tick { try run.advance() }
                let before = (man: run.ticks.last?.scene.man, frame: try run.frame(), life: try run.layerPixels(life))
                let now = try run.advance()
                let after = (man: now.scene.man, frame: try run.frame(), life: try run.layerPixels(life))
                let mine = (before.man.map(Self.painted) ?? [:]).merging(after.man.map(Self.painted) ?? [:]) { a, _ in a }
                let rect: PixelRect
                var only: (Int, Int) -> Bool = { _, _ in true }
                if kind == "take" || kind == "set" {
                    rect = due.rest
                } else {
                    // Where the tipping book paints on the tick it is shown, in its box: the carried bucket's pixels.
                    rect = due.book
                    let shown = kind == "tip" ? after.life : before.life
                    only = { x, y in shown.pixels[4 * (y * shown.width + x) + 3] > 0 }
                }
                var off: [String] = []
                for y in rect.y..<(rect.y + rect.h) {
                    for x in rect.x..<(rect.x + rect.w) where mine[[x, y]] == nil && only(x, y) {
                        let i = 3 * (y * after.frame.width + x)
                        if (0..<3).contains(where: { abs(Int(after.frame.rgb[i + $0]) - Int(before.frame.rgb[i + $0])) > 3 }) {
                            off.append("\(x),\(y)")
                        }
                    }
                }
                if !off.isEmpty { faults.append("\(Moments.plain(now.seconds)) s, \(kind): \(off.count) pixels change, \(off.prefix(12))") }
            }
            #expect(faults.isEmpty, "\(faults)")
        }
    }

    /// R8, "he never pops up on a spot, and neither does a thing": the bucket he tips out never leaves his reach. In
    /// `build-3` and `build-7`, on every tick from the tick the tipping book takes the bucket over to the tick he takes
    /// it back, the bucket's pixels in the book (those in the inks it shows on its first tick, the carried bucket's;
    /// not the sand tipped out of it) touch his drawing or come within 4 pixels of where his front hand was the tick
    /// before: it goes down on the castle at his hand, and is lifted there.
    @Test(arguments: ["build-3", "build-7"]) func theBucketGoesDownWithinHisReach(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let books = try Self.tippingBooks(doc)
        let life = try Self.layer(holding: try #require(books.first), in: doc)
        try Shot.withRenderer { renderer in
            let due = try Self.bucketHandOvers(moment, doc: doc, renderer: renderer)
            let tip = try #require(due.ticks.first { $0.kind == "tip" }?.tick), back = try #require(due.ticks.first { $0.kind == "back" }?.tick)
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            while run.ticks.count < tip { try run.advance() }
            var inks: Set<[UInt8]> = []
            var faults: [String] = []
            var judged = 0
            while run.ticks.count < back {
                let hand = run.ticks.last?.scene.man.flatMap(MountainHutMomentsTests.hand(of:))
                let now = try run.advance()
                let pixels = try run.layerPixels(life)
                let box = due.book
                var bucket: [(Int, Int)] = []
                for y in box.y..<(box.y + box.h) {
                    for x in box.x..<(box.x + box.w) {
                        let i = 4 * (y * pixels.width + x)
                        guard pixels.pixels[i + 3] > 0 else { continue }
                        let ink = Array(pixels.pixels[i..<(i + 3)])
                        if now.tick == tip { inks.insert(ink) }
                        if inks.contains(ink) { bucket.append((x, y)) }
                    }
                }
                guard now.tick > tip else { continue }
                judged += 1
                let him = now.scene.man.map(Self.painted) ?? [:]
                var touches = false
                var near = Double.infinity
                for (x, y) in bucket {
                    for dx in -1...1 { for dy in -1...1 where him[[x + dx, y + dy]] != nil { touches = true } }
                    if let hand {
                        let dx = abs(Double(x) + 0.5 - Double(hand.x)), dy = abs(Double(y) + 0.5 - Double(hand.y))
                        near = min(near, max(dx, dy))
                    }
                }
                if bucket.isEmpty || (!touches && near > 4) {
                    faults.append("\(Moments.plain(now.seconds)) s: the bucket is \(bucket.isEmpty ? "gone" : "\(near) from his hand")")
                }
            }
            #expect(judged > 8, "judged \(judged) ticks")
            #expect(faults.isEmpty, "\(faults.prefix(6))")
        }
    }

    /// R14, "each built from a bucket of sand he carries there" [judge 2, task 15, correction 1]: the bucket fills at
    /// the wash's edge and comes to the castle full. Through `build-3` and `build-7`, from his taking it up to his
    /// setting it back, the things he carries are, in turn: the empty bucket out to `fill`, the bucket filling and then
    /// full while he stands there, the full one to the castle until the tipping book takes it, and the empty one back.
    @Test(arguments: ["build-3", "build-7"]) func theBucketGoesOutEmptyAndComesToTheCastleFull(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let land = try Self.layer(holding: "bucketRest", in: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var held: [(thing: String, place: String?)] = []
            var taken = false
            while (run.ticks.last?.seconds ?? 0) < 40 {
                let tick = try run.advance()
                let resting = run.items(layer: land).contains { $0.item == "bucketRest" }
                if taken && resting { break }
                if !resting { taken = true }
                guard let thing = run.scene.directorOutput(view: 1)?.carried?.id else { continue }
                if held.last?.thing != thing { held.append((thing, tick.scene.man?.place)) }
            }
            let empty = { (thing: String) in thing.hasPrefix("bucket") && thing.dropFirst(6).allSatisfy(\.isNumber) }
            let kinds = held.map { empty($0.thing) ? "empty" : $0.thing }
            #expect(kinds == ["empty", "bucketFilling", "bucketFull", "empty"], "carried in turn: \(held.map(\.thing))")
            for (thing, place) in held where !empty(thing) {
                #expect(place == "fill", "\(thing) first carried at \(place ?? "no place"), not at the wash's edge")
            }
        }
    }

    /// R15, "en våg tar slottet": in `compact` (seven tenths, the castle whole) and `compact-mid-build` (the trip it
    /// waits for lays a fourth part), set beside a run in step of the doc without the castle's plates: on the tick the
    /// grill hides the castle every pixel the castle drew the tick before is under the wave, and from that tick on, as
    /// the wave draws back, the castle's box is as if no castle had stood. The two runs differ only by the castle's
    /// plates, so past the wave, to 10 s after the compaction ends, the director's own run is enough: on none of its
    /// ticks from the hiding on is a castle plate drawn. `compact-mid-build` drains under the same grill and wave as
    /// `compact`, so only `compact` sets the drained box beside the run without the castle; `compact-mid-build` holds
    /// the hiding tick and the director's run. What that gives up: the drained box there also caught what the tipping
    /// book or the bucket might leave in the castle's box after the wave (the part just laid), which the director's
    /// run, reading only the castle's own plates in `land`, does not see.
    @Test(arguments: ["compact", "compact-mid-build"]) func theWaveTakesTheCastle(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let land = try Self.layer(holding: "castle1", in: doc)
        let life = try Self.layer(holding: "wave", in: doc)
        let castles = Set(doc.layers[land].items.map(\.id).filter { $0.hasPrefix("castle") })
        try Shot.withRenderer { renderer in
            let due = try Self.waveTicks(moment, doc: doc, renderer: renderer)
            let hide = try #require(due.hide, "the grill never hid the castle")
            let ended = try #require(due.ended, "the compaction never ended")
            #expect(due.stood.isEmpty, "a castle plate is drawn again at \(due.stood.prefix(6)) after the wave took it")
            #expect(due.until >= ended + 10 * Int(StudioRun.perSecond), "the director's run stopped at tick \(due.until)")
            let drained = name == "compact"
            let length = Self.ticks(of: try #require(doc.sprites["wave"]))
            let until = drained ? hide + length : hide
            let with = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let without = drained
                ? try StudioRun(file: Self.file, source: moment.source, renderer: renderer) { doc in
                    doc.layers[land].items.removeAll { castles.contains($0.id) }
                }
                : nil
            var box: PixelRect?
            var drew: [Int] = []
            var judged = 0
            var faults: [String] = []
            while with.ticks.count <= until {
                let tick = try with.advance()
                try without?.advance()
                if box == nil, let item = with.items(layer: land).first(where: { castles.contains($0.item) }),
                    let plate = doc.plates[item.source]
                {
                    box = PixelRect(x: item.x, y: item.y, w: plate.width, h: plate.height)
                }
                guard let box else { continue }
                let when = "\(Moments.plain(tick.seconds)) s"
                if tick.tick == hide - 1 {
                    let items = try with.drawnItems(layer: land)
                    let k = try #require(items.firstIndex { castles.contains($0.item) }, "no castle the tick before the wave takes it")
                    let castle = try with.itemPixels(layer: land, item: k, region: box)
                    drew = (0..<(box.w * box.h)).filter { castle.pixels[4 * $0 + 3] > 0 }
                }
                if tick.tick == hide {
                    let items = try with.drawnItems(layer: life)
                    if let k = items.firstIndex(where: { $0.item == "wave" }) {
                        let wave = try with.itemPixels(layer: life, item: k, region: box)
                        let bare = drew.filter { wave.pixels[4 * $0 + 3] < 255 }
                        if !bare.isEmpty {
                            faults.append("\(when): \(bare.count) of the castle's \(drew.count) pixels are not under the wave as it goes, \(bare.prefix(6).map { "\(box.x + $0 % box.w),\(box.y + $0 / box.w)" })")
                        }
                    } else {
                        faults.append("\(when): the castle goes with no wave over it")
                    }
                }
                guard let without, tick.tick >= hide else { continue }
                judged += 1
                if try with.frame(in: box) != without.frame(in: box) { faults.append("\(when): the castle's box is not bare sand") }
            }
            #expect(!drew.isEmpty, "the castle drew nothing the tick before the wave took it")
            if drained { #expect(judged > 24, "judged \(judged) ticks") }
            #expect(faults.isEmpty, "\(faults.prefix(6))")
        }
    }

    /// R15, "den kommer och går som en våg": in `compact`, set beside a run in step of the doc without the wave, the
    /// frame is the same on the wave's first tick and on its last (its book out), and through its first and its last
    /// second the count of the wave's own painted pixels changes from tick to tick by no more than the widest row it
    /// draws then: it comes up and draws back a row of its front at a time, never all at once. The run without it
    /// goes on in step, and its frame is read only on those two ticks.
    /// And in `compact-cut-short`, whose compaction ends before the wave has drawn back, the wave is drawn on every
    /// tick until its book is out.
    @Test func theWaveComesAndGoesWithoutAPop() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("compact", theme: Self.lagoon, doc: doc)
        let short = try Moments.resolve("compact-cut-short", theme: Self.lagoon, doc: doc)
        let life = try Self.layer(holding: "wave", in: doc)
        let book = try #require(doc.sprites["wave"])
        let length = Self.ticks(of: book)
        try Shot.withRenderer { renderer in
            let cut = try Self.waveTicks(short, doc: doc, renderer: renderer)
            let cutFirst = try #require(cut.first, "the wave was never shown in compact-cut-short")
            let cutEnded = try #require(cut.ended)
            #expect(cutEnded < cutFirst + length - 1, "the compaction outlasts the wave, so nothing is cut short")
            #expect(cut.missing.isEmpty, "compact-cut-short: the wave is not drawn at \(cut.missing.prefix(6)) before its book is out")

            let due = try Self.waveTicks(moment, doc: doc, renderer: renderer, toTheEnd: false)
            let first = try #require(due.first, "the wave was never shown")
            let last = first + length - 1
            let second = Int(StudioRun.perSecond)
            let with = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let without = try StudioRun(file: Self.file, source: moment.source, renderer: renderer) { doc in
                doc.layers[life].items.removeAll { $0.id == "wave" }
            }
            var box: PixelRect?
            var counts: [Int: Int] = [:]
            var widest = 0
            var faults: [String] = []
            while with.ticks.count <= last {
                let tick = try with.advance()
                try without.advance()
                guard tick.tick >= first, tick.tick <= first + second || tick.tick >= last - second else { continue }
                let items = try with.drawnItems(layer: life)
                guard let k = items.firstIndex(where: { $0.item == "wave" }) else {
                    faults.append("\(Moments.plain(tick.seconds)) s: no wave")
                    continue
                }
                if box == nil { box = PixelRect(x: items[k].x, y: items[k].y, w: book.width, h: book.height) }
                guard let box else { continue }
                if tick.tick == first || tick.tick == last, try with.frame() != without.frame() {
                    faults.append("\(Moments.plain(tick.seconds)) s: the frame differs on the wave's \(tick.tick == first ? "first" : "last") tick")
                }
                let wave = try with.itemPixels(layer: life, item: k, region: box)
                for y in 0..<box.h {
                    widest = max(widest, (0..<box.w).filter { wave.pixels[4 * (y * box.w + $0) + 3] > 0 }.count)
                }
                counts[tick.tick] = (0..<(box.w * box.h)).filter { wave.pixels[4 * $0 + 3] > 0 }.count
            }
            #expect(widest > 0, "the wave drew nothing")
            for tick in counts.keys.sorted() {
                guard let before = counts[tick - 1], let now = counts[tick], abs(now - before) > widest else { continue }
                faults.append("tick \(tick): \(abs(now - before)) pixels change at once (\(before) to \(now)), more than a row of \(widest)")
            }
            #expect(counts.count > 2 * second, "judged \(counts.count) ticks")
            #expect(faults.isEmpty, "\(faults.prefix(6))")
        }
    }

    /// A creature of the theme's own: an event of its own, which names its moment (`<kind>` at 960 × 600, forcing it
    /// once); the moments its keeping right of the text is judged in (that one and one at full screen); the items it
    /// draws, all in one layer; the most pixels a
    /// row of its drawing paints, which is all that may come or go from one tick to the next as it comes and goes;
    /// and what it comes out of and goes back into, a plate's ink, whose pixels its first and last drawing lie on
    /// (nil when nothing it changes may show on those drawings).
    struct Creature {
        var event: String
        var moments: [String]
        var items: [String]
        var row: Int
        var rim: (plate: String, ink: Int)?
    }

    /// The crab comes up out of the shallows at the near beach, the `lagoon` plate's band at its edge (`w4`), and goes
    /// back into them.
    /// The turtle's head rises out of the channel's deep water, the `lagoon` plate's third ink (`w2`), and its last
    /// ring thins out on it; it is judged at full screen at dusk. The shoal is light, not an animal out of a rim: it
    /// brightens from a speck and dies away speck by speck, so its first and its last drawing are a few specks of
    /// sea-fire on the channel's deep water, `w2` too, and what may come or go at once is a column of its trail, the
    /// book's seven rows.
    static let creatures: [Creature] = [
        Creature(event: "crab", moments: ["crab", "crab-full"], items: ["crab"], row: 15, rim: ("lagoon", 5)),
        Creature(event: "turtle", moments: ["turtle", "turtle-dusk"], items: ["turtle"], row: 27, rim: ("lagoon", 3)),
        Creature(event: "shoal", moments: ["shoal", "shoal-full"], items: ["shoal"], row: 7, rim: ("lagoon", 3)),
    ]

    /// The one layer that holds every item of a creature.
    static func layer(of creature: Creature, in doc: SceneDoc) throws -> Int {
        let layers = Set(try creature.items.map { try layer(holding: $0, in: doc) })
        #expect(layers.count == 1, "\(creature.event)'s items lie in \(layers.count) layers")
        return try #require(layers.min())
    }

    /// The ticks of a creature's event in a run of the director alone: from the tick its items are first up to the
    /// event's end by its schedule, and the last tick one of them is up.
    static func eventTicks(_ creature: Creature, _ moment: ResolvedMoment, doc: SceneDoc, renderer: SceneRenderer, size: (width: Int, height: Int)? = nil,
                           each: (StudioRun, TickState, [ItemState]) throws -> Void = { _, _, _ in }) throws -> (first: Int, last: Int) {
        let layer = try layer(of: creature, in: doc)
        let length = try #require(doc.schedules.first { $0.kind == creature.event }?.seconds, "no schedule \(creature.event)")
        let run = try StudioRun(file: file, source: moment.source, size: size, renderer: renderer, draws: false)
        var first: Int?, last: Int?
        while (run.ticks.last?.seconds ?? 0) < 120 {
            let tick = try run.advance()
            if let first, tick.tick > first + Int(length * StudioRun.perSecond) + 1 { break }
            let up = run.items(layer: layer).filter { creature.items.contains($0.item) }
            if up.isEmpty { continue }
            if first == nil { first = tick.tick }
            last = tick.tick
            try each(run, tick, up)
        }
        return (try #require(first, "\(moment.moment.name): \(creature.event) never came"), last!)
    }

    /// R1 and the spec's "Ingen av dem går in under texten": each creature keeps to the strip right of the text. Through
    /// its event, at 960 × 600 and at full screen, on every fourth tick the box of each of its items that is up lies
    /// wholly right of the text's edge. Only the director runs; the boxes are the items' books' own.
    @Test func theCreaturesKeepRightOfTheText() throws {
        let doc = try Shot.doc(Self.file)
        try Shot.withRenderer { renderer in
            for creature in Self.creatures {
                for name in creature.moments {
                    let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
                    var judged = 0
                    var faults: [String] = []
                    var start: Int?
                    _ = try Self.eventTicks(creature, moment, doc: doc, renderer: renderer) { run, tick, up in
                        let edge = try #require(
                            StudioRun.textRight(width: run.width, height: run.height, given: moment.moment.textRight),
                            "\(name) has no text edge")
                        if start == nil { start = tick.tick }
                        guard let start, (tick.tick - start) % 4 == 0 else { return }
                        judged += 1
                        for item in up {
                            let book = try #require(doc.sprites[item.source])
                            if Double(item.x) < edge {
                                faults.append("\(Moments.plain(tick.seconds)) s: \(item.item)'s box \(item.x),\(item.y) \(book.width) × \(book.height) begins left of the text's edge at \(Moments.plain(edge))")
                            }
                        }
                    }
                    #expect(judged > 10, "\(name): judged \(judged) ticks")
                    #expect(faults.isEmpty, "\(name): \(faults.prefix(6))")
                }
            }
        }
    }

    /// R8, "he never appears on a spot, and neither does a lantern", for the creatures: each comes and goes by its
    /// drawing and never shows or goes on one tick in the open. In its moment at 960 × 600, its items paint nothing on
    /// the event's first tick and on its last, and something halfway; through its first and its last second the count
    /// of pixels they paint changes from tick to tick by no more than a row of its drawing; and on the first tick and
    /// the last that it paints anything, every pixel it paints lies on what it comes out of (the plate that holds
    /// that ink, drawn alone, is not the same there in a second run in step without the ink): it is first and last
    /// seen coming out of what it lives in, not as a speck on dry sand.
    @Test func theCreaturesComeAndGoWithoutAPop() throws {
        let doc = try Shot.doc(Self.file)
        let second = Int(StudioRun.perSecond)
        try Shot.withRenderer { renderer in
            for creature in Self.creatures {
                let moment = try Moments.resolve(creature.event, theme: Self.lagoon, doc: doc)
                let layer = try Self.layer(of: creature, in: doc)
                let (first, last) = try Self.eventTicks(creature, moment, doc: doc, renderer: renderer)
                let middle = (first + last) / 2
                let ends = Set(first...(first + second)).union((last - second)...last)
                let with = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                let bare = try creature.rim.map { rim in
                    try StudioRun(file: Self.file, source: moment.source, renderer: renderer) { doc in
                        doc.plates[rim.plate]?.shapes.removeAll { $0.ink == rim.ink }
                    }
                }
                // The items that show the rim's plate, by their layer.
                let rims: [(layer: Int, id: String)] = creature.rim.map { rim in
                    doc.layers.indices.flatMap { l in doc.layers[l].items.filter { $0.plate == rim.plate }.map { (l, $0.id) } }
                } ?? []
                if creature.rim != nil { #expect(!rims.isEmpty, "\(creature.event): no item shows its rim's plate") }
                // Whether the rim's plate, drawn alone, is not the same in the two runs at a pixel of a box.
                let onRim = { (box: PixelRect) throws -> (Int) -> Bool in
                    guard let bare else { return { _ in false } }
                    var masks: [(RGBAImage, RGBAImage)] = []
                    for rim in rims {
                        let a = try with.drawnItems(layer: rim.layer).firstIndex { $0.item == rim.id }
                        let b = try bare.drawnItems(layer: rim.layer).firstIndex { $0.item == rim.id }
                        guard let a, let b else { continue }
                        masks.append((try with.itemPixels(layer: rim.layer, item: a, region: box),
                                      try bare.itemPixels(layer: rim.layer, item: b, region: box)))
                    }
                    return { i in masks.contains { m in (0..<4).contains { abs(Int(m.0.pixels[4 * i + $0]) - Int(m.1.pixels[4 * i + $0])) > AlarmChecks.channel } } }
                }
                var counts: [Int: Int] = [:]
                // Per tick it draws anything in its first or last second, the pixels it paints off what it comes out of.
                var open: [(tick: Int, pixels: [String])] = []
                var faults: [String] = []
                while with.ticks.count <= last {
                    let tick = try with.advance()
                    try bare?.advance()
                    guard ends.contains(tick.tick) || tick.tick == middle else { continue }
                    let items = try with.drawnItems(layer: layer)
                    var count = 0, drew = false
                    var off: [String] = []
                    for (k, item) in items.enumerated() where creature.items.contains(item.item) {
                        let book = try #require(doc.sprites[item.source])
                        let box = PixelRect(x: item.x, y: item.y, w: book.width, h: book.height)
                        let drawn = try with.itemPixels(layer: layer, item: k, region: box)
                        let painted = (0..<(drawn.width * drawn.height)).filter { drawn.pixels[4 * $0 + 3] > 0 }
                        count += painted.count
                        guard ends.contains(tick.tick), !painted.isEmpty else { continue }
                        drew = true
                        let rim = try onRim(box)
                        off += painted.filter { !rim($0) }.map { "\(box.x + $0 % drawn.width),\(box.y + $0 / drawn.width)" }
                    }
                    counts[tick.tick] = count
                    if drew { open.append((tick.tick, off)) }
                }
                let when = { (tick: Int) in "\(Moments.plain(Double(tick) / StudioRun.perSecond)) s" }
                for tick in [first, last] where counts[tick] != 0 {
                    faults.append("\(when(tick)): \(counts[tick] ?? -1) pixels painted on the event's \(tick == first ? "first" : "last") tick")
                }
                if counts[middle] == 0 { faults.append("\(when(middle)): nothing painted halfway through the event") }
                for tick in counts.keys.sorted() where tick != middle {
                    guard let before = counts[tick - 1], let now = counts[tick], abs(now - before) > creature.row else { continue }
                    faults.append("\(when(tick)): \(abs(now - before)) pixels change at once (\(before) to \(now)), more than a row of \(creature.row)")
                }
                let seen = try #require(open.first, "\(creature.event) drew nothing in its first or last second")
                for (tick, pixels) in [seen, open.last!] where !pixels.isEmpty {
                    faults.append("\(when(tick)): its \(tick == seen.tick ? "first" : "last") drawing shows \(pixels.count) pixels in the open, \(pixels.prefix(4))")
                }
                #expect(faults.isEmpty, "\(creature.event): \(faults.prefix(6))")
            }
        }
    }

    /// From a run of the director alone: the tick the grill hides the castle, the wave's first tick, the ticks before
    /// its book is out that it is not shown, the tick the moment's compaction ends, and the ticks from the hiding on
    /// that a castle plate is drawn. With `toTheEnd` it runs to 10 s past the compaction's end (`until`, its last
    /// tick); without it, it stops once the book is out.
    static func waveTicks(_ moment: ResolvedMoment, doc: SceneDoc, renderer: SceneRenderer, toTheEnd: Bool = true) throws
        -> (hide: Int?, first: Int?, missing: [Int], ended: Int?, stood: [Int], until: Int) {
        let land = try layer(holding: "castle1", in: doc), life = try layer(holding: "wave", in: doc)
        let length = ticks(of: try #require(doc.sprites["wave"]))
        let off = try #require(moment.moment.steps?.firstIndex { $0.do == "compact off" }, "\(moment.moment.name) never ends its compaction")
        let run = try StudioRun(file: file, source: moment.source, renderer: renderer, draws: false)
        var hide: Int?, first: Int?, ended: Int?
        var missing: [Int] = [], standing: [Int] = []
        var stood = false
        let tail = 10 * Int(StudioRun.perSecond)
        while (run.ticks.last?.seconds ?? 0) < 120 {
            let tick = try run.advance()
            if ended == nil, run.appliedAt[off] != nil { ended = tick.tick }
            let castle = run.items(layer: land).contains { $0.item.hasPrefix("castle") }
            if hide == nil, stood, !castle, tick.scene.man?.script == "grill" { hide = tick.tick }
            stood = castle
            if hide != nil, castle { standing.append(tick.tick) }
            let wave = run.items(layer: life).contains { $0.item == "wave" }
            if first == nil, wave { first = tick.tick }
            if let first, !wave, tick.tick < first + length { missing.append(tick.tick) }
            if let first, hide != nil, tick.tick >= first + length, !toTheEnd || ended.map({ tick.tick >= $0 + tail }) == true { break }
        }
        return (hide, first, missing, ended, standing, run.ticks.count - 1)
    }

    /// The moments in which Claude asks while he carries the bundle or the bucket, and he sets it down and fetches it
    /// after: the bucket empty, filling and full, the bundle, the question again before and after he has the bucket
    /// back, and the question standing a minute with the bucket down.
    static let carrying = [
        "asked-with-the-bucket", "asked-filling-the-bucket", "asked-with-the-full-bucket", "asked-with-the-bundle",
        "asked-again-before-the-bucket", "asked-again-with-the-bucket", "asked-with-the-bucket-waiting",
    ]

    /// Pass 2, "saken är i varje tick i hans händer eller på marken, tills den står på sin plats", and never in two
    /// places. Over each moment's watch, on every tick he is in sight: the bucket is in exactly one of its place
    /// (`bucketRest` drawn), his hands, the ground where he set it down and a tipping book on the castle; the bundle,
    /// from the tick it first shows in his arms until the tick his arms let it go at `stockDown`, is in exactly one of
    /// his hands and the ground (the basket always shows a bundle of its own, so it is not a place here).
    @Test(arguments: carrying) func theThingIsInOnePlaceOnEveryTick(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let watch = try #require(moment.moment.watch, "\(name) has no watch")
        let land = try Self.layer(holding: "bucketRest", in: doc)
        let books = Set(try Self.tippingBooks(doc))
        let life = try Self.layer(holding: try #require(books.first), in: doc)
        let bucket = { (thing: String?) in thing.map { $0.hasPrefix("bucket") } ?? false }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var faults: [String] = []
            var judged = 0, down = 0
            var bundle: (began: Bool, laid: Bool) = (false, false)
            while (run.ticks.last?.seconds ?? 0) < watch.to {
                let tick = try run.advance()
                guard tick.seconds >= watch.from, let man = tick.scene.man, !man.hidden else { continue }
                judged += 1
                let at = "\(Moments.plain(tick.seconds)) s"
                let places = [
                    ("its place", run.items(layer: land).contains { $0.item == "bucketRest" }),
                    ("his hands", bucket(man.carries)),
                    ("the ground", bucket(man.down?.thing)),
                    ("a tipping book", run.items(layer: life).contains { books.contains($0.item) }),
                ].filter(\.1).map(\.0)
                if bucket(man.down?.thing) { down += 1 }
                if places.count != 1 { faults.append("\(at): the bucket is in \(places.isEmpty ? "no place" : places.joined(separator: " and "))") }
                if man.carries == "bundle" { bundle.began = true }
                guard bundle.began, !bundle.laid else { continue }
                let held = [("his hands", man.carries == "bundle"), ("the ground", man.down?.thing == "bundle")].filter(\.1).map(\.0)
                if held.isEmpty && man.place == "stockDown" { bundle.laid = true; continue }
                if held.count != 1 { faults.append("\(at): the bundle is in \(held.isEmpty ? "no place" : held.joined(separator: " and "))") }
            }
            #expect(judged > 24 * 20, "\(name): judged \(judged) ticks")
            #expect(faults.isEmpty, "\(name): \(faults.prefix(8))")
            if name.contains("bundle") {
                #expect(bundle.began && bundle.laid, "\(name): the bundle was \(bundle.began ? "never laid at stockDown" : "never in his arms")")
            } else {
                #expect(down > 24, "\(name): the bucket stood on the ground \(down) ticks")
            }
        }
    }

    /// Pass 2, "`measure --contact` prövar att en nedställd sak står på något", and "he never pops up on a spot, and
    /// neither does a thing": over the same moments, the contact measures find nothing of the bucket's or the
    /// bundle's: no showing of its place, its tipping books or the thing he set down that pops in the open, and nothing
    /// of it standing on nothing. The thing set down is judged on its first tick down, and judged there at all. It
    /// judges pops and what stands over nothing drawn: the sand is an item under the whole beach, so a thing hovering
    /// a few rows over it still rests here; its height is the engine's (`downBox`) and its own tests'.
    @Test(arguments: carrying) func theSetDownAndThePickUpShowNoFault(_ name: String) throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.lagoon, doc: doc)
        let books = Set(try Self.tippingBooks(doc).map { "item:\($0)" })
        let things = books.union(["item:bucketRest", "item:stock"])
        let report = try Shot.withRenderer { renderer in
            try MotionMeasures.report(moment: moment, file: Self.file, options: MeasureOptions(contact: true), renderer: renderer)
        }
        let contact = try #require(report.contact)
        let mine = { (subject: String) in
            subject.hasPrefix("down:") || things.contains(String(subject.prefix { $0 != "#" }))
        }
        let found = report.findings.filter { ["item-pop", "unsupported"].contains($0.kind) && mine($0.subject) }
        #expect(found.isEmpty, "\(name): \(found.map { "\($0.kind) \($0.subject) at \(Moments.plain($0.seconds ?? -1)) s: \($0.detail)" })")
        let rests = contact.rests.filter { $0.subject.hasPrefix("down:") }
        #expect(!rests.isEmpty, "\(name): no thing set down was judged")
        for rest in rests { #expect(rest.rested, "\(name): \(rest.subject) at \(Moments.plain(rest.seconds)) s stands on nothing") }
    }

    /// The ticks a held book takes to play its frames once.
    static func ticks(of book: Flipbook) -> Int {
        Int((Double(book.frameCount) * StudioRun.perSecond / book.fps).rounded(.up))
    }

    /// The tipping books the build script's tipping step shows.
    static func tippingBooks(_ doc: SceneDoc) throws -> [String] {
        let tipping = try #require(doc.scripts["build"]?.steps.first { !$0.show.isEmpty }, "build shows nothing")
        let books = tipping.show.filter { !$0.hasPrefix("castle") }
        _ = try #require(books.first, "the tipping step shows no bucket")
        return books
    }

    /// The ticks of the bucket's four hand-overs in `moment`, from the director's items alone (take: `bucketRest`
    /// hidden; tip: a tipping book shown; back: hidden; set: `bucketRest` shown), with the box of the bucket at rest
    /// and of the tipping book that was shown.
    static func bucketHandOvers(_ moment: ResolvedMoment, doc: SceneDoc, renderer: SceneRenderer) throws
        -> (ticks: [(tick: Int, kind: String)], rest: PixelRect, book: PixelRect) {
        let land = try layer(holding: "bucketRest", in: doc)
        let books = Set(try tippingBooks(doc))
        let life = try layer(holding: books.first!, in: doc)
        var due: [(tick: Int, kind: String)] = []
        var rest: PixelRect?, book: PixelRect?
        let run = try StudioRun(file: file, source: moment.source, renderer: renderer, draws: false)
        var last: (rest: Bool, tip: Bool)?
        while (run.ticks.last?.seconds ?? 0) < 40, due.count < 4 {
            let tick = try run.advance()
            let resting = run.items(layer: land).first { $0.item == "bucketRest" }
            if rest == nil, let resting, let plate = doc.plates[resting.source] {
                rest = PixelRect(x: resting.x, y: resting.y, w: plate.width, h: plate.height)
            }
            let tipping = run.items(layer: life).first { books.contains($0.item) }
            if book == nil, let tipping, let sprite = doc.sprites[tipping.source] {
                book = PixelRect(x: tipping.x, y: tipping.y, w: sprite.width, h: sprite.height)
            }
            let now = (rest: resting != nil, tip: tipping != nil)
            defer { last = now }
            guard let last else { continue }
            if last.rest, !now.rest { due.append((tick.tick, "take")) }
            if !last.tip, now.tip { due.append((tick.tick, "tip")) }
            if last.tip, !now.tip { due.append((tick.tick, "back")) }
            if !last.rest, now.rest { due.append((tick.tick, "set")) }
        }
        return (due, try #require(rest, "bucketRest was never shown"), try #require(book, "no tipping book was shown"))
    }

    /// The layer that holds the item `id`.
    static func layer(holding id: String, in doc: SceneDoc) throws -> Int {
        try #require(doc.layers.firstIndex { $0.items.contains { $0.id == id } }, "no layer holds \(id)")
    }

    /// The pixels of the window his drawing paints on a tick, with the ink.
    static func painted(_ man: ManState) -> [[Int]: UInt8] { MountainHutMomentsTests.painted(man) }

    /// Lagoon's look is locked by its references, as Lighthouse's, Deepwood's, Mountain Hut's and Sea Railway's are: a change
    /// that alters how it looks fails here until they are recorded again on purpose. They hold what no atom sees: the
    /// day, the dusk and the evening with the window and the palm's lantern lit, the night asleep, a lantern held as
    /// one rises in the night, done's white lantern, the lantern standing lit in a still window, the rain's splashes on
    /// the thatch, the tread and the boulders, him in the hammock, the castle at seven tenths and the wave over it.
    @Test func lagoonLooksAsRecorded() throws {
        let results = try Reference.check(theme: Self.lagoon)
        #expect(results.map(\.name) == [
            "ref-noon", "ref-dusk", "ref-evening", "ref-night-asleep", "ref-night-asking", "ref-done",
            "ref-still-asking", "ref-rain", "ref-hammock", "ref-castle-7", "ref-wave",
        ])
        for result in results {
            #expect(result.passes, "\(result.line)")
        }
    }
}
