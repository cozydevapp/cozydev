import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Lighthouse's own moments: each one reads and holds what it says, run as the app would draw it.
@Suite struct LighthouseMomentsTests {
    static let lighthouse = repo.appendingPathComponent("Themes/lighthouse")
    static let file = lighthouse.appendingPathComponent("lighthouse.scene.json")      // the committed bake, so nothing is written

    /// Every test reads the committed scene file, so the suite first holds it to be the bake of the sources as they
    /// are: a stale one fails each test with that one line.
    init() throws { _ = try shipped("lighthouse") }

    /// The tea place stays on the pixel it had when its place was found from the set-down's frame.
    @Test func theTeaPlaceIsWhereItWas() throws {
        let doc = try Shot.doc(Self.file)
        let tea = try #require(doc.places["tea"])
        #expect(tea.x == 134)
        #expect(tea.y == 50)
        #expect(tea.fromRight == true)
    }

    @Test func lighthousesMomentsHold() throws {
        let doc = try Shot.doc(Self.file)
        let moments = try Moments.load(theme: Self.lighthouse)
        #expect(moments.map(\.name) == [
            "noon", "tea-break", "tea-then-asking", "tea-from-behind", "tea-whole", "tea-asking-left", "tea-asking-mid",
            "tea-end", "tea-asked-running", "tea-to-gallery", "asking-in-rain",
            "conjure-twelve", "gallery-to-tea", "asking-at-dusk", "into-the-door", "out-of-the-door", "launched-at-dusk",
            "down-the-hatch", "done-at-night", "catch-the-fourth",
            "storm-day", "gust-in-storm", "stars-pointing", "alarm",
        ])
        let taken = Set(try Moments.all(theme: Self.lighthouse, doc: doc).filter { $0.origin != .theme }.map(\.moment.name))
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

    /// Every way he goes in or out at the door, on the balcony and the gallery, and the moments the klump's faults were found
    /// in: `measure` finds no klump alone, no klump far from his cap, no man appearing on a spot and no jump.
    @Test func lighthousesWaysInAndOutShowNoFault() throws {
        let doc = try Shot.doc(Self.file)
        let names = [
            "tea-from-behind", "tea-to-gallery", "asking-in-rain", "tea-then-asking", "gallery-to-tea", "tea-break",
            "asking-at-dusk", "conjure-twelve", "launched-at-dusk", "down-the-hatch", "tea-whole", "tea-asking-left",
            "tea-asking-mid", "into-the-door", "out-of-the-door", "tea-end", "tea-asked-running",
        ]
        let faults: Set<String> = ["klump-alone", "klump-far", "appears", "jump"]
        try Shot.withRenderer { renderer in
            for name in names {
                let moment = try Moments.resolve(name, theme: Self.lighthouse, doc: doc)
                let report = try MotionMeasures.report(
                    moment: moment, file: Self.file, options: MeasureOptions(), renderer: renderer)
                let found = report.findings.filter { faults.contains($0.kind) }
                #expect(found.isEmpty, "\(name): \(found.map { "\($0.kind) at \($0.seconds ?? -1) s: \($0.detail)" })")
            }
        }
    }

    /// The states of a moment's run, tick by tick, and the tick each step was applied on.
    static func run(_ name: String, renderer: SceneRenderer) throws -> StudioRun {
        let doc = try Shot.doc(file)
        let moment = try Moments.resolve(name, theme: lighthouse, doc: doc)
        let run = try StudioRun(file: file, source: moment.source, renderer: renderer, draws: false)
        try run.advance(to: moment.seconds)
        return run
    }

    /// The klump's feet against his cap's top at each tick from `from` to `to` seconds, in rows, positive toward the
    /// ground, with the tick's second; nil for a tick with no klump in sight.
    static func klumpOffCap(_ run: StudioRun, from: Double, to: Double) -> [(seconds: Double, off: Int?)] {
        run.ticks.filter { $0.seconds >= from - 1e-9 && $0.seconds <= to + 1e-9 }.map { tick in
            guard let man = tick.scene.man, let klump = tick.scene.klump, !klump.hidden else { return (tick.seconds, nil) }
            return (tick.seconds, klump.feetRow - (man.feetRow - 22))
        }
    }

    /// The ticks of a run on which the klump is in sight, by their index.
    static func klumpInSight(_ run: StudioRun) -> [Int] {
        run.ticks.indices.filter { run.ticks[$0].scene.klump.map { !$0.hidden } ?? false }
    }

    /// In `conjure-twelve` the klump is in sight from the first tick of his gesture to at most 8 ticks after his
    /// look ends, the ticks its glide down takes, on every tick between, and at his cap's top all the while: also
    /// through the look round before his way back, where it once stepped off toward the ground.
    @Test func theKlumpIsInSightOnlyThroughLighthousesConjuring() throws {
        try Shot.withRenderer { renderer in
            let run = try Self.run("conjure-twelve", renderer: renderer)
            let gesture = run.ticks.indices.filter {
                run.ticks[$0].scene.man?.own == "conjure" && ["conjure", "look"].contains(run.ticks[$0].scene.man?.pose)
            }
            let first = try #require(gesture.first, "he never conjured"), last = try #require(gesture.last)
            let seen = Self.klumpInSight(run)
            #expect(seen.first == first, "in sight from tick \(seen.first ?? -1), his gesture from \(first)")
            let end = try #require(seen.last)
            #expect(end > last && end <= last + 8, "in sight to tick \(end), his look to \(last)")
            #expect(seen == Array(first...end), "it went out of sight and came back")
            let from = run.ticks[first].seconds, to = run.ticks[end].seconds
            let off = Self.klumpOffCap(run, from: from, to: to).filter { $0.off != 0 }
            #expect(off.isEmpty, "\(off)")
        }
    }

    /// Over every moment of Lighthouse's, a tick with the klump in sight is one of his conjuring's gesture or his look, or
    /// lies within the 8 ticks of its glide down after one: at his tea, at the door and everywhere else it is under
    /// his cap on every tick.
    @Test func lighthousesKlumpIsNeverSeenButAtTheConjuring() throws {
        let moments = try Moments.load(theme: Self.lighthouse)
        try Shot.withRenderer { renderer in
            for moment in moments {
                let run = try Self.run(moment.name, renderer: renderer)
                let conjuring = Set(run.ticks.indices.filter {
                    ["conjure", "look"].contains(run.ticks[$0].scene.man?.pose) && run.ticks[$0].scene.man?.own == "conjure"
                })
                let seen = Self.klumpInSight(run)
                // Only `conjure-twelve` has him conjure: in every other moment it is never in sight at all.
                if moment.name != "conjure-twelve" {
                    #expect(seen.isEmpty, "\(moment.name): the klump in sight at \(seen.prefix(5).map { run.ticks[$0].seconds }) s")
                }
                let stray = seen.filter { i in !(0...8).contains { conjuring.contains(i - $0) } }
                #expect(stray.isEmpty, "\(moment.name): the klump in sight at \(stray.prefix(5).map { run.ticks[$0].seconds }) s")
                #expect(run.ticks.allSatisfy { $0.scene.klump != nil }, "\(moment.name): a tick without the klump's state")
            }
        }
    }

    /// After his tea the day's round takes him up to the gallery the way he came, in off the balcony: he is never
    /// seen at the door below between 130 and 145 s (he stood there for 1.4 s and went in again, the spec's table).
    @Test func fromHisTeaTheRoundGoesUpWithoutTheDoor() throws {
        try Shot.withRenderer { renderer in
            let run = try Self.run("tea-to-gallery", renderer: renderer)
            let door = try #require(run.placeSpots["door"])
            let seen = run.ticks.filter { tick in
                guard tick.seconds >= 130, tick.seconds <= 145, let man = tick.scene.man else { return false }
                return tick.scene.holds(["at:door"]) == true
                    || (!man.hidden && ManSpot(x: man.x, feetRow: man.feetRow) == door)
            }
            #expect(seen.isEmpty, "seen at the door at \(seen.map(\.seconds))")
            let gallery = run.ticks.contains { $0.seconds >= 130 && $0.scene.man?.place == "hatch" }
            #expect(gallery, "he did not reach the gallery after his tea")
        }
    }

    // MARK: His tea at the balcony's railing

    /// The ticks of `tea-whole` from the first he is shown pouring (his hand out to the pot) to the last the tea has
    /// him.
    static func pause(_ run: StudioRun) throws -> [TickState] {
        let poured = run.ticks.firstIndex { $0.scene.man?.pose == "pour" }
        let first = try #require(poured, "he never poured")
        let over = run.ticks[first...].firstIndex { $0.scene.man?.own != "tea" }
        let end = try #require(over, "the pause never ended")
        return Array(run.ticks[first..<end])
    }

    /// From the pour's frame he lifts the mug in until the walker first has him inside, he is never in sight without
    /// the mug, and from that tick never with it: the mug never leaves his hand in sight in an undisturbed pause.
    @Test func hisMugNeverLeavesHisHandAtLighthousesTea() throws {
        try Shot.withRenderer { renderer in
            let run = try Self.run("tea-whole", renderer: renderer)
            let mans = run.ticks.compactMap(\.scene.man)
            func mug(_ man: ManState) -> Bool {
                !man.hidden && (ManPose(rawValue: man.pose)?.showsTheMug(frame: man.frame) ?? false)
            }
            let lifted = mans.firstIndex { $0.pose == "pour" && $0.frame == 1 }
            let first = try #require(lifted, "no mug in his hand")
            let wentIn = mans[first...].firstIndex { $0.inside }
            let inside = try #require(wentIn, "he never went in with the mug")
            for man in mans[first..<inside] {
                #expect(man.hidden || mug(man), "\(man.pose) \(man.frame) at \(man.x) without the mug")
            }
            for man in mans[inside...] {
                #expect(!mug(man), "\(man.pose) \(man.frame) at \(man.x) with the mug after the door")
            }
            let leaned = Set(mans[first..<inside].filter { $0.pose == "cup" }.compactMap(\.place))
            #expect(leaned == ["tea", "balcony", "railMid"], "\(leaned)")
        }
    }

    /// Asked while he leans by the table, every tick he moves in sight off a way before he is first hidden is
    /// `hurry`, with the mug in his hand on every tick he is seen; before he is asked and after he is first hidden
    /// he is never in `hurry`. The way in at the balcony's left end is walked at its keys' pace, so there he carries.
    @Test func askedAtHisTeaHeRunsWithHisMug() throws {
        try Shot.withRenderer { renderer in
            let run = try Self.run("tea-asked-running", renderer: renderer)
            let applied = try #require(run.appliedAt.last ?? nil, "he was never asked")
            let asked = try #require(run.ticks.firstIndex { $0.tick == applied })
            let wentIn = run.ticks[asked...].firstIndex { $0.scene.man?.hidden == true }
            let hidden = try #require(wentIn, "he never went in")
            var ran = 0
            for i in (asked + 1)..<hidden {
                let man = try #require(run.ticks[i].scene.man), before = try #require(run.ticks[i - 1].scene.man)
                #expect(ManPose(rawValue: man.pose)?.showsTheMug(frame: man.frame) == true, "at \(run.ticks[i].seconds) s \(man.pose) \(man.frame) without the mug")
                guard !man.onWay, man.x != before.x else { continue }
                ran += 1
                #expect(man.pose == "hurry", "at \(run.ticks[i].seconds) s he moved in \(man.pose)")
            }
            #expect(ran >= 12, "he ran \(ran) ticks")
            let elsewhere = (run.ticks[..<asked] + run.ticks[hidden...]).filter { $0.scene.man?.pose == "hurry" }
            #expect(elsewhere.isEmpty, "hurry at \(elsewhere.prefix(5).map(\.seconds)) s")
        }
    }

    /// At the door he goes in and comes out through the arch on a way whose clip is a rectangle inside the opening.
    /// On every tick of the way, every pixel of him the clip lets through lies in the arch (its middle 12 right of his
    /// place, 13.6 either side, a half circle over its spring 15.2 up: lighthouse.js at s = 32), so nothing of him is
    /// drawn over the tower's wall, and the klump is under his cap.
    @Test func nothingOfHimShowsOverTheWallAtTheDoor() throws {
        let doc = try Shot.doc(Self.file)
        let edge = try #require(doc.paths.first { $0.from == "door" && $0.to == "hatch" })
        let way = try #require(edge.ways?.from)
        #expect(way.tucked)
        let clip = way.clip
        try Shot.withRenderer { renderer in
            for name in ["into-the-door", "out-of-the-door"] {
                let run = try Self.run(name, renderer: renderer)
                let door = try #require(run.placeSpots["door"])
                let middle = Double(door.x) + 12, half = 13.6, spring = 15.2
                func inArch(_ column: Int, _ row: Int) -> Bool {
                    let dx = Double(column) + 0.5 - middle, up = Double(door.feetRow - row) - 0.5
                    guard abs(dx) <= half, up >= 0 else { return false }
                    return up <= spring || dx * dx + (up - spring) * (up - spring) <= half * half
                }
                var ticks = 0
                for tick in run.ticks {
                    guard let man = tick.scene.man, man.onWay, man.wayPlace == "door", !man.hidden else { continue }
                    ticks += 1
                    let over = Self.litPixels(man).filter { column, row in
                        let x = column - door.x, y = row - door.feetRow
                        let shown = (clip.x..<(clip.x + clip.width)).contains(x) && (clip.y..<(clip.y + clip.height)).contains(y)
                        return shown && !inArch(column, row)
                    }
                    #expect(over.isEmpty, "\(name) at \(tick.seconds) s: \(over.count) pixels of him over the wall, \(over.prefix(4))")
                    if let klump = tick.scene.klump { #expect(klump.hidden, "\(name) at \(tick.seconds) s: the klump in sight") }
                }
                #expect(ticks >= 20, "\(name): \(ticks) ticks of him on the door's way")
            }
        }
    }

    /// The pixels his drawing lights at a tick, column and row in the window's points, as the scene draws his frame
    /// (mirrored about his box when he faces left), his box's top row 22 over his feet's row.
    static func litPixels(_ man: ManState) -> [(column: Int, row: Int)] {
        guard let pose = ManPose(rawValue: man.pose) else { return [] }
        let frames = ManSprites.frames(pose)
        guard !frames.isEmpty else { return [] }
        let frame = frames[((man.frame % frames.count) + frames.count) % frames.count], sprite = frame.sprite
        var pixels: [(column: Int, row: Int)] = []
        for r in 0..<sprite.height {
            for c in 0..<sprite.width where sprite.pixels[r * sprite.width + c] != 0 {
                let box = frame.origin.x + c
                let column = man.x + (man.facingRight ? box : ManSprites.pointSize.width - 1 - box)
                pixels.append((column, man.feetRow - man.lift - ManSprites.pointSize.height + frame.origin.y + r))
            }
        }
        return pixels
    }

    /// The columns his drawing lights at a tick, in the window's points, as the scene draws his frame (mirrored about
    /// his box when he faces left).
    static func litColumns(_ man: ManState) -> [Int] {
        guard let pose = ManPose(rawValue: man.pose) else { return [] }
        let frames = ManSprites.frames(pose)
        guard !frames.isEmpty else { return [] }
        let frame = frames[((man.frame % frames.count) + frames.count) % frames.count], sprite = frame.sprite
        var columns: [Int] = []
        for c in 0..<sprite.width where (0..<sprite.height).contains(where: { sprite.pixels[$0 * sprite.width + c] != 0 }) {
            let box = frame.origin.x + c
            columns.append(man.x + (man.facingRight ? box : ManSprites.pointSize.width - 1 - box))
        }
        return columns
    }

    /// At the balcony he comes out from behind the tower's wall and goes in behind it on a way whose clip ends at the
    /// wall. On the tick the way gives him up and on the last tick before it takes him, nothing of him or the klump on
    /// his cap is drawn at or past the wall's column, so no strip of him shows or goes over the tower in one tick.
    @Test func nothingOfHimPopsAtTheBalconysWall() throws {
        let doc = try Shot.doc(Self.file)
        let edge = try #require(doc.paths.first { $0.from == "door" && $0.to == "balcony" })
        let clip = try #require(edge.ways?.to?.clip)
        try Shot.withRenderer { renderer in
            for name in ["tea-from-behind", "tea-asking-mid", "tea-end", "tea-asked-running"] {
                let run = try Self.run(name, renderer: renderer)
                let place = try #require(run.placeSpots["balcony"])
                let wall = place.x + clip.x + clip.width
                var ends = 0
                for (before, after) in zip(run.ticks, run.ticks.dropFirst()) {
                    guard let a = before.scene.man, let b = after.scene.man, a.onWay != b.onWay else { continue }
                    let off = a.onWay ? (tick: after, man: b, way: a) : (tick: before, man: a, way: b)
                    guard off.way.wayPlace == "balcony", !off.man.hidden else { continue }
                    ends += 1
                    let past = Self.litColumns(off.man).filter { $0 >= wall }
                    #expect(past.isEmpty, "\(name) at \(off.tick.seconds) s: \(past.count) columns of him past the wall at \(wall)")
                    if let klump = off.tick.scene.klump, !klump.hidden {
                        #expect(klump.x + ManSprites.klumpPointSize.width <= wall, "\(name): the klump past the wall")
                    }
                }
                #expect(ends >= 1, "\(name): no end of the balcony's way")
            }
        }
    }
}
