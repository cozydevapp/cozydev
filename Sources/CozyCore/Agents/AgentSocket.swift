import Darwin
import Foundation

/// Where hooks reach the app, and how the helper sends its line. The socket lives in `~/.local/state/cozydev/`
/// rather than Application Support, where macOS would ask "access data from other apps" each time a hook ran.
public enum AgentSocket {
    public static let socketName = "agent.sock"

    /// `agent.sock` in `COZYDEV_STATE_DIR` when that is set, as `remote.sock` and the session move with it, so a
    /// smoke or measurement run never takes the user's own socket; else `~/.local/state/cozydev/agent.sock`.
    public static func path(home: URL, environment: [String: String] = [:]) -> String {
        if let folder = environment["COZYDEV_STATE_DIR"], !folder.isEmpty {
            return URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent(socketName).path
        }
        return home.appendingPathComponent(".local/state/cozydev").appendingPathComponent(socketName).path
    }

    /// The process that sent a line, and its parents as they were while it was connected: the helper has
    /// usually exited by the time the app looks, so the walk is made on this snapshot.
    public struct Peer: Equatable, Sendable {
        public var pid: pid_t
        /// `pid` first, then its parents, as `ProcessAncestry.chain` gives them.
        public var ancestry: [pid_t]
        /// Each one's executable name, in `ancestry`'s order, "" for one that was gone when the snapshot was taken:
        /// the agent's process is told from a shell by it after the helper has gone.
        public var commands: [String]
        /// Each one's start time from the kernel, in `ancestry`'s order, 0 for one that was gone: a pid used again
        /// by another process since is told from the one the snapshot saw by it.
        public var started: [Double]

        public init(pid: pid_t, ancestry: [pid_t], commands: [String] = [], started: [Double] = []) {
            self.pid = pid
            self.ancestry = ancestry
            self.commands = commands
            self.started = started
        }

        public func descends(from ancestor: pid_t) -> Bool {
            ProcessAncestry.descends(pid, from: ancestor) { child in
                guard let k = ancestry.firstIndex(of: child), k + 1 < ancestry.count else { return nil }
                return ancestry[k + 1]
            }
        }
    }

    /// Sends one line to the socket at `path` within `seconds`, then waits at most `closeWait` more (and never past
    /// `seconds`) for the app to close its end. Never blocks past that, never raises SIGPIPE, and reads nothing the
    /// app might send. The wait keeps the sender alive while the app looks at its parents, which it does on its accept
    /// queue, as soon as it accepts. False when the line may not have arrived.
    @discardableResult
    public static func send(_ line: String, to path: String, within seconds: Double, closeWait: Double = 0.04) -> Bool {
        var until = DispatchTime.now().uptimeNanoseconds + UInt64(max(0, seconds) * 1e9)
        func left() -> Int32 {
            let now = DispatchTime.now().uptimeNanoseconds
            return now >= until ? 0 : Int32(min((until - now) / 1_000_000, 10_000))
        }
        func wait(_ fd: Int32, for events: Int16) -> Bool {
            var p = pollfd(fd: fd, events: events, revents: 0)
            while true {
                let n = poll(&p, 1, left())
                if n > 0 { return true }
                if n < 0, errno == EINTR, left() > 0 { continue }
                return false
            }
        }

        guard var address = try? RemoteServer.address(path) else { return false }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        guard RemoteClient.noSIGPIPE(fd), fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) == 0 else { return false }

        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if connected != 0 {
            guard errno == EINPROGRESS || errno == EAGAIN, wait(fd, for: Int16(POLLOUT)) else { return false }
            var error: Int32 = 0
            var size = socklen_t(MemoryLayout<Int32>.size)
            guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size) == 0, error == 0 else { return false }
        }

        var bytes = Array((line + "\n").utf8)[...]
        while !bytes.isEmpty {
            let n = bytes.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            if n > 0 {
                bytes = bytes.dropFirst(n)
            } else if n < 0, errno == EAGAIN || errno == EINTR, wait(fd, for: Int16(POLLOUT)) {
                continue
            } else {
                return false
            }
        }
        shutdown(fd, SHUT_WR)

        // An app that has accepted closes at once; one that is stuck, or has not accepted, is not waited for.
        until = min(until, DispatchTime.now().uptimeNanoseconds + UInt64(max(0, closeWait) * 1e9))
        var buffer = [UInt8](repeating: 0, count: 64)
        while wait(fd, for: Int16(POLLIN)) {
            let n = read(fd, &buffer, buffer.count)
            if n == 0 { break }
            if n < 0, errno != EAGAIN, errno != EINTR { break }
        }
        return true
    }
}

/// The app's end of the hooks' socket. It follows `RemoteServer`'s rules (a 0700 folder, a 0600 socket, peers of
/// this user only, one line per connection within 2 s, a stale socket replaced and anything else left alone) but
/// answers nothing. On accepting, before anything else, it takes the peer's pid from the kernel and a snapshot of its
/// parents; the line is then read on `serving` and handed with both to `queue`.
public final class AgentServer {
    public let path: String
    static let deadline: TimeInterval = 2

    private let accepting = DispatchQueue(label: "cozydev agents")
    private let source: DispatchSourceRead
    private var stopped = false
    private let inode: ino_t

    public init(
        path: String, queue: DispatchQueue, serving: DispatchQueue = .global(qos: .utility),
        handler: @escaping (String, AgentSocket.Peer) -> Void
    ) throws {
        self.path = path
        let (fd, inode) = try RemoteServer.bindListener(at: path)
        self.inode = inode
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: accepting)
        source.setEventHandler {
            while true {
                let client = accept(fd, nil, nil)
                guard client >= 0 else { return }
                // Who the peer is, and its parents, are taken here and now, while the sender still waits for us; only
                // the reading of its line goes to `serving`.
                guard let peer = Self.peer(of: client) else { close(client); continue }
                serving.async { Self.serve(client, peer: peer, queue: queue, handler: handler) }
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { stop() }

    /// Closes the socket and removes its file, if the file at the path is still the one it bound.
    public func stop() {
        guard !stopped else { return }
        stopped = true
        source.cancel()
        var info = stat()
        if lstat(path, &info) == 0, info.st_ino == inode, info.st_mode & S_IFMT == S_IFSOCK { unlink(path) }
    }

    /// The peer of an accepted connection, when it is this user's and the kernel still knows its pid, with its
    /// parents' names and start times.
    private static func peer(of client: Int32) -> AgentSocket.Peer? {
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else { return nil }
        var pid: pid_t = 0
        var size = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(client, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0, pid > 0 else { return nil }
        return ProcessAncestry.snapshot(of: pid)
    }

    private static func serve(
        _ client: Int32, peer: AgentSocket.Peer, queue: DispatchQueue, handler: @escaping (String, AgentSocket.Peer) -> Void
    ) {
        defer { close(client) }
        let until = Date().addingTimeInterval(deadline)
        // The sender may be gone by now, and the options then fail; the line is still in the buffer, and the read
        // has its own deadline either way.
        RemoteClient.prepare(client, timeout: deadline)
        guard let line = RemoteClient.readLine(client, limit: HookLine.longest, until: until, whole: true) else { return }
        queue.async { handler(line, peer) }
    }
}

/// At most `perSecond` lines a second for one tab; the rest are dropped. A hook loop gone wrong costs the app
/// no more than this.
public struct HookRate: Equatable, Sendable {
    public static let perSecond = 200
    private var windowStart: Date?
    private var count = 0

    public init() {}

    public mutating func admit(at date: Date) -> Bool {
        if let start = windowStart, date >= start, date.timeIntervalSince(start) < 1 {
            count += 1
            return count <= Self.perSecond
        }
        windowStart = date
        count = 1
        return true
    }
}
