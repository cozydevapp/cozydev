import Foundation

/// What one agent session said through its hooks: whether it works, asks, is done, failed or rests against the
/// limit, the tool calls open, the subagents at work, the plan, the compaction and the context's fill, with the
/// moments they were heard. A tab keeps one beside the program's own reports, and a session outside any tab is one
/// alone.
///
/// An open call ends with its end, the turn's end, an interruption, the session's end or `dropWork()`; a subagent
/// with its stop, the session's end or `dropWork()`. Neither ends because time passed: a build may
/// run for an hour. Only a compaction nobody ended is let go after `TabAgent.hookSilence`.
///
/// Every event is applied at its line's own stamp, since both agents run their hooks without waiting and the
/// socket reads lines side by side: "after" below means by that stamp. The conversation's next event is a prompt, a
/// tool's start or end, a subagent's start or stop, or a turn's end, none of them from within a subagent; a status
/// reading and a session's start never are. An end of a turn stamped before the latest prompt is an older turn's,
/// and is dropped.
public struct HookSession: Equatable, Sendable {
    /// What one event did that the holder of the session may answer.
    public struct Applied: Equatable, Sendable {
        /// The conversation began work: a prompt, a call of its own or a subagent's start.
        public var openedWork = false
        /// The session's end was heard.
        public var endedSession = false
        /// Another session's start or status dropped what the last one left, so the tab drops its rest too.
        public var forgot = false
        /// The event belonged to a turn already over and changed nothing, so the tab answers it with nothing either.
        public var dropped = false
    }

    struct Call: Equatable, Sendable {
        var kind: ToolKind
        var at: Date
        /// Started within a subagent: its end is not the conversation's next event.
        var bySubagent = false
    }

    /// What the conversation does, before time passes: a turn that failed by its requests alone, a finish gone
    /// stale and urgency are read from the moment asked.
    enum Activity: Equatable, Sendable {
        case idle, working, ended(Ended), limited
    }

    /// What a question waits on: the call it names or was bound to, the next call of a kind to start, or nothing,
    /// when the conversation's next event ends it.
    enum Bound: Equatable, Sendable {
        case call(String), next(ToolKind), loose
    }

    struct Question: Equatable, Sendable {
        var at: Date
        var bound: Bound
    }

    /// A request to the model that failed with none after it that succeeded: when the first of them ended, and
    /// whether one said it met the limit.
    struct FailedRequest: Equatable, Sendable {
        var at: Date
        var limit: Bool
    }

    /// The tool kind shown and since when.
    struct Shown: Equatable, Sendable {
        var kind: ToolKind = .none
        var since: Date = .distantPast
    }

    private var session: String?
    /// The agent the lines come from, which says where its question sits beside its call.
    private var agent: AgentKind = .claude
    /// Something has been heard since the session was last forgotten.
    private(set) var isOpen = false
    private var activity = Activity.idle
    /// When the conversation's unbroken work began, kept while it asks so that the work goes on after the answer.
    private var workStart: Date?
    private var question: Question?
    private var failedRequest: FailedRequest?
    /// The latest prompt's stamp: an end stamped before it is an older turn's.
    private var promptAt: Date?
    /// The latest turn's end applied: a prompt or a question stamped before it belongs to a turn already over.
    private var endedAt: Date?
    /// How the last turn ended, until the next prompt.
    public private(set) var lastTurn: Ended?
    /// Since when the session has rested against the usage limit, until its next event.
    public private(set) var limitedSince: Date?
    /// When the limit the session rests against lets go, as it stood when the limit was met (A17); nil when unknown.
    public private(set) var limitResetAt: Date?
    /// The limit was met and its reset not yet taken from the ledger (`takeReset`).
    private var resetPending = false
    /// How many tasks ran on behind the last turn's end, until the next prompt.
    public private(set) var background = 0
    public private(set) var plan: Plan?
    /// When a turn was last interrupted, a step of the plan last done, and the session last went on after the limit.
    public private(set) var interruptedAt: Date?
    public private(set) var stepDoneAt: Date?
    public private(set) var resumedAt: Date?
    /// The tool calls running, in any loop, by id.
    private var calls: [String: Call] = [:]
    private var shown = Shown()
    /// The subagents at work, by id, with when each was last heard of, so that the oldest goes past the cap.
    private var heard: [String: Date] = [:]
    /// Calls whose end came before their start, and subagents that have stopped, so that a start heard late opens
    /// nothing.
    private var endedCalls: [String] = []
    private var stoppedAgents: [String] = []
    /// When the conversation began compacting, nil when it is not.
    public private(set) var compactingSince: Date?
    /// When the last compaction ended.
    public private(set) var compactedAt: Date?
    /// The context's tenths shown, 0...10, from the status line's readings; nil before the session's first and
    /// from a compaction's end until the next.
    public private(set) var contextTenths: Int?
    /// When the last new tenth came: a reading over the session's peak.
    public private(set) var lastTenthAt: Date?
    /// The highest tenth the session has reached since its peak last came down.
    private var tenthPeak: Int?
    /// A compaction has ended since the last reading.
    private var compactedSinceReading = false
    /// The moment of the latest tool start or end, subagent start or stop, or prompt: the time alone. Kept when the
    /// session is forgotten, as a stamp of when something was last heard.
    public private(set) var eventAt: Date?
    /// The moment of the latest line of any kind, kept as `eventAt` is.
    public private(set) var heardAt: Date?

    public init() {}

    /// When the session's current turn began: its latest prompt's stamp, nil before any was heard.
    public var turnBegan: Date? { promptAt }

    /// The session's id, nil before a line that names one was heard.
    public var sessionID: String? { session }

    /// The reset of a limit just met, taken once from what the ledger knows now: a later reading, of this session or
    /// another of the same plan, never moves it, and with no window full then it stays unknown (A17). The holder
    /// calls it after every event it applies, after the readings that came with it. False when nothing was taken.
    @discardableResult public mutating func takeReset(from ledger: UsageLedger, kind: AgentKind) -> Bool {
        guard resetPending, let since = limitedSince else { return false }
        resetPending = false
        limitResetAt = ledger.reset(for: kind, limitedSince: since)
        return true
    }

    // MARK: Events

    /// A line of Claude Code's.
    @discardableResult public mutating func apply(_ event: HookEvent, at date: Date) -> Applied {
        apply(event, from: .claude, at: date)
    }

    @discardableResult public mutating func apply(_ event: HookEvent, from kind: AgentKind, at date: Date) -> Applied {
        agent = kind
        settle(at: date)
        // A stop for an id never started (Claude Code sends one after every turn) opens nothing, ends nothing and
        // stamps nothing; it is remembered only so that a start heard after it opens nothing either.
        if case .agentStopped(let agent) = event, heard[agent] == nil {
            Self.remember(agent, in: &stoppedAgents)
            return Applied()
        }
        // An older turn's end, heard after the new prompt, ends nothing of the new turn.
        if Self.endsTheTurn(event), let promptAt, date < promptAt { return Self.droppedLine }
        // And a prompt or a question of a turn already over, heard after its end, begins nothing.
        if Self.beginsOrAsks(event), let endedAt, date < endedAt { return Self.droppedLine }
        // A late line moves no stamp back.
        heardAt = max(heardAt ?? date, date)
        switch event {
        case .promptSubmitted, .toolStarted, .toolEnded, .agentStarted, .agentStopped: eventAt = max(eventAt ?? date, date)
        default: break
        }
        let next = isTheConversations(event) || event == .interrupted
        // The session speaks again after the limit: it went on. The limit met again is no going on.
        if next || event == .resumed, event != .turnFailed(limit: true), let since = limitedSince, date > since {
            limitedSince = nil
            limitResetAt = nil
            resetPending = false
            resumedAt = date
            if activity == .limited { begin(at: date) }
        }
        // A question that named nothing is over at the conversation's next event.
        if next, let asked = question, asked.bound == .loose, date > asked.at { answer(at: date) }
        var applied = Applied()
        switch event {
        case .sessionStart(let id):
            // Another session: what the last one left open is over. The same session starts again after a
            // compaction and keeps what it said, and so does a first start heard after the session's first events.
            if let old = session, old != id {
                forget()
                applied.forgot = true
            }
            session = id
        case .sessionEnd(let id):
            // The end of another session, heard late, is not this one's.
            guard session == nil || session == id else { break }
            forget()
            applied.endedSession = true
            return applied
        case .promptSubmitted:
            // A new turn: a call still open is one whose start came late.
            calls = [:]
            question = nil
            failedRequest = nil
            lastTurn = nil
            background = 0
            if let plan, plan.done >= plan.steps { self.plan = nil }
            promptAt = max(promptAt ?? date, date)
            activity = .working
            workStart = date
            applied.openedWork = true
        case .toolStarted(let call, let kind, let agent):
            if let agent { hear(agent, at: date) }
            // A question waiting for the next call of this kind is that call's; one that ended before it started was
            // answered already.
            if case .next(let asked)? = question?.bound, asked == kind {
                if endedCalls.contains(call) { answer(at: date) } else { question?.bound = .call(call) }
            }
            if kind == .none { break }
            // A start heard after its end is no new work.
            if let k = endedCalls.firstIndex(of: call) {
                endedCalls.remove(at: k)
                break
            }
            // A call heard late from a subagent is not the conversation's work.
            applied.openedWork = agent == nil
            if agent == nil { begin(at: date) }
            calls[call] = Call(kind: kind, at: date, bySubagent: agent != nil)
            if calls.count > TabAgent.recordCap,
               let oldest = calls.min(by: { ($0.value.at, $0.key) < ($1.value.at, $1.key) }) {
                calls[oldest.key] = nil
            }
        case .toolEnded(let call, _, _):
            if calls.removeValue(forKey: call) == nil { Self.remember(call, in: &endedCalls) }
            // Only the end of the call a question waits on answers it.
            if question?.bound == .call(call) { answer(at: date) }
        case .agentStarted(let agent):
            hear(agent, at: date)
            applied.openedWork = !stoppedAgents.contains(agent)
            if applied.openedWork { begin(at: date) }
        case .agentStopped(let agent):
            heard[agent] = nil
            Self.remember(agent, in: &stoppedAgents)
        case .compactStarted:
            compactingSince = date
        case .compactEnded:
            compactingSince = nil
            compactedAt = date
            // Claude Code reads 0 right after a compaction, which is never sent: the old count would stand until
            // the next reply, so nothing shows until then.
            contextTenths = nil
            compactedSinceReading = true
        case .turnEnded(_, let behind):
            endedAt = max(endedAt ?? date, date)
            // The turn is over: a call still open is one whose end was lost. With a request that failed and none
            // that succeeded after it, it ended on that failure.
            calls = [:]
            question = nil
            background = behind
            if let failed = failedRequest {
                if failed.limit { rest(at: date) } else { end(.failed, at: date) }
            } else {
                end(.done, at: date)
            }
            failedRequest = nil
        case .turnFailed(let limit):
            endedAt = max(endedAt ?? date, date)
            calls = [:]
            question = nil
            failedRequest = nil
            if limit { rest(at: date) } else { end(.failed, at: date) }
        case .interrupted:
            // A denial or an Esc ends the turn with no Stop, and an Esc'd call gets no end of its own. A subagent
            // is not ended: one in the background runs on, and one in the foreground sends its own stop.
            endedAt = max(endedAt ?? date, date)
            calls = [:]
            question = nil
            failedRequest = nil
            activity = .idle
            workStart = nil
            interruptedAt = date
        case .status(let id, let percent, _):
            // A reading of another session is that session's start, as `sessionStart` with another id is.
            if let old = session, old != id {
                forget()
                applied.forgot = true
            }
            session = id
            // A status without the context's fill reads none.
            if let percent { read(min(percent / 10, 10), at: date) }
        case .asked(let call, let kind):
            ask(call: call, kind: kind, at: date)
        case .requestEnded(let failed, let limit):
            // Only a request that succeeded after the failure clears the mark, and a further failure does not move
            // the grace.
            if !failed {
                if let mark = failedRequest, date < mark.at { break }
                failedRequest = nil
            } else if failedRequest == nil {
                failedRequest = FailedRequest(at: date, limit: limit)
            } else if limit {
                failedRequest?.limit = true
            }
        case .resumed:
            // Ends the limit, above, and nothing else.
            break
        case .plan(let steps, let done):
            let done = min(done, steps)
            if done > (plan?.done ?? 0) { stepDoneAt = date }
            plan = steps > 0 ? Plan(steps: steps, done: done) : nil
        case .stepAdded:
            if let current = plan, current.done < current.steps {
                plan?.steps = min(current.steps + 1, SceneSignals.mostSteps)
            } else {
                plan = Plan(steps: 1, done: 0)
            }
        case .stepDone:
            if let current = plan, current.done < current.steps {
                plan?.done += 1
                stepDoneAt = date
            }
        }
        // After the switch, so that another session's start, which forgets the last one, still opens this one.
        isOpen = true
        let wanted = Self.newest(calls)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= TabAgent.toolHold {
            shown = Shown(kind: wanted, since: date)
        }
        return applied
    }

    /// The calls, the subagents, the kind shown, a question and work under way: the program that ran them no
    /// longer works. How a turn ended, the limit and a failed request's mark stay: only a request that succeeded
    /// clears the mark (A15).
    public mutating func dropWork() {
        calls = [:]
        heard = [:]
        shown = Shown()
        question = nil
        if activity == .working {
            activity = .idle
            workStart = nil
        }
    }

    /// A reading says the session no longer waits on the person.
    public mutating func answered(at date: Date) {
        guard question != nil else { return }
        answer(at: date)
    }

    /// The person has seen a finish or a failure: it is over.
    mutating func seen(at date: Date) {
        switch phase(at: date) {
        case .done, .failed:
            // A failure the grace made, while the session works on, is cleared and the work goes on.
            failedRequest = nil
            if activity == .working { break }
            activity = .idle
            workStart = nil
        case .idle, .working, .asking, .limited:
            break
        }
    }

    /// The session is over: everything it said goes, but for the stamps of when it was last heard.
    public mutating func forget() {
        forgetTenths()
        dropWork()
        session = nil
        endedCalls = []
        stoppedAgents = []
        compactingSince = nil
        compactedAt = nil
        isOpen = false
        activity = .idle
        workStart = nil
        question = nil
        failedRequest = nil
        promptAt = nil
        endedAt = nil
        lastTurn = nil
        limitedSince = nil
        limitResetAt = nil
        resetPending = false
        background = 0
        plan = nil
    }

    /// Work in the conversation: from idle, a finish or a failure it begins, and work under way goes on.
    private mutating func begin(at date: Date) {
        guard activity != .working else { return }
        activity = .working
        workStart = date
    }

    /// The question is over, and the work it held goes on from here.
    private mutating func answer(at date: Date) {
        question = nil
        if activity == .working { workStart = date }
    }

    private mutating func end(_ end: TurnEnd, at date: Date) {
        let ended = Ended(end: end, at: date)
        activity = .ended(ended)
        lastTurn = ended
        workStart = nil
    }

    private mutating func rest(at date: Date) {
        activity = .limited
        // The limit met again while the session rests is the same rest, with the same reset.
        if limitedSince == nil {
            limitedSince = date
            limitResetAt = nil
            resetPending = true
        }
        lastTurn = Ended(end: .limit, at: date)
        workStart = nil
    }

    /// A question: bound to the call it names; else to a call of its kind, which for Claude Code is the newest one
    /// open, since it asks after its call starts, and for Codex one that started at most `codexPairing` before it,
    /// else the next one to start, since its question and its call's start come in the same millisecond, either
    /// first, and a call that has run longer is another (A5); else loose. A question already standing is not made looser by a second that names less, as Claude Code's
    /// permission request after its own question to the person names no call.
    private mutating func ask(call: String?, kind: ToolKind?, at date: Date) {
        let bound: Bound
        if let call {
            // A call that has ended was answered already.
            guard !endedCalls.contains(call) else { return }
            bound = .call(call)
        } else if question != nil {
            return
        } else if let kind, kind != .none {
            var open = calls.filter { $0.value.kind == kind }
            if agent == .codex { open = open.filter { date.timeIntervalSince($0.value.at) <= Self.codexPairing } }
            if let newest = open.max(by: { ($0.value.at, $0.key) < ($1.value.at, $1.key) }) {
                bound = .call(newest.key)
            } else {
                bound = .next(kind)
            }
        } else {
            bound = .loose
        }
        question = Question(at: date, bound: bound)
        // A question is asked in the course of work; after it, the work goes on.
        if activity != .limited, activity != .working {
            activity = .working
            workStart = date
        }
    }

    /// How long before a Codex question its call's start may come and still be that question's.
    static let codexPairing: TimeInterval = 1

    /// Whether the event begins a turn or asks, so that one stamped before the latest turn's end is a turn's over.
    private static func beginsOrAsks(_ event: HookEvent) -> Bool {
        switch event {
        case .promptSubmitted, .asked: return true
        default: return false
        }
    }

    /// Whether the event ends a turn, so that one stamped before the latest prompt is an older turn's.
    private static func endsTheTurn(_ event: HookEvent) -> Bool {
        switch event {
        case .turnEnded, .turnFailed, .interrupted: return true
        default: return false
        }
    }

    /// What `apply` answers for a line of a turn already over.
    private static var droppedLine: Applied {
        var applied = Applied()
        applied.dropped = true
        return applied
    }

    /// Whether the event is the conversation's own: a prompt, a tool's start, the end of a call it started, a
    /// subagent's start, or a turn's end. Nothing from within a subagent is, nor a subagent's stop, which comes
    /// when the subagent is done whatever the person does.
    private func isTheConversations(_ event: HookEvent) -> Bool {
        switch event {
        case .promptSubmitted, .agentStarted, .turnEnded, .turnFailed: return true
        case .toolStarted(_, _, let agent): return agent == nil
        case .toolEnded(let call, _, let agent): return agent == nil && !(calls[call]?.bySubagent ?? false)
        default: return false
        }
    }

    /// The context's fill and its peak.
    public mutating func forgetTenths() {
        contextTenths = nil
        lastTenthAt = nil
        tenthPeak = nil
        compactedSinceReading = false
    }

    private mutating func hear(_ agent: String, at date: Date) {
        guard !stoppedAgents.contains(agent) else { return }
        heard[agent] = date
        if heard.count > TabAgent.recordCap,
           let oldest = heard.min(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
            heard[oldest.key] = nil
        }
    }

    /// Brings the session up to `date` before an event: a compaction nobody ended is let go, and a kind whose hold
    /// ended in the meantime is taken as shown since that end.
    private mutating func settle(at date: Date) {
        if let since = compactingSince, !Self.isLive(since, at: date) { compactingSince = nil }
        let wanted = Self.newest(calls)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= TabAgent.toolHold {
            shown = Shown(kind: wanted, since: shown.since.addingTimeInterval(TabAgent.toolHold))
        }
    }

    /// A reading of the context in tenths. Only a tenth over the session's peak is a new one, once however far it
    /// jumped, so a percent that wobbles at a tenth's edge starts nothing twice. The peak comes down to a reading
    /// under what is shown after a compaction, or two or more tenths under it, as after a rewind.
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

    private static func remember(_ id: String, in list: inout [String]) {
        guard !list.contains(id) else { return }
        list.append(id)
        if list.count > TabAgent.earlyEndMemory { list.removeFirst(list.count - TabAgent.earlyEndMemory) }
    }

    static func isLive(_ since: Date, at date: Date) -> Bool {
        date.timeIntervalSince(since) < TabAgent.hookSilence
    }

    /// The kind of the newest call still running, `none` with none. Ties go by id so the choice is the same every
    /// time.
    private static func newest(_ calls: [String: Call]) -> ToolKind {
        var best: (at: Date, id: String, kind: ToolKind)?
        for (id, call) in calls {
            if best == nil || (call.at, id) > (best!.at, best!.id) { best = (call.at, id, call.kind) }
        }
        return best?.kind ?? .none
    }

    // MARK: What the session says

    /// The subagents at work.
    public var agentIDs: Set<String> { Set(heard.keys) }

    /// How many subagents the scene counts.
    public var agents: Int { min(heard.count, TabAgent.agentCap) }

    /// The kind shown before time passes.
    var shownTool: ToolKind { shown.kind }

    var callCount: Int { calls.count }

    /// The tool kind to show at `date`: the newest open call's, once the kind shown has been up its hold.
    public func tool(at date: Date) -> ToolKind {
        let wanted = Self.newest(calls)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= TabAgent.toolHold { return wanted }
        return shown.kind
    }

    /// The next moment after `date` at which the kind shown, the compaction, a turn whose request failed, a
    /// finish or the quiet of a session that works change by themselves, nil when none will.
    public func nextChange(after date: Date) -> Date? { nextChange(after: date, quiet: true) }

    /// The same, with the quiet's moment or without it, for a holder that counts the work from its own start.
    func nextChange(after date: Date, quiet: Bool) -> Date? {
        var moments: [Date] = []
        if Self.newest(calls) != shown.kind { moments.append(shown.since.addingTimeInterval(TabAgent.toolHold)) }
        if let since = compactingSince { moments.append(since.addingTimeInterval(TabAgent.hookSilence)) }
        if let waitStart { moments += [waitStart, waitStart.addingTimeInterval(TabAgent.alarmEnds)] }
        if let question { moments += [question.at.addingTimeInterval(Director.sweep), question.at.addingTimeInterval(TabAgent.alarmEnds)] }
        if case .ended(let ended) = activity { moments.append(ended.at.addingTimeInterval(TabAgent.alarmEnds)) }
        if quiet, phase(at: date) == .working, let since = quietSince {
            moments.append(since.addingTimeInterval(SceneSignals.stalledAfter * 60))
        }
        return moments.filter { $0 > date }.min()
    }

    // MARK: Phases

    public enum Phase: Equatable, Sendable { case idle, working, asking, done, failed, limited }
    public enum TurnEnd: Equatable, Sendable { case done, failed, limit }

    public struct Ended: Equatable, Sendable {
        public var end: TurnEnd
        public var at: Date

        public init(end: TurnEnd, at: Date) {
            self.end = end
            self.at = at
        }
    }

    public struct Plan: Equatable, Sendable {
        public var steps: Int
        public var done: Int

        public init(steps: Int, done: Int) {
            self.steps = steps
            self.done = done
        }
    }

    /// How long a turn whose request failed, with nothing that succeeded after it, is still taken as working: Codex
    /// retries for a while and then waits for the network with no end (A6).
    public static let requestGrace: TimeInterval = 30

    /// When the session's wait began, if it waits: the question's moment, the turn's end, or when a turn whose
    /// request failed counts as failed. Read beside `phase(at:)`, which says whether it still waits.
    var waitBegan: Date? {
        if let question { return question.at }
        if case .ended(let ended) = activity { return ended.at }
        return waitStart
    }

    /// When a turn whose request failed counts as failed, if nothing that succeeds comes first.
    private var waitStart: Date? {
        guard activity == .working, let failedRequest else { return nil }
        return failedRequest.at.addingTimeInterval(Self.requestGrace)
    }

    /// What the hooks alone say the session does at `date`.
    public func phase(at date: Date) -> Phase {
        if question != nil { return .asking }
        switch activity {
        case .idle: return .idle
        case .working:
            if let failing = waitStart, date >= failing {
                // Over after the alarm's thirty minutes, as a turn's failure is.
                return date.timeIntervalSince(failing) >= TabAgent.alarmEnds ? .idle : .failed
            }
            return .working
        case .ended(let ended):
            if date.timeIntervalSince(ended.at) >= TabAgent.alarmEnds { return .idle }
            return ended.end == .done ? .done : .failed
        case .limited: return .limited
        }
    }

    /// Since when the session has been in its phase at `date`; nil when it is idle.
    public func phaseSince(at date: Date) -> Date? {
        if let question { return question.at }
        switch activity {
        case .idle: return nil
        case .working:
            if let failing = waitStart, date >= failing { return failing }
            return workStart
        case .ended(let ended):
            return date.timeIntervalSince(ended.at) >= TabAgent.alarmEnds ? nil : ended.at
        case .limited: return limitedSince
        }
    }

    /// Since when the conversation has worked without a break, nil while it does not, or asks.
    public var workingSince: Date? {
        guard activity == .working, question == nil else { return nil }
        return workStart
    }

    /// Since when the session that works has said nothing: the later of its last line and its work's start, so a
    /// line of an older turn makes no new turn stalled at its start.
    var quietSince: Date? { [heardAt, workingSince].compactMap { $0 }.max() }

    /// What the session waits for at `date`, urgent once a question has waited `SceneSignals.urgentAfter`.
    func wait(at date: Date) -> AgentWait {
        switch phase(at: date) {
        case .asking:
            guard let since = question?.at else { return .asking }
            return date.timeIntervalSince(since) >= SceneSignals.urgentAfter ? .urgent : .asking
        case .done: return .done
        case .failed: return .failed
        case .idle, .working, .limited: return .none
        }
    }

    /// The session as the scene's sum reads it, outside any tab: nobody types into it, so its wait is waited on
    /// until it ends.
    public func view(kind: AgentKind, at date: Date) -> AgentView {
        var v = AgentView()
        v.kind = kind
        v.key = "\(kind.rawValue):\(session ?? "")"
        v.wait = wait(at: date)
        if v.wait != .none {
            v.waitingSince = phaseSince(at: date)
            v.waitedSince = v.waitingSince
            v.alarm = TabAgent.alarm(since: v.waitingSince, at: date)
        }
        v.works = phase(at: date) == .working
        v.workingSince = v.works ? workingSince : nil
        fill(&v, at: date)
        return v
    }

    /// What a view takes from the hooks whoever holds them.
    func fill(_ v: inout AgentView, at date: Date) {
        v.limitedSince = limitedSince
        v.limitResetAt = limitResetAt
        v.heardAt = heardAt
        v.eventAt = eventAt
        v.tool = tool(at: date)
        v.agents = agents
        v.background = background
        if let since = compactingSince, Self.isLive(since, at: date) { v.compactingSince = since }
        v.compactedAt = compactedAt
        v.contextTenths = contextTenths
        v.lastTenthAt = lastTenthAt
        v.plan = plan
        v.interruptedAt = interruptedAt
        v.stepDoneAt = stepDoneAt
        v.resumedAt = resumedAt
    }
}

