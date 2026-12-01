import Foundation

/// A city the settings window offers while a name is typed: the place, and the region and country that tell two of
/// the same name apart.
public struct CitySuggestion: Equatable, Sendable, Identifiable {
    public var place: Place
    public var region: String
    public var country: String
    /// A town of some size (a thousand people, or a seat of its region or country), which comes before a hamlet.
    public var town: Bool

    public init(place: Place, region: String = "", country: String = "", town: Bool = false) {
        self.place = place
        self.region = region
        self.country = country
        self.town = town
    }

    public var id: String { "\(place.name)|\(place.latitude)|\(place.longitude)" }

    /// "Kiruna, Norrbotten, Sweden", leaving out what the service did not give.
    public var line: String { [place.name, region, country].filter { !$0.isEmpty }.joined(separator: ", ") }
}

/// What the City field asks the geocoding service while a name is typed, and in what order it shows the answers.
public enum CitySuggestions {
    /// How many the field shows at most.
    public static let shown = 6

    /// The searches for what is typed: the country's own towns, then the world's; none while it is too short to
    /// say much (fewer than three letters).
    public static func urls(for typed: String, country: String?) -> [URL] {
        let name = typed.trimmingCharacters(in: .whitespaces)
        guard name.filter({ !$0.isWhitespace }).count >= 3 else { return [] }
        func search(_ country: String?) -> URL? {
            var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
            components.queryItems = [
                URLQueryItem(name: "count", value: "10"),
                URLQueryItem(name: "language", value: "en"),
                URLQueryItem(name: "format", value: "json"),
                URLQueryItem(name: "name", value: name),
            ] + (country.map { [URLQueryItem(name: "countryCode", value: $0)] } ?? [])
            // A '+' left as it is would be read as a space by the server.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            return components.url
        }
        let own = country.flatMap { $0.count == 2 && $0.allSatisfy { $0.isASCII && $0.isLetter } ? $0 : nil }
        return [own.flatMap(search), search(nil)].compactMap { $0 }
    }

    /// Towns before hamlets, and within each the nearest first; the same place once; at most `shown`.
    public static func ranked(_ suggestions: [CitySuggestion], near here: Place) -> [CitySuggestion] {
        var seen = Set<String>()
        let once = suggestions.filter { seen.insert($0.id).inserted }
        return once.enumerated()
            .sorted { a, b in
                if a.element.town != b.element.town { return a.element.town }
                let da = distance(here, a.element.place), db = distance(here, b.element.place)
                return da == db ? a.offset < b.offset : da < db
            }
            .prefix(shown)
            .map(\.element)
    }

    /// The great-circle angle between two places, which orders them as kilometres would.
    static func distance(_ a: Place, _ b: Place) -> Double {
        let rad = Double.pi / 180
        let dLat = (b.latitude - a.latitude) * rad, dLon = (b.longitude - a.longitude) * rad
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(a.latitude * rad) * cos(b.latitude * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * asin(min(1, sqrt(h)))
    }
}
