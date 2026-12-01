import Foundation

/// When a window's alarm moves in a saving mode (`SceneMotion.alarm`): the man's layer moves while the rest of the
/// scene stands still. A wait moves for its first `Director.sweep`; an alarm's script moves on after it, and after the
/// wait is over, for as long as its end plays and what it let go is up (`DirectorOutput.alarmTail`).
public enum AlarmMotion {
    /// Whether a window's alarm moves at `now`, and when to ask again. A beckon and a cue are as they were in
    /// `SceneView.readAlarm`; a wait moves through its first `Director.sweep`. Past it, it moves while there is
    /// a tail that does not rest; with the wait over, while there is a tail. A tail counts only when `canMove`,
    /// and is asked again after min(its seconds, `tailCheck`).
    ///
    /// Two clocks: a beckon and a cue are timed on the wall clock (`now`), a wait on the scene's day (`day`), which the
    /// remote may pin hours away from it. `again` is on the wall clock, each end at its distance from its own clock.
    public static func read(
        signals: SceneSignals, tail: (seconds: TimeInterval, rests: Bool)?, canMove: Bool, now: Date, day: Date
    ) -> (moving: Bool, again: Date?) {
        var moving = false
        var ends: [Date] = []
        if let beckon = signals.beckon, beckon.moving {
            moving = true
            ends.append(beckon.since.addingTimeInterval(Director.sweep))
        }
        if let cue = signals.beckon?.cue, let end = LightTimeline.motionEnd(cue) {
            // The gesture and the flight play to their end even where the saving mode holds the scene still. The
            // answer after them is Core Animation's and needs nothing of the scene.
            if end > now { moving = true }
            ends.append(end)
        }
        var sweeping = false
        if signals.waiting != .none, let since = signals.waitingSince {
            let left = since.addingTimeInterval(Director.sweep).timeIntervalSince(day)
            if left > 0 {
                moving = true
                sweeping = true
            }
            ends.append(now.addingTimeInterval(left))
        }
        // The tail is asked only once the wait's own motion is over: within the sweep the man moves anyway, and the
        // sweep's end asks again. A tail that rests is a question still waiting with nothing in motion; once the
        // wait is over even a resting one moves, since its end is what plays then.
        if !sweeping, canMove, let tail, tail.seconds > 0, signals.waiting == .none || !tail.rests {
            moving = true
            ends.append(now.addingTimeInterval(min(tail.seconds, tailCheck)))
        }
        return (moving, moving ? ends.filter { $0 > now }.min() : nil)
    }

    /// The longest the view goes before asking a tail again, so a tail that grows (a new thing let go) or rests is
    /// seen within it.
    public static let tailCheck: TimeInterval = 5
}
