import CoreGraphics
import Foundation
import ImageIO
import Metal
import Testing
import UniformTypeIdentifiers
import CozyCore
@testable import SceneEngine

/// The scene built from a SceneDoc. Every doc here is built in Swift, then encoded and read back through the
/// reader, so each one passes the rules a scene file must pass.
@Suite struct DocSceneTests {
    static let width = 160, height = 100
    /// The horizon is 0.3 of the height, so its row is 100 − 30.
    static let horizonRow = 70
    /// The base doc's layers, from the back.
    static let sky = 0, plates = 1, sprites = 2, man = 3, beam = 4
    /// Some afternoon; tests that need the sun at a height set it themselves.
    static let day = Date(timeIntervalSince1970: 1_792_400_000)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    // MARK: Docs

    /// Inks 1 red, 2 green, 3 blue, 4 white, the same at every elevation.
    static let palette = Palette(stops: [PaletteStop(elevation: 0, colors: ["#ff0000", "#00ff00", "#0000ff", "#ffffff"])])

    /// A plate as large as the layer, so its shapes are in the layer's own pixels when it stands at `board`.
    static func board(_ shapes: [Shape], palette: String = "p") -> Plate {
        Plate(palette: palette, width: width, height: height, shapes: shapes)
    }

    /// The board's top left at the layer's top left.
    static let boardAnchor = Anchor(x: 0, y: horizonRow)

    /// A 10 × 10 flipbook frame: a disc of ink `ink` at `cx`.
    static func disc(cx: Double = 5, ink: Int = 1) -> [Shape] {
        [Shape(geometry: .ellipse(cx: cx, cy: 5, rx: 4, ry: 4), ink: ink)]
    }

    static func book(frames: [[Shape]], fps: Double = 12, width: Int = 10, height: Int = 10) -> Flipbook {
        Flipbook(palette: "p", width: width, height: height, frames: frames, fps: fps)
    }

    /// A plates layer, a sprites layer, the man, and two engine layers that draw nothing yet.
    static func doc(
        plates: [String: Plate] = [:], sprites: [String: Flipbook] = [:], places: [String: Anchor] = [:],
        paths: [PathEdge] = [], tracks: [String: Track] = [:], schedules: [SlotSchedule] = [],
        routine: [RoutineEntry] = [], palettes: [String: Palette] = [:], alarm: String = "home",
        plateItems: [LayerItem] = [], spriteItems: [LayerItem] = [], plateCadence: Int = 24
    ) -> SceneDoc {
        var allPlaces = ["home": Anchor(x: 20, y: 0)]
        allPlaces.merge(places) { $1 }
        var allPalettes = ["p": palette]
        allPalettes.merge(palettes) { $1 }
        return SceneDoc(
            name: "test", title: "Test", author: "cozydev", version: "1", license: "MIT", horizon: 0.3,
            rim: [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 15, alpha: 0.9)], palettes: allPalettes,
            plates: plates, sprites: sprites, places: allPlaces, paths: paths, tracks: tracks, schedules: schedules,
            routine: routine, alarm: AlarmSpec(place: alarm, pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "sky", kind: .sky, cadence: 1440),
                LayerDoc(name: "plates", kind: .plates, cadence: plateCadence, items: plateItems),
                LayerDoc(name: "sprites", kind: .sprites, cadence: 1, items: spriteItems),
                LayerDoc(name: "man", kind: .man, cadence: 1),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
            ])
    }

    /// The doc as the reader reads it back, or a recorded failure naming every error.
    static func validated(_ doc: SceneDoc) throws -> SceneDoc {
        let data = try JSONEncoder().encode(doc)
        switch SceneDocReader.read(data) {
        case .success(let read):
            return read
        case .failure(let errors):
            Issue.record("the test doc does not read: \(errors.errors)")
            throw errors
        }
    }

    func scene(_ doc: SceneDoc, adjust: ((inout WorldSnapshot) -> Void)? = nil) throws -> DocScene {
        let scene = DocScene(doc: try Self.validated(doc), world: { WorldInputs() })
        scene.adjustWorld = adjust
        try scene.prepare(renderer)
        return scene
    }

    static func frame(
        _ t: TimeInterval, date: Date = day, view: Int = 1, signals: SceneSignals = SceneSignals(),
        width: Int = width, height: Int = height, still: Bool = false
    ) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: t, date: date, still: still, light: false, view: view, signals: signals)
    }

    func render(
        _ scene: DocScene, layer: Int, at t: TimeInterval = 0, date: Date = day, view: Int = 1,
        signals: SceneSignals = SceneSignals(), coarse: Bool = false
    ) -> RGBAImage {
        OffscreenRender.render(
            scene, renderer: renderer, width: Self.width, height: Self.height,
            frame: { _ in Self.frame(t, date: date, view: view, signals: signals) }, layers: [layer], coarse: coarse)
    }

    // MARK: Reading pixels

    static func alpha(_ image: RGBAImage, _ x: Int, _ y: Int) -> Int {
        Int(image.pixels[(y * image.width + x) * 4 + 3])
    }

    static func rgb(_ image: RGBAImage, _ x: Int, _ y: Int) -> [Int] {
        let i = (y * image.width + x) * 4
        return [Int(image.pixels[i]), Int(image.pixels[i + 1]), Int(image.pixels[i + 2])]
    }

    /// The sum of alpha / 255 over a rectangle, half-open.
    static func coverage(_ image: RGBAImage, x: Range<Int>, y: Range<Int>) -> Double {
        var sum = 0.0
        for row in y { for column in x { sum += Double(alpha(image, column, row)) / 255 } }
        return sum
    }

    /// The opaque or partly covered pixels' bounding box, or nil when the image is empty.
    static func box(_ image: RGBAImage) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
        var result: (Int, Int, Int, Int)?
        for y in 0..<image.height {
            for x in 0..<image.width where alpha(image, x, y) != 0 {
                if let r = result {
                    result = (min(r.0, x), min(r.1, y), max(r.2, x), max(r.3, y))
                } else {
                    result = (x, y, x, y)
                }
            }
        }
        return result
    }

    // MARK: Plates

    /// A flipbook plays its frames at its fps and loops, unless it holds: then its last frame stays once they have
    /// played, as a scheduled item's does (Lighthouse's wave is gone in its last frame; the UFO's beam switches on once).
    @Test func aHeldFlipbookKeepsItsLastFrame() {
        let frames: [[Shape]] = (0..<6).map { k in [Shape(geometry: .box(x: Double(k), y: 0, w: 1, h: 1), ink: 1)] }
        let loops = Flipbook(palette: "p", width: 8, height: 2, frames: frames, fps: 6)
        let held = Flipbook(palette: "p", width: 8, height: 2, frames: frames, fps: 6, hold: true)
        #expect(DocScene.frameIndex(loops, age: 0.5, held: false) == 3)
        #expect(DocScene.frameIndex(held, age: 0.5, held: false) == 3)
        #expect(DocScene.frameIndex(loops, age: 1.5, held: false) == 3, "a second on, looped round")
        #expect(DocScene.frameIndex(held, age: 1.5, held: false) == 5, "held on its last frame")
        #expect(DocScene.frameIndex(held, age: 40, held: false) == 5)
        #expect(DocScene.frameIndex(loops, age: 1.5, held: true) == 5, "a scheduled item holds either way")
    }

    @Test func platesStandStill() throws {
        let rock = Plate(
            palette: "p", width: 60, height: 40,
            shapes: [
                Shape(geometry: .ellipse(cx: 30, cy: 22, rx: 26, ry: 16), ink: 1),
                Shape(
                    geometry: .box(x: 4, y: 20, w: 52, h: 18), ink: 3, screen: Screen(pitch: 4, angle: 30, level: 0.4)),
                Shape(geometry: .line(x0: 6, y0: 4, x1: 50, y1: 30, width: 2), ink: 4),
            ])
        let scene = try scene(
            Self.doc(plates: ["rock": rock], plateItems: [LayerItem(id: "rock", plate: "rock", anchor: Anchor(x: 51, y: 47))]))
        let first = render(scene, layer: Self.plates, at: 0)
        #expect(Self.box(first) != nil)
        #expect(render(scene, layer: Self.plates, at: 1.0 / 24) == first)
        #expect(render(scene, layer: Self.plates, at: 30) == first)
    }

    @Test func paletteFollowsTheSun() throws {
        let sun = Palette(stops: [
            PaletteStop(elevation: -10, colors: ["#204060"]), PaletteStop(elevation: 10, colors: ["#a0c0e0"]),
        ])
        let doc = Self.doc(
            plates: ["wall": Self.board([Shape(geometry: .box(x: 20, y: 20, w: 40, h: 30), ink: 1)], palette: "sun")],
            palettes: ["sun": sun], plateItems: [LayerItem(id: "wall", plate: "wall", anchor: Self.boardAnchor)])
        for (elevation, expected) in [(0.0, [0x60, 0x80, 0xa0]), (-30.0, [0x20, 0x40, 0x60]), (40.0, [0xa0, 0xc0, 0xe0])] {
            let scene = try scene(doc) { $0.sun.elevation = elevation }
            let image = render(scene, layer: Self.plates)
            #expect(Self.alpha(image, 40, 35) == 255)
            let got = Self.rgb(image, 40, 35)
            for channel in 0..<3 {
                #expect(abs(got[channel] - expected[channel]) <= 1, "elevation \(elevation): \(got) vs \(expected)")
            }
        }
    }

    /// The shoelace area of a simple polygon.
    static func area(_ points: [[Double]]) -> Double {
        var sum = 0.0
        for i in points.indices {
            let a = points[i], b = points[(i + 1) % points.count]
            sum += a[0] * b[1] - b[0] * a[1]
        }
        return abs(sum) / 2
    }

    @Test func everyShapeKindDraws() throws {
        let angle = 30.0 * .pi / 180
        let concave = [[10.0, 50], [10, 10], [40, 30], [70, 10], [70, 50], [40, 40]]
        let cases: [(String, ShapeGeometry, Double)] = [
            ("ellipse", .ellipse(cx: 40, cy: 30, rx: 20, ry: 12), Double.pi * 20 * 12),
            ("box", .box(x: 10.3, y: 7.6, w: 50.5, h: 30.25), 50.5 * 30.25),
            ("taper", .taper(cx: 40, top: 5, bottom: 55, topWidth: 12, bottomWidth: 40), (12.0 + 40) / 2 * 50),
            ("poly", .poly(points: concave), Self.area(concave)),
            ("line", .line(x0: 10, y0: 40, x1: 10 + 40 * cos(angle), y1: 40 - 40 * sin(angle), width: 1), 40 + .pi / 4),
        ]
        for (name, geometry, area) in cases {
            let scene = try scene(
                Self.doc(
                    plates: ["one": Self.board([Shape(geometry: geometry, ink: 2)])],
                    plateItems: [LayerItem(id: "one", plate: "one", anchor: Self.boardAnchor)]))
            let image = render(scene, layer: Self.plates)
            let sum = Self.coverage(image, x: 0..<Self.width, y: 0..<Self.height)
            #expect(abs(sum - area) <= 0.03 * area, "\(name): coverage \(sum), area \(area)")
            #expect(image.partialAlphaAwayFromEdges() == 0, "\(name)")
        }
    }

    @Test func shapesHaveSoftEdgesOnly() throws {
        let scene = try scene(
            Self.doc(
                plates: ["box": Self.board([Shape(geometry: .box(x: 10.5, y: 10.5, w: 20, h: 10), ink: 1)])],
                plateItems: [LayerItem(id: "box", plate: "box", anchor: Self.boardAnchor)]))
        let image = render(scene, layer: Self.plates)
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let a = Self.alpha(image, x, y)
                if (11...29).contains(x) && (11...19).contains(y) {
                    #expect(a == 255, "inside \(x), \(y)")
                } else if (10...30).contains(x) && (10...20).contains(y) {
                    #expect((1...254).contains(a), "edge \(x), \(y): \(a)")
                } else {
                    #expect(a == 0, "outside \(x), \(y)")
                }
            }
        }
        #expect(image.partialAlphaAwayFromEdges() == 0)
    }

    @Test func shapesPaintInListOrder() throws {
        let scene = try scene(
            Self.doc(
                plates: [
                    "two": Self.board([
                        Shape(geometry: .box(x: 10, y: 10, w: 40, h: 30), ink: 1),
                        Shape(geometry: .box(x: 30, y: 20, w: 40, h: 30), ink: 2),
                    ])
                ],
                plateItems: [LayerItem(id: "two", plate: "two", anchor: Self.boardAnchor)]))
        let image = render(scene, layer: Self.plates)
        #expect(Self.rgb(image, 40, 30) == [0, 255, 0])
        #expect(Self.alpha(image, 40, 30) == 255)
        #expect(Self.rgb(image, 15, 15) == [255, 0, 0])
        #expect(Self.rgb(image, 60, 45) == [0, 255, 0])
    }

    static func screened(_ screen: Screen) -> SceneDoc {
        doc(
            plates: ["tone": board([Shape(geometry: .box(x: 0, y: 0, w: 64, h: 64), ink: 3, screen: screen)])],
            plateItems: [LayerItem(id: "tone", plate: "tone", anchor: boardAnchor)])
    }

    @Test func screenDotsAtThePitch() throws {
        let scene = try scene(Self.screened(Screen(pitch: 4, angle: 0, level: 0.5)))
        let image = render(scene, layer: Self.plates)
        let mean = Self.coverage(image, x: 0..<64, y: 0..<64) / (64 * 64)
        #expect((0.45...0.55).contains(mean), "mean coverage \(mean)")
        let row = (0..<64).map { Self.alpha(image, $0, 32) }
        for x in 0..<60 { #expect(row[x] == row[x + 4], "x \(x): \(row[x]) vs \(row[x + 4])") }
        #expect(Set(row).count > 1)
        #expect(image.partialAlphaAwayFromEdges() == 0)
    }

    @Test func rampGrowsTheDots() throws {
        let ramp = Ramp(x0: 0, y0: 0, x1: 64, y1: 0, to: 0.9)
        let scene = try scene(Self.screened(Screen(pitch: 4, angle: 0, level: 0.1, ramp: ramp)))
        let image = render(scene, layer: Self.plates)
        let left = Self.coverage(image, x: 0..<16, y: 0..<64)
        let right = Self.coverage(image, x: 48..<64, y: 0..<64)
        #expect(left > 0)
        #expect(right >= 3 * left, "left \(left), right \(right)")
    }

    /// A screen over the whole layer ramped from 0.25 at the left edge to 0.75 at the right, so it crosses 0.5 at
    /// x = 80, turned by atan(4/3), whose grid repeats on whole pixels: one step along it is (0.6, 0.8) × pitch, so 5
    /// steps at pitch 3 and 6 and one at pitch 10 land on a pixel. Each pixel's coverage, rows by columns.
    func rampAcrossHalf(pitch: Double) throws -> [[Double]] {
        let angle = atan2(4.0, 3.0) * 180 / .pi
        let ramp = Ramp(x0: 0, y0: 0, x1: Double(Self.width), y1: 0, to: 0.75)
        let screen = Screen(pitch: pitch, angle: angle, level: 0.25, ramp: ramp)
        let doc = Self.doc(
            plates: [
                "tone": Self.board([
                    Shape(geometry: .box(x: 0, y: 0, w: Double(Self.width), h: Double(Self.height)), ink: 3, screen: screen)
                ])
            ],
            plateItems: [LayerItem(id: "tone", plate: "tone", anchor: Self.boardAnchor)])
        let image = render(try scene(doc), layer: Self.plates)
        // Only the dots' edges are partly covered. At pitch 3 a cell is 3 pixels, and some pixels between dots have no
        // solid pixel beside them, as they always had; theme check's M2 knows a screen's inside (ruling R32b).
        if pitch >= 6 { #expect(image.partialAlphaAwayFromEdges() == 0, "pitch \(pitch)") }
        return (0..<Self.height).map { y in (0..<Self.width).map { x in Double(Self.alpha(image, x, y)) / 255 } }
    }

    /// The seam (ruling R31): where the screen goes from dots to holes at 0.5 its coverage runs on. Each column's
    /// coverage, averaged over the rows and then over two pitches of columns, rises across the middle with no step
    /// below −0.002 and none over twice the median step plus 0.002.
    @Test(arguments: [3.0, 6.0, 10.0])
    func screenCoverageRunsOnAcrossHalf(pitch: Double) throws {
        let cover = try rampAcrossHalf(pitch: pitch)
        let columns = (0..<Self.width).map { x in cover.reduce(0) { $0 + $1[x] } / Double(Self.height) }
        let window = Int(2 * pitch)
        let smoothed = (0...(Self.width - window)).map { i in columns[i..<(i + window)].reduce(0, +) / Double(window) }
        // The windows from 50 columns left of the middle to 50 right of it.
        let steps = (30..<(130 - window)).map { smoothed[$0 + 1] - smoothed[$0] }
        let median = steps.map(abs).sorted()[steps.count / 2]
        let least = steps.min()!, most = steps.max()!
        #expect(least >= -0.002, "pitch \(pitch): coverage falls by \(least) a column")
        #expect(most <= 2 * median + 0.002, "pitch \(pitch): a step of \(most) against a median of \(median)")
    }

    /// The seam (ruling R31): the pattern runs on across 0.5 without moving. Each pixel against the one a whole grid
    /// step away differs, column by column, no more where the pair straddles the middle than the most elsewhere
    /// times 1.25 plus 0.01; a pattern that moves half a cell, or turns over, there differs far more.
    @Test(arguments: [(3.0, 9, 12), (6.0, 18, 24), (10.0, 6, 8)])
    func screenPatternRunsOnAcrossHalf(pitch: Double, dx: Int, dy: Int) throws {
        let cover = try rampAcrossHalf(pitch: pitch)
        let middle = Self.width / 2
        var straddling = 0.0, elsewhere = 0.0
        for x in 0..<(Self.width - dx) {
            var sum = 0.0
            for y in 0..<(Self.height - dy) { sum += abs(cover[y][x] - cover[y + dy][x + dx]) }
            let mean = sum / Double(Self.height - dy)
            if x < middle && x + dx >= middle { straddling = max(straddling, mean) } else { elsewhere = max(elsewhere, mean) }
        }
        #expect(
            straddling <= 1.25 * elsewhere + 0.01,
            "pitch \(pitch): \(straddling) across the middle, at most \(elsewhere) elsewhere")
    }

    /// "lit" (ruling R31): an item with it shows exactly while the director has the lantern on. He fishes 100 scene
    /// pixels from the lantern; a question at 2 s sends him running, the light comes on when he is there, and it goes
    /// out when the question is answered at 20 s.
    @Test func litItemShowsWhileTheLanternIsOn() throws {
        let bars = Self.board([Shape(geometry: .box(x: 10, y: 10, w: 4, h: 4), ink: 1)])
        let scene = try scene(
            Self.doc(
                plates: ["bars": bars], places: ["far": Anchor(x: 120, y: 0)],
                paths: [PathEdge(from: "home", to: "far", kind: .walk)],
                routine: [RoutineEntry(name: "out", when: StateCondition(all: ["always"]), place: "far")],
                plateItems: [LayerItem(id: "bars", plate: "bars", anchor: Self.boardAnchor, when: StateCondition(all: ["lit"]))],
                plateCadence: 1))
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var lit = 0, dark = 0
        for k in 0...(30 * 24) {
            let t = Double(k) / 24
            let frame = Self.frame(t, signals: t >= 2 && t < 20 ? asking : SceneSignals())
            let shown = scene.draws(layer: Self.plates, frame: frame).contains { $0.item == "bars" }
            let on = try #require(scene.directorOutput(view: 1)).light != .off
            #expect(shown == on, "at \(t) s the lantern is \(on ? "on" : "off") and the bars \(shown ? "show" : "do not")")
            if on { lit += 1 } else if t >= 2 && t < 20 { dark += 1 }
        }
        #expect(lit > 24 && dark > 24, "\(lit) ticks lit, \(dark) asked but dark")
    }

    /// Snow that falls as rain is wet to the routine: `wet` sends him to a, and with snow as snow, to b.
    @Test func snowThatFallsAsRainIsWetToTheRoutine() throws {
        func place(falls: WeatherParams.Falls?) throws -> String {
            var doc = Self.doc(
                places: ["a": Anchor(x: 60, y: 0), "b": Anchor(x: 90, y: 0)],
                paths: [PathEdge(from: "home", to: "a", kind: .hidden, seconds: 1), PathEdge(from: "home", to: "b", kind: .hidden, seconds: 1)],
                routine: [
                    RoutineEntry(name: "wet", when: StateCondition(all: ["wet"]), place: "a", pose: .stand),
                    RoutineEntry(name: "always", when: StateCondition(all: ["always"]), place: "b", pose: .stand),
                ])
            doc.layers.append(LayerDoc(name: "weather", kind: .weather, cadence: 1, params: .weather(WeatherParams(falls: falls))))
            let scene = try scene(doc) { $0.sky = .snow; $0.precipitation = 4 }
            var out: DirectorOutput?
            for tick in 0...(24 * 10) {
                _ = scene.revision(layer: Self.man, frame: Self.frame(Double(tick) / 24))
                out = scene.directorOutput(view: 1)
            }
            return out?.man.place ?? "none"
        }
        #expect(try place(falls: .rain) == "a")
        #expect(try place(falls: nil) == "b")
    }

    /// The screens' look before the seam was mended (commit 86192ff): flat fills over the whole layer at three pitches
    /// and eight levels. The seam's mending squares the dots up only within 0.05 of half (ruling R32a), so away from
    /// it they are the same round dots and holes. Recorded on the owner's machine when they still matched 86192ff's
    /// pixels to the byte, as one strip of 160 × 100 boards laid over white, the eight levels across and a pitch a row,
    /// and judged by the perceptual measure (ruling R42) at `seamTolerance` rather than by the bytes, which another
    /// GPU's rounding may change. `COZYDEV_RECORD_REFERENCES=1 swift test --filter screensAwayFromHalfAreAsBefore`
    /// writes it again from the current shader and then fails, so a recording is never a green run: re-recording
    /// redefines the baseline, and the strip then no longer shows the screens before the seam but whatever drew it.
    static let preSeam = LighthouseLoadsTests.root.appendingPathComponent(
        "Tests/SceneEngineTests/References/screens-before-the-seam.png")
    static let seamLevels = [0.1, 0.2, 0.3, 0.44, 0.56, 0.7, 0.8, 0.9]
    static let seamPitches = [(3.0, 45.0), (6.0, 15.0), (10.0, 30.0)]

    /// One flat board of ink 3 under a screen, over white, three bytes a pixel, and the ink's premultiplied colour
    /// where it covers fully.
    func seamBoard(pitch: Double, angle: Double, level: Double) throws -> (srgb: [UInt8], ink: SIMD3<Int>) {
        let screen = Screen(pitch: pitch, angle: angle, level: level)
        let doc = Self.doc(
            plates: [
                "tone": Self.board([
                    Shape(
                        geometry: .box(x: 0, y: 0, w: Double(Self.width), h: Double(Self.height)), ink: 3,
                        screen: screen)
                ])
            ],
            plateItems: [LayerItem(id: "tone", plate: "tone", anchor: Self.boardAnchor)])
        let image = render(try scene(doc), layer: Self.plates)
        var ink = SIMD3(0, 0, 0)
        for i in 0..<(image.width * image.height) where image.pixels[4 * i + 3] == 255 {
            ink = SIMD3(Int(image.pixels[4 * i]), Int(image.pixels[4 * i + 1]), Int(image.pixels[4 * i + 2]))
            break
        }
        return (image.opaque(over: (255, 255, 255)), ink)
    }

    /// The strip's boards, in its order: the levels across, a pitch a row.
    func seamBoards() throws -> [(key: String, pitch: Double, angle: Double, level: Double, srgb: [UInt8], ink: SIMD3<Int>)] {
        var boards: [(String, Double, Double, Double, [UInt8], SIMD3<Int>)] = []
        for (pitch, angle) in Self.seamPitches {
            for level in Self.seamLevels {
                let board = try seamBoard(pitch: pitch, angle: angle, level: level)
                boards.append(("\(Int(pitch))/\(Int(angle))/\(level)", pitch, angle, level, board.srgb, board.ink))
            }
        }
        return boards
    }

    /// The strip's board `i`, three bytes a pixel.
    static func seamBoard(_ i: Int, of strip: (width: Int, height: Int, srgb: [UInt8])) -> [UInt8] {
        let across = seamLevels.count, w = width, h = height
        var board = [UInt8](repeating: 0, count: w * h * 3)
        for y in 0..<h {
            let from = 3 * ((i / across * h + y) * strip.width + i % across * w)
            board.replaceSubrange((3 * y * w)..<(3 * (y + 1) * w), with: strip.srgb[from..<(from + 3 * w)])
        }
        return board
    }

    /// Plate.metal's screen worked out on the CPU for a board as `seamBoard` draws it, its pixels' centres in the
    /// plate: round dots or holes, or with `squared` the diamonds the seam's mending gives only at half (ruling
    /// R32a), at any level. Over white, three bytes a pixel, as the GPU's board is laid over it.
    static func cpuBoard(pitch: Double, angle: Double, level: Double, ink: SIMD3<Int>, squared: Bool) -> [UInt8] {
        let a = Float(angle * .pi / 180), c = cos(a), sn = sin(a), pitch = Float(pitch), level = Float(level)
        let holes = level > 0.5, m = holes ? 1 - level : level
        var out = [UInt8](repeating: 0, count: width * height * 3)
        for y in 0..<height {
            for x in 0..<width {
                let px = Float(x) + 0.5, py = Float(y) + 0.5
                let u = SIMD2(c * px + sn * py, -sn * px + c * py) / pitch
                let q = holes ? (u + 0.5) - (u + 0.5).rounded(.down) - 0.5 : u - u.rounded(.down) - 0.5
                var d: Float
                if squared {
                    let r = m.squareRoot() * 0.70710678
                    let slope = SIMD2(q.x < 0 ? -1 : 1, q.y < 0 ? -1 : 1) as SIMD2<Float>
                    d = (abs(q.x) + abs(q.y) - r) / (slope * slope).sum().squareRoot() * pitch
                } else {
                    d = (q * q).sum().squareRoot() * pitch - pitch * (m / .pi).squareRoot()
                }
                if holes { d = -d }
                let coverage = min(max(0.5 - d, 0), 1)
                let alpha = Int((coverage * 255).rounded())
                for channel in 0..<3 {
                    let premultiplied = Int((Float(ink[channel]) * coverage).rounded())
                    out[3 * (y * width + x) + channel] = UInt8(min(255, premultiplied + (255 * (255 - alpha) + 127) / 255))
                }
            }
        }
        return out
    }

    /// The strip's tolerance, tighter than Lighthouse's (`PerceptualTolerance.standard`): a flat screen has no sprites or
    /// motion, only what another GPU's rounding does. Calibrated on these 24 boards: `cpuBoard`'s round dots, the
    /// shader worked out again in another float implementation, give at most mean 0.0004 / worst tile 0.023; every
    /// channel ±1 at random (two in three) at most 0.40 / 0.52; the dots squared up at the same level at least
    /// 1.0 / 2.69. A hundredth of the pixels taking a neighbour's value gives up to 0.96 / 7.2 on these high-contrast
    /// dots and does not pass: that much would be a change one sees at 1x, and the CPU's agreement says no GPU's
    /// rounding comes near it.
    static let seamTolerance = PerceptualTolerance(mean: 0.5, tile: 1.0)

    static func seamDifference(_ a: [UInt8], _ b: [UInt8]) -> PerceptualDifference {
        Perceptual.compare(
            PerceptualImage(width: width, height: height, srgb: a, channels: 3),
            PerceptualImage(width: width, height: height, srgb: b, channels: 3))
    }

    @Test func screensAwayFromHalfAreAsBefore() throws {
        let boards = try seamBoards()
        let across = Self.seamLevels.count, w = Self.width, h = Self.height
        if ProcessInfo.processInfo.environment["COZYDEV_RECORD_REFERENCES"] == "1" {
            var strip = [UInt8](repeating: 0, count: across * w * Self.seamPitches.count * h * 3)
            for (i, board) in boards.enumerated() {
                for y in 0..<h {
                    let to = 3 * ((i / across * h + y) * across * w + i % across * w)
                    strip.replaceSubrange(to..<(to + 3 * w), with: board.srgb[(3 * y * w)..<(3 * (y + 1) * w)])
                }
            }
            try Self.writePNG(strip, width: across * w, height: Self.seamPitches.count * h, to: Self.preSeam)
            // A recording run is never green: it redefines the baseline, so it must be seen and meant.
            Issue.record("recorded \(Self.preSeam.path) from this run's renders; unset COZYDEV_RECORD_REFERENCES and run again")
            return
        }
        let strip = try Self.readPNG(Self.preSeam)
        try #require(strip.width == across * w && strip.height == Self.seamPitches.count * h)
        for (i, board) in boards.enumerated() {
            let difference = Self.seamDifference(Self.seamBoard(i, of: strip), board.srgb)
            #expect(difference.within(Self.seamTolerance), "\(board.key): \(difference)")
        }
    }

    /// The strip's tolerance tells a dot's shape: the CPU's own working of the round dots agrees with the GPU's within
    /// it, while dots squared up away from half, what ruling R32a says the mending never does, fail it.
    @Test func theSeamStripTellsSquaredDots() throws {
        for (pitch, angle) in Self.seamPitches {
            for level in [0.3, 0.44] {
                let gpu = try seamBoard(pitch: pitch, angle: angle, level: level)
                let round = Self.cpuBoard(pitch: pitch, angle: angle, level: level, ink: gpu.ink, squared: false)
                let squared = Self.cpuBoard(pitch: pitch, angle: angle, level: level, ink: gpu.ink, squared: true)
                let same = Self.seamDifference(gpu.srgb, round), other = Self.seamDifference(gpu.srgb, squared)
                #expect(same.within(Self.seamTolerance), "\(Int(pitch))/\(level) round on the CPU: \(same)")
                #expect(!other.within(Self.seamTolerance), "\(Int(pitch))/\(level) squared: \(other)")
            }
        }
    }

    /// Opaque sRGB bytes, three a pixel, as an RGB PNG.
    static func writePNG(_ srgb: [UInt8], width: Int, height: Int, to url: URL) throws {
        var rgbx = [UInt8](repeating: 255, count: width * height * 4)
        for i in 0..<(width * height) { for c in 0..<3 { rgbx[4 * i + c] = srgb[3 * i + c] } }
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let provider = try #require(CGDataProvider(data: Data(rgbx) as CFData))
        let image = try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// A PNG's pixels as opaque sRGB bytes, three a pixel, the top row first.
    static func readPNG(_ url: URL) throws -> (width: Int, height: Int, srgb: [UInt8]) {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil), "no PNG at \(url.path)")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let width = image.width, height = image.height
        var rgbx = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try rgbx.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var srgb = [UInt8](repeating: 0, count: width * height * 3)
        for i in 0..<(width * height) { for c in 0..<3 { srgb[3 * i + c] = rgbx[4 * i + c] } }
        return (width, height, srgb)
    }

    @Test func alphaRuleCatchesAFade() throws {
        var fade = RGBAImage(width: 30, height: 30, pixels: [UInt8](repeating: 0, count: 30 * 30 * 4))
        for y in 10..<20 {
            for x in 10..<20 {
                let i = (y * 30 + x) * 4
                fade.pixels[i] = 64
                fade.pixels[i + 3] = 128
            }
        }
        #expect(fade.partialAlphaAwayFromEdges() >= 64)

        let scene = try scene(
            Self.doc(
                plates: ["disc": Self.board([Shape(geometry: .ellipse(cx: 50, cy: 40, rx: 15, ry: 15), ink: 4)])],
                plateItems: [LayerItem(id: "disc", plate: "disc", anchor: Self.boardAnchor)]))
        let disc = render(scene, layer: Self.plates)
        let partial = disc.pixels.enumerated().filter { $0.offset % 4 == 3 && $0.element != 0 && $0.element != 255 }.count
        #expect(partial > 0)
        #expect(disc.partialAlphaAwayFromEdges() == 0)
    }

    @Test func plateShapeLayoutMatches() throws {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = renderer.library.makeFunction(name: "scene_plate_vertex")
        descriptor.fragmentFunction = renderer.library.makeFunction(name: "scene_plate_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor, options: [.bufferTypeInfo])
        let bindings = try #require(reflection).fragmentBindings
        let shapes = try #require(bindings.first { $0.name == "shapes" } as? MTLBufferBinding)
        #expect(shapes.bufferDataSize == MemoryLayout<PlateShape>.stride)
        let members = try #require(shapes.bufferPointerType?.elementStructType()).members
        let offsets: [String: Int?] = [
            "kind": MemoryLayout<PlateShape>.offset(of: \.kind),
            "ink": MemoryLayout<PlateShape>.offset(of: \.ink),
            "flags": MemoryLayout<PlateShape>.offset(of: \.flags),
            "firstPoint": MemoryLayout<PlateShape>.offset(of: \.firstPoint),
            "pointCount": MemoryLayout<PlateShape>.offset(of: \.pointCount),
            "a": MemoryLayout<PlateShape>.offset(of: \.a),
            "b": MemoryLayout<PlateShape>.offset(of: \.b),
            "screen": MemoryLayout<PlateShape>.offset(of: \.screen),
            "ramp": MemoryLayout<PlateShape>.offset(of: \.ramp),
        ]
        #expect(Set(members.map(\.name)) == Set(offsets.keys))
        for member in members { #expect(offsets[member.name] == member.offset, "\(member.name)") }

        let draw = try #require(bindings.first { $0.name == "draw" } as? MTLBufferBinding)
        #expect(draw.bufferDataSize == MemoryLayout<PlateDraw>.stride)
    }

    // MARK: Flipbooks

    /// Two places 48 scene pixels apart on one row, and a 4 s track from one to the other and back.
    static func slideDoc(spriteItems: [LayerItem]? = nil) -> SceneDoc {
        doc(
            sprites: ["dot": book(frames: [disc()])],
            places: ["a": Anchor(x: 10, y: 40), "b": Anchor(x: 58, y: 40)],
            tracks: ["slide": Track(loop: 4, keys: [TrackKey(t: 0, place: "a"), TrackKey(t: 2, place: "b")])],
            spriteItems: spriteItems ?? [LayerItem(id: "dot", sprite: "dot", track: "slide")])
    }

    /// A book at its cap shows every drawing: at the last one's moment, the box only it draws is inked.
    @Test func aBookAtItsCapDrawsItsLastDrawing() throws {
        let cap = SceneDocReader.Caps.framesPerFlipbook
        // Drawing k is one box at x = k % 8, y = 0; only the last also draws a box at (12, 12).
        let frames: [[Shape]] = (0..<cap).map { k in
            var shapes = [Shape(geometry: .box(x: Double(k % 8), y: 0, w: 1, h: 1), ink: 1)]
            if k == cap - 1 { shapes.append(Shape(geometry: .box(x: 12, y: 12, w: 2, h: 2), ink: 1)) }
            return shapes
        }
        let doc = Self.doc(
            sprites: ["book": Self.book(frames: frames, fps: 24, width: 16, height: 16)],
            spriteItems: [LayerItem(id: "book", sprite: "book", anchor: Anchor(x: 40, y: 40))])
        let scene = try scene(doc)
        let t = Double(cap - 1) / 24
        let draw = try #require(scene.draws(layer: Self.sprites, frame: Self.frame(t)).first)
        let image = render(scene, layer: Self.sprites, at: t)
        #expect(Self.alpha(image, draw.x + 12, draw.y + 12) > 0, "the last drawing's own box is inked")
        #expect(Self.alpha(image, draw.x + (cap - 1) % 8, draw.y) > 0, "and its first box too")
    }

    @Test func trackMovesASprite() throws {
        let scene = try scene(Self.slideDoc())
        for (t, x) in [(0.0, 10), (1.0, 34), (2.0, 58), (3.0, 34)] {
            let draws = scene.draws(layer: Self.sprites, frame: Self.frame(t))
            #expect(draws.map(\.x) == [x], "t \(t)")
            #expect(draws.map(\.y) == [Self.horizonRow - 40], "t \(t)")
        }
        var last: ItemDraw?
        var largest = 0
        for tick in 0...(24 * 8) {
            let draw = try #require(scene.draws(layer: Self.sprites, frame: Self.frame(Double(tick) / 24)).first)
            if let last { largest = max(largest, abs(draw.x - last.x), abs(draw.y - last.y)) }
            last = draw
        }
        #expect(largest == 1)

        // What is drawn moves with it.
        let at0 = try #require(Self.box(render(scene, layer: Self.sprites, at: 0)))
        let at1 = try #require(Self.box(render(scene, layer: Self.sprites, at: 1)))
        #expect(at1.minX == at0.minX + 24 && at1.maxX == at0.maxX + 24 && at1.minY == at0.minY)
    }

    /// When the event of a schedule in a slot begins, as `SkyEvents.active` places it.
    static func eventStart(_ schedule: SlotSchedule, slot: Int64) -> Date {
        let slotMs = Int64((schedule.slotSeconds * 1000).rounded())
        let seed = SlotHash.hash(Int64(schedule.salt) * 1_000_003 + slot * 7919 + 17)
        let room = Double(slotMs) - schedule.seconds * 1000
        let start = slot * slotMs + Int64((SlotHash.rand(Int64(seed) + 1) * room).rounded(.down))
        return Date(timeIntervalSince1970: Double(start) / 1000)
    }

    /// A moment `seconds` after a start, nudged into its millisecond so the slot arithmetic sees it whole.
    static func after(_ start: Date, _ seconds: Double) -> Date {
        start.addingTimeInterval(seconds + 0.0002)
    }

    @Test func scheduledFlipbookPlaysFromItsStart() throws {
        let splash = SlotSchedule(kind: "splash", salt: 5, slotSeconds: 60, chance: 1, seconds: 2, when: EventCondition())
        let frames = (0..<12).map { Self.disc(cx: 5 + Double($0) / 2) }
        let scene = try scene(
            Self.doc(
                sprites: ["splash": Self.book(frames: frames, fps: 12, width: 16)], schedules: [splash],
                spriteItems: [LayerItem(id: "splash", sprite: "splash", at: "home", schedule: "splash")]))
        let slot = Int64(Self.day.timeIntervalSince1970 / 60) + 3
        let start = Self.eventStart(splash, slot: slot)
        let ages = SkyEvents.active([splash], at: Self.after(start, 0), context: EventContext(
            sunElevation: 0, sky: .clear, greyness: 0, wind: 0, month: 1)).map(\.age)
        try #require(ages == [0])

        // The scene's clock is anything; the frame follows the event's age alone.
        func frameShown(_ age: Double) -> Int? {
            let draws = scene.draws(layer: Self.sprites, frame: Self.frame(40 + 3 * age, date: Self.after(start, age)))
            #expect(draws.count <= 1)
            return draws.first?.frame
        }
        #expect(frameShown(-0.5) == nil)
        #expect(frameShown(0) == 0)
        #expect(frameShown(0.5) == 6)
        for age in [0.92, 1.2, 1.5, 1.99] { #expect(frameShown(age) == 11, "age \(age)") }
        #expect(frameShown(2.0) == nil)
        #expect(frameShown(2.5) == nil)
    }

    @Test func scheduledTrackRunsFromTheEvent() throws {
        // The reader keeps every track at 24 scene pixels a second, its wrap included, so a 40-pixel leap
        // in 2 s takes a 4 s loop: 2 s out, 2 s back.
        let leap = SlotSchedule(kind: "dolphin", salt: 11, slotSeconds: 60, chance: 1, seconds: 3, when: EventCondition())
        let scene = try scene(
            Self.doc(
                sprites: ["dolphin": Self.book(frames: [Self.disc()])],
                places: ["a": Anchor(x: 20, y: 20), "b": Anchor(x: 60, y: 20)],
                tracks: ["leap": Track(loop: 4, keys: [TrackKey(t: 0, place: "a"), TrackKey(t: 2, place: "b")])],
                schedules: [leap],
                spriteItems: [LayerItem(id: "dolphin", sprite: "dolphin", track: "leap", schedule: "dolphin")]))
        let slot = Int64(Self.day.timeIntervalSince1970 / 60) + 1
        let start = Self.eventStart(leap, slot: slot)
        for t in [0.0, 1.3, 77.7] {
            let draws = scene.draws(layer: Self.sprites, frame: Self.frame(t, date: Self.after(start, 0)))
            #expect(draws.map(\.x) == [20], "scene time \(t)")
        }
        #expect(scene.draws(layer: Self.sprites, frame: Self.frame(80, date: Self.after(start, 1))).map(\.x) == [40])
        #expect(scene.draws(layer: Self.sprites, frame: Self.frame(81, date: Self.after(start, 3.2))).isEmpty)
        #expect(scene.draws(layer: Self.sprites, frame: Self.frame(82, date: Self.after(start, -1))).isEmpty)

        let next = Self.eventStart(leap, slot: slot + 1)
        #expect(scene.draws(layer: Self.sprites, frame: Self.frame(83.3, date: Self.after(next, 0))).map(\.x) == [20])
        #expect(Self.box(render(scene, layer: Self.sprites, at: 90, date: Self.after(next, -0.5))) == nil)
        #expect(Self.box(render(scene, layer: Self.sprites, at: 91, date: Self.after(next, 0.5))) != nil)
    }

    /// Flipbooks v0, v1, … of one frame each, a disc of ink 1 + k, at fps 12.
    static func variants(_ count: Int, frames: Int = 1) -> [String: Flipbook] {
        Dictionary(uniqueKeysWithValues: (0..<count).map { k in
            ("v\(k)", book(frames: Array(repeating: disc(ink: 1 + k % 4), count: frames)))
        })
    }

    @Test func countedVariantsDiffer() throws {
        let mix = VariantMix(
            sprites: ["v0", "v1", "v2", "v3"], stops: [MixStop(wind: 0, weights: [1, 1, 1, 1], none: 0)], slotSeconds: 2,
            salt: 7)
        let scene = try scene(
            Self.doc(
                sprites: Self.variants(4), places: ["a": Anchor(x: 10, y: 30), "b": Anchor(x: 120, y: 30)],
                spriteItems: [
                    LayerItem(
                        id: "foam", variants: mix, count: CountBinding(signal: "stormAmount", from: "a", to: "b", max: 4))
                ])
        ) { $0.stormAmount = 1 }
        var differing = 0
        for slot in 0..<100 {
            let early = scene.draws(layer: Self.sprites, frame: Self.frame(Double(slot) * 2 + 0.1))
            let late = scene.draws(layer: Self.sprites, frame: Self.frame(Double(slot) * 2 + 1.7))
            #expect(early.count == 4)
            #expect(early.map(\.source) == late.map(\.source), "slot \(slot)")
            #expect(early.map(\.copy) == [0, 1, 2, 3])
            if Set(early.map(\.source)).count > 1 { differing += 1 }
        }
        #expect(differing > 50, "\(differing) of 100 slots")
    }

    @Test func variantsFollowTheWindMix() throws {
        let mix = VariantMix(
            sprites: ["v0", "v1", "v2"],
            stops: [MixStop(wind: 9, weights: [1, 0, 0], none: 0), MixStop(wind: 20, weights: [0, 0, 1], none: 0)],
            slotSeconds: 2.5, salt: 3)
        let windy = Self.doc(
            sprites: Self.variants(3, frames: 6), spriteItems: [LayerItem(id: "breaker", variants: mix, at: "home")])
        func shown(_ doc: SceneDoc, wind: Double, slots: Int = 200) throws -> [[ItemDraw]] {
            let scene = try scene(doc) { $0.wind = wind }
            return (0..<slots).map { scene.draws(layer: Self.sprites, frame: Self.frame(Double($0) * 2.5 + 0.001)) }
        }
        for (wind, allowed) in [(9.0, Set(["v0"])), (20.0, ["v2"]), (14.5, ["v0", "v2"])] {
            let slots = try shown(windy, wind: wind)
            #expect(slots.allSatisfy { $0.count == 1 }, "wind \(wind)")
            let seen = Set(slots.flatMap { $0.map(\.source) })
            #expect(seen == allowed, "wind \(wind): \(seen)")
            #expect(slots.allSatisfy { $0.allSatisfy { $0.frame == 0 } }, "wind \(wind)")
        }

        let sometimes = Self.doc(
            sprites: Self.variants(3, frames: 6),
            spriteItems: [
                LayerItem(
                    id: "breaker",
                    variants: VariantMix(
                        sprites: ["v0", "v1", "v2"], stops: [MixStop(wind: 0, weights: [0.5, 0.25, 0.25], none: 1)],
                        slotSeconds: 2.5, salt: 3), at: "home")
            ])
        let empty = try shown(sometimes, wind: 5).filter(\.isEmpty).count
        #expect((70...130).contains(empty), "\(empty) of 200 slots show nothing")

        let places = ["p0", "p1", "p2", "p3"]
        let wandering = Self.doc(
            sprites: Self.variants(3),
            places: Dictionary(uniqueKeysWithValues: places.enumerated().map { ($0.element, Anchor(x: 10 + 30 * $0.offset, y: 20)) }),
            spriteItems: [
                LayerItem(
                    id: "breaker",
                    variants: VariantMix(
                        sprites: ["v0", "v1", "v2"], stops: [MixStop(wind: 0, weights: [1, 1, 1], none: 0)],
                        slotSeconds: 2.5, salt: 3, places: places))
            ])
        let xs = try shown(wandering, wind: 5).compactMap { $0.first?.x }
        #expect(xs.count == 200)
        for k in places.indices {
            let picked = xs.filter { $0 == 10 + 30 * k }.count
            #expect((30...70).contains(picked), "place p\(k) picked \(picked) of 200")
        }
    }

    /// A flipbook of a disc at its left edge, 20 × 10: drawn mirrored, the disc is at its right edge.
    @Test func variantsMirrorWhereTheyAreToldTo() throws {
        let book = Self.book(frames: [Self.disc(cx: 5, ink: 1)], width: 20)
        let doc = Self.doc(
            sprites: ["left": book, "also": book],
            places: ["west": Anchor(x: 10, y: 30), "east": Anchor(x: 100, y: 30)],
            spriteItems: [
                LayerItem(
                    id: "breaker",
                    variants: VariantMix(
                        sprites: ["left", "also"], stops: [MixStop(wind: 0, weights: [1, 1], none: 0)], slotSeconds: 2.5,
                        salt: 3, places: ["west", "east"], mirror: ["east"]))
            ])
        let scene = try scene(doc)
        var seen = Set<Int>()
        for slot in 0..<40 {
            let t = Double(slot) * 2.5 + 0.001
            guard let draw = scene.draws(layer: Self.sprites, frame: Self.frame(t)).first else { continue }
            #expect(draw.mirrored == (draw.x == 100), "slot \(slot) at \(draw.x)")
            seen.insert(draw.x)
            let image = render(scene, layer: Self.sprites, at: t)
            let found = try #require(Self.box(image))
            if draw.x == 100 {
                #expect(found.minX >= 110 && found.maxX <= 119, "mirrored: \(found)")
            } else {
                #expect(found.minX >= 10 && found.maxX <= 19 && found.maxX < 20, "as drawn: \(found)")
            }
        }
        #expect(seen == [10, 100])
    }

    @Test func countFollowsStormAmount() throws {
        let doc = Self.doc(
            sprites: ["drop": Self.book(frames: [Self.disc()])],
            places: ["a": Anchor(x: 10, y: 30), "b": Anchor(x: 120, y: 30)],
            spriteItems: [
                LayerItem(id: "drops", sprite: "drop", count: CountBinding(signal: "stormAmount", from: "a", to: "b", max: 12))
            ])
        for (amount, expected) in [(0.0, 0), (0.5, 6), (1.0, 12)] {
            let scene = try scene(doc) { $0.stormAmount = amount }
            let draws = scene.draws(layer: Self.sprites, frame: Self.frame(0))
            #expect(draws.count == expected, "amount \(amount)")
            if expected == 12 {
                #expect(draws.first?.x == 10 && draws.last?.x == 120)
            }
        }
    }

    @Test func windAtomsShowItems() throws {
        let doc = Self.doc(
            sprites: ["flag": Self.book(frames: [Self.disc()])],
            spriteItems: [LayerItem(id: "flag", sprite: "flag", at: "home", when: StateCondition(all: ["windAtLeast:14"]))])
        #expect(try scene(doc) { $0.wind = 15 }.draws(layer: Self.sprites, frame: Self.frame(0)).count == 1)
        #expect(try scene(doc) { $0.wind = 13 }.draws(layer: Self.sprites, frame: Self.frame(0)).isEmpty)
    }

    @Test func tenthsAtomsShowItems() throws {
        let doc = Self.doc(
            sprites: ["swing": Self.book(frames: [Self.disc()])],
            spriteItems: [LayerItem(id: "swing3", sprite: "swing", at: "home", when: StateCondition(all: ["tenths:3"]))])
        let scene = try scene(doc)
        var signals = SceneSignals()
        for (tenths, shown) in [(nil, false), (2, false), (3, true), (4, false)] as [(Int?, Bool)] {
            signals.contextTenths = tenths
            let draws = scene.draws(layer: Self.sprites, frame: Self.frame(0, signals: signals))
            #expect(draws.count == (shown ? 1 : 0), "tenths \(tenths.map(String.init) ?? "none")")
        }
    }

    @Test func flipbookShowsItsFrame() throws {
        let frames = (0..<3).map { Self.disc(cx: 6 + 4 * Double($0)) }
        let scene = try scene(
            Self.doc(
                sprites: ["boil": Self.book(frames: frames, fps: 6, width: 20)],
                spriteItems: [LayerItem(id: "boil", sprite: "boil", anchor: Anchor(x: 31, y: 33))]))
        for k in 0..<3 {
            #expect(scene.draws(layer: Self.sprites, frame: Self.frame(Double(k) / 6)).map(\.frame) == [k])
        }
        #expect(scene.draws(layer: Self.sprites, frame: Self.frame(0.5)).map(\.frame) == [0])
        let images = [0.0, 1.0 / 6, 2.0 / 6, 0.5].map { render(scene, layer: Self.sprites, at: $0) }
        #expect(images[0] != images[1] && images[1] != images[2])
        #expect(images[3] == images[0])
        for image in images { #expect(image.partialAlphaAwayFromEdges() == 0) }
    }

    /// A flipbook with `play` loops over its played frames and draws each one's drawing; the draw names the drawing,
    /// so a held drawing keeps the layer's revision and is not drawn again [R50].
    @Test func aPlayedFlipbookDrawsEachFramesDrawing() throws {
        let drawings = (0..<2).map { Self.disc(cx: 6 + 8 * Double($0)) }
        var book = Self.book(frames: drawings, fps: 6, width: 20)
        book.play = [0, 0, 0, 1, 1]
        let scene = try scene(
            Self.doc(
                sprites: ["held": book],
                spriteItems: [LayerItem(id: "held", sprite: "held", anchor: Anchor(x: 31, y: 33))]))
        let shown = (0..<6).map { scene.draws(layer: Self.sprites, frame: Self.frame(Double($0) / 6)).map(\.frame) }
        #expect(shown == [[0], [0], [0], [1], [1], [0]])
        let marks = (0..<4).map { scene.revision(layer: Self.sprites, frame: Self.frame(Double($0) / 6)) }
        #expect(marks[0] == marks[1] && marks[1] == marks[2] && marks[2] != marks[3])
        #expect(render(scene, layer: Self.sprites, at: 0) != render(scene, layer: Self.sprites, at: 0.5))
    }

    // MARK: The man

    /// What a shot at one pixel a point holds of the man at a placement: his 1× draw's sprite, his face drawn in, in
    /// his palette, its box with his left edge at the placement's x and his feet on its row; then his klump's 1×
    /// draw, when given, at its box, its glow blended over what is there, premultiplied, as the overlays draw it.
    static func expectedMan(
        _ man: ManPlacement, draw: FigureDraw, klump: FigureDraw? = nil, width: Int = width, height: Int = height
    ) -> RGBAImage {
        var image = RGBAImage(width: width, height: height, pixels: [UInt8](repeating: 0, count: width * height * 4))
        // His sprite holds his box, and reaches out of it where his pose does (the run's lifted cap).
        let box = SceneBox(x: man.x, y: man.feetRow - 22, width: 23, height: 22), rect = draw.spriteRect
        #expect(draw.box == box)
        #expect(
            rect.x <= box.x && rect.y <= box.y && rect.x + rect.width >= box.x + box.width
                && rect.y + rect.height >= box.y + box.height)
        #expect(draw.mirrored == !man.facingRight)
        for figure in [draw] + (klump.map { [$0] } ?? []) {
            let sprite = figure.sprite
            let rect = figure.spriteRect
            #expect(sprite.width == rect.width && sprite.height == rect.height)
            for dy in 0..<sprite.height {
                for dx in 0..<sprite.width {
                    let x = rect.x + dx, y = rect.y + dy
                    guard (0..<width).contains(x), (0..<height).contains(y) else { continue }
                    let column = figure.mirrored ? sprite.width - 1 - dx : dx
                    let index = Int(sprite.pixels[dy * sprite.width + column])
                    guard index != 0 else { continue }
                    let rgba = figure.paletteRGBA[index]
                    let a = Double(rgba & 0xFF) / 255
                    let source = [rgba >> 24, (rgba >> 16) & 0xFF, (rgba >> 8) & 0xFF].map { Double($0) * a } + [a * 255]
                    let i = (y * width + x) * 4
                    for c in 0..<4 {
                        let under = Double(image.pixels[i + c])
                        image.pixels[i + c] = UInt8((source[c] + under * (1 - a)).rounded())
                    }
                }
            }
        }
        return image
    }

    /// His routine keeps him at the far end, and the alarm sends him home.
    static let walkDoc = doc(
        places: ["far": Anchor(x: 90, y: 6)], paths: [PathEdge(from: "home", to: "far", kind: .walk)],
        routine: [RoutineEntry(name: "out", when: StateCondition(all: ["always"]), place: "far", pose: .look)])

    @Test func manIsWhereTheDirectorSays() throws {
        let scene = try scene(Self.walkDoc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        for tick in 0...24 {
            let signals = tick == 0 ? SceneSignals() : asking
            _ = scene.revision(layer: Self.man, frame: Self.frame(Double(tick) / 24, signals: signals))
        }
        let image = render(scene, layer: Self.man, at: 1, signals: asking)
        let man = try #require(scene.directorOutput(view: 1)).man
        #expect(!man.hidden)
        #expect(man.x != 90 && man.x != 20, "x \(man.x): on his way home")
        let draws = scene.figureDraws(frame: Self.frame(1, signals: asking))
        let draw = try #require(draws.first)
        #expect(draws.count == 1, "he alone, his klump under his cap")
        #expect(image == Self.expectedMan(man, draw: draw))
        let box = try #require(Self.box(image))
        // He, 1.15 times the appendix's size, inside the box that held him with the klump on his cap.
        #expect(box.maxX - box.minX < 55 && box.maxY - box.minY < 37)
        #expect(box.minY >= man.feetRow - 37 && box.maxY <= man.feetRow - 1)
    }

    @Test func faceIsDrawnOnlyOnHisScreen() {
        // An eye lands on the dark face screen, and is left out where the sprite is anything else, as a hand raised
        // in front of his face.
        typealias I = ManSprites.Index
        let body = IndexedSprite(width: 3, height: 1, pixels: [I.face, I.body, I.faceShadow])
        let face = IndexedSprite(width: 3, height: 1, pixels: [I.eye, I.eye, I.eye])
        #expect(DocScene.overlay(face, on: body, at: (0, 0)).pixels == [I.eye, I.body, I.eye])
    }

    /// The fireflies leave from his cap: the middle of the cap's pixels in the frame he is drawn with, from where
    /// he stands.
    @Test func hatPoint() throws {
        let scene = try scene(Self.doc())
        #expect(scene.hatPoint(view: 1) == nil)
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        let man = try #require(scene.directorOutput(view: 1)).man
        let hat = try #require(scene.hatPoint(view: 1))
        let box = DocScene.manBox
        let frames = ManSprites.frames(man.pose)
        let sprite = frames[man.frame % frames.count].sprite
        let cap = try #require(DocScene.capMiddle(sprite, mirrored: !man.facingRight))
        #expect(hat == SIMD2(Double(man.x) + cap.x, Double(man.feetRow - box.height) + cap.y))
        // Standing, the cap is in the top half of his box.
        #expect(hat.y < Double(man.feetRow - box.height) + Double(box.height) / 2)
    }

    /// A view's state is nil before its first frame, and after it tells where he is, the flags that hold and the
    /// frame's day.
    @Test func aViewTellsItsStateAfterItsFirstFrame() throws {
        let scene = try scene(Self.doc())
        #expect(scene.state(view: 1) == nil)
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        let state = try #require(scene.state(view: 1))
        let man = try #require(state.man)
        let output = try #require(scene.directorOutput(view: 1))
        #expect(man == ManState(output))
        #expect(state.flags.contains("day"))
        #expect(state.date == Self.day)
        #expect(scene.state(view: 2) == nil)
    }

    /// Two windows drawing different ticks share one world: each one's state is of the tick it drew itself, his
    /// place and the world's day together, not his place with the world another window moved on to.
    @Test func aViewsStateIsOfTheTickItDrew() throws {
        let scene = try scene(Self.doc())
        _ = scene.revision(layer: Self.man, frame: Self.frame(0, view: 1))
        let night = Self.day.addingTimeInterval(12 * 3600)
        _ = scene.revision(layer: Self.man, frame: Self.frame(1, date: night, view: 2))
        let one = try #require(scene.state(view: 1)), two = try #require(scene.state(view: 2))
        #expect(one.date == Self.day && one.flags.contains("day"))
        #expect(two.date == night && !two.flags.contains("day"))
    }

    /// A paused scene draws the same tick and day again: a place the remote gave since reaches it once the world
    /// is said to have changed, and not before.
    @Test func aChangedWorldReachesTheSameTick() throws {
        var inputs = WorldInputs()
        let scene = DocScene(doc: try Self.validated(Self.doc()), world: { inputs })
        try scene.prepare(renderer)
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        #expect(try #require(scene.state(view: 1)).flags.contains("day"))
        // A place where it is night at that moment.
        inputs.place = Place(name: "", latitude: 0, longitude: -170)
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        #expect(try #require(scene.state(view: 1)).place == Astro.stockholm)
        scene.worldChanged()
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        let state = try #require(scene.state(view: 1))
        #expect(state.place.longitude == -170 && !state.flags.contains("day"))
    }

    /// A theme layer's items, named with the positions its draws have; an engine layer has none.
    @Test func itemStatesNameTheLayersItems() throws {
        let rock = Plate(palette: "p", width: 10, height: 10, shapes: Self.disc())
        let scene = try scene(
            Self.doc(plates: ["rock": rock], plateItems: [LayerItem(id: "rock", plate: "rock", anchor: Anchor(x: 51, y: 47))]))
        let frame = Self.frame(0)
        let draws = scene.draws(layer: Self.plates, frame: frame)
        let items = scene.itemStates(layer: Self.plates, frame: frame)
        #expect(!items.isEmpty)
        #expect(items == draws.map {
            ItemState(item: $0.item, copy: $0.copy, source: $0.source, frame: $0.frame, x: $0.x, y: $0.y)
        })
        #expect(items.first?.item == "rock" && items.first?.source == "rock")
        #expect(scene.itemStates(layer: Self.sky, frame: frame).isEmpty)
        #expect(scene.itemStates(layer: Self.beam, frame: frame).isEmpty)
    }

    /// One theme layer encoded into a transparent texture of the frame's size, by its plan or, given `items`, from
    /// those item states alone, and read back.
    func encoded(_ scene: DocScene, layer: Int, frame: SceneFrame, items: [ItemState]? = nil) throws -> RGBAImage {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: frame.width, height: frame.height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.renderTarget]
        let texture = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let buffer = try #require(renderer.queue.makeCommandBuffer())
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        let encoder = try #require(buffer.makeRenderCommandEncoder(descriptor: pass))
        if let items {
            scene.encode(layer: layer, items: items, frame: frame, into: encoder)
        } else {
            scene.encode(layer: layer, frame: frame, into: encoder)
        }
        encoder.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: frame.width * frame.height * 4)
        texture.getBytes(
            &bytes, bytesPerRow: frame.width * 4, from: MTLRegionMake2D(0, 0, frame.width, frame.height), mipmapLevel: 0)
        return RGBAImage(width: frame.width, height: frame.height, pixels: bytes)
    }

    /// The tool reads a layer through its item states: drawn from its own states, overlapping plates and a variant
    /// turned at its mirror place among them, the layer is byte for byte what the app's encode draws.
    @Test func aLayerDrawnFromItsOwnItemStatesIsTheLayerAsItIs() throws {
        let rock = Plate(palette: "p", width: 30, height: 20, shapes: [
            Shape(geometry: .ellipse(cx: 15, cy: 12, rx: 13, ry: 8), ink: 1),
            Shape(geometry: .line(x0: 2, y0: 4, x1: 28, y1: 16, width: 2), ink: 4),
        ])
        let book = Self.book(frames: [Self.disc(cx: 5, ink: 2)], width: 20)
        let doc = Self.doc(
            plates: ["rock": rock, "stone": Self.board([Shape(geometry: .box(x: 40, y: 20, w: 30, h: 12), ink: 3)])],
            sprites: ["left": book, "also": book],
            places: ["west": Anchor(x: 10, y: 30), "east": Anchor(x: 100, y: 30)],
            plateItems: [
                LayerItem(id: "stone", plate: "stone", anchor: Self.boardAnchor),
                LayerItem(id: "rock", plate: "rock", anchor: Anchor(x: 51, y: 47)),
            ],
            spriteItems: [
                LayerItem(
                    id: "breaker",
                    variants: VariantMix(
                        sprites: ["left", "also"], stops: [MixStop(wind: 0, weights: [1, 1], none: 0)], slotSeconds: 2.5,
                        salt: 3,
                        places: ["west", "east"], mirror: ["east"]))
            ])
        let scene = try scene(doc)
        let plates = Self.frame(0)
        let states = scene.itemStates(layer: Self.plates, frame: plates)
        #expect(states.count == 2)
        let whole = try encoded(scene, layer: Self.plates, frame: plates)
        #expect(Self.box(whole) != nil)
        #expect(try encoded(scene, layer: Self.plates, frame: plates, items: states) == whole)

        let turned = try #require(
            (0..<40).map { Self.frame(Double($0) * 2.5 + 0.001) }.first {
                scene.itemStates(layer: Self.sprites, frame: $0).first?.mirrored == true
            })
        let sprites = scene.itemStates(layer: Self.sprites, frame: turned)
        let layer = try encoded(scene, layer: Self.sprites, frame: turned)
        #expect(Self.box(layer) != nil)
        #expect(try encoded(scene, layer: Self.sprites, frame: turned, items: sprites) == layer)
    }

    /// Drawn from one of its states, a layer holds that item and nothing of the others: every pixel outside the
    /// item's box is transparent, though another item overlaps it.
    @Test func aLayerDrawnFromOneItemStateHoldsOnlyThatItem() throws {
        let rock = Plate(palette: "p", width: 30, height: 20, shapes: [Shape(geometry: .box(x: 0, y: 0, w: 30, h: 20), ink: 1)])
        let doc = Self.doc(
            plates: ["rock": rock],
            plateItems: [
                LayerItem(id: "back", plate: "rock", anchor: Anchor(x: 30, y: 50)),
                LayerItem(id: "front", plate: "rock", anchor: Anchor(x: 45, y: 40)),
            ])
        let scene = try scene(doc)
        let frame = Self.frame(0)
        let states = scene.itemStates(layer: Self.plates, frame: frame)
        let back = try #require(states.first { $0.item == "back" })
        let image = try encoded(scene, layer: Self.plates, frame: frame, items: [back])
        let found = try #require(Self.box(image))
        #expect(found.minX == back.x && found.minY == back.y && found.maxX == back.x + 29 && found.maxY == back.y + 19)
        #expect(Self.alpha(image, back.x + 2, back.y + 2) == 255)
    }

    /// The tool names each figure; the names change nothing the app draws.
    @Test func theFiguresAreNamedInTheOrderTheyAreDrawn() throws {
        let scene = try scene(Self.doc())
        let frame = Self.frame(0)
        _ = scene.revision(layer: Self.man, frame: frame)
        let labelled = scene.labelledFigureDraws(frame: frame)
        #expect(labelled.map(\.draw) == scene.figureDraws(frame: frame))
        #expect(labelled.map(\.label).contains("man"))
    }

    /// Asleep or lying, the cap is not at his box's top middle: the point lies on cap pixels of that frame, turned
    /// with him.
    @Test func hatPointLiesOnTheCapInEveryPose() throws {
        for pose in [ManPose.sleep, .lie, .brace, .blown, .stand] {
            for sprite in ManSprites.frames(pose).map(\.sprite) {
                for mirrored in [false, true] {
                    let cap = try #require(DocScene.capMiddle(sprite, mirrored: mirrored), "\(pose)")
                    // The pixel under the point, turned back to the sheet's way round, is a cap pixel or has one
                    // beside it: the middle of a curved cap may fall between two.
                    let x = Int(cap.x.rounded(.down)), y = Int(cap.y.rounded(.down))
                    var near = false
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let px = x + dx, py = y + dy
                            guard px >= 0, py >= 0, px < sprite.width, py < sprite.height else { continue }
                            let column = mirrored ? sprite.width - 1 - px : px
                            if DocScene.capIndices.contains(sprite.pixels[py * sprite.width + column]) { near = true }
                        }
                    }
                    #expect(near, "\(pose) mirrored \(mirrored): \(cap)")
                }
            }
        }
        // Today's sheets draw sleep and lie standing; a pose drawn lying, its cap low on the left, has the point
        // there, and on the right when he faces the other way. A frame with no cap has none.
        let cap = ManSprites.Index.cap, body = ManSprites.Index.body
        var pixels = [UInt8](repeating: 0, count: 6 * 4)
        for (x, y) in [(0, 2), (1, 2), (0, 3), (1, 3)] { pixels[y * 6 + x] = cap }
        for x in 2..<6 { pixels[3 * 6 + x] = body }
        let lying = IndexedSprite(width: 6, height: 4, pixels: pixels)
        #expect(DocScene.capMiddle(lying, mirrored: false) == SIMD2(1, 3))
        #expect(DocScene.capMiddle(lying, mirrored: true) == SIMD2(5, 3))
        let bare = IndexedSprite(width: 2, height: 1, pixels: [body, body])
        #expect(DocScene.capMiddle(bare, mirrored: false) == nil)
    }

    /// A door's flipbook follows the man through the door at the first place of a door edge: its frame is how far
    /// the walker says the door stands open, shut at frame 0 before and after, and the layer's revision changes as
    /// it swings.
    @Test func doorSwingsWithTheMan() throws {
        let frames = (0..<5).map { k in [Shape(geometry: .box(x: 0, y: 0, w: 2 + 2 * Double(k), h: 10), ink: 1)] }
        let scene = try scene(
            Self.doc(
                sprites: ["door": Self.book(frames: frames)], places: ["up": Anchor(x: 20, y: 40)],
                paths: [PathEdge(from: "home", to: "up", kind: .door, seconds: 4)],
                routine: [RoutineEntry(name: "up", when: StateCondition(all: ["always"]), place: "up", pose: .look)],
                spriteItems: [LayerItem(id: "door", sprite: "door", at: "home", door: "home")]))
        // He starts up at his routine's place, and a question sends him down and out of the door to the lantern.
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var seen: [Int] = []
        var revisions = Set<Int?>()
        for tick in 0...(24 * 8) {
            let frame = Self.frame(Double(tick) / 24, signals: tick == 0 ? SceneSignals() : asking)
            revisions.insert(scene.revision(layer: Self.sprites, frame: frame))
            let draw = try #require(scene.draws(layer: Self.sprites, frame: frame).first)
            let swing = try #require(scene.directorOutput(view: 1)).man.door
            let open = swing?.place == "home" ? swing!.open : 0
            #expect(draw.frame == Int((open * 4).rounded()), "tick \(tick): frame \(draw.frame), open \(open)")
            seen.append(draw.frame)
        }
        #expect(seen.first == 0 && seen.last == 0)
        #expect(seen.contains(4) && seen.contains(2))
        #expect(revisions.count > 3)
    }

    /// An item whose condition asks "at:far" shows while the man stands at far, and not while he walks away from it
    /// or stands elsewhere.
    @Test func anItemShowsWhileHeStandsAtItsPlace() throws {
        var doc = Self.walkDoc
        doc.sprites = ["glasses": Self.book(frames: [Self.disc()])]
        doc.layers[Self.sprites].items = [
            LayerItem(id: "glasses", sprite: "glasses", at: "far", when: StateCondition(all: ["at:far"]))
        ]
        let scene = try scene(doc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var shown: [Bool] = [], standing: [Bool] = []
        for tick in 0...(24 * 12) {
            let frame = Self.frame(Double(tick) / 24, signals: tick < 24 ? SceneSignals() : asking)
            let draws = scene.draws(layer: Self.sprites, frame: frame)
            let man = try #require(scene.directorOutput(view: 1)).man
            shown.append(!draws.isEmpty)
            standing.append(man.x == 90 && !man.hidden && man.pose != .walk && man.pose != .run && man.pose != .turn)
        }
        #expect(shown == standing)
        #expect(shown.first == true && shown.last == false)
    }

    /// An item that follows the man stands at his live spot, offset by its anchor, every frame as he walks: its draw at
    /// his left edge and feet, inside the layer's box, and the layer's revision changing as he goes.
    @Test func anItemThatFollowsTheManStandsWhereHeIs() throws {
        var doc = Self.walkDoc
        doc.sprites = ["board": Self.book(frames: [Self.disc()])]
        doc.layers[Self.sprites].items = [
            LayerItem(id: "board", sprite: "board", anchor: Anchor(x: 2, y: -1), followsMan: true)
        ]
        let scene = try scene(doc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var xs = Set<Int>(), revisions = Set<Int?>()
        for tick in 0...(24 * 8) {
            let frame = Self.frame(Double(tick) / 24, signals: tick < 24 ? SceneSignals() : asking)
            revisions.insert(scene.revision(layer: Self.sprites, frame: frame))
            let draws = scene.draws(layer: Self.sprites, frame: frame)
            let man = try #require(scene.directorOutput(view: 1)).man
            guard !man.hidden else { continue }
            let draw = try #require(draws.first, "tick \(tick)")
            #expect(draw.x == man.x + 2 && draw.y == man.feetRow + 1, "tick \(tick): \(draw.x),\(draw.y) for \(man.x),\(man.feetRow)")
            let box = try #require(scene.box(layer: Self.sprites, frame: frame))
            #expect(box.x0 <= draw.x && box.y0 <= draw.y && box.x1 >= draw.x + 10 && box.y1 >= draw.y + 10, "tick \(tick): \(box)")
            xs.insert(draw.x)
        }
        #expect(xs.count > 20, "he walked and it went with him: \(xs.count) spots")
        #expect(revisions.count > 20)
    }

    /// An item that follows the man is not drawn while he is out of sight, here through a door: it neither floats
    /// where he went in nor waits there, and comes back with him on the far side.
    @Test func anItemThatFollowsTheManHidesWithHim() throws {
        let scene = try scene(
            Self.doc(
                sprites: ["board": Self.book(frames: [Self.disc()])], places: ["up": Anchor(x: 20, y: 40)],
                paths: [PathEdge(from: "home", to: "up", kind: .door, seconds: 4)],
                routine: [RoutineEntry(name: "up", when: StateCondition(all: ["always"]), place: "up", pose: .look)],
                spriteItems: [LayerItem(id: "board", sprite: "board", anchor: Anchor(x: 0, y: 0), followsMan: true)]))
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var hidden = 0, shown = 0
        for tick in 0...(24 * 8) {
            let frame = Self.frame(Double(tick) / 24, signals: tick == 0 ? SceneSignals() : asking)
            let draws = scene.draws(layer: Self.sprites, frame: frame)
            let man = try #require(scene.directorOutput(view: 1)).man
            if man.hidden {
                hidden += 1
                #expect(draws.isEmpty, "tick \(tick): drawn while he is out of sight")
            } else {
                shown += 1
                #expect(draws.count == 1, "tick \(tick)")
            }
        }
        #expect(hidden > 24, "he went through the door: \(hidden) ticks out of sight")
        #expect(shown > 24)
    }

    /// by:<place> holds while he is at the place, for an item and for an engine layer's condition alike: shown while he
    /// stands at far, not once the alarm sends him away.
    @Test func byIsAskedOfTheDirectorByItemsAndEngineLayers() throws {
        var doc = Self.walkDoc
        doc.sprites = ["lamp": Self.book(frames: [Self.disc()])]
        doc.layers[Self.sprites].items = [
            LayerItem(id: "lamp", sprite: "lamp", at: "far", when: StateCondition(all: ["by:far"]))
        ]
        let scene = try scene(doc)
        let still = Self.frame(0.5)
        #expect(scene.draws(layer: Self.sprites, frame: still).count == 1)
        let world = scene.moment(for: still).world
        #expect(scene.holds(StateCondition(all: ["by:far"]), world: world, frame: still))
        #expect(!scene.holds(StateCondition(all: ["by:home"]), world: world, frame: still))
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var away = Self.frame(0.5)
        for tick in 13...(24 * 12) {
            away = Self.frame(Double(tick) / 24, signals: asking)
            _ = scene.draws(layer: Self.sprites, frame: away)
        }
        #expect(scene.draws(layer: Self.sprites, frame: away).isEmpty)
        #expect(!scene.holds(StateCondition(all: ["by:far"]), world: scene.moment(for: away).world, frame: away))
    }

    /// "not-pouring" hides an item exactly while the pot is in his hand (Lighthouse's pot on its table): in a plates layer
    /// drawn on change it is in the plan before his tea and after his pour, gone while he pours, and the layer's
    /// revision changes on both flips. He has worked three minutes, so his tea begins at once, at a rail.
    @Test func anItemHidesWhileHePours() throws {
        let pot = Self.board([Shape(geometry: .box(x: 10, y: 10, w: 4, h: 4), ink: 1)])
        var doc = Self.doc(
            plates: ["pot": pot], places: ["tea": Anchor(x: 50, y: 0), "rail": Anchor(x: 80, y: 0)],
            paths: [PathEdge(from: "home", to: "tea", kind: .hidden, seconds: 4), PathEdge(from: "tea", to: "rail", kind: .walk)],
            routine: [RoutineEntry(name: "out", when: StateCondition(all: ["always"]), place: "home", pose: .stand)],
            plateItems: [LayerItem(id: "pot", plate: "pot", anchor: Self.boardAnchor, when: StateCondition(all: ["not-pouring"]))],
            plateCadence: 0)
        doc.spots = Spots(tea: "tea", teaFacingRight: true, rail: [RailSpot(place: "rail", facingRight: false)],
            railTall: ManReach.teaRail, tableTall: ManReach.teaTable)
        #expect(DocScene.followsMan(doc.layers[Self.plates], alarm: doc.alarm, scripted: []))
        let scene = try scene(doc)
        var working = SceneSignals()
        working.workingSince = Self.day.addingTimeInterval(-180)
        var shown: [Bool] = [], pouring: [Bool] = [], revisions: [Int?] = []
        for tick in 0...(24 * 10) {
            let frame = SceneFrame(
                width: Self.width, height: Self.height, time: Double(tick) / 24, date: Self.day, still: false, light: false,
                view: 1, signals: working, everyday: true)
            revisions.append(scene.revision(layer: Self.plates, frame: frame))
            shown.append(scene.draws(layer: Self.plates, frame: frame).contains { $0.item == "pot" })
            pouring.append(try #require(scene.directorOutput(view: 1)).pouring)
        }
        #expect(shown == pouring.map { !$0 })
        let on = try #require(pouring.firstIndex(of: true))
        let off = try #require(pouring[on...].firstIndex(of: false))
        #expect(on > 0 && shown.first == true && shown.last == true, "the pot is on the table before and after")
        #expect(revisions[on] != revisions[on - 1] && revisions[off] != revisions[off - 1])
        #expect(!pouring[off...].contains(true), "he pours once")
    }

    /// at:<place> asks the walker by name: of two places at one spot it holds only at the one he walked to, and it holds
    /// at a place counted from the right edge in a window of odd width, where the engine's spot and his could differ.
    @Test func atAsksWhichPlaceHeIsAtByName() throws {
        var doc = Self.walkDoc
        doc.places["farToo"] = doc.places["far"]
        doc.sprites = ["glasses": Self.book(frames: [Self.disc()])]
        doc.layers[Self.sprites].items = [
            LayerItem(id: "glasses", sprite: "glasses", at: "far", when: StateCondition(all: ["at:farToo"]))
        ]
        let twin = try scene(doc)
        for tick in 0...48 {
            #expect(twin.draws(layer: Self.sprites, frame: Self.frame(Double(tick) / 24)).isEmpty, "tick \(tick)")
        }
        #expect(try #require(twin.directorOutput(view: 1)).man.place == "far")

        var right = Self.walkDoc
        right.places["far"] = Anchor(x: 91, y: 6, fromRight: true)
        right.sprites = ["glasses": Self.book(frames: [Self.disc()])]
        right.layers[Self.sprites].items = [
            LayerItem(id: "glasses", sprite: "glasses", at: "far", when: StateCondition(all: ["at:far"]))
        ]
        let odd = try scene(right)
        var shown = false
        for tick in 0...48 {
            shown = !odd.draws(layer: Self.sprites, frame: Self.frame(Double(tick) / 24, width: 961)).isEmpty
        }
        #expect(shown)
        #expect(try #require(odd.directorOutput(view: 1)).man.place == "far")
    }

    /// A catch whose steps show a landing and then the line's count: the landing is a hidden item, the count holds
    /// the window's tenths along its line.
    static func catchDoc() -> SceneDoc {
        var doc = Self.doc(
            sprites: [
                "fish": Self.book(frames: [Self.disc()]),
                "landing": Self.book(frames: (0..<12).map { Self.disc(cx: 5 + Double($0) / 2) }, fps: 12, width: 16),
            ],
            places: ["a": Anchor(x: 10, y: 30), "b": Anchor(x: 100, y: 30)],
            spriteItems: [
                LayerItem(id: "landing", sprite: "landing", at: "home", hidden: true),
                LayerItem(id: "line", sprite: "fish", count: CountBinding(signal: "contextTenths", from: "a", to: "b")),
            ])
        doc.scripts = [
            "catch": SceneScript(steps: [
                ScriptStep(seconds: 1, show: ["landing"]), ScriptStep(seconds: 1, show: ["line"], hide: ["landing"]),
            ])
        ]
        return doc
    }

    /// While a catch will show a counted item at a step not yet begun, the count holds back its newest copy, the
    /// one a full count lays last: the new fish is on the line only from the step that shows it.
    @Test func aCountHoldsBackItsNewestWhileACatchWillShowIt() throws {
        let scene = try scene(Self.catchDoc())
        var signals = SceneSignals()
        signals.contextTenths = 3
        func line(_ t: Double) -> [Int] {
            scene.draws(layer: Self.sprites, frame: Self.frame(t, date: Self.day.addingTimeInterval(t), signals: signals))
                .filter { $0.item == "line" }.map(\.x)
        }
        for tick in 0..<24 { _ = line(Double(tick) / 24) }
        #expect(line(1) == [10, 20, 30])
        signals.lastTenthAt = Self.day.addingTimeInterval(1.5)
        #expect(line(1.5) == [10, 20])
        #expect(line(2.4) == [10, 20])
        #expect(line(2.6) == [10, 20, 30])
        #expect(line(3.6) == [10, 20, 30])
    }

    /// A catch whose one step of 10 s shows `rolled`, which runs its course on a track of 4 s, and `swung`, which does
    /// not; both are shown only at three tenths.
    static func courseDoc() -> SceneDoc {
        var doc = Self.doc(
            sprites: ["fish": Self.book(frames: [Self.disc()])],
            places: ["a": Anchor(x: 10, y: 30), "b": Anchor(x: 100, y: 30)],
            spriteItems: [
                LayerItem(id: "rolled", sprite: "fish", track: "roll", when: StateCondition(all: ["tenths:3"]),
                    hidden: true, runsItsCourse: true),
                LayerItem(id: "swung", sprite: "fish", track: "roll", when: StateCondition(all: ["tenths:3"]), hidden: true),
            ])
        doc.tracks["roll"] = Track(loop: 600, keys: [TrackKey(t: 0, place: "a"), TrackKey(t: 4, place: "b")])
        doc.scripts = ["catch": SceneScript(steps: [ScriptStep(seconds: 10, show: ["rolled", "swung"])])]
        return doc
    }

    /// The seconds, tick by tick to 8 s, at which each of `rolled` and `swung` is drawn: three tenths as the catch
    /// begins at 1 s, two from 2 s on.
    func courseRun() throws -> (rolled: [Double], swung: [Double]) {
        let scene = try scene(Self.courseDoc())
        var signals = SceneSignals()
        signals.contextTenths = 3
        var rolled: [Double] = [], swung: [Double] = []
        for tick in 0...(8 * 24) {
            let t = Double(tick) / 24
            if tick == 24 { signals.lastTenthAt = Self.day.addingTimeInterval(t) }
            if tick == 48 { signals.contextTenths = 2 }
            let drawn = scene.draws(layer: Self.sprites, frame: Self.frame(t, date: Self.day.addingTimeInterval(t), signals: signals))
            if drawn.contains(where: { $0.item == "rolled" }) { rolled.append(t) }
            if drawn.contains(where: { $0.item == "swung" }) { swung.append(t) }
        }
        return (rolled, swung)
    }

    /// A thing on its course had its condition read as its step showed it: it is drawn on every tick to its track's
    /// end though the tenths fall a second in, and not after.
    @Test func aThingOnItsCourseIsDrawnWhateverItsConditionSays() throws {
        let run = try courseRun()
        let start = try #require(run.rolled.first, "the rolled thing is never drawn")
        #expect(start < 2, "shown while the tenths were three: \(start)")
        let expected = (0...(8 * 24)).map { Double($0) / 24 }.filter { $0 >= start - 1e-9 && $0 < start + 4 - 1e-9 }
        #expect(run.rolled == expected, "drawn \(run.rolled.first ?? -1)...\(run.rolled.last ?? -1), expected \(start)..<\(start + 4)")
    }

    /// An item a script shows that does not run its course still reads its condition each frame: Lighthouse's fish turns to
    /// bones in the grill's held step when the compaction ends, and its beams pick the place he stands at.
    @Test func aThingAScriptShowsUnmarkedStillReadsItsConditionEachFrame() throws {
        let run = try courseRun()
        #expect(!run.swung.isEmpty, "the unmarked thing is drawn at three tenths")
        #expect(run.swung.allSatisfy { $0 < 2 }, "and not once they fall to two: last at \(run.swung.last ?? -1)")
    }

    // MARK: The alarm's script

    /// A theme whose alarm plays `launch` at `home`, where his routine has him from the first frame: he readies `prep`,
    /// lights it, holds `full`, lets `risen` go up `up` and `up2` in turn (25 s each, ending 40 px apart) and goes back,
    /// a round of 10 s (`DirectorAlarmScriptTests.doc`'s script and items). Each is one drawing in `glow`, and shows the
    /// alarm's light in `glowDone` and `glowUrgent`, whose red `urgentRed` gives.
    static func alarmDoc(urgentRed: String = "ff") -> SceneDoc {
        let book = Flipbook(palette: "glow", width: 10, height: 10, frames: [Self.disc()], fps: 12)
        let light = AlarmPalettes(done: "glowDone", urgent: "glowUrgent")
        var doc = Self.doc(
            sprites: ["prep": book, "full": book, "risen": book],
            places: ["top": Anchor(x: 40, y: 50), "top2": Anchor(x: 80, y: 50)],
            tracks: [
                "up": Track(loop: 600, keys: [TrackKey(t: 0, place: "home"), TrackKey(t: 25, place: "top")]),
                "up2": Track(loop: 600, keys: [TrackKey(t: 0, place: "home"), TrackKey(t: 25, place: "top2")]),
            ],
            routine: [RoutineEntry(name: "always", when: StateCondition(all: ["always"]), place: "home", pose: .stand)],
            palettes: [
                "glow": Palette(stops: [PaletteStop(elevation: 0, colors: ["#402010"])]),
                "glowDone": Palette(stops: [PaletteStop(elevation: 0, colors: ["#20c040"])]),
                "glowUrgent": Palette(stops: [PaletteStop(elevation: 0, colors: ["#\(urgentRed)2010"])]),
            ],
            spriteItems: [
                LayerItem(id: "prep", sprite: "prep", at: "home", hidden: true, alarmLight: light),
                LayerItem(id: "full", sprite: "full", at: "home", hidden: true, alarmLight: light),
                LayerItem(id: "risen", sprite: "risen", hidden: true, runsItsCourse: true, alarmLight: light, tracks: ["up", "up2"]),
            ])
        doc.scripts = [
            "launch": SceneScript(steps: [
                ScriptStep(seconds: 1, place: "home", pose: .light, show: ["prep"]),
                ScriptStep(seconds: 2, pose: .hold),
                ScriptStep(seconds: 1, pose: .lantern, alarm: .lit),
                ScriptStep(seconds: 4, pose: .lantern, show: ["full"], hide: ["prep"], alarm: .held),
                ScriptStep(seconds: 2, pose: .look, show: ["risen"], hide: ["prep", "full"]),
                ScriptStep(seconds: 1, pose: .light, alarm: .back),
            ])
        ]
        doc.alarm.asking = "launch"
        doc.alarm.done = "launch"
        return doc
    }

    /// A question asked at 0, `waited` seconds old at the frame's date `day + t`, or done with `.done`.
    static func waiting(_ w: SceneSignals.Waiting, at t: Double, waited: Double = 0) -> SceneSignals {
        var signals = SceneSignals()
        signals.waiting = w
        signals.waitingSince = day.addingTimeInterval(t - waited)
        return signals
    }

    /// The alarm's scene walked a tick at a time from 0 to `end`, with the signals each tick is given, and what its
    /// sprites layer draws at `end`.
    func alarmWalk(
        _ scene: DocScene, to end: Double, signals: (Double) -> SceneSignals
    ) -> [ItemDraw] {
        var drawn: [ItemDraw] = []
        for tick in 0...Int((end * 24).rounded()) {
            let t = Double(tick) / 24
            drawn = scene.draws(layer: Self.sprites, frame: Self.frame(t, date: Self.day.addingTimeInterval(t), signals: signals(t)))
        }
        return drawn
    }

    /// The view's last frame tells it what the alarm's script would still play were the wait over: in the round's
    /// `held` step, the letting go after it and what that lets go, while he is not at rest.
    @Test func theSceneTellsTheViewItsAlarmsTail() throws {
        let scene = try scene(Self.alarmDoc())
        let asked = Self.waiting(.asking, at: 0)
        let held = alarmWalk(scene, to: 5) { _ in asked }
        #expect(held.contains { $0.item == "full" }, "in the round's held step")
        let tail = try #require(scene.alarmTail(view: 1))
        #expect(tail.seconds > 0)
        #expect(!tail.rests)
    }

    /// Each thing the alarm's script let go that is still up is drawn: the first, let go in the first round at 8 s,
    /// on `up` 11 s in at 19 s, and the second, let go a round later, on `up2` 1 s in, each its own copy.
    @Test func eachThingAloftIsDrawnOnItsOwnClockAndItsOwnTrack() throws {
        let scene = try scene(Self.alarmDoc())
        let asked = Self.waiting(.asking, at: 0)
        let risen = alarmWalk(scene, to: 19) { _ in asked }.filter { $0.item == "risen" }
        let place = { (name: String) in
            scene.doc.places[name].map { DocScene.spot($0, width: Self.width, horizonRow: Self.horizonRow) }
        }
        let first = try #require(scene.tracks["up"].flatMap { DocScene.trackSpot($0, at: 11, place) })
        let second = try #require(scene.tracks["up2"].flatMap { DocScene.trackSpot($0, at: 1, place) })
        #expect(risen.count == 2, "\(risen)")
        guard risen.count == 2 else { return }
        #expect(risen.map(\.copy) == [0, 1])
        #expect(risen[0].x == first.x && risen[0].y == first.y, "\(risen[0]) against \(first)")
        #expect(risen[1].x == second.x && risen[1].y == second.y, "\(risen[1]) against \(second)")
    }

    /// The thing in his hands shows the alarm's light in the palette of its state: its sprite's own while a question is
    /// asked, done's once done, urgent's when urgent.
    @Test func anAlarmsLightIsDrawnInItsStatesPalette() throws {
        func full(_ signals: @escaping (Double) -> SceneSignals) throws -> (ItemDraw, DocScene) {
            let scene = try scene(Self.alarmDoc())
            let draw = try #require(alarmWalk(scene, to: 5, signals: signals).first { $0.item == "full" })
            return (draw, scene)
        }
        let (asking, _) = try full { _ in Self.waiting(.asking, at: 0) }
        #expect(asking.light == nil, "\(asking)")
        let (done, doneScene) = try full { _ in Self.waiting(.done, at: 0) }
        #expect(done.light?.to == doneScene.paletteIndex["glowDone"] && done.light?.mix == 1, "\(done)")
        let (urgent, urgentScene) = try full { t in Self.waiting(.asking, at: t, waited: SceneSignals.urgentAfter + 10) }
        #expect(urgent.light?.to == urgentScene.paletteIndex["glowUrgent"] && urgent.light?.mix == 1, "\(urgent)")
    }

    /// Urgent comes in over its 2 s, as the lantern's does: a second in, the light is part of the way to urgent's
    /// colour, and so is the drawn pixel.
    @Test func urgentComesInOverItsTwoSeconds() throws {
        let scene = try scene(Self.alarmDoc())
        let signals = { (t: Double) in Self.waiting(.asking, at: t, waited: SceneSignals.urgentAfter + 1) }
        let draw = try #require(alarmWalk(scene, to: 5, signals: signals).first { $0.item == "full" })
        let mix = try #require(draw.light?.mix)
        #expect(mix > 0 && mix < 1, "\(draw)")
        let image = render(scene, layer: Self.sprites, at: 5, date: Self.day.addingTimeInterval(5), signals: signals(5))
        let red = Self.rgb(image, draw.x + 5, draw.y + 5)[0]
        #expect(red > 0x40 && red < 0xff, "red \(red) between the asking 0x40 and the urgent 0xff")
    }

    /// What the judge found: a still frame drew an urgent light that had not finished coming in as the question's,
    /// though a still frame says urgent at once (the plan's call 8). It is urgent whole and steady there.
    @Test func aStillFrameShowsUrgentAtOnce() throws {
        let scene = try scene(Self.alarmDoc())
        let signals = { (t: Double) in Self.waiting(.asking, at: t, waited: SceneSignals.urgentAfter) }
        _ = alarmWalk(scene, to: 5, signals: signals)
        let still = SceneFrame(
            width: Self.width, height: Self.height, time: 5, date: Self.day.addingTimeInterval(5), still: true,
            light: false, view: 1, signals: signals(5), directorStill: false)
        let draw = try #require(scene.draws(layer: Self.sprites, frame: still).first { $0.item == "full" })
        #expect(draw.light?.to == scene.paletteIndex["glowUrgent"], "\(draw)")
        #expect(draw.light?.mix == 1 && draw.light?.gain == 1, "\(draw)")
    }

    /// What the judge found: the pulse dimmed the whole lantern, its unlit paper and ring too, so it read as going
    /// out. It dims only the inks the urgent palette changes, the light's own.
    @Test func thePulseDimsTheLightNotTheUnlitInks() {
        let unlit = SIMD4<Float>(0.5, 0.4, 0.3, 1), flame = SIMD4<Float>(1, 0.6, 0.2, 1), red = SIMD4<Float>(1, 0.1, 0.1, 1)
        let palettes = BlendedPalettes(elevation: 0, bytes: [], colors: [[unlit, flame], [unlit, red]])
        let lit = DocScene.lit(ItemLight(from: 0, to: 1, mix: 1, gain: 0.5), palettes)
        #expect(lit?[0] == unlit, "the unlit ink is steady: \(String(describing: lit))")
        let dimmed = lit.map { $0[1] - SIMD4(0.5, 0.05, 0.05, 1) }
        #expect(dimmed.map { d in (0..<4).allSatisfy { abs(d[$0]) < 1e-6 } } == true, "the light dims: \(String(describing: lit))")
    }

    /// An urgent light pulses as the lantern does, dimmer on the half second; in a still frame it does not.
    @Test func anUrgentLightPulses() throws {
        let scene = try scene(Self.alarmDoc())
        let signals = { (t: Double) in Self.waiting(.asking, at: t, waited: SceneSignals.urgentAfter + 10) }
        _ = alarmWalk(scene, to: 5, signals: signals)
        func light(at t: Double, still: Bool) -> Double {
            let image = OffscreenRender.render(
                scene, renderer: renderer, width: Self.width, height: Self.height,
                frame: { _ in
                    SceneFrame(
                        width: Self.width, height: Self.height, time: t, date: Self.day.addingTimeInterval(t), still: still,
                        light: false, view: 1, signals: signals(t), directorStill: false)
                }, layers: [Self.sprites])
            var sum = 0.0
            for y in 0..<image.height { for x in 0..<image.width { sum += Double(Self.rgb(image, x, y).reduce(0, +)) } }
            return sum
        }
        let whole = light(at: 5, still: false)
        let half = light(at: 5 + 0.5 / DocScene.pulseHz, still: false)
        // At the half the pulse is `thingPulseDepth` down; half that depth is a bound the colours' rounding cannot
        // cross. And it is shallower than the lamp's: a lantern lit all the way up went dark at the lamp's depth and read as going out.
        let depth = DocScene.thingPulseDepth
        #expect(whole > 0 && half <= (1 - depth / 2) * whole, "half \(half), whole \(whole)")
        #expect(half >= (1 - (depth + DocScene.pulseDepth) / 2) * whole, "no deeper than its own: half \(half), whole \(whole)")
        let stillWhole = light(at: 5, still: true)
        let stillHalf = light(at: 5 + 0.5 / DocScene.pulseHz, still: true)
        #expect(stillWhole > 0 && stillHalf == stillWhole, "still: half \(stillHalf), whole \(stillWhole)")
    }

    /// A thing let go while the question was urgent keeps its urgent light once the question is answered, whole and
    /// steady.
    @Test func aThingAloftKeepsItsColourAfterTheAnswer() throws {
        let scene = try scene(Self.alarmDoc())
        let draws = alarmWalk(scene, to: 11) { t in
            t < 9 ? Self.waiting(.asking, at: t, waited: SceneSignals.urgentAfter + 10) : SceneSignals()
        }
        let risen = try #require(draws.first { $0.item == "risen" })
        #expect(risen.light?.to == scene.paletteIndex["glowUrgent"], "\(risen)")
        #expect(risen.light?.mix == 1 && risen.light?.gain == 1, "\(risen)")
    }

    /// The sprites layer is drawn again for a new urgent palette while an urgent light shows, and not while a
    /// question is asked, which does not show it.
    @Test func aNewUrgentPaletteRedrawsTheLayer() throws {
        func revision(red: String, _ signals: (Double) -> SceneSignals) throws -> Int? {
            let scene = try scene(Self.alarmDoc(urgentRed: red))
            _ = alarmWalk(scene, to: 5, signals: signals)
            return scene.revision(layer: Self.sprites, frame: Self.frame(5, date: Self.day.addingTimeInterval(5), signals: signals(5)))
        }
        let urgent = { (t: Double) in Self.waiting(.asking, at: t, waited: SceneSignals.urgentAfter + 10) }
        #expect(try revision(red: "ff", urgent) != revision(red: "c0", urgent))
        let asking = { (_: Double) in Self.waiting(.asking, at: 0) }
        #expect(try revision(red: "ff", asking) == revision(red: "c0", asking))
    }

    /// A hidden item a script shows plays its flipbook from its first frame at the moment its step begins, looping,
    /// rather than wherever the scene's clock has the loop.
    @Test func aShownItemPlaysFromItsShow() throws {
        let scene = try scene(Self.catchDoc())
        var signals = SceneSignals()
        func landing(_ t: Double) -> Int? {
            scene.draws(layer: Self.sprites, frame: Self.frame(t, date: Self.day.addingTimeInterval(t), signals: signals))
                .first { $0.item == "landing" }?.frame
        }
        for tick in 0..<(24 * 5) { _ = landing(Double(tick) / 24) }
        signals.lastTenthAt = Self.day.addingTimeInterval(5.3)
        #expect(landing(5.3) == 0)
        // A quarter of a second in, at 12 frames a second; the scene's clock would have the loop at frame 6.
        #expect(landing(5.55) == 3)
        #expect(landing(6.2) == 10)
        #expect(landing(6.4) == nil)
    }

    @Test func unchangedLayersAreSkipped() throws {
        let doc = Self.doc(
            plates: ["rock": Plate(palette: "p", width: 20, height: 10, shapes: [Shape(geometry: .box(x: 0, y: 0, w: 20, h: 10), ink: 1)])],
            sprites: ["dot": Self.book(frames: [Self.disc()])],
            plateItems: [LayerItem(id: "rock", plate: "rock", anchor: Anchor(x: 100, y: 10))],
            spriteItems: [LayerItem(id: "dot", sprite: "dot", at: "home")])
        let still = try scene(doc)
        let first = still.layers.indices.map { still.revision(layer: $0, frame: Self.frame(10.0 / 24)) }
        let second = still.layers.indices.map { still.revision(layer: $0, frame: Self.frame(11.0 / 24)) }
        #expect(first.allSatisfy { $0 != nil })
        #expect(first == second)

        // A moving sprite changes its layer's revision, and only that.
        let sliding = try scene(Self.slideDoc())
        let before = sliding.layers.indices.map { sliding.revision(layer: $0, frame: Self.frame(10.0 / 24)) }
        let after = sliding.layers.indices.map { sliding.revision(layer: $0, frame: Self.frame(11.0 / 24)) }
        #expect(before[Self.sprites] != after[Self.sprites])
        for layer in [Self.sky, Self.plates, Self.man, Self.beam] { #expect(before[layer] == after[layer], "layer \(layer)") }
    }

    @Test func perViewState() throws {
        let doc = Self.doc(
            places: ["rocks": Anchor(x: 20, y: 0), "lantern": Anchor(x: 100, y: 20)],
            paths: [PathEdge(from: "rocks", to: "lantern", kind: .walk)],
            routine: [RoutineEntry(name: "fishing", when: StateCondition(all: ["always"]), place: "rocks", pose: .fish)],
            alarm: "lantern")
        let scene = try scene(doc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        for tick in 0...(24 * 12) {
            let t = Double(tick) / 24
            _ = scene.revision(layer: Self.man, frame: Self.frame(t, view: 1, signals: t < 2 ? SceneSignals() : asking))
            _ = scene.revision(layer: Self.man, frame: Self.frame(t, view: 2))
        }
        let graph = PlaceGraph(
            doc: try Self.validated(doc), width: Self.width, height: Self.height, horizonRow: Self.horizonRow)
        let lantern = try #require(graph.point("lantern")), rocks = try #require(graph.point("rocks"))
        let one = try #require(scene.directorOutput(view: 1)), two = try #require(scene.directorOutput(view: 2))
        #expect(one.routine == "alarm")
        #expect(one.man.x == lantern.x && one.man.feetRow == lantern.y)
        #expect(two.routine == "fishing")
        #expect(two.man.x == rocks.x && two.man.feetRow == rocks.y && two.man.pose == .fish)

        scene.viewClosed(1)
        #expect(scene.directorOutput(view: 1) == nil)
        #expect(scene.directorOutput(view: 2) != nil)
    }

    @Test func plateClipsAtEveryEdge() throws {
        let slab = Plate(palette: "p", width: 30, height: 20, shapes: [Shape(geometry: .box(x: 0, y: 0, w: 30, h: 20), ink: 1)])
        let anchors = [
            Anchor(x: -4000, y: 0), Anchor(x: 4000, y: 0), Anchor(x: 0, y: 4000), Anchor(x: 0, y: -4000),
            Anchor(x: -10, y: Self.horizonRow), Anchor(x: 20, y: 30, fromRight: true), Anchor(x: 60, y: -25),
            Anchor(x: 4096, y: -4096, fromRight: true),
        ]
        let scene = try scene(
            Self.doc(
                plates: ["slab": slab],
                plateItems: anchors.enumerated().map { LayerItem(id: "slab\($0.offset)", plate: "slab", anchor: $0.element) }))
        let image = render(scene, layer: Self.plates)
        // What reaches the layer: x −10 at the top, 140 from the right at row 40, and row 95 at x 60.
        let visible: [(x: Range<Int>, y: Range<Int>)] = [(0..<20, 0..<20), (140..<160, 40..<60), (60..<90, 95..<100)]
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let inside = visible.contains { $0.x.contains(x) && $0.y.contains(y) }
                #expect(Self.alpha(image, x, y) == (inside ? 255 : 0), "pixel \(x), \(y)")
            }
        }
    }

    @Test func coarseGridKeepsThemeLayers() throws {
        var doc = try Self.validated(Self.walkDoc)
        // The flag is a public var; the kind decides, whatever it says.
        doc.layers[Self.plates].coarsens = true
        let scene = DocScene(doc: doc, world: { WorldInputs() })
        try scene.prepare(renderer)
        #expect(scene.layers.map(\.coarsens) == [true, false, false, false, true])

        let textures = LayerTextures(device: renderer.device)
        textures.resize(
            base: (Self.width, Self.height), coarse: (Self.width / 2, Self.height / 2), specs: scene.layers, useCoarse: true)
        #expect(textures.texture(Self.sky).width == Self.width / 2 && textures.texture(Self.sky).height == Self.height / 2)
        for layer in [Self.plates, Self.sprites, Self.man] {
            #expect(textures.texture(layer).width == Self.width && textures.texture(layer).height == Self.height)
        }

        let coarse = render(scene, layer: Self.man, at: 0, coarse: true)
        let man = try #require(scene.directorOutput(view: 1)).man
        let draws = scene.figureDraws(frame: Self.frame(0))
        let draw = try #require(draws.first)
        #expect(coarse == Self.expectedMan(man, draw: draw, klump: draws.dropFirst().first))
    }

    // MARK: The engine's inputs and the rim

    @Test func timeIsWrapped() throws {
        let scene = try scene(Self.doc()) { $0.wind = 6 }
        let t = 7 * 86_400 + 1.0
        let uniforms = scene.engineUniforms(for: Self.frame(t))
        #expect(uniforms.time == 1)
        #expect(uniforms.size == SIMD2(Float(Self.width), Float(Self.height)))
        #expect(uniforms.horizonRow == Float(Self.horizonRow))
        #expect(uniforms.wind == 6)
        let clouds = (t * (1 + 6.0 / 5) / 1400).truncatingRemainder(dividingBy: 1)
        #expect(uniforms.drift.x == Float(clouds))
        // The aurora's phases go with its own params (SkyShaderTests).
        #expect(uniforms.drift.y == 0)
        #expect(uniforms.scale == 1)
        #expect(MemoryLayout<EngineUniforms>.stride % 16 == 0)
    }

    /// The base doc's rim has stops (−6, 0) and (15, 0.9).
    @Test func rimFromTheSun() throws {
        let stops = [RimStop(elevation: -6, alpha: 0), RimStop(elevation: 15, alpha: 0.9)]
        #expect(abs(DocScene.rimAlpha(stops, elevation: 4.5) - 0.45) < 1e-12)
        #expect(DocScene.rimAlpha(stops, elevation: -30) == 0)
        #expect(DocScene.rimAlpha(stops, elevation: 60) == 0.9)

        // Through the scene: the rim follows the sun of the snapshot the layers were drawn with.
        let sun = Box(4.5)
        let scene = try scene(Self.doc()) { $0.sun.elevation = sun.value }
        #expect(abs(scene.textRim(at: Self.day) - 0.45) < 1e-12)  // before any frame: a snapshot of its own
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        sun.value = 15
        #expect(abs(scene.textRim(at: Self.day) - 0.45) < 1e-12)  // the tick's snapshot, made at 4.5
        _ = scene.revision(layer: Self.man, frame: Self.frame(1))
        #expect(abs(scene.textRim(at: Self.day) - 0.9) < 1e-12)
    }

    /// The base doc's scene with the sun's elevation and the day's arc pinned.
    func rimScene(elevation: Double, isDay: Bool, progress: Double) -> DocScene {
        try! scene(Self.doc()) {
            $0.sun.elevation = elevation
            $0.arc = DayArc(isDay: isDay, progress: progress)
        }
    }

    @Test func theShadowAddsAtNightWhereTheThemeAsksForNone() {
        let scene = rimScene(elevation: -30, isDay: false, progress: 0.5)   // the theme's stops give 0 here
        #expect(scene.textRim(at: Self.day) == 0)
        scene.tune = SceneTune(shadow: [.night: 0.5])
        #expect(abs(scene.textRim(at: Self.day) - 0.5) < 1e-12)
    }

    @Test func aShadowSetForDuskLeavesNoonsRimAsTheThemeHasIt() {
        let scene = rimScene(elevation: 60, isDay: true, progress: 0.5)
        let before = scene.textRim(at: Self.day)
        scene.tune = SceneTune(shadow: [.dusk: 1, .night: 1])
        #expect(scene.textRim(at: Self.day) == before)
    }

    @Test func theRimNeverPassesFull() {
        let scene = rimScene(elevation: 60, isDay: true, progress: 0.5)     // the theme asks for 0.9
        scene.tune = SceneTune(shadow: [.day: 1])
        #expect(scene.textRim(at: Self.day) == 1)
    }

    /// A value a closure reads and a test changes.
    final class Box<T> {
        var value: T
        init(_ value: T) { self.value = value }
    }

    @Test func paletteStepRedrawsPlates() throws {
        let sun = Palette(stops: [
            PaletteStop(elevation: -10, colors: ["#204060"]), PaletteStop(elevation: 10, colors: ["#a0c0e0"]),
        ])
        let elevation = Box(0.0)
        let scene = try scene(
            Self.doc(
                plates: ["wall": Self.board([Shape(geometry: .box(x: 20, y: 20, w: 40, h: 30), ink: 1)], palette: "sun")],
                palettes: ["sun": sun], plateItems: [LayerItem(id: "wall", plate: "wall", anchor: Self.boardAnchor)])
        ) { $0.sun.elevation = elevation.value }
        var revisions = LayerRevisions(count: scene.layers.count)
        let first = scene.revision(layer: Self.plates, frame: Self.frame(0))
        revisions.didDraw([Self.plates], revisions: [first])
        // A hundredth of a degree moves no colour a whole step: the layer is skipped.
        elevation.value = 0.01
        let same = scene.revision(layer: Self.plates, frame: Self.frame(1.0 / 24))
        #expect(same == first)
        #expect(revisions.toDraw(due: [Self.plates], revisions: [same]).isEmpty)
        // A degree moves every channel by about 6 steps: it is redrawn, in the new colour.
        elevation.value = 1
        let stepped = scene.revision(layer: Self.plates, frame: Self.frame(2.0 / 24))
        #expect(stepped != first)
        #expect(revisions.toDraw(due: [Self.plates], revisions: [stepped]) == [Self.plates])
        let image = render(scene, layer: Self.plates, at: 2.0 / 24)
        #expect(Self.rgb(image, 40, 35) == [0x66, 0x86, 0xa6])
    }

    /// R16: while the scene stands still he stays where he stood, and when it moves again he walks on from
    /// there, never more than one of his pixels from one drawn frame to the next.
    @Test func manStandsStillWhileTheSceneIs() throws {
        let scene = try scene(Self.walkDoc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var placements: [ManPlacement] = []
        func draw(_ t: Double, still: Bool = false, signals: SceneSignals? = nil) throws {
            _ = scene.revision(layer: Self.man, frame: Self.frame(t, signals: signals ?? asking, still: still))
            placements.append(try #require(scene.directorOutput(view: 1)).man)
        }
        try draw(0, signals: SceneSignals())
        for tick in 1...24 { try draw(Double(tick) / 24) }
        let stood = placements.last!
        for minute in 1...3 { try draw(1 + 60 * Double(minute), still: true) }
        for tick in 1...48 { try draw(181 + Double(tick) / 24) }

        #expect(stood.x != 90 && stood.x != 20, "x \(stood.x): on his way home when the scene stood still")
        for still in placements[25..<28] { #expect(still.x == stood.x && still.feetRow == stood.feetRow) }
        for (a, b) in zip(placements, placements.dropFirst()) {
            #expect(max(abs(a.x - b.x), abs(a.feetRow - b.feetRow)) <= 2, "\(a) then \(b)")
        }
        #expect(placements.last!.x < stood.x, "he walks on after the stillness")
    }

    /// The director stands still by the frame's `directorStill`, never by the `still` of whichever layer is asked
    /// first: in the alarm a still-drawn layer asked before the man (a tick on the minute where he is not due)
    /// still walks him, and a still frame holds him whoever asks.
    @Test func theDirectorStandsStillByTheFrameNotTheLayer() throws {
        let scene = try scene(Self.walkDoc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        func frame(_ t: Double, still: Bool, directorStill: Bool) -> SceneFrame {
            SceneFrame(
                width: Self.width, height: Self.height, time: t, date: Self.day, still: still, light: false, view: 1,
                signals: t == 0 ? SceneSignals() : asking, directorStill: directorStill)
        }
        _ = scene.revision(layer: Self.man, frame: frame(0, still: false, directorStill: false))
        for tick in 1...24 { _ = scene.revision(layer: Self.man, frame: frame(Double(tick) / 24, still: false, directorStill: false)) }
        let walking = try #require(scene.directorOutput(view: 1)).man
        // The alarm: the plates are drawn still and asked first, and he walks on.
        for tick in 25...48 {
            let t = Double(tick) / 24
            _ = scene.revision(layer: Self.plates, frame: frame(t, still: true, directorStill: false))
            _ = scene.revision(layer: Self.man, frame: frame(t, still: false, directorStill: false))
        }
        let walked = try #require(scene.directorOutput(view: 1)).man
        #expect(walked.x != walking.x, "he walks while the alarm draws the rest still")
        // A still frame holds him, even when the man's layer is drawn with a moving one.
        for tick in 49...72 {
            _ = scene.revision(layer: Self.man, frame: frame(Double(tick) / 24, still: false, directorStill: true))
        }
        let held = try #require(scene.directorOutput(view: 1)).man
        #expect(held.x == walked.x && held.feetRow == walked.feetRow)
        // By default the director stands still as the frame does.
        #expect(frame(0, still: true, directorStill: true).directorStill)
        #expect(SceneFrame(width: 1, height: 1, time: 0, date: Self.day, still: true, light: false).directorStill)
        #expect(!SceneFrame(width: 1, height: 1, time: 0, date: Self.day, still: false, light: false).directorStill)
    }

    /// A content that keeps the text's edge of every frame it is given: an offscreen render draws each layer
    /// without asking for its revision, so the draw keeps it, and a revision asked by anyone else would too.
    final class EdgeProbe: SceneContent {
        let layers = [
            SceneLayerSpec(name: "fine", cadence: .everyTicks(1), coarsens: false),
            SceneLayerSpec(name: "coarse", cadence: .everyTicks(1), coarsens: true),
        ]
        var edges: [Int: Double?] = [:]
        func prepare(_ renderer: SceneRenderer) throws {}
        func encode(layer: Int, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
            edges[layer] = frame.textRight
        }
        func textRim(at date: Date) -> Double { 0 }
        func revision(layer: Int, frame: SceneFrame) -> Int? {
            edges[layer] = frame.textRight
            return nil
        }
    }

    /// The text's right edge goes with the frame to every layer drawn offscreen, in points on a coarse layer too.
    @Test func theFrameCarriesTheTextsEdgeOffscreen() throws {
        func edges(_ textRight: Double?) -> [Int: Double?] {
            let probe = EdgeProbe()
            let frame = SceneFrame(
                width: Self.width, height: Self.height, time: 0, date: Self.day, still: false, light: false, view: 1,
                textRight: textRight)
            _ = OffscreenRender.render(
                probe, renderer: renderer, width: Self.width, height: Self.height, frame: { _ in frame }, coarse: true)
            return probe.edges
        }
        #expect(edges(300) == [0: 300, 1: 300])
        #expect(edges(nil) == [0: nil, 1: nil])
        #expect(Self.frame(0).textRight == nil)
    }

    /// The view's lantern, which the alarm watches for the layers that read it (Lighthouse's sea): it changes on the tick
    /// the director's light or its sweeping changes, and on no other.
    @Test func theLanternChangesWhenTheDirectorsLightDoes() throws {
        let scene = try scene(Self.walkDoc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        var last: (light: AlarmLight, sweeps: Bool, key: Int?)?
        var changes = 0
        for k in 0...(30 * 24) {
            let t = Double(k) / 24
            _ = scene.revision(layer: Self.man, frame: Self.frame(t, signals: t >= 2 && t < 20 ? asking : SceneSignals()))
            let output = try #require(scene.directorOutput(view: 1))
            let key = scene.lantern(view: 1)
            #expect(key != nil)
            if let last {
                let lightChanged = last.light != output.light || last.sweeps != output.lightSweeps
                #expect((key != last.key) == lightChanged, "at \(t) s: light \(last.light) → \(output.light)")
                if lightChanged { changes += 1 }
            }
            last = (output.light, output.lightSweeps, key)
        }
        #expect(changes >= 2, "lit and put out")
        #expect(scene.lantern(view: 9) == nil)
    }

    /// A fire's own smoke that names the lantern makes its layer follow the man, as the fire's own atoms do.
    @Test func aFiresSmokeThatNamesTheLanternFollowsTheMan() {
        let alarm = AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam")
        func fire(_ params: FireParams) -> LayerDoc {
            LayerDoc(name: "fire", kind: .fire, cadence: 1, params: .fire(params))
        }
        let lit = StateCondition(all: ["lit"])
        #expect(DocScene.followsMan(fire(FireParams(smoke: SmokeParams(when: lit))), alarm: alarm, scripted: []))
        #expect(DocScene.followsMan(fire(FireParams(when: lit)), alarm: alarm, scripted: []))
        #expect(!DocScene.followsMan(fire(FireParams(smoke: SmokeParams())), alarm: alarm, scripted: []))
        let sea = LayerDoc(name: "sea", kind: .sea, cadence: 1, params: .sea(SeaParams(lights: ["lens"])))
        #expect(!DocScene.followsMan(sea, alarm: alarm, scripted: []))
        #expect(DocScene.readsLantern(sea))
        #expect(!DocScene.readsLantern(LayerDoc(name: "sea", kind: .sea, cadence: 1, params: .sea(SeaParams()))))
    }

    /// A window that changes size keeps him as far as he was from the place he runs to: home, anchored from the
    /// left, stays where it is while the far end moves with the right edge, so he does not move with it.
    @Test func resizeKeepsTheManOnHisEdge() throws {
        let doc = Self.doc(
            places: ["far": Anchor(x: 70, y: 6, fromRight: true)], paths: [PathEdge(from: "home", to: "far", kind: .walk)],
            routine: [RoutineEntry(name: "out", when: StateCondition(all: ["always"]), place: "far", pose: .look)])
        let scene = try scene(doc)
        var asking = SceneSignals()
        asking.waiting = .asking
        asking.waitingSince = Self.day
        _ = scene.revision(layer: Self.man, frame: Self.frame(0))
        for tick in 1...24 { _ = scene.revision(layer: Self.man, frame: Self.frame(Double(tick) / 24, signals: asking)) }
        let before = try #require(scene.directorOutput(view: 1)).man
        func ends(width: Int) throws -> (home: Int, far: Int) {
            let graph = PlaceGraph(
                doc: try Self.validated(doc), width: width, height: Self.height, horizonRow: Self.horizonRow)
            return (try #require(graph.point("home")).x, try #require(graph.point("far")).x)
        }
        let narrow = try ends(width: Self.width), wide = try ends(width: 240)
        let fraction = Double(before.x - narrow.far) / Double(narrow.home - narrow.far)
        #expect(fraction > 0.2 && fraction < 0.8, "fraction \(fraction)")

        _ = scene.revision(layer: Self.man, frame: Self.frame(25.0 / 24, signals: asking, width: 240))
        let after = try #require(scene.directorOutput(view: 1)).man
        #expect(wide.far != narrow.far && wide.home == narrow.home)
        // As far from home as before, but for the one step of the tick.
        #expect(abs((after.x - wide.home) - (before.x - narrow.home)) <= 1, "x \(before.x) to \(after.x)")
        #expect(after.x % SceneGrid.manScale == 0)
    }

    /// The garden's line in the layer's pixels: its left end, how far it is to the right end, and how many rows
    /// the right end stands above the left; none for a theme that names no garden.
    @Test func theGardenLineIsItsEndsInTheLayer() throws {
        var doc = Self.doc(places: [
            "gardenLeft": Anchor(x: 90, y: 4, fromRight: true), "gardenRight": Anchor(x: 40, y: 7, fromRight: true),
        ])
        #expect(try scene(doc).gardenLine(width: Self.width, horizonRow: Self.horizonRow) == nil)
        doc.spots = Spots(tea: "home")
        #expect(try scene(doc).gardenLine(width: Self.width, horizonRow: Self.horizonRow) == nil)
        doc.spots = Spots(garden: ["gardenLeft", "gardenRight"])
        let scene = try scene(doc)
        // 160 wide: the left end 90 from the right edge is column 70, four rows over the horizon's row 70.
        let line = try #require(scene.gardenLine(width: Self.width, horizonRow: Self.horizonRow))
        #expect(line == (x: 70, row: 66, length: 50, rise: 3))
        let wide = try #require(scene.gardenLine(width: 400, horizonRow: 200))
        #expect(wide == (x: 310, row: 196, length: 50, rise: 3))
    }

    @Test func smallAndHugeWindowsRender() throws {
        let doc = Self.doc(
            plates: ["rock": Plate(palette: "p", width: 20, height: 10, shapes: [Shape(geometry: .box(x: 0, y: 0, w: 20, h: 10), ink: 1)])],
            sprites: ["dot": Self.book(frames: [Self.disc()])],
            plateItems: [LayerItem(id: "rock", plate: "rock", anchor: Anchor(x: 30, y: 20, fromRight: true))],
            spriteItems: [LayerItem(id: "dot", sprite: "dot", at: "home")])
        for (width, height) in [(320, 200), (3008, 1692)] {
            let scene = try scene(doc)
            let frame = { (_: Int) in Self.frame(0, width: width, height: height) }
            let all = OffscreenRender.render(
                scene, renderer: renderer, width: width, height: height, frame: frame)
            #expect(all.width == width && all.height == height && all.pixels.count == width * height * 4)
            let row = DocScene.horizonRow(height: height, horizon: 0.3) - 20
            #expect(Self.rgb(all, width - 30 + 10, row + 5) == [255, 0, 0], "\(width) × \(height)")
            #expect(Self.alpha(all, width - 30 + 10, row + 5) == 255)
            let man = OffscreenRender.render(
                scene, renderer: renderer, width: width, height: height, frame: frame, layers: [Self.man])
            let placement = try #require(scene.directorOutput(view: 1)).man
            let draws = scene.figureDraws(frame: Self.frame(0, width: width, height: height))
            let draw = try #require(draws.first)
            #expect(
                man == Self.expectedMan(
                    placement, draw: draw, klump: draws.dropFirst().first, width: width, height: height),
                "\(width) × \(height)")
        }
    }

    @Test func brokenDocIsAnError() throws {
        let broken = Self.doc(plateItems: [LayerItem(id: "ghost", plate: "nothing", anchor: Anchor(x: 0, y: 0))])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("broken-\(UUID().uuidString).scene.json")
        try JSONEncoder().encode(broken).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            _ = try DocScene.load(url, world: { WorldInputs() })
            Issue.record("a broken doc loaded")
        } catch {
            #expect("\(error)".contains("layers[1].items[0].plate"), "\(error)")
        }

        let valid = FileManager.default.temporaryDirectory.appendingPathComponent("valid-\(UUID().uuidString).scene.json")
        try JSONEncoder().encode(Self.doc()).write(to: valid)
        defer { try? FileManager.default.removeItem(at: valid) }
        #expect(try DocScene.load(valid, world: { WorldInputs() }).layers.count == 5)
    }

    // MARK: The klump through his cap's top

    /// The scene pixels of the klump a draw lights: its sprite's lit pixels, turned as it faces, inside the clip.
    static func klumpLit(_ draw: FigureDraw) -> Set<SIMD2<Int32>> {
        var lit: Set<SIMD2<Int32>> = []
        let rect = draw.spriteRect, sprite = draw.sprite
        for row in 0..<sprite.height {
            for column in 0..<sprite.width where sprite.pixels[row * sprite.width + column] != 0 {
                let x = rect.x + (draw.mirrored ? sprite.width - 1 - column : column), y = rect.y + row
                if let clip = draw.clip,
                    !(x >= clip.x && x < clip.x + clip.width && y >= clip.y && y < clip.y + clip.height)
                { continue }
                lit.insert(SIMD2(Int32(x), Int32(y)))
            }
        }
        return lit
    }

    /// The draw of a klump at rest on or in a cap whose top row is 40, at a depth.
    func capKlumpDraw(_ scene: DocScene, depth: Int, cut: Int?, way: WayState? = nil) throws -> FigureDraw {
        let klump = KlumpPlacement(
            x: 104, feetRow: 40, pose: .rest, frame: 0, hidden: depth == Klump.sunk, facingRight: true, way: way,
            depth: depth, cut: cut)
        let drawn = try #require(scene.klumpDraw(klump))
        return try #require(scene.klumpFigureDraw(drawn, moment: scene.moment(for: Self.frame(0))))
    }

    /// Seated on his cap the cut takes no pixel from it: it is drawn as it was before it could sink.
    @Test func onTheCapTheKlumpIsDrawnAsBefore() throws {
        let scene = try scene(Self.doc())
        let cut = try capKlumpDraw(scene, depth: 0, cut: 41), whole = try capKlumpDraw(scene, depth: 0, cut: nil)
        #expect(whole.clip == nil)
        #expect(Self.klumpLit(cut) == Self.klumpLit(whole))
        #expect(!Self.klumpLit(whole).isEmpty)
        #expect(cut.spriteRect == whole.spriteRect && cut.box == whole.box && cut.sprite == whole.sprite)
    }

    /// Sinking, what is lit of it is what was lit a step before moved down and cut: at most two rows fewer a
    /// tick, none under the cut, and at full depth none at all.
    @Test func sinkingItShowsAtMostTwoRowsFewerATick() throws {
        let scene = try scene(Self.doc())
        func rows(_ lit: Set<SIMD2<Int32>>) -> Set<Int32> { Set(lit.map(\.y)) }
        var before = Self.klumpLit(try capKlumpDraw(scene, depth: 0, cut: 41))
        var revisions: Set<KlumpDraw> = []
        for depth in stride(from: 2, through: Klump.sunk, by: Klump.sinkStep) {
            let placed = KlumpPlacement(
                x: 104, feetRow: 40, pose: .rest, frame: 0, hidden: false, facingRight: true, depth: depth, cut: 41)
            let drawn = try #require(scene.klumpDraw(placed))
            revisions.insert(drawn)
            let draw = try #require(scene.klumpFigureDraw(drawn, moment: scene.moment(for: Self.frame(0))))
            let lit = Self.klumpLit(draw)
            #expect(lit.allSatisfy { $0.y <= 41 }, "depth \(depth)")
            let moved = Set(before.map { SIMD2($0.x, $0.y + 2) }.filter { $0.y <= 41 })
            #expect(lit == moved, "depth \(depth)")
            #expect(rows(before).count - rows(lit).count <= 2, "depth \(depth)")
            #expect(lit.isEmpty == (depth == Klump.sunk), "depth \(depth)")
            before = lit
        }
        // Every tick of the glide is a draw of its own, so the layer's revision moves with it.
        #expect(revisions.count == Klump.sunk / Klump.sinkStep)
        // Hidden, it is not drawn at all.
        let hidden = KlumpPlacement(
            x: 104, feetRow: 40, pose: .rest, frame: 0, hidden: true, facingRight: true, depth: Klump.sunk, cut: 41)
        #expect(scene.klumpDraw(hidden) == nil)
    }

    /// On a way it is seen through his clip and the cap's cut both.
    @Test func onAWayItIsSeenThroughBothClips() throws {
        let scene = try scene(Self.doc())
        // His clip ends at row 34, above the cut, and at column 110, inside the klump's box.
        let way = WayState(
            clip: SceneBox(x: 0, y: 0, width: 110, height: 35), extent: SceneBox(x: 88, y: 9, width: 47, height: 53),
            place: "home")
        for depth in [0, 4, 10] {
            let draw = try capKlumpDraw(scene, depth: depth, cut: 41, way: way)
            #expect(draw.box == way.extent)
            let lit = Self.klumpLit(draw)
            #expect(!lit.isEmpty || depth == 10, "depth \(depth)")
            #expect(lit.allSatisfy { $0.x < 110 && $0.y < 35 && $0.y <= 41 }, "depth \(depth)")
            var unclipped = try capKlumpDraw(scene, depth: depth, cut: 41)
            unclipped.clip = nil
            #expect(lit == Self.klumpLit(unclipped).filter { $0.x < 110 && $0.y < 35 && $0.y >= 24 }, "depth \(depth)")
        }
        // His clip reaching under the cut, the cut still holds; and its sprite is the seated one moved down.
        let tall = WayState(
            clip: SceneBox(x: 0, y: 0, width: 110, height: 100), extent: way.extent, place: "home")
        let seated = Self.klumpLit(try capKlumpDraw(scene, depth: 0, cut: nil))
        let sunk = Self.klumpLit(try capKlumpDraw(scene, depth: 4, cut: 41, way: tall))
        #expect(sunk == Set(seated.map { SIMD2($0.x, $0.y + 4) }.filter { $0.x < 110 && $0.y <= 41 }))
        #expect(!sunk.isEmpty)
        // A way's clip that lies wholly outside the cut leaves nothing.
        let far = WayState(
            clip: SceneBox(x: 0, y: 60, width: 300, height: 40), extent: way.extent, place: "home")
        #expect(Self.klumpLit(try capKlumpDraw(scene, depth: 4, cut: 41, way: far)).isEmpty)
    }
}
