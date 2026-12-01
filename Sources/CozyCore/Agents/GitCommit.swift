/// Whether a shell command makes a git commit, judged from its text alone. It runs in the hook's helper on
/// whatever the agent ran, so it reads the text once from start to end, keeps no more than the beginning of the
/// word it is in, and never runs a shell or touches a file. It answers yes or no, and nothing of the text leaves
/// it.
///
/// It reads the shell's quoting and nothing more of the shell, so it can be wrong both ways.
///
/// Commits it does not see: one run through `sh -c`, `eval` or an alias; one after a shell keyword or another
/// program (`if …; then git commit`, `sudo git commit`, and `env`, `time`, `xargs` or `command` before it); one
/// after an option of git's it does not know (`git -P commit`, `git --git-dir x commit`); one in a command over
/// 64 KiB; one whose message is the word `--amend` or `--dry-run` itself (`git commit -m --amend`); and one whose
/// heredoc message holds a bare `"` and, after an odd number of them, `--amend` or `--dry-run` as a word of its
/// own, since the quote ends the outer quotes for this reader (`A 5" disk and --amend here`).
///
/// What it takes for a commit and is not: `git commit --help`; an option cut short (`git commit --amen`); a
/// `git commit` after a `#` that begins a comment (`echo x # ; git commit`); and a `git commit` line in a heredoc
/// that writes a file (`cat > s.sh <<'EOF'`).
///
/// And the hook asks it only of a call that succeeded as a whole, which is not the same as a commit that did:
/// `git commit || true` is counted with nothing committed, and a commit made in a command whose later part
/// failed (`git commit -m x && git push`, the push refused) is not counted at all.
public enum GitCommit {
    /// True when one of the command's simple commands is `git … commit` and neither amends nor is a dry run.
    ///
    /// The command is cut into simple commands at `&&`, `||`, `;`, `|`, `&` and newlines that stand outside quotes,
    /// and each into words by single quotes, double quotes and a backslash before a character; quotes that never
    /// close make the rest one word. Leading `(`, `{` and `NAME=value` words are skipped. A simple command names
    /// a commit when its first word is `git`, its first word after git's own options (`-C <path>`,
    /// `-c <name=value>`, any word starting with `--`) is `commit`, and none of its words is `--amend` or
    /// `--dry-run`.
    public static func names(_ command: String) -> Bool {
        // The helper has 120 ms for everything, in a debug build too, so a command longer than any commit an
        // agent writes is not read at all.
        guard command.utf8.count <= longest else { return false }
        // Text from JSON may be Foundation's own, which is slow to walk a byte at a time: one copy makes it Swift's.
        var text = command
        text.makeContiguousUTF8()
        var reader = Reader()
        var quote = Quote.none
        var escaped = false
        for byte in text.utf8 {
            if escaped {
                escaped = false
                // A backslash before a newline joins the two lines, in double quotes too.
                if byte == newline { continue }
                // In double quotes the backslash stays unless it stands before one of these.
                if quote == .double, byte != doubleQuote, byte != backslash, byte != dollar, byte != backtick {
                    reader.add(backslash)
                }
                reader.add(byte)
                continue
            }
            switch quote {
            case .single:
                if byte == singleQuote { quote = .none } else { reader.add(byte) }
            case .double:
                if byte == doubleQuote {
                    quote = .none
                } else if byte == backslash {
                    escaped = true
                } else {
                    reader.add(byte)
                }
            case .none:
                switch byte {
                case singleQuote:
                    quote = .single
                    reader.open()
                case doubleQuote:
                    quote = .double
                    reader.open()
                case backslash:
                    escaped = true
                case space, tab, carriageReturn:
                    reader.endWord()
                case newline, semicolon, ampersand, bar:
                    // One `&` puts a command in the background and one `|` pipes it: either way the next
                    // word starts another command, as after `&&` and `||`.
                    if reader.endCommand() { return true }
                case openParen where !reader.inWord:
                    // `(git commit)`: the bracket is a word of its own, which the command's start skips.
                    reader.add(byte)
                    reader.endWord()
                case closeParen:
                    reader.endWord()
                default:
                    reader.add(byte)
                }
            }
        }
        return reader.endCommand()
    }

    /// The longest command read, in bytes. A longer one is no commit.
    static let longest = 1 << 16

    private enum Quote { case none, single, double }

    private static let newline = UInt8(ascii: "\n"), carriageReturn = UInt8(ascii: "\r")
    private static let space = UInt8(ascii: " "), tab = UInt8(ascii: "\t")
    private static let singleQuote = UInt8(ascii: "'"), doubleQuote = UInt8(ascii: "\"")
    private static let backslash = UInt8(ascii: "\\"), dollar = UInt8(ascii: "$"), backtick = UInt8(ascii: "`")
    private static let semicolon = UInt8(ascii: ";"), ampersand = UInt8(ascii: "&"), bar = UInt8(ascii: "|")
    private static let openParen = UInt8(ascii: "("), closeParen = UInt8(ascii: ")")
    private static let equals = UInt8(ascii: "="), underscore = UInt8(ascii: "_")

    /// One simple command as its words go by. Only the beginning of the word being read is held, and of the
    /// command only how far it has come towards being a commit.
    private struct Reader {
        /// Where the next word stands in the command.
        enum Place {
            /// Before the command's own first word.
            case start
            /// After `git`, among its own options.
            case gitOptions
            /// After `-C` or `-c`: the next word is that option's.
            case optionValue
            /// After `commit`.
            case commit
            /// In a command that is not a commit.
            case other
        }

        /// The longest beginning kept of a word. Every word looked for is shorter, and a variable's name
        /// longer than this is taken for a command, which is then not git.
        static let longest = 64

        var place = Place.start
        var forbidden = false
        var word: [UInt8] = []
        var cut = false
        var inWord = false

        init() { word.reserveCapacity(Self.longest) }

        /// A quote begins a word even when nothing comes of it, as `''` is a word.
        mutating func open() { inWord = true }

        mutating func add(_ byte: UInt8) {
            inWord = true
            if word.count < Self.longest { word.append(byte) } else { cut = true }
        }

        mutating func endWord() {
            guard inWord else { return }
            defer {
                word.removeAll(keepingCapacity: true)
                cut = false
                inWord = false
            }
            if isWord("--amend") || isWord("--dry-run") { forbidden = true }
            switch place {
            case .start:
                if isWord("(") || isWord("{") || isAssignment { break }
                place = isWord("git") ? .gitOptions : .other
            case .gitOptions:
                if isWord("-C") || isWord("-c") {
                    place = .optionValue
                } else if isWord("commit") {
                    place = .commit
                } else if !word.starts(with: "--".utf8) {
                    place = .other
                }
            case .optionValue:
                place = .gitOptions
            case .commit, .other:
                break
            }
        }

        /// Ends the command, and says whether it was a commit.
        mutating func endCommand() -> Bool {
            endWord()
            defer {
                place = .start
                forbidden = false
            }
            return place == .commit && !forbidden
        }

        func isWord(_ text: String) -> Bool {
            !cut && word.elementsEqual(text.utf8)
        }

        /// `NAME=value`: a letter or `_`, then letters, digits and `_`, then `=`.
        var isAssignment: Bool {
            guard let first = word.first, isLetter(first) || first == underscore else { return false }
            for byte in word.dropFirst() {
                if byte == equals { return true }
                guard isLetter(byte) || byte == underscore || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                else { return false }
            }
            return false
        }

        private func isLetter(_ byte: UInt8) -> Bool {
            (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
        }
    }
}
