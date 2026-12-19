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
}
