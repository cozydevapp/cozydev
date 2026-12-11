import Testing
@testable import CozyCore

@Suite struct GlyphInksTests {
    let inks = GlyphInks(stops: [
        .init(elevation: -10, side: .both, colours: [RGB(r: 0, g: 0, b: 0)]),
        .init(elevation: 0, side: .rising, colours: [RGB(r: 200, g: 100, b: 0)]),
        .init(elevation: 0, side: .setting, colours: [RGB(r: 0, g: 100, b: 200)]),
        .init(elevation: 30, side: .both, colours: [RGB(r: 255, g: 255, b: 255)])])

    @Test func aStopForTheSettingSunIsNotUsedInTheMorning() {
        #expect(inks.colours(elevation: 0, rising: true) == [RGB(r: 200, g: 100, b: 0)])
        #expect(inks.colours(elevation: 0, rising: false) == [RGB(r: 0, g: 100, b: 200)])
    }

    @Test func betweenTwoStopsTheInkIsBetweenThem() {
        #expect(inks.colours(elevation: -5, rising: true) == [RGB(r: 100, g: 50, b: 0)])
    }

    @Test func belowTheLowestStopTheInkIsTheLowestStops() {
        #expect(inks.colours(elevation: -40, rising: false) == [RGB(r: 0, g: 0, b: 0)])
    }
}
