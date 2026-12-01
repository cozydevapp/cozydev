import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Sea Railway's own moments: his round at the rod and on the bench in two halves, his fishing (the cast, the bite, the
/// fish reeled in and let go, the rod leaning on the lamp's post while he is away), the door he goes in and out of once
/// a round, the shelter in rain and storm, his sleep and his evening on the bench, his tea, and the lamp when Claude
/// asks, each run as the app would draw it; and the train, which comes in from the right edge, stands at the deck while
/// he waves, and goes on to the left fading toward the text's edge.
@Suite struct SeaRailwayMomentsTests {
    static let seaRailway = repo.appendingPathComponent("Themes/sea-railway")
    static let file = seaRailway.appendingPathComponent("sea-railway.scene.json")   // the committed bake, so nothing is written

    /// Every test reads the committed scene file, so the suite first holds it to be the bake of the sources as they
    /// are: a stale one fails each test with that one line.
    init() throws { _ = try shipped("sea-railway") }

    /// Every moment the theme has is well formed, and every expectation that can fail holds. The moments staged at a
    /// place, and `noon`, `night` and `asked` at a set hour, have nothing that could fail and are only looked at. The
    /// train's own moments that promise what is drawn (`train`, `train-dusk`, `train-full`, `train-no-strip`) are
    /// held by `check` and by the train's tests below, which draw its visit once. The weather's `drizzle`, `thunder`
    /// and `storm` (whose timetable train does not come), `dawn` and the still window's `still` are held by `check`.
    /// The goods' `load-3` is drawn by its own test below and the tenths' stills are shot there; `tenth-at-night` and
    /// `nine-trips` (330 s, a trip a tenth) are held by `check`, and so are `compact` and `compact-mid-load`, whose
    /// runs the compaction's tests below draw. The carrying's moments are judged here and played by their tests below.
    /// The evening's `sunset`, `night-asking` and `night-done` are held by `check` too; `asleep` and `dusk-reading`
    /// here hold the house dark while he sleeps and lit in the evening, and the lamp's test below draws `night-asking`.
    /// The sending's three hold that a swarm as he fishes has him set the rod by, make the gesture and cast again with
    /// the rod in one place throughout, that one as he holds up a fish leaves him to his catch, and that a question
    /// in the middle of it takes him to the lamp.
    @Test func seaRailwaysMomentsHold() throws {
        let doc = try Shot.doc(Self.file)
        let moments = try Moments.load(theme: Self.seaRailway)
        let judged = [
            "dusk", "round-a", "round-b", "asked-at-the-rod", "asked-on-the-bench", "rain", "storm",
            "asleep", "tea", "dusk-reading", "in-and-out", "asked-at-the-door",
            "cast", "bite", "reel-with-a-fish", "away-from-the-rod", "asking-mid-cast", "asking-mid-reel",
            "train-as-he-fishes", "asking-as-the-train-stands", "tenth-as-he-waves",
            "carry-one", "lead-bicycle", "two-tenths-close", "compact-mid-carry", "asking-carrying", "train-during-reel",
            "compact-cut-short", "asking-leading",
            "send-as-he-fishes", "send-as-he-holds-the-fish", "asked-as-he-sends",
        ]
        let names = Set(moments.map(\.name))
        for name in judged { #expect(names.contains(name), "\(name) is missing") }
        let taken = Set(try Moments.all(theme: Self.seaRailway, doc: doc).filter { $0.origin != .theme }.map(\.moment.name))
        try Shot.withRenderer { renderer in
            for moment in moments {
                #expect(Moments.problems(moment, doc: doc, taken: taken).isEmpty, "\(moment.name)")
            }
            for name in judged {
                guard let moment = moments.first(where: { $0.name == name }) else { continue }
                #expect(!(moment.expect ?? []).isEmpty, "\(name) expects nothing")
                let judged = try Expectations.check(moment, file: Self.file, renderer: renderer)
                #expect(judged.gaveUp.isEmpty, "\(name)")
                for result in judged.results { #expect(result.holds, "\(name): \(result.detail)") }
            }
        }
    }

    /// Places count from the right edge, so his round, the alarm from the bench and the shelter in rain hold in a
    /// narrow window and at full screen as they do at 960 × 600. A moment's `sizes` is judged only at its first, so
    /// this judges every one.
    @Test func seaRailwayHoldsAtEverySize() throws {
        let moments = try Moments.load(theme: Self.seaRailway)
        let sizes: [(width: Int, height: Int)] = [(960, 600), ShotOptions.fullSize, (640, 400)]
        try Shot.withRenderer { renderer in
            for name in ["round-a", "asked-on-the-bench", "rain"] {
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

    /// He goes in at the house's door and comes out again once a round, through the door and not round it on foot:
    /// he is out of sight once, inside, and `measure` finds no man appearing on a spot and no jump on the way in,
    /// the way out, or the walks on either side.
    @Test func seaRailwaysWayInAndOutShowsNoFault() throws {
        let doc = try Shot.doc(Self.file)
        let faults: Set<String> = ["appears", "jump"]
        try Shot.withRenderer { renderer in
            let moment = try Moments.resolve("in-and-out", theme: Self.seaRailway, doc: doc)
            let report = try MotionMeasures.report(
                moment: moment, file: Self.file, options: MeasureOptions(), renderer: renderer)
            let found = report.findings.filter { faults.contains($0.kind) }
            #expect(found.isEmpty, "\(found.map { "\($0.kind) at \($0.seconds ?? -1) s: \($0.detail)" })")
            // He goes through the door, not round it on foot: out of sight once, between standing at `door` and
            // coming out at `doorstep`, for less than the door edge's seconds. A walk round would hide him never.
            #expect(report.hidden.count == 1, "out of sight \(report.hidden.map { "\($0.from)–\($0.to) s" }), not once")
            for span in report.hidden {
                #expect(span.from > 172 && span.to < 193 && span.to - span.from < 6, "out of sight \(span.from)–\(span.to) s")
            }
            let judged = try Expectations.check(moment.moment, file: Self.file, renderer: renderer)
            for result in judged.results { #expect(result.holds, "in-and-out: \(result.detail)") }
        }
    }

    // MARK: The goods

    /// R16: each thing is set down on the deck by him. Two runs of `load-3` in step, the theme's own and one in which
    /// three things laid out draw as two (the plate `goods3`'s item draws `goods2`'s plate), compared over the crate's
    /// box every fourth tick: the box is the same in both (the deck shows the two churns) on every tick until he stands
    /// at the crate's set-down place setting it down, and differs from that tick on while he stands there. The man is
    /// the same in both runs, so nothing of him passing over the pile counts.
    @Test func theNewestGoodsAreNotOnTheDeckUntilHeSetsThemDown() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("load-3", theme: Self.seaRailway, doc: doc)
        let land = try #require(doc.layers.firstIndex { $0.name == "land" })
        let crate = try #require(doc.carried.values.first { $0.when == StateCondition(all: ["laid:2"]) })
        let place = try #require(crate.setDown, "the crate has no set-down place")
        try Shot.withRenderer { renderer in
            let with = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let without = try StudioRun(file: Self.file, source: moment.source, renderer: renderer) { doc in
                guard let k = doc.layers[land].items.firstIndex(where: { $0.id == "goods3" }) else { return }
                doc.layers[land].items[k].plate = "goods2"
            }
            let spot = try #require(with.placeSpots[place])
            let setting = try #require(doc.scripts["load"]?.steps.first { !$0.show.isEmpty }?.pose?.rawValue)
            // The crate's box: where the carried crate's plate stands as he sets it down, his stand's hand less the
            // grip, the plate's whole box.
            let plate = try #require(doc.plates[crate.plate])
            let hand = ManHold.hand[ManHold.stand]
            let box = PixelRect(
                x: spot.x + hand.x - crate.grip[0] - 2, y: spot.feetRow - (ManSprites.pointSize.height - 1) + hand.y - crate.grip[1] - 2,
                w: plate.width + 4, h: plate.height + 4)
            var setDown: Double?
            var judged = (before: 0, after: 0)
            var faults: [String] = []
            while (with.ticks.last?.seconds ?? 0) < 70 {
                let tick = try with.advance()
                try without.advance()
                guard let man = tick.scene.man else { continue }
                let there = man.x == spot.x && man.feetRow == spot.feetRow && man.pose == setting && man.laid == 3
                if setDown == nil, there { setDown = tick.seconds }
                guard tick.tick % 4 == 0 || there else { continue }
                let same = try with.frame(in: box) == without.frame(in: box)
                if setDown == nil {
                    judged.before += 1
                    if !same { faults.append("\(Moments.plain(tick.seconds)) s: the crate is on the deck before he sets it down") }
                } else if there {
                    judged.after += 1
                    if same { faults.append("\(Moments.plain(tick.seconds)) s: the crate is not on the deck as he sets it down") }
                }
                if setDown != nil, tick.seconds > setDown! + 2 { break }
            }
            #expect(setDown != nil, "he never stood at the crate's place setting it down")
            #expect(judged.before > 24 && judged.after > 4, "judged \(judged.before) ticks before and \(judged.after) after")
            #expect(faults.isEmpty, "\(faults.prefix(5))")
        }
    }

    /// R16 and the spec's "godset stämmer alltid med kontexten": when no script plays, the deck shows one thing for
    /// each tenth laid out. The tenths' stills shot as `shot --signals fish=<n> --time 0` shoots them, where what the
    /// context held when he first saw it is laid out at once (ten tenths too, which no moment can send): the plate
    /// `goods<n>` is shown, and each frame differs from the frame of a tenth less only inside that plate's box and in
    /// no more than the n-th thing's own size (its carried plate, the thing he carries out at n − 1 laid).
    @Test func theGoodsMatchTheContextWhenNoScriptPlays() throws {
        let doc = try Shot.doc(Self.file)
        let land = try #require(doc.layers.firstIndex { $0.name == "land" })
        try Shot.withRenderer { renderer in
            var last: RGBAImage?
            for n in 0...10 {
                let options = try ShotOptions.parse(["--signals", "fish=\(n)", "--time", "0"])
                let run = try ShotRun(file: Self.file, options: options, renderer: renderer)
                let image = run.render(at: 0, still: false)
                defer { last = image }
                guard n > 0, let last else { continue }
                let shown = run.scene.itemStates(layer: land, frame: run.frame(at: 0))
                let item = try #require(shown.first { $0.item == "goods\(n)" }, "goods\(n) is not shown at \(n) tenths")
                let plate = try #require(doc.plates[item.source])
                let box = PixelRect(x: item.x, y: item.y, w: plate.width, h: plate.height)
                let thing = try #require(
                    doc.carried.values.first { $0.when == StateCondition(all: ["laid:\(n - 1)"]) }.flatMap { doc.plates[$0.plate] },
                    "no thing is carried out at \(n - 1) laid")
                var changed: (x0: Int, y0: Int, x1: Int, y1: Int)?
                var outside: [String] = []
                for y in 0..<image.height {
                    for x in 0..<image.width {
                        let i = 4 * (y * image.width + x)
                        guard image.pixels[i..<(i + 4)] != last.pixels[i..<(i + 4)] else { continue }
                        guard x >= box.x, x < box.maxX, y >= box.y, y < box.maxY else { outside.append("\(x),\(y)"); continue }
                        changed = changed.map { (min($0.x0, x), min($0.y0, y), max($0.x1, x), max($0.y1, y)) } ?? (x, y, x, y)
                    }
                }
                let size = try #require(changed.map { (w: $0.x1 - $0.x0 + 1, h: $0.y1 - $0.y0 + 1) }, "at \(n) tenths nothing new stands on the deck")
                #expect(size.w <= thing.width && size.h <= thing.height,
                    "at \(n) tenths the deck changed over \(size.w) × \(size.h), more than the thing's \(thing.width) × \(thing.height)")
                #expect(outside.isEmpty, "at \(n) tenths the frame differs outside goods\(n)'s box \(box): \(outside.count) pixels, \(outside.prefix(6))")
            }
        }
    }

    // MARK: What a script shows, carried out

    /// The theme's moment `name` played without drawing, the scene's doc changed by `change` first, every tick to
    /// `end` s: `each` sees the run and the tick.
    static func play(
        _ name: String, to end: Double, renderer: SceneRenderer, change: ((inout SceneDoc) -> Void)? = nil,
        each: (StudioRun, TickState) throws -> Void
    ) throws {
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve(name, theme: seaRailway, doc: doc)
        let run = try StudioRun(file: file, source: moment.source, renderer: renderer, draws: false, change: change)
        while (run.ticks.last?.seconds ?? 0) < end { try each(run, try run.advance()) }
    }

    /// The layer that holds the item `id`.
    static func layer(holding id: String, in doc: SceneDoc) throws -> Int {
        try #require(doc.layers.firstIndex { $0.items.contains { $0.id == id } }, "no layer holds \(id)")
    }

    /// The items a script's steps have shown, by `elapsed` seconds from its start, of `ids`: each step's show and hide
    /// in order, up to the step in charge; nil within a tick of a step's start, where a tick may fall either side.
    static func shown(by script: SceneScript, at elapsed: Double, of ids: Set<String>) -> Set<String>? {
        var shown = Set<String>()
        var start = 0.0
        for step in script.steps {
            if abs(elapsed - start) < 1.0 / 24 + 1e-6 { return nil }
            if elapsed < start { break }
            shown.subtract(step.hide)
            shown.formUnion(step.show)
            start += step.seconds
        }
        return shown.intersection(ids)
    }

    /// The spec's "kompakteringen kör sitt tåg klart, också när den är kort": in `compact-cut-short`, a compaction of
    /// 20 s, the compaction's train is shown on ticks after the compaction ended, and from the tick it is first shown
    /// on every tick until its box is wholly left of where its fade is nought: it is never gone while it may still be
    /// seen.
    @Test func theShortCompactionsTrainRunsToTheEndOfItsTrack() throws {
        let doc = try Shot.doc(Self.file)
        let layer = try Self.layer(holding: "fetchA", in: doc)
        let item = try #require(doc.layers[layer].items.first { $0.id == "fetchA" })
        let width = try #require(item.sprite.flatMap { doc.sprites[$0]?.width })
        let moment = try Moments.resolve("compact-cut-short", theme: Self.seaRailway, doc: doc)
        let edge = StudioRun.textRight(width: 960, height: 600, given: moment.moment.textRight) ?? 960
        let gone = item.fade.map { $0.ramp(textRight: edge, width: 960)?.gone ?? 0 } ?? edge
        var shownTicks = 0, shownAfterTheCompaction = 0
        var compacted = false, ended = false
        var last: ItemState?
        var faults: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("compact-cut-short", to: 85, renderer: renderer) { run, tick in
                if tick.scene.signals.compacting { compacted = true } else if compacted { ended = true }
                let now = run.items(layer: layer).first { $0.item == "fetchA" }
                if now != nil {
                    shownTicks += 1
                    if ended { shownAfterTheCompaction += 1 }
                }
                if now == nil, let last, Double(last.x + width) > gone {
                    faults.append("\(Moments.plain(tick.seconds)) s: gone with its right edge at \(last.x + width), right of \(gone)")
                }
                last = now
            }
        }
        #expect(ended, "the compaction never ended")
        #expect(shownTicks > 0, "the compaction's train is never shown")
        #expect(shownAfterTheCompaction > 24, "the train is shown \(shownAfterTheCompaction) ticks after the compaction ended")
        #expect(faults.isEmpty, "\(faults.prefix(5))")
        #expect(last == nil, "the train is still shown at 85 s")
    }

    /// The spec's "Tåget avbryter inte längre fisket" (`greet` waits): in `train-during-reel`, the train's event at
    /// 50 s while he reels in a fish (from 45 s), the reel has him on every tick to its end, and the fish he reels in,
    /// holds up and the gull's flight are shown on each as the reel's own steps show them; he greets the train after.
    @Test func theTrainDoesNotStopHisReel() throws {
        let doc = try Shot.doc(Self.file)
        let reel = try #require(doc.scripts["reel"])
        let total = reel.steps.map(\.seconds).reduce(0, +)
        let ids: Set<String> = ["reelFish", "holdFish", "gullFly"]
        var began: Double?
        var greeted = false, judged = 0
        var faults: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("train-during-reel", to: 80, renderer: renderer) { _, tick in
                guard let man = tick.scene.man else { return }
                if began == nil, man.script == "reel" { began = tick.seconds }
                if man.script == "greet" { greeted = true }
                guard let began, tick.seconds < began + total - 1.0 / 24 else { return }
                judged += 1
                if man.script != "reel" {
                    faults.append("\(Moments.plain(tick.seconds)) s: \(man.script ?? "no script") has him")
                }
                guard let expected = Self.shown(by: reel, at: tick.seconds - began, of: ids) else { return }
                let shown = Set(man.shown).intersection(ids)
                if shown != expected {
                    faults.append("\(Moments.plain(tick.seconds)) s: \(shown.sorted()) shown, the reel's steps show \(expected.sorted())")
                }
            }
        }
        let start = try #require(began, "he never reeled in a fish")
        #expect(start < 50, "the reel began at \(start) s, after the train's event")
        #expect(judged > 24 * 14, "judged \(judged) ticks of the reel")
        #expect(faults.isEmpty, "\(faults.prefix(5))")
        #expect(greeted, "he never greeted the train after his reel")
    }

    /// The spec's "Måsens flykt spelar klart vid larmet mitt i invevningen" (`gullFly` and `gull` play out): in
    /// `asking-mid-reel`, asked at 51 s while he holds up the fish he reeled in from 45 s, the gull's flight is shown
    /// and the gull on its pile is not on every tick from the alarm to the reel's end (its steps' seconds after it
    /// began), and from then on the gull stands on its pile and its flight is gone.
    @Test func theGullFliesHomeAfterTheAlarm() throws {
        let doc = try Shot.doc(Self.file)
        let total = try #require(doc.scripts["reel"]).steps.map(\.seconds).reduce(0, +)
        let flight = try Self.layer(holding: "gullFly", in: doc), pile = try Self.layer(holding: "gull", in: doc)
        var began: Double?, asked: Double?
        var judged = (flying: 0, home: 0)
        var faults: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("asking-mid-reel", to: 63, renderer: renderer) { run, tick in
                guard let man = tick.scene.man else { return }
                if began == nil, man.script == "reel" { began = tick.seconds }
                if asked == nil, tick.steps.contains(0) { asked = tick.seconds }
                guard let began, let asked, tick.seconds > asked else { return }
                let flying = run.items(layer: flight).contains { $0.item == "gullFly" }
                let home = run.items(layer: pile).contains { $0.item == "gull" }
                let end = began + total
                if tick.seconds < end - 1.0 / 24 {
                    judged.flying += 1
                    if !flying || home { faults.append("\(Moments.plain(tick.seconds)) s: flying \(flying), on its pile \(home)") }
                } else if tick.seconds > end + 1.0 / 24 {
                    judged.home += 1
                    if flying || !home { faults.append("\(Moments.plain(tick.seconds)) s: flying \(flying), on its pile \(home) after the reel's end") }
                }
            }
        }
        #expect(began != nil && asked != nil, "the reel began at \(String(describing: began)), the ask at \(String(describing: asked))")
        #expect(judged.flying > 24 * 8 && judged.home > 24, "judged \(judged.flying) ticks of the flight and \(judged.home) home")
        #expect(faults.isEmpty, "\(faults.prefix(5))")
    }

    /// The spec's "load väntar och bär": in `carry-one` he goes in at the house's door empty-handed and comes out
    /// with the churn in his arms, holds it (`hold`) on every tick from the first he is seen again to the step that
    /// sets it down, and the churn is not on the deck before that step and on it, laid out, from its first tick on.
    @Test func heCarriesEachThingOutOfTheHouse() throws {
        let doc = try Shot.doc(Self.file)
        let land = try Self.layer(holding: "goods1", in: doc)
        var inside = false
        var out: Double?, set: Double?, carried = 0
        var faults: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("carry-one", to: 34, renderer: renderer) { run, tick in
                guard let man = tick.scene.man else { return }
                if man.inside { inside = true }
                if set == nil, man.script == "load", man.pose == "light" { set = tick.seconds }
                let onDeck = run.items(layer: land).contains { $0.item == "goods1" }
                let at = Moments.plain(tick.seconds)
                if set == nil {
                    if onDeck { faults.append("\(at) s: the churn is on the deck before he sets it down") }
                    if out == nil, inside, !man.inside, !man.hidden { out = tick.seconds }
                    guard out != nil else { return }
                    carried += 1
                    if man.pose != "hold" { faults.append("\(at) s: \(man.pose), not holding the churn") }
                } else if !onDeck || man.laid != 1 {
                    faults.append("\(at) s: laid \(String(describing: man.laid)), the churn on the deck \(onDeck)")
                }
            }
        }
        #expect(out != nil, "he never came out of the door")
        #expect(set != nil, "he never set the churn down")
        #expect(carried > 24 * 5, "he carried it \(carried) ticks")
        #expect(faults.isEmpty, "\(faults.prefix(5))")
    }

    /// The spec's one trip a fresh tenth: in `two-tenths-close`, two tenths 3 s apart, he goes through the house's
    /// door twice, and the things laid out rise one at a time, each as he sets one down in his set-down pose at that
    /// thing's own place: the first churn's, then the second's.
    @Test func twoTenthsCloseAreTwoTrips() throws {
        var passages = 0, wasInside = false
        var laid = 0
        var rises: [String] = []
        var faults: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("two-tenths-close", to: 75, renderer: renderer) { _, tick in
                guard let man = tick.scene.man else { return }
                if man.inside, !wasInside { passages += 1 }
                wasInside = man.inside
                guard let now = man.laid, now != laid else { return }
                if now != laid + 1 || man.pose != "light" {
                    faults.append("\(Moments.plain(tick.seconds)) s: laid \(laid) to \(now) in \(man.pose)")
                }
                rises.append(man.place ?? "nowhere")
                laid = now
            }
        }
        #expect(passages == 2, "he went through the door \(passages) times")
        #expect(rises == ["setDownChurn", "setDownChurn2"], "he set things down at \(rises)")
        #expect(faults.isEmpty, "\(faults.prefix(5))")
    }

    /// A moment can begin with the tenths laid: `start.tenths` stands all ten things on the deck from the first frame,
    /// as `shot --signals fish=10` does, without the ten trips of `load` that `fish` steps would cost (and `fish`
    /// stops at 9).
    @Test func tenTenthsStandLaidWithoutHisWalk() throws {
        let moment = try recipe(
            #""at": "2026-10-26T13:00", "start": {"place": "rod", "pose": "stand", "tenths": 10}, "watch": {"from": 0, "to": 1}, "#
                + #""expect": [{"at": 0.04, "holds": ["laid:10", "shown:goods10"]}, {"never": true, "holds": ["script:load"]}]"#)
        try Shot.withRenderer { renderer in
            let judged = try Expectations.check(moment, file: Self.file, renderer: renderer)
            for result in judged.results { #expect(result.holds, "\(result.detail)") }
            #expect(judged.results[0].seconds == 1 / StudioRun.perSecond)
        }
    }

    /// The spec's "tenth-as-he-waves blir ett där saken inte syns förrän han burit ut den": a tenth while he greets
    /// the standing train waits for him; the crate is first on the deck as he sets it down after the greeting, laid
    /// out third.
    @Test func aTenthAsHeWavesWaitsForHim() throws {
        let doc = try Shot.doc(Self.file)
        let land = try Self.layer(holding: "goods3", in: doc)
        var greeted = false, greetedOut = false
        var first: (seconds: Double, pose: String, script: String?, laid: Int?)?
        try Shot.withRenderer { renderer in
            try Self.play("tenth-as-he-waves", to: 175, renderer: renderer) { run, tick in
                guard let man = tick.scene.man, first == nil else { return }
                if man.script == "greet" { greeted = true } else if greeted { greetedOut = true }
                if run.items(layer: land).contains(where: { $0.item == "goods3" }) {
                    first = (tick.seconds, man.pose, man.script, man.laid)
                }
            }
        }
        let seen = try #require(first, "the crate never came on the deck")
        #expect(greeted && greetedOut, "the crate came at \(seen.seconds) s, the greeting seen \(greeted), over \(greetedOut)")
        #expect(seen.pose == "light" && seen.script == "load" && seen.laid == 3, "at \(seen.seconds) s: \(seen)")
    }

    /// Task 3's "grill tar inte ett skript mitt i" in Sea Railway: in `compact-mid-carry`, a compaction while he carries
    /// the first churn out of the house, the churn is set down and laid out before the grill has him, and the grill's
    /// train loads it.
    @Test func compactMidCarry() throws {
        let doc = try Shot.doc(Self.file)
        let land = try Self.layer(holding: "goods1", in: doc)
        var askedIn: String?, before: String?
        var set: Double?, grill: Double?, loaded: Double?
        var laidAtGrill: Int?
        try Shot.withRenderer { renderer in
            try Self.play("compact-mid-carry", to: 100, renderer: renderer) { run, tick in
                guard let man = tick.scene.man else { return }
                defer { before = man.pose }
                if tick.steps.contains(1) { askedIn = before ?? man.pose }
                let onDeck = run.items(layer: land).contains { $0.item == "goods1" }
                if set == nil, onDeck { set = tick.seconds }
                if grill == nil, man.script == "grill" { (grill, laidAtGrill) = (tick.seconds, man.laid) }
                if grill != nil, loaded == nil, man.script == "grill", !onDeck { loaded = tick.seconds }
            }
        }
        #expect(askedIn == "hold", "the compaction came as he was \(String(describing: askedIn))")
        let setDown = try #require(set, "the churn never came on the deck")
        let grilled = try #require(grill, "the grill never had him")
        #expect(setDown < grilled && laidAtGrill == 1, "set down at \(setDown) s, the grill from \(grilled) s at laid \(String(describing: laidAtGrill))")
        #expect(loaded != nil, "the train never loaded the churn")
    }

    /// The design's "lyktan lyser inom 15 s, i Havsbanan också från dörren med saken i händerna", and Pass 2's "saken
    /// är i varje tick i hans händer eller på marken, tills den står på sin plats", in a theme whose sources were not
    /// rewritten for it: in `asking-carrying`, asked as he comes out of the house's door with the churn in his arms
    /// (his pose the tick before the ask), he stands in the lantern pose with the lamp lit within 15 s. From the tick
    /// the churn is first in his arms until it is laid out on the deck, it is on every tick he is in sight in exactly
    /// one of his arms and the ground where he set it down, in turn his arms, the ground, his arms; and after the
    /// answer he is never hidden before it is laid out, so he does not go through the door for it a second time.
    @Test func theChurnIsSetDownAndFetchedWhenClaudeAsks() throws {
        var asked: (seconds: Double, pose: String)?
        var answered = false
        var lit: Double?
        var before: String?
        var held: [String] = []
        var laidOut = false
        var faults: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("asking-carrying", to: 95, renderer: renderer) { _, tick in
                guard let man = tick.scene.man else { return }
                // His pose as the ask came: the tick before it, since he runs on the tick it is applied.
                defer { before = man.pose }
                if tick.steps.contains(1) { asked = (tick.seconds, before ?? man.pose) }
                if tick.steps.contains(2) { answered = true }
                if asked != nil, lit == nil, man.pose == "lantern", man.light != "off" { lit = tick.seconds }
                let at = "\(Moments.plain(tick.seconds)) s"
                if man.carries == "carryChurn", held.isEmpty { held = ["his arms"] }
                guard !held.isEmpty, !laidOut else { return }
                if man.laid == 1 { laidOut = true; return }
                if man.hidden {
                    if answered { faults.append("\(at): hidden after the answer with the churn not yet laid out") }
                    return
                }
                let places = [("his arms", man.carries == "carryChurn"), ("the ground", man.down?.thing == "carryChurn")]
                    .filter(\.1).map(\.0)
                if places.count != 1 {
                    faults.append("\(at): the churn is in \(places.isEmpty ? "no place" : places.joined(separator: " and "))")
                } else if places[0] != held.last {
                    held.append(places[0])
                }
            }
        }
        let ask = try #require(asked, "he was never asked")
        #expect(ask.pose == "hold", "asked as he was \(ask.pose), not carrying")
        let on = try #require(lit, "he never stood with the lamp lit")
        #expect(on - ask.seconds <= 15, "lit \(on - ask.seconds) s after the ask")
        #expect(answered && laidOut, "answered \(answered), the churn laid out \(laidOut)")
        #expect(held == ["his arms", "the ground", "his arms"], "the churn was in turn in \(held)")
        #expect(faults.isEmpty, "\(faults.prefix(8))")
    }

    /// Pass 2's "en ledd sak: ingen böjning", in Sea Railway: in `asking-leading`, asked as he comes out of the door
    /// leading the bicycle, he lets it stand beside him and does not bend to set it down: from the ask until he stands
    /// with the lamp lit he is never in the set-down pose (`light`), and the bicycle is on the ground on some tick.
    @Test func theBicycleIsLetStandWithoutABend() throws {
        var asked: Double?
        var lit = false
        var down = 0
        var bends: [String] = []
        try Shot.withRenderer { renderer in
            try Self.play("asking-leading", to: 45, renderer: renderer) { _, tick in
                guard let man = tick.scene.man else { return }
                if tick.steps.contains(1) { asked = tick.seconds }
                guard asked != nil, !lit else { return }
                if man.pose == "lantern", man.light != "off" { lit = true; return }
                if man.down?.thing == "carryBicycle" { down += 1 }
                if man.pose == "light" { bends.append("\(Moments.plain(tick.seconds)) s") }
            }
        }
        #expect(asked != nil, "he was never asked")
        #expect(lit, "he never stood with the lamp lit")
        #expect(down > 0, "the bicycle was never on the ground before the lamp was lit")
        #expect(bends.isEmpty, "he bent in the set-down pose at \(bends.prefix(8))")
    }

    // MARK: The train

    /// R6 and Review Focus 1: whatever the window's width, a train's way ends with nothing of it in sight. On the
    /// timetable's track's last key before the event ends, and on the compaction's train's last tick before `grill`
    /// hides it, every train item's box lies wholly left of where its fade is nought: at 960 × 600 and at full screen
    /// (the ramp the engine draws with, from the tool's text edge), and in the wide windows 1728 and 1920 points
    /// across, where the text keeps to 120 columns (TextWidth) and so its edge stays near 1010; and wholly off the
    /// window's left edge at 640 × 400, which has no strip and so no fade.
    @Test func theTrainIsGoneBeforeItsTrackEnds() throws {
        let doc = try Shot.doc(Self.file)
        let layer = try #require(doc.layers.firstIndex { $0.name == "train" })
        let sizes: [(width: Int, height: Int, edge: Double?)] = [
            (960, 600, nil), (ShotOptions.fullSize.width, ShotOptions.fullSize.height, nil), (640, 400, nil),
            (1728, 1117, 1010), (1920, 1200, 1010),
        ]
        func judge(_ run: StudioRun, _ items: [LayerItem], _ moment: ResolvedMoment, _ size: (width: Int, height: Int, edge: Double?), _ what: String) {
            let edge = size.edge ?? StudioRun.textRight(width: size.width, height: size.height, given: moment.moment.textRight)
            let limit = items.first?.fade.map { $0.ramp(textRight: edge, width: Double(size.width))?.gone ?? 0 } ?? 0
            let ids = Set(items.map(\.id))
            let shown = run.items(layer: layer).filter { ids.contains($0.item) }
            #expect(shown.count == items.count, "at \(size.width)x\(size.height) \(what) is not shown at its end")
            for item in shown {
                let right = item.x + (doc.sprites[item.source]?.width ?? 0)
                #expect(Double(right) <= limit,
                    "at \(size.width)x\(size.height) \(what)'s \(item.item) reaches x \(right) at its end, not left of \(limit)")
            }
        }

        // The timetable's train; the compaction's is hidden until `grill` shows it.
        let train = try Moments.resolve("train", theme: Self.seaRailway, doc: doc)
        let items = doc.layers[layer].items.filter { $0.schedule == "train" }
        let track = try #require(items.first?.track.flatMap { doc.tracks[$0] }, "the train has no track")
        let event = try #require(doc.schedules.first { $0.kind == "train" }, "the theme has no train schedule")
        let last = try #require(track.keys.map(\.t).filter { $0 < event.seconds }.max())

        // The compaction's train: from the step of `grill` that shows it to the step that hides it again.
        let compact = try Moments.resolve("compact", theme: Self.seaRailway, doc: doc)
        let fetch = doc.layers[layer].items.filter { $0.track == "fetch" }
        let steps = doc.scripts["grill"]?.steps ?? []
        let showing = try #require(steps.firstIndex { $0.show.contains("fetchA") }, "grill never shows the train")
        let hiding = try #require(steps.lastIndex { $0.hide.contains("fetchA") }, "grill never hides the train")
        let toHide = steps[showing..<hiding].map(\.seconds).reduce(0, +)

        try Shot.withRenderer { renderer in
            for size in sizes {
                let run = try StudioRun(
                    file: Self.file, source: train.source, size: (size.width, size.height), renderer: renderer, draws: false)
                while run.items(layer: layer).isEmpty, (run.ticks.last?.seconds ?? 0) < 60 { try run.advance() }
                let start = try #require(run.ticks.last?.tick, "no train came at \(size)")
                try #require(!run.items(layer: layer).isEmpty, "no train came at \(size.width)x\(size.height)")
                while run.ticks.count <= start + Int((last * 24).rounded(.up)) { try run.advance() }
                judge(run, items, train, size, "the timetable's train")

                let fetching = try StudioRun(
                    file: Self.file, source: compact.source, size: (size.width, size.height), renderer: renderer, draws: false)
                while !fetching.items(layer: layer).contains(where: { $0.item == "fetchA" }),
                    (fetching.ticks.last?.seconds ?? 0) < 120 { try fetching.advance() }
                let shownAt = try #require(fetching.ticks.last?.tick, "no compaction's train came at \(size)")
                try #require(fetching.items(layer: layer).contains { $0.item == "fetchA" },
                    "no compaction's train came at \(size.width)x\(size.height)")
                while fetching.ticks.count <= shownAt + Int((toHide * 24).rounded()) - 1 { try fetching.advance() }
                judge(fetching, fetch, compact, size, "the compaction's train")
            }
        }
    }

    /// R6 (choice 8): the train fades away nose first toward the text and is wholly gone 10 % into it. Over the
    /// whole visit at 960 × 600, the frame with the train differs from the frame without it at no pixel left of where
    /// its fade is nought (the text's edge itself for a train without a fade), and on some tick it does differ
    /// between there and the text's edge: it goes under the text's edge, fading, rather than stopping short of it.
    @Test func theTrainFadesAwayUnderTheText() throws {
        let visit = try Self.trainVisit.get()
        #expect(visit.leftOfGone.isEmpty, "the train is drawn left of x \(visit.gone): \(visit.leftOfGone.prefix(6))")
        #expect(visit.underTheEdge > 0, "nothing of the train is drawn between x \(visit.gone) and the text's edge")
    }

    /// R7: the train comes and goes in motion, never on one frame. On the event's first and last tick the frame with
    /// the train is the frame without it (between them it moves at most a point a tick, which `check` M8 holds), and
    /// `measure` finds him neither appearing on a spot nor jumping as he goes to wave and back. The frame's pops over
    /// the visit are `measure --pops`'s in the release tool: drawn and diffed whole every tick in a debug build they
    /// take over a quarter of an hour.
    @Test func theTrainComesAndGoesWithoutAPop() throws {
        let visit = try Self.trainVisit.get()
        #expect(visit.sameAtStart, "the train shows on the event's first tick")
        #expect(visit.sameAtEnd, "the train shows on the event's last tick")
        let doc = try Shot.doc(Self.file)
        let faults: Set<String> = ["appears", "jump"]
        try Shot.withRenderer { renderer in
            let moment = try Moments.resolve("train", theme: Self.seaRailway, doc: doc)
            let report = try MotionMeasures.report(
                moment: moment, file: Self.file, options: MeasureOptions(), renderer: renderer)
            let found = report.findings.filter { faults.contains($0.kind) }
            #expect(found.isEmpty, "\(found.map { "\($0.kind) at \($0.seconds ?? -1) s: \($0.detail)" })")
        }
    }

    /// The windsock at the deck's end follows the wind (a windsock, not a signal): at noon's
    /// light breeze it draws one of its slack or half-lifted books, and in the storm one of its books for a strong
    /// wind, standing out.
    @Test func theWindsockFollowsTheWind() throws {
        let doc = try Shot.doc(Self.file)
        let life = try #require(doc.layers.firstIndex { $0.name == "life" })
        let books = try #require(doc.layers[life].items.first { $0.id == "windsock" }?.variants?.sprites)
        try #require(books.count >= 4, "the windsock has \(books.count) books")
        try Shot.withRenderer { renderer in
            var drawn: [String: String] = [:]
            for name in ["noon", "storm"] {
                let moment = try Moments.resolve(name, theme: Self.seaRailway, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                try run.advance(to: 20)
                drawn[name] = run.items(layer: life).first { $0.item == "windsock" }?.source
            }
            let calm = try #require(drawn["noon"], "no windsock at noon"), storm = try #require(drawn["storm"], "no windsock in the storm")
            let rank = { (book: String) in books.firstIndex(of: book) ?? -1 }
            #expect(rank(calm) <= 2, "at noon the windsock draws \(calm)")
            #expect(rank(storm) >= books.count - 2, "in the storm the windsock draws \(storm)")
        }
    }


    /// The train's visit in `train` at 960 × 600, drawn once for the tests above: two runs in step, the theme's own
    /// and one with the train's items taken out, compared over the train's boxes every fourth tick, and every tick
    /// while the train's box is within a second (24 pt) of the right edge, the fade's nought or the text's edge.
    struct TrainVisit {
        var gone = 0.0, edge = 0.0
        var firstSeen: Int?
        var leftOfGone: [String] = []
        var underTheEdge = 0
        var sameAtStart = false, sameAtEnd = false
    }

    static let trainVisit = Result { try visitTheTrain() }

    static func visitTheTrain() throws -> TrainVisit {
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve("train", theme: seaRailway, doc: doc)
        guard let layer = doc.layers.firstIndex(where: { $0.name == "train" })
        else { throw StudioRunError("the theme has no train layer") }
        let height = doc.layers[layer].items.compactMap { $0.sprite.flatMap { doc.sprites[$0]?.height } }.max() ?? 0
        let seconds = doc.schedules.first { $0.kind == "train" }?.seconds ?? 0
        var visit = TrainVisit()
        visit.edge = StudioRun.textRight(width: 960, height: 600, given: moment.moment.textRight) ?? 960
        visit.gone = doc.layers[layer].items.first?.fade.map { $0.ramp(textRight: visit.edge, width: 960)?.gone ?? 0 }
            ?? visit.edge
        try Shot.withRenderer { renderer in
            let with = try StudioRun(file: file, source: moment.source, renderer: renderer)
            let without = try StudioRun(file: file, source: moment.source, renderer: renderer) { doc in
                doc.layers[layer].items.removeAll()
            }
            var start: Int?
            var lastJudged: (tick: Int, same: Bool)?
            while (with.ticks.last?.seconds ?? 0) < StudioRun.longest - 1 {
                let tick = try with.advance().tick
                try without.advance()
                // A forced event is forced again each time it ends, so the visit is the event's seconds from the
                // first tick the train is shown.
                if let start, Double(tick - start) >= seconds * 24 { break }
                let shown = with.items(layer: layer)
                if shown.isEmpty { continue }
                if start == nil { start = tick }
                let minX = shown.map(\.x).min() ?? 0
                let near = [Double(with.width), visit.gone, visit.edge].contains { abs(Double(minX) - $0) <= 24 }
                    || shown.contains { abs(Double($0.x + (doc.sprites[$0.source]?.width ?? 0)) - visit.gone) <= 24 }
                // The event's last second is judged every tick, so the last tick shown is judged.
                let ending = Double(tick - start!) >= (seconds - 1) * 24
                guard tick == start || (tick - start!) % 4 == 0 || near || ending else { continue }
                // An item draws only inside its box, so the frames are compared over the train's boxes, cut to the
                // window: elsewhere the two runs draw the same.
                let top = shown.map(\.y).min() ?? 0
                let right = shown.map { $0.x + (doc.sprites[$0.source]?.width ?? 0) }.max() ?? 0
                let box = PixelRect(x: minX, y: top, w: right - minX, h: height).clipped(with.width, with.height)
                var lowest: Int?
                var under = false
                if !box.isEmpty {
                    let a = try with.frame(in: box), b = try without.frame(in: box)
                    for y in 0..<a.height {
                        for x in 0..<a.width {
                            let i = 3 * (y * a.width + x)
                            guard a.rgb[i] != b.rgb[i] || a.rgb[i + 1] != b.rgb[i + 1] || a.rgb[i + 2] != b.rgb[i + 2]
                            else { continue }
                            let wx = box.x + x
                            lowest = min(lowest ?? wx, wx)
                            if Double(wx) >= visit.gone && Double(wx) < visit.edge { under = true }
                        }
                    }
                }
                if tick == start { visit.sameAtStart = lowest == nil }
                lastJudged = (tick, lowest == nil)
                if let lowest, Double(lowest) < visit.gone {
                    visit.leftOfGone.append("\(Moments.plain(with.ticks[tick].seconds)) s at x \(lowest)")
                }
                if under { visit.underTheEdge += 1 }
                if lowest != nil, visit.firstSeen == nil { visit.firstSeen = tick }
            }
            // The last tick judged is the event's last: its last second is judged every tick.
            visit.sameAtEnd = lastJudged?.same ?? false
        }
        return visit
    }

    // MARK: The compaction

    /// R17 and Review Focus 4: at a compaction the train takes the goods, and none come back. In `compact` (seven
    /// tenths, the tenths falling to nought before the compaction ends) the deck's goods box is the deck with no goods
    /// (a run with every goods plate taken out, as at nought tenths) from the step of `grill` that loads the last of
    /// them on, while the tenths still say seven, and stays so to 10 s after the compaction ends; on the tick before
    /// that step the last of them stood there. In `compact-mid-load`, where the compaction drops the load of the third
    /// tenth, the same.
    @Test func theTrainTakesTheGoods() throws {
        let visit = try Self.compactVisit.get()
        #expect(visit.goods.tenthsAtHide == 7, "the tenths say \(String(describing: visit.goods.tenthsAtHide)) as the goods go")
        for (name, goods) in [("compact", visit.goods), ("compact-mid-load", try Self.midLoadGoods.get())] {
            #expect(goods.hideAt != nil, "\(name): the goods are never hidden")
            #expect(goods.stoodBefore, "\(name): no goods stood on the deck before the train took them")
            #expect(goods.judgedAfter > 8, "\(name): judged \(goods.judgedAfter) ticks after the goods went")
            #expect(goods.backAfter.isEmpty, "\(name): goods on the deck after the train took them: \(goods.backAfter.prefix(6))")
        }
    }

    /// R6, R7 and R17: the compaction's train fades away under the text as the timetable's does (in `compact` at
    /// 960 × 600 the frame with it differs from the frame without any train at no pixel left of where the fade is
    /// nought, and on some tick between there and the text's edge), and it does not come back: from the step that hides
    /// it to the moment's end the whole frame is the frame without any train.
    @Test func theFetchingTrainFadesAndDoesNotComeBack() throws {
        let visit = try Self.compactVisit.get()
        #expect(visit.seen, "the compaction's train is never shown")
        #expect(visit.leftOfGone.isEmpty, "the train is drawn left of x \(visit.gone): \(visit.leftOfGone.prefix(6))")
        #expect(visit.underTheEdge > 0, "nothing of the train is drawn between x \(visit.gone) and the text's edge")
        #expect(visit.hiddenAt != nil, "the compaction's train is never hidden again")
        #expect(visit.hiddenUnderGrill, "the compaction's train is not hidden by grill but when the engine releases it")
        #expect(visit.judgedHidden > 8, "judged \(visit.judgedHidden) ticks after the train was hidden")
        #expect(visit.backAfterHiding.isEmpty, "the train is drawn after it was hidden: \(visit.backAfterHiding.prefix(6))")
    }

    struct GoodsTaken {
        var hideAt: Int?
        var tenthsAtHide: Int?
        var stoodBefore = false
        var judgedAfter = 0
        var backAfter: [String] = []
    }

    struct CompactVisit {
        var gone = 0.0, edge = 0.0
        var seen = false
        var leftOfGone: [String] = []
        var underTheEdge = 0
        var hiddenAt: Int?
        var hiddenUnderGrill = false
        var judgedHidden = 0
        var backAfterHiding: [String] = []
        var goods = GoodsTaken()
    }

    static let compactVisit = Result { try visitTheCompaction() }
    static let midLoadGoods = Result { () throws -> GoodsTaken in
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve("compact-mid-load", theme: seaRailway, doc: doc)
        var goods = GoodsTaken()
        try Shot.withRenderer { renderer in
            let with = try StudioRun(file: file, source: moment.source, renderer: renderer)
            let without = try noGoods(moment, doc: doc, renderer: renderer)
            var watch = try GoodsWatch(doc: doc, run: with)
            while (with.ticks.last?.seconds ?? 0) < (moment.moment.watch?.to ?? 0) {
                let tick = try with.advance()
                try without.advance()
                guard watch.step(tick, run: with) else { continue }
                if watch.over { break }
                if watch.due(tick.tick) {
                    watch.judge(tick, try with.frame(in: watch.box), try without.frame(in: watch.box), in: watch.box, into: &goods)
                }
            }
        }
        return goods
    }

    /// A run of `moment` with every goods plate taken out of the land: the deck as at nought tenths.
    static func noGoods(_ moment: ResolvedMoment, doc: SceneDoc, renderer: SceneRenderer) throws -> StudioRun {
        guard let land = doc.layers.firstIndex(where: { $0.name == "land" }) else { throw StudioRunError("no land layer") }
        return try StudioRun(file: file, source: moment.source, renderer: renderer) { doc in
            doc.layers[land].items.removeAll { $0.id.hasPrefix("goods") }
        }
    }

    /// Whether `a` and `b`, read over `region`, differ inside `rect` (which lies in `region`).
    static func differ(_ a: Raster, _ b: Raster, region: PixelRect, in rect: PixelRect) -> Bool {
        for y in max(rect.y, region.y)..<min(rect.maxY, region.maxY) {
            let row = (y - region.y) * a.width
            let i0 = 3 * (row + max(rect.x, region.x) - region.x), i1 = 3 * (row + min(rect.maxX, region.maxX) - region.x)
            if a.rgb[i0..<i1] != b.rgb[i0..<i1] { return true }
        }
        return false
    }

    /// The goods' box judged tick by tick. `grill` loads the goods one a step, newest first; the last of those steps
    /// (the one that hides the first thing) begins the seconds of the steps before it after the step that shows the
    /// train (whose first tick is the train's first shown), as he stands at `wave` by then. Judged on the tick before
    /// that step (the first thing still stands), on its own tick, and every second from there to 10 s after the
    /// compaction ends: plates do not move, so what comes back stays. That they do not all go on one tick is
    /// `compact`'s own expect.
    struct GoodsWatch {
        let box: PixelRect
        let train: Int
        let toHide: Double
        var shownAt: Int?
        var compacted = false
        var endedAt: Int?
        var hideAt: Int? { shownAt.map { $0 + Int((toHide * 24).rounded()) } }
        var over = false

        init(doc: SceneDoc, run: StudioRun) throws {
            guard let land = doc.layers.firstIndex(where: { $0.name == "land" }),
                let train = doc.layers.firstIndex(where: { $0.name == "train" })
            else { throw StudioRunError("no land or train layer") }
            self.train = train
            let steps = doc.scripts["grill"]?.steps ?? []
            let showing = steps.firstIndex { $0.show.contains("fetchA") } ?? 0
            let hiding = steps.lastIndex { $0.hide.contains { $0.hasPrefix("goods") } } ?? steps.count
            toHide = steps.isEmpty ? 0 : steps[showing..<max(showing, hiding)].map(\.seconds).reduce(0, +)
            var union: PixelRect?
            for item in doc.layers[land].items where item.id.hasPrefix("goods") {
                guard let anchor = item.anchor, let plate = item.plate.flatMap({ doc.plates[$0] }) else { continue }
                let r = PixelRect(
                    x: anchor.fromRight ? run.width - anchor.x : anchor.x, y: run.horizonRow - anchor.y,
                    w: plate.width, h: plate.height)
                union = union.map {
                    let x = min($0.x, r.x), y = min($0.y, r.y)
                    return PixelRect(x: x, y: y, w: max($0.maxX, r.maxX) - x, h: max($0.maxY, r.maxY) - y)
                } ?? r
            }
            guard let union else { throw StudioRunError("the land has no goods") }
            box = union
        }

        /// Follows the run; false while there is nothing to judge yet (the train not shown).
        mutating func step(_ tick: TickState, run: StudioRun) -> Bool {
            if shownAt == nil, run.items(layer: train).contains(where: { $0.item == "fetchA" }) { shownAt = tick.tick }
            if tick.scene.signals.compacting { compacted = true } else if compacted, endedAt == nil { endedAt = tick.tick }
            if let endedAt, tick.tick > endedAt + 10 * 24 { over = true }
            return shownAt != nil
        }

        func due(_ tick: Int) -> Bool {
            guard let hideAt, !over else { return false }
            return tick == hideAt - 1 || tick == hideAt || (tick > hideAt && (tick - hideAt) % 24 == 0)
        }

        func judge(_ tick: TickState, _ a: Raster, _ b: Raster, in region: PixelRect, into goods: inout GoodsTaken) {
            guard let hideAt else { return }
            let differ = SeaRailwayMomentsTests.differ(a, b, region: region, in: box)
            if tick.tick == hideAt - 1 { goods.stoodBefore = differ; return }
            if goods.hideAt == nil {
                goods.hideAt = tick.tick
                goods.tenthsAtHide = tick.scene.signals.tenths
            }
            goods.judgedAfter += 1
            if differ { goods.backAfter.append("\(Moments.plain(tick.seconds)) s") }
        }
    }

    /// `compact` at 960 × 600, drawn once for the two tests above: three runs in step, the theme's own, one with the
    /// train layer's items taken out (no train at all) and one with the goods taken out, each read over one band of
    /// the window's whole width that holds the train's rows and the goods' box (a frame read costs the same small or
    /// large; the whole window's costs ten times more, and outside the band the runs draw the same: an item draws only
    /// in its box, and the compaction's train's rows are its track's). While the compaction's train is shown the band
    /// is judged every half second, and every tick while its nose or tail is within 6 pt of the fade's nought or the
    /// text's edge; once it is hidden again, every 2 s to the moment's end (a train that came back would come along
    /// its looping track, in sight for many seconds).
    static func visitTheCompaction() throws -> CompactVisit {
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve("compact", theme: seaRailway, doc: doc)
        guard let layer = doc.layers.firstIndex(where: { $0.name == "train" }) else { throw StudioRunError("no train layer") }
        let fetch = doc.layers[layer].items.filter { $0.track == "fetch" }
        let ids = Set(fetch.map(\.id))
        let height = fetch.compactMap { $0.sprite.flatMap { doc.sprites[$0]?.height } }.max() ?? 0
        var visit = CompactVisit()
        visit.edge = StudioRun.textRight(width: 960, height: 600, given: moment.moment.textRight) ?? 960
        visit.gone = fetch.first?.fade.map { $0.ramp(textRight: visit.edge, width: 960)?.gone ?? 0 } ?? visit.edge
        try Shot.withRenderer { renderer in
            let with = try StudioRun(file: file, source: moment.source, renderer: renderer)
            let noTrain = try StudioRun(file: file, source: moment.source, renderer: renderer) { doc in
                doc.layers[layer].items.removeAll()
            }
            let noGoods = try noGoods(moment, doc: doc, renderer: renderer)
            var watch = try GoodsWatch(doc: doc, run: with)
            // The train's rows: its track's places all stand on one row, its items' tops.
            let keys = doc.tracks["fetch"]?.keys ?? []
            let top = keys.compactMap { with.placeSpots[$0.place]?.feetRow }.min() ?? watch.box.y
            let y0 = min(top, watch.box.y), y1 = max(top + height, watch.box.maxY)
            let band = PixelRect(x: 0, y: y0, w: with.width, h: y1 - y0).clipped(with.width, with.height)
            while (with.ticks.last?.seconds ?? 0) < (moment.moment.watch?.to ?? 0) {
                let tick = try with.advance()
                try noTrain.advance()
                try noGoods.advance()
                let goodsDue = watch.step(tick, run: with) && watch.due(tick.tick)
                let shown = with.items(layer: layer).filter { ids.contains($0.item) }
                if !shown.isEmpty { visit.seen = true } else if visit.seen, visit.hiddenAt == nil {
                    visit.hiddenAt = tick.tick
                    visit.hiddenUnderGrill = tick.scene.man?.script == "grill"
                }
                let minX = shown.map(\.x).min() ?? 0
                let right = shown.map { $0.x + (doc.sprites[$0.source]?.width ?? 0) }.max() ?? 0
                let near = !shown.isEmpty && [visit.gone, visit.edge].contains { abs(Double(minX) - $0) <= 6 || abs(Double(right) - $0) <= 6 }
                let trainDue = !shown.isEmpty && (tick.tick % 12 == 0 || near)
                let hiddenDue = visit.hiddenAt != nil && (tick.tick - visit.hiddenAt!) % 48 == 0
                guard goodsDue || trainDue || hiddenDue else { continue }
                let a = try with.frame(in: band)
                if goodsDue { watch.judge(tick, a, try noGoods.frame(in: band), in: band, into: &visit.goods) }
                guard trainDue || hiddenDue else { continue }
                let b = try noTrain.frame(in: band)
                if hiddenDue {
                    visit.judgedHidden += 1
                    if a != b { visit.backAfterHiding.append("\(Moments.plain(tick.seconds)) s") }
                    continue
                }
                let x0 = max(0, minX), x1 = min(with.width, right)
                var lowest: Int?
                var under = false
                for y in 0..<a.height {
                    for x in x0..<max(x0, x1) {
                        let i = 3 * (y * a.width + x)
                        guard a.rgb[i] != b.rgb[i] || a.rgb[i + 1] != b.rgb[i + 1] || a.rgb[i + 2] != b.rgb[i + 2]
                        else { continue }
                        lowest = min(lowest ?? x, x)
                        if Double(x) >= visit.gone && Double(x) < visit.edge { under = true }
                    }
                }
                if let lowest, Double(lowest) < visit.gone {
                    visit.leftOfGone.append("\(Moments.plain(tick.seconds)) s at x \(lowest)")
                }
                if under { visit.underTheEdge += 1 }
            }
        }
        return visit
    }

    /// R19: while he sleeps the house is dark and no smoke rises. In `asleep` the frame is the frame of the same run
    /// with the chimney's smoke, the house's lights and its lit plates taken out, on every second of the watch.
    /// (That the lit plates are not shown is `asleep`'s own expect, judged above; this sees the engine's layers too.)
    @Test func theHouseIsDarkAndNoSmokeRisesWhileHeSleeps() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("asleep", theme: Self.seaRailway, doc: doc)
        let lit: Set<String> = ["paneLit", "doorLit", "paneMirror"]
        try Shot.withRenderer { renderer in
            let with = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let dark = try StudioRun(file: Self.file, source: moment.source, renderer: renderer) { doc in
                doc.layers.removeAll { $0.name == "smoke" || $0.name == "lights" }
                for i in doc.layers.indices { doc.layers[i].items.removeAll { lit.contains($0.id) } }
            }
            var judged = 0
            while (with.ticks.last?.seconds ?? 0) < max(2, moment.moment.watch?.to ?? 0) {
                let tick = try with.advance()
                try dark.advance()
                guard tick.tick % 24 == 0 else { continue }
                #expect(tick.scene.man?.pose == "sleep", "he is not asleep at \(Moments.plain(tick.seconds)) s")
                #expect(try with.frame() == dark.frame(), "the house is lit or smokes at \(Moments.plain(tick.seconds)) s")
                judged += 1
            }
            #expect(judged >= 2)
        }
    }

    /// R13: the lamp on its post is the strongest light when it is lit, at dusk and in the night while the house's
    /// window and door are lit: once he has lit it, the lightest pixel of its glass is lighter than the lightest of the
    /// lit window's and the door's pane.
    @Test func theLitLampOutshinesTheHouse() throws {
        let doc = try Shot.doc(Self.file)
        // An item's box in the run's frame: its plate hung from its anchor.
        func box(_ id: String, in run: StudioRun) throws -> PixelRect {
            guard let item = doc.layers.flatMap(\.items).first(where: { $0.id == id }), let anchor = item.anchor,
                let plate = item.plate.flatMap({ doc.plates[$0] })
            else { throw StudioRunError("no plate item \(id)") }
            return PixelRect(
                x: anchor.fromRight ? run.width - anchor.x : anchor.x, y: run.horizonRow - anchor.y,
                w: plate.width, h: plate.height)
        }
        func lightest(_ a: Raster) -> Double {
            var most = 0.0
            for i in stride(from: 0, to: a.rgb.count, by: 3) {
                most = max(most, (0.2126 * Double(a.rgb[i]) + 0.7152 * Double(a.rgb[i + 1]) + 0.0722 * Double(a.rgb[i + 2])) / 255)
            }
            return most
        }
        try Shot.withRenderer { renderer in
            for name in ["dusk", "night-asking"] {
                let moment = try Moments.resolve(name, theme: Self.seaRailway, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
                try run.advance(to: moment.moment.watch?.to ?? 16)
                let litNow = run.ticks.last?.scene.man?.light ?? "off"
                #expect(litNow != "off", "\(name): the lamp is not lit at the watch's end")
                // The house is lit, so the lamp is measured against its window and its door's pane, not its wall.
                let shown = Set(doc.layers.indices.flatMap { run.items(layer: $0).map(\.item) })
                #expect(shown.contains("paneLit") && shown.contains("doorLit"), "\(name): the house is not lit at the watch's end")
                let lamp = lightest(try run.frame(in: box("lamp", in: run)))
                let house = max(lightest(try run.frame(in: box("paneLit", in: run))), lightest(try run.frame(in: box("doorLit", in: run))))
                #expect(lamp > house, "\(name): the lamp's glass reaches \(lamp), the house \(house)")
            }
        }
    }

    /// Sea Railway's look is locked by its references, as Lighthouse's, Deepwood's and Mountain Hut's are: a change that alters how
    /// it looks fails here until they are recorded again on purpose. They hold what no atom sees: the house lit in the
    /// evening and dark while he sleeps, the lamp lit when asked, the rain's splashes on the roofs and the deck, the
    /// train standing at the deck and fading nose first under the text's edge (drawn whole in a still window), the
    /// nine goods, and the cast.
    @Test func seaRailwayLooksAsRecorded() throws {
        let results = try Reference.check(theme: Self.seaRailway)
        #expect(results.map(\.name) == [
            "ref-noon", "ref-dusk", "ref-evening", "ref-night-asleep", "ref-night-asking", "ref-rain",
            "ref-train-standing", "ref-train-fading", "ref-goods-9", "ref-cast",
        ])
        for result in results {
            #expect(result.passes, "\(result.line)")
        }
    }
}
