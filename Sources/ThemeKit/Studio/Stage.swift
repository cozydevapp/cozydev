import CozyCore
import Foundation

/// How `Stage` speaks to the app: one line sent and its reply, and a wait between two looks at it.
public protocol StageTransport {
    /// The app's reply, without its newline.
    func send(_ line: String) throws -> String
    func wait(_ seconds: Double)
}

/// The app's remote socket: each line on a connection of its own, as `cozydev-theme remote` sends it.
public struct SocketTransport: StageTransport {
    public var socket: String

    public init(socket: String) { self.socket = socket }

    public func send(_ line: String) throws -> String {
        try RemoteClient.send(line, to: socket)
    }

    public func wait(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }
}

/// What a staging did and what the app showed: the words sent, the scene's second each step was sent at, the steps
/// that gave up, the moment's expectations judged on the app's states, and his route in the judged window.
public struct StageRecord: Codable, Equatable {
    public var sent: [String]
    /// The scene's second each step was sent at.
    public var applied: [Double?]
    public var gaveUp: [Int]
    /// The steps the play ended before: neither sent nor given up, because the scene's seconds passed the moment's
    /// run first (the window had no scene, or the app's polls lagged the run's ticks).
    public var unsent: [Int]
    public var expectations: [ExpectationResult]
    /// The judged window's number and size in points beside the moment's, as the play found them once arranged:
    /// "window 1: 960 × 600 pt, the moment's 960 × 600", with why when the app could not size it.
    public var window: String
    /// Played with `anyway` on a Mac nobody had touched for longer than the app's limit: its scene stood still, so
    /// what it shows guides and does not count.
    public var guiding: Bool = false
    /// The judged window's width and height.
    public var size: [Int]
    public var notes: [String]
    /// The judged window's, from the samples.
    public var route: [RouteStop]
    /// The scene file the app shows, as its `state` names it.
    public var doc: String
    /// The times the judged window stopped drawing and the scene was held until it drew again.
    public var held: [Held]
    /// The judged window's text's right edge, as its state gave it: the tool's run of a shot is drawn with it.
    public var textRight: Double?
    /// For each step, the director tick of the last frame the app had made when it took the step, as its reply
    /// named it; nil for a step not sent or an older app's reply.
    public var afterTicks: [Int?]
    /// The captures asked for, in the order of their seconds.
    public var shots: [StageShot]
    /// For an agent's moment, the scene's second the player ran each of its steps at, from played.jsonl (wall seconds
    /// after the restart, which are the scene's at speed 1); nil for a step it had not run when the play ended.
    public var agentSent: [Double?] = []
    /// What carries the judged view, as its state says it ("terminal", "window", "panel", "background"); nil from a
    /// build that does not say.
    public var kind: String? = nil

    /// The judged view is a scene outside the terminal, which has no text: a shot's tool picture is drawn without one.
    public var isSurface: Bool { kind.map { $0 != SurfaceKind.terminal.rawValue } ?? false }

    /// Whether the judged view shows a glyph theme in a strip, by its kind: a terminal and the panel do, whatever their
    /// size; nil when the build does not say.
    public var inStrip: Bool? {
        kind.map { $0 == SurfaceKind.terminal.rawValue || $0 == SurfaceKind.panel.rawValue }
    }
}

/// A capture asked for in a play: the scene's second it was asked at or after, and the folder the app named in its
/// reply, which the tool reads only inside the app's state folder (`AppFrames.read`).
public struct StageShot: Codable, Equatable {
    public var asked: Double
    public var folder: String
    public init(asked: Double, folder: String) {
        self.asked = asked
        self.folder = folder
    }
}

/// A hold: the scene was paused at `from` (its second) because the window stopped drawing, for `seconds` of wall time.
public struct Held: Codable, Equatable {
    public var from: Double
    public var seconds: Double
    public init(from: Double, seconds: Double) {
        self.from = from
        self.seconds = seconds
    }
}

/// How a play is run.
public struct StageOptions {
    /// The view the play judges and its shots keep: by number or by kind; the lowest-numbered when nil.
    public var window: ViewPick? = nil
    public var poll: Double = 0.1
    /// The sha-256 of the scene file the tool baked; nil skips the check (only tests pass nil).
    public var digest: String? = nil
    /// Reset the remote after the play, whether it held, failed or threw.
    public var end: Bool = false
    /// Wall seconds the window may stay hidden before the play gives up.
    public var holdLimit: Double = 600
    /// The scene's seconds at which `frames 3` is sent, on the first poll at or past each.
    public var shots: [Double] = []
    public var app: AppFolder? = nil
    /// The state folder of the app the socket reaches, where its captures are written; the app's own folder when nil.
    public var stateFolder: URL? = nil
    public var now: () -> Date = Date.init
    /// Seconds since the Mac's last input, read before anything is sent.
    public var idle: () -> Double = { Quiet.idleSeconds() }
    /// Play on a Mac nobody has touched for longer than the app's limit, and mark the record as guiding.
    public var anyway = false
    /// Given the judged view's kind once the app's state names it, before anything is sent: a glyph stage lints its
    /// moment against the form that view shows, which `--window 1` or the lowest-numbered view does not say up front.
    public var judges: ((SurfaceKind?) throws -> Void)? = nil
    public init() {}
}

/// The app could not be staged, or answered a word with something other than ok.
public struct StageError: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// A moment played against the live app through its remote: the world pinned, the scene restarted, the steps sent
/// as the app's own state allows, and the moment's expectations judged on what the app showed.
public enum Stage {
    /// How long the scene's seconds may stand still before the staging gives up on the app.
    static let stillLimit = 10.0

    /// The frames a shot asks for: three, so that one the display drew is among them.
    static let shotFrames = 3

    /// Why the app cannot be staged in this name's moment, or nil.
    public static func refusal(_ resolved: ResolvedMoment) -> String? {
        let name = Printable.name(resolved.moment.name)
        if let shot = resolved.shot {
            let flags = Printable.quoted(resolved.moment.about ?? Moments.flags(of: shot))
            return "\(name) is a shot of the tool's (\(flags)); the remote has no words for a shot's flags, so it "
                + "cannot be staged in the app"
        }
        if let start = resolved.moment.start {
            return "\(name) stands him at \(Printable.name(start.place)), which the app cannot do"
        }
        return lapseRefusal(resolved.moment) ?? sightRefusal(resolved.moment)
    }

    /// Why a moment with a lapse cannot be played: the app runs its own clock, which the tool's run is compared with,
    /// so the lapse is seen in a film or in an app started with one. Nil without a lapse, or with a lapse of 1.
    static func lapseRefusal(_ moment: Moment) -> String? {
        guard let lapse = moment.lapse, lapse != 1 else { return nil }
        return "\(Printable.name(moment.name)) has a lapse of \(Moments.plain(lapse)): stage plays the app's own clock; "
            + "film a lapse with clip or shot --film, or show it with app start --lapse"
    }

    /// Why a moment whose step waits on what is seen cannot be played: the app does not read its own frames, so the
    /// step would never be sent. Nil when no step waits on a sight atom.
    static func sightRefusal(_ moment: Moment) -> String? {
        guard let (step, atom) = moment.firstSightInAWhen else { return nil }
        return "\(Printable.name(moment.name)): step \(step) waits on \(Printable.atom(atom)), which only the tool's run "
            + "can see; stage cannot play it"
    }

    /// `spots` is where he stands at each place in a window of a size, for the route. The scene the app shows must
    /// be the one `options.digest` names. With `options.end` the remote is reset when the play has ended, and when
    /// it fails after its first word was sent, before the error is thrown.
    public static func play(
        _ moment: Moment, transport: StageTransport, options: StageOptions,
        spots: (_ width: Int, _ height: Int) -> [String: ManSpot]
    ) throws -> StageRecord {
        var sent: [String] = []
        let record: StageRecord
        do {
            record = try run(moment, transport: transport, options: options, sent: &sent, spots: spots)
        } catch {
            // Only a play that began is reset: `front` and `size` before it change no scene.
            guard options.end, sent.contains("reset") else { throw error }
            _ = try? transport.send("reset")
            if let error = error as? StageError { throw StageError(error.message + "; the remote is reset") }
            throw error
        }
        if options.end {
            // `reset` ends a running capture, so a shot asked near the play's end is let finish first.
            if let state = options.stateFolder ?? options.app?.url { waitForShots(record.shots, stateFolder: state, transport: transport) }
            let reply = try transport.send("reset")
            guard reply.hasPrefix("ok") else {
                throw StageError("cozydev answered \"reset\" with \(Printable.quoted(reply))")
            }
        }
        return record
    }

    /// Shots the app can keep and the tool can name: each its own second, no more than the capture folders the app keeps
    /// (an older one is removed before the play ends).
    static func checkShots(_ shots: [Double]) throws {
        guard Set(shots).count == shots.count else {
            throw StageError("--shots names a second twice: each shot's pictures are named by its second")
        }
        guard shots.count <= CapturedFrame.kept else {
            throw StageError("--shots asks \(shots.count) shots; the app keeps \(CapturedFrame.kept) captures at most")
        }
    }

    /// The most wall seconds a shot's capture is waited for before `reset`, and before the shot is read.
    static let captureWait = 10.0

    /// Waits until every shot's capture folder (inside the app's state folder) has ended, or `captureWait` passed.
    static func waitForShots(_ shots: [StageShot], stateFolder: URL, transport: StageTransport) {
        let folders = shots.compactMap { try? AppFrames.inside(URL(fileURLWithPath: $0.folder), stateFolder: stateFolder) }
        var waited = 0.0
        while waited < captureWait, !folders.allSatisfy(AppFrames.ended) {
            transport.wait(0.1)
            waited += 0.1
        }
    }

    private static func run(
        _ moment: Moment, transport: StageTransport, options: StageOptions, sent: inout [String],
        spots: (_ width: Int, _ height: Int) -> [String: ManSpot]
    ) throws -> StageRecord {
        let poll = options.poll
        // A lapse the app would not play, or a step that waits on what is seen and could never be sent: refused before
        // the app is asked anything.
        if let refusal = lapseRefusal(moment) ?? sightRefusal(moment) { throw StageError(refusal) }
        // An agent's moment is played by the player in the app's tab, which the tool reaches through the app's folder,
        // and on the wall clock, which may not be in its hours.
        let agent = moment.isAgents
        try checkAgent(moment, options: options)
        // Shots the app can keep and the tool can name: each its own second, and no more than the capture folders the
        // app keeps (an older one is removed before the play ends); they are kept of the judged view.
        try checkShots(options.shots)
        // What the app is, before anything is sent.
        let first = try state(transport)
        let judged = try judgedView(first, options.window).number
        if let digest = options.digest, first.digest != digest {
            throw StageError(
                first.digest == nil
                    ? "cozydev does not say which scene file it shows: it is an older build"
                    : "cozydev shows another scene file than the theme's bake: run app start again")
        }
        var notes: [String] = []
        if first.windows.count > 1, options.window == nil {
            notes.append("\(first.windows.count) windows: staged in all, judged in window \(judged)")
        }
        let (said, guiding) = try untouched(moment, first: first, options: options)
        notes += said
        let arranged = try arrangeSurface(moment, judged: judged, first: first)
            ?? arrange(moment, transport: transport, judged: judged, first: first, poll: options.poll)
        sent += arranged.words
        // The tool bakes the theme just before it stages, and an app that watches the baked file reloads it a moment
        // later: a reload after this state would put a fresh scene in under the steps, so the play stops on one.
        let reloads = first.reloads
        // A recipe that asks for a still window is staged in one; otherwise a still window is said once.
        let asksStill = asksStill(moment)
        var saidStill = false

        @discardableResult func say(_ line: String) throws -> String {
            let reply = try transport.send(line)
            sent.append(line)
            guard reply.hasPrefix("ok") else {
                throw StageError("cozydev answered \(Printable.quoted(line)) with \(Printable.quoted(reply))")
            }
            return reply
        }
        var saidUntimed = false

        // The overrides cleared, the world pinned, the scene's seconds from 0, and the caption.
        var header = Moments.header(moment)
        if let at = moment.at {
            guard let date = ShotOptions.date(at, in: ShotOptions.stockholmZone) else {
                throw StageError("at: \(Printable.quoted(at)) is not a whole date and time like 2026-10-26T13:00")
            }
            header[0] = "at \(instant(date))"
        }
        let steps = moment.steps ?? []
        try say("reset")
        for word in header { try say(word) }
        try say("restart")
        let play = try writePlay(moment, options: options)
        let forced = steps.isEmpty ? "nothing" : steps.map(\.do).joined(separator: " · ")
        try say("caption " + String("staged: \(moment.name) · forced: \(forced)".prefix(200)))

        // The steps as the app's state allows, until the scene's seconds pass the run the moment needs.
        let end = Expectations.seconds(moment)
        var samples: [(seconds: Double, state: SceneState)] = []
        var applied = [Double?](repeating: nil, count: steps.count)
        var afterTicks = [Int?](repeating: nil, count: steps.count)
        var gaveUp: [Int] = []
        var next = 0, waitFrom = 0.0
        /// The second the next step's `when` first held at, while its `wait` holds its word back.
        var heldAt: Double?
        var size = [0, 0]
        var textRight: Double?
        let shots = options.shots.sorted()
        var asked: [StageShot] = []
        var lastSeconds = -Double.infinity, stillFor = 0.0
        var held: [Held] = []
        /// The app's state, with what must not change under a play checked.
        func observe() throws -> (app: AppState, shown: AppState.WindowState) {
            let app = try state(transport)
            guard let shown = app.windows.first(where: { $0.number == judged }) else {
                throw StageError("window \(judged) closed while it was staged")
            }
            if app.reloads != reloads {
                throw StageError(
                    "cozydev reloaded its scene file \(Expectations.plain(max(app.seconds, 0))) s into the play: "
                        + "stage it again")
            }
            return (app, shown)
        }
        while true {
            let (app, shown) = try observe()
            // A window that stops drawing holds its last state while the seconds run on, and the play would judge a
            // frozen scene: the scene is paused until it draws again, and the play goes on from there.
            if shown.motion == "hidden" {
                if agent {
                    throw StageError(
                        "window \(judged) stopped drawing at \(Expectations.plain(max(app.seconds, 0))) s (hidden, or the "
                            + "screen is locked): an agent's moment runs on the wall clock and cannot be held; bring it "
                            + "to the front, unlock and stage it again")
                }
                try say("pause")
                // The wall time held: the polls' waits, or the clock's reading if a slow app made it longer.
                var waited = 0.0, polled = 0.0
                let began = options.now()
                while true {
                    transport.wait(poll)
                    polled += poll
                    waited = max(polled, options.now().timeIntervalSince(began))
                    if try observe().shown.motion != "hidden" { break }
                    if waited >= options.holdLimit {
                        throw StageError(
                            "window \(judged) stayed hidden for \(Moments.plain(options.holdLimit)) s (hidden, or the "
                                + "screen is locked): bring it to the front, unlock and stage it again")
                    }
                }
                try say("play")
                let stopped = max(app.seconds, 0)
                held.append(Held(from: stopped, seconds: waited))
                notes.append(
                    "window \(judged) stopped drawing at \(Expectations.plain(stopped)) s and was held "
                        + "\(Moments.plain(waited.rounded())) s")
                (lastSeconds, stillFor) = (-Double.infinity, 0)
                continue
            }
            if shown.motion == "still", !asksStill, !saidStill {
                notes.append(
                    "window \(judged) is held still (idle, Low Power or Reduce Motion): its scene is drawn about once a "
                        + "minute, so the states are that old")
                saidStill = true
            }
            size = [shown.width, shown.height]
            textRight = shown.textRight
            // After `restart` the window has no scene until it has drawn a frame, and a signal sent in that gap would
            // stand him at the lantern at once: no step goes before a state with its scene and seconds over 0.
            if let scene = shown.scene, app.seconds > 0 {
                samples.append((app.seconds, scene))
                var sentNow = false
                while next < steps.count {
                    let step = steps[next]
                    if let at = step.at {
                        guard app.seconds >= at else { break }
                    } else if let held = heldAt {
                        // Its atoms held: the word goes once its wait has passed, whether they still hold or not.
                        guard app.seconds - held >= (step.wait ?? 0) else { break }
                    } else if sentNow {
                        // A `when` watches the scene react to the step before it: this state is from before a step
                        // sent on this poll, so it is judged from the next poll on. A give-up sends nothing, so a
                        // `when` after one is judged at once.
                        break
                    } else if scene.holds(step.when ?? []) != true {
                        guard app.seconds - waitFrom >= (step.within ?? Moments.defaultWait) else { break }
                        gaveUp.append(next)
                        waitFrom = app.seconds
                        next += 1
                        continue
                    } else if let wait = step.wait, wait > 0 {
                        // Held on this poll, where it would be sent without its wait: it is sent that long after.
                        heldAt = app.seconds
                        break
                    }
                    heldAt = nil
                    let reply = try say(step.do)
                    // The second the app took the word at; an older app says none, and the state's is kept.
                    afterTicks[next] = RemoteReply.afterTick(in: reply)
                    if let taken = RemoteReply.seconds(in: reply) {
                        applied[next] = taken
                    } else {
                        applied[next] = app.seconds
                    }
                    if afterTicks[next] == nil {
                        if !saidUntimed {
                            notes.append(
                                "cozydev does not say when it took a word (an older build): each step is put on the "
                                    + "first tick after the second it was sent at, which can be a tick early")
                            saidUntimed = true
                        }
                    }
                    waitFrom = app.seconds
                    next += 1
                    sentNow = true
                }
                // Each shot on the first poll at or past its second. A window drawn seldom may still be taking the
                // last shot's frames, which the app refuses to overlap: the shot is asked again on the next poll.
                while asked.count < shots.count, app.seconds >= shots[asked.count] {
                    let word = framesWord(judged: judged, in: first)
                    let reply = try transport.send(word)
                    sent.append(word)
                    if reply.hasPrefix("error: a capture is running") { break }
                    guard reply.hasPrefix("ok frames "), let into = reply.range(of: " into ") else {
                        throw StageError("cozydev answered \(Printable.quoted(word)) with \(Printable.quoted(reply))")
                    }
                    asked.append(StageShot(asked: shots[asked.count], folder: String(reply[into.upperBound...])))
                }
            }
            if app.seconds > end { break }
            // An app whose scene's seconds stand still would be polled for ever.
            if app.seconds == lastSeconds {
                stillFor += poll
                if stillFor >= stillLimit {
                    throw StageError(
                        "the scene's seconds stood at \(Expectations.plain(app.seconds)) s for "
                            + "\(Moments.plain(stillLimit)) s of polls: is the scene paused?")
                }
            } else {
                (lastSeconds, stillFor) = (app.seconds, 0)
            }
            transport.wait(poll)
        }

        let (agentSent, playNotes) = readPlay(play, options: options)
        notes += playNotes
        return StageRecord(
            sent: sent, applied: applied, gaveUp: gaveUp, unsent: Array(next..<steps.count),
            expectations: Expectations.judge(moment, samples: samples, applied: applied, slack: poll),
            window: arranged.line, guiding: guiding, size: size, notes: notes,
            route: MotionMeasures.route(samples, spots: spots(size[0], size[1])), doc: first.doc, held: held,
            textRight: textRight, afterTicks: afterTicks, shots: asked, agentSent: agentSent,
            kind: first.windows.first { $0.number == judged }?.kind)
    }

    // MARK: An agent's play

    /// An agent's moment is played by the player in the app's tab, which the tool reaches through the app's folder,
    /// and on the wall clock, which may not be in its hours: refused without an app, and outside its hours. Nothing
    /// for a moment that is not an agent's. A glyph theme's stage asks the same.
    static func checkAgent(_ moment: Moment, options: StageOptions) throws {
        guard moment.isAgents else { return }
        guard options.app != nil else { throw StageError("an agent's moment needs an app started with app start") }
        if let hours = moment.hours, let refusal = outsideHours(hours, now: options.now()) {
            throw StageError("\(Printable.name(moment.name)) \(refusal)")
        }
    }

    /// An agent's play as it was written into the app's folder, and the size played.jsonl had before it: the lines
    /// the player writes for this play come after that.
    struct WrittenPlay {
        var play: Play
        var playedFrom: UInt64
    }

    /// The moment's agent steps written into the app's folder as a play for the player in its tab, to be called just
    /// after `restart` was answered, since the player counts the steps from then; nil for a moment that is not an
    /// agent's.
    static func writePlay(_ moment: Moment, options: StageOptions) throws -> WrittenPlay? {
        guard moment.isAgents, let folder = options.app else { return nil }
        let playedFrom = Player.playedSize(folder: folder.url)
        let written = Play(session: UUID().uuidString, restarted: options.now(), steps: moment.agent ?? [])
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(written).write(to: folder.url.appendingPathComponent(Player.playFile), options: .atomic)
        } catch {
            throw StageError("the play could not be written into the app's folder: \(Printable.quoted("\(error)"))")
        }
        return WrittenPlay(play: written, playedFrom: playedFrom)
    }

    /// What the player said of a written play once the play has ended: the second it ran each step at (nil for one it
    /// had not run), and notes for the plays it refused since and for a play of which it ran nothing.
    static func readPlay(_ written: WrittenPlay?, options: StageOptions) -> (sent: [Double?], notes: [String]) {
        guard let written, let folder = options.app else { return ([], []) }
        let play = written.play
        let (played, refused) = Player.record(session: play.session, folder: folder.url, from: written.playedFrom)
        var notes = refused.map { "the player refused a play: \(Printable.quoted($0))" }
        if played.isEmpty, !play.steps.isEmpty {
            notes.append("the player ran no step: is the app's tab running it? (app start the app again)")
        }
        return (play.steps.indices.map { played[$0] }, notes)
    }

    /// A Mac nobody has touched for longer than the app's saving mode allows holds the scene still, and the play
    /// would judge a frozen scene: also one that is not still yet but would go still before the play's end. Refused
    /// unless `options.anyway`, which plays it as guiding; the notes say so. A recipe that sets its own motion holds
    /// the policy off.
    static func untouched(_ moment: Moment, first: AppState, options: StageOptions) throws -> (notes: [String], guiding: Bool) {
        let idle = options.idle()
        let limit = first.saving == "saver" ? MotionPolicy.awayInSaver : MotionPolicy.awayInFull
        // A play longer than the limit itself cannot be helped by a touch before it, and is held to the old rule.
        let length = Expectations.seconds(moment)
        if moment.motion == nil, idle >= limit || (length < limit && idle + length >= limit) {
            let untouched =
                idle >= limit
                ? "the Mac has been untouched for \(Int(idle / 60)) min; the scene stands still until someone touches it"
                : "the Mac has been untouched for \(Int(idle / 60)) min, and the scene would stand still \(Int(limit - idle)) s "
                    + "into a play of \(Int(length)) s: touch it first"
            guard options.anyway else { throw StageError(untouched + " (--anyway plays it as guiding only)") }
            return ([untouched + ": played with --anyway, so what it shows guides only"], true)
        } else if moment.motion == nil, length >= limit {
            // Not refused, since no touch before it could carry it to its end, but said: it needs one on the way.
            return ([
                "the play is \(Int(length)) s, longer than the \(Int(limit / 60)) min after which an untouched Mac holds the "
                    + "scene still: touch the Mac during it, or what it shows after that is of a still scene"
            ], false)
        }
        return ([], false)
    }

    /// Wall seconds a window is waited for to draw after `front`.
    static let frontWait = 2.0

    /// The judged window made ready before the play's first word: brought front when it draws nothing (hidden behind
    /// another app) or, in `saver`, is held still (behind another app, unless the recipe asks for still), and sized to the moment's size when it has another (a moment of size `full`, or a glyph moment of a surface's shape, is not sized: staging in the panel is `stage --window panel`). The
    /// words sent, and the window's line from the size the app then names, never from the one asked for. A window
    /// still hidden after `front` (a locked screen, a display asleep) is refused; one the app could not size is said
    /// in the line and played.
    static func arrange(
        _ moment: Moment, transport: StageTransport, judged: Int, first: AppState, poll: Double, glyphs: Bool = false
    ) throws -> (words: [String], line: String) {
        var words: [String] = []
        var shown = try window(judged, in: first)
        let drawsNothing = "window \(judged) draws nothing (hidden, or the screen is locked): bring it to the front and unlock"
        // The remote's `front` takes no window's number: it activates the app, which shows every window of an app
        // that was hidden or behind another, and raises the lowest-numbered one. A judged window of another number
        // that is still hidden after it (minimised, say) is refused with that said.
        let lowest = first.windows.map(\.number).min()
        if shown.motion == "hidden" {
            let reply = try transport.send("front")
            words.append("front")
            guard reply.hasPrefix("ok") else {
                throw StageError(drawsNothing + "; cozydev answered \"front\" with \(Printable.quoted(reply))")
            }
            var waited = 0.0
            while true {
                shown = try window(judged, in: try state(transport))
                if shown.motion != "hidden" { break }
                guard waited < frontWait else {
                    throw StageError(
                        judged == lowest
                            ? drawsNothing
                            : drawsNothing + " (front was sent, and it raises only the lowest-numbered window\(lowest.map { ", \($0)" } ?? ""))")
                }
                transport.wait(poll)
                waited += poll
            }
        } else if shown.motion == "still", first.saving == "saver", !asksStill(moment), judged == lowest {
            // In `saver` a window behind another app is held still rather than hidden. It is brought front too; one
            // still held still after it (battery, Low Power) is played, and the play's note says so.
            // Only the lowest-numbered window: in `saver` the key window alone moves, and `front` makes that one key,
            // so for another window it would change the screen and help nothing.
            let reply = try transport.send("front")
            words.append("front")
            if reply.hasPrefix("ok") {
                var waited = 0.0
                while true {
                    shown = try window(judged, in: try state(transport))
                    if shown.motion != "still" || waited >= frontWait { break }
                    transport.wait(poll)
                    waited += poll
                }
            }
        }
        let wanted = moment.sizes?.first ?? "960x600"
        guard let parsed = try? ShotOptions.parse(["--size", wanted]) else {
            throw StageError("sizes: \(Printable.quoted(wanted)) is neither full nor points like 960x600")
        }
        // Full is not a terminal's size, nor for a glyph theme a surface's shape (the panel, a corner, half): the
        // window is left alone. A format-1 moment's shape sizes the terminal as it always did (Codex, 2026-12-21).
        let full = wanted == "full" || (glyphs && ShotOptions.surfaces.contains(wanted))
        var unsized: String?
        if !full, shown.width != parsed.width || shown.height != parsed.height {
            // `size` without a number sizes the lowest-numbered window.
            let word = "size \(parsed.width)x\(parsed.height)" + (judged == lowest ? "" : " \(judged)")
            let reply = try transport.send(word)
            words.append(word)
            shown = try window(judged, in: try state(transport))
            if !reply.hasPrefix("ok") {
                let prefix = "error: size: "
                unsized = reply.hasPrefix(prefix) ? String(reply.dropFirst(prefix.count)) : Printable.quoted(reply)
            } else if shown.width != parsed.width || shown.height != parsed.height {
                unsized = "cozydev answered ok and the window kept another size"
            }
        }
        var line = "window \(judged): \(shown.width) × \(shown.height) pt, the moment's "
            + (full ? wanted : "\(parsed.width) × \(parsed.height)")
        if let unsized { line += " (not sized: \(unsized))" }
        return (words, line)
    }

    /// A surface's view (a scene outside the terminal) made ready: it is neither brought front nor sized, since the
    /// remote's `front` and `size` act on the terminal's windows and the surface keeps the shape its place gives it.
    /// One that draws nothing (covered, resting, or the screen locked) is refused. Nil for a terminal's view.
    static func arrangeSurface(_ moment: Moment, judged: Int, first: AppState) throws -> (words: [String], line: String)? {
        let shown = try window(judged, in: first)
        guard let kind = shown.kind, kind != SurfaceKind.terminal.rawValue else { return nil }
        if shown.motion == "hidden" {
            throw StageError(
                "window \(judged) (\(kind)) draws nothing (covered, resting, or the screen is locked): show it and stage again")
        }
        let wanted = moment.sizes?.first ?? "960x600"
        return ([], "window \(judged) (\(kind)): \(shown.width) × \(shown.height) pt, the surface's own size, not the moment's \(wanted)")
    }

    /// The word that keeps a shot's frames of the judged view: the plain `frames` for the lowest-numbered, which
    /// every build takes, else with the view's number.
    static func framesWord(judged: Int, in first: AppState) -> String {
        judged == first.windows.map(\.number).min() ? "frames \(shotFrames)" : "frames \(shotFrames) \(judged)"
    }

    /// Whether the recipe asks for a still window, as its motion or as a step.
    static func asksStill(_ moment: Moment) -> Bool {
        moment.motion == "still" || (moment.steps ?? []).contains { $0.do == "motion still" }
    }

    /// The window numbered `number` in the app's state.
    private static func window(_ number: Int, in state: AppState) throws -> AppState.WindowState {
        guard let found = state.windows.first(where: { $0.number == number }) else {
            throw StageError("window \(number) closed while it was staged")
        }
        return found
    }

    /// A recipe of what the app shows: for the tool only, since it stands him.
    public static func saved(name: String, from state: AppState, window: Int? = nil) throws -> Moment {
        let shown = try judgedWindow(state, window)
        guard let scene = shown.scene else {
            throw StageError("window \(shown.number) has no scene yet: it has drawn no frame")
        }
        var moment = Moment(name: name, about: "saved from the app")
        moment.at = local(state.day)
        moment.sizes = ["\(shown.width)x\(shown.height)"]
        moment.textRight = shown.textRight.map(Moment.TextRight.at)
        if let weather = scene.weather {
            var words = ["\(weather.code)", Moments.plain(weather.wind), Moments.plain(weather.cloudiness)]
            if let kp = weather.kp { words.append(Moments.plain(kp)) }
            moment.weather = words.joined(separator: " ")
        }
        moment.place = "\(Moments.plain(scene.place.latitude)),\(Moments.plain(scene.place.longitude))"
        if let man = scene.man, let place = man.place, !man.hidden {
            moment.start = Moment.Start(place: place, pose: man.pose, facingRight: man.facingRight)
        }
        // The signals that are on, each a step at 0, in the remote's words and within its ranges.
        let signals = scene.signals
        var words: [String] = []
        if ["asking", "done", "urgent"].contains(signals.waiting) { words.append("signal \(signals.waiting)") }
        if let tenths = signals.tenths, tenths > 0 { words.append("fish \(min(tenths, 9))") }
        if signals.commits > 0 { words.append("commits \(min(signals.commits, GardenState.full))") }
        if let worked = signals.worked, worked >= 0 {
            words.append("work \(Int(min(worked, SceneSignals.longestWork).rounded(.down)))")
        }
        if signals.agents > 0 { words.append("agents \(min(signals.agents, 7))") }
        if signals.compacting { words.append("compact on") }
        if !words.isEmpty { moment.steps = words.map { Moment.Step(at: 0, do: $0) } }
        return moment
    }

    // MARK: Helpers

    /// Why `now` lies outside the hours "HH-HH" in Stockholm (from inclusive, to exclusive, across midnight when to
    /// is the smaller), or nil when it lies inside them.
    static func outsideHours(_ hours: String, now: Date) -> String? {
        let parts = hours.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return "has hours \(Printable.quoted(hours)) that do not read" }
        let (from, to) = (parts[0], parts[1])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ShotOptions.stockholmZone
        let hour = calendar.component(.hour, from: now), minute = calendar.component(.minute, from: now)
        let inside = from < to ? (from..<to).contains(hour) : (hour >= from || hour < to)
        guard !inside else { return nil }
        let clock = String(format: "%02d:%02d", hour, minute)
        return "is staged from \(String(format: "%02d", from)):00 to \(String(format: "%02d", to)):00 Stockholm time, "
            + "and it is \(clock): he sleeps at night"
    }

    /// The app's state, or why it gave none: an older build, or a reply that is not ok.
    static func state(_ transport: StageTransport) throws -> AppState {
        let reply = try transport.send("state")
        if reply.hasPrefix("error: no command called state") || reply.contains("does not state yet") {
            throw StageError("this cozydev does not answer state: it is an older build")
        }
        guard reply.hasPrefix("ok ") else {
            throw StageError("cozydev answered \"state\" with \(Printable.quoted(reply))")
        }
        do {
            return try AppState.read(String(reply.dropFirst(3)))
        } catch {
            throw StageError("cozydev's state does not read: \(Printable.quoted("\(error)"))")
        }
    }

    /// The window named, or the one with the lowest number.
    static func judgedWindow(_ state: AppState, _ window: Int?) throws -> AppState.WindowState {
        try judgedView(state, window.map(ViewPick.number))
    }

    /// The view picked by its number or its kind (the lowest-numbered of that kind), or the one with the lowest
    /// number when nil.
    static func judgedView(_ state: AppState, _ pick: ViewPick?) throws -> AppState.WindowState {
        guard !state.windows.isEmpty else { throw StageError("cozydev has no window") }
        let sorted = state.windows.sorted { $0.number < $1.number }
        switch pick {
        case nil: return sorted[0]
        case .number(let window):
            guard let named = sorted.first(where: { $0.number == window }) else {
                let numbers = sorted.map(\.number).map(String.init).joined(separator: ", ")
                throw StageError("cozydev has no window \(window); its windows are \(numbers)")
            }
            return named
        case .kind(let kind):
            guard let named = sorted.first(where: { $0.kind == kind.rawValue }) else {
                let said = sorted.map { "\($0.number) \($0.kind ?? "(kind not said)")" }.joined(separator: ", ")
                throw StageError("cozydev has no \(kind.rawValue); its windows are \(said)")
            }
            return named
        }
    }

    /// The instant with Stockholm's offset: 2026-10-26T13:00:00+01:00.
    static func instant(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = ShotOptions.stockholmZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    /// A recipe's `at` for the date: Stockholm's local time, to the minute, or to the second when it has seconds.
    static func local(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = ShotOptions.stockholmZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        var text = formatter.string(from: date)
        if text.hasSuffix(":00") { text.removeLast(3) }
        return text
    }
}
