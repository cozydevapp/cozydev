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
    /// The sessions heard from outside any tab, each bound to its agent's process.
    private(set) var outside = OutsideSessions()
    /// How many of `hookCounts.accepted` were lines from outside any tab.
    private(set) var outsideAccepted = 0
    /// When the sessions outside next change by themselves: one more due entry for the one timer.
    private var outsideDue: Date?
    private let processes = ProcessWatch()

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
    /// The process in the foreground of the tab's terminal, nil for a tab
    /// that is not open. A hook line counts only from beneath it.
    var foregroundPID: ((Tab.ID) -> pid_t?)?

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
        hook(line.event, from: line.kind, at: min(line.time, now), tab: tab)
    }

    private func receivedOutside(_ line: HookLine, from peer: AgentSocket.Peer, at now: Date) {
        // A pid that another process has taken since the snapshot is no agent's.
        guard let agent = AgentProcess.pid(of: peer),
              AgentProcess.isStill(agent, in: peer, startOf: ProcessAncestry.startTime(of:))
        else { return drop(\.strangers) }
        let change = outside.take(line, from: agent, at: now)
        guard change.taken else { return drop(\.flooded) }
        hookCounts.accepted += 1
        outsideAccepted += 1
        for pid in change.unwatch { processes.unwatch(pid) }
        if let pid = change.watch { processes.watch(pid) }
        if change.changed { outsideChanged() }
        if change.commit { onOutsideCommit?() }
    }

    /// An agent's process ended: its sessions outside any tab go with it, whatever they had open.
    private func agentExited(_ pid: pid_t) {
        if outside.exited(pid) { outsideChanged() }
    }

    private func outsideChanged() {
        outsideDue = outside.nextChange(after: Date())
        schedule()
        onOutsideChange?()
    }

    /// Every tab with an agent, keyed by its id, then every session outside any tab.
    func views(at date: Date) -> [AgentView] {
        let tabs = agents.sorted { $0.key.uuidString < $1.key.uuidString }.map { tab, agent in
            var v = agent.view(at: date)
            v.key = tab.uuidString
            return v
        }
        return tabs + outside.views(at: date)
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
        mutate(tab) { $0.apply(e, from: kind, at: date) }
        if case .toolEnded(_, commit: true) = e { onCommit?(tab) }
    }

    func forget(_ tab: Tab.ID) {
        rates[tab] = nil
        guard agents.removeValue(forKey: tab) != nil else { return }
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
        guard let next = (Array(due.values) + [outsideDue].compactMap { $0 }).min() else {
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
        schedule()
        if !changed.isEmpty { onChange?(changed) }
        if outsideCame { onOutsideChange?() }
    }
}
