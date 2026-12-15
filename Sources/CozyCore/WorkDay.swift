import Foundation

/// The work day: the wall time during which at least one tab of the app worked, since the first work after 06:00.
///
/// The day turns only when a tab starts work, at a moment whose 06–06 day (`GardenDay`) is after the stored one, so
/// work that runs across 06:00 stays yesterday's until the next start, and yesterday's sum shows until then. The
/// count runs from `since`, the last update while a tab worked; an update with no tab at work (the work's end, or
/// the Mac's sleep) folds what passed into `seconds` and stops it. A clock that stands before `since` counts
/// nothing, so a clock set back never takes work away and never adds any.
public struct WorkDay: Equatable, Sendable, Codable {
    /// The longest a day's work can be: a day.
    public static let longest: Double = 86_400

    /// The day's name as `GardenDay` gives it; empty before any day was worked.
    public var day: String
    /// The work summed up to `since`, 0...`longest`.
    public var seconds: Double
    /// The last update while a tab worked; nil while none does. Never written to the file: a launch begins with no
    /// tab at work.
    public var since: Date?
    /// When the day last turned.
    public var turnedAt: Date?

    private enum CodingKeys: String, CodingKey { case day, seconds, turnedAt }

    public init() {
        day = ""
        seconds = 0
        since = nil
        turnedAt = nil
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        day = try container.decode(String.self, forKey: .day)
        seconds = try container.decode(Double.self, forKey: .seconds)
        turnedAt = try container.decodeIfPresent(Date.self, forKey: .turnedAt)
        since = nil
    }

    /// Takes what the tabs say at `now`: whether any works, and whether one just started (no tab worked and now one
    /// does, or a tab began a new turn). True when the day turned.
    @discardableResult
    public mutating func update(working: Bool, started: Bool, at now: Date, calendar: Calendar) -> Bool {
        seconds = worked(at: now)
        since = working ? now : nil
        guard working, started else { return false }
        let today = GardenDay.name(at: now, calendar: calendar)
        // Only a later day turns it: a clock set back, or a journey west across 06:00, never turns it back. The names
        // are zero-padded and compare as text, and an empty day sorts first.
        guard today > day else { return false }
        day = today
        seconds = 0
        turnedAt = now
        return true
    }

    /// The work of the day at `now`: `seconds`, and what has passed since `since` while a tab works. A clock that
    /// stands before `since` adds nothing.
    public func worked(at now: Date) -> Double {
        var total = seconds
        if let since {
            let stretch = now.timeIntervalSince(since)
            if stretch > 0 { total += stretch }
        }
        return Self.held(total)
    }

    /// The day's weekday, 1 Monday … 7 Sunday; 0 for no day.
    public func weekday(calendar: Calendar) -> Int {
        let parts = day.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let dayOfMonth = Int(parts[2])
        else { return 0 }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        // Noon, which every day has whatever its clocks did.
        let components = DateComponents(year: year, month: month, day: dayOfMonth, hour: 12)
        guard components.isValidDate(in: gregorian), let date = gregorian.date(from: components) else { return 0 }
        // Foundation counts from Sunday as 1.
        let sundayFirst = gregorian.component(.weekday, from: date)
        return (sundayFirst + 5) % 7 + 1
    }

    /// The day as the scene reads it: the sum and the moment it counts on from, never a value that moves by itself.
    public func signals(into signals: inout SceneSignals) {
        signals.worked = Self.held(seconds)
        signals.workedSince = since
        signals.workDay = day.isEmpty ? nil : day
        // The day's name says its weekday whatever the zone; one fixed zone reads it.
        signals.weekday = weekday(calendar: Calendar(identifier: .gregorian))
        signals.newDayAt = turnedAt
    }

    static func held(_ seconds: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        return min(max(seconds, 0), longest)
    }
}

/// Keeps the work day, in `workday.json` beside `garden.json`, for every window of the app.
///
/// The file is read once, when the store is made, as the garden's is: only a plain file of at most `fileLimit`
/// bytes, no link followed. A file that does not read, or names a day after today, is an empty day; its seconds
/// are held to a day. Every write replaces the file atomically, and nothing is ever written when `saves` is false.
/// The store writes when work ends and when the day turns; `save` writes the rest (the Mac's sleep, the app's
/// quitting, a minute's timer while work runs). The moment the count runs from is not kept, so an app that was
/// killed loses what passed since the last write.
public final class WorkDayStore {
    /// The most bytes of the file that are read. A work day is about 80.
    static let fileLimit = 4096

    public let fileURL: URL
    public let saves: Bool
    private let calendar: Calendar
    private let now: () -> Date
    public private(set) var state: WorkDay
    /// A change has not been written yet.
    private var waits = false

    public init(directory: URL, saves: Bool, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        fileURL = directory.appendingPathComponent("workday.json", isDirectory: false)
        self.saves = saves
        self.calendar = calendar
        self.now = now
        state = Self.read(fileURL, today: GardenDay.name(at: now(), calendar: calendar)) ?? WorkDay()
    }

    /// Takes what the tabs say, as `WorkDay.update` does. True when the day turned. The file is written when the
    /// work ended or the day turned.
    @discardableResult
    public func update(working: Bool, started: Bool, at moment: Date) -> Bool {
        let before = state
        let turned = state.update(working: working, started: started, at: moment, calendar: calendar)
        if state != before { waits = true }
        if turned || (before.since != nil && state.since == nil) { save(at: moment) }
        return turned
    }

    /// Writes the day, with the work up to now folded in, if anything changed since the last write.
    public func save() { save(at: now()) }

    private func save(at moment: Date) {
        if state.since != nil {
            state.update(working: true, started: false, at: moment, calendar: calendar)
            waits = true
        }
        guard waits, saves else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoded(state).write(to: fileURL, options: .atomic)
            waits = false
        } catch {
            FileHandle.standardError.write(
                Data("cozydev: could not save the work day: \(error.localizedDescription)\n".utf8))
        }
    }

    static func encoded(_ state: WorkDay) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // A string, a number and a date cannot fail to encode.
        return (try? encoder.encode(state)) ?? Data()
    }

    /// The day in the file with its seconds held to a day, or nil when the file is no whole work day, or one of a
    /// day after `today`. Day names compare as text, oldest first.
    static func read(_ url: URL, today: String) -> WorkDay? {
        guard let data = try? PlainFile.read(url, limit: fileLimit, followsLinks: false),
              var state = try? JSONDecoder().decode(WorkDay.self, from: data),
              state.day <= today
        else { return nil }
        state.seconds = WorkDay.held(state.seconds)
        return state
    }
}
