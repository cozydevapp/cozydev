import Foundation

/// What the keyless services say, as the scene needs it: the URLs asked, the
/// answers read, and what is kept of them. A port of the parsing in
/// solar-clawd's net.ts. Every parser takes whatever came over the network
/// and gives nil for anything it cannot use; none of them throws.
public enum WorldFeedParsing {
    public static let weatherInterval: TimeInterval = 15 * 60
    /// How long a satellite's elements are kept before they are asked for again.
    public static let satelliteInterval: TimeInterval = 86_400

    /// The place is rounded to 0.01° before it is put in any URL, so the
    /// request says no more than a town.
    public static func weatherURL(_ place: Place) -> URL {
        let latitude = (place.latitude * 100).rounded() / 100
        let longitude = (place.longitude * 100).rounded() / 100
        return URL(
            string:
                "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&current=temperature_2m,weather_code,cloud_cover,wind_speed_10m&wind_speed_unit=ms&timezone=auto"
        )!
    }

    public static let kpURL = URL(string: "https://services.swpc.noaa.gov/json/planetary_k_index_1m.json")!

    /// CelesTrak's elements for one satellite: the request names its catalog number and nothing else.
    public static func satelliteURL(_ satellite: Satellite) -> URL {
        URL(string: "https://celestrak.org/NORAD/elements/gp.php?CATNR=\(satellite.catalog)&FORMAT=json")!
    }

    public static func geocodeURL(city: String) -> URL {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "name", value: city),
        ]
        return components.url!
    }

    /// nil when any field is missing.
    public static func weather(from data: Data) -> Weather? {
        guard let current = (object(data) as? [String: Any])?["current"] as? [String: Any],
            let temperature = number(current["temperature_2m"]),
            let code = number(current["weather_code"]),
            let cloudCover = number(current["cloud_cover"]),
            let wind = number(current["wind_speed_10m"])
        else { return nil }
        guard code.rounded() == code, (0..<1000).contains(code), let intCode = Int(exactly: code)
        else { return nil }
        return Weather(temperature: temperature, code: intCode, cloudCover: cloudCover, wind: wind).held()
    }

    /// The largest estimated Kp of the last ten rows that have one, held to 0...9; nil when none of them has.
    public static func kp(from data: Data) -> Double? {
        guard let rows = object(data) as? [Any], !rows.isEmpty else { return nil }
        let recent = rows.suffix(10).compactMap { number(($0 as? [String: Any])?["estimated_kp"]) }
        return recent.max().map(heldKp)
    }

    /// Kp as the scale has it, 0...9.
    static func heldKp(_ kp: Double) -> Double {
        min(9, max(0, kp))
    }

    /// The satellite's elements from CelesTrak's OMM answer: nil unless the answer says it is that satellite's (its
    /// `NORAD_CAT_ID`) and the elements are within what an orbit can be.
    public static func elements(from data: Data, for satellite: Satellite) -> OrbitElements? {
        guard let first = (object(data) as? [Any])?.first as? [String: Any],
            number(first["NORAD_CAT_ID"]) == Double(satellite.catalog),
            let epochText = first["EPOCH"] as? String, let epoch = epoch(epochText),
            let meanMotion = number(first["MEAN_MOTION"]),
            let eccentricity = number(first["ECCENTRICITY"]),
            let inclination = number(first["INCLINATION"]),
            let node = number(first["RA_OF_ASC_NODE"]),
            let pericenter = number(first["ARG_OF_PERICENTER"]),
            let anomaly = number(first["MEAN_ANOMALY"]),
            let dot = number(first["MEAN_MOTION_DOT"])
        else { return nil }
        let elements = OrbitElements(
            epoch: epoch, meanMotion: meanMotion, eccentricity: eccentricity, inclination: inclination,
            raOfAscNode: node, argOfPericenter: pericenter, meanAnomaly: anomaly, meanMotionDot: dot)
        return elements.plausible ? elements : nil
    }

    /// The first geocoding hit. The name comes from the network and goes into
    /// the scene: made printable and cut to 40 characters.
    public static func place(from data: Data) -> Place? {
        guard let first = ((object(data) as? [String: Any])?["results"] as? [Any])?.first as? [String: Any],
            let name = first["name"] as? String,
            let latitude = number(first["latitude"]), let longitude = number(first["longitude"]),
            (-90...90).contains(latitude), (-180...180).contains(longitude)
        else { return nil }
        let printable = String(name.unicodeScalars.map { isPrintable($0) ? Character($0) : "?" }.prefix(40))
        return Place(name: printable, latitude: latitude, longitude: longitude)
    }

    /// Every usable answer of a geocoding search, in the service's order, as the City field offers them.
    public static func suggestions(from data: Data) -> [CitySuggestion] {
        guard let results = (object(data) as? [String: Any])?["results"] as? [Any] else { return [] }
        return results.compactMap { item -> CitySuggestion? in
            guard let result = item as? [String: Any], let name = result["name"] as? String,
                let latitude = number(result["latitude"]), let longitude = number(result["longitude"]),
                (-90...90).contains(latitude), (-180...180).contains(longitude)
            else { return nil }
            // Only a place people live in (GeoNames' PPL codes), not one that was, nor a mountain or a lake; an
            // answer with no code is kept.
            let code = result["feature_code"] as? String
            if let code, !code.hasPrefix("PPL") || ["PPLH", "PPLQ", "PPLW", "PPLCH", "PPLX"].contains(code) { return nil }
            let seat = code.map { $0.hasPrefix("PPLA") || $0 == "PPLC" || $0 == "PPLG" } ?? false
            let town = seat || (number(result["population"]) ?? 0) >= 1000
            return CitySuggestion(
                place: Place(name: printable(name), latitude: latitude, longitude: longitude),
                region: printable(result["admin1"] as? String ?? ""), country: printable(result["country"] as? String ?? ""),
                town: town)
        }
    }

    /// A name from the network as it may be shown: control characters made "?", and at most 40 characters.
    private static func printable(_ text: String) -> String {
        String(text.unicodeScalars.map { isPrintable($0) ? Character($0) : "?" }.prefix(40))
    }

    /// `COZYDEV_WEATHER` and `cozydev-theme shot --weather`: `<code>,<°C>,<wind>,<cover>`, each a finite number,
    /// as written. The tools refuse a value out of range; the app holds it when it applies it
    /// (`WorldInputs.overridden`).
    public static func weatherOverride(_ text: String) -> Weather? {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
            .map { Double($0.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil } }
        guard parts.count == 4, let code = parts[0], let temperature = parts[1], let wind = parts[2],
            let cover = parts[3], code.rounded() == code, (0..<1000).contains(code),
            let intCode = Int(exactly: code)
        else { return nil }
        return Weather(temperature: temperature, code: intCode, cloudCover: cover, wind: wind)
    }

    private static func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 32 && scalar.value != 127 && !(0x80...0x9F).contains(scalar.value)
    }

    private static func object(_ data: Data) -> Any? {
        try? JSONSerialization.jsonObject(with: data)
    }

    private static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        return double.isFinite ? double : nil
    }

    /// CelesTrak's EPOCH is UTC with no zone, and fractional seconds.
    private static func epoch(_ text: String) -> Date? {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = format.date(from: text + "Z") { return date }
        format.formatOptions = [.withInternetDateTime]
        return format.date(from: text + "Z")
    }
}

/// The last of each answer, kept on disk between launches.
public struct WorldCache: Equatable, Codable {
    public var weather: Weather?
    public var weatherAt: Date?
    public var kp: Double?
    public var iss: OrbitElements?
    public var issFetchedAt: Date?
    public var hubble: OrbitElements?
    public var hubbleFetchedAt: Date?
    public var tiangong: OrbitElements?
    public var tiangongFetchedAt: Date?
    public var lastRainAt: Date?

    public init() {}

    // Each satellite keeps a key of its own, the station's as an older launch wrote it, so an older cache reads with
    // the station and without the two others.

    /// The satellite's last elements kept.
    public func elements(for satellite: Satellite) -> OrbitElements? {
        switch satellite {
        case .iss: iss
        case .hubble: hubble
        case .tiangong: tiangong
        }
    }

    /// When the satellite's last elements were fetched.
    public func fetchedAt(_ satellite: Satellite) -> Date? {
        switch satellite {
        case .iss: issFetchedAt
        case .hubble: hubbleFetchedAt
        case .tiangong: tiangongFetchedAt
        }
    }

    /// Keeps the satellite's elements, fetched at `date`.
    public mutating func store(_ elements: OrbitElements, for satellite: Satellite, at date: Date) {
        switch satellite {
        case .iss: (iss, issFetchedAt) = (elements, date)
        case .hubble: (hubble, hubbleFetchedAt) = (elements, date)
        case .tiangong: (tiangong, tiangongFetchedAt) = (elements, date)
        }
    }

    /// The satellites to ask for at `date`: each without elements, and each whose elements were fetched
    /// `WorldFeedParsing.satelliteInterval` or longer ago.
    public func satellitesDue(at date: Date) -> [Satellite] {
        Satellite.allCases.filter { satellite in
            guard elements(for: satellite) != nil, let at = fetchedAt(satellite) else { return true }
            return date.timeIntervalSince(at) >= WorldFeedParsing.satelliteInterval
        }
    }

    /// Notes when it last rained, for the rainbow after.
    public mutating func store(weather: Weather, at date: Date) {
        self.weather = weather
        weatherAt = date
        if WeatherRules.isWet(WeatherRules.sky(code: weather.code)) { lastRainAt = date }
    }

    public func inputs(place: Place) -> WorldInputs {
        var inputs = WorldInputs()
        inputs.place = place
        // Held again as they are read back, for what an older launch kept unheld.
        inputs.weather = weather?.held()
        inputs.weatherAt = weatherAt
        inputs.kp = kp.map(WorldFeedParsing.heldKp)
        for satellite in Satellite.allCases {
            if let elements = elements(for: satellite) { inputs.satellites[satellite] = elements }
        }
        inputs.lastRainAt = lastRainAt
        return inputs
    }
}

/// Each satellite's elements asked for once a day.
public enum SatelliteFetch {
    /// Asks for each satellite the cache says is due (`WorldCache.satellitesDue`) and gives what each answer is, read
    /// by `WorldFeedParsing.elements(from:for:)`, or nil, on the fetch's own thread. Returns the satellites asked for.
    @discardableResult
    public static func fetchDue(
        _ cache: WorldCache, at date: Date, net: WorldFetch,
        url: @escaping @Sendable (Satellite) -> URL = { WorldFeedParsing.satelliteURL($0) },
        done: @escaping @Sendable (Satellite, OrbitElements?) -> Void
    ) -> [Satellite] {
        let due = cache.satellitesDue(at: date)
        for satellite in due {
            net.get(url(satellite)) { data in
                done(satellite, data.flatMap { WorldFeedParsing.elements(from: $0, for: satellite) })
            }
        }
        return due
    }
}
