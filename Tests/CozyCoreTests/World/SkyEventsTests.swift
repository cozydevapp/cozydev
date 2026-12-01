import Foundation
import Testing
@testable import CozyCore

private let stockholmPlace = Place(name: "Stockholm", latitude: 59.3293, longitude: 18.0686)

private var stockholm: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
    return calendar
}

private let calm = Weather(temperature: 12, code: 0, cloudCover: 5, wind: 3)

private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    Date(timeIntervalSince1970: Double(Int(Date.UTC(y, mo, d, h, mi))) / 1000)
}

extension Date {
    fileprivate static func UTC(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Int64 {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let date = calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
        return Int64(date.timeIntervalSince1970 * 1000)
    }
}

/// The context over Stockholm, as test-kit.tsx's contextFor makes it.
private func context(_ date: Date, _ weather: Weather = calm) -> EventContext {
    EventContext(
        sunElevation: Astro.sun(at: date, place: stockholmPlace).elevation,
        sky: WeatherRules.sky(code: weather.code), greyness: WeatherRules.greyness(weather),
        wind: weather.wind, month: stockholm.component(.month, from: date))
}

/// Distinct starts of one kind over some days, looked at every 30 s.
private func count(_ kind: String, from: Date, days: Int, weather: Weather = calm) -> Int {
    var starts = Set<Int64>()
    var t = from
    let end = from.addingTimeInterval(Double(days) * 86400)
    while t < end {
        for event in SkyEvents.active(SkyEvents.engine, at: t, context: context(t, weather))
        where event.kind == kind {
            starts.insert(Int64((t.timeIntervalSince1970 - event.age).rounded()))
        }
        t.addTimeInterval(30)
    }
    return starts.count
}

@Suite struct SkyEventsTests {
    /// Lighthouse's baked doc, from this file's place in the repository.
    private static let lighthouse = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Themes/lighthouse/lighthouse.scene.json")

    /// sky.test.tsx:436-458's procedure, 2026-10-20 plus 14 days every 60 s
    /// under three weathers (the calm default, {8, 61, 90, 4}, {10, 2, 40, 8}),
    /// a line `kind@startMs;` per event and a newline per moment, FNV-1a over
    /// all of it, over the engine's eight schedules and then Lighthouse's dolphin and
    /// pink dolphin as its baked doc schedules them. sky.test.tsx pins
    /// 61c0e64b over the same, with the Swedish days and the rainbow that
    /// eventsAt adds: none falls in the fortnight (no festive day, and
    /// contextFor has had no rain), so the whole digest is this one. Derived
    /// again with node 24 from copies of events.ts, astro.ts and paint.ts in a
    /// scratch folder, eventsAt over [...EVENTS, ...specsOf(FYR)] as the test
    /// calls it: 61c0e64b, 2463 events (dolphin 474 and pinkDolphin 24 among
    /// them). The engine's alone give d5882be9, 1965 events (birds 340, plane
    /// 456, balloon 168, constellation 60, leaves 360, kite 581).
    @Test func eventsGolden() throws {
        let doc = try SceneDocReader.read(Data(contentsOf: Self.lighthouse)).get()
        let dolphins = doc.schedules.filter { ["dolphin", "pinkDolphin"].contains($0.kind) }
        #expect(dolphins.map(\.kind) == ["dolphin", "pinkDolphin"])
        let weathers = [
            calm, Weather(temperature: 8, code: 61, cloudCover: 90, wind: 4),
            Weather(temperature: 10, code: 2, cloudCover: 40, wind: 8),
        ]
        let from = utc(2026, 10, 20)
        var whole: UInt32 = 0x811c_9dc5, engine: UInt32 = 0x811c_9dc5
        func add(_ text: String, to digest: inout UInt32) {
            for unit in text.utf16 { digest = (digest ^ UInt32(unit)) &* 0x0100_0193 }
        }
        var events = 0, engineEvents = 0
        for weather in weathers {
            for minute in 0..<(14 * 24 * 60) {
                let t = from.addingTimeInterval(Double(minute) * 60)
                let ms = Int64((t.timeIntervalSince1970 * 1000).rounded())
                for event in SkyEvents.active(SkyEvents.engine + dolphins, at: t, context: context(t, weather)) {
                    let line = "\(event.kind)@\(ms - Int64((event.age * 1000).rounded()));"
                    add(line, to: &whole)
                    events += 1
                    guard !dolphins.contains(where: { $0.kind == event.kind }) else { continue }
                    add(line, to: &engine)
                    engineEvents += 1
                }
                add("\n", to: &whole)
                add("\n", to: &engine)
            }
        }
        #expect(engineEvents == 1965)
        #expect(String(engine, radix: 16) == "d5882be9")
        #expect(events == 2463)
        #expect(String(whole, radix: 16) == "61c0e64b")
    }

    @Test func balloonAndPlaneRates() {
        let july = utc(2026, 7, 1)
        let windy = Weather(temperature: 20, code: 0, cloudCover: 5, wind: 14)
        #expect(count("balloon", from: july, days: 10, weather: windy) == 0)
        let balloons = count("balloon", from: july, days: 10)
        #expect(balloons > 30 && balloons < 70)
        let planes = count("plane", from: july, days: 10)
        #expect(planes > 120 && planes < 200)
    }

    @Test func cometsIn2026() {
        let weather = Weather(temperature: 0, code: 0, cloudCover: 0, wind: 2)
        // Every 30 s for a year is slow; a comet lasts three days, so look every 10 min.
        var starts = Set<Int64>()
        var t = utc(2026, 1, 1)
        let end = utc(2027, 1, 1)
        while t < end {
            for event in SkyEvents.active(SkyEvents.engine, at: t, context: context(t, weather))
            where event.kind == "comet" {
                starts.insert(Int64((t.timeIntervalSince1970 - event.age) / 60))
            }
            t.addTimeInterval(600)
        }
        #expect(starts.count > 2 && starts.count < 9)
    }

    @Test func shootingStarRates() {
        func rate(_ date: Date, grey: Double) -> Double {
            var c = context(date)
            c.greyness = grey
            return SkyEvents.shootingRate(at: date, context: c, calendar: stockholm)
        }
        let night = utc(2026, 10, 25, 22)
        #expect(rate(night, grey: 0.2) == 2)
        #expect(rate(utc(2026, 8, 12, 22), grey: 0.2) == 10)
        #expect(rate(utc(2026, 12, 13, 22), grey: 0.2) == 10)
        #expect(rate(utc(2026, 7, 4, 11), grey: 0.2) == 0)
        #expect(rate(night, grey: 0.5) == 0)
    }

    @Test func shootingStarSlots() {
        #expect(SkyEvents.shootingStar(at: utc(2026, 10, 25, 22), rate: 0) == nil)
        // At 10 an hour a slot is 360 s; one star of 0.9 s in each, seen at most
        // 0.9 s in 360.
        var seen = 0
        var t = utc(2026, 10, 25, 22)
        for _ in 0..<3600 {
            if let star = SkyEvents.shootingStar(at: t, rate: 10) {
                #expect(star.length == 0.9 && star.age < 0.9)
                seen += 1
            }
            t.addTimeInterval(1)
        }
        #expect(seen == 10)
    }

    @Test func rainbowRules() {
        let afternoon = utc(2026, 7, 4, 13)
        let sunny = Weather(temperature: 18, code: 1, cloudCover: 30, wind: 3)
        var c = context(afternoon, sunny)
        c.sunElevation = 20
        #expect(SkyEvents.rainbow(lastRainAt: afternoon.addingTimeInterval(-20 * 60), at: afternoon, context: c))
        #expect(!SkyEvents.rainbow(lastRainAt: afternoon.addingTimeInterval(-40 * 60), at: afternoon, context: c))
        #expect(!SkyEvents.rainbow(lastRainAt: nil, at: afternoon, context: c))
        c.sunElevation = 45
        #expect(!SkyEvents.rainbow(lastRainAt: afternoon.addingTimeInterval(-20 * 60), at: afternoon, context: c))
        c.sunElevation = 20
        c.sky = .rain
        #expect(!SkyEvents.rainbow(lastRainAt: afternoon, at: afternoon, context: c))
    }

    /// Slots count from the epoch in UTC: the clock change on 2027-03-28
    /// (01:00 UTC) moves no event's start. Starts in the hours around it are
    /// the same whichever calendar the context's month comes from.
    @Test func slotsAreUTC() {
        let schedule = [SlotSchedule(
            kind: "x", salt: 2, slotSeconds: 3600, chance: 1, seconds: 120, when: EventCondition())]
        let c = EventContext(sunElevation: 0, sky: .clear, greyness: 0, wind: 0, month: 3)
        var starts: [Int64] = []
        var t = utc(2027, 3, 27, 12)
        while t < utc(2027, 3, 28, 12) {
            if let event = SkyEvents.active(schedule, at: t, context: c).first {
                starts.append(Int64(t.timeIntervalSince1970 - event.age))
            }
            t.addTimeInterval(30)
        }
        let distinct = Set(starts).sorted()
        #expect(distinct.count == 24)
        #expect(zip(distinct, distinct.dropFirst()).allSatisfy { $1 - $0 >= 120 && $1 - $0 <= 7080 })
        let hours = distinct.map { $0 / 3600 }
        #expect(hours == Array(hours[0]...(hours[0] + 23)))
    }

    /// An event carries its slot's number, so scripts that share its schedule can take turns by it.
    @Test func anEventCarriesItsSlotsNumber() {
        let schedule = [SlotSchedule(
            kind: "gust", salt: 3, slotSeconds: 15, chance: 1, seconds: 15, when: EventCondition())]
        let c = EventContext(sunElevation: 0, sky: .clear, greyness: 0, wind: 0, month: 3)
        let event = SkyEvents.active(schedule, at: Date(timeIntervalSince1970: 47), context: c).first
        #expect(event?.slot == 3)
    }

    @Test func livelinessSumsShares() {
        let one = SlotSchedule(kind: "a", salt: 0, slotSeconds: 100, chance: 0.5, seconds: 10, when: EventCondition())
        #expect(SkyEvents.liveliness([one, one]) == 0.1)
    }
}
