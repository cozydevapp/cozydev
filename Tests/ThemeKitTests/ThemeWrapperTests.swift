import Foundation
import Testing

/// `scripts/theme`, run in a stub checkout: a source newer than a stub tool, and a stub `swift` first on PATH that
/// only writes `built.txt`, so a build is seen without building.
@Suite struct ThemeWrapperTests {
    let root: URL

    init() throws {
        let manager = FileManager.default
        root = manager.temporaryDirectory.appendingPathComponent("theme-wrapper-\(UUID().uuidString)")
        for folder in ["scripts", "Sources", ".build/release", "bin"] {
            try manager.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("scripts")
        // The wrapper and the file it sources for the build's stamp flags, as a checkout has them.
        for name in ["theme", "sdk-flags.sh"] {
            try manager.copyItem(at: scripts.appendingPathComponent(name), to: root.appendingPathComponent("scripts/\(name)"))
        }
        try Data().write(to: root.appendingPathComponent("Package.swift"))
        try executable(".build/release/cozydev-theme", "#!/bin/sh\necho \"ran $*\"\n")
        try executable("bin/swift", "#!/bin/sh\necho built > \"\(root.path)/built.txt\"\n")
        let tool = try manager.attributesOfItem(atPath: root.appendingPathComponent(".build/release/cozydev-theme").path)
        let built = try #require(tool[.modificationDate] as? Date)
        // Package.swift and the source are newer than the tool, as after a pull or a merge.
        for name in ["Package.swift", "Sources/x.swift"] {
            let file = root.appendingPathComponent(name)
            if !manager.fileExists(atPath: file.path) { try Data().write(to: file) }
            try manager.setAttributes([.modificationDate: built.addingTimeInterval(10)], ofItemAtPath: file.path)
        }
    }

    func executable(_ name: String, _ text: String) throws {
        let file = root.appendingPathComponent(name)
        try Data(text.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    /// `scripts/theme` with `arguments`, its stdout.
    func run(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = root.appendingPathComponent("scripts/theme")
        process.arguments = arguments
        process.currentDirectoryURL = root
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = root.appendingPathComponent("bin").path + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    var built: Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent("built.txt").path) }

    @Test func theServerStartsWithoutBuildingWhenAToolExists() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(try run(["mcp"]) == "ran mcp\n")
        #expect(!built)
    }

    @Test func theServerBuildsFirstWhenItsOwnSourceIsNewer() throws {
        // The server installed before the dispatcher drew in-process: a binary older than the server's own sources
        // must not be started as it is (the final review of the dispatcher's branch).
        defer { try? FileManager.default.removeItem(at: root) }
        let studio = root.appendingPathComponent("Sources/ThemeKit/Studio")
        try FileManager.default.createDirectory(at: studio, withIntermediateDirectories: true)
        try Data().write(to: studio.appendingPathComponent("MCPServer.swift"))
        #expect(try run(["mcp"]) == "ran mcp\n")
        #expect(built)
    }

    @Test func aCommandStillBuildsWhenASourceIsNewer() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(try run(["look", "x"]) == "ran look x\n")
        #expect(built)
    }
}
