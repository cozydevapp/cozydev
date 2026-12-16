import Foundation

/// The agents of every tab as one JSON text, for smoke and measurements
/// (`COZYDEV_AGENT_STATS`): `{"0": {"waiting": "asking", "dot": "asking",
/// "phase": "asking", "app": "claude-code"}, ...}`, keyed by the tab's place in
/// the app, counted across windows. `phase` tells a failed turn and one at the
/// limit from a finish, which a scene's pictures may not. `app` is left out when the tab has none. With `hooks`,
/// the key `"hooks"` holds what became of the hook lines that came in.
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

    public static func json(_ agents: [TabAgent], at date: Date, hooks: HookCounts? = nil) -> String {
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
