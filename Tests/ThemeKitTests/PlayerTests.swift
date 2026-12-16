import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// `Player`: what the player in the app's tab hands the app's hook helper, and how it takes a play from the folder.
@Suite struct PlayerTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("player-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func writePlay(in folder: URL, steps: [Moment.AgentStep]) throws {
        let play = Play(session: UUID().uuidString, restarted: Date(), steps: steps)
        try JSONEncoder().encode(play).write(to: folder.appendingPathComponent(Player.playFile), options: .atomic)
    }

    /// The app pairs a tool's end with its start by the call's id: a second tool started between them must not take
    /// the end, or the app would show the first tool running for ever.
    @Test func aToolsEndCarriesTheIdItsStartWasGiven() throws {
        var ids = PlayIDs(); let tab = UUID()
        let lines = [("PreToolUse", "Bash"), ("PreToolUse", "Read"), ("PostToolUse", "Bash")].map {
            HookLine(hookJSON: Player.hookJSON(.init(at: 0, hook: $0.0, tool: $0.1), session: "s", folder: dir, ids: &ids),
                     environment: ["COZYDEV_TAB": tab.uuidString], now: Date())!
        }
        guard case .toolStarted(let first, _, _) = lines[0].event, case .toolEnded(let ended, _, _) = lines[2].event else { Issue.record(); return }
        #expect(first == ended)
    }

    /// A subagent's stop names the oldest one still open, so the app's count of agents goes back down.
    @Test func aSubagentsStopNamesTheOldestOpenOne() throws {
        var ids = PlayIDs(); let tab = UUID()
        let events = ["SubagentStart", "SubagentStart", "SubagentStop", "SubagentStop"].map {
            HookLine(hookJSON: Player.hookJSON(.init(at: 0, hook: $0), session: "s", folder: dir, ids: &ids),
                     environment: ["COZYDEV_TAB": tab.uuidString], now: Date())!.event
        }
        guard case .agentStarted(let a) = events[0], case .agentStarted(let b) = events[1],
            case .agentStopped(let c) = events[2], case .agentStopped(let d) = events[3]
        else { Issue.record(); return }
        #expect(a != b && c == a && d == b)
    }

    @Test func aContextStepIsReadAsTheMetersFill() throws {
        let line = HookLine(statusJSON: Player.statusJSON(percent: 23, session: "s"), environment: ["COZYDEV_TAB": UUID().uuidString], now: Date())
        guard case .status(_, let percent?, _)? = line?.event else { Issue.record(); return }
        #expect(percent == 23)
    }

    @Test func aPlayIsTakenOnce() throws {
        try writePlay(in: dir, steps: [.init(at: 1, hook: "Stop")])
        #expect(try Player.take(folder: dir)?.get().steps.count == 1)
        #expect(Player.take(folder: dir) == nil)
    }

    /// The player is the last guard before the terminal: a report that would write a title or a clipboard is
    /// refused there too, whoever wrote play.json.
    @Test func aPlayThatFailsLintIsRefusedByThePlayerToo() throws {
        try writePlay(in: dir, steps: [.init(at: 1, report: "\u{1B}]0;x\u{07}")])
        guard case .failure(let refusal)? = Player.take(folder: dir) else { Issue.record(); return }
        #expect(refusal.message.contains("step 0"))
    }
}
