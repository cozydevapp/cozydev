import Darwin

/// Which process a line from outside any tab belongs to: the agent that ran the hook, found in the sender's
/// snapshot of parents.
public enum AgentProcess {
    public static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "ksh", "tcsh", "csh", "env", "nohup"]

    /// The sender's nearest parent that is not a shell; nil when the chain reaches launchd, or ends, before one.
    /// A parent the snapshot saw gone before an agent was found means none: the one gone may have been the agent,
    /// and the next one up is then the terminal, whose life is not the session's.
    public static func pid(of peer: AgentSocket.Peer) -> pid_t? {
        for (index, pid) in peer.ancestry.enumerated().dropFirst() {
            if pid <= 1 { return nil }
            var name = index < peer.commands.count ? peer.commands[index] : ""
            // A login shell's name begins with a dash.
            if name.hasPrefix("-") { name.removeFirst() }
            if name.isEmpty { return nil }
            if shells.contains(name) { continue }
            return pid
        }
        return nil
    }

    /// Whether the process with that pid now is the one the peer's snapshot saw: its start time is the same.
    /// One the snapshot did not see, or saw gone, is not.
    public static func isStill(_ pid: pid_t, in peer: AgentSocket.Peer, startOf: (pid_t) -> Double?) -> Bool {
        guard let index = peer.ancestry.firstIndex(of: pid), index < peer.started.count else { return false }
        let then = peer.started[index]
        guard then > 0, let now = startOf(pid) else { return false }
        return now == then
    }
}
