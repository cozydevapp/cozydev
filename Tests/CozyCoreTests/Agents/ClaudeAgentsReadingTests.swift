import Foundation
import Testing
@testable import CozyCore

/// `claude agents --json` as Claude Code 2.1.348 answered it while one session worked and another asked
/// (`Fixtures/claude-agents.json`, scrubbed: its names and folders are "x"). Where a test makes an answer the
/// recording did not hold, it says so.
@Suite struct ClaudeAgentsReadingTests {
    static let fixture = Bundle.module.resourceURL!.appendingPathComponent("claude-agents.json")

    let t0 = Date(timeIntervalSince1970: 1_000_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    @Test func theFixturesSessionsAreReadAndTheirNamesAndFoldersAreNot() throws {
        let entries = try #require(ClaudeAgentsReading.entries(try Data(contentsOf: Self.fixture)))
        #expect(entries == [
            .init(pid: 85921, session: "56f7e997-505c-04d2-e705-2ae2dc7a91da", status: "busy"),
            .init(pid: 88504, session: "6a01cd88-928f-72ce-5a07-005339439f70", status: "waiting",
                  waitingFor: "permission prompt"),
        ])
        #expect(entries.map(ClaudeAgentsReading.works) == [true, false])
        #expect(entries.map(ClaudeAgentsReading.waits) == [false, true])
        // Nothing of the name or the folder is in what is kept, whatever they say (made up: the recording's are "x").
        let named = Data(#"[{"pid":7,"sessionId":"s","status":"idle","name":"my-secret-project","cwd":"/Users/someone/work"}]"#.utf8)
        let kept = try #require(ClaudeAgentsReading.entries(named))
        #expect(kept == [.init(pid: 7, session: "s", status: "idle")])
        #expect(!String(describing: kept).contains("secret") && !String(describing: kept).contains("/Users"))
        // An empty list is a usable answer: nobody runs.
        #expect(ClaudeAgentsReading.entries(Data("[]".utf8)) == [])
    }

    @Test func anAnswerOfAnotherShapeIsNoSessions() {
        // Each is an answer the recording did not hold. None is read as a list, short or empty: it is no answer.
        let shapes = [
            "claude: unknown command agents",
            #"{"pid":7,"sessionId":"s","status":"busy"}"#,
            #"[{"sessionId":"s","status":"busy"}]"#,
            #"[{"pid":"7","sessionId":"s","status":"busy"}]"#,
            #"[{"pid":7,"sessionId":"s","status":"busy"},{"pid":8,"status":"busy"}]"#,
            #"[{"pid":7,"status":"busy"}]"#,
            #"[7]"#,
        ]
        for shape in shapes { #expect(ClaudeAgentsReading.entries(Data(shape.utf8)) == nil, "\(shape)") }
        // A field the app only reads beside the pid and the session, in another shape, is read as missing.
        let odd = Data(#"[{"pid":7,"sessionId":"s","status":3,"state":{"phase":"x"}}]"#.utf8)
        #expect(ClaudeAgentsReading.entries(odd) == [.init(pid: 7, session: "s")])
    }

    @Test func claudeIsRunOnlyFromTheFixedPlacesAndOnlyWhenItSaysItIsClaudeCode() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        #expect(ClaudeAgentsReading.candidates(home: home)
            == ["/Users/someone/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"])
        #expect(ClaudeAgentsReading.isClaudeCode(version: "2.1.349 (Claude Code)\n"))
        #expect(!ClaudeAgentsReading.isClaudeCode(version: "claude 1.0 (Some other program)\n"))
        #expect(!ClaudeAgentsReading.isClaudeCode(version: ""))
    }

    @Test func aFreshQuestionIsReadOftenAndAnOldOneSeldom() {
        // Asked now and never read: five seconds after the asking.
        #expect(ReadingPace.next(askingSince: at(0), lastRead: nil, now: at(0)) == at(5))
        // Read a second ago, a minute in: five seconds after that read.
        #expect(ReadingPace.next(askingSince: at(0), lastRead: at(59), now: at(60)) == at(64))
        // A read made before this question does not hurry it.
        #expect(ReadingPace.next(askingSince: at(100), lastRead: at(90), now: at(100)) == at(105))
        // Asked two minutes ago and read just now: thirty seconds after that read.
        #expect(ReadingPace.next(askingSince: at(0), lastRead: at(120), now: at(120)) == at(150))
    }

    @Test func aQuestionLeftOverNightCostsNoReadingAfterItsFirstHalfHour() {
        for lastRead in [nil, at(0), at(1700), at(1799), at(1800), at(30_000)] {
            #expect(ReadingPace.next(askingSince: at(0), lastRead: lastRead, now: at(1800)) == nil)
            #expect(ReadingPace.next(askingSince: at(0), lastRead: lastRead, now: at(36_000)) == nil)
        }
        // Nor a read that would land past it.
        #expect(ReadingPace.next(askingSince: at(0), lastRead: at(1790), now: at(1790)) == nil)
    }
}
