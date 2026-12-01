import CozyCore
import Foundation

/// A rectangle in points, x and y from the window's top left.
public struct PointRect: Equatable, Codable, CustomStringConvertible {
    public var x, y, w, h: Double
    public init(x: Double, y: Double, w: Double, h: Double) {
        (self.x, self.y, self.w, self.h) = (x, y, w, h)
    }

    public init(x0: Double, y0: Double, x1: Double, y1: Double) {
        self.init(x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }

    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
    public var description: String { String(format: "%.0f,%.0f %.0f×%.0f pt", x, y, w, h) }

    public func union(_ o: PointRect) -> PointRect {
        PointRect(x0: min(x, o.x), y0: min(y, o.y), x1: max(maxX, o.maxX), y1: max(maxY, o.maxY))
    }

    public func grown(_ by: Double) -> PointRect { PointRect(x: x - by, y: y - by, w: w + 2 * by, h: h + 2 * by) }

    /// The pixels it covers at `scale` pixels a point, grown outward to whole pixels.
    public func pixels(_ scale: Int) -> PixelRect {
        let k = Double(scale)
        let x0 = Int((x * k).rounded(.down)), y0 = Int((y * k).rounded(.down))
        let x1 = Int((maxX * k).rounded(.up)), y1 = Int((maxY * k).rounded(.up))
        return PixelRect(x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }
}

/// Where Lighthouse's parts stand in one window on both sides, in points: solar-clawd's from its own layout
/// (`hooks/themes/fyr/glsl/sea.ts` lighthouse(), `hooks/glsl/main.ts` unit, `hooks/glsl/common.ts` ARC), which
/// scales with the window, and cozydev's from Lighthouse's doc (its plates' anchors, its places, its horizon and unit) and
/// the engine's layer boxes at the moment.
public struct CompareLayout: Codable, Equatable {
    public var width, height: Double
    public var scale: Int

    // solar-clawd
    /// u, in points: max(4, floor(height px / 60 + 0.5)) device pixels (main.ts:337).
    public var solarUnit: Double
    /// The lighthouse's unit s = 3 × 0.65 × u (sea.ts:16).
    public var solarS: Double { 1.95 * solarUnit }
    /// The tower's middle, the middle of the 240-pt stage strip (sea.ts:15).
    public var solarX: Double { width - Double(CompareMoment.stagePt) / 2 }
    /// The horizon, ARC.w = 0.62 of the height from the top (common.ts:64).
    public var solarFoot: Double { 0.62 * height }
    public var solarDeck: Double { solarFoot - 5 * solarS }
    /// The halftone's pitch, max(3 px, 0.24 u) (common.ts:327), in points.
    public var solarPitch: Double { max(3 / Double(scale), 0.24 * solarUnit) }
    /// The sun on its arc, from the progress solar-clawd's preview prints (common.ts:190-193).
    public var solarSun: SIMD2<Double>?

    // cozydev
    public var unit: Double
    /// The horizon's row from the top, in points (DocScene.horizonRow).
    public var horizonY: Double
    /// Lighthouse's unit s: its tower plate's height over 5 (lighthouse.js, FYR.D = 5 s).
    public var s: Double
    /// The doc's plate items, by id, in points.
    public var items: [String: PointRect]
    /// The doc's places, x from the left and y from the top, in points.
    public var places: [String: SIMD2<Double>]
    /// The sun's and the moon's centres and reaches, from the engine's layer boxes at the moment.
    public var sun: SIMD2<Double>?
    public var sunReach: Double?
    public var moon: SIMD2<Double>?
    public var moonReach: Double?
    /// The engine's halftone pitch for the sun's glow and the sea, a whole number of points
    /// (DocScene.whole(max(3, 0.24 u))), and the turned screens' exact one.
    public var wholePitch: Double { max(3, max(3, 0.24 * unit).rounded()) }
    public var turnedPitch: Double { max(3, 0.24 * unit) }

    /// The clouds' speeds, the slowest and the fastest of the slots, in pt/s: (W / 1400)(1 + wind / 5) × 0.6…1.4
    /// on both sides (clouds.ts:24, :44; DocScene+Weather.swift cloudsDraw). The one place the compare works it out.
    public static func cloudSpeeds(width: Double, wind: Double) -> ClosedRange<Double> {
        let base = width / 1400 * (1 + max(0, wind) / 5)
        return (0.6 * base)...(1.4 * base)
    }

    /// The sun's elevation at the moment, and Lighthouse's palettes there, each ink as "#rrggbb", blended between the
    /// doc's stops as the engine blends them (by elevation).
    public var elevation: Double?
    public var palettes: [String: [String]] = [:]

    public init(width: Int, height: Int, scale: Int, doc: SceneDoc) {
        self.width = Double(width)
        self.height = Double(height)
        self.scale = scale
        solarUnit = max(4, (Double(height * scale) / 60 + 0.5).rounded(.down)) / Double(scale)
        unit = doc.unit ?? max(4, (Double(height) / 60 + 0.5).rounded(.down))
        horizonY = Double(DocSceneRows.horizonRow(height: height, horizon: doc.horizon))
        s = Double(doc.plates["tower"]?.height ?? 160) / 5
        var items: [String: PointRect] = [:]
        for layer in doc.layers {
            for item in layer.items {
                guard let plateName = item.plate, let plate = doc.plates[plateName], let anchor = item.anchor else { continue }
                let x = anchor.fromRight ? Double(width - anchor.x) : Double(anchor.x)
                items[item.id] = PointRect(
                    x: x, y: Double(DocSceneRows.horizonRow(height: height, horizon: doc.horizon) - anchor.y),
                    w: Double(plate.width), h: Double(plate.height))
            }
        }
        self.items = items
        var places: [String: SIMD2<Double>] = [:]
        for (name, anchor) in doc.places {
            places[name] = SIMD2(
                anchor.fromRight ? Double(width - anchor.x) : Double(anchor.x), horizonY - Double(anchor.y))
        }
        self.places = places
    }

    /// Lighthouse's palettes at a sun elevation, each blended between the two stops round it (linearly in sRGB, the
    /// stops being close), and the beam layer's light colours as palette "beam" (asking, done).
    public mutating func setPalettes(_ doc: SceneDoc, elevation e: Double) {
        elevation = e
        var out: [String: [String]] = [:]
        for (name, palette) in doc.palettes {
            let stops = palette.stops.sorted { $0.elevation < $1.elevation }
            guard let first = stops.first else { continue }
            var lo = first, hi = first
            for stop in stops where stop.elevation <= e { lo = stop }
            hi = stops.first { $0.elevation >= e } ?? stops.last!
            let t = hi.elevation > lo.elevation ? (e - lo.elevation) / (hi.elevation - lo.elevation) : 0
            out[name] = zip(lo.colors, hi.colors).map { a, b in
                Colour.hex(Mechanisms.rgb(a) + (Mechanisms.rgb(b) - Mechanisms.rgb(a)) * t)
            }
        }
        var beam = BeamParams()
        for layer in doc.layers { if case .beam(let given)? = layer.params { beam = given } }
        out["beam"] = [beam.asking ?? BeamParams.defaultAsking, beam.done ?? BeamParams.defaultDone]
        palettes = out
    }
}

/// The horizon row as the engine works it out, mirrored here so the layout needs no scene.
enum DocSceneRows {
    static func horizonRow(height: Int, horizon: Double) -> Int {
        let below = Double(height) * (horizon.isFinite ? min(max(horizon, 0), 1) : 0)
        return height - Int(below.rounded())
    }
}

/// Lighthouse's named parts, each a region of the window defined once from both layouts, and the code that draws it on
/// both sides.
public enum ComparePart: String, CaseIterable, Codable {
    case sun, moon, cloud, sea
    case lighthouseTop = "lighthouse-top"
    case tower, island, man, beam

    /// The part's region in points: the union of where each side puts it, with a margin. Nil where the part is
    /// not in this frame (no sun at night, no moon by day, no cloud found).
    public func region(_ l: CompareLayout, cloud: PointRect?) -> PointRect? {
        switch self {
        case .sun:
            guard let at = l.sun ?? l.solarSun else { return nil }
            let half = 1.9 * max(l.unit, l.solarUnit) * 2.2
            return PointRect(x: at.x - half, y: at.y - half, w: 2 * half, h: 2 * half)
        case .moon:
            guard let at = l.moon else { return nil }
            let half = 2 * max(l.unit, l.solarUnit) * 1.6
            return PointRect(x: at.x - half, y: at.y - half, w: 2 * half, h: 2 * half)
        case .cloud:
            return cloud?.grown(6)
        case .sea:
            let level = min(l.horizonY, l.solarFoot)
            return PointRect(x0: 0.58 * l.width, y0: level - 0.015 * l.height, x1: 0.74 * l.width, y1: level + 0.09 * l.height)
        case .lighthouseTop:
            let ours = ["top", "glass", "rail"].compactMap { l.items[$0] }.reduce(nil as PointRect?) { $0?.union($1) ?? $1 }
            let s = l.solarS
            let theirs = PointRect(x0: l.solarX - 0.7 * s, y0: l.solarDeck - 1.25 * s, x1: l.solarX + 0.7 * s, y1: l.solarDeck + 0.3 * s)
            return (ours.map { $0.union(theirs) } ?? theirs).grown(4)
        case .tower:
            let s = l.solarS
            let theirs = PointRect(x0: l.solarX - 0.6 * s, y0: l.solarDeck, x1: l.solarX + 0.6 * s, y1: l.solarFoot)
            return (l.items["tower"].map { $0.union(theirs) } ?? theirs).grown(4)
        case .island:
            let s = l.solarS
            let theirs = PointRect(x0: l.solarX - 2.2 * s, y0: l.solarFoot - 0.85 * s, x1: l.solarX + 2.1 * s, y1: l.solarFoot + 0.35 * s)
            return (l.items["rock"].map { $0.union(theirs) } ?? theirs).grown(4)
        case .man:
            // Where he fishes on both sides: Lighthouse's `fish` place, and fishingSpot (keeper.ts:81) with his cells
            // (keeper.ts:75), 6 × 4 of them.
            let cell = max(1, (0.13 * l.solarS * Double(l.scale)).rounded(.down)) / Double(l.scale)
            let spot = SIMD2(l.solarX - 1.6 * l.solarS, l.solarFoot)
            let theirs = PointRect(x0: spot.x - 5 * cell, y0: spot.y - 7 * cell, x1: spot.x + 5 * cell, y1: spot.y + cell)
            let fish = l.places["fish"].map { PointRect(x0: $0.x - 28, y0: $0.y - 26, x1: $0.x + 28, y1: $0.y + 4) }
            return (fish.map { $0.union(theirs) } ?? theirs).grown(2)
        case .beam:
            let lantern = SIMD2(l.solarX, l.solarDeck - 0.35 * l.solarS)
            let lens = l.places["lens"] ?? lantern
            // It sweeps both ways, out to 0.45 of the height (sea.ts:108), so the region spans both sides of the
            // lantern, as far as the window goes.
            let reach = 0.45 * l.height
            return PointRect(
                x0: max(0, min(lantern.x, lens.x) - reach - 8), y0: min(lantern.y, lens.y) - 0.09 * l.height,
                x1: min(l.width, max(lantern.x, lens.x) + reach + 8), y1: max(lantern.y, lens.y) + 0.06 * l.height)
        }
    }

    /// The crop's magnification: 4× its device pixels, less for a part too wide to show at 4× (at most 1600 px).
    public func zoom(_ rect: PixelRect) -> Int { max(1, min(4, 1600 / max(rect.w, 1))) }
}

/// How a part is made on one side: the code that draws it, and what it does at this moment.
public struct Mechanism: Codable, Equatable {
    public var code: [String]
    public var parameters: [String]
}

/// One part's two mechanisms, side by side.
public struct PartMechanisms: Codable, Equatable {
    public var part: ComparePart
    public var solar: Mechanism
    public var cozydev: Mechanism
    /// What differs in the making, in a line.
    public var difference: String
}

/// The map from each named part to the code that draws it on both sides, with its parameters at the moment.
/// solar-clawd's references are to `hooks/glsl/*.ts` and `hooks/themes/fyr/glsl/*.ts` at aa494cf (the shader's
/// TypeScript sources; `runtime/sky.glsl` is an older build of them); cozydev's to the engine's Swift and Metal and
/// Lighthouse's own sources. A test fails when a named part has no entry here.
public enum Mechanisms {
    static func f(_ v: Double) -> String { String(format: v == v.rounded() ? "%.0f" : "%.2f", v) }

    /// The risograph inks, solar-clawd's INKS (hooks/paint.ts:397-405), the same numbers as the engine's
    /// (DocScene+Sky.swift and DocScene+Weather.swift ink constants), 0...255 a channel.
    static let blue = rgb("#0078bf"), pink = rgb("#ff48b0"), yellow = rgb("#ffe800"), orange = rgb("#ff6c2f")
    static let violet = rgb("#765ba7"), indigo = rgb("#2e3192")
    static let cream = SIMD3(0.9608, 0.9373, 0.8784) * 255

    static func rgb(_ hex: String) -> SIMD3<Double> {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return SIMD3(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255))
    }

    static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * t }

    static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func hex(_ c: SIMD3<Double>) -> String { Colour.hex(c) }

    /// A palette's inks at the moment, numbered from 1 as the doc numbers them.
    static func palette(_ l: CompareLayout, _ name: String, _ labels: [String]) -> String {
        guard let inks = l.palettes[name] else { return "palette \(name): not read" }
        let named = zip(labels + Array(repeating: "", count: max(0, inks.count - labels.count)), inks).enumerated()
            .map { i, pair in "\(i + 1) \(pair.0.isEmpty ? "" : pair.0 + " ")\(pair.1)" }
        return "palette `\(name)` at the sun's \(f(l.elevation ?? 0))°: " + named.joined(separator: ", ")
    }

    /// The colours each side uses for a part at the moment, both sides' lines; the sky's inks are the same numbers
    /// on both, worked out from the sun's elevation by the same formulas, before the lift by k (tone()).
    static func colours(_ part: ComparePart, _ l: CompareLayout, moment: CompareMoment) -> (solar: String, cozydev: String) {
        let e = l.elevation ?? 0
        switch part {
        case .sun:
            let low = 1 - smoothstep(2, 22, e)
            let line = "colours at the sun's \(f(e))°: disc \(hex(mix(yellow, orange, low * 0.8))), glow dots the disc's ink at 0.8, plate \(hex(mix(orange, pink, low)))"
            return ("\(line) (sky.ts:289-293)", "\(line) (DocScene+Sky.swift case .sun)")
        case .moon:
            let line = "colour: cream \(hex(cream))"
            return ("\(line) (common.ts:200)", "\(line) (Celestial.metal)")
        case .cloud:
            let day = smoothstep(-8, 6, e), golden = min(max(1 - abs(e - 2) / 9, 0), 1)
            let top = mix(mix(violet, pink, day), orange, golden * 0.6), under = mix(indigo, blue, day)
            let line = "colours at the sun's \(f(e))°: top plate \(hex(top)), underside plate \(hex(under)), body the sky lifted toward white by day"
            return ("\(line) (clouds.ts:32-33)", "\(line) (Weather.metal)")
        case .sea:
            let gold = mix(yellow, orange, smoothstep(12, 2, e))
            let line = "colours: water ink \(hex(mix(blue, indigo, 0.5))) mixed 0.45 over the sky × 0.8, glitter \(e > 0 && e < 25 ? hex(gold) : "none (sun not low)")"
            return ("\(line) (sea.ts:64, :79)", "\(line) (DocScene+Weather.swift seaDraw)")
        case .lighthouseTop:
            let lit = moment.signals.contains("done") ? "#fff7e6" : moment.signals.isEmpty ? nil : hex(orange)
            return ("colours: indigo \(hex(indigo)) toned and hazed 0.3 toward the sky; the room's glass \(lit.map { "lit \($0)" } ?? "dark, the indigo") (sea.ts:163, :192)",
                    palette(l, "top", ["frame", "glass", "side panes", "ball"]))
        case .tower:
            return ("colours: coral #f55c52, white #f7f2e6, each to 0.7 on its shaded side, toned, darkened by night and hazed 0.3 toward the sky; windows the indigo (sea.ts:175-182)",
                    palette(l, "tower", ["white lit", "white shade", "coral lit", "coral shade", "windows", "door", "corbels"]))
        case .island:
            return ("colours: rock \(hex(SIMD3(0.42, 0.4, 0.55) * 255)) on top to the indigo toward the water, hazed 0.3, mixed 0.95 (sea.ts:167-169)",
                    palette(l, "rock", ["top", "toward the water"]))
        case .man:
            let coral = mix(mix(orange, cream, 0.15), indigo, 0.1), wood = mix(orange, indigo, 0.35)
            return ("colours: Clawd's coral \(hex(coral)), wood \(hex(wood)), night-inked (keeper.ts:53-58)",
                    "colours: the man's palette of 16 by the sun's elevation: his cap day #86b8f2, night #23306e, pink at dawn and lavender at dusk, the night's stars twinkling (CozyCore/Man/ManPalette.swift)")
        case .beam:
            let ours = l.palettes["beam"] ?? [BeamParams.defaultAsking, BeamParams.defaultDone]
            return ("colours: asking \(hex(orange)), done #fff7e6 (sea.ts:139)",
                    "colours: the beam layer's asking \(ours[0]), done \(ours[1]) (lighthouse's doc, or BeamParams' defaults)")
        }
    }

    /// The part's mechanisms with its colours at the moment added to both sides' parameters.
    public static func of(_ part: ComparePart, _ l: CompareLayout, moment: CompareMoment) -> PartMechanisms {
        var m = made(part, l, moment: moment)
        let c = colours(part, l, moment: moment)
        m.solar.parameters.append(c.solar)
        m.cozydev.parameters.append(c.cozydev)
        return m
    }

    static func made(_ part: ComparePart, _ l: CompareLayout, moment: CompareMoment) -> PartMechanisms {
        let k = Double(l.scale)
        let u = l.solarUnit, s = l.solarS, sp = l.solarPitch
        switch part {
        case .sun:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: [
                        "hooks/glsl/sky.ts:283 sunAt", "hooks/glsl/main.ts:367 radius unit × 1.9",
                        "hooks/glsl/common.ts:121 screen", "hooks/glsl/common.ts:190 arcPoint",
                    ],
                    parameters: [
                        "unit \(f(u)) pt (\(f(u * k)) px), radius \(f(1.9 * u)) pt, glow reach \(f(1.9 * 3.4 * u)) pt",
                        "glow: dots at 0°, pitch \(f(sp)) pt (\(f(sp * k)) px, any fraction), density 0.55·exp(−(d−r)/0.75r), fixed to the window",
                        "pink plate at 75°, same pitch, 0.09/0.07 r off register; disc edge antialiased over ±0.8 px (\(f(0.8 / k)) pt)",
                        "every pixel computed at device resolution; mixed over the sky (no alpha layer)",
                    ]),
                cozydev: Mechanism(
                    code: [
                        "Sources/SceneEngine/DocScene+Sky.swift:359 case .sun (SunDraw)",
                        "Sources/SceneEngine/Shaders/Celestial.metal:32 scene_sun_fragment",
                        "Sources/SceneEngine/Shaders/Engine.h:92 screenDot, :104 screenTurned",
                    ],
                    parameters: [
                        "unit \(f(l.unit)) pt (doc `unit`), radius \(f(1.9 * l.unit)) pt, reach \(f(1.9 * 3.4 * l.unit + 1)) pt",
                        "glow: dots at 0°, pitch rounded to whole points \(f(l.wholePitch)) pt, fixed to the window",
                        "pink plate at 75°, pitch \(f(l.turnedPitch)) pt; disc edge over ±0.8 scene px (\(f(1.6)) pt band)",
                        "drawn on the 1-pt grid (1 scene px = 1 pt), shown 2 × 2 nearest on Retina; position in 1/16 pt",
                    ]),
                difference: "same formula; cozydev draws it on 1-pt pixels with a whole-point glow pitch, solar-clawd at device pixels")
        case .moon:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: ["hooks/glsl/sky.ts:253 moonAt", "hooks/glsl/main.ts:361 radius unit × 2, under the clouds"],
                    parameters: ["unit \(f(u)) pt, radius \(f(2 * u)) pt; drawn before the clouds (clouds pass over it)"]),
                cozydev: Mechanism(
                    code: [
                        "Sources/SceneEngine/DocScene+Sky.swift:391 case .moon (MoonDraw)",
                        "Sources/SceneEngine/Shaders/Celestial.metal:103 scene_moon_fragment",
                    ],
                    parameters: [
                        "unit \(f(l.unit)) pt, radius \(f(2 * l.unit)) pt, reach \(f(2 * 3.2 * l.unit + 1)) pt",
                        "lighthouse's moon layer sits above the clouds (Checkpoint A: the moon over the clouds)",
                    ]),
                difference: "cozydev's moon is above the clouds by design, solar-clawd's beneath them")
        case .cloud:
            let speeds = CompareLayout.cloudSpeeds(width: l.width, wind: moment.wind)
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: [
                        "hooks/glsl/clouds.ts:18 cloudField", "hooks/glsl/clouds.ts:133 body mix, :134-137 two plates",
                        "hooks/glsl/common.ts:121 screen",
                    ],
                    parameters: [
                        "base size 3.2 u = \(f(3.2 * u)) pt, pitch \(f(sp)) pt (\(f(sp * k)) px)",
                        "body: mix(sky, colour, cover × opacity × 0.55), antialiased by smoothstep at device pixels",
                        "top plate pink at 75°, underside blue at 15°, shifted (0.45, 0.3) pitch off register",
                        "screens sampled at p, fixed to the window: dots stay, the cloud slides under them",
                        "x continuous at iTime, speed (W/1400)(1 + wind/5) × 0.6…1.4 = \(f(speeds.lowerBound))…\(f(speeds.upperBound)) pt/s, drawn every display frame",
                    ]),
                cozydev: Mechanism(
                    code: [
                        "Sources/SceneEngine/DocScene+Weather.swift:294 cloudsDraw (slots, unstepped x)",
                        "Sources/SceneEngine/DocScene+Weather.swift:259 cloudBox (a quad per cloud)",
                        "Sources/SceneEngine/Shaders/Weather.metal:83 scene_clouds_fragment, :68 over (alpha body)",
                        "Themes/lighthouse/sky.js (clouds at cadence 1)",
                    ],
                    parameters: [
                        "base size 3.2 u = \(f(3.2 * l.unit)) pt, pitch \(f(l.turnedPitch)) pt, turned screens 75° and 15°",
                        "body premultiplied by alpha (R38), dots antialiased by coverage (R44)",
                        "screens fixed to the window (sampled at p) as in solar-clawd",
                        "x unstepped (a float), redrawn at 24 Hz (cadence 1), on the 1-pt grid shown 2 × 2 nearest",
                    ]),
                difference: "same shapes and speed; cozydev glides at 24 Hz on 1-pt pixels, solar-clawd at the display's rate on device pixels")
        case .sea:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: [
                        "hooks/themes/fyr/glsl/sea.ts:57 sea", "hooks/themes/fyr/glsl/sea.ts:61 cover",
                        "hooks/themes/fyr/glsl/sea.ts:38 seaRow", "hooks/glsl/common.ts:64 ARC.w",
                    ],
                    parameters: [
                        "level 0.62 H = \(f(l.solarFoot)) pt; cover smoothstep(0.62, 0.78, x/W) × smoothstep(0.08, 0.025, depth/H)",
                        "mixed over the sky by cover (alpha); ripples on rows sqrt((y − level + 1)/(0.05 u)), dashes, glitter",
                        "ripple and glitter dots at 0°, pitch \(f(sp)) pt; the lantern's light at 15°",
                    ]),
                cozydev: Mechanism(
                    code: [
                        "Sources/SceneEngine/DocScene+Weather.swift:544 seaDraw",
                        "Sources/SceneEngine/Shaders/Sea.metal:51 scene_sea_fragment",
                        "Themes/lighthouse/routine.js horizon 0.38, Themes/lighthouse/sea.js (cadence 1)",
                    ],
                    parameters: [
                        "level 1 − 0.38 = \(f(l.horizonY)) pt; the same cover, premultiplied alpha (R38)",
                        "ripple and glitter dots at 0°, whole pitch \(f(l.wholePitch)) pt; rows from the unit \(f(l.unit)) pt",
                        "1-pt grid, shown 2 × 2 nearest; redrawn at 24 Hz",
                    ]),
                difference: "same shares and fades; cozydev's unit is fixed at \(f(l.unit)) pt where solar-clawd's follows the window (\(f(u)) pt here)")
        case .lighthouseTop:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: [
                        "hooks/themes/fyr/glsl/sea.ts:12 lighthouse", "hooks/themes/fyr/glsl/sea.ts:184-201 gallery, room, dome, finial",
                        "hooks/themes/fyr/glsl/sea.ts:41 lanternRoom",
                    ],
                    parameters: [
                        "s = 1.95 u = \(f(s)) pt; deck at foot − 5 s = \(f(l.solarDeck)) pt; tower middle \(f(l.width - l.solarX)) pt from the right",
                        "flat inks mixed at 0.9–0.95 over the sky (indigo hazed 0.3 toward the sky); no halftone",
                    ]),
                cozydev: Mechanism(
                    code: [
                        "Themes/lighthouse/lighthouse.js:189 the top plate (top C)", "Themes/lighthouse/lighthouse.js:13 FYR",
                        "Sources/SceneEngine/Shaders/Plate.metal:148 scene_plate_fragment",
                    ],
                    parameters: [
                        "s = \(f(l.s)) pt fixed in every window (R35); middle \(f(l.width - (l.places["lens"]?.x ?? 0))) pt from the right",
                        "flat palette inks per sky stop, opaque; the halftone shading comes in Task 22",
                    ]),
                difference: "cozydev's top is its top C at s = \(f(l.s)) pt; solar-clawd's is its simpler room at s = \(f(s)) pt")
        case .tower:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: ["hooks/themes/fyr/glsl/sea.ts:172-183 the tower's bands", "hooks/themes/fyr/glsl/sea.ts:16-19 s, foot, deck"],
                    parameters: [
                        "height 5 s = \(f(5 * s)) pt, half width mix(0.6, 0.38, t) s: \(f(1.2 * s)) → \(f(0.76 * s)) pt",
                        "four bands coral/white, the right side to 0.7 light, mixed 0.92 over the sky with 0.3 haze",
                    ]),
                cozydev: Mechanism(
                    code: ["Themes/lighthouse/lighthouse.js:150 the tower plate", "Sources/SceneEngine/Shaders/Plate.metal:148"],
                    parameters: [
                        "height 5 s = \(f(5 * l.s)) pt, tapering 1.2 s → 0.76 s (\(f(1.2 * l.s)) → \(f(0.76 * l.s)) pt)",
                        "bands as palette inks worked out against the sky behind (SKY_AT), opaque",
                    ]),
                difference: "same proportions; cozydev's s is fixed, solar-clawd's follows the window height")
        case .island:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: ["hooks/themes/fyr/glsl/sea.ts:165-169 three ellipses"],
                    parameters: ["ellipses (−0.7, 0.05, 1.5, 0.6), (0.9, −0.05, 1.2, 0.45), (0.1, 0.25, 1.1, 0.55) × s = \(f(s)) pt, mixed 0.95"]),
                cozydev: Mechanism(
                    code: ["Themes/lighthouse/lighthouse.js:36 ROCK_ELLIPSES", "Themes/lighthouse/lighthouse.js:119 lighthousePlates (rock plate)"],
                    parameters: ["the same ellipses × s = \(f(l.s)) pt as polygons of 40 points, two flat inks"]),
                difference: "same ellipses; drawn as a plate of polygons on the 1-pt grid")
        case .man:
            let cell = max(1, (0.13 * s * k).rounded(.down)) / k
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: [
                        "hooks/themes/fyr/glsl/keeper.ts:75 keeperCell", "hooks/themes/fyr/glsl/keeper.ts:81 fishingSpot",
                        "hooks/themes/fyr/glsl/keeper.ts:181 keeperSprite",
                    ],
                    parameters: ["6 × 4 cells of \(f(cell)) pt (floor(0.13 s) px), fishing at x − 1.6 s = \(f(1.6 * s)) pt left of the tower"]),
                cozydev: Mechanism(
                    code: [
                        "Sources/SceneEngine/DocScene+Theme.swift figureDraws",
                        "Sources/SceneEngine/Shaders/Figure.metal:22 scene_figure_fragment",
                        "Themes/lighthouse/routine.js the day track, at lighthouse's place `fish`",
                    ],
                    parameters: ["the man from his baked sheets, 23 × 22 pt a pixel a point from the 1× sheets, at lighthouse's `fish` place"]),
                difference: "cozydev's own man, in his own overlay a pixel a point from his 1× sheets; solar-clawd's keeper is drawn in cells in the shader")
        case .beam:
            return PartMechanisms(
                part: part,
                solar: Mechanism(
                    code: ["hooks/themes/fyr/glsl/sea.ts:102 lanternBeam", "hooks/themes/fyr/glsl/sea.ts:150-151 calm and hurried beams"],
                    parameters: [
                        "reach 0.45 H × |cos phase| = up to \(f(0.45 * l.height)) pt, spread along × 0.105 + 0.15 s",
                        "mixed over the sky at cover × 0.5 × strength (light by alpha)",
                    ]),
                cozydev: Mechanism(
                    code: [
                        "Sources/SceneEngine/DocScene+Weather.swift:465 beamDraw",
                        "Sources/SceneEngine/Shaders/Sea.metal:114 beamAt, :136 scene_beam_fragment",
                    ],
                    parameters: [
                        "reach 0.45 H = \(f(0.45 * l.height)) pt, s = 32 (the beam layer's `size`), premultiplied alpha",
                        "a steady lamp in the glass when lit (Checkpoint A)",
                    ]),
                difference: "the same wedge and flash; cozydev's lamp fills the glass, its s is fixed at 32")
        }
    }
}
