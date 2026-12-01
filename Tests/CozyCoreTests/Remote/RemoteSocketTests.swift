import Darwin
import Foundation
import Testing
@testable import CozyCore

/// A state folder in /tmp, whose path is short enough for a socket's, removed when the test ends.
private final class StateFolder {
    let url: URL

    init() throws {
        url = URL(fileURLWithPath: "/tmp/cozy-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    var environment: [String: String] { ["COZYDEV_STATE_DIR": url.path] }

    deinit { try? FileManager.default.removeItem(at: url) }
}

private let home = URL(fileURLWithPath: "/nonexistent-home")
private let handlers = DispatchQueue(label: "remote tests")

@Test func aLaunchWithoutTheSwitchOpensNoSocket() throws {
    let state = try StateFolder()
    for environment in [state.environment, state.environment.merging(["COZYDEV_DEV": "0"]) { $1 },
                        state.environment.merging(["COZYDEV_DEV": "yes"]) { $1 }] {
        #expect(!DeveloperSwitch.isOn(environment: environment))
        let server = try DeveloperSwitch.openRemote(environment: environment, home: home, queue: handlers) { _ in "ok" }
        #expect(server == nil)
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: state.url.path).isEmpty)
}

@Test func theSocketIsTheUsersAloneAndAnswersOneLine() throws {
    let state = try StateFolder()
    let environment = state.environment.merging(["COZYDEV_DEV": "1"]) { $1 }
    let path = DeveloperSwitch.socketURL(environment: environment, home: home).path
    #expect(path == state.url.appendingPathComponent("remote.sock").path)
    let server = try #require(
        try DeveloperSwitch.openRemote(environment: environment, home: home, queue: handlers) { line in
            "ok you said \(line)"
        })
    var info = stat()
    #expect(stat(path, &info) == 0)
    #expect(info.st_mode & S_IFMT == S_IFSOCK)
    #expect(info.st_mode & 0o777 == 0o600)
    #expect(info.st_uid == getuid())

    #expect(try RemoteClient.send("status", to: path) == "ok you said status")
    #expect(try RemoteClient.send("fish 3", to: path) == "ok you said fish 3")
    server.stop()
    #expect(!FileManager.default.fileExists(atPath: path))
    #expect(throws: RemoteSocketError.self) { try RemoteClient.send("status", to: path) }
}

@Test func aReplyStaysOnOneLine() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("remote.sock").path
    let server = try RemoteServer(path: path, queue: handlers) { _ in "ok one\ntwo" }
    defer { server.stop() }
    #expect(try RemoteClient.send("status", to: path) == "ok one two")
}

/// A socket file nothing listens on, as a cozydev that was killed leaves behind.
private func staleSocket(at path: String) throws {
    var address = try RemoteServer.address(path)
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    defer { close(fd) }
    let bound = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    try #require(bound == 0)
}

@Test func aStaleSocketIsReplacedAndALiveOneIsLeftAlone() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("remote.sock").path
    try staleSocket(at: path)
    let first = try RemoteServer(path: path, queue: handlers) { _ in "ok first" }
    #expect(try RemoteClient.send("status", to: path) == "ok first")
    // A second app with the same state folder does not take the socket over.
    #expect(throws: RemoteSocketError.self) { try RemoteServer(path: path, queue: handlers) { _ in "ok second" } }
    #expect(try RemoteClient.send("status", to: path) == "ok first")
    first.stop()
}

@Test func whatIsNotAStaleSocketOfOursIsLeftAlone() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("remote.sock").path
    // A symlink at the socket's path, to a file that must survive.
    let target = state.url.appendingPathComponent("precious")
    try Data("keep".utf8).write(to: target)
    try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: target.path)
    #expect(throws: RemoteSocketError.self) { try RemoteServer(path: path, queue: handlers) { _ in "ok" } }
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: path) == target.path)
    #expect(try Data(contentsOf: target) == Data("keep".utf8))
    // A plain file.
    try FileManager.default.removeItem(atPath: path)
    try Data("mine".utf8).write(to: URL(fileURLWithPath: path))
    #expect(throws: RemoteSocketError.self) { try RemoteServer(path: path, queue: handlers) { _ in "ok" } }
    #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == Data("mine".utf8))
}

@Test func aFolderOthersMayWriteInIsRefused() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("remote.sock").path
    for mode in [0o777, 0o770, 0o1777] {
        #expect(chmod(state.url.path, mode_t(mode)) == 0)
        #expect(throws: RemoteSocketError.self, "\(String(mode, radix: 8))") {
            try RemoteServer(path: path, queue: handlers) { _ in "ok" }
        }
        #expect(!FileManager.default.fileExists(atPath: path))
    }
    // A symlink in place of the folder is refused too.
    let link = URL(fileURLWithPath: state.url.path + "-link")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: state.url)
    defer { try? FileManager.default.removeItem(at: link) }
    #expect(chmod(state.url.path, 0o700) == 0)
    #expect(throws: RemoteSocketError.self) {
        try RemoteServer(path: link.appendingPathComponent("remote.sock").path, queue: handlers) { _ in "ok" }
    }
    // A missing folder is made, the user's alone.
    let made = state.url.appendingPathComponent("made")
    let server = try RemoteServer(path: made.appendingPathComponent("remote.sock").path, queue: handlers) { _ in "ok" }
    var info = stat()
    #expect(lstat(made.path, &info) == 0)
    #expect(info.st_mode & 0o777 == 0o700)
    server.stop()
}

@Test func aSilentPeerDoesNotHoldUpAnother() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("remote.sock").path
    let server = try RemoteServer(path: path, queue: handlers) { line in "ok \(line)" }
    defer { server.stop() }
    // Two peers that connect and send nothing, or half a line.
    let silent = try RemoteClient.connect(to: path)
    defer { close(silent) }
    let slow = try RemoteClient.connect(to: path)
    defer { close(slow) }
    RemoteClient.writeAll(slow, "sta")
    Thread.sleep(forTimeInterval: 0.05)
    let start = Date()
    #expect(try RemoteClient.send("status", to: path) == "ok status")
    #expect(Date().timeIntervalSince(start) < 0.5)
}

@Test func aCommandCutOffBeforeItsNewlineIsNeverRun() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("remote.sock").path
    let heard = Heard()
    let server = try RemoteServer(path: path, queue: handlers) { line in
        heard.add(line)
        return "ok"
    }
    defer { server.stop() }
    let peer = try RemoteClient.connect(to: path)
    RemoteClient.writeAll(peer, "speed 18")
    close(peer)
    Thread.sleep(forTimeInterval: 0.2)
    #expect(try RemoteClient.send("status", to: path) == "ok")
    #expect(heard.lines == ["status"])
}

private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [String] = []
    func add(_ line: String) { lock.lock(); all.append(line); lock.unlock() }
    var lines: [String] { lock.lock(); defer { lock.unlock() }; return all }
}

@Test func aSocketPathTooLongIsSaidPlainly() throws {
    let path = "/tmp/" + String(repeating: "x", count: 120) + "/remote.sock"
    #expect(throws: RemoteSocketError.self) { try RemoteServer(path: path, queue: handlers) { _ in "ok" } }
}

// A burst of hooks from parallel tool calls in several tabs finds room in the queue while the app has not yet
// accepted: 40 connections wait at once on a listener that accepts none, which a backlog of 8 refuses.
@Test func aBurstOfConnectionsWaitsInTheQueue() throws {
    let state = try StateFolder()
    let path = state.url.appendingPathComponent("agent.sock").path
    let (listener, _) = try RemoteServer.bindListener(at: path)
    defer {
        close(listener)
        unlink(path)
    }
    var address = try RemoteServer.address(path)
    var clients: [Int32] = []
    defer { clients.forEach { close($0) } }
    var refused = 0
    for _ in 0..<40 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        try #require(fd >= 0)
        clients.append(fd)
        // Non-blocking, as the helper connects: a full queue fails at once instead of waiting.
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if connected != 0 { refused += 1 }
    }
    #expect(refused == 0)
}
