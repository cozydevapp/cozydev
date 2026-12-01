import Foundation
import Metal
import simd
import CozyCore

// The engine's weather and water: the clouds and the rain, snow and lightning (Weather.metal, from solar-clawd's
// hooks/glsl/clouds.ts), the sea and the lantern's beam (Sea.metal, from hooks/themes/fyr/glsl/sea.ts), and fire
// and smoke (Fire.metal, from hooks/glsl/common.ts). As with the sky, what is the same over the whole layer is
// worked out here once a frame, in `Double` where it grows with the clock, rounded to steps finer than a pixel
// or a colour can show; the rounded values are what the shader receives and the layer's revision, so a layer is
// redrawn exactly when one of them moves. Lengths are scene pixels, one to one with solar-clawd's points.

/// Three halftone turns, laid out as Metal's `float4 turns[3]`.
struct Turns: Hashable {
    var a: SIMD4<Float>
    var b: SIMD4<Float>
    var c: SIMD4<Float>
}

/// Matches `CloudsDraw` in Weather.metal.
struct CloudsDraw: Hashable {
    var sky: SkyLook
    var aurora: AuroraLook
    var look: SIMD4<Float>
    var topInk: SIMD4<Float>
    var underInk: SIMD4<Float>
    var grey: SIMD4<Float>
    var white: SIMD4<Float>
    var shade: SIMD4<Float>
    var gold: SIMD4<Float>
    /// 75°, 15° and 45°.
    var turns: Turns
    var box: SIMD4<Float>
    var more: SIMD4<Float>
    var saucer: SIMD4<Float>
}

/// Matches `CloudSlot` in Weather.metal: one cloud, drawn as its own quad over `box`.
struct CloudSlot: Hashable {
    var at: SIMD4<Float>
    var radii: SIMD4<Float>
    var more: SIMD4<Float>
    /// Its seed, its number of puffs and its slot.
    var ids: SIMD4<UInt32>
    /// x0, y0, x1, y1 in scene pixels, on whole pixels: every pixel it can touch.
    var box: SIMD4<Float>
}

/// Matches `WeatherDraw` in Weather.metal. The rain's three depths are x, y and z, the furthest first.
struct WeatherDraw: Hashable {
    var look: SIMD4<Float>
    var more: SIMD4<Float>
    var color: SIMD4<Float>
    var flash: SIMD4<Float>
    /// The share of a depth's columns that carry a streak on a pass down the window; w: how many splashes a point
    /// of a land throws up a tick.
    var chances: SIMD4<Float>
    /// A streak's length at each depth; w: the text's right edge, `noEdge` when there is none.
    var lengths: SIMD4<Float>
    /// How fast each depth falls; w: how far right of the edge the rain thins out.
    var falls: SIMD4<Float>
    /// A streak's alpha at its lower end at each depth, the night's share in it.
    var strengths: SIMD4<Float>
    /// x0, y0, x1, y1 in scene pixels: where it falls, the whole layer or the part right of the text.
    var box: SIMD4<Float>
    /// rgb: a splash's colour; w: how many of `lands` are lines, 0 for none and in snow.
    var splash = SIMD4<Float>.zero
    /// A splash's alpha on its first, second and third tick, the night's share in it; w: the tick it is now,
    /// 0 in a still frame.
    var splashes = SIMD4<Float>.zero
    /// x0, y0, x1, y1 in scene pixels: every pixel a splash can light, so the rest of the window never asks.
    var landsBox = SIMD4<Float>.zero
    var lands = RainLines()
    /// How far a flake sways to each side at each depth, in points; w: how far the snow drifts, in points
    /// sideways a point down, toward the left. Zero in rain.
    var sways = SIMD4<Float>.zero
    /// The middle of a flake's sway's period at each depth, in seconds; each flake's own is within 20 % of it.
    var periods = SIMD4<Float>.zero

    /// The edge of a window whose text has none: so far left that all the rain is kept.
    static let noEdge: Float = -1e6
}

/// The lines the rain splashes on, laid out as Metal's `float4 lands[8]`, `Caps.rainLands` of them: each x0, y0,
/// x1, y1 in scene pixels, the first `WeatherDraw.splash.w` of them given.
struct RainLines: Hashable {
    var a = SIMD4<Float>.zero, b = SIMD4<Float>.zero, c = SIMD4<Float>.zero, d = SIMD4<Float>.zero
    var e = SIMD4<Float>.zero, f = SIMD4<Float>.zero, g = SIMD4<Float>.zero, h = SIMD4<Float>.zero

    init() {}

    /// The first eight of `lines`.
    init(_ lines: [SIMD4<Float>]) {
        func line(_ i: Int) -> SIMD4<Float> { i < lines.count ? lines[i] : .zero }
        (a, b, c, d, e, f, g, h) = (line(0), line(1), line(2), line(3), line(4), line(5), line(6), line(7))
    }
}

/// How the rain falls this frame; nil when nothing falls.
struct RainLook: Equatable {
    /// 0.4, 1 or 1.7 for precipitation 1, 2 or 3.
    var amount: Double
    /// The night's share of the strength: 1 by day, 0.62 from nightness 0.6.
    var strength: Double
    /// Points sideways a point down, toward the left: min(2, wind / 6) × 0.15.
    var lean: Double
    /// The text's right edge in points, nil for the whole window.
    var edge: Double?
    var snow: Bool
}

/// Matches `SeaDraw` in Sea.metal. Its rows (`SeaRow`, one float4 a layer row) are worked out from it when it is
/// encoded.
struct SeaDraw: Hashable {
    var sky: SkyLook
    var box: SIMD4<Float>
    var look: SIMD4<Float>
    var water: SIMD4<Float>
    var freq: SIMD4<Float>
    var phases: SIMD4<Float>
    var glint: SIMD4<Float>
    var glintInk: SIMD4<Float>
    var lights: SIMD4<Float>
    var lightOn: SIMD4<Float>
    var glow: SIMD4<Float>
    var turn: SIMD4<Float>
    /// The rain that rings it. x: the amount, 0 for none or snow; y: the time; z: the text's right edge,
    /// `WeatherDraw.noEdge` when there is none; w: the night's share of the strength.
    var rain: SIMD4<Float>

    /// No rain on the sea.
    static let dry = SIMD4<Float>(0, 0, WeatherDraw.noEdge, 0)
}

/// Matches `BeamLight` in Sea.metal: one of the lantern's lights.
struct BeamLight: Hashable {
    var place: SIMD4<Float>
    var look: SIMD4<Float>

    static let none = BeamLight(place: .zero, look: .zero)
}

/// Two lights, laid out as Metal's `BeamLight lights[2]`.
struct BeamLights: Hashable {
    var first: BeamLight
    var second: BeamLight
}

/// Matches `BeamDraw` in Sea.metal.
struct BeamDraw: Hashable {
    var light: SIMD4<Float>
    var more: SIMD4<Float>
    var lights: BeamLights
    var box: SIMD4<Float>
    var lamp: SIMD4<Float>
}

/// Matches `FireDraw` in Fire.metal.
struct FireDraw: Hashable {
    var foot: SIMD4<Float>
    var heights: SIMD4<Float>
    var more: SIMD4<Float>
    /// 75°, 45° and 0°, the pink's, the orange's and the yellow's.
    var turns: Turns
    var box: SIMD4<Float>
}

/// Matches `SmokeDraw` in Fire.metal.
struct SmokeDraw: Hashable {
    var from: SIMD4<Float>
    var more: SIMD4<Float>
    var color: SIMD4<Float>
    var turn: SIMD4<Float>
    var fade: SIMD4<Float>
    var box: SIMD4<Float>
}

/// The lantern as the alarm has it this frame: its colour, and its beams with the turn each stands at.
struct Lantern {
    var color: SIMD3<Double>
    /// The calm beam and the hurried one, each with how much of the mix it has: the calm one alone, the
    /// hurried one alone once urgent, and both only over the 2 s the one fades into the other (sea.ts:150-152).
    var lights: [(phase: Double, strength: Double, amount: Double)]
    /// How much of the lamp's light a lamp-only beam shows now: 1, or less as urgent pulses (ruling R52). A beam with a
    /// ray ignores it; its faster sweep is urgent's motion.
    var pulse: Double = 1

    /// How far the lantern faces you, mixed as its beams are (sea.ts:146).
    var toward: Double {
        lights.map { max(0, sin($0.phase)) * $0.amount }.reduce(0, +)
    }
}

/// What `DocScene.prepare` makes for the weather and the water, once: their pipelines. Each layer is one draw
/// into its own cleared texture, so only the clouds, a quad a cloud, blend.
struct WeatherGPU {
    let device: MTLDevice
    let clouds: MTLRenderPipelineState
    let weather: MTLRenderPipelineState
    let sea: MTLRenderPipelineState
    let beam: MTLRenderPipelineState
    let fire: MTLRenderPipelineState
    let smoke: MTLRenderPipelineState
    let lights: MTLRenderPipelineState

    init(renderer: SceneRenderer) throws {
        device = renderer.device
        func make(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
            try renderer.pipeline(vertex: vertex, fragment: fragment, blended: false)
        }
        // Each cloud is its own quad, laid over the ones before it in slot order, premultiplied; the smoke over a fire
        // that carries its own (over a cleared layer blending changes nothing).
        clouds = try renderer.pipeline(vertex: "scene_clouds_vertex", fragment: "scene_clouds_fragment", blended: true)
        weather = try make("scene_full_target_vertex", "scene_weather_fragment")
        sea = try make("scene_sea_vertex", "scene_sea_fragment")
        beam = try make("scene_beam_vertex", "scene_beam_fragment")
        fire = try make("scene_fire_vertex", "scene_fire_fragment")
        smoke = try renderer.pipeline(vertex: "scene_smoke_vertex", fragment: "scene_smoke_fragment", blended: true)
        // A quad a light, each added to the ones before it.
        lights = try renderer.pipeline(vertex: "scene_lights_vertex", fragment: "scene_lights_fragment", blended: true)
    }
}

extension DocScene {
    // MARK: solar-clawd's inks and constants (hooks/paint.ts INKS, common.ts)

    static let inkBlue = SIMD3(0.0, 0.4706, 0.749)
    static let inkViolet = SIMD3(0.4627, 0.3569, 0.6549)
    static let inkIndigo = SIMD3(0.1804, 0.1922, 0.5725)
    static let cream = SIMD3(0.9608, 0.9373, 0.8784)
    /// How far apart the halftone's dots are at the unit (common.ts:327), never under 3 scene pixels.
    static func pitch(unit: Double) -> Double { max(3, unit * 0.24) }
    /// The beam stands lit at this turn once it no longer sweeps: pointing right, out of the window and turned away
    /// from you, as solar-clawd's beam stands at the moment compare measures it, 0.6 rad/s × scene time 20 s = 12 rad
    /// (sea.ts:146). solar-clawd itself never stands: its beam sweeps
    /// while lit (pace.ts:56). Here the flash is solar-clawd's least, half a unit round the lantern (sea.ts:116-118),
    /// and the wedge, at 84 % of its reach, runs out past the right edge, over none of the text.
    static let standingTurn = 12 - 2 * Double.pi
    /// The lowest Bayer threshold: an amount at or under it draws nothing.
    static let leastAmount = 0.5 / 16
    /// The least alpha an 8-bit pixel shows: light that fades by alpha (ruling R23) is gone under it.
    static let leastLight = 0.5 / 255

    /// solar-clawd's tone(): dimmed by k, pushed from its grey by SATURATION (common.ts:202).
    static func inkTone(_ c: SIMD3<Double>, _ k: Double) -> SIMD3<Double> { vivid(c * k, inkSaturation) }
    static func lift(_ c: SIMD3<Double>, _ k: Double) -> SIMD3<Double> { (inkTone(c, k) + c) / 2 }

    /// A screen's turn by `degrees`, as Metal's float2x2 by columns: (cos, −sin), (sin, cos).
    static func turn(_ degrees: Double) -> SIMD4<Float> {
        let a = degrees * .pi / 180
        return SIMD4(Float(cos(a)), Float(-sin(a)), Float(sin(a)), Float(cos(a)))
    }

    // MARK: common.ts's numbers, on the CPU, wrapping as GLSL's int does

    static func hashu(_ v: UInt32) -> UInt32 { EventHash.hashu(v) }

    static func rand(_ n: Int32) -> Double { EventHash.rand(n) }

    // MARK: What each kind draws

    /// What one of the weather's and the water's layers draws for this frame.
    func weatherDraw(layer: Int, frame: SceneFrame, moment: Moment) -> EngineDraw {
        let spec = doc.layers[layer]
        let world = moment.world
        let scale = frame.coarse ? 2.0 : 1.0
        let width = Double(max(frame.width, 1)) * scale, height = Double(max(frame.height, 1)) * scale
        let horizonRow = Self.horizonRow(height: frame.height, horizon: doc.horizon) * Int(scale)
        let unit = skyUnit(height: height)
        let clock = frame.still || !frame.time.isFinite ? 0 : frame.time
        let place = Layout(width: width, height: height, horizonRow: horizonRow, unit: unit, clock: clock)

        switch spec.kind {
        case .clouds:
            return cloudsDraw(layer: layer, frame: frame, moment: moment, at: place)
        case .weather:
            var params = WeatherParams()
            if case .weather(let given) = spec.params { params = given }
            return rainDraw(world, params, frame: frame, at: place)
        case .sea:
            var params = SeaParams()
            if case .sea(let given) = spec.params { params = given }
            return .sea(seaDraw(params, frame: frame, moment: moment, at: place))
        case .beam:
            var params = BeamParams()
            if case .beam(let given) = spec.params { params = given }
            return beamDraw(params, frame: frame, moment: moment, at: place)
        case .fire:
            var params = FireParams()
            if case .fire(let given) = spec.params { params = given }
            let fire = fireDraw(params, frame: frame, world: world, at: place)
            let smoke = params.smoke.flatMap { smokeDraw($0, frame: frame, world: world, at: place) }
            return fire == nil && smoke == nil ? .nothing : .fire(fire, smoke: smoke)
        case .smoke:
            var params = SmokeParams()
            if case .smoke(let given) = spec.params { params = given }
            return smokeDraw(params, frame: frame, world: world, at: place).map { .smoke($0) } ?? .nothing
        case .lights:
            guard case .lights(let params) = spec.params else { return .nothing }
            return lightsDraw(params, layer: layer, frame: frame, world: world, at: place)
        default:
            return .nothing
        }
    }

    /// The layer's size and the clock, in scene pixels and seconds.
    struct Layout {
        var width: Double
        var height: Double
        var horizonRow: Int
        var unit: Double
        /// 0 in a still frame.
        var clock: Double

        var pitch: Double { DocScene.pitch(unit: unit) }
    }

    /// A doc place's point in scene pixels.
    func point(_ name: String?, at place: Layout) -> SIMD2<Double>? {
        guard let name, let anchor = doc.places[name] else { return nil }
        let spot = Self.spot(anchor, width: Int(place.width), horizonRow: place.horizonRow)
        return SIMD2(Double(spot.x), Double(spot.y))
    }

    static func clamp01(_ x: Double) -> Double { x.isFinite ? min(max(x, 0), 1) : 0 }

    // MARK: Clouds (clouds.ts:18-140)

    /// The cloud's quad, from its origin in scene pixels: every point its puffs, its shape or its saucer cover, by
    /// the same tests Weather.metal makes, grown to whole pixels and a pixel more for the antialiased edge.
    static func cloudBox(_ slot: CloudSlot) -> SIMD4<Double> {
        let size = Double(slot.at.z), kind = Int(slot.at.w), bottom = Double(slot.more.w)
        var lo = SIMD2(Double.infinity, Double.infinity), hi = -lo
        switch kind {
        case 0, 5:
            let radii = [slot.radii.x, slot.radii.y, slot.radii.z, slot.radii.w, slot.more.x, slot.more.y].map(Double.init)
            for i in 0..<Int(slot.ids.y) {
                let r = radii[i], centre = SIMD2(Double(i) * size * 0.55, -r * 0.45)
                lo = simd_min(lo, centre - r)
                hi = simd_max(hi, centre + r)
            }
            hi.y = min(hi.y, bottom)
        case 1...4:
            let e = Self.cloudShapeExtents[kind - 1]
            lo = SIMD2(e.x, e.y) * size
            hi = SIMD2(e.z * size, min(e.w * size, bottom))
        default:
            let px = max(1, size / 6), centre = SIMD2(3.5, 2.3) * px
            lo = centre - SIMD2(5, 4) * px
            hi = centre + SIMD2(5, 4) * px
        }
        let at = SIMD2(Double(slot.at.x), Double(slot.at.y))
        return SIMD4(
            (at.x + lo.x).rounded(.down) - 1, (at.y + lo.y).rounded(.down) - 1, (at.x + hi.x).rounded(.up) + 1,
            (at.y + hi.y).rounded(.up) + 1)
    }

    /// Where the rare shapes' melted puffs can reach, in sizes from the cloud's origin (x0, y0, x1, y1): the box round
    /// every point where Σ r² / d² passes 0.85 with r = 0.26 sizes, which holds Weather.metal's Σ r² / (d² + 0.5) at
    /// any size, sampled every 0.005 sizes and grown by 0.01 (`cloudQuadsHoldTheirClouds` samples it again).
    static let cloudShapeExtents: [SIMD4<Double>] = [
        SIMD4(-0.54, -0.79, 3.48, 2.42), SIMD4(-0.63, -0.73, 3.15, 2.64), SIMD4(-0.65, -0.53, 6.03, 2.68),
        SIMD4(-0.61, -0.50, 3.40, 2.66),
    ]

    func cloudsDraw(layer: Int, frame: SceneFrame, moment: Moment, at place: Layout) -> EngineDraw {
        let world = moment.world
        let cover = Self.clamp01(world.cover)
        // The lighter sky has none.
        guard !frame.light else { return .nothing }
        let (w, h, unit) = (place.width, place.height, place.unit)
        let count = Self.cloudCount(cover: cover)
        let base = unit * 3.2
        let margin = base * 6, span = w + margin * 2
        let speed = w / Self.cloudSecondsPerWidth
        let travel = frame.still || !moment.cloudTravel.isFinite ? 0 : moment.cloudTravel
        var slots: [CloudSlot] = []
        var saucer = false
        var union: SIMD4<Double>?
        for slot in 0..<Int32(count) {
            let travelled = Self.rand(slot &* 977 &+ 5) * span + travel * speed * (0.6 + Self.rand(slot &* 31 &+ 2) * 0.8)
            // Its x is unstepped, as solar-clawd's float position is (ruling R38): at 0.03–0.11 pixels a tick, a step of
            // 1/16 pixel left it standing still one tick in four and catching up the next, uneven to the eye. The
            // layer is drawn every tick anyway, and a still frame's travel is 0, so its revision holds still there.
            let x = Double(Float(travelled - span * (travelled / span).rounded(.down) - margin))
            // Out of sight sideways, as the shader's first quick out has it.
            if x - base * 2.8 > w || x + base * 9.8 < 0 { continue }
            let lap = Int32(truncatingIfNeeded: Int64((travelled / span).rounded(.down)))
            let seed = Int32(bitPattern: Self.hashu(UInt32(bitPattern: slot &* 7919 &+ lap &* 104_729 &+ 11)) >> 1)
            let size = base * (0.7 + Self.rand(seed &+ 9) * 0.6)
            let y = (h * (0.06 + 0.44 * Self.rand(seed &+ 1))).rounded(.down)
            var kind: UInt32 = 0
            if Self.rand(seed &+ 3) < 0.08 { kind = 1 + Self.hashu(UInt32(bitPattern: seed)) % 6 }
            let puffs = 3 + UInt32(bitPattern: seed) % 4
            var radii = [Double](repeating: 0, count: 6)
            var minY = 1e9, maxY = -1e9, bottom = 0.0
            if kind == 0 || kind == 5 {
                for i in 0..<Int(puffs) {
                    let middle = 1 - abs(Double(i) / Double(puffs - 1) - 0.5) * 1.2
                    let r = size * (0.35 + 0.35 * middle) * (0.8 + Self.rand(seed &+ Int32(i)) * 0.4)
                    radii[i] = r
                    minY = min(minY, -r * 0.45 - r * 1.6)
                    maxY = max(maxY, -r * 0.45 + r * 1.6)
                }
                bottom = maxY - (maxY - minY) * 0.35
            } else if kind <= 4 {
                let cell = size * 0.42, r = cell * 0.62
                for (row, bits) in Self.cloudShapes[Int(kind) - 1].enumerated() where bits != 0 {
                    minY = min(minY, Double(row) * cell - r * 1.6)
                    maxY = max(maxY, Double(row) * cell + r * 1.6)
                }
                bottom = maxY
            }
            var cloud = CloudSlot(
                at: SIMD4(Float(x), Float(y), Float(size), Float(kind)),
                radii: SIMD4(Float(radii[0]), Float(radii[1]), Float(radii[2]), Float(radii[3])),
                more: SIMD4(Float(radii[4]), Float(radii[5]), Float(minY), Float(bottom)),
                ids: SIMD4(UInt32(bitPattern: seed), puffs, UInt32(slot), 0), box: .zero)
            // Its quad, held inside the layer; one wholly outside it is not drawn.
            let box = Self.cloudBox(cloud)
            let held = SIMD4(max(box.x, 0), max(box.y, 0), min(box.z, w), min(box.w, h))
            guard held.z > held.x, held.w > held.y else { continue }
            cloud.box = SIMD4<Float>(held)
            if kind == 6 { saucer = true }
            union = union.map { SIMD4(min($0.x, held.x), min($0.y, held.y), max($0.z, held.z), max($0.w, held.w)) } ?? held
            slots.append(cloud)
        }
        guard !slots.isEmpty, let union else { return .nothing }

        let sky = skyLook(world)
        let k = Double(sky.top.w)
        let e = world.sun.elevation.isFinite ? min(max(world.sun.elevation, -90), 90) : 0
        let day = Self.smoothstep(-8, 6, e)
        let golden = Self.clamp01(1 - abs(e - 2) / 9)
        let top = Self.inkTone(Self.mix(Self.mix(Self.inkViolet, Self.inkPink, day), Self.inkOrange, golden * 0.6), k)
        let under = Self.inkTone(Self.mix(Self.inkIndigo, Self.inkBlue, day), k)
        let horizonShare = 1 - min(max(doc.horizon.isFinite ? doc.horizon : Dome.defaultHorizon, 0), 1)
        let saucerLook: SIMD4<Float> =
            saucer
            ? SIMD4(
                Float(EngineUniforms.wrap(place.clock * 1.3, 2 * .pi)), Float(EngineUniforms.wrap(place.clock * 1.7, 2 * .pi)),
                Float(EngineUniforms.wrap(place.clock * 3, 5).rounded(.down)), 0)
            : .zero
        let draw = CloudsDraw(
            sky: sky,
            aurora: auroraBeneath(layer, world: world, clock: place.clock, height: h, horizon: horizonShare),
            look: SIMD4(
                Float(place.pitch), Self.step(0.55 + cover * 0.3, 1024), Self.step(day, 1024), Self.step(golden, 1024)),
            topInk: Self.step(top, 1024, w: Self.step(0.45 + 0.35 * day, 1024)),
            underInk: Self.step(under, 1024, w: Float(unit)),
            grey: Self.step(Self.inkTone(SIMD3(0.604, 0.639, 0.769), k), 1024, w: 0),
            white: Self.step(Self.inkTone(SIMD3(1, 1, 1), k), 1024, w: 0),
            shade: Self.step(Self.inkTone(SIMD3(1.0, 0.478, 0.541), k), 1024, w: 0),
            gold: Self.step(Self.inkTone(SIMD3(1.0, 0.827, 0.42), k), 1024, w: 0),
            turns: Turns(a: Self.turn(75), b: Self.turn(15), c: Self.turn(45)),
            box: SIMD4<Float>(union),
            more: SIMD4(Float(base), Float(slots.count), 0, 0),
            saucer: saucerLook)
        return .clouds(draw, slots: slots)
    }

    /// How many clouds float at a cover, 5 to 9 (clouds.ts:21): five faint ones even in a clear sky.
    static func cloudCount(cover: Double) -> Int { min(9, Int((5 + clamp01(cover) * 4 + 0.5).rounded(.down))) }

    /// clouds.ts's width-crossing time at no wind (EngineUniforms's).
    static var cloudSecondsPerWidth: Double { EngineUniforms.cloudSecondsPerWidth }

    /// The rare shapes, a row a number, the first cell in the lowest bit (hooks/sky.ts RARE_SHAPES), as Weather.metal
    /// has them.
    static let cloudShapes: [[UInt32]] = [
        [0x7E, 0x5A, 0xFF, 0x7E, 0x5A, 0x00],
        [0x36, 0x7F, 0x7F, 0x3E, 0x1C, 0x08],
        [0x2800, 0x207E, 0x31FF, 0x1FFF, 0x07FE, 0x0000],
        [0x0A, 0x0A, 0x0F, 0x7F, 0xFE, 0x44],
    ]

    static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * t }

    // MARK: Rain, snow and lightning (the lightning from clouds.ts:167-191)

    /// The rain's depths, the furthest first: how many streaks stand in 100 points of width at once, a streak's
    /// length in points, its fall in points a second and its alpha at its lower end. The far ones are short, slow
    /// and faint, the near ones long, fast and bright.
    static let rainDepths: [(per100: Double, length: Double, fall: Double, strength: Double)] =
        [(44, 4, 150, 0.30), (26, 6, 240, 0.45), (11, 9, 340, 0.62)]
    /// How far a streak leans at the slant 1, in points sideways a point down.
    static let rainLean = 0.15
    /// How many splashes a point of a land throws up a tick at the amount 1.
    static let splashRate = 0.022
    /// A splash's alpha by day on its first tick, its second and its third; then it is gone.
    static let splashAlphas = SIMD3(0.75, 0.6, 0.32)
    static let splashColor = SIMD3(226.0, 236.0, 255.0) / 255
    /// The snow's depths, the furthest first: how many flakes stand in 100 points of width at once, a flake's
    /// diameter in points, its fall in points a second, how far it sways to each side in points, the middle of
    /// its sway's period in seconds (each flake's own within 20 % of it) and its alpha at its middle. The far ones
    /// are small, slow and faint, the near ones large, quick, swaying wide and bright.
    static let snowDepths: [(per100: Double, size: Double, fall: Double, sway: Double, period: Double, strength: Double)] =
        [(30, 1, 14, 2, 3.2, 0.55), (16, 1.5, 24, 4, 4, 0.75), (6, 2.5, 38, 7, 5, 0.95)]

    /// How far the wind drives the snow, in points sideways a point down, toward the left as the rain leans: nearly
    /// level in a storm.
    static func snowDrift(wind: Double) -> Double { min(3, wind / 4) }

    /// How the rain or the snow falls for the world and the frame; nil when nothing falls: no precipitation, or a
    /// text that runs to the layer's right edge or past it, which leaves no gap to fall in. Where the theme says
    /// that all that falls is snow, drizzle, rain and thunder fall as snow in the rain's three amounts; where it says
    /// rain, real snow falls as rain in the rain's middle amount, and splashes, rings and drops on his cap with it.
    func rainLook(_ world: WorldSnapshot, frame: SceneFrame) -> RainLook? {
        let precipitation = world.precipitation
        guard (1...4).contains(precipitation) else { return nil }
        let width = max(frame.width, 1) * (frame.coarse ? 2 : 1)
        if let left = RainEdge.left(textRight: frame.textRight, width: width), left >= width { return nil }
        let wind = world.wind.isFinite ? max(world.wind, 0) : 0
        return RainLook(
            amount: precipitation == 1 ? 0.4 : precipitation == 3 ? 1.7 : 1,
            strength: 1 - 0.38 * Self.clamp01((Self.clamp01(world.nightness) - 0.2) / 0.4),
            lean: min(2, wind / 6) * Self.rainLean, edge: frame.textRight, snow: (precipitation == 4 && falls != .rain) || falls == .snow)
    }

    func rainDraw(_ world: WorldSnapshot, _ params: WeatherParams, frame: SceneFrame, at place: Layout) -> EngineDraw {
        guard let look = rainLook(world, frame: frame) else { return .nothing }
        // Snow that falls as rain is rain's middle amount in every table below.
        let precipitation = world.precipitation == 4 && falls == .rain ? 2 : world.precipitation
        let unit = place.unit
        let wind = world.wind.isFinite ? max(world.wind, 0) : 0
        // The columns the lightning lights.
        let every: Float = [1: 9, 2: 4, 3: 3, 4: 6][precipitation]!
        // Drizzle falls slower in shorter streaks, a downpour faster in longer ones.
        let quick = precipitation == 1 ? 0.6 : precipitation == 3 ? 1.2 : 1
        let long = precipitation == 1 ? 0.7 : precipitation == 3 ? 1.15 : 1
        // One number a depth, the furthest first, with `w` beside them: the rain's, or the snow's, which falls
        // half as fast again in a storm.
        let storm = world.storm ? 1.5 : 1
        func depths(
            _ rain: ((per100: Double, length: Double, fall: Double, strength: Double)) -> Double,
            snow: ((per100: Double, size: Double, fall: Double, sway: Double, period: Double, strength: Double)) -> Double,
            w: Float
        ) -> SIMD4<Float> {
            let d = look.snow ? Self.snowDepths.map(snow) : Self.rainDepths.map(rain)
            return SIMD4(Float(d[0]), Float(d[1]), Float(d[2]), w)
        }
        // Lightning lights the sky for 0.12 s every 6 s, never in a still frame, and never where the theme turned it off.
        let lightning = params.lightning ?? WeatherParams.defaultLightning
        let flash = lightning && precipitation == 3 && !frame.still && EngineUniforms.wrap(place.clock, 6) < 0.12 ? 0.25 : 0
        let color = look.snow ? SIMD3(1.0, 1.0, 1.0) : SIMD3(222.0, 234.0, 255.0) / 255
        let left = RainEdge.left(textRight: look.edge, width: Int(place.width)) ?? 0
        // The lines the rain splashes on, where they stand in this window; snow does not splash, and a line whose
        // ends meet in a window this wide has no length to splash on.
        var lines: [SIMD4<Float>] = []
        for land in (look.snow ? [] : params.lands ?? []).prefix(SceneDocReader.Caps.rainLands) {
            let from = Self.spot(land.from, width: Int(place.width), horizonRow: place.horizonRow)
            let to = Self.spot(land.to, width: Int(place.width), horizonRow: place.horizonRow)
            if from != to { lines.append(SIMD4(Float(from.x), Float(from.y), Float(to.x), Float(to.y))) }
        }
        // A splash reaches two of the layer's pixels out to the sides and two up from its line; a third covers the
        // line's own place within its pixel.
        let reach = Float(frame.coarse ? 6 : 3)
        let reached = lines.reduce(SIMD4<Float>(.infinity, .infinity, -.infinity, -.infinity)) { box, line in
            SIMD4(
                min(box.x, line.x, line.z), min(box.y, line.y, line.w), max(box.z, line.x, line.z), max(box.w, line.y, line.w))
        }
        let alphas = Self.splashAlphas * look.strength
        // Whole ticks, 0 in a still frame, which so shows the splashes of time 0.
        let tick = (EngineUniforms.wrap(place.clock, EngineUniforms.timeLoop) * Double(FrameSchedule.ticksPerSecond)).rounded()
        let draw = WeatherDraw(
            look: SIMD4(every, 0, Self.step(look.lean / Self.rainLean, 256), Float(unit * 0.5)),
            more: SIMD4(0, look.snow ? 1 : 0, Float(flash), Float(unit)),
            color: SIMD4(SIMD3<Float>(color), 0),
            flash: SIMD4(1, 0.953, 0.627, 0),
            chances: depths(
                { $0.per100 / 100 * look.amount }, snow: { $0.per100 / 100 * look.amount },
                w: Float(Self.splashRate * look.amount)),
            lengths: depths(
                { $0.length * long }, snow: { $0.size }, w: look.edge.map { Float($0) } ?? WeatherDraw.noEdge),
            falls: depths({ $0.fall * quick }, snow: { $0.fall * storm }, w: Float(RainEdge.fade)),
            strengths: depths(
                { Double(Self.step($0.strength * look.strength, 1024)) },
                snow: { Double(Self.step($0.strength * look.strength, 1024)) }, w: 0),
            box: SIMD4(Float(left), 0, Float(place.width), Float(place.height)),
            splash: SIMD4(SIMD3<Float>(Self.splashColor), Float(lines.count)),
            splashes: SIMD4(Self.step(alphas.x, 1024), Self.step(alphas.y, 1024), Self.step(alphas.z, 1024), Float(tick)),
            landsBox: lines.isEmpty ? .zero : reached + SIMD4(-reach, -reach, reach, 0),
            lands: RainLines(lines),
            sways: look.snow
                ? depths({ _ in 0 }, snow: { $0.sway }, w: Float(Self.step(Self.snowDrift(wind: wind), 256))) : .zero,
            periods: look.snow ? depths({ _ in 0 }, snow: { $0.period }, w: 0) : .zero)
        let time = frame.still ? 0 : Float(EngineUniforms.wrap(place.clock, EngineUniforms.timeLoop))
        return .weather(draw, time: time)
    }

    // MARK: The lantern (sea.ts:139-153)

    /// The lantern's colour and its beams for this frame, or nil while it is off (sea.ts:139-153). The calm beam
    /// turns at 0.6 rad/s and strength 0.75. Once the question has waited `SceneSignals.urgentAfter`, it fades
    /// over 2 s into the hurried one, at 1.2 rad/s and strength 1, so the beam never jumps to where the faster
    /// sweep has it; both show only during that fade. They sweep while the director says so, and stand at
    /// `standingTurn` once it does not, or in a still frame. The turns are the clock's, wrapped in `Double`.
    func lantern(_ params: BeamParams, frame: SceneFrame, moment: Moment) -> Lantern? {
        let output = engineDirectorOutput(for: frame)
        guard output.light != .off else { return nil }
        let (urgent, pulse) = alarmGlow(output, frame: frame, date: moment.date)
        let asking = SkyStops.rgb(params.asking ?? BeamParams.defaultAsking)
        let color: SIMD3<Double>
        switch output.light {
        case .done: color = SkyStops.rgb(params.done ?? BeamParams.defaultDone)
        case .urgent: color = Self.mix(asking, SkyStops.rgb(params.urgent ?? BeamParams.defaultUrgent), urgent)
        default: color = asking
        }
        var calm = Self.standingTurn, hurried = Self.standingTurn
        if output.lightSweeps && !frame.still && frame.time.isFinite {
            calm = EngineUniforms.wrap(0.6 * frame.time, 2 * .pi)
            hurried = EngineUniforms.wrap(1.2 * frame.time, 2 * .pi)
        }
        var lights: [(phase: Double, strength: Double, amount: Double)] = []
        if urgent < 1 { lights.append((calm, 0.75, 1 - urgent)) }
        if urgent > 0 { lights.append((hurried, 1, urgent)) }
        return Lantern(color: color, lights: lights, pulse: pulse)
    }

    /// How far an urgent light has come in over its 2 s, 0 to 1 (0 while the light is not urgent), and its pulse:
    /// what the lantern and a thing in the alarm's light (`LayerItem.alarmLight`) both show of urgent.
    func alarmGlow(frame: SceneFrame, moment: Moment) -> (urgent: Double, pulse: Double) {
        alarmGlow(engineDirectorOutput(for: frame), frame: frame, date: moment.date, depth: Self.thingPulseDepth)
    }

    /// `alarmGlow(frame:moment:)` for a direction already asked. A lamp-only urgent pulses (ruling R52): full on the
    /// whole second, `pulseDepth` dimmer on the half, eased by a cosine, coming in with urgent's fade; steady in a
    /// still frame and while the light stands.
    /// `depth` is how far the pulse falls: the lamp's `pulseDepth`, or `thingPulseDepth` for the alarm's things.
    func alarmGlow(_ output: DirectorOutput, frame: SceneFrame, date: Date, depth: Double = pulseDepth)
        -> (urgent: Double, pulse: Double)
    {
        let signals = frame.signals
        let asked = signals.waiting == .asking ? signals.waitingSince.map { date.timeIntervalSince($0) } ?? 0 : 0
        let urgent = output.light == .urgent ? Self.smoothstep(0, 2, asked - SceneSignals.urgentAfter) : 0
        var pulse = 1.0
        if output.lightSweeps && !frame.still && frame.time.isFinite && urgent > 0 {
            let swing = 0.5 - 0.5 * cos(2 * .pi * EngineUniforms.wrap(Self.pulseHz * frame.time, 1))
            pulse = 1 - depth * urgent * swing
        }
        return (urgent, pulse)
    }

    // MARK: The beam (sea.ts:97-119)

    func beamDraw(_ params: BeamParams, frame: SceneFrame, moment: Moment, at place: Layout) -> EngineDraw {
        guard let lantern = lantern(params, frame: frame, moment: moment),
            let origin = point(params.origin ?? doc.alarm.place, at: place)
        else { return .nothing }
        let s = params.size ?? BeamParams.defaultSize * place.unit
        let reachAcross = 0.45 * place.height
        let foot = Double(place.horizonRow)
        var lights: [BeamLight] = []
        // The box round every beam's wedge, its own corners cut at the horizon, and round its flash as far as the
        // beams' flashes together still show.
        // With no ray (ruling R51) only the lamp lights: no light turns, and the box is the lamp's alone.
        let rays = params.drawsRay ? lantern.lights : []
        var lo = origin, hi = origin
        var boxed = false
        let peaks = rays.map { light in
            (0.35 + 0.55 * max(0, sin(light.phase))) * (0.6 + 0.4 * light.strength) * light.amount
        }
        let together = peaks.reduce(0, +)
        for light in rays {
            boxed = true
            let across = Double(Self.step(cos(light.phase), 4096)), toward = Double(Self.step(sin(light.phase), 4096))
            let strength = Double(Self.step(light.strength, 1024)), amount = Double(Self.step(light.amount, 1024))
            let reach = reachAcross * abs(across)
            if reach > 0, origin.y < foot {
                let side = across >= 0 ? 1.0 : -1.0
                let n = (1 + 0.05 * 0.05).squareRoot()
                let dir = SIMD2(side, -0.05) / n, across2 = SIMD2(0.05, side) / n
                let end = origin + dir * reach
                let near = 0.15 * s, far = reach * 0.105 + 0.15 * s
                for corner in [origin + across2 * near, origin - across2 * near, end + across2 * far, end - across2 * far] {
                    let p = SIMD2(corner.x, min(corner.y, foot))
                    lo = simd_min(lo, p)
                    hi = simd_max(hi, p)
                }
            }
            let lit = max(0, toward)
            if together > Self.leastLight {
                let r = s * (0.5 + 1.4 * lit * lit) * log(together / Self.leastLight)
                lo = simd_min(lo, origin - SIMD2(repeating: r))
                hi = simd_max(hi, origin + SIMD2(repeating: r))
            }
            lights.append(
                BeamLight(
                    place: SIMD4(Float(origin.x), Float(origin.y), Float(across), Float(toward)),
                    look: SIMD4(Float(strength), Float(amount), 0, 0)))
        }
        // The lamp, filled whichever way the beams point, inside the box too.
        var lamp = SIMD4<Float>.zero
        if let given = params.lamp, let from = given.at == nil ? origin : point(given.at, at: place) {
            let corner = from + SIMD2(given.x, given.y), far = corner + SIMD2(given.w, given.h)
            lamp = SIMD4(Self.step(corner.x, 16), Self.step(corner.y, 16), Self.step(far.x, 16), Self.step(far.y, 16))
            lo = boxed ? simd_min(lo, corner) : corner
            hi = boxed ? simd_max(hi, far) : far
            boxed = true
        }
        guard boxed else { return .nothing }
        lo = simd_max(lo - 1, .zero)
        hi = simd_min(hi + 1, SIMD2(place.width, place.height))
        guard hi.x > lo.x, hi.y > lo.y else { return .nothing }
        let draw = BeamDraw(
            light: Self.step(lantern.color, 1024, w: Float(s)),
            more: SIMD4(
                Float(reachAcross), Float(foot), Float(lights.count),
                params.lamp == nil ? 0 : Float(Self.lampLight) * (params.drawsRay ? 1 : Self.step(lantern.pulse, 64))),
            lights: BeamLights(first: lights.first ?? .none, second: lights.count > 1 ? lights[1] : .none),
            box: SIMD4(Float(lo.x.rounded(.down)), Float(lo.y.rounded(.down)), Float(hi.x.rounded(.up)), Float(hi.y.rounded(.up))),
            lamp: lamp)
        return .beam(draw)
    }

    /// How much of the light's colour the lamp holds: fyr's lit glass, 0.95 of it over the sky (sea.ts:192-194).
    static let lampLight = 0.95

    /// A lamp-only urgent's pulse (ruling R52): once a second, down to half its light and back. A rayed urgent tells
    /// itself apart in the corner of the eye by sweeping twice as fast; a window or a lamp has no sweep, and the eye's
    /// edge sees change far better than hue, so its light swells and falls instead. Once a second reads at a glance
    /// and stays well under the 3 Hz where flashing starts to grate (WCAG 2.3.1's threshold); half its light is a
    /// change the eye's edge catches over any sky, while the lamp never goes dark, so it still reads lit.
    public static let pulseHz = 1.0
    static let pulseDepth = 0.5
    /// The pulse of a thing in the alarm's light (`LayerItem.alarmLight`) and of a light on one: a quarter down, not
    /// half. A lantern lit all the way up is all light, and at the lamp's depth it went dark and read as going out.
    public static let thingPulseDepth = 0.25

    /// The lantern of a beam layer this frame, in scene pixels of a frame on the base grid: the point its beams
    /// turn about, its unit `s`, and whether every beam points straight across; nil while the light is off, and for a
    /// beam with no ray (ruling R51), which has no beams to turn. For
    /// `cozydev-theme check`, which sums the beams' light past three units from the lantern.
    public func beamLantern(layer: Int, frame: SceneFrame) -> (origin: SIMD2<Double>, size: Double, across: Bool)? {
        guard doc.layers.indices.contains(layer), case .beam(let draw) = engineDraw(layer: layer, frame: frame),
            draw.more.z > 0
        else {
            return nil
        }
        let lights = draw.more.z > 1 ? [draw.lights.first, draw.lights.second] : [draw.lights.first]
        let origin = SIMD2(Double(draw.lights.first.place.x), Double(draw.lights.first.place.y))
        return (origin, Double(draw.light.w), lights.allSatisfy { abs($0.place.z) == 1 })
    }

    // MARK: The sea (sea.ts:35-95)

    func seaDraw(_ params: SeaParams, frame: SceneFrame, moment: Moment, at place: Layout) -> SeaDraw {
        let world = moment.world
        let (w, h, unit, clock) = (place.width, place.height, place.unit, place.clock)
        let level = Double(place.horizonRow)
        let sky = skyLook(world)
        let k = Double(sky.top.w)
        let night = Self.clamp01(world.nightness)
        let e = world.sun.elevation.isFinite ? min(max(world.sun.elevation, -90), 90) : 0
        let isDay = world.arc?.isDay ?? (e > 0)
        let wind = world.wind.isFinite ? max(world.wind, 0) : 0
        let swell = Self.smoothstep(4, 20, wind)
        let water = Self.inkTone(Self.mix(Self.inkBlue, Self.inkIndigo, 0.5), k) * (1 - 0.7 * night)
        // The sun low over it, or the moon by night.
        var glintX = 0.0, glintStrength = 0.0, glintInk = SIMD3<Double>.zero
        if isDay && e < 25 {
            let progress = world.arc.map { Self.clamp01($0.progress) } ?? 0.5
            glintX = w * (Self.arcLeft + (Self.arcRight - Self.arcLeft) * progress)
            glintStrength = 0.9
            glintInk = Self.mix(Self.inkYellow, Self.inkOrange, Self.smoothstep(12, 2, e))
        } else if !isDay, world.moon.position.elevation > 0 {
            let horizonShare = 1 - min(max(doc.horizon.isFinite ? doc.horizon : Dome.defaultHorizon, 0), 1)
            let d = Dome.point(world.moon.position, horizon: horizonShare, zenithY: horizonShare * 40 / 130)
            glintX = w / 2 + d.x * h
            // Gone with the moon itself under an overcast sky.
            let grey = world.greyness.isFinite ? min(max(world.greyness, 0), 1) : 0
            glintStrength = 0.9 * Self.clamp01(world.moon.illumination) * Self.overcastFade(grey)
            glintInk = Self.cream
        }
        // The lit places and the lantern's light on them.
        var lights = SIMD4<Float>.zero, on = SIMD4<Float>.zero
        for (i, name) in (params.lights ?? []).prefix(SeaParams.maxLights).enumerated() {
            guard let p = point(name, at: place) else { continue }
            lights[i] = Float(p.x)
            on[i] = 1
        }
        // The lantern's light is the alarm's beam layer's, in its colours.
        var glow = SIMD4<Float>.zero
        var beam = BeamParams()
        if case .beam(let given)? = doc.layers.first(where: { $0.name == doc.alarm.beamLayer })?.params { beam = given }
        if on != .zero, let lantern = lantern(beam, frame: frame, moment: moment) {
            glow = Self.step(lantern.color, 1024, w: Self.step(0.35 + 0.45 * lantern.toward, 1024))
        }
        let scale = frame.coarse ? 2.0 : 1.0
        let bottom = min(h, (level + 0.08 * h).rounded(.up) + 1)
        let first = (level / scale).rounded(.down), last = (bottom / scale).rounded(.up)
        let tau = 2 * Double.pi
        // Rain rings it where it lands, by the weather's own amount, edge and strength; snow does not.
        var rain = SeaDraw.dry
        if let look = rainLook(world, frame: frame), !look.snow {
            rain = SIMD4(
                Float(look.amount), frame.still ? 0 : Float(EngineUniforms.wrap(clock, EngineUniforms.timeLoop)),
                look.edge.map { Float($0) } ?? WeatherDraw.noEdge, Self.step(look.strength, 1024))
        }
        return SeaDraw(
            sky: sky,
            box: SIMD4(Float((0.62 * w).rounded(.down)), Float(level), Float(w), Float(bottom)),
            look: SIMD4(Float(level), Float(unit), Float(Self.whole(place.pitch)), Self.step(swell, 1024)),
            water: Self.step(water, 1024, w: Float(w)),
            freq: SIMD4(Float(1 / (2.5 * unit)), Float(1 / (0.7 * unit)), Float(1 / (2.9 * unit)), Float(1 / (0.6 * unit))),
            phases: SIMD4(
                Float(EngineUniforms.wrap(1.6 * clock, tau)), Float(EngineUniforms.wrap(0.7 * clock, tau)),
                Float(EngineUniforms.wrap(0.3 * clock, tau)), Float(EngineUniforms.wrap(1.3 * clock, tau))),
            glint: SIMD4(Self.step(glintX, 16), Self.step(glintStrength, 1024), Float(first), Float(max(last - first, 0))),
            glintInk: Self.step(glintInk, 1024, w: Float(place.pitch)),
            lights: lights, lightOn: on, glow: glow, turn: Self.turn(15), rain: rain)
    }

    /// The sea's rows, one a layer row from `glint.z`: how far the swell heaves it, its fade down into the sky,
    /// and 1 / its glitter columns' widths (sea.ts:61-91).
    static func seaRows(_ draw: SeaDraw, scale: Double, height: Double) -> [SIMD4<Float>] {
        let level = Double(draw.look.x), unit = Double(draw.look.y), swell = Double(draw.look.w)
        let first = Int(draw.glint.z), count = Int(draw.glint.w)
        return (0..<max(count, 1)).map { i in
            let y = (Double(first + i) + 0.5) * scale
            let below = y - level
            guard below >= 0 else { return .zero }
            let depth = below / height
            return SIMD4(
                Float(swell * 0.3 * unit * min(1, below / (2 * unit))), Float(smoothstep(0.08, 0.025, depth)),
                Float(1 / (0.8 * unit * (1 + depth * 12))), Float(1 / (0.5 * unit * (1 + depth * 10))))
        }
    }

    // MARK: Fire and smoke (common.ts:266-311)

    func fireDraw(_ params: FireParams, frame: SceneFrame, world: WorldSnapshot, at place: Layout) -> FireDraw? {
        guard let foot = point(params.at, at: place), holds(params.when, world: world, frame: frame) else { return nil }
        let s = params.size ?? BeamParams.defaultSize * place.unit
        let spacing = 0.12 * s, tall = 0.3 * s, wide = 0.13 * s
        // fyr's grill screens it finer than the sky, at half its keeper's cell (catch.ts:214), never under 3.
        let pitch = max(3, 0.5 * max(1, (0.13 * s).rounded(.down)))
        // Twelve times a second, counted in ticks so a tick's rounding never splits a step.
        let tick = (place.clock * Double(FrameSchedule.ticksPerSecond)).rounded()
        let time = (tick / 2).rounded(.down) / 12
        let heights = (0..<3).map { (i: Int) -> Double in
            let n = Double(i)
            let flicker: Double = 0.5 + 0.5 * sin(time * (2.3 + n * 0.7) + n * 1.9)
            return (1.4 + 0.9 * flicker) * tall
        }
        let reach = spacing + wide * 1.25 + 2
        let draw = FireDraw(
            foot: SIMD4(Float(foot.x), Float(foot.y), Float(spacing), Float(wide)),
            heights: SIMD4(
                Float(heights[0]), Float(heights[1]), Float(heights[2]), Float(EngineUniforms.wrap(6 * time, 2 * .pi))),
            more: SIMD4(Float(pitch), 0, 0, 0),
            turns: Turns(a: Self.turn(75), b: Self.turn(45), c: Self.turn(0)),
            box: Self.clipped(
                SIMD4(foot.x - reach, foot.y - 2.3 * tall - 1, foot.x + reach, foot.y + 1), at: place))
        return draw
    }

    func smokeDraw(_ params: SmokeParams, frame: SceneFrame, world: WorldSnapshot, at place: Layout) -> SmokeDraw? {
        guard let from = point(params.at, at: place), holds(params.when, world: world, frame: frame) else { return nil }
        let s = params.size ?? BeamParams.defaultSize * place.unit
        let wind = world.wind.isFinite ? max(world.wind, 0) : 0
        // Blown off further the harder it blows, as fyr's grill smoke is (catch.ts:296).
        let rise = 5.4 * s, drift = min(2, 0.3 + 0.2 * wind) * s, r = 0.36 * s, rate = 0.15
        let strength = Self.clamp01(params.strength ?? SmokeParams.defaultStrength)
        let k = Double(skyLook(world).top.w)
        let night = Self.clamp01(world.nightness)
        // The paper's cream with a fifth of indigo, under the indigo plate by night (common.ts:347).
        let ink = Self.mix(
            Self.lift(Self.mix(Self.cream, Self.inkIndigo, 0.2), k), Self.inkTone(Self.inkIndigo, k) * 0.55, 0.45 * night)
        // A gale lays it over until it fades out 2.85 s right of where it rises (Lighthouse's tower's x + 4 s, its grill
        // standing 1.15 s right of the tower), and it fades in just under where it rises (catch.ts:296-305).
        let edge = from.x + 2.85 * s
        let draw = SmokeDraw(
            from: SIMD4(Float(from.x), Float(from.y), Float(rise), Self.step(drift, 16)),
            more: SIMD4(
                Float(r), Float(EngineUniforms.wrap(rate * place.clock, 1)), Self.step(strength, 1024), Float(place.pitch)),
            color: Self.step(ink, 1024, w: Float(EngineUniforms.wrap(0.5 * place.clock, 2 * .pi))),
            turn: Self.turn(45),
            fade: SIMD4(Float(edge), Float(edge - 0.6 * s), Float(from.y + 0.5 * s), Float(from.y + 0.2 * s)),
            box: Self.clipped(
                SIMD4(from.x - 1.7 * s, from.y - 7 * s, min(edge, from.x + drift + 1.9 * s), from.y + 0.5 * s), at: place))
        return draw
    }

    /// Whether an engine layer's atoms hold this frame, none being always; the view's director is asked about him,
    /// his pour and the lantern only when they name them.
    func holds(_ when: StateCondition?, world: WorldSnapshot, frame: SceneFrame) -> Bool {
        guard let when else { return true }
        guard Self.asksTheDirector(when) else { return when.holds(world: world, signals: frame.signals, lit: false) }
        // An engine layer's `laid:` is refused at load, so the output's `laid` is never read here.
        return engineDirectorOutput(for: frame).holds(when, world: world, signals: frame.signals)
    }

    /// Whether the atoms name the man, his pour, the lantern or what he has laid out (`at`, `by`, `pouring`, `lit`,
    /// `laid`), which only the view's director knows. An engine layer's `laid:` is refused at load
    /// (`checkCondition`), so `holds` above never reads it.
    static func asksTheDirector(_ when: StateCondition?) -> Bool {
        guard let when else { return false }
        return when.all.compactMap { StateCondition.parse($0)?.atom }.contains {
            switch $0 {
            case .at, .by, .laid: return true
            default: return $0 == .flag("lit") || $0 == .flag("pouring")
            }
        }
    }

    /// A box held inside the layer, on whole scene pixels.
    static func clipped(_ box: SIMD4<Double>, at place: Layout) -> SIMD4<Float> {
        SIMD4(
            Float(min(max(box.x, 0), place.width).rounded(.down)), Float(min(max(box.y, 0), place.height).rounded(.down)),
            Float(min(max(box.z, 0), place.width).rounded(.up)), Float(min(max(box.w, 0), place.height).rounded(.up)))
    }

    // MARK: Drawing

    func encodeWeather(_ draw: EngineDraw, uniforms: EngineUniforms, into encoder: MTLRenderCommandEncoder) {
        guard let gpu = weatherGPU else { return }
        var uniforms = uniforms
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<EngineUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<EngineUniforms>.stride, index: 0)
        func bytes<T: BitwiseCopyable>(_ value: T, index: Int) {
            // Bounded by the type: one fixed-size draw struct, whatever the theme says.
            withUnsafeBytes(of: value) { raw in
                encoder.setVertexBytes(raw.baseAddress!, length: raw.count, index: index)
                encoder.setFragmentBytes(raw.baseAddress!, length: raw.count, index: index)
            }
        }
        func array<T: BitwiseCopyable>(_ values: [T], index: Int) {
            // Bounded by the array's own count: clouds by `cloudCount`, lights by `Caps.lights`, the sea's rows by the
            // layer's height; over 4 KB goes in a buffer.
            values.withUnsafeBytes { raw in
                if raw.count <= 4096 {
                    encoder.setVertexBytes(raw.baseAddress!, length: raw.count, index: index)
                    encoder.setFragmentBytes(raw.baseAddress!, length: raw.count, index: index)
                } else if let buffer = gpu.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared) {
                    encoder.setVertexBuffer(buffer, offset: 0, index: index)
                    encoder.setFragmentBuffer(buffer, offset: 0, index: index)
                }
            }
        }
        func quad(_ pipeline: MTLRenderPipelineState, instances: Int = 1) {
            encoder.setRenderPipelineState(pipeline)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: instances)
        }
        switch draw {
        case .clouds(let clouds, var slots):
            bytes(clouds, index: 1)
            if cloudQuadsWhole {
                for i in slots.indices { slots[i].box = SIMD4(0, 0, uniforms.size.x, uniforms.size.y) * uniforms.scale }
            }
            array(slots, index: 2)
            quad(gpu.clouds, instances: slots.count)
        case .weather(let weather, _):
            bytes(weather, index: 1)
            // Only where it falls: the pass is held to its box, in the layer's own pixels.
            let columns = max(Int(uniforms.size.x), 1), rows = max(Int(uniforms.size.y), 1)
            let left = min(max(Int(weather.box.x / uniforms.scale), 0), columns - 1)
            encoder.setScissorRect(MTLScissorRect(x: left, y: 0, width: columns - left, height: rows))
            encoder.setRenderPipelineState(gpu.weather)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        case .sea(let sea):
            bytes(sea, index: 1)
            let scale = Double(uniforms.scale)
            array(Self.seaRows(sea, scale: scale, height: Double(uniforms.size.y) * scale), index: 2)
            quad(gpu.sea)
        case .beam(let beam):
            bytes(beam, index: 1)
            quad(gpu.beam)
        case .fire(let fire, let smoke):
            if let fire {
                bytes(fire, index: 1)
                quad(gpu.fire)
            }
            if let smoke {
                bytes(smoke, index: 1)
                quad(gpu.smoke)
            }
        case .smoke(let smoke):
            bytes(smoke, index: 1)
            quad(gpu.smoke)
        case .lights(let slots):
            array(slots, index: 2)
            quad(gpu.lights, instances: slots.count)
        default:
            break
        }
    }
}
