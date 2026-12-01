import Foundation
import Testing
@testable import CozyCore

@Suite struct GitCommitTests {
    /// The form Claude Code itself writes a commit in: the message in a heredoc inside a command substitution
    /// inside double quotes.
    static let heredoc = "git commit -m \"$(cat <<'EOF'\nA line with && and a \\\" quote\nEOF\n)\""

    /// The same form with `body` as the message. The shell takes a `<<'EOF'` body as it stands, so Claude Code
    /// writes a quote in it bare, and the reader, which knows nothing of heredocs, takes that quote for the end
    /// of the outer ones.
    static func heredoc(_ body: String, options: String = "") -> String {
        "git commit \(options)-m \"$(cat <<'EOF'\n\(body)\nEOF\n)\""
    }

    @Test func commandsThatCommit() {
        let commands = [
            // Claude Code's own commits, with what a message may hold.
            Self.heredoc("A line with && and a \" quote"),
            Self.heredoc("a \" quote"),
            Self.heredoc("Fix the \"foo\" bug"),
            Self.heredoc("Refuse \"git commit --amend\" in the hook"),
            Self.heredoc("Use `git commit --amend` less"),
            Self.heredoc("Drop $(git commit --amend) from the docs"),
            Self.heredoc("Explain it\n\n--amend is refused, and so is --dry-run\n\nCo-Authored-By: Someone <s@example.com>"),
            Self.heredoc("Explain it\n\ngit commit --amend\n"),
            // Another command before or after it, in the background or through a pipe.
            "sleep 1 & git commit -m x",
            "git commit -m x 2>&1 | tail -3",
            // Known misreads, counted though nothing was committed. The reader does not know git's options, so
            // asking for help is a commit to it; and it does not know heredocs, so a script written to a file
            // is read as if it ran.
            "git commit --help",
            "cat > s.sh <<'EOF'\ngit add .\ngit commit -m x\nEOF",
            "git commit -m x",
            "git -C /p commit -m 'x'",
            "git -c user.name=a commit -m x",
            "git add . && git commit -m x",
            "GIT_AUTHOR_DATE=x git commit -m y",
            "(cd a && git commit -m y)",
            "git commit -m \"fix; git commit --amend\"",
            Self.heredoc,
            // The shell's other ways of writing the same thing.
            "git status; git commit -m x",
            "git diff --quiet || git commit -m x",
            "git add .\ngit commit -m x",
            "(git commit -m y)",
            "{ git commit -m y; }",
            "A=1 B='two words' git --no-pager -C '/a path' -c a.b=c commit -m x",
            "git \\\n  commit -m x",
            "git commit -m 'never closed",
            "  \tgit   commit",
        ]
        for command in commands {
            #expect(GitCommit.names(command), "\(command)")
        }
    }

    @Test func commandsThatDoNot() {
        let commands = [
            "echo 'git commit'",
            "git log --grep commit",
            "git commit --amend",
            "git commit --dry-run -m x",
            Self.heredoc("Fix the \"foo\" bug", options: "--amend "),
            // Known losses: real commits that are not counted. A bare quote in the heredoc's body ends the outer
            // quotes for the reader, so a `--amend` or `--dry-run` standing as a word of its own in the message
            // after an odd number of them reads as the command's option. Reading it right would take a reader
            // that knows heredocs; a commit that plants nothing is the cheaper mistake.
            Self.heredoc("Say \"no to --dry-run now\" here"),
            Self.heredoc("A 5\" disk and --amend here"),
            "git commit-tree x",
            "gitk commit",
            "",
            String(repeating: "a", count: 1_000_000),
            // A commit named only inside quotes, or as another command's word.
            "echo \"git commit -m x\"",
            "echo git commit",
            "echo 'never closed && git commit -m x",
            "git -C commit status",
            "git -c commit status",
            "git status commit",
            "(git commit --amend)",
            "git add . && git commit --amend --no-edit",
            "git commit -m x --dry-run",
            "git",
            "git -C",
            "commit",
            "git\\ commit",
        ]
        for command in commands {
            #expect(!GitCommit.names(command), "\(command.prefix(80))")
        }
    }

    // The helper reads whatever the agent ran: none of these may crash it or hold it up.
    @Test func hostileTextIsReadToItsEndAndNoFurther() {
        // Just under the longest command read, so that each of these is walked to its end.
        let size = GitCommit.longest - 100
        let texts = [
            String(repeating: "'", count: size),
            String(repeating: "\"", count: size + 1),
            String(repeating: "\\", count: size + 1),
            String(repeating: "(", count: size),
            String(repeating: "a b ", count: size / 4),
            String(repeating: "&& ", count: size / 3),
            String(repeating: "git ", count: size / 4),
            String(repeating: "X=1 ", count: size / 4),
            String(repeating: "\u{0}\u{1B}\u{202E}\u{FFFD}é🙂", count: size / 16),
            "git commit\u{0}",
            "\\",
        ]
        for text in texts {
            #expect(!GitCommit.names(text), "\(text.prefix(16))")
        }
        // A backslash with nothing after it is nothing.
        #expect(GitCommit.names("git commit \\"))
        // A commit after many other commands is still found, and one before a long word too.
        #expect(GitCommit.names(String(repeating: "true; ", count: size / 6 - 4) + "git commit -m x"))
        #expect(GitCommit.names("git commit -m x; " + String(repeating: "a", count: size - 20)))
        #expect(GitCommit.names("git commit -m " + String(repeating: "a", count: size - 20)))
        #expect(!GitCommit.names("git commit --amend -m " + String(repeating: "a", count: size - 30)))
        // A word too long to be one of git's is not read as its beginning.
        #expect(!GitCommit.names("git commit" + String(repeating: "t", count: size - 20)))
        #expect(!GitCommit.names("git " + String(repeating: "x", count: 200) + "=1 commit"))
    }

    // The helper has 120 ms in all, so a command past the longest read is no commit, whatever it says.
    @Test func aCommandPastTheLongestIsNotRead() {
        let message = String(repeating: "a", count: GitCommit.longest)
        #expect(GitCommit.names("git commit -m " + String(message.dropLast(14))))
        #expect(!GitCommit.names("git commit -m " + String(message.dropLast(13))))
        #expect(!GitCommit.names("git commit -m x; " + String(repeating: "a", count: 1_000_000)))
        // Counted in bytes, as the helper reads them.
        #expect(!GitCommit.names("git commit -m " + String(repeating: "é", count: GitCommit.longest / 2)))
        for filler in ["a b ", "git ", "'", "\\", "&& ", "é🙂 "] {
            #expect(!GitCommit.names(String(repeating: filler, count: 1_000_000 / filler.utf8.count)))
        }
    }
}
