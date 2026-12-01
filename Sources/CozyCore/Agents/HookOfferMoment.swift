import Foundation

/// When the hooks' offer may be made: as a tab Claude Code has reported in turns into `done`, a natural pause.
/// Never at Claude's first report, its `idle` at launch, when the user starts typing a first prompt and a Return
/// would answer the sheet unread. Only root reports count; a subagent's record finishing is not the agent's.
public struct HookOfferMoment: Sendable {
    /// The app Claude Code names itself by in its reports.
    public static let claudeCode = "claude-code"

    /// Tabs whose last word on their program came from Claude Code.
    private var claude: Set<UUID> = []
    /// What each tab's root last reported.
    private var last: [UUID: ProgramState] = [:]

    public init() {}

    /// Takes a report for `tab` and says whether this is a moment to offer. A report from another app, or a
    /// `clear`, ends the tab's being Claude's; a report without an app leaves it as it was.
    public mutating func report(_ r: ProgramStatusReport, tab: UUID) -> Bool {
        guard r.id == nil else { return false }
        if r.state == .clear {
            claude.remove(tab)
        } else if let app = r.app {
            if app == Self.claudeCode { claude.insert(tab) } else { claude.remove(tab) }
        }
        let before = last[tab]
        last[tab] = r.state
        return claude.contains(tab) && r.state == .done && before != .done
    }

    /// The tab has closed.
    public mutating func forget(_ tab: UUID) {
        claude.remove(tab)
        last[tab] = nil
    }
}
