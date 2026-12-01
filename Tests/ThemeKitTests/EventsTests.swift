import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// `events`: when a theme's schedules show, as the scene itself shows them.
@Suite struct EventsTests {
    /// Sea Railway's committed scene file, read and never baked: no fixture has a schedule of its own.
    static let seaRailway = repo.appendingPathComponent("Themes/sea-railway/sea-railway.scene.json")

    /// The first train `events` lists is up in the scene a second after the listed start and a second before the
    /// listed end, and not two seconds either side of them: the timetable is the engine's to the second, not a copy of
    /// its arithmetic that could drift from it, nor a time some way into the showing.
    @Test func aListedShowingIsOneTheSceneShows() throws {
        let output = try Studio.events(theme: Self.seaRailway, at: "2026-10-26T13:00", days: 1)
        struct Line: Decodable { var start: String, end: String }
        struct Schedule: Decodable { var kind: String, showings: [Line] }
        struct Report: Decodable { var schedules: [Schedule] }
        let report = try JSONDecoder().decode(Report.self, from: Data(output.json.utf8))
        let train = try #require(report.schedules.first { $0.kind == "train" }?.showings.first)
        let zone = ShotOptions.stockholmZone
        func moment(_ listed: String, plus seconds: Double) throws -> Moment {
            let date = try #require(ShotOptions.date(listed, in: zone)).addingTimeInterval(seconds)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = zone
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            return try recipe(#""at": "\#(formatter.string(from: date))", "expect": [{"at": 0, "holds": ["event:train"]}]"#)
        }
        try Shot.withRenderer { renderer in
            for (listed, plus, up) in [(train.start, -2.0, false), (train.start, 1, true), (train.end, -1, true), (train.end, 2, false)] {
                let judged = try Expectations.check(try moment(listed, plus: plus), file: Self.seaRailway, renderer: renderer)
                #expect(judged.results.map(\.holds) == [up], "\(listed) \(plus) s: \(judged.results.map(\.detail))")
            }
        }
    }

    /// Sea Railway's scene with its schedules replaced by `schedules`, written where `events` can read it as a scene file.
    static func scene(schedules: String) throws -> URL {
        var doc = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: seaRailway)) as? [String: Any])
        // The scene's greeting starts from the train and is held to its event's length: make it a short one.
        var scripts = try #require(doc["scripts"] as? [String: [String: Any]])
        scripts["greet"]?["steps"] = [["seconds": 5, "place": "wave", "pose": "wave", "facingRight": true]]
        doc["scripts"] = scripts
        doc["schedules"] = try JSONSerialization.jsonObject(with: Data(schedules.utf8))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("events-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("x.scene.json")
        try JSONSerialization.data(withJSONObject: doc).write(to: file)
        return file
    }

    struct Line: Decodable { var start: String, end: String, sun: Double, comes: Bool, crosses: String?, joins: String?, reason: String? }
    struct Schedule: Decodable { var kind: String, showings: [Line] }
    struct Report: Decodable { var schedules: [Schedule] }
    static func report(_ file: URL, at: String = "2026-10-26T15:00", days: Int = 1) throws -> (StudioOutput, [Line]) {
        let output = try Studio.events(theme: file, at: at, days: days)
        let report = try JSONDecoder().decode(Report.self, from: Data(output.json.utf8))
        return (output, report.schedules.flatMap(\.showings))
    }

    static let dusk = #"[{"kind": "train", "salt": 3, "slotSeconds": 600, "chance": 1, "seconds": 40, "when": {"elevationAbove": -6}}]"#

    /// A turtle listed after dusk under `elevationAbove -6` was listed at -7.5 degrees with no word that it would not
    /// show (friction list, Lagoon task 11): now it is set apart, with the sun's height and the bound it misses.
    @Test func aShowingUnderASunThatDoesNotHoldIsNotListedAsComing() throws {
        let (output, lines) = try Self.report(Self.scene(schedules: Self.dusk))
        let apart = lines.filter { !$0.comes }
        #expect(!apart.isEmpty && lines.contains { $0.comes })
        for line in apart {
            #expect(line.sun <= -6, "\(line.start) sun \(line.sun)")
            let reason = try #require(line.reason)
            #expect(reason.hasSuffix("under elevationAbove -6") && reason.hasPrefix("the sun is at "), "\(reason)")
            // Two decimals, as written.
            #expect(reason.range(of: #"^the sun is at \u{2212}\d+\.\d\d°, "#, options: .regularExpression) != nil, "\(reason)")
        }
        #expect(lines.filter(\.comes).allSatisfy { $0.sun > -6 })
        let text = output.text
        let heading = try #require(text.range(of: "train, not under this sun:"))
        let comingPart = text[..<heading.lowerBound]
        #expect(!comingPart.contains("the sun is at"))
    }

    /// A showing that begins under the sun and has it leave while it shows is dropped by the engine at that moment
    /// (`SkyEvents.active` asks the sun at every moment), so its line says the clock time of the crossing, and the
    /// engine, asked a second either side of that time with the real sun, has it up and then not.
    @Test func aShowingTheSunLeavesSaysWhen() throws {
        let long = #"[{"kind": "train", "salt": 3, "slotSeconds": 9000, "chance": 1, "seconds": 600, "when": {"elevationAbove": -6}}]"#
        let file = try Self.scene(schedules: long)
        let doc = try Shot.doc(file)
        let schedule = try #require(doc.schedules.first)
        let stockholm = Place(name: "Stockholm", latitude: 59.33, longitude: 18.07)
        let from = try #require(ShotOptions.date("2026-10-26T15:00", in: ShotOptions.stockholmZone))
        let showings = try #require(try Events.showings(of: schedule, from: from, days: 14, calendar: Moments.calendar))
        let found = showings.compactMap { showing -> (Events.Showing, Date)? in
            if case .crosses(let at, _) = Events.sun(over: showing, of: schedule, place: stockholm, calendar: Moments.calendar) {
                return (showing, at)
            }
            return nil
        }
        let (showing, at) = try #require(found.first)
        #expect(at > showing.start && at < showing.end)
        let holding = try #require(Events.context(holding: schedule.when))
        func up(_ date: Date) -> Bool {
            var context = holding
            context.month = Moments.calendar.component(.month, from: date)
            context.sunElevation = Astro.sun(at: date, place: stockholm).elevation
            return !SkyEvents.active([schedule], at: date, context: context).isEmpty
        }
        #expect(up(at.addingTimeInterval(-1.5)) && !up(at.addingTimeInterval(1.5)))
        let (output, lines) = try Self.report(file, days: 14)
        let line = try #require(lines.first { $0.crosses != nil })
        #expect(line.comes)
        let clock = try #require(line.crosses)
        // The line ends at the crossing: its last second is up in the engine and the next is not.
        let end = try #require(ShotOptions.date(line.end, in: ShotOptions.stockholmZone))
        #expect(up(end) && !up(end.addingTimeInterval(1)), "end \(line.end)")
        #expect(output.text.contains("leaves elevationAbove -6 at \(clock)"))
    }

    /// A showing whose slot begins before the sun holds is returned by the engine from the moment it does, with its age
    /// (the slot's start does not depend on the sun), so it is listed as coming from that second, not set apart for how
    /// the sun stood as the slot began.
    @Test func aShowingTheSunComesToHoldPartwayComesFromThatMoment() throws {
        let long = #"[{"kind": "train", "salt": 3, "slotSeconds": 9000, "chance": 1, "seconds": 600, "when": {"elevationAbove": -6}}]"#
        let file = try Self.scene(schedules: long)
        let schedule = try #require(Shot.doc(file).schedules.first)
        let holding = try #require(Events.context(holding: schedule.when))
        let stockholm = Place(name: "Stockholm", latitude: 59.33, longitude: 18.07)
        func up(_ date: Date) -> Bool {
            var context = holding
            context.month = Moments.calendar.component(.month, from: date)
            context.sunElevation = Astro.sun(at: date, place: stockholm).elevation
            return !SkyEvents.active([schedule], at: date, context: context).isEmpty
        }
        let (output, lines) = try Self.report(file, days: 14)
        let line = try #require(lines.first { $0.joins != nil })
        #expect(line.comes && line.reason == nil)
        let start = try #require(ShotOptions.date(line.start, in: ShotOptions.stockholmZone))
        #expect(up(start) && !up(start.addingTimeInterval(-1)), "start \(line.start)")
        let joins = try #require(line.joins)
        #expect(line.start.hasSuffix(joins))
        #expect(output.text.contains("joins at \(joins) when the sun passes elevationAbove -6"))
        #expect(lines.map(\.start) == lines.map(\.start).sorted())
    }

    /// A schedule that asks nothing of the sun lists every showing as coming, and has no "not under this sun" part.
    @Test func aScheduleWithoutASunConditionListsEveryShowingAsComing() throws {
        let windy = #"[{"kind": "train", "salt": 3, "slotSeconds": 600, "chance": 1, "seconds": 40, "when": {"windBelow": 14}}]"#
        let (output, lines) = try Self.report(Self.scene(schedules: windy))
        #expect(lines.count > 100)
        #expect(lines.allSatisfy { $0.comes && $0.crosses == nil && $0.reason == nil })
        #expect(!output.text.contains("not under this sun"))
    }

    /// The shoal of Lagoon was listed at 21:03:52 twice (friction list, task 13): an event shorter than twice the
    /// probe's step, its end a hair under a whole millisecond, was found again from the same end.
    @Test func noShowingIsListedTwice() throws {
        let short = #"[{"kind": "train", "salt": 71, "slotSeconds": 900, "chance": 1, "seconds": 24, "when": {}}]"#
        let (_, lines) = try Self.report(Self.scene(schedules: short), days: 2)
        #expect(lines.count > 100)
        #expect(Set(lines.map(\.start)).count == lines.count)
        // And as the engine has them, to the millisecond.
        let doc = try Shot.doc(Self.scene(schedules: short))
        let schedule = try #require(doc.schedules.first)
        let from = try #require(ShotOptions.date("2026-10-26T15:00", in: ShotOptions.stockholmZone))
        let showings = try #require(try Events.showings(of: schedule, from: from, days: 2, calendar: Moments.calendar))
        #expect(Set(showings.map { ($0.start.timeIntervalSince1970 * 1000).rounded() }).count == showings.count)
    }
}
