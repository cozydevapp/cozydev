import Testing
import Foundation
import Metal
import simd
import CozyCore
@testable import SceneEngine

/// The engine's sky: each test renders one layer offscreen at 480 × 300 scene pixels (a 480 × 300 pt window on
/// the 1-pt grid) with the world pinned by `adjustWorld`.
@Suite struct SkyShaderTests {
    static let width = 480, height = 300
    /// The horizon is 0.38 of the height from the bottom, solar-clawd's 0.62 from the top: row 300 − 114.
    static let horizonRow = 186
    static let sky = 0, aurora = 1, stars = 2, moon = 3, sun = 4, beam = 5, man = 6
    static let date = Date(timeIntervalSince1970: 1_792_400_000)

    let renderer: SceneRenderer

    init() throws {
        renderer = try SceneRenderer.make()
    }

    static func doc(sky: SkyParams? = nil, moon: MoonParams? = nil, unit: Double? = nil) -> SceneDoc {
        SceneDoc(
            name: "sky", title: "Sky", author: "cozydev", version: "1", license: "MIT", horizon: 0.38, unit: unit,
            rim: [RimStop(elevation: 0, alpha: 0.5)], palettes: [:], places: ["home": Anchor(x: 20, y: 0)],
            alarm: AlarmSpec(place: "home", pose: .lantern, beamLayer: "beam"),
            layers: [
                LayerDoc(name: "sky", kind: .sky, cadence: 24, params: sky.map { .sky($0) }),
                LayerDoc(name: "aurora", kind: .aurora, cadence: 2),
                LayerDoc(name: "stars", kind: .stars, cadence: 2),
                LayerDoc(name: "moon", kind: .moon, cadence: 24, params: moon.map { .moon($0) }),
                LayerDoc(name: "sun", kind: .sun, cadence: 24),
                LayerDoc(name: "beam", kind: .beam, cadence: 1),
                LayerDoc(name: "man", kind: .man, cadence: 1),
            ])
    }

    /// A world pinned as the test says. The moon stands high in the south unless it is told otherwise.
    struct Pin {
        var elevation = 30.0
        var isDay = true
        var progress = 0.5
        var nightness = 0.0
        var greyness = 0.0
        var aurora = 0.0
        var moonIllumination = 0.5
        var moonElevation = 40.0

        /// By night: the sun well down, the dark full, Kp 7 at Stockholm (aurora 1).
        static let night = Pin(elevation: -30, isDay: false, progress: 0.3, nightness: 1, aurora: 1)

        func apply(_ world: inout WorldSnapshot) {
            world.sun = SkyPosition(elevation: elevation, azimuth: 180)
            world.arc = DayArc(isDay: isDay, progress: progress)
            world.nightness = nightness
            world.greyness = greyness
            world.aurora = aurora
            world.moon = MoonState(
                position: SkyPosition(elevation: moonElevation, azimuth: 180), illumination: moonIllumination,
                isWaxing: true)
        }
    }

    func scene(
        _ pin: Pin, sky: SkyParams? = nil, moon: MoonParams? = nil, unit: Double? = nil,
        date: @escaping () -> Date = { Self.date }
    ) throws -> DocScene {
        let data = try JSONEncoder().encode(Self.doc(sky: sky, moon: moon, unit: unit))
        let doc = try SceneDocReader.read(data).get()
        var inputs = WorldInputs()
        inputs.kp = 7
        let scene = DocScene(doc: doc, world: { inputs }, pinnedDate: date)
        scene.adjustWorld = { pin.apply(&$0) }
        try scene.prepare(renderer)
        return scene
    }

    static func frame(_ t: TimeInterval, width: Int = width, height: Int = height, still: Bool = false) -> SceneFrame {
        SceneFrame(width: width, height: height, time: t, date: date, still: still, light: false, view: 1)
    }

    func render(_ scene: DocScene, layer: Int, at t: TimeInterval = 10, coarse: Bool = false, width: Int = width,
                height: Int = height, still: Bool = false) -> RGBAImage {
        render(scene, layers: [layer], at: t, coarse: coarse, width: width, height: height, still: still)
    }

    /// The layers stacked in order over transparent black.
    func render(_ scene: DocScene, layers: [Int], at t: TimeInterval = 10, coarse: Bool = false, width: Int = width,
                height: Int = height, still: Bool = false) -> RGBAImage {
        OffscreenRender.render(
            scene, renderer: renderer, width: width, height: height,
            frame: { _ in Self.frame(t, width: width, height: height, still: still) }, layers: layers, coarse: coarse)
    }

    // MARK: Reading pixels

    static func pixel(_ image: RGBAImage, _ x: Int, _ y: Int) -> SIMD4<Int> {
        let i = (y * image.width + x) * 4
        return SIMD4(Int(image.pixels[i]), Int(image.pixels[i + 1]), Int(image.pixels[i + 2]), Int(image.pixels[i + 3]))
    }

    static func rowMean(_ image: RGBAImage, _ y: Int) -> SIMD3<Double> {
        var sum = SIMD3<Double>.zero
        for x in 0..<image.width {
            let p = pixel(image, x, y)
            sum += SIMD3(Double(p.x), Double(p.y), Double(p.z))
        }
        return sum / Double(image.width)
    }

    static func rgb(_ hex: UInt32) -> SIMD3<Double> {
        SIMD3(Double((hex >> 16) & 0xff), Double((hex >> 8) & 0xff), Double(hex & 0xff))
    }

    static func near(_ a: SIMD3<Double>, _ b: SIMD3<Double>, within: Double) -> Bool {
        let d = a - b
        return abs(d.x) <= within && abs(d.y) <= within && abs(d.z) <= within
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

    // MARK: The aurora on the CPU (sky.ts:106-120, at phase 0), for the averages

    static func hashu(_ v: UInt32) -> UInt32 {
        var x = v
        x ^= x >> 16; x = x &* 0x7feb352d
        x ^= x >> 15; x = x &* 0x846ca68b
        x ^= x >> 16
        return x
    }

    static func rand(_ n: UInt32) -> Float { Float(hashu(n) >> 8) / 16_777_216 }

    static func noise(_ x: Float, _ seed: UInt32) -> Float {
        let i = x.rounded(.down)
        var a = Int(i) % 1024
        if a < 0 { a += 1024 }
        let b = (a + 1) % 1024
        let ra = rand(UInt32(a) &* 374_761 &+ seed &* 668_265)
        let rb = rand(UInt32(b) &* 374_761 &+ seed &* 668_265)
        let f = x - i
        return ra + (rb - ra) * (f * f * (3 - 2 * f))
    }

    static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The curtains' amount (strength 1 × 0.75 × ray × fold × a) and colour at a pixel of the 480 × 300 test
    /// layer, whose horizon makes the curtains' height the layer's.
    static func auroraAt(x: Int, y: Int) -> (amount: Double, color: SIMD3<Double>) {
        let h = Float(Double(height) * 0.62 / 0.62)
        let u = (Float(x) + 0.5) / Float(width), py = Float(y) + 0.5
        let base = h * (0.22 + 0.16 * noise(u * 4, 1))
        let tall = h * (0.12 + 0.22 * noise(u * 9, 2))
        let reach = tall * 0.25
        guard py >= base - tall, py <= base + reach else { return (0, .zero) }
        let ray = 0.25 + 0.75 * pow(noise(u * 40, 3), 3)
        let fold = smooth(0.25, 0.75, noise(u * 3.5, 4))
        let rel = (base - py) / tall
        let a = rel >= 0 ? exp(-rel * 2.4) : exp(rel * tall / (reach * 0.3)) * 0.6
        let t = Double(min(max(rel * 1.4, 0), 1))
        let color = SIMD3(0.239, 1.0, 0.627) + (SIMD3(0.659, 0.42, 1.0) - SIMD3(0.239, 1.0, 0.627)) * t
        return (Double(min(max(0.75 * ray * fold * a, 0), 1)), color)
    }

    // MARK: The gradient

    /// A colour as solar-clawd's tone() prints it at k 1: pushed from its grey by `saturation` (common.ts:117, 202).
    static func toned(_ c: SIMD3<Double>, saturation: Double = 1.35) -> SIMD3<Double> {
        let unit = c / 255
        let grey = 0.2126 * unit.x + 0.7152 * unit.y + 0.0722 * unit.z
        let pushed = SIMD3(repeating: grey) + (unit - SIMD3(repeating: grey)) * saturation
        return simd_clamp(pushed, .zero, SIMD3(repeating: 1)) * 255
    }

    /// The sky at a stop, toned as solar-clawd prints it (R17): the 30° top #436fcf comes out near #3470f1.
    @Test func gradientMatchesStops() throws {
        let day = render(try scene(Pin(elevation: 30)), layer: Self.sky)
        let top = Self.toned(Self.rgb(0x436fcf))
        #expect(Self.near(top, Self.rgb(0x3470f1), within: 3), "\(top)")
        #expect(Self.near(Self.rowMean(day, 0), top, within: 3), "\(Self.rowMean(day, 0)) vs \(top)")
        let night = render(try scene(Pin(elevation: -90, isDay: false, nightness: 1)), layer: Self.sky)
        let dark = Self.toned(Self.rgb(0x05070f))
        #expect(Self.near(Self.rowMean(night, 0), dark, within: 3), "\(Self.rowMean(night, 0)) vs \(dark)")
        // The sky is opaque everywhere.
        #expect(Self.opaqueCount(day) == Self.width * Self.height)
    }

    @Test func saturationOneGivesTheRawStop() throws {
        let one = SkyParams(saturation: 1)
        let raw = render(try scene(Pin(elevation: 30), sky: one), layer: Self.sky)
        #expect(Self.near(Self.rowMean(raw, 0), Self.rgb(0x436fcf), within: 3), "\(Self.rowMean(raw, 0))")
        let night = render(try scene(Pin(elevation: -90, isDay: false, nightness: 1), sky: one), layer: Self.sky)
        #expect(Self.near(Self.rowMean(night, 0), Self.rgb(0x05070f), within: 3), "\(Self.rowMean(night, 0))")
    }

    @Test func eveningIsPink() throws {
        let rising = render(try scene(Pin(elevation: 5, progress: 0.1)), layer: Self.sky)
        let falling = render(try scene(Pin(elevation: 5, progress: 0.9)), layer: Self.sky)
        let row = Self.horizonRow - 1
        let morning = Self.rowMean(rising, row), evening = Self.rowMean(falling, row)
        #expect(evening.x - evening.y > morning.x - morning.y + 4, "morning \(morning), evening \(evening)")
        #expect(evening.x - evening.z > morning.x - morning.z, "morning \(morning), evening \(evening)")
    }

    @Test func greynessHalvesTheColour() throws {
        let clear = Self.rowMean(render(try scene(Pin(elevation: 30)), layer: Self.sky), 0)
        let grey = Self.rowMean(render(try scene(Pin(elevation: 30, greyness: 1)), layer: Self.sky), 0)
        let luminance = 0.2126 * clear.x + 0.7152 * clear.y + 0.0722 * clear.z
        let half = (clear + SIMD3(repeating: luminance)) / 2
        #expect(Self.near(grey, half, within: 3), "\(grey) vs \(half)")
    }

    @Test func coarseIsTheSamePicture() throws {
        for elevation in [30.0, 3, -8] {
            let scene = try scene(Pin(elevation: elevation, isDay: elevation > 0, progress: 0.8))
            let fine = render(scene, layer: Self.sky)
            let coarse = render(scene, layer: Self.sky, coarse: true)
            var worst = 0.0
            for y in stride(from: 0, to: Self.height, by: 2) {
                for x in stride(from: 0, to: Self.width, by: 2) {
                    let block = [(0, 0), (1, 0), (0, 1), (1, 1)].map { Self.pixel(fine, x + $0.0, y + $0.1) }
                    let mean = block.reduce(SIMD4<Int>.zero, &+)
                    let c = Self.pixel(coarse, x, y)
                    for k in 0..<3 { worst = max(worst, abs(Double(mean[k]) / 4 - Double(c[k]))) }
                }
            }
            #expect(worst <= 3, "elevation \(elevation): \(worst)")
        }
    }

    // MARK: The stars

    @Test func starsOnlyAtNight() throws {
        let night = render(try scene(.night), layer: Self.stars)
        var bright = 0
        for y in 0..<Self.horizonRow {
            for x in 0..<Self.width {
                let p = Self.pixel(night, x, y)
                if p.w == 255 && Self.luminance(p) > 0.3 { bright += 1 }
            }
        }
        #expect(bright >= 10, "\(bright) bright pixels")
        #expect(Self.opaqueCount(night, rows: Self.horizonRow..<Self.height) == 0, "no star below the horizon")
        let day = render(try scene(Pin(elevation: 30)), layer: Self.stars)
        #expect(Self.opaqueCount(day) == 0)
    }

    @Test func starsTwinkleButStay() throws {
        let scene = try scene(.night)
        let a = render(scene, layer: Self.stars, at: 10)
        let b = render(scene, layer: Self.stars, at: 10.25)
        var lit = 0, changed = 0, moved = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let p = Self.pixel(a, x, y), q = Self.pixel(b, x, y)
                if (p.w == 0) != (q.w == 0) { moved += 1 }
                if p.w != 0 { lit += 1 }
                if p.w != 0 && q.w != 0 && p != q { changed += 1 }
            }
        }
        #expect(lit > 0)
        #expect(moved == 0, "lit pixels stay where they are")
        #expect(changed > 0, "and change brightness")
    }

    // MARK: The moon

    /// The moon's centre and radius in scene pixels, as the layer draws it.
    func moonDisc(_ scene: DocScene) throws -> (x: Double, y: Double, radius: Double) {
        guard case .moon(let draw) = scene.engineDraw(layer: Self.moon, frame: Self.frame(10)) else {
            Issue.record("no moon drawn")
            throw CancellationError()
        }
        return (Double(draw.place.x), Double(draw.place.y), Double(draw.place.z))
    }

    func litShare(_ pin: Pin) throws -> (lit: Int, disc: Int) {
        let scene = try scene(pin)
        let image = render(scene, layer: Self.moon)
        let disc = try moonDisc(scene)
        var lit = 0, inside = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let dx = Double(x) + 0.5 - disc.x, dy = Double(y) + 0.5 - disc.y
                guard (dx * dx + dy * dy).squareRoot() < disc.radius * 0.9 else { continue }
                inside += 1
                let p = Self.pixel(image, x, y)
                if p.w == 255 && Self.luminance(p) > 0.4 { lit += 1 }
            }
        }
        return (lit, inside)
    }

    @Test func moonPhase() throws {
        var half = Pin.night
        half.moonIllumination = 0.5
        let (lit, disc) = try litShare(half)
        #expect(disc > 100, "\(disc) pixels in the disc")
        let share = Double(lit) / Double(disc)
        #expect(share >= 0.4 && share <= 0.6, "\(share)")

        var new = Pin.night
        new.moonIllumination = 0
        let none = render(try scene(new), layer: Self.moon)
        var lightest = 0.0
        for y in 0..<Self.height {
            for x in 0..<Self.width where Self.pixel(none, x, y).w != 0 {
                lightest = max(lightest, Self.luminance(Self.pixel(none, x, y)))
            }
        }
        #expect(lightest <= 0.4, "none lit: \(lightest)")
    }

    /// The moon and the stars as solar-clawd dims them under a clear or partly cloudy sky (codes 0, 1, 2), and gone
    /// under an overcast one (code 3), fog, drizzle and rain, though Lighthouse lays the moon over the clouds (ruling R34b).
    @Test(arguments: [
        (0, 10.0, true), (1, 50.0, true), (2, 100.0, true), (3, 0.0, false), (3, 100.0, false), (45, 100.0, false),
        (61, 90.0, false), (53, 100.0, false),
    ])
    func overcastHidesTheMoonAndTheStars(code: Int, cover: Double, shows: Bool) throws {
        var pin = Pin.night
        pin.aurora = 0
        pin.moonIllumination = 1
        pin.greyness = WeatherRules.greyness(Weather(temperature: 5, code: code, cloudCover: cover, wind: 2))
        let scene = try scene(pin)
        let moon = render(scene, layer: Self.moon), stars = render(scene, layer: Self.stars)
        if shows {
            // solar-clawd's strength, (0.35 + 0.65 × night) × (1 − 0.8 × greyness), within 1/255.
            guard case .moon(let draw) = scene.engineDraw(layer: Self.moon, frame: Self.frame(10)) else {
                Issue.record("no moon drawn at code \(code)")
                return
            }
            #expect(abs(Double(draw.place.w) - (1 - 0.8 * pin.greyness)) <= 1.0 / 255)
            #expect(Self.opaqueCount(moon) > 50)
            #expect(Self.opaqueCount(stars) > 0)
        } else {
            #expect(Self.opaqueCount(moon) == 0, "a moon pixel at code \(code), \(cover) %")
            #expect(Self.opaqueCount(stars) == 0, "a star pixel at code \(code), \(cover) %")
        }
        #expect(DocScene.overcastFade(0.2) == 1 && DocScene.overcastFade(0.3) == 0)
    }

    @Test func moonIsDownByDayAndBelowTheHorizon() throws {
        #expect(Self.opaqueCount(render(try scene(Pin(elevation: 30)), layer: Self.moon)) == 0)
        var low = Pin.night
        low.moonElevation = -5
        #expect(Self.opaqueCount(render(try scene(low), layer: Self.moon)) == 0)
    }

    // MARK: The aurora and the sun

    @Test func auroraOffIsTransparent() throws {
        var off = Pin.night
        off.aurora = 0
        let image = render(try scene(off), layer: Self.aurora)
        #expect(Self.opaqueCount(image) == 0)
        #expect(Self.opaqueCount(render(try scene(.night), layer: Self.aurora)) > 500)
    }

    @Test func sunBelowHorizonIsHidden() throws {
        let set = render(try scene(Pin(elevation: -1, isDay: false, progress: 0.01)), layer: Self.sun)
        #expect(Self.opaqueCount(set, rows: 0..<Self.horizonRow) == 0)
        let up = render(try scene(Pin(elevation: 20, progress: 0.3)), layer: Self.sun)
        #expect(Self.opaqueCount(up, rows: 0..<Self.horizonRow) > 200)
    }

    /// The sun and the moon are measured in the doc's unit at every window size, and without one in solar-clawd's own,
    /// max(4, round(height / 60)) (ruling R38): at 960 × 600 and full screen the sun's radius is 1.9 units and the
    /// moon's 2.
    @Test func fixedUnitSizesTheSky() throws {
        func radii(_ unit: Double?, width: Int, height: Int) throws -> (sun: Float, moon: Float) {
            let frame = Self.frame(10, width: width, height: height)
            guard case .sun(let sun) = try scene(Pin(), unit: unit).engineDraw(layer: Self.sun, frame: frame),
                case .moon(let moon) = try scene(.night, unit: unit).engineDraw(layer: Self.moon, frame: frame)
            else {
                Issue.record("no sun or no moon at \(width) × \(height)")
                return (0, 0)
            }
            return (sun.place.z, moon.place.z)
        }
        for (width, height) in [(960, 600), (1512, 982)] {
            let fixed = try radii(16.5, width: width, height: height)
            #expect(fixed.sun == Float(1.9 * 16.5), "\(width) × \(height)")
            #expect(fixed.moon == Float(2 * 16.5), "\(width) × \(height)")
        }
        let small = try radii(nil, width: 960, height: 600), large = try radii(nil, width: 1512, height: 982)
        #expect(small.sun == Float(1.9 * 10) && small.moon == 20)
        #expect(large.sun == Float(1.9 * 16) && large.moon == 32)
    }

    /// The sun and the moon stop at the horizon row, as the stars do (minor 4).
    @Test func sunAndMoonClipAtTheHorizon() throws {
        let rising = render(try scene(Pin(elevation: 0.5, progress: 0.02)), layer: Self.sun)
        #expect(Self.opaqueCount(rising, rows: 0..<Self.horizonRow) > 50)
        #expect(Self.opaqueCount(rising, rows: Self.horizonRow..<Self.height) == 0)
        var low = Pin.night
        low.moonElevation = 2
        let moon = render(try scene(low), layer: Self.moon)
        #expect(Self.opaqueCount(moon, rows: 0..<Self.horizonRow) > 50)
        #expect(Self.opaqueCount(moon, rows: Self.horizonRow..<Self.height) == 0)
    }

    /// The sun, the discs, the star cores and the chart's lines fade by dither or halftone, and are partly covered
    /// only at their edges. Light fades by alpha as solar-clawd's does (R23): the aurora's curtains and the halos
    /// of the moon and the brightest stars, smoothly, with no pixel of them partly covered by a Bayer pattern.
    @Test func fadesAreNotAlpha() throws {
        let night = try scene(.night)
        #expect(render(night, layer: Self.sun).partialAlphaAwayFromEdges() == 0)
        let day = render(try scene(Pin(elevation: 20, progress: 0.3, greyness: 0.3)), layer: Self.sun)
        #expect(Self.opaqueCount(day) > 0)
        #expect(day.partialAlphaAwayFromEdges() == 0)

        // The moon: its disc opaque inside its rim, its halo smooth outward to 3.2 radii.
        let moon = render(night, layer: Self.moon)
        let disc = try moonDisc(night)
        #expect(moon.partialAlphaAwayFromEdges(ignoring: { x, y in
            Self.distance(x, y, disc.x, disc.y) > disc.radius - 1
        }) == 0)
        let centre = SIMD2(Int(disc.x), Int(disc.y))
        let rays = RGBAImage.rays(from: centre, near: Int(disc.radius) + 2, far: Int(disc.radius * 3.2))
        // The halo, 0.16 × the lit share (here 0.5) at the rim, falls by 1.6 of itself a radius: at most this much
        // a diagonal pixel, rounding aside.
        let moonFall = Int((0.16 * 0.5 * 1.6 * 2.0.squareRoot() / disc.radius * 255).rounded(.up)) + 1
        let halo = moon.lightFadesSmoothly(along: rays, partlyCovered: 8 * Int(disc.radius), step: moonFall)
        #expect(halo == nil, "the moon's halo: \(halo ?? "")")

        // The stars: no fade by alpha but the brightest's halos, which fade smoothly.
        let stars = render(night, layer: Self.stars)
        let halos = try haloStars(night)
        #expect(halos.count >= 2, "\(halos.count) stars with a halo")
        #expect(stars.partialAlphaAwayFromEdges(ignoring: { x, y in
            halos.contains { Self.distance(x, y, $0.x, $0.y) < $0.reach + 1 }
        }) == 0)
        // Read where the dark is not yet deep enough for the chart's lines, which run from the brightest stars
        // under their halos, and only round stars with no other star in reach.
        var dusk = Pin.night
        dusk.nightness = 0.6
        dusk.aurora = 0
        let early = try scene(dusk)
        let lone = try loneHalos(early)
        #expect(lone.count >= 2, "\(lone.count) halos alone")
        let starRays = lone.flatMap { star in
            RGBAImage.rays(
                from: SIMD2(Int(star.x), Int(star.y)), near: Int((star.radius + 1).rounded(.up)), far: Int(star.reach)
            ).map { $0.filter { Self.distance($0.x, $0.y, star.x, star.y) <= star.reach } }
        }
        // A halo is a · 0.45 · exp(−d / 0.8r), a at most the stars' strength, read from d = r + 0.5 out: it falls
        // fastest there, by its value times 1 − exp(−√2 / 0.8r) a diagonal pixel.
        guard case .stars(let duskStars, _, _) = early.engineDraw(layer: Self.stars, frame: Self.frame(10)) else {
            Issue.record("no stars at dusk")
            return
        }
        let starFall = lone.map { star in
            let r = star.radius, a = Double(duskStars.look.x)
            return a * 0.45 * exp(-(r + 0.5) / (0.8 * r)) * (1 - exp(-2.0.squareRoot() / (0.8 * r))) * 255
        }.max() ?? 0
        let shine = render(early, layer: Self.stars).lightFadesSmoothly(
            along: starRays, partlyCovered: 8 * lone.count, step: Int(starFall.rounded(.up)) + 1)
        #expect(shine == nil, "the stars' halos: \(shine ?? "")")

        // The aurora: up each column from its brightest pixel, which is the last above the curtain's foot, and down
        // from the pixel under it, where sky.ts's falloff steps down to 0.6 and fades fast.
        let aurora = render(night, layer: Self.aurora)
        var ups: [[SIMD2<Int>]] = [], downs: [[SIMD2<Int>]] = []
        for x in 0..<Self.width {
            let alphas = (0..<Self.horizonRow).map { Self.pixel(aurora, x, $0).w }
            guard let top = alphas.indices.max(by: { alphas[$0] < alphas[$1] }), alphas[top] > 0 else { continue }
            ups.append((0...top).reversed().map { SIMD2(x, $0) })
            if top + 1 < Self.horizonRow { downs.append((top + 1..<Self.horizonRow).map { SIMD2(x, $0) }) }
        }
        #expect(ups.count > Self.width / 3, "\(ups.count) columns under the curtains")
        // The amount is at most 0.75 at strength 1. Above the foot it falls as exp(−2.4 rel), rel in curtains at
        // least 0.12 of the height tall: by at most 2.4 / 36 of 0.75 a pixel, 13 of 255, and at its top it is cut
        // where it has fallen to exp(−2.4), 17 of 255. Under the foot it falls as exp(−y / 0.3 reach), reach a
        // quarter of the curtain, 9 pixels or more: by at most 0.6 × 0.75 × (1 − exp(−1 / 2.7)), 36 of 255.
        let rising = aurora.lightFadesSmoothly(along: ups, partlyCovered: 2000, step: 18)
        #expect(rising == nil, "the aurora above its foot: \(rising ?? "")")
        let below = aurora.lightFadesSmoothly(along: downs, partlyCovered: 500, step: 36)
        #expect(below == nil, "the aurora under its foot: \(below ?? "")")
    }

    static func distance(_ x: Int, _ y: Int, _ cx: Double, _ cy: Double) -> Double {
        let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy
        return (dx * dx + dy * dy).squareRoot()
    }

    /// The catalogue stars bright enough for a halo (magnitude under 2), well inside the sky, with their disc's
    /// radius and how far the halo reaches (4 radii), as Celestial.metal sizes them.
    func haloStars(_ scene: DocScene) throws -> [(x: Double, y: Double, radius: Double, reach: Double)] {
        try catalogueStars(scene).filter { $0.magnitude < 2 }.map { ($0.x, $0.y, $0.radius, $0.radius * 4) }
    }

    /// Every catalogue star with its disc's radius, as Celestial.metal sizes it.
    func catalogueStars(_ scene: DocScene) throws -> [(x: Double, y: Double, radius: Double, magnitude: Double)] {
        guard case .stars(let draw, _, _) = scene.engineDraw(layer: Self.stars, frame: Self.frame(10)) else {
            Issue.record("no stars drawn")
            throw CancellationError()
        }
        let size = Double(draw.look.y)
        return try starPlaces(scene).map { star in
            (star.x, star.y, size * (0.9 + max(0, 3.5 - star.magnitude) * 0.6), star.magnitude)
        }
    }

    /// The halos to read along rays: those of stars alone in the sky, with no other catalogue star's disc or halo
    /// and no fill star reaching into them.
    func loneHalos(_ scene: DocScene) throws -> [(x: Double, y: Double, radius: Double, reach: Double)] {
        let all = try catalogueStars(scene)
        let fill = try fillStars(scene)
        return try haloStars(scene).filter { halo in
            let others = all.filter { star in
                let reach = star.magnitude < 2 ? star.radius * 4 : star.radius + 1
                let d = ((star.x - halo.x) * (star.x - halo.x) + (star.y - halo.y) * (star.y - halo.y)).squareRoot()
                return d < halo.reach + reach
            }
            let near = fill.contains {
                abs($0.x - halo.x) < halo.reach + $0.margin && abs($0.y - halo.y) < halo.reach + $0.margin
            }
            return others.count == 1 && !near
        }
    }

    /// Where the faint fill could put a star above the horizon, and the box (± margin) its pixels keep to: one in
    /// a cell of the grid where its hash says so, kept `margin` from the cell's edges (Celestial.metal, the faint
    /// fill), worked out here again so a fill star in a halo can be told from the halo without reading the render.
    func fillStars(_ scene: DocScene) throws -> [(x: Double, y: Double, margin: Double)] {
        guard case .stars(let draw, _, _) = scene.engineDraw(layer: Self.stars, frame: Self.frame(10)) else {
            Issue.record("no stars drawn")
            throw CancellationError()
        }
        let size = Double(draw.look.y), cell = Double(draw.look.z)
        let margin = size * 3 + 1
        var found: [(x: Double, y: Double, margin: Double)] = []
        for cy in 0...Int(Double(Self.horizonRow) / cell) {
            for cx in 0...Int(Double(Self.width) / cell) {
                let n = UInt32(truncatingIfNeeded: cx) &* 7919 &+ UInt32(truncatingIfNeeded: cy) &* 104_729
                guard Self.rand(n) <= 0.35 else { continue }
                let x = Double(cx) * cell + margin + Double(Self.rand(n &+ 1)) * (cell - margin * 2)
                let y = Double(cy) * cell + margin + Double(Self.rand(n &+ 2)) * (cell - margin * 2)
                found.append((x, y, margin))
            }
        }
        return found
    }

    /// The moon's halo is light (R23): over the sky it is sky.ts's mix of the moon's plain colour at the halo's
    /// amount (sky.ts:255-256), toned, at every pixel round the disc.
    @Test func moonHaloIsTheMix() throws {
        var full = Pin.night
        full.aurora = 0
        full.moonIllumination = 1
        let scene = try scene(full, moon: MoonParams(radius: 6))
        guard case .moon(let draw) = scene.engineDraw(layer: Self.moon, frame: Self.frame(10)) else {
            Issue.record("no moon drawn")
            return
        }
        let cx = Double(draw.place.x), cy = Double(draw.place.y), radius = Double(draw.place.z)
        let strength = Double(draw.place.w), illumination = Double(draw.phase.x)
        let k = Double(draw.sky.top.w), saturation = Double(draw.sky.horizon.w)
        let sky = render(scene, layer: Self.sky)
        let both = render(scene, layers: [Self.sky, Self.moon])
        let plain = Self.toned(SIMD3(0.957, 0.937, 0.863) * k * 255, saturation: saturation)
        var checked = 0, worst = 0.0
        for y in 0..<Self.horizonRow {
            for x in 0..<Self.width {
                let r = Self.distance(x, y, cx, cy) / radius
                guard r > 1 + 2 / radius, r < 3.2 else { continue }
                let halo = 0.16 * exp(-(r - 1) * 1.6) * illumination * strength
                let g = Self.pixel(sky, x, y), c = Self.pixel(both, x, y)
                let below = SIMD3(Double(g.x), Double(g.y), Double(g.z))
                let expected = below + (plain - below) * halo
                let d = SIMD3(Double(c.x), Double(c.y), Double(c.z)) - expected
                worst = max(worst, abs(d.x), abs(d.y), abs(d.z))
                checked += 1
            }
        }
        #expect(checked > 500, "\(checked) pixels round the moon")
        #expect(worst <= 2, "off by \(worst) of 255")
    }

    // MARK: What lies beneath (R18)

    /// The catalogue stars' places in scene pixels for the frame, with their magnitudes.
    func starPlaces(_ scene: DocScene, at t: TimeInterval = 10) throws -> [(x: Double, y: Double, magnitude: Double)] {
        guard case .stars(let draw, _, _) = scene.engineDraw(layer: Self.stars, frame: Self.frame(t)),
            let chart = scene.starChartCache
        else {
            Issue.record("no stars drawn")
            throw CancellationError()
        }
        let f = draw.more.z
        let w = Double(Self.width), h = Double(Self.height)
        return chart.stars.map { s in
            let at = s.at + s.move * f
            return (w / 2 + Double(at.x) * h, Double(at.y) * h, Double(s.look.x))
        }
    }

    /// A star's core is opaque; only its antialiased edge is partly covered, and the brightest stars' halos,
    /// which are light (R23). A layer that faded its stars by alpha fails here and in `fadesAreNotAlpha`.
    @Test func starCoresAreOpaque() throws {
        var dark = Pin.night
        dark.aurora = 0
        let scene = try scene(dark)
        let image = render(scene, layer: Self.stars)
        var checked = 0
        for star in try starPlaces(scene) where star.magnitude <= 2.5 {
            let x = Int(star.x.rounded(.down)), y = Int(star.y.rounded(.down))
            guard x >= 2, x < Self.width - 2, y >= 2, y < Self.horizonRow - 2 else { continue }
            let p = Self.pixel(image, x, y)
            #expect(p.w == 255, "a star of magnitude \(star.magnitude) at (\(x), \(y)): \(p)")
            checked += 1
        }
        #expect(checked >= 2, "\(checked) bright stars on the chart")
        let halos = try haloStars(scene)
        #expect(image.partialAlphaAwayFromEdges(ignoring: { x, y in
            halos.contains { Self.distance(x, y, $0.x, $0.y) < $0.reach + 1 }
        }) == 0)
    }

    /// The aurora over the sky is sky.ts's mix of its curtain colour (sky.ts:106-120), here recomputed on the
    /// CPU at a still frame, where its phases are 0: pixel by pixel, and so on the whole and tile by tile.
    @Test func auroraIsTheMix() throws {
        let scene = try scene(.night)
        let stacked = render(scene, layers: [Self.sky, Self.aurora], still: true)
        let sky = render(scene, layer: Self.sky, still: true)
        var seen = SIMD3<Double>.zero, expected = SIMD3<Double>.zero
        var tiles: [Int: (seen: SIMD3<Double>, expected: SIMD3<Double>, count: Double)] = [:]
        var covered = 0, off = 0, worstPixel = 0.0
        for y in 0..<Self.horizonRow {
            for x in 0..<Self.width {
                let g = Self.pixel(sky, x, y), c = Self.pixel(stacked, x, y)
                let below = SIMD3(Double(g.x), Double(g.y), Double(g.z))
                let curtain = Self.auroraAt(x: x, y: y)
                let ink = Self.toned(curtain.color * 255)
                let mix = below + (ink - below) * curtain.amount
                let here = SIMD3(Double(c.x), Double(c.y), Double(c.z))
                if curtain.amount > 0.1 { covered += 1 }
                let d = here - mix
                let miss = max(abs(d.x), abs(d.y), abs(d.z))
                worstPixel = max(worstPixel, miss)
                if miss > 2 { off += 1 }
                seen += here
                expected += mix
                let tile = (y / 16) * 1000 + x / 16
                let old = tiles[tile] ?? (.zero, .zero, 0)
                tiles[tile] = (old.seen + here, old.expected + mix, old.count + 1)
            }
        }
        let n = Double(Self.horizonRow * Self.width)
        #expect(covered > 2000, "\(covered) pixels under the curtains")
        #expect(Self.near(seen / n, expected / n, within: 1.5), "\(seen / n) vs \(expected / n)")
        let worst = tiles.values.map { t in
            let d = (t.seen - t.expected) / t.count
            return max(abs(d.x), abs(d.y), abs(d.z))
        }.max() ?? 0
        #expect(worst <= 10, "worst 16 × 16 tile off by \(worst)")
        #expect(off == 0, "\(off) pixels off by more than 2 of 255, the worst by \(worstPixel)")
    }

    /// A star inside the aurora mixes over the aurora's light, as sky.ts draws stars over the aurora
    /// (main.ts:351-356): against the same star over the bare sky, it moves toward the aurora by (1 − its
    /// amount) of the aurora's own step from the sky, and it stays brighter than the aurora around it.
    @Test func starsShowThroughTheAurora() throws {
        var bare = Pin.night
        bare.aurora = 0
        let lit = try scene(.night), plain = try scene(bare)
        let stars = render(lit, layer: Self.stars, still: true)
        let starsAlone = render(plain, layer: Self.stars, still: true)
        let sky = render(lit, layer: Self.sky, still: true)
        let stacked = render(lit, layers: [Self.sky, Self.aurora], still: true)
        var ratios: [Double] = []
        for y in 4..<(Self.horizonRow - 4) {
            for x in 4..<(Self.width - 4) {
                let s = Self.pixel(stars, x, y), s0 = Self.pixel(starsAlone, x, y)
                guard s.w == 255, s0.w == 255 else { continue }
                let g = Self.pixel(sky, x, y)
                var m = SIMD3<Double>.zero
                for dy in 0..<4 {
                    for dx in 0..<4 {
                        let q = Self.pixel(stacked, (x & ~3) + dx, (y & ~3) + dy)
                        m += SIMD3(Double(q.x), Double(q.y), Double(q.z)) / 16
                    }
                }
                let step = m - SIMD3(Double(g.x), Double(g.y), Double(g.z))
                let channel = abs(step.x) > abs(step.y) ? (abs(step.x) > abs(step.z) ? 0 : 2) : (abs(step.y) > abs(step.z) ? 1 : 2)
                guard abs(step[channel]) > 25 else { continue }
                ratios.append(Double(s[channel] - s0[channel]) / step[channel])
                let around = 0.2126 * m.x + 0.7152 * m.y + 0.0722 * m.z
                #expect(Self.luminance(s) * 255 > around - 2, "a star at (\(x), \(y)) is lost in the aurora")
            }
        }
        #expect(ratios.count >= 3, "\(ratios.count) star pixels inside the curtains")
        let mean = ratios.reduce(0, +) / Double(max(ratios.count, 1))
        #expect(mean > 0.3 && mean < 1.0, "the star moves by \(mean) of the aurora's step")
        for r in ratios { #expect(r > -0.25 && r < 1.25, "\(r)") }
    }

    /// The moon's halo is light laid over the stars, as sky.ts draws the moon after them (main.ts:356-361): a
    /// star in it stays lighter than the halo beside it, and the halo is partly covered, not dots.
    @Test func moonHaloLeavesStarsVisible() throws {
        var bright = Pin.night
        bright.aurora = 0
        bright.moonIllumination = 1
        let scene = try scene(bright, moon: MoonParams(radius: 6))
        guard case .moon(let draw) = scene.engineDraw(layer: Self.moon, frame: Self.frame(10)) else {
            Issue.record("no moon drawn")
            return
        }
        let cx = Double(draw.place.x), cy = Double(draw.place.y), r = Double(draw.place.z)
        let stars = render(scene, layer: Self.stars)
        let moon = render(scene, layer: Self.moon)
        let without = render(scene, layers: [Self.sky, Self.moon])
        let with = render(scene, layers: [Self.sky, Self.stars, Self.moon])
        var starPixels = 0, partial = 0, opaque = 0
        for y in 0..<Self.height {
            for x in 0..<Self.width {
                let d = Self.distance(x, y, cx, cy)
                guard d > r * 1.1, d < r * 3 else { continue }
                let a = Self.pixel(moon, x, y).w
                if a == 255 { opaque += 1 } else if a > 0 { partial += 1 }
                guard Self.pixel(stars, x, y).w == 255 else { continue }
                starPixels += 1
                // Every opaque star pixel is lighter than the sky, and the halo over it keeps 1 − halo (0.84 or
                // more) of that step: it stays lighter than the halo over the bare sky beside it.
                let lit = Self.luminance(Self.pixel(with, x, y)), bare = Self.luminance(Self.pixel(without, x, y))
                #expect(lit > bare, "a star pixel at (\(x), \(y)) is lost in the halo: \(lit) vs \(bare)")
            }
        }
        #expect(partial > 100 && opaque == 0, "the halo: \(partial) pixels partly covered, \(opaque) opaque")
        #expect(starPixels >= 5, "\(starPixels) star pixels in the halo")
    }

    // MARK: Revisions and the shared struct

    /// Each layer's revision follows what its shader reads: the same world and time give the same number, and
    /// each layer's own input moves it.
    @Test func revisionsFollowTheirInputs() throws {
        var quiet = Pin.night
        quiet.aurora = 0
        let calm = try scene(quiet)
        func revisions(_ scene: DocScene, _ t: Double, still: Bool = false) -> [Int?] {
            (0..<5).map { scene.revision(layer: $0, frame: Self.frame(t, still: still)) }
        }
        let a = revisions(calm, 10)
        #expect(a == revisions(calm, 10))
        // With no aurora, a tick later only the stars move.
        let b = revisions(calm, 10 + 1.0 / 24)
        #expect(a[Self.stars] != b[Self.stars])
        for layer in [Self.sky, Self.aurora, Self.moon, Self.sun] { #expect(a[layer] == b[layer], "layer \(layer)") }
        // With an aurora, the aurora moves, and so do the stars and the moon, which mix over its light.
        let lit = try scene(.night)
        let c = revisions(lit, 10), d = revisions(lit, 10 + 1.0 / 24)
        for layer in [Self.aurora, Self.stars, Self.moon] { #expect(c[layer] != d[layer], "layer \(layer)") }
        #expect(c[Self.sky] == d[Self.sky])
        // Still, nothing moves with the clock.
        #expect(revisions(lit, 10, still: true) == revisions(lit, 70, still: true))

        // The sun's elevation moves the sky; the moon's light and the aurora's strength their own layers.
        var later = quiet
        later.elevation = -8
        later.nightness = 0.8
        #expect(revisions(try scene(later), 10)[Self.sky] != a[Self.sky])
        var fuller = quiet
        fuller.moonIllumination = 0.9
        let moon = revisions(try scene(fuller), 10)
        #expect(moon[Self.moon] != a[Self.moon])
        #expect(moon[Self.sky] == a[Self.sky])
        var weaker = Pin.night
        weaker.aurora = 0.5
        #expect(revisions(try scene(weaker), 10)[Self.aurora] != c[Self.aurora])
    }

    /// In a still frame the stars' revision follows the live date only as their chart steps, a sixteenth of a
    /// minute at a time, not every fraction of a second (minor 3).
    @Test func stillStarsStepBySixteenthsOfAMinute() throws {
        final class Clock { var date = SkyShaderTests.date }
        let clock = Clock()
        var quiet = Pin.night
        quiet.aurora = 0
        let scene = try scene(quiet, date: { clock.date })
        var revisions: [Int?] = []
        for second in 0..<120 {
            clock.date = Self.date.addingTimeInterval(Double(second) * 0.5)
            revisions.append(scene.revision(layer: Self.stars, frame: Self.frame(10, still: true)))
        }
        let changes = zip(revisions, revisions.dropFirst()).filter { $0 != $1 }.count
        #expect(changes >= 8 && changes <= 17, "\(changes) changes in a minute")
    }

    // MARK: The look's dimming

    /// The scene pinned as `pin`, for the tune's tests.
    func scene(pin: Pin) throws -> DocScene { try scene(pin) }

    /// The layer alone for a world pinned as `pin`, with the look's tune.
    func render(layer: Int, pin: Pin, tune: SceneTune = SceneTune()) throws -> RGBAImage {
        let scene = try scene(pin)
        scene.tune = tune
        return render(scene, layer: layer)
    }

    var frame: SceneFrame { Self.frame(10) }

    /// The pixel's own values weighed for luminance, 0...1, not decoded: the shader's colour is what is dimmed.
    func luminance(_ image: RGBAImage, _ at: (x: Int, y: Int)) -> Double {
        Self.luminance(Self.pixel(image, at.x, at.y))
    }

    @Test func aDimmedSkyIsDarkerByThatMuchAndOnlyInItsPartOfTheDay() throws {
        let noon = Pin(elevation: 40)
        let plain = try render(layer: Self.sky, pin: noon)
        let dimmed = try render(layer: Self.sky, pin: noon, tune: SceneTune(skyDim: [.day: 0.5]))
        let at = (x: 100, y: 60)                                   // a point of plain sky
        #expect(abs(luminance(dimmed, at) - 0.5 * luminance(plain, at)) < 0.02)
        let nightOnly = try render(layer: Self.sky, pin: noon, tune: SceneTune(skyDim: [.night: 0.5]))
        #expect(nightOnly == plain)
    }

    @Test func aNewDimDrawsTheSkyAgain() throws {
        let scene = try scene(pin: Pin(elevation: 40))
        let before = scene.revision(layer: Self.sky, frame: frame)
        scene.tune = SceneTune(skyDim: [.day: 0.3])
        #expect(scene.revision(layer: Self.sky, frame: frame) != before)
    }

    /// The params each sky pipeline reads at buffers 1 and 2 match their Swift mirrors (minor 5).
    @Test func skyParamsLayoutsMatch() throws {
        func check(
            _ vertex: String, _ fragment: String, index: Int, stride: Int, offsets: [String: Int?], pointer: Bool = false,
            nested: (member: String, offsets: [String: Int?])? = nil
        ) throws {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = renderer.library.makeFunction(name: vertex)
            descriptor.fragmentFunction = renderer.library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor, options: [.bufferTypeInfo])
            let bindings = try #require(reflection).fragmentBindings
            let found = bindings.first { $0.index == index && $0.type == .buffer } as? MTLBufferBinding
            let binding = try #require(found, "\(fragment) buffer \(index)")
            #expect(binding.bufferDataSize == stride, "\(fragment) buffer \(index)")
            let type = try #require(pointer ? binding.bufferPointerType?.elementStructType() : binding.bufferStructType)
            #expect(Set(type.members.map(\.name)) == Set(offsets.keys), "\(fragment)")
            for member in type.members { #expect(offsets[member.name] == member.offset, "\(fragment).\(member.name)") }
            if let nested {
                let inner = try #require(type.memberByName(nested.member)?.structType())
                #expect(Set(inner.members.map(\.name)) == Set(nested.offsets.keys), "\(fragment).\(nested.member)")
                for member in inner.members {
                    #expect(nested.offsets[member.name] == member.offset, "\(fragment).\(nested.member).\(member.name)")
                }
            }
        }
        let look: [String: Int?] = [
            "top": MemoryLayout<SkyLook>.offset(of: \.top), "middle": MemoryLayout<SkyLook>.offset(of: \.middle),
            "horizon": MemoryLayout<SkyLook>.offset(of: \.horizon), "glow": MemoryLayout<SkyLook>.offset(of: \.glow),
            "place": MemoryLayout<SkyLook>.offset(of: \.place),
        ]
        let aurora: [String: Int?] = [
            "phases": MemoryLayout<AuroraLook>.offset(of: \.phases), "band": MemoryLayout<AuroraLook>.offset(of: \.band),
        ]
        try check("scene_full_target_vertex", "scene_sky_fragment", index: 1, stride: MemoryLayout<SkyLook>.stride, offsets: look)
        try check(
            "scene_aurora_vertex", "scene_aurora_fragment", index: 1, stride: MemoryLayout<AuroraDraw>.stride,
            offsets: [
                "sky": MemoryLayout<AuroraDraw>.offset(of: \.sky), "aurora": MemoryLayout<AuroraDraw>.offset(of: \.aurora),
                "box": MemoryLayout<AuroraDraw>.offset(of: \.box),
            ], nested: ("aurora", aurora))
        try check(
            "scene_sun_vertex", "scene_sun_fragment", index: 1, stride: MemoryLayout<SunDraw>.stride,
            offsets: [
                "sky": MemoryLayout<SunDraw>.offset(of: \.sky), "aurora": MemoryLayout<SunDraw>.offset(of: \.aurora),
                "place": MemoryLayout<SunDraw>.offset(of: \.place), "disc": MemoryLayout<SunDraw>.offset(of: \.disc),
                "over": MemoryLayout<SunDraw>.offset(of: \.over), "box": MemoryLayout<SunDraw>.offset(of: \.box),
            ], nested: ("sky", look))
        try check(
            "scene_moon_vertex", "scene_moon_fragment", index: 1, stride: MemoryLayout<MoonDraw>.stride,
            offsets: [
                "sky": MemoryLayout<MoonDraw>.offset(of: \.sky), "aurora": MemoryLayout<MoonDraw>.offset(of: \.aurora),
                "place": MemoryLayout<MoonDraw>.offset(of: \.place), "phase": MemoryLayout<MoonDraw>.offset(of: \.phase),
                "box": MemoryLayout<MoonDraw>.offset(of: \.box),
            ])
        let stars: [String: Int?] = [
            "sky": MemoryLayout<StarsDraw>.offset(of: \.sky), "aurora": MemoryLayout<StarsDraw>.offset(of: \.aurora),
            "look": MemoryLayout<StarsDraw>.offset(of: \.look), "more": MemoryLayout<StarsDraw>.offset(of: \.more),
            "box": MemoryLayout<StarsDraw>.offset(of: \.box),
        ]
        try check("scene_fill_stars_vertex", "scene_fill_stars_fragment", index: 1, stride: MemoryLayout<StarsDraw>.stride, offsets: stars)
        try check(
            "scene_catalogue_stars_vertex", "scene_catalogue_stars_fragment", index: 1, stride: MemoryLayout<StarsDraw>.stride,
            offsets: stars)
        try check(
            "scene_catalogue_stars_vertex", "scene_catalogue_stars_fragment", index: 2, stride: MemoryLayout<StarPoint>.stride,
            offsets: [
                "at": MemoryLayout<StarPoint>.offset(of: \.at), "move": MemoryLayout<StarPoint>.offset(of: \.move),
                "look": MemoryLayout<StarPoint>.offset(of: \.look),
            ], pointer: true)
        try check(
            "scene_chart_lines_vertex", "scene_chart_lines_fragment", index: 2, stride: MemoryLayout<LinePoint>.stride,
            offsets: [
                "a": MemoryLayout<LinePoint>.offset(of: \.a), "aMove": MemoryLayout<LinePoint>.offset(of: \.aMove),
                "b": MemoryLayout<LinePoint>.offset(of: \.b), "bMove": MemoryLayout<LinePoint>.offset(of: \.bMove),
            ], pointer: true)
    }

    @Test func engineUniformsLayoutMatches() throws {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = renderer.library.makeFunction(name: "scene_full_target_vertex")
        descriptor.fragmentFunction = renderer.library.makeFunction(name: "scene_sky_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let (_, reflection) = try renderer.device.makeRenderPipelineState(descriptor: descriptor, options: [.bufferTypeInfo])
        let bindings = try #require(reflection).fragmentBindings
        let uniforms = try #require(bindings.first { $0.index == 0 && $0.type == .buffer } as? MTLBufferBinding)
        #expect(uniforms.bufferDataSize == MemoryLayout<EngineUniforms>.stride)
        let members = try #require(uniforms.bufferStructType).members
        let offsets: [String: Int?] = [
            "size": MemoryLayout<EngineUniforms>.offset(of: \.size),
            "time": MemoryLayout<EngineUniforms>.offset(of: \.time),
            "horizonRow": MemoryLayout<EngineUniforms>.offset(of: \.horizonRow),
            "sun": MemoryLayout<EngineUniforms>.offset(of: \.sun),
            "moon": MemoryLayout<EngineUniforms>.offset(of: \.moon),
            "nightness": MemoryLayout<EngineUniforms>.offset(of: \.nightness),
            "greyness": MemoryLayout<EngineUniforms>.offset(of: \.greyness),
            "cover": MemoryLayout<EngineUniforms>.offset(of: \.cover),
            "wind": MemoryLayout<EngineUniforms>.offset(of: \.wind),
            "precipitation": MemoryLayout<EngineUniforms>.offset(of: \.precipitation),
            "stormAmount": MemoryLayout<EngineUniforms>.offset(of: \.stormAmount),
            "aurora": MemoryLayout<EngineUniforms>.offset(of: \.aurora),
            "scale": MemoryLayout<EngineUniforms>.offset(of: \.scale),
            "drift": MemoryLayout<EngineUniforms>.offset(of: \.drift),
        ]
        #expect(Set(members.map(\.name)) == Set(offsets.keys))
        for member in members { #expect(offsets[member.name] == member.offset, "\(member.name)") }
    }

    // MARK: Cost

    /// Each layer drawn 240 times in its own command buffer, timed by gpuEndTime − gpuStartTime, at 960 × 600
    /// and full screen. Only with COZYDEV_GPU_TIMING=1, so a busy machine does not fail `swift test` on time.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["COZYDEV_GPU_TIMING"] == "1"))
    func skyLayersTiming() throws {
        let night = try scene(.night)
        let dusk = try scene(Pin(elevation: 4, progress: 0.9, greyness: 0.2))
        let cases: [(String, DocScene, Int)] = [
            ("sky (dusk)", dusk, Self.sky), ("sun (dusk)", dusk, Self.sun), ("sky (night)", night, Self.sky),
            ("aurora", night, Self.aurora), ("stars", night, Self.stars), ("moon", night, Self.moon),
        ]
        for (width, height) in [(960, 600), (1512, 982)] {
            for (name, scene, layer) in cases {
                let textures = LayerTextures(device: renderer.device)
                textures.resize(base: (width, height), coarse: (width / 2, height / 2), specs: scene.layers, useCoarse: false)
                var times: [Double] = []
                for i in 0..<240 {
                    let frame = Self.frame(10 + Double(i) / 24, width: width, height: height)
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
                    times.append((buffer.gpuEndTime - buffer.gpuStartTime) * 1000)
                }
                times.sort()
                print(String(format: "GPU %@ at %d × %d: median %.3f ms, max %.3f ms (n 240)", name, width, height,
                             times[120], times[239]))
            }
        }
    }
}
