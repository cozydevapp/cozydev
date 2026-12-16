import CozyCore
import Darwin
import Foundation

// cozydev-hook: run by Claude Code's hooks with the hook's JSON on stdin, in a cozydev tab or in any other terminal,
// and as `cozydev-hook codex` by Codex's. It keeps the event's name, the session's id, a tool call's kind and id, a
// subagent's id, flags and counts, and the tab when there is one, and sends them to cozydev as one line over the
// agents' socket (`ClaudeAdapter`, `CodexAdapter`). Of a shell command it looks at the text to see whether it was a
// `git commit` (`GitCommit`), and sends that as one flag; the command's text is never sent, kept or written anywhere.
// Whatever happens (no app, no socket, bad JSON) it writes nothing to stdout or stderr and exits 0 within 200 ms, so
// the agent never waits on it or sees it.

/// Everything is timed from here: stdin may take 100 ms, and the whole run, the wait for the app included, 120 ms,
/// which leaves room under 200 ms for the process to start and end on a busy Mac.
let started = DispatchTime.now().uptimeNanoseconds

func elapsed() -> Double { Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9 }

/// Up to `limit` bytes of `fd`, until its end or `seconds` after the start. Waits with poll and never changes the
/// descriptor's flags, which it shares with the process that made the pipe.
func readInput(_ fd: Int32, limit: Int, until seconds: Double) -> [UInt8] {
    var bytes: [UInt8] = []
    var buffer = [UInt8](repeating: 0, count: 65_536)
    while bytes.count < limit {
        let left = Int32(max(0, (seconds - elapsed()) * 1000))
        var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&p, 1, left)
        if ready < 0, errno == EINTR { continue }
        guard ready > 0 else { break }
        let n = read(fd, &buffer, min(buffer.count, limit - bytes.count))
        if n < 0, errno == EINTR || errno == EAGAIN { continue }
        guard n > 0 else { break }
        bytes.append(contentsOf: buffer[0..<n])
    }
    return bytes
}

/// Reads `fd` to its end, or until `seconds` after the start, and throws the bytes away, a buffer at a time.
func drain(_ fd: Int32, until seconds: Double) {
    let chunk = 1 << 16
    while elapsed() < seconds, readInput(fd, limit: chunk, until: seconds).count == chunk {}
}

/// The processes above this one, nearest first, up to the first that is not a shell and at most
/// `CodexAdapter.ancestorsRead`: what `CodexAdapter.runsInDaemon` needs. A process that cannot be read ends the list.
func ancestors() -> [ProcessImage] {
    var found: [ProcessImage] = []
    var pid = getppid()
    while found.count < CodexAdapter.ancestorsRead, pid > 1, let image = ProcessImage.of(pid) {
        found.append(image)
        if !CodexAdapter.isShell(image) { break }
        guard let next = ProcessAncestry.parent(of: pid) else { break }
        pid = next
    }
    return found
}

func run(kind: AgentKind) {
    signal(SIGPIPE, SIG_IGN)
    var environment = ProcessInfo.processInfo.environment
    // Codex's shared daemon runs every session's hooks with the environment of the pane that started it, so a tab
    // it names is only the session's when the hook did not run in the daemon. Outside a tab nothing is read.
    if kind == .codex, environment["COZYDEV_TAB"] != nil {
        environment = CodexAdapter.environment(environment, ancestors: ancestors())
    }
    // Claude Code writes the whole payload, which can be far more than a pipe holds, so every way out that has not
    // read it reads the rest first and throws it away: its write then never meets a closed pipe. A payload that
    // takes more than 100 ms to arrive is left unread, and its writer may meet a closed pipe. The hooks are in
    // the user's own settings, so most runs are in sessions outside any tab, and those are sent too, under their
    // session; with no app the send fails at once.
    let leave = { drain(STDIN_FILENO, until: 0.1) }
    // Above the cap the JSON is cut short, so it reads as no line.
    let input = readInput(STDIN_FILENO, limit: 1 << 20, until: 0.1)
    guard let line = HookLine(kind: kind, hookJSON: Data(input), environment: environment, now: Date()) else {
        return leave()
    }
    let path: String
    if let socket = environment["COZYDEV_SOCKET"], !socket.isEmpty {
        path = socket
    } else if let home = environment["HOME"], !home.isEmpty {
        path = AgentSocket.path(home: URL(fileURLWithPath: home, isDirectory: true), environment: environment)
    } else {
        return leave()
    }
    AgentSocket.send(line.line, to: path, within: max(0, 0.12 - elapsed()), closeWait: 0.04)
}

// MARK: - Status line mode

// `cozydev-hook statusline [-- <command>…]`: run by Claude Code as its status line, with the status line's JSON on
// stdin. It sends cozydev the session's id, the context's percent and the usage windows, from a tab or from outside
// one, then replaces itself with the status line command the user had before, which reads the same bytes on stdin
// and writes the status line. With no such command it writes a short line of its own. Whatever goes wrong before the command starts, the command still runs.

/// The bytes of `fd` to its end, as long as they are at most `limit` and come within `seconds` of the start; past
/// either the rest is read too, without a cap or a clock, so that the command still gets every byte. `whole` says
/// whether they all came within both, which is when they are worth reading as JSON.
func readStatus(_ fd: Int32, limit: Int, until seconds: Double) -> (bytes: [UInt8], whole: Bool) {
    var bytes: [UInt8] = []
    var buffer = [UInt8](repeating: 0, count: 65_536)
    var whole = true
    while true {
        if whole, bytes.count > limit || elapsed() > seconds { whole = false }
        let wait: Int32 = whole ? Int32(max(0, (seconds - elapsed()) * 1000)) : -1
        var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&p, 1, wait)
        if ready < 0, errno == EINTR { continue }
        if ready < 0 { break }
        if ready == 0 { whole = false; continue }
        let n = read(fd, &buffer, buffer.count)
        if n < 0, errno == EINTR || errno == EAGAIN { continue }
        guard n > 0 else { break }
        bytes.append(contentsOf: buffer[0..<n])
    }
    return (bytes, whole)
}

/// The text `sh -c` runs. One word is the command as it stands, which is what cozydev writes; several, a wrap edited
/// by hand, are each quoted by `ClaudeSettings.shellQuoted` and joined by single spaces, so that `sh` reads the
/// words the user's shell gave.
func commandText(_ words: [String]) -> String? {
    if words.count == 1 { return words[0].allSatisfy(\.isWhitespace) ? nil : words[0] }
    guard !words.isEmpty else { return nil }
    return words.map(ClaudeSettings.shellQuoted).joined(separator: " ")
}

/// Every descriptor this process has open, from the kernel's list.
func openDescriptors() -> [Int32] {
    let size = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, nil, 0)
    guard size > 0 else { return [] }
    let stride = MemoryLayout<proc_fdinfo>.stride
    var infos = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride + 16)
    let got = infos.withUnsafeMutableBytes { proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count)) }
    guard got > 0 else { return [] }
    return infos.prefix(Int(got) / stride).map(\.proc_fd)
}

/// Writes all of `bytes` to `fd`; false when a write fails, EAGAIN included.
func writeAll(_ fd: Int32, _ bytes: [UInt8]) -> Bool {
    var offset = 0
    while offset < bytes.count {
        let n = bytes[offset...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        if n < 0, errno == EINTR { continue }
        guard n > 0 else { return false }
        offset += n
    }
    return true
}

/// A descriptor to read `bytes` from, at its start, or nil when none could be made. A status that fits a pipe goes
/// through one, written without blocking; a larger one goes through a file of mode 0600 in the temporary folder that
/// is unlinked at once, so no status stays on disk.
func inputHolding(_ bytes: [UInt8]) -> Int32? {
    var ends: [Int32] = [-1, -1]
    if pipe(&ends) == 0 {
        // The flag is on the write end's own open file, so the command's read end still blocks as a pipe should.
        if fcntl(ends[1], F_SETFL, fcntl(ends[1], F_GETFL) | O_NONBLOCK) == 0, writeAll(ends[1], bytes) {
            close(ends[1])
            return ends[0]
        }
        close(ends[0])
        close(ends[1])
    }
    var template = Array((NSTemporaryDirectory() + "cozydev-status.XXXXXX").utf8CString)
    let fd = template.withUnsafeMutableBufferPointer { mkstemp($0.baseAddress!) }
    guard fd >= 0 else { return nil }
    template.withUnsafeBufferPointer { _ = unlink($0.baseAddress!) }
    guard writeAll(fd, bytes), lseek(fd, 0, SEEK_SET) == 0 else {
        close(fd)
        return nil
    }
    return fd
}

func statusLine(_ arguments: [String]) -> Never {
    // Until the exec a closed stdout or a closed pipe is a failed write, not the end of the run.
    signal(SIGPIPE, SIG_IGN)
    let environment = ProcessInfo.processInfo.environment
    let words = arguments.first == "--" ? Array(arguments.dropFirst()) : arguments
    let command = commandText(words)
    let (input, whole) = readStatus(STDIN_FILENO, limit: 1 << 20, until: 0.1)

    // The line goes before the command starts: Claude Code cancels a run still going at its next update. The wait
    // ends as soon as the app closes its end, so it costs nothing when the app is there.
    if whole, let line = HookLine(statusJSON: Data(input), environment: environment, now: Date()) {
        var path: String?
        if let socket = environment["COZYDEV_SOCKET"], !socket.isEmpty {
            path = socket
        } else if let home = environment["HOME"], !home.isEmpty {
            path = AgentSocket.path(home: URL(fileURLWithPath: home, isDirectory: true), environment: environment)
        }
        if let path { AgentSocket.send(line.line, to: path, within: 0.03, closeWait: 0.03) }
    }

    guard let command else {
        let text = StatusLine.fallback(statusJSON: Data(input))
        if !text.isEmpty { _ = writeAll(STDOUT_FILENO, Array((text + "\n").utf8)) }
        exit(0)
    }

    // The command's stdin holds the bytes read. With no way to hold them it gets an empty one: /dev/null, or failing
    // that the stdin read to its end.
    let held = inputHolding(input) ?? open("/dev/null", O_RDONLY)
    if held >= 0, held != STDIN_FILENO {
        dup2(held, STDIN_FILENO)
        if held > STDERR_FILENO { close(held) }
    }
    // Only 0, 1 and 2 go on to the command: a pipe's write end left open would keep it from ever seeing the end of
    // its input.
    for fd in openDescriptors() where fd > STDERR_FILENO { close(fd) }
    // An ignored signal stays ignored across exec, and the command must be able to die of SIGPIPE as it would
    // without cozydev.
    signal(SIGPIPE, SIG_DFL)
    let argv: [UnsafeMutablePointer<CChar>?] = [strdup("sh"), strdup("-c"), strdup(command), nil]
    execv("/bin/sh", argv)
    exit(0)
}

let arguments = CommandLine.arguments
if arguments.count > 1, arguments[1] == "statusline" { statusLine(Array(arguments.dropFirst(2))) }
// The first argument names the agent whose hook this is; with none it is Claude Code's, as before Codex was read.
// An argument that names no agent is no line, as an unknown hook is.
if arguments.count > 1 {
    guard let kind = AgentKind(rawValue: arguments[1]) else {
        drain(STDIN_FILENO, until: 0.1)
        exit(0)
    }
    run(kind: kind)
} else {
    run(kind: .claude)
}
exit(0)
