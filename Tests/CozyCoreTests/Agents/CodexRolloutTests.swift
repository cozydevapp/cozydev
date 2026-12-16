import Foundation
import Testing
@testable import CozyCore

/// Codex's rollout as codex-cli 0.178.0 wrote it (`Fixtures/codex-rollout.jsonl`, scrubbed). Where a test makes a line
/// the recording did not hold, it says so.
@Suite struct CodexRolloutTests {
    static let fixture = Bundle.module.resourceURL!.appendingPathComponent("codex-rollout.jsonl")

    func lines() throws -> [[String: Any]] {
        let text = try String(contentsOf: Self.fixture, encoding: .utf8)
        return try text.split(separator: "\n").map { try #require(try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]) }
    }

    func data(_ objects: [[String: Any]]) throws -> Data {
        var data = Data()
        for object in objects {
            data += try JSONSerialization.data(withJSONObject: object)
            data += Data("\n".utf8)
        }
        return data
    }

    /// The fixture's last `token_count` line, as an object to change.
    func lastTokenCount() throws -> [String: Any] {
        try #require(try lines().last { ($0["payload"] as? [String: Any])?["type"] as? String == "token_count" })
    }

    func found(_ data: Data, from start: CodexRollout.Found = .init()) -> CodexRollout.Found {
        var found = start
        CodexRollout.read(data, into: &found)
        return found
    }

    @Test func theFixturesWindowsAndFillAreFound() throws {
        let found = found(try Data(contentsOf: Self.fixture))
        #expect(found.usage.five == UsageWindow(used: 74, resetsAt: Date(timeIntervalSince1970: 1_797_452_146)))
        #expect(found.usage.week == UsageWindow(used: 12, resetsAt: Date(timeIntervalSince1970: 1_798_038_946)))
        // The last request's 14 029 tokens of a window of 258 400.
        #expect(found.percent == 5)
        #expect(!found.limited)
        // Nothing read finds nothing.
        #expect(self.found(Data()) == CodexRollout.Found())
    }

    @Test func theLimitIsReadFromTheRolloutsOwnFieldWhileItStands() throws {
        // Made: the recording never met the limit, so its last line is given `rate_limit_reached_type` as P10 saw
        // the field's name, with the five hours full.
        var line = try lastTokenCount()
        var payload = try #require(line["payload"] as? [String: Any])
        var limits = try #require(payload["rate_limits"] as? [String: Any])
        limits["rate_limit_reached_type"] = "primary"
        limits["primary"] = ["resets_at": 1_797_452_146, "used_percent": 100.0, "window_minutes": 300]
        payload["rate_limits"] = limits
        line["payload"] = payload
        let limited = found(try data([line]))
        #expect(limited.limited && limited.usage.five?.used == 100)
        // A later line in which the field is empty again says the limit is no longer met.
        let after = found(try data([line, try lastTokenCount()]))
        #expect(!after.limited)
    }

    @Test func aLineOfAnotherShapeChangesNothing() throws {
        let start = found(try Data(contentsOf: Self.fixture))
        // Made: each line below is the fixture's last `token_count` with one thing changed, or a plan as Codex's
        // `update_plan` call would be written, which the recording did not hold.
        var other = try lastTokenCount()
        var payload = try #require(other["payload"] as? [String: Any])
        var limits = try #require(payload["rate_limits"] as? [String: Any])
        limits["primary"] = ["resets_at": 1_797_000_000, "used_percent": 99.0, "window_minutes": 300]
        payload["rate_limits"] = limits
        // A fill of a half, so that a line read in part would show.
        payload["info"] = ["last_token_usage": ["total_tokens": 129_200], "model_context_window": 258_400]
        other["payload"] = payload
        #expect(found(try data([other]), from: start) != start)
        let whole = try JSONSerialization.data(withJSONObject: other)
        var cut = Data(whole.prefix(whole.count / 2))
        cut += Data("\n".utf8)

        var noLimits = other, noLimitsPayload = payload
        noLimitsPayload["rate_limits"] = nil
        noLimits["payload"] = noLimitsPayload

        var text = other, textPayload = payload, textLimits = limits
        textLimits["primary"] = ["resets_at": 1_797_000_000, "used_percent": "99", "window_minutes": 300]
        textPayload["rate_limits"] = textLimits
        text["payload"] = textPayload

        let plan: [String: Any] = [
            "type": "response_item",
            "payload": ["type": "function_call", "name": "update_plan", "arguments": "{\"plan\":\"not a list\"}"],
        ]
        for bad in [cut, try data([noLimits]), try data([text]), try data([plan]), Data("not json\n".utf8)] {
            #expect(found(bad, from: start) == start)
        }
    }

    @Test func theSessionsFileIsFoundByItsIdAndTheNewestWins() throws {
        let sessions = URL(fileURLWithPath: "/sessions")
        let name = try String(contentsOf: Self.fixture.deletingLastPathComponent().appendingPathComponent("codex-rollout.name"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let id = "26d21fde-ce2a-878b-2a81-08a2a70f6c23"
        #expect(name.hasSuffix("-\(id).jsonl"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 9)))
        let folders: [String: [String]] = [
            "/sessions/2026/12/17": ["rollout-2026-12-17T08-00-00-\(id).jsonl", "rollout-2026-12-17T08-30-00-other.jsonl",
                                     "rollout-2026-12-17T08-40-00-x\(id).jsonl"],
            "/sessions/2026/12/16": [name, "rollout-2026-12-16T09-00-00-older.jsonl"],
            "/sessions/2026/12/14": ["rollout-2026-12-14T09-00-00-old.jsonl"],
        ]
        var asked: [String] = []
        func names(_ url: URL) -> [String] {
            asked.append(url.path)
            return folders[url.path] ?? []
        }
        #expect(CodexRollout.file(for: id, in: sessions, at: now, names: names)?.path == "/sessions/2026/12/17/rollout-2026-12-17T08-00-00-\(id).jsonl")
        #expect(CodexRollout.file(for: "older", in: sessions, at: now, names: names)?.path == "/sessions/2026/12/16/rollout-2026-12-16T09-00-00-older.jsonl")
        // Only today's and yesterday's folders are looked in.
        #expect(CodexRollout.file(for: "old", in: sessions, at: now, names: names) == nil)
        #expect(Set(asked) == ["/sessions/2026/12/17", "/sessions/2026/12/16"])
    }

    @Test func nothingButNumbersIsKeptOfAPlan() throws {
        // Made: a plan as Codex's `update_plan` call would be written, with every step's text SECRET. Since no
        // session offers the tool (P9), no plan is read from the rollout at all, and nothing of one is kept.
        let arguments = try String(decoding: JSONSerialization.data(withJSONObject: [
            "explanation": "SECRET",
            "plan": [["step": "SECRET", "status": "completed"], ["step": "SECRET", "status": "in_progress"]],
        ]), as: UTF8.self)
        let plan: [String: Any] = [
            "type": "response_item",
            "payload": ["type": "function_call", "name": "update_plan", "arguments": arguments, "call_id": "SECRET"],
        ]
        let found = found(try data([plan, try lastTokenCount()]))
        #expect(found.usage.five?.used == 74)
        func strings(_ value: Any) -> [String] {
            if let text = value as? String { return [text] }
            return Mirror(reflecting: value).children.flatMap { strings($0.value) }
        }
        #expect(strings(found).isEmpty)
        #expect(!String(describing: found).contains("SECRET"))
    }
}
