import Foundation

/// What one agent session said through its hooks: the tool calls open, the subagents at work, the compaction and
/// the context's fill, with the moments they were heard. A tab keeps one beside the program's own reports, and a
/// session outside any tab is one alone.
///
/// An open call ends with its end, the turn's end, an interruption, the session's end or `dropWork()`; a subagent
/// with its stop, the session's end or `dropWork()`. Neither ends because time passed: a build may
/// run for an hour. Only a compaction nobody ended is let go after `TabAgent.hookSilence`.
public struct HookSession: Equatable, Sendable {
    /// What one event did that the holder of the session may answer.
    public struct Applied: Equatable, Sendable {
        /// The conversation began work: a prompt, a call of its own or a subagent's start.
        public var openedWork = false
        /// The session's end was heard.
        public var endedSession = false
        /// Another session's start or status dropped what the last one left, so the tab drops its rest too.
        public var forgot = false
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

    private var session: String?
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

    // MARK: Events

    @discardableResult public mutating func apply(_ event: HookEvent, at date: Date) -> Applied {
        settle(at: date)
        // A stop for an id never started (Claude Code sends one after every turn) opens nothing, ends nothing and
        // stamps nothing; it is remembered only so that a start heard after it opens nothing either.
        if case .agentStopped(let agent) = event, heard[agent] == nil {
            Self.remember(agent, in: &stoppedAgents)
            return Applied()
        }
        heardAt = date
        switch event {
        case .promptSubmitted, .toolStarted, .toolEnded, .agentStarted, .agentStopped: eventAt = date
        default: break
        }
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
            applied.openedWork = true
        case .toolStarted(let call, let kind, let agent):
            if let agent { hear(agent, at: date) }
            if kind == .none { break }
            // A start heard after its end is no new work.
            if let k = endedCalls.firstIndex(of: call) {
                endedCalls.remove(at: k)
                break
            }
            // A call heard late from a subagent is not the conversation's work.
            applied.openedWork = agent == nil
            calls[call] = Call(kind: kind, at: date)
            if calls.count > TabAgent.recordCap,
               let oldest = calls.min(by: { ($0.value.at, $0.key) < ($1.value.at, $1.key) }) {
                calls[oldest.key] = nil
            }
        case .toolEnded(let call, _):
            if calls.removeValue(forKey: call) == nil { Self.remember(call, in: &endedCalls) }
        case .agentStarted(let agent):
            hear(agent, at: date)
            applied.openedWork = !stoppedAgents.contains(agent)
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
        case .turnEnded, .turnFailed:
            // The turn is over, whether it ended well or not: a call still open is one whose end was lost.
            calls = [:]
        case .interrupted:
            // A denial or an Esc ends the turn with no Stop, and an Esc'd call gets no end of its own. A subagent
            // is not ended: one in the background runs on, and one in the foreground sends its own stop.
            calls = [:]
        case .status(let id, let percent, _):
            // A reading of another session is that session's start, as `sessionStart` with another id is.
            if let old = session, old != id {
                forget()
                applied.forgot = true
            }
            session = id
            // A status without the context's fill reads none.
            if let percent { read(min(percent / 10, 10), at: date) }
        case .asked, .requestEnded, .resumed, .plan, .stepAdded, .stepDone:
            // Not read by a session yet.
            break
        }
        let wanted = Self.newest(calls)
        if wanted != shown.kind, date.timeIntervalSince(shown.since) >= TabAgent.toolHold {
            shown = Shown(kind: wanted, since: date)
        }
        return applied
    }

    /// The calls, the subagents and the kind shown.
    public mutating func dropWork() {
        calls = [:]
        heard = [:]
        shown = Shown()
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

    /// The next moment after `date` at which the kind shown or the compaction change by themselves, nil when
    /// neither will.
    public func nextChange(after date: Date) -> Date? {
        var moments: [Date] = []
        if Self.newest(calls) != shown.kind { moments.append(shown.since.addingTimeInterval(TabAgent.toolHold)) }
        if let since = compactingSince { moments.append(since.addingTimeInterval(TabAgent.hookSilence)) }
        return moments.filter { $0 > date }.min()
    }
}
