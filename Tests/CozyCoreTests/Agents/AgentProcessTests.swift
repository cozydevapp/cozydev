import Darwin
import Testing
@testable import CozyCore

@Suite struct AgentProcessTests {
    func peer(_ names: [String]) -> AgentSocket.Peer {
        let pids = (0..<names.count).map { pid_t(100 + $0) }
        return AgentSocket.Peer(pid: pids[0], ancestry: pids, commands: names, started: pids.map { Double($0) })
    }

    @Test func theAgentIsTheNearestParentThatIsNotAShell() {
        // The helper is run by a shell its agent started, in a shell of the terminal's.
        #expect(AgentProcess.pid(of: peer(["cozydev-hook", "sh", "claude", "zsh", "rex"])) == 102)
    }

    @Test func aSenderWhoseParentsAreShellsUpToLaunchdHasNoAgent() {
        // A hook run by hand from a shell is no agent's, and launchd is nobody's.
        var p = peer(["cozydev-hook", "zsh", "env", "bash"])
        p.ancestry.append(1)
        p.commands.append("launchd")
        p.started.append(1)
        #expect(AgentProcess.pid(of: p) == nil)
        #expect(AgentProcess.pid(of: peer(["cozydev-hook", "sh", "zsh"])) == nil)
    }

    @Test func aParentGoneBeforeTheAgentIsFoundMeansNoAgent() {
        // The one gone may have been the agent itself: the next one up is the terminal, whose life is not the
        // session's.
        #expect(AgentProcess.pid(of: peer(["cozydev-hook", "", "rex", "zsh"])) == nil)
        #expect(AgentProcess.pid(of: peer(["cozydev-hook", "sh", "", "codex"])) == nil)
    }
}
