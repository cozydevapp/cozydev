import AppKit
import GhosttyKit
import Testing
@testable import TerminalKit

@Suite struct ClipboardQuestionTests {
    private func content(_ mime: String, _ text: String) -> ClipboardContent {
        ClipboardContent(mime: mime, data: Data(text.utf8))
    }

    @Test func aWriteIsAskedAboutAsAWrite() {
        #expect(ClipboardConfirmation.Kind(request: GHOSTTY_CLIPBOARD_REQUEST_KITTY_WRITE) == .write)
        #expect(ClipboardConfirmation.Kind(request: GHOSTTY_CLIPBOARD_REQUEST_OSC_52_WRITE) == .write)
        #expect(ClipboardConfirmation.Kind(request: GHOSTTY_CLIPBOARD_REQUEST_KITTY_READ) == .read)
        #expect(ClipboardConfirmation.Kind(request: GHOSTTY_CLIPBOARD_REQUEST_OSC_52_READ) == .read)
        #expect(ClipboardConfirmation.Kind(request: GHOSTTY_CLIPBOARD_REQUEST_PASTE) == .paste)
    }

    @Test func aRequestTheAppDoesNotAnswerIsDenied() {
        #expect(ClipboardConfirmation.Kind(request: ghostty_clipboard_request_e(rawValue: 99)) == nil)
        #expect(ClipboardConfirmation.Kind(request: GHOSTTY_CLIPBOARD_REQUEST_LIST) == nil)
    }

    @Test func theSheetShowsEveryRepresentationAYesWouldGiveOrSet() {
        let items = [content("text/plain", "ls"), ClipboardContent(mime: "text/html", data: Data(count: 30))]
        for kind in [ClipboardConfirmation.Kind.write, .read] {
            let shown = ClipboardQuestion.make(kind, contents: items).shown
            #expect(shown.contains("ls"))
            #expect(shown.contains("text/html (30 bytes)"))
        }
        #expect(ClipboardQuestion.make(.write, contents: []).shown.contains("empties the clipboard"))
    }

    /// A write's box lists what a yes would set, so a count of the box would count the list. The count says how
    /// long the text is that a yes would write, which a long text hidden below the box's edge needs [asked for at
    /// the stop, 2026-11-27]; with no text there is no count. A paste still counts what it pastes.
    @Test func aWritesSheetCountsTheTextItWouldWriteAndNotItsList() {
        let items = [content("text/plain", "ls"), ClipboardContent(mime: "text/html", data: Data(count: 30))]
        let write = ClipboardQuestion.make(.write, contents: items).summary
        #expect(write?.contains("1 line") == true && write?.contains("2 characters") == true, "\(write ?? "nil")")
        #expect(ClipboardQuestion.make(.write, contents: [ClipboardContent(mime: "text/html", data: Data(count: 30))]).summary == nil)
        #expect(ClipboardQuestion.make(.paste, contents: [content("text/plain", "a\nb")]).summary?.contains("2 lines") == true)
    }

    /// An OSC 52 write of empty text empties the clipboard too, and the sheet must say so, not show a blank box.
    @Test func aWriteOfEmptyTextSaysItEmptiesTheClipboard() {
        #expect(ClipboardQuestion.make(.write, contents: [content("text/plain", "")]).shown.contains("empties the clipboard"))
    }

    @Test func returnNeverAnswersAllow() {
        for kind in [ClipboardConfirmation.Kind.read, .write] {
            let q = ClipboardQuestion.make(kind, contents: [content("text/plain", "x")])
            #expect(q.buttons.first == "Cancel")
            #expect(q.buttons[q.allows] == "Allow")
            #expect(q.allowed(.alertSecondButtonReturn))
            #expect(!q.allowed(.alertFirstButtonReturn))
        }
        let paste = ClipboardQuestion.make(.paste, contents: [content("text/plain", "x")])
        #expect(paste.buttons.first == "Paste")
        #expect(paste.allows == 0)
        #expect(paste.allowed(.alertFirstButtonReturn))
    }

    @Test func aSecondTextRepresentationIsListedToo() {
        let items = [content("text/plain", "ls"), content("text/plain", "rm -rf x")]
        let shown = ClipboardQuestion.make(.write, contents: items).shown
        #expect(shown.contains("ls"))
        #expect(shown.contains("text/plain (8 bytes)"))
    }

    @Test func aProgramsMimeNameIsShownWithoutControlsOrDirectionMarks() {
        let items = [content("text/plain", "ls"), content("a\u{1B}[2J\nok\u{202E}b", "x")]
        let shown = ClipboardQuestion.make(.read, contents: items).shown
        #expect(!shown.contains("\u{1B}"))
        #expect(!shown.contains("\u{202E}"))
        #expect(shown.split(separator: "\n").count == 2)
    }
}
