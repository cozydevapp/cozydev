import Testing
import Foundation
import Metal
import simd
import CozyCore
@testable import SceneEngine

/// The engine's weather and water: each test renders one layer offscreen at 480 × 300 scene pixels unless it says
/// otherwise, with the world pinned by `adjustWorld` and the window's signals given with the frame.
@Suite struct WeatherShaderTests {
    static let width = 480, height = 300
    /// 0.38 of the height from the bottom, as in SkyShaderTests: row 300 − 114.
    static let horizonRow = 186
    static let sky = 0, clouds = 1, weather = 2, sea = 3, beam = 4, fire = 5, smoke = 6, man = 7
    /// Only in a doc made with `sun: true`.
    static let sun = 8
    static let date = Date(timeIntervalSince1970: 1_792_400_000)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    static func doc(
        fire: FireParams = FireParams(at: "grill"), smoke: SmokeParams = SmokeParams(at: "grill"),
        beam: BeamParams = BeamParams(origin: "lantern"), unit: Double? = nil, sun: Bool = false
    ) -> SceneDoc {
        SceneDoc(
            name: "weather", title: "Weather", author: "cozydev", version: "1", license: "MIT", horizon: 0.38, unit: unit,
            rim: [RimStop(elevation: 0, alpha: 0.5)], palettes: [:],
            places: [
                "keeper": Anchor(x: 80, y: 100, fromRight: true),
                "lantern": Anchor(x: 80, y: 120, fromRight: true),
                "grill": Anchor(x: 200, y: 10),
            ],
            alarm: AlarmSpec(place: "keeper", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "sky", kind: .sky, cadence: 24),
                LayerDoc(name: "clouds", kind: .clouds, cadence: 1),
                LayerDoc(name: "weather", kind: .weather, cadence: 1),
                LayerDoc(name: "sea", kind: .sea, cadence: 1, params: .sea(SeaParams(lights: ["lantern"]))),
                LayerDoc(name: "beam", kind: .beam, cadence: 1, params: .beam(beam)),
                LayerDoc(name: "fire", kind: .fire, cadence: 1, params: .fire(fire)),
                LayerDoc(name: "smoke", kind: .smoke, cadence: 1, params: .smoke(smoke)),
                LayerDoc(name: "man", kind: .man, cadence: 1),
            ] + (sun ? [LayerDoc(name: "sun", kind: .sun, cadence: 24)] : []))
    }

    /// A world pinned as the test says: by day, clear and still unless told otherwise.
    struct Pin {
        var elevation = 40.0
        var isDay = true
        var progress = 0.5
        var nightness = 0.0
        var greyness = 0.0
        var cover = 0.0
        var wind = 2.0
        var precipitation = 0
        var stormAmount = 0.0
        var moonElevation = -20.0
        var moonIllumination = 0.5

        func apply(_ world: inout WorldSnapshot) {
            world.sun = SkyPosition(elevation: elevation, azimuth: 180)
            world.arc = DayArc(isDay: isDay, progress: progress)
            world.nightness = nightness
            world.greyness = greyness
            world.cover = cover
            world.wind = wind
            world.precipitation = precipitation
            world.storm = stormAmount > 0
            world.stormAmount = stormAmount
            world.aurora = 0
            world.moon = MoonState(
                position: SkyPosition(elevation: moonElevation, azimuth: 180), illumination: moonIllumination,
                isWaxing: true)
        }
    }

    func scene(_ pin: Pin, doc: SceneDoc = Self.doc()) throws -> DocScene {
        let data = try JSONEncoder().encode(doc)
        let read = try SceneDocReader.read(data).get()
        let scene = DocScene(doc: read, world: { WorldInputs() }, pinnedDate: { Self.date })
        scene.adjustWorld = { pin.apply(&$0) }
        try scene.prepare(renderer)
        return scene
    }

    static func frame(
        _ t: TimeInterval, width: Int = width, height: Int = height, still: Bool = false, light: Bool = false,
        signals: SceneSignals = SceneSignals(), textRight: Double? = nil
    ) -> SceneFrame {
        SceneFrame(
            width: width, height: height, time: t, date: date, still: still, light: light, view: 1, signals: signals,
            textRight: textRight)
    }

    func render(
        _ scene: DocScene, layer: Int, at t: TimeInterval = 10, width: Int = width, height: Int = height,
        still: Bool = false, light: Bool = false, signals: SceneSignals = SceneSignals(), coarse: Bool = false
    ) -> RGBAImage {
        OffscreenRender.render(
            scene, renderer: renderer, width: width, height: height,
            frame: { _ in Self.frame(t, width: width, height: height, still: still, light: light, signals: signals) },
            layers: [layer], coarse: coarse)
    }

    // MARK: Signals

    /// A question asked `ago` seconds before the pinned date: urgent from 120 s, sweeping until 300 s.
    static func asking(_ ago: TimeInterval) -> SceneSignals {
        var signals = SceneSignals()
        signals.waiting = .asking
        signals.waitingSince = date.addingTimeInterval(-ago)
        return signals
    }

    static func done() -> SceneSignals {
        var signals = SceneSignals()
        signals.waiting = .done
        signals.waitingSince = date.addingTimeInterval(-30)
        return signals
    }

    /// The beam's layer rendered at `t` after the view's director has seen the signals since t − 20, so the
    /// lantern is lit by its deadline whatever the state. At 35 s a sweep at 0.6 rad/s points left into the
    /// window and half toward you.
    func lit(_ scene: DocScene, _ signals: SceneSignals, at t: TimeInterval = 35, still: Bool = false,
             layer: Int = Self.beam, width: Int = width, height: Int = height, coarse: Bool = false) -> RGBAImage {
        _ = scene.revision(layer: Self.man, frame: Self.frame(t - 20, width: width, height: height, signals: signals))
        return render(scene, layer: layer, at: t, width: width, height: height, still: still, signals: signals, coarse: coarse)
    }

    // MARK: Reading pixels

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> SIMD4<Int> {
        let i = (y * image.width + x) * 4
        return SIMD4(Int(image.pixels[i]), Int(image.pixels[i + 1]), Int(image.pixels[i + 2]), Int(image.pixels[i + 3]))
    }

    static func luminance(_ p: SIMD4<Int>) -> Double {
        (0.2126 * Double(p.x) + 0.7152 * Double(p.y) + 0.0722 * Double(p.z)) / 255
    }

    static func opaqueCount(_ image: RGBAImage, rows: Range<Int>? = nil) -> Int {
        var count = 0
        for y in rows ?? 0..<image.height {
            for x in 0..<image.width where pixel(image, x, y).w != 0 { count += 1 }
        }
        return count
    }

    /// Pixels that differ by more than `by` in any channel.
    static func differing(_ a: RGBAImage, _ b: RGBAImage, by: Int = 24) -> Int {
        var count = 0
        for i in stride(from: 0, to: a.pixels.count, by: 4) {
            for c in 0..<4 where abs(Int(a.pixels[i + c]) - Int(b.pixels[i + c])) > by {
                count += 1
                break
            }
        }
        return count
    }

    /// The mean x of the drawn pixels in the rows.
    static func centroid(_ image: RGBAImage, rows: Range<Int>) -> Double {
        var sum = 0.0, count = 0.0
        for y in rows {
            for x in 0..<image.width where pixel(image, x, y).w != 0 {
                sum += Double(x)
                count += 1
            }
        }
        return count > 0 ? sum / count : 0
    }

    // MARK: Clouds

    /// solar-clawd floats five faint clouds even in a clear sky and nine at full cover (clouds.ts:21; ruling R19).
    /// A faithful port's nine cover under 10 % of the upper half's area (about 6 % here), so the brief's "≥ 30 %
    /// covered" is read as its columns, with a floor on the pixels (ruling R20).
    @Test func fiveCloudsAtZeroCover() throws {
        #expect(DocScene.cloudCount(cover: 0) == 5)
        #expect(DocScene.cloudCount(cover: 0.3) == 6)
        #expect(DocScene.cloudCount(cover: 1) == 9)
        let clear = render(try scene(Pin(cover: 0)), layer: Self.clouds, width: 960, height: 600)
        #expect(Self.opaqueCount(clear, rows: 0..<400) > 500)
        let full = render(try scene(Pin(cover: 1)), layer: Self.clouds, width: 960, height: 600)
        #expect(Self.opaqueCount(full) > Self.opaqueCount(clear))
        var columns = 0
        for x in 0..<full.width where (0..<300).contains(where: { Self.pixel(full, x, $0).w != 0 }) { columns += 1 }
        #expect(Double(columns) >= 0.3 * Double(full.width), "\(columns) of \(full.width) columns")
        #expect(Self.opaqueCount(full, rows: 0..<300) > 2000)
    }

    /// The clouds, the rain and the sea are measured in the doc's unit at every window size (ruling R38): a cloud's
    /// base size is 3.2 units, the sea's ripples are in units; without one, in the height's.
    @Test func fixedUnitSizesTheWeather() throws {
        let cases: [(width: Int, height: Int, unit: Double?, expected: Double)] = [
            (960, 600, 16.5, 16.5), (1512, 982, 16.5, 16.5), (960, 600, nil, 10), (1512, 982, nil, 16),
        ]
        for c in cases {
            let scene = try scene(Pin(cover: 1, precipitation: 2), doc: Self.doc(unit: c.unit))
            let frame = Self.frame(10, width: c.width, height: c.height)
            guard case .clouds(let clouds, _) = scene.engineDraw(layer: Self.clouds, frame: frame),
                case .weather(let rain, _) = scene.engineDraw(layer: Self.weather, frame: frame),
                case .sea(let sea) = scene.engineDraw(layer: Self.sea, frame: frame)
            else {
                Issue.record("no clouds, rain or sea at \(c.width) × \(c.height)")
                continue
            }
            #expect(clouds.more.x == Float(c.expected * 3.2), "\(c.width) × \(c.height)")
            #expect(rain.more.w == Float(c.expected), "\(c.width) × \(c.height)")
            #expect(sea.look.y == Float(c.expected), "\(c.width) × \(c.height)")
        }
    }

    /// The screens that are not turned, the sun's glow and the sea's ripples and glitter, stand on a whole-pixel pitch,
    /// so every dot has the same footprint on the grid and they make no plaid: 4 at the unit 16.5 (0.24 units is
    /// 3.96) and at 16 (3.84), 3 at 10 (the floor). The turned screens, the sun's off-register plate at 75° and the
    /// lantern's glitter at 15°, keep solar-clawd's pitch, which no whole number would help.
    @Test func unturnedScreensStandOnWholePixels() throws {
        let cases: [(width: Int, height: Int, unit: Double?, whole: Float, turned: Float)] = [
            (960, 600, 16.5, 4, Float(16.5 * 0.24)), (1512, 982, nil, 4, Float(16 * 0.24)), (960, 600, nil, 3, 3),
        ]
        for c in cases {
            let frame = Self.frame(10, width: c.width, height: c.height)
            let scene = try scene(Pin(elevation: 10, progress: 0.8), doc: Self.doc(unit: c.unit, sun: true))
            guard case .sea(let sea) = scene.engineDraw(layer: Self.sea, frame: frame),
                case .sun(let sun) = scene.engineDraw(layer: Self.sun, frame: frame)
            else {
                Issue.record("no sea or no sun at \(c.width) × \(c.height)")
                continue
            }
            #expect(sea.look.z == c.whole && sun.place.w == c.whole, "\(c.width) × \(c.height)")
            #expect(sea.glintInk.w == c.turned && sun.over.w == c.turned, "\(c.width) × \(c.height)")
        }
    }

    @Test func cloudsDriftWithWind() throws {
        func shift(_ wind: Double) throws -> Double {
            let scene = try scene(Pin(cover: 1, wind: wind))
            let a = render(scene, layer: Self.clouds, at: 100, width: 960, height: 600)
            let b = render(scene, layer: Self.clouds, at: 101, width: 960, height: 600)
            return Self.centroid(b, rows: 0..<400) - Self.centroid(a, rows: 0..<400)
        }
        let calm = try shift(2), windy = try shift(12)
        #expect(windy.rounded() > calm.rounded(), "\(windy) vs \(calm)")
        #expect(windy >= 1, "\(windy)")
    }

    /// Clouds move smoothly, as solar-clawd's do (ruling R38): from one tick to the next each one's x moves by its own
    /// speed times the tick, unstepped (to within the float the shader is given), so every cloud moves every tick by
    /// the same amount, never standing still for a tick and then catching up, and never jumps; a still frame's clouds
    /// do not move with the clock.
    @Test func cloudsMoveSmoothly() throws {
        let wind = 4.0
        let scene = try scene(Pin(cover: 1, wind: wind), doc: Self.doc(unit: 16.5))
        let width = 1512.0
        func slots(_ tick: Int) -> [UInt32: CloudSlot] {
            let frame = Self.frame(100 + Double(tick) / 24, width: Int(width), height: 982)
            guard case .clouds(_, let slots) = scene.engineDraw(layer: Self.clouds, frame: frame) else { return [:] }
            return Dictionary(uniqueKeysWithValues: slots.map { ($0.ids.z, $0) })
        }
        var before = slots(0)
        #expect(before.count >= 5)
        var moved = 0
        for tick in 1...48 {
            let now = slots(tick)
            for (slot, cloud) in now {
                guard let was = before[slot], was.ids.x == cloud.ids.x else { continue }
                // clouds.ts's speed (clouds.ts:24, 44-45): the width in 1400 s, faster by a fifth for each m/s, times
                // the slot's own 0.6...1.4.
                let speed = width / 1400 * (1 + wind / 5) * (0.6 + DocScene.rand(Int32(slot) &* 31 &+ 2) * 0.8)
                let step = Double(cloud.at.x - was.at.x)
                #expect(abs(step - speed / 24) <= 0.002, "slot \(slot) at tick \(tick): \(step), not \(speed / 24)")
                #expect(abs(step) < 1, "slot \(slot) jumps \(step)")
                #expect(step > 0, "slot \(slot) stands still at tick \(tick)")
                moved += 1
            }
            before = now
        }
        #expect(moved > 48 * 3, "\(moved) moves")
        let still = scene.revision(layer: Self.clouds, frame: Self.frame(200, still: true))
        #expect(still == scene.revision(layer: Self.clouds, frame: Self.frame(260, still: true)))
    }

    /// The tight quads leave nothing out (ruling R38): a moment with a cumulus, a rare shape and a saucer drawn with
    /// every cloud's quad over the whole layer is byte for byte the moment drawn with the tight quads.
    @Test func tightQuadsDrawWhatWholeOnesWould() throws {
        let scene = try scene(Pin(elevation: 20, cover: 1, wind: 0), doc: Self.doc(unit: 16.5))
        let t = try #require(Self.momentWith(scene, width: 960, height: 600) { slots in
            slots.contains { $0.at.w == 6 } && slots.contains { (1...4).contains(Int($0.at.w)) }
                && slots.contains { $0.at.w == 0 }
        }, "no moment with a saucer, a rare shape and a cumulus")
        let tight = render(scene, layer: Self.clouds, at: t, width: 960, height: 600)
        scene.cloudQuadsWhole = true
        let whole = render(scene, layer: Self.clouds, at: t, width: 960, height: 600)
        scene.cloudQuadsWhole = false
        #expect(Self.opaqueCount(tight) > 1000)
        #expect(tight.pixels == whole.pixels, "\(Self.differing(tight, whole, by: 0)) pixels differ")
    }

    /// Each cloud's quad holds every point it covers, by the shader's own tests (ruling R38): a cumulus's puffs, a
    /// rare shape's melted puffs and a saucer, at a small and a large size; and the layer's box holds every quad.
    @Test func cloudQuadsHoldTheirClouds() throws {
        // The rare shapes' extents, sampled again every 0.02 sizes outside the box: Σ r² / d² never passes 0.85.
        let cell = 0.42, r2 = (0.42 * 0.62) * (0.42 * 0.62)
        for (k, bits) in DocScene.cloudShapes.enumerated() {
            let e = DocScene.cloudShapeExtents[k]
            var balls: [SIMD2<Double>] = []
            for (row, b) in bits.enumerated() {
                for col in 0..<14 where b & (UInt32(1) << UInt32(col)) != 0 { balls.append(SIMD2(Double(col), Double(row)) * cell) }
            }
            var worst = 0.0
            for i in 0...450 {
                for j in 0...250 {
                    let q = SIMD2(-2 + Double(i) * 0.02, -2 + Double(j) * 0.02)
                    guard q.x < e.x || q.x > e.z || q.y < e.y || q.y > e.w else { continue }
                    worst = max(worst, balls.reduce(0) { $0 + r2 / max(simd_length_squared(q - $1), 1e-12) })
                }
            }
            #expect(worst <= 0.85, "shape \(k + 1): \(worst) outside its box")
        }
        // Many clouds at many moments, every kind among them: every point a cumulus's puffs cover lies in its quad.
        var kinds = Set<Int>()
        let scene = try scene(Pin(cover: 1, wind: 0), doc: Self.doc(unit: 16.5))
        for minute in 0..<400 {
            let frame = Self.frame(Double(minute) * 1400, width: 960, height: 600)
            guard case .clouds(let draw, let slots) = scene.engineDraw(layer: Self.clouds, frame: frame) else { continue }
            for c in slots {
                let kind = Int(c.at.w)
                kinds.insert(kind)
                let box = c.box
                #expect(box.x >= draw.box.x && box.y >= draw.box.y && box.z <= draw.box.z && box.w <= draw.box.w)
                guard kind == 0 || kind == 5 else { continue }
                let size = c.at.z
                let radii = [c.radii.x, c.radii.y, c.radii.z, c.radii.w, c.more.x, c.more.y]
                for i in 0..<Int(c.ids.y) {
                    let r = radii[i]
                    let centre = SIMD2(c.at.x + Float(i) * size * 0.55, c.at.y - r * 0.45)
                    for a in stride(from: 0, to: 2 * Float.pi, by: 0.05) {
                        let p = centre + SIMD2(cos(a), sin(a)) * r
                        guard p.y - c.at.y <= c.more.w, p.x >= 0, p.y >= 0, p.x <= 960, p.y <= 600 else { continue }
                        #expect(p.x >= box.x && p.x <= box.z && p.y >= box.y && p.y <= box.w, "kind \(kind) at minute \(minute)")
                    }
                }
            }
        }
        #expect(kinds.contains(0) && kinds.count >= 3, "kinds seen: \(kinds.sorted())")
    }

    /// clouds.ts's colour over the sky at a pixel (its smooth mixes: the body, then the two plates), worked out on the
    /// CPU from the clouds DocScene placed. Each cloud is its own quad (ruling R38): its colour is clouds.ts's mix over
    /// the sky alone, and it lies over the clouds before it in slot order by its alpha, as the blend lays it.
    static func cloudsAt(_ p: SIMD2<Float>, sky: SIMD3<Float>, draw: CloudsDraw, slots: [CloudSlot]) -> SIMD3<Float> {
        func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
            let t = min(max((x - a) / (b - a), 0), 1)
            return t * t * (3 - 2 * t)
        }
        func screen(_ at: SIMD2<Float>, _ tone: Float, _ pitch: Float, _ t: SIMD4<Float>) -> Float {
            if tone <= 0.01 { return 0 }
            if tone >= 0.99 { return 1 }
            let uv = SIMD2(t.x * at.x + t.z * at.y, t.y * at.x + t.w * at.y) / pitch
            let d = simd_length(uv - (uv + 0.5).rounded(.down)) * pitch
            let r = pitch * (tone / .pi).squareRoot() * 1.1
            return min(max(r - d + 0.5, 0), 1)
        }
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
        let rgb = { (v: SIMD4<Float>) in SIMD3(v.x, v.y, v.z) }
        var composite = sky
        let dots = draw.look.x, opacity = draw.look.y, day = draw.look.z, golden = draw.look.w
        let strength = draw.topInk.w * opacity
        let shift = SIMD2(dots * 0.45, dots * 0.3)
        for c in slots {
            var mixed = sky, acc = SIMD4<Float>.zero
            func over(_ color: SIMD3<Float>, _ cover: Float) {
                acc = acc * (1 - cover) + SIMD4(color, 1) * cover
            }
            let size = c.at.z
            let q = p - SIMD2(c.at.x, c.at.y)
            if q.x < -size * 2 || q.x > size * 7 || q.y < -size * 2 || q.y > size * 3 { continue }
            let kind = Int(c.at.w)
            var cover: Float = 0
            if kind == 0 || kind == 5 {
                let radii = [c.radii.x, c.radii.y, c.radii.z, c.radii.w, c.more.x, c.more.y]
                for i in 0..<Int(c.ids.y) {
                    let r = radii[i]
                    cover = max(cover, smooth(r, r - max(1, r * 0.35), simd_length(q - SIMD2(Float(i) * size * 0.55, -r * 0.45))))
                }
            } else if kind <= 4 {
                let cell = size * 0.42, r = cell * 0.62
                var sum: Float = 0
                for (row, bits) in DocScene.cloudShapes[kind - 1].enumerated() {
                    for col in 0..<14 where bits & (UInt32(1) << UInt32(col)) != 0 {
                        let e = q - SIMD2(Float(col), Float(row)) * cell
                        sum += r * r / (simd_dot(e, e) + 0.5)
                    }
                }
                cover = smooth(0.85, 1.6, sum)
            } else {
                continue
            }
            let minY = c.more.z, bottom = c.more.w
            if cover <= 0 || q.y > bottom { continue }
            let behind = mixed
            let lower = min(max((q.y - minY) / max(1, bottom - minY), 0), 1)
            let grey = SIMD3(repeating: 0.2126 * behind.x + 0.7152 * behind.y + 0.0722 * behind.z)
            let lit = mix(mix(behind, rgb(draw.grey), 0.22), mix(behind, rgb(draw.white), 0.6), day)
            let shaded = mix(lit, rgb(draw.shade), golden * 0.55)
            var color = mix(lit, mix(shaded, grey, 0.25), lower)
            if kind == 5 { color = mix(color, rgb(draw.gold), 0.55 * (1 - lower * 0.5)) }
            let body = min(max(cover * opacity * 0.55, 0), 1)
            over(color, body)
            mixed = mix(mixed, color, body)
            let top = screen(p, cover * (1 - lower) * 0.65, dots, draw.turns.a)
            if top > 0 {
                over(mix(mixed, rgb(draw.topInk), min(max(strength, 0), 1)), top)
                mixed = mix(mixed, rgb(draw.topInk), min(max(top * strength, 0), 1))
            }
            let under = screen(p - shift, cover * lower * 0.6, dots, draw.turns.b)
            if under > 0 {
                over(mix(mixed, rgb(draw.underInk), min(max(strength, 0), 1)), under)
                mixed = mix(mixed, rgb(draw.underInk), min(max(under * strength, 0), 1))
            }
            composite = composite * (1 - acc.w) + SIMD3(acc.x, acc.y, acc.z)
        }
        return composite
    }

    /// The clouds over the sky are clouds.ts's colour pixel by pixel: their bodies fade by alpha and their dots'
    /// edges are antialiased by coverage (ruling R38), so nothing is dithered and each pixel the clouds touch is the
    /// CPU's clouds.ts over the sky layer's own pixel, as SkyShaderTests' `auroraIsTheMix` does for the aurora. The
    /// 16 × 16 tiles average to it as before, and the bodies are partly covered all over. Each cloud is drawn in its
    /// own quad, so a quad that left out a pixel its cloud covers would show here.
    @Test func cloudsAreTheMix() throws {
        try cloudsAreTheMix(try scene(Pin(elevation: 20, cover: 1, wind: 2)), at: 10)
        // A rare shape in place, its melted puffs cut at its flat bottom, at Lighthouse's unit.
        let shaped = try scene(Pin(elevation: 20, cover: 1, wind: 0), doc: Self.doc(unit: 16.5))
        let t = try #require(Self.momentWith(shaped, width: 960, height: 600) { slots in
            slots.contains { (1...4).contains(Int($0.at.w)) && $0.box.x > 0 && $0.box.z < 960 }
                && !slots.contains { $0.at.w == 6 }
        }, "no moment with a rare shape")
        try cloudsAreTheMix(shaped, at: t, width: 960, height: 600, least: 500)
    }

    /// The first moment, 1400 s apart at no wind (each cloud a lap further on, with a new seed), whose clouds pass.
    static func momentWith(_ scene: DocScene, width: Int, height: Int, _ test: ([CloudSlot]) -> Bool) -> TimeInterval? {
        for k in 1..<2000 {
            let t = Double(k) * 1400
            guard case .clouds(_, let slots) = scene.engineDraw(layer: clouds, frame: frame(t, width: width, height: height))
            else { continue }
            if test(slots) { return t }
        }
        return nil
    }

    func cloudsAreTheMix(
        _ scene: DocScene, at t: TimeInterval, width: Int = width, height: Int = height, least: Int = 2000
    ) throws {
        let frame = Self.frame(t, width: width, height: height)
        guard case .clouds(let draw, let slots) = scene.engineDraw(layer: Self.clouds, frame: frame) else {
            Issue.record("no clouds")
            return
        }
        #expect(!slots.contains { $0.at.w == 6 }, "a saucer, which the CPU's clouds leave out")
        let sky = render(scene, layer: Self.sky, at: t, width: width, height: height)
        let both = OffscreenRender.render(
            scene, renderer: renderer, width: width, height: height,
            frame: { _ in Self.frame(t, width: width, height: height) }, layers: [Self.sky, Self.clouds])
        var tiles = 0, worst = 0.0, total = 0.0
        var touched = 0, worstPixel = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let s = Self.pixel(sky, x, y), g = Self.pixel(both, x, y)
                let under = SIMD3(Float(s.x), Float(s.y), Float(s.z)) / 255
                let c = SIMD3<Double>(Self.cloudsAt(SIMD2(Float(x) + 0.5, Float(y) + 0.5), sky: under, draw: draw, slots: slots) * 255)
                let bare = SIMD3(Double(s.x), Double(s.y), Double(s.z))
                guard simd_reduce_max(simd_abs(c - bare)) > 1 else { continue }
                touched += 1
                worstPixel = max(worstPixel, simd_reduce_max(simd_abs(SIMD3(Double(g.x), Double(g.y), Double(g.z)) - c)))
            }
        }
        #expect(touched > least, "\(touched) pixels under the clouds")
        #expect(worstPixel <= 4, "the worst pixel is \(worstPixel) levels off")
        let clouds = render(scene, layer: Self.clouds, at: t, width: width, height: height)
        var partial = 0
        for i in stride(from: 3, to: clouds.pixels.count, by: 4) where clouds.pixels[i] != 0 && clouds.pixels[i] != 255 {
            partial += 1
        }
        #expect(partial > touched / 2, "\(partial) of \(touched) pixels partly covered")
        for ty in 0..<(height / 16) {
            for tx in 0..<(width / 16) {
                var gpu = SIMD3<Double>.zero, cpu = SIMD3<Double>.zero, bare = SIMD3<Double>.zero
                for y in (ty * 16)..<(ty * 16 + 16) {
                    for x in (tx * 16)..<(tx * 16 + 16) {
                        let s = Self.pixel(sky, x, y), g = Self.pixel(both, x, y)
                        let under = SIMD3(Float(s.x), Float(s.y), Float(s.z)) / 255
                        let c = Self.cloudsAt(SIMD2(Float(x) + 0.5, Float(y) + 0.5), sky: under, draw: draw, slots: slots)
                        cpu += SIMD3<Double>(c * 255)
                        gpu += SIMD3(Double(g.x), Double(g.y), Double(g.z))
                        bare += SIMD3(Double(s.x), Double(s.y), Double(s.z))
                    }
                }
                cpu /= 256
                gpu /= 256
                bare /= 256
                // Only tiles the clouds change by more than 3 levels.
                guard simd_reduce_max(simd_abs(cpu - bare)) > 3 else { continue }
                let off = simd_reduce_max(simd_abs(gpu - cpu))
                tiles += 1
                worst = max(worst, off)
                total += off
            }
        }
        #expect(tiles >= least / 100, "\(tiles) tiles under the clouds")
        #expect(worst <= 10, "the worst tile is \(worst) levels off")
        #expect(total / Double(max(tiles, 1)) <= 3, "tiles are \(total / Double(max(tiles, 1))) levels off on average")
    }

    // MARK: The look's dimming under the clouds

    /// A scene at noon with `cover` per cent of cloud and the look's tune, and the frame it is drawn at.
    func clouds(cover: Double, tune: SceneTune = SceneTune()) throws -> (scene: DocScene, frame: SceneFrame) {
        let scene = try scene(Pin(elevation: 40, cover: cover / 100))
        scene.tune = tune
        return (scene, Self.frame(10))
    }

    func cloudsDraw(_ c: (scene: DocScene, frame: SceneFrame)) -> CloudsDraw? {
        guard case .clouds(let draw, _) = c.scene.engineDraw(layer: Self.clouds, frame: c.frame) else { return nil }
        return draw
    }

    /// The sky alone and the clouds over it.
    struct Stack {
        var sky: RGBAImage
        var both: RGBAImage
    }

    func render(_ c: (scene: DocScene, frame: SceneFrame)) -> Stack {
        Stack(
            sky: render(c.scene, layer: Self.sky, at: c.frame.time),
            both: OffscreenRender.render(
                c.scene, renderer: renderer, width: Self.width, height: Self.height, frame: { _ in c.frame },
                layers: [Self.sky, Self.clouds]))
    }

    /// The pixel's own values over both layers weighed for luminance, not decoded.
    func luminance(_ stack: Stack, _ at: (x: Int, y: Int)) -> Double {
        Self.luminance(Self.pixel(stack.both, at.x, at.y))
    }

    /// Where a cloud lifts the sky most, above the horizon.
    func coveredPoint(of stack: Stack) -> (x: Int, y: Int)? {
        var best: (x: Int, y: Int)?, most = 0.02
        for y in 0..<Self.horizonRow {
            for x in 0..<Self.width {
                let lift = Self.luminance(Self.pixel(stack.both, x, y)) - Self.luminance(Self.pixel(stack.sky, x, y))
                if lift > most { (best, most) = ((x, y), lift) }
            }
        }
        return best
    }

    /// A point of sky no cloud touches, above the horizon, 8 pixels clear of any that does.
    func barePoint(of stack: Stack) -> (x: Int, y: Int)? {
        func touched(_ x: Int, _ y: Int) -> Bool { Self.pixel(stack.both, x, y) != Self.pixel(stack.sky, x, y) }
        for y in stride(from: 8, to: Self.horizonRow - 8, by: 4) {
            for x in stride(from: 8, to: Self.width - 8, by: 4) {
                let clear = (-8...8).allSatisfy { dy in (-8...8).allSatisfy { dx in !touched(x + dx, y + dy) } }
                if clear { return (x, y) }
            }
        }
        return nil
    }

    @Test func aDimmedSkyLeavesACloudsOwnInksAndDarkensItLessThanTheSkyBeside() throws {
        let plain = try clouds(cover: 60)                          // the scene and its frame at noon
        let dimmed = try clouds(cover: 60, tune: SceneTune(skyDim: [.day: 0.5]))
        // The cloud's own inks are the same, and only the sky it is given differs.
        let a = try #require(cloudsDraw(plain)), b = try #require(cloudsDraw(dimmed))
        #expect(a.white == b.white && a.grey == b.grey && a.topInk == b.topInk && a.underInk == b.underInk)
        #expect(a.sky.place.y == 0 && b.sky.place.y == 0.5)
        // A cloud is mixed over the sky beneath it (Weather.metal:166-185), so it follows partly: less than bare sky.
        let cloud = try #require(coveredPoint(of: render(plain))), bare = try #require(barePoint(of: render(plain)))
        let lostOnCloud = 1 - luminance(render(dimmed), cloud) / luminance(render(plain), cloud)
        let lostOnSky = 1 - luminance(render(dimmed), bare) / luminance(render(plain), bare)
        #expect(lostOnSky > 0.4 && lostOnCloud > 0 && lostOnCloud < lostOnSky)
    }

    @Test func lightModeDropsClouds() throws {
        let scene = try scene(Pin(cover: 1))
        #expect(Self.opaqueCount(render(scene, layer: Self.clouds)) > 0)
        #expect(Self.opaqueCount(render(scene, layer: Self.clouds, light: true)) == 0)
    }

    // MARK: Rain and snow

    /// The rain's pale blue, rgb(222, 234, 255).
    static let rainColor = SIMD3(222.0, 234.0, 255.0)

    /// Whether the pixel is the rain's colour written premultiplied by its alpha, to within a level of rounding.
    static func isRain(_ p: SIMD4<Int>) -> Bool {
        p.w > 0 && within(SIMD3(Double(p.x), Double(p.y), Double(p.z)), rainColor * Double(p.w) / 255, 1.5)
    }

    @Test func rainAndSnowShow() throws {
        let rain = render(try scene(Pin(cover: 1, precipitation: 2)), layer: Self.weather)
        // Every lit pixel is the rain's pale blue, premultiplied by its alpha.
        var lit = 0, off = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width where Self.pixel(rain, x, y).w != 0 {
                lit += 1
                if !Self.isRain(Self.pixel(rain, x, y)) { off += 1 }
            }
        }
        #expect(lit > 1200 && off == 0, "\(off) of \(lit) pixels are not the rain's colour")

        // Every lit pixel of the snow is white, premultiplied by its alpha.
        let snow = render(try scene(Pin(cover: 1, precipitation: 4)), layer: Self.weather)
        var flakes = 0, notWhite = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width where Self.pixel(snow, x, y).w != 0 {
                let p = Self.pixel(snow, x, y)
                flakes += 1
                if max(abs(p.x - p.w), abs(p.y - p.w), abs(p.z - p.w)) > 1 { notWhite += 1 }
            }
        }
        #expect(flakes > 50 && notWhite == 0, "\(notWhite) of \(flakes) pixels are not white")
        #expect(Self.opaqueCount(render(try scene(Pin(cover: 1, precipitation: 0)), layer: Self.weather)) == 0)
    }

    /// The weather layer alone at `t`, with the text ending `textRight` points from the left.
    func falling(_ scene: DocScene, at t: TimeInterval = 10, textRight: Double? = nil) -> RGBAImage {
        OffscreenRender.render(
            scene, renderer: renderer, width: Self.width, height: Self.height,
            frame: { _ in Self.frame(t, textRight: textRight) }, layers: [Self.weather])
    }

    /// The pixels with any alpha, in the columns.
    static func litCount(_ image: RGBAImage, columns: Range<Int>? = nil) -> Int {
        var count = 0
        for y in 0..<image.height {
            for x in columns ?? 0..<image.width where pixel(image, x, y).w != 0 { count += 1 }
        }
        return count
    }

    static func largestAlpha(_ image: RGBAImage) -> Int {
        stride(from: 3, to: image.pixels.count, by: 4).reduce(0) { max($0, Int(image.pixels[$1])) }
    }

    /// Rain's three depths stand 44, 26 and 11 streaks to 100 points of width, 4, 6 and 9 points long, each on
    /// its way down a window and its own length: 44 × 4 / 304 + 26 × 6 / 306 + 11 × 9 / 309 pixels to 100 columns
    /// a row, 1.4 % of the window, about 2 030 pixels here.
    @Test func rainIsDense() throws {
        let lit = Self.litCount(falling(try scene(Pin(wind: 0, precipitation: 2))))
        #expect((1200...3000).contains(lit), "\(lit) pixels lit")
    }

    /// A streak is one point wide: few lit pixels have a lit one to their left.
    @Test func rainIsThin() throws {
        let image = falling(try scene(Pin(wind: 0, precipitation: 2)))
        var lit = 0, beside = 0
        for y in 0..<image.height {
            for x in 0..<image.width where Self.pixel(image, x, y).w != 0 {
                lit += 1
                if x > 0 && Self.pixel(image, x - 1, y).w != 0 { beside += 1 }
            }
        }
        #expect(lit > 0 && Double(beside) < 0.1 * Double(lit), "\(beside) of \(lit) have a lit left neighbour")
    }

    /// The rain is drawn by alpha: a streak fades upward from its lower end, and the nearest depth's lower end,
    /// the strongest there is, is 0.62.
    @Test func rainFadesByAlpha() throws {
        let image = falling(try scene(Pin(wind: 0, precipitation: 2)))
        let alphas = stride(from: 3, to: image.pixels.count, by: 4).map { Int(image.pixels[$0]) }
        #expect(alphas.contains { $0 > 0 && $0 < 128 }, "no pixel partly covered")
        #expect(Double(alphas.max() ?? 0) <= 0.62 * 255 + 2, "the largest alpha is \(alphas.max() ?? 0)")
    }

    /// Drizzle, rain and a downpour: 0.4, 1 and 1.7 of the streaks, and a downpour's are longer too.
    @Test func theAmountFollowsThePrecipitation() throws {
        let lit = try (1...3).map { Self.litCount(falling(try scene(Pin(wind: 0, precipitation: $0)))) }
        #expect(lit[0] < lit[1] && lit[1] < lit[2], "\(lit)")
        #expect(Double(lit[2]) >= 1.4 * Double(lit[1]), "\(lit)")
    }

    /// By night the rain has 0.62 of its strength.
    @Test func nightRainIsWeaker() throws {
        let day = Self.largestAlpha(falling(try scene(Pin(wind: 0, precipitation: 2))))
        let night = Self.largestAlpha(falling(try scene(Pin(nightness: 1, wind: 0, precipitation: 2))))
        #expect(day > 0)
        #expect(abs(Double(night) / Double(max(day, 1)) - 0.62) <= 0.05, "\(night) by night, \(day) by day")
    }

    /// Nothing rains in the text: no pixel left of its right edge, still or leaning into it, and beside the edge
    /// the rain thins out over 56 points by losing streaks, to about half of what falls further right. The layer's
    /// box is the part of the window right of the edge.
    @Test func rainKeepsRightOfTheText() throws {
        for wind in [0.0, 14] {
            let scene = try scene(Pin(wind: wind, precipitation: 2))
            var inText = 0, beside = 0, clear = 0
            for i in 0..<12 {
                let image = falling(scene, at: 10 + Double(i) / 4, textRight: 240)
                inText += Self.litCount(image, columns: 0..<240)
                beside += Self.litCount(image, columns: 240..<296)
                clear += Self.litCount(image, columns: 400..<456)
            }
            #expect(inText == 0, "wind \(wind): \(inText) pixels in the text")
            #expect(clear > 1000, "wind \(wind): \(clear) pixels clear of the edge")
            #expect(
                beside > 0 && Double(beside) < 0.7 * Double(clear),
                "wind \(wind): \(beside) beside the edge, \(clear) clear of it")
            let box = scene.box(layer: Self.weather, frame: Self.frame(10, textRight: 240))
            #expect(box == LayerBox(x0: 240, y0: 0, x1: 480, y1: 300), "wind \(wind): \(String(describing: box))")
        }
    }

    /// Where the text runs to the window's edge or past it there is no gap, and nothing falls: the layer is clear
    /// and says it draws nothing.
    @Test func noGapNoRain() throws {
        for precipitation in [2, 4] {
            let scene = try scene(Pin(precipitation: precipitation))
            #expect(Self.litCount(falling(scene)) > 0)
            for edge in [480.0, 2000] {
                #expect(Self.litCount(falling(scene, textRight: edge)) == 0, "precipitation \(precipitation), edge \(edge)")
                #expect(scene.drawsNothing(layer: Self.weather, frame: Self.frame(10, textRight: edge)), "edge \(edge)")
            }
            #expect(!scene.drawsNothing(layer: Self.weather, frame: Self.frame(10, textRight: 240)))
        }
    }

    /// Snow keeps its flakes and gives way to the text as the rain does: none left of the edge, and from where
    /// the thinning ends, 56 points right of it, every flake it has with no edge.
    @Test func snowKeepsRightOfTheTextToo() throws {
        let scene = try scene(Pin(precipitation: 4))
        let whole = falling(scene), edged = falling(scene, textRight: 240)
        #expect(Self.litCount(whole, columns: 0..<240) > 10)
        #expect(Self.litCount(edged, columns: 0..<240) == 0)
        #expect(Self.litCount(edged, columns: 296..<480) > 10)
        var differing = 0
        for y in 0..<Self.height {
            for x in 296..<Self.width where Self.pixel(whole, x, y) != Self.pixel(edged, x, y) { differing += 1 }
        }
        #expect(differing == 0, "\(differing) pixels differ right of column 296")
    }

    // MARK: The snow

    /// A connected patch of lit pixels, touching by side or corner: its strongest alpha, the columns and rows it
    /// spans, and its middle weighted by alpha.
    struct Blob {
        var peak = 0, left = Int.max, right = Int.min, top = Int.max, bottom = Int.min
        var x = 0.0, y = 0.0
        var width: Int { right - left + 1 }
        var height: Int { bottom - top + 1 }
    }

    static func blobs(_ image: RGBAImage) -> [Blob] {
        let w = image.width, h = image.height
        var seen = [Bool](repeating: false, count: w * h)
        var found: [Blob] = []
        for start in 0..<(w * h) where !seen[start] && image.pixels[start * 4 + 3] != 0 {
            var blob = Blob(), weight = 0.0, stack = [start]
            seen[start] = true
            while let i = stack.popLast() {
                let x = i % w, y = i / w, a = Int(image.pixels[i * 4 + 3])
                blob.peak = max(blob.peak, a)
                (blob.left, blob.right) = (min(blob.left, x), max(blob.right, x))
                (blob.top, blob.bottom) = (min(blob.top, y), max(blob.bottom, y))
                blob.x += Double(x) * Double(a)
                blob.y += Double(y) * Double(a)
                weight += Double(a)
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                        let j = ny * w + nx
                        if !seen[j] && image.pixels[j * 4 + 3] != 0 {
                            seen[j] = true
                            stack.append(j)
                        }
                    }
                }
            }
            blob.x /= weight
            blob.y /= weight
            found.append(blob)
        }
        return found
    }

    /// The nearest depth's flakes are the only ones stronger than 0.85.
    static func isNear(_ blob: Blob) -> Bool { Double(blob.peak) > 0.85 * 255 }

    /// One near flake, the first that `pick` takes, followed tick by tick from `t` by the nearest near flake in
    /// the next frame; nil when none is picked or it is lost.
    func follow(
        _ scene: DocScene, from t: TimeInterval, ticks: Int, pick: (Blob) -> Bool
    ) -> [Blob]? {
        let first = Self.blobs(falling(scene, at: t)).filter { Self.isNear($0) && pick($0) }.min { $0.y < $1.y }
        guard var flake = first else { return nil }
        var path = [flake]
        for tick in 1...ticks {
            let next = Self.blobs(falling(scene, at: t + Double(tick) / 24)).filter(Self.isNear)
            func distance(_ b: Blob) -> Double { hypot(b.x - flake.x, b.y - flake.y) }
            guard let nearest = next.min(by: { distance($0) < distance($1) }), distance(nearest) < 12 else { return nil }
            flake = nearest
            path.append(flake)
        }
        return path
    }

    /// Snow falls as flakes, never as streaks: down every column hardly a lit run is taller than a near flake's
    /// four pixels (two flakes may touch), and the window holds plenty of them.
    @Test func snowIsFlakesNotStreaks() throws {
        let image = falling(try scene(Pin(wind: 0, precipitation: 4)))
        var tall = 0
        for x in 0..<image.width {
            var run = 0
            for y in 0...image.height {
                if y < image.height && Self.pixel(image, x, y).w != 0 {
                    run += 1
                } else {
                    if run > 4 { tall += 1 }
                    run = 0
                }
            }
        }
        #expect(tall <= 3, "\(tall) runs taller than 4 pixels")
        #expect(Self.litCount(image) > 60, "\(Self.litCount(image)) pixels lit")
    }

    /// The snow falls in depths: the widest flakes are the near ones and the brightest, over 0.85, and the faint
    /// flakes, the far ones, are there and none of them is wider than two pixels.
    @Test func theNearFlakesAreLargerAndBrighterThanTheFar() throws {
        let found = Self.blobs(falling(try scene(Pin(wind: 0, precipitation: 4))))
        let faint = found.filter { Double($0.peak) < 0.6 * 255 }.count
        #expect(faint > 20, "\(faint) faint flakes of \(found.count)")
        let widest = try #require(found.max { $0.width < $1.width })
        #expect(Self.isNear(widest), "the widest, \(widest.width) pixels, peaks at \(widest.peak)")
        let wideFaint = found.filter { Double($0.peak) < 0.6 * 255 && $0.width > 2 }
        #expect(wideFaint.isEmpty, "\(wideFaint.count) faint flakes wider than 2 pixels: \(wideFaint.prefix(3))")
    }

    /// The snow fades by alpha, as the rain does (R38): its flakes' rims are partly covered, and even a near
    /// flake's middle lets something through.
    @Test func snowFadesByAlpha() throws {
        let image = falling(try scene(Pin(wind: 0, precipitation: 4)))
        let alphas = stride(from: 3, to: image.pixels.count, by: 4).map { Int(image.pixels[$0]) }
        #expect(alphas.contains { (1..<255).contains($0) }, "no pixel partly covered")
        #expect(!alphas.contains(255), "a pixel is opaque")
    }

    /// By night the snow has 0.62 of its strength, as the rain has.
    @Test func nightSnowIsWeaker() throws {
        let day = Self.largestAlpha(falling(try scene(Pin(wind: 0, precipitation: 4))))
        let night = Self.largestAlpha(falling(try scene(Pin(nightness: 1, wind: 0, precipitation: 4))))
        #expect(day > 0)
        #expect(abs(Double(night) / Double(max(day, 1)) - 0.62) <= 0.05, "\(night) by night, \(day) by day")
    }

    /// Where the theme says snow, drizzle, rain and thunder let fall 0.4, 1 and 1.7 of the flakes.
    @Test func theSnowsAmountFollowsThePrecipitation() throws {
        let snowy = Self.doc(lands: nil, falls: .snow)
        let lit = try (1...3).map { Self.litCount(falling(try scene(Pin(wind: 0, precipitation: $0), doc: snowy))) }
        #expect(lit[0] < lit[1] && lit[1] < lit[2], "\(lit)")
        #expect(Double(lit[2]) >= 1.5 * Double(lit[1]), "\(lit)")
    }

    /// A flake sways in its own time as it falls: followed for 6 s, longer than a near flake's slowest sway, it
    /// only goes down, it moves 6 pixels or more across, and it turns back at least once.
    @Test func aFlakeSwaysAsItFalls() throws {
        let scene = try scene(Pin(wind: 0, precipitation: 4))
        let path = try #require(follow(scene, from: 10, ticks: 144) { $0.y > 2 && $0.y < 40 }, "no near flake followed")
        for (a, b) in zip(path, path.dropFirst()) { #expect(b.y >= a.y, "it rose from row \(a.y) to \(b.y)") }
        let xs = path.map(\.x)
        #expect(xs.max()! - xs.min()! >= 6, "it spans \(xs.max()! - xs.min()!) pixels across")
        // Its way across each half second, where it moved at all.
        let steps = stride(from: 12, to: xs.count, by: 12).map { xs[$0] - xs[$0 - 12] }.filter { abs($0) > 0.5 }
        let turns = zip(steps, steps.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
        #expect(turns >= 1, "its steps across: \(steps)")
    }

    /// In a storm the wind drives the snow nearly level: over a second a near flake goes further left than down.
    /// Without wind it goes further down than across.
    @Test func inAStormTheSnowDrivesSideways() throws {
        for (pin, driven) in [(Pin(wind: 14, precipitation: 4, stormAmount: 1), true), (Pin(wind: 0, precipitation: 4), false)] {
            let scene = try scene(pin)
            let path = try #require(follow(scene, from: 10, ticks: 24) { $0.x > 300 && $0.y < 200 }, "wind \(pin.wind)")
            let across = path.last!.x - path.first!.x, down = path.last!.y - path.first!.y
            if driven {
                #expect(across < 0 && -across > down, "wind \(pin.wind): \(across) across, \(down) down")
            } else {
                #expect(down > abs(across), "wind \(pin.wind): \(across) across, \(down) down")
            }
        }
    }

    /// A flake that has fallen out begins again somewhere else: over 40 passes of the near depth the near flakes
    /// in drizzle-as-snow have stood in most columns, where flakes that began again in their own column would
    /// cover under half.
    @Test func aFlakeFallsSomewhereElseNextPass() throws {
        let scene = try scene(Pin(wind: 0, precipitation: 1), doc: Self.doc(lands: nil, falls: .snow))
        let pass = (Double(Self.height) + 2.5) / 38
        var ever = Set<Int>()
        for i in 0..<40 {
            for blob in Self.blobs(falling(scene, at: 0.1 + Double(i) * pass)) where Self.isNear(blob) {
                ever.formUnion(blob.left...blob.right)
            }
        }
        #expect(Double(ever.count) > 0.8 * Double(Self.width), "\(ever.count) of \(Self.width) columns")
    }

    /// Thunder that falls as snow still lights the sky where the theme keeps its lightning, and does not where it
    /// turns it off.
    @Test func lightningStillFlashesOverSnowWhereTheThemeKeepsIt() throws {
        let lit = SIMD3(1.0, 0.953, 0.627) * 255 * 0.25
        func flashed(_ params: WeatherParams) throws -> Int {
            var doc = Self.doc()
            doc.layers[Self.weather].params = .weather(params)
            let image = render(try scene(Pin(cover: 1, precipitation: 3), doc: doc), layer: Self.weather, at: 12.05)
            var count = 0
            for y in 0..<Self.height {
                for x in 0..<Self.width {
                    let p = Self.pixel(image, x, y)
                    if abs(p.w - 64) <= 1 && Self.within(SIMD3(Double(p.x), Double(p.y), Double(p.z)), lit, 2) { count += 1 }
                }
            }
            return count
        }
        let kept = try flashed(WeatherParams(falls: .snow))
        #expect(kept > 2000, "\(kept) pixels are the flash's")
        #expect(try flashed(WeatherParams(lightning: false, falls: .snow)) == 0)
    }

    /// A streak that has fallen out starts again in another column. The nearest depth's lower ends are the only
    /// pixels stronger than the middle depth's 0.45: the columns that hold one differ two passes later (a pass is
    /// the window and a streak's length at 340 points a second), and over 24 passes far more columns have held one
    /// than the 11 in 100 that hold one at a time.
    @Test func aStreakFallsOnAnotherColumnNextPass() throws {
        let scene = try scene(Pin(wind: 0, precipitation: 2))
        func nearColumns(at t: TimeInterval) -> Set<Int> {
            let image = falling(scene, at: t)
            return Set((0..<image.width).filter { x in
                (0..<image.height).contains { Double(Self.pixel(image, x, $0).w) > 0.45 * 255 + 2 }
            })
        }
        let pass = (300.0 + 9) / 340
        let first = nearColumns(at: 0.1), later = nearColumns(at: 0.1 + 2 * pass)
        #expect(!first.isEmpty && first != later, "\(first.count) columns, \(later.count) two passes later")
        var ever = Set<Int>()
        for i in 0..<24 { ever.formUnion(nearColumns(at: 0.1 + Double(i) * pass)) }
        #expect(ever.count > Self.width * 2 / 5, "\(ever.count) columns in 24 passes, \(first.count) at once")
    }

    /// In thunder the sky lights up for 0.12 s every 6 s as solar-clawd's does (clouds.ts:189): a third of
    /// clouds.ts's columns, each down its whole height, by clouds.ts's mix of its pale yellow at 0.25. Light, so by
    /// alpha (R23), the same at every pixel of those columns, laid over a streak where one falls there; the other
    /// columns hold only their rain.
    @Test func lightningFlashes() throws {
        let scene = try scene(Pin(cover: 1, precipitation: 3))
        let flash = render(scene, layer: Self.weather, at: 12.05)
        let after = render(scene, layer: Self.weather, at: 13)
        #expect(Self.opaqueCount(flash) > Self.opaqueCount(after) + 2000)
        let lit = SIMD3(1.0, 0.953, 0.627) * 255 * 0.25
        var even = 0, drops = 0, plain = 0, clear = 0, other = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let p = Self.pixel(flash, x, y)
                let rgb = SIMD3(Double(p.x), Double(p.y), Double(p.z))
                let isFlash = abs(p.w - 64) <= 1 && Self.within(rgb, lit, 2)
                // A streak under the flash: the flash at 0.25 over the streak, which keeps 0.75 of its own alpha.
                let under = (Double(p.w) - 0.25 * 255) / 0.75
                let isDrop = p.w > 65 && Self.within(rgb, Self.rainColor * under / 255 * 0.75 + lit, 3)
                if isFlash {
                    even += 1
                } else if isDrop {
                    drops += 1
                } else if Self.isRain(p) {
                    plain += 1
                } else if p.w == 0 {
                    clear += 1
                } else {
                    other += 1
                }
            }
        }
        let all = Self.width * Self.height
        #expect(other == 0, "\(other) pixels neither the flash, a streak under it, a streak nor clear")
        #expect(drops > 20 && plain > 20, "\(drops) streaks under the flash, \(plain) beside it")
        #expect(even + drops > all / 5 && even + drops < all / 2, "\(even + drops) of \(all) lit")
        // Between flashes, only the rain.
        #expect(Self.notRain(after) == 0)
    }

    /// The lit pixels that are not the rain's colour.
    static func notRain(_ image: RGBAImage) -> Int {
        var count = 0
        for y in 0..<image.height {
            for x in 0..<image.width where pixel(image, x, y).w != 0 && !isRain(pixel(image, x, y)) { count += 1 }
        }
        return count
    }

    /// A theme can turn the lightning off in the weather layer's params: thunder then draws only its rain, at the
    /// moment the default flashes, and the default still flashes.
    @Test func lightningOffDrawsNoFlash() throws {
        func doc(_ params: WeatherParams?) -> SceneDoc {
            var doc = Self.doc()
            let k = doc.layers.firstIndex { $0.kind == .weather }!
            doc.layers[k].params = params.map { .weather($0) }
            return doc
        }
        let on = render(try scene(Pin(cover: 1, precipitation: 3), doc: doc(nil)), layer: Self.weather, at: 12.05)
        let quiet = render(try scene(Pin(cover: 1, precipitation: 3), doc: doc(WeatherParams(lightning: false))), layer: Self.weather, at: 12.05)
        #expect(Self.opaqueCount(on) > Self.opaqueCount(quiet) + 2000, "the default flashes")
        #expect(Self.opaqueCount(quiet) > 0 && Self.notRain(quiet) == 0, "no flash, only the rain")
    }

    static func within(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ by: Double) -> Bool {
        let d = a - b
        return max(abs(d.x), abs(d.y), abs(d.z)) <= by
    }

    // MARK: Splashes where the rain lands hard

    /// The doc with its weather layer's lands given, or none: one from (300, 100) to (400, 100) in layer pixels
    /// is 86 above the horizon's row 186.
    static func doc(lands: [RainLand]?, falls: WeatherParams.Falls? = nil) -> SceneDoc {
        var doc = Self.doc()
        doc.layers[Self.weather].params = .weather(WeatherParams(lands: lands, falls: falls))
        return doc
    }

    static let oneLand = [RainLand(from: Anchor(x: 300, y: 86), to: Anchor(x: 400, y: 86))]

    /// Where the weather layer with the land differs from the one without it, over the first 24 ticks.
    func splashes(
        _ pin: Pin, lands: [RainLand] = oneLand, textRight: Double? = nil, coarse: Bool = false,
        falls: WeatherParams.Falls? = nil
    ) throws -> [SIMD2<Int>] {
        let bare = try scene(pin, doc: Self.doc(lands: nil, falls: falls))
        let landed = try scene(pin, doc: Self.doc(lands: lands, falls: falls))
        func falling(_ scene: DocScene, tick: Int) -> RGBAImage {
            OffscreenRender.render(
                scene, renderer: renderer, width: Self.width, height: Self.height,
                frame: { _ in Self.frame(Double(tick) / 24, textRight: textRight) }, layers: [Self.weather], coarse: coarse)
        }
        return (0..<24).flatMap { Self.differences(falling(bare, tick: $0), falling(landed, tick: $0)) }
    }

    /// The rain splashes on the lines the theme names: a pixel a point above the line, then two a point out to
    /// the sides and two points up, then two another point out and a point up, a tick each. So a land along row
    /// 100 from column 300 to 400 changes only rows 98 and 99, within the 97...99 a splash may reach, and columns
    /// 298...402, and in a downpour, 0.022 × 1.7 splashes a point a tick, about ninety are born on it in a second.
    @Test func rainSplashesOnTheLands() throws {
        let found = try splashes(Pin(wind: 0, precipitation: 3))
        #expect(found.count > 100, "\(found.count) pixels differ")
        let outside = found.filter { !(97...99).contains($0.y) || !(298...402).contains($0.x) }
        #expect(outside.isEmpty, "\(outside.count) pixels differ outside the land's rows and columns: \(outside.prefix(4))")
        for row in 98...99 { #expect(found.contains { $0.y == row }, "none in row \(row)") }
        // Drizzle splashes less, and a still frame shows the splashes of time 0 whatever the clock says.
        let drizzle = try splashes(Pin(wind: 0, precipitation: 1))
        #expect(!drizzle.isEmpty && drizzle.count < found.count, "\(drizzle.count) in drizzle, \(found.count) in a downpour")
        let scene = try scene(Pin(wind: 0, precipitation: 3), doc: Self.doc(lands: Self.oneLand))
        #expect(render(scene, layer: Self.weather, at: 30, still: true) == render(scene, layer: Self.weather, at: 31, still: true))
        #expect(
            scene.revision(layer: Self.weather, frame: Self.frame(30, still: true))
                == scene.revision(layer: Self.weather, frame: Self.frame(31, still: true)))
    }

    /// A land may slope and run either way: from (400, 140) up and left to (340, 100) its splashes stand all along
    /// it, each pixel at most two out and two up from a pixel of the line. On the coarse grid they are splashes of
    /// its larger pixels, within two of those.
    @Test func aSlopedLandSplashesAlongItself() throws {
        let land = [RainLand(from: Anchor(x: 400, y: 46), to: Anchor(x: 340, y: 86))]
        let a = SIMD2(400.0, 140.0), b = SIMD2(340.0, 100.0)
        for (coarse, reach) in [(false, 3.5), (true, 7.5)] {
            let found = try splashes(Pin(wind: 0, precipitation: 3), lands: land, coarse: coarse)
            #expect(found.count > 60, "coarse \(coarse): \(found.count) pixels differ")
            let far = found.filter { p in
                let at = SIMD2(Double(p.x), Double(p.y)), ab = b - a
                let h = min(max(simd_dot(at - a, ab) / simd_dot(ab, ab), 0), 1)
                return simd_length(at - a - ab * h) > reach
            }
            #expect(far.isEmpty, "coarse \(coarse): \(far.count) pixels off the line: \(far.prefix(4))")
            #expect(found.contains { $0.x < 360 } && found.contains { $0.x > 380 }, "coarse \(coarse)")
        }
    }

    /// A splash's first pixel is rgb(226, 236, 255) at alpha 0.75 by day, premultiplied, and 0.62 of that by night.
    @Test func aSplashIsPaleAndWeakerByNight() throws {
        for (nightness, strength) in [(0.0, 1.0), (1.0, 0.62)] {
            let pin = Pin(nightness: nightness, wind: 0, precipitation: 3)
            let bare = try scene(pin, doc: Self.doc(lands: nil)), landed = try scene(pin, doc: Self.doc(lands: Self.oneLand))
            // The strongest pixel in the row above the line, where no streak falls under it.
            var strongest = SIMD4<Int>.zero
            for tick in 0..<24 {
                let image = falling(landed, at: Double(tick) / 24), dry = falling(bare, at: Double(tick) / 24)
                for x in 298...402 where Self.pixel(dry, x, 99).w == 0 && Self.pixel(image, x, 99).w > strongest.w {
                    strongest = Self.pixel(image, x, 99)
                }
            }
            let alpha = 0.75 * strength
            #expect(abs(Double(strongest.w) - alpha * 255) <= 2, "nightness \(nightness): alpha \(strongest.w)")
            let rgb = SIMD3(Double(strongest.x), Double(strongest.y), Double(strongest.z))
            #expect(Self.within(rgb, SIMD3(226, 236, 255) * alpha, 2), "nightness \(nightness): \(strongest)")
        }
    }

    /// Nothing splashes in the text: with its edge across the land no pixel left of it changes, some right of it
    /// do, and with the text to the window's edge there are none.
    @Test func splashesKeepRightOfTheText() throws {
        let found = try splashes(Pin(wind: 0, precipitation: 3), textRight: 330)
        #expect(found.contains { $0.x >= 330 }, "\(found.count) pixels differ")
        let inText = found.filter { $0.x < 330 }
        #expect(inText.isEmpty, "\(inText.count) pixels differ left of the text's edge")
        // Beside the edge they thin out as the rain does: fewer over its first 28 points than over the last 28.
        let beside = found.filter { (330..<358).contains($0.x) }.count, clear = found.filter { (372..<400).contains($0.x) }.count
        #expect(beside < clear, "\(beside) beside the edge, \(clear) clear of it")
        #expect(try splashes(Pin(wind: 0, precipitation: 3), textRight: 480).isEmpty)
    }

    /// A theme may say that all that falls is snow: drizzle, rain and thunder then fall as snow, none of it in the
    /// rain's colour, nothing splashes on the lands and the sea does not ring; without it the same weather is rain.
    @Test func whereAThemeSaysSnowTheRainFallsAsSnow() throws {
        let snowy = Self.doc(lands: nil, falls: .snow)
        for precipitation in 1...3 {
            let pin = Pin(wind: 0, precipitation: precipitation)
            let snow = render(try scene(pin, doc: snowy), layer: Self.weather)
            // A soft flake's faint rim may come within a level of the rain's colour; its body does not.
            var lit = 0, rainy = 0
            for y in 0..<Self.height {
                for x in 0..<Self.width where Self.pixel(snow, x, y).w != 0 {
                    lit += 1
                    if Self.pixel(snow, x, y).w > 32 && Self.isRain(Self.pixel(snow, x, y)) { rainy += 1 }
                }
            }
            #expect(lit > 0 && rainy == 0, "precipitation \(precipitation): \(rainy) of \(lit) pixels are the rain's")
            let rain = render(try scene(pin), layer: Self.weather)
            #expect(Self.opaqueCount(rain) > 0 && Self.notRain(rain) == 0, "precipitation \(precipitation): only rain")
        }
        #expect(try splashes(Pin(wind: 0, precipitation: 2), falls: .snow).isEmpty)
        #expect(try sea(Pin(precipitation: 2), doc: snowy) == sea(Pin(precipitation: 0), doc: snowy))
    }

    @Test func noSplashesInSnow() throws {
        #expect(try splashes(Pin(wind: 0, precipitation: 4)).isEmpty)
        #expect(try splashes(Pin(wind: 0, precipitation: 0)).isEmpty)
    }

    // MARK: The sea

    /// The rows that hold a ripple's dots: pixels lighter than their row's median water.
    static func rippleRows(_ image: RGBAImage, from: Int) -> Int {
        var rows = 0
        for y in from..<image.height {
            var lums: [Double] = []
            for x in 0..<image.width where pixel(image, x, y).w == 255 { lums.append(luminance(pixel(image, x, y))) }
            guard lums.count > 20 else { continue }
            let median = lums.sorted()[lums.count / 2]
            if lums.filter({ $0 > median + 4 / 255 }).count >= 3 { rows += 1 }
        }
        return rows
    }

    @Test func seaGrowsWithWind() throws {
        let calm = render(try scene(Pin(wind: 3)), layer: Self.sea, width: 960, height: 600)
        let gale = render(try scene(Pin(wind: 15)), layer: Self.sea, width: 960, height: 600)
        let horizon = 600 - 228
        let a = Self.rippleRows(calm, from: horizon), b = Self.rippleRows(gale, from: horizon)
        #expect(b > a, "\(b) vs \(a)")
        // Nothing above the horizon, none deeper than its fade, none left of where its fade starts.
        for image in [calm, gale] {
            #expect(Self.opaqueCount(image, rows: 0..<horizon) == 0)
            #expect(Self.opaqueCount(image, rows: (horizon + 49)..<600) == 0)
            #expect((0..<600).allSatisfy { y in (0..<595).allSatisfy { Self.pixel(image, $0, y).w == 0 } })
            #expect(Self.opaqueCount(image) > 3000)
        }
    }

    /// The sea's two fades are by alpha (ruling R38), so it reads as water to its end: along a row its alpha rises
    /// smoothly from where its fade starts, 0.62 of the width, to 0.78, as sea.ts's smoothstep does (at most 6 levels
    /// a pixel at 960), with no Bayer pattern; down a column it falls smoothly from 0.025 of the height to 0.08 (at
    /// most 24 levels a pixel). The ripples and the glitter change the water's colour, never its cover.
    @Test func seaFadesByAlpha() throws {
        let image = render(try scene(Pin(elevation: 6, progress: 0.8, wind: 15)), layer: Self.sea, width: 960, height: 600)
        let horizon = 600 - 228
        let across = [horizon + 3, horizon + 8].map { y in (0...200).map { SIMD2(760 - $0, y) } }
        let across1 = image.lightFadesSmoothly(along: across, partlyCovered: 200, step: 6)
        #expect(across1 == nil, "across: \(across1 ?? "")")
        let down = [900, 940].map { x in (0...60).map { SIMD2(x, horizon + $0) } }
        let down1 = image.lightFadesSmoothly(along: down, partlyCovered: 40, step: 24)
        #expect(down1 == nil, "down: \(down1 ?? "")")
        // Full water where both fades are done, and nothing left of the fade's start or below its end.
        #expect(Self.pixel(image, 900, horizon + 4).w == 255)
        #expect(Self.pixel(image, 590, horizon + 4).w == 0 && Self.pixel(image, 900, horizon + 50).w == 0)
    }

    @Test func glitterUnderTheSun() throws {
        let pin = Pin(elevation: 10, progress: 0.8)
        let image = render(try scene(pin), layer: Self.sea, width: 960, height: 600)
        let sunX = 960 * (0.56 + 0.39 * 0.8)
        // A column of the halftone is its pitch wide, 3 scene pixels: the mean of the drawn pixels over three
        // columns, so the dots' own lattice does not pick the brightest.
        var sums = [Double](repeating: 0, count: image.width), counts = [Int](repeating: 0, count: image.width)
        for x in 0..<image.width {
            for y in 0..<image.height where Self.pixel(image, x, y).w == 255 {
                sums[x] += Self.luminance(Self.pixel(image, x, y))
                counts[x] += 1
            }
        }
        var best = (x: -1, mean: -1.0)
        for x in 1..<(image.width - 1) {
            let count = counts[x - 1] + counts[x] + counts[x + 1]
            let mean = (sums[x - 1] + sums[x] + sums[x + 1]) / Double(max(count, 1))
            if count >= 30, mean > best.mean { best = (x, mean) }
        }
        #expect(abs(Double(best.x) + 0.5 - sunX) <= 4, "brightest column \(best.x), the sun at \(sunX)")
    }

    // MARK: Rings on the sea

    /// The sea layer alone at 960 × 600, with the text ending `textRight` points from the left.
    func sea(_ pin: Pin, at t: TimeInterval = 10, textRight: Double? = nil, doc: SceneDoc = Self.doc()) throws -> RGBAImage {
        OffscreenRender.render(
            try scene(pin, doc: doc), renderer: renderer, width: 960, height: 600,
            frame: { _ in Self.frame(t, width: 960, height: 600, textRight: textRight) }, layers: [Self.sea])
    }

    /// Where two images of one size differ at all.
    static func differences(_ a: RGBAImage, _ b: RGBAImage) -> [SIMD2<Int>] {
        var found: [SIMD2<Int>] = []
        for y in 0..<a.height {
            for x in 0..<a.width where pixel(a, x, y) != pixel(b, x, y) { found.append(SIMD2(x, y)) }
        }
        return found
    }

    /// Rain rings the sea where it lands: the sea in rain differs from the dry sea at the same moment, and only
    /// inside the sea's own box.
    @Test func ringsOnTheSeaInRain() throws {
        let dry = try sea(Pin(precipitation: 0)), wet = try sea(Pin(precipitation: 2))
        let rings = Self.differences(dry, wet)
        #expect(rings.count > 40, "\(rings.count) pixels differ")
        let box = try #require(try scene(Pin(precipitation: 2)).box(layer: Self.sea, frame: Self.frame(10, width: 960, height: 600)))
        let outside = rings.filter { $0.x < box.x0 || $0.x >= box.x1 || $0.y < box.y0 || $0.y >= box.y1 }
        #expect(outside.isEmpty, "\(outside.count) pixels differ outside \(box)")
    }

    /// A ring's alpha is multiplied by the sea's cover, so none shows where the sea has faded out.
    @Test func ringsFadeWithTheSea() throws {
        let dry = try sea(Pin(precipitation: 0)), wet = try sea(Pin(precipitation: 3))
        let rings = Self.differences(dry, wet)
        #expect(!rings.isEmpty)
        let bare = rings.filter { Self.pixel(dry, $0.x, $0.y).w == 0 }
        #expect(bare.isEmpty, "\(bare.count) pixels differ where the dry sea is clear")
    }

    /// Nothing rings in the text: no ring left of its right edge, rings right of it, and none at all where the
    /// text runs to the window's edge or past it.
    @Test func ringsKeepRightOfTheText() throws {
        let dry = try sea(Pin(precipitation: 0)), edge = 0.8 * 960
        var left = 0, right = 0
        for i in 0..<8 {
            let t = 10 + Double(i) / 4
            let rings = Self.differences(try sea(Pin(precipitation: 0), at: t), try sea(Pin(precipitation: 3), at: t, textRight: edge))
            left += rings.filter { Double($0.x) < edge }.count
            right += rings.filter { Double($0.x) >= edge }.count
        }
        #expect(left == 0, "\(left) pixels differ left of the text's edge")
        #expect(right > 40, "\(right) pixels differ right of it")
        for past in [960.0, 4000] {
            #expect(try sea(Pin(precipitation: 3), textRight: past) == dry, "edge \(past)")
        }
    }

    /// Where a theme says rain, real snow falls as the rain's middle amount: the weather draw is the rain's, with the
    /// chances the same doc gives under rain, it splashes on the lands, and the sea rings under it; without the
    /// word the same weather is snow.
    @Test func whereAThemeSaysRainTheSnowFallsAsRain() throws {
        func weather(_ pin: Pin, _ doc: SceneDoc, at t: Double = 10) throws -> WeatherDraw {
            let scene = try scene(pin, doc: doc)
            guard case .weather(let draw, _) = scene.engineDraw(layer: Self.weather, frame: Self.frame(t)) else {
                Issue.record("the weather layer draws no weather")
                throw CancellationError()
            }
            return draw
        }
        let rainy = Self.doc(lands: Self.oneLand, falls: .rain)
        let snow = try weather(Pin(wind: 0, precipitation: 4), rainy)
        let rain = try weather(Pin(wind: 0, precipitation: 2), rainy)
        #expect(snow.more.y == 0, "rain, not snow")
        #expect(snow.chances == rain.chances && snow.lengths == rain.lengths)
        #expect(snow.splash.w > 0, "its lands are counted")
        let plain = try weather(Pin(wind: 0, precipitation: 4), Self.doc(lands: Self.oneLand))
        #expect(plain.more.y == 1 && plain.splash.w == 0, "the same weather is snow without the word")
        let dry = try sea(Pin(precipitation: 0))
        #expect(try sea(Pin(precipitation: 4), doc: Self.doc(lands: nil, falls: .rain)) != dry, "the sea rings")
    }

    @Test func noRingsInSnow() throws {
        #expect(try sea(Pin(precipitation: 4)) == sea(Pin(precipitation: 0)))
    }

    /// Drizzle rings the sea less than a downpour.
    @Test func moreRainMoreRings() throws {
        let dry = try sea(Pin(precipitation: 0))
        let drizzle = Self.differences(dry, try sea(Pin(precipitation: 1))).count
        let downpour = Self.differences(dry, try sea(Pin(precipitation: 3))).count
        #expect(drizzle > 0 && downpour > drizzle, "\(downpour) in a downpour, \(drizzle) in drizzle")
    }

    // MARK: The beam

    @Test func beamStatesDiffer() throws {
        let off = render(try scene(Pin()), layer: Self.beam, at: 35)
        #expect(Self.opaqueCount(off) == 0)
        // At 960 × 600, the window the theme's checks render.
        let states = [Self.asking(30), Self.done(), Self.asking(150)]
        let moving = states.map { lit(try! scene(Pin()), $0, width: 960, height: 600) }
        for image in moving { #expect(Self.opaqueCount(image) > 50) }
        #expect(Self.differing(moving[0], moving[1]) >= 200, "\(Self.differing(moving[0], moving[1]))")
        #expect(Self.differing(moving[0], moving[2]) >= 200, "\(Self.differing(moving[0], moving[2]))")
        #expect(Self.differing(moving[1], moving[2]) >= 200, "\(Self.differing(moving[1], moving[2]))")
        // The same in a still frame, where asking and urgent stand at the same turn in the same orange and urgent
        // is only the stronger beam (sea.ts:150-151): a quarter more light along the wedge, which fades smoothly
        // (R23), so the two differ by less than a dot does.
        let stills = states.map { lit(try! scene(Pin()), $0, still: true, width: 960, height: 600) }
        #expect(Self.differing(stills[0], stills[1]) >= 200, "\(Self.differing(stills[0], stills[1]))")
        #expect(Self.differing(stills[0], stills[2], by: 8) >= 200, "\(Self.differing(stills[0], stills[2], by: 8))")
        #expect(Self.differing(stills[1], stills[2]) >= 200, "\(Self.differing(stills[1], stills[2]))")
    }

    /// A light that no longer sweeps (done, or a question past its first minutes) stands pointing right, out of the
    /// window and away from you, as solar-clawd's beam stands at the moment compare measures (scene time 20 s, 0.6
    /// rad/s: 12 rad, sea.ts:146): its flash solar-clawd's least, half
    /// a unit round the lantern (sea.ts:116-118), and its wedge running out past the right edge.
    @Test func aStandingLightPointsRightAsSolarClawds() throws {
        let scene = try scene(Pin())
        _ = scene.revision(layer: Self.man, frame: Self.frame(15, signals: Self.done()))
        let frame = Self.frame(35, signals: Self.done())
        let lantern = try #require(scene.lantern(BeamParams(), frame: frame, moment: scene.moment(for: frame)))
        #expect(lantern.lights.count == 1)
        let phase = lantern.lights[0].phase
        #expect(abs(phase - (12 - 2 * Double.pi)) < 1e-9, "phase \(phase)")
        #expect(cos(phase) > 0.8 && sin(phase) < 0, "across \(cos(phase)), toward \(sin(phase))")
    }

    /// Urgent is solar-clawd's hurried beam (sea.ts:144-152; ruling R21): once the question has waited 120 s the calm
    /// beam (0.6 rad/s, strength 0.75) fades over 2 s into the hurried one (1.2 rad/s, strength 1), both showing only
    /// during that fade. Standing still, urgent is the stronger beam.
    @Test func urgentIsMore() throws {
        func beams(_ signals: SceneSignals, at t: TimeInterval) throws -> Lantern {
            let scene = try scene(Pin())
            _ = scene.revision(layer: Self.man, frame: Self.frame(t - 20, signals: signals))
            let frame = Self.frame(t, signals: signals)
            return try #require(scene.lantern(BeamParams(), frame: frame, moment: scene.moment(for: frame)))
        }
        func turned(_ a: Lantern, _ b: Lantern, _ i: Int) -> Double {
            EngineUniforms.wrap(b.lights[i].phase - a.lights[i].phase, 2 * .pi)
        }
        // Asking: the calm beam alone.
        let calm = try (beams(Self.asking(30), at: 35), beams(Self.asking(30), at: 36))
        #expect(calm.0.lights.count == 1 && calm.0.lights[0].strength == 0.75 && calm.0.lights[0].amount == 1)
        #expect(abs(turned(calm.0, calm.1, 0) - 0.6) < 1e-9)
        // Urgent: the hurried beam alone, twice as fast and stronger.
        let hurried = try (beams(Self.asking(150), at: 35), beams(Self.asking(150), at: 36))
        #expect(hurried.0.lights.count == 1 && hurried.0.lights[0].strength == 1 && hurried.0.lights[0].amount == 1)
        #expect(abs(turned(hurried.0, hurried.1, 0) - 1.2) < 1e-9)
        // A second into the fade: both, half each.
        let fading = try beams(Self.asking(121), at: 35)
        #expect(fading.lights.count == 2)
        #expect(fading.lights.map { $0.amount } == [0.5, 0.5])
        #expect(abs(fading.lights[0].phase - calm.0.lights[0].phase) < 1e-9)
        #expect(abs(fading.lights[1].phase - hurried.0.lights[0].phase) < 1e-9)

        // At 36 s the calm beam points left and the hurried one right: the fade shows some of each.
        let calmImage = lit(try scene(Pin()), Self.asking(30), at: 36)
        let hurriedImage = lit(try scene(Pin()), Self.asking(150), at: 36)
        let fadeImage = lit(try scene(Pin()), Self.asking(121), at: 36)
        var onlyCalm = 0, onlyHurried = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width where Self.pixel(fadeImage, x, y).w != 0 {
                let c = Self.pixel(calmImage, x, y).w != 0, h = Self.pixel(hurriedImage, x, y).w != 0
                if c && !h { onlyCalm += 1 }
                if h && !c { onlyHurried += 1 }
            }
        }
        #expect(onlyCalm > 20 && onlyHurried > 20, "\(onlyCalm) of the calm beam's, \(onlyHurried) of the hurried one's")

        // The hurried beam is the stronger one. Each is caught pointing straight across into the window (a turn of
        // π: the calm one at 11π / 0.6 s, the hurried one at 23π / 1.2 s), where its wedge reaches furthest and its
        // flash, side on, is 0.35 of exp(−d / 0.5s), under 1 of 255 past 3 lantern sizes. Past those, the wedge is
        // all the light, and the hurried one's is 1 / 0.75 of the calm one's (sea.ts:150-151): the alpha summed.
        func across(_ signals: SceneSignals, at t: TimeInterval) throws -> Int {
            let scene = try scene(Pin())
            let image = lit(scene, signals, at: t, width: 960, height: 600)
            let frame = Self.frame(t, width: 960, height: 600, signals: signals)
            guard case .beam(let draw) = scene.engineDraw(layer: Self.beam, frame: frame) else {
                Issue.record("no beam at \(t)")
                return 0
            }
            #expect(draw.lights.first.place.z == -1, "pointing straight across at \(t)")
            let lantern = SIMD2(Double(draw.lights.first.place.x), Double(draw.lights.first.place.y))
            let far = 3 * Double(draw.light.w)
            var sum = 0
            for y in 0..<image.height {
                for x in 0..<image.width where simd_distance(SIMD2(Double(x) + 0.5, Double(y) + 0.5), lantern) > far {
                    sum += Self.pixel(image, x, y).w
                }
            }
            return sum
        }
        let a = try across(Self.asking(30), at: 11 * .pi / 0.6)
        let u = try across(Self.asking(150), at: 23 * .pi / 1.2)
        #expect(a > 5000, "the calm wedge: \(a)")
        #expect(Double(u) >= 1.2 * Double(a), "\(u) vs \(a): \(Double(u) / Double(max(a, 1)))")
    }

    @Test func beamStandsAfterSweep() throws {
        for signals in [Self.asking(400), Self.done()] {
            let scene = try scene(Pin())
            let a = lit(scene, signals, at: 35)
            let b = render(scene, layer: Self.beam, at: 36, signals: signals)
            #expect(Self.opaqueCount(a) > 200)
            #expect(a == b)
            #expect(scene.revision(layer: Self.beam, frame: Self.frame(36, signals: signals))
                == scene.revision(layer: Self.beam, frame: Self.frame(40, signals: signals)))
        }
        // While it sweeps it moves.
        let scene = try scene(Pin())
        let a = lit(scene, Self.asking(30), at: 35)
        let b = render(scene, layer: Self.beam, at: 36, signals: Self.asking(30))
        #expect(Self.differing(a, b) > 100, "\(Self.differing(a, b))")
    }

    /// The beam sizes from the base grid: on the coarse grid it stands where it does on the base one.
    @Test func coarseBeamStandsWhereItDoes() throws {
        let base = lit(try scene(Pin()), Self.asking(400))
        let coarse = lit(try scene(Pin()), Self.asking(400), coarse: true)
        #expect(Self.opaqueCount(coarse) > 200)
        let a = Self.centroid(base, rows: 0..<Self.height), b = Self.centroid(coarse, rows: 0..<Self.height)
        #expect(abs(a - b) < 4, "\(a) vs \(b)")
    }

    /// The lamp (ruling R31): while the light is on, the beam's layer fills the lamp's rect with the light's colour
    /// at 0.95, light by alpha, however the beam is turned, so the glass reads lit with the beam pointing straight
    /// away; the layer's box covers it. Off, nothing.
    @Test func lampFillsTheGlass() throws {
        let doc = Self.doc(beam: BeamParams(origin: "lantern", lamp: BeamLamp(x: -6, y: -8, w: 12, h: 10)))
        // The lantern stands at (400, 66), so the lamp runs from (394, 58) to (406, 68).
        let glass = (x: 394..<406, y: 58..<68)
        #expect(Self.opaqueCount(render(try scene(Pin(), doc: doc), layer: Self.beam, at: 35)) == 0)
        // Each beam pointing straight away, at a turn of 1.5π: the calm one at 0.6 rad/s, the hurried one at 1.2;
        // done stands where the sweep left it.
        let states: [(name: String, signals: SceneSignals, t: TimeInterval, color: String)] = [
            ("asking", Self.asking(30), (1.5 * .pi + 8 * .pi) / 0.6, BeamParams.defaultAsking),
            ("urgent", Self.asking(150), (1.5 * .pi + 16 * .pi) / 1.2, BeamParams.defaultUrgent),
            ("done", Self.done(), 35, BeamParams.defaultDone),
        ]
        for state in states {
            let scene = try scene(Pin(), doc: doc)
            let image = lit(scene, state.signals, at: state.t)
            let expected = SkyStops.rgb(state.color) * 255
            var dim = 0, off = 0
            for y in glass.y.dropFirst().dropLast() {
                for x in glass.x.dropFirst().dropLast() {
                    let p = Self.pixel(image, x, y)
                    if p.w < 242 { dim += 1 }
                    let shown = SIMD3(Double(p.x), Double(p.y), Double(p.z)) * 255 / Double(max(p.w, 1))
                    if simd_reduce_max(simd_abs(shown - expected)) > 4 { off += 1 }
                }
            }
            #expect(dim == 0 && off == 0, "\(state.name): \(dim) pixels dim, \(off) off colour")
            let box = try #require(scene.box(layer: Self.beam, frame: Self.frame(state.t, signals: state.signals)))
            #expect(
                box.x0 <= glass.x.lowerBound && box.y0 <= glass.y.lowerBound && box.x1 >= glass.x.upperBound
                    && box.y1 >= glass.y.upperBound, "\(state.name): \(box)")
        }
        // On the coarse grid the lamp is the same rect, on whole pixels of 2: the glass is full there too.
        let coarseScene = try scene(Pin(), doc: doc)
        let coarse = lit(coarseScene, Self.asking(30), at: states[0].t, coarse: true)
        let asking = SkyStops.rgb(BeamParams.defaultAsking) * 255
        for y in glass.y.dropFirst().dropLast() {
            for x in glass.x.dropFirst().dropLast() {
                let p = Self.pixel(coarse, x, y)
                let shown = SIMD3(Double(p.x), Double(p.y), Double(p.z)) * 255 / Double(max(p.w, 1))
                #expect(p.w >= 242 && simd_reduce_max(simd_abs(shown - asking)) <= 4, "coarse (\(x), \(y)): \(p)")
            }
        }
        // Without the lamp, the glass pointing away holds only the flash's faint middle.
        let bare = lit(try scene(Pin()), Self.asking(30), at: states[0].t)
        #expect(Self.pixel(bare, 400, 63).w < 128, "\(Self.pixel(bare, 400, 63))")
    }

    /// A beam with no ray (ruling R51): while the light is on, its layer fills the lamp in the light's colour and draws
    /// nothing else, at any turn and in every state, so a window glows steadily; its box is the lamp's. Off, nothing.
    @Test func noRayLightsOnlyTheLamp() throws {
        let doc = Self.doc(beam: BeamParams(origin: "lantern", lamp: BeamLamp(x: -6, y: -8, w: 12, h: 10), ray: false))
        let glass = (x: 394..<406, y: 58..<68)
        #expect(Self.opaqueCount(render(try scene(Pin(), doc: doc), layer: Self.beam, at: 35)) == 0)
        let states: [(name: String, signals: SceneSignals, t: TimeInterval, color: String)] = [
            ("asking toward you", Self.asking(30), (0.5 * .pi + 8 * .pi) / 0.6, BeamParams.defaultAsking),
            ("asking across", Self.asking(30), 8 * .pi / 0.6, BeamParams.defaultAsking),
            // On a whole second, where urgent's pulse (ruling R52) stands at its brightest.
            ("urgent", Self.asking(150), 44, BeamParams.defaultUrgent),
            ("done", Self.done(), 35, BeamParams.defaultDone),
        ]
        for state in states {
            let scene = try scene(Pin(), doc: doc)
            let image = lit(scene, state.signals, at: state.t)
            let expected = SkyStops.rgb(state.color) * 255
            var outside = 0, dim = 0
            for y in 0..<image.height {
                for x in 0..<image.width {
                    let p = Self.pixel(image, x, y)
                    let inLamp = glass.x.contains(x) && glass.y.contains(y)
                    if !inLamp && p.w > 0 { outside += 1 }
                    if inLamp && x > glass.x.lowerBound && x < glass.x.upperBound - 1 && y > glass.y.lowerBound
                        && y < glass.y.upperBound - 1
                    {
                        let shown = SIMD3(Double(p.x), Double(p.y), Double(p.z)) * 255 / Double(max(p.w, 1))
                        if p.w < 242 || simd_reduce_max(simd_abs(shown - expected)) > 4 { dim += 1 }
                    }
                }
            }
            #expect(outside == 0, "\(state.name): \(outside) pixels lit outside the lamp")
            #expect(dim == 0, "\(state.name): \(dim) pixels of the glass dim or off colour")
            let box = try #require(scene.box(layer: Self.beam, frame: Self.frame(state.t, signals: state.signals)))
            #expect(box.x0 >= glass.x.lowerBound - 2 && box.x1 <= glass.x.upperBound + 2, "\(state.name): \(box)")
            #expect(box.y0 >= glass.y.lowerBound - 2 && box.y1 <= glass.y.upperBound + 2, "\(state.name): \(box)")
        }
    }

    /// A lamp-only urgent pulses (ruling R52): its glass swells and falls once a second, from the full lamp on the whole
    /// second to half of it on the half, so it reads in the corner of the eye as a rayed urgent's faster sweep does;
    /// asking and done stand steady, and their layer is not redrawn as the clock runs. A still frame shows the full
    /// lamp. With a ray, urgent's lamp stays full.
    @Test func aLampOnlyUrgentPulses() throws {
        let doc = Self.doc(beam: BeamParams(origin: "lantern", lamp: BeamLamp(x: -6, y: -8, w: 12, h: 10), ray: false))
        // The glass's middle, well inside the lamp's antialiased edge.
        func glass(_ image: RGBAImage) -> Int { Int(Self.pixel(image, 400, 63).w) }

        let urgent = Self.asking(150)
        let full = glass(lit(try scene(Pin(), doc: doc), urgent, at: 44))
        let half = glass(lit(try scene(Pin(), doc: doc), urgent, at: 44.5))
        let quarter = glass(lit(try scene(Pin(), doc: doc), urgent, at: 44.25))
        #expect(full >= 242, "\(full)")
        #expect(abs(half - full / 2) <= 6, "half a second on: \(half) against \(full)")
        #expect(quarter < full - 30 && quarter > half + 30, "a quarter second on, between: \(quarter)")
        let still = glass(lit(try scene(Pin(), doc: doc), urgent, at: 44.5, still: true))
        #expect(still >= 242, "a still frame shows the full lamp: \(still)")

        for (name, signals) in [("asking", Self.asking(30)), ("done", Self.done())] {
            let scene = try scene(Pin(), doc: doc)
            let a = glass(lit(scene, signals, at: 44)), b = glass(lit(scene, signals, at: 44.5))
            #expect(a == b && a >= 242, "\(name): \(a) then \(b)")
            #expect(scene.revision(layer: Self.beam, frame: Self.frame(44, signals: signals))
                == scene.revision(layer: Self.beam, frame: Self.frame(44.5, signals: signals)), "\(name) is not redrawn")
        }
        let pulsing = try scene(Pin(), doc: doc)
        #expect(pulsing.revision(layer: Self.beam, frame: Self.frame(44, signals: urgent))
            != pulsing.revision(layer: Self.beam, frame: Self.frame(44.5, signals: urgent)), "urgent is redrawn as it pulses")

        let rayed = Self.doc(beam: BeamParams(origin: "lantern", lamp: BeamLamp(x: -6, y: -8, w: 12, h: 10)))
        let steady = glass(lit(try scene(Pin(), doc: rayed), urgent, at: (1.5 * .pi + 16 * .pi) / 1.2 + 0.5))
        #expect(steady >= 242, "a rayed urgent's lamp stays full: \(steady)")
    }

    /// The lantern's light lies on the water under its place while it is lit.
    @Test func lanternGlittersOnTheSea() throws {
        let pin = Pin(elevation: -20, isDay: false, progress: 0.3, nightness: 1)
        let dark = render(try scene(pin), layer: Self.sea, at: 35, width: 960, height: 600)
        let glowing = lit(try scene(pin), Self.asking(400), layer: Self.sea, width: 960, height: 600)
        // The lantern is 80 from the right: x 880.
        var changed = 0, far = 0
        for y in 0..<600 {
            for x in 0..<960 {
                let d = Self.pixel(dark, x, y) &- Self.pixel(glowing, x, y)
                guard max(abs(d.x), abs(d.y), abs(d.z), abs(d.w)) > 8 else { continue }
                if abs(x - 880) < 30 { changed += 1 } else if abs(x - 880) > 120 { far += 1 }
            }
        }
        #expect(changed > 20, "\(changed)")
        #expect(changed > 4 * far, "\(changed) near, \(far) far")
    }

    // MARK: Fire and smoke

    @Test func fireFlickersAtTwelve() throws {
        let scene = try scene(Pin())
        let f0 = render(scene, layer: Self.fire, at: 10)
        let f1 = render(scene, layer: Self.fire, at: 10 + 1 / 24)
        let f2 = render(scene, layer: Self.fire, at: 10 + 2 / 24)
        #expect(Self.opaqueCount(f0) > 10)
        #expect(f0 == f1)
        #expect(f0 != f2)
    }

    @Test func fireAndSmokeFollowTheirAtoms() throws {
        let compacting = StateCondition(all: ["compacting"])
        let scene = try scene(
            Pin(), doc: Self.doc(fire: FireParams(at: "grill", when: compacting), smoke: SmokeParams(at: "grill", when: compacting)))
        #expect(Self.opaqueCount(render(scene, layer: Self.fire)) == 0)
        #expect(Self.opaqueCount(render(scene, layer: Self.smoke)) == 0)
        var signals = SceneSignals()
        signals.compactingSince = Self.date.addingTimeInterval(-5)
        #expect(Self.opaqueCount(render(scene, layer: Self.fire, signals: signals)) > 10)
        #expect(Self.opaqueCount(render(scene, layer: Self.smoke, signals: signals)) > 10)
        // The fire stands on its place: its foot is the grill's row, 10 above the horizon.
        let fire = render(scene, layer: Self.fire, signals: signals)
        #expect(Self.opaqueCount(fire, rows: (Self.horizonRow - 9)..<Self.height) == 0)
    }

    /// A fire layer with its own smoke draws the fire and, over it, the smoke as a smoke layer of the same params
    /// would, each by its own atoms: one layer for a grill's fire and smoke.
    @Test func aFireLayerDrawsItsSmoke() throws {
        let compacting = StateCondition(all: ["compacting"])
        let smoke = SmokeParams(at: "grill", when: compacting)
        let both = try scene(Pin(), doc: Self.doc(fire: FireParams(at: "grill", smoke: smoke), smoke: smoke))
        #expect(Self.opaqueCount(render(both, layer: Self.smoke)) == 0)
        let calm = render(both, layer: Self.fire)
        let plain = render(try scene(Pin()), layer: Self.fire)
        #expect(calm == plain, "the smoke's atoms do not hold, so the fire alone")
        var signals = SceneSignals()
        signals.compactingSince = Self.date.addingTimeInterval(-5)
        let together = render(both, layer: Self.fire, signals: signals)
        let alone = render(both, layer: Self.smoke, signals: signals)
        #expect(Self.opaqueCount(alone) > 50)
        #expect(Self.opaqueCount(together) > Self.opaqueCount(plain))
        // Above the fire's box the smoke is as a smoke layer draws it.
        var same = true
        for y in 0..<(Self.horizonRow - 10 - 30) {
            for x in 0..<Self.width where Self.pixel(together, x, y) != Self.pixel(alone, x, y) { same = false }
        }
        #expect(same)
        // The fire is under it: where no smoke lies, the fire's pixels are the fire's.
        var fire = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width where Self.pixel(alone, x, y).w == 0 && Self.pixel(plain, x, y).w != 0 {
                fire += 1
                #expect(Self.pixel(together, x, y) == Self.pixel(plain, x, y))
            }
        }
        #expect(fire > 10)
    }

    /// A fire's "lit" (ruling R31) reads the lantern as the director has it: none while it is off, burning once lit.
    @Test func fireFollowsTheLantern() throws {
        let scene = try scene(Pin(), doc: Self.doc(fire: FireParams(at: "grill", when: StateCondition(all: ["lit"]))))
        #expect(Self.opaqueCount(render(scene, layer: Self.fire)) == 0)
        #expect(Self.opaqueCount(lit(scene, Self.asking(30), layer: Self.fire)) > 10)
    }

    /// An engine layer's at:<place> asks the walker which place he is at: with no routine and no paths he stands at
    /// the first place by name, the grill, so the fire burns while it asks for the grill and never while it asks for
    /// the keeper's place, where he never goes.
    @Test func fireAsksWhereHeStands() throws {
        let here = try scene(Pin(), doc: Self.doc(fire: FireParams(at: "grill", when: StateCondition(all: ["at:grill"]))))
        _ = here.revision(layer: Self.man, frame: Self.frame(10))
        #expect(Self.opaqueCount(render(here, layer: Self.fire, at: 11)) > 10)
        let there = try scene(Pin(), doc: Self.doc(fire: FireParams(at: "grill", when: StateCondition(all: ["at:keeper"]))))
        _ = there.revision(layer: Self.man, frame: Self.frame(10))
        #expect(Self.opaqueCount(render(there, layer: Self.fire, at: 11)) == 0)
    }

    /// In a gale the smoke is laid over, and fades out 2.85 sizes right of where it rises (here 1.95 units of 5,
    /// x 200 + 27.8), and in just under it (y 176 + 0.5 sizes), as fyr's grill smoke does (catch.ts:296-305).
    @Test func smokeFadesAsTheGrillsDoes() throws {
        let smoke = render(try scene(Pin(wind: 20)), layer: Self.smoke, at: 17)
        #expect(Self.opaqueCount(smoke) > 50)
        var right = 0
        for y in 0..<Self.height {
            for x in 228..<Self.width where Self.pixel(smoke, x, y).w != 0 { right += 1 }
        }
        #expect(right == 0)
        #expect(Self.opaqueCount(smoke, rows: 181..<Self.height) == 0)
        // Laid over: most of it is right of where it rises.
        var east = 0, west = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width where Self.pixel(smoke, x, y).w != 0 {
                if x >= 200 { east += 1 } else { west += 1 }
            }
        }
        #expect(east > west, "\(east) east, \(west) west")
    }

    // MARK: Fades

    /// The fire and the smoke fade by dither or halftone; the clouds' bodies, the sea's edges, the rain and the
    /// snow fade by alpha (R38: `cloudsAreTheMix`, `seaFadesByAlpha`; `rainFadesByAlpha`, `snowFadesByAlpha`); the
    /// lantern's light is
    /// light and fades by alpha
    /// as solar-clawd's does (R23): out from the lantern its beam and its flash only fade, with no Bayer pattern,
    /// calm, done and urgent, and while one beam fades into the other.
    @Test func fadesAreNotAlpha() throws {
        let cloudy = try scene(Pin(cover: 1, precipitation: 2))
        let images = [
            ("fire", render(cloudy, layer: Self.fire)),
            ("smoke", render(cloudy, layer: Self.smoke)),
        ]
        for (name, image) in images {
            #expect(Self.opaqueCount(image) > 0, "\(name) draws nothing")
            #expect(image.partialAlphaAwayFromEdges() == 0, "\(name)")
        }
        for (name, signals, t) in [
            ("asking", Self.asking(30), 35.0), ("done", Self.done(), 35), ("urgent", Self.asking(150), 35),
            ("fading", Self.asking(121), 36), ("asking toward you", Self.asking(30), 33),
        ] {
            let scene = try scene(Pin())
            let image = lit(scene, signals, at: t)
            guard case .beam(let draw) = scene.engineDraw(layer: Self.beam, frame: Self.frame(t, signals: signals)) else {
                Issue.record("\(name): no beam")
                continue
            }
            let lantern = SIMD2(Int(draw.lights.first.place.x), Int(draw.lights.first.place.y))
            let rays = RGBAImage.rays(from: lantern, near: 1, far: Self.width)
            // The flash, at most 0.9, falls as exp(−d / 0.5s) at its steepest (turned side on): by 0.9 × (1 −
            // exp(−√2 / 0.5s)) a diagonal pixel. The wedge's side is a smoothstep over 0.65 of its spread, which by
            // the lantern is under a pixel, so the wedge, at most 0.5, can fall by all of itself in one.
            let s = Double(draw.light.w)
            let fall = Int((0.9 * (1 - exp(-2.0.squareRoot() / (0.5 * s))) + 0.5) * 255) + 1
            let light = image.lightFadesSmoothly(along: rays, partlyCovered: 40, step: fall)
            #expect(light == nil, "\(name): \(light ?? "")")
        }
    }

    // MARK: Revisions and layouts

    /// In rain and in snow.
    @Test func stillFramesDoNotChurn() throws {
        for precipitation in [2, 4] {
            let scene = try scene(Pin(elevation: 6, progress: 0.8, cover: 1, wind: 15, precipitation: precipitation))
            let signals = Self.asking(30)
            _ = scene.revision(layer: Self.man, frame: Self.frame(0, signals: signals))
            for layer in [Self.clouds, Self.weather, Self.sea, Self.beam, Self.fire, Self.smoke] {
                let a = scene.revision(layer: layer, frame: Self.frame(30, still: true, signals: signals))
                let b = scene.revision(layer: layer, frame: Self.frame(31, still: true, signals: signals))
                #expect(a == b, "precipitation \(precipitation), layer \(layer)")
                let c = scene.revision(layer: layer, frame: Self.frame(32, signals: signals))
                let d = scene.revision(layer: layer, frame: Self.frame(33, signals: signals))
                #expect(c != d, "precipitation \(precipitation), layer \(layer) moves")
            }
        }
    }

    /// A shader's buffer against the Swift struct it is given: its size, its members' names and their offsets.
    func checkLayout(
        _ vertex: String, _ fragment: String, index: Int, stride: Int, offsets: [String: Int?], pointer: Bool = false
    ) throws {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = renderer.library.makeFunction(name: vertex)
        descriptor.fragmentFunction = renderer.library.makeFunction(name: fragment)
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor, options: [.bufferTypeInfo])
        let bindings = try #require(reflection).fragmentBindings
        let found = bindings.first { $0.index == index && $0.type == .buffer } as? MTLBufferBinding
        let binding = try #require(found, "\(fragment) buffer \(index)")
        if !pointer { #expect(binding.bufferDataSize == stride, "\(fragment) buffer \(index)") }
        let type = try #require(pointer ? binding.bufferPointerType?.elementStructType() : binding.bufferStructType)
        if pointer { #expect(binding.bufferPointerType?.dataSize == stride, "\(fragment) buffer \(index) stride") }
        #expect(Set(type.members.map(\.name)) == Set(offsets.keys), "\(fragment)")
        for member in type.members { #expect(offsets[member.name] == member.offset, "\(fragment).\(member.name)") }
    }

    @Test func seaParamsLayoutsMatch() throws {
        try checkLayout(
            "scene_sea_vertex", "scene_sea_fragment", index: 1, stride: MemoryLayout<SeaDraw>.stride,
            offsets: [
                "sky": MemoryLayout<SeaDraw>.offset(of: \.sky), "box": MemoryLayout<SeaDraw>.offset(of: \.box),
                "look": MemoryLayout<SeaDraw>.offset(of: \.look), "water": MemoryLayout<SeaDraw>.offset(of: \.water),
                "freq": MemoryLayout<SeaDraw>.offset(of: \.freq), "phases": MemoryLayout<SeaDraw>.offset(of: \.phases),
                "glint": MemoryLayout<SeaDraw>.offset(of: \.glint), "glintInk": MemoryLayout<SeaDraw>.offset(of: \.glintInk),
                "lights": MemoryLayout<SeaDraw>.offset(of: \.lights), "lightOn": MemoryLayout<SeaDraw>.offset(of: \.lightOn),
                "glow": MemoryLayout<SeaDraw>.offset(of: \.glow), "turn": MemoryLayout<SeaDraw>.offset(of: \.turn),
                "rain": MemoryLayout<SeaDraw>.offset(of: \.rain),
            ])
        try checkLayout(
            "scene_sea_vertex", "scene_sea_fragment", index: 2, stride: MemoryLayout<SIMD4<Float>>.stride,
            offsets: ["v": 0], pointer: true)
    }

    @Test func weatherParamsLayoutsMatch() throws {
        try checkLayout(
            "scene_clouds_vertex", "scene_clouds_fragment", index: 1, stride: MemoryLayout<CloudsDraw>.stride,
            offsets: [
                "sky": MemoryLayout<CloudsDraw>.offset(of: \.sky), "aurora": MemoryLayout<CloudsDraw>.offset(of: \.aurora),
                "look": MemoryLayout<CloudsDraw>.offset(of: \.look), "topInk": MemoryLayout<CloudsDraw>.offset(of: \.topInk),
                "underInk": MemoryLayout<CloudsDraw>.offset(of: \.underInk), "grey": MemoryLayout<CloudsDraw>.offset(of: \.grey),
                "white": MemoryLayout<CloudsDraw>.offset(of: \.white), "shade": MemoryLayout<CloudsDraw>.offset(of: \.shade),
                "gold": MemoryLayout<CloudsDraw>.offset(of: \.gold), "turns": MemoryLayout<CloudsDraw>.offset(of: \.turns),
                "box": MemoryLayout<CloudsDraw>.offset(of: \.box), "more": MemoryLayout<CloudsDraw>.offset(of: \.more),
                "saucer": MemoryLayout<CloudsDraw>.offset(of: \.saucer),
            ])
        try checkLayout(
            "scene_clouds_vertex", "scene_clouds_fragment", index: 2, stride: MemoryLayout<CloudSlot>.stride,
            offsets: [
                "at": MemoryLayout<CloudSlot>.offset(of: \.at), "radii": MemoryLayout<CloudSlot>.offset(of: \.radii),
                "more": MemoryLayout<CloudSlot>.offset(of: \.more), "ids": MemoryLayout<CloudSlot>.offset(of: \.ids),
                "box": MemoryLayout<CloudSlot>.offset(of: \.box),
            ], pointer: true)
        try checkLayout(
            "scene_full_target_vertex", "scene_weather_fragment", index: 1, stride: MemoryLayout<WeatherDraw>.stride,
            offsets: [
                "look": MemoryLayout<WeatherDraw>.offset(of: \.look), "more": MemoryLayout<WeatherDraw>.offset(of: \.more),
                "color": MemoryLayout<WeatherDraw>.offset(of: \.color), "flash": MemoryLayout<WeatherDraw>.offset(of: \.flash),
                "chances": MemoryLayout<WeatherDraw>.offset(of: \.chances), "lengths": MemoryLayout<WeatherDraw>.offset(of: \.lengths),
                "falls": MemoryLayout<WeatherDraw>.offset(of: \.falls), "strengths": MemoryLayout<WeatherDraw>.offset(of: \.strengths),
                "box": MemoryLayout<WeatherDraw>.offset(of: \.box), "splash": MemoryLayout<WeatherDraw>.offset(of: \.splash),
                "splashes": MemoryLayout<WeatherDraw>.offset(of: \.splashes), "lands": MemoryLayout<WeatherDraw>.offset(of: \.lands),
                "landsBox": MemoryLayout<WeatherDraw>.offset(of: \.landsBox),
                "sways": MemoryLayout<WeatherDraw>.offset(of: \.sways), "periods": MemoryLayout<WeatherDraw>.offset(of: \.periods),
            ])
        #expect(MemoryLayout<RainLines>.stride == SceneDocReader.Caps.rainLands * MemoryLayout<SIMD4<Float>>.stride)
        try checkLayout(
            "scene_beam_vertex", "scene_beam_fragment", index: 1, stride: MemoryLayout<BeamDraw>.stride,
            offsets: [
                "light": MemoryLayout<BeamDraw>.offset(of: \.light), "more": MemoryLayout<BeamDraw>.offset(of: \.more),
                "lights": MemoryLayout<BeamDraw>.offset(of: \.lights), "box": MemoryLayout<BeamDraw>.offset(of: \.box),
                "lamp": MemoryLayout<BeamDraw>.offset(of: \.lamp),
            ])
        #expect(MemoryLayout<BeamLights>.offset(of: \.second) == MemoryLayout<BeamLight>.stride)
        #expect(MemoryLayout<BeamLight>.offset(of: \.look) == 16 && MemoryLayout<BeamLight>.stride == 32)
        try checkLayout(
            "scene_fire_vertex", "scene_fire_fragment", index: 1, stride: MemoryLayout<FireDraw>.stride,
            offsets: [
                "foot": MemoryLayout<FireDraw>.offset(of: \.foot), "heights": MemoryLayout<FireDraw>.offset(of: \.heights),
                "more": MemoryLayout<FireDraw>.offset(of: \.more), "turns": MemoryLayout<FireDraw>.offset(of: \.turns),
                "box": MemoryLayout<FireDraw>.offset(of: \.box),
            ])
        try checkLayout(
            "scene_smoke_vertex", "scene_smoke_fragment", index: 1, stride: MemoryLayout<SmokeDraw>.stride,
            offsets: [
                "from": MemoryLayout<SmokeDraw>.offset(of: \.from), "more": MemoryLayout<SmokeDraw>.offset(of: \.more),
                "color": MemoryLayout<SmokeDraw>.offset(of: \.color), "turn": MemoryLayout<SmokeDraw>.offset(of: \.turn),
                "fade": MemoryLayout<SmokeDraw>.offset(of: \.fade), "box": MemoryLayout<SmokeDraw>.offset(of: \.box),
            ])
    }

    // MARK: Cost

    /// The sea and the beam at full screen, in a storm at dusk with the beam urgent and sweeping: each drawn 240
    /// times after 24 to warm up, each frame in its own command buffer, timed by gpuEndTime − gpuStartTime. The
    /// sum of the two medians must be at most 1.0 ms and of the two slowest at most 1.6 ms. Only with
    /// COZYDEV_GPU_TIMING=1, so a busy machine does not fail `swift test` on time.
    /// The clouds, the rain, the fire and the smoke are timed the same way and printed, for the whole scene's
    /// estimate; only the sea and the beam have a target.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["COZYDEV_GPU_TIMING"] == "1"))
    func seaAndBeamFitFullScreen() throws {
        let width = 1512, height = 982
        let scene = try scene(
            Pin(elevation: 4, progress: 0.9, greyness: 0.4, cover: 0.8, wind: 20, precipitation: 3, stormAmount: 1))
        var signals = Self.asking(150)
        signals.compactingSince = Self.date.addingTimeInterval(-5)
        _ = scene.revision(layer: Self.man, frame: Self.frame(0, width: width, height: height, signals: signals))
        let textures = LayerTextures(device: renderer.device)
        textures.resize(base: (width, height), coarse: (width / 2, height / 2), specs: scene.layers, useCoarse: false)
        var results: [(median: Double, max: Double)] = []
        let layers = [
            ("sea", Self.sea), ("beam", Self.beam), ("clouds", Self.clouds), ("thunder", Self.weather), ("fire", Self.fire),
            ("smoke", Self.smoke),
        ]
        for (name, layer) in layers {
            // A layer that drew nothing would time only its clear.
            let first = Self.frame(20, width: width, height: height, signals: signals)
            #expect(scene.engineDraw(layer: layer, frame: first) != .nothing, "\(name) draws nothing")
            var times: [Double] = []
            for i in 0..<(24 + 240) {
                let frame = Self.frame(20 + Double(i) / 24, width: width, height: height, signals: signals)
                _ = scene.revision(layer: layer, frame: frame)
                let buffer = try #require(renderer.queue.makeCommandBuffer())
                let pass = MTLRenderPassDescriptor()
                pass.colorAttachments[0].texture = textures.texture(layer)
                pass.colorAttachments[0].loadAction = .clear
                pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
                pass.colorAttachments[0].storeAction = .store
                let encoder = try #require(buffer.makeRenderCommandEncoder(descriptor: pass))
                scene.encode(layer: layer, frame: frame, into: encoder)
                encoder.endEncoding()
                buffer.commit()
                buffer.waitUntilCompleted()
                if i >= 24 { times.append((buffer.gpuEndTime - buffer.gpuStartTime) * 1000) }
            }
            times.sort()
            results.append((times[120], times[239]))
            print(String(format: "GPU %@ at %d × %d: median %.3f ms, max %.3f ms (n 240)", name, width, height,
                         times[120], times[239]))
        }
        let medians = results[0].median + results[1].median, maxima = results[0].max + results[1].max
        print(String(format: "GPU sea + beam: medians %.3f ms (target ≤ 1.0), maxima %.3f ms (target ≤ 1.6)", medians, maxima))
        #expect(medians <= 1.0)
        #expect(maxima <= 1.6)
    }
}
