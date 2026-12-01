import CozyCore
import Darwin
import Foundation
import Testing

@testable import ThemeKit

/// Which app a command with no `--app` talks to.
@Suite struct RemoteTargetTests {
    /// A short temporary root, where a socket path fits.
    func root() throws -> URL {
        let url = URL(fileURLWithPath: "/tmp/ct-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        chmod(url.path, 0o700)
        return url
    }

    /// A record under `root/<name>/app.json`: of a running app (this process) or of one that is gone (pid 1).
    func record(_ name: String, in root: URL, running: Bool) throws {
        var buffer = [CChar](repeating: 0, count: 4096)
        proc_pidpath(getpid(), &buffer, UInt32(buffer.count))
        let binary = URL(fileURLWithPath: String(cString: buffer)).standardizedFileURL.path
        let folder = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        chmod(folder.path, 0o700)
        let made = AppRecord(
            pid: running ? getpid() : 1, binary: binary, checkout: "", theme: "", values: [:], digest: "", started: Date())
        try JSONEncoder().encode(made).write(to: folder.appendingPathComponent("app.json"))
    }

    @Test func aNamedAppIsReachedWhateverElseRuns() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        try record("main", in: tmp, running: true)
        let target = try Studio.remoteTarget(app: "b", environment: ["COZYDEV_STATE_DIR": "/tmp/x"], root: tmp)
        #expect(target.socket == tmp.appendingPathComponent("b/remote.sock").path && target.app == "b")
    }

    @Test func aStateFolderInTheEnvironmentIsReachedBeforeAStartedApp() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        try record("main", in: tmp, running: true)
        let target = try Studio.remoteTarget(app: nil, environment: ["COZYDEV_STATE_DIR": "/tmp/x"], root: tmp)
        #expect(target.socket == "/tmp/x/remote.sock" && target.app == nil)
    }

    @Test func theAppThatAppStartStartedIsReachedWithoutItsName() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        try record("main", in: tmp, running: true)
        let target = try Studio.remoteTarget(app: nil, environment: [:], root: tmp)
        #expect(target.socket == tmp.appendingPathComponent("main/remote.sock").path && target.app == AppFolder.defaultName)
    }

    @Test func anAppThatIsGoneIsNotReached() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        try record("main", in: tmp, running: false)
        let target = try Studio.remoteTarget(app: nil, environment: [:], root: tmp)
        #expect(target.app == nil && !target.socket.hasPrefix(tmp.path))
    }

    @Test func aStartedAppInAFolderThatIsNotItsOwnIsNotReached() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        // A `main` that is a link to a real folder holding a running record.
        let real = tmp.appendingPathComponent("real", isDirectory: true)
        try record("real", in: tmp, running: true)
        try FileManager.default.createSymbolicLink(at: tmp.appendingPathComponent("main"), withDestinationURL: real)
        let linked = try Studio.remoteTarget(app: nil, environment: [:], root: tmp)
        #expect(linked.app == nil && !linked.socket.hasPrefix(tmp.path))
        // A root that others could write in.
        try FileManager.default.removeItem(at: tmp.appendingPathComponent("main"))
        try record("main", in: tmp, running: true)
        chmod(tmp.path, 0o755)
        let open = try Studio.remoteTarget(app: nil, environment: [:], root: tmp)
        #expect(open.app == nil && !open.socket.hasPrefix(tmp.path))
    }

    @Test func lookingForTheStartedAppMakesNoFolder() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        _ = try Studio.remoteTarget(app: nil, environment: [:], root: tmp)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tmp.path).isEmpty)
    }

    @Test func aBadNameIsRefusedBeforeAnythingIsLookedUp() throws {
        let tmp = try root()
        defer { try? FileManager.default.removeItem(at: tmp) }
        #expect(throws: StudioError.self) { try Studio.remoteTarget(app: "../x", environment: [:], root: tmp) }
    }
}
