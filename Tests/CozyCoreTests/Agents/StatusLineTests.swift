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
}
