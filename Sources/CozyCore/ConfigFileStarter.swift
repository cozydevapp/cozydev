/// The config file that Text's "Open…" makes when there is none: comment lines alone, so it changes nothing.
public enum ConfigFileStarter {
    public static let text = """
        # cozydev's config: the terminal's settings, one "key = value" a line, by Ghostty's names.
        # What is set here wins over cozydev's settings window.
        # Every key is listed at https://ghostty.org/docs/config

        """

    public enum Step: Equatable { case open, createThenOpen, sayMissing }

    /// What "Open…" does. Only a run that is the person's own makes the file; a run with its own state never
    /// creates it, and says it is missing instead.
    public static func open(exists: Bool, runOnly: Bool) -> Step {
        if exists { return .open }
        return runOnly ? .sayMissing : .createThenOpen
    }
}
