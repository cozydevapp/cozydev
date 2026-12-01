import Foundation
import Metal
import simd
import CozyCore

// The engine's sky: the gradient and the aurora (Sky.metal), the sun, the moon and the stars (Celestial.metal),
// ported from solar-clawd's hooks/glsl/sky.ts. What sky.ts works out once for the whole window (the stops at
// the sun's elevation, the evening's pink, the glow, k, where the sun and the moon stand, the stars' places on
// the dome) is worked out here once a frame, rounded to steps finer than a pixel or a colour can show, and the
// rounded values are both what the shader receives and the layer's revision: a layer is redrawn exactly when
// one of them moves.

/// Matches `SkyLook` in Shaders/Engine.h.
struct SkyLook: Hashable {
    /// rgb; w: k.
    var top: SIMD4<Float>
    /// rgb; w: greyness / 2.
    var middle: SIMD4<Float>
    /// rgb; w: the saturation.
    var horizon: SIMD4<Float>
    /// The glow's colour; w: its strength.
    var glow: SIMD4<Float>
    /// x: the glow's x as a share of the width; y: how much the look takes from the sky, 0...0.5 in hundredths.
    var place: SIMD4<Float>
}

/// Matches `AuroraLook` in Shaders/Engine.h: the aurora's phases, and x: strength, y: the height its curtains
/// are measured in. Strength 0 is no aurora beneath the layer.
struct AuroraLook: Hashable {
    var phases: SIMD4<Float>
    var band: SIMD4<Float>

    static let none = AuroraLook(phases: .zero, band: .zero)
}

/// Matches `AuroraDraw` in Sky.metal.
struct AuroraDraw: Hashable {
    /// For the tone only.
    var sky: SkyLook
    var aurora: AuroraLook
    var box: SIMD4<Float>
}

/// Matches `SunDraw` in Celestial.metal.
struct SunDraw: Hashable {
    var sky: SkyLook
    /// The aurora's light beneath the layer, which sky.ts mixes it over.
    var aurora: AuroraLook
    /// x, y, radius, the glow's pitch (whole pixels).
    var place: SIMD4<Float>
    /// The disc's ink; w: strength.
    var disc: SIMD4<Float>
    /// The off-register plate's ink; w: its pitch.
    var over: SIMD4<Float>
    var box: SIMD4<Float>
}

/// Matches `MoonDraw` in Celestial.metal.
struct MoonDraw: Hashable {
    var sky: SkyLook
    /// The aurora's light beneath the layer, which sky.ts mixes it over.
    var aurora: AuroraLook
    /// x, y, radius, strength.
    var place: SIMD4<Float>
    /// The lit share, and 1 while waxing.
    var phase: SIMD4<Float>
    var box: SIMD4<Float>
}

/// Matches `StarsDraw` in Celestial.metal.
struct StarsDraw: Hashable {
    var sky: SkyLook
    /// The aurora's light beneath the layer, which sky.ts mixes it over.
    var aurora: AuroraLook
    /// Strength, a fill star's size, the fill grid's cell, the lines' strength.
    var look: SIMD4<Float>
    /// The unit, a line's half width, how far into its minute the chart is, the horizon in scene pixels.
    var more: SIMD4<Float>
    var box: SIMD4<Float>
}

/// Matches `StarPoint` in Celestial.metal: dome points in window heights.
struct StarPoint {
    var at: SIMD2<Float>
    var move: SIMD2<Float>
    /// Magnitude, B−V, catalogue index.
    var look: SIMD4<Float>
}

/// Matches `LinePoint` in Celestial.metal.
struct LinePoint {
    var a: SIMD2<Float>
    var aMove: SIMD2<Float>
    var b: SIMD2<Float>
    var bMove: SIMD2<Float>
}

/// What an engine layer draws this frame. With the layer's size and grid, its hash is the layer's revision, so
/// it holds every input the layer's shader reads: what is not in it, the shader does not read.
enum EngineDraw: Hashable {
    /// Nothing now (the sun by night, no aurora, no rain, no event up).
    case nothing
    case sky(SkyLook)
    case aurora(AuroraDraw)
    case sun(SunDraw)
    case moon(MoonDraw)
    /// The stars also read the clock (their twinkle) and the chart of their minute.
    case stars(StarsDraw, time: Float, chart: Int64)
    // DocScene+Weather.swift's.
    case clouds(CloudsDraw, slots: [CloudSlot])
    /// The rain and the snow also read the clock.
    case weather(WeatherDraw, time: Float)
    case sea(SeaDraw)
    case beam(BeamDraw)
    /// A fire, and the smoke a fire layer draws over it; at least one of them.
    case fire(FireDraw?, smoke: SmokeDraw?)
    case smoke(SmokeDraw)
    // DocScene+Lights.swift's: a slot a light that shows, never none.
    case lights([LightSlot])
    // DocScene+Events.swift's: each event's pieces, in the order they are laid.
    case events(EventsDraw, groups: [EventGroup])
}

/// The sky's stops as numbers, 0...1, by elevation.
struct SkyStops {
    var elevations: [Double]
    var top: [SIMD3<Double>]
    var middle: [SIMD3<Double>]
    var horizon: [SIMD3<Double>]

    init(_ stops: [SkyStop]) {
        let sorted = stops.isEmpty ? SkyParams.defaultStops : stops.sorted { $0.elevation < $1.elevation }
        elevations = sorted.map(\.elevation)
        top = sorted.map { Self.rgb($0.top) }
        middle = sorted.map { Self.rgb($0.middle) }
        horizon = sorted.map { Self.rgb($0.horizon) }
    }

    static func rgb(_ text: String) -> SIMD3<Double> {
        guard text.utf8.count == 7, text.hasPrefix("#"), let value = UInt32(text.dropFirst(), radix: 16) else { return .zero }
        return SIMD3(Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF)) / 255
    }

    /// Linear between the two stops around the elevation, held beyond the first and the last (sky.ts:7-18).
    func at(_ elevation: Double) -> (top: SIMD3<Double>, middle: SIMD3<Double>, horizon: SIMD3<Double>) {
        guard let first = elevations.first, let last = elevations.last else { return (.zero, .zero, .zero) }
        if !(elevation > first) || elevations.count == 1 { return (top[0], middle[0], horizon[0]) }
        if elevation >= last { return (top.last!, middle.last!, horizon.last!) }
        let j = elevations.firstIndex { $0 > elevation }!
        let f = (elevation - elevations[j - 1]) / (elevations[j] - elevations[j - 1])
        func mix(_ list: [SIMD3<Double>]) -> SIMD3<Double> { list[j - 1] + (list[j] - list[j - 1]) * f }
        return (mix(top), mix(middle), mix(horizon))
    }
}

/// The real stars and the constellations' lines on the dome for one minute, at its start and with how far
/// each goes in it, so the shader moves them smoothly through the minute. Made on the CPU once a minute; its
/// buffers are made once, the first time it is drawn.
final class StarChart {
    let minute: Int64
    let place: Place
    let horizon: Double
    let stars: [StarPoint]
    let lines: [LinePoint]
    var starBuffer: MTLBuffer?
    var lineBuffer: MTLBuffer?

    /// `horizon` is the horizon's distance from the top as a share of the height.
    init(minute: Int64, place: Place, horizon: Double) {
        self.minute = minute
        self.place = place
        self.horizon = horizon
        let zenith = horizon * 40 / 130
        let start = Date(timeIntervalSince1970: Double(minute) * 60)
        let end = start.addingTimeInterval(60)
        func dome(_ star: CatalogStar, _ date: Date) -> (point: SIMD2<Double>, up: Bool) {
            let sky = Astro.horizontal(rightAscension: star.ra, declination: star.dec, at: date, place: place)
            let d = Dome.point(sky, horizon: horizon, zenithY: zenith)
            return (SIMD2(d.x, d.y), sky.elevation > 0)
        }
        var points: [StarPoint] = []
        var byHR: [Int: (at: SIMD2<Double>, move: SIMD2<Double>)] = [:]
        for (i, star) in StarCatalog.stars.enumerated() {
            let a = dome(star, start), b = dome(star, end)
            // Above the horizon and within the window's top, as chart.ts's onChart, at either end of the minute.
            guard (a.up && (0...horizon).contains(a.point.y)) || (b.up && (0...horizon).contains(b.point.y)) else { continue }
            byHR[star.hr] = (a.point, b.point - a.point)
            points.append(
                StarPoint(
                    at: SIMD2<Float>(a.point), move: SIMD2<Float>(b.point - a.point),
                    look: SIMD4(Float(star.magnitude), Float(star.colorIndex), Float(i), 0)))
        }
        stars = points
        var lines: [LinePoint] = []
        for name in StarCatalog.lines.keys.sorted() {
            for (from, to) in StarCatalog.lines[name]! {
                guard let a = byHR[from], let b = byHR[to] else { continue }
                lines.append(
                    LinePoint(
                        a: SIMD2<Float>(a.at), aMove: SIMD2<Float>(a.move), b: SIMD2<Float>(b.at),
                        bMove: SIMD2<Float>(b.move)))
            }
        }
        self.lines = lines
    }
}

/// What `DocScene.prepare` makes for the sky, once: its pipelines.
struct SkyGPU {
    let device: MTLDevice
    let sky: MTLRenderPipelineState
    let aurora: MTLRenderPipelineState
    let sun: MTLRenderPipelineState
    let moon: MTLRenderPipelineState
    let fillStars: MTLRenderPipelineState
    let chartLines: MTLRenderPipelineState
    let catalogueStars: MTLRenderPipelineState

    /// The sky, the aurora, the sun and the moon each write a pixel once, so they need no blending; the
    /// stars' passes overlap (a star on a line, two halos) and blend premultiplied, source over.
    init(renderer: SceneRenderer) throws {
        device = renderer.device
        func make(_ vertex: String, _ fragment: String, blended: Bool = false) throws -> MTLRenderPipelineState {
            try renderer.pipeline(vertex: vertex, fragment: fragment, blended: blended)
        }
        sky = try make("scene_full_target_vertex", "scene_sky_fragment")
        aurora = try make("scene_aurora_vertex", "scene_aurora_fragment")
        sun = try make("scene_sun_vertex", "scene_sun_fragment")
        moon = try make("scene_moon_vertex", "scene_moon_fragment")
        fillStars = try make("scene_fill_stars_vertex", "scene_fill_stars_fragment", blended: true)
        chartLines = try make("scene_chart_lines_vertex", "scene_chart_lines_fragment", blended: true)
        catalogueStars = try make("scene_catalogue_stars_vertex", "scene_catalogue_stars_fragment", blended: true)
    }
}

extension DocScene {
    // MARK: solar-clawd's constants (common.ts:62-67, sky.ts)

    /// The arc the sun crosses, as shares of the window: left, right, top. Its foot is the theme's horizon.
    static let arcLeft = 0.56, arcRight = 0.95, arcTop = 0.12
    /// The brightest the sky gets, so the terminal's light text stays readable over it.
    static let luminanceCap = 0.8
    /// How far the sun's inks are pushed from their grey as they are lifted (common.ts SATURATION).
    static let inkSaturation = 1.35
    static let pink = SIMD3(1.0, 0.435, 0.569)
    static let eveningGlow = SIMD3(1.0, 0.478, 0.361)
    static let morningGlow = SIMD3(1.0, 0.702, 0.478)
    static let inkYellow = SIMD3(1.0, 0.9098, 0.0)
    static let inkOrange = SIMD3(1.0, 0.4235, 0.1843)
    static let inkPink = SIMD3(1.0, 0.2824, 0.6902)
    /// Where the aurora's noise repeats (AURORA_PERIOD in Engine.h), so its phases wrap there with no seam.
    static let auroraPeriod = 1024.0
    /// The aurora's four noises run at these speeds a second (sky.ts:110-115).
    static let auroraSpeeds = SIMD4(0.02, -0.04, 0.15, -0.03)
    /// The steps a minute the stars' chart moves in: about 3.75 s each, under a pixel at any window size, so a
    /// still frame's revision does not change every fraction of a second.
    static let chartSteps = 16.0

    // MARK: Numbers

    /// The greyness up to which the moon and the stars show as solar-clawd has them, and from which they are gone:
    /// a clear or partly cloudy sky is at most 0.2 (WeatherRules: 0.08 + 0.12 at full cover), an overcast one at least
    /// 0.3, and fog, drizzle, rain, snow and thunder more. solar-clawd only dims them, to 1 − 0.8 × greyness, so its
    /// moon shows through an overcast sky; cozydev's Lighthouse lays its moon over the clouds as solar-clawd does,
    /// on the condition that overcast still hides it (Checkpoint A, ruling R34b).
    static let overcastFrom = 0.2, overcastAt = 0.3

    /// 1 up to `overcastFrom`, 0 from `overcastAt`, smooth between: the share of the moon and the stars an overcast
    /// sky leaves, on top of solar-clawd's dimming. No sky kind's greyness lies between the two, so in practice the
    /// moon and the stars are as solar-clawd's or gone; the curve keeps a change of weather from jumping.
    static func overcastFade(_ greyness: Double) -> Double {
        1 - smoothstep(overcastFrom, overcastAt, greyness)
    }

    static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func luminance(_ c: SIMD3<Double>) -> Double { 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z }

    static func vivid(_ c: SIMD3<Double>, _ k: Double) -> SIMD3<Double> {
        let g = luminance(c)
        return simd_clamp(SIMD3(repeating: g) + (c - SIMD3(repeating: g)) * k, .zero, SIMD3(repeating: 1))
    }

    /// `value` rounded to whole `1 / steps`, as a Float: the step a revision moves by.
    static func step(_ value: Double, _ steps: Double) -> Float {
        value.isFinite ? Float((value * steps).rounded() / steps) : 0
    }

    /// A halftone's pitch for a screen that is not turned: the nearest whole number of scene pixels, never under 3, so
    /// its dots fall on the grid alike instead of alternating 3 and 4 pixels apart.
    static func whole(_ pitch: Double) -> Double { max(3, pitch.rounded()) }

    static func step(_ c: SIMD3<Double>, _ steps: Double, w: Float) -> SIMD4<Float> {
        SIMD4(step(c.x, steps), step(c.y, steps), step(c.z, steps), w)
    }

    // MARK: The sky

    /// The gradient's stops, pink, glow and k for the world (sky.ts:20-52), the colours in 1/1024 steps, and what the
    /// look takes from the sky for the parts of the day the world's sun and arc make.
    func skyLook(_ world: WorldSnapshot) -> SkyLook {
        let e = world.sun.elevation.isFinite ? min(max(world.sun.elevation, -90), 90) : 0
        let isDay = world.arc?.isDay ?? (e > 0)
        let progress = world.arc.map { $0.progress.isFinite ? min(max($0.progress, 0), 1) : 0.5 } ?? 0.5
        let greyness = world.greyness.isFinite ? min(max(world.greyness, 0), 1) : 0
        var (top, middle, horizon) = skyStops.at(e)
        let isEvening = isDay ? progress > 0.5 : progress < 0.5
        // Sunsets run pinker than sunrises, through dusk and no further.
        if isEvening && e < 12 {
            let pink = 0.22 * min(max((12 - e) / 18, 0), 1) * Self.smoothstep(-14, -4, e)
            middle += (Self.pink - middle) * pink
            horizon += (Self.pink - horizon) * pink * 0.8
        }
        // The glow sits where the sun is, or at the foot it set behind or will rise from.
        let glowAt = isDay ? progress : isEvening ? 1 : 0
        let glowX = Self.arcLeft + (Self.arcRight - Self.arcLeft) * glowAt
        let glow = min(max(1 - abs(e - 1) / 11, 0), 1) * (1 - greyness)
        let glowColor = isEvening ? Self.eveningGlow : Self.morningGlow
        let hottest = horizon + (glowColor - horizon) * glow * 0.55
        let brightest = max(Self.luminance(top), Self.luminance(middle), Self.luminance(hottest))
        let k = min(1, Self.luminanceCap / max(brightest, 0.001))
        return SkyLook(
            top: Self.step(top, 1024, w: Self.step(k, 1024)),
            middle: Self.step(middle, 1024, w: Self.step(greyness * 0.5, 1024)),
            horizon: Self.step(horizon, 1024, w: Float(skySaturation)),
            glow: Self.step(glowColor, 1024, w: Self.step(glow, 1024)),
            place: SIMD4(Self.step(glowX, 4096), skyDim(world), 0, 0))
    }

    /// What an engine layer draws for this frame: nothing, or its kind's params, in scene pixels.
    func engineDraw(layer: Int, frame: SceneFrame) -> EngineDraw {
        guard doc.layers.indices.contains(layer) else { return .nothing }
        let spec = doc.layers[layer]
        let moment = moment(for: frame)
        let world = moment.world
        let scale = frame.coarse ? 2.0 : 1.0
        let width = Double(max(frame.width, 1)) * scale, height = Double(max(frame.height, 1)) * scale
        // The horizon's share from the top, for the dome and the arc, and its row in scene pixels, for clipping.
        let horizon = 1 - min(max(doc.horizon.isFinite ? doc.horizon : Dome.defaultHorizon, 0), 1)
        let horizonRow = Double(Self.horizonRow(height: frame.height, horizon: doc.horizon)) * scale
        let unit = skyUnit(height: height)
        let nightness = world.nightness.isFinite ? min(max(world.nightness, 0), 1) : 0
        let greyness = world.greyness.isFinite ? min(max(world.greyness, 0), 1) : 0
        let isDay = world.arc?.isDay ?? (world.sun.elevation > 0)
        let clock = frame.still || !frame.time.isFinite ? 0 : frame.time

        switch spec.kind {
        case .sky:
            return .sky(skyLook(world))

        case .aurora:
            let aurora = auroraLook(world, clock: clock, height: height, horizon: horizon)
            guard aurora.band.x > 0 else { return .nothing }
            let band = Double(aurora.band.y)
            return .aurora(
                AuroraDraw(
                    sky: skyLook(world), aurora: aurora,
                    box: SIMD4(0, 0, Float(width), Float(min(height, (band * 0.47).rounded(.up) + 2)))))

        case .sun:
            guard isDay else { return .nothing }
            let params: SunParams
            if case .sun(let given) = spec.params { params = given } else { params = SunParams() }
            let e = world.sun.elevation.isFinite ? world.sun.elevation : 0
            let progress = world.arc.map { $0.progress.isFinite ? min(max($0.progress, 0), 1) : 0.5 } ?? 0.5
            let look = skyLook(world)
            let radius = unit * (params.radius ?? SunParams.defaultRadius)
            // The glow's screen is not turned, so it stands on a whole-pixel pitch, every dot the same footprint on the
            // grid (no plaid); the off-register plate's, turned 75°, keeps solar-clawd's.
            let pitch = max(params.pitch ?? SunParams.defaultPitch, unit * 0.24)
            let wholePitch = Self.whole(pitch)
            // On the arc (common.ts:190-193), its foot at the horizon.
            let x = width * (Self.arcLeft + (Self.arcRight - Self.arcLeft) * progress)
            let y = height * (horizon - (horizon - Self.arcTop) * sin(progress * .pi))
            // Half dimmed: a dull sun looks like a mistake (sky.ts:289-293).
            let low = 1 - Self.smoothstep(2, 22, e)
            let k = Double(look.top.w)
            let discInk = Self.inkYellow + (Self.inkOrange - Self.inkYellow) * low * 0.8
            let overInk = Self.inkOrange + (Self.inkPink - Self.inkOrange) * low
            let disc = (Self.vivid(discInk * k, Self.inkSaturation) + discInk) / 2
            let over = (Self.vivid(overInk * k, Self.inkSaturation) + overInk) / 2
            let at = SIMD2(Self.step(x, 16), Self.step(y, 16))
            let reach = Float(radius * 3.4 + 1)
            return .sun(
                SunDraw(
                    sky: look, aurora: auroraBeneath(layer, world: world, clock: clock, height: height, horizon: horizon),
                    place: SIMD4(at.x, at.y, Float(radius), Float(wholePitch)),
                    disc: Self.step(disc, 1024, w: Self.step(1 - greyness * 0.85, 1024)),
                    over: Self.step(over, 1024, w: Float(pitch)),
                    box: SIMD4(at.x - reach, at.y - reach, at.x + reach, min(at.y + reach, Float(horizonRow)))))

        case .moon:
            let moon = world.moon
            let illumination = moon.illumination.isFinite ? min(max(moon.illumination, 0), 1) : 0
            let strength = (0.35 + 0.65 * nightness) * (1 - greyness * 0.8) * Self.overcastFade(greyness)
            guard !isDay, moon.position.elevation > 0, illumination >= 0.02, strength > 0 else { return .nothing }
            let params: MoonParams
            if case .moon(let given) = spec.params { params = given } else { params = MoonParams() }
            let d = Dome.point(moon.position, horizon: horizon, zenithY: horizon * 40 / 130)
            let at = SIMD2(Self.step(width / 2 + d.x * height, 16), Self.step(d.y * height, 16))
            let radius = unit * (params.radius ?? MoonParams.defaultRadius)
            let reach = Float(radius * 3.2 + 1)
            return .moon(
                MoonDraw(
                    sky: skyLook(world), aurora: auroraBeneath(layer, world: world, clock: clock, height: height, horizon: horizon),
                    place: SIMD4(at.x, at.y, Float(radius), Self.step(strength, 1024)),
                    phase: SIMD4(Self.step(illumination, 1024), moon.isWaxing ? 1 : 0, 0, 0),
                    box: SIMD4(at.x - reach, at.y - reach, at.x + reach, min(at.y + reach, Float(horizonRow)))))

        case .stars:
            let strength = nightness * (1 - greyness * 0.9) * Self.overcastFade(greyness)
            guard strength > 0.03 else { return .nothing }
            let params: StarsParams
            if case .stars(let given) = spec.params { params = given } else { params = StarsParams() }
            let chart = starChart(at: moment.date, place: moment.place, horizon: horizon)
            let into = moment.date.timeIntervalSince1970 / 60 - Double(chart.minute)
            let lines = nightness > 0.6 && greyness < 0.5 ? (nightness - 0.6) / 0.4 : 0
            let halfWidth = max(0.05 * unit, (params.lineWidth ?? StarsParams.defaultLineWidth) / 2)
            let draw = StarsDraw(
                sky: skyLook(world), aurora: auroraBeneath(layer, world: world, clock: clock, height: height, horizon: horizon),
                look: SIMD4(
                    Self.step(strength, 1024), Float(max(1, (height / 700 + 0.5).rounded(.down))),
                    Float(params.cell ?? StarsParams.defaultCell), Self.step(lines, 1024)),
                more: SIMD4(Float(unit), Float(halfWidth), Self.step(min(max(into, 0), 1), Self.chartSteps), Float(horizonRow)),
                box: SIMD4(0, 0, Float(width), Float(horizonRow)))
            let time = frame.still ? 0 : Float(EngineUniforms.wrap(clock, EngineUniforms.timeLoop))
            return .stars(draw, time: time, chart: chart.minute)

        case .eventsBehind, .eventsFront:
            return eventsDraw(layer: layer, frame: frame, moment: moment)

        default:
            return weatherDraw(layer: layer, frame: frame, moment: moment)
        }
    }

    /// The aurora as it stands for the world and the clock (sky.ts:106-120): strength in 1/1024 steps, its four
    /// phases wrapped where its noise repeats, its curtains measured against the horizon as sky.ts's are against
    /// its 0.62.
    func auroraLook(_ world: WorldSnapshot, clock: Double, height: Double, horizon: Double) -> AuroraLook {
        let strength = world.aurora.isFinite ? min(max(world.aurora, 0), 1) : 0
        guard strength > 0 else { return .none }
        let phases = Self.auroraSpeeds * clock
        return AuroraLook(
            phases: SIMD4(
                Float(EngineUniforms.wrap(phases.x, Self.auroraPeriod)),
                Float(EngineUniforms.wrap(phases.y, Self.auroraPeriod)),
                Float(EngineUniforms.wrap(phases.z, Self.auroraPeriod)),
                Float(EngineUniforms.wrap(phases.w, Self.auroraPeriod))),
            band: SIMD4(Self.step(strength, 1024), Float(horizon * height / 0.62), 0, 0))
    }

    /// The aurora a layer is drawn over: the first aurora layer below it in the doc, or none.
    func auroraBeneath(
        _ layer: Int, world: WorldSnapshot, clock: Double, height: Double, horizon: Double
    ) -> AuroraLook {
        guard doc.layers.prefix(layer).contains(where: { $0.kind == .aurora }) else { return .none }
        return auroraLook(world, clock: clock, height: height, horizon: horizon)
    }

    /// The chart of the date's minute, made once a minute and shared by every window.
    func starChart(at date: Date, place: Place, horizon: Double) -> StarChart {
        let seconds = date.timeIntervalSince1970
        let minute = seconds.isFinite ? Int64((min(max(seconds, -1e15), 1e15) / 60).rounded(.down)) : 0
        if let chart = starChartCache, chart.minute == minute, chart.place == place, chart.horizon == horizon {
            return chart
        }
        let chart = StarChart(minute: minute, place: place, horizon: horizon)
        starChartCache = chart
        return chart
    }

    // MARK: Drawing

    func encodeEngine(_ draw: EngineDraw, frame: SceneFrame, into encoder: MTLRenderCommandEncoder) {
        guard let gpu = skyGPU else { return }
        var uniforms = engineUniforms(for: frame)
        switch draw {
        case .clouds, .weather, .sea, .beam, .fire, .smoke, .lights:
            encodeWeather(draw, uniforms: uniforms, into: encoder)
            return
        case .events(let events, let groups):
            encodeEvents(events, groups: groups, uniforms: uniforms, into: encoder)
            return
        default:
            break
        }
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<EngineUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<EngineUniforms>.stride, index: 0)
        func params<T: BitwiseCopyable>(_ value: T) {
            // Bounded by the type: one fixed-size draw struct, whatever the theme says.
            withUnsafeBytes(of: value) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
                encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            }
        }
        func quad(_ pipeline: MTLRenderPipelineState, instances: Int = 1) {
            encoder.setRenderPipelineState(pipeline)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: instances)
        }
        switch draw {
        case .nothing, .clouds, .weather, .sea, .beam, .fire, .smoke, .lights, .events:
            break
        case .sky(let look):
            params(look)
            encoder.setRenderPipelineState(gpu.sky)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        case .aurora(let aurora):
            params(aurora)
            quad(gpu.aurora)
        case .sun(let sun):
            params(sun)
            quad(gpu.sun)
        case .moon(let moon):
            params(moon)
            quad(gpu.moon)
        case .stars(let stars, _, _):
            params(stars)
            quad(gpu.fillStars)
            guard let chart = starChartCache else { return }
            if chart.starBuffer == nil {
                chart.starBuffer = Self.buffer(chart.stars, device: gpu.device, label: "the stars' chart")
                chart.lineBuffer = Self.buffer(chart.lines, device: gpu.device, label: "the constellations' lines")
            }
            if stars.look.w > 0, !chart.lines.isEmpty, let lines = chart.lineBuffer {
                encoder.setVertexBuffer(lines, offset: 0, index: 2)
                encoder.setFragmentBuffer(lines, offset: 0, index: 2)
                quad(gpu.chartLines, instances: chart.lines.count)
            }
            if !chart.stars.isEmpty, let points = chart.starBuffer {
                encoder.setVertexBuffer(points, offset: 0, index: 2)
                encoder.setFragmentBuffer(points, offset: 0, index: 2)
                quad(gpu.catalogueStars, instances: chart.stars.count)
            }
        }
    }

    /// A shared buffer of the values, or nil when there are none.
    private static func buffer<T>(_ values: [T], device: MTLDevice, label: String) -> MTLBuffer? {
        guard !values.isEmpty else { return nil }
        // Bounded by the built-in star catalogue and its lines, not the theme; the length is the array's own.
        let made = values.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        made?.label = label
        return made
    }
}
