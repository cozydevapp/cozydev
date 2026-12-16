import Foundation

/// Where the man goes when tabs wait for the user.
public enum AlarmTarget: Equatable, Sendable { case none, lantern, tab(UUID) }

public enum AlarmChoice {
    /// The most pressing live wait among `tabs` (alarm not off): urgent, asking, then done and failed;
    /// the longest-waiting between equals, then the selected one.
    public static func choose(tabs: [(id: UUID, agent: TabAgent)], selected: UUID?, at date: Date) -> AlarmTarget {
        var best: (id: UUID, rank: Int, since: Date)?
        for (id, agent) in tabs {
            guard agent.alarm(at: date) != .off, let since = agent.waitingSince else { continue }
            let rank: Int
            switch agent.waiting(at: date) {
            case .urgent: rank = 3
            case .asking: rank = 2
            case .done, .failed: rank = 1
            case .none: continue
            }
            guard let current = best else { best = (id, rank, since); continue }
            let wins = rank > current.rank
                || (rank == current.rank && since < current.since)
                || (rank == current.rank && since == current.since && id == selected && current.id != selected)
            if wins { best = (id, rank, since) }
        }
        guard let best else { return .none }
        return best.id == selected ? .lantern : .tab(best.id)
    }

    /// Since when the window has waited for the user, whether or not an alarm still lives: the selected tab's
    /// wait when it has one, else the earliest among the other tabs'; nil when no tab waits.
    public static func waited(tabs: [(id: UUID, agent: TabAgent)], selected: UUID?, at date: Date) -> Date? {
        if let own = tabs.first(where: { $0.id == selected })?.agent.waitSince(at: date) { return own }
        return tabs.filter { $0.id != selected }.compactMap { $0.agent.waitSince(at: date) }.min()
    }

    /// What a window says to its scene: the selected tab's signals, and when
    /// another tab is the one the alarm goes to, that tab's beckon instead of
    /// the selected tab's own wait. `spot` gives a tab's middle and its own
    /// bottom edge in the scene view's points, the edge as far down from the
    /// scene's top edge; a tab it cannot place beckons nothing. The beckon
    /// moves while the tab's alarm does, its first 5 minutes, and is gone once
    /// the alarm is off, so the window must ask again at those moments.
    public static func signals(
        tabs: [(id: UUID, agent: TabAgent)], selected: UUID?, at date: Date,
        spot: (UUID) -> (x: Double, top: Double)?
    ) -> SceneSignals {
        var signals = tabs.first { $0.id == selected }?.agent.signals(at: date) ?? SceneSignals()
        guard case .tab(let id) = choose(tabs: tabs, selected: selected, at: date),
              let agent = tabs.first(where: { $0.id == id })?.agent else { return signals }
        // The man goes elsewhere, so the selected tab's lower wait lights nothing, and a failure it was is not shown.
        signals.waiting = .none
        signals.waitingSince = nil
        signals.failed = false
        guard let place = spot(id), let since = agent.waitingSince else { return signals }
        let light: AlarmLight
        switch agent.waiting(at: date) {
        case .urgent: light = .urgent
        case .asking: light = .asking
        case .done, .failed: light = .done
        case .none: return signals
        }
        signals.beckon = Beckon(
            x: place.x, light: light, since: since, moving: agent.alarm(at: date) == .moving, top: place.top)
        return signals
    }

    /// `signals` with every tab's bottom edge `top` points down: `x` gives a tab's middle.
    public static func signals(
        tabs: [(id: UUID, agent: TabAgent)], selected: UUID?, at date: Date, top: Double = Beckon.tabBottom,
        x: (UUID) -> Double?
    ) -> SceneSignals {
        signals(tabs: tabs, selected: selected, at: date) { id in x(id).map { (x: $0, top: top) } }
    }
}
