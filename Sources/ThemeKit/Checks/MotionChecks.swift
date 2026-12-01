import CozyCore
import Foundation
import SceneEngine

/// The motion rules (design, "Rörelsereglerna"): the man a pixel of his a tick and never teleporting (M1), dither
/// rather than alpha on the theme's layers (M2), still things still (M3), boiling at 4–12 Hz (M4), loops of different
/// lengths side by side (M5), frame 0 as the still (M6), no loop that wraps faster than it moves (M7) and a flipbook a
/// scene pixel a tick at most (M8).
public enum MotionChecks {
    /// The window M1, M2, M3 and M6 see: 960 × 600 points on the 1-pt grid; M8 also sees the full screen.
    static let size = (width: 960, height: 600)
    static let sizes = [(960, 600), ShotOptions.fullSize]
    /// M1's run [the brief's]: 10 minutes at 24 Hz.
    static let stormSeconds = 10 * 60.0
    static let tick = 1 / Double(FrameSchedule.ticksPerSecond)

    // MARK: M1

    /// M1 in the doc's own terms. A key of the man's track without `walk` sets his pose where he stands, which is
    /// where the track's last walk key before it, round the loop, sent him (the director's rule, Director.trackIntent).
    /// One that names another place, at 960 × 600 or the full screen (a place from the right and one from the left
    /// meet at one width only), asks him to be somewhere he never walked to: a fail. A track of several keys with no
    /// walk key is the director's too, posing him wherever the previous entry left him, which the doc alone cannot
    /// tell: a warn (ruling R27). A track of one key has nothing to compare.
    static func m1Teleports(doc: SceneDoc) -> [Finding] {
        let graphs = sizes.map { size -> (size: (Int, Int), graph: PlaceGraph) in (size, placeGraph(doc, size)) }
        var findings: [Finding] = []
        var seen = Set<String>()
        for entry in doc.routine {
            guard let name = entry.track, seen.insert(name).inserted, let track = doc.tracks[name] else { continue }
            let keys = track.keys.sorted { $0.t < $1.t }
            guard keys.count > 1 else { continue }
            guard keys.contains(where: { $0.walk }) else {
                findings.append(Finding(
                    rule: "M1", severity: .warn,
                    detail: "track \(name) has no walk key, so he poses wherever the previous entry left him, not "
                        + "necessarily at \(keys[0].place) its keys name; give a key walk to send him there"))
                continue
            }
            for (i, key) in keys.enumerated() where !key.walk {
                let back = (1..<keys.count).map { (i + keys.count - $0) % keys.count }
                guard let from = back.first(where: { keys[$0].walk }).map({ keys[$0] }) else { continue }
                for (size, graph) in graphs {
                    guard let here = graph.point(from.place), let there = graph.point(key.place), here != there else {
                        continue
                    }
                    let apart = max(abs(there.x - here.x), abs(there.y - here.y))
                    findings.append(Finding(
                        rule: "M1", severity: .fail,
                        detail: "track \(name), key at \(Check.seconds(key.t)) s: \(key.place) without walking from "
                            + "\(from.place), where its walk key at \(Check.seconds(from.t)) s sent him, \(apart) scene "
                            + "pixels away at \(size.0) × \(size.1); he never teleports, so it would show him where he "
                            + "did not walk"))
                    break
                }
            }
        }
        return findings
    }

    /// M1 on the director, run `stormSeconds` at 24 Hz under a seeded storm of the routine's worlds (each entry's in
    /// turn first, at most 16 × 20 s, then at random), the wind across
    /// its bands and gusts, the alarm on and off, catches, grills and the theme's script events: the visible man never
    /// moves more than one of his pixels a tick (`SceneGrid.manScale` scene pixels by max(|Δx|, |Δy|)), stands on his
    /// own grid, and
    /// comes out of sight only where he went in or at the far end of hidden and door edges from there.
    static func m1Storm(doc: SceneDoc) -> [Finding] {
        let horizonRow = DocScene.horizonRow(height: size.height, horizon: doc.horizon)
        let graph = placeGraph(doc, size)
        var director = Director(doc: doc, graph: graph)
        var storm = Storm(doc: doc)
        let ticks = Int(stormSeconds * Double(FrameSchedule.ticksPerSecond))
        var placements: [ManPlacement] = []
        placements.reserveCapacity(ticks + 1)
        for k in 0...ticks {
            let t = Double(k) * tick
            let (world, signals) = storm.step(to: t)
            placements.append(director.update(world: world, signals: signals, at: t).man)
        }
        return m1Problems(
            placements, horizonRow: horizonRow, cuts: rideCuts(doc, graph),
            hiddenWay: { hiddenWay(doc, graph, from: $0, to: $1) },
            placeSpot: { name in graph.point(name).map { (x: $0.x, y: $0.y) } })
    }

    /// The cuts of the doc's rides in the window of `graph`: for each key that jumps, the spot he is held at before
    /// it (the key before's, or for a first key its place, where the ride begins) and the spot it puts him at.
    static func rideCuts(_ doc: SceneDoc, _ graph: PlaceGraph) -> [Cut] {
        let rides = Set(doc.scripts.values.flatMap(\.steps).flatMap(\.rides))
        var cuts: [Cut] = []
        for name in rides.sorted() {
            guard let track = doc.tracks[name] else { continue }
            let keys = track.keys.sorted { $0.t < $1.t }
            let place = { (name: String) in graph.point(name).map { (x: $0.x, y: $0.y) } }
            for (k, key) in keys.enumerated() where key.jump {
                let before = k > 0 ? Track.spot(of: keys[k - 1], place) : place(key.place)
                guard let from = before, let to = Track.spot(of: key, place) else { continue }
                cuts.append(Cut(from: from, to: to))
            }
        }
        return cuts
    }

    /// A ride's cut: from the spot he is held at to the one the key that jumps puts him at, his left edge and feet's
    /// row in scene pixels.
    struct Cut {
        var from: (x: Int, y: Int)
        var to: (x: Int, y: Int)
    }

    /// The most he may move in a tick on a way, in scene pixels: a ladder or a balcony is crossed faster than a walk.
    static let wayStep = 12

    /// M1's detectors on his placements, one a tick from 0: the visible man moving more than one of his pixels
    /// (`SceneGrid.manScale` scene pixels) by max(|Δx|, |Δy|) from one tick to the next, as he is drawn (his feet's row
    /// raised by his height, `ManPlacement.lift`), except that his drawn row may move `airStep` where his height is
    /// over 0 on either tick, as a fall does; standing off his grid, or
    /// coming out of sight elsewhere than
    /// where he went in unless `hiddenWay` leads there. A fail a kind of problem, with its first tick and how many more.
    /// The one move let through is a ride's cut (`cuts`): from the spot a key that jumps holds him at to the spot it
    /// puts him at, on a tick that shows him in another pose or frame than the tick before, since only a new drawing
    /// jumps. The placements do not say which script is in charge, so a cut is known by both its spots. On a way he
    /// may move `wayStep` a tick, and so may he between a way and his rest at its place, through `placeSpot` (the step
    /// onto a way in and the step a way out ends with are its own); the way's place is also where he went in or came
    /// out, not the spot of his box.
    static func m1Problems(
        _ placements: [ManPlacement], horizonRow: Int, cuts: [Cut] = [],
        hiddenWay: ((x: Int, y: Int), (x: Int, y: Int)) -> Bool,
        placeSpot: (String) -> (x: Int, y: Int)? = { _ in nil }
    ) -> [Finding] {
        var problems: [String: (count: Int, first: String)] = [:]
        var order: [String] = []
        func note(_ kind: String, _ first: @autoclosure () -> String) {
            if problems[kind] == nil {
                problems[kind] = (0, first())
                order.append(kind)
            }
            problems[kind]!.count += 1
        }
        var last: ManPlacement?
        var wentIn: (x: Int, y: Int)?
        for (k, man) in placements.enumerated() {
            let t = Double(k) * tick
            let grid = SceneGrid.manScale
            if !man.hidden && (man.x % grid != 0 || (horizonRow - man.feetRow) % grid != 0) {
                note("grid", "at \(Check.seconds(t)) s he stands at (\(man.x), \(man.feetRow)), off his grid of \(grid) pt")
            }
            if let last {
                if !last.hidden && !man.hidden {
                    // His drawn column and row: in the air his row may move as a fall does, `airStep` a tick, and on
                    // the ground a pixel. The row is the one he is drawn at, his feet's raised by his height.
                    let column = abs(man.x - last.x)
                    let row = abs((man.feetRow - man.lift) - (last.feetRow - last.lift))
                    let aloft = man.lift > 0 || last.lift > 0
                    let moved = max(column, row)
                    let redrawn = man.pose != last.pose || man.frame != last.frame
                    let cut = redrawn && cuts.contains {
                        $0.from == (last.x, last.feetRow) && $0.to == (man.x, man.feetRow)
                    }
                    // On a way, and on the step between a way and his rest at its place (onto a way in, off a way
                    // out), he may move a way's step; a step from anywhere else onto or off a way is held to his grid.
                    let onWay: Bool
                    switch (last.way, man.way) {
                    case (.some, .some): onWay = true
                    case let (.some(way), nil): onWay = placeSpot(way.place).map { $0 == (man.x, man.feetRow) } ?? false
                    case let (nil, .some(way)): onWay = placeSpot(way.place).map { $0 == (last.x, last.feetRow) } ?? false
                    case (nil, nil): onWay = false
                    }
                    let limit = onWay ? max(grid, wayStep) : grid
                    let fall = aloft ? max(limit, Int(SceneDocReader.Caps.airStep)) : limit
                    if (column > limit || row > fall) && !cut {
                        let most = row > fall ? fall : limit
                        note("step", "at \(Check.seconds(t)) s he moves \(moved) scene pixels in a tick, at most \(most)")
                    }
                } else if !last.hidden && man.hidden {
                    wentIn = last.way.flatMap { placeSpot($0.place) } ?? (last.x, last.feetRow)
                } else if last.hidden && !man.hidden, let inside = wentIn {
                    let out = man.way.flatMap { placeSpot($0.place) } ?? (x: man.x, y: man.feetRow)
                    if !(out == inside) && !hiddenWay(inside, out) {
                        note("hidden", "at \(Check.seconds(t)) s he comes out at (\(out.x), \(out.y)) after going in at "
                            + "(\(inside.x), \(inside.y)), where no hidden or door edge leads")
                    }
                }
            }
            last = man
        }
        return order.map { kind in
            let found = problems[kind]!
            let more = found.count > 1 ? " (and \(found.count - 1) more ticks)" : ""
            return Finding(rule: "M1", severity: .fail, detail: found.first + more)
        }
    }

    static func placeGraph(_ doc: SceneDoc, _ size: (width: Int, height: Int)) -> PlaceGraph {
        PlaceGraph(
            doc: doc, width: size.width, height: size.height,
            horizonRow: DocScene.horizonRow(height: size.height, horizon: doc.horizon))
    }

    /// Whether hidden and door edges alone lead from the places at one spot to the places at the other. A hidden edge
    /// whose way stays in sight is not among them: he is in sight on it, held to the way's own step.
    static func hiddenWay(_ doc: SceneDoc, _ graph: PlaceGraph, from a: (x: Int, y: Int), to b: (x: Int, y: Int)) -> Bool {
        func at(_ p: (x: Int, y: Int)) -> Set<String> {
            Set(doc.places.keys.filter { graph.point($0).map { $0 == p } ?? false })
        }
        let goal = at(b)
        var reached = at(a)
        var queue = Array(reached)
        while let place = queue.popLast() {
            if goal.contains(place) { return true }
            for edge in doc.paths where (edge.kind == .hidden || edge.kind == .door) && edge.ways?.inSight != true {
                for (from, to) in [(edge.from, edge.to), (edge.to, edge.from)] where from == place {
                    if reached.insert(to).inserted { queue.append(to) }
                }
            }
        }
        return false
    }

    /// M1's storm: one world and one set of signals a tick, changed at seeded random moments.
    struct Storm {
        let doc: SceneDoc
        let base: WorldSnapshot
        var random = SplitMix(seed: 18)
        var world: WorldSnapshot
        var signals = SceneSignals()
        /// The wind's bands from the doc's atoms, each just below and just above, and gusts.
        let winds: [Double]
        let kinds: [String]
        var next = (entry: 0.0, wind: 0.0, alarm: 0.0, tenth: 0.0, grill: 0.0, event: 0.0)
        var grillEnds: Double?
        var events: [(kind: String, seed: Int, start: Double, length: Double, slot: Int)] = []
        /// The routine's entries taken in turn so far.
        var visited = 0

        init(doc: SceneDoc) {
            self.doc = doc
            base = Check.world(doc: doc, at: Check.dayDate)
            world = base
            let conditions = doc.routine.map(\.when) + doc.layers.flatMap(\.items).compactMap(\.when)
            var winds: Set<Double> = [0, 3, 9.5, 14, 20]
            for atom in conditions.flatMap(\.all) {
                switch StateCondition.parse(atom)?.atom {
                case .windAtLeast(let v), .windBelow(let v): winds.formUnion([max(0, v - 0.25), v, v + 0.25])
                default: break
                }
            }
            self.winds = winds.sorted()
            kinds = doc.scripts.keys.sorted().flatMap { doc.scripts[$0]!.schedules }
            next = (0, 0, random.uniform(3, 40), random.uniform(5, 30), random.uniform(20, 90), random.uniform(10, 60))
        }

        mutating func step(to t: Double) -> (WorldSnapshot, SceneSignals) {
            let date = base.date.addingTimeInterval(t)
            if t >= next.entry {
                // Every one of the routine's entries in turn first, so each one's atoms hold at least once; then
                // mostly one of them at random, sometimes a world of random atoms.
                let entries = doc.routine.map(\.when.all)
                let atoms: [String]
                if visited < entries.count {
                    atoms = entries[visited]
                    visited += 1
                } else if !entries.isEmpty && random.uniform(0, 1) < 0.8 {
                    atoms = entries[random.below(entries.count)]
                } else {
                    atoms = StateCondition.flags.sorted().map { random.uniform(0, 1) < 0.5 ? $0 : "not-\($0)" }
                }
                world = Check.satisfying(atoms, from: base, wind: world.wind)
                next.entry = t + random.uniform(2, 20)
            }
            if t >= next.wind {
                world.wind = winds[random.below(winds.count)]
                next.wind = t + random.uniform(1, 8)
            }
            if t >= next.alarm {
                switch random.below(4) {
                case 0: signals.waiting = .none; signals.waitingSince = nil
                case 1: signals.waiting = .asking; signals.waitingSince = date
                case 2: signals.waiting = .done; signals.waitingSince = date
                default: signals.waiting = .asking; signals.waitingSince = date.addingTimeInterval(-SceneSignals.urgentAfter)
                }
                next.alarm = t + random.uniform(3, 40)
            }
            if t >= next.tenth {
                signals.contextTenths = random.below(11)
                signals.lastTenthAt = date
                next.tenth = t + random.uniform(5, 30)
            }
            if t >= next.grill {
                signals.compactingSince = date
                signals.compactedAt = nil
                grillEnds = t + random.uniform(5, 20)
                next.grill = t + random.uniform(20, 90)
            }
            if let end = grillEnds, t >= end {
                signals.compactedAt = date
                grillEnds = nil
            }
            if !kinds.isEmpty, t >= next.event {
                // A random slot, so every variant of the scripts that share a schedule is fuzzed.
                events.append(
                    (kinds[random.below(kinds.count)], random.below(1000), t, random.uniform(5, 40), random.below(1000)))
                next.event = t + random.uniform(10, 60)
            }
            events.removeAll { t - $0.start >= $0.length }
            world.date = date
            world.events = events.map {
                ActiveEvent(kind: $0.kind, seed: $0.seed, age: t - $0.start, length: $0.length, slot: $0.slot)
            }
            return (world, signals)
        }
    }

    // MARK: M2, M3 and M6

    /// The alphas of the klump's glow, the one part of the man's layer meant to be seen through: its partly
    /// transparent colour, drawn alone in that layer's render.
    static let klumpGlow = Set(ManPalette.klump(elevation: 0).map { UInt8($0 & 0xFF) }.filter { $0 != 0 && $0 != 255 })

    /// M2 on one layer's render: `pixelArt` (the man's layer) allows alpha 0 or 255 only, and the klump's glow's
    /// alpha. Otherwise only a shape's edge pixels, a line's or a halftone dot's, may be partly covered (ruling R32b),
    /// judged with `solid`, the same layer drawn with every screen off (each screened shape solid in its ink; nil when
    /// the layer has no screen, which is `image` itself): a partly covered pixel that is fully covered in `solid` lies
    /// inside a screened shape and is a dot's edge; any other needs a neighbour that is empty or fully covered in
    /// `solid`. So inside a screened shape's footprint any partial pixel passes, which misses an unscreened fade laid
    /// over a screened shape (a known false negative); one beside it, not over it, is judged. A `solid` of another size
    /// than `image` is a fail of its own, never a weaker rule. Nil when it holds. A finding gives the box around the
    /// pixels it counts, in the image's pixels, which are the window's.
    public static func m2(layer: String, image: RGBAImage, solid: RGBAImage? = nil, pixelArt: Bool) -> Finding? {
        func shown(_ box: PixelRect?) -> String { box.map { ", in x \($0.x) y \($0.y), \($0.w) × \($0.h)" } ?? "" }
        if pixelArt {
            var partial = 0
            var box: PixelRect?
            for i in stride(from: 3, to: image.pixels.count, by: 4)
            where image.pixels[i] != 0 && image.pixels[i] != 255 && !klumpGlow.contains(image.pixels[i]) {
                partial += 1
                let one = PixelRect(x: (i / 4) % max(image.width, 1), y: (i / 4) / max(image.width, 1), w: 1, h: 1)
                box = box.map { $0.union(one) } ?? one
            }
            guard partial > 0 else { return nil }
            return Finding(
                rule: "M2", severity: .fail,
                detail: "layer \(layer): \(partial) pixels partly covered\(shown(box)); he is pixel art, alpha 0 or 255")
        }
        guard let faded = fadedAwayFromEdges(image, solid: solid ?? image) else {
            let other = solid.map { "\($0.width) × \($0.height)" } ?? "?"
            return Finding(
                rule: "M2", severity: .fail,
                detail: "layer \(layer): its screens-off render is \(other), not \(image.width) × \(image.height), so "
                    + "its screens cannot be told from fades")
        }
        guard faded.count > 0 else { return nil }
        return Finding(
            rule: "M2", severity: .fail,
            detail: "layer \(layer): \(faded.count) pixels faded by alpha away from a shape's edge\(shown(faded.box)); "
                + "fade with dither or a screen")
    }

    /// The partly covered pixels of `image` that are neither inside a screened shape (fully covered in `solid`) nor
    /// beside a pixel `solid` leaves empty or fully covers, and the box around them; nil when the two are not one
    /// size. With `solid` the image itself, the count is `partialAlphaAwayFromEdges()`.
    static func fadedAwayFromEdges(_ image: RGBAImage, solid: RGBAImage) -> (count: Int, box: PixelRect?)? {
        let width = image.width, height = image.height
        guard image.pixels.count == width * height * 4, solid.width == width, solid.height == height,
            solid.pixels.count == image.pixels.count
        else { return nil }
        func alpha(_ x: Int, _ y: Int) -> UInt8 { solid.pixels[(y * width + x) * 4 + 3] }
        var count = 0
        var box: PixelRect?
        for y in 0..<height {
            for x in 0..<width {
                let a = image.pixels[(y * width + x) * 4 + 3]
                guard a != 0 && a != 255, alpha(x, y) != 255 else { continue }
                var nearSolid = false
                for dy in -1...1 where !nearSolid {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let b = alpha(nx, ny)
                        if b == 0 || b == 255 {
                            nearSolid = true
                            break
                        }
                    }
                }
                if !nearSolid {
                    count += 1
                    let one = PixelRect(x: x, y: y, w: 1, h: 1)
                    box = box.map { $0.union(one) } ?? one
                }
            }
        }
        return (count, box)
    }

    /// The doc with every screen off: each screened shape of its plates and flipbooks drawn solid in its ink.
    static func screensOff(_ doc: inout SceneDoc) {
        for name in doc.plates.keys {
            for k in doc.plates[name]!.shapes.indices { doc.plates[name]!.shapes[k].screen = nil }
        }
        for name in doc.sprites.keys {
            for f in doc.sprites[name]!.frames.indices {
                for k in doc.sprites[name]!.frames[f].indices { doc.sprites[name]!.frames[f][k].screen = nil }
            }
        }
    }

    static func hasScreens(_ doc: SceneDoc) -> Bool {
        doc.plates.values.contains { $0.shapes.contains { $0.screen != nil } }
            || doc.sprites.values.contains { $0.frames.contains { $0.contains { $0.screen != nil } } }
    }

    /// M2's five frames [mitt]: at DAY 20 s, a tick later, and on through two seconds, so a flipbook shows its frames.
    /// A sixth, at DAY 20 s with a question waiting, shows what stands only while the lantern is lit.
    static let frameTimes = [20, 20 + tick, 20.5, 21.25, 22]
    static let askedTime = 20.0

    /// M2 on every plates, sprites and man layer alone in the five frames and the asked one, the first failing frame a
    /// layer, each judged against the same frame with the screens off; M3 on every plates layer: the same at 20 s and
    /// a tick later, and its revision changing no more often than its cadence (a cadence of 0 is drawn on change only)
    /// on every tick up to the last frame.
    static func frames(file: URL, doc: SceneDoc, renderer: SceneRenderer) throws -> [Finding] {
        let options = try ShotOptions.parse(["--at", Check.day])
        let run = try ShotRun(file: file, options: options, renderer: renderer)
        let screened = hasScreens(doc)
        let solid = screened ? try ShotRun(file: file, options: options, renderer: renderer, change: screensOff) : nil
        let theme = doc.layers.indices.filter { !doc.layers[$0].kind.isEngine }
        let plates = theme.filter { doc.layers[$0].kind == .plates }
        var findings: [Finding] = []
        var failed = Set<Int>()
        var revisions: [Int: (value: Int?, changed: Int?)] = [:]
        var tooOften: [Int: String] = [:]
        var first: [Int: RGBAImage] = [:]
        for (n, t) in frameTimes.enumerated() {
            run.walk(to: t) { frame in
                let index = Int((frame.time * Double(FrameSchedule.ticksPerSecond)).rounded())
                for layer in plates where doc.layers[layer].cadence > 0 && tooOften[layer] == nil {
                    let value = run.scene.revision(layer: layer, frame: frame)
                    let was = revisions[layer]
                    guard let was, was.value != value else {
                        if was == nil { revisions[layer] = (value, nil) }
                        continue
                    }
                    if let changed = was.changed, index - changed < doc.layers[layer].cadence {
                        tooOften[layer] = "its revision changes at \(Check.seconds(Double(changed) * tick)) s and again "
                            + "at \(Check.seconds(Double(index) * tick)) s, more often than its cadence of "
                            + "\(doc.layers[layer].cadence) ticks"
                    }
                    revisions[layer] = (value, index)
                }
            }
            // The screens-off run walks the same ticks and is asked the same layers, so its frame comes from the state
            // the real one's does: the director, the lantern and every layer's plan.
            solid?.walk(to: t) { frame in
                for layer in plates where doc.layers[layer].cadence > 0 {
                    _ = solid?.scene.revision(layer: layer, frame: frame)
                }
            }
            for layer in theme {
                let spec = doc.layers[layer]
                let image = run.render(at: t, still: false, layers: [layer])
                if !failed.contains(layer),
                    var finding = m2(
                        layer: spec.name, image: image, solid: solid?.render(at: t, still: false, layers: [layer]),
                        pixelArt: spec.kind == .man)
                {
                    finding.detail += ", at DAY \(Check.seconds(t)) s"
                    findings.append(finding)
                    failed.insert(layer)
                }
                guard spec.kind == .plates else { continue }
                if n == 0 { first[layer] = image }
                if n == 1, let before = first[layer], before != image {
                    findings.append(Finding(
                        rule: "M3", severity: .fail,
                        detail: "layer \(spec.name): \(differing(before, image)) pixels change between DAY "
                            + "\(Check.seconds(frameTimes[0])) s and a tick later; plates stand still"))
                }
            }
        }
        // Asked: the lantern lit, so what shows only then (`lit`, ruling R31) is judged too.
        let asked = try ShotOptions.parse(["--at", Check.day, "--signals", "asking"])
        let askedRun = try ShotRun(file: file, options: asked, renderer: renderer)
        let askedSolid = screened ? try ShotRun(file: file, options: asked, renderer: renderer, change: screensOff) : nil
        // Both walked the same ticks to the frame, as a render would walk them.
        askedRun.walk(to: askedTime)
        askedSolid?.walk(to: askedTime)
        for layer in theme where !failed.contains(layer) {
            let spec = doc.layers[layer]
            let image = askedRun.render(at: askedTime, still: false, layers: [layer])
            if var finding = m2(
                layer: spec.name, image: image, solid: askedSolid?.render(at: askedTime, still: false, layers: [layer]),
                pixelArt: spec.kind == .man)
            {
                finding.detail += ", at DAY \(Check.seconds(askedTime)) s with a question waiting"
                findings.append(finding)
            }
        }
        for layer in plates {
            if let said = tooOften[layer] {
                findings.append(Finding(rule: "M3", severity: .fail, detail: "layer \(doc.layers[layer].name): \(said)"))
            }
        }
        return findings
    }

    /// M6: the theme's layers in a still frame at DAY, t = 0, are the moving frame at t = 0.
    static func m6(file: URL, doc: SceneDoc, renderer: SceneRenderer) throws -> [Finding] {
        let theme = doc.layers.indices.filter { !doc.layers[$0].kind.isEngine }
        guard !theme.isEmpty else { return [] }
        let options = try ShotOptions.parse(["--at", Check.day, "--time", "0"])
        let still = try ShotRun(file: file, options: options, renderer: renderer).render(at: 0, still: true, layers: theme)
        let moving = try ShotRun(file: file, options: options, renderer: renderer).render(at: 0, still: false, layers: theme)
        guard still != moving else { return [] }
        return [Finding(
            rule: "M6", severity: .fail,
            detail: "\(differing(still, moving)) pixels of the theme's layers differ between the still frame and the "
                + "moving one at DAY 0 s; frame 0 is the still")]
    }

    /// The pixels where two images of one size differ.
    static func differing(_ a: RGBAImage, _ b: RGBAImage) -> Int {
        guard a.width == b.width, a.height == b.height else { return max(a.width * a.height, b.width * b.height) }
        var n = 0
        for i in stride(from: 0, to: a.pixels.count, by: 4)
        where a.pixels[i] != b.pixels[i] || a.pixels[i + 1] != b.pixels[i + 1] || a.pixels[i + 2] != b.pixels[i + 2]
            || a.pixels[i + 3] != b.pixels[i + 3]
        {
            n += 1
        }
        return n
    }

    // MARK: M4, M5, M7 and M8

    /// M4: a boiling flipbook holds 4 to 12 frames a second.
    static func m4(doc: SceneDoc) -> [Finding] {
        doc.sprites.keys.sorted().compactMap { name in
            let book = doc.sprites[name]!
            guard book.boil, !(4...12).contains(book.fps) else { return nil }
            return Finding(
                rule: "M4", severity: .fail, detail: "flipbook \(name) boils at \(Check.seconds(book.fps)) fps, 4 to 12")
        }
    }

    /// M5: in each plates or sprites layer, the tracks and the flipbooks of its items, those its variants name
    /// included, loop in pairwise different lengths, a flipbook's being frames / fps; a flipbook of one frame does
    /// not loop. A hidden item a script shows plays from the start of the step that shows it, so one shown no longer
    /// than its flipbook lasts never loops and is left out (`shownFor`), as is a hidden item no script shows, and a
    /// flipbook that holds its last frame (`hold`).
    static func m5(doc: SceneDoc) -> [Finding] {
        var findings: [Finding] = []
        for layer in doc.layers where layer.kind == .plates || layer.kind == .sprites {
            var loops: [(name: String, seconds: Double)] = []
            var named = Set<String>()
            func add(_ name: String, _ seconds: Double) {
                guard named.insert(name).inserted, seconds.isFinite, seconds > 0 else { return }
                loops.append((name, seconds))
            }
            for item in layer.items {
                let shown = item.hidden ? shownFor(item.id, in: doc) : .infinity
                if let name = item.track, let track = doc.tracks[name], shown > track.loop + 1e-9 {
                    add("track \(name)", track.loop)
                }
                for name in [item.sprite].compactMap({ $0 }) + (item.variants?.sprites ?? []) {
                    // A held flipbook plays once and keeps its last frame: no loop.
                    guard let book = doc.sprites[name], book.frameCount > 1, book.fps > 0, !book.hold else { continue }
                    let seconds = Double(book.frameCount) / book.fps
                    if shown > seconds + 1e-9 { add("flipbook \(name)", seconds) }
                }
            }
            for i in loops.indices {
                for j in loops.indices where j > i && abs(loops[i].seconds - loops[j].seconds) < 1e-9 {
                    findings.append(Finding(
                        rule: "M5", severity: .fail,
                        detail: "layer \(layer.name): \(loops[i].name) and \(loops[j].name) both loop in "
                            + "\(Check.seconds(loops[i].seconds)) s; loops side by side differ"))
                }
            }
        }
        return findings
    }

    /// The longest a script shows a hidden item, in seconds of its steps: from the step that shows it to the step
    /// that hides it, or to the script's end; the grill holds its last step while the compaction lasts, so what it
    /// shows to its end is shown for good. 0 when no script shows it. A step that waits for the man (a step that
    /// names a place) can hold it longer than its seconds; M5 counts the seconds as written.
    static func shownFor(_ id: String, in doc: SceneDoc) -> Double {
        var longest = 0.0
        for (name, script) in doc.scripts {
            let durations = script.steps.map { $0.seconds.isFinite ? max(0, $0.seconds) : 0 }
            var since: Double?
            var clock = 0.0
            for (step, seconds) in zip(script.steps, durations) {
                if step.hide.contains(id), let start = since {
                    longest = max(longest, clock - start)
                    since = nil
                }
                if step.show.contains(id), since == nil { since = clock }
                clock += seconds
            }
            if let start = since { longest = max(longest, name == "grill" ? .infinity : clock - start) }
        }
        return longest
    }

    /// M7 and M8 on every track that moves a flipbook, at 960 × 600 and the full screen's 1512 × 982. On the scene's
    /// clock a track runs its loop round and round: each step between keys, its wrap from the last to the first
    /// included, is at most `trackSpeed` scene pixels a second (M8), and the wrap no faster than its fastest step
    /// inside (M7). A track on a scheduled item runs on its event's age, so it is sampled a tick at a time over ages 0
    /// to the event's length: at most a scene pixel a tick (M8), and the wrap judged only when the event outlasts the
    /// loop (M7). Every layer holding a tracked flipbook has cadence 1, so it moves at most a pixel a drawn frame.
    ///
    /// Without `sampled`, for a doc the reader refused, the scheduled tracks are not sampled: their spans come from
    /// the doc's numbers, which only a doc the reader takes holds to its caps.
    ///
    /// Only tracks that move a flipbook are judged: the man's tracks are not drawn between their keys but walked, a
    /// pixel of his a tick at most, which M1 governs.
    static func m7m8(doc: SceneDoc, sampled: Bool = true) -> [Finding] {
        var findings: [Finding] = []
        var judged = Set<String>()
        for layer in doc.layers {
            var holds = false
            for item in layer.items where item.sprite != nil || item.variants != nil {
                guard let name = item.track, let given = doc.tracks[name], given.keys.count > 1 else { continue }
                holds = true
                let track = Track(loop: given.loop, keys: given.keys.sorted { $0.t < $1.t })
                let length = item.schedule.map { Forcing.length(of: $0, doc: doc) }
                guard judged.insert("\(name)#\(length ?? -1)").inserted else { continue }
                var wrapFailed = false
                for (width, height) in sizes {
                    let horizonRow = DocScene.horizonRow(height: height, horizon: doc.horizon)
                    let place = { (p: String) in doc.places[p].map { DocScene.spot($0, width: width, horizonRow: horizonRow) } }
                    let steps = speeds(track, place)
                    guard let steps else { continue }
                    let wrap = steps.last!, inside = steps.dropLast().map(\.speed).max() ?? 0
                    if let length {
                        if sampled, let (age, moved) = fastestTick(track, length: length, place), moved > 1 {
                            findings.append(Finding(
                                rule: "M8", severity: .fail,
                                detail: "track \(name) moves \(item.id) \(moved) scene pixels in a tick at "
                                    + "\(Check.seconds(age)) s into its event, at \(width) × \(height); at most 1"))
                        }
                    } else if let fastest = steps.max(by: { $0.speed < $1.speed }), fastest.speed > SceneDocReader.Caps.trackSpeed + 1e-9 {
                        findings.append(Finding(
                            rule: "M8", severity: .fail,
                            detail: "track \(name) moves \(item.id) \(fastest.pixels) scene pixels in "
                                + "\(Check.seconds(fastest.seconds)) s from key \(fastest.from), at \(width) × \(height); "
                                + "at most \(Int(SceneDocReader.Caps.trackSpeed)) a second"))
                    }
                    let wraps = length.map { $0 > track.loop } ?? true
                    if wraps, !wrapFailed, wrap.speed > inside + 1e-9 {
                        wrapFailed = true
                        findings.append(Finding(
                            rule: "M7", severity: .fail,
                            detail: "track \(name) wraps from its last key to its first at "
                                + "\(Check.seconds(wrap.speed)) scene pixels a second, faster than its fastest step "
                                + "inside, \(Check.seconds(inside)), at \(width) × \(height)"))
                    }
                }
            }
            if holds && layer.cadence != 1 {
                findings.append(Finding(
                    rule: "M8", severity: .fail,
                    detail: "layer \(layer.name) holds a tracked flipbook at cadence \(layer.cadence); it is drawn "
                        + "every tick, at cadence 1"))
            }
        }
        return findings
    }

    /// A step of a track: from which key, how far by max(|Δx|, |Δy|), in how long, and how fast.
    struct Step {
        var from: Int
        var pixels: Int
        var seconds: Double
        var speed: Double
    }

    /// Each step between the sorted keys, the wrap last; nil when a place is unknown.
    static func speeds(_ track: Track, _ place: (String) -> (x: Int, y: Int)?) -> [Step]? {
        let keys = track.keys
        var steps: [Step] = []
        for i in keys.indices {
            let j = (i + 1) % keys.count
            guard let a = place(keys[i].place), let b = place(keys[j].place) else { return nil }
            let seconds = j > i ? keys[j].t - keys[i].t : track.loop - keys[i].t + keys[j].t
            let pixels = max(abs(b.x - a.x), abs(b.y - a.y))
            steps.append(Step(
                from: i, pixels: pixels, seconds: seconds,
                speed: seconds > 0 ? Double(pixels) / seconds : (pixels > 0 ? .infinity : 0)))
        }
        return steps
    }

    /// The longest span of an event's run that is sampled: two of the longest loop the reader takes, since a track's
    /// spot follows the age round its loop, so two loops show every step and the wrap between them.
    static let longestSample = 2 * SceneDocReader.Caps.trackLoop

    /// The tick of an event's run where the track moves its item furthest, by max(|Δx|, |Δy|), and how far; its first
    /// spot at the event's start, where it appears, is not a move. The run is sampled for its length, at most two of
    /// the track's loops and `longestSample`; a length or a loop that is not a positive finite number samples nothing.
    /// An event may last a year (a schedule's slot), which sampled a tick at a time would take hours.
    static func fastestTick(_ track: Track, length: Double, _ place: (String) -> (x: Int, y: Int)?) -> (Double, Int)? {
        guard length.isFinite, length > 0, track.loop.isFinite, track.loop > 0 else { return nil }
        let span = min(length, 2 * track.loop, longestSample)
        var last: (x: Int, y: Int)?
        var fastest: (Double, Int)?
        var k = 0
        while Double(k) * tick < span {
            let age = Double(k) * tick
            let spot = DocScene.trackSpot(track, at: age, place)
            if let spot, let last {
                let moved = max(abs(spot.x - last.x), abs(spot.y - last.y))
                if moved > (fastest?.1 ?? -1) { fastest = (age, moved) }
            }
            last = spot
            k += 1
        }
        return fastest
    }
}

/// SplitMix64, so the storm is the same every run.
struct SplitMix {
    var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A number from `low` up to `high`.
    mutating func uniform(_ low: Double, _ high: Double) -> Double {
        low + (high - low) * Double(next() >> 11) / Double(1 << 53)
    }

    /// A whole number from 0 up to `n`.
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(max(n, 1))) }
}
