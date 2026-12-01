import Foundation

/// Soft lights standing at the theme's places, added to what lies under them. Each has its own colour, reach and
/// strength, perhaps a slow breath, and a condition; the layer fades a light in and out when its condition turns.
public struct LightsParams: Equatable, Sendable, Codable {
    /// 1...`Caps.lights` lights.
    public var lights: [LightSpot]
    /// The seconds a light takes to light or go out when its condition turns, 0...30; nil is `defaultFade`. 0 turns
    /// on one frame.
    public var fade: Double?

    public static let defaultFade = 4.0
    public static let fades = 0.0...30.0

    public init(lights: [LightSpot], fade: Double? = nil) {
        self.lights = lights
        self.fade = fade
    }
}

extension LightsParams {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["lights", "fade"])
        self.init(lights: try f.list("lights", cap: SceneDocReader.Caps.lights), fade: try f.optional("fade"))
    }
}

/// One soft light: a gaussian glow at a place, or on a thing a script shows, which falls to exp(−2) = 13.5 % of its
/// middle `radius` scene pixels out, and adds `strength` of its colour in the middle at the top of its breath.
public struct LightSpot: Equatable, Sendable, Codable {
    /// The place it stands at, read as a point; nil for a light on a thing.
    public var at: String?
    /// "#rrggbb"; nil only on a thing in the alarm's light (`LayerItem.alarmLight`), whose colour is the alarm's.
    public var color: String?
    /// Scene pixels, 4...64.
    public var radius: Double
    /// How much of the colour is added in the middle at the top of the breath, 0...0.6.
    public var strength: Double
    /// nil lights it steadily.
    public var breath: Breath?
    /// While these atoms hold; nil is always. A light on a thing has none: the thing's showing is its condition.
    public var when: StateCondition?
    /// The hidden thing it stands on instead of a place: it follows each box the thing is drawn at, and is there only
    /// while the thing is.
    public var on: String?
    /// Where on the thing it stands, from the box's top left in scene pixels, both or neither; neither is the box's
    /// middle.
    public var x: Int?
    public var y: Int?
    /// On a thing that runs its course, the share of its radius and strength left at the course's end, 0...1, falling
    /// linearly; nil keeps them whole.
    public var end: Double?

    public static let radii = 4.0...64.0
    public static let strengths = 0.0...0.6

    public init(
        at: String? = nil, color: String? = nil, radius: Double, strength: Double, breath: Breath? = nil,
        when: StateCondition? = nil, on: String? = nil, x: Int? = nil, y: Int? = nil, end: Double? = nil
    ) {
        self.at = at
        self.color = color
        self.radius = radius
        self.strength = strength
        self.breath = breath
        self.when = when
        self.on = on
        self.x = x
        self.y = y
        self.end = end
    }

    /// The strength now: strength × (1 − depth × (0.5 + 0.5 cos(2π (seconds / breath.seconds − late)))); steady
    /// without a breath.
    public func level(at seconds: Double) -> Double {
        guard let breath else { return strength }
        let phase = seconds / breath.seconds - (breath.late ?? 0)
        return strength * (1 - breath.depth * (0.5 + 0.5 * cos(2 * Double.pi * phase)))
    }

    /// The breath's middle, where a still scene holds it: strength × (1 − depth / 2).
    public var stillLevel: Double { strength * (1 - (breath?.depth ?? 0) / 2) }

    /// strength × (0.2126 r + 0.7152 g + 0.0722 b) on the colour's encoded 0...1 values; nil for a colour that is no
    /// "#rrggbb", or none.
    public var peakLuminance: Double? {
        guard let color else { return nil }
        let digits = Array(color.utf8)
        guard digits.count == 7, digits[0] == UInt8(ascii: "#"), let value = UInt32(color.dropFirst(), radix: 16),
            digits.dropFirst().allSatisfy({ $0 != UInt8(ascii: "+") && $0 != UInt8(ascii: "-") })
        else { return nil }
        let r = Double((value >> 16) & 0xff) / 255, g = Double((value >> 8) & 0xff) / 255, b = Double(value & 0xff) / 255
        return strength * (0.2126 * r + 0.7152 * g + 0.0722 * b)
    }
}

extension LightSpot {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(
            decoder, keys: ["at", "color", "radius", "strength", "breath", "when", "on", "x", "y", "end"])
        self.init(
            at: try f.optional("at"), color: try f.optional("color"), radius: try f.required("radius"),
            strength: try f.required("strength"), breath: try f.optional("breath"), when: try f.optional("when"),
            on: try f.optional("on"), x: try f.optional("x"), y: try f.optional("y"), end: try f.optional("end"))
    }
}

/// A light's slow rise and fall, a cosine from its low to its top.
public struct Breath: Equatable, Sendable, Codable {
    /// One breath's length, 4...600.
    public var seconds: Double
    /// The share of the strength let go at the low, 0...1.
    public var depth: Double
    /// The share of a breath the light lags behind, 0...1; nil is 0. Equal `seconds` and a growing lag make a wave
    /// travel from light to light.
    public var late: Double?

    public static let lengths = 4.0...600.0

    public init(seconds: Double, depth: Double, late: Double? = nil) {
        self.seconds = seconds
        self.depth = depth
        self.late = late
    }
}

extension Breath {
    public init(from decoder: Decoder) throws {
        let f = try DocFields(decoder, keys: ["seconds", "depth", "late"])
        self.init(seconds: try f.required("seconds"), depth: try f.required("depth"), late: try f.optional("late"))
    }
}
