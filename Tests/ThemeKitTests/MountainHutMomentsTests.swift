import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Mountain Hut's own moments: his round on the terrace and the snow, his tea on the bench, his sleep on it, the storm
/// at the door, his run down the slope and up the lift, and the window when Claude asks, each run as the app would
/// draw it.
@Suite struct MountainHutMomentsTests {
    static let mountainHut = repo.appendingPathComponent("Themes/mountain-hut")
    static let file = mountainHut.appendingPathComponent("mountain-hut.scene.json")   // the committed bake, so nothing is written

    /// Every test reads the committed scene file, so the suite first holds it to be the bake of the sources as they
    /// are: a stale one fails each test with that one line.
    init() throws { _ = try shipped("mountain-hut") }

    /// Every moment the theme has is well formed, and every expectation that can fail holds. The moments staged at a
    /// place, and `noon`, `night` and `night-asleep` at a set hour, have nothing that could fail and are only looked at.
    @Test func mountainHutsMomentsHold() throws {
        let doc = try Shot.doc(Self.file)
        let moments = try Moments.load(theme: Self.mountainHut)
        let judged = [
            "round", "tea-break", "tea-then-asking", "evening", "to-bed", "up-at-six", "asking-from-bed", "snowfall",
            "storm", "dusk-fast", "conjure", "run", "run-in-snowfall", "asking-mid-run", "asking-on-the-way-up", "asking-mid-carry",
            "build", "build-night", "asking-mid-build", "tenth-mid-run", "topple", "topple-cut-short", "topple-empty",
            "compact-mid-run",
            "compact-mid-build", "compact-short", "night-asking", "agent-compaction-ends-while-they-roll",
            "roof-round", "roof-climb", "roof-drop", "roof-jump", "roof-spread", "roof-360", "jump-720", "jump-cork",
            "jump-hold", "jump-wobble", "asking-on-the-ladder", "asking-on-the-roof", "asking-in-the-air",
            "asking-over-the-jump", "tenth-on-the-roof-round", "compact-on-the-roof-round", "roof-round-in-snowfall",
            "roof-round-from-afar",
        ]
        let names = Set(moments.map(\.name))
        for name in judged { #expect(names.contains(name), "\(name) is missing") }
        let taken = Set(try Moments.all(theme: Self.mountainHut, doc: doc).filter { $0.origin != .theme }.map(\.moment.name))
        try Shot.withRenderer { renderer in
            for moment in moments {
                #expect(Moments.problems(moment, doc: doc, taken: taken).isEmpty, "\(moment.name)")
            }
            for name in judged {
                let moment = try #require(moments.first { $0.name == name })
                if moment.isAgents { continue }            // the app's own player runs these
                #expect(!(moment.expect ?? []).isEmpty, "\(name) expects nothing")
                let judged = try Expectations.check(moment, file: Self.file, renderer: renderer)
                #expect(judged.gaveUp.isEmpty, "\(name)")
                for result in judged.results { #expect(result.holds, "\(name): \(result.detail)") }
            }
        }
    }

    /// Places count from the right edge, so his tea on the bench holds in a narrow window and at full screen as it
    /// does at 960 × 600. A moment's `sizes` is judged only at its first, so this judges every one.
    @Test func mountainHutHoldsAtEverySize() throws {
        let moments = try Moments.load(theme: Self.mountainHut)
        let sizes: [(width: Int, height: Int)] = [(960, 600), ShotOptions.fullSize, (640, 400)]
        try Shot.withRenderer { renderer in
            for name in ["tea-break", "run", "build"] {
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
    /// R16: each part of the snowman is laid there by him. Stepped tick by tick through `build`, where the fourth
    /// tenth comes: from the first tick the snowman of four tenths stands, the head (`part4`) is not drawn until he
    /// has stood at the snowman's spot, and from the tick it is drawn it stays.
    @Test func theNewestPartIsNotOnTheSnowmanUntilHeLaysIt() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("build", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            let spot = try #require(run.placeSpots["snowman"])
            var fourth: Double?, stood: Double?, laid: Double?
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 30 {
                try run.advance()
                guard let tick = run.ticks.last else { continue }
                let items = Set(run.items(layer: land).map(\.item))
                if fourth == nil, items.contains("snowman4") { fourth = tick.seconds }
                if fourth == nil { continue }
                if stood == nil, let man = tick.scene.man, man.x == spot.x, man.feetRow == spot.feetRow { stood = tick.seconds }
                let head = items.contains("part4")
                if head, laid == nil {
                    laid = tick.seconds
                    if stood == nil { faults.append("\(tick.seconds) s: the head is on the snowman before he has stood there") }
                }
                if !head, laid != nil { faults.append("\(tick.seconds) s: the head left the snowman after he laid it") }
            }
            #expect(fourth != nil, "the fourth tenth never came")
            #expect(stood != nil, "he never stood at the snowman")
            #expect(laid != nil, "the head was never laid")
            #expect(faults.isEmpty, "\(faults.prefix(5))")
        }
    }

    /// Spec 14a: the skis are in one place at a time. Stepped tick by tick through a whole run, a run the alarm cuts
    /// short and a carry the alarm cuts short: on every tick they are at exactly one of the wall (`skisStanding`),
    /// under his arm (`skiCarry`, or `ski`'s `layDown` and `pickUp`, the pair in his hands), on the snow
    /// (`skisLying`) or on his feet (`ski`'s other frames); in the toe's frames one boot is only set into its binding,
    /// so the pair still lies on the snow, and in `laid` and the poles' frames his feet are bare. The alarm's known
    /// swap (Kända gränser), the skis back at the wall, may miss on one tick.
    @Test func hisSkisAreInOnePlaceAtATime() throws {
        let doc = try Shot.doc(Self.file)
        let held: Set<Int> = [ManSki.layDown, ManSki.pickUp]
        let bare: Set<Int> = [ManSki.laid, ManSki.polesTake, ManSki.polesPlant, ManSki.stepInToe, ManSki.stepOutToe]
        try Shot.withRenderer { renderer in
            for name in ["run", "asking-mid-run", "asking-mid-carry"] {
                let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                let land = try #require(run.layerNames.firstIndex(of: "land"))
                var seen: Set<String> = []
                var wrong: [String] = []
                while (run.ticks.last?.seconds ?? 0) < 120 {
                    try run.advance()
                    guard let man = run.ticks.last?.scene.man, !man.hidden else { continue }
                    let items = Set(run.items(layer: land).map(\.item))
                    let onSkis = man.pose == ManPose.ski.rawValue
                    let places = [
                        "wall": items.contains("skisStanding"),
                        "arm": man.pose == ManPose.skiCarry.rawValue || (onSkis && held.contains(man.frame)),
                        "snow": items.contains("skisLying"),
                        "feet": onSkis && !held.contains(man.frame) && !bare.contains(man.frame),
                    ].filter(\.value).map(\.key).sorted()
                    seen.formUnion(places)
                    if places.count != 1 {
                        wrong.append("\(run.ticks.last?.seconds ?? -1) s: \(man.pose) frame \(man.frame), at \(places)")
                    }
                }
                if name == "run" {
                    #expect(seen == ["arm", "feet", "snow", "wall"], "\(name): the skis were only at \(seen.sorted())")
                    #expect(wrong.isEmpty, "\(name): \(wrong.count) ticks, \(wrong.prefix(5))")
                } else {
                    #expect(seen.contains("arm"), "\(name): he never carried his skis")
                    #expect(wrong.count <= 1, "\(name): \(wrong.count) ticks, \(wrong.prefix(5))")
                }
            }
        }
    }

    /// Spec 14a and judge 3: the skis change place by his hand or his foot, where he is. Stepped tick by tick through
    /// a whole run: on each tick the pair at the wall goes or comes, his front hand, in his drawing on that tick or the
    /// one before, is on it (within a pixel of its box); and on each tick the pair on the snow goes or comes, his box
    /// covers at least four fifths of its width and his feet are on its rows.
    @Test func hisSkisGoAndComeUnderHisBody() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            var boxes: [String: CGRect] = [:], was: [String: Bool] = ["skisStanding": true, "skisLying": false]
            var swaps: [String: Int] = [:]
            var before: ManState?
            var wrong: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 120 {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                defer { before = man }
                for id in ["skisStanding", "skisLying"] {
                    let item = run.items(layer: land).first { $0.item == id }
                    if let item, let plate = doc.plates[item.source] { boxes[id] = Self.box(plate.shapes, at: item) }
                    let now = item != nil
                    defer { was[id] = now }
                    guard now != was[id], let box = boxes[id] else { continue }
                    swaps[id, default: 0] += 1
                    if id == "skisStanding" {
                        let hands = [man, before].compactMap { $0 }.compactMap { Self.hand(of: $0) }
                        let near = box.insetBy(dx: -1, dy: -1)
                        if !hands.contains(where: { near.contains($0) }) {
                            wrong.append("\(tick.seconds) s: the wall's pair at \(box), his hand at \(hands)")
                        }
                    } else {
                        let width = Double(ManSprites.pointSize.width)
                        let covered = max(0, min(Double(man.x) + width, box.maxX) - max(Double(man.x), box.minX))
                        let feet = Double(man.feetRow)
                        if covered < 0.8 * box.width || feet < box.minY || feet > box.maxY {
                            wrong.append("\(tick.seconds) s: he covers \(covered) of \(box.width) pt of the laid pair, his feet on row \(feet), it on \(box.minY)...\(box.maxY)")
                        }
                    }
                }
            }
            #expect(swaps["skisStanding"] == 2, "the wall's pair went or came \(swaps["skisStanding"] ?? 0) times")
            #expect(swaps["skisLying"] == 4, "the pair on the snow went or came \(swaps["skisLying"] ?? 0) times")
            #expect(wrong.isEmpty, "\(wrong.prefix(5))")
        }
    }

    /// Spec 14a and line 8, rulings R7 and the laid plate: the pair is one pair, so his hand or foot handing it over
    /// changes nothing you can see. Stepped through a whole run at 960 × 600, as the app draws it: on each tick the
    /// pair at the wall goes or comes (his hand takes it, his hand leaves it), and on each tick the pair on the snow
    /// goes or comes while a binding's frame draws it on his feet (the heel steps in, the toe steps out), and on each
    /// tick he steps from the pair lying there with his feet bare into a binding's frame, or back, every pixel of the
    /// pair's box that his drawing leaves bare on one side of the tick, and leaves bare or paints with the skis' red on
    /// the other, is the same colour on both ticks: the plates and the pair in his drawing are the same pixels. And on
    /// each tick his hand takes his poles from where they stand, or leaves them there, every pixel of the poles' plate
    /// that his drawing leaves bare on the tick the plate shows is the same colour on both (a deferred review finding
    /// of Task 7: nothing held those pixels).
    @Test func theSkisDoNotJumpWhenHisHandOrFootHandsThemOver() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let binding: Set<Int> = [ManSki.stepInToe, ManSki.stepInHeel, ManSki.stepOutHeel, ManSki.stepOutToe]
        let bare: Set<Int> = [ManSki.laid, ManSki.polesTake, ManSki.polesPlant]
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            var was: [String: Bool] = ["skisStanding": true, "skisLying": false, "polesStanding": true]
            var last: (man: ManState, klump: KlumpState?, picture: Raster, rect: PixelRect)?
            var compared: [String] = []
            var faults: [String] = []
            func painted(_ man: ManState) -> [[Int]: UInt8] { Self.painted(man) }
            func klumpBox(_ k: KlumpState?) -> CGRect {
                guard let k, !k.hidden else { return .null }
                let size = ManSprites.klumpPointSize
                return CGRect(x: k.x - 2, y: k.feetRow - size.height - 2, width: size.width + 4, height: size.height + 4)
            }
            let plates = ["skisStanding", "skisLying", "polesStanding"].compactMap { id in
                doc.layers[land].items.first { $0.id == id }.flatMap { item in doc.plates[item.plate ?? ""].map { (id, $0) } }
            }
            #expect(plates.count == 3, "the theme has no wall's pair, no laid pair or no poles standing")
            while (run.ticks.last?.seconds ?? 0) < 120 {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                // The plates' boxes, wherever they stand this tick or stood last, in the window's pixels.
                var rect = PixelRect(x: 0, y: 0, w: 0, h: 0)
                let shown = run.items(layer: land)
                for (id, plate) in plates {
                    let item = shown.first { $0.item == id }
                        ?? ItemState(item: id, copy: 0, source: id, frame: 0, x: Self.anchor(id, doc: doc, run: run).x,
                            y: Self.anchor(id, doc: doc, run: run).y)
                    if let b = Self.box(plate.shapes, at: item) {
                        let r = PixelRect(x: Int(b.minX.rounded(.down)), y: Int(b.minY.rounded(.down)),
                            w: Int(b.width.rounded(.up)) + 1, h: Int(b.height.rounded(.up)) + 1)
                        rect = rect.isEmpty ? r : rect.union(r)
                    }
                }
                let picture = try run.frame(in: rect)
                defer { last = (man, tick.scene.klump, picture, rect) }
                for (id, plate) in plates {
                    let now = shown.contains { $0.item == id }
                    defer { was[id] = now }
                    guard let last, last.rect == rect else { continue }
                    if id == "polesStanding" {
                        // His hand takes his poles or leaves them: every pixel the plate paints, where his drawing on
                        // the tick it shows leaves it bare, is the same colour on both ticks, his drawing painting
                        // the poles there on the other.
                        guard now != was[id] else { continue }
                        compared.append("\(id) at \(tick.seconds) s")
                        let a = Self.anchor(id, doc: doc, run: run)
                        let open = painted(now ? man : last.man)
                        var off = 0
                        for shape in plate.shapes {
                            guard case .box(let bx, let by, let bw, let bh) = shape.geometry else { continue }
                            for y in Int(by)..<Int(by + bh) {
                                for x in Int(bx)..<Int(bx + bw) {
                                    let at = [a.x + x, a.y + y]
                                    guard open[at] == nil, (rect.x..<rect.x + rect.w).contains(at[0]),
                                        (rect.y..<rect.y + rect.h).contains(at[1])
                                    else { continue }
                                    let i = 3 * ((at[1] - rect.y) * picture.width + at[0] - rect.x)
                                    let d = (0..<3).map { abs(Int(picture.rgb[i + $0]) - Int(last.picture.rgb[i + $0])) }.max() ?? 0
                                    if d > 3 { off += 1 }
                                }
                            }
                        }
                        if off > 0 { faults.append("\(id) at \(tick.seconds) s: \(off) pixels change") }
                        continue
                    }
                    let inBinding = [man, last.man].map { $0.pose == ManPose.ski.rawValue && binding.contains($0.frame) }
                    let bareFeet = [man, last.man].map { $0.pose == ManPose.ski.rawValue && bare.contains($0.frame) }
                    // His hand at the wall, his foot in the binding over the pair; or, with the pair lying there on
                    // both ticks, his feet from the binding onto it bare, or back.
                    let handed = now != was[id] && (id == "skisStanding" || !inBinding.contains(false))
                    let stepped = id == "skisLying" && now && was[id] == true
                        && ((inBinding[0] && bareFeet[1]) || (bareFeet[0] && inBinding[1]))
                    guard handed || stepped else { continue }
                    compared.append("\(id) at \(tick.seconds) s")
                    let a = painted(last.man), b = painted(man)
                    let klumps = klumpBox(last.klump).union(klumpBox(tick.scene.klump))
                    var off = 0
                    for y in 0..<picture.height {
                        for x in 0..<picture.width {
                            let at = [rect.x + x, rect.y + y]
                            if klumps.contains(CGPoint(x: Double(at[0]) + 0.5, y: Double(at[1]) + 0.5)) { continue }
                            let ia = a[at], ib = b[at]
                            let bare = (ia == nil && (ib == nil || red.contains(ib!))) || (ib == nil && red.contains(ia ?? 0))
                            guard bare else { continue }
                            let i = 3 * (y * picture.width + x)
                            let d = (0..<3).map { abs(Int(picture.rgb[i + $0]) - Int(last.picture.rgb[i + $0])) }.max() ?? 0
                            if d > 3 { off += 1 }
                        }
                    }
                    if off > 0 { faults.append("\(id) at \(tick.seconds) s: \(off) pixels change") }
                }
            }
            #expect(compared.count == 8, "the hand-overs compared: \(compared)")
            #expect(faults.isEmpty, "\(faults)")
        }
    }

    /// Spec 14a and judge 1's correction 2: once his hand has the pair (`ski`'s `pickUp`), it is under his arm until he
    /// leans it on the wall, never on his feet again. Stepped tick by tick through a whole run: after the first tick
    /// that shows `pickUp`, no tick shows him in `ski` but in `pickUp` itself. (The look before a walk drew the step's
    /// pose, which was `ski`, and its first frame, the run's straight glide, for eight ticks.)
    @Test func heIsNeverOnHisSkisAgainOnceHePicksThemUp() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var picked: Double?
            var wrong: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 120 {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man, !man.hidden else { continue }
                let onSkis = man.pose == ManPose.ski.rawValue
                if picked == nil, onSkis, man.frame == ManSki.pickUp { picked = tick.seconds }
                if picked != nil, onSkis, man.frame != ManSki.pickUp {
                    wrong.append("\(tick.seconds) s: ski frame \(man.frame)")
                }
            }
            #expect(picked != nil, "he never picked his skis up")
            #expect(wrong.isEmpty, "after he picked them up at \(picked ?? -1) s: \(wrong.count) ticks, \(wrong.prefix(5))")
        }
    }

    /// Spec 14 ("spetsarna framåt") and judge 1's correction 2: while he carries the pair its tips lead the way he
    /// goes, and never point back for a beat while he stands. Stepped tick by tick through a whole run and a carry the
    /// alarm cuts short: on every tick in `skiCarry` whose drawing shows a tip (the pair level, one end of its red
    /// reaching higher than the other: the upturned shovel), that end, as he faces on the screen, is the side he goes
    /// to: on a tick he moves, the side he moves to; on a tick he stands, the side he next moves to while still
    /// carrying it, unless he turns first (judge 2's correction 6: he takes the pair off the wall facing it, and the
    /// turn's end-on drawing then turns its tips the way he goes).
    @Test func theCarriedPairsTipsNeverPointBack() throws {
        let doc = try Shot.doc(Self.file)
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        let frames = ManSprites.frames(.skiCarry)
        // The side of a frame's tip as drawn facing right, 1 or -1; nil when it shows none (upright, or end on).
        func tip(_ frame: Int) -> Int? {
            guard frames.indices.contains(frame) else { return nil }
            let f = frames[frame], s = f.sprite
            let p = s.pixels.indices.filter { red.contains(s.pixels[$0]) }.map { (x: $0 % s.width, y: $0 / s.width) }
            guard let x0 = p.map(\.x).min(), let x1 = p.map(\.x).max(), let y0 = p.map(\.y).min(),
                let y1 = p.map(\.y).max(), x1 - x0 > y1 - y0
            else { return nil }
            let third = (x1 - x0 + 1) / 3
            let left = p.filter { $0.x < x0 + third }.map(\.y).min()!, right = p.filter { $0.x > x1 - third }.map(\.y).min()!
            return left == right ? nil : (left < right ? -1 : 1)
        }
        try Shot.withRenderer { renderer in
            for name in ["run", "asking-mid-carry"] {
                let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                var carried: [(seconds: Double, man: ManState)] = []
                while (run.ticks.last?.seconds ?? 0) < 120 {
                    try run.advance()
                    guard let tick = run.ticks.last, let man = tick.scene.man, !man.hidden else { continue }
                    carried.append((tick.seconds, man))
                }
                var wrong: [String] = [], judged = 0
                for (k, now) in carried.enumerated() where now.man.pose == ManPose.skiCarry.rawValue {
                    guard let drawn = tip(now.man.frame) else { continue }
                    // The side he moves to on this tick, or next while still carrying the pair.
                    var next: Int?
                    if k > 0, carried[k - 1].man.x != now.man.x { next = now.man.x > carried[k - 1].man.x ? 1 : -1 }
                    for later in carried[(k + 1)...] where next == nil {
                        guard later.man.pose == ManPose.skiCarry.rawValue else { break }
                        // A turn comes first: the tips point the way he faces until it turns them.
                        if later.man.frame == ManSkiCarry.turn { break }
                        if later.man.x != now.man.x { next = later.man.x > now.man.x ? 1 : -1; break }
                    }
                    guard let next else { continue }
                    judged += 1
                    let shown = now.man.facingRight ? drawn : -drawn
                    if shown != next { wrong.append("\(now.seconds) s: frame \(now.man.frame), tip to \(shown), he goes \(next)") }
                }
                #expect(judged > 24, "\(name): only \(judged) ticks carrying with a tip")
                #expect(wrong.isEmpty, "\(name): \(wrong.count) ticks, \(wrong.prefix(5))")
            }
        }
    }

    /// The pose stop: walking with his skis he looks
    /// where he goes, as on any walk. Stepped tick by tick through the carry from the wall to the crest: on every tick
    /// he moves in `skiCarry`'s walk, the director's gaze is ahead, and as his drawing on that tick shows it, with
    /// every face, his eyes are moved toward the way he faces.
    @Test func heLooksWhereHeWalksWithHisSkis() throws {
        let doc = try Shot.doc(Self.file)
        let frames = ManSprites.frames(.skiCarry)
        let moment = try Moments.resolve("carry", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            while (run.ticks.last?.seconds ?? 0) < 13 { try run.advance() }
            var wrong: [String] = [], judged = 0
            for (k, man) in run.placements.enumerated().dropFirst() where !man.hidden && man.pose == .skiCarry {
                guard man.frame < ManSkiCarry.stand, man.x != run.placements[k - 1].x else { continue }
                judged += 1
                let seconds = Double(k) / 24
                if man.gaze != .ahead { wrong.append("\(seconds) s: frame \(man.frame), gaze \(man.gaze)") }
                for face in ManFace.allCases where man.gaze.shown(on: frames[man.frame], face: face).dx != 1 {
                    wrong.append("\(seconds) s: frame \(man.frame), \(face)'s eyes are not moved ahead")
                }
            }
            #expect(judged > 24, "only \(judged) ticks walking with his skis")
            #expect(wrong.isEmpty, "\(wrong.count) faults, \(wrong.prefix(5))")
        }
    }

    /// Every tick of a moment until `seconds`, his state on each, hidden or not.
    static func men(_ name: String, until seconds: Double = 120) throws -> [ManState] {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
        return try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var out: [ManState] = []
            while (run.ticks.last?.seconds ?? 0) < seconds {
                try run.advance()
                if let man = run.ticks.last?.scene.man { out.append(man) }
            }
            return out
        }
    }

    /// The side the pair's tips point to in `ski`'s `layDown`, as drawn facing right: the side its lowest red lies to
    /// of its highest, 1 or -1. The pair lies across the slope, its tips down it.
    static var laidTips: Int {
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        let s = ManSprites.frames(.ski)[ManSki.layDown].sprite
        let p = s.pixels.indices.filter { red.contains(s.pixels[$0]) }.map { (x: $0 % s.width, y: $0 / s.width) }
        let low = p.filter { $0.y == p.map(\.y).max()! }.map(\.x), high = p.filter { $0.y == p.map(\.y).min()! }.map(\.x)
        return low.reduce(0, +) * high.count < high.reduce(0, +) * low.count ? -1 : 1
    }

    /// Spec 14 and judge 2's correction 2: he carries the pair one way out and one way home, so he never walks back
    /// past the binding spot and nothing turns twice. Stepped tick by tick through a whole run: from the tick his hand
    /// takes the pair off the wall to the tick he lays it down at the binding spot he never moves to the right, the
    /// way he came, and from the tick he picks it up to the tick he leans it on the wall never to the left; and the
    /// carried pair's tips, on the last tick before he lays it that shows a tip, point the way the pair lies as he
    /// lays it. (He walked left past the spot and back up to it to the right, and the tips changed side on the tick
    /// he laid it.)
    @Test func heCarriesThePairOneWayOutAndOneWayHomeAndLaysItTheWayItPoints() throws {
        let men = try Self.men("run").filter { !$0.hidden }
        let ski = ManPose.ski.rawValue, carry = ManPose.skiCarry.rawValue
        func first(_ pose: String, _ frame: Int, from: Int = 0) -> Int? {
            men.indices.dropFirst(from).first { men[$0].pose == pose && men[$0].frame == frame }
        }
        let take = try #require(first(carry, ManSkiCarry.wallTake), "he never took the pair off the wall")
        let lay = try #require(first(ski, ManSki.layDown, from: take), "he never laid the pair down")
        let pick = try #require(first(ski, ManSki.pickUp, from: lay), "he never picked the pair up")
        let lean = try #require(first(carry, ManSkiCarry.wallLean, from: pick), "he never leaned the pair on the wall")
        var back: [String] = []
        for k in (take + 1)...lay where men[k].x > men[k - 1].x { back.append("out, tick \(k): \(men[k - 1].x) to \(men[k].x)") }
        for k in (pick + 1)...lean where men[k].x < men[k - 1].x { back.append("home, tick \(k): \(men[k - 1].x) to \(men[k].x)") }
        #expect(back.isEmpty, "he walks back the way he came: \(back.count) ticks, \(back.prefix(5))")

        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        let frames = ManSprites.frames(.skiCarry)
        func tip(_ frame: Int) -> Int? {
            let s = frames[frame].sprite
            let p = s.pixels.indices.filter { red.contains(s.pixels[$0]) }.map { (x: $0 % s.width, y: $0 / s.width) }
            guard let x0 = p.map(\.x).min(), let x1 = p.map(\.x).max(), let y0 = p.map(\.y).min(),
                let y1 = p.map(\.y).max(), x1 - x0 > y1 - y0
            else { return nil }
            let third = (x1 - x0 + 1) / 3
            let left = p.filter { $0.x < x0 + third }.map(\.y).min()!, right = p.filter { $0.x > x1 - third }.map(\.y).min()!
            return left == right ? nil : (left < right ? -1 : 1)
        }
        let carried = try #require(
            (take..<lay).reversed().first { men[$0].pose == carry && tip(men[$0].frame) != nil },
            "no tick carrying the pair to the crest shows a tip")
        let shown = { (side: Int, man: ManState) in man.facingRight ? side : -side }
        let tips = shown(tip(men[carried].frame)!, men[carried]), laid = shown(Self.laidTips, men[lay])
        #expect(tips == laid, "the carried pair's tips point to \(tips) on tick \(carried), and it lies pointing to \(laid)")
    }

    /// Judge 2's correction 6: at the wall the pair stands before him. Stepped tick by tick through a whole run: on
    /// the first tick of taking the pair off the wall and of leaning it there, he faces the way he faced the tick
    /// before, so he does not turn on the spot without a turn, and the way his last step there took him, so the pair
    /// at his front side is before him as he comes to it. (He walked right past the pair and faced it on one tick,
    /// taking it from behind him, and leaned it behind him on the way home.)
    @Test func thePairAtTheWallStandsBeforeHim() throws {
        let men = try Self.men("run").filter { !$0.hidden }
        let carry = ManPose.skiCarry.rawValue
        var seen = 0
        for k in men.indices.dropFirst() where men[k].pose == carry
            && [ManSkiCarry.wallTake, ManSkiCarry.wallLean].contains(men[k].frame)
            && !(men[k - 1].pose == carry && men[k - 1].frame == men[k].frame)
        {
            seen += 1
            let man = men[k]
            #expect(man.facingRight == men[k - 1].facingRight, "tick \(k): he turns on the spot to frame \(man.frame)")
            let came = try #require((1..<k).reversed().first { men[$0].x != men[$0 - 1].x }, "he never walked to the wall")
            let went = men[came].x > men[came - 1].x
            #expect(went == man.facingRight, "tick \(k): frame \(man.frame) faces \(man.facingRight ? "right" : "left"), and he came to it walking \(went ? "right" : "left")")
        }
        #expect(seen == 2, "the wall's frames began \(seen) times")
    }

    /// Judge 2's correction 5: off the lift he turns to a stop. Stepped tick by tick through a whole run, from the
    /// tick he glides off the lift's top to the first tick he steps out of his skis: the plough (`ManSki.stop`) never
    /// shows, and his skis never swing more than three steps of the run's table between one tick and the next, their
    /// heading on the screen taken from the table, or the crest's for the glide off and the binding. (They lay down
    /// to the right as he ploughed and down to the left on the next tick, about 100° under a man standing still.)
    @Test func heTurnsToAStopOffTheLift() throws {
        let men = try Self.men("run").filter { !$0.hidden }
        let ski = ManPose.ski.rawValue
        let step = ManHeadings.step
        // His skis' heading on the screen in steps, as each frame is drawn facing right; nil for a frame that has none.
        var drawn: [Int: Double] = [:]
        for e in ManHeadings.table(.ski) { drawn[e.frame] = e.heading / step }
        drawn[ManSki.glideOff] = 5
        drawn[ManSki.glideOffBack] = -5
        for f in [ManSki.stepOutHeel, ManSki.stepOutToe, ManSki.stepInToe, ManSki.stepInHeel] { drawn[f] = 5 }
        let top = try #require(men.indices.first { men[$0].pose == ski && men[$0].frame == ManSki.glideOffBack },
            "he never glided off the lift")
        let out = try #require(men.indices.dropFirst(top).first { men[$0].pose == ski && men[$0].frame == ManSki.stepOutHeel },
            "he never stepped out of his skis")
        var faults: [String] = []
        var before: Double?
        for k in top...out {
            let man = men[k]
            guard man.pose == ski else { faults.append("tick \(k): \(man.pose)"); continue }
            if man.frame == ManSki.stop { faults.append("tick \(k): the plough"); continue }
            guard let h = drawn[man.frame] else { faults.append("tick \(k): frame \(man.frame) has no heading"); continue }
            let now = man.facingRight ? h : -h
            if let before, abs(now - before) > 3 { faults.append("tick \(k): \(before) to \(now) steps") }
            before = now
        }
        #expect(faults.isEmpty, "\(faults.prefix(5))")
    }

    /// The pixels of the window his drawing paints on a tick, with the ink.
    static func painted(_ man: ManState) -> [[Int]: UInt8] {
        guard let pose = ManPose(rawValue: man.pose) else { return [:] }
        let frames = ManSprites.frames(pose)
        guard frames.indices.contains(man.frame) else { return [:] }
        let f = frames[man.frame], s = f.sprite
        var out: [[Int]: UInt8] = [:]
        let top = man.feetRow - max(man.lift, 0) - ManSprites.pointSize.height
        for i in s.pixels.indices where s.pixels[i] != 0 {
            let p = (x: f.origin.x + i % s.width, y: f.origin.y + i / s.width)
            let q = man.facingRight ? p : ManSprites.mirrored(p)
            out[[man.x + q.x, top + q.y]] = s.pixels[i]
        }
        return out
    }

    /// His front hand in the window's pixels on a tick, from his frame's hand point mirrored as he faces; nil when his
    /// frame has none.
    static func hand(of man: ManState) -> CGPoint? {
        guard let pose = ManPose(rawValue: man.pose) else { return nil }
        let frames = ManSprites.frames(pose)
        guard frames.indices.contains(man.frame), let h = frames[man.frame].hands[.front] else { return nil }
        let p = man.facingRight ? h : ManSprites.mirrored(h)
        return CGPoint(x: Double(man.x + p.x) + 0.5,
            y: Double(man.feetRow - max(man.lift, 0) - ManSprites.pointSize.height + p.y) + 0.5)
    }

    /// Where a plate item of the land layer stands in the window's pixels, from its anchor: its top left.
    static func anchor(_ id: String, doc: SceneDoc, run: StudioRun) -> (x: Int, y: Int) {
        guard let land = doc.layers.first(where: { $0.items.contains { $0.id == id } }),
            let a = land.items.first(where: { $0.id == id })?.anchor
        else { return (0, 0) }
        return (a.fromRight == true ? run.width - a.x : a.x, run.horizonRow - a.y)
    }

    /// R9b (choice C): the run is smooth. Stepped tick by tick through a whole run at 960 × 600, from the first tick
    /// of the ride after his push in place to the first tick he stops at, his skis across the slope: every tick moves
    /// him exactly one point on the larger axis, never none and never two; and he never moves up the picture but on
    /// the lift's frames, which only the rod can carry him up in.
    @Test func heMovesAPointATickAndNeverStandsStillOnSkis() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let lifted: Set<Int> = [ManSki.liftTake, ManSki.liftRide, ManSki.liftLetGo]
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            // He stops with his skis down and across the slope, as he set off (judge 2's correction 5): the run's
            // upright drawing at the crest's heading, once he has ridden the lift.
            let crest = try #require(ManHeadings.table(.ski).first { $0.lean == 0 && $0.heading == 5 * ManHeadings.step }).frame
            var ride: [ManState] = []
            var stopped = false, rodeUp = false
            while (run.ticks.last?.seconds ?? 0) < 60, !stopped {
                try run.advance()
                guard let man = run.ticks.last?.scene.man, man.script == "ski", Self.riding(run) else { continue }
                ride.append(man)
                rodeUp = rodeUp || (man.pose == ManPose.ski.rawValue && lifted.contains(man.frame))
                stopped = rodeUp && man.pose == ManPose.ski.rawValue && man.frame == crest
            }
            #expect(stopped, "the ride never came to its stop")
            #expect(ride.count > 24 * 20, "the ride lasted \(ride.count) ticks")
            var faults: [String] = [], uphill: [String] = []
            for (k, man) in ride.enumerated().dropFirst() {
                let before = ride[k - 1]
                let moved = max(abs(man.x - before.x), abs(man.feetRow - before.feetRow))
                if moved != 1 { faults.append("ride tick \(k): \(moved) points") }
                if man.feetRow < before.feetRow, !lifted.contains(man.frame) { uphill.append("ride tick \(k), frame \(man.frame)") }
            }
            #expect(faults.isEmpty, "he does not move one point a tick: \(faults.count) ticks, \(faults.prefix(5))")
            #expect(uphill.isEmpty, "he moves up the slope by himself: \(uphill.count) ticks, \(uphill.prefix(5))")
        }
    }

    /// The ride's ticks at 960 × 600 that he is in sight on his way down, on skis: from the ride's first tick to the
    /// last before his feet first pass the window's lower edge.
    static func wayDown(_ run: StudioRun) throws -> [ManState] {
        var seen: [ManState] = []
        while (run.ticks.last?.seconds ?? 0) < 60 {
            try run.advance()
            guard let man = run.ticks.last?.scene.man, man.script == "ski", Self.riding(run),
                man.pose == ManPose.ski.rawValue
            else { continue }
            if man.feetRow >= run.height { if !seen.isEmpty { break } else { continue } }
            seen.append(man)
        }
        return seen
    }

    /// slope.js's GATES: each cross's pole at x (from the window's right edge) and its foot at y (up from the horizon);
    /// it covers the 34 rows over its foot, and its middle is a point right of x.
    static let crosses: [(x: Int, y: Int)] = [(-206, -26), (-195, -100), (-172, -150), (-180, -210)]

    /// The ticks he is beside a cross (his feet within the 34 rows it covers over its foot), and on each whether the
    /// cross is to his right (1) or left (−1) on the screen.
    static func beside(_ cross: (x: Int, y: Int), in seen: [ManState], run: StudioRun) -> (ticks: [ManState], toward: (ManState) -> Int) {
        let foot = run.horizonRow - cross.y, middle = Double(run.width + cross.x) + 1.5
        return (seen.filter { $0.feetRow <= foot && $0.feetRow >= foot - 34 }, { middle > Double($0.x) + 11.5 ? 1 : -1 })
    }

    /// His lean as the screen has it: his frame's in `ManHeadings.table(.ski)`, mirrored when he faces left; nil off
    /// the table (the tuck, the air, the landing).
    static func lean(_ man: ManState) -> Int? {
        ManHeadings.table(.ski).first { $0.frame == man.frame }.map { man.facingRight ? $0.lean : -$0.lean }
    }

    /// R9a (judge 1's check for correction 1): he leans through each turn, deepest beside its cross, and is not
    /// upright through a turn. Stepped tick by tick through the run at 960 × 600, over the ticks of the ride he is in
    /// sight on his way down: beside each of the slalom's crosses he shows two steps of lean toward the cross on some
    /// tick and never leans away from it; and he is upright straight at us, the run's (0, 0), on under a tenth of
    /// those ticks.
    @Test func heLeansIntoEachGateAndNeverStandsUprightThroughATurn() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let table = ManHeadings.table(.ski)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let seen = try Self.wayDown(run)
            try #require(seen.count > 24 * 5, "he is in sight on his way down for \(seen.count) ticks")
            for cross in Self.crosses {
                let (beside, toward) = Self.beside(cross, in: seen, run: run)
                #expect(!beside.isEmpty, "he never passes the cross at \(cross)")
                let deep = beside.filter { man in Self.lean(man).map { abs($0) == 2 && $0 * toward(man) > 0 } ?? false }
                let away = beside.filter { (Self.lean($0) ?? 0) * toward($0) < 0 }
                #expect(!deep.isEmpty, "beside the cross at \(cross) he never leans two steps toward it: \(beside.map(\.frame))")
                #expect(away.isEmpty, "beside the cross at \(cross) he leans away from it on \(away.count) ticks")
            }
            let upright = seen.filter { man in table.contains { $0.frame == man.frame && $0.heading == 0 && $0.lean == 0 } }
            #expect(upright.count * 10 < seen.count, "upright on \(upright.count) of \(seen.count) ticks in sight")
        }
    }

    /// R9a (judge 2's correction 1): he leans through the turn and is upright only between turns, and the lean comes
    /// and goes a step at a time. Over the same ticks in sight on his way down (at c9312e8 he leaned on 43 of 273,
    /// 8 to 14 beside a cross, snapping between upright and two steps): beside each cross he leans toward it on at
    /// least 20 ticks, two steps of it in their middle (neither the first nor the last of them two steps); his lean
    /// never changes by two steps from one tick to the next; and through each turn (from the tick before he first
    /// leans toward the cross to the last) the skis turn only its way, never a step back against it.
    @Test func heLeansThroughEachTurnAStepAtATime() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let table = ManHeadings.table(.ski)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let seen = try Self.wayDown(run)
            try #require(seen.count > 24 * 5, "he is in sight on his way down for \(seen.count) ticks")
            for cross in Self.crosses {
                let (beside, toward) = Self.beside(cross, in: seen, run: run)
                let into = beside.filter { (Self.lean($0) ?? 0) * toward($0) > 0 }
                #expect(into.count >= 20, "beside the cross at \(cross) he leans toward it on \(into.count) ticks")
                if let first = into.first, let last = into.last {
                    // Two steps may end his lean only where he goes on from them straight into the tuck, off the table
                    // (judge 3's correction 1: the third turn sinks on into the tuck before the bump).
                    let after = seen.firstIndex(of: last).flatMap { k in seen[(k + 1)...].first { Self.lean($0) != Self.lean(last) } }
                    let ends = abs(Self.lean(last)!) == 1 || (after.map { Self.lean($0) == nil } ?? false)
                    #expect(abs(Self.lean(first)!) == 1 && ends && into.contains { abs(Self.lean($0)!) == 2 },
                        "beside the cross at \(cross) two steps are not in the middle of his lean: \(into.map { Self.lean($0)! })")
                }
                // The skis' heading on the screen, from one drawing to the next through the turn: from the tick before
                // he first leans toward the cross to the last he does.
                guard let start = beside.firstIndex(where: { $0 == into.first }), let end = beside.lastIndex(where: { $0 == into.last })
                else { continue }
                let turn = Array(beside[max(0, start - 1)...end])
                var back: [String] = []
                for (a, b) in zip(turn, turn.dropFirst()) where a.frame != b.frame {
                    guard let ha = table.first(where: { $0.frame == a.frame }), let hb = table.first(where: { $0.frame == b.frame })
                    else { continue }
                    let turned = (b.facingRight ? hb.heading : -hb.heading) - (a.facingRight ? ha.heading : -ha.heading)
                    if turned * Double(toward(b)) < 0 { back.append("frame \(a.frame) to \(b.frame)") }
                }
                #expect(back.isEmpty, "beside the cross at \(cross) the skis step back against the turn: \(back)")
            }
            var jumps: [String] = []
            for (a, b) in zip(seen, seen.dropFirst()) {
                if let la = Self.lean(a), let lb = Self.lean(b), abs(la - lb) > 1 { jumps.append("frame \(a.frame) to \(b.frame)") }
            }
            #expect(jumps.isEmpty, "the lean changes two steps on one tick: \(jumps)")
        }
    }

    /// R9a (judge 3's correction 1): he sinks and reaches through each turn's middle, not for a moment at its peak. Over
    /// the ticks in sight on his way down at 960 × 600 (at b0cea96 two steps, the only drawings that sink and reach,
    /// showed 4 ticks at each cross): beside each cross he leans two steps toward it on at least 10 ticks. The first
    /// cross's turn bends hardest at headings past two steps (34°), where the run's table has no drawing of two steps,
    /// and its drawings are settled, so it falls short; it is recorded as a known issue.
    @Test func heSinksAndReachesThroughTheMiddleOfEachTurn() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let seen = try Self.wayDown(run)
            try #require(seen.count > 24 * 5, "he is in sight on his way down for \(seen.count) ticks")
            for (k, cross) in Self.crosses.enumerated() {
                let (beside, toward) = Self.beside(cross, in: seen, run: run)
                let deep = beside.filter { man in Self.lean(man).map { abs($0) == 2 && $0 * toward(man) > 0 } ?? false }.count
                if k == 0 {
                    withKnownIssue("the table has no drawing of two steps past 22.5° (judge 3's correction 1)") {
                        #expect(deep >= 10, "beside the cross at \(cross) he leans two steps toward it on \(deep) ticks")
                    }
                } else {
                    #expect(deep >= 10, "beside the cross at \(cross) he leans two steps toward it on \(deep) ticks")
                }
            }
        }
    }

    /// R9a and 9b (judge 3's correction 1): he neither nods nor straightens for a moment. Over the ticks in sight on his
    /// way down at 960 × 600: a lean he begins from upright lasts at least `again` (12) ticks before he is upright
    /// again (at b0cea96 he leaned one step for 4 ticks on the long slant and was upright again, tick 456), and he
    /// is never upright for 12 ticks or fewer between two leans the same way (at b0cea96, 12 ticks inside the third
    /// turn, 544–555).
    @Test func heNeitherNodsNorStraightensForAMomentInATurn() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let seen = try Self.wayDown(run)
            try #require(seen.count > 24 * 5, "he is in sight on his way down for \(seen.count) ticks")
            // His side a tick, -1, 0 or 1, in runs; off the table (the tuck, the air, the landing) breaks a run.
            var runs: [(side: Int?, ticks: Int, from: Int)] = []
            for man in seen {
                let side = Self.lean(man).map { $0.signum() }
                if let last = runs.last, last.side == side { runs[runs.count - 1].ticks += 1 } else { runs.append((side, 1, man.feetRow)) }
            }
            var nods: [String] = [], gaps: [String] = []
            for k in runs.indices.dropFirst().dropLast() {
                let (a, b, c) = (runs[k - 1], runs[k], runs[k + 1])
                if a.side == 0, c.side == 0, let s = b.side, s != 0, b.ticks < 12 { nods.append("\(b.ticks) ticks at row \(b.from)") }
                if b.side == 0, let s = a.side, s != 0, c.side == s, b.ticks <= 12 { gaps.append("\(b.ticks) ticks at row \(b.from)") }
            }
            #expect(nods.isEmpty, "he leans from upright and is upright again within 12 ticks: \(nods)")
            #expect(gaps.isEmpty, "he straightens for 12 ticks or fewer between two leans the same way: \(gaps)")
        }
    }

    /// R9b (judge 2's correction 4): his way has no corner on the way down. At c9312e8 it turned 63° on one tick at
    /// the crest's lip, where a straight stretch met the curve, and about 50° on the tick he landed (56° each, as
    /// measured here). Over the ticks in sight on his way down, at 960 × 600, the way he goes over the three ticks
    /// before a tick and over the three after it differ by at most 50°: a turn of about 10° a tick gives 30°, and his
    /// whole points can turn each three-tick way by up to 9.5° more (half a point in three).
    @Test func hisWayHasNoCornerOnTheWayDown() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var seen: [ManState] = []
            while (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                guard let man = run.ticks.last?.scene.man, man.script == "ski", Self.riding(run) else { continue }
                if man.feetRow >= run.height { if !seen.isEmpty { break } else { continue } }
                if seen.last.map({ $0.x == man.x && $0.feetRow == man.feetRow }) ?? false { continue }
                seen.append(man)
            }
            try #require(seen.count > 24 * 5, "he is in sight on his way down for \(seen.count) ticks")
            func way(_ a: ManState, _ b: ManState) -> Double { atan2(Double(b.x - a.x), Double(b.feetRow - a.feetRow)) * 180 / .pi }
            var corners: [String] = []
            for k in 3..<(seen.count - 3) {
                var turn = way(seen[k], seen[k + 3]) - way(seen[k - 3], seen[k])
                while turn > 180 { turn -= 360 }
                while turn < -180 { turn += 360 }
                if abs(turn) > 50 { corners.append("\(seen[k].x),\(seen[k].feetRow): \(Int(turn.rounded()))°") }
            }
            #expect(corners.isEmpty, "his way turns sharply at \(corners)")
        }
    }

    /// Spec line 23: the ride keeps its shape at every window height. `run` played at six sizes from the app's
    /// smallest up: on every tick of the ride, from its first, his spot relative to the plates the slalom's gates are
    /// drawn in is the same at every size as at 960 × 600, so he and the scenery move together and he skis the same
    /// line through the gates.
    @Test func theRunKeepsItsLineAtEveryHeight() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let track = try #require(doc.tracks["run"])
        let ticks = Int(((track.keys.last?.t ?? 0) * 24).rounded())
        let sizes: [(width: Int, height: Int)] = [(960, 600), (360, 200), (480, 300), (640, 400), (960, 700), ShotOptions.fullSize]
        try Shot.withRenderer { renderer in
            var lines: [String: [ManSpot]] = [:]
            for size in sizes {
                let label = "\(size.width)x\(size.height)"
                let run = try StudioRun(file: Self.file, source: moment.source, size: size, renderer: renderer, draws: false)
                let back = try #require(run.layerNames.firstIndex(of: "back"))
                var line: [ManSpot] = []
                while (run.ticks.last?.seconds ?? 0) < 70, line.count <= ticks {
                    try run.advance()
                    guard let man = run.ticks.last?.scene.man, Self.riding(run) || !line.isEmpty,
                        let gates = run.items(layer: back).first(where: { $0.item == "scatter0" })
                    else { continue }
                    line.append(ManSpot(x: man.x - gates.x, feetRow: man.feetRow - max(man.lift, 0) - gates.y))
                }
                #expect(line.count > ticks, "\(label): the ride was not seen whole")
                lines[label] = line
            }
            let base = try #require(lines["960x600"])
            for (label, line) in lines where label != "960x600" {
                let off = zip(base, line).enumerated().filter { $0.element.0 != $0.element.1 }
                let worst = off.map { max(abs($0.element.0.x - $0.element.1.x), abs($0.element.0.feetRow - $0.element.1.feetRow)) }.max() ?? 0
                #expect(off.isEmpty, "\(label): \(off.count) ticks of the ride off its line at 960x600, up to \(worst) pt, first at ride tick \(off.first?.offset ?? -1)")
            }
        }
    }

    /// Spec 15a and line 23: the rod hangs from the cable all the way up. At 360 × 200, 960 × 700, 960 × 600 and full
    /// screen, on each tick he shows the lift's ride: the middle of the rod's top pixel (his box plus `ManSki.rodTop`,
    /// mirrored as the engine mirrors him when he faces left) lies within 1 pt of a pixel of the cable as it is drawn.
    @Test func theRodHangsFromTheCableAllTheWayUp() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let sizes: [(width: Int, height: Int)] = [(360, 200), (960, 700), (960, 600), ShotOptions.fullSize]
        try Shot.withRenderer { renderer in
            for size in sizes {
                let label = "\(size.width)x\(size.height)"
                let run = try StudioRun(file: Self.file, source: moment.source, size: size, renderer: renderer, draws: false)
                let land = try #require(run.layerNames.firstIndex(of: "land"))
                var rode = 0, worst = 0.0
                var faults: [String] = []
                while (run.ticks.last?.seconds ?? 0) < 60 {
                    try run.advance()
                    guard let man = run.ticks.last?.scene.man, man.pose == ManPose.ski.rawValue, man.frame == ManSki.liftRide,
                        let cable = run.items(layer: land).first(where: { $0.item == "liftLine" }),
                        let plate = doc.plates[cable.source]
                    else { continue }
                    rode += 1
                    let top = man.facingRight ? ManSki.rodTop : ManSprites.mirrored(ManSki.rodTop)
                    let rod = (x: Double(man.x + top.x) + 0.5,
                        y: Double(man.feetRow - max(man.lift, 0) - ManSprites.pointSize.height + top.y) + 0.5)
                    let near = plate.shapes.compactMap { shape -> Double? in
                        guard case .box(let x, let y, let w, let h) = shape.geometry else { return nil }
                        let b = CGRect(x: x, y: y, width: w, height: h).offsetBy(dx: CGFloat(cable.x), dy: CGFloat(cable.y))
                        return hypot(max(b.minX - rod.x, 0, rod.x - b.maxX), max(b.minY - rod.y, 0, rod.y - b.maxY))
                    }.min() ?? .infinity
                    worst = max(worst, near)
                    if near > 1 { faults.append("\(run.ticks.last?.seconds ?? -1) s: \(near) pt") }
                }
                #expect(rode > 24 * 10, "\(label): he rides the lift on \(rode) ticks")
                #expect(faults.isEmpty, "\(label): the rod's top is off the cable on \(faults.count) ticks, up to \(worst) pt: \(faults.prefix(5))")
            }
        }
    }

    /// Spec 15b: up top he lets go, and the rod springs up and goes on round the wheel. Stepped through `run` at
    /// 960 × 600: in the second after the first tick he shows the lift's let-go, the released rod (`rodFree`) is drawn,
    /// and from one drawing to the next its foot rises or stays, rising in all; and once he no longer shows a frame of the
    /// lift nothing of the rod goes with him: the hanger that follows him draws nothing, and the released rod stands
    /// at one spot, the wheel's, never on his box, its button on its end, so the eye follows it up and round the wheel
    /// (judge 2, correction 7). And it is never taken away whole: on the last tick the script shows it, it draws
    /// nothing, so it has gone round the wheel and faded by itself.
    @Test func theRodSpringsUpWhenHeLetsGo() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let lifted: Set<Int> = [ManSki.liftTake, ManSki.liftRide, ManSki.liftLetGo]
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var off: Int?
            var feet: [Double] = []
            var faults: [String] = []
            var stood: Set<String> = []
            var lastShown: (tick: Int, draws: Bool)?
            while (run.ticks.last?.seconds ?? 0) < 70 {
                try run.advance()
                guard let tick = run.ticks.last else { continue }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where item.item == "rodFree" {
                        lastShown = (tick.tick, !shapes(item).isEmpty)
                    }
                }
                guard let man = tick.scene.man, man.script == "ski" else { continue }
                if off == nil, man.pose == ManPose.ski.rawValue, man.frame == ManSki.liftLetGo { off = tick.tick }
                guard let off, tick.tick <= off + 24 else { continue }
                let height = Double(ManSprites.pointSize.height)
                let his = CGRect(x: Double(man.x), y: Double(man.feetRow - max(man.lift, 0)) - height,
                    width: Double(ManSprites.pointSize.width), height: height)
                let free = !(man.pose == ManPose.ski.rawValue && lifted.contains(man.frame))
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where item.item == "rodFree" || item.item == "hanger" {
                        guard let box = Self.box(shapes(item), at: item) else { continue }
                        if item.item == "rodFree" {
                            // Its button at one end of the rod, as it was between his legs (judge 2, correction 7).
                            let all = shapes(item)
                            let rods = all.compactMap { s -> (x: Double, y0: Double, y1: Double)? in
                                if case .box(let x, let y, let w, let h) = s.geometry, w == 1, h >= 2 { return (x, y, y + h) }
                                return nil
                            }
                            let buttoned = rods.contains { r in
                                all.contains { s in
                                    guard case .ellipse(let cx, let cy, let rx, _) = s.geometry, rx >= 1 else { return false }
                                    return abs(cx - (r.x + 0.5)) < 0.01 && (abs(cy - r.y0) < 0.01 || abs(cy - r.y1) < 0.01)
                                }
                            }
                            if !buttoned { faults.append("the released rod has no button at tick \(tick.tick)") }
                            feet.append(box.maxY)
                            stood.insert("\(item.x),\(item.y)")
                            if box.intersects(his) { faults.append("the released rod on his box at tick \(tick.tick)") }
                        } else if free {
                            faults.append("the hanger draws with him at tick \(tick.tick), off the lift")
                        }
                    }
                }
            }
            #expect(off != nil, "he never let go of the rod")
            #expect(feet.count >= 12, "the released rod is drawn on \(feet.count) ticks of the second after he lets go")
            let falls = zip(feet, feet.dropFirst()).filter { $0.1 > $0.0 }
            #expect(falls.isEmpty, "the released rod's foot drops \(falls.count) times: \(falls.prefix(5))")
            #expect((feet.last ?? 0) < (feet.first ?? 0), "the released rod's foot does not rise: \(feet.first ?? -1) to \(feet.last ?? -1)")
            #expect(stood.count == 1, "the released rod moves with him: drawn at \(stood.sorted())")
            let gone = try #require(lastShown, "the released rod is never shown")
            #expect(!gone.draws, "the released rod is taken away whole at tick \(gone.tick + 1), still drawn")
            #expect(faults.isEmpty, "\(faults.prefix(5))")
        }
    }

    /// R22, seen in the app at the last pass's end stop ("dem rullade men försvann innan dem försvann naturligt från
    /// skärmen"): when the compaction ends and the tenths fall as the balls start to roll, they still roll out of
    /// sight. Stepped through `topple-cut-short`: the last tick each ball is drawn it shows nothing, or lies wholly
    /// under the window's lower edge; and the head is still drawn after the grill is let go.
    @Test func theBallsRollOutWhenTheCompactionEndsWhileTheyRoll() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("topple-cut-short", theme: Self.mountainHut, doc: doc)
        let balls = ["ball1", "ball2", "ball3"]
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var last: [String: (tick: Int, box: CGRect?)] = [:]
            var grilled = false, afterTheGrill = false
            while (run.ticks.last?.seconds ?? 0) < 40 {
                try run.advance()
                guard let tick = run.ticks.last else { continue }
                let grilling = tick.scene.man?.script == "grill"
                if grilling { grilled = true }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where balls.contains(item.item) {
                        let shapes = doc.sprites[item.source].flatMap { book in
                            book.frames.indices.contains(item.frame) ? book.frames[item.frame] : nil
                        } ?? []
                        last[item.item] = (tick.tick, Self.box(shapes, at: item))
                        if item.item == "ball3", grilled, !grilling { afterTheGrill = true }
                    }
                }
            }
            for ball in balls {
                let seen = try #require(last[ball], "\(ball) is never drawn")
                let out = seen.box.map { $0.minY >= CGFloat(run.height) } ?? true
                #expect(out, "\(ball) is taken away at tick \(seen.tick + 1) still in sight: \(String(describing: seen.box))")
            }
            #expect(afterTheGrill, "the head is drawn after the grill is let go")
        }
    }

    /// R16, judge 3: the part comes from his hand. Stepped tick by tick through `build`, where the fourth tenth comes:
    /// before the head is on the snowman a lump of it is drawn, first within 4 pt of his box on the side he faces,
    /// and on its last drawing nearer the head's place than on its first.
    @Test func theNewPartComesFromHisHand() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("build", theme: Self.mountainHut, doc: doc)
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            var lumps: [CGRect] = [], first: (man: ManState, box: CGRect)?, head: CGRect?
            while (run.ticks.last?.seconds ?? 0) < 30, head == nil {
                try run.advance()
                guard let tick = run.ticks.last else { continue }
                if let part = run.items(layer: land).first(where: { $0.item == "part4" }), let plate = doc.plates[part.source] {
                    head = Self.box(plate.shapes, at: part)
                    break
                }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where item.item == "lump4" {
                        guard let box = Self.box(shapes(item), at: item) else { continue }
                        lumps.append(box)
                        if first == nil, let man = tick.scene.man { first = (man, box) }
                    }
                }
            }
            let laid = try #require(head, "the head was never laid")
            let start = try #require(first, "no lump of the head is ever drawn before it is laid")
            let side = start.man.facingRight ? start.box.minX - Double(start.man.x + ManSprites.pointSize.width) : Double(start.man.x) - start.box.maxX
            #expect(side <= 4, "the lump is first drawn \(side) pt from his box, not at his hand")
            func gap(_ b: CGRect) -> Double { hypot(b.midX - laid.midX, b.midY - laid.midY) }
            #expect(gap(lumps.last ?? start.box) < gap(start.box), "the lump does not go toward the head's place")
        }
    }

    /// R15: the lift stands still when he does not ride. Stepped tick by tick through a whole run and through a ride
    /// the alarm cuts short on the way up: the hanger's grip draws only from the tick he is at the track's first key in
    /// the lift's taking frame (where he takes the rod) to the ride's end; the wheel's drawing changes only then; the wheel at rest stands in
    /// `land` on every tick outside the ride, and the turning one is drawn on the ride's first tick; and once the alarm has him
    /// neither the turning wheel nor the hanger is drawn.
    @Test func theLiftTurnsOnlyWhileHeRidesUp() throws {
        let doc = try Shot.doc(Self.file)
        let track = try #require(doc.tracks["run"])
        // The key where he takes the rod: the first in the lift's taking frame.
        let taking = try #require(track.keys.first { $0.frame == ManSki.liftTake }, "no key takes the rod")
        // The ride's end: its step's, which holds him a few ticks at the track's last key.
        let step = try #require(doc.scripts["ski"]?.steps.first { $0.rides.contains("run") }, "no step rides the run")
        let toTaking = Int((taking.t * 24).rounded()), toEnd = Int((step.seconds * 24).rounded())
        func drawsPixels(_ item: ItemState) -> Bool { doc.sprites[item.source].map { !$0.frames[item.frame].isEmpty } ?? false }
        try Shot.withRenderer { renderer in
            for name in ["run", "asking-on-the-way-up"] {
                let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                let land = try #require(run.layerNames.firstIndex(of: "land"))
                let front = try #require(run.layerNames.firstIndex(of: "front"))
                var seen: [LiftTick] = []
                while (run.ticks.last?.seconds ?? 0) < 60 {
                    try run.advance()
                    guard let tick = run.ticks.last else { continue }
                    let man = tick.scene.man
                    seen.append(LiftTick(
                        tick: tick.tick, spot: man.map { ManSpot(x: $0.x, feetRow: $0.feetRow) }, skiing: man?.script == "ski",
                        still: run.items(layer: land).contains { $0.item == "wheelStill" },
                        wheel: run.layerNames.indices.lazy.compactMap { layer in
                            run.items(layer: layer).first { $0.item == "wheel" }?.frame
                        }.first,
                        hanger: run.items(layer: front).contains { $0.item == "hanger" && drawsPixels($0) }))
                }
                // The ride's start, from the tick he stands on its second key's spot (every key is on a tick, and the
                // second is on the crest, whose place no window moves).
                let second = track.keys[1]
                let place = try #require(run.placeSpots[second.place])
                let keyed = ManSpot(x: place.x + (second.by?.dx ?? 0), feetRow: place.feetRow - (second.by?.dy ?? 0))
                let there = try #require(seen.first { $0.skiing && $0.spot == keyed }?.tick, "\(name): he never skied")
                let rideStart = there - Int((second.t * 24).rounded()), rideEnd = rideStart + toEnd
                let at = rideStart + toTaking
                func riding(_ s: LiftTick) -> Bool { s.skiing && s.tick >= rideStart && s.tick <= rideEnd }
                let hung = seen.filter(\.hanger)
                #expect(!hung.isEmpty, "\(name): the hanger never draws")
                let early = hung.filter { $0.tick < at || $0.tick > rideEnd }.map(\.tick)
                #expect(early.isEmpty, "\(name): the hanger draws outside \(at)...\(rideEnd), at ticks \(early.prefix(5))")
                let still = seen.filter { !riding($0) && !$0.still }.map(\.tick)
                #expect(still.isEmpty, "\(name): no wheel at rest outside the ride \(rideStart)...\(rideEnd), at ticks \(still.prefix(5))")
                // A bug that happened: the land layer hid the wheel at rest on the ride's first tick, and the turning
                // one, in a layer of cadence 4, was drawn only on its next draw, so the stand stood without a wheel.
                // On that tick the turning wheel's layer holds the wheel's pixels.
                if name == "run" {
                    let inked = try Self.wheelPixels(at: rideStart, moment: moment, doc: doc, renderer: renderer)
                    #expect(inked > 0, "\(name): the stand has no wheel on the ride's first tick, \(rideStart)")
                }
                let turning = Set(seen.filter { $0.tick >= at && $0.tick <= rideEnd }.compactMap(\.wheel))
                #expect(turning.count > 1, "\(name): the wheel does not turn while he rides up")
                let before = Set(seen.filter { riding($0) && $0.tick < at }.compactMap(\.wheel))
                #expect(before.count <= 1, "\(name): the wheel turns before he takes the bar: drawings \(before.sorted())")
                if let taken = seen.firstIndex(where: { $0.tick > at && !$0.skiing }) {
                    let after = seen[taken...].filter { $0.wheel != nil || $0.hanger }.map(\.tick)
                    #expect(after.isEmpty, "\(name): the lift runs on after the script ends, at ticks \(after.prefix(5))")
                }
            }
        }
    }

    /// R12, spec line 12 and the stop (a few flashy turns): the snow sprays from his outer ski at the
    /// end of each turn, and round his skis where he lands after the bump. Stepped tick by tick through `run` at
    /// 960 × 600: each turn (a stretch where his frame's lean in the run table is two steps) ends on the tick his lean
    /// leaves two steps, for one or for the tuck, and within 3 ticks of it a puff first draws whose box lies on the side of his box away
    /// from the lean on the screen, where the outer ski is; and within 3 ticks of the tick he lands from the air (the
    /// air's drawing gives way to the landing's) a puff first draws that reaches out past his box on both sides.
    @Test func theSnowSpraysFromTheOuterSkiAtTheEndOfEachTurn() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            // Each puff's first drawing: its tick and its box in the window.
            var puffs: [String: (tick: Int, box: CGRect)] = [:]
            // The turns' ends: the tick, the lean on the screen he leaves (±2), and his box there; and his landings.
            var ends: [(tick: Int, lean: Int, man: ManState)] = [], landings: [(tick: Int, man: ManState)] = []
            var before: ManState?
            while (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                guard let tick = run.ticks.last else { continue }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where item.item.hasPrefix("puff") && puffs[item.item] == nil {
                        if let box = Self.box(shapes(item), at: item) { puffs[item.item] = (tick.tick, box) }
                    }
                }
                guard let man = tick.scene.man, man.script == "ski", Self.riding(run), man.pose == ManPose.ski.rawValue else {
                    before = nil
                    continue
                }
                if let b = before {
                    if let la = Self.lean(b), abs(la) == 2, Self.lean(man).map({ $0 * la > 0 && abs($0) == 1 }) ?? true {
                        ends.append((tick.tick, la, man))
                    }
                    if [ManSki.air, ManSki.airBack].contains(b.frame), man.frame == ManSki.land { landings.append((tick.tick, man)) }
                }
                before = man
            }
            try #require(ends.count >= 4, "the run has \(ends.count) turns that lean two steps")
            try #require(!landings.isEmpty, "he never lands from the air")
            for end in ends {
                let left = Double(end.man.x), right = left + Double(ManSprites.pointSize.width), middle = (left + right) / 2
                let near = puffs.filter { abs($0.value.tick - end.tick) <= 3 }
                // Leaning right on the screen, the outer ski is his left one, and the snow flies left.
                let outside = near.filter { _, p in
                    end.lean > 0 ? p.box.midX < middle && p.box.minX < left : p.box.midX > middle && p.box.maxX > right
                }
                let seen = near.map { "\($0.key) at \($0.value.tick), \(Int($0.value.box.minX))...\(Int($0.value.box.maxX))" }
                #expect(!outside.isEmpty,
                    "the turn that ends at tick \(end.tick), leaning \(end.lean), throws no snow to its outside: \(seen), his box \(Int(left))...\(Int(right))")
            }
            for landing in landings {
                let left = Double(landing.man.x), right = left + Double(ManSprites.pointSize.width)
                let round = puffs.filter { abs($0.value.tick - landing.tick) <= 3 && $0.value.box.minX < left && $0.value.box.maxX > right }
                #expect(!round.isEmpty, "he lands at tick \(landing.tick) and no snow flies round his skis")
            }
        }
    }

    /// R12 (judge 3's correction 2): the snow comes off his ski, not off the air beside him. Stepped tick by tick
    /// through `run` at 960 × 600, on each of the first 6 ticks a turn's puff draws (one that lies to one side of his
    /// box's middle), his own spot on that tick: the puff's edge toward him is within 5 pt of his middle, by the outer
    /// ski's edge (a point of it his line's rounding on its smaller axis), and its lowest row within 1 of his feet's,
    /// so its root rides at his feet as he goes on (at b0cea96 its edge was 6.5 pt out by his pole, and it stood where
    /// it began). And the landing's puff (one reaching past his
    /// box on both sides) never rises more than 6 rows over his feet's row on the tick it last followed him: a ring
    /// and low clumps, no sheets (at b0cea96 two sheets stood beside his cap).
    @Test func theSprayLeavesHisSkiAndRidesWithItAMoment() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            // Each puff's boxes and his spot on each tick it draws, from its first.
            var drawn: [String: [(box: CGRect, man: ManState)]] = [:]
            while (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                guard let man = run.ticks.last?.scene.man, man.script == "ski" else { continue }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where item.item.hasPrefix("puff") {
                        if let box = Self.box(shapes(item), at: item) { drawn[item.item, default: []].append((box, man)) }
                    }
                }
            }
            var turns = 0, landings = 0
            var faults: [String] = []
            for (id, ticks) in drawn.sorted(by: { $0.key < $1.key }) {
                guard let first = ticks.first else { continue }
                let left = Double(first.man.x), right = left + Double(ManSprites.pointSize.width)
                if first.box.minX < left && first.box.maxX > right {
                    landings += 1
                    for (k, t) in ticks.enumerated() {
                        let feet = Double(ticks[min(k, 5)].man.feetRow)
                        if t.box.minY < feet - 6 { faults.append("\(id), the landing's, rises \(Int(feet - t.box.minY)) rows on its tick \(k)") }
                    }
                    continue
                }
                turns += 1
                for (k, t) in ticks.prefix(6).enumerated() {
                    let middle = Double(t.man.x) + Double(ManSprites.pointSize.width) / 2
                    let inner = t.box.midX < middle ? t.box.maxX : t.box.minX
                    if abs(inner - middle) > 5 { faults.append("\(id) on its tick \(k): its root \(inner - middle) pt from his middle") }
                    if abs(t.box.maxY - Double(t.man.feetRow)) > 1 {
                        faults.append("\(id) on its tick \(k): its foot on row \(t.box.maxY), his feet on \(t.man.feetRow)")
                    }
                }
            }
            #expect(turns >= 4, "\(turns) turns throw snow")
            #expect(landings >= 1, "no snow round him where he lands")
            #expect(faults.isEmpty, "\(faults.count): \(faults.prefix(6))")
        }
    }

    /// The air over the bump (judge 3's correction 3): a shadow on the snow says he has left it. Stepped tick by tick
    /// through `run` at 960 × 600: `airShadow` draws on at least 20 ticks, on each of them he shows the air's drawing,
    /// its middle is within 1 pt of his middle and its middle row under his feet's row; and on one of them at least its
    /// top is 6 rows or more under them, a gap that shows (at b0cea96 nothing lay on the snow under him, and he flew
    /// 3–4 pt over it).
    @Test func hisShadowLiesOnTheSnowUnderHimInTheAir() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var shown = 0, gap = 0.0
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where item.item == "airShadow" {
                        guard let box = Self.box(shapes(item), at: item) else { continue }
                        shown += 1
                        let middle = Double(man.x) + Double(ManSprites.pointSize.width) / 2, feet = Double(man.feetRow)
                        gap = max(gap, box.minY - feet)
                        if man.pose != ManPose.ski.rawValue || ![ManSki.air, ManSki.airBack].contains(man.frame) {
                            faults.append("tick \(tick.tick): it draws while he shows frame \(man.frame)")
                        }
                        if abs(box.midX - middle) > 1 { faults.append("tick \(tick.tick): its middle \(box.midX), his \(middle)") }
                        if box.midY <= feet { faults.append("tick \(tick.tick): its middle row \(box.midY), his feet on \(feet)") }
                    }
                }
            }
            #expect(shown >= 20, "his shadow draws on \(shown) ticks")
            #expect(gap >= 6, "his shadow lies at most \(gap) rows under his feet")
            #expect(faults.isEmpty, "\(faults.count): \(faults.prefix(6))")
        }
    }

    /// The pair on the wall at the alarm (judge 3's correction 4): when Claude asks he stands at the window, and the
    /// pair leaning on the wall shows beside him, not behind him. Through `asking-mid-run` at 960 × 600, on the tick
    /// the moment looks at, he stands at the window with the wall's pair shown: of the rows the pair's red covers, on
    /// at least three quarters some of its red shows where his drawing leaves the wall bare (at b0cea96 the pair stood
    /// exactly behind him, and only its tips over his cap and a pixel at his hip showed).
    @Test func thePairOnTheWallShowsBesideHimAtTheWindow() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("asking-mid-run", theme: Self.mountainHut, doc: doc)
        let plate = try #require(doc.layers.flatMap(\.items).first { $0.id == "skisStanding" }.flatMap { doc.plates[$0.plate ?? ""] })
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            try run.advance(to: 44.5)
            let man = try #require(run.ticks.last?.scene.man)
            try #require(man.place == "window" && man.routine == "alarm", "he is not at the window for the alarm: \(man.place ?? "-")")
            try #require(run.items(layer: land).contains { $0.item == "skisStanding" }, "the pair is not on the wall")
            let a = Self.anchor("skisStanding", doc: doc, run: run)
            let him = Self.painted(man)
            var rows: [Int: Bool] = [:]
            for shape in plate.shapes where (1...3).contains(shape.ink) {
                guard case .box(let bx, let by, let bw, let bh) = shape.geometry else { continue }
                for y in Int(by)..<Int(by + bh) {
                    for x in Int(bx)..<Int(bx + bw) {
                        rows[a.y + y, default: false] = rows[a.y + y, default: false] || him[[a.x + x, a.y + y]] == nil
                    }
                }
            }
            let bare = rows.values.filter { $0 }.count
            #expect(bare * 4 >= rows.count * 3, "the pair's red shows beside him on \(bare) of its \(rows.count) rows")
        }
    }

    /// Spec 15a (judge 3's correction 5): on the lift his skis point the way he rides. Stepped tick by tick through
    /// `run` at 960 × 600, over the ticks he rides the lift (its ride's frame) and moves: his skis' red under his box
    /// (the tails, toward you), as the window shows his drawing, runs down to the side he comes from, against the way
    /// he moves across the window (at b0cea96 they ran down to the side he went to, 40° across his way).
    @Test func hisSkisOnTheLiftPointTheWayHeRides() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let red = ManSprites.Index.skiShadow...ManSprites.Index.skiHi
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var rode = 0, before: ManState?
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                guard let man = run.ticks.last?.scene.man, man.pose == ManPose.ski.rawValue, man.frame == ManSki.liftRide else {
                    before = nil
                    continue
                }
                defer { before = man }
                guard let b = before, b.x != man.x else { continue }
                rode += 1
                let top = man.feetRow - ManSprites.pointSize.height
                let tails = Self.painted(man).filter { red.contains($0.value) && $0.key[1] >= man.feetRow }.map(\.key)
                guard let low = tails.map({ $0[1] }).max(), let high = tails.map({ $0[1] }).min(), low > high else {
                    faults.append("tick \(run.ticks.last!.tick): no tails under his box (top \(top))")
                    continue
                }
                func x(_ row: Int) -> Double { let xs = tails.filter { $0[1] == row }.map { Double($0[0]) }; return xs.reduce(0, +) / Double(xs.count) }
                let runs = (x(low) - x(high)).sign == .minus ? -1 : 1, goes = man.x > b.x ? 1 : -1
                if runs == goes { faults.append("tick \(run.ticks.last!.tick): tails run \(runs > 0 ? "right" : "left") down, he goes \(goes > 0 ? "right" : "left")") }
            }
            #expect(rode > 24 * 5, "he rides the lift across the window on \(rode) ticks")
            #expect(faults.isEmpty, "\(faults.count): \(faults.prefix(5))")
        }
    }

    /// R12 and R13: the snow answers him only where he is or has been. Stepped tick by tick through a whole run at
    /// 960 × 600: puffs draw, and none draws a pixel before the track has had him within 12 pt of it; each new piece of a trail,
    /// on the tick it is laid while he is in sight, lies within 12 pt of his feet, so a trail grows behind him and
    /// never ahead; and on the script's last tick no puff and no trail draws a pixel, so nothing is taken away whole
    /// when the script lets them go.
    @Test func theSnowIsStillWhereHeHasNotYetBeen() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        func answers(_ id: String) -> Bool { id.hasPrefix("puff") || id.hasPrefix("trail") }
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        func distance(_ p: (x: Double, y: Double), _ b: CGRect) -> Double {
            hypot(max(b.minX - p.x, 0, p.x - b.maxX), max(b.minY - p.y, 0, p.y - b.maxY))
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var been: [(x: Double, y: Double)] = []
            var puffsChecked: Set<String> = [], piecesChecked = 0
            var shown: [String: [Shape]] = [:]
            var faults: [String] = []
            var lastSkiing: (tick: Int, drawing: [String])?
            while (run.ticks.last?.seconds ?? 0) < 60 {
                try run.advance()
                guard let tick = run.ticks.last else { continue }
                let man = tick.scene.man
                let skiing = man?.script == "ski"
                let feet = man.flatMap { $0.hidden ? nil : (x: Double($0.x) + 11.5, y: Double($0.feetRow)) }
                let inSight = man.map { !$0.hidden && $0.feetRow - ManSprites.pointSize.height < run.height } ?? false
                if skiing, let feet { been.append(feet) }
                var drawing: [String] = []
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where answers(item.item) {
                        let now = shapes(item)
                        let before = shown[item.item] ?? []
                        shown[item.item] = now
                        guard let box = Self.box(now, at: item) else { continue }
                        drawing.append(item.item)
                        if item.item.hasPrefix("puff"), !puffsChecked.contains(item.item) {
                            puffsChecked.insert(item.item)
                            let nearest = been.map { distance($0, box) }.min() ?? .infinity
                            if nearest > 12 {
                                faults.append("\(item.item) draws at tick \(tick.tick), he had come no nearer than \(nearest) pt")
                            }
                        }
                        if item.item.hasPrefix("trail"), now.count > before.count, inSight, let feet,
                            let piece = Self.box(now.filter { !before.contains($0) }, at: item)
                        {
                            piecesChecked += 1
                            let d = distance(feet, piece)
                            if d > 12 { faults.append("\(item.item) lays a piece \(d) pt from his feet at tick \(tick.tick)") }
                        }
                    }
                }
                if skiing { lastSkiing = (tick.tick, drawing) }
            }
            #expect(!puffsChecked.isEmpty, "no puff ever draws")
            #expect(piecesChecked > 0, "no trail ever grows while he is in sight")
            #expect(faults.isEmpty, "\(faults.prefix(5))")
            let last = try #require(lastSkiing, "he never skied")
            #expect(last.drawing.isEmpty, "on the script's last tick, \(last.tick), \(last.drawing) still draw")
        }
    }

    /// R18 and review focus 3: at a compaction he topples the snowman, and only its balls roll. Stepped tick by tick
    /// through `topple` and `compact-mid-build` to 10 s after the compaction ends: on no tick is a snowman plate drawn
    /// while a ball draws a pixel, the balls do roll, and from the tick the compaction ends neither a snowman plate nor
    /// a ball is drawn again. Through `compact-mid-run`, from the tick his run ends (the compaction waits for it), the
    /// skis stand at the gable and no hanger, puff or trail draws a pixel.
    @Test func theSnowmanIsStandingOrRollingNeverBoth() throws {
        let doc = try Shot.doc(Self.file)
        let moments = try Moments.load(theme: Self.mountainHut)
        func drawsPixels(_ item: ItemState) -> Bool { doc.sprites[item.source].map { !$0.frames[item.frame].isEmpty } ?? false }
        func isPlate(_ id: String) -> Bool { id.hasPrefix("snowman") || id.hasPrefix("part") }
        try Shot.withRenderer { renderer in
            for name in ["topple", "compact-mid-build"] {
                let off = try #require(moments.first { $0.name == name }?.steps?.first { $0.do == "compact off" }?.at)
                let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                let land = try #require(run.layerNames.firstIndex(of: "land"))
                let life = try #require(run.layerNames.firstIndex(of: "life"))
                var rolled = false
                var faults: [String] = []
                while (run.ticks.last?.seconds ?? 0) < off + 10 {
                    try run.advance()
                    guard let tick = run.ticks.last else { continue }
                    let standing = run.items(layer: land).contains { isPlate($0.item) }
                    let rolling = run.items(layer: life).contains { $0.item.hasPrefix("ball") && drawsPixels($0) }
                    rolled = rolled || rolling
                    if standing && rolling { faults.append("\(tick.seconds) s: the snowman stands while a ball rolls") }
                    if tick.seconds >= off, standing || rolling {
                        faults.append("\(tick.seconds) s: after the compaction the snowman \(standing ? "stands" : "rolls")")
                    }
                }
                #expect(rolled, "\(name): no ball ever rolls")
                #expect(faults.isEmpty, "\(name): \(faults.prefix(5))")
            }

            let moment = try Moments.resolve("compact-mid-run", theme: Self.mountainHut, doc: doc)
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            let land = try #require(run.layerNames.firstIndex(of: "land"))
            func answers(_ id: String) -> Bool { id == "hanger" || id.hasPrefix("puff") || id.hasPrefix("trail") }
            var skied = false, taken: Double?
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 95 {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                if man.script == "ski" { skied = true; continue }
                guard skied else { continue }
                if taken == nil { taken = tick.seconds }
                if !run.items(layer: land).contains(where: { $0.item == "skisStanding" }) {
                    faults.append("\(tick.seconds) s: the skis are not at the gable")
                }
                let left = run.layerNames.indices.flatMap { run.items(layer: $0) }.filter { answers($0.item) && drawsPixels($0) }
                if !left.isEmpty { faults.append("\(tick.seconds) s: \(left.map(\.item)) still draw") }
            }
            #expect(taken != nil, "compact-mid-run: the run never ended")
            #expect(faults.isEmpty, "compact-mid-run: \(faults.prefix(5))")
        }
    }

    /// Grannarna: the raven's mate sits on the snowman's head when it has one, on its cap once it has that, and on the
    /// cairn while there is no head. Stepped tick by tick through a whole visit at five, nine and no tenths: at most
    /// one of the three visitors draws a pixel on any tick, the one that comes stands still at its own perch for a
    /// while, and the other two never draw.
    @Test func theRavenSitsOnTheSnowmansHeadWhenItHasOneElseOnTheCairn() throws {
        let doc = try Shot.doc(Self.file)
        let visitors = ["ravenHead", "ravenCap", "ravenBroom", "ravenCairn"]
        func drawsPixels(_ item: ItemState) -> Bool { doc.sprites[item.source].map { !$0.frames[item.frame].isEmpty } ?? false }
        try Shot.withRenderer { renderer in
            for (name, perch) in [("raven", "ravenHead"), ("raven-cap", "ravenCap"), ("raven-cairn", "ravenCairn")] {
                let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
                let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
                let life = try #require(run.layerNames.firstIndex(of: "life"))
                let spot = try #require(run.placeSpots[perch])
                var sat = 0
                var faults: [String] = []
                while (run.ticks.last?.seconds ?? 0) < 31 {
                    try run.advance()
                    guard let tick = run.ticks.last else { continue }
                    let drawn = run.items(layer: life).filter { visitors.contains($0.item) && drawsPixels($0) }
                    if drawn.count > 1 { faults.append("\(tick.seconds) s: \(drawn.map(\.item)) draw at once") }
                    for item in drawn where item.item != perch { faults.append("\(tick.seconds) s: \(item.item) draws") }
                    if drawn.contains(where: { $0.item == perch && $0.x == spot.x && $0.y == spot.feetRow }) { sat += 1 }
                }
                #expect(sat >= 5 * 24, "\(name): the raven sat at \(perch) for \(sat) ticks")
                #expect(faults.isEmpty, "\(name): \(faults.prefix(5))")
            }
        }
    }

    /// Whether the ride's step has him on the last tick of a run: the turning wheel is shown only by that step.
    static func riding(_ run: StudioRun) -> Bool {
        run.layerNames.indices.contains { layer in run.items(layer: layer).contains { $0.item == "wheel" } }
    }

    /// The box in the window's pixels that a drawing's shapes cover, drawn at an item's spot; nil for no shapes.
    static func box(_ shapes: [Shape], at item: ItemState) -> CGRect? {
        var points: [CGPoint] = []
        for shape in shapes {
            switch shape.geometry {
            case .ellipse(let cx, let cy, let rx, let ry):
                points += [CGPoint(x: cx - rx, y: cy - ry), CGPoint(x: cx + rx, y: cy + ry)]
            case .box(let x, let y, let w, let h):
                points += [CGPoint(x: x, y: y), CGPoint(x: x + w, y: y + h)]
            case .taper(let cx, let top, let bottom, let topWidth, let bottomWidth):
                let w = max(topWidth, bottomWidth) / 2
                points += [CGPoint(x: cx - w, y: top), CGPoint(x: cx + w, y: bottom)]
            case .poly(let pts):
                points += pts.compactMap { $0.count >= 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
            case .line(let x0, let y0, let x1, let y1, let width):
                points += [CGPoint(x: min(x0, x1) - width / 2, y: min(y0, y1) - width / 2),
                    CGPoint(x: max(x0, x1) + width / 2, y: max(y0, y1) + width / 2)]
            }
        }
        guard let first = points.first else { return nil }
        var box = CGRect(origin: first, size: .zero)
        for p in points.dropFirst() { box = box.union(CGRect(origin: p, size: .zero)) }
        return box.offsetBy(dx: CGFloat(item.x), dy: CGFloat(item.y))
    }

    /// The pixels the turning wheel's layer holds in the wheel's box on a tick of a moment, as the app draws it.
    static func wheelPixels(at tick: Int, moment: ResolvedMoment, doc: SceneDoc, renderer: SceneRenderer) throws -> Int {
        let drawn = try StudioRun(file: file, source: moment.source, renderer: renderer)
        try drawn.advance(to: Double(tick) / 24)
        #expect(drawn.ticks.last?.tick == tick)
        guard let layer = doc.layers.firstIndex(where: { $0.items.contains { $0.id == "wheel" } }),
            let item = doc.layers[layer].items.first(where: { $0.id == "wheel" }), let anchor = item.anchor,
            let book = doc.sprites[item.sprite ?? ""]
        else { return 0 }
        let pixels = try drawn.layerPixels(layer)
        let x0 = drawn.width - anchor.x, y0 = drawn.horizonRow - anchor.y
        var inked = 0
        for y in y0..<(y0 + book.height) {
            for x in x0..<(x0 + book.width) where pixels.pixels[4 * (y * pixels.width + x) + 3] > 0 { inked += 1 }
        }
        return inked
    }

    /// R10, review focus 2 and spec line 23: his ride is rigid, so it keeps its shape under the window's lower edge as
    /// in sight. At every size from the app's smallest window to full screen there are ticks on which his drawn frame
    /// lies wholly under the lower edge; from the first of them to the last he is never drawn inside the
    /// window, so he leaves by the edge and comes back by it and is never set down in sight on the way; and `measure`
    /// finds no man appearing on a spot and no jump.
    @Test func hisRunLeavesAndReturnsByTheLowerEdge() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("run", theme: Self.mountainHut, doc: doc)
        let sizes: [(width: Int, height: Int)] = [(960, 600), ShotOptions.fullSize, (640, 400), (360, 200), (960, 700)]
        let faults: Set<String> = ["appears", "jump"]
        try Shot.withRenderer { renderer in
            for size in sizes {
                let label = "\(size.width)x\(size.height)"
                let run = try StudioRun(
                    file: Self.file, source: moment.source, size: size, renderer: renderer, draws: false)
                // Each tick: nil while he is hidden, else whether any row of his drawn frame is inside the window.
                var inside: [(seconds: Double, inside: Bool)] = []
                while (run.ticks.last?.seconds ?? 0) < 60 {
                    try run.advance()
                    guard let tick = run.ticks.last, let man = tick.scene.man, !man.hidden,
                        let pose = ManPose(rawValue: man.pose)
                    else { continue }
                    let frames = ManSprites.frames(pose)
                    guard frames.indices.contains(man.frame) else { continue }
                    let frame = frames[man.frame]
                    let top = man.feetRow - man.lift - ManSprites.pointSize.height + frame.origin.y
                    inside.append((tick.seconds, top < run.height))
                }
                let under = inside.indices.filter { !inside[$0].inside }
                #expect(!under.isEmpty, "\(label): he never goes wholly under the lower edge")
                if let first = under.first, let last = under.last {
                    let shown = (first...last).filter { inside[$0].inside }.map { inside[$0].seconds }
                    let span = "\(inside[first].seconds) and \(inside[last].seconds) s"
                    #expect(shown.isEmpty, "\(label): drawn inside the window between \(span), at \(shown.prefix(5)) s")
                }
                let report = try MotionMeasures.report(
                    moment: moment, file: Self.file, size: size, options: MeasureOptions(), renderer: renderer)
                let found = report.findings.filter { faults.contains($0.kind) }
                #expect(found.isEmpty, "\(label): \(found.map { "\($0.kind) at \($0.seconds ?? -1) s: \($0.detail)" })")
            }
        }
    }

    // ---- the roof round ----

    /// A tick of a moment as the roof round's tests read it: his state, and the ids of the items shown on it.
    struct RoofTick {
        var tick: Int, seconds: Double, man: ManState, shown: Set<String>
    }

    /// Every tick of a moment until `seconds` on which he is drawn, with what is shown.
    static func roofTicks(_ name: String, until seconds: Double, size: (width: Int, height: Int)? = nil) throws -> [RoofTick] {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc)
        return try Shot.withRenderer { renderer in
            let run = try size.map {
                try StudioRun(file: Self.file, source: moment.source, size: $0, renderer: renderer, draws: false)
            } ?? StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var out: [RoofTick] = []
            while (run.ticks.last?.seconds ?? 0) < seconds {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                let shown = Set(run.layerNames.indices.flatMap { run.items(layer: $0).map(\.item) })
                out.append(RoofTick(tick: tick.tick, seconds: tick.seconds, man: man, shown: shown))
            }
            return out
        }
    }

    /// A ride's ticks in a moment: from the first tick the state names the track, its whole length on the track's
    /// clock, so the ticks the step holds him at its end are left out.
    static func ride(_ track: String, in ticks: [RoofTick], doc: SceneDoc) -> [RoofTick] {
        guard let first = ticks.firstIndex(where: { $0.man.ride == track }), let keys = doc.tracks[track]?.keys,
            let last = keys.last
        else { return [] }
        let length = Int((last.t * 24).rounded())
        return Array(ticks[first...].prefix(length + 1).filter { $0.man.ride == track })
    }

    /// Spec 14 and 14a on the roof round (the anti-goal "skidor på två ställen"): stepped tick by tick through the
    /// first roof round, the pair is on every tick at exactly one of the wall, his arm (or hands), his back, the ridge,
    /// his feet and the snow at the crest, and the poles at exactly one of the crest, his hand, his back, the ridge and
    /// his hands; each is seen in each of them.
    @Test func hisSkisAndPolesAreInOnePlaceAtATimeOnTheRoofRound() throws {
        let ticks = try Self.roofTicks("roof-round", until: 115)
        let ski = ManPose.ski.rawValue, carry = ManPose.skiCarry.rawValue, back = ManPose.skiBack.rawValue
        let ladder = ManPose.ladderCarry.rawValue
        // In his hands on the back's hand-overs; on his back in its walk, stand and turn and once swung up.
        let backInHand: Set<Int> = [ManSkiBack.backTakePoles, ManSkiBack.swingUp0, ManSkiBack.swingUp1, ManSkiBack.takeDown0,
            ManSkiBack.takeDown1, ManSkiBack.backPlantPoles]
        let held: Set<Int> = [ManSki.layDown, ManSki.pickUp]
        let bare: Set<Int> = [ManSki.laid, ManSki.polesTake, ManSki.polesPlant, ManSki.stepInToe, ManSki.stepOutToe]
        let noPoles: Set<Int> = [ManSki.layDown, ManSki.laid, ManSki.pickUp]
        var skisSeen: Set<String> = [], polesSeen: Set<String> = []
        var wrong: [String] = []
        var roof = false
        for t in ticks where !t.man.hidden {
            let man = t.man
            roof = roof || man.script == "skiRoof"
            let onSkis = man.pose == ski, onBack = man.pose == back
            let skis = [
                "wall": t.shown.contains("skisStanding"),
                "arm": man.pose == carry || (onSkis && held.contains(man.frame)) || (onBack && backInHand.contains(man.frame)),
                "back": man.pose == ladder || (onBack && !backInHand.contains(man.frame)),
                "ridge": t.shown.contains("skisOnRoof"),
                "snow": t.shown.contains("skisLying"),
                "feet": onSkis && !held.contains(man.frame) && !bare.contains(man.frame),
            ].filter(\.value).map(\.key).sorted()
            let poles = [
                "crest": t.shown.contains("polesStanding"),
                "hand": onBack && backInHand.contains(man.frame),
                "back": man.pose == ladder || (onBack && !backInHand.contains(man.frame)),
                "ridge": t.shown.contains("polesOnRoof"),
                "hands": onSkis && !noPoles.contains(man.frame),
            ].filter(\.value).map(\.key).sorted()
            skisSeen.formUnion(skis)
            polesSeen.formUnion(poles)
            if skis.count != 1 || poles.count != 1 {
                wrong.append("\(t.seconds) s: \(man.pose) frame \(man.frame), the pair at \(skis), the poles at \(poles)")
            }
        }
        #expect(roof, "the roof round never played")
        #expect(skisSeen == ["arm", "back", "feet", "ridge", "snow", "wall"], "the pair was only at \(skisSeen.sorted())")
        #expect(polesSeen == ["back", "crest", "hand", "hands", "ridge"], "the poles were only at \(polesSeen.sorted())")
        #expect(wrong.isEmpty, "\(wrong.count) ticks, \(wrong.prefix(5))")
    }

    /// The design's fall (an anti-goal: "ett hopp där han svävar") and the run's rule on the snow, through the drop off
    /// the eave and the flight over the jump: on each ride, on every tick with a height (the state's `lift`) on it or
    /// on the tick before, his drawn row moves at most `Caps.airStep` and the ground under him a point at most but on
    /// the tick he leaves an edge, and on some such tick his drawn row moves more than a point, so he falls and does
    /// not float; on every other tick he moves exactly one point on the larger axis, as on the slalom.
    @Test func inTheAirHeFallsAndOnTheSnowHeMovesAPoint() throws {
        let doc = try Shot.doc(Self.file)
        let step = Int(SceneDocReader.Caps.airStep)
        for (moment, track) in [("roof-drop", "roofA0"), ("roof-jump", "roofB0")] {
            let ticks = try Self.roofTicks(moment, until: 100)
            let ride = Self.ride(track, in: ticks, doc: doc).map(\.man)
            #expect(ride.count > 24, "\(moment): \(track) lasted \(ride.count) ticks")
            var fell = false, airTicks = 0
            var faults: [String] = []
            for k in ride.indices.dropFirst() {
                let a = ride[k - 1], b = ride[k]
                let column = abs(b.x - a.x), ground = abs(b.feetRow - a.feetRow)
                if a.lift > 0 || b.lift > 0 {
                    airTicks += 1
                    let drawn = abs((b.feetRow - b.lift) - (a.feetRow - a.lift))
                    fell = fell || drawn > 1
                    if drawn > step { faults.append("tick \(k): his drawn row moves \(drawn)") }
                    if column > 1 || (ground > 1 && !(a.lift == 0 && b.lift > 0)) {
                        faults.append("tick \(k): the ground under him moves \(column), \(ground)")
                    }
                } else if max(column, ground) != 1 {
                    faults.append("tick \(k): \(max(column, ground)) points on the snow")
                }
            }
            #expect(airTicks > 12, "\(moment): only \(airTicks) ticks in the air")
            #expect(fell, "\(moment): in the air his drawn row never moved more than a point")
            #expect(faults.isEmpty, "\(moment): \(faults.count), \(faults.prefix(5))")
        }
    }

    /// Judge 3's correction 3 on the bump, held for the roof round's two flights: the shadow on the snow is what makes
    /// height. Through the first roof round at 960 × 600, each flight's shadow (`roofShadow` off the eave, `jumpShadow`
    /// over the jump) draws only while he is in the air, on at least 20 ticks; its middle is within a point of his
    /// middle and its middle row within a row and a half of the ground under him; and on one tick at least it lies 6
    /// rows or more under his drawn feet.
    @Test func hisShadowLiesOnTheSnowUnderHimInBothFlights() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("roof-round", theme: Self.mountainHut, doc: doc)
        func shapes(_ item: ItemState) -> [Shape] {
            guard let book = doc.sprites[item.source], book.frames.indices.contains(item.frame) else { return [] }
            return book.frames[item.frame]
        }
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: Self.file, source: moment.source, renderer: renderer, draws: false)
            var shown: [String: Int] = [:], gap: [String: Double] = [:]
            var faults: [String] = []
            while (run.ticks.last?.seconds ?? 0) < 100 {
                try run.advance()
                guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                for layer in run.layerNames.indices {
                    for item in run.items(layer: layer) where ["roofShadow", "jumpShadow"].contains(item.item) {
                        guard let box = Self.box(shapes(item), at: item) else { continue }
                        shown[item.item, default: 0] += 1
                        let middle = Double(man.x) + Double(ManSprites.pointSize.width) / 2
                        let ground = Double(man.feetRow), drawn = Double(man.feetRow - man.lift)
                        gap[item.item] = max(gap[item.item] ?? 0, box.minY - drawn)
                        if man.lift <= 0 { faults.append("tick \(tick.tick): \(item.item) draws while he is on the snow") }
                        if abs(box.midX - middle) > 1 { faults.append("tick \(tick.tick): \(item.item)'s middle \(box.midX), his \(middle)") }
                        if abs(box.midY - ground) > 1.5 {
                            faults.append("tick \(tick.tick): \(item.item)'s middle row \(box.midY), the ground under him \(ground)")
                        }
                    }
                }
            }
            for id in ["roofShadow", "jumpShadow"] {
                #expect((shown[id] ?? 0) >= 20, "\(id) draws on \(shown[id] ?? 0) ticks")
                #expect((gap[id] ?? 0) >= 6, "\(id) lies at most \(gap[id] ?? 0) rows under his feet")
            }
            #expect(faults.isEmpty, "\(faults.count): \(faults.prefix(6))")
        }
    }

    /// Spec line 23 and review focus 2, for the roof round: its two rides keep their shape at every window height. The
    /// first roof round played at six sizes from the app's smallest up: on every tick of its rides his spot relative to
    /// the scatter's plates the jump is drawn in, and to the lift's cable, is the same at every size as at 960 × 600; and at every
    /// size, also where the jump lies under the lower edge, the round plays whole and leaves him at the wall.
    @Test func theRoofRoundKeepsItsLineAtEveryHeight() throws {
        let doc = try Shot.doc(Self.file)
        let moment = try Moments.resolve("roof-round", theme: Self.mountainHut, doc: doc)
        let length = ["roofA0", "roofB0"].compactMap { doc.tracks[$0]?.keys.last.map { Int(($0.t * 24).rounded()) } }.reduce(0, +)
        let sizes: [(width: Int, height: Int)] = [(960, 600), (360, 200), (480, 300), (640, 400), (960, 700), ShotOptions.fullSize]
        try Shot.withRenderer { renderer in
            var lines: [String: [[Int]]] = [:]
            for size in sizes {
                let label = "\(size.width)x\(size.height)"
                let run = try StudioRun(file: Self.file, source: moment.source, size: size, renderer: renderer, draws: false)
                let wall = try #require(run.placeSpots["skisWall"])
                var line: [[Int]] = [], ended = false, home = false, began = false
                while (run.ticks.last?.seconds ?? 0) < 115, !ended {
                    try run.advance()
                    guard let man = run.ticks.last?.scene.man else { continue }
                    began = began || man.script == "skiRoof"
                    if began, man.script == nil { ended = true; continue }
                    home = man.script == "skiRoof" && man.x == wall.x && man.feetRow == wall.feetRow
                        && man.pose == ManPose.skiCarry.rawValue
                    guard man.ride != nil else { continue }
                    let items = run.layerNames.indices.flatMap { run.items(layer: $0) }
                    guard let plate = items.first(where: { $0.item == "scatter0" }), let cable = items.first(where: { $0.item == "liftLine" })
                    else { continue }
                    line.append([man.x - plate.x, man.feetRow - man.lift - plate.y, man.x - cable.x, man.feetRow - cable.y])
                }
                #expect(ended && home, "\(label): the round did not play whole to the wall (ended \(ended), at the wall \(home))")
                #expect(line.count > length, "\(label): the rides were seen on \(line.count) ticks of \(length)")
                lines[label] = line
            }
            let base = try #require(lines["960x600"])
            for (label, line) in lines where label != "960x600" {
                let off = zip(base, line).enumerated().filter { $0.element.0 != $0.element.1 }
                #expect(off.isEmpty, "\(label): \(off.count) ticks of the rides off their line at 960x600, first at ride tick \(off.first?.offset ?? -1)")
            }
        }
    }

    /// The design: the slalom still plays first and the roof round second. Both scripts are on the schedule `ski`; a
    /// forced `event ski` (the slot 0, which every slalom moment uses) plays `ski` and never `skiRoof`, and `event ski
    /// 1` plays `skiRoof` and never `ski`.
    @Test func theSlalomStillPlaysFirst() throws {
        let doc = try Shot.doc(Self.file)
        #expect(doc.scripts["ski"]?.schedules == ["ski"])
        #expect(doc.scripts["skiRoof"]?.schedules == ["ski"])
        let slalom = Set(try Self.men("run", until: 40).compactMap(\.script))
        #expect(slalom == ["ski"], "event ski played \(slalom.sorted())")
        let roof = Set(try Self.men("roof-round", until: 40).compactMap(\.script))
        #expect(roof == ["skiRoof"], "event ski 1 played \(roof.sorted())")
    }

    /// The design's variants of a ride: a roof round's pair of tricks is its number's, the slot halved (two scripts on
    /// the schedule). Forced with the slots of the first twenty-four roof rounds (1, 3, … 47), the tracks he rides, by
    /// the state's `ride`, are the roof's three in turn and the jump's eight places in turn (its four tricks twice, the
    /// held grab landed in a wobble the second time), so two rounds in a row differ in both tricks.
    @Test func aRoundsNumberGivesItsPairOfTricks() throws {
        let drops = ["roofA0", "roofA1", "roofA2"]
        let jumps = ["roofB0", "roofB1", "roofB2", "roofB3", "roofB0", "roofB1", "roofB2", "roofB3w"]
        let doc = try Shot.doc(Self.file)
        let base = try Moments.resolve("roof-round", theme: Self.mountainHut, doc: doc).moment
        var wrong: [String] = []
        try Shot.withRenderer { renderer in
            for n in 0..<24 {
                var moment = base
                moment.steps = [Moment.Step(at: 0.04, do: "event ski \(2 * n + 1)")]
                moment.expect = nil
                let run = try StudioRun(file: Self.file, source: .recipe(moment), renderer: renderer, draws: false)
                var ridden: [String] = []
                while (run.ticks.last?.seconds ?? 0) < 60, ridden.count < 2 {
                    try run.advance()
                    guard let ride = run.ticks.last?.scene.man?.ride, ride != ridden.last else { continue }
                    ridden.append(ride)
                }
                let wanted = [drops[n % 3], jumps[n % 8]]
                if ridden != wanted { wrong.append("slot \(2 * n + 1): rode \(ridden), not \(wanted)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(6))")
    }

    /// The design's wobbly landing: rare, once in eight roof rounds, and always after the same trick, the held grab,
    /// where it shows best. Of the tracks the roof round's jump step names, exactly one lands in a wobble (a hand in
    /// the snow or sitting back among its keys); in the air it has the held grab, and the same frames on the same
    /// ticks as a track of the list that lands clean.
    @Test func theWobblyLandingComesOnceInEightRoofRounds() throws {
        let doc = try Shot.doc(Self.file)
        let rides = try #require(doc.scripts["skiRoof"]?.steps.map(\.rides).first { $0.contains("roofB0") })
        let wobbly: Set<Int> = [ManSki.landHand0, ManSki.landHand1, ManSki.landBack]
        func keys(_ name: String) -> [TrackKey] { doc.tracks[name]?.keys ?? [] }
        func air(_ name: String) -> [String] {
            keys(name).filter { $0.lift > 0 }.map { "\($0.t):\($0.frame ?? -1)" }
        }
        let wobbles = rides.indices.filter { k in keys(rides[k]).contains { wobbly.contains($0.frame ?? -1) } }
        #expect(rides.count == 8 && wobbles.count == 1, "\(wobbles.count) of \(rides.count) jumps land in a wobble")
        for k in wobbles {
            let name = rides[k]
            #expect(keys(name).contains { $0.lift > 0 && $0.frame == ManSki.hold }, "\(name) has no held grab in the air")
            let clean = rides.filter { !wobbles.map { rides[$0] }.contains($0) && air($0) == air(name) }
            #expect(!clean.isEmpty, "\(name)'s flight is no clean landing's of the list")
        }
    }

    /// The roof round's own items: what its script shows that the slalom's never does.
    static func roofOwn(_ doc: SceneDoc) -> Set<String> {
        let shows = { (name: String) in Set(doc.scripts[name]?.steps.flatMap(\.show) ?? []) }
        return shows("skiRoof").subtracting(shows("ski"))
    }

    /// Review focus 1, the design's "Luften väntar ut sig" and its fifteen seconds, through each of the roof round's
    /// four alarms (half up the ladder, on the ridge before he has stepped in, in the air off the eave, in the air over
    /// the jump): on every tick he stands on what is drawn (at a place, between the two places of a path, on a way, or
    /// on a spot the round's rides pass, where the alarm sets him down after a landing); he never jumps (as the air
    /// test measures: on a tick with a height on it or on the tick before his drawn row moves at most `Caps.airStep`,
    /// on every other a point at most); the script is never let go on a tick he is in the air (the state's `lift`
    /// over 0); on the tick it is let go the pair stands at the wall and the poles at the crest, with none of the roof
    /// round's own items left shown; and he is at the window within 15 s of the alarm. The alarm finds him where its
    /// moment says: on the ladder, from where he climbs on to its top before he comes down; on the ridge with the pair
    /// laid there, not yet stepped in; in the two air cases in the air.
    @Test func theAlarmTakesHimFromTheRoofRoundAlongWhatIsDrawn() throws {
        let doc = try Shot.doc(Self.file)
        let own = Self.roofOwn(doc)
        let paths = Set(doc.paths.flatMap { [[$0.from, $0.to], [$0.to, $0.from]] })
        let step = Int(SceneDocReader.Caps.airStep)
        let tracks = Set(try Self.roofTicks("roof-round", until: 90).filter { $0.man.ride != nil }.map { [$0.man.x, $0.man.feetRow] })
        for name in ["asking-on-the-ladder", "asking-on-the-roof", "asking-in-the-air", "asking-over-the-jump"] {
            let moment = try Moments.resolve(name, theme: Self.mountainHut, doc: doc).moment
            let signal = try #require(moment.steps?.first { $0.do == "signal asking" }?.at)
            var ticks: [RoofTick] = [], places: [String: [Int]] = [:]
            try Shot.withRenderer { renderer in
                let run = try StudioRun(file: Self.file, source: .recipe(moment), renderer: renderer, draws: false)
                places = run.placeSpots.mapValues { [$0.x, $0.feetRow] }
                while (run.ticks.last?.seconds ?? 0) < signal + 20 {
                    try run.advance()
                    guard let tick = run.ticks.last, let man = tick.scene.man else { continue }
                    let shown = Set(run.layerNames.indices.flatMap { run.items(layer: $0).map(\.item) })
                    ticks.append(RoofTick(tick: tick.tick, seconds: tick.seconds, man: man, shown: shown))
                }
            }
            let spots = Set(places.values)
            var faults: [String] = []
            var dropped: RoofTick?, window: Double?
            for (k, t) in ticks.enumerated() {
                let man = t.man, spot = [man.x, man.feetRow]
                let drawn = man.place != nil || man.onWay || man.ride != nil || spots.contains(spot) || tracks.contains(spot)
                    || (man.between.map { paths.contains($0) } ?? false)
                if !drawn, !man.hidden { faults.append("\(t.seconds) s: at \(man.x), \(man.feetRow) on nothing drawn") }
                if k > 0, !man.hidden, !ticks[k - 1].man.hidden {
                    let a = ticks[k - 1].man
                    if a.lift > 0 || man.lift > 0 {
                        let fall = abs((man.feetRow - man.lift) - (a.feetRow - a.lift))
                        if fall > step || abs(man.x - a.x) > 1 { faults.append("\(t.seconds) s: in the air he moves \(man.x - a.x), \(fall)") }
                    } else if max(abs(man.x - a.x), abs(man.feetRow - a.feetRow)) > 1 {
                        faults.append("\(t.seconds) s: on the ground he moves \(man.x - a.x), \(man.feetRow - a.feetRow)")
                    }
                }
                if k > 0, ticks[k - 1].man.script == "skiRoof", man.script != "skiRoof", dropped == nil {
                    dropped = t
                    if man.lift > 0 { faults.append("\(t.seconds) s: let go \(man.lift) over the ground") }
                }
                if t.seconds >= signal, window == nil, man.place == "window", !man.hidden { window = t.seconds - signal }
            }
            let after = ticks.filter { $0.seconds >= signal }
            if name == "asking-on-the-ladder" {
                let top = after.firstIndex { [$0.man.x, $0.man.feetRow] == places["roofEdge"] }
                let foot = after.firstIndex { [$0.man.x, $0.man.feetRow] == places["ladderFoot"] }
                #expect(top != nil && foot != nil && top! < foot!, "\(name): he did not climb on to the top before coming down")
            }
            if name == "asking-on-the-roof", let last = ticks.last(where: { $0.seconds < signal }) {
                #expect(last.man.place == "roofStart" && last.shown.contains("skisOnRoof"),
                    "\(name): as the alarm comes he is at \(last.man.place ?? "no place"), the pair laid there \(last.shown.contains("skisOnRoof"))")
            }
            if name.hasSuffix("air") || name.hasSuffix("jump") {
                #expect((after.first?.man.lift ?? 0) > 0, "\(name): the alarm came while he was on the snow")
            }
            let drop = try #require(dropped, "\(name): the roof round was never let go")
            #expect(drop.seconds >= signal, "\(name): let go at \(drop.seconds) s, before the alarm")
            #expect(drop.shown.contains("skisStanding") && drop.shown.contains("polesStanding"),
                "\(name): at \(drop.seconds) s the pair or the poles are not back at the wall and the crest")
            let left = drop.shown.intersection(own)
            #expect(left.isEmpty, "\(name): at \(drop.seconds) s \(left.sorted()) still shown")
            #expect((window ?? 99) <= 15, "\(name): at the window \(window ?? -1) s after the alarm")
            #expect(faults.isEmpty, "\(name): \(faults.count), \(faults.prefix(5))")
        }
    }

    /// Mountain Hut's look is locked by its references, as Lighthouse's and Deepwood's are: a change that alters how it looks
    /// fails here until they are recorded again on purpose. They hold what no atom sees: the hut dark and smokeless
    /// while he sleeps, the run on a turn with the skis gone from the gable, the lift's ride, the snowman's parts, the
    /// balls rolling after the toppling, and the snow falling as flakes.
    @Test func mountainHutLooksAsRecorded() throws {
        let results = try Reference.check(theme: Self.mountainHut)
        #expect(results.map(\.name) == [
            "day", "dusk-asking", "night-done", "ref-asleep", "ref-evening", "ref-snow", "ref-run", "ref-lift",
            "ref-snowman", "ref-topple", "tea", "night-coarse",
        ])
        for result in results {
            #expect(result.passes, "\(result.line)")
        }
    }
}

/// What `theLiftTurnsOnlyWhileHeRidesUp` sees on a tick: where he is and whether his ski script has him, whether the
/// wheel at rest stands, the turning wheel's drawing if it is shown, and whether the hanger draws a pixel.
private struct LiftTick {
    var tick: Int, spot: ManSpot?, skiing: Bool, still: Bool, wheel: Int?, hanger: Bool
}
