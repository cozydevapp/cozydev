import Foundation

/// What a tab's agent waits for, as the app tells it apart. `failed` is
/// shown to the scene as `done`. (Not `Waiting`, which is `SceneSignals`'.)
public enum AgentWait: Equatable, Sendable { case none, asking, urgent, done, failed }

/// How a wait's alarm behaves: it moves for the first 5 minutes, stands
/// still but visible until 30 minutes, and is off after that.
public enum AlarmPhase: Equatable, Sendable { case off, moving, still }

/// The dot on a tab for its agent. It stays after the alarm has gone out.
public enum TabDot: Equatable, Sendable { case none, working(ToolKind), asking, urgent, done, failed }

/// The agent running in one tab, kept from the program's OSC 7501 reports
/// and, when they are installed, its hooks. One record per `id`, the root
/// record (no `id`) being the program itself. Only the root record and a rest
/// decide what the tab waits for; what the hooks said is kept in `hooks`, and
/// adds the tool kind, the subagents, the compaction and the rest: a turn that
/// ended with only shells or monitors behind it, which shows as a finished
/// turn while the root record still says `working`. The hooks also say why a
/// finish the program reports came: a failed turn shows as failed, and one at
/// the usage limit as no wait at all.
///
/// A tab whose program has sent no report since it started, as Codex sends
/// none, is fed by its hooks alone (call 10): what they say the session does
/// is what the tab waits for, and a key in the tab ends a finish. The first
/// root record ends that, and from it the program rules.
public struct TabAgent: Equatable, Sendable {
    /// The alarm goes out this long after the wait began.
    public static let alarmEnds: TimeInterval = 30 * 60
    /// The protocol's cap on records per tab, and the cap on open calls and
    /// subagents kept from hooks.
    public static let recordCap = 256
    /// A tool kind shown stays at least this long, so parallel calls and
    /// subagents do not flicker it (solar-clawd's `HOLD_MS`).
    public static let toolHold: TimeInterval = 1.5
    /// A compaction not heard of for this long is taken as over: its end was
    /// lost. Calls and subagents are not: a build may run for an hour.
    public static let hookSilence: TimeInterval = 10 * 60
    /// How long a wake nobody typed keeps the rest's wait showing. A monitor's wake is a turn of about a second;
    /// one that works longer shows as work from the wake on.
    public static let wakeBridge: TimeInterval = 10
    /// The most subagents the scene counts.
    public static let agentCap = 7
    /// How many ends heard before their starts are remembered.
    static let earlyEndMemory = 64

    struct Record: Equatable, Sendable {
        var report: ProgramStatusReport
        var updated: Date
        /// When the wait this record is in began. A report that keeps the
        /// record in the same wait keeps this.
        var since: Date
        /// The user has pressed a key in the tab since this record was set.
        var seen = false
    }

    /// A turn that ended with only shells or monitors left in the background, and since when.
    struct Rest: Equatable, Sendable {
        var since: Date
        /// The user has pressed a key in the tab since the rest began.
        var seen = false
    }

    /// An unseen rest that a wake ended: its time, and when the wake came.
    struct Carried: Equatable, Sendable {
        var since: Date
        var woke: Date
    }

    private var records: [String: Record] = [:]

    /// What the hooks said.
    public private(set) var hooks = HookSession()
    /// The agent whose hooks the tab has heard, nil before any.
    public private(set) var kind: AgentKind?
    /// The program has reported for itself since it started, so the hooks never begin or end the tab's wait.
    private var reported = false
    /// The rest the tab is in, nil when it is in none.
    private var rest: Rest?
    /// An unseen rest that work ended, so that the rest after it is the same wait: a monitor that wakes Claude
    /// again and again gives one alarm. No one has pressed a key since it began, so no one typed the wake: for
    /// `wakeBridge` after it the wait still shows, and the lights and the alarm never see it go.
    private var carried: Carried?
    /// When the conversation began compacting, nil when it is not.
    public var compactingSince: Date? { hooks.compactingSince }
    /// When the last compaction ended.
    public var compactedAt: Date? { hooks.compactedAt }
    /// Since when the program has worked without a break: from the report that took the root record to `working`
    /// from anything else, for as long as it stays there. A question, an end, a clear, a new prompt and the
    /// program's exit are breaks. From the reports alone, so it needs no hooks.
    public private(set) var workingSince: Date?
    /// The context's tenths shown, 0...10, from the status line's readings; nil before the session's first and
    /// from a compaction's end until the next.
    public var contextTenths: Int? { hooks.contextTenths }
    /// When the last new tenth came: a reading over the session's peak.
    public var lastTenthAt: Date? { hooks.lastTenthAt }

    /// The moment of the tab's latest tool start or end, subagent start or stop, or prompt: the time alone.
    public var eventAt: Date? { hooks.eventAt }
    /// The user's first key or click in the tab since the wait that was open began. Kept once a wait, not at every
    /// key, so that typing changes the tab only where it ends a wait.
    private var inputAt: Date?

    public init() {}

    var recordCount: Int { records.count }

    // MARK: Events

    public mutating func apply(_ report: ProgramStatusReport, at date: Date) {
        let key = report.id ?? ""
        // The program no longer works: whatever calls and subagents the hooks
        // left open are over, as after Esc, where no hook fires.
        if report.id == nil, report.state != .working, report.state != .blocked { hooks.dropWork() }
        // The root's unbroken work: it begins with the first report of it and ends with any other state.
        if report.id == nil {
            reported = true
            if report.state != .working {
                // The program's own word wins over a rest, and ends it.
                rest = nil
                carried = nil
                workingSince = nil
            } else if workingSince == nil, rest == nil {
                // A rest is not work: the root says working only for what runs behind the turn.
                workingSince = date
            }
        }
        if report.state == .clear {
            records = records.filter { !Self.isBeneath($0.key, key) }
            return
        }
        var since = date
        if let old = records[key], !old.seen, Self.wait(of: old.report) != .none,
           Self.wait(of: old.report) == Self.wait(of: report) {
            since = old.since
        }
        records[key] = Record(report: report, updated: date, since: since)
        while records.count > Self.recordCap {
            // The oldest goes, never the root, which alone decides what the tab waits for, and never the record
            // just reported, which may tie the oldest on time. Ties go by id so the choice is the same every time.
            guard let oldest = records.filter({ !$0.key.isEmpty && $0.key != key })
                .min(by: { ($0.value.updated, $0.key) < ($1.value.updated, $1.key) })
            else { break }
            records[oldest.key] = nil
        }
    }

    /// A new prompt: the program that reported has given the terminal back,
    /// so all it said is over, except a finish the user has not seen yet.
    public mutating func promptStarted(at date: Date) { dropUnfinished() }

    /// The program ended: the same as a new prompt, and the next program may be one that sends no reports. Its
    /// session is over too, though its SessionEnd may never reach the tab: the helper that sends it often runs
    /// after the program has gone, and is then no longer the tab's.
    public mutating func programExited(at date: Date) {
        dropUnfinished()
        // A finish not yet seen stays until it is, as a reporting program's does.
        switch hooks.phase(at: date) {
        case .done, .failed: break
        default: hooks.forget()
        }
        reported = false
    }

    /// The user pressed a key or clicked in the tab with its window in front.
    /// This only clears what has finished; a question stays until answered.
    public mutating func userInput(at date: Date) {
        if let since = waitingSince, (inputAt ?? .distantPast) < since { inputAt = date }
        rest?.seen = true
        carried = nil
        hooks.seen(at: date)
        for key in records.keys {
            switch records[key]?.report.state {
            case .done?, .error?: records[key]?.seen = true
            default: break
            }
        }
    }

    /// Keeps only the unseen `done` and `error` records. An `idle` one goes
    /// too: a program killed at its own prompt sends no `clear`, and its
    /// record would otherwise mark the tab as an agent's for good.
    private mutating func dropUnfinished() {
        records = records.filter { record in
            switch record.value.report.state {
            case .done, .error: return !record.value.seen
            case .idle, .working, .blocked, .clear: return false
            }
        }
        workingSince = nil
        rest = nil
        carried = nil
        hooks.dropWork()
        hooks.forgetTenths()
    }

    /// What a hook of Claude Code's said.
    public mutating func apply(_ event: HookEvent, at date: Date) { apply(event, from: .claude, at: date) }

    /// What a hook said, as the helper passed it on, at its line's own stamp. The session keeps what it said; the
    /// tab answers it with its rest and the wake's bridge.
    public mutating func apply(_ event: HookEvent, from kind: AgentKind, at date: Date) {
        self.kind = kind
        let applied = hooks.apply(event, from: kind, at: date)
        // A line of a turn already over changes nothing the tab shows either.
        if applied.dropped { return }
        if applied.endedSession || applied.forgot {
            // What the last session left is over, its rest with it.
            rest = nil
            carried = nil
        }
        if applied.openedWork { wake(at: date) }
        switch event {
        case .turnEnded(let rests, _):
            // A flag heard while the program does not work begins nothing, so no rest can surface in a later turn.
            if rests, rest == nil, root?.report.state == .working {
                // The wait goes on only if the wake never showed as work; past the bridge the answer is new.
                rest = Rest(since: isBridging(at: date) ? carried?.since ?? date : date)
                workingSince = nil
            } else if !rests {
                rest = nil
            }
            carried = nil
        case .turnFailed:
            // A failed turn leaves nothing running behind it, so its rest ends as after a turn with nothing behind
            // it; the program's own report then begins the wait, which the hooks mark as failed or at the limit.
            rest = nil
            carried = nil
        default:
            break
        }
    }

    /// The reset of a limit the tab's session has just met, as `HookSession.takeReset` takes it.
    public mutating func takeReset(from ledger: UsageLedger) {
        hooks.takeReset(from: ledger, kind: kind ?? .claude)
    }

    /// The kind shown as the hooks report it, before time passes.
    public var hookTool: ToolKind { hooks.shownTool }

    /// The subagents the hooks report at work, before time passes.
    public var hookAgents: Set<String> { hooks.agentIDs }

    var hookCallCount: Int { hooks.callCount }

    /// Work in the conversation ends a rest. An unseen one's time is carried to the next, and the work is counted
    /// from here, since the root already says working and sends nothing new.
    private mutating func wake(at date: Date) {
        guard let ended = rest else { return }
        if !ended.seen { carried = Carried(since: ended.since, woke: date) }
        rest = nil
        workingSince = date
    }

    /// The tool kind to show at `date`.
    func tool(at date: Date) -> ToolKind { hooks.tool(at: date) }

    // MARK: What the tab says

    private var root: Record? { records[""] }

    /// The rest that shows: only while the root record says working, since its own word always wins.
    private var shownRest: Rest? { root?.report.state == .working ? rest : nil }

    /// The carried wait while a wake nobody typed is in its turn. `waitingSince` and `notice` give its time for
    /// as long as the turn runs; `waiting(at:)`, which every reader asks first, shows it only within the bridge.
    private var bridged: Carried? {
        guard rest == nil, root?.report.state == .working else { return nil }
        return carried
    }

    private func isBridging(at date: Date) -> Bool {
        bridged.map { date < $0.woke.addingTimeInterval(Self.wakeBridge) } ?? false
    }

    /// The tab is fed by its hooks alone: its program has sent no report, and a session has spoken.
    private var hookFed: Bool { root == nil && !reported && hooks.isOpen }

    /// A root record with an app, or a session whose hooks feed the tab.
    public var hasAgent: Bool { root?.report.app != nil || hookFed }

    /// cozydev posts its own notification for the tab's waits: only a program that reports gets one, so its own
    /// would double it. A tab fed by its hooks gets none of cozydev's (call 10), and keeps its program's own.
    public var notifies: Bool { root?.report.app != nil }

    public var app: String? { root?.report.app }

    /// What the tab waits for, urgent once a question has waited
    /// `SceneSignals.urgentAfter`.
    public func waiting(at date: Date) -> AgentWait {
        if hookFed { return hooks.wait(at: date) }
        if let rest = shownRest { return rest.seen ? .none : .done }
        if bridged != nil { return isBridging(at: date) ? .done : .none }
        guard let root, !root.seen else { return .none }
        let wait = finish(Self.wait(of: root.report))
        if wait == .asking, date.timeIntervalSince(root.since) >= SceneSignals.urgentAfter { return .urgent }
        return wait
    }

    /// A finish the program reports, as the hooks say it came: failed when the turn failed, and no wait while the
    /// session rests against the limit, which is no answer to read.
    private func finish(_ wait: AgentWait) -> AgentWait {
        guard wait == .done || wait == .failed else { return wait }
        if hooks.limitedSince != nil { return .none }
        return hooks.lastTurn?.end == .failed ? .failed : wait
    }

    /// When the current wait began, nil when nothing waits.
    public var waitingSince: Date? {
        if hookFed { return hooks.waitBegan }
        if let rest = shownRest { return rest.seen ? nil : rest.since }
        if let bridged { return bridged.since }
        guard let root, !root.seen, finish(Self.wait(of: root.report)) != .none else { return nil }
        return root.since
    }

    /// When the tab's wait began, for as long as it waits, whether or not its alarm is still on: the scene can
    /// count how long you have been waited for. It ends where the wait does, and when the user types in the tab,
    /// which answers a question as far as the scene knows. A wake nobody typed is no wait past its bridge.
    public func waitSince(at date: Date) -> Date? {
        guard waiting(at: date) != .none, let since = waitingSince else { return nil }
        if let inputAt, inputAt >= since { return nil }
        return since
    }

    public func alarm(at date: Date) -> AlarmPhase {
        guard waiting(at: date) != .none else { return .off }
        return Self.alarm(since: waitingSince, at: date)
    }

    /// The alarm of a wait that began at `since`.
    static func alarm(since: Date?, at date: Date) -> AlarmPhase {
        guard let since else { return .off }
        let waited = date.timeIntervalSince(since)
        if waited < Director.sweep { return .moving }
        if waited < Self.alarmEnds { return .still }
        return .off
    }

    public func dot(at date: Date) -> TabDot {
        switch waiting(at: date) {
        case .asking: return .asking
        case .urgent: return .urgent
        case .done: return .done
        case .failed: return .failed
        case .none:
            if hookFed { return hooks.phase(at: date) == .working ? .working(tool(at: date)) : .none }
            return root?.report.state == .working && shownRest == nil ? .working(tool(at: date)) : .none
        }
    }

    /// Whether the tab's agent is at work: its dot shows work, so a rest or a wake still in its bridge is not.
    public func works(at date: Date) -> Bool {
        if case .working = dot(at: date) { return true }
        return false
    }

    /// The tab as the scene reads it. The alarm decides whether a wait shows
    /// at all; urgency is the scene's own, from `waitingSince`.
    public func signals(at date: Date) -> SceneSignals {
        var s = SceneSignals()
        if alarm(at: date) != .off {
            switch waiting(at: date) {
            case .asking, .urgent: s.waiting = .asking
            case .done: s.waiting = .done
            case .failed:
                // A theme that does not ask for a failure shows it as a finish.
                s.waiting = .done
                s.failed = true
            case .none: break
            }
            s.waitingSince = waitingSince
        }
        s.tool = tool(at: date)
        // Only the subagents the hooks have started. A record with an id is no subagent: since Claude Code
        // 2.1.326 a background shell is one too, and nothing documented tells the two apart.
        s.agents = hooks.agents
        if let since = compactingSince, HookSession.isLive(since, at: date) { s.compactingSince = since }
        s.compactedAt = compactedAt
        s.workingSince = workStart(at: date)
        s.contextTenths = contextTenths
        s.lastTenthAt = lastTenthAt
        return s
    }

    /// The next moment after `date` at which the wait, urgency, alarm, tool
    /// kind or compaction change by themselves, nil when none will.
    /// The quiet of a tab that works reaching `SceneSignals.stalledAfter` is one of them.
    public func nextChange(after date: Date) -> Date? {
        var moments: [Date] = []
        if let since = waitingSince, root != nil || hookFed {
            moments += [since.addingTimeInterval(Director.sweep), since.addingTimeInterval(Self.alarmEnds)]
            let asks = hookFed ? hooks.phase(at: date) == .asking : root.map { Self.wait(of: $0.report) == .asking } ?? false
            if asks { moments.append(since.addingTimeInterval(SceneSignals.urgentAfter)) }
        }
        if let bridged { moments.append(bridged.woke.addingTimeInterval(Self.wakeBridge)) }
        if let hooks = hooks.nextChange(after: date, quiet: false) { moments.append(hooks) }
        if let quiet = quietSince(at: date) { moments.append(quiet.addingTimeInterval(SceneSignals.stalledAfter * 60)) }
        return moments.filter { $0 > date }.min()
    }

    /// Since when the tab has worked without a break, as the scene counts it: from the program's reports, but for a
    /// wake still in its bridge, which is not yet work; from the hooks in a tab they feed.
    private func workStart(at date: Date) -> Date? {
        if hookFed { return hooks.phase(at: date) == .working ? hooks.workingSince : nil }
        return isBridging(at: date) ? nil : workingSince
    }

    /// Since when the tab that works has said nothing: the later of its last hook line and its work's start, so a
    /// line of an older turn makes no new turn stalled at its start. Nil while it does not work.
    private func quietSince(at date: Date) -> Date? {
        guard works(at: date) else { return nil }
        return [hooks.heardAt, workStart(at: date)].compactMap { $0 }.max()
    }

    /// What the tab does, in the hooks' words: its wait first, as the program or the hooks decide it, then its work,
    /// then the limit. For `AgentStats.json`, where a failed turn is read beside the wait the scene is given.
    public func phase(at date: Date) -> HookSession.Phase {
        switch waiting(at: date) {
        case .asking, .urgent: return .asking
        case .done: return .done
        case .failed: return .failed
        case .none: break
        }
        if works(at: date) { return .working }
        return hooks.limitedSince != nil ? .limited : .idle
    }

    /// The tab as the scene's sum reads it. Its `key` is left for the holder, who knows the tab.
    public func view(at date: Date) -> AgentView {
        var v = AgentView()
        v.kind = kind
        v.wait = waiting(at: date)
        v.alarm = alarm(at: date)
        if v.wait != .none { v.waitingSince = waitingSince }
        v.waitedSince = waitSince(at: date)
        v.works = works(at: date)
        v.workingSince = v.works ? workStart(at: date) : nil
        hooks.fill(&v, at: date)
        return v
    }

    /// What a notification would say about the tab's wait.
    public var notice: (waiting: AgentWait, title: String?, msg: String?, since: Date)? {
        if let rest = shownRest, let root {
            return rest.seen ? nil : (.done, root.report.title, root.report.msg, rest.since)
        }
        if let bridged, let root { return (.done, root.report.title, root.report.msg, bridged.since) }
        guard let root, !root.seen else { return nil }
        let wait = Self.wait(of: root.report)
        guard wait != .none else { return nil }
        return (wait, root.report.title, root.report.msg, root.since)
    }

    // MARK: Rules

    /// What a report waits for before time passes. A block without a kind
    /// says nothing about how it blocks, so it is not asking [mitt].
    private static func wait(of report: ProgramStatusReport) -> AgentWait {
        switch report.state {
        case .blocked: return report.kind == nil ? .none : .asking
        case .done: return .done
        case .error: return .failed
        case .idle, .working, .clear: return .none
        }
    }

    /// Whether `key` is `parent` or an id beneath it. The root, `""`, has
    /// everything beneath it.
    private static func isBeneath(_ key: String, _ parent: String) -> Bool {
        if parent.isEmpty { return true }
        return key == parent || key.hasPrefix(parent + "/")
    }
}

