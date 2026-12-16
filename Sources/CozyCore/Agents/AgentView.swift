import Foundation

/// One agent as the scene's sum reads it, whether it runs in a tab (`TabAgent.view(at:)`) or outside any
/// (`HookSession.view(kind:at:)`): what it waits for and since when, whether it works, and what its hooks said. It
/// holds no name, path or text of the agent's, so whatever the sum makes of it, a theme learns nothing of which
/// agent, project or session it was.
public struct AgentView: Equatable, Sendable {
    public var kind: AgentKind?
    /// A tab's id, or a kind and a session: for the window to tell one front from another, never for a theme. A tab's
    /// view leaves it empty, for its holder to set, since a tab's agent does not know its tab.
    public var key = ""
    public var wait: AgentWait = .none
    public var alarm: AlarmPhase = .off
    /// When the wait began (`TabAgent.waitingSince`): the alarm and urgency count from it.
    public var waitingSince: Date?
    /// The same until you type in the tab (`TabAgent.waitSince(at:)`): `waited` counts from it.
    public var waitedSince: Date?
    public var works = false
    public var workingSince: Date?
    public var limitedSince: Date?
    /// When the limit lets go, as it stood when it was met; nil when unknown.
    public var limitResetAt: Date?
    public var heardAt: Date?
    public var eventAt: Date?
    public var tool: ToolKind = .none
    public var agents = 0
    public var background = 0
    public var compactingSince: Date?
    public var compactedAt: Date?
    public var contextTenths: Int?
    public var lastTenthAt: Date?
    public var plan: HookSession.Plan?
    public var interruptedAt: Date?
    public var stepDoneAt: Date?
    public var resumedAt: Date?

    public init() {}

    /// Since when the agent has said nothing while it works: the later of its last line and the start of its work,
    /// so a line from an older turn makes no new turn stalled at its start. Nil while it does not work.
    public var quietSince: Date? {
        guard works else { return nil }
        return [heardAt, workingSince].compactMap { $0 }.max()
    }

    /// The next moment after `date` at which the agent changes what a scene reads by the clock alone, with no signal
    /// moving: its quiet reaching `SceneSignals.stalledAfter`, or the reset of the limit it rests against passing.
    public func clockMoment(after date: Date) -> Date? {
        // One never heard from, as a tab that works with no hooks, is never quiet.
        let stalled = heardAt == nil ? nil : quietSince.map { $0.addingTimeInterval(SceneSignals.stalledAfter * 60) }
        let reset = limitedSince == nil ? nil : limitResetAt
        return [stalled, reset].compactMap { $0 }.filter { $0 > date }.min()
    }
}
