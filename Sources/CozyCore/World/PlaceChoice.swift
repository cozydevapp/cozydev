import Foundation

/// Where the scene's place came from.
public enum PlaceSource: String, Equatable, Sendable { case city, location, zone, fallback }

/// The place the scene is seen from, and why.
public struct PlaceChoice: Equatable, Sendable {
    public var place: Place
    public var source: PlaceSource

    public init(place: Place, source: PlaceSource) {
        self.place = place
        self.source = source
    }

    /// A city set in the window wins; else the located place; else the time zone's city; else Stockholm.
    public static func choose(city: Place?, located: Place?, zone: Place?) -> PlaceChoice {
        if let city { return PlaceChoice(place: city, source: .city) }
        if let located { return PlaceChoice(place: located, source: .location) }
        if let zone { return PlaceChoice(place: zone, source: .zone) }
        return PlaceChoice(place: Astro.stockholm, source: .fallback)
    }

    /// "Using Uppsala", "Using your location", "Using Stockholm, from your time zone", "Using Stockholm".
    public var line: String {
        switch source {
        case .city: return String(localized: "Using \(place.name)")
        case .location: return String(localized: "Using your location")
        case .zone: return String(localized: "Using \(place.name), from your time zone")
        case .fallback: return String(localized: "Using \(place.name)")
        }
    }
}

extension Place {
    /// To one decimal of a degree, about ten kilometres: what is kept and sent of a located place.
    public var coarse: Place {
        Place(name: name, latitude: (latitude * 10).rounded() / 10, longitude: (longitude * 10).rounded() / 10)
    }
}
