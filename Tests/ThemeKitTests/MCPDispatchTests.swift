import Foundation
import Testing
@testable import ThemeKit

/// The command lines the MCP server runs its tools with.
@Suite struct MCPDispatchTests {
    /// A call through MCP must not wait twenty minutes behind a bake in Rex, past the client's time: the tool is told
    /// not to wait, and answers at once who bakes. With fresh, every run is made anew.
    @Test func aCallThatWillNotWaitIsAskedNotToWait() throws {
        let scene = URL(fileURLWithPath: "/r/Samples/forms")
        for tool in ["look", "clip", "jobs", "what", "measure", "diff", "stage"] {
            let line = try MCPServer.commandLine(
                tool, MCPServer.Arguments(tool == "jobs" ? [:] : ["moment": "noon"], tool: tool), scenes: [scene], out: nil,
                jobs: URL(fileURLWithPath: "/r/jobs.json"))
            #expect(line.contains("--no-wait"), "\(tool): \(line)")
            #expect(!line.contains("--fresh"), "\(tool): \(line)")
        }
        for tool in ["look", "clip", "jobs", "what"] {
            var given: [String: Any] = tool == "jobs" ? [:] : ["moment": "noon"]
            given["fresh"] = true
            let arguments = try? MCPServer.Arguments(given, tool: tool)
            let line = try arguments.map {
                try MCPServer.commandLine(tool, $0, scenes: [scene], out: nil, jobs: URL(fileURLWithPath: "/r/jobs.json"))
            }
            #expect(line?.contains("--fresh") == true, "\(tool): \(line ?? [])")
        }
    }

    /// A scene in an older checkout is drawn by that checkout's tool, which refuses the run flags as it reads them: it
    /// is given neither, and a call that asks for fresh there is told why rather than refused by the tool.
    @Test func anOlderCheckoutsToolIsGivenNoRunFlags() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("old-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let scene = root.appendingPathComponent("Samples/forms")
        try FileManager.default.createDirectory(at: scene, withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("Package.swift"))
        let scripts = root.appendingPathComponent("scripts")
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        let theme = scripts.appendingPathComponent("theme")
        try Data("#!/bin/sh\n".utf8).write(to: theme)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: theme.path)
        let home = ToolHome.checkout(root)
        #expect(try MCPServer.takesRunFlags(holding: scene, root: root, home: home) == false)
        let look = try MCPServer.Arguments(["moment": "noon"], tool: "look")
        let line = try MCPServer.commandLine("look", look, scenes: [scene], out: nil, runFlags: false)
        #expect(!line.contains("--no-wait") && !line.contains("--fresh") && line.last == "--json", "\(line)")
        let fresh = try MCPServer.Arguments(["moment": "noon", "fresh": true], tool: "look")
        #expect(throws: StudioError.self) { try MCPServer.commandLine("look", fresh, scenes: [scene], out: nil, runFlags: false) }
        let sources = root.appendingPathComponent("Sources/cozydev-theme")
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try Data().write(to: sources.appendingPathComponent("RunCache.swift"))
        #expect(try MCPServer.takesRunFlags(holding: scene, root: root, home: home))
    }
}
