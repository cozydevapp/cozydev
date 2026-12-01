import Testing
import Foundation
import Metal
import simd
import CozyCore
@testable import SceneEngine

/// The engine's events: each test renders one layer offscreen at 960 × 600 scene pixels (the window the theme's
/// checks use) unless it says otherwise, with the world pinned by `adjustWorld` and the window's signals given with
/// the frame.
@Suite struct EventShaderTests {
    static let width = 960, height = 600
    /// 0.38 of the height from the bottom, solar-clawd's 0.62 from the top: row 600 − 228.
    static let horizonRow = 372
    static let sky = 0, behind = 1, front = 2, beam = 3, man = 4
    static let date = Date(timeIntervalSince1970: 1_792_400_000)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    static func doc(ground: String? = nil, unit: Double? = nil, without: [String]? = nil) -> SceneDoc {
        SceneDoc(
            name: "events", title: "Events", author: "cozydev", version: "1", license: "MIT", horizon: 0.38, unit: unit,
            rim: [RimStop(elevation: 0, alpha: 0.5)], palettes: [:],
            places: ["home": Anchor(x: 20, y: 0), "rocks": Anchor(x: 300, y: 40, fromRight: true)],
            alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "sky", kind: .sky, cadence: 24),
                LayerDoc(name: "behind", kind: .eventsBehind, cadence: 1, params: .events(EventsParams())),
                LayerDoc(name: "front", kind: .eventsFront, cadence: 1, params: .events(EventsParams(ground: ground, without: without))),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
                LayerDoc(name: "man", kind: .man, cadence: 1),
            ])
    }

    /// A world with nothing up unless the test says, by day and clear.
    struct Pin {
        var elevation = 30.0
        var nightness = 0.0
        var events: [ActiveEvent] = []
        var skyDays: [ActiveSkyDay] = []
        var rainbow = false
        var comet: SkyPosition?
        var iss: ISSPass?
        /// Where the comet stands at the snapshot's date, when it moves with the sky.
        var cometAt: ((Date) -> SkyPosition)?

        static func night() -> Pin { Pin(elevation: -20, nightness: 1) }

        func apply(_ world: inout WorldSnapshot) {
            world.sun = SkyPosition(elevation: elevation, azimuth: elevation > 0 ? 180 : 0)
            world.arc = DayArc(isDay: elevation > 0, progress: 0.4)
            world.nightness = nightness
            world.greyness = 0
            world.cover = 0
            world.wind = 3
            world.precipitation = 0
            world.aurora = 0
            world.moon = MoonState(position: SkyPosition(elevation: -30, azimuth: 0), illumination: 0.5, isWaxing: true)
            world.events = events
            world.skyDays = skyDays
            world.rainbow = rainbow
            world.comet = cometAt.map { $0(world.date) } ?? comet
            world.iss = iss
        }
    }

    /// The world's clock pinned at `pinnedAt` (the frames' date unless said), or not at all.
    func scene(
        _ pin: Pin, pinned: Bool = true, pinnedAt: Date = date, ground: String? = nil, unit: Double? = nil,
        without: [String]? = nil
    ) throws -> DocScene {
        let data = try JSONEncoder().encode(Self.doc(ground: ground, unit: unit, without: without))
        let doc = try SceneDocReader.read(data).get()
        let scene = DocScene(doc: doc, world: { WorldInputs() }, pinnedDate: pinned ? { pinnedAt } : nil)
        scene.adjustWorld = { pin.apply(&$0) }
        try scene.prepare(renderer)
        return scene
    }

    static func frame(
        _ t: TimeInterval, width: Int = width, height: Int = height, still: Bool = false,
        signals: SceneSignals = SceneSignals(), date: Date = date
    ) -> SceneFrame {
        SceneFrame(width: width, height: height, time: t, date: date, still: still, light: false, view: 1, signals: signals)
    }

    func render(
        _ scene: DocScene, layer: Int, at t: TimeInterval = 10, width: Int = width, height: Int = height,
        still: Bool = false, signals: SceneSignals = SceneSignals(), date: Date = date, coarse: Bool = false
    ) -> RGBAImage {
        OffscreenRender.render(
            scene, renderer: renderer, width: width, height: height,
            frame: { _ in Self.frame(t, width: width, height: height, still: still, signals: signals, date: date) },
            layers: [layer], coarse: coarse)
    }

    // MARK: Every kind at a share of its length

    /// The lengths the engine's schedules and days give (SkyEvents.engine, SwedishCalendar.skyDays); the
    /// satellite, only ever forced in solar-clawd (events.ts:122), gets a minute.
    static func length(_ kind: EngineEvent) -> Double {
        if let schedule = SkyEvents.engine.first(where: { $0.kind == kind.rawValue }) { return schedule.seconds }
        switch kind {
        case .shootingStar: return 0.9
        case .satellite: return 60
        case .witch, .luciaTrain: return 180
        case .sleigh: return 120
        default: return 0
        }
    }

    static let nightKinds: Set<EngineEvent> = [
        .shootingStar, .satellite, .iss, .comet, .constellation, .christmasStar, .witch, .luciaTrain, .fireworks, .sleigh,
    ]

    /// The world and the signals with one event of `kind` up at `share` of its length; a lasting day, the
    /// rainbow and the ISS have no length, and `clock(share)` moves their clock instead.
    static func moment(_ kind: EngineEvent, at share: Double) -> (pin: Pin, signals: SceneSignals) {
        var pin = nightKinds.contains(kind) ? Pin.night() : Pin()
        var signals = SceneSignals()
        let length = Self.length(kind)
        let seed = 357
        switch kind {
        case .confetti:
            signals.milestoneAt = date.addingTimeInterval(-20 * share)
        case .rainbow:
            pin.rainbow = true
        case .iss:
            pin.iss = ISSPass(
                position: SkyPosition(elevation: 60, azimuth: 200), trail: SkyPosition(elevation: 48, azimuth: 235))
        case .witch, .luciaTrain, .sleigh:
            pin.skyDays = [
                ActiveSkyDay(
                    day: SkyDay(rawValue: kind.rawValue)!, seed: seed, strength: share, age: share * length,
                    length: length)
            ]
        case .feathers, .flag, .maypole, .christmasStar, .fireworks:
            pin.skyDays = [ActiveSkyDay(day: SkyDay(rawValue: kind.rawValue)!, seed: 26, strength: 1)]
        case .comet:
            pin.events = [ActiveEvent(kind: "comet", seed: seed, age: share * length, length: length)]
            pin.comet = SkyPosition(elevation: 50, azimuth: 300)
        default:
            pin.events = [ActiveEvent(kind: kind.rawValue, seed: seed, age: share * length, length: length)]
        }
        return (pin, signals)
    }

    static func clock(_ share: Double) -> TimeInterval { 10 + 20 * share }

    static func layer(of kind: EngineEvent) -> Int { kind.isBehind ? behind : front }

    func image(_ kind: EngineEvent, at share: Double, layer: Int? = nil) throws -> RGBAImage {
        let (pin, signals) = Self.moment(kind, at: share)
        let scene = try scene(pin)
        return render(scene, layer: layer ?? Self.layer(of: kind), at: Self.clock(share), signals: signals)
    }

    // MARK: Reading pixels

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> SIMD4<Int> {
        let i = (y * image.width + x) * 4
        return SIMD4(Int(image.pixels[i]), Int(image.pixels[i + 1]), Int(image.pixels[i + 2]), Int(image.pixels[i + 3]))
    }

    static func opaqueCount(_ image: RGBAImage, rows: Range<Int>? = nil) -> Int {
        var count = 0
        for y in rows ?? 0..<image.height {
            for x in 0..<image.width where pixel(image, x, y).w != 0 { count += 1 }
        }
        return count
    }

    static func luminance(_ p: SIMD4<Int>) -> Double {
        (0.2126 * Double(p.x) + 0.7152 * Double(p.y) + 0.0722 * Double(p.z)) / 255
    }

    /// The reader's list of the engine's own events is this one, so a quiet schedule can never take one's name.
    @Test func theReadersEngineEventsAreTheEngines() {
        #expect(SkyEvents.engineKinds == Set(EngineEvent.allCases.map(\.rawValue)))
    }

    // MARK: The brief's

    /// Every kind draws at half its length, at least 40 scene pixels above the horizon (plan 3's 10 of 2 pt),
    /// on its own layer only. Only leaves, blossom, confetti and feathers fall below the horizon, as solar-clawd's
    /// do through its whole window. The satellite and the ISS are one point each (events.ts:43-48, :765-779), so
    /// a faithful port draws them in fewer: at least 8.
    @Test func eachEventDraws() throws {
        for kind in EngineEvent.allCases {
            let (pin, signals) = Self.moment(kind, at: 0.5)
            let scene = try scene(pin)
            let image = render(scene, layer: Self.layer(of: kind), at: Self.clock(0.5), signals: signals)
            let other = render(scene, layer: kind.isBehind ? Self.front : Self.behind, at: Self.clock(0.5), signals: signals)
            #expect(Self.opaqueCount(other) == 0, "\(kind) draws on the other layer")
            let above = Self.opaqueCount(image, rows: 0..<Self.horizonRow)
            let least = kind == .satellite || kind == .iss ? 8 : 40
            #expect(above >= least, "\(kind): \(above) px above the horizon")
            if kind.clipsAtHorizon {
                let below = Self.opaqueCount(image, rows: Self.horizonRow..<Self.height)
                #expect(below == 0, "\(kind): \(below) px below the horizon")
            }
        }
    }

    @Test func noEventIsTransparent() throws {
        let scene = try scene(Pin.night())
        for layer in [Self.behind, Self.front] {
            #expect(Self.opaqueCount(render(scene, layer: layer)) == 0, "layer \(layer)")
            let first = scene.revision(layer: layer, frame: Self.frame(10))
            for tick in 1..<48 {
                #expect(scene.revision(layer: layer, frame: Self.frame(10 + Double(tick) / 24)) == first, "layer \(layer)")
            }
            #expect(scene.engineDraw(layer: layer, frame: Self.frame(10)) == .nothing)
        }
    }

    /// Only the edges of a shape and of a halftone dot are partly covered: every fade of a substance (a contrail, a
    /// whole thing dying away) is dithered in the thing's own colour. Away from the light, which fades by alpha (R23).
    /// A dot's rim is antialiased by its coverage (ruling R44), so the same frame is drawn again with every screen
    /// printed solid where its tone shows, and a pixel partly covered here but whole there is a dot's rim; any other
    /// partly covered pixel needs a neighbour that is empty or whole in that frame, as theme check's M2 judges.
    @Test func eventsFadeByDither() throws {
        for kind in EngineEvent.allCases {
            for share in [0.25, 0.5, 0.9] {
                let (pin, signals) = Self.moment(kind, at: share)
                let scene = try scene(pin)
                let frame = Self.frame(Self.clock(share), signals: signals)
                let image = render(scene, layer: Self.layer(of: kind), at: Self.clock(share), signals: signals)
                if share < 0.9 { #expect(Self.opaqueCount(image) > 0, "\(kind) at \(share) draws nothing") }
                var light: (Int, Int) -> Bool = { _, _ in false }
                if case .events(_, let groups) = scene.engineDraw(layer: Self.layer(of: kind), frame: frame) {
                    let pieces = groups.filter { $0.kind == kind }.flatMap(\.pieces)
                    func isLight(_ x: Int, _ y: Int) -> Bool {
                        x >= 0 && y >= 0 && x < image.width && y < image.height
                            && Self.isLight(kind, pieces, Self.pixel(image, x, y), x: x, y: y)
                    }
                    // A shape's edge pixel in the light (Lucia's flame, smaller than a pixel, in its glow) has light
                    // beside it where it would have nothing or the shape: light beside a pixel counts as that.
                    light = { x, y in
                        (-1...1).contains { dy in (-1...1).contains { dx in isLight(x + dx, y + dy) } }
                    }
                }
                scene.eventScreensSolid = true
                let solid = render(scene, layer: Self.layer(of: kind), at: Self.clock(share), signals: signals)
                scene.eventScreensSolid = false
                let partial = Self.fadedAwayFromEdges(image, solid: solid, ignoring: light)
                #expect(partial == 0, "\(kind) at \(share): \(partial) px faded by alpha")
            }
        }
    }

    /// The partly covered pixels of `image` that are neither light (`ignoring`), nor whole in `solid` (the same frame
    /// with its screens solid: a dot's rim), nor beside a pixel `solid` leaves empty or covers whole (a shape's edge).
    static func fadedAwayFromEdges(_ image: RGBAImage, solid: RGBAImage, ignoring: (Int, Int) -> Bool) -> Int {
        func alpha(_ x: Int, _ y: Int) -> UInt8 { solid.pixels[(y * solid.width + x) * 4 + 3] }
        var count = 0
        for y in 0..<image.height {
            for x in 0..<image.width {
                let a = image.pixels[(y * image.width + x) * 4 + 3]
                guard a != 0, a != 255, alpha(x, y) != 255, !ignoring(x, y) else { continue }
                let near = (-1...1).contains { dy in
                    (-1...1).contains { dx in
                        let nx = x + dx, ny = y + dy
                        guard (dx != 0 || dy != 0), nx >= 0, ny >= 0, nx < image.width, ny < image.height else { return false }
                        return alpha(nx, ny) == 0 || alpha(nx, ny) == 255
                    }
                }
                if !near { count += 1 }
            }
        }
        return count
    }

    /// The oracle still catches a body faded by alpha: a 10 × 10 block at alpha 128 counts whether or not the
    /// screens-solid frame has it too, unless that frame covers it whole (inside a screen); and a real event's body
    /// faded by alpha, the flag's cloth drawn at half alpha over itself, is caught.
    @Test func eventFadeOracleCatchesAFade() throws {
        var fade = RGBAImage(width: 30, height: 30, pixels: [UInt8](repeating: 0, count: 30 * 30 * 4))
        for y in 10..<20 {
            for x in 10..<20 {
                fade.pixels[(y * 30 + x) * 4] = 64
                fade.pixels[(y * 30 + x) * 4 + 3] = 128
            }
        }
        #expect(Self.fadedAwayFromEdges(fade, solid: fade, ignoring: { _, _ in false }) >= 64)
        var whole = fade
        for i in stride(from: 3, to: whole.pixels.count, by: 4) where whole.pixels[i] != 0 { whole.pixels[i] = 255 }
        #expect(Self.fadedAwayFromEdges(fade, solid: whole, ignoring: { _, _ in false }) == 0)
        // The flag passes as drawn; faded by alpha as a whole, its body's pixels are caught.
        var pin = Pin()
        pin.skyDays = [ActiveSkyDay(day: .flag, seed: 26, strength: 1)]
        let scene = try scene(pin, ground: "rocks")
        let flag = render(scene, layer: Self.front)
        scene.eventScreensSolid = true
        let solid = render(scene, layer: Self.front)
        scene.eventScreensSolid = false
        #expect(Self.fadedAwayFromEdges(flag, solid: solid, ignoring: { _, _ in false }) == 0)
        // As a shader that faded the body would draw both frames: each at half alpha.
        func halved(_ image: RGBAImage) -> RGBAImage {
            var out = image
            for i in out.pixels.indices { out.pixels[i] = UInt8(Int(out.pixels[i]) / 2) }
            return out
        }
        #expect(Self.fadedAwayFromEdges(halved(flag), solid: halved(solid), ignoring: { _, _ in false }) > 100)
    }

    /// Whether a partly covered pixel is an event's light (R23), as Events.metal draws it. The shooting star, the
    /// Christmas star and a firework draw nothing but light, so all of their pieces is. The ISS, Lucia's train and
    /// the comet also draw shapes and screens, so there a pixel is light when it is nothing but their light's
    /// colour at its alpha (premultiplied, within rounding): the ISS's trail and glow, Lucia's candle glow, the
    /// comet's grains and nucleus. A shape or a screen laid with it is another colour and is still checked (the
    /// comet's dust screens, the ISS's body), but for its edge pixels right beside the light. Telling light by its
    /// colour keeps the shader's geometry out of the test.
    static func isLight(_ kind: EngineEvent, _ pieces: [EventPiece], _ pixel: SIMD4<Int>, x: Int, y: Int) -> Bool {
        let p = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
        switch kind {
        case .shootingStar, .christmasStar, .fireworks:
            return pieces.contains { p.x >= $0.box.x && p.x <= $0.box.z && p.y >= $0.box.y && p.y <= $0.box.w }
        case .iss:
            return Self.isColour(pixel, between: SIMD3(1.0, 0.95, 0.8), SIMD3(1.0, 0.96, 0.82))
        case .luciaTrain:
            return Self.isColour(pixel, between: SIMD3(1.0, 0.82, 0.45), SIMD3(1.0, 0.82, 0.45))
        case .comet:
            return Self.isColour(pixel, between: SIMD3(1.0, 0.95, 0.75), SIMD3(1.0, 0.98, 0.9))
        default:
            return false
        }
    }

    /// Whether a premultiplied pixel is a colour between `a` and `b` (two lights laid over each other mix
    /// between them) at its own alpha, within 1.5 of 255 a channel.
    static func isColour(_ pixel: SIMD4<Int>, between a: SIMD3<Double>, _ b: SIMD3<Double>) -> Bool {
        let alpha = Double(pixel.w), rgb = SIMD3(Double(pixel.x), Double(pixel.y), Double(pixel.z))
        return stride(from: 0.0, through: 1.0, by: 0.02).contains { t in
            let d = rgb - (a + (b - a) * t) * alpha
            return max(abs(d.x), abs(d.y), abs(d.z)) <= 1.5
        }
    }

    /// The Christmas star's glow and rays are light: out from the star they only fade, with no Bayer pattern.
    @Test func christmasStarShinesSmoothly() throws {
        let (pin, signals) = Self.moment(.christmasStar, at: 0.5)
        let scene = try scene(pin)
        let frame = Self.frame(Self.clock(0.5), signals: signals)
        guard case .events(let draw, let groups) = scene.engineDraw(layer: Self.behind, frame: frame),
            let star = groups.first(where: { $0.kind == .christmasStar })?.pieces.first
        else {
            Issue.record("no Christmas star")
            return
        }
        let image = render(scene, layer: Self.behind, at: Self.clock(0.5), signals: signals)
        let unit = Double(draw.look.x)
        let rays = RGBAImage.rays(from: SIMD2(Int(star.at.x), Int(star.at.y)), near: 1, far: Int(6 * unit))
        // Its glow, exp(−d / 0.5u), falls by at most 1 − exp(−√2 / 0.5u) a diagonal pixel; a ray, 0.8 at most and
        // 0.1u wide, is all but gone a pixel off its axis, so the two rays a diagonal leaves behind take at most
        // 2 × 0.8 × exp(−1 / 0.05u) with them.
        let fall = ((1 - exp(-2.0.squareRoot() / (0.5 * unit))) + 1.6 * exp(-1 / (0.05 * unit))) * 255
        let light = image.lightFadesSmoothly(along: rays, partlyCovered: 40, step: Int(fall.rounded(.up)) + 1)
        #expect(light == nil, "\(light ?? "")")
    }

    @Test func confettiFromMilestone() throws {
        let scene = try scene(Pin())
        var signals = SceneSignals()
        signals.milestoneAt = Self.date.addingTimeInterval(-5)
        #expect(Self.opaqueCount(render(scene, layer: Self.front, signals: signals)) > 40)
        signals.milestoneAt = Self.date.addingTimeInterval(-21)
        #expect(scene.engineDraw(layer: Self.front, frame: Self.frame(10, signals: signals)) == .nothing)
        #expect(Self.opaqueCount(render(scene, layer: Self.front, signals: signals)) == 0)
    }

    /// The window's signals are on the real clock: under a pinned date (COZYDEV_SCENE_DATE) a milestone still
    /// rains its confetti for 20 s of the frame's date.
    @Test func confettiUnderAPinnedDate() throws {
        let scene = try scene(Pin(), pinnedAt: Self.date.addingTimeInterval(86_400))
        var signals = SceneSignals()
        signals.milestoneAt = Self.date.addingTimeInterval(-5)
        #expect(Self.opaqueCount(render(scene, layer: Self.front, signals: signals)) > 40)
        signals.milestoneAt = Self.date.addingTimeInterval(-21)
        #expect(scene.engineDraw(layer: Self.front, frame: Self.frame(10, signals: signals)) == .nothing)
    }

    /// A forced event may bring any seed: a negative one still orders the balloon's gores among its three inks.
    @Test func negativeSeedKeepsTheBalloonsInks() throws {
        #expect([-5, -1, 0, 4, 999].map(DocScene.goreOrder) == [1, 2, 0, 1, 0])
        var pin = Pin()
        pin.events = [ActiveEvent(kind: "balloon", seed: -5, age: 120, length: 240)]
        let scene = try scene(pin)
        guard case .events(_, let groups) = scene.engineDraw(layer: Self.front, frame: Self.frame(10)) else {
            Issue.record("the balloon draws nothing")
            return
        }
        #expect(groups.first?.pieces.first?.at.z == 1)
        let image = render(scene, layer: Self.front)
        #expect(Self.opaqueCount(image) > 400)
        #expect(image.partialAlphaAwayFromEdges() == 0)
    }

    // MARK: Placement against solar-clawd's formulas

    /// common.ts's hash and seeded(), written out again here so the test does not lean on the engine's.
    static func seeded(_ seed: Int32, _ salt: Int32) -> Double {
        var x = UInt32(bitPattern: seed &* 7919 &+ salt &* 104_729 &+ 3)
        x ^= x >> 16; x = x &* 0x7feb352d
        x ^= x >> 15; x = x &* 0x846ca68b
        x ^= x >> 16
        return Double(x >> 8) / 16_777_216
    }

    /// The balloon crosses as events.ts:57 has it: x = mix(−0.1, 1.1, t) · width, y = height · (0.22 + 0.2 ·
    /// seeded(seed, 1)) − t · 3u + sin(0.5 t_clock) · 0.3u, at u = 10 and height 600 (Lighthouse's horizon, 0.62 from the top).
    @Test func balloonCrossesAsSolarClawds() throws {
        let unit = 10.0, clock = 10.0
        for t in [0.25, 0.5, 0.75] {
            var pin = Pin()
            pin.events = [ActiveEvent(kind: "balloon", seed: 357, age: t * 240, length: 240)]
            let scene = try scene(pin)
            guard case .events(_, let groups) = scene.engineDraw(layer: Self.front, frame: Self.frame(clock)),
                let at = groups.first?.pieces.first?.at
            else {
                Issue.record("the balloon draws nothing at \(t)")
                continue
            }
            let x = (-0.1 + 1.2 * t) * Double(Self.width)
            let y = Double(Self.height) * (0.22 + 0.2 * Self.seeded(357, 1)) - t * 3 * unit + sin(0.5 * clock) * 0.3 * unit
            #expect(abs(Double(at.x) - x) <= 1.0 / 16, "x at \(t): \(at.x) vs \(x)")
            #expect(abs(Double(at.y) - y) <= 1.0 / 16, "y at \(t): \(at.y) vs \(y)")
            // And the picture stands there: the envelope's columns are centred on x, a little right for the key
            // plate off register.
            let image = render(scene, layer: Self.front, at: clock)
            var lo = Self.width, hi = 0
            for py in 0..<Self.height {
                for px in 0..<Self.width where Self.pixel(image, px, py).w != 0 {
                    lo = min(lo, px)
                    hi = max(hi, px)
                }
            }
            #expect(abs(Double(lo + hi + 1) / 2 - x) <= 2, "drawn \(lo)...\(hi) at \(t), x \(x)")
        }
    }

    /// The comet hangs among the stars, turning with them: one second on, its head has moved at most a pixel.
    @Test func cometFloats() throws {
        // Where it stands highest at the date, so it is up and clear of the window's top.
        var best = (ra: 0.0, elevation: -90.0)
        for ra in stride(from: 0.0, to: 360, by: 10) {
            let at = Astro.horizontal(rightAscension: ra, declination: 70, at: Self.date, place: Astro.stockholm)
            if at.elevation > best.elevation { best = (ra, at.elevation) }
        }
        var pin = Pin.night()
        pin.events = [ActiveEvent(kind: "comet", seed: 357, age: 3600, length: 3 * 86_400)]
        let ra = best.ra
        pin.cometAt = { date in
            let at = Astro.horizontal(rightAscension: ra, declination: 70, at: date, place: Astro.stockholm)
            return SkyPosition(elevation: max(at.elevation, 4), azimuth: at.azimuth)
        }
        let scene = try scene(pin, pinned: false)
        func head(_ t: TimeInterval) throws -> SIMD2<Double> {
            let image = render(scene, layer: Self.behind, at: t, date: Self.date.addingTimeInterval(t))
            var sum = SIMD2<Double>.zero, count = 0.0
            for y in 0..<image.height {
                for x in 0..<image.width {
                    let p = Self.pixel(image, x, y)
                    if p.w == 255 && Self.luminance(p) > 0.96 {
                        sum += SIMD2(Double(x), Double(y))
                        count += 1
                    }
                }
            }
            try #require(count > 4, "no head at \(t)")
            return sum / count
        }
        let a = try head(100), b = try head(101)
        #expect(simd_distance(a, b) <= 1, "\(a) → \(b)")
    }

    // MARK: More

    /// Ruling R7: as iss.ts:132-134, a pass beyond the window's top (low in the north on the dome) is not shown,
    /// even just past it, where its trail and its glow would still reach into the window.
    @Test func issStaysInTheWindow() throws {
        var pin = Pin.night()
        // On the theme's dome, 48.5° up in the north is 0.007 heights above the window's top; 55° in the north-east
        // is inside it.
        pin.iss = ISSPass(position: SkyPosition(elevation: 48.5, azimuth: 0), trail: SkyPosition(elevation: 55, azimuth: 40))
        let north = try scene(pin)
        #expect(north.engineDraw(layer: Self.behind, frame: Self.frame(10)) == .nothing)
        #expect(Self.opaqueCount(render(north, layer: Self.behind)) == 0)
        pin.iss = ISSPass(position: SkyPosition(elevation: 15, azimuth: 180), trail: SkyPosition(elevation: 13, azimuth: 160))
        let south = try scene(pin)
        #expect(Self.opaqueCount(render(south, layer: Self.behind)) > 0)
    }

    /// The ground's events (ruling R31): the flag and the maypole stand at the place the theme names, on its row, at
    /// 960 × 600 and on the full screen; with none, at 0.72 of the width on the horizon, as before. Drawn, the pole
    /// stands there: its pixels round the place's x and none below its row.
    @Test(arguments: [EngineEvent.flag, .maypole])
    func groundEventsStandAtTheThemesPlace(kind: EngineEvent) throws {
        var pin = Pin()
        pin.skyDays = [ActiveSkyDay(day: SkyDay(rawValue: kind.rawValue)!, seed: 26, strength: 1)]
        for (width, height) in [(960, 600), (1512, 982)] {
            let horizonRow = DocScene.horizonRow(height: height, horizon: 0.38)
            let frame = Self.frame(10, width: width, height: height)
            for ground in [nil, "rocks"] {
                let scene = try scene(pin, ground: ground)
                guard case .events(_, let groups) = scene.engineDraw(layer: Self.front, frame: frame),
                    let at = groups.first(where: { $0.kind == kind })?.pieces.first?.at
                else {
                    Issue.record("no \(kind) at \(width) × \(height)")
                    continue
                }
                let expected = ground == nil
                    ? SIMD2(Float(0.72 * Double(width)), Float(horizonRow)) : SIMD2(Float(width - 300), Float(horizonRow - 40))
                #expect(abs(at.x - expected.x) <= 1 / 16 && at.y == expected.y, "\(kind) \(ground ?? "-") at \(width) × \(height): \(at)")
                guard ground != nil else { continue }
                // On the base grid and the coarse one, whose pixels are 2 scene pixels, so its row may round by one.
                for coarse in [false, true] {
                    let image = render(scene, layer: Self.front, width: width, height: height, coarse: coarse)
                    var drawn = 0, below = 0, near = 0
                    for y in 0..<height {
                        for x in 0..<width where Self.pixel(image, x, y).w != 0 {
                            drawn += 1
                            if y > horizonRow - 40 + (coarse ? 2 : 1) { below += 1 }
                            if abs(x - (width - 300)) < 60 { near += 1 }
                        }
                    }
                    #expect(
                        drawn > 50 && near == drawn && below == 0,
                        "\(kind) at \(width) × \(height)\(coarse ? ", coarse" : ""): \(drawn) drawn, \(near) near, \(below) below")
                }
            }
        }
    }

    /// The events are measured in the doc's unit at every window size (ruling R38), so the flag beside a lighthouse of
    /// a fixed size is the same size in every window: its box 5.2 units and a pixel tall, and 2.7 units and a pixel
    /// right of its pole; without a unit, in the height's.
    @Test func groundEventsFollowTheUnit() throws {
        var pin = Pin()
        pin.skyDays = [ActiveSkyDay(day: .flag, seed: 26, strength: 1)]
        let cases: [(width: Int, height: Int, unit: Double?, expected: Double)] = [
            (960, 600, 16.5, 16.5), (1512, 982, 16.5, 16.5), (960, 600, nil, 10), (1512, 982, nil, 16),
        ]
        for c in cases {
            let frame = Self.frame(10, width: c.width, height: c.height)
            let scene = try scene(pin, ground: "rocks", unit: c.unit)
            guard case .events(let draw, let groups) = scene.engineDraw(layer: Self.front, frame: frame),
                let flag = groups.first(where: { $0.kind == .flag })?.pieces.first
            else {
                Issue.record("no flag at \(c.width) × \(c.height)")
                continue
            }
            let u = c.expected
            #expect(draw.look.x == Float(u), "\(c.width) × \(c.height)")
            let pole = Double(flag.at.x)
            #expect(Double(flag.box.z) == (pole + 2.7 * u + 1).rounded(.up), "\(c.width) × \(c.height): \(flag.box)")
            let tall = Double(flag.box.w - flag.box.y)
            #expect(abs(tall - (5.2 * u + 1)) <= 1, "\(c.width) × \(c.height): \(flag.box)")
        }
    }

    /// A theme can leave the ground's events out (`EventsParams.without`): on the national day and at Midsummer its
    /// front layer draws neither the flag nor the maypole, and the rest of that layer's events as before, while a doc
    /// without the option still draws both.
    @Test func aThemeCanLeaveTheFlagAndTheMaypoleOut() throws {
        for day in [SkyDay.flag, .maypole] {
            var pin = Pin()
            pin.skyDays = [ActiveSkyDay(day: day, seed: 26, strength: 1)]
            pin.events = [ActiveEvent(kind: "kite", seed: 357, age: 30, length: 90)]
            func kinds(_ without: [String]?) throws -> [EngineEvent] {
                let scene = try scene(pin, ground: "rocks", without: without)
                guard case .events(_, let groups) = scene.engineDraw(layer: Self.front, frame: Self.frame(10)) else { return [] }
                return groups.map(\.kind)
            }
            let kind = try #require(EngineEvent(rawValue: day.rawValue))
            #expect(try kinds(nil) == [kind, .kite], "\(day)")
            #expect(try kinds([]) == [kind, .kite], "\(day)")
            #expect(try kinds(["flag", "maypole"]) == [.kite], "\(day)")
            // Each is left out by its own name: the other's name leaves this day's standing.
            let other = day == .flag ? "maypole" : "flag"
            #expect(try kinds([other]) == [kind, .kite], "\(day) without \(other)")
            #expect(try kinds([day.rawValue]) == [.kite], "\(day) without itself")
        }
    }

    /// No more than four events a layer, and the ISS, the comet, the rainbow and the Swedish days besides.
    @Test func atMostFourEventsALayer() throws {
        var pin = Pin()
        pin.events = ["balloon", "birds", "plane", "kite", "leaves"].map {
            ActiveEvent(kind: $0, seed: 357, age: 30, length: 90)
        }
        pin.skyDays = [ActiveSkyDay(day: .flag, seed: 26, strength: 1)]
        let scene = try scene(pin)
        guard case .events(_, let groups) = scene.engineDraw(layer: Self.front, frame: Self.frame(10)) else {
            Issue.record("the front layer draws nothing")
            return
        }
        #expect(groups.map(\.kind) == [.flag, .balloon, .birds, .plane, .kite])
    }

    /// On the coarse grid an event is the same picture at half the resolution: the balloon stands where it does.
    @Test func coarseEventsStandWhereTheyDo() throws {
        var pin = Pin()
        pin.events = [ActiveEvent(kind: "balloon", seed: 357, age: 120, length: 240)]
        let scene = try scene(pin)
        func middle(_ image: RGBAImage) -> SIMD2<Double> {
            var sum = SIMD2<Double>.zero, count = 0.0
            for y in 0..<image.height {
                for x in 0..<image.width where Self.pixel(image, x, y).w != 0 {
                    sum += SIMD2(Double(x), Double(y))
                    count += 1
                }
            }
            return count > 0 ? sum / count : .zero
        }
        let base = middle(render(scene, layer: Self.front))
        let coarse = middle(render(scene, layer: Self.front, coarse: true))
        #expect(base != .zero)
        #expect(simd_distance(base, coarse) <= 2, "\(base) vs \(coarse)")
    }

    @Test func stillEventsDoNotChurn() throws {
        var pin = Pin()
        pin.events = [ActiveEvent(kind: "balloon", seed: 357, age: 120, length: 240)]
        pin.skyDays = [ActiveSkyDay(day: .fireworks, seed: 26, strength: 1)]
        let scene = try scene(pin)
        let a = scene.revision(layer: Self.front, frame: Self.frame(30, still: true))
        let b = scene.revision(layer: Self.front, frame: Self.frame(31, still: true))
        #expect(a == b)
        let c = scene.revision(layer: Self.front, frame: Self.frame(32))
        let d = scene.revision(layer: Self.front, frame: Self.frame(33))
        #expect(c != d)
    }

    @Test func eventsParamsLayoutsMatch() throws {
        func binding(_ fragment: String, index: Int) throws -> MTLBufferBinding {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = renderer.library.makeFunction(name: "scene_event_vertex")
            descriptor.fragmentFunction = renderer.library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor, options: [.bufferTypeInfo])
            let found = try #require(reflection).fragmentBindings.first { $0.index == index && $0.type == .buffer }
            return try #require(found as? MTLBufferBinding, "\(fragment) buffer \(index)")
        }
        let draw: [String: Int?] = [
            "sky": MemoryLayout<EventsDraw>.offset(of: \.sky), "aurora": MemoryLayout<EventsDraw>.offset(of: \.aurora),
            "look": MemoryLayout<EventsDraw>.offset(of: \.look), "more": MemoryLayout<EventsDraw>.offset(of: \.more),
        ]
        let piece: [String: Int?] = [
            "box": MemoryLayout<EventPiece>.offset(of: \.box), "at": MemoryLayout<EventPiece>.offset(of: \.at),
            "a": MemoryLayout<EventPiece>.offset(of: \.a), "b": MemoryLayout<EventPiece>.offset(of: \.b),
            "c": MemoryLayout<EventPiece>.offset(of: \.c),
        ]
        for fragment in Set(EngineEvent.allCases.map(\.fragment)).sorted() {
            let one = try binding(fragment, index: 1)
            #expect(one.bufferDataSize == MemoryLayout<EventsDraw>.stride, "\(fragment)")
            let type = try #require(one.bufferStructType)
            #expect(Set(type.members.map(\.name)) == Set(draw.keys), "\(fragment)")
            for member in type.members { #expect(draw[member.name] == member.offset, "\(fragment).\(member.name)") }
            let two = try binding(fragment, index: 2)
            #expect(two.bufferPointerType?.dataSize == MemoryLayout<EventPiece>.stride, "\(fragment) pieces")
            let element = try #require(two.bufferPointerType?.elementStructType())
            #expect(Set(element.members.map(\.name)) == Set(piece.keys), "\(fragment)")
            for member in element.members { #expect(piece[member.name] == member.offset, "\(fragment).\(member.name)") }
        }
    }

    // MARK: Cost

    /// The costliest moments, each drawn 240 times after 24 to warm up, each frame in its own command buffer
    /// timed by gpuEndTime − gpuStartTime, at 960 × 600 and full screen. Only with COZYDEV_GPU_TIMING=1, so a
    /// busy machine does not fail `swift test` on time.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["COZYDEV_GPU_TIMING"] == "1"))
    func eventsTiming() throws {
        var starry = Pin.night()
        starry.events = [
            ActiveEvent(kind: "shootingStar", seed: 357, age: 0.45, length: 0.9),
            ActiveEvent(kind: "comet", seed: 357, age: 3600, length: 3 * 86_400),
            ActiveEvent(kind: "constellation", seed: 357, age: 300, length: 600),
        ]
        starry.comet = SkyPosition(elevation: 50, azimuth: 300)
        starry.iss = ISSPass(position: SkyPosition(elevation: 60, azimuth: 200), trail: SkyPosition(elevation: 48, azimuth: 235))
        starry.skyDays = [ActiveSkyDay(day: .christmasStar, seed: 26, strength: 1)]
        var rainbow = Pin()
        rainbow.rainbow = true
        var busy = Pin()
        busy.events = ["balloon", "birds", "plane", "kite"].map { ActiveEvent(kind: $0, seed: 357, age: 30, length: 90) }
        var leaves = Pin()
        leaves.events = [ActiveEvent(kind: "leaves", seed: 357, age: 90, length: 180)]
        var newYear = Pin.night()
        newYear.skyDays = [ActiveSkyDay(day: .fireworks, seed: 26, strength: 1)]
        var milestone = SceneSignals()
        milestone.milestoneAt = Self.date.addingTimeInterval(-5)
        let cases: [(String, Pin, Int, SceneSignals)] = [
            ("behind: shooting star, comet, constellation, Christmas star, ISS", starry, Self.behind, SceneSignals()),
            ("behind: rainbow", rainbow, Self.behind, SceneSignals()),
            ("front: balloon, birds, plane, kite", busy, Self.front, SceneSignals()),
            ("front: leaves", leaves, Self.front, SceneSignals()),
            ("front: fireworks", newYear, Self.front, SceneSignals()),
            ("front: confetti", Pin(), Self.front, milestone),
        ]
        for (width, height) in [(960, 600), (1512, 982)] {
            for (name, pin, layer, signals) in cases {
                let scene = try scene(pin)
                // A layer that drew nothing would time only its clear.
                let first = Self.frame(20, width: width, height: height, signals: signals)
                #expect(scene.engineDraw(layer: layer, frame: first) != .nothing, "\(name) draws nothing")
                let textures = LayerTextures(device: renderer.device)
                textures.resize(base: (width, height), coarse: (width / 2, height / 2), specs: scene.layers, useCoarse: false)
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
                print(String(format: "GPU %@ at %d × %d: median %.3f ms, max %.3f ms (n 240)", name, width, height,
                             times[120], times[239]))
            }
        }
    }
}
