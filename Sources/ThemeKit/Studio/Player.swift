import CozyCore
import Darwin
import Foundation

/// An agent moment's play, as `stage` writes it into the app's folder for the player in the app's tab.
public struct Play: Codable, Equatable {
    /// A fresh UUID per play: the app keeps its tenths and compaction per session.
    public var session: String
    /// The wall instant `restart` was answered; the steps count from here.
    public var restarted: Date
    public var steps: [Moment.AgentStep]

    public init(session: String, restarted: Date, steps: [Moment.AgentStep]) {
        self.session = session
        self.restarted = restarted
        self.steps = steps
    }
}

/// The ids a play has given so far: the open tool calls under their tool's name, the subagents started and stopped,
/// and the calls made.
public struct PlayIDs {
    public var calls: [String: [String]] = [:]
    public var agents = 0
    /// Subagents stopped: each stop closes the oldest open one, so the open ones are `stopped + 1 ... agents`.
    public var stopped = 0
    public var made = 0
    public init() {}
}

/// Why the player would not run a play.
public struct PlayRefusal: Error, Equatable {
    public var message: String
    public init(_ message: String) { self.message = message }
}

/// The player that runs as the program in the app's tab: it takes a play from the app's folder and feeds the app's own
/// hook helper with each step at its second on the wall clock, as an agent in that tab would.
public enum Player {
    public static let playFile = "play.json", playedFile = "played.jsonl", poll = 0.05
    /// Where a play is moved as it is taken, so that it is taken once.
    static let takenFile = "play.taken.json"

    /// The hook's JSON for a step: the play's session_id, hook_event_name, cwd the tab's folder; a new tool_use_id per
    /// PreToolUse pushed under its tool, and the next PostToolUse/PostToolUseFailure of that tool pops it; agent_id
    /// "agent-<n>" for SubagentStart, the oldest open one for SubagentStop.
    public static func hookJSON(_ step: Moment.AgentStep, session: String, folder: URL, ids: inout PlayIDs) -> Data {
        let hook = step.hook ?? ""
        var json: [String: Any] = ["session_id": session, "hook_event_name": hook, "cwd": folder.path]
        let tool = step.tool ?? "Tool"
        switch hook {
        case "PreToolUse":
            ids.made += 1
            let call = "toolu_play_\(ids.made)"
            ids.calls[tool, default: []].append(call)
            json["tool_name"] = tool
            json["tool_use_id"] = call
        case "PostToolUse", "PostToolUseFailure":
            json["tool_name"] = tool
            if let call = ids.calls[tool]?.popLast() {
                json["tool_use_id"] = call
            } else {
                // An end with no start: a call the app never saw, which it lets go.
                ids.made += 1
                json["tool_use_id"] = "toolu_play_\(ids.made)"
            }
        case "SubagentStart":
            ids.agents += 1
            json["agent_id"] = "agent-\(ids.agents)"
        case "SubagentStop":
            if ids.stopped < ids.agents { ids.stopped += 1 }
            json["agent_id"] = "agent-\(max(ids.stopped, 1))"
        default:
            break
        }
        return (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data()
    }

    /// The status line's JSON for a context step, as StatusLine.percent reads it.
    public static func statusJSON(percent: Int, session: String) -> Data {
        let json: [String: Any] = ["session_id": session, "context_window": ["used_percentage": percent]]
        return (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data()
    }

    /// Takes play.json if there is one (renamed away first, so it is taken once) and lints its steps as Moments.problems
    /// does: the play, or why it is refused, or nil when there is none.
    public static func take(folder: URL) -> Result<Play, PlayRefusal>? {
        let file = folder.appendingPathComponent(playFile), taken = folder.appendingPathComponent(takenFile)
        guard rename(file.path, taken.path) == 0 else { return nil }
        defer { try? FileManager.default.removeItem(at: taken) }
        let play: Play
        do {
            play = try JSONDecoder().decode(Play.self, from: Data(contentsOf: taken))
        } catch {
            return .failure(PlayRefusal("play.json does not read: \(Printable.quoted("\(error)"))"))
        }
        let problems = Moments.agentProblems(play.steps)
        guard problems.isEmpty else { return .failure(PlayRefusal(problems.joined(separator: "; "))) }
        return .success(play)
    }

    /// One line appended to played.jsonl: a step of a session run at `at` wall seconds after its restart.
    static func played(index: Int, at: Double, session: String, folder: URL) {
        append(["session": session, "index": index, "at": at], to: folder)
    }

    /// One line appended to played.jsonl: a play refused, and why.
    static func refused(_ refusal: PlayRefusal, folder: URL) {
        append(["refused": refusal.message], to: folder)
    }

    private static func append(_ object: [String: Any], to folder: URL) {
        guard var line = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        line.append(0x0A)
        let path = folder.appendingPathComponent(playedFile).path
        let fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { return }
        defer { close(fd) }
        _ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }

    /// played.jsonl's size now: a play's own lines are the ones after it, since the file is never cut.
    static func playedSize(folder: URL) -> UInt64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(playedFile).path)
        return (attributes?[.size] as? NSNumber)?.uint64Value ?? 0
    }

    /// What played.jsonl says of a session from the byte `offset` on (its size before the play was written): the
    /// wall seconds after its restart each step was run at, by index, and the refusals since.
    static func record(session: String, folder: URL, from offset: UInt64 = 0) -> (played: [Int: Double], refused: [String]) {
        guard let handle = try? FileHandle(forReadingFrom: folder.appendingPathComponent(playedFile)) else { return ([:], []) }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: offset)) != nil, let data = try? handle.readToEnd() else { return ([:], []) }
        let text = String(decoding: data, as: UTF8.self)
        var played: [Int: Double] = [:], refused: [String] = []
        for line in text.split(separator: "\n") {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if let message = json["refused"] as? String {
                refused.append(message)
            } else if json["session"] as? String == session, let index = json["index"] as? Int,
                let at = (json["at"] as? NSNumber)?.doubleValue
            {
                played[index] = at
            }
        }
        return (played, refused)
    }

    /// `cozydev-theme player <folder>`: forever, take a play, run each step at `restarted + at` (polling every `poll`),
    /// append {"index", "at": wall seconds after restarted} to played.jsonl, print one plain line per step to the tab;
    /// a refused play prints and appends its reason and runs nothing. A play written while one runs takes its place.
    public static func run(folder: URL, helper: URL) -> Never {
        signal(SIGPIPE, SIG_IGN)
        say("cozydev-theme player: waiting for a play")
        var current: Play?
        var next = 0
        var ids = PlayIDs()
        while true {
            if let taken = take(folder: folder) {
                switch taken {
                case .success(let play):
                    current = play
                    next = 0
                    ids = PlayIDs()
                    say("play \(Printable.name(play.session)): \(play.steps.count) steps")
                case .failure(let refusal):
                    refused(refusal, folder: folder)
                    say("play refused: \(Printable.quoted(refusal.message))")
                }
            }
            if let play = current {
                while next < play.steps.count {
                    let step = play.steps[next]
                    let now = Date().timeIntervalSince(play.restarted)
                    guard now >= step.at else { break }
                    played(index: next, at: now, session: play.session, folder: folder)
                    say("step \(next) at \(Moments.plain((now * 10).rounded() / 10)) s: \(describe(step))")
                    perform(step, play: play, folder: folder, helper: helper, ids: &ids)
                    next += 1
                }
                if next >= play.steps.count {
                    say("play \(Printable.name(play.session)): done; waiting for a play")
                    current = nil
                }
            }
            Thread.sleep(forTimeInterval: poll)
        }
    }

    /// The hook helper of the app whose folder `folder` is: its record's bundle's Contents/Helpers/cozydev-hook. The
    /// player starts as the app's tab does, before `app start` has written the record, so it waits up to `seconds`.
    public static func helper(folder: URL, seconds: Double = 30) throws -> URL {
        let app = try AppFolder(name: folder.lastPathComponent, root: folder.deletingLastPathComponent())
        let end = Date().addingTimeInterval(seconds)
        while true {
            if let record = AppCommands.read(app) {
                return URL(fileURLWithPath: record.binary).deletingLastPathComponent().deletingLastPathComponent()
                    .appendingPathComponent("Helpers/cozydev-hook")
            }
            guard Date() < end else {
                throw StudioError("\(Printable.name(folder.path)) has no app.json: start the app with app start")
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    /// A step in a line for the tab, every name and text printed plain.
    static func describe(_ step: Moment.AgentStep) -> String {
        if let hook = step.hook {
            return Printable.name(hook) + (step.tool.map { " " + Printable.name($0) } ?? "")
        }
        if let context = step.context { return "context \(context) %" }
        return "report " + Printable.quoted(step.report ?? "")
    }

    private static func perform(_ step: Moment.AgentStep, play: Play, folder: URL, helper: URL, ids: inout PlayIDs) {
        if step.hook != nil {
            runHelper(helper, arguments: [], input: hookJSON(step, session: play.session, folder: folder, ids: &ids))
        } else if let context = step.context {
            runHelper(helper, arguments: ["statusline"], input: statusJSON(percent: context, session: play.session))
        } else if let report = step.report {
            // The lint let only printable ASCII through, so the report cannot end the sequence or start another.
            FileHandle.standardOutput.write(Data(("\u{1B}]7501;" + report + "\u{1B}\\").utf8))
        }
    }

    /// The helper run with `input` on its stdin and the tab's environment, its stdout read and dropped.
    private static func runHelper(_ helper: URL, arguments: [String], input: Data) {
        let process = Process()
        process.executableURL = helper
        process.arguments = arguments
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            say("the helper \(Printable.quoted(helper.path)) did not start: \(Printable.quoted("\(error)"))")
            return
        }
        try? stdin.fileHandleForWriting.write(contentsOf: input)
        try? stdin.fileHandleForWriting.close()
        _ = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
    }

    private static func say(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}
