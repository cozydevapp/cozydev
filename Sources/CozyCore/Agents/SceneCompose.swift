import Foundation

/// What every scene of the app reads beside its agents: the app's, the same for every window and surface.
public struct AppSignals: Equatable, Sendable {
    /// The day's garden, from commits in a tab.
    public var gardenCommits: Int
    /// Today's commits outside any tab.
    public var outsideCommits: Int
    /// When the garden's newest commit in a tab came, and the newest outside any.
    public var commitAt: Date?
    public var outsideCommitAt: Date?
    /// When you last typed in cozydev, and when the scene was last asked to welcome you.
    public var typedAt: Date?
    public var welcomeAt: Date?
    public var workDay: WorkDay

    public init(
        gardenCommits: Int, outsideCommits: Int, commitAt: Date?, outsideCommitAt: Date?,
        typedAt: Date?, welcomeAt: Date?, workDay: WorkDay
    ) {
        self.gardenCommits = gardenCommits
        self.outsideCommits = outsideCommits
        self.commitAt = commitAt
        self.outsideCommitAt = outsideCommitAt
        self.typedAt = typedAt
        self.welcomeAt = welcomeAt
        self.workDay = workDay
    }
}

public enum SceneCompose {
    /// Lays the app's part into a scene's signals. `everySession` is whether the garden and the day count sessions
    /// outside any tab (`countsEverySession`).
    /// The garden is its count as far as a garden shows, grown by commits outside any tab only where every session
    /// counts; its newest commit is the newest of those it counts, and an empty garden has none.
    public static func finish(_ signals: inout SceneSignals, everySession: Bool, app: AppSignals) {
        let outside = everySession ? app.outsideCommits : 0
        signals.commits = min(app.gardenCommits + outside, GardenState.full)
        if signals.commits == 0 {
            // Yesterday's moment goes with yesterday's garden.
            signals.commitAt = nil
        } else if outside > 0 {
            signals.commitAt = [app.commitAt, app.outsideCommitAt].compactMap { $0 }.max()
        } else {
            signals.commitAt = app.commitAt
        }
        signals.typedAt = app.typedAt
        signals.welcomeAt = app.welcomeAt
        app.workDay.signals(into: &signals)
    }

    /// A surface's signals: the sum of every session, the app's part, and never a beckon, a selected tab or typing.
    public static func surface(_ views: [AgentView], frontSince: Date?, app: AppSignals, at now: Date) -> SceneSignals {
        var signals = AgentSum.signals(views, frontSince: frontSince, at: now)
        finish(&signals, everySession: true, app: app)
        // Typing in a terminal window is not the work a surface shows; the sum has no beckon and no selected tab.
        signals.typedAt = nil
        signals.beckon = nil
        signals.selected = nil
        return signals
    }

    /// Whether the work day and the garden count every session on the Mac: the scenes follow every agent or a place
    /// outside the terminal is chosen, and the app's theme is a glyph theme.
    public static func countsEverySession(source: SceneSourceSetting.Source, placeChosen: Bool, glyphs: Bool) -> Bool {
        glyphs && (source == .all || placeChosen)
    }
}

/// Since when the session in front has been in front: it moves only when another comes to the front.
public struct FrontTrack: Sendable {
    private var key: String?
    private var moment: Date?

    public init() {}

    /// The moment `front` came to the front: `now` when it is another session than the last one asked about, or
    /// none where there was one, else the moment it came. A track made afresh with no front has no moment.
    public mutating func since(_ front: AgentView?, at now: Date) -> Date? {
        if front?.key != key {
            key = front?.key
            moment = now
        }
        return moment
    }
}
