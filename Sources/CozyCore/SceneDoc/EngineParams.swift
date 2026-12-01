import Foundation

/// What a theme gives one of the engine's layers. Per engine kind, every field is optional and nil means
/// the default named beside it, which is solar-clawd's value. A layer's params are read with its kind, so
/// in a scene file they are the kind's own object ("params": {"stops": […]}) with no tag of their own.
public enum EngineParams: Equatable, Sendable, Codable {
    case sky(SkyParams), sun(SunParams), moon(MoonParams), stars(StarsParams), aurora(AuroraParams)
    case clouds(CloudParams), weather(WeatherParams), sea(SeaParams), beam(BeamParams)
    case fire(FireParams), smoke(SmokeParams), lights(LightsParams), events(EventsParams)

    /// The params under `key` for a layer of `kind`, an engine kind.
    init(kind: LayerKind, from f: DocFields, key: String) throws {
        switch kind {
        case .sky: self = .sky(try f.required(key))
        case .sun: self = .sun(try f.required(key))
        case .moon: self = .moon(try f.required(key))
        case .stars: self = .stars(try f.required(key))
        case .aurora: self = .aurora(try f.required(key))
        case .clouds: self = .clouds(try f.required(key))
        case .weather: self = .weather(try f.required(key))
        case .sea: self = .sea(try f.required(key))
        case .beam: self = .beam(try f.required(key))
        case .fire: self = .fire(try f.required(key))
        case .smoke: self = .smoke(try f.required(key))
        case .lights: self = .lights(try f.required(key))
        case .eventsBehind, .eventsFront: self = .events(try f.required(key))
        case .plates, .sprites, .man:
            throw DecodingError.dataCorrupted(
                .init(codingPath: f.container.codingPath, debugDescription: "a \(kind.rawValue) layer takes no params"))
        }
    }

    /// Params carry no kind of their own, so they are read only through their layer.
    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "engine params are read with their layer's kind"))
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .sky(let params): try params.encode(to: encoder)
        case .sun(let params): try params.encode(to: encoder)
        case .moon(let params): try params.encode(to: encoder)
        case .stars(let params): try params.encode(to: encoder)
        case .aurora(let params): try params.encode(to: encoder)
        case .clouds(let params): try params.encode(to: encoder)
        case .weather(let params): try params.encode(to: encoder)
        case .sea(let params): try params.encode(to: encoder)
        case .beam(let params): try params.encode(to: encoder)
        case .fire(let params): try params.encode(to: encoder)
        case .smoke(let params): try params.encode(to: encoder)
        case .lights(let params): try params.encode(to: encoder)
        case .events(let params): try params.encode(to: encoder)
        }
    }
}

/// The sky's colours at one sun elevation, top, middle and horizon, as "#rrggbb".
public struct SkyStop: Equatable, Sendable, Codable {
    public var elevation: Double
    public var top: String
    public var middle: String
    public var horizon: String

    public init(elevation: Double, top: String, middle: String, horizon: String) {
        self.elevation = elevation
        self.top = top
        self.middle = middle
        self.horizon = horizon
    }
}

extension SkyStop {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["elevation", "top", "middle", "horizon"])
        self.init(
            elevation: try f.required("elevation"), top: try f.required("top"), middle: try f.required("middle"),
            horizon: try f.required("horizon"))
    }
}

public struct SkyParams: Equatable, Sendable, Codable {
    /// 1...12 stops by elevation; nil is `defaultStops`.
    public var stops: [SkyStop]?
    /// How far the sky, its stars, its moon and its aurora are pushed from their grey once dimmed, as
    /// solar-clawd's tone() does, 0...2; nil is `defaultSaturation`. 1 shows the stops as they are given.
    public var saturation: Double?

    /// solar-clawd's SATURATION (common.ts:67): its sky is printed toned, so the 30° top #436fcf shows as
    /// about #3470f1.
    public static let defaultSaturation = 1.35
    public static let saturations = 0.0...2.0

    /// solar-clawd's sky by the sun's elevation (hooks/sky.ts:105-117, its STOPS): deep navy at night, violet and coral
    /// through twilight, peach at sunrise, clear blue by day.
    public static let defaultStops: [SkyStop] = [
        SkyStop(elevation: -90, top: "#05070f", middle: "#0a0f22", horizon: "#111a36"),
        SkyStop(elevation: -18, top: "#070b1c", middle: "#0f1733", horizon: "#1a2550"),
        SkyStop(elevation: -12, top: "#0c1430", middle: "#1d2552", horizon: "#3a3772"),
        SkyStop(elevation: -6, top: "#16205a", middle: "#433f86", horizon: "#9b5b8e"),
        SkyStop(elevation: -3, top: "#223276", middle: "#6d4f95", horizon: "#d9708a"),
        SkyStop(elevation: 0, top: "#2f4a92", middle: "#9a6aa6", horizon: "#f59a78"),
        SkyStop(elevation: 3, top: "#3b66b0", middle: "#c48fb0", horizon: "#ffbf86"),
        SkyStop(elevation: 8, top: "#3f7cc8", middle: "#8fb5e0", horizon: "#f7d6b4"),
        SkyStop(elevation: 15, top: "#4973ce", middle: "#6184d4", horizon: "#b4b5db"),
        SkyStop(elevation: 30, top: "#436fcf", middle: "#537dd4", horizon: "#acb3e1"),
        SkyStop(elevation: 90, top: "#3e6ace", middle: "#4c77d3", horizon: "#a7afe1"),
    ]

    public init(stops: [SkyStop]? = nil, saturation: Double? = nil) {
        self.stops = stops
        self.saturation = saturation
    }
}

extension SkyParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["stops", "saturation"])
        self.init(
            stops: f.has("stops") ? try f.list("stops", cap: SceneDocReader.Caps.paletteStops) : nil,
            saturation: try f.optional("saturation"))
    }
}

/// The sea's glitter shines under the sun and the moon, and under these lit places.
public struct SeaParams: Equatable, Sendable, Codable {
    /// 1...4 places; nil is none.
    public var lights: [String]?

    public static let maxLights = 4

    public init(lights: [String]? = nil) { self.lights = lights }
}

extension SeaParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["lights"])
        self.init(lights: f.has("lights") ? try f.list("lights", cap: SeaParams.maxLights) : nil)
    }
}

/// The lantern's light: where it turns, how large the lantern is, its colour in each of the alarm's states, and the
/// glass it fills while it is on.
public struct BeamParams: Equatable, Sendable, Codable {
    /// The place the beam turns about, the lantern's middle; nil is the alarm's place.
    public var origin: String?
    /// solar-clawd's lighthouse unit `s`, which the beam's spread and its flash are measured in, 2...512 scene
    /// pixels; nil is `defaultSize` sky units, as solar-clawd has it.
    public var size: Double?
    /// The light while a question waits, once Claude is done, and once a question has waited 2 minutes, as
    /// "#rrggbb"; nil is solar-clawd's orange and its warm white (sea.ts:139), and for urgent a redder light, so the
    /// three read apart in a still frame too: theme check's A1 with room to spare by day, at dusk and at night
    /// (rulings R26, R26b; solar-clawd's urgent is its orange again).
    public var asking: String?
    public var done: String?
    public var urgent: String?
    /// The lantern's glass, which the layer fills with the light while it is on, whichever way the beam points;
    /// nil is no lamp, only the beam and its flash.
    public var lamp: BeamLamp?
    /// Whether the layer draws the ray and its flash, which turn about the origin as Lighthouse's beam does; nil is
    /// `defaultRay`, on. With false only the lamp lights, steadily in the alarm's colour, as a window or a hanging lamp
    /// does, so a beam with no ray needs a lamp (ruling R51), unless the alarm names a script for the question and
    /// for done, whose own things are then the light: such a beam draws nothing and only holds the alarm's colours.
    public var ray: Bool?

    /// solar-clawd's lighthouse unit, 3 × 0.65 units (sea.ts:16).
    public static let defaultSize = 1.95
    public static let defaultAsking = "#ff6c2f"
    public static let defaultDone = "#fff7e6"
    public static let defaultUrgent = "#f2352a"
    public static let sizes = 2.0...512.0
    public static let defaultRay = true

    public init(
        origin: String? = nil, size: Double? = nil, asking: String? = nil, done: String? = nil, urgent: String? = nil,
        lamp: BeamLamp? = nil, ray: Bool? = nil
    ) {
        self.origin = origin
        self.size = size
        self.asking = asking
        self.done = done
        self.urgent = urgent
        self.lamp = lamp
        self.ray = ray
    }

    /// Whether the ray and its flash are drawn.
    public var drawsRay: Bool { ray ?? Self.defaultRay }
}

extension BeamParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["origin", "size", "asking", "done", "urgent", "lamp", "ray"])
        self.init(
            origin: try f.optional("origin"), size: try f.optional("size"), asking: try f.optional("asking"),
            done: try f.optional("done"), urgent: try f.optional("urgent"), lamp: try f.optional("lamp"),
            ray: try f.optional("ray"))
    }
}

/// A beam's lamp: a rect `w` × `h` scene pixels (1...512 each) whose top left is `x`, `y` scene pixels (−512...512)
/// from a place, y down as in a plate, the place being `at` or else the beam's origin. While the light is on, the
/// beam's layer fills it with the light's colour, the glass full of it as fyr's is (sea.ts:192-194), whichever way
/// the beam points. JSON: {"at": "glass", "x": -6, "y": -8, "w": 12, "h": 10}, `at` left out for the origin.
public struct BeamLamp: Equatable, Sendable, Codable {
    public var at: String?
    public var x, y, w, h: Double

    public static let offsets = -512.0...512.0
    public static let sides = 1.0...512.0

    public init(at: String? = nil, x: Double, y: Double, w: Double, h: Double) {
        self.at = at
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }
}

extension BeamLamp {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["at", "x", "y", "w", "h"])
        self.init(
            at: try f.optional("at"), x: try f.required("x"), y: try f.required("y"), w: try f.required("w"),
            h: try f.required("h"))
    }
}

// The sky's bodies. A length in units is in the sky's unit: the doc's `unit`, or else solar-clawd's own,
// max(4, round(height / 60)) scene pixels of the layer's height; every other length is in scene pixels.

public struct SunParams: Equatable, Sendable, Codable {
    /// The disc's radius in units, 0.5...8; nil is `defaultRadius`.
    public var radius: Double?
    /// The finest pitch of its halftone dots, 3...64 scene pixels; nil is `defaultPitch`. The dots are this
    /// far apart or 0.24 units, whichever is wider: rounded to whole scene pixels for the glow, whose screen is not
    /// turned, so its dots make no plaid, and as it is for the off-register plate turned 75°.
    public var pitch: Double?

    public static let defaultRadius = 1.9
    public static let defaultPitch = 3.0
    public static let radii = 0.5...8.0

    public init(radius: Double? = nil, pitch: Double? = nil) {
        self.radius = radius
        self.pitch = pitch
    }
}

extension SunParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["radius", "pitch"])
        self.init(radius: try f.optional("radius"), pitch: try f.optional("pitch"))
    }
}

public struct MoonParams: Equatable, Sendable, Codable {
    /// The disc's radius in units, 0.5...8; nil is `defaultRadius`.
    public var radius: Double?

    public static let defaultRadius = 2.0
    public static let radii = 0.5...8.0

    public init(radius: Double? = nil) { self.radius = radius }
}

extension MoonParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["radius"])
        self.init(radius: try f.optional("radius"))
    }
}

public struct StarsParams: Equatable, Sendable, Codable {
    /// The side of the grid's cells the faint fill stars stand in, a star in some of them, 8...256 scene
    /// pixels; nil is `defaultCell`.
    public var cell: Double?
    /// The thinnest the constellations' lines are drawn, 1...64 scene pixels; nil is `defaultLineWidth`. They
    /// are 0.1 units wide, or this, whichever is wider.
    public var lineWidth: Double?

    public static let defaultCell = 37.0
    public static let defaultLineWidth = 1.0
    public static let cells = 8.0...256.0

    public init(cell: Double? = nil, lineWidth: Double? = nil) {
        self.cell = cell
        self.lineWidth = lineWidth
    }
}

extension StarsParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["cell", "lineWidth"])
        self.init(cell: try f.optional("cell"), lineWidth: try f.optional("lineWidth"))
    }
}

/// The aurora takes no params: its curtains, their colours and their speeds are solar-clawd's.
public struct AuroraParams: Equatable, Sendable, Codable {
    public init() {}
}

extension AuroraParams {
    public init(from decoder: Decoder) throws {
        _ = try DocFields(decoder, keys: [])
        self.init()
    }
}

// The clouds take no params, an empty object, nor do the sky's events beyond where the ground's stand, and the rain
// only whether its thunder shows lightning, where it lands hard and whether all of it falls as snow: their shapes,
// inks and speeds are solar-clawd's, and which events are up is the world's (SkyEvents, SwedishCalendar) and the
// theme's schedules.

public struct CloudParams: Equatable, Sendable, Codable {
    public init() {}
}

extension CloudParams {
    public init(from decoder: Decoder) throws {
        _ = try DocFields(decoder, keys: [])
        self.init()
    }
}

/// The rain, snow and thunder.
public struct WeatherParams: Equatable, Sendable, Codable {
    /// Whether thunder (precipitation level 3) lights the sky now and then; nil is `defaultLightning`, on, as
    /// solar-clawd's is. A theme that wants no lightning says false.
    public var lightning: Bool?
    /// The lines the rain lands hard on and splashes: a roof, a railing, the rocks. At most `Caps.rainLands`;
    /// nil is none.
    public var lands: [RainLand]?
    /// What falls whatever the weather: snow makes drizzle, rain and thunder fall as snow; rain makes real snow
    /// fall as rain, in the rain's middle amount, and be wet to him. nil lets fall what the weather says.
    public var falls: Falls?

    public enum Falls: String, CaseIterable, Sendable, Codable { case snow, rain }

    public static let defaultLightning = true

    public init(lightning: Bool? = nil, lands: [RainLand]? = nil, falls: Falls? = nil) {
        self.lightning = lightning
        self.lands = lands
        self.falls = falls
    }
}

extension WeatherParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["lightning", "lands", "falls"])
        self.init(
            lightning: try f.optional("lightning"),
            lands: f.has("lands") ? try f.list("lands", cap: SceneDocReader.Caps.rainLands) : nil,
            falls: try f.optionalChoice("falls", placeholder: Falls.snow, what: "what a weather layer lets fall"))
    }
}

/// A line the rain splashes on, between two points given as anchors, any pixel each.
public struct RainLand: Equatable, Sendable, Codable {
    public var from: Anchor
    public var to: Anchor

    public init(from: Anchor, to: Anchor) {
        self.from = from
        self.to = to
    }
}

extension RainLand {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["from", "to"])
        self.init(from: try f.required("from"), to: try f.required("to"))
    }
}

/// A fire of three tongues in pink, orange and yellow halftone (common.ts:268-294), standing at a place while
/// its atoms hold, and perhaps its own smoke over it in the same layer, so a grill's fire and smoke take one layer.
public struct FireParams: Equatable, Sendable, Codable {
    /// The fire's foot; nil draws no fire.
    public var at: String?
    /// While these atoms hold; nil is always.
    public var when: StateCondition?
    /// solar-clawd's lighthouse unit `s`, which the fire is measured in as Lighthouse's grill has it (tongues 0.12
    /// apart, 0.3 tall, 0.13 wide), 2...512 scene pixels; nil is `BeamParams.defaultSize` units.
    public var size: Double?
    /// Smoke drawn over the fire, as a smoke layer of these params draws it, by its own atoms; nil is none.
    public var smoke: SmokeParams?

    public init(at: String? = nil, when: StateCondition? = nil, size: Double? = nil, smoke: SmokeParams? = nil) {
        self.at = at
        self.when = when
        self.size = size
        self.smoke = smoke
    }
}

extension FireParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["at", "when", "size", "smoke"])
        self.init(
            at: try f.optional("at"), when: try f.optional("when"), size: try f.optional("size"),
            smoke: try f.optional("smoke"))
    }
}

/// A column of smoke, four puffs rising from a place and blown off by the wind (common.ts:296-311), while its
/// atoms hold. As fyr's grill smoke (catch.ts:296-305), a gale lays it over until it fades out 2.85 sizes right
/// of where it rises.
public struct SmokeParams: Equatable, Sendable, Codable {
    /// Where it rises from; nil draws nothing.
    public var at: String?
    /// While these atoms hold; nil is always.
    public var when: StateCondition?
    /// solar-clawd's lighthouse unit `s`, which the smoke is measured in as Lighthouse's grill has it (rising 5.4,
    /// puffs 0.36 across), 2...512 scene pixels; nil is `BeamParams.defaultSize` units.
    public var size: Double?
    /// How thick, 0...1; nil is `defaultStrength`, the grill's smoke while it burns (catch.ts:304).
    public var strength: Double?

    public static let defaultStrength = 0.9

    public init(at: String? = nil, when: StateCondition? = nil, size: Double? = nil, strength: Double? = nil) {
        self.at = at
        self.when = when
        self.size = size
        self.strength = strength
    }
}

extension SmokeParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["at", "when", "size", "strength"])
        self.init(
            at: try f.optional("at"), when: try f.optional("when"), size: try f.optional("size"),
            strength: try f.optional("strength"))
    }
}

/// The engine's events take two params: where the ground's events stand, and which of them the theme leaves out.
public struct EventsParams: Equatable, Sendable, Codable {
    /// The ground's events, which a theme may leave out by name.
    public static let groundEvents = ["flag", "maypole"]

    /// The place the ground's events stand at, the flag on the national day and the maypole at Midsummer, on its
    /// row (ruling R31); nil is 0.72 of the width on the horizon. Only the front layer draws them.
    public var ground: String?
    /// The ground's events this layer does not draw, each named once from `groundEvents`; nil or empty leaves none
    /// out.
    public var without: [String]?

    public init(ground: String? = nil, without: [String]? = nil) {
        self.ground = ground
        self.without = without
    }
}

extension EventsParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["ground", "without"])
        self.init(
            ground: try f.optional("ground"),
            without: f.has("without") ? try f.list("without", cap: EventsParams.groundEvents.count) : nil)
    }
}
