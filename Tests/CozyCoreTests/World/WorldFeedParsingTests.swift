import Foundation
import Testing
@testable import CozyCore

// The fixtures are real answers, saved once with curl:
//   open-meteo.json    curl 'https://api.open-meteo.com/v1/forecast?latitude=59.33&longitude=18.07&current=temperature_2m,weather_code,cloud_cover,wind_speed_10m&wind_speed_unit=ms&timezone=auto'
//   noaa-kp.json       curl 'https://services.swpc.noaa.gov/json/planetary_k_index_1m.json'
//   celestrak-iss.json curl 'https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=json'
//   geocoding.json     curl 'https://geocoding-api.open-meteo.com/v1/search?count=1&language=en&format=json&name=Stockholm'

private func fixture(_ name: String) -> Data {
    let url = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/\(name)")
    return try! Data(contentsOf: url)
}

@Suite struct WorldFeedParsingTests {
    @Test func weatherURLRoundsThePlace() {
        let url = WorldFeedParsing.weatherURL(Place(name: "Stockholm", latitude: 59.32931, longitude: 18.06858))
            .absoluteString
        #expect(url.contains("latitude=59.33&longitude=18.07"))
        #expect(url.contains("current=temperature_2m,weather_code,cloud_cover,wind_speed_10m"))
        #expect(url.contains("wind_speed_unit=ms"))
        #expect(url.contains("timezone=auto"))
    }

    @Test func parsesOpenMeteo() {
        let weather = WorldFeedParsing.weather(from: fixture("open-meteo.json"))
        #expect(weather == Weather(temperature: 6.0, code: 0, cloudCover: 0, wind: 4.3))
    }

    @Test func missingFieldIsNil() {
        let text = String(decoding: fixture("open-meteo.json"), as: UTF8.self)
            .replacingOccurrences(of: "\"wind_speed_10m\":4.30", with: "\"x\":1")
        #expect(WorldFeedParsing.weather(from: Data(text.utf8)) == nil)
    }

    @Test func hostileWeatherCodeIsNil() {
        for code in ["1e300", "-1", "2.5"] {
            let json =
                "{\"current\":{\"temperature_2m\":1,\"weather_code\":\(code),\"cloud_cover\":1,\"wind_speed_10m\":1}}"
            #expect(WorldFeedParsing.weather(from: Data(json.utf8)) == nil)
        }
        #expect(WorldFeedParsing.weatherOverride("1e300,8,12,1") == nil)
    }

    /// Values out of what the weather can be are held at its edges before they reach the shaders or `world.json`:
    /// wind 0...60 m/s, cloud cover 0...100 %, temperature −90...60 °C.
    @Test func weatherIsHeldToWhatTheWeatherCanBe() {
        let wild =
            #"{"current":{"temperature_2m":-500,"weather_code":3,"cloud_cover":1e9,"wind_speed_10m":1e9}}"#
        #expect(
            WorldFeedParsing.weather(from: Data(wild.utf8))
                == Weather(temperature: -90, code: 3, cloudCover: 100, wind: 60))
        let below = #"{"current":{"temperature_2m":99,"weather_code":3,"cloud_cover":-4,"wind_speed_10m":-2}}"#
        #expect(
            WorldFeedParsing.weather(from: Data(below.utf8))
                == Weather(temperature: 60, code: 3, cloudCover: 0, wind: 0))
        // An override is read as written, so `shot --weather` can refuse what is out of range, and held as the app
        // applies it; one that is not a number at all is no override.
        let wildOverride = WorldFeedParsing.weatherOverride("95,1e6,-3,400")
        #expect(wildOverride == Weather(temperature: 1e6, code: 95, cloudCover: 400, wind: -3))
        let applied = WorldInputs().overridden(weather: wildOverride, kp: 50, freshAt: Date(timeIntervalSince1970: 0))
        #expect(applied.weather == Weather(temperature: 60, code: 95, cloudCover: 100, wind: 0))
        #expect(applied.kp == 9)
        #expect(WorldInputs().overridden(weather: nil, kp: .nan, freshAt: Date()).kp == nil)
        for text in ["61,8,nan,90", "61,inf,4,90", "61,8,4,-inf"] {
            #expect(WorldFeedParsing.weatherOverride(text) == nil, "\(text)")
        }
        // What an older launch kept is held the same way as it is read back.
        var cache = WorldCache()
        cache.weather = Weather(temperature: 8, code: 61, cloudCover: 1e9, wind: 1e9)
        cache.kp = 1e9
        let inputs = cache.inputs(place: Astro.stockholm)
        #expect(inputs.weather == Weather(temperature: 8, code: 61, cloudCover: 100, wind: 60))
        #expect(inputs.kp == 9)
    }

    /// A Kp row with no estimate is no reading: it is skipped, not counted as 0, and Kp is held to 0...9.
    @Test func kpSkipsRowsWithNoValue() {
        let rows = #"[{"estimated_kp":2.33},{"time_tag":"x"},{"estimated_kp":null},{"time_tag":"y"}]"#
        #expect(WorldFeedParsing.kp(from: Data(rows.utf8)) == 2.33)
        #expect(WorldFeedParsing.kp(from: Data(#"[{"time_tag":"x"},{"estimated_kp":"5"}]"#.utf8)) == nil)
        #expect(WorldFeedParsing.kp(from: Data(#"[{"estimated_kp":1e9}]"#.utf8)) == 9)
        #expect(WorldFeedParsing.kp(from: Data(#"[{"estimated_kp":-3}]"#.utf8)) == 0)
    }

    @Test func garbageIsNil() {
        let big = Data(repeating: UInt8(ascii: "a"), count: 10_000_000)
        for data in [Data(), Data("{".utf8), Data("[]".utf8), big] {
            #expect(WorldFeedParsing.weather(from: data) == nil)
            #expect(WorldFeedParsing.kp(from: data) == nil)
            #expect(WorldFeedParsing.iss(from: data) == nil)
            #expect(WorldFeedParsing.place(from: data) == nil)
        }
    }

    @Test func kpIsMaxOfLastTen() {
        var rows = (0..<12).map { _ in "{\"estimated_kp\":0.33}" }
        rows[0] = "{\"estimated_kp\":9.0}"  // older than the last ten
        rows[5] = "{\"estimated_kp\":4.67}"
        let kp = WorldFeedParsing.kp(from: Data("[\(rows.joined(separator: ","))]".utf8))
        #expect(kp == 4.67)
        #expect(WorldFeedParsing.kp(from: fixture("noaa-kp.json")) == 1.0)
    }

    @Test func parsesCelesTrak() {
        let elements = WorldFeedParsing.iss(from: fixture("celestrak-iss.json"))
        let epoch = ISO8601DateFormatter().date(from: "2026-11-04T08:52:07Z")!.timeIntervalSince1970 + 0.404096
        #expect(abs(elements!.epoch.timeIntervalSince1970 - epoch) < 0.01)
        #expect(elements?.meanMotion == 15.49173979)
        #expect(elements?.eccentricity == 0.0007186)
        #expect(elements?.inclination == 51.6329)
        #expect(elements?.raOfAscNode == 326.3987)
        #expect(elements?.argOfPericenter == 346.7494)
        #expect(elements?.meanAnomaly == 13.3304)
        #expect(elements?.meanMotionDot == 5.228e-5)
    }

    @Test func parsesGeocoding() {
        let place = WorldFeedParsing.place(from: fixture("geocoding.json"))
        #expect(place == Place(name: "Stockholm", latitude: 59.32938, longitude: 18.06871))
    }

    @Test func cacheKeepsLastRain() {
        var cache = WorldCache()
        let rain = Weather(temperature: 8, code: 61, cloudCover: 100, wind: 3)
        let clear = Weather(temperature: 9, code: 0, cloudCover: 0, wind: 3)
        let first = Date(timeIntervalSince1970: 1_000_000)
        let later = first.addingTimeInterval(900)
        cache.store(weather: rain, at: first)
        #expect(cache.lastRainAt == first)
        cache.store(weather: clear, at: later)
        #expect(cache.lastRainAt == first)
        #expect(cache.weather == clear)
        #expect(cache.weatherAt == later)
        #expect(cache.inputs(place: Astro.stockholm).lastRainAt == first)
    }

    @Test func cityNameIsCut() {
        let json =
            "{\"results\":[{\"name\":\"\(String(repeating: "a", count: 20))\\u0007\(String(repeating: "b", count: 39))\",\"latitude\":1,\"longitude\":2}]}"
        let place = WorldFeedParsing.place(from: Data(json.utf8))
        #expect(place?.name.count == 40)
        #expect(place?.name.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 } == true)
    }

    @Test func weatherOverrideParses() {
        #expect(
            WorldFeedParsing.weatherOverride("61,8,12.5,100")
                == Weather(temperature: 8, code: 61, cloudCover: 100, wind: 12.5))
        #expect(WorldFeedParsing.weatherOverride("61,8,12") == nil)
        #expect(WorldFeedParsing.weatherOverride("x,8,12,1") == nil)
    }
}
