import Testing
import Foundation
import Metal
import simd
import CozyCore
@testable import SceneEngine

/// The lights layer: a soft gaussian light a place, added to what lies under it with alpha 0. Each test renders a
/// small doc's lights layer offscreen at 200 × 120 scene pixels, by day, unless it says otherwise.
@Suite struct LightsShaderTests {
    static let width = 200, height = 120
    /// 0.3 of the height from the bottom: row 120 − 36.
    static let horizonRow = 84
    static let man = 0, lights = 1, beam = 2
    static let date = Date(timeIntervalSince1970: 1_792_400_000)
    /// (100, 60) in the layer: 24 above the horizon.
    static let lamp = Anchor(x: 100, y: 24)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    static func doc(_ lights: [LightSpot], places: [String: Anchor] = [:]) -> SceneDoc {
        SceneDoc(
            name: "lights", title: "Lights", author: "cozydev", version: "1", license: "MIT", horizon: 0.3,
            rim: [RimStop(elevation: 0, alpha: 0.5)], palettes: [:],
            places: ["lamp": lamp, "home": Anchor(x: 20, y: 0)].merging(places) { $1 },
            alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "man", kind: .man, cadence: 1),
                LayerDoc(name: "lights", kind: .lights, cadence: 1, params: .lights(LightsParams(lights: lights))),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
            ])
    }

    static func white(
        at place: String = "lamp", radius: Double = 20, strength: Double = 0.5, breath: Breath? = nil,
        when: StateCondition? = nil
    ) -> LightSpot {
        LightSpot(at: place, color: "#ffffff", radius: radius, strength: strength, breath: breath, when: when)
    }

    func scene(_ doc: SceneDoc) throws -> DocScene {
        let scene = DocScene(doc: try DocSceneTests.validated(doc), world: { WorldInputs() }, pinnedDate: { Self.date })
        scene.adjustWorld = { $0.nightness = 0 }
        try scene.prepare(renderer)
        return scene
    }

    static func frame(
        _ t: TimeInterval, width: Int = width, height: Int = height, still: Bool = false, view: Int = 1
    ) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: t, date: date, still: still, light: false, view: view,
            signals: SceneSignals())
    }

    func render(_ scene: DocScene, layers: [Int] = [Self.lights], at t: TimeInterval = 10, coarse: Bool = false)
        -> RGBAImage
    {
        OffscreenRender.render(
            scene, renderer: renderer, width: Self.width, height: Self.height, frame: { _ in Self.frame(t) },
            layers: layers, coarse: coarse)
    }

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> SIMD4<Int> {
        let i = (y * image.width + x) * 4
        return SIMD4(Int(image.pixels[i]), Int(image.pixels[i + 1]), Int(image.pixels[i + 2]), Int(image.pixels[i + 3]))
    }

    static func slots(_ draw: EngineDraw) -> [LightSlot] {
        if case .lights(let slots) = draw { return slots }
        return []
    }

    // MARK: Layout

    @Test func theSlotMatchesTheShadersLayout() throws {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = renderer.library.makeFunction(name: "scene_lights_vertex")
        descriptor.fragmentFunction = renderer.library.makeFunction(name: "scene_lights_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor, options: [.bufferTypeInfo])
        let bindings = try #require(reflection).fragmentBindings
        let found = bindings.first { $0.index == 2 && $0.type == .buffer } as? MTLBufferBinding
        let binding = try #require(found, "scene_lights_fragment buffer 2")
        #expect(binding.bufferPointerType?.dataSize == MemoryLayout<LightSlot>.stride)
        let type = try #require(binding.bufferPointerType?.elementStructType())
        let offsets = [
            "at": MemoryLayout<LightSlot>.offset(of: \.at), "color": MemoryLayout<LightSlot>.offset(of: \.color),
            "box": MemoryLayout<LightSlot>.offset(of: \.box),
        ]
        #expect(Set(type.members.map(\.name)) == Set(offsets.keys))
        for member in type.members { #expect(offsets[member.name] == member.offset, "LightSlot.\(member.name)") }
    }

    // MARK: How a light falls

    @Test func aLightIsBrightestAtItsPlaceAndFallsToASeventhAtItsRadius() throws {
        let image = render(try scene(Self.doc([Self.white()])))
        let middle = Self.pixel(image, 100, 60)
        for c in 0..<3 { #expect((126...128).contains(middle[c]), "middle \(middle)") }
        let out = Self.pixel(image, 120, 60)
        for c in 0..<3 { #expect((14...18).contains(out[c]), "20 out \(out)") }
        #expect(Self.pixel(image, 140, 60) == .zero)
        var alpha = 0
        for i in stride(from: 3, to: image.pixels.count, by: 4) where image.pixels[i] != 0 { alpha += 1 }
        #expect(alpha == 0)
    }

    @Test func twoLightsOnOneSpotAdd() throws {
        let image = render(try scene(Self.doc([Self.white(strength: 0.2), Self.white(strength: 0.2)])))
        let spot = Self.pixel(image, 100, 60)
        for c in 0..<3 { #expect((100...102).contains(spot[c]), "\(spot)") }
        #expect(spot.w == 0)
    }

    @Test func sixteenLightsOnOneSpotHoldAtWhite() throws {
        let image = render(try scene(Self.doc(Array(repeating: Self.white(strength: 0.6), count: 16))))
        for y in 50...70 {
            for x in 90...110 {
                #expect(Self.pixel(image, x, y) == SIMD4(255, 255, 255, 0), "(\(x), \(y))")
            }
        }
    }

    // MARK: Which lights draw

    @Test func aLightWhoseAtomsDoNotHoldIsNotDrawn() throws {
        let scene = try scene(Self.doc([Self.white(when: StateCondition(all: ["dark"]))]))
        #expect(scene.engineDraw(layer: Self.lights, frame: Self.frame(10)) == .nothing)
        #expect(scene.drawsNothing(layer: Self.lights, frame: Self.frame(10)))
    }

    @Test func aLightOutsideTheLayerIsLeftOut() throws {
        let far = ["far": Anchor(x: 700, y: 24)]
        let alone = try scene(Self.doc([Self.white(at: "far")], places: far))
        #expect(alone.engineDraw(layer: Self.lights, frame: Self.frame(10)) == .nothing)
        #expect(alone.drawsNothing(layer: Self.lights, frame: Self.frame(10)))
        let both = try scene(Self.doc([Self.white(at: "far"), Self.white()], places: far))
        let slots = Self.slots(both.engineDraw(layer: Self.lights, frame: Self.frame(10)))
        #expect(slots.count == 1)
        #expect(slots.first?.at.x == 100)
    }

    // MARK: The breath

    @Test func aBreathChangesTheSlotOnlyWhenAByteChanges() throws {
        let scene = try scene(Self.doc([Self.white(strength: 0.1, breath: Breath(seconds: 600, depth: 0.1))]))
        func hash(_ t: TimeInterval) -> Int { scene.engineDraw(layer: Self.lights, frame: Self.frame(t)).hashValue }
        #expect(hash(0) == hash(0.05))
        #expect(hash(0) != hash(150))
    }

    @Test func aStillFrameHoldsTheBreathsMiddle() throws {
        let spot = Self.white(strength: 0.4, breath: Breath(seconds: 20, depth: 0.5, late: 0.3))
        let scene = try scene(Self.doc([spot]))
        let level = Float((spot.stillLevel * 255).rounded() / 255)
        for t in [0.0, 7, 123.4] {
            let slots = Self.slots(scene.engineDraw(layer: Self.lights, frame: Self.frame(t, still: true)))
            #expect(slots.count == 1)
            #expect(slots.first?.color == SIMD4(level, level, level, 0), "at \(t)")
        }
    }

    @Test func aCoarseLayerKeepsTheLightsSize() throws {
        let scene = try scene(Self.doc([Self.white()]))
        let fine = render(scene)
        let coarse = render(scene, coarse: true)
        // On the 2-pt grid the image's (120, 60) is the coarse pixel whose middle is (121, 61): 21.02 out.
        for (x, y) in [(100, 60), (120, 60)] {
            let middle = SIMD2(Double(x / 2 * 2 + 1), Double(y / 2 * 2 + 1))
            let d = simd_distance(middle, SIMD2(100, 60))
            let expected = 128 * exp(-d * d / 200)
            let p = Self.pixel(coarse, x, y)
            for c in 0..<3 { #expect(abs(Double(p[c]) - expected) <= 1.5, "(\(x), \(y)): \(p), \(expected)") }
        }
        let a = Self.pixel(fine, 120, 60), b = Self.pixel(coarse, 120, 60)
        #expect(abs(a.x - b.x) <= 3, "fine \(a), coarse \(b)")
    }

    // MARK: Where it draws

    @Test func theLayersBoxIsItsLightsBoxesTogether() throws {
        let scene = try scene(
            Self.doc([Self.white(), Self.white(at: "small", radius: 10)], places: ["small": Anchor(x: 40, y: 54)]))
        let frame = Self.frame(10)
        let slots = Self.slots(scene.engineDraw(layer: Self.lights, frame: frame))
        #expect(slots.map(\.box) == [SIMD4(66, 26, 134, 94), SIMD4(23, 13, 57, 47)])
        #expect(scene.box(layer: Self.lights, frame: frame) == LayerBox(x0: 23, y0: 13, x1: 134, y1: 94))
    }

    @Test func aLightThatAsksWhereHeStandsFollowsTheMan() throws {
        let asks = DocScene(
            doc: try DocSceneTests.validated(
                Self.doc([Self.white(when: StateCondition(all: ["at:door"]))], places: ["door": Anchor(x: 60, y: 0)])),
            world: { WorldInputs() })
        #expect(asks.layers[Self.lights].followsMan)
        let steady = DocScene(doc: try DocSceneTests.validated(Self.doc([Self.white()])), world: { WorldInputs() })
        #expect(!steady.layers[Self.lights].followsMan)
    }

    @Test func aLightsLayerOverTheManLightensHim() throws {
        let scene = try scene(Self.doc([Self.white(at: "home", radius: 64, strength: 0.6)]))
        _ = scene.revision(layer: Self.man, frame: Self.frame(10))
        let draw = try #require(scene.figureDraws(frame: Self.frame(10)).first)
        let alone = render(scene, layers: [Self.man])
        let lit = render(scene, layers: [Self.man, Self.lights])
        var lighter = 0
        for y in max(draw.box.y, 0)..<min(draw.box.y + draw.box.height, Self.height) {
            for x in max(draw.box.x, 0)..<min(draw.box.x + draw.box.width, Self.width) {
                let a = Self.pixel(alone, x, y), b = Self.pixel(lit, x, y)
                guard a.w == 255 else { continue }
                #expect(b.x >= a.x && b.y >= a.y && b.z >= a.z, "(\(x), \(y)): \(a) → \(b)")
                if b.x + b.y + b.z > a.x + a.y + a.z { lighter += 1 }
            }
        }
        #expect(lighter > 20, "\(lighter) of his pixels lighter")
    }

    // MARK: The fade

    /// Whether the world is dark, which a test turns at a tick of its own: each new tick makes the world again.
    final class Night {
        var dark = false
    }

    /// A scene whose world is dark while `night` says, with one white light of strength 0.5 that wants the dark.
    func fading(_ night: Night, fade: Double? = 4) throws -> DocScene {
        let spot = Self.white(when: StateCondition(all: ["dark"]))
        var doc = Self.doc([spot])
        doc.layers[Self.lights].params = .lights(LightsParams(lights: [spot], fade: fade))
        let scene = try scene(doc)
        scene.adjustWorld = { $0.nightness = night.dark ? 1 : 0 }
        return scene
    }

    /// The light's red channel in 255ths, 0 with no slot.
    func level(_ scene: DocScene, _ frame: SceneFrame) -> Double {
        (Double(Self.slots(scene.engineDraw(layer: Self.lights, frame: frame)).first?.color.x ?? 0) * 255).rounded()
    }

    static let full = 128.0
    static func tick(_ k: Int) -> TimeInterval { Double(k) / Double(FrameSchedule.ticksPerSecond) }

    @Test func aLightRisesOverItsFadeWhenItsConditionComes() throws {
        let night = Night()
        let scene = try fading(night)
        let tps = FrameSchedule.ticksPerSecond
        for k in (9 * tps)..<(10 * tps) { #expect(level(scene, Self.frame(Self.tick(k))) == 0) }
        night.dark = true
        var last = level(scene, Self.frame(10))
        #expect(last == 0, "no slot at second 10")
        var between = 0
        for k in (10 * tps + 1)...(16 * tps) {
            let now = level(scene, Self.frame(Self.tick(k)))
            #expect(now >= last, "falls at tick \(k)")
            #expect(now - last <= Self.full / 64 + 1, "jumps at tick \(k): \(last) → \(now)")
            if k >= 14 * tps { #expect(now == Self.full, "at tick \(k)") }
            if now > 0 && now < Self.full { between += 1 }
            last = now
        }
        #expect(between > 60)
    }

    @Test func theFirstAskIsSettled() throws {
        let night = Night()
        night.dark = true
        let scene = try fading(night)
        #expect(level(scene, Self.frame(10)) == Self.full)
    }

    @Test func settledLightsTakeNoFade() throws {
        let night = Night()
        let scene = try fading(night)
        scene.lightsSettled = true
        #expect(level(scene, Self.frame(Self.tick(239))) == 0)
        night.dark = true
        #expect(level(scene, Self.frame(10)) == Self.full)
        night.dark = false
        #expect(level(scene, Self.frame(Self.tick(241))) == 0)
    }

    @Test func aSecondAskAtTheSameSecondChangesNothing() throws {
        let night = Night()
        let scene = try fading(night)
        _ = level(scene, Self.frame(9))
        night.dark = true
        for k in 240...288 { _ = level(scene, Self.frame(Self.tick(k))) }
        let frame = Self.frame(Self.tick(289))
        let first = scene.engineDraw(layer: Self.lights, frame: frame)
        let slots = Self.slots(first)
        let red = (Double(slots.first?.color.x ?? 0) * 255).rounded()
        #expect(red > 0 && red < Self.full, "mid-fade \(red)")
        _ = scene.revision(layer: Self.lights, frame: frame)
        _ = scene.box(layer: Self.lights, frame: frame)
        _ = scene.drawsNothing(layer: Self.lights, frame: frame)
        #expect(scene.engineDraw(layer: Self.lights, frame: frame) == first)
    }

    @Test func eachViewFadesByItself() throws {
        let night = Night()
        let scene = try fading(night)
        let alone = try fading(night)
        func both(_ k: Int) -> (Double, Double) {
            (level(scene, Self.frame(Self.tick(k))), level(alone, Self.frame(Self.tick(k))))
        }
        _ = both(216)
        night.dark = true
        for k in 240...263 { _ = both(k) }
        // View 2 asks once, still, in the middle of view 1's fade, at the same tick view 1 asks at.
        let middle = both(264)
        #expect(middle.0 == middle.1 && middle.0 > 0 && middle.0 < Self.full)
        #expect(level(scene, Self.frame(Self.tick(264), still: true, view: 2)) == Self.full)
        let next = both(265)
        #expect(next.0 == next.1 && next.0 < Self.full, "view 1 after view 2: \(next)")
        // View 2's light was whole when it went; by day, a view that kept it would fade it out over seconds.
        scene.viewClosed(2)
        night.dark = false
        #expect(level(scene, Self.frame(Self.tick(288), view: 2)) == 0)
        night.dark = true
        #expect(level(scene, Self.frame(Self.tick(312), view: 3)) == Self.full)
    }

    // MARK: A light on a thing

    /// The alarm's things' layer in `alarmDoc`.
    static let things = 3
    static let day = Date(timeIntervalSince1970: 1_792_400_000)

    /// Task 6's alarm's theme (`DocSceneTests.alarmDoc()`) with `lights` over its things, fade 4: `prep` readied at 0,
    /// lit at 3, `full` shown from 4 to 8 (held on while done), `risen` let go at 8 on `up` or `up2` in turn, a round
    /// every 10 s. Its things are unmarked unless named in `marked`.
    static func alarmDoc(_ lights: [LightSpot], marked: Set<String> = [], beam: BeamParams? = nil) -> SceneDoc {
        let book = Flipbook(palette: "glow", width: 10, height: 10, frames: [DocSceneTests.disc()], fps: 12)
        let light = AlarmPalettes(done: "glowDone", urgent: "glowUrgent")
        func lit(_ id: String) -> AlarmPalettes? { marked.contains(id) ? light : nil }
        var doc = SceneDoc(
            name: "lights", title: "Lights", author: "cozydev", version: "1", license: "MIT", horizon: 0.3,
            rim: [RimStop(elevation: 0, alpha: 0.5)],
            palettes: [
                "glow": Palette(stops: [PaletteStop(elevation: 0, colors: ["#402010"])]),
                "glowDone": Palette(stops: [PaletteStop(elevation: 0, colors: ["#20c040"])]),
                "glowUrgent": Palette(stops: [PaletteStop(elevation: 0, colors: ["#ff2010"])]),
            ],
            sprites: ["prep": book, "full": book, "risen": book],
            places: ["home": Anchor(x: 20, y: 0), "top": Anchor(x: 40, y: 50), "top2": Anchor(x: 80, y: 50)],
            tracks: [
                "up": Track(loop: 600, keys: [TrackKey(t: 0, place: "home"), TrackKey(t: 25, place: "top")]),
                "up2": Track(loop: 600, keys: [TrackKey(t: 0, place: "home"), TrackKey(t: 25, place: "top2")]),
            ],
            routine: [RoutineEntry(name: "always", when: StateCondition(all: ["always"]), place: "home", pose: .stand)],
            alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "man", kind: .man, cadence: 1),
                LayerDoc(name: "lights", kind: .lights, cadence: 1, params: .lights(LightsParams(lights: lights, fade: 4))),
                LayerDoc(name: "beam", kind: .beam, cadence: 1, params: beam.map { .beam($0) }),
                LayerDoc(
                    name: "things", kind: .sprites, cadence: 1,
                    items: [
                        LayerItem(id: "prep", sprite: "prep", at: "home", hidden: true, alarmLight: lit("prep")),
                        LayerItem(id: "full", sprite: "full", at: "home", hidden: true, alarmLight: lit("full")),
                        LayerItem(
                            id: "risen", sprite: "risen", hidden: true, runsItsCourse: true, alarmLight: lit("risen"),
                            tracks: ["up", "up2"]),
                    ]),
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

    /// The light on `full` of the brief: 8 and 10 into its box, white, radius 12, strength 0.4.
    static func onFull(x: Int? = 8, y: Int? = 10, color: String? = "#ffffff") -> LightSpot {
        LightSpot(color: color, radius: 12, strength: 0.4, on: "full", x: x, y: y)
    }

    /// The scene of an alarm's doc, its day's clock running with the scene's, so a wait ages as it does in the app.
    func alarmScene(_ doc: SceneDoc) throws -> DocScene {
        let scene = DocScene(doc: try DocSceneTests.validated(doc), world: { WorldInputs() })
        scene.adjustWorld = { $0.nightness = 0 }
        try scene.prepare(renderer)
        return scene
    }

    /// A question asked at 0, or done with `.done`.
    static func waiting(_ w: SceneSignals.Waiting) -> SceneSignals {
        var signals = SceneSignals()
        signals.waiting = w
        signals.waitingSince = day
        return signals
    }

    static func alarmFrame(_ t: Double, _ signals: SceneSignals, coarse: Bool = false) -> SceneFrame {
        SceneFrame(
            width: coarse ? width / 2 : width, height: coarse ? height / 2 : height, time: t,
            date: day.addingTimeInterval(t), still: false, light: false, view: 1, signals: signals, coarse: coarse)
    }

    /// The lights layer walked a tick at a time from 0 to `end` with `signals`, and its slots at `end`.
    func walk(_ scene: DocScene, to end: Double, _ signals: SceneSignals) -> EngineDraw {
        var draw = EngineDraw.nothing
        for tick in 0...Int((end * 24).rounded()) {
            draw = scene.engineDraw(layer: Self.lights, frame: Self.alarmFrame(Double(tick) / 24, signals))
        }
        return draw
    }

    /// `full`'s light stands where `full` is drawn: 8 and 10 into its box, its box's middle without them, and the same
    /// scene point on a coarse layer, whose slots are in scene pixels.
    @Test func aLightOnAThingStandsWhereTheThingIsDrawn() throws {
        let asked = Self.waiting(.asking)
        let scene = try alarmScene(Self.alarmDoc([Self.onFull()]))
        scene.lightsSettled = true
        let slots = Self.slots(walk(scene, to: 5, asked))
        let draw = try #require(scene.draws(layer: Self.things, frame: Self.alarmFrame(5, asked)).first { $0.item == "full" })
        #expect(slots.count == 1, "\(slots)")
        #expect(slots.first?.at.x == Float(draw.x + 8) && slots.first?.at.y == Float(draw.y + 10), "\(slots) on \(draw)")
        let coarse = Self.slots(scene.engineDraw(layer: Self.lights, frame: Self.alarmFrame(5, asked, coarse: true)))
        #expect(coarse.map(\.at) == slots.map(\.at), "coarse \(coarse)")

        let middled = try alarmScene(Self.alarmDoc([Self.onFull(x: nil, y: nil)]))
        middled.lightsSettled = true
        let middle = Self.slots(walk(middled, to: 5, asked))
        #expect(middle.first?.at.x == Float(draw.x + 5) && middle.first?.at.y == Float(draw.y + 5), "\(middle)")
    }

    /// Once the round lets `full` go at 8 s, its light goes with it.
    @Test func aLightOnAThingGoesOutWithIt() throws {
        let scene = try alarmScene(Self.alarmDoc([Self.onFull()]))
        scene.lightsSettled = true
        #expect(walk(scene, to: 9, Self.waiting(.asking)) == .nothing)
    }

    /// Done, `full` stands from 4 s on; its light comes up over the layer's fade from then, part of the way 2 s in
    /// and whole from 8 s.
    @Test func aLightOnAThingComesUpOverTheFade() throws {
        let done = Self.waiting(.done)
        let scene = try alarmScene(Self.alarmDoc([Self.onFull()]))
        let whole = Float((0.4 * 255).rounded() / 255)
        let middle = try #require(Self.slots(walk(scene, to: 6, done)).first)
        #expect(middle.color.x > 0.3 * whole && middle.color.x < 0.7 * whole, "\(middle.color) of \(whole)")
        for tick in (6 * 24 + 1)...(10 * 24) {
            let t = Double(tick) / 24
            let slot = Self.slots(scene.engineDraw(layer: Self.lights, frame: Self.alarmFrame(t, done))).first
            if t >= 8 { #expect(slot?.color.x == whole, "at \(t): \(String(describing: slot))") }
        }
    }

    /// A light on a thing aloft is whole on the thing's first frame and falls linearly to `end` of itself over the
    /// course: one slot for each thing up, the newer whole as it is let go, the older at half its course 0.6 of itself.
    @Test func aLightOnAThingAloftIsWholeAtOnceAndFallsToItsEnd() throws {
        let asked = Self.waiting(.asking)
        let spot = LightSpot(color: "#ffffff", radius: 12, strength: 0.4, on: "risen", end: 0.2)
        let scene = try alarmScene(Self.alarmDoc([spot]))
        let whole = Float((0.4 * 255).rounded() / 255)
        var newer: LightSlot?
        for tick in 0...(19 * 24) {
            let slots = Self.slots(scene.engineDraw(layer: Self.lights, frame: Self.alarmFrame(Double(tick) / 24, asked)))
            if slots.count == 2 {
                newer = slots.last
                break
            }
        }
        let first = try #require(newer, "two things up by 19 s")
        #expect(first.color.x == whole, "\(first.color) on its first frame")
        #expect(first.at.z * 2 == 12, "\(first.at)")
        // The first, let go at 8 s on a course of 25 s, is half way at 20.5 s.
        var slots: [LightSlot] = []
        for tick in (19 * 24)...(20 * 24 + 12) {
            slots = Self.slots(scene.engineDraw(layer: Self.lights, frame: Self.alarmFrame(Double(tick) / 24, asked)))
        }
        #expect(slots.count == 2, "\(slots)")
        let half = try #require(slots.first)
        #expect(abs(Double(half.at.z) * 2 - 0.6 * 12) <= 0.5, "radius \(half.at.z * 2)")
        #expect(abs(Double(half.color.x) - 0.6 * Double(whole)) <= 1.0 / 255 + 1e-6, "\(half.color) of \(whole)")
    }

    /// On a thing in the alarm's light the light takes the beam's colours: red while asking, green once done.
    @Test func aLightOnAnAlarmsLightTakesTheBeamsColour() throws {
        let beam = BeamParams(asking: "#ff0000", done: "#00ff00")
        for (waiting, channel) in [(SceneSignals.Waiting.asking, 0), (.done, 1)] {
            let scene = try alarmScene(Self.alarmDoc([Self.onFull(color: nil)], marked: ["full"], beam: beam))
            scene.lightsSettled = true
            let slot = try #require(Self.slots(walk(scene, to: 5, Self.waiting(waiting))).first, "\(waiting)")
            let colour = [slot.color.x, slot.color.y, slot.color.z]
            #expect(colour.indices.allSatisfy { ($0 == channel) == (colour[$0] > 0) }, "\(waiting): \(colour)")
        }
    }

    /// A layer of `Caps.lights` lights on `risen`, three up, holds `Caps.lights` slots, and the oldest thing loses
    /// its own first.
    @Test func noMoreSlotsThanALayerHolds() throws {
        let asked = Self.waiting(.asking)
        let spot = LightSpot(color: "#ffffff", radius: 6, strength: 0.1, on: "risen")
        let cap = SceneDocReader.Caps.lights
        let scene = try alarmScene(Self.alarmDoc(Array(repeating: spot, count: cap)))
        let slots = Self.slots(walk(scene, to: 28.5, asked))
        let boxes = scene.itemBoxes("risen", frame: Self.alarmFrame(28.5, asked))
        #expect(boxes.count == 3, "\(boxes)")
        let sinces = boxes.map { $0.aloft?.since ?? 0 }
        let oldest = try #require(sinces.indices.min { sinces[$0] < sinces[$1] }.map { boxes[$0] })
        #expect(slots.count == cap, "\(slots.count)")
        let x = Float(oldest.x) + Float(oldest.width) / 2
        let y = Float(oldest.y) + Float(oldest.height) / 2
        let atOldest = slots.filter { $0.at.x == x && $0.at.y == y }
        #expect(atOldest.isEmpty, "\(atOldest.count) slots at the oldest, (\(x), \(y))")
    }

    /// The alarm looks at a lights layer with a light on a thing with each of his frames.
    @Test func aLayerWithALightOnAThingFollowsTheMan() throws {
        let scene = DocScene(doc: try DocSceneTests.validated(Self.alarmDoc([Self.onFull()])), world: { WorldInputs() })
        #expect(scene.layers[Self.lights].followsMan)
    }
}
