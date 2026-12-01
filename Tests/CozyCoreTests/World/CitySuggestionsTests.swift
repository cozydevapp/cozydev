import Foundation
import Testing
@testable import CozyCore

struct CitySuggestionsTests {
    let kiruna = CitySuggestion(place: Place(name: "Kiruna", latitude: 67.86, longitude: 20.23), region: "Norrbotten", country: "Sweden", town: true)
    let kirov = CitySuggestion(place: Place(name: "Kirov", latitude: 58.6, longitude: 49.66), region: "Kirov", country: "Russia", town: true)
    let kirkenes = CitySuggestion(place: Place(name: "Kirkenes", latitude: 69.73, longitude: 30.05), region: "Finnmark", country: "Norway", town: true)

    @Test func theNearestOfTheSameLettersComesFirst() {
        // The service orders by size; two cities that start alike should show the nearest on top.
        let stockholm = Place(name: "Stockholm", latitude: 59.33, longitude: 18.07)
        let moscow = Place(name: "Moscow", latitude: 55.75, longitude: 37.62)
        #expect(CitySuggestions.ranked([kirov, kirkenes, kiruna], near: stockholm) == [kiruna, kirkenes, kirov])
        #expect(CitySuggestions.ranked([kiruna, kirkenes, kirov], near: moscow).first == kirov)
        // Across the date line the short way round counts.
        let fiji = Place(name: "Suva", latitude: -18.14, longitude: 178.44)
        let near = CitySuggestion(place: Place(name: "A", latitude: -18, longitude: -179.9), town: true)
        let far = CitySuggestion(place: Place(name: "B", latitude: -18, longitude: 170), town: true)
        #expect(CitySuggestions.ranked([far, near], near: fiji) == [near, far])
    }

    @Test func aTownComesBeforeAHamletNearerByAndTheListIsShort() {
        // What the country's own search gave for "Kir": a village nearer Stockholm than Kiruna, of no size.
        let stockholm = Place(name: "Stockholm", latitude: 59.33, longitude: 18.07)
        let hamlet = CitySuggestion(place: Place(name: "Kirakkaniemi", latitude: 66.0, longitude: 23.0))
        #expect(CitySuggestions.ranked([hamlet, kirov, kiruna], near: stockholm) == [kiruna, kirov, hamlet])
        let many = (0..<20).map { CitySuggestion(place: Place(name: "T\($0)", latitude: Double($0), longitude: 0), town: true) }
        #expect(CitySuggestions.ranked(many, near: stockholm).count == CitySuggestions.shown)
        // The same place from both searches is offered once.
        #expect(CitySuggestions.ranked([kiruna, kiruna, kirov], near: stockholm) == [kiruna, kirov])
    }

    @Test func nothingIsAskedForUntilThreeLettersAreTyped() throws {
        for short in ["", "Ki", "  Ki  ", "K i"] { #expect(CitySuggestions.urls(for: short, country: "SE").isEmpty, "\(short)") }
        let urls = CitySuggestions.urls(for: " Kir ", country: "SE")
        let items = urls.map { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems ?? [] }
        #expect(items.count == 2 && items.allSatisfy { $0.contains(URLQueryItem(name: "name", value: "Kir")) })
        // The country's own towns are asked for too: the world's ten largest "Kir" hold no Kiruna.
        #expect(items.first?.contains(URLQueryItem(name: "countryCode", value: "SE")) == true)
        #expect(items.count == 2 && items.last?.contains { $0.name == "countryCode" } == false)
        #expect(CitySuggestions.urls(for: "Kir", country: nil).count == 1)
        #expect(CitySuggestions.urls(for: "Kir", country: "S&E").count == 1)
        // A '+' typed is a '+' to the server, not a space.
        #expect(CitySuggestions.urls(for: "Kir+a", country: nil).first?.absoluteString.contains("Kir%2Ba") == true)
    }

    @Test func everyUsableAnswerIsOfferedWithWhereItIs() {
        let json = """
            {"results":[
              {"name":"Kiruna","latitude":67.86,"longitude":20.23,"admin1":"Norrbotten","country":"Sweden","feature_code":"PPLA2","population":17037},
              {"name":"Kirkatjåkkå","latitude":67.9,"longitude":19.9,"feature_code":"MT"},
              {"name":"Kirnujärvi","latitude":66.5,"longitude":23.4,"feature_code":"PPL"},
              {"name":"Nowhere","latitude":95,"longitude":20},
              {"name":"Kirov","latitude":58.6,"longitude":49.66,"country":"Russia"},
              {"latitude":1,"longitude":2},
              {"name":"Kir\\u0007kenes","latitude":69.73,"longitude":30.05,"admin1":"Finn\\u0007mark","country":"Norway"}
            ]}
            """
        let found = WorldFeedParsing.suggestions(from: Data(json.utf8))
        // A mountain is no place to live; a village is, but no town.
        #expect(found.map(\.place.name) == ["Kiruna", "Kirnujärvi", "Kirov", "Kir?kenes"])
        #expect(found.map(\.town) == [true, false, false, false])
        #expect(found.first?.line == "Kiruna, Norrbotten, Sweden")
        #expect(found[2].line == "Kirov, Russia")
        #expect(found[3].region == "Finn?mark")
        #expect(WorldFeedParsing.suggestions(from: Data("not json".utf8)).isEmpty)
        #expect(WorldFeedParsing.suggestions(from: Data("{}".utf8)).isEmpty)
    }
}
