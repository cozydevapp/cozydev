import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// The crystal (Samples/crystal), a glyph scene drawn in tone: it fits its caps, its moments hold, the question and the
/// urgency show in every light, and what they draw lies in the canvas's core, the 240 × 600 pt nearest its anchor.
@Suite struct CrystalTests {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let crystal = repo.appendingPathComponent("Samples/crystal")
    /// Baked once for the suite, density 1: every test reads this one bake.
    static let baked = try! GlyphBake.theme(folder: crystal)

    @Test func theCrystalFitsItsCaps() throws {
        let file = try GlyphFile.write(Self.baked)
        let over = GlyphCaps.use(of: Self.baked, fileBytes: file.count).filter { $0.used > $0.cap }
        #expect(over.isEmpty, "over: \(over.map { "\($0.name) \($0.used)/\($0.cap)" })")
    }

    /// A1 and A2 at every light of the check and in clear and overcast weather, each at its signal's weakest tick, and
    /// A3, the question showing within three seconds by day and by night: the probe's day read as a grey night, so the
    /// day's flame is held to the same as the night's.
    @Test func theQuestionAndTheUrgencyShowInEveryLight() throws {
        let findings = try Shot.withRenderer { renderer in
            try GlyphCheck.stills(theme: Self.baked, rules: ["A1", "A2", "A3"], renderer: renderer)
                + GlyphCheck.soon(theme: Self.baked, renderer: renderer)
        }
        let fails = findings.filter { $0.severity == .fail }
        #expect(fails.isEmpty, "\(fails.map { "\($0.rule): \($0.detail)" })")
    }

    @Test func theCrystalsMomentsHold() throws {
        let moments = try GlyphMoments.load(folder: Self.crystal)
        #expect(!moments.isEmpty)
        for moment in moments {
            let findings = try GlyphMoments.run(moment, theme: Self.baked, forms: [.strip]).filter { $0.severity == .fail }
            #expect(findings.isEmpty, "\(moment.name): \(findings.map(\.detail))")
        }
    }

    // MARK: The druse

    /// Where a grown form can reach, in points of the canvas, x from its left and u up from its floor: it mirrors
    /// `PLACE.crystalBox` in wood.js, `ROOT_X` (110) ± 46 × `DRUSE_SIZE` (1.3) across and from 2 pt under the root
    /// (`PLACE.root.u`, 92) to 118 × 1.3 over it; the bake refuses a form that reaches within 2 pt of its edge at any
    /// angle of its turn (druse.js). And the air over it, which the dust rises through and no form reaches.
    static let crystalBox = (x0: 50.2, x1: 169.8, u0: 90.0, u1: 245.4)
    static let airOver = (x0: crystalBox.x0, x1: crystalBox.x1, u0: crystalBox.u1, u1: crystalBox.u1 + 68)

    /// The frames at `ticks` of an autumn night with Monday's numbers pinned from the first tick, as a moment's run
    /// draws them in a window of 960 × 600 (density 1).
    static func frames(_ numbers: [String: Double], at ticks: [Int]) throws -> [RGBAImage] {
        let steps = [Moment.Step(at: 0, do: "number weekday 1")]
            + numbers.sorted { $0.key < $1.key }.map { Moment.Step(at: 0, do: "number \($0.key) \($0.value)") }
        let moment = Moment(name: "pinned", at: "2026-10-26T23:30", steps: steps)
        let run = try GlyphMomentRun(moment: moment, theme: Self.baked, size: "960x600", forms: [.strip])
        return try Shot.withRenderer { renderer in try run.frames(ticks, renderer: renderer) }
    }

    /// The pixels of a box of the canvas in which two frames differ; the canvas's right edge is the window's and its
    /// floor the window's, two pixels a point.
    static func differing(_ a: RGBAImage, _ b: RGBAImage, in box: (x0: Double, x1: Double, u0: Double, u1: Double))
        -> Int
    {
        let scale = Double(GlyphShot.scale), left = Double(a.width) / scale - 256, floor = Double(a.height) / scale
        var count = 0
        for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
            for x in Int((left + box.x0) * scale)..<Int((left + box.x1) * scale) {
                let i = (y * a.width + x) * 4
                if a.pixels[i] != b.pixels[i] || a.pixels[i + 1] != b.pixels[i + 1] || a.pixels[i + 2] != b.pixels[i + 2] {
                    count += 1
                }
            }
        }
        return count
    }

    /// The druse grows with the day's work: with more hours worked, more of the crystal's box differs from the seed's
    /// frame at the same tick (read five inertias after the pin, which lands on the first tick).
    @Test func theCrystalIsLargerAfterMoreWork() throws {
        let tick = 20 * 24 + 1
        let seed = try Self.frames(["worked": 0, "activity": 0], at: [tick])[0]
        var grown: [Int] = []
        for worked in [1.0, 3, 6] {
            let frame = try Self.frames(["worked": worked, "activity": 0], at: [tick])[0]
            grown.append(Self.differing(seed, frame, in: Self.crystalBox))
        }
        #expect(grown[0] > 0 && grown[0] < grown[1] && grown[1] < grown[2], "pixels differing from the seed at 1, 3, 6 hours: \(grown)")
    }

    /// The druse is drawn in the scene's own language, its faces woven in dots of its surfaces' inks from shadow to
    /// light and not filled flat with colours blended between them, as cel-shaded pixel art in a dithered wood (as it
    /// once was): of Monday's grown form's pixels (those of the crystal's box that differ from the seed's frame at the
    /// same tick, read five inertias after the pin), at least three in five are of one of the inks of the surfaces its
    /// points are drawn in, by night.
    @Test func theDrusesFacesAreWovenInDots() throws {
        let theme = Self.baked
        let tick = 20 * 24 + 1
        let frames = try [0.0, 6].map { try Self.frames(["worked": $0, "activity": 0], at: [tick])[0] }
        let (seed, grown) = (frames[0], frames[1])
        let form = try #require(theme.layers.first { $0.name == "crystal-1" && $0.cloud != nil }, "no form crystal-1")
        let surfaces = Set((0..<form.cells.count / GlyphCloudPoint.bytes).map { GlyphCloudPoint.at($0, in: form.cells).material })
        let night = try #require(theme.inks.stops.min { $0.elevation < $1.elevation })
        let inks = surfaces.flatMap { theme.surfaces[$0].ramp.map { night.colours[$0] } }
        let scale = Double(GlyphShot.scale), left = Double(grown.width) / scale - 256, floor = Double(grown.height) / scale
        let box = Self.crystalBox
        var pixels = 0, woven = 0
        for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
            for x in Int((left + box.x0) * scale)..<Int((left + box.x1) * scale) {
                let i = (y * grown.width + x) * 4
                guard (0..<3).contains(where: { seed.pixels[i + $0] != grown.pixels[i + $0] }) else { continue }
                pixels += 1
                if inks.contains(where: { ink in
                    abs(Int(grown.pixels[i]) - Int(ink.r)) <= Self.sameInk && abs(Int(grown.pixels[i + 1]) - Int(ink.g)) <= Self.sameInk
                        && abs(Int(grown.pixels[i + 2]) - Int(ink.b)) <= Self.sameInk
                }) { woven += 1 }
            }
        }
        #expect(pixels > 0, "no grown form in the crystal's box")
        #expect(5 * woven >= 3 * pixels, "\(woven) of the form's \(pixels) pixels are of its surfaces' inks")
    }

    /// No face of the druse lies in one solid ink at the window's size (its face turned full to the light once read as
    /// a flat lavender-white slab beside the dithered wood): by night, Monday's druse grown whole and turning, read
    /// every 30° of one 60-s turn from 20 s on, no 3 × 3 pt block of the crystal's box is wholly of the facets' two
    /// lightest inks, so its brightest face is a weave that still holds the mid ink.
    @Test func theDrusesBrightestFaceIsAWeaveAndNotASlab() throws {
        let theme = Self.baked
        let ticks = (0..<12).map { 20 * 24 + 1 + $0 * 5 * 24 }
        let frames = try Self.frames(["worked": 6, "activity": 0], at: ticks)
        let form = try #require(theme.layers.first { $0.name == "crystal-1" && $0.cloud != nil }, "no form crystal-1")
        let surfaces = Set((0..<form.cells.count / GlyphCloudPoint.bytes).map { GlyphCloudPoint.at($0, in: form.cells).material })
        let facet = try #require(surfaces.map { theme.surfaces[$0] }.first { $0.ramp.count == 4 }, "no facets of four inks")
        let night = try #require(theme.inks.stops.min { $0.elevation < $1.elevation })
        let light = facet.ramp.suffix(2).map { night.colours[$0] }
        let scale = Double(GlyphShot.scale), side = 3 * GlyphShot.scale, box = Self.crystalBox
        let slabs = frames.map { frame -> Int in
            let left = Double(frame.width) / scale - 256, floor = Double(frame.height) / scale
            func lightest(_ x: Int, _ y: Int) -> Bool {
                let i = (y * frame.width + x) * 4
                return light.contains { ink in
                    abs(Int(frame.pixels[i]) - Int(ink.r)) <= Self.sameInk && abs(Int(frame.pixels[i + 1]) - Int(ink.g)) <= Self.sameInk
                        && abs(Int(frame.pixels[i + 2]) - Int(ink.b)) <= Self.sameInk
                }
            }
            var count = 0
            for y in stride(from: Int((floor - box.u1) * scale), through: Int((floor - box.u0) * scale) - side, by: side) {
                for x in stride(from: Int((left + box.x0) * scale), through: Int((left + box.x1) * scale) - side, by: side) {
                    if (0..<side).allSatisfy({ dy in (0..<side).allSatisfy { lightest(x + $0, y + dy) } }) { count += 1 }
                }
            }
            return count
        }
        #expect(slabs.allSatisfy { $0 == 0 }, "3 × 3 pt blocks wholly of the facets' two lightest inks, every 30° of the turn: \(slabs)")
    }

    /// The gap's sky by day is woven of dots as the night's is and not a flat blue cut-out (its day blues once stood so
    /// near each other that the hole read as one slab beside the dithered crowns): in the middle of the gap, among its
    /// blue pixels (the moon and the stars left out), the lighter dots stand at least as far from the darker by day as
    /// by night, read as the spread between the 15th and the 85th percentile of their brightness (the sum of their
    /// channels).
    @Test func theGapsSkyByDayIsAWeaveAsByNight() throws {
        func spread(at time: String) throws -> Int {
            let moment = Moment(name: "gap", at: time, steps: [Moment.Step(at: 0, do: "number weekday 1")])
            let run = try GlyphMomentRun(moment: moment, theme: Self.baked, size: "960x600", forms: [.strip])
            let frame = try Shot.withRenderer { renderer in try run.frames([24], renderer: renderer)[0] }
            let scale = Double(GlyphShot.scale), left = Double(frame.width) / scale - 256, floor = Double(frame.height) / scale
            var light: [Int] = []
            for y in Int((floor - 562) * scale)..<Int((floor - 546) * scale) {
                for x in Int((left + 175) * scale)..<Int((left + 210) * scale) {
                    let i = (y * frame.width + x) * 4
                    let (r, g, b) = (Int(frame.pixels[i]), Int(frame.pixels[i + 1]), Int(frame.pixels[i + 2]))
                    if b > r + 15 && b >= g { light.append(r + g + b) }
                }
            }
            light.sort()
            #expect(light.count > 100, "too few blue pixels in the gap at \(time): \(light.count)")
            guard light.count > 100 else { return 0 }
            return light[light.count * 85 / 100] - light[light.count * 15 / 100]
        }
        let day = try spread(at: "2026-10-26T12:30"), night = try spread(at: "2026-10-26T23:30")
        #expect(day >= night, "the gap's dots by day stand \(day) apart, by night \(night)")
    }

    /// A new day's crystal reads as a crystal from the room and not as a nub on the stone (it once stood about 15 pt
    /// over it, a speck at the window's size, and the low forms, the squat cluster, the comb and the one off its root,
    /// stood 12 to 22 pt when Monday's stood 28): with no hours worked, every weekday's seed stands at least 25 pt over
    /// the root at every angle of its turn, read every 30° of one 60-s turn from 20 s on as the highest pixel in the
    /// crystal's box that is of one of the inks of its form's surfaces past their darkest (which lies within an ink of
    /// the night's air), by night; a form's lowest reading counts.
    @Test func aNewDaysSeedStandsTallOverTheStone() throws {
        let theme = Self.baked
        let box = Self.crystalBox
        let night = try #require(theme.inks.stops.min { $0.elevation < $1.elevation })
        var short: [String] = []
        for day in 1...7 {
            let ticks = (0..<12).map { 20 * 24 + 1 + $0 * 5 * 24 }
            let frames = try Self.frames(["worked": 0, "activity": 0, "weekday": Double(day)], at: ticks)
            let form = try #require(theme.layers.first { $0.name == "crystal-\(day)" && $0.cloud != nil }, "no form crystal-\(day)")
            let surfaces = Set((0..<form.cells.count / GlyphCloudPoint.bytes).map { GlyphCloudPoint.at($0, in: form.cells).material })
            let inks = surfaces.flatMap { theme.surfaces[$0].ramp.dropFirst().map { night.colours[$0] } }
            let lowest = frames.map { frame -> Double in
                let scale = Double(GlyphShot.scale), left = Double(frame.width) / scale - 256, floor = Double(frame.height) / scale
                for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
                    for x in Int((left + box.x0) * scale)..<Int((left + box.x1) * scale) {
                        let i = (y * frame.width + x) * 4
                        if inks.contains(where: { ink in
                            abs(Int(frame.pixels[i]) - Int(ink.r)) <= Self.sameInk && abs(Int(frame.pixels[i + 1]) - Int(ink.g)) <= Self.sameInk
                                && abs(Int(frame.pixels[i + 2]) - Int(ink.b)) <= Self.sameInk
                        }) { return floor - Double(y) / scale - Self.root.u }
                    }
                }
                return 0
            }.min() ?? 0
            if lowest < 25 { short.append("crystal-\(day) \(lowest) pt") }
        }
        #expect(short.isEmpty, "seeds under 25 pt over the root: \(short)")
    }

    /// Points are only ever added, so the first a form draws are its seed: every one of its first 5 % lies in the
    /// lowest quarter of the tallest form's height over the root. (A low form, the squat cluster or the comb, is under
    /// four of the rule's first stubs high, so a quarter of its own height would refuse the rule's own seed.)
    @Test func aFormsFirstTwentiethIsASeedAtItsRoot() throws {
        let clouds = Self.baked.layers.filter { $0.cloud != nil }
        #expect(!clouds.isEmpty)
        let heights = clouds.map { layer in
            (0..<layer.cells.count / GlyphCloudPoint.bytes).map { GlyphCloudPoint.at($0, in: layer.cells).y }
        }
        let top = try #require(heights.compactMap { $0.max() }.max())
        for (layer, form) in zip(clouds, heights) {
            let first = form.prefix(Int((Double(form.count) * 0.05).rounded(.up)))
            let high = first.filter { 4 * $0 > top }
            #expect(high.isEmpty, "\(layer.name): \(high.count) of its first \(first.count) points over a quarter of the tallest form's height")
        }
    }

    /// Each weekday grows a crystal of its own: with the work day's weekday pinned at each of Monday to Sunday the
    /// scene shows exactly one of the seven forms, that day's, and no two forms are drawn from the same points.
    @Test func oneFormShowsOnEveryWeekdayAndNoTwoAreAlike() throws {
        let names = (1...7).map { "crystal-\($0)" }
        for day in 1...7 {
            let holds = names.map { $0 == "crystal-\(day)" ? "shows:\($0)" : "!shows:\($0)" }
            let moment = Moment(name: "weekday \(day)", at: "2026-10-26T23:30",
                                steps: [Moment.Step(at: 0, do: "number weekday \(day)")],
                                watch: Moment.Watch(from: 0, to: 1), expect: [Moment.Expectation(at: 0.5, holds: holds)])
            let fails = try GlyphMoments.run(moment, theme: Self.baked, forms: [.strip]).filter { $0.severity == .fail }
            #expect(fails.isEmpty, "weekday \(day): \(fails.map(\.detail))")
        }
        let forms = try names.map { name in
            try #require(Self.baked.layers.first { $0.name == name && $0.cloud != nil }, "no form \(name)").cells
        }
        let alike = (0..<7).flatMap { a in (a + 1..<7).filter { forms[a] == forms[$0] }.map { "\(names[a]) = \(names[$0])" } }
        #expect(alike.isEmpty, "forms drawn from the same points: \(alike)")
    }

    /// The new day's dots rise where a grown form stood, inside the canvas's core (its right 240 pt and its lowest
    /// 600 pt, which every window shows) and clear of the question and of the spirits: no frame of theirs lays a cell
    /// on a point where the question or the urgency lays one in any of its frames (the lantern's blaze, its halo, its
    /// sparks and the light it throws on the stems and the floor), nor where the spirits do, who may be out when the
    /// day turns.
    @Test func theNewDayRisesInsideTheCoreAndClearOfTheQuestion() throws {
        let theme = Self.baked
        let tone = try #require(theme.canvas.toneCell, "the crystal has no tone")
        let width = Double(tone.width) / theme.density, height = Double(tone.height) / theme.density
        let canvasWidth = Double(theme.canvas.columns * theme.canvas.cell.width)
        let canvasHeight = Double(theme.canvas.rows * theme.canvas.cell.height)
        /// Each cell's box in points from the canvas's left and top, read through its layer's step.
        func boxes(_ name: String) throws -> [(x0: Double, x1: Double, y0: Double, y1: Double)] {
            let layer = try #require(theme.layers.first { $0.name == name }, "no layer \(name)")
            let step = Double(layer.tone?.step ?? 1)
            return (0..<layer.cells.count / GlyphToneCell.recordBytes).map {
                let cell = GlyphToneCell.at($0, in: layer.cells)
                let x = Double(cell.column) * width * step, y = Double(cell.row) * height * step
                return (x, x + width * step, y, y + height * step)
            }
        }
        /// The whole points a box covers, as x * 4096 + y.
        func points(_ box: (x0: Double, x1: Double, y0: Double, y1: Double)) -> [Int] {
            stride(from: box.x0, to: box.x1, by: 1).flatMap { x in
                stride(from: box.y0, to: box.y1, by: 1).map { Int(x) * 4096 + Int($0) }
            }
        }
        let question = Set(try (boxes("flame-asking") + boxes("flame-urgent")).flatMap(points))
        let spirits = Set(try boxes("spirits").flatMap(points))
        let dots = try boxes("new-day")
        #expect(!dots.isEmpty, "the new day draws nothing")
        let outside = dots.filter { $0.x0 < canvasWidth - 240 || $0.y0 < canvasHeight - 600 }
        #expect(outside.isEmpty, "\(outside.count) of the new day's cells outside the core")
        let onTheQuestion = dots.filter { points($0).contains(where: question.contains) }
        #expect(onTheQuestion.isEmpty, "\(onTheQuestion.count) of the new day's cells where the question lays one, the first at \(onTheQuestion.first.map { "x \($0.x0), \($0.y0) from the top" } ?? "")")
        let onTheSpirits = dots.filter { points($0).contains(where: spirits.contains) }
        #expect(onTheSpirits.isEmpty, "\(onTheSpirits.count) of the new day's cells where the spirits lay one, the first at \(onTheSpirits.first.map { "x \($0.x0), \($0.y0) from the top" } ?? "")")
    }

    /// The druse glints with the urgent lantern's beat: the glints (the group `glint`, one a weekday and a band of the
    /// day's hours) lay cells only on the tick before a beat's peak, at its peak and on the tick after (the beat once
    /// a second, its peak on each second's first tick), and all of them inside the crystal's box; and they glint.
    @Test func theDruseGlintsOnlyOnTheUrgentBeat() throws {
        let theme = Self.baked
        let tone = try #require(theme.canvas.toneCell, "the crystal has no tone")
        let width = Double(tone.width) / theme.density, height = Double(tone.height) / theme.density
        let canvasHeight = Double(theme.canvas.rows * theme.canvas.cell.height)
        let glints = theme.layers.filter { $0.name.hasPrefix("glint-") }
        #expect(!glints.isEmpty, "the druse has no glints")
        var flashes = 0, offBeat: [String] = [], outside = 0
        for layer in glints {
            for (n, frame) in layer.frames.enumerated() where frame.cells > 0 {
                let tick = n * layer.every
                if [23, 0, 1].contains(tick % 24) { flashes += 1 } else { offBeat.append("\(layer.name) at tick \(tick)") }
                for i in frame.first..<(frame.first + frame.cells) {
                    let cell = GlyphToneCell.at(i, in: layer.cells)
                    let x = (Double(cell.column) + 0.5) * width, u = canvasHeight - (Double(cell.row) + 0.5) * height
                    let box = Self.crystalBox
                    if x < box.x0 || x > box.x1 || u < box.u0 || u > box.u1 { outside += 1 }
                }
            }
        }
        #expect(flashes > 0, "no glint flashes")
        #expect(offBeat.isEmpty, "glints off the beat: \(offBeat.prefix(5)) of \(offBeat.count)")
        #expect(outside == 0, "\(outside) glint cells outside the crystal's box")
    }

    /// The growing tip sparks and dust rises while the agents work: over 4 s at three hours worked, the crystal's box
    /// and the air over it differ from the quiet frame at the same tick more with the agents busy than with a tab
    /// working in silence, and somewhat even then; and while all is quiet nothing rises through the air over it. The
    /// lantern hangs beside that air and its light swings and flickers on it once in two seconds, so the quiet frames
    /// are held alike two seconds apart, four of them, where the light is the same and only what rises would differ.
    @Test func sparksAndDustThinOutWhenTheAgentsGoQuiet() throws {
        let ticks = Array(stride(from: 20 * 24, through: 24 * 24, by: 12))
        let swingTicks = 2 * 24
        let quiet = try Self.frames(["worked": 3, "activity": 0], at: ticks + [ticks[0] + 3 * swingTicks])
        let alike = zip(ticks + [ticks[0] + 3 * swingTicks], quiet).filter { ($0.0 - ticks[0]) % swingTicks == 0 }.map(\.1)
        func moved(_ activity: Double) throws -> Int {
            let frames = try Self.frames(["worked": 3, "activity": activity], at: ticks)
            return zip(quiet, frames).reduce(0) { sum, pair in
                sum + Self.differing(pair.0, pair.1, in: Self.crystalBox) + Self.differing(pair.0, pair.1, in: Self.airOver)
            }
        }
        let busy = try moved(1), silent = try moved(0.15)
        #expect(busy > silent && silent > 0, "busy \(busy), silent \(silent)")
        let still = alike.dropFirst().map { Self.differing(alike[0], $0, in: Self.airOver) }
        #expect(still.count == 3 && still.allSatisfy { $0 == 0 }, "the air over the crystal moves while all is quiet: \(still)")
    }

    // MARK: The fire beside the crystal

    /// Where he stands by the stone (`PLACE.manStands` in wood.js, his feet's middle) and his frame, 23 × 22 pt (visit.js,
    /// `BOX`), in points of the canvas; his box is read from these two.
    static let manStands = (x: 206.5, u: 9.0)
    static let manFrame = (width: 23.0, height: 22.0)
    static var manBox: (x0: Double, x1: Double, u0: Double, u1: Double) {
        (manStands.x - manFrame.width / 2, manStands.x + manFrame.width / 2, manStands.u, manStands.u + manFrame.height)
    }
    /// He comes to the stone and stands at it, not out at the next stem's foot (he once stood 22 pt from its flank,
    /// alone, and read as passing by, and then 3 to 4 pt off it with a dark slot between his mug and the stone): while
    /// he stands during a visit, his pixels (those the visit draws, against a night without one at the same tick) lie
    /// nowhere left of the stone's right flank in their own row, before the stone, and in some row within 1 pt of it,
    /// so what he holds out touches the stone. The flank is the stone's own: the right edge of the stone layer's cells
    /// in each row, as the bake laid them, so a stone drawn more ragged moves it with him.
    @Test func heStandsAtTheStone() throws {
        let tick = 15 * 24
        func frame(visit: Bool) throws -> RGBAImage {
            let steps = visit ? [Moment.Step(at: 1, do: "fire visit")] : []
            let run = try GlyphMomentRun(moment: Moment(name: "at the stone", at: "2026-10-26T23:30", steps: steps),
                                         theme: Self.baked, size: "960x600", forms: [.strip])
            return try Shot.withRenderer { renderer in try run.frames([tick], renderer: renderer)[0] }
        }
        let empty = try frame(visit: false), visit = try frame(visit: true)
        let scale = Double(GlyphShot.scale), left = Double(visit.width) / scale - 256, floor = Double(visit.height) / scale
        let stone = try #require(Self.baked.layers.first { $0.name == "stone" }, "no layer stone")
        let cells = (0..<stone.cells.count / GlyphToneCell.recordBytes).map { GlyphToneCell.at($0, in: stone.cells) }
        // Tone cells are counted from the canvas's left and its top, which stands over the window's.
        let canvas = Self.baked.canvas, tone = try #require(canvas.toneCell, "the crystal has no tone")
        let canvasHeight = Double(canvas.rows * canvas.cell.height)
        var flank: [Int: Double] = [:]
        for cell in cells where cell.coverage > 0 {
            flank[cell.row] = max(flank[cell.row] ?? 0, Double((cell.column + 1) * tone.width))
        }
        var before: [String] = [], gaps: [Double] = []
        for y in Int((floor - Self.manStands.u - Self.manFrame.height) * scale)..<Int((floor - Self.manStands.u) * scale) {
            let row = Int((canvasHeight - (floor - (Double(y) + 0.5) / scale)) / Double(tone.height))
            guard let reach = flank[row] else { continue }
            for x in Int((left + Self.stoneBox.x0) * scale)..<visit.width {
                let i = (y * visit.width + x) * 4
                guard (0..<3).contains(where: { empty.pixels[i + $0] != visit.pixels[i + $0] }) else { continue }
                let at = Double(x) / scale - left
                if at < reach { before.append("x \(at) left of the flank \(reach) at frame row \(y)") }
                gaps.append(at - reach)
                break
            }
        }
        let nearest = try #require(gaps.min(), "he is not by the stone at tick \(tick)")
        #expect(before.isEmpty, "his pixels before the stone: \(before.prefix(4))")
        #expect(nearest <= 1, "his nearest pixel lies \(nearest) pt off the stone's flank in its row")
    }

    /// He reads against the dark floor at the window's size and does not sink into it (he was once drawn dark blue on
    /// the dark wood, and only his yellow stars and mug showed): while he stands by night during a visit, at least half
    /// of his pixels (those the visit draws, against a night without one at the same tick) are at least four times as
    /// light, by the sum of their channels, as the wood round him is in the middle (the median of the same box without
    /// him).
    @Test func heStandsOutAgainstTheDarkFloor() throws {
        let tick = 15 * 24
        func frame(visit: Bool) throws -> RGBAImage {
            let steps = visit ? [Moment.Step(at: 1, do: "fire visit")] : []
            let run = try GlyphMomentRun(moment: Moment(name: "on the floor", at: "2026-10-26T23:30", steps: steps),
                                         theme: Self.baked, size: "960x600", forms: [.strip])
            return try Shot.withRenderer { renderer in try run.frames([tick], renderer: renderer)[0] }
        }
        let empty = try frame(visit: false), visit = try frame(visit: true)
        let scale = Double(GlyphShot.scale), left = Double(visit.width) / scale - 256, floor = Double(visit.height) / scale
        let sum = { (image: RGBAImage, i: Int) in (0..<3).reduce(0) { $0 + Int(image.pixels[i + $1]) } }
        var wood: [Int] = [], his: [Int] = []
        for y in Int((floor - Self.manStands.u - Self.manFrame.height) * scale)..<Int((floor - Self.manStands.u) * scale) {
            for x in Int((left + Self.manStands.x - 16) * scale)..<Int((left + Self.manStands.x + 16) * scale) {
                let i = (y * visit.width + x) * 4
                wood.append(sum(empty, i))
                if (0..<3).contains(where: { empty.pixels[i + $0] != visit.pixels[i + $0] }) { his.append(sum(visit, i)) }
            }
        }
        let middle = wood.sorted()[wood.count / 2]
        let light = his.filter { $0 >= 4 * middle }.count
        #expect(!his.isEmpty, "he is not by the stone at tick \(tick)")
        #expect(2 * light >= his.count, "\(light) of his \(his.count) pixels are four times as light as the wood round him, \(middle)")
    }

    /// Two pixels are of one ink while each channel lies within this of the other (the plan's rule for "of an ink").
    static let sameInk = 12

    /// The lantern hangs beside the crystal over where he stands, and the light it sheds on the floor round him lies on
    /// him and his own surfaces take it. During a visit, read while he stands by the stone at the same tick on a night
    /// on which the agent asks and one on which it does not: of his own pixels (those the visit draws in his box), pairs
    /// side by side that are of one colour without the question come apart by more than an ink under it. The glow's
    /// haze, laid over the toned picture, moves two such pixels alike and parts none of them (his surfaces given no
    /// `takes`: 0 pairs), so a single pair is the claim: only a surface that takes the light sends one of the two to the
    /// next ink of its weave and leaves the other.
    @Test func theFiresLightReachesTheManWhereHeStands() throws {
        let tick = 15 * 24
        func frame(visit: Bool, asking: Bool) throws -> RGBAImage {
            var steps: [Moment.Step] = []
            if visit { steps.append(Moment.Step(at: 1, do: "fire visit")) }
            if asking { steps.append(Moment.Step(at: 12, do: "signal asking")) }
            let run = try GlyphMomentRun(moment: Moment(name: "by the stone", at: "2026-10-26T23:30", steps: steps),
                                         theme: Self.baked, size: "960x600", forms: [.strip])
            return try Shot.withRenderer { renderer in try run.frames([tick], renderer: renderer)[0] }
        }
        let empty = try frame(visit: false, asking: false)
        let calm = try frame(visit: true, asking: false), asked = try frame(visit: true, asking: true)
        let scale = Double(GlyphShot.scale), left = Double(calm.width) / scale - 256, floor = Double(calm.height) / scale
        let box = Self.manBox
        let x0 = Int((left + box.x0) * scale), x1 = Int((left + box.x1) * scale)
        func rgb(_ image: RGBAImage, _ x: Int, _ y: Int) -> [Int] {
            let i = (y * image.width + x) * 4
            return (0..<3).map { Int(image.pixels[i + $0]) }
        }
        let apart = { (a: [Int], b: [Int]) in zip(a, b).map { abs($0 - $1) }.max() ?? 0 }
        var his = 0, split = 0
        for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
            for x in x0..<x1 {
                guard apart(rgb(empty, x, y), rgb(calm, x, y)) > 0 else { continue }
                his += 1
                guard x + 1 < x1, apart(rgb(empty, x + 1, y), rgb(calm, x + 1, y)) > 0,
                      rgb(calm, x, y) == rgb(calm, x + 1, y) else { continue }
                if apart(rgb(asked, x, y), rgb(asked, x + 1, y)) > Self.sameInk { split += 1 }
            }
        }
        #expect(his > 0, "he is not by the stone at tick \(tick)")
        #expect(split > 0, "under the question \(split) pairs of his \(his) pixels come apart by an ink where he stands")
    }

    // MARK: The wait

    /// The stone and the floor at its foot, in points of the canvas: `PLACE.stoneBox` in wood.js (the stone's middle
    /// ± its reach, from 10 pt under its foot to 4 over its top), and its middle, `STONE.x`.
    static let stoneBox = (x0: 41.0, x1: 197.0, u0: 4.0, u1: 96.0)
    static let stoneMiddle = 118.0

    /// The pixels of a box of the canvas that are of one of `inks` (each channel within `sameInk` of it).
    static func ofInk(_ image: RGBAImage, _ inks: [RGB], in box: (x0: Double, x1: Double, u0: Double, u1: Double)) -> Int {
        let scale = Double(GlyphShot.scale), left = Double(image.width) / scale - 256, floor = Double(image.height) / scale
        var count = 0
        for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
            for x in Int((left + box.x0) * scale)..<Int((left + box.x1) * scale) {
                let i = (y * image.width + x) * 4
                if inks.contains(where: { ink in
                    abs(Int(image.pixels[i]) - Int(ink.r)) <= sameInk && abs(Int(image.pixels[i + 1]) - Int(ink.g)) <= sameInk
                        && abs(Int(image.pixels[i + 2]) - Int(ink.b)) <= sameInk
                }) { count += 1 }
            }
        }
        return count
    }

    /// The frost's inks by night (the night moment's sun is far under the first stop): the ramp of the surface the
    /// frost's cells are drawn in, which nothing else on the stone is drawn in.
    static func frostInks() throws -> [RGB] {
        let theme = Self.baked
        let frost = try #require(theme.layers.first { $0.name == "frost" }, "the crystal has no frost")
        try #require(frost.cells.count >= GlyphToneCell.recordBytes, "the frost lays no cell")
        let surface = theme.surfaces[GlyphToneCell.at(0, in: frost.cells).surface]
        let night = try #require(theme.inks.stops.min { $0.elevation < $1.elevation })
        return surface.ramp.map { night.colours[$0] }
    }

    /// While a question waits, frost creeps over the stone from its foot, and at the answer it thaws: with `waited`
    /// pinned at 0, 5, 15 and 45 minutes, read five inertias after the pin, the stone's box holds no pixel of the
    /// frost's inks at 0 and at 5 and more at each wait after; and a wait of 45 minutes answered at 30 s has none
    /// again 30 s later.
    @Test func frostSpreadsWithTheWaitAndThawsWhenItEnds() throws {
        let inks = try Self.frostInks()
        let tick = 30 * 24 + 1
        let frost = try [0.0, 5, 15, 45].map { waited in
            Self.ofInk(try Self.frames(["waited": waited], at: [tick])[0], inks, in: Self.stoneBox)
        }
        #expect(frost[0] == 0 && frost[1] == 0 && frost[1] < frost[2] && frost[2] < frost[3],
                "frost pixels on the stone at 0, 5, 15 and 45 minutes waited: \(frost)")
        let answered = Moment(name: "answered", at: "2026-10-26T23:30",
                              steps: [Moment.Step(at: 0, do: "number waited 45"), Moment.Step(at: 30, do: "number waited 0")])
        let run = try GlyphMomentRun(moment: answered, theme: Self.baked, size: "960x600", forms: [.strip])
        let frames = try Shot.withRenderer { renderer in try run.frames([30 * 24, 60 * 24], renderer: renderer) }
        let (before, after) = (Self.ofInk(frames[0], inks, in: Self.stoneBox), Self.ofInk(frames[1], inks, in: Self.stoneBox))
        #expect(before > 0 && after == 0, "frost pixels on the stone when answered, \(before), and 30 s later, \(after)")
    }

    /// The frost at its fullest reads in a window as needles of ice and not as a speckle or a fringe (as it once did),
    /// thickest on the stone's side the gap's moonlight falls on: at 45 minutes waited, read five inertias after the pin,
    /// the stone's half toward the gap holds at least twice the frost's pixels of its far half, and at least a fifth of
    /// the frost's pixels stand in an upright run of the frost's inks three points tall.
    @Test func theFullFrostStandsInNeedlesOnTheGapsSide() throws {
        let inks = try Self.frostInks()
        let image = try Self.frames(["waited": 45], at: [30 * 24 + 1])[0]
        let (far, near) = Self.halves(Self.stoneBox, at: Self.stoneMiddle)
        let (left, right) = (Self.ofInk(image, inks, in: far), Self.ofInk(image, inks, in: near))
        #expect(right >= 2 * left, "frost pixels on the stone's far half, \(left), and on its half toward the gap, \(right)")
        let scale = Double(GlyphShot.scale), x0 = Double(image.width) / scale - 256, floor = Double(image.height) / scale
        let box = Self.stoneBox
        func frost(_ x: Int, _ y: Int) -> Bool {
            let i = (y * image.width + x) * 4
            return inks.contains { ink in
                abs(Int(image.pixels[i]) - Int(ink.r)) <= Self.sameInk && abs(Int(image.pixels[i + 1]) - Int(ink.g)) <= Self.sameInk
                    && abs(Int(image.pixels[i + 2]) - Int(ink.b)) <= Self.sameInk
            }
        }
        let tall = 3 * GlyphShot.scale
        var pixels = 0, standing = 0
        for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
            for x in Int((x0 + box.x0) * scale)..<Int((x0 + box.x1) * scale) where frost(x, y) {
                pixels += 1
                // In a run up or down through this pixel at least three points tall.
                var up = 0, down = 0
                while y - up - 1 >= 0, frost(x, y - up - 1) { up += 1 }
                while y + down + 1 < image.height, frost(x, y + down + 1) { down += 1 }
                if up + down + 1 >= tall { standing += 1 }
            }
        }
        #expect(pixels > 0 && 5 * standing >= pixels, "\(standing) of the frost's \(pixels) pixels stand in a run three points tall")
    }

    /// The frost glints only where its ice lies: each glint loop (`frost-glint-<stage>`, shown over the minutes waited
    /// at which that many parts show) lays its cells only on cells the frost's first `stage` parts lay, never on bare
    /// stone, and the glints flash somewhere.
    @Test func theFrostGlintsOnlyOnItsNeedles() throws {
        let theme = Self.baked
        let frost = try #require(theme.layers.first { $0.name == "frost" }, "the crystal has no frost")
        func places(_ layer: GlyphLayer, frames: Range<Int>) -> Set<Int> {
            Set(frames.flatMap { n in
                let frame = layer.frames[n]
                return (frame.first..<(frame.first + frame.cells)).map {
                    let cell = GlyphToneCell.at($0, in: layer.cells)
                    return cell.column * 8192 + cell.row
                }
            })
        }
        let glints = theme.layers.filter { $0.name.hasPrefix("frost-glint-") }
        #expect(!glints.isEmpty, "the frost has no glints")
        var flashes = 0, offTheIce: [String] = []
        for layer in glints {
            let stage = try #require(Int(layer.name.dropFirst("frost-glint-".count)), "\(layer.name) names no stage")
            let ice = places(frost, frames: 0..<min(stage, frost.frames.count))
            let lit = places(layer, frames: 0..<layer.frames.count)
            flashes += lit.count
            let off = lit.subtracting(ice)
            if !off.isEmpty { offTheIce.append("\(layer.name): \(off.count)") }
        }
        #expect(flashes > 0, "no glint flashes")
        #expect(offTheIce.isEmpty, "glints where the frost has not lain: \(offTheIce)")
    }

    /// The question is no weaker over a long wait: the wait's floor sinks the lantern's light at rest, never the
    /// question's, and the frost lies under it. At one tick, the core's 3-pt blocks that differ between a run that asks
    /// and one that does not, both with `waited` pinned at 45, are at least nine tenths as many as with it at 0.
    @Test func theQuestionIsAsStrongOverFullFrost() throws {
        let tick = 36 * 24
        func differ(waited: Double) throws -> Int {
            try Shot.withRenderer { renderer in
                var cores: [[SIMD3<Float>]] = []
                for asking in [false, true] {
                    var steps = [Moment.Step(at: 0, do: "number waited \(waited)")]
                    if asking { steps.append(Moment.Step(at: 31, do: "signal asking")) }
                    let run = try GlyphMomentRun(moment: Moment(name: "asked", at: "2026-10-26T23:30", steps: steps),
                                                 theme: Self.baked, size: "960x600", forms: [.strip])
                    let image = try run.frames([tick], renderer: renderer)[0]
                    let core = try GlyphShot.rect("core", theme: Self.baked, options: run.options, tick: tick,
                                                  scale: GlyphShot.scale)
                    cores.append(GlyphCheck.coreCells(image, core: core))
                }
                return GlyphCheck.difference(cores[0], cores[1]).cells
            }
        }
        let clear = try differ(waited: 0), frosted = try differ(waited: 45)
        #expect(clear > 0 && 10 * frosted >= 9 * clear,
                "the core's blocks the question changes: \(clear) with nothing waited, \(frosted) over full frost")
    }

    // MARK: The spirits

    /// Where the crystal stands on the stone's crown, in points of the canvas: `PLACE.root` in wood.js (`ROOT_X` and the
    /// stone's top there). The spirits keep to its left, the man to its right.
    static let root = (x: 110.0, u: 92.0)

    /// While the spirits and the visit play at once, they never cross: at every other second from the spirits' start to
    /// their end, the frame with both differs from the frame with the visit alone only left of the stone's crown, and
    /// somewhere there while they are out.
    @Test func whileBothPlayTheSpiritsKeepLeftOfTheStone() throws {
        let fired = 5, ticks = Array(stride(from: (fired + 1) * 24, through: (fired + 30) * 24, by: 48))
        func frames(spirits: Bool) throws -> [RGBAImage] {
            var steps = [Moment.Step(at: 1, do: "fire visit")]
            if spirits { steps.append(Moment.Step(at: Double(fired), do: "fire spirits")) }
            let run = try GlyphMomentRun(moment: Moment(name: "both", at: "2026-10-26T23:30", steps: steps),
                                         theme: Self.baked, size: "960x600", forms: [.strip])
            return try Shot.withRenderer { renderer in try run.frames(ticks, renderer: renderer) }
        }
        let visit = try frames(spirits: false), both = try frames(spirits: true)
        let scale = Double(GlyphShot.scale), left = Double(visit[0].width) / scale - 256
        let line = Int((left + Self.root.x) * scale)
        var leftOf = 0
        var rightOf: [Int: Int] = [:]
        for (n, tick) in ticks.enumerated() {
            let a = visit[n], b = both[n]
            for y in 0..<a.height {
                for x in 0..<a.width {
                    let i = (y * a.width + x) * 4
                    guard a.pixels[i] != b.pixels[i] || a.pixels[i + 1] != b.pixels[i + 1]
                        || a.pixels[i + 2] != b.pixels[i + 2] else { continue }
                    if x < line { leftOf += 1 } else { rightOf[tick, default: 0] += 1 }
                }
            }
        }
        #expect(leftOf > 0, "no spirit is out at any of the ticks \(ticks)")
        #expect(rightOf.isEmpty, "pixels of the spirits right of the stone's crown, by tick: \(rightOf.sorted { $0.key < $1.key })")
    }

    /// Every tone cell the question and the urgency lay, in every frame, lies in the canvas's right 240 pt and its
    /// lowest 600 pt, the core every window shows; and each lays at least one.
    @Test func theQuestionAndTheUrgencyAreInsideTheCore() throws {
        let theme = Self.baked
        let tone = try #require(theme.canvas.toneCell, "the crystal has no tone")
        let d = theme.density
        let width = Double(tone.width) / d, height = Double(tone.height) / d
        let canvasWidth = Double(theme.canvas.columns * theme.canvas.cell.width)
        let canvasHeight = Double(theme.canvas.rows * theme.canvas.cell.height)
        for name in ["flame-asking", "flame-urgent"] {
            let layer = try #require(theme.layers.first { $0.name == name }, "no layer \(name)")
            let count = layer.cells.count / GlyphToneCell.recordBytes
            #expect(count > 0, "\(name) draws nothing")
            let outside = (0..<count).map { GlyphToneCell.at($0, in: layer.cells) }.filter { cell in
                let left = Double(cell.column) * width, top = Double(cell.row) * height
                return left < canvasWidth - 240 || top < canvasHeight - 600
            }
            #expect(outside.isEmpty, "\(name): \(outside.count) tone cells outside the core, the first at column \(outside.first?.column ?? 0), row \(outside.first?.row ?? 0)")
        }
    }

    /// The lantern's flame, `PLACE.fire` in wood.js (the hook at u 127, the flame 12 pt under it), in points of the canvas.
    static let fire = (x: 190.0, u: 115.0)

    /// The urgency's red lies round the lantern and never on the trunks (it once filled the two near stems with red bars
    /// nearly 300 pt high, and later with crimson strips from the floor to over the lantern, which read as trunks on
    /// fire): on an urgent night, over a beat, no pixel of the two stems beside the lantern, from over its pool on the
    /// floor to 140 pt over its flame and clear of its halo, is of the urgency's red (red over twice its green and more
    /// than 100 over it; the question's amber climb, which the stems keep, is at most 80 over); and over the lantern no
    /// pixel of them comes within 15 % of the brightness of the lantern's glass at its brightest (the red bars came
    /// within 3 %).
    @Test func theUrgencysLightStaysRoundTheLantern() throws {
        let theme = Self.baked
        let ticks = Array(stride(from: 48, to: 72, by: 2))
        let run = try GlyphMomentRun(moment: Moment(name: "urgent", at: "2026-10-26T23:30",
                                                    steps: [Moment.Step(at: 0, do: "signal asking 121")]),
                                     theme: theme, size: "960x600", forms: [.strip])
        let frames = try Shot.withRenderer { renderer in try run.frames(ticks, renderer: renderer) }
        func brightest(_ box: (x0: Double, x1: Double, u0: Double, u1: Double)) -> Int {
            let scale = Double(GlyphShot.scale)
            return frames.map { image in
                let left = Double(image.width) / scale - 256, floor = Double(image.height) / scale
                var best = 0
                for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
                    for x in Int((left + box.x0) * scale)..<Int((left + box.x1) * scale) {
                        let i = (y * image.width + x) * 4
                        best = max(best, Int(image.pixels[i]) + Int(image.pixels[i + 1]) + Int(image.pixels[i + 2]))
                    }
                }
                return best
            }.max() ?? 0
        }
        // The glass, and the stems left and right of the lantern from over its top: `STEMS[2]` and `STEMS[3]` in wood.js.
        let glass = brightest((Self.fire.x - 4, Self.fire.x + 4, Self.fire.u - 2, Self.fire.u + 6))
        let stems = max(brightest((168, 182, Self.fire.u + 24, Self.fire.u + 140)),
                        brightest((204, 220, Self.fire.u + 24, Self.fire.u + 140)))
        #expect(100 * stems <= 85 * glass, "the stems over the lantern at their brightest, \(stems), and the glass, \(glass)")
        func red(_ box: (x0: Double, x1: Double, u0: Double, u1: Double)) -> Int {
            let scale = Double(GlyphShot.scale)
            return frames.map { image in
                let left = Double(image.width) / scale - 256, floor = Double(image.height) / scale
                var count = 0
                for y in Int((floor - box.u1) * scale)..<Int((floor - box.u0) * scale) {
                    for x in Int((left + box.x0) * scale)..<Int((left + box.x1) * scale) {
                        let i = (y * image.width + x) * 4
                        let r = Int(image.pixels[i]), g = Int(image.pixels[i + 1])
                        if r > 2 * g && r - g > 100 { count += 1 }
                    }
                }
                return count
            }.max() ?? 0
        }
        // The stems' far sides, clear of the lantern's own halo and sparks between them, and over its pool on the floor.
        let reds = [red((166, 173, 14, Self.fire.u + 140)), red((207, 220, 14, Self.fire.u + 140))]
        #expect(reds.allSatisfy { $0 == 0 }, "pixels of the urgency's red on the stems left and right of the lantern: \(reds)")
    }

    // MARK: The sky

    /// The gap in the crowns, in points of the canvas: `PLACE.gap` in wood.js.
    static let gap = (x0: 155.0, x1: 225.0, u0: 532.0, u1: 578.0)

    /// The middle of the brightest 3 × 3 pt block of a box of the canvas, by the sum of its pixels' channels.
    static func brightest(_ image: RGBAImage, in box: (x0: Double, x1: Double, u0: Double, u1: Double)) -> (x: Double, u: Double) {
        let scale = Double(GlyphShot.scale), left = Double(image.width) / scale - 256, floor = Double(image.height) / scale
        let side = 3 * GlyphShot.scale
        var best = (sum: -1, x: 0.0, u: 0.0)
        for y in stride(from: Int((floor - box.u1) * scale), through: Int((floor - box.u0) * scale) - side, by: side) {
            for x in stride(from: Int((left + box.x0) * scale), through: Int((left + box.x1) * scale) - side, by: side) {
                var sum = 0
                for dy in 0..<side {
                    for dx in 0..<side {
                        let i = ((y + dy) * image.width + x + dx) * 4
                        sum += Int(image.pixels[i]) + Int(image.pixels[i + 1]) + Int(image.pixels[i + 2])
                    }
                }
                if sum > best.sum {
                    best = (sum, (Double(x + side / 2)) / scale - left, floor - Double(y + side / 2) / scale)
                }
            }
        }
        return (best.x, best.u)
    }

    /// The moon stands where the real one does: on a night with the moon full, at 35° and its light pinned, with its
    /// bearing near the left end of the gap's span and then near its right end, the brightest 3-pt block of the gap
    /// lies in its left half and then in its right (read 20 s after the pin, once the cover has let the moon out).
    @Test func theMoonCrossesTheGapWithItsBearing() throws {
        let tick = 20 * 24 + 1, middle = (Self.gap.x0 + Self.gap.x1) / 2
        let moon = ["moonElevation": 35.0, "moonPhase": 0.5, "moonlight": 0.6]
        let east = try Self.frames(moon.merging(["moonBearing": -35]) { $1 }, at: [tick])[0]
        let west = try Self.frames(moon.merging(["moonBearing": 35]) { $1 }, at: [tick])[0]
        let (rising, setting) = (Self.brightest(east, in: Self.gap), Self.brightest(west, in: Self.gap))
        #expect(rising.x < middle && setting.x > middle,
                "the gap's brightest block with the moon at -35°, \(rising), and at 35°, \(setting); the gap's middle at x \(middle)")
    }

    /// The moon comes into the gap from behind the crowns and never pops in at the end of its span (it once showed a
    /// tenth of its disc on the tick its span began): with the moon full at 35°, at a bearing half a degree inside
    /// each end of the span its layer shows in (read from its `when`) and at one a degree outside it, where it does
    /// not show, the crowns' band over the strip is the same to the pixel.
    @Test func theMoonComesIntoItsSpanBehindTheCrowns() throws {
        let moon = try #require(Self.baked.layers.first { $0.name == "moon" }, "no layer moon")
        let span = try #require(moon.when.first { $0.hasPrefix("in:moonBearing:") }, "the moon has no span")
            .split(separator: ":").dropFirst(2).compactMap { Double($0) }
        try #require(span.count == 2, "the moon's span reads \(span)")
        let tick = 20 * 24 + 1, band = (x0: 40.0, x1: 256.0, u0: 480.0, u1: 600.0)
        let pinned = ["moonElevation": 35.0, "moonPhase": 0.5, "moonlight": 0.6]
        for (inside, outside) in [(span[0] + 0.5, span[0] - 1), (span[1] - 0.5, span[1] + 1)] {
            let shown = try Self.frames(pinned.merging(["moonBearing": inside]) { $1 }, at: [tick])[0]
            let gone = try Self.frames(pinned.merging(["moonBearing": outside]) { $1 }, at: [tick])[0]
            let seen = Self.differing(shown, gone, in: band)
            #expect(seen == 0, "\(seen) pixels of the moon show at bearing \(inside), the end of its span")
        }
    }

    /// The crowns close into one mass across the strip's top with the gap the one hole in it, not loose clumps with
    /// the air between them (as they once were): every cell of the crowns' still from 96 pt in from the canvas's left (left of it they thin toward the text through dots)
    /// to its right edge, between 548 and 600 pt up, is laid whole in a surface other than the air's, except in the
    /// gap's box with a margin of 8 pt.
    @Test func theCrownsCloseAcrossTheStripsTop() throws {
        let theme = Self.baked
        let tone = try #require(theme.canvas.toneCell, "the crystal has no tone")
        let width = Double(tone.width) / theme.density, height = Double(tone.height) / theme.density
        let canvasHeight = Double(theme.canvas.rows * theme.canvas.cell.height)
        let canopy = try #require(theme.layers.first { $0.name == "canopy" }, "no layer canopy")
        let step = Double(canopy.tone?.step ?? 1)
        var laid: [Int: GlyphToneCell] = [:]
        for n in 0..<canopy.cells.count / GlyphToneCell.recordBytes {
            let cell = GlyphToneCell.at(n, in: canopy.cells)
            laid[cell.column * 8192 + cell.row] = cell
        }
        // The air, which the still lays low down under the crowns.
        let low = Int((canvasHeight - 300) / (height * step)), mid = Int(150 / (width * step))
        let air = try #require(laid[mid * 8192 + low], "the crowns' still lays nothing at u 300").surface
        let gap = Self.gap
        var open: [String] = []
        for column in Int(96 / (width * step))..<Int(256 / (width * step)) {
            for row in Int((canvasHeight - 600) / (height * step))..<Int((canvasHeight - 548) / (height * step)) {
                let x = (Double(column) + 0.5) * width * step, u = canvasHeight - (Double(row) + 0.5) * height * step
                if x > gap.x0 - 8 && x < gap.x1 + 8 && u > gap.u0 - 8 && u < gap.u1 + 8 { continue }
                let cell = laid[column * 8192 + row]
                if cell == nil || cell!.surface == air || cell!.coverage < GlyphToneCell.full {
                    open.append("x \(x) u \(u)")
                }
            }
        }
        #expect(open.isEmpty, "\(open.count) cells of the strip's top open to the air, the first at \(open.prefix(3))")
    }

    /// A stem of the wood, the second from the left, below the crowns: `STEMS[1]` in wood.js, its middle x 86 and 20 pt
    /// wide, from over the crystal's box (the stem stands behind the crystal, which takes the moon's light by its own
    /// follow) to under its clump.
    static let stemBox = (x0: 74.0, x1: 98.0, u0: crystalBox.u1 + 2, u1: 380.0)
    /// The stone's box under the crystal's (`stoneBox` up to 2 pt under `crystalBox`), since the crystal takes the
    /// moon's light too, by its own follow.
    static let stoneUnderTheCrystal = (x0: stoneBox.x0, x1: stoneBox.x1, u0: stoneBox.u0, u1: crystalBox.u0 - 2)

    /// The halves of a box left and right of x.
    static func halves(_ box: (x0: Double, x1: Double, u0: Double, u1: Double), at x: Double)
        -> (left: (x0: Double, x1: Double, u0: Double, u1: Double), right: (x0: Double, x1: Double, u0: Double, u1: Double)) {
        ((box.x0, x, box.u0, box.u1), (x, box.x1, box.u0, box.u1))
    }

    /// The moon's light comes from the gap, up and to the right of the stone: with the moon out of the gap (bearing
    /// 120°) and `moonlight` pinned at 0.6 and then at 0, read five of its 3-s inertias after the pin, the light changes
    /// the stone's half toward the gap and the stem's edge toward it at least three times as much as their far halves,
    /// and the lit half of each, at least a tenth of its pixels (a lit side, not a speckle).
    @Test func theMoonlightLiesOnTheSidesOfTheStoneAndTheStemsThatFaceTheGap() throws {
        let tick = 20 * 24 + 1
        let moon = ["moonElevation": 35.0, "moonPhase": 0.5, "moonBearing": 120]
        let lit = try Self.frames(moon.merging(["moonlight": 0.6]) { $1 }, at: [tick])[0]
        let dark = try Self.frames(moon.merging(["moonlight": 0]) { $1 }, at: [tick])[0]
        let scale = Double(GlyphShot.scale)
        for (name, box, middle) in [("stone", Self.stoneUnderTheCrystal, Self.stoneMiddle), ("stem", Self.stemBox, 86.0)] {
            let (far, near) = Self.halves(box, at: middle)
            let (dim, bright) = (Self.differing(lit, dark, in: far), Self.differing(lit, dark, in: near))
            let area = Int((near.x1 - near.x0) * (near.u1 - near.u0) * scale * scale)
            #expect(bright >= 3 * dim && bright * 10 >= area,
                    "pixels the moonlight changes on the \(name)'s far half, \(dim), and its half toward the gap, \(bright), of \(area)")
        }
    }
}
