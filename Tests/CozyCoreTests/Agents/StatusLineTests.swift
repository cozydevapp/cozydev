import Foundation
import Testing
@testable import CozyCore

@Suite struct StatusLineTests {
    @Test func theShortLineNamesTheModelAndThePercent() {
        func short(_ json: String) -> String { StatusLine.fallback(statusJSON: Data(json.utf8)) }
        #expect(short(#"{"model":{"display_name":"Opus 5.5"},"context_window":{"used_percentage":37}}"#) == "Opus 5.5 · 37 % context")
        #expect(short(#"{"model":{"display_name":"Opus 5.5"},"context_window":{"used_percentage":null}}"#) == "Opus 5.5")
        #expect(short(#"{"context_window":{"used_percentage":37}}"#) == "37 % context")
        #expect(short("not json") == "")
        // A name is plain text: no control characters reach the terminal, and it is cut at 40 characters.
        #expect(short(#"{"model":{"display_name":"A\u001b[31mB\u009bC"}}"#) == "A[31mBC")
        #expect(short(#"{"model":{"display_name":"\#(String(repeating: "x", count: 60))"}}"#).count == 40)
    }

    // The status line's `rate_limits` was not recorded (the recording's account showed none), so these readings are
    // made in the shape Claude Code's documentation gives: `rate_limits.five_hour` and `seven_day`, each with
    // `used_percentage` from 0 to 100 and `resets_at` in seconds since 1970.

    static func status(_ fields: [String: Any]) -> Data {
        var json: [String: Any] = ["session_id": "abc-1", "model": ["display_name": "Opus 5.5"], "cwd": "/x"]
        json.merge(fields) { $1 }
        return try! JSONSerialization.data(withJSONObject: json)
    }

    static func line(_ fields: [String: Any], environment: [String: String] = [:]) -> HookLine? {
        HookLine(statusJSON: status(fields), environment: environment, now: Date(timeIntervalSince1970: 5))
    }

    static let limits: [String: Any] = [
        "five_hour": ["used_percentage": 23.6, "resets_at": 1_762_510_000],
        "seven_day": ["used_percentage": 41, "resets_at": 1_762_900_000],
    ]

    @Test func aReadingCarriesBothWindows() throws {
        let both = UsageWindows(
            five: UsageWindow(used: 24, resetsAt: Date(timeIntervalSince1970: 1_762_510_000)),
            week: UsageWindow(used: 41, resetsAt: Date(timeIntervalSince1970: 1_762_900_000)))
        let line = try #require(Self.line(["context_window": ["used_percentage": 37], "rate_limits": Self.limits]))
        #expect(line.event == .status(session: "abc-1", percent: 37, usage: both))
        // From outside a tab as from one, and across the wire.
        #expect(line.origin == .outside && line.kind == .claude && line.session == "abc-1")
        #expect(HookLine(line: line.line) == line)
        let tab = UUID()
        #expect(Self.line(["rate_limits": Self.limits], environment: ["COZYDEV_TAB": tab.uuidString])?.origin == .tab(tab))
    }

    @Test func aReadingWithoutWindowsOrFillIsNoLine() throws {
        #expect(Self.line([:]) == nil)
        #expect(Self.line(["context_window": ["used_percentage": NSNull()], "rate_limits": [String: Any]()]) == nil)
        // Either half alone is a reading.
        let windows = try #require(Self.line(["context_window": ["used_percentage": NSNull()], "rate_limits": Self.limits]))
        guard case .status(_, nil, let usage) = windows.event else { Issue.record("\(windows.event)"); return }
        #expect(usage.five != nil && usage.week != nil)
        #expect(Self.line(["context_window": ["used_percentage": 37]])?.event
            == .status(session: "abc-1", percent: 37, usage: UsageWindows()))
        // Without a session there is nothing to keep it under.
        var json = try JSONSerialization.jsonObject(with: Self.status(["rate_limits": Self.limits])) as! [String: Any]
        json["session_id"] = nil
        #expect(HookLine(statusJSON: try JSONSerialization.data(withJSONObject: json), environment: [:], now: Date()) == nil)
    }

    @Test func aWindowOver100OrWithNoResetIsHeldOrLeftOpen() {
        func five(_ window: Any) -> UsageWindow? { StatusLine.usage(in: ["rate_limits": ["five_hour": window]]).five }
        #expect(five(["used_percentage": 140, "resets_at": 1_762_510_000]) == UsageWindow(used: 100, resetsAt: Date(timeIntervalSince1970: 1_762_510_000)))
        #expect(five(["used_percentage": -3, "resets_at": 1_762_510_000])?.used == 0)
        #expect(five(["used_percentage": 99.6]) == UsageWindow(used: 100, resetsAt: nil))
        // A reset that is not a time leaves the window open; a use that is not a number is no window.
        for reset: Any in ["soon", true, -5, 0, Double.infinity, NSNull()] {
            #expect(five(["used_percentage": 12, "resets_at": reset]) == UsageWindow(used: 12, resetsAt: nil), "\(reset)")
        }
        for used: Any in ["12", true, NSNull(), Double.nan] {
            #expect(five(["used_percentage": used, "resets_at": 1_762_510_000]) == nil, "\(used)")
        }
        #expect(five("12") == nil)
        #expect(StatusLine.usage(in: ["rate_limits": "x"]).isEmpty)
        #expect(StatusLine.usage(in: [:]).isEmpty)
    }
}
