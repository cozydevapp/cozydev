import Foundation

/// What the tab row's update mark shows. The rules live here so they can be
/// tested without a window.
public enum UpdateMark: Equatable, Sendable {
    case none
    /// A version waits; a click shows what is new.
    case available(version: String)
    /// Fetched; it goes in when the app quits.
    case ready(version: String)
    /// The app stands where it cannot be updated.
    case move

    public enum Event: Equatable, Sendable {
        case waiting(version: String, downloaded: Bool)
        case installsOnQuit(version: String)
        case finished
        /// "Not now": puts the mark out until a check finds a version waiting again (the next daily one, or the next
        /// start), which may be the same version.
        case dismissed
    }

    public func after(_ event: Event) -> UpdateMark {
        if self == .move { return .move }
        switch event {
        case let .waiting(version, downloaded): return downloaded ? .ready(version: version) : .available(version: version)
        case let .installsOnQuit(version): return .ready(version: version)
        // Every end of Sparkle's session puts the mark out, a skipped version's too. A version that still goes in at
        // quit says so again at the next check.
        case .finished, .dismissed: return .none
        }
    }

    /// "available 1.0.1", "ready 1.0.1", "move"; nil for `.none`. The remote's
    /// and the state's spelling.
    public var word: String? {
        switch self {
        case .none: nil
        case let .available(version): "available \(version)"
        case let .ready(version): "ready \(version)"
        case .move: "move"
        }
    }

    /// The same spelling read back; a version is 1-32 of 0-9 A-Z a-z . + -
    public init?(word: String) {
        if word == "move" { self = .move; return }
        let parts = word.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 2, ["available", "ready"].contains(parts[0]) else { return nil }
        let version = String(parts[1])
        let allowed = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz.+-")
        guard (1...32).contains(version.count), version.allSatisfy(allowed.contains) else { return nil }
        self = parts[0] == "available" ? .available(version: version) : .ready(version: version)
    }
}

/// The update feed a bundle names.
public struct UpdateFeed: Equatable, Sendable {
    public let url: String

    /// nil unless `SUFeedURL` is a non-empty string.
    public init?(info: [String: Any]) {
        guard let url = info["SUFeedURL"] as? String, !url.isEmpty else { return nil }
        self.url = url
    }
}

/// The one mark every window's row shows. Main thread only.
public final class UpdateMarkBoard {
    public private(set) var mark: UpdateMark = .none
    private var rows: [ObjectIdentifier: Weak] = [:]

    public init() {}

    public func set(_ mark: UpdateMark) {
        self.mark = mark
        for follower in rows.values.compactMap({ $0.follower }) { follower.row(mark) }
    }

    public func apply(_ event: UpdateMark.Event) {
        set(mark.after(event))
    }

    /// `row` is called at once with the mark as it stands and again at every
    /// change, for as long as the caller keeps what this returns.
    public func follow(_ row: @escaping (UpdateMark) -> Void) -> AnyObject {
        let follower = Follower(board: self, row: row)
        rows[ObjectIdentifier(follower)] = Weak(follower)
        row(mark)
        return follower
    }

    private struct Weak {
        weak var follower: Follower?
        init(_ follower: Follower) { self.follower = follower }
    }

    /// What `follow` hands back; letting it go ends the following. The board
    /// holds it weakly, so it never keeps a row alive.
    private final class Follower {
        weak var board: UpdateMarkBoard?
        let row: (UpdateMark) -> Void
        init(board: UpdateMarkBoard, row: @escaping (UpdateMark) -> Void) {
            self.board = board
            self.row = row
        }
        deinit { board?.rows[ObjectIdentifier(self)] = nil }
    }
}
