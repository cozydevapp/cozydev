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
///
/// The child runs in a process group of its own. At the time limit, and when the app quits, the whole group is
/// killed, so neither the child nor anything it started outlives the read, and the read end of its stdout is
/// closed by the same thread that read it: a grandchild that keeps stdout open holds no thread and no handle.
final class ClaudeReader {
    /// The longest a run may take before it is stopped and counts as no answer.
    static let timeLimit: TimeInterval = 2
    /// How long after the child's clean end its stdout may stay open, held by something it started, before its
    /// answer is taken as whole.
    static let afterExit: TimeInterval = 0.1
    /// The most bytes of an answer read; a longer one counts as no answer.
    static let longestAnswer = 4 << 20

    /// What one reading gave.
    struct Answer {
        /// The sessions, nil for an answer that cannot be used.
        var entries: [ClaudeAgentsReading.Entry]?
        /// When `claude agents` was started: what it lists is as old as this.
        var began: Date
        /// The run was stopped at the time limit, here or at `--version`.
        var timedOut = false
    }

    private let queue = DispatchQueue(label: "cozydev.claude-agents", qos: .utility)
    private let home: URL
    /// What each place's `--version` said: true for Claude Code. A run that timed out is not kept. On the queue.
    private var checked: [String: Bool] = [:]
    /// The process group of the child running now, 0 for none, for the app's quit. Under `groupLock`.
    private var group: pid_t = 0
    /// The app quits: no child is started from here on. Under `groupLock`.
    private var stopped = false
    private let groupLock = NSLock()

    /// Main thread: whether a run is under way, and who waits for the next.
    private(set) var running = false
    private var waiting: [(Answer) -> Void] = []
    /// How many times `claude agents` has run since the app started, for `COZYDEV_AGENT_STATS`. Main thread.
    private(set) var readings = 0

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    /// Reads the sessions and calls `then` on the main queue with them, or with nil sessions for an answer that
    /// cannot be used: no `claude` in the fixed places, a run past the time limit, or an answer of another shape. A
    /// read asked for while one runs waits for it to end and is then made once for everyone who asked meanwhile.
    /// Main thread.
    func read(then: @escaping (Answer) -> Void) {
        waiting.append(then)
        guard !running else { return }
        start()
    }

    /// The app quits: a child still running is killed with its group.
    func stop() {
        groupLock.lock()
        stopped = true
        let running = group
        groupLock.unlock()
        if running > 0 { killpg(running, SIGKILL) }
    }

    private func start() {
        running = true
        let answer = waiting
        waiting = []
        queue.async { [self] in
            let (result, ran) = readOnQueue()
            DispatchQueue.main.async { [self] in
                if ran { readings += 1 }
                running = false
                for then in answer { then(result) }
                if !waiting.isEmpty { start() }
            }
        }
    }

    // MARK: On the queue

    /// The answer, and whether `claude agents` was run for it.
    private func readOnQueue() -> (Answer, Bool) {
        var timedOut = false
        let claude = ClaudeAgentsReading.candidates(home: home).first { path in
            let (said, late) = isClaudeCode(path)
            if late { timedOut = true }
            return said
        }
        guard let claude else { return (Answer(entries: nil, began: Date(), timedOut: timedOut), false) }
        let began = Date()
        switch run(claude, ["agents", "--json"]) {
        case .output(let output): return (Answer(entries: ClaudeAgentsReading.entries(output), began: began), true)
        case .timedOut: return (Answer(entries: nil, began: began, timedOut: true), true)
        case .failed: return (Answer(entries: nil, began: began), true)
        }
    }

    /// Whether the program at `path` is Claude Code, asked once since the app started, and whether the asking ran
    /// past the time limit.
    private func isClaudeCode(_ path: String) -> (Bool, Bool) {
        if let known = checked[path] { return (known, false) }
        guard FileManager.default.isExecutableFile(atPath: path) else { return (false, false) }
        switch run(path, ["--version"]) {
        case .output(let output):
            let said = ClaudeAgentsReading.isClaudeCode(version: String(decoding: output, as: UTF8.self))
            checked[path] = said
            return (said, false)
        case .timedOut: return (false, true)
        case .failed: return (false, false)
        }
    }

    enum Run {
        case output(Data), timedOut, failed
    }

    /// What the program printed on stdout. It fails when it could not be started, ended with an error or printed more
    /// than `longestAnswer`, and times out past `timeLimit`, when its whole process group is killed. Nothing goes to
    /// it on stdin, and its stderr is dropped. The child is reaped here before the answer is given.
    private func run(_ path: String, _ arguments: [String]) -> Run {
        var pipe: [Int32] = [0, 0]
        guard Darwin.pipe(&pipe) == 0 else { return .failed }
        let readEnd = pipe[0], writeEnd = pipe[1]
        defer { close(readEnd) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, writeEnd, 1)
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addclose(&actions, readEnd)
        posix_spawn_file_actions_addclose(&actions, writeEnd)
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // A group of its own, whose id is the child's pid; only the parent's other descriptors stay behind.
        posix_spawnattr_setpgroup(&attributes, 0)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))

        var pid: pid_t = 0
        let argv: [UnsafeMutablePointer<CChar>?] = ([path] + arguments).map { strdup($0) } + [nil]
        defer { for arg in argv { free(arg) } }
        // A quit that came while the read waited or ran starts nothing, and one that came while this child was
        // being started kills it here, since `stop` could not see it yet.
        groupLock.lock()
        let quitting = stopped
        groupLock.unlock()
        if quitting {
            close(writeEnd)
            return .failed
        }
        let spawned = posix_spawn(&pid, path, &actions, &attributes, argv, environ)
        close(writeEnd)
        guard spawned == 0 else { return .failed }
        groupLock.lock()
        if stopped {
            groupLock.unlock()
            killpg(pid, SIGKILL)
            var ended: Int32 = 0
            waitpid(pid, &ended, 0)
            return .failed
        }
        group = pid
        groupLock.unlock()
        defer {
            groupLock.lock()
            group = 0
            groupLock.unlock()
        }

        let deadline = Date().addingTimeInterval(Self.timeLimit)
        var output = Data()
        var tooLong = false
        var buffer = [UInt8](repeating: 0, count: 65536)
        var status: Int32 = 0
        var reaped = false
        var reapedAt: Date?
        // Read until stdout ends and the child has ended, or until the deadline, never blocking past it. A child
        // that has ended cleanly while something it started still holds its stdout has given its whole answer:
        // it is taken a moment after the end, and the other process is left to itself.
        while true {
            let left = deadline.timeIntervalSinceNow
            if left <= 0 { break }
            if let reapedAt, -reapedAt.timeIntervalSinceNow > Self.afterExit {
                return Self.exitedCleanly(status) && !tooLong ? .output(output) : .failed
            }
            var poller = pollfd(fd: readEnd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&poller, 1, Int32(min(left, 0.05) * 1000) + 1)
            if ready > 0 {
                let count = Darwin.read(readEnd, &buffer, buffer.count)
                if count > 0 {
                    if output.count + count > Self.longestAnswer { tooLong = true } else { output.append(buffer, count: count) }
                    continue
                }
                if count < 0, errno == EINTR || errno == EAGAIN { continue }
                // End of stdout: the child, and anything that held its stdout, are done writing. The child's end is
                // waited for up to the deadline.
                while !reaped, deadline.timeIntervalSinceNow > 0 {
                    if waitpid(pid, &status, WNOHANG) == pid { reaped = true } else { usleep(10_000) }
                }
                guard reaped else { break }
                return Self.exitedCleanly(status) && !tooLong ? .output(output) : .failed
            }
            if !reaped {
                let found = waitpid(pid, &status, WNOHANG)
                if found == pid {
                    reaped = true
                    reapedAt = Date()
                }
            }
        }
        // Past the time limit: the group goes, the child is reaped, and stdout is closed by the defer above.
        killpg(pid, SIGKILL)
        if !reaped { waitpid(pid, &status, 0) }
        return .timedOut
    }

    private static func exitedCleanly(_ status: Int32) -> Bool {
        // WIFEXITED and WEXITSTATUS, which Swift does not import.
        (status & 0x7f) == 0 && ((status >> 8) & 0xff) == 0
    }
}
