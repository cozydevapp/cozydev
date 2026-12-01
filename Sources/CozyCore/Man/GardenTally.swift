import Foundation

/// One window's count of the day's garden: what stands, what waits for him, and when he last set off.
///
/// Every commit seen, up to a full garden, is in exactly one of three: it stands, it rises, or it waits. A
/// commit only ever moves from waiting to rising to standing, so none is lost and none comes up twice; a count
/// that falls (a new day) is the one thing that takes any away.
struct GardenTally: Equatable {
    /// What the window shows; nil until the first count is seen.
    private(set) var show: GardenShow?
    /// The commits seen that neither stand nor rise.
    private(set) var waiting = 0
    /// The oldest waiting commit's moment; nil with nothing waiting, or when that commit had none.
    private(set) var waitingSince: Date?
    private(set) var lastSetOff: Date?
    /// When a count was last seen: the window was drawn then.
    private var seenAt: Date?

    /// Takes the app's count. The first count seen stands as it is (`up` of the signals in place of it, when
    /// given); a higher one adds to `waiting`; a lower one is shown at once with nothing rising or waiting. A
    /// count seen more than `conjureGap` after the one before it (a window that was not drawn) stands at once.
    /// It is called on every update the director is asked for, with an unchanged count too: the time since the
    /// last call is how a window that was not drawn is told.
    /// Counts are held to a full garden, so past it nothing waits.
    mutating func see(commits: Int, up: Int?, commitAt: Date?, at date: Date) {
        let commits = min(max(commits, 0), GardenState.full)
        defer { seenAt = date }
        guard var show else {
            let up = min(max(up ?? commits, 0), commits)
            self.show = GardenShow(up: up)
            wait(commits - up, since: commitAt)
            return
        }
        let seen = (show.rising?.to ?? show.up) + waiting
        let undrawn = seenAt.map { date.timeIntervalSince($0) > OwnScripts.conjureGap } ?? false
        if undrawn || commits < seen {
            show.up = commits
            show.rising = nil
            self.show = show
            waiting = 0
            waitingSince = nil
        } else {
            wait(commits - seen, since: commitAt)
        }
    }

    /// `more` commits join the waiting. The moment kept is the oldest one's: the first to wait gives it.
    private mutating func wait(_ more: Int, since commitAt: Date?) {
        guard more > 0 else { return }
        if waiting == 0 { waitingSince = commitAt }
        waiting += more
    }

    /// Something waits, and he has not set off within `conjureEvery`. A clock that has gone back to before he
    /// set off does not hold him.
    func wantsHim(at date: Date) -> Bool {
        guard waiting > 0 else { return false }
        guard let lastSetOff else { return true }
        let since = date.timeIntervalSince(lastSetOff)
        return since >= OwnScripts.conjureEvery || since < 0
    }

    /// The waiting has lasted `conjureGrace`, or its moment is not behind `date` by a sane amount: there is
    /// none, or it is more than a second ahead (a clock that jumped). False with nothing waiting.
    func waitedOut(at date: Date) -> Bool {
        guard waiting > 0 else { return false }
        guard let waitingSince else { return true }
        let waited = date.timeIntervalSince(waitingSince)
        return !(waited >= -1 && waited < OwnScripts.conjureGrace)
    }

    mutating func setOff(at date: Date) {
        lastSetOff = date
    }

    /// Everything that waits begins to rise at `t`, with `conjureStep(waiting:)` between them. While an earlier
    /// rising has not settled this does nothing and the waiting stay waiting: they rise after `settle`. At a
    /// `t` that is no number they stand at once, since no time could be told from it.
    mutating func rise(at t: TimeInterval, conjured: Bool) {
        guard waiting > 0, var show, show.rising == nil else { return }
        if t.isFinite {
            show.rising = GardenShow.Rising(
                to: show.up + waiting, since: t, step: OwnScripts.conjureStep(waiting: waiting), conjured: conjured)
        } else {
            show.up += waiting
        }
        self.show = show
        waiting = 0
        waitingSince = nil
    }

    /// His gesture began at `t`, or is over (nil).
    mutating func sparks(since t: TimeInterval?) {
        show?.sparksSince = t
    }

    /// What has finished rising at `t` stands: the rising stand together, once the last of them has grown.
    /// A `t` or an end that is no number settles them too.
    mutating func settle(at t: TimeInterval, frameSeconds: TimeInterval, frames: Int) {
        guard var show, let rising = show.rising else { return }
        if t.isFinite, let end = show.settledAt(frameSeconds: frameSeconds, frames: frames), end.isFinite, t < end {
            return
        }
        show.up = rising.to
        show.rising = nil
        self.show = show
    }

    /// Everything seen stands, at once: a still scene.
    mutating func showAll() {
        guard var show else { return }
        show.up = (show.rising?.to ?? show.up) + waiting
        show.rising = nil
        self.show = show
        waiting = 0
        waitingSince = nil
    }

    /// The ten minutes are forgotten: the remote's `conjure`.
    mutating func forgetSetOff() {
        lastSetOff = nil
    }
}
