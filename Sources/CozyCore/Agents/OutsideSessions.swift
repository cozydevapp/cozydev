import Foundation

/// The agent sessions heard from outside any tab, each bound to the process of the agent that ran its hooks and
/// gone when that process ends, with no hook needed: a session killed, or one whose end was never heard, leaves no
/// call, subagent or question behind.
///
/// A session's first line binds it to its process, and a line of the same session from another process (a resume
/// in another terminal) binds it anew. Claude Code runs one session at a time in a process, so a session new to a
/// process that already has one replaces it (a `/clear` whose end was never heard, or a resume). Codex runs every session's
/// hooks in one shared `codex app-server`, which outlives them all: its sessions share that process and end by their
/// own end, or all together with it (A1). A status reading alone begins no session.
///
/// At most `cap` sessions are kept. Past it the oldest by `heardAt` that is done or failed goes, then the oldest that
/// is idle, works or rests against the limit; one that asks never goes, and with `cap` asking a new session is not taken. Each session has
/// its own rate, kept and dropped with it, so a loop in one cannot starve another and made-up session ids cannot
/// grow what is kept past the cap.
public struct OutsideSessions: Equatable, Sendable {
    public static let cap = 32

    public struct Key: Hashable, Sendable {
        public var kind: AgentKind
        public var id: String

        public init(kind: AgentKind, id: String) {
            self.kind = kind
            self.id = id
        }
    }

    /// What one line did that the holder answers.
    public struct Change: Equatable, Sendable {
        /// A process no session was bound to before, now to be watched for its end.
        public var watch: pid_t?
        /// Processes no session is bound to any more.
        public var unwatch: [pid_t] = []
        /// The line ended a call that was a git commit.
        public var commit = false
        /// What the sessions show changed.
        public var changed = false
        /// The line was let in: false when its session's rate or the cap refused it.
        public var taken = false

        public init(
            watch: pid_t? = nil, unwatch: [pid_t] = [], commit: Bool = false, changed: Bool = false, taken: Bool = false
        ) {
            self.watch = watch
            self.unwatch = unwatch
            self.commit = commit
            self.changed = changed
            self.taken = taken
        }
    }

    struct Entry: Equatable, Sendable {
        var session = HookSession()
        var pid: pid_t
        var rate = HookRate()
    }

    private var entries: [Key: Entry] = [:]
    /// The keys in the order their sessions were first heard.
    private var order: [Key] = []

    public init() {}

    public var keys: [Key] { order }

    /// A line with origin `.outside`, from the agent's process `agent`, applied at its own stamp or `date`, whichever
    /// is earlier. The caller has made sure the process is the one that sent it.
    public mutating func take(_ line: HookLine, from agent: pid_t, at date: Date) -> Change {
        guard line.origin == .outside, let id = line.session else { return Change() }
        let key = Key(kind: line.kind, id: id)
        let before = self
        var entry: Entry
        if let found = entries[key] {
            entry = found
            guard entry.rate.admit(at: date) else { return Change() }
        } else {
            // A reading, or the end of a session never heard, begins nothing.
            switch line.event {
            case .status, .sessionEnd: return Change(taken: true)
            default: break
            }
            entry = Entry(pid: agent)
            _ = entry.rate.admit(at: date)
        }
        entry.pid = agent
        let applied = entry.session.apply(line.event, from: line.kind, at: min(line.time, date))

        if applied.endedSession {
            remove(key)
        } else if entries[key] == nil {
            // A first line that left nothing open, as a stop for a subagent never started, begins no session.
            guard entry.session.isOpen else { return Change(taken: true) }
            replaceClaude(at: agent, for: key)
            if order.count >= Self.cap {
                guard let victim = victim(at: date) else { return Change() }
                remove(victim)
            }
            entries[key] = entry
            order.append(key)
        } else {
            if before.entries[key]?.pid != agent { replaceClaude(at: agent, for: key) }
            entries[key] = entry
        }

        var change = Change(taken: true)
        if case .toolEnded(_, commit: true) = line.event { change.commit = true }
        let was = before.pids, now = pids
        change.watch = now.subtracting(was).first
        change.unwatch = was.subtracting(now).sorted()
        change.changed = before.order != order || order.contains { before.entries[$0]?.session != entries[$0]?.session }
        return change
    }

    /// The process has ended: every session bound to it goes. False when none was.
    public mutating func exited(_ pid: pid_t) -> Bool {
        let gone = order.filter { entries[$0]?.pid == pid }
        for key in gone { remove(key) }
        return !gone.isEmpty
    }

    /// A reading says the session no longer waits on the person. False when nothing changed.
    public mutating func answered(_ key: Key, at date: Date) -> Bool {
        guard let old = entries[key]?.session else { return false }
        entries[key]?.session.answered(at: date)
        return entries[key]?.session != old
    }

    /// What a reading of a session's rollout says, applied to the session as its events at `date`. It begins no
    /// session and binds none to a process. False when the session is not kept or nothing changed.
    public mutating func apply(_ event: HookEvent, to key: Key, at date: Date) -> Bool {
        guard let old = entries[key]?.session else { return false }
        var session = old
        let applied = session.apply(event, from: key.kind, at: date)
        // A reading ends no session; one that would, as a status naming another, is not taken.
        guard !applied.endedSession, !applied.forgot else { return false }
        entries[key]?.session = session
        return session != old
    }

    public func pid(of key: Key) -> pid_t? { entries[key]?.pid }

    /// The session kept under `key`.
    public func session(_ key: Key) -> HookSession? { entries[key]?.session }

    /// The resets of the limits sessions have just met, as `HookSession.takeReset` takes them. False when none was.
    public mutating func takeResets(from ledger: UsageLedger) -> Bool {
        var taken = false
        for key in order where entries[key]?.session.takeReset(from: ledger, kind: key.kind) == true { taken = true }
        return taken
    }

    /// Every session as the scene's sum reads it, in the order they were first heard, each keyed by its kind and id.
    public func views(at date: Date) -> [AgentView] {
        order.compactMap { key in
            guard var v = entries[key]?.session.view(kind: key.kind, at: date) else { return nil }
            v.key = "\(key.kind.rawValue):\(key.id)"
            return v
        }
    }

    /// Each session's kind and phase, in the order they were first heard, for the stats.
    public func phases(at date: Date) -> [(kind: AgentKind, phase: HookSession.Phase)] {
        order.compactMap { key in entries[key].map { (key.kind, $0.session.phase(at: date)) } }
    }

    /// Since when the latest question of that kind's sessions has waited (A19), nil when none asks.
    public func asking(_ kind: AgentKind, at date: Date) -> Date? {
        order.filter { $0.kind == kind }.compactMap { key -> Date? in
            guard let session = entries[key]?.session, session.phase(at: date) == .asking else { return nil }
            return session.phaseSince(at: date)
        }.max()
    }

    /// The earliest moment after `date` at which any session changes by itself.
    public func nextChange(after date: Date) -> Date? {
        entries.values.compactMap { $0.session.nextChange(after: date) }.min()
    }

    private var pids: Set<pid_t> { Set(entries.values.map(\.pid)) }

    /// Claude Code runs one session in a process: another Claude session bound to it is over.
    private mutating func replaceClaude(at pid: pid_t, for key: Key) {
        guard key.kind == .claude else { return }
        for old in order where old != key && old.kind == .claude && entries[old]?.pid == pid { remove(old) }
    }

    private mutating func remove(_ key: Key) {
        entries[key] = nil
        order.removeAll { $0 == key }
    }

    /// The session to drop for a new one: the oldest heard that is done or failed, else the oldest that is idle,
    /// works or rests against the limit.
    private func victim(at date: Date) -> Key? {
        func oldest(_ phases: Set<HookSession.Phase>) -> Key? {
            order.filter { entries[$0].map { phases.contains($0.session.phase(at: date)) } ?? false }
                .min { (entries[$0]?.session.heardAt ?? .distantPast) < (entries[$1]?.session.heardAt ?? .distantPast) }
        }
        return oldest([.done, .failed]) ?? oldest([.idle, .working, .limited])
    }
}
