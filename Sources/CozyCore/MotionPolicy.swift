import Foundation

/// The design's "Rörelse": whether the scene may move at all.
public enum MotionSetting: String, CaseIterable, Sendable {
    case full
    /// "Stilla": a still image, which meets WCAG 2.2.2. The design's third
    /// choice, "lugn", is left out: the scene moves at
    /// 24 frames a second or stands still.
    case still
}

/// The design's "Sparläge": when the scene may move without the user
/// watching closely.
public enum SavingMode: String, CaseIterable, Sendable {
    /// Moves with the window behind and on battery; stops after 20 minutes
    /// without input.
    case full
    /// The default [mitt]: moves only while the window is in front, the Mac
    /// is on power and the user is there.
    case saver
}

/// How hot the Mac is, in the order of `ProcessInfo.ThermalState`.
public enum Thermal: Int, Comparable, Sendable {
    case nominal, fair, serious, critical

    public static func < (a: Thermal, b: Thermal) -> Bool { a.rawValue < b.rawValue }
}

/// Everything the policy looks at, gathered by the caller. The defaults are
/// a Mac that is plugged in, cool, and in use with the window in front.
public struct MotionInputs: Equatable, Sendable {
    public var motion: MotionSetting = .full
    public var saving: SavingMode = .saver
    /// The pause key (View > Pause Motion) is on.
    public var paused = false
    /// The window is on screen: not hidden, minimised, covered or on
    /// another Space.
    public var windowVisible = true
    /// cozydev is the active app and this is its key window [mitt].
    public var windowInFront = true
    public var onBattery = false
    /// macOS's Low Power Mode.
    public var lowPowerMode = false
    public var thermal: Thermal = .nominal
    /// Seconds since the user's last input anywhere on the Mac [mitt].
    public var idleSeconds: TimeInterval = 0
    /// The window's alarm moves (`AlarmMotion.read`): a tab of this window
    /// needs the user and its alarm is in its first 5 minutes
    /// (`Director.sweep`), or the theme's alarm script still plays, past them
    /// while he does more than hold his light and after the wait until its end
    /// has played and what he let go is gone. The man may move then while the
    /// rest of the scene stands still.
    public var alarmMoving = false
    /// The view is a surface outside the terminal: it follows `SavingMode.full`
    /// whatever `saving` holds.
    public var outside = false

    public init() {}
}

/// What the scene does with the next frame.
public enum SceneMotion: Equatable, Sendable {
    /// Draw nothing at all. A window nobody can see costs nothing.
    case hidden
    /// A still image, redrawn once a minute to follow the clock [mitt].
    case still
    /// At 24 frames a second, each layer at its own cadence. `light` is the
    /// lighter scene on battery: it drops the clouds and keeps everything
    /// that keeps the text readable.
    case moving(light: Bool)
    /// The still image, except the man's layer, which moves at 24 frames a
    /// second: the saving mode would hold the scene still, but a tab needs
    /// the user and he climbs to it.
    case alarm
}

extension SceneMotion {
    /// Every layer moves at its own cadence, so the next frames draw any
    /// change of signals by themselves. In still and in the alarm a change
    /// is drawn only when the view looks at every layer again.
    public var movesEveryLayer: Bool {
        if case .moving = self { return true }
        return false
    }
}

/// The rules for when the scene moves, stands still or draws nothing.
///
/// A pure function of its inputs, so every row of the design's tables is a
/// test. The alarm is the one thing that may move while the saving mode
/// holds the scene still; what the user, the pause key, the heat or Low
/// Power Mode holds still stays still.
public enum MotionPolicy {
    /// Without input for this long, the scene stops in `full`.
    public static let awayInFull: TimeInterval = 20 * 60
    /// Without input for this long, the scene stops in `saver`, as in
    /// solar-clawd's `spar` [mitt].
    public static let awayInSaver: TimeInterval = 5 * 60

    /// The motion setting from `UserDefaults`. A stored choice wins; with
    /// none, macOS's Reduce Motion starts cozydev in still. The dropped
    /// "calm" and anything unknown read as full.
    public static func motion(stored: String?, reduceMotion: Bool) -> MotionSetting {
        guard let stored else { return reduceMotion ? .still : .full }
        return MotionSetting(rawValue: stored) ?? .full
    }

    /// The saving mode from `UserDefaults`; `saver` unless `full` is stored.
    public static func saving(stored: String?) -> SavingMode {
        stored.flatMap(SavingMode.init(rawValue:)) ?? .saver
    }

    public static func decide(_ inputs: MotionInputs) -> SceneMotion {
        // "Nothing is drawn while a window is hidden": beats every choice.
        guard inputs.windowVisible else { return .hidden }

        // Stops that hold in both saving modes. The user's own "stilla" and
        // the pause key come first; a seriously warm Mac gets a still image
        // in place of the design's halved cadence [mitt]; Low Power Mode
        // gives a still image as the foundation says [mitt].
        if inputs.motion == .still || inputs.paused { return .still }
        if inputs.thermal >= .serious { return .still }
        if inputs.lowPowerMode { return .still }

        // Where the saving mode holds the scene still, a moving alarm still
        // moves the man.
        let saved: SceneMotion = inputs.alarmMoving ? .alarm : .still
        // A surface outside the terminal moves as `full` lets it, whatever mode is chosen.
        switch inputs.outside ? .full : inputs.saving {
        case .full:
            // Moves with the window behind and on battery, but not for
            // someone who has been away for 20 minutes.
            if inputs.idleSeconds >= awayInFull { return saved }
        case .saver:
            // Moves only while the window is in front, the Mac is on power
            // and the user is there [mitt on "in front" and "there"].
            if !inputs.windowInFront || inputs.onBattery || inputs.idleSeconds >= awayInSaver {
                return saved
            }
        }

        // On battery the lighter scene (reachable only in full).
        return .moving(light: inputs.onBattery)
    }

    /// Whether everyday motion can be counted on to come back to a window's scene: it has it now, or the window
    /// not being in front (behind another, hidden, on another Space) is all that keeps it from it. The question
    /// is put to the policy itself, with the window in front and nothing else changed: would the scene move at
    /// its own cadences then, with `forced` (the remote's motion) and the guard's `level` applied as the view
    /// applies them, and Reduce Motion off? Whatever else holds the scene still (Motion "Stilla", the pause key,
    /// Low Power Mode, heat, the guard, the saver mode on battery, nobody at the Mac) may hold it for hours.
    public static func everydayCanReturn(
        _ inputs: MotionInputs, reduceMotion: Bool, forced: SceneMotion? = nil, level: GPUGuard.Level = .full
    ) -> Bool {
        var could = inputs
        could.windowVisible = true
        could.windowInFront = true
        let motion = level.applied(to: forced ?? decide(could), alarmMoving: could.alarmMoving)
        return motion.movesEveryLayer && !reduceMotion
    }
}
