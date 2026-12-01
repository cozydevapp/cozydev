import Foundation
import Testing
@testable import CozyCore

@Suite struct LinkRuleTests {
    private func decide(_ text: String) -> LinkRule.Action {
        LinkRule.action(for: URL(string: text)!)
    }

    @Test func webLinksOpen() {
        #expect(decide("http://example.com/a?b=c") == .open)
        #expect(decide("https://example.com") == .open)
        #expect(decide("HTTPS://EXAMPLE.COM") == .open)
    }

    @Test func aWebLinkThatHidesPartOfItselfIsAskedAbout() {
        #expect(decide("https://example.com/%E2%80%AEgro.elpmaxe") == .ask)
        #expect(decide("https://example.com/?q=%E2%80%AEx") == .ask)
        #expect(decide("https://example.com/a%0Ab") == .ask)
        #expect(decide("mailto:a%E2%80%8B@example.com") == .ask)
        #expect(decide("https://example.com/%FF%E2%80%AEx") == .ask)
        #expect(decide("https://example.com/caf%C3%A9") == .open)
        #expect(decide("https://example.com/new?body=a%0Ab") == .open)
        #expect(decide("mailto:a@example.com?body=a%0Ab") == .open)
        #expect(decide("https://example.com/%3F%0Ab") == .ask)
        #expect(decide("https://example.com/#a%0Ab") == .open)
    }

    @Test func mailOpens() {
        #expect(decide("mailto:someone@example.com") == .open)
    }

    @Test func localFileIsRevealed() {
        #expect(decide("file:///Users/me/run.sh") == .reveal)
        #expect(decide("file://localhost/tmp/a") == .reveal)
        #expect(decide("file://localhost/tmp/x") == .reveal)
        #expect(decide("file://LOCALHOST/tmp/x") == .reveal)
        #expect(decide("file:/tmp/x") == .reveal)
        #expect(LinkRule.action(for: URL(fileURLWithPath: "/tmp/a file.png")) == .reveal)
    }

    @Test func customSchemesAsk() {
        #expect(decide("x-foo://bar") == .ask)
        #expect(decide("vscode://file/tmp/a") == .ask)
        #expect(decide("ssh://host") == .ask)
    }

    @Test func javascriptAsks() {
        #expect(decide("javascript:alert(1)") == .ask)
    }

    // Forms of a trusted scheme that a handler could read in more than one
    // way are not trusted.
    @Test func oddFormsOfTrustedSchemesAsk() {
        #expect(decide("https:relative/path") == .ask)
        #expect(decide("mailto:") == .ask)
    }

    // A file on another host is never opened, not even after asking.
    @Test func fileOnAnotherHostIsRefused() {
        #expect(decide("file://otherhost/x.command") == .refuse)
        #expect(decide("file://otherhost/share/a") == .refuse)
        #expect(decide("FILE://192.168.1.5/x.app") == .refuse)
    }

    @Test func displayIsTheWholeURL() {
        let text = "x-foo://bar/" + String(repeating: "a", count: 300) + "?q=1#frag"
        #expect(LinkRule.displayString(for: URL(string: text)!) == text)
    }

    // Characters that could hide or reorder part of the URL in the sheet are
    // named instead.
    @Test func displayNamesInvisibleCharacters() {
        #expect(LinkRule.displayString(text: "x-foo://a/\u{202E}gpj.exe\u{200B}\u{85}\u{2028}") ==
            "x-foo://a/<U+202E>gpj.exe<U+200B><U+0085><U+2028>")
    }
}
