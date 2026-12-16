/// The decisions of the one sheet that asks about Claude Code, and of the pane's hooks and context switches.
public enum ClaudeOffer {
    /// What the sheet's boxes say. The colours stand apart from the other two (`ClaudeColors`).
    public struct Picks: Equatable, Sendable {
        public var tools: Bool
        public var context: Bool
        public var colors: Bool
        public init(tools: Bool, context: Bool, colors: Bool) {
            self.tools = tools
            self.context = context
            self.colors = colors
        }
    }

    /// A row's state. `onWithMore` is the tools' row over hooks written before the newer events: on, with new
    /// signals to turn on.
    public enum Row: Equatable, Sendable { case off, on, onWithMore, takenOver, refused(String) }

    /// Context needs the tools: without them it is off, and its box is disabled.
    public static func settled(_ picks: Picks) -> Picks {
        var settled = picks
        if !settled.tools { settled.context = false }
        return settled
    }

    /// "Continue" with nothing ticked is "Not Now".
    public static func isNotNow(_ picks: Picks) -> Bool { !picks.tools && !picks.context && !picks.colors }

    /// The sheet comes once, to someone who has answered none of cozydev's offers about Claude Code and used
    /// no switch in the pane, while the hooks are not in.
    public static func due(answered: String?, hooksOffer: String?, meterOffer: String?, hooks: ClaudeSettingsFile.State) -> Bool {
        answered == nil && hooksOffer == nil && meterOffer == nil && hooks == .notInstalled
    }

    /// The pane's two rows. A status line that is another's is "taken over" only for someone who said yes to
    /// the context: the file alone cannot tell that from a status line that was always theirs. Hooks that are in
    /// but not `complete` (`ClaudeSettings.isComplete`) have new signals to offer.
    public static func rows(hooks: ClaudeSettingsFile.State, meter: ClaudeSettingsFile.MeterState, saidYesToContext: Bool, complete: Bool = true) -> (tools: Row, context: Row) {
        let tools: Row
        switch hooks {
        case .installed: tools = complete ? .on : .onWithMore
        case .notInstalled: tools = .off
        case .refused(let why): tools = .refused(why)
        }
        let context: Row
        switch meter {
        case .ours: context = .on
        case .none: context = .off
        case .other: context = saidYesToContext ? .takenOver : .off
        case .refused(let why): context = .refused(why)
        }
        return (tools, context)
    }

    /// Writes what the settled picks ask of the file: the hooks, then the status line's wrap.
    public static func write(_ picks: Picks, to file: ClaudeSettingsFile, helper: String) throws {
        let picks = settled(picks)
        if picks.tools { _ = try file.install(helper: helper) }
        if picks.context { _ = try file.wrapStatusLine(helper: helper) }
    }
}
