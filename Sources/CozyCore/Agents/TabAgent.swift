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
/// and, when they are installed, Claude Code's hooks. One record per `id`,
/// the root record (no `id`) being the program itself. Only the root record
/// and a rest decide what the tab waits for; the hooks add the tool kind, the
/// subagents, the compaction and the rest: a turn that ended with only shells
/// or monitors behind it, which shows as a finished turn while the root
/// record still says `working`.
public struct TabAgent: Equatable, Sendable {
    /// The alarm goes out this long after the wait began.
    public static let alarmEnds: TimeInterval = 30 * 60
    /// The protocol's cap on records per tab, and the cap on open calls and
    /// subagents kept from hooks.
    public static let recordCap = 256
    /// A tool kind shown stays at least this long, so parallel calls and
    /// subagents do not flicker it (solar-clawd's `HOLD_MS`).
    public static let toolHold: TimeInterval = 1.5
    /// An open call, a subagent or a compaction not heard of for this long
    /// is taken as over: its end was lost.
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

    struct Call: Equatable, Sendable {
        var kind: ToolKind
        var at: Date
    }

    /// The tool kind shown and since when.
    struct Shown: Equatable, Sendable {
        var kind: ToolKind = .none
        var since: Date = .distantPast
    }

    private var records: [String: Record] = [:]

    // What the hooks said.
    private var session: String?
    /// The tool calls running, in any loop, by id.
    private var calls: [String: Call] = [:]
    private var shown = Shown()
    /// The subagents at work, by id, with when each was last heard of.
    private var heard: [String: Date] = [:]
    /// Calls whose end came before their start, and subagents that have
    /// stopped, so that a start heard late opens nothing.
    private var endedCalls: [String] = []
    private var stoppedAgents: [String] = []
    /// The rest the tab is in, nil when it is in none.
    private var rest: Rest?
    /// An unseen rest that work ended, so that the rest after it is the same wait: a monitor that wakes Claude
    /// again and again gives one alarm. No one has pressed a key since it began, so no one typed the wake: for
    /// `wakeBridge` after it the wait still shows, and the lights and the alarm never see it go.
    private var carried: Carried?
    /// When the conversation began compacting, nil when it is not.
    public private(set) var compactingSince: Date?
    /// When the last compaction ended.
    public private(set) var compactedAt: Date?
    /// Since when the program has worked without a break: from the report that took the root record to `working`
    /// from anything else, for as long as it stays there. A question, an end, a clear, a new prompt and the
    /// program's exit are breaks. From the reports alone, so it needs no hooks.
    public private(set) var workingSince: Date?
    /// The context's tenths shown, 0...10, from the status line's readings; nil before the session's first and
    /// from a compaction's end until the next.
    public private(set) var contextTenths: Int?
    /// When the last new tenth came: a reading over the session's peak.
    public private(set) var lastTenthAt: Date?
    /// The highest tenth the session has reached since its peak last came down.
    private var tenthPeak: Int?
    /// A compaction has ended since the last reading.
    private var compactedSinceReading = false

    /// The moment of the tab's latest tool start or end, subagent start or stop, or prompt: the time alone.
    public private(set) var eventAt: Date?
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
        if report.id == nil, report.state != .working, report.state != .blocked { dropWork() }
        // The root's unbroken work: it begins with the first report of it and ends with any other state.
        if report.id == nil {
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

    /// The program ended: the same as a new prompt.
    public mutating func programExited(at date: Date) { dropUnfinished() }

    /// The user pressed a key or clicked in the tab with its window in front.
    /// This only clears what has finished; a question stays until answered.
    public mutating func userInput(at date: Date) {
        if let since = waitingSince, (inputAt ?? .distantPast) < since { inputAt = date }
        rest?.seen = true
        carried = nil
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
        dropWork()
        forgetTenths()
    }

    private mutating func dropWork() {
        calls = [:]
        heard = [:]
        shown = Shown()
    }

    /// What a hook said, as the helper passed it on.
    public mutating func apply(_ event: HookEvent, at date: Date) {
        settle(at: date)
        switch event {
        case .promptSubmitted, .toolStarted, .toolEnded, .agentStarted, .agentStopped: eventAt = date
        default: break
        }
        switch event {
        case .sessionStart(let id):
            // Another session: what the last one left open is over. The same
            // session starts again after a compaction and keeps what it said,
            // and so does a first start heard after the session's first events.
            if let old = session, old != id { forgetHooks() }
            session = id
        case .sessionEnd(let id):
            // The end of another session, heard late, is not this one's.
            guard session == nil || session == id else { break }
            forgetHooks()
            return
        case .promptSubmitted:
            // A new turn: a call still open is one whose start came late.
            calls = [:]
            wake(at: date)
        case .toolStarted(let call, let kind, let agent):
            if let agent { hear(agent, at: date) }
            if kind == .none { break }
            // A start heard after its end is no new work.
            if let k = endedCalls.firstIndex(of: call) {
                endedCalls.remove(at: k)
                break
            }
            // A call heard late from a subagent is not the conversation's work.
            if agent == nil { wake(at: date) }
            calls[call] = Call(kind: kind, at: date)
            if calls.count > Self.recordCap,
               let oldest = calls.min(by: { ($0.value.at, $0.key) < ($1.value.at, $1.key) }) {
                calls[oldest.key] = nil
            }
        case .toolEnded(let call, _):
            if calls.removeValue(forKey: call) == nil { Self.remember(call, in: &endedCalls) }
        case .agentStarted(let agent):
            hear(agent, at: date)
            if !stoppedAgents.contains(agent) { wake(at: date) }
        case .agentStopped(let agent):
            heard[agent] = nil
            Self.remember(agent, in: &stoppedAgents)
        case .compactStarted:
            compactingSince = date
        case .compactEnded:
            compactingSince = nil
            compactedAt = date
            // Claude Code reads 0 right after a compaction, which is never sent: the old count would stand
            // until the next reply, so nothing shows until then.
            contextTenths = nil
            compactedSinceReading = true
        case .turnEnded(let rests, _):
            calls = [:]
            // A flag heard while the program does not work begins nothing, so no rest can surface in a later turn.
            if rests, rest == nil, root?.report.state == .working {
                // The wait goes on only if the wake never showed as work; past the bridge the answer is new.
                rest = Rest(since: isBridging(at: date) ? carried?.since ?? date : date)
                workingSince = nil
            } else if !rests {
                rest = nil
            }
            carried = nil
        case .status(let id, let percent, _):
            // A reading of another session is that session's start, as `sessionStart` with another id is.
            if let old = session, old != id { forgetHooks() }
            session = id
            // A status without the context's fill reads none.
            if let percent { read(min(percent / 10, 10), at: date) }
        case .turnFailed:
            // A failed turn was read as an ended one before the hooks told them apart, and still ends its calls and
            // its rest until a tab reads why a turn ended.
            calls = [:]
            rest = nil
            carried = nil
        case .asked, .requestEnded, .interrupted, .resumed, .plan, .stepAdded, .stepDone:
            // Not read by a tab yet.
            break
        }
        let wanted = Self.newest(calls, at: date)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= Self.toolHold {
            shown = Shown(kind: wanted, since: date)
        }
    }

    /// The kind shown as the hooks report it, before time passes.
    public var hookTool: ToolKind { shown.kind }

    /// The subagents the hooks report at work, before time passes.
    public var hookAgents: Set<String> { Set(heard.keys) }

    var hookCallCount: Int { calls.count }

    /// Work in the conversation ends a rest. An unseen one's time is carried to the next, and the work is counted
    /// from here, since the root already says working and sends nothing new.
    private mutating func wake(at date: Date) {
        guard let ended = rest else { return }
        if !ended.seen { carried = Carried(since: ended.since, woke: date) }
        rest = nil
        workingSince = date
    }

    private mutating func hear(_ agent: String, at date: Date) {
        guard !stoppedAgents.contains(agent) else { return }
        heard[agent] = date
        if heard.count > Self.recordCap, let oldest = heard.min(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
            heard[oldest.key] = nil
        }
    }

    /// Brings the hook state up to `date` before an event: what has gone
    /// silent is dropped, and a kind whose hold ended in the meantime is
    /// taken as shown since that end.
    private mutating func settle(at date: Date) {
        if calls.values.contains(where: { !Self.isLive($0.at, at: date) }) {
            calls = calls.filter { Self.isLive($0.value.at, at: date) }
        }
        if heard.values.contains(where: { !Self.isLive($0, at: date) }) {
            heard = heard.filter { Self.isLive($0.value, at: date) }
        }
        if let since = compactingSince, !Self.isLive(since, at: date) { compactingSince = nil }
        let wanted = Self.newest(calls, at: date)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= Self.toolHold {
            shown = Shown(kind: wanted, since: shown.since.addingTimeInterval(Self.toolHold))
        }
    }

    /// A reading of the context in tenths. Only a tenth over the session's peak is a new one, once however far
    /// it jumped, so a percent that wobbles at a tenth's edge starts nothing twice. The peak comes down to a
    /// reading under what is shown after a compaction, or two or more tenths under it, as after a rewind.
    private mutating func read(_ tenth: Int, at date: Date) {
        defer {
            contextTenths = tenth
            compactedSinceReading = false
        }
        guard let peak = tenthPeak else {
            tenthPeak = tenth
            return
        }
        if tenth > peak {
            tenthPeak = tenth
            lastTenthAt = date
        } else if let shown = contextTenths, tenth >= shown {
            return
        } else if compactedSinceReading || peak - tenth >= 2 {
            tenthPeak = tenth
        }
    }

    private mutating func forgetTenths() {
        contextTenths = nil
        lastTenthAt = nil
        tenthPeak = nil
        compactedSinceReading = false
    }

    private mutating func forgetHooks() {
        forgetTenths()
        dropWork()
        rest = nil
        carried = nil
        session = nil
        endedCalls = []
        stoppedAgents = []
        compactingSince = nil
        compactedAt = nil
    }

    private static func remember(_ id: String, in list: inout [String]) {
        guard !list.contains(id) else { return }
        list.append(id)
        if list.count > earlyEndMemory { list.removeFirst(list.count - earlyEndMemory) }
    }

    private static func isLive(_ heard: Date, at date: Date) -> Bool {
        date.timeIntervalSince(heard) < hookSilence
    }

    /// The kind of the newest call still running, `none` with none. Ties go
    /// by id so the choice is the same every time.
    private static func newest(_ calls: [String: Call], at date: Date) -> ToolKind {
        var best: (at: Date, id: String, kind: ToolKind)?
        for (id, call) in calls where isLive(call.at, at: date) {
            if best == nil || (call.at, id) > (best!.at, best!.id) { best = (call.at, id, call.kind) }
        }
        return best?.kind ?? .none
    }

    /// The tool kind to show at `date`: the newest open call's, once the
    /// kind shown has been up its hold.
    func tool(at date: Date) -> ToolKind {
        let wanted = Self.newest(calls, at: date)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= Self.toolHold { return wanted }
        return shown.kind
    }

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

    /// A root record with an app.
    public var hasAgent: Bool { root?.report.app != nil }

    public var app: String? { root?.report.app }

    /// What the tab waits for, urgent once a question has waited
    /// `SceneSignals.urgentAfter`.
    public func waiting(at date: Date) -> AgentWait {
        if let rest = shownRest { return rest.seen ? .none : .done }
        if bridged != nil { return isBridging(at: date) ? .done : .none }
        guard let root, !root.seen else { return .none }
        let wait = Self.wait(of: root.report)
        if wait == .asking, date.timeIntervalSince(root.since) >= SceneSignals.urgentAfter { return .urgent }
        return wait
    }

    /// When the current wait began, nil when nothing waits.
    public var waitingSince: Date? {
        if let rest = shownRest { return rest.seen ? nil : rest.since }
        if let bridged { return bridged.since }
        guard let root, !root.seen, Self.wait(of: root.report) != .none else { return nil }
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
        guard let since = waitingSince, waiting(at: date) != .none else { return .off }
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
            case .done, .failed: s.waiting = .done
            case .none: break
            }
            s.waitingSince = waitingSince
        }
        s.tool = tool(at: date)
        // Only the subagents the hooks have started. A record with an id is no subagent: since Claude Code
        // 2.1.326 a background shell is one too, and nothing documented tells the two apart.
        s.agents = min(heard.values.reduce(0) { $0 + (Self.isLive($1, at: date) ? 1 : 0) }, Self.agentCap)
        if let since = compactingSince, Self.isLive(since, at: date) { s.compactingSince = since }
        s.compactedAt = compactedAt
        // A bridged wake is not yet work.
        s.workingSince = isBridging(at: date) ? nil : workingSince
        s.contextTenths = contextTenths
        s.lastTenthAt = lastTenthAt
        return s
    }

    /// The next moment after `date` at which the wait, urgency, alarm, tool
    /// kind, subagents or compaction change by themselves, nil when none will.
    public func nextChange(after date: Date) -> Date? {
        var moments: [Date] = []
        if let since = waitingSince, let root {
            moments += [since.addingTimeInterval(Director.sweep), since.addingTimeInterval(Self.alarmEnds)]
            if Self.wait(of: root.report) == .asking {
                moments.append(since.addingTimeInterval(SceneSignals.urgentAfter))
            }
        }
        if let bridged { moments.append(bridged.woke.addingTimeInterval(Self.wakeBridge)) }
        if Self.newest(calls, at: date) != shown.kind { moments.append(shown.since.addingTimeInterval(Self.toolHold)) }
        moments += calls.values.map { $0.at.addingTimeInterval(Self.hookSilence) }
        moments += heard.values.map { $0.addingTimeInterval(Self.hookSilence) }
        if let since = compactingSince { moments.append(since.addingTimeInterval(Self.hookSilence)) }
        return moments.filter { $0 > date }.min()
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
