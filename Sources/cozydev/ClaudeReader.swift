import CozyCore
import Darwin
import Foundation

/// Runs `claude agents --json` and answers with the sessions it lists (`ClaudeAgentsReading`), on the main queue.
/// The run is a child process on a utility queue with a time limit, one at a time, and only when asked: at the app's
/// start, on waking, while a session outside a tab asks and at a session's stall, never on a pace of its own.
///
/// `claude` is run only from the fixed places (`ClaudeAgentsReading.candidates`), never from a path learnt from a
/// process that sent a line, and only once its `--version` has said "(Claude Code)" since the app started (A9). A
/// place whose program said something else is not asked again until the app starts again.
final class ClaudeReader {
    /// The longest a run may take before it is stopped and counts as no answer.
    static let timeLimit: TimeInterval = 2
    /// The most bytes of an answer read; a longer one counts as no answer.
    static let longestAnswer = 4 << 20

    private let queue = DispatchQueue(label: "cozydev.claude-agents", qos: .utility)
    private let home: URL
    /// What each place's `--version` said: true for Claude Code. A run that timed out is not kept. On the queue.
    private var checked: [String: Bool] = [:]

    /// Main thread: whether a run is under way, and who waits for the next.
    private var running = false
    private var waiting: [([ClaudeAgentsReading.Entry]?) -> Void] = []
    /// How many times `claude agents` has run since the app started, for `COZYDEV_AGENT_STATS`. Main thread.
    private(set) var readings = 0

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    /// Reads the sessions and calls `then` on the main queue with them, or with nil for an answer that cannot be
    /// used: no `claude` in the fixed places, a run past the time limit, or an answer of another shape. A read asked
    /// for while one runs waits for it to end and is then made once for everyone who asked meanwhile. Main thread.
    func read(then: @escaping ([ClaudeAgentsReading.Entry]?) -> Void) {
        waiting.append(then)
        guard !running else { return }
        start()
    }

    private func start() {
        running = true
        let answer = waiting
        waiting = []
        queue.async { [self] in
            let (entries, ran) = readOnQueue()
            DispatchQueue.main.async { [self] in
                if ran { readings += 1 }
                running = false
                for then in answer { then(entries) }
                if !waiting.isEmpty { start() }
            }
        }
    }

    // MARK: On the queue

    /// The sessions, and whether `claude agents` was run for them.
    private func readOnQueue() -> ([ClaudeAgentsReading.Entry]?, Bool) {
        guard let claude = ClaudeAgentsReading.candidates(home: home).first(where: isClaudeCode) else { return (nil, false) }
        guard let output = Self.run(claude, ["agents", "--json"]) else { return (nil, true) }
        return (ClaudeAgentsReading.entries(output), true)
    }

    /// Whether the program at `path` is Claude Code, asked once since the app started.
    private func isClaudeCode(_ path: String) -> Bool {
        if let known = checked[path] { return known }
        guard FileManager.default.isExecutableFile(atPath: path) else { return false }
        guard let output = Self.run(path, ["--version"]) else { return false }
        let said = ClaudeAgentsReading.isClaudeCode(version: String(decoding: output, as: UTF8.self))
        checked[path] = said
        return said
    }

    /// What the program printed on stdout, nil when it could not be started, ran past `timeLimit`, ended with an
    /// error, or printed more than `longestAnswer`. Nothing goes to it on stdin, and its stderr is dropped.
    private static func run(_ path: String, _ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        do { try process.run() } catch { return nil }

        // The answer is read beside the wait, so a long one cannot fill the pipe and hold the child.
        let reader = DispatchGroup()
        let output = Output()
        reader.enter()
        DispatchQueue.global(qos: .utility).async {
            let handle = pipe.fileHandleForReading
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                output.append(chunk, upTo: longestAnswer)
            }
            reader.leave()
        }

        guard ended.wait(timeout: .now() + timeLimit) == .success else {
            process.terminate()
            kill(process.processIdentifier, SIGKILL)
            _ = reader.wait(timeout: .now() + 0.5)
            return nil
        }
        // A grandchild that keeps the pipe open holds no read past a moment.
        guard reader.wait(timeout: .now() + 0.5) == .success else { return nil }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
        return output.data
    }

    /// The answer as it is read, on one reading thread and then read once after it.
    private final class Output: @unchecked Sendable {
        private let lock = NSLock()
        private var bytes = Data()
        private var tooLong = false

        func append(_ chunk: Data, upTo longest: Int) {
            lock.lock()
            defer { lock.unlock() }
            if bytes.count + chunk.count > longest { tooLong = true } else { bytes += chunk }
        }

        var data: Data? {
            lock.lock()
            defer { lock.unlock() }
            return tooLong ? nil : bytes
        }
    }
}
