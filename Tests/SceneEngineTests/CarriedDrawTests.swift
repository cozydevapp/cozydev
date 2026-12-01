import Foundation
import Testing
import CozyCore
@testable import SceneEngine

/// A thing of the theme's in his hands is drawn in his own overlay, in the same sprite as he is:
/// its grip on his frame's hand
/// point, over him but for his hand on it (and his near forearm, in his arms), behind him in the turn in his arms
/// [judge 1, round 1; the controller's ruling after it], in the theme's colours of the hour.
@Suite struct CarriedDrawTests {
    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    /// The goods' palette: the thing's body in ink 1, its grip's pixel in ink 2, one pair by night and one by day.
    static let night = ["#102030", "#405060"], day = ["#c08040", "#e0c0a0"]
    static let goods = Palette(stops: [
        PaletteStop(elevation: -10, colors: night), PaletteStop(elevation: 30, colors: day),
    ])

    /// A plate of ink 1 with its grip's pixel in ink 2, so the grip is found in his sprite.
    static func plate(width: Int, height: Int, grip: [Int]) -> Plate {
        Plate(
            palette: "goods", width: width, height: height,
            shapes: [
                Shape(geometry: .box(x: 0, y: 0, w: Double(width), h: Double(height)), ink: 1),
                Shape(geometry: .box(x: Double(grip[0]), y: Double(grip[1]), w: 1, h: 1), ink: 2),
            ])
    }

    /// A crate in his arms, gripped near its far edge so it reaches back over his far hand, and a bicycle he leads by its handlebar, up at its front.
    static let things: [String: CarriedThing] = [
        "crate": CarriedThing(plate: "crate", held: .arms, grip: [7, 4]),
        "bike": CarriedThing(plate: "bike", held: .led, grip: [13, 2]),
    ]

    /// The test doc with the two things, and a catch that carries the crate home from where he starts, at the other
    /// end of the window ("far").
    static func doc() -> SceneDoc {
        var doc = DocSceneTests.doc(
            plates: [
                "crate": plate(width: 11, height: 9, grip: things["crate"]!.grip),
                "bike": plate(width: 16, height: 12, grip: things["bike"]!.grip),
            ],
            places: ["far": Anchor(x: 20, y: 0, fromRight: true)], paths: [PathEdge(from: "home", to: "far", kind: .walk)],
            palettes: ["goods": goods])
        doc.carried = things
        doc.scripts = ["catch": SceneScript(steps: [ScriptStep(seconds: 2, place: "home", carry: .things(["crate"]))])]
        return doc
    }

    func scene(_ doc: SceneDoc, elevation: Double? = nil) throws -> DocScene {
        let scene = DocScene(doc: try DocSceneTests.validated(doc), world: { WorldInputs() })
        if let elevation { scene.adjustWorld = { $0.sun.elevation = elevation } }
        try scene.prepare(renderer)
        return scene
    }

    /// The ink of a figure's sprite at a scene pixel, as its overlay draws it: 0 off the sprite.
    static func ink(_ draw: FigureDraw, _ x: Int, _ y: Int) -> UInt8 {
        let r = draw.spriteRect
        guard x >= r.x, x < r.x + r.width, y >= r.y, y < r.y + r.height else { return 0 }
        let column = draw.mirrored ? r.x + r.width - 1 - x : x - r.x
        return draw.sprite.pixels[(y - r.y) * draw.sprite.width + column]
    }

    /// Where his frame's hand point is in scene pixels, for his box's top left and the way he faces.
    static func hand(_ held: Held, frame: Int, box: (x: Int, y: Int), facingRight: Bool) -> (x: Int, y: Int) {
        let point = (held == .arms ? ManHold.hand : ManLead.hand)[frame]
        let faced = facingRight ? point : ManSprites.mirrored(point)
        return (box.x + faced.x, box.y + faced.y)
    }

    /// His figure placed by hand: at x 60 with his feet on row 70, in a pose and frame, with or without a thing.
    func figure(
        _ scene: DocScene, pose: ManPose, frame: Int, facingRight: Bool, carried: CarriedDraw?, at t: TimeInterval = 0
    ) throws -> FigureDraw {
        let man = ManPlacement(x: 60, feetRow: 70, pose: pose, frame: frame, facingRight: facingRight, hidden: false)
        let drawn = try #require(scene.manDraw(man, face: .rest, at: 0, carried: carried))
        let at = DocSceneTests.frame(t)
        return try #require(scene.manFigureDraw(drawn, frame: at, moment: scene.moment(for: at)))
    }

    /// The rasteriser measures a pixel only against the shapes whose bounds hold it, and still gives each pixel the
    /// ink of the last shape that covers it, as measuring every shape would: one shape of each kind, overlapping and
    /// partly outside the plate.
    @Test func aBoundedRasterGivesThePixelsTheShapesCover() {
        let plate = Plate(
            palette: "goods", width: 40, height: 30,
            shapes: [
                Shape(geometry: .ellipse(cx: 6, cy: 8, rx: 10, ry: 7.5), ink: 1),
                Shape(geometry: .box(x: 4.5, y: 3.25, w: 20.5, h: 12), ink: 2),
                Shape(geometry: .taper(cx: 30, top: -4, bottom: 22.5, topWidth: 6, bottomWidth: 15), ink: 3),
                Shape(geometry: .poly(points: [[12, 18], [44, 20.5], [26, 34], [8, 27]]), ink: 4),
                Shape(geometry: .line(x0: -3, y0: 29, x1: 37.5, y1: 1, width: 3), ink: 5),
            ])
        let raster = CarriedSprites.raster(plate)
        var points: [SIMD2<Float>] = []
        let shapes = plate.shapes.map { PlateShape($0, points: &points) }
        #expect(raster.width == plate.width && raster.height == plate.height)
        var mismatches: [String] = []
        for y in 0..<plate.height {
            for x in 0..<plate.width {
                let p = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
                let ink = shapes.last { CarriedSprites.distance(p, $0, points: points) < 0 }.map { UInt8($0.ink) } ?? 0
                if raster.pixels[y * plate.width + x] != ink { mismatches.append("(\(x), \(y))") }
            }
        }
        #expect(mismatches.isEmpty, "\(mismatches)")
        // Every shape shows somewhere, so each one's bounds are put to the test.
        #expect(Set(raster.pixels) == [0, 1, 2, 3, 4, 5])
    }

    @Test func theCarriedThingSitsAtHisHand() throws {
        let scene = try scene(Self.doc())
        for (id, pose) in [("crate", ManPose.hold), ("bike", .lead)] {
            let thing = try #require(Self.things[id])
            let raster = CarriedSprites.raster(try #require(scene.doc.plates[thing.plate]))
            for frame in ManSprites.frames(pose).indices {
                for facingRight in [true, false] {
                    let bare = try figure(scene, pose: pose, frame: frame, facingRight: facingRight, carried: nil)
                    let with = try figure(
                        scene, pose: pose, frame: frame, facingRight: facingRight,
                        carried: CarriedDraw(id: id, held: thing.held))
                    let what = "\(pose) \(frame) \(facingRight ? "right" : "left")"
                    // The thing's inks follow his palette's.
                    let past = UInt8(bare.paletteRGBA.count - 1)
                    let hand = Self.hand(
                        thing.held, frame: frame, box: (bare.box.x, bare.box.y), facingRight: facingRight)
                    let step = facingRight ? 1 : -1
                    var laid = Set<[Int]>()
                    for y in 0..<raster.height {
                        for x in 0..<raster.width {
                            let ink = raster.pixels[y * raster.width + x]
                            guard ink != 0 else { continue }
                            let sx = hand.x + (x - thing.grip[0]) * step, sy = hand.y + y - thing.grip[1]
                            laid.insert([sx, sy])
                            let his = Self.ink(bare, sx, sy), got = Self.ink(with, sx, sy)
                            // It is over him but for his hands on it: led, the hand point and the pixel under it,
                            // which lie on its bar. In the turn, square to you, a thing in his arms is behind him.
                            // In his arms his whole near forearm on those rows is over it, from his hand back, and
                            // his far hand on its near edge.
                            let column = (sx - hand.x) * step, onRows = sy == hand.y || sy == hand.y + 1
                            let far = ManSprites.frames(pose)[frame].hands[.back].map {
                                let p = facingRight ? $0 : ManSprites.mirrored($0)
                                return (bare.box.x + p.x, bare.box.y + p.y)
                            }
                            let onFar = thing.held == .arms && far.map { $0.0 == sx && $0.1 == sy } == true
                            let onHand = onRows && (thing.held == .arms ? column <= 0 : column == 0) || onFar
                            let behind = thing.held == .arms && frame == ManHold.turn
                            let hisOver = behind || onHand
                            let expected = his != 0 && hisOver ? his : past + ink
                            #expect(got == expected, "\(what): (\(sx), \(sy)) is \(got), not \(expected)")
                        }
                    }
                    // At the grip his hand lies over the thing, held either way.
                    let gripped = Self.ink(with, hand.x, hand.y), his = Self.ink(bare, hand.x, hand.y)
                    #expect(his != 0, "\(what): nothing of his at his hand point")
                    #expect(gripped == his, "\(what): at his hand point is \(gripped), his own \(his)")
                    // Elsewhere he is as he is drawn without it.
                    let r = bare.spriteRect
                    for y in r.y..<(r.y + r.height) {
                        for x in r.x..<(r.x + r.width) where !laid.contains([x, y]) {
                            #expect(Self.ink(with, x, y) == Self.ink(bare, x, y), "\(what): (\(x), \(y)) changed")
                        }
                    }
                }
            }
        }
    }

    /// On a way through a door he is seen only through the way's clip, and so is the thing in his hands: while his
    /// box is wholly outside the clip, behind the door that is still shut, nothing of it is drawn, though it reaches
    /// into the doorway past his box (judge 2: a sliver of churn and the bicycle's bar on the shut door for a tick).
    /// As soon as any of him is in the clip, the thing is drawn with him.
    @Test func theCarriedThingIsDrawnOnlyWhereHeIsSeenOnAWay() throws {
        let scene = try scene(Self.doc())
        for (id, pose, frame) in [("crate", ManPose.hold, ManHold.walk), ("bike", .lead, ManLead.walk)] {
            let thing = try #require(Self.things[id])
            func drawn(clipX: Int) throws -> (bare: FigureDraw, with: FigureDraw) {
                // His box is x 60...82, rows 48...69; the doorway's clip starts at `clipX`, to his right.
                let way = WayState(
                    clip: SceneBox(x: clipX, y: 30, width: 40, height: 40), extent: SceneBox(x: 40, y: 30, width: 90, height: 40),
                    place: "home")
                func draw(_ carried: CarriedDraw?) throws -> FigureDraw {
                    let man = ManPlacement(
                        x: 60, feetRow: 70, pose: pose, frame: frame, facingRight: true, hidden: false, way: way)
                    let made = try #require(scene.manDraw(man, face: .rest, at: 0, carried: carried))
                    let at = DocSceneTests.frame(0)
                    return try #require(scene.manFigureDraw(made, frame: at, moment: scene.moment(for: at)))
                }
                return (try draw(nil), try draw(CarriedDraw(id: id, held: thing.held)))
            }
            let shut = try drawn(clipX: 84)
            #expect(shut.with.sprite == shut.bare.sprite, "\(id): drawn while he is wholly behind the door")
            let opening = try drawn(clipX: 80)
            #expect(opening.with.sprite != opening.bare.sprite, "\(id): not drawn once he is in the doorway")
        }
    }

    @Test(arguments: [(30.0, day), (-10.0, night)])
    func theCarriedThingTakesTheThemesColoursOfTheHour(elevation: Double, colours: [String]) throws {
        let scene = try scene(Self.doc(), elevation: elevation)
        let bare = try figure(scene, pose: .hold, frame: ManHold.stand, facingRight: true, carried: nil)
        let draw = try figure(
            scene, pose: .hold, frame: ManHold.stand, facingRight: true, carried: CarriedDraw(id: "crate", held: .arms))
        func rgba(_ hex: String) -> UInt32 { UInt32(hex.dropFirst(), radix: 16)! << 8 | 0xFF }
        // Its inks follow his palette's: its body's, ink 1, is seen where he does not cover it.
        let body = bare.paletteRGBA.count, grip = body + 1
        try #require(grip < draw.paletteRGBA.count, "the thing's inks have no colour")
        #expect(draw.sprite.pixels.contains(UInt8(body)), "nothing of the thing is seen")
        #expect(draw.paletteRGBA[body] == rgba(colours[0]), "its body at elevation \(elevation)")
        #expect(draw.paletteRGBA[grip] == rgba(colours[1]), "its grip at elevation \(elevation)")
    }

    @Test func theCarriedThingFollowsHisHandAcrossAResize() throws {
        let scene = try scene(Self.doc())
        var signals = SceneSignals()
        func frame(_ t: Double, width: Int) -> SceneFrame {
            DocSceneTests.frame(t, date: DocSceneTests.day.addingTimeInterval(t), signals: signals, width: width)
        }
        var t = 0.0
        var width = DocSceneTests.width
        // Where he was as the window narrowed.
        var before: Int?
        while t < 30 {
            t += 1.0 / 24
            if before == nil, t >= 1 { signals.lastTenthAt = DocSceneTests.day.addingTimeInterval(1) }
            let draws = scene.labelledFigureDraws(frame: frame(t, width: width))
            let output = try #require(scene.directorOutput(view: 1))
            guard output.carried != nil, output.man.pose == .hold, output.man.frame < ManHold.stand else { continue }
            if let before {
                // The first draw after the window narrowed, mid-walk, which moved him.
                #expect(output.man.x != before, "the resize left him at \(before)")
                let man = try #require(draws.first { $0.label == "man" }?.draw)
                #expect(man.box.x == output.man.x, "his box at \(man.box.x), he at \(output.man.x)")
                let hand = Self.hand(
                    .arms, frame: output.man.frame, box: (output.man.x, output.man.feetRow - ManSprites.pointSize.height),
                    facingRight: output.man.facingRight)
                let past = UInt8(ManPalette.man(elevation: 0, azimuth: 0).count - 1)
                // His hand lies over the grip; the crate reaches on past his side from it, three pixels out its body.
                let out = (x: hand.x + (output.man.facingRight ? 3 : -3), y: hand.y)
                #expect(Self.ink(man, out.x, out.y) == past + 1, "the crate is off his hand at \(hand)")
                return
            }
            // Mid-walk with the crate: the window narrows by 40 points.
            width -= 40
            before = output.man.x
        }
        Issue.record("he never walked with the crate")
    }

    // MARK: The thing set down

    /// The scene run a tick at a time with the catch carrying `thing` (the crate unless named) home and back out to
    /// "far": the question is asked once he walks with it facing `facingRight`, and the run goes on to the tick it
    /// first stands on the ground (`DirectorOutput.down`). His figure on the tick before, as he last held it.
    struct SetDownRun {
        var scene: DocScene
        var signals: SceneSignals
        var tick: Int
        var down: SetDown
        var held: FigureDraw
        /// All the figures drawn on the tick before.
        var drawnBefore: [FigureDraw]

        func frame(_ tick: Int) -> SceneFrame { CarriedDrawTests.frame(tick, signals: signals) }
    }

    /// The scene's frame at a tick of 1/24 s, its clock moving with it.
    static func frame(_ tick: Int, signals: SceneSignals) -> SceneFrame {
        let t = Double(tick) / 24
        return DocSceneTests.frame(t, date: DocSceneTests.day.addingTimeInterval(t), signals: signals)
    }

    func setDown(_ doc: SceneDoc = doc(), thing: String = "crate", facingRight: Bool) throws -> SetDownRun {
        var doc = doc
        doc.scripts = [
            "catch": SceneScript(steps: [
                ScriptStep(seconds: 1, place: "home", carry: .things([thing])),
                ScriptStep(seconds: 1, place: "far", carry: .things([thing])),
            ])
        ]
        let held = try #require(doc.carried[thing]?.held)
        let (pose, standing) = held == .arms ? (ManPose.hold, ManHold.stand) : (.lead, ManLead.stand)
        let scene = try scene(doc)
        var signals = SceneSignals()
        var before: FigureDraw?
        var drawnBefore: [FigureDraw] = []
        for tick in 1...(24 * 40) {
            if tick == 24 { signals.lastTenthAt = DocSceneTests.day.addingTimeInterval(1) }
            let draws = scene.labelledFigureDraws(frame: Self.frame(tick, signals: signals))
            let output = try #require(scene.directorOutput(view: 1))
            if let down = output.down {
                return SetDownRun(
                    scene: scene, signals: signals, tick: tick, down: down,
                    held: try #require(before, "it was never in his hands before it stood"), drawnBefore: drawnBefore)
            }
            drawnBefore = draws.map(\.draw)
            before = output.carried != nil ? draws.first { $0.label == "man" }?.draw : nil
            if signals.waiting == .none, output.carried != nil, output.man.pose == pose,
                output.man.frame < standing, output.man.facingRight == facingRight, output.man.place == nil
            {
                signals.waiting = .asking
            }
        }
        Issue.record("the \(thing) was never set down")
        throw CancellationError()
    }

    /// The columns of his figure where the thing's inks are.
    static func crateColumns(_ figure: FigureDraw) -> ClosedRange<Int>? {
        let past = UInt8(ManPalette.man(elevation: 0, azimuth: 0).count - 1)
        let r = figure.spriteRect
        let xs = (r.y..<(r.y + r.height)).flatMap { y in (r.x..<(r.x + r.width)).filter { ink(figure, $0, y) > past } }
        guard let lo = xs.min(), let hi = xs.max() else { return nil }
        return lo...hi
    }

    /// The thing he set down goes straight down from his hands, the columns it had there, to stand on the row he
    /// stands over; it is drawn behind him.
    @Test(arguments: [true, false]) func aThingSetDownIsAFigureBehindHim(facingRight: Bool) throws {
        let run = try setDown(facingRight: facingRight)
        #expect(run.down.facingRight == facingRight)
        let draws = run.scene.labelledFigureDraws(frame: run.frame(run.tick))
        let labels = draws.map(\.label)
        let at = try #require(labels.firstIndex(of: "down"), "no down in \(labels)")
        #expect(labels.firstIndex(of: "man") == at + 1, "\(labels)")
        let down = draws[at].draw
        #expect(down.box.y + down.box.height - 1 == run.down.feetRow - 1, "its lowest row is \(down.box.y + down.box.height - 1)")
        let held = try #require(Self.crateColumns(run.held), "nothing of the crate in his hands")
        #expect(down.box.x...(down.box.x + down.box.width - 1) == held)
        #expect(down.spriteRect == down.box && down.mirrored == !facingRight)
        #expect(run.scene.downBox(run.down) == down.box)
    }

    /// A thing he leads is over him in his hand (`CarriedSprites.compose`), so let go it stands in front of him: on
    /// the tick he lets it go its figure comes directly after his, in the columns it had in his hand on the tick
    /// before, and does not pop from over him to behind him (Sea Railway's bicycle on its doorstep).
    @Test(arguments: [true, false]) func aLedThingLetGoStandsInFrontOfHimAsHeLedIt(facingRight: Bool) throws {
        let run = try setDown(thing: "bike", facingRight: facingRight)
        let draws = run.scene.labelledFigureDraws(frame: run.frame(run.tick))
        let labels = draws.map(\.label)
        let at = try #require(labels.firstIndex(of: "down"), "no down in \(labels)")
        #expect(labels.firstIndex(of: "man") == at - 1, "\(labels)")
        let down = draws[at].draw
        let led = try #require(Self.crateColumns(run.held), "nothing of the bicycle in his hand")
        #expect(down.box.x...(down.box.x + down.box.width - 1) == led)
        #expect(down.box.y + down.box.height - 1 == run.down.feetRow - 1)
    }

    /// While it stands its draw is the same tick after tick: its overlay is drawn on the tick it is first down and
    /// not again, and nothing of the theme's layers is drawn again for it; in front of him as behind him.
    @Test(arguments: ["crate", "bike"]) func aThingSetDownIsDrawnOnce(thing: String) throws {
        let run = try setDown(thing: thing, facingRight: true)
        let view = CGSize(width: DocSceneTests.width, height: DocSceneTests.height)
        func placements(_ draws: [FigureDraw], _ keeping: [FigureOverlay.Placement?]) -> [FigureOverlay.Placement?] {
            draws.indices.map { i in
                FigureOverlay.placement(
                    for: draws[i], keeping: i < keeping.count ? keeping[i] : nil, viewSize: view, backingScale: 1)
            }
        }
        var drawn = run.drawnBefore
        var placed = placements(drawn, [])
        let themeLayers = run.scene.doc.layers.indices.filter { run.scene.doc.layers[$0].kind.isEngine == false }
        var first: (draw: FigureDraw, revisions: [Int?])?
        for tick in run.tick..<(run.tick + 48) {
            let frame = run.frame(tick)
            let labelled = run.scene.labelledFigureDraws(frame: frame)
            let at = try #require(labelled.firstIndex { $0.label == "down" }, "not down at tick \(tick)")
            let draws = labelled.map(\.draw)
            let placements = placements(draws, placed)
            let only = FigureRedraw.indices(
                draws: draws, drawn: drawn, placements: placements, placed: placed, all: false, hit: { _ in false })
            #expect(only.contains(at) == (tick == run.tick), "its overlay drawn \(only.contains(at)) at tick \(tick)")
            let revisions = themeLayers.map { run.scene.revision(layer: $0, frame: frame) }
            if let first {
                #expect(draws[at] == first.draw, "its draw changed at tick \(tick)")
                #expect(revisions == first.revisions, "a theme layer's revision changed at tick \(tick)")
            } else {
                first = (draws[at], revisions)
            }
            drawn = draws
            placed = placements
        }
    }

    /// A thing that names a plate of its own for the ground is drawn with that plate, from where it lay in his hands.
    @Test func theDownPlateIsDrawnWhenTheThingNamesOne() throws {
        var doc = Self.doc()
        let lying = Self.plate(width: 12, height: 5, grip: [0, 0])
        doc.plates["crateLying"] = lying
        doc.carried["crate"]?.down = "crateLying"
        let run = try setDown(doc, facingRight: true)
        let draws = run.scene.labelledFigureDraws(frame: run.frame(run.tick))
        let down = try #require(draws.first { $0.label == "down" }?.draw)
        #expect(down.sprite == CarriedSprites.raster(lying))
        let held = try #require(Self.crateColumns(run.held))
        #expect(down.box.x == held.lowerBound && down.box.width == 12)
        #expect(down.box.y + down.box.height == run.down.feetRow)
    }

    /// Facing left the thing stands where he held it, mirrored with him: its box is the one facing right turned
    /// about his own box.
    @Test func facingLeftItStandsMirroredWhereHeHeldIt() throws {
        let run = try setDown(facingRight: false)
        let down = try #require(run.scene.labelledFigureDraws(frame: run.frame(run.tick)).first { $0.label == "down" }?.draw)
        #expect(down.mirrored)
        var right = run.down
        right.facingRight = true
        let turned = try #require(run.scene.downBox(right))
        let his = DocScene.manBox.width
        #expect(down.box.x == 2 * run.down.x + his - turned.x - turned.width, "at \(down.box.x), turned from \(turned.x)")
        #expect(down.box.y == turned.y && down.box.width == turned.width)
    }
}
