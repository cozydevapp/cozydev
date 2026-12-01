import CozyCore
import Foundation

/// When a theme's scheduled events come: each schedule's showings over some days, found by asking the engine's own
/// `SkyEvents.active(_:at:context:)` at steps shorter than the event, never by a copy of its slot arithmetic.
public enum Events {
    /// The most days `events` looks ahead.
    public static let mostDays = 14
    /// The most times one schedule is asked over the days: a schedule of very short events over many days is refused
    /// rather than asked for minutes.
    static let mostProbes = 5_000_000

    /// One showing of a schedule. `start` and `end` are when the engine has it up; a showing already up at the first
    /// moment asked starts before it.
    public struct Showing: Equatable {
        public var kind: String
        public var start: Date
        public var end: Date
    }

    /// What a schedule needs of the sky, in the scene format's own words and order: `windBelow 14`, `sun day`, ….
    public static func needs(_ when: EventCondition) -> [String] {
        var needs: [String] = []
        if let sun = when.sun { needs.append("sun \(sun.rawValue)") }
        if let v = when.clearAtMost { needs.append("clearAtMost \(Moments.plain(v))") }
        if let v = when.windBelow { needs.append("windBelow \(Moments.plain(v))") }
        if let v = when.windAtLeast { needs.append("windAtLeast \(Moments.plain(v))") }
        if let v = when.windAtMost { needs.append("windAtMost \(Moments.plain(v))") }
        if when.dry == true { needs.append("dry") }
        if let months = when.months { needs.append("months \(months.map(String.init).joined(separator: ","))") }
        if let v = when.elevationAbove { needs.append("elevationAbove \(Moments.plain(v))") }
        if let v = when.elevationBelow { needs.append("elevationBelow \(Moments.plain(v))") }
        return needs
    }

    /// A context that holds the schedule's own conditions, all but its months, which are the date's: the sun between
    /// the bounds its conditions set, a clear dry sky and the least wind they allow. Nil when no sun or wind can hold
    /// them all, so the schedule never shows. No one context holds every schedule's (`sun: .day` against `.night`), so
    /// each schedule is asked under its own.
    static func context(holding when: EventCondition) -> EventContext? {
        var low = -90.0, high = 90.0
        switch when.sun {
        case .day: low = max(low, 2)
        case .night: high = min(high, -8)
        case .low: (low, high) = (max(low, -3), min(high, 15))
        case nil: break
        }
        if let above = when.elevationAbove { low = max(low, above) }
        if let below = when.elevationBelow { high = min(high, below) }
        let wind = when.windAtLeast ?? 0
        guard low < high, (when.clearAtMost ?? 0) >= 0,
            when.windBelow.map({ wind < $0 }) ?? true, when.windAtMost.map({ wind <= $0 }) ?? true
        else { return nil }
        return EventContext(sunElevation: (low + high) / 2, sky: .clear, greyness: 0, wind: wind, month: 1)
    }

    /// The schedule's showings that are up at some moment from `from` until `days` days later, under a sky that holds
    /// its conditions; nil when no sky can.
    public static func showings(of schedule: SlotSchedule, from: Date, days: Int, calendar: Calendar) throws -> [Showing]? {
        guard var context = context(holding: schedule.when) else { return nil }
        let until = from.addingTimeInterval(Double(days) * 86400)
        // Shorter than the event, so that no showing falls between two askings.
        let step = schedule.seconds / 2
        guard until.timeIntervalSince(from) / step <= Double(mostProbes) else {
            throw StudioError(
                "the schedule \(Printable.name(schedule.kind))'s events last \(Moments.plain(schedule.seconds)) s, too short "
                    + "to look \(days) days ahead for: give fewer --days")
        }
        var found: [Showing] = []
        var t = from
        while t < until {
            context.month = calendar.component(.month, from: t)
            if let event = SkyEvents.active([schedule], at: t, context: context).first {
                // The engine asks in whole milliseconds, so the start is a whole millisecond too: from `t` as a float
                // it could land a hair under the true start, and the end below a hair under the true end.
                let startMs = (t.timeIntervalSince1970 * 1000).rounded(.down) - (event.age * 1000).rounded()
                let start = Date(timeIntervalSince1970: startMs / 1000)
                let end = Date(timeIntervalSince1970: (startMs + event.length * 1000) / 1000)
                found.append(Showing(kind: schedule.kind, start: start, end: end))
                // The engine has it up until its end and not at it. A half millisecond past it is in the next
                // millisecond whatever the float's rounding, so the event just shown is not asked for again.
                t = max(end.addingTimeInterval(0.0005), t.addingTimeInterval(step))
            } else {
                t = t.addingTimeInterval(step)
            }
        }
        return found
    }
}

extension Events {
    /// What the real sun does to a showing: it holds throughout, it does not hold as the showing starts and never does
    /// during it, it comes to hold partway (the engine's slot, so its start, does not depend on the sun, and it
    /// returns the showing from the moment the sun holds, with its age: the Director starts the script at
    /// `t - age`, from its middle), or it crosses a bound at `crosses`, where the engine drops the showing
    /// (`SkyEvents.active` asks the conditions at every moment, and a showing whose sun no longer holds is no longer up).
    enum Sun: Equatable {
        case holds
        case notAtStart(elevation: Double, bound: String)
        case joins(at: Date, bound: String, leaves: Date?)
        case crosses(at: Date, bound: String)
    }

    /// The schedule's conditions that read the sun, in the scene format's words. Which of them a sun fails is asked
    /// of the engine, one at a time, never read off a threshold copied here.
    private static func sunConditions(_ when: EventCondition) -> [(words: String, only: EventCondition)] {
        var found: [(String, EventCondition)] = []
        if let sun = when.sun { found.append(("sun \(sun.rawValue)", EventCondition(sun: sun))) }
        if let v = when.elevationAbove {
            found.append(("elevationAbove \(Moments.plain(v))", EventCondition(elevationAbove: v)))
        }
        if let v = when.elevationBelow {
            found.append(("elevationBelow \(Moments.plain(v))", EventCondition(elevationBelow: v)))
        }
        return found
    }

    /// What the real sun at `place` does to `showing` of `schedule`, asked of the engine under the sky that holds the
    /// schedule's other conditions (the weather cannot be known) with only the sun's height the real one's: at the
    /// showing's start, and along it, for the first moment the engine would no longer have it up.
    static func sun(over showing: Showing, of schedule: SlotSchedule, place: Place, calendar: Calendar) -> Sun {
        let when = schedule.when
        guard var context = context(holding: when), !sunConditions(when).isEmpty else { return .holds }
        context.month = calendar.component(.month, from: showing.start)
        func holds(_ schedule: SlotSchedule, at date: Date) -> Bool {
            var here = context
            here.sunElevation = Astro.sun(at: date, place: place).elevation
            return !SkyEvents.active([schedule], at: date, context: here).isEmpty
        }
        // The first sun condition the engine says does not hold at `date`.
        func failing(at date: Date) -> String {
            for condition in sunConditions(when) {
                var alone = schedule
                alone.when = condition.only
                if !holds(alone, at: date) { return condition.words }
            }
            return sunConditions(when).first?.words ?? ""
        }
        // Along the showing: sampled finely enough to see a bound crossed, then the first moment of the other state
        // found to a millisecond. Nil when the sun's state does not change before the showing ends.
        let length = showing.end.timeIntervalSince(showing.start)
        let step = max(15, length / 200)
        func change(from a: Date, whileHolding state: Bool) -> Date? {
            var before = a
            var t = a.addingTimeInterval(step)
            let last = showing.end.addingTimeInterval(-0.001)
            while before < last {
                if t > last { t = last }
                if holds(schedule, at: t) != state {
                    var lo = before, hi = t
                    while hi.timeIntervalSince(lo) > 0.001 {
                        let mid = Date(timeIntervalSince1970: (lo.timeIntervalSince1970 + hi.timeIntervalSince1970) / 2)
                        if holds(schedule, at: mid) == state { lo = mid } else { hi = mid }
                    }
                    return hi
                }
                before = t
                t = t.addingTimeInterval(step)
            }
            return nil
        }
        if holds(schedule, at: showing.start) {
            guard let at = change(from: showing.start, whileHolding: true) else { return .holds }
            return .crosses(at: at, bound: failing(at: at))
        }
        let elevation = Astro.sun(at: showing.start, place: place).elevation
        let bound = failing(at: showing.start)
        guard let joined = change(from: showing.start, whileHolding: false) else {
            return .notAtStart(elevation: elevation, bound: bound)
        }
        return .joins(at: joined, bound: bound, leaves: change(from: joined, whileHolding: true))
    }

    /// A bound as a reason reads it: "under elevationAbove -6", "over elevationBelow 15", "not sun night".
    static func beyond(_ bound: String) -> String {
        if bound.hasPrefix("elevationAbove") { return "under \(bound)" }
        if bound.hasPrefix("elevationBelow") { return "over \(bound)" }
        return "not \(bound)"
    }

    /// An elevation as the text writes it: two decimals, and a true minus sign.
    static func degrees(_ value: Double) -> String {
        let text = String(format: "%.2f", abs(value))
        return (value < 0 && text != "0.00" ? "\u{2212}" : "") + text
    }
}

extension Studio {
    /// `cozydev-theme events`: each of the theme's schedules' showings from `at` (Stockholm time, as a moment's `at`)
    /// for `days` days (1 to 14), a line a showing: its kind, its start and end as whole seconds it is up, what it
    /// needs of the sky, and the sun's height at Stockholm, the moments' place unless they name another, as it starts,
    /// in two decimals. The showings are searched under a sky that holds the schedule's conditions, since the weather
    /// cannot be known, and the sun's part is then asked of the engine with the real sun: a showing comes only when
    /// the sun holds what it needs as the showing begins, and one the sun leaves while it shows says the clock time
    /// (the engine drops it then). The others are listed apart, with why.
    public static func events(theme url: URL, at: String, days: Int = 1, values: [String: String] = [:]) throws -> StudioOutput {
        guard let from = ShotOptions.date(at, in: ShotOptions.stockholmZone) else {
            throw StudioError("--at is a Stockholm time like 2026-10-26T13:00, not \(Printable.quoted(at))")
        }
        guard (1...Events.mostDays).contains(days) else {
            throw StudioError("--days is 1 to \(Events.mostDays), not \(days)")
        }
        let (_, file, baked) = try theme(url, values: values)
        let origin = Origin(scenes: [baked])
        let doc = try Shot.doc(file)
        let calendar = Moments.calendar
        let stockholm: Place = {
            let parts = Moments.defaultPlace.split(separator: ",").compactMap { Double($0) }
            return Place(name: "Stockholm", latitude: parts[0], longitude: parts[1])
        }()
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.calendar = calendar
        local.timeZone = ShotOptions.stockholmZone
        local.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        // The first whole second it is up and the last, so a moment pinned to either shows it.
        func first(_ date: Date) -> String { local.string(from: Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.up))) }
        func last(_ date: Date) -> String {
            local.string(from: Date(timeIntervalSince1970: (date.timeIntervalSince1970 - 0.001).rounded(.down)))
        }

        struct Line: Encodable {
            var start: String, end: String, sun: Double, comes: Bool
            var crosses: String?
            var joins: String?
            var reason: String?
        }
        struct Schedule: Encodable { var kind: String, needs: [String], showings: [Line], never: Bool }
        var schedules: [Schedule] = []
        var text: [String] = []
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.calendar = calendar
        clock.timeZone = ShotOptions.stockholmZone
        clock.dateFormat = "HH:mm:ss"
        if doc.schedules.isEmpty { text.append("the theme has no schedules") }
        for schedule in doc.schedules {
            let needs = Events.needs(schedule.when)
            let needsText = needs.isEmpty ? "needs nothing" : needs.joined(separator: ", ")
            let name = Printable.name(schedule.kind)
            guard let showings = try Events.showings(of: schedule, from: from, days: days, calendar: calendar) else {
                schedules.append(Schedule(kind: schedule.kind, needs: needs, showings: [], never: true))
                text.append("\(name): never, no sky holds \(needsText)")
                continue
            }
            var coming: [(Line, String)] = []
            var apart: [(Line, String)] = []
            for showing in showings {
                let height = Astro.sun(at: showing.start, place: stockholm).elevation
                let rounded = (height * 100).rounded() / 100
                var line = Line(start: first(showing.start), end: last(showing.end), sun: rounded, comes: true)
                let sunText = "sun \(Events.degrees(height))° at Stockholm"
                switch Events.sun(over: showing, of: schedule, place: stockholm, calendar: calendar) {
                case .holds:
                    coming.append((line, sunText))
                case .crosses(let at, let bound):
                    // The engine drops a showing the moment the sun no longer holds, so the line ends there.
                    line.end = last(at)
                    line.crosses = clock.string(from: at)
                    coming.append((line, "\(sunText), leaves \(bound) at \(clock.string(from: at))"))
                case .joins(let at, let bound, let leaves):
                    // The engine has it up from the moment the sun holds, its script from the middle (`t - age`).
                    let joined = Astro.sun(at: at, place: stockholm).elevation
                    line.start = first(at)
                    let joinClock = String(line.start.dropFirst(11))
                    line.sun = (joined * 100).rounded() / 100
                    line.joins = joinClock
                    var note = "sun \(Events.degrees(joined))° at Stockholm, joins at \(joinClock) when the sun passes \(bound), its script from its middle"
                    if let leaves {
                        line.end = last(leaves)
                        line.crosses = clock.string(from: leaves)
                        note += ", leaves at \(clock.string(from: leaves))"
                    }
                    coming.append((line, note))
                case .notAtStart(let elevation, let bound):
                    line.comes = false
                    let reason = "the sun is at \(Events.degrees(elevation))°, \(Events.beyond(bound))"
                    line.reason = reason
                    apart.append((line, reason))
                }
            }
            schedules.append(Schedule(kind: schedule.kind, needs: needs, showings: (coming + apart).map(\.0).sorted { $0.start < $1.start }, never: false))
            func shown(_ line: Line, _ note: String) -> String {
                let end = line.end.prefix(10) == line.start.prefix(10) ? String(line.end.dropFirst(11)) : line.end
                return "\(name)  \(line.start) to \(end)  \(needsText)  \(note)"
            }
            if showings.isEmpty {
                text.append("\(name): none in \(days) day\(days == 1 ? "" : "s") from \(at)")
            } else if coming.isEmpty {
                text.append("\(name): none comes under this sun in \(days) day\(days == 1 ? "" : "s") from \(at)")
            }
            for (line, note) in coming { text.append(shown(line, note)) }
            if !apart.isEmpty {
                text.append("\(name), not under this sun:")
                for (line, note) in apart { text.append("  " + shown(line, note)) }
            }
        }
        struct Report: Encodable { var from: String, days: Int, schedules: [Schedule] }
        return StudioOutput(
            text: text.joined(separator: "\n"),
            json: try json(Report(from: at, days: days, schedules: schedules)), origin: origin)
    }
}
