import Testing
@testable import TerminalKit

@Suite struct ClipboardPreviewTests {
    @Test func escapeIsAPicture() {
        #expect(ClipboardPreview.render("a\u{1B}[31mb") == "a\u{241B}[31mb")
    }

    @Test func carriageReturnShowsBeforeTheLineBreak() {
        #expect(ClipboardPreview.render("one\r\ntwo") == "one\u{240D}\ntwo")
        #expect(ClipboardPreview.render("a\rb") == "a\u{240D}b")
    }

    @Test func otherControlsAndDeleteArePictures() {
        #expect(ClipboardPreview.render("\u{00}\u{07}\t\u{7F}") == "\u{2400}\u{2407}\u{2409}\u{2421}")
    }

    @Test func formatCharactersAreNamed() {
        #expect(ClipboardPreview.render("a\u{202E}b") == "a<U+202E>b")
        #expect(ClipboardPreview.render("a\u{200B}b") == "a<U+200B>b")
        #expect(ClipboardPreview.render("\u{2066}x\u{2069}") == "<U+2066>x<U+2069>")
    }

    @Test func c1ControlsAreNamed() {
        #expect(ClipboardPreview.render("a\u{85}b\u{9B}") == "a<U+0085>b<U+009B>")
    }

    @Test func counts() {
        #expect(ClipboardPreview.counts("echo a\necho b\n") == (lines: 2, characters: 14))
        // CR LF is one character to a reader.
        #expect(ClipboardPreview.counts("one\r\ntwo") == (lines: 2, characters: 7))
        #expect(ClipboardPreview.counts("single") == (lines: 1, characters: 6))
        #expect(ClipboardPreview.counts("") == (lines: 0, characters: 0))
    }
}
