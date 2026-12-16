import Foundation

/// Every agent's view folded into what one scene is told: the wait that presses most, the front's tool, fill and
/// plan, and the counts, sums and stamps over all of them. Nothing in it says which agent, project or session the
/// signals came from.
public enum AgentSum {
    /// The views of the tabs that have an agent (`TabAgent.hasAgent`), each keyed by its tab's id: a tab whose agent
    /// has exited is a shell, and is no session.
    public static func tabViews(_ tabs: [(id: UUID, agent: TabAgent)], at date: Date) -> [AgentView] {
        tabs.filter { $0.agent.hasAgent }.map { tab in
            var v = tab.agent.view(at: date)
            v.key = tab.id.uuidString
            return v
        }
    }

    /// The most pressing wait whose alarm is not off: urgent, asking, failed, done; between equals the one that has
    /// waited longest.
    public static func wait(of views: [AgentView], at date: Date) -> (view: AgentView, since: Date)? {
        var best: (view: AgentView, rank: Int, since: Date)?
        for view in views {
            guard view.alarm != .off, let since = view.waitingSince else { continue }
            let rank: Int
            switch view.wait {
            case .urgent: rank = 4
            case .asking: rank = 3
            case .failed: rank = 2
            case .done: rank = 1
            case .none: continue
            }
            if let current = best, rank < current.rank || (rank == current.rank && since >= current.since) { continue }
            best = (view, rank, since)
        }
        return best.map { ($0.view, $0.since) }
    }

    /// The session that works and gave an event last; with none at work, the one heard from last.
    public static func front(of views: [AgentView]) -> AgentView? {
        let working = views.filter(\.works)
        if !working.isEmpty { return latest(working, by: \.eventAt) }
        return latest(views, by: \.heardAt)
    }

    /// The first of `views` whose stamp is the latest; one with no stamp comes after any with one.
    private static func latest(_ views: [AgentView], by stamp: KeyPath<AgentView, Date?>) -> AgentView? {
        var best: AgentView?
        for view in views {
            guard let current = best else { best = view; continue }
            if let at = view[keyPath: stamp], at > (current[keyPath: stamp] ?? .distantPast) { best = view }
        }
        return best
    }

    /// Everything the sessions decide of a scene's signals, for a scene that follows every agent. `frontSince` is
    /// since when the front has been the front: a tenth it reached before that is not a new one. The limit's reset is
    /// the one each session took when it met the limit (A17), never one read afterwards.
    public static func signals(_ views: [AgentView], frontSince: Date?, at date: Date) -> SceneSignals {
        var s = SceneSignals()
        if let (view, since) = wait(of: views, at: date) {
            switch view.wait {
            case .asking, .urgent: s.waiting = .asking
            case .done: s.waiting = .done
            case .failed:
                // A theme that does not ask for a failure shows it as a finish.
                s.waiting = .done
                s.failed = true
            case .none: break
            }
            s.waitingSince = since
        }
        let front = front(of: views)
        if let front {
            s.tool = front.tool
            s.contextTenths = front.contextTenths
            s.lastTenthAt = SceneSignals.tenthSeen(front.lastTenthAt, selectedSince: frontSince)
            s.compactingSince = front.compactingSince
            s.compactedAt = front.compactedAt
            s.steps = front.plan?.steps ?? 0
            s.stepsDone = front.plan?.done ?? 0
        }
        // A turn interrupted is never the front, so the three events are the latest among all the sessions (call 11).
        s.interruptedAt = views.compactMap(\.interruptedAt).max()
        s.stepDoneAt = views.compactMap(\.stepDoneAt).max()
        s.resumedAt = views.compactMap(\.resumedAt).max()
        s.agents = held(views.reduce(0) { $0 + $1.agents })
        s.workingSince = views.filter(\.works).compactMap(\.workingSince).min()
        s.tabsWorking = views.contains(where: \.works)
        s.activityAt = views.compactMap(\.eventAt).max()
        s.waitedSince = views.filter { $0.wait != .none }.compactMap(\.waitedSince).min()
        overViews(&s, views)
        return s
    }

    /// The new words alone, laid into signals a window made from its tabs: the plan, the steps and the three events
    /// are `front`'s, an event only when it came after `frontSince`; the limit, the reset, the quiet and the counts are
    /// read over `views`. `failed` is left as the tabs' signals have it.
    public static func fill(
        _ signals: inout SceneSignals, front: AgentView?, frontSince: Date?, over views: [AgentView], at date: Date
    ) {
        signals.steps = front?.plan?.steps ?? 0
        signals.stepsDone = front?.plan?.done ?? 0
        signals.interruptedAt = seen(front?.interruptedAt, since: frontSince)
        signals.stepDoneAt = seen(front?.stepDoneAt, since: frontSince)
        signals.resumedAt = seen(front?.resumedAt, since: frontSince)
        overViews(&signals, views)
    }

    /// What is read over every view whoever the front is: the limit, its reset, the quiet and the counts.
    private static func overViews(_ s: inout SceneSignals, _ views: [AgentView]) {
        // The session that has rested longest, with the reset it took when it met the limit.
        if let limited = views.filter({ $0.limitedSince != nil }).min(by: { $0.limitedSince! < $1.limitedSince! }) {
            s.limitedSince = limited.limitedSince
            s.limitResetAt = limited.limitResetAt
        } else {
            s.limitedSince = nil
            s.limitResetAt = nil
        }
        // A session never heard from, as a tab that works with no hooks, has no quiet to count.
        s.quietSince = views.filter { $0.heardAt != nil }.compactMap(\.quietSince).min()
        var counts = SceneSignals.SessionCounts()
        counts.all = held(views.count)
        counts.working = held(views.filter(\.works).count)
        counts.asking = held(views.filter { $0.wait == .asking || $0.wait == .urgent }.count)
        counts.done = held(views.filter { $0.wait == .done || $0.wait == .failed }.count)
        counts.failed = held(views.filter { $0.wait == .failed }.count)
        counts.background = held(views.filter { $0.background > 0 }.count)
        s.sessions = counts
    }

    /// An event of the front's as the window passes it on: none for one that came before the front was the front,
    /// so selecting a tab fires nothing it did a minute ago.
    private static func seen(_ at: Date?, since frontSince: Date?) -> Date? {
        guard let at else { return nil }
        if let frontSince, at < frontSince { return nil }
        return at
    }

    private static func held(_ n: Int) -> Int { min(n, TabAgent.agentCap) }
}
