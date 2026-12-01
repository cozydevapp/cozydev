import Foundation

/// What the Look pane keeps: the colours chosen in its wells and the scene's tune per part of the day.
public struct LookValues: Equatable, Sendable {
    /// The wells a person chose; a well not here is cozydev's.
    public var chosen: [LookRole: RGB]
    public var tune: SceneTune

    public init(chosen: [LookRole: RGB] = [:], tune: SceneTune = SceneTune()) {
        self.chosen = chosen
        self.tune = tune
    }

    public var colors: LookColors { LookColors(chosen) }

    /// The wells' keys, a colour as `#rrggbb` each.
    public static let colorKeys: [String] = LookRole.allCases.map(\.key)

    /// The tune's keys, a number each: the sky's dimming, then the shadow, per part.
    public static let tuneKeys: [String] =
        DayPart.allCases.map { skyKey($0) } + DayPart.allCases.map { shadowKey($0) }

    /// The part of the day the pane shows.
    public static let partKey = "lookPart"

    public static func skyKey(_ part: DayPart) -> String { "lookSky" + capitalized(part) }
    public static func shadowKey(_ part: DayPart) -> String { "lookShadow" + capitalized(part) }

    /// The range a stored tune value is taken in: the shadow 0…1, the sky's dimming 0…0.5 (solar tune's limit).
    public static let shadowRange = 0.0...1.0
    public static let skyRange = 0.0...0.5

    /// The keys that are set, as text: a colour by its hex, a tune value by its number. What `state` says.
    public var texts: [String: String] {
        var out: [String: String] = [:]
        for (role, color) in chosen { out[role.key] = color.hex }
        for part in DayPart.allCases {
            if let v = tune.skyDim[part], v != 0 { out[Self.skyKey(part)] = "\(v)" }
            if let v = tune.shadow[part], v != 0 { out[Self.shadowKey(part)] = "\(v)" }
        }
        return out
    }

    private static func capitalized(_ part: DayPart) -> String {
        part.rawValue.prefix(1).uppercased() + part.rawValue.dropFirst()
    }
}
