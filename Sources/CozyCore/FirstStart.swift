/// When cozydev puts its first-start questions.
public enum FirstStart {
    /// Whether this launch may put its questions: a plain launch does; a run with its own state only with the switch.
    public static func asks(runOnly: Bool, switchOn: Bool) -> Bool {
        !runOnly || switchOn
    }
}
