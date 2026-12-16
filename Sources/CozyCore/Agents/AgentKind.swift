/// Which agent a hook's line comes from. A theme never learns it: it is for the app, which reads each agent's
/// events in its own way.
public enum AgentKind: String, CaseIterable, Sendable { case claude, codex }
