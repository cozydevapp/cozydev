/// What a program says it is doing, by the Program Status Protocol (OSC 7501).
/// `clear` is not a state of its own: it removes the record it names, and
/// every record beneath it.
public enum ProgramState: String, Sendable {
    case idle, working, blocked, done, error, clear
}

/// What a blocked program needs from the user.
public enum BlockKind: String, Sendable {
    case permission, question, auth
}

/// One OSC 7501 report, as Ghostty's parser accepted it. The parser has
/// already checked the sizes, decoded `title` and `msg` from base64 and
/// thrown out text with control characters. A report replaces its record
/// whole, so a nil value means the record no longer has it.
public struct ProgramStatusReport: Equatable, Sendable {
    public var state: ProgramState
    /// Only with `blocked`.
    public var kind: BlockKind?
    /// The record the report is about; nil is the root record, the program
    /// itself.
    public var id: String?
    public var app: String?
    public var title: String?
    public var msg: String?
    /// From 0 to 100, only with `working` or `blocked`.
    public var progress: Int?

    public init(
        state: ProgramState,
        kind: BlockKind? = nil,
        id: String? = nil,
        app: String? = nil,
        title: String? = nil,
        msg: String? = nil,
        progress: Int? = nil
    ) {
        self.state = state
        self.kind = kind
        self.id = id
        self.app = app
        self.title = title
        self.msg = msg
        self.progress = progress
    }
}
