import Foundation

/// The agents of every tab as one JSON text, for smoke and measurements
/// (`COZYDEV_AGENT_STATS`): `{"0": {"waiting": "asking", "dot": "asking",
/// "phase": "asking", "app": "claude-code"}, ...}`, keyed by the tab's place in
/// the app, counted across windows. `phase` tells a failed turn and one at the
/// limit from a finish, which a scene's pictures may not. `app` is left out when the tab has none. With `hooks`,
/// the key `"hooks"` holds what became of the hook lines that came in; with `outside`, the key `"outside"` holds the
/// sessions outside any tab.
public enum AgentStats {
    /// The hook lines the app took, and those it dropped: from a process
    /// outside the tab's agent or naming no open tab, beyond a tab's rate, or
    /// not a line at all.
    public struct HookCounts: Equatable, Sendable {
        public var accepted = 0
        public var strangers = 0
        public var flooded = 0
        public var garbled = 0

        public init(accepted: Int = 0, strangers: Int = 0, flooded: Int = 0, garbled: Int = 0) {
            self.accepted = accepted
            self.strangers = strangers
            self.flooded = flooded
            self.garbled = garbled
        }
    }

    /// The sessions outside any tab: how many of their lines were taken, and each one's kind and phase, in the order
    /// they were first heard. No session's id is written.
    public struct Outside: Equatable, Sendable {
        public var accepted: Int
        public var sessions: [(kind: AgentKind, phase: HookSession.Phase)]

        public init(accepted: Int, sessions: [(kind: AgentKind, phase: HookSession.Phase)]) {
            self.accepted = accepted
            self.sessions = sessions
        }

        public static func == (a: Outside, b: Outside) -> Bool {
            a.accepted == b.accepted && a.sessions.elementsEqual(b.sessions) { $0.kind == $1.kind && $0.phase == $1.phase }
        }
    }

    /// `readings` is how many times `claude agents` has run since the app started.
    public static func json(
        _ agents: [TabAgent], at date: Date, hooks: HookCounts? = nil, outside: Outside? = nil, readings: Int? = nil
    ) -> String {
        var object: [String: Any] = [:]
        for (index, agent) in agents.enumerated() {
            var entry = [
                "waiting": name(agent.waiting(at: date)), "dot": name(agent.dot(at: date)),
                "phase": name(agent.phase(at: date)),
            ]
            if let app = agent.app { entry["app"] = app }
            object[String(index)] = entry
        }
        if let hooks {
            object["hooks"] = [
                "accepted": hooks.accepted, "strangers": hooks.strangers, "flooded": hooks.flooded,
                "garbled": hooks.garbled,
            ]
        }
        if let outside {
            object["outside"] = [
                "accepted": outside.accepted,
                "sessions": outside.sessions.map { ["kind": $0.kind.rawValue, "phase": name($0.phase)] },
            ] as [String: Any]
        }
        if let readings { object["readings"] = readings }
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    static func name(_ wait: AgentWait) -> String {
        switch wait {
        case .none: return "none"
        case .asking: return "asking"
        case .urgent: return "urgent"
        case .done: return "done"
        case .failed: return "failed"
        }
    }

    static func name(_ phase: HookSession.Phase) -> String {
        switch phase {
        case .idle: return "idle"
        case .working: return "working"
        case .asking: return "asking"
        case .done: return "done"
        case .failed: return "failed"
        case .limited: return "limited"
        }
    }

    static func name(_ dot: TabDot) -> String {
        switch dot {
        case .none: return "none"
        case .working(let kind): return kind == .none ? "working" : "working:\(kind.rawValue)"
        case .asking: return "asking"
        case .urgent: return "urgent"
        case .done: return "done"
        case .failed: return "failed"
        }
    }
}
