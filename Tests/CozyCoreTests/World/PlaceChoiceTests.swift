import Testing

@testable import CozyCore

@Test func theWindowsCityWinsThenTheLocatedPlaceThenTheZones() {
    let uppsala = Place(name: "Uppsala", latitude: 59.86, longitude: 17.64)
    let here = Place(name: "", latitude: 57.7, longitude: 12.0)
    let zone = Place(name: "Stockholm", latitude: 59.33, longitude: 18.05)
    #expect(PlaceChoice.choose(city: uppsala, located: here, zone: zone) == PlaceChoice(place: uppsala, source: .city))
    #expect(PlaceChoice.choose(city: nil, located: here, zone: zone).source == .location)
    #expect(PlaceChoice.choose(city: nil, located: nil, zone: zone) == PlaceChoice(place: zone, source: .zone))
    #expect(PlaceChoice.choose(city: nil, located: nil, zone: nil) == PlaceChoice(place: Astro.stockholm, source: .fallback))
}

@Test func thePaneSaysWhereThePlaceCameFrom() {
    let zone = Place(name: "Stockholm", latitude: 59.33, longitude: 18.05)
    #expect(PlaceChoice(place: zone, source: .zone).line == "Using Stockholm, from your time zone")
    #expect(PlaceChoice(place: Place(name: "Uppsala", latitude: 59.86, longitude: 17.64), source: .city).line == "Using Uppsala")
    #expect(PlaceChoice(place: Place(name: "", latitude: 57.7, longitude: 12), source: .location).line == "Using your location")
}

@Test func aLocatedPlaceIsKeptToAboutTenKilometres() {
    let coarse = Place(name: "", latitude: 59.329323, longitude: 18.068581).coarse
    #expect(abs(coarse.latitude - 59.3) < 1e-9 && abs(coarse.longitude - 18.1) < 1e-9)
}
