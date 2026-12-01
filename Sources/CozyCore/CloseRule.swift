/// When closing a tab, a window or the app must ask first: when any of the
/// terminals it would end still runs a program, as in Ghostty. An idle shell
/// closes without a word.
public enum CloseRule {
    /// One value per terminal that would close, true when that terminal
    /// would lose a running program.
    public static func needsConfirmation(surfacesNeedingConfirm: [Bool]) -> Bool {
        surfacesNeedingConfirm.contains(true)
    }
}
