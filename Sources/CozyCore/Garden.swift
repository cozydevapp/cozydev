import Foundation

/// The garden's day, which runs from 06:00 to 06:00 on the wall clock: the man's morning.
public enum GardenDay {
    /// The hour the day turns at.
    static let hour = 6

    /// The day a moment belongs to, named by the date its 06:00 fell on: 05:59 on the 11th is "2026-11-10".
    public static func name(at date: Date, calendar: Calendar) -> String {
        let calendar = gregorian(calendar)
        var day = date
        if calendar.component(.hour, from: date) < hour {
            // Before 06:00 the day is the one before. Twelve hours before midnight is on it whatever the clocks did
            // that night; six hours before the moment itself is not, the night they go back.
            day = calendar.startOfDay(for: date).addingTimeInterval(-12 * 3600)
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The next 06:00 after the moment.
    public static func next(after date: Date, calendar: Calendar) -> Date {
        let six = DateComponents(hour: hour, minute: 0, second: 0)
        // A calendar always has a next 06:00; a day on is the answer if it ever had none.
        return gregorian(calendar).nextDate(after: date, matching: six, matchingPolicy: .nextTime)
            ?? date.addingTimeInterval(86400)
    }

    /// The Gregorian calendar in the given one's time zone, so that a day has the same name whatever calendar the
    /// Mac is set to.
    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
}

/// What `garden.json` holds: the day, how many commits the agents have made in it, and whether the man has
/// welcomed you in it. Nothing else.
public struct GardenState: Codable, Equatable, Sendable {
    public var day: String
    public var commits: Int
    public var welcomed: Bool

    /// The commits a full garden shows.
    public static let full = 24

    public init(day: String, commits: Int = 0, welcomed: Bool = false) {
        self.day = day
        self.commits = commits
        self.welcomed = welcomed
    }

    /// The commits the garden shows: commit 25 and every one after it show the full garden.
    var shown: Int { min(commits, Self.full) }
}

/// Keeps the day's garden, in `garden.json` beside `session.json`.
///
/// The file is read once, when the store is made, and may be anything: cut short, another day's, written by
/// hand or by a clock that has since gone back. Whatever is not a whole garden of today reads as an empty one,
/// and the next change replaces it. Only a plain file of at most `fileLimit` bytes is read, and a link is not
/// followed.
///
/// The day is asked of the clock at every reading, so the garden is empty from 06:00 without anything telling
/// the store.
///
/// A change that shows (one of the 24 commits a garden shows, the welcome, a new day) is written at once, and
/// every write replaces the file atomically. Past the full garden nothing shows, and the count is written at
/// most once every `pause`, so that a flood of commits is not a flood of writes; `save` writes what waits, when
/// the app quits. Nothing is ever written when `saves` is false.
public final class GardenStore {
    /// The most commits a day counts.
    public static let most = 10_000
    /// The least time between two writes of a count that does not show.
    public static let pause: TimeInterval = 1
    /// The most bytes of the file that are read. A garden is about 60.
    static let fileLimit = 4096

    public let fileURL: URL
    public let saves: Bool
    private let calendar: Calendar
    private let now: () -> Date
    /// The garden as last counted, which may be an earlier day's.
    private var state: GardenState
    /// A count that does not show has not been written yet, or a write failed.
    private var waits = false
    /// When the file was last written, or tried.
    private var writtenAt: Date?

    public init(directory: URL, saves: Bool, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        fileURL = directory.appendingPathComponent("garden.json", isDirectory: false)
        self.saves = saves
        self.calendar = calendar
        self.now = now
        state = Self.read(fileURL) ?? GardenState(day: GardenDay.name(at: now(), calendar: calendar))
    }

    /// Today's commits; 0 when the file is another day's, missing or unreadable.
    public var commits: Int { today().commits }

    /// The commits the garden shows today: today's count, held to a full garden. Commit 25 and commit 9 999 show
    /// what commit 24 did.
    public var shown: Int { today().shown }

    /// Whether the man has welcomed you today.
    public var welcomed: Bool { today().welcomed }

    /// Takes the day's welcome: true the first time it is asked in a day, which is then welcomed, and false every
    /// time after. The day's first window gets the man's wave by it, and no other.
    public func takeWelcome() -> Bool {
        guard !welcomed else { return false }
        welcome()
        return true
    }

    /// Counts a commit, up to `most`. True when the garden that shows grew by it.
    @discardableResult
    public func commit() -> Bool {
        let before = today()
        var next = before
        next.commits = min(before.commits + 1, Self.most)
        set(next)
        return next.shown > before.shown
    }

    public func welcome() {
        var next = today()
        next.welcomed = true
        set(next)
    }

    /// Writes the garden if a change still waits to be written. A garden nothing has changed is never written.
    public func save() {
        guard waits else { return }
        write()
    }

    /// The garden of the day it is now: the one counted, or an empty one when that was another day's.
    private func today() -> GardenState {
        let day = GardenDay.name(at: now(), calendar: calendar)
        return state.day == day ? state : GardenState(day: day)
    }

    private func set(_ next: GardenState) {
        guard next != state else { return }
        let shows = next.day != state.day || next.welcomed != state.welcomed || next.shown != state.shown
        state = next
        waits = true
        if shows || isDue() { write() }
    }

    /// Whether a count that does not show may be written now. A clock that has gone back holds nothing up.
    private func isDue() -> Bool {
        guard let writtenAt else { return true }
        let since = now().timeIntervalSince(writtenAt)
        return since >= Self.pause || since < 0
    }

    private func write() {
        guard saves else { return }
        // A write that fails counts too, so that a file that cannot be written is not tried at every commit.
        writtenAt = now()
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoded(state).write(to: fileURL, options: .atomic)
            waits = false
        } catch {
            FileHandle.standardError.write(Data("cozydev: could not save the garden: \(error.localizedDescription)\n".utf8))
        }
    }

    static func encoded(_ state: GardenState) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Encoding a string, a number and a flag cannot fail.
        return (try? encoder.encode(state)) ?? Data()
    }

    /// The garden in the file, with its count held to 0...`most`, or nil when the file is not a whole garden: not
    /// there, not a plain file, longer than `fileLimit`, cut short, or with a number that is no count. The day is
    /// only ever compared, never read as a date.
    static func read(_ url: URL) -> GardenState? {
        guard let data = readSmall(url), var state = try? JSONDecoder().decode(GardenState.self, from: data)
        else { return nil }
        state.commits = min(max(state.commits, 0), most)
        return state
    }

    /// The bytes of a plain file of at most `fileLimit` bytes; nil for anything else.
    static func readSmall(_ url: URL) -> Data? {
        // Opened without waiting and without following a link, and looked at through the open file, so that
        // what is checked is what is read: a pipe, a device or a link put there cannot hold the launch up.
        let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= off_t(fileLimit),
              let data = try? handle.read(upToCount: fileLimit + 1), data.count <= fileLimit
        else { return nil }
        return data
    }
}
