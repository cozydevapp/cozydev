import Darwin
import Foundation

/// A long run that cannot go on: a child that broke the line protocol, or a felled case the parent cannot make again.
public struct HardenError: Error, CustomStringConvertible {
    public var message: String
    public var description: String { message }
}

/// The long run of the scene driver: the cases run in child processes, so a case that traps or hangs fells only its
/// child, and the parent keeps that case and starts a child at the next.
///
/// The parent's rule: a child that ends by a signal or a status other than 0, or says nothing for `patience` seconds
/// (it is then killed), has felled the case it last named with `case` and not with `done`. The parent makes that
/// case again with its own mutator and compares the digest with the child's; when they differ the run stops, since
/// the file it would keep is not the one that felled the child. A child felled while it grows the fullest file
/// ("case -1 growing") has no file to make again: the scene it grew from is kept instead.
public struct HardenRun {
    public struct Summary: Codable, Equatable {
        /// The fullest files are not among the cases.
        public var cases, accepted, drawn, refused: Int
        /// The names of the cases that felled or hung a child.
        public var kept: [String]
        public var slowestRead, slowestDraw: Double
        public var largestFootprintAfterRead: Int
        /// Per scene; absent when the fullest file felled its child. An outcome with `accepted` false is a fullest
        /// file the reader refused.
        public var fullest: [String: SceneTrial.Outcome]
        public var seconds: Double
    }

    let scenes: [URL]
    let seed: UInt64
    let count: Int
    let keep: URL
    let patience: TimeInterval
    let batch: Int
    let child: (URL, UInt64, Int, Int) -> Process

    /// `child` makes the process that runs `count` cases of `scene` from `from`; -1 as `from` asks for the fullest file alone.
    public init(scenes: [URL], seed: UInt64, count: Int, keep: URL, patience: TimeInterval, batch: Int,
                child: @escaping (_ scene: URL, _ seed: UInt64, _ from: Int, _ count: Int) -> Process) {
        self.scenes = scenes
        self.seed = seed
        self.count = count
        self.keep = keep
        self.patience = patience
        self.batch = max(1, batch)
        self.child = child
    }

    /// The digest a child gives the fullest file while it is still growing it.
    static let growing = "growing"

    /// A scene's name in a kept case: its file's name without `.scene.json`.
    public static func name(of scene: URL) -> String {
        let file = scene.lastPathComponent
        for suffix in [".scene.json", ".json"] where file.hasSuffix(suffix) { return String(file.dropLast(suffix.count)) }
        return file
    }

    /// What one scene's chain found.
    struct Chain {
        var cases = 0, accepted = 0, drawn = 0, refused = 0
        var kept: [String] = []
        var slowestRead = 0.0, slowestDraw = 0.0
        var largestFootprint = 0
        var fullest: SceneTrial.Outcome?
    }

    /// One chain of children a scene, the chains side by side.
    public func run() throws -> Summary {
        // A scene's name is its kept cases' names and its key in the summary, so two of one name would overwrite.
        let names = scenes.map(Self.name(of:))
        if let twice = names.first(where: { name in names.filter { $0 == name }.count > 1 }) {
            throw HardenError(message: "harden: two scene files are named \(twice); give each scene a name of its own")
        }
        let started = DispatchTime.now()
        let lock = NSLock()
        var chains = [Chain?](repeating: nil, count: scenes.count)
        var failure: Error?
        DispatchQueue.concurrentPerform(iterations: scenes.count) { at in
            do {
                let chain = try runChain(scenes[at]) { lock.withLock { failure != nil } }
                lock.withLock { chains[at] = chain }
            } catch {
                lock.withLock { if failure == nil { failure = error } }
            }
        }
        if let failure { throw failure }
        var summary = Summary(
            cases: 0, accepted: 0, drawn: 0, refused: 0, kept: [], slowestRead: 0, slowestDraw: 0,
            largestFootprintAfterRead: 0, fullest: [:], seconds: 0)
        for (scene, chain) in zip(scenes, chains) {
            guard let chain else { continue }
            summary.cases += chain.cases
            summary.accepted += chain.accepted
            summary.drawn += chain.drawn
            summary.refused += chain.refused
            summary.kept += chain.kept
            summary.slowestRead = max(summary.slowestRead, chain.slowestRead)
            summary.slowestDraw = max(summary.slowestDraw, chain.slowestDraw)
            summary.largestFootprintAfterRead = max(summary.largestFootprintAfterRead, chain.largestFootprint)
            if let fullest = chain.fullest { summary.fullest[Self.name(of: scene)] = fullest }
        }
        summary.seconds = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1e9
        return summary
    }

    /// Nothing was kept: what the command's exit status follows.
    public static func clean(_ summary: Summary) -> Bool { summary.kept.isEmpty }

    /// The fullest file in a child of its own, then the cases in children of `batch` each; a felled case is kept and
    /// the next child starts after it. `stopped` is asked between children: another chain has failed.
    func runChain(_ scene: URL, stopped: () -> Bool) throws -> Chain {
        let theme = Self.name(of: scene)
        let mutator = try SceneMutator(base: try Data(contentsOf: scene))
        var chain = Chain()
        var next = -1
        while next < count, !stopped() {
            let from = next
            let asked = from == -1 ? 1 : min(batch, count - from)
            let life = try Self.watch(child(scene, seed, from, asked), patience: patience)
            for line in life.done {
                if line.index == -1 {
                    chain.fullest = line.outcome
                    continue
                }
                chain.cases += 1
                if line.outcome.accepted { chain.accepted += 1 } else { chain.refused += 1 }
                if line.outcome.drawn { chain.drawn += 1 }
                chain.slowestRead = max(chain.slowestRead, line.outcome.readSeconds)
                chain.slowestDraw = max(chain.slowestDraw, line.outcome.slowestDraw)
                chain.largestFootprint = max(chain.largestFootprint, line.outcome.footprintAfterRead)
            }
            let last = from == -1 ? -1 : from + asked - 1
            guard let felled = life.felled else {
                let reached = life.done.last?.index ?? from - 1
                guard reached == last else {
                    throw HardenError(message: "harden: the child for \(scene.path) from \(from) ended with status 0 "
                        + "after case \(reached), short of \(last)")
                }
                next = last + 1
                continue
            }
            guard let pending = life.pending else {
                throw HardenError(message: "harden: the child for \(scene.path) from \(from) was felled (\(felled)) "
                    + "before it named a case")
            }
            let made: (data: Data, note: String, name: String)
            if pending.index == -1, pending.digest == Self.growing {
                // The fullest file was not made: what can be kept is the scene it was grown from.
                let base = try Data(contentsOf: scene)
                try KeptCases.write(
                    base, name: "\(theme)-fullest-growing",
                    note: "scene \(scene.path)\nthe child \(felled) while it grew the fullest file from this scene",
                    to: keep)
                chain.kept.append("\(theme)-fullest-growing")
                next = 0
                continue
            } else if pending.index == -1 {
                let fullest = mutator.fullest()
                made = (fullest.data, "the fullest file, stopped at \(fullest.stoppedAt)", "\(theme)-fullest")
            } else {
                let again = mutator.make(seed: seed, index: pending.index)
                made = (again.data, "\(again.kind.rawValue), \(again.changes) changed\n\(again.note)",
                        "\(theme)-\(seed)-\(pending.index)")
            }
            let digest = SceneMutator.digest(made.data)
            guard digest == pending.digest else {
                throw HardenError(message: "harden: the mutator is not the same in two processes: \(made.name) was "
                    + "\(pending.digest) in the child and \(digest) here; nothing was kept under that name")
            }
            try KeptCases.write(
                made.data, name: made.name,
                note: "scene \(scene.path)\nseed \(seed), case \(pending.index), digest \(digest)\nthe child \(felled)\n\(made.note)",
                to: keep)
            chain.kept.append(made.name)
            if pending.index >= 0 { chain.cases += 1 }
            next = pending.index + 1
        }
        return chain
    }

    // MARK: A child's life

    struct Done {
        var index: Int
        var outcome: SceneTrial.Outcome
    }

    struct Life {
        var done: [Done] = []
        /// The case named with `case` and not yet with `done`.
        var pending: (index: Int, digest: String)?
        /// How the child was felled, said for the note; nil when it ended with status 0.
        var felled: String?
    }

    /// How long the parent waits for the rest of a pipe once its child has ended: a grandchild that holds the pipe
    /// open (a shell's own child) must not hold the parent too.
    static let afterExit: TimeInterval = 1

    /// Runs the child and reads its lines until it ends, or until it has said nothing for `patience` seconds, when
    /// it is killed. The pipe is read on this thread alone and its reading end is closed before this returns,
    /// whatever holds the other end.
    static func watch(_ process: Process, patience: TimeInterval) throws -> Life {
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardInput = FileHandle.nullDevice
        let reading = pipe.fileHandleForReading
        defer { try? reading.close() }
        try process.run()
        let fd = reading.fileDescriptor
        var life = Life()
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 1 << 16)
        var hung = false
        var heard = DispatchTime.now()
        var endedAt: DispatchTime?
        func lines(final: Bool) throws {
            while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                try Self.read(String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self), into: &life)
                buffer.removeSubrange(buffer.startIndex...newline)
            }
            if final, !buffer.isEmpty {
                try Self.read(String(decoding: buffer, as: UTF8.self), into: &life)
                buffer.removeAll()
            }
        }
        reading: while true {
            var ready = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            // A short slice, so an ended or silent child is seen between lines.
            if poll(&ready, 1, 100) > 0 {
                let got = Darwin.read(fd, &chunk, chunk.count)
                if got > 0 {
                    buffer.append(chunk, count: got)
                    heard = DispatchTime.now()
                    try lines(final: false)
                    continue
                }
                if got == 0 || (errno != EINTR && errno != EAGAIN) { break reading }
            }
            let now = DispatchTime.now()
            if !process.isRunning {
                // The child has ended; the rest of its pipe comes at once, unless something else holds it open.
                let at = endedAt ?? now
                endedAt = at
                if now >= at + afterExit { break reading }
            } else if now >= heard + patience {
                hung = true
                kill(process.processIdentifier, SIGKILL)
                break reading
            }
        }
        try lines(final: true)
        // A child that closed its output and lives on is given the same patience, then killed.
        let limit = DispatchTime.now() + patience
        while process.isRunning, !hung, DispatchTime.now() < limit { usleep(20_000) }
        if process.isRunning, !hung {
            hung = true
            kill(process.processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
        if hung {
            life.felled = String(format: "said nothing for %g s and was killed", patience)
        } else if process.terminationReason == .uncaughtSignal {
            life.felled = "ended by signal \(process.terminationStatus)"
        } else if process.terminationStatus != 0 {
            life.felled = "ended with status \(process.terminationStatus)"
        }
        return life
    }

    /// One line of the child's protocol into its life. A line that is neither a case nor a done line is passed over,
    /// as something else in the child may write to its output; a malformed one of the two stops the run.
    static func read(_ line: String, into life: inout Life) throws {
        let words = line.split(separator: " ").map(String.init)
        switch words.first {
        case "case":
            guard words.count == 3, let index = Int(words[1]) else {
                throw HardenError(message: "harden: a child wrote a case line that does not read: \(line)")
            }
            life.pending = (index, words[2])
        case "done":
            guard words.count == 7, let index = Int(words[1]), ["accepted", "refused"].contains(words[2]),
                  ["drawn", "undrawn"].contains(words[3]), let read = Double(words[4]), let draw = Double(words[5]),
                  let footprint = Int(words[6]), life.pending?.index == index
            else {
                throw HardenError(message: "harden: a child wrote a done line that does not read: \(line)")
            }
            life.pending = nil
            life.done.append(Done(index: index, outcome: SceneTrial.Outcome(
                accepted: words[2] == "accepted", drawn: words[3] == "drawn", readSeconds: read, slowestDraw: draw,
                footprintAfterRead: footprint)))
        default:
            break
        }
    }
}

public enum HardenChild {
    /// Draws the unmutated base once (which warms the shaders and is not counted), then runs the cases and writes
    /// two lines a case to `out`: "case <index> <digest>" before it, and
    /// "done <index> accepted|refused drawn|undrawn <readSeconds> <slowestDraw> <footprintAfterRead>" after it.
    /// The fullest file's index is -1, and "case -1 growing" comes before it is grown.
    public static func run(scene: URL, seed: UInt64, from: Int, count: Int, out: FileHandle) throws {
        let base = try Data(contentsOf: scene)
        let mutator = try SceneMutator(base: base)
        _ = try SceneTrial.run(base)
        func trial(_ index: Int, _ data: Data) throws {
            // Each line is written at once and unbuffered, so the case line is out before the case can fell us.
            try out.write(contentsOf: Data("case \(index) \(SceneMutator.digest(data))\n".utf8))
            let outcome = try SceneTrial.run(data)
            let line = "done \(index) \(outcome.accepted ? "accepted" : "refused") \(outcome.drawn ? "drawn" : "undrawn") "
                + "\(outcome.readSeconds) \(outcome.slowestDraw) \(outcome.footprintAfterRead)\n"
            try out.write(contentsOf: Data(line.utf8))
        }
        if from == -1 {
            // Growing the fullest file reads grown docs with the reader under test, so it is named before it starts.
            try out.write(contentsOf: Data("case -1 \(HardenRun.growing)\n".utf8))
            try trial(-1, mutator.fullest().data)
            return
        }
        for index in from..<(from + max(0, count)) {
            try trial(index, mutator.make(seed: seed, index: index).data)
        }
    }
}
