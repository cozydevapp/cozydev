import Foundation

/// The rows of the settings' agents that are not Claude Code's (`ClaudeOffer.rows`).
public enum AgentRow {
    /// Codex's row: off; in the file but not yet heard from, since Codex runs a new hook only once the person has
    /// approved it under `/hooks`; on; or a file cozydev will not touch, with why.
    public enum Codex: Equatable, Sendable { case off, waitingForApproval, on, refused(String) }

    /// The row from the hooks file, when the switch was turned on (nil when cozydev did not see it turned on) and
    /// when a Codex line was last heard. Only a line heard since the switch went on says that these hooks run.
    public static func codex(file: ClaudeSettingsFile.State, turnedOnAt: Date?, heardAt: Date?) -> Codex {
        switch file {
        case .notInstalled: return .off
        case .refused(let why): return .refused(why)
        case .installed:
            guard let heardAt else { return .waitingForApproval }
            if let turnedOnAt, heardAt < turnedOnAt { return .waitingForApproval }
            return .on
        }
    }
}
