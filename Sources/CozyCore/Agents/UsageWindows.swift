import Foundation

/// How much of one of the plan's usage windows is spent, a whole percent in 0...100, and when the window starts
/// again, when the agent says.
public struct UsageWindow: Equatable, Sendable {
    public var used: Int
    public var resetsAt: Date?

    public init(used: Int, resetsAt: Date? = nil) {
        self.used = used
        self.resetsAt = resetsAt
    }
}

/// The plan's two usage windows as an agent reports them: the one of five hours and the week's. Either may be
/// missing, as when the agent says nothing of it.
public struct UsageWindows: Equatable, Sendable {
    public var five: UsageWindow?
    public var week: UsageWindow?

    public init(five: UsageWindow? = nil, week: UsageWindow? = nil) {
        self.five = five
        self.week = week
    }

    /// Whether neither window was reported.
    public var isEmpty: Bool { five == nil && week == nil }
}
