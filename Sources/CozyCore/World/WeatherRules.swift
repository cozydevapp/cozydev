import Foundation

// The weather as the world reads it: which sky a WMO code makes, how grey it
// is, whether it is wet, when the storm blows and the aurora can show. A port
// of solar-clawd's sky.ts:41-86 and world.ts:19-24.

public enum SkyKind: String, Sendable, Codable {
    case clear, partly, cloudy, fog, drizzle, rain, snow, thunder
}

public struct Weather: Equatable, Sendable, Codable {
    public var temperature: Double
    public var code: Int
    /// Percent.
    public var cloudCover: Double
    /// m/s at 10 m.
    public var wind: Double

    public init(temperature: Double, code: Int, cloudCover: Double, wind: Double) {
        self.temperature = temperature
        self.code = code
        self.cloudCover = cloudCover
        self.wind = wind
    }

    /// The weather held to what weather can be, before it reaches the shaders or is kept: −90...60 °C, cloud cover
    /// 0...100 % and wind 0...60 m/s, the remote's range. A feed or an override past them is held at the edge.
    public func held() -> Weather {
        Weather(
            temperature: min(60, max(-90, temperature)), code: code, cloudCover: min(100, max(0, cloudCover)),
            wind: min(60, max(0, wind)))
    }
}

public enum WeatherRules {
    /// The sky a WMO weather code makes.
    public static func sky(code: Int) -> SkyKind {
        if code <= 1 { return .clear }
        if code == 2 { return .partly }
        if code == 3 { return .cloudy }
        if code == 45 || code == 48 { return .fog }
        if code >= 51 && code <= 57 { return .drizzle }
        if (code >= 71 && code <= 77) || code == 85 || code == 86 { return .snow }
        if code >= 95 { return .thunder }
        return .rain
    }

    private static func baseGreyness(_ sky: SkyKind) -> Double {
        switch sky {
        case .clear: 0
        case .partly: 0.08
        case .cloudy: 0.3
        case .fog: 0.55
        case .drizzle: 0.4
        case .rain: 0.5
        case .snow: 0.45
        case .thunder: 0.6
        }
    }

    /// How grey the weather makes the sky, 0 to 1.
    public static func greyness(_ weather: Weather?) -> Double {
        guard let weather else { return 0 }
        let grey = baseGreyness(sky(code: weather.code)) + (weather.cloudCover / 100) * 0.12
        return min(1, max(0, grey))
    }

    /// 0 none, 1 drizzle, 2 rain, 3 thunder, 4 snow.
    public static func precipitation(_ sky: SkyKind) -> Int {
        switch sky {
        case .drizzle: 1
        case .rain: 2
        case .thunder: 3
        case .snow: 4
        case .clear, .partly, .cloudy, .fog: 0
        }
    }

    public static func isWet(_ sky: SkyKind) -> Bool {
        precipitation(sky) != 0
    }

    /// The storm comes at 9 m/s and goes only under 8, so a wind that swings
    /// about 9 does not turn it on and off at every fetch.
    public static func storm(was: Bool, wind: Double) -> Bool {
        was ? wind >= 8 : wind >= 9
    }

    /// The latitude's Kp threshold for aurora overhead: 1 in Lapland, about 4
    /// around Stockholm, 7 in Skåne.
    public static func auroraThreshold(latitude: Double) -> Int {
        let raw = ((67 - abs(latitude)) / 2.5).rounded(.toNearestOrAwayFromZero) + 1
        return Int(min(9, max(1, raw)))
    }

    /// The aurora's strength before the night is counted (sky.ts:572-580
    /// multiplies it by nightness): 0 without a Kp, otherwise a third of the
    /// Kp over the threshold, dimmed by the clouds.
    public static func aurora(kp: Double?, latitude: Double, greyness: Double) -> Double {
        guard let kp else { return 0 }
        let over = kp - Double(auroraThreshold(latitude: latitude)) + 1
        return min(1, max(0, over / 3)) * (1 - greyness)
    }
}
