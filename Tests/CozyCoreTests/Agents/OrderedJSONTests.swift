import Foundation
import Testing
@testable import CozyCore

@Suite struct OrderedJSONTests {
    @Test func roundTripKeepsOrder() throws {
        let text = "{\n  \"z\": 1,\n  \"a\": [\n    true,\n    null\n  ],\n  \"m\": {\n    \"y\": \"x\",\n    \"b\": 2\n  }\n}\n"
        #expect(try OrderedJSON.parse(text).pretty() == text)
    }

    @Test func numbersKeepTheirText() throws {
        let text = "[1.0, -0, 1e5, 2.50E+3, 12345678901234567890123]"
        let v = try OrderedJSON.parse(text)
        #expect(v == .array([.number("1.0"), .number("-0"), .number("1e5"), .number("2.50E+3"),
                             .number("12345678901234567890123")]))
    }

    @Test func badNumbersAreRefused() {
        for t in ["[01]", "[1.]", "[.5]", "[+1]", "[1e]", "[-]", "[NaN]"] {
            #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(t) }
        }
    }

    @Test func stringsRoundTripWithEscapesAndNonASCII() throws {
        let text = #"["a\"b\\c\/d\n\t\u0001", "åäö ✓ 😀", "😀", "å"]"#
        let v = try OrderedJSON.parse(text)
        #expect(v == .array([.string("a\"b\\c/d\n\t\u{1}"), .string("åäö ✓ 😀"), .string("😀"), .string("å")]))
        let out = v.pretty()
        #expect(out.contains(#""a\"b\\c/d\n\t\u0001""#))
        #expect(out.contains("åäö ✓ 😀"))
        #expect(try OrderedJSON.parse(out) == v)
    }

    @Test func loneSurrogateAndRawControlAreRefused() {
        #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(#"["\ud83d"]"#) }
        #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse("[\"a\nb\"]") }
    }

    @Test func emptyContainersPrintCompact() throws {
        #expect(try OrderedJSON.parse("{\"a\":{},\"b\":[]}").pretty() == "{\n  \"a\": {},\n  \"b\": []\n}\n")
    }

    @Test func commentsAndTrailingCommasAreRefused() {
        for t in ["// x\n{}", "{} // x", "/* x */ {}", "[1,]", "{\"a\":1,}", "{} {}", "", "  ", "{\"a\" 1}", "{a:1}"] {
            #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(t) }
        }
    }

    @Test func reasonIsPlain() {
        do { _ = try OrderedJSON.parse("[1,]"); Issue.record("should throw") }
        catch { #expect(!"\(error)".isEmpty) }
    }

    @Test func depthIsCapped() throws {
        let ok = String(repeating: "[", count: 512) + String(repeating: "]", count: 512)
        _ = try OrderedJSON.parse(ok).pretty()
        let deep = String(repeating: "[", count: 10_000)
        #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(deep) }
        let deepObjects = String(repeating: "{\"a\":", count: 10_000)
        #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(deepObjects) }
    }

    @Test func hugeStringParses() throws {
        let big = String(repeating: "x", count: 5_000_000)
        let v = try OrderedJSON.parse("[\"\(big)\"]")
        #expect(v == .array([.string(big)]))
    }

    @Test func duplicateKeysAreRefusedAtAnyDepth() {
        for t in ["{\"a\":1,\"a\":2}", "{\"x\":[{\"k\":1,\"k\":1}]}", "{\"x\":{\"y\":{\"k\":1,\"k\":2}}}"] {
            #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse(t) }
        }
        do { _ = try OrderedJSON.parse("{\"hooks\":1,\"hooks\":2}"); Issue.record("should throw") }
        catch { #expect("\(error)".contains("hooks")) }
    }
}
