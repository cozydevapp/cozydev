import Darwin
import Foundation
import Testing
@testable import CozyCore

/// A folder in /tmp, whose path is short enough for a socket's, removed when the test ends.
private final class ShortFolder {
    let url: URL

    init() throws {
        url = URL(fileURLWithPath: "/tmp/cozyhook-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// What a run of the built `cozydev-hook` did.
private struct Run {
    var status: Int32
    var out: Data
    var err: Data
    var seconds: Double
    var pid: pid_t
}

/// The built helper, next to the test bundle (the folder `swift build --show-bin-path` names).
private func helperURL() throws -> URL {
    var candidates = Bundle.allBundles.filter { $0.bundlePath.hasSuffix(".xctest") }
        .map { $0.bundleURL.deletingLastPathComponent() }
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    candidates.append(root.appendingPathComponent(".build/debug"))
    let found = candidates.map { $0.appendingPathComponent("cozydev-hook") }
        .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    return try #require(found, "cozydev-hook is not built; looked in \(candidates.map(\.path))")
}

/// A run of the helper with `arguments`. A run still going after `limit` seconds is killed and its status is -1,
/// so a helper that hangs fails its test instead of holding up the suite.
private func runHelper(
    stdin: Data, environment: [String: String], arguments: [String] = [], limit: Double = 10
) throws -> Run {
    let process = Process()
    process.executableURL = try helperURL()
    process.arguments = arguments
    process.environment = environment
    let input = Pipe(), output = Pipe(), errors = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = errors
    let start = DispatchTime.now()
    try process.run()
    // The helper may have stopped reading by the time all of it is written.
    signal(SIGPIPE, SIG_IGN)
    try? input.fileHandleForWriting.write(contentsOf: stdin)
    try? input.fileHandleForWriting.close()
    let deadline = Date().addingTimeInterval(limit)
    while process.isRunning, Date() < deadline { usleep(2_000) }
    var timedOut = false
    if process.isRunning {
        timedOut = true
        kill(process.processIdentifier, SIGKILL)
    }
    process.waitUntilExit()
    let seconds = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9
    return Run(
        status: timedOut ? -1 : process.terminationStatus, out: output.fileHandleForReading.readDataToEndOfFile(),
        err: errors.fileHandleForReading.readDataToEndOfFile(), seconds: seconds, pid: process.processIdentifier)
}

/// A run whose stdin is written whole, as Claude Code writes a hook's payload, with the write's own outcome: nil
/// when every byte went in, else the errno that stopped it (EPIPE when the helper left without reading it all).
private func runHelperCheckingTheWrite(stdin: Data, environment: [String: String]) throws -> (Run, Int32?) {
    let process = Process()
    process.executableURL = try helperURL()
    process.environment = environment
    let input = Pipe(), output = Pipe(), errors = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = errors
    signal(SIGPIPE, SIG_IGN)
    let start = DispatchTime.now()
    try process.run()
    let fd = input.fileHandleForWriting.fileDescriptor
    var failure: Int32?
    stdin.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
        var offset = 0
        while offset < raw.count {
            let n = write(fd, raw.baseAddress! + offset, raw.count - offset)
            if n < 0 {
                if errno == EINTR { continue }
                failure = errno
                return
            }
            offset += n
        }
    }
    try? input.fileHandleForWriting.close()
    process.waitUntilExit()
    let seconds = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9
    let run = Run(
        status: process.terminationStatus, out: output.fileHandleForReading.readDataToEndOfFile(),
        err: errors.fileHandleForReading.readDataToEndOfFile(), seconds: seconds, pid: process.processIdentifier)
    return (run, failure)
}

/// Swift Testing runs tests side by side, so a run is timed as the best of three: the bound is on the helper,
/// not on a busy machine.
private func fastestRun(stdin: Data, environment: [String: String], arguments: [String] = []) throws -> Run {
    var runs: [Run] = []
    for _ in 0..<3 { runs.append(try runHelper(stdin: stdin, environment: environment, arguments: arguments)) }
    return runs.min { $0.seconds < $1.seconds }!
}

@Suite(.serialized) struct HookHelperTests {
    typealias F = HookFixtures

    @Test func helperIsQuietAndQuickWithoutASocket() throws {
        let folder = try ShortFolder()
        let environment = [
            "COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": folder.url.appendingPathComponent("none.sock").path,
            "HOME": folder.url.path,
        ]
        let cases: [(Data, [String: String])] = [
            (Data(F.preToolUse.utf8), environment),
            (Data("not json at all {".utf8), environment),
            (Data(), environment),
            (Data(F.preToolUse.utf8), ["HOME": folder.url.path]),
            (Data(F.preToolUse.utf8), [:]),
            (Data(F.preToolUse.utf8), environment.merging(["COZYDEV_SOCKET": String(repeating: "x", count: 300)]) { $1 }),
        ]
        for (stdin, env) in cases {
            let run = try fastestRun(stdin: stdin, environment: env)
            #expect(run.status == 0)
            #expect(run.out.isEmpty)
            #expect(run.err.isEmpty, "\(String(decoding: run.err, as: UTF8.self))")
            #expect(run.seconds < 0.2, "took \(run.seconds) s")
        }
        // Nothing was made in the folder: the helper never creates the socket or its folder.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).isEmpty)
    }

    // The hooks are in the user's own settings, so the helper runs in every Claude Code session on the Mac, most of
    // them outside cozydev. A payload bigger than a pipe's buffer must still go in whole: a helper that left without
    // reading it would meet Claude Code's write with a closed pipe.
    @Test func helperReadsAllOfABigPayloadOutsideCozydev() throws {
        var payload = try JSONSerialization.jsonObject(with: Data(F.preToolUse.utf8)) as! [String: Any]
        payload["tool_input"] = ["content": String(repeating: "y", count: 200_000)]
        let big = try JSONSerialization.data(withJSONObject: payload)
        var runs: [Run] = []
        for _ in 0..<3 {
            let (run, failure) = try runHelperCheckingTheWrite(stdin: big, environment: ["HOME": "/tmp"])
            #expect(failure == nil, "the write failed: \(String(cString: strerror(failure ?? 0)))")
            #expect(run.status == 0)
            #expect(run.out.isEmpty && run.err.isEmpty)
            runs.append(run)
        }
        let fastest = runs.map(\.seconds).min()!
        #expect(fastest < 0.2, "took \(fastest) s")
    }

    // Above the 1 MiB it keeps, in a cozydev tab, the rest is read and thrown away too.
    @Test func helperReadsAllOfAPayloadOverItsCap() throws {
        let folder = try ShortFolder()
        var payload = try JSONSerialization.jsonObject(with: Data(F.preToolUse.utf8)) as! [String: Any]
        payload["tool_input"] = ["content": String(repeating: "y", count: 1_500_000)]
        let big = try JSONSerialization.data(withJSONObject: payload)
        let environment = [
            "COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": folder.url.appendingPathComponent("none.sock").path,
        ]
        let (run, failure) = try runHelperCheckingTheWrite(stdin: big, environment: environment)
        #expect(failure == nil, "the write failed: \(String(cString: strerror(failure ?? 0)))")
        #expect(run.status == 0)
        #expect(run.out.isEmpty && run.err.isEmpty)
        #expect(run.seconds < 0.2, "took \(run.seconds) s")
    }

    @Test func helperSendsOneSmallLineThatTheServerTracesToItsParent() async throws {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("state/agent.sock").path
        let received = LineBox()
        let server = try AgentServer(path: path, queue: DispatchQueue(label: "hook test")) { line, peer in
            received.put(line, peer)
        }
        defer { server.stop() }

        var info = stat()
        #expect(stat(path, &info) == 0 && info.st_mode & 0o777 == 0o600)
        #expect(stat((path as NSString).deletingLastPathComponent, &info) == 0 && info.st_mode & 0o777 == 0o700)

        var big = try JSONSerialization.jsonObject(with: Data(F.preToolUse.utf8)) as! [String: Any]
        big["tool_input"] = ["content": String(repeating: "y", count: 1_000_000)]
        let run = try runHelper(
            stdin: try JSONSerialization.data(withJSONObject: big),
            environment: ["COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": path])
        #expect(run.status == 0)
        #expect(run.out.isEmpty && run.err.isEmpty)
        #expect(run.seconds < 0.2, "took \(run.seconds) s")

        let (line, peer) = try #require(await received.take(within: 2))
        #expect(line.utf8.count < 512)
        let parsed = try #require(HookLine(line: line))
        #expect(parsed.tab == F.tab)
        #expect(parsed.event == .toolStarted(call: "toolu_01ABCdefGHIjklMNOpqrSTU", kind: .read))
        // The peer is the helper, and the snapshot of its ancestry, taken while it waited, leads to this test.
        #expect(peer.pid == run.pid)
        #expect(peer.descends(from: getpid()))
        #expect(!peer.descends(from: 999_999))
    }

    @Test func aLineFromASenderThatHasLeftStillArrivesWithItsSender() async throws {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("agent.sock").path
        let received = LineBox()
        // A busy Mac: the queue the lines are read on does not run until the sender has long gone.
        let serving = DispatchQueue(label: "busy serving")
        serving.suspend()
        let server = try AgentServer(path: path, queue: DispatchQueue(label: "hook test"), serving: serving) { line, peer in
            received.put(line, peer)
        }
        defer { server.stop() }

        let sent = AgentSocket.send("left-behind", to: path, within: 1, closeWait: 0.2)
        #expect(sent)
        serving.resume()

        let (line, peer) = try #require(await received.take(within: 1))
        #expect(line == "left-behind")
        #expect(peer.pid == getpid())
    }

    @Test func helperFlagsACommitAndSendsNothingOfTheCommand() async throws {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("agent.sock").path
        let received = LineBox()
        let server = try AgentServer(path: path, queue: DispatchQueue(label: "hook test")) { line, peer in
            received.put(line, peer)
        }
        defer { server.stop() }

        let stdin = F.json("PostToolUse", [
            "tool_name": "Bash", "tool_use_id": "toolu_9", "tool_input": ["command": "git commit -m secret-words"],
            "tool_response": ["stdout": "[main abc1234] secret-words"],
        ])
        let run = try runHelper(stdin: stdin, environment: ["COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": path])
        #expect(run.status == 0)
        #expect(run.out.isEmpty && run.err.isEmpty)

        let (line, _) = try #require(await received.take(within: 2))
        #expect(try #require(HookLine(line: line)).event == .toolEnded(call: "toolu_9", commit: true))
        #expect(line.utf8.count <= 512)
        #expect(!line.contains("secret-words") && !line.contains("git"))
    }

    // The hooks are in the user's own settings, so most runs are outside any tab: those reach the app too, under
    // their session.
    @Test func outsideATabTheHelperSendsItsLineAndStillSaysNothing() async throws {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("agent.sock").path
        let received = LineBox()
        let server = try AgentServer(path: path, queue: DispatchQueue(label: "hook test")) { line, peer in
            received.put(line, peer)
        }
        defer { server.stop() }

        let stdin = try ClaudeFixtures.data("PreToolUse")
        let run = try fastestRun(stdin: stdin, environment: ["COZYDEV_SOCKET": path, "HOME": folder.url.path])
        #expect(run.status == 0)
        #expect(run.out.isEmpty && run.err.isEmpty, "\(String(decoding: run.err, as: UTF8.self))")
        #expect(run.seconds < 0.2, "took \(run.seconds) s")

        let (line, _) = try #require(await received.take(within: 2))
        #expect(line.utf8.count <= 512)
        let parsed = try #require(HookLine(line: line))
        #expect(parsed.origin == .outside && parsed.kind == .claude)
        #expect(parsed.session == ClaudeFixtures.session)
        #expect(parsed.event == .toolStarted(call: "toolu_20DDISnfvHZ3i5O2QRGaYz3H", kind: .command))
    }

    @Test func withNoAppTheHelperLeavesAtOnceOutsideATab() throws {
        let folder = try ShortFolder()
        let stdin = try ClaudeFixtures.data("PreToolUse")
        // No app at the socket named, and none at the one under the home folder.
        for environment in [["COZYDEV_SOCKET": folder.url.appendingPathComponent("none.sock").path], ["HOME": folder.url.path]] {
            let run = try fastestRun(stdin: stdin, environment: environment)
            #expect(run.status == 0)
            #expect(run.out.isEmpty && run.err.isEmpty)
            #expect(run.seconds < 0.2, "took \(run.seconds) s")
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).isEmpty)
    }

    @Test func helperIsQuickWhenTheAppAcceptsAndNeverCloses() throws {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("stuck.sock").path
        let listener = try StuckListener(path: path, backlog: 64, accepts: true)
        defer { listener.close() }
        try expectQuickAndQuiet(path: path, runs: 3)
    }

    @Test func helperIsQuickWhenTheAppNeverAccepts() throws {
        // Backlog 1: the first runs find room in the queue, the later ones a full queue.
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("stuck.sock").path
        let listener = try StuckListener(path: path, backlog: 1, accepts: false)
        defer { listener.close() }
        try expectQuickAndQuiet(path: path, runs: 4)
    }

    private func expectQuickAndQuiet(path: String, runs: Int) throws {
        for _ in 0..<runs {
            let run = try runHelper(
                stdin: Data(F.preToolUse.utf8), environment: ["COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": path])
            #expect(run.status == 0)
            #expect(run.out.isEmpty && run.err.isEmpty)
            #expect(run.seconds < 0.2, "took \(run.seconds) s")
        }
    }

    @Test func serverStopsCleanlyAndTakesOverAStaleSocket() throws {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("agent.sock").path
        let first = try AgentServer(path: path, queue: .main) { _, _ in }
        // A second cozydev leaves the running one alone.
        #expect(throws: RemoteSocketError.self) { try AgentServer(path: path, queue: .main) { _, _ in } }
        first.stop()
        #expect(!FileManager.default.fileExists(atPath: path))

        // A socket file left by a cozydev that is gone is taken over.
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = try RemoteServer.address(path)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        #expect(bound == 0)
        close(fd)
        let second = try AgentServer(path: path, queue: .main) { _, _ in }
        second.stop()

        // Anything else at the path is left alone.
        FileManager.default.createFile(atPath: path, contents: Data("mine".utf8))
        #expect(throws: RemoteSocketError.self) { try AgentServer(path: path, queue: .main) { _, _ in } }
        #expect(FileManager.default.contents(atPath: path) == Data("mine".utf8))
    }

    // MARK: - Status line mode
    // Each test keeps the folder to its end (`withExtendedLifetime` in its defer): the folder's removal takes the
    // socket with it.

    static let status = #"{"session_id":"s1","model":{"display_name":"Opus 5.5"},"context_window":{"used_percentage":37}}"#

    /// A server at a fresh short path, with the box its first line lands in.
    private func server() throws -> (ShortFolder, AgentServer, LineBox, [String: String]) {
        let folder = try ShortFolder()
        let path = folder.url.appendingPathComponent("agent.sock").path
        let received = LineBox()
        let server = try AgentServer(path: path, queue: DispatchQueue(label: "status test")) { line, peer in
            received.put(line, peer)
        }
        return (folder, server, received, ["COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": path])
    }

    private func text(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

    @Test func theStatusLineSendsTheFillAndBecomesThePreviousCommand() async throws {
        let (folder, server, received, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        let run = try runHelper(
            stdin: Data(Self.status.utf8), environment: environment,
            arguments: ["statusline", "--", "cat; printf err >&2; exit 3"])
        #expect(run.out == Data(Self.status.utf8))
        #expect(text(run.err) == "err")
        #expect(run.status == 3)
        let (line, peer) = try #require(await received.take(within: 2))
        #expect(try #require(HookLine(line: line)).event == .status(session: "s1", percent: 37, usage: UsageWindows()))
        #expect(peer.pid == run.pid)
    }

    @Test func aPreviousCommandKeepsItsShellSyntax() throws {
        let (folder, server, _, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        let run = try runHelper(
            stdin: Data(Self.status.utf8), environment: environment,
            arguments: ["statusline", "--", #"printf '%s|%s' "a b" 'c$d' | tr a-z A-Z"#])
        #expect(text(run.out) == "A B|C$D")
        #expect(run.status == 0)
    }

    @Test func aLargeStatusReachesThePreviousCommandWhole() throws {
        let (folder, server, _, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        var json = try JSONSerialization.jsonObject(with: Data(Self.status.utf8)) as! [String: Any]
        json["extra"] = String(repeating: "z", count: 200_000)
        let big = try JSONSerialization.data(withJSONObject: json)
        let run = try runHelper(stdin: big, environment: environment, arguments: ["statusline", "--", "wc -c"])
        #expect(text(run.out).trimmingCharacters(in: .whitespacesAndNewlines) == String(big.count))
        #expect(run.status == 0)
    }

    @Test func withoutAnAppThePreviousCommandStillRuns() throws {
        let folder = try ShortFolder()
        let none = ["COZYDEV_TAB": F.tab.uuidString, "COZYDEV_SOCKET": folder.url.appendingPathComponent("none.sock").path]
        let cases: [(Data, [String: String])] = [
            (Data(Self.status.utf8), ["COZYDEV_SOCKET": none["COZYDEV_SOCKET"]!, "HOME": folder.url.path]),
            (Data(Self.status.utf8), none),
            (Data("not json".utf8), none),
        ]
        for (stdin, environment) in cases {
            let run = try runHelper(stdin: stdin, environment: environment, arguments: ["statusline", "--", "echo ok"])
            #expect(text(run.out) == "ok\n")
            #expect(run.status == 0)
            #expect(run.seconds < 0.5, "took \(run.seconds) s")
        }
    }

    @Test func withNoPreviousCommandItWritesTheShortLine() throws {
        let (folder, server, _, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        let run = try runHelper(stdin: Data(Self.status.utf8), environment: environment, arguments: ["statusline"])
        #expect(text(run.out) == "Opus 5.5 · 37 % context\n")
        #expect(run.status == 0)
        #expect(run.err.isEmpty)
    }

    @Test func thePreviousCommandGetsItsSignalsAndItsEndOfInput() throws {
        let (folder, server, _, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        let run = try runHelper(
            stdin: Data(Self.status.utf8), environment: environment, arguments: ["statusline", "--", "yes | head -1"],
            limit: 5)
        #expect(run.status != -1, "the run did not end")
        #expect(text(run.out) == "y\n")
        #expect(run.err.isEmpty, "\(text(run.err))")
        // A write end of the pipe left open would keep `cat` waiting for more.
        let cat = try runHelper(
            stdin: Data(Self.status.utf8), environment: environment, arguments: ["statusline", "--", "cat"], limit: 5)
        #expect(cat.status == 0, "the run did not end")
        #expect(cat.out == Data(Self.status.utf8))
    }

    @Test func severalWordsAfterTheDashesKeepTheirBounds() throws {
        let (folder, server, _, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        let run = try runHelper(
            stdin: Data(Self.status.utf8), environment: environment,
            arguments: ["statusline", "--", "printf", "%s|", "a b", "c"])
        #expect(text(run.out) == "a b|c|")
    }

    @Test func hookModeIsAsItWas() async throws {
        let (folder, server, received, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        let run = try runHelper(stdin: F.json("Stop", ["stop_hook_active": false]), environment: environment)
        #expect(run.status == 0)
        #expect(run.out.isEmpty && run.err.isEmpty)
        let (line, _) = try #require(await received.take(within: 2))
        #expect(try #require(HookLine(line: line)).event == .turnEnded())
    }

    @Test func theCodexModeSendsACodexLine() async throws {
        let (folder, server, received, environment) = try server()
        defer { withExtendedLifetime(folder) { server.stop() } }
        // In a tab, from a parent that is not Codex's shared daemon (this test), the line keeps the tab.
        let run = try runHelper(stdin: try CodexFixtures.data("PreToolUse"), environment: environment, arguments: ["codex"])
        #expect(run.status == 0)
        #expect(run.out.isEmpty && run.err.isEmpty)
        let (line, _) = try #require(await received.take(within: 2))
        let parsed = try #require(HookLine(line: line))
        #expect(parsed.kind == .codex && parsed.tab == F.tab && parsed.session == CodexFixtures.session)
        #expect(parsed.event == .toolStarted(call: CodexFixtures.call, kind: .command))

        // Outside a tab it is quick and quiet too, and names its session.
        let (folder2, server2, received2, environment2) = try self.server()
        defer { withExtendedLifetime(folder2) { server2.stop() } }
        var outside = environment2
        outside["COZYDEV_TAB"] = nil
        let quick = try fastestRun(stdin: try CodexFixtures.data("PermissionRequest"), environment: outside, arguments: ["codex"])
        #expect(quick.status == 0 && quick.out.isEmpty && quick.err.isEmpty)
        #expect(quick.seconds < 0.2, "took \(quick.seconds) s")
        let (other, _) = try #require(await received2.take(within: 2))
        let away = try #require(HookLine(line: other))
        #expect(away.origin == .outside && away.kind == .codex && away.session == CodexFixtures.session)
        #expect(away.event == .asked(call: nil, kind: .command))
    }
}

/// An app that is stuck: it listens, and either accepts and then holds every connection open without reading,
/// or never accepts at all.
private final class StuckListener: @unchecked Sendable {
    private let fd: Int32
    private let lock = NSLock()
    private var held: [Int32] = []

    init(path: String, backlog: Int32, accepts: Bool) throws {
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = try RemoteServer.address(path)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        try #require(bound == 0 && listen(fd, backlog) == 0)
        guard accepts else { return }
        let listening = fd
        Thread.detachNewThread { [self] in
            while true {
                let client = accept(listening, nil, nil)
                guard client >= 0 else { return }
                lock.lock()
                held.append(client)
                lock.unlock()
            }
        }
    }

    func close() {
        shutdown(fd, SHUT_RDWR)
        Darwin.close(fd)
        lock.lock()
        held.forEach { Darwin.close($0) }
        lock.unlock()
    }
}

/// One received line, handed from the server's queue to the test.
private final class LineBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: (String, AgentSocket.Peer)?

    func put(_ line: String, _ peer: AgentSocket.Peer) {
        lock.lock()
        defer { lock.unlock() }
        if value == nil { value = (line, peer) }
    }

    private func current() -> (String, AgentSocket.Peer)? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func take(within seconds: Double) async -> (String, AgentSocket.Peer)? {
        let until = Date().addingTimeInterval(seconds)
        while Date() < until {
            if let v = current() { return v }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return nil
    }
}
