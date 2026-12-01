/// What the context's switch in the settings window can do now. Only the decision; the app writes.
public enum MeterOffer {
    public enum Hooks: Equatable { case installed, missing }
    /// The context's answer: the old offer's, the sheet's or the switch's.
    public enum Answer: Equatable { case none, accepted, declined }
    public enum Menu: Equatable { case add, remove, reconnect }

    /// What the switch does, and nil when it is disabled: when the file cannot be read, or without the hooks,
    /// except that a wrap that is there can always be removed.
    public static func menu(hooks: Hooks, answer: Answer, meter: ClaudeSettingsFile.MeterState) -> Menu? {
        switch meter {
        case .ours: return .remove
        case .refused: return nil
        case .none, .other:
            guard hooks == .installed else { return nil }
            // Said yes, yet the status line is not ours: something replaced the wrap since.
            return answer == .accepted ? .reconnect : .add
        }
    }
}
