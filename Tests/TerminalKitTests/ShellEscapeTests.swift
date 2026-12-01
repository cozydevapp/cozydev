import Foundation
import Testing
@testable import TerminalKit

@Suite struct ShellEscapeTests {
    @Test func ordinaryPathKeepsBackslashes() {
        #expect(Shell.escape("a b") == #"a\ b"#)
        #expect(Shell.escape("/Users/me/my (1).png") == #"/Users/me/my\ \(1\).png"#)
    }

    @Test func newlineIsQuotedAsAnsiC() {
        #expect(Shell.escape("a\nb") == #"$'a\nb'"#)
    }

    @Test func quoteBackslashAndControlsInsideAnsiC() {
        #expect(Shell.escape("it's\na\\b") == #"$'it\'s\na\\b'"#)
        #expect(Shell.escape("x\r\t\u{1B}\u{07}\u{7F}y") == #"$'x\r\t\e\x07\x7Fy'"#)
    }

    // A C1 control is written as its UTF-8 bytes, which every bash (3.2
    // included, which lacks \u) and zsh decode back to the same bytes.
    @Test func c1ControlIsQuotedAsItsUTF8Bytes() {
        #expect(Shell.escape("a\u{85}b") == #"$'a\xC2\x85b'"#)
        #expect(Shell.escape("/tmp/\u{9B}31m x") == #"$'/tmp/\xC2\x9B31m x'"#)
    }
}

@Suite struct DropTextTests {
    @Test func pathsAreEscapedAndJoinedBySpaces() {
        #expect(Shell.joinedPaths(["/Users/me/a file.png", "/tmp/b"]) == #"/Users/me/a\ file.png /tmp/b"#)
    }

    @Test func onePathHasNoTrailingSpace() {
        #expect(Shell.joinedPaths(["/tmp/(1).txt"]) == #"/tmp/\(1\).txt"#)
    }

    @Test func pathWithNewlineStaysOneWord() {
        #expect(Shell.joinedPaths(["/tmp/a\nb", "/tmp/c"]) == #"$'/tmp/a\nb' /tmp/c"#)
    }

    @Test func noPathsIsEmpty() {
        #expect(Shell.joinedPaths([]) == "")
    }
}

@Suite struct FirstLineTests {
    /// What `/bin/sh` is given by `words`: each word it sees, one per line.
    private func wordsTheShellSees(_ words: String) throws -> [String] {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "printf '%s\\n' " + words]
        let out = Pipe()
        shell.standardOutput = out
        try shell.run()
        shell.waitUntilExit()
        let printed = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return printed.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
    }

    /// The tab's first line runs the bundle's own script through the shell: a path with a space and a quote in it
    /// is still one word, and the line ends so the shell runs it.
    @Test func aBundlesScriptIsHandedToTheShellAsOneWord() throws {
        let path = "/Applications/My Apps/it's/cozydev.app/Contents/Resources/studio/make-theme.sh"
        let line = TerminalApp.line(runningScript: path)
        #expect(line.hasPrefix("/bin/sh "))
        #expect(line.hasSuffix("\n"))
        #expect(try wordsTheShellSees(String(line.dropFirst("/bin/sh ".count).dropLast())) == [path])
    }
}
