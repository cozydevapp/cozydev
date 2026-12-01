import Darwin
import Foundation

/// Why the remote's socket could not be opened or spoken to.
public struct RemoteSocketError: Error, Equatable, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// The app's end of the remote: a Unix-domain socket at `path`, never a TCP port, that only its own user can open
/// (the file is 0600, and a peer of another user is turned away). Each connection carries one line, a command,
/// and gets one line back, the handler's reply, after which the socket closes it.
///
/// The folder it lives in must be the user's and writable by no one else; one made here is 0700. The socket's file
/// is made when the server starts and removed when it stops, if it is still this server's. A socket of this user
/// left there by a cozydev that is gone is removed first; one that a running cozydev still listens on is left
/// alone, and so is anything at the path that is not a socket of this user (a symlink, a file): the server does
/// not start.
///
/// Each connection is served on its own, so a peer that is slow or sends nothing holds up only itself, and for
/// at most `deadline`; the lines go to the handler's queue in the order they are read.
public final class RemoteServer {
    public let path: String
    /// The longest line read; a longer one is cut there.
    static let longestLine = 4096
    /// The longest a peer has to send its line, all of it.
    static let deadline: TimeInterval = 2

    private let listener: Int32
    private let accepting = DispatchQueue(label: "cozydev remote")
    private let source: DispatchSourceRead
    private var stopped = false
    /// The socket file this server bound, to remove only that one.
    private let inode: ino_t

    /// Listens at `path`. The handler runs on `queue`, the main queue in the app, once for each line received.
    public init(path: String, queue: DispatchQueue, handler: @escaping (String) -> String) throws {
        self.path = path
        let (fd, inode) = try Self.bindListener(at: path)
        self.inode = inode
        listener = fd

        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: accepting)
        source.setEventHandler {
            while true {
                let client = accept(fd, nil, nil)
                guard client >= 0 else { return }
                DispatchQueue.global(qos: .userInitiated).async { Self.serve(client, queue: queue, handler: handler) }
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

    /// Binds and listens on a socket at `path` that only this user can open, non-blocking, by the rules above:
    /// the folder checked or made, a stale socket of this user's replaced, anything else left alone. Returns the
    /// listening descriptor and the inode of the file it bound. The agents' socket shares it.
    static func bindListener(at path: String) throws -> (fd: Int32, inode: ino_t) {
        var address = try Self.address(path)
        try Self.checkFolder((path as NSString).deletingLastPathComponent)
        var info = stat()
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == getuid() else {
                throw RemoteSocketError("\(path) is there and is not a socket of this user's: left alone")
            }
            if (try? RemoteClient.connect(to: path)).map({ close($0); return true }) == true {
                throw RemoteSocketError("another cozydev already listens on \(path)")
            }
            unlink(path)
        }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw RemoteSocketError("no socket: \(String(cString: strerror(errno)))") }
        // The sockets it accepts inherit this.
        _ = RemoteClient.noSIGPIPE(fd)
        // The file takes its permissions from the umask at bind; it is set to the user's alone for that call, and
        // the file is set to 0600 after it either way.
        let mask = umask(0o077)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        umask(mask)
        guard bound == 0 else {
            // Another app may have bound it in the meantime: its file is left alone.
            let reason = String(cString: strerror(errno))
            close(fd)
            throw RemoteSocketError("cannot listen on \(path): \(reason)")
        }
        // A backlog of 64 holds a burst of hooks from parallel tool calls in several tabs while the accept loop
        // catches up; the helper's connect does not wait, so a full queue would lose a line.
        guard chmod(path, 0o600) == 0, lstat(path, &info) == 0, listen(fd, 64) == 0 else {
            let reason = String(cString: strerror(errno))
            close(fd)
            unlink(path)
            throw RemoteSocketError("cannot listen on \(path): \(reason)")
        }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        return (fd, info.st_ino)
    }

    /// The folder must be a folder of this user's that no one else may write in. A missing one is made, 0700.
    static func checkFolder(_ folder: String) throws {
        var info = stat()
        if lstat(folder, &info) != 0 {
            try? FileManager.default.createDirectory(
                atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard lstat(folder, &info) == 0 else {
                throw RemoteSocketError("cannot make the folder \(folder): \(String(cString: strerror(errno)))")
            }
        }
        guard info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid(), info.st_mode & 0o022 == 0 else {
            throw RemoteSocketError(
                "the folder \(folder) should be a folder of this user's that no one else may write in")
        }
    }

    /// Reads one line from a peer of this user, within the deadline, asks the handler on its queue, writes the
    /// reply back and closes. Runs on a queue of its own, so other peers are not held up.
    private static func serve(_ client: Int32, queue: DispatchQueue, handler: @escaping (String) -> String) {
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else {
            close(client)
            return
        }
        let until = Date().addingTimeInterval(deadline)
        guard RemoteClient.prepare(client, timeout: deadline),
            let line = RemoteClient.readLine(client, limit: longestLine, until: until, whole: true)
        else {
            // A peer that sent nothing in time, such as a server looking whether this one still listens.
            close(client)
            return
        }
        queue.async {
            let reply = handler(line)
            DispatchQueue.global(qos: .userInitiated).async {
                RemoteClient.writeAll(client, reply.split(whereSeparator: \.isNewline).joined(separator: " ") + "\n")
                close(client)
            }
        }
    }

    static func address(_ path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let room = MemoryLayout.size(ofValue: address.sun_path)
        guard bytes.count < room else {
            throw RemoteSocketError("the socket's path is \(bytes.count) bytes, at most \(room - 1): \(path)")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            for (i, byte) in bytes.enumerated() { buffer[i] = byte }
        }
        return address
    }
}

/// `cozydev-theme remote`'s end: one line sent, one line back.
public enum RemoteClient {
    /// Sends `line` to the socket at `path` and returns the reply without its newline.
    public static func send(_ line: String, to path: String, timeout: TimeInterval = 5) throws -> String {
        let fd = try connect(to: path)
        defer { close(fd) }
        prepare(fd, timeout: timeout)
        writeAll(fd, line + "\n")
        guard let reply = readLine(fd, limit: 1 << 16) else {
            throw RemoteSocketError("no reply from \(path) within \(Int(timeout)) s")
        }
        return reply
    }

    static func connect(to path: String) throws -> Int32 {
        var address = try RemoteServer.address(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw RemoteSocketError("no socket: \(String(cString: strerror(errno)))") }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {
            let reason = String(cString: strerror(errno))
            close(fd)
            throw RemoteSocketError("nothing listens on \(path) (\(reason)): is cozydev running with COZYDEV_DEV=1?")
        }
        return fd
    }

    /// Blocking, with a timeout each way, and no SIGPIPE from a peer that has gone. False when the socket would not
    /// take the options, as one whose peer has already gone does not: nothing may then be written to it.
    @discardableResult
    static func prepare(_ fd: Int32, timeout: TimeInterval) -> Bool {
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK)
        var time = timeval(tv_sec: Int(timeout), tv_usec: Int32((timeout - timeout.rounded(.down)) * 1e6))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
        return noSIGPIPE(fd)
    }

    static func noSIGPIPE(_ fd: Int32) -> Bool {
        var on: Int32 = 1
        return setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size)) == 0
    }

    /// The bytes up to the first newline, the end, `limit` or `until`, as UTF-8 text; nil when nothing came.
    /// With `whole`, nil too unless the newline came, so a peer that stalls or hangs up mid-command never has
    /// the cut-off part taken as a command.
    static func readLine(_ fd: Int32, limit: Int, until: Date? = nil, whole: Bool = false) -> String? {
        var bytes: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 512)
        while bytes.count < limit {
            if let until {
                // Each read waits only for what is left of the deadline.
                let left = until.timeIntervalSinceNow
                guard left > 0 else { break }
                var time = timeval(tv_sec: Int(left), tv_usec: Int32((left - left.rounded(.down)) * 1e6))
                setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
            }
            let n = read(fd, &buffer, buffer.count)
            guard n > 0 else { break }
            bytes.append(contentsOf: buffer[0..<n])
            if buffer[0..<n].contains(UInt8(ascii: "\n")) { break }
        }
        guard !bytes.isEmpty else { return nil }
        let end = bytes.firstIndex(of: UInt8(ascii: "\n"))
        if whole, end == nil || end! > limit { return nil }
        if let end { bytes.removeSubrange(end...) }
        if bytes.count > limit { bytes.removeSubrange(limit...) }
        return String(decoding: bytes, as: UTF8.self)
    }

    static func writeAll(_ fd: Int32, _ text: String) {
        var bytes = Array(text.utf8)[...]
        while !bytes.isEmpty {
            let n = bytes.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            guard n > 0 else { return }
            bytes = bytes.dropFirst(n)
        }
    }
}
