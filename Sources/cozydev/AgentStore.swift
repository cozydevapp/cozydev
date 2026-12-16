import AppKit
import CozyCore

/// The agent of every tab in the app, kept from the programs' reports and the
/// hooks' lines. One timer, set for the earliest moment any tab changes by
/// itself, so a question turning urgent or a tool kind's hold ending costs no
/// timer per tab. Main thread only.
final class AgentStore {
    /// Where the app listens for hooks and what its tabs are told
    /// (`COZYDEV_SOCKET`): in `COZYDEV_STATE_DIR` when that is set.
    static let socketPath = AgentSocket.path(
        home: FileManager.default.homeDirectoryForCurrentUser, environment: ProcessInfo.processInfo.environment)

    private var agents: [Tab.ID: TabAgent] = [:]
    /// When each tab next changes by itself.
    private var due: [Tab.ID: Date] = [:]
    private var timer: Timer?
    private var server: AgentServer?
    private var rates: [Tab.ID: HookRate] = [:]
    /// What became of the hook lines, for `COZYDEV_AGENT_STATS`.
    private(set) var hookCounts = AgentStats.HookCounts()
    /// The sessions heard from outside any tab, each bound to its agent's process. Claude Code's and Codex's are
    /// taken only while their switches are on (`readsClaude`, `readsCodex`), which the app sets at its start.
    private(set) var outside: OutsideSessions = {
        var sessions = OutsideSessions()
        _ = sessions.switchOff(.claude)
        _ = sessions.switchOff(.codex)
        return sessions
    }()
    /// How many of `hookCounts.accepted` were lines from outside any tab.
    private(set) var outsideAccepted = 0
    /// When the sessions outside next change by themselves: one more due entry for the one timer.
    private var outsideDue: Date?
    private let processes = ProcessWatch()
    /// The plan's usage windows of Claude Code and Codex, as their status lines and Codex's rollout last said.
    private(set) var usage = UsageLedger()
    private let rollouts = CodexRolloutReader()
    /// The Codex sessions whose rollout has been read, and where each is kept: in a tab, or outside any (nil).
    private var rolloutHolders: [String: Tab.ID?] = [:]
    private let claude = ClaudeReader()
    /// When `claude agents` last answered, usable or not.
    private var claudeReadAt: Date?
    /// When a Claude Code session outside a tab that asks is next read (`ReadingPace`): one more due entry for the
    /// one timer, nil while none asks.
    private var readingDue: Date?
    /// When a session, in a tab or outside any, next turns stalled or sees its limit's reset pass: what a scene reads
    /// then moves by the clock alone, with no signal changing. One more due entry for the one timer.
    private var clockDue: Date?

    /// The tabs that changed, on the main queue, after a change or a timed
    /// step.
    var onChange: ((Set<Tab.ID>) -> Void)?
    /// Every program's report, after it has been applied, changed or not:
    /// the hooks' offer waits for the first one from Claude Code.
    var onReport: ((ProgramStatusReport, Tab.ID) -> Void)?
    /// An agent in the tab made a git commit: once for each line let in that
    /// ends a tool with the commit flag.
    var onCommit: ((Tab.ID) -> Void)?
    /// When you last typed or clicked in a tab of cozydev, to within `SceneSignals.typedStep`: a time and nothing
    /// else, for the man, who yawns after midnight while you type. It moves, and `onTyped` is called, only for an
    /// input at least that much newer than it, so the scenes are not signalled for every key.
    private(set) var typedAt: Date?
    var onTyped: (() -> Void)?
    /// A hook line was dropped: only the counts changed.
    var onDrop: (() -> Void)?
    /// What the sessions outside any tab show changed, after a line, a process's end or a timed step.
    var onOutsideChange: (() -> Void)?
    /// An agent outside any tab made a git commit: once for each line let in that ends a tool with the commit flag.
    var onOutsideCommit: (() -> Void)?
    /// A session turned stalled or the reset of a limit passed: no signal changed, but what a scene that reads numbers
    /// shows did.
    var onClock: (() -> Void)?
    /// `claude agents` answered: only `readings` may have changed.
    var onReading: (() -> Void)?
    /// A usage window of an agent changed: how much of it is used, or when it starts again.
    var onUsage: (() -> Void)?
    /// The process in the foreground of the tab's terminal, nil for a tab
    /// that is not open. A hook line counts only from beneath it.
    var foregroundPID: ((Tab.ID) -> pid_t?)?
    /// The process in the foreground of every open tab's terminal: a session `claude agents` lists beneath one of
    /// them is that tab's.
    var tabForegroundPIDs: (() -> [pid_t])?
    /// Whether Claude Code's switch is on: its sessions are read only then, found when it is turned on, and those
    /// outside any tab dropped when it is turned off (A20).
    var readsClaude = false {
        didSet {
            guard readsClaude != oldValue else { return }
            if readsClaude {
                outside.switchOn(.claude)
                findClaudeSessions()
            } else {
                switchedOff(.claude)
            }
        }
    }

    /// Whether Codex's switch is on: its sessions outside any tab are taken only then, and dropped when it is turned
    /// off (A20). Turning it on forgets when a Codex line was last heard, so the row waits for one from these hooks.
    var readsCodex = false {
        didSet {
            guard readsCodex != oldValue else { return }
            if readsCodex {
                outside.switchOn(.codex)
                codexHeardAt = nil
            } else {
                switchedOff(.codex)
            }
        }
    }

    /// When a Codex line, from a tab or from outside any, was last let in since the app started or Codex's switch
    /// was turned on: the hooks run, so they have been approved in Codex.
    private(set) var codexHeardAt: Date?
    /// The first Codex line since the app started or Codex's switch was turned on was let in.
    var onCodexHeard: ((Date) -> Void)?

    /// How many times `claude agents` has run since the app started.
    var readings: Int { claude.readings }

    /// Listens for the hooks' lines at `path`. A socket that cannot be opened,
    /// as when another cozydev holds it, leaves the tabs to their programs'
    /// reports, with one line on stderr.
    func listen(at path: String) {
        guard server == nil else { return }
        processes.onExit = { [weak self] pid in self?.agentExited(pid) }
        do {
            server = try AgentServer(path: path, queue: .main) { [weak self] line, peer in
                self?.received(line, from: peer)
            }
        } catch {
            FileHandle.standardError.write(Data("cozydev: no hooks, the dots follow the programs alone: \(error)\n".utf8))
        }
    }

    func stopListening() {
        server?.stop()
        server = nil
    }

    /// A line from the socket. A tab's is taken only if the process that sent it
    /// descends from the agent in the tab it names, and only up to the tab's
    /// rate. One from outside any tab is taken only from beneath a process that
    /// is not a shell and is still the one the sender's snapshot saw, up to its
    /// session's rate. Anything else is dropped without a word, and counted.
    private func received(_ text: String, from peer: AgentSocket.Peer) {
        guard let line = HookLine(line: text) else { return drop(\.garbled) }
        let now = Date()
        guard let tab = line.tab else { return receivedOutside(line, from: peer, at: now) }
        guard let agent = foregroundPID?(tab), peer.descends(from: agent) else { return drop(\.strangers) }
        guard rates[tab, default: HookRate()].admit(at: now) else { return drop(\.flooded) }
        hookCounts.accepted += 1
        readStatus(line, at: min(line.time, now))
        hook(line.event, from: line.kind, at: min(line.time, now), tab: tab)
        taken(line, at: min(line.time, now), tab: tab)
    }

    private func receivedOutside(_ line: HookLine, from peer: AgentSocket.Peer, at now: Date) {
        // An agent whose switch is off feeds nothing, though a session that loaded its hooks before still sends (A20).
        guard outside.takes(line.kind) else { return drop(\.strangers) }
        // A pid that another process has taken since the snapshot is no agent's.
        guard let agent = AgentProcess.pid(of: peer),
              AgentProcess.isStill(agent, in: peer, startOf: ProcessAncestry.startTime(of:))
        else { return drop(\.strangers) }
        var change = outside.take(line, from: agent, at: now)
        guard change.taken else { return drop(\.flooded) }
        hookCounts.accepted += 1
        outsideAccepted += 1
        readStatus(line, at: min(line.time, now))
        if outside.takeResets(from: usage) { change.changed = true }
        for pid in change.unwatch { processes.unwatch(pid) }
        if let pid = change.watch { processes.watch(pid) }
        if change.changed { outsideChanged() }
        if change.commit { onOutsideCommit?() }
        taken(line, at: min(line.time, now), tab: nil)
    }

    /// A status line let in, from a tab or from outside any: its usage windows go to the ledger under its kind.
    private func readStatus(_ line: HookLine, at date: Date) {
        if case .status(_, _, let windows) = line.event { readUsage(windows, of: line.kind, at: date) }
    }

    /// A line let in, from a tab or from outside any (`tab` nil), after it was applied: a Codex session's end of a
    /// turn, a failed request or a tool's end has its rollout read, its next prompt ends the last turn's reading,
    /// and its end, or a tab's next session, forgets its rollout.
    private func taken(_ line: HookLine, at date: Date, tab: Tab.ID?) {
        guard line.kind == .codex else { return }
        let first = codexHeardAt == nil
        codexHeardAt = Date()
        if first, let heard = codexHeardAt { onCodexHeard?(heard) }
        guard let session = line.session else { return }
        switch line.event {
        case .promptSubmitted: rollouts.turnBegan(session: session)
        case .sessionEnd:
            rolloutHolders[session] = nil
            rollouts.forget(session: session)
        default: break
        }
        forgetGoneRollouts()
        // With Codex's switch off its files are not read, though a Codex started before it went off still runs
        // the hooks it loaded, in a tab too (A20).
        guard readsCodex, Self.readsRollout(line.event), let kept = codexSession(session, in: tab) else { return }
        rolloutHolders[session] = .some(tab)
        rollouts.turnOrToolEnded(session: session, turnBegan: kept.turnBegan) { [weak self] found in
            self?.found(found, session: session, at: date)
        }
    }

    /// The Codex session kept under `session`, in the tab or outside any: nil when a line began none, or the tab now
    /// holds another session.
    private func codexSession(_ session: String, in tab: Tab.ID?) -> HookSession? {
        guard let tab else { return outside.session(OutsideSessions.Key(kind: .codex, id: session)) }
        guard let hooks = agents[tab]?.hooks else { return nil }
        // A tab that has not heard the session's start since the app began knows no id, and is taken as its.
        return hooks.sessionID == nil || hooks.sessionID == session ? hooks : nil
    }

    /// The events after which a Codex session's rollout holds a new reading: a turn's end or failure, a request
    /// that failed (where the limit shows, R13) and a tool's end.
    private static func readsRollout(_ event: HookEvent) -> Bool {
        switch event {
        case .turnEnded, .turnFailed, .toolEnded, .requestEnded(failed: true, _): return true
        default: return false
        }
    }

    /// The current turn's readings from the rollout, applied as the session's own events at the stamp of the line
    /// that had them read: the windows to the ledger, the fill as a status, and a limit met, whichever hook asked,
    /// as a failed request on the limit while the turn works, or as a turn that failed on it once it has ended. A
    /// line stamped before the session's latest prompt belongs to a turn that is over, and moves only the ledger.
    private func found(_ found: CodexRollout.Found, session: String, at date: Date) {
        guard let holder = rolloutHolders[session] else { return }
        // Stamped at the rollout line that held the windows, so that a turn's kept reading, answered again at its
        // end, stands under a newer one another session has read; at the answer when the line had no stamp.
        if !found.usage.isEmpty { readUsage(found.usage, of: .codex, at: found.usageAt ?? Date()) }
        guard let kept = codexSession(session, in: holder) else { return }
        if let began = kept.turnBegan, date < began { return }
        var events: [HookEvent] = []
        if let percent = found.percent { events.append(.status(session: session, percent: percent, usage: found.usage)) }
        if found.limited {
            switch kept.phase(at: Date()) {
            case .working, .asking: events.append(.requestEnded(failed: true, limit: true))
            default: events.append(.turnFailed(limit: true))
            }
        }
        if let tab = holder {
            for e in events { mutate(tab) { $0.apply(e, from: .codex, at: date) } }
            mutate(tab) { $0.takeReset(from: usage) }
        } else {
            let key = OutsideSessions.Key(kind: .codex, id: session)
            var changed = false
            for e in events where outside.apply(e, to: key, at: date) { changed = true }
            if outside.takeResets(from: usage) { changed = true }
            if changed { outsideChanged() }
        }
    }

    /// Windows an agent reported, read into the ledger; `onUsage` when how much is used or a reset changed.
    private func readUsage(_ windows: UsageWindows, of kind: AgentKind, at date: Date) {
        guard !windows.isEmpty else { return }
        let before = (usage.five(kind)?.window, usage.week(kind)?.window)
        usage.read(windows, of: kind, at: date)
        if before != (usage.five(kind)?.window, usage.week(kind)?.window) { onUsage?() }
    }

    /// The Codex sessions no longer kept have their rollouts forgotten.
    private func forgetGoneRollouts() {
        for (session, holder) in rolloutHolders {
            guard codexSession(session, in: holder) == nil else { continue }
            rolloutHolders[session] = nil
            rollouts.forget(session: session)
        }
    }

    /// An agent's process ended: its sessions outside any tab go with it, whatever they had open.
    private func agentExited(_ pid: pid_t) {
        if outside.exited(pid) { outsideChanged() }
    }

    private func outsideChanged() {
        forgetGoneRollouts()
        outsideDue = outside.nextChange(after: Date())
        paceReading()
        schedule()
        onOutsideChange?()
    }

    // MARK: Claude Code's sessions

    /// At the app's start and on waking: the Claude Code sessions that already live, outside any tab, are kept with
    /// the state the reading gives them before their first hook, and their processes watched.
    /// A reading that ran past its time limit, as a cold `claude` after a sleep may, is tried once more.
    func findClaudeSessions(again: Bool = true) {
        readClaude { [weak self] answer in
            guard let self else { return }
            guard let entries = answer.entries else {
                if answer.timedOut, again { self.findClaudeSessions(again: false) }
                return
            }
            let now = Date()
            var changed = false
            for entry in entries where Self.isAlive(entry.pid) {
                let change = self.outside.found(entry, inATab: self.isInATab(entry), at: now, readAt: answer.began)
                if let pid = change.watch { self.processes.watch(pid) }
                for pid in change.unwatch { self.processes.unwatch(pid) }
                if change.changed { changed = true }
            }
            if changed { self.outsideChanged() }
        }
    }

    /// An agent's switch was turned off: its sessions outside any tab go (A20).
    private func switchedOff(_ kind: AgentKind) {
        if kind == .codex {
            // Every rollout read or watched stops, a tab's as well.
            for session in rolloutHolders.keys { rollouts.forget(session: session) }
            rolloutHolders = [:]
        }
        let change = outside.switchOff(kind)
        for pid in change.unwatch { processes.unwatch(pid) }
        if change.changed { outsideChanged() } else { paceReading() }
    }

    /// Runs `claude agents` when Claude Code's switch is on. An answer that lands after the switch went off is
    /// dropped; one that cannot be used reaches `then` with no sessions.
    private func readClaude(then: @escaping (ClaudeReader.Answer) -> Void) {
        guard readsClaude else { return }
        claude.read { [weak self] answer in
            guard let self else { return }
            self.claudeReadAt = Date()
            if self.readsClaude { then(answer) }
            self.onReading?()
            self.paceReading()
        }
    }

    /// The app quits: a reading still running is killed with its process group.
    func stopReading() { claude.stop() }

    /// The pace's reading came due: a question the reading says is no longer waited on is over.
    private func readQuestions() {
        readingDue = nil
        readClaude { [weak self] answer in
            guard let self else { return }
            if self.outside.readQuestions(answer.entries, readFrom: answer.began, at: Date()) { self.outsideChanged() }
        }
    }

    /// Sessions at work that have gone quiet long enough are read once: one that waits asks, one gone is removed.
    private func readStalls(at date: Date) {
        guard readsClaude else { return }
        let keys = outside.takeStalls(at: date)
        guard !keys.isEmpty else { return }
        readClaude { [weak self] answer in
            guard let self else { return }
            let change = self.outside.readStalls(answer.entries, of: keys, at: Date())
            for pid in change.unwatch { self.processes.unwatch(pid) }
            if change.changed { self.outsideChanged() }
        }
    }

    /// Sets when the sessions are next read for a question, from the latest question asked outside any tab. None is
    /// set while a reading runs: its answer sets the next, from its own time.
    private func paceReading() {
        let now = Date()
        if readsClaude, !claude.running, let since = outside.asking(.claude, at: now) {
            readingDue = ReadingPace.next(askingSince: since, lastRead: claudeReadAt, now: now)
        } else {
            readingDue = nil
        }
        schedule()
    }

    /// Whether the session is one of cozydev's own tabs': beneath a tab's foreground process, or named by a tab's
    /// hooks.
    private func isInATab(_ entry: ClaudeAgentsReading.Entry) -> Bool {
        if agents.values.contains(where: { $0.hooks.sessionID == entry.session }) { return true }
        return (tabForegroundPIDs?() ?? []).contains {
            ProcessAncestry.descends(entry.pid, from: $0, parent: ProcessAncestry.parent(of:))
        }
    }

    private static func isAlive(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    /// Every tab with an agent, keyed by its id, then every session outside any tab.
    func views(at date: Date) -> [AgentView] {
        let tabs = agents.sorted { $0.key.uuidString < $1.key.uuidString }.map { (id: $0.key, agent: $0.value) }
        return AgentSum.tabViews(tabs, at: date) + outside.views(at: date)
    }

    private func drop(_ count: WritableKeyPath<AgentStats.HookCounts, Int>) {
        hookCounts[keyPath: count] += 1
        onDrop?()
    }

    /// What the tab's agent says; a tab nothing has reported on has none.
    func agent(_ tab: Tab.ID) -> TabAgent {
        agents[tab] ?? TabAgent()
    }

    func report(_ r: ProgramStatusReport, tab: Tab.ID) {
        mutate(tab) { $0.apply(r, at: Date()) }
        onReport?(r, tab)
    }

    func promptStarted(tab: Tab.ID) {
        mutate(tab) { $0.promptStarted(at: Date()) }
    }

    func programExited(tab: Tab.ID) {
        mutate(tab) { $0.programExited(at: Date()) }
    }

    func userInput(tab: Tab.ID) {
        let now = Date()
        mutate(tab) { $0.userInput(at: now) }
        if SceneSignals.tellsTyped(at: now, after: typedAt) {
            typedAt = now
            onTyped?()
        }
    }

    /// What a hook said about the tab, once its line has been let in, at the line's own stamp: both agents run their
    /// hooks without waiting and lines are read side by side, so arrival is not the order things happened in. A
    /// stamp after now is taken as now.
    func hook(_ e: HookEvent, from kind: AgentKind, at date: Date, tab: Tab.ID) {
        mutate(tab) {
            $0.apply(e, from: kind, at: date)
            $0.takeReset(from: usage)
        }
        if case .toolEnded(_, commit: true, _) = e { onCommit?(tab) }
    }

    func forget(_ tab: Tab.ID) {
        rates[tab] = nil
        guard agents.removeValue(forKey: tab) != nil else { return }
        forgetGoneRollouts()
        due[tab] = nil
        schedule()
        onChange?([tab])
    }

    private func mutate(_ tab: Tab.ID, _ change: (inout TabAgent) -> Void) {
        let old = agents[tab] ?? TabAgent()
        var new = old
        change(&new)
        guard new != old else { return }
        agents[tab] = new
        due[tab] = new.nextChange(after: Date())
        schedule()
        onChange?([tab])
    }

    private func schedule() {
        let now = Date()
        clockDue = views(at: now).compactMap { $0.clockMoment(after: now) }.min()
        guard let next = (Array(due.values) + [outsideDue, readingDue, clockDue].compactMap { $0 }).min() else {
            timer?.invalidate()
            timer = nil
            return
        }
        if let timer, timer.isValid, timer.fireDate <= next { return }
        timer?.invalidate()
        let fresh = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in self?.fired() }
        fresh.tolerance = 0.5
        RunLoop.main.add(fresh, forMode: .common)
        timer = fresh
    }

    /// The Mac woke from sleep. The timer may fire as late as the sleep was
    /// long, so the timed step runs now, for whatever came due while the Mac
    /// slept (a question turning urgent, the alarm's 5 minutes and 30
    /// minutes), and the next one is set afresh from now.
    func catchUp() {
        timer?.invalidate()
        fired()
    }

    private func fired() {
        timer = nil
        let now = Date()
        let changed = Set(due.filter { $0.value <= now }.keys)
        for tab in changed {
            due[tab] = agents[tab]?.nextChange(after: now)
        }
        let outsideCame = outsideDue.map { $0 <= now } ?? false
        if outsideCame { outsideDue = outside.nextChange(after: now) }
        let clockCame = clockDue.map { $0 <= now } ?? false
        let readingCame = readingDue.map { $0 <= now } ?? false
        if readingCame { readQuestions() }
        if outsideCame { readStalls(at: now) }
        schedule()
        if !changed.isEmpty { onChange?(changed) }
        if outsideCame {
            paceReading()
            onOutsideChange?()
        }
        if clockCame { onClock?() }
    }
}
