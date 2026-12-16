import Foundation

/// What `outside-commits.json` holds: the day and how many commits agents outside any tab made in it, while the
/// scenes followed every agent. Nothing else.
public struct OutsideCommitsState: Codable, Equatable, Sendable {
    public var day: String
    public var commits: Int

    public init(day: String, commits: Int = 0) {
        self.day = day
        self.commits = commits
    }
}

/// Keeps the day's commits from outside any tab in a file of their own beside `garden.json`, which is the man's and
/// never sees them: a glyph scene that follows every agent lays them in its garden. The day turns at 06:00 as the
/// garden's does. The count goes no further than a full garden shows, so a flood of commits is no flood of writes;
/// a file that is not a whole count of today reads as none, and a link is not followed.
public final class OutsideCommitsStore {
    public let fileURL: URL
    public let saves: Bool
    private let calendar: Calendar
    private let now: () -> Date
    /// The count as last kept, which may be an earlier day's.
    private var state: OutsideCommitsState

    public init(directory: URL, saves: Bool, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        fileURL = directory.appendingPathComponent("outside-commits.json", isDirectory: false)
        self.saves = saves
        self.calendar = calendar
        self.now = now
        state = GardenStore.readSmall(fileURL).flatMap { try? JSONDecoder().decode(OutsideCommitsState.self, from: $0) }
            ?? OutsideCommitsState(day: GardenDay.name(at: now(), calendar: calendar))
        state.commits = min(max(state.commits, 0), GardenState.full)
    }

    /// Today's commits from outside any tab, 0...`GardenState.full`.
    public var commits: Int { today().commits }

    /// Counts a commit. True when the count grew, false once it stands at a full garden.
    @discardableResult
    public func commit() -> Bool {
        var next = today()
        guard next.commits < GardenState.full else { return false }
        next.commits += 1
        state = next
        write()
        return true
    }

    private func today() -> OutsideCommitsState {
        let day = GardenDay.name(at: now(), calendar: calendar)
        return state.day == day ? state : OutsideCommitsState(day: day)
    }

    private func write() {
        guard saves else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(state).write(to: fileURL, options: .atomic)
        } catch {
            FileHandle.standardError.write(
                Data("cozydev: could not save the commits outside tabs: \(error.localizedDescription)\n".utf8))
        }
    }
}
