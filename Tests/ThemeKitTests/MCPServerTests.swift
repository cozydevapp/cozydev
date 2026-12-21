import CozyCore
import Darwin
import Foundation
import Testing
@testable import ThemeKit

@Suite struct MCPServerTests {
    let tiny: BakedTiny
    init() throws { tiny = try BakedTiny.shared.get() }

    /// The protocol version the server speaks, the newest one with the initialize handshake.
    let version = MCPServer.version

    /// A response line as a JSON object.
    func json(_ line: String?) throws -> [String: Any] {
        let line = try #require(line)
        #expect(!line.contains("\n"))
        return try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }

    /// The text of a tool call's result and whether it is an error.
    func result(_ line: String?) throws -> (text: String, isError: Bool) {
        let result = try #require(try json(line)["result"] as? [String: Any])
        let content = try #require(result["content"] as? [[String: Any]])
        let text = content.compactMap { $0["text"] as? String }.joined(separator: "\n")
        return (text, result["isError"] as? Bool ?? false)
    }

    /// A `state` call with no `app` and no state folder in the environment reaches the app `app start` started.
    @Test func stateWithNoAppReachesTheAppThatAppStartStarted() throws {
        let apps = URL(fileURLWithPath: "/tmp/mc-\(UUID().uuidString.prefix(8))", isDirectory: true)
        let folder = apps.appendingPathComponent("main", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: apps) }
        chmod(apps.path, 0o700)
        chmod(folder.path, 0o700)
        var buffer = [CChar](repeating: 0, count: 4096)
        proc_pidpath(getpid(), &buffer, UInt32(buffer.count))
        let binary = URL(fileURLWithPath: String(cString: buffer)).standardizedFileURL.path
        try JSONEncoder().encode(
            AppRecord(pid: getpid(), binary: binary, checkout: "", theme: "", values: [:], digest: "", started: Date())
        ).write(to: folder.appendingPathComponent("app.json"))
        let server = try RemoteServer(path: folder.appendingPathComponent("remote.sock").path, queue: DispatchQueue(label: "mcp-state")) {
            _ in "ok from the started app"
        }
        defer { server.stop() }
        let (text, isError) = try result(
            MCPServer(root: tiny.folder, apps: apps, environment: [:]).respond(to: Stub.call("state", [:])))
        #expect(text == "ok from the started app" && !isError)
    }

    @Test func itAnswersTheLifecycle() throws {
        let server = MCPServer(root: tiny.folder)
        let hello = try json(server.respond(to: #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"\#(version)","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}"#))
        #expect((hello["result"] as? [String: Any])?["serverInfo"] as? [String: String] == ["name": "cozydev-theme", "version": "1"])
        #expect(((hello["result"] as? [String: Any])?["capabilities"] as? [String: Any])?["tools"] != nil)
        #expect(server.respond(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    }

    @Test func itAnswersAVersionItDoesNotSpeakWithItsOwn() throws {
        let server = MCPServer(root: tiny.folder)
        let older = try json(server.respond(to: #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}"#))
        #expect((older["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-06-18")
        let newer = try json(server.respond(to: #"{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2099-01-01","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}"#))
        #expect((newer["result"] as? [String: Any])?["protocolVersion"] as? String == version)
        // A client of the handshake-less versions probes with server/discover and falls back on an error.
        let probe = try json(server.respond(to: #"{"jsonrpc":"2.0","id":3,"method":"server/discover","params":{}}"#))
        #expect((probe["error"] as? [String: Any])?["code"] as? Int == -32601)
    }

    @Test func itListsItsTenTools() throws {
        let list = try json(MCPServer(root: tiny.folder).respond(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
        let tools = try #require((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        #expect(
            tools.compactMap { $0["name"] as? String }.sorted()
                == ["check", "clip", "diff", "events", "jobs", "look", "measure", "stage", "state", "what"])
        for tool in tools { #expect((tool["inputSchema"] as? [String: Any])?["type"] as? String == "object") }
    }

    /// A glyph theme with no size is drawn where it is shown, the background or the panel, and full has no text: the
    /// glyph tools' texts say so, a jobs job's size too; measure and diff read only format 1, whose window is still a
    /// terminal's, and promise neither.
    @Test func theStudioToolsSayTheBackgroundAndThePanelAreTheDefault() throws {
        let list = try json(MCPServer(root: tiny.folder).respond(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
        let tools = try #require((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        func tool(_ name: String) throws -> [String: Any] { try #require(tools.first { $0["name"] as? String == name }) }
        func property(_ name: String, _ key: String) throws -> String {
            let schema = try #require(try tool(name)["inputSchema"] as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            return try #require((properties[key] as? [String: Any])?["description"] as? String, "\(name).\(key)")
        }
        for name in ["look", "clip", "what"] {
            let size = try property(name, "size")
            #expect(size.contains("background") && size.contains("panel"), "\(name): \(size)")
            #expect(!size.contains("with the terminal's text"), "\(name): \(size)")
            #expect(!(try property(name, "textRight")).contains("full and none"), "\(name)")
        }
        let jobs = try #require(try tool("jobs")["description"] as? String)
        #expect(jobs.contains("background") && jobs.contains("panel"), "\(jobs)")
        for name in ["measure", "diff"] {
            let size = try property(name, "size")
            #expect(!size.contains("background") && !size.contains("panel"), "\(name): \(size)")
        }
    }

    /// A glyph theme is checked and its events listed through the MCP too, each call naming its theme; neither draws,
    /// so neither takes a folder for pictures.
    @Test func theServerListsCheckAndEvents() throws {
        let list = try json(MCPServer(root: tiny.folder).respond(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
        let tools = try #require((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        for name in ["check", "events"] {
            let schema = try #require(tools.first { $0["name"] as? String == name }?["inputSchema"] as? [String: Any], "no \(name)")
            #expect(schema["required"] as? [String] == ["scene"])
            #expect((schema["properties"] as? [String: Any])?["out"] == nil)
        }
    }

    /// A check asked for some rules and a form runs the command's check of those alone, in that form, never waiting
    /// for a bake another process holds; fresh, densities, values and the view go through as the command reads them.
    @Test func aCheckCallRunsTheCheckWithItsRules() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        _ = try result(server.respond(to: Stub.call("check", ["scene": "Themes/t", "rules": ["pure", "G1"], "forms": "screen"])))
        #expect(try Stub.arguments(root) == [
            "check", server.root.path + "/Themes/t", "--rules", "pure,G1", "--forms", "screen", "--no-wait", "--json",
        ])
        _ = try result(server.respond(to: Stub.call(
            "check", ["scene": "Themes/t", "densities": "1,1.5", "values": ["rock.w": 8], "fresh": true])))
        #expect(try Stub.arguments(root) == [
            "check", server.root.path + "/Themes/t", "--densities", "1,1.5", "--value", "rock.w=8", "--fresh", "--no-wait", "--json",
        ])
        // A check of the terminal's window goes through as the command reads it.
        _ = try result(server.respond(to: Stub.call("check", ["scene": "Themes/t", "view": "terminal"])))
        #expect(try Stub.arguments(root) == [
            "check", server.root.path + "/Themes/t", "--view", "terminal", "--no-wait", "--json",
        ])
    }

    /// An events call names the form whose events it lists.
    @Test func anEventsCallNamesItsForm() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        _ = try result(server.respond(to: Stub.call("events", ["scene": "Themes/t", "form": "screen"])))
        #expect(try Stub.arguments(root) == ["events", server.root.path + "/Themes/t", "--form", "screen", "--no-wait", "--json"])
    }

    /// An events call lists the span it is asked for: from its time, for its hours, not only the studio's day.
    @Test func anEventsCallCarriesItsTimeAndHours() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        let (text, isError) = try result(server.respond(to: Stub.call("events", ["scene": "Themes/t", "at": "2026-12-21T22:00", "hours": 48])))
        try #require(!isError, "\(text)")
        #expect(try Stub.arguments(root) == [
            "events", server.root.path + "/Themes/t", "--at", "2026-12-21T22:00", "--hours", "48", "--no-wait", "--json",
        ])
    }

    @Test func aLookAnswersWithOnePictureAndItsText() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let answer = try json(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        let content = try #require((answer["result"] as? [String: Any])?["content"] as? [[String: Any]])
        let image = try #require(content.first { $0["type"] as? String == "image" })
        #expect(image["mimeType"] as? String == "image/png")
        let base64 = try #require(image["data"] as? String)
        let png = try #require(Data(base64Encoded: base64))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-\(UUID().uuidString).png")
        try png.write(to: file)
        let picture = try Raster.load(file)
        #expect(max(picture.width, picture.height) <= Pictures.longestSide)
        #expect(content.filter { $0["type"] as? String == "image" }.count == 1)
        #expect(content.contains { $0["type"] as? String == "text" })
    }

    @Test func whatItCannotReadIsAnError() throws {
        let server = MCPServer(root: tiny.folder)
        #expect(((try json(server.respond(to: "{nonsense"))["error"]) as? [String: Any])?["code"] as? Int == -32700)
        #expect(((try json(server.respond(to: #"{"jsonrpc":"2.0","id":4,"method":"no/such"}"#))["error"]) as? [String: Any])?["code"] as? Int == -32601)
        let bad = try json(server.respond(to: #"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"look","arguments":{"scene":"../../etc/passwd","moment":"x"}}}"#))
        #expect(((bad["result"] as? [String: Any])?["isError"] as? Bool) == true)
    }

    @Test func aPathThatLeavesTheRootIsRefused() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-root-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        // A link inside the root to tiny's folder outside it.
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("away"), withDestinationURL: tiny.folder)
        let server = MCPServer(root: root)
        for scene in ["away/\(tiny.file.lastPathComponent)", tiny.file.path, "x/../../\(tiny.file.lastPathComponent)"] {
            let (text, isError) = try result(server.respond(to: #"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"measure","arguments":{"scene":"\#(scene)","moment":"01-day-20"}}}"#))
            #expect(isError)
            #expect(text.contains("outside"))
        }
        // An out folder outside both the root and the temporary folders is refused before anything is drawn.
        let out = try result(MCPServer(root: tiny.folder).respond(to: #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"look","arguments":{"scene":"\#(tiny.file.lastPathComponent)","moment":"01-day-20","out":"/Library/cozydev-mcp-elsewhere"}}}"#))
        #expect(out.isError && out.text.contains("outside"))
    }

    @Test func aCallWithoutOutWritesUnderTheTemporaryFolderAndSaysWhere() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let call = Stub.call("clip", ["scene": "Themes/t", "moment": "noon", "from": 0, "to": 1])
        let answer = try json(MCPServer(root: root).respond(to: call))
        let content = try #require((answer["result"] as? [String: Any])?["content"] as? [[String: Any]])
        let text = try #require(content.first { $0["type"] as? String == "text" }?["text"] as? String)
        let first = try #require(text.split(separator: "\n").first)
        #expect(first.hasPrefix("out: " + FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path)
            || first.hasPrefix("out: " + FileManager.default.temporaryDirectory.path))
        #expect(content.filter { $0["type"] as? String == "image" }.count == 1)
    }

    @Test func aBadArgumentIsAToolError() throws {
        let server = MCPServer(root: tiny.folder)
        let missing = try result(server.respond(to: #"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"look","arguments":{"moment":"01-day-20"}}}"#))
        #expect(missing.isError && missing.text.contains("scene"))
        let unknown = try json(server.respond(to: #"{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"paint","arguments":{}}}"#))
        #expect((unknown["error"] as? [String: Any])?["code"] as? Int == -32602)
    }

    // MARK: The checkout's own tool

    /// A stand-in bundle: `X.app/Contents/MacOS/cozydev-theme` printing one JSON object with its arguments and its folder.
    func standInBundle() throws -> URL {
        let manager = FileManager.default
        let app = manager.temporaryDirectory.appendingPathComponent("mcp-bundle-\(UUID().uuidString)/X.app")
        let macOS = app.appendingPathComponent("Contents/MacOS")
        try manager.createDirectory(at: macOS, withIntermediateDirectories: true)
        let tool = macOS.appendingPathComponent("cozydev-theme")
        let body = "#!/bin/sh\nargs=\"\"; for a in \"$@\"; do args=\"$args\\\"$a\\\",\"; done\n"
            + "printf '{\"from\":\"bundle\",\"args\":[%s\\\"end\\\"],\"cwd\":\"%s\",\"pictures\":[]}\\n' \"$args\" \"$(pwd -P)\"\n"
        try Data(body.utf8).write(to: tool)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        return app
    }

    @Test func inABundleACallIsRunByTheBundlesOwnToolThoughTheRootIsNoCheckout() throws {
        let app = try standInBundle()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-root-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Themes/t"), withIntermediateDirectories: true)
        defer { Stub.remove(app.deletingLastPathComponent()); Stub.remove(root) }
        let server = MCPServer(root: root, home: .bundle(app))
        let (text, isError) = try result(server.respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "out": "o"])))
        #expect(!isError)
        #expect(text.contains(#""from":"bundle""#))
        #expect(text.contains(#""cwd":"\#(server.root.path)""#))
        #expect(text.contains(#""look""#))
    }

    @Test func inABundleAScriptsThemeInTheRootIsNeverRun() throws {
        let app = try standInBundle()
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(app.deletingLastPathComponent()); Stub.remove(root) }
        let (_, isError) = try result(MCPServer(root: root, home: .bundle(app)).respond(
            to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!isError)
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("args.txt").path))
    }

    @Test func aCallRunsTheCheckoutsOwnToolNotTheServer() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        let answer = try json(server.respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "out": "o"])))
        let (text, isError) = try result(Stub.line(answer))
        #expect(!isError)
        #expect(text.contains(#""from":"root""#))
        #expect(try Stub.arguments(root) == [
            "look", server.root.path + "/Themes/t", "--moment", "noon", "--out", server.root.path + "/o", "--no-wait", "--json",
        ])
        let content = try #require((answer["result"] as? [String: Any])?["content"] as? [[String: Any]])
        let images = content.filter { $0["type"] as? String == "image" }
        #expect(images.count == 1)
        #expect(images.first?["data"] as? String == (try Data(contentsOf: root.appendingPathComponent("stub.png"))).base64EncodedString())
    }

    /// The engine that drew and what its bake did are read first in a call's answer, before the folder and the JSON.
    @Test func aCallsAnswerSaysFirstWhoseEngineDrew() throws {
        let root = try Stub.checkout(named: "root", body: #"""
            echo '{"origin":{"line":"engine w @ 1234567; baked Themes/t/t.scene.json"},"pictures":[]}'
            """#)
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("measure", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!isError)
        #expect(text.split(separator: "\n").first == "engine w @ 1234567; baked Themes/t/t.scene.json")
    }

    @Test func aSceneInAWorktreeRunsThatWorktreesTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let worktree = try Stub.checkout(named: "w", at: root.appendingPathComponent(".claude/worktrees/w"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("wt"), withDestinationURL: worktree)
        let server = MCPServer(root: root)
        for scene in [".claude/worktrees/w/Themes/t", "wt/Themes/t"] {
            let (text, isError) = try result(server.respond(to: Stub.call("look", ["scene": scene, "moment": "noon"])))
            #expect(!isError)
            #expect(text.contains(#""from":"w""#))
        }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("args.txt").path))
    }

    @Test func aThemeThatBringsItsOwnToolIsDrawnWithTheRootsTool() throws {
        // A theme from elsewhere with a Package.swift and an executable scripts/theme in it is not a checkout:
        // only the root and a worktree under .claude/worktrees are.
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        _ = try Stub.checkout(named: "planted", at: root.appendingPathComponent("Themes/t"))
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!isError)
        #expect(text.contains(#""from":"root""#))
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("Themes/t/args.txt").path))
        // Nor when it hides its tool in a folder named like a worktree inside the theme.
        _ = try Stub.checkout(named: "hidden", at: root.appendingPathComponent("Themes/t/.claude/worktrees/x"))
        let hidden = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t/.claude/worktrees/x/Themes/t", "moment": "noon"])))
        #expect(hidden.text.contains(#""from":"root""#))
    }

    @Test func aRegionOrZoomTheServerDoesNotKnowReachesTheTool() throws {
        // The checkout's engine may read a form the server's own build does not: the tool decides, not the server.
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        let clip = try result(server.respond(to: Stub.call("clip", ["scene": "Themes/t", "moment": "noon", "region": "group:x"])))
        #expect(!clip.isError)
        #expect(try Stub.arguments(root).contains("group:x"))
        let look = try result(server.respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "zoom": "lantern@4"])))
        #expect(!look.isError)
        #expect(try Stub.arguments(root).contains("lantern@4"))
    }

    /// A staging with shots draws, so it gets a folder for its pictures and its seconds reach the tool as the flag
    /// takes them; one without draws nothing and gets none; shots that are not numbers are refused.
    @Test func aStagingsShotsReachTheToolWithAFolder() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        let shot = try result(server.respond(to: Stub.call("stage", ["theme": "Themes/t", "moment": "noon", "shots": [2, 6.5]])))
        #expect(!shot.isError)
        let arguments = try Stub.arguments(root)
        let flag = try #require(arguments.firstIndex(of: "--shots"))
        #expect(arguments[flag + 1] == "2,6.5" && arguments.contains("--out"))
        _ = try result(server.respond(to: Stub.call("stage", ["theme": "Themes/t", "moment": "noon"])))
        #expect(try !Stub.arguments(root).contains("--out"))
        let bad = try result(server.respond(to: Stub.call("stage", ["theme": "Themes/t", "moment": "noon", "shots": ["2"]])))
        #expect(bad.isError && bad.text.contains("shots is a list of numbers"))
    }

    @Test func aWorktreeInsideAWorktreeRunsItsOwnTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let outer = try Stub.checkout(named: "a", at: root.appendingPathComponent(".claude/worktrees/a"))
        _ = try Stub.checkout(named: "b", at: outer.appendingPathComponent(".claude/worktrees/b"))
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": ".claude/worktrees/a/.claude/worktrees/b/Themes/t", "moment": "noon"])))
        #expect(!isError)
        #expect(text.contains(#""from":"b""#))
    }

    @Test func aBuildThatFailsIsAToolErrorWithItsLastLines() throws {
        let root = try Stub.checkout(named: "root", body: #"""
            echo "Building for production..." >&2
            echo "error: no such file build/ghostty/GhosttyKit.xcframework" >&2
            exit 1
            """#)
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        #expect(isError)
        #expect(text.contains("build/ghostty/GhosttyKit.xcframework"))
    }

    @Test func aRefusalFollowedByTheUsageKeepsItsReason() throws {
        // The command writes why it refused, then its usage of 44 lines: the reason is the first line.
        let root = try Stub.checkout(named: "root", body: #"""
            echo "look: --moment takes a value" >&2
            i=0; while [ $i -lt 44 ]; do echo "usage line $i" >&2; i=$((i+1)); done
            exit 2
            """#)
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        #expect(isError)
        #expect(text.contains("look: --moment takes a value"))
        #expect(text.contains("usage line 43"))
    }

    @Test func aRefusalWrittenAsJSONIsStillAnErrorWithItsReason() throws {
        let root = try Stub.checkout(named: "root", body: #"""
            echo "look: --moment takes a value" >&2
            echo '{"error":"look: --moment takes a value","exit":2}'
            exit 2
            """#)
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        #expect(isError && text.contains("exit: 2") && text.contains("look: --moment takes a value"))
    }

    @Test func anExitOfOneIsANormalResultThatSaysSo() throws {
        let root = try Stub.checkout(named: "root", body: #"""
            echo '{"findings":["fail"]}'
            exit 1
            """#)
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("measure", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!isError)
        #expect(text.split(separator: "\n").contains("exit: 1"))
        #expect(text.contains("findings"))
    }

    /// A measure's span reaches the tool as the flags take it, so a call that asks for part of a moment never reads
    /// the whole of it.
    @Test func aMeasuresSpanReachesTheTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        _ = try result(MCPServer(root: root).respond(to: Stub.call(
            "measure", ["scene": "Themes/t", "moment": "noon", "pops": true, "from": 100, "to": 120.5])))
        let arguments = try Stub.arguments(root)
        let from = try #require(arguments.firstIndex(of: "--from")), to = try #require(arguments.firstIndex(of: "--to"))
        #expect(arguments[from + 1] == "100" && arguments[to + 1] == "120.5")
    }

    /// The tick `look` takes on the command line is taken through the tool too: without it a judge that works
    /// through the tools could ask only for seconds.
    @Test func aLooksTickReachesTheTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        _ = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "tick": 7])))
        let arguments = try Stub.arguments(root)
        let tick = try #require(arguments.firstIndex(of: "--tick"))
        #expect(arguments[tick + 1] == "7")
    }

    @Test func anOutInTheTemporaryFolderIsTakenAndOneOutsideIsRefused() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        let name = "mcp-out-\(UUID().uuidString)"
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer { Stub.remove(out) }
        let taken = try result(server.respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "out": out.path])))
        #expect(!taken.isError)
        let arguments = try Stub.arguments(root)
        let at = try #require(arguments.firstIndex(of: "--out"))
        #expect(arguments[at + 1] == out.path)
        let refused = try result(server.respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "out": "/Library/cozydev-mcp-elsewhere"])))
        #expect(refused.isError)
        #expect(refused.text.contains("outside"))
    }

    /// A child whose answer is two findings and enough ticks to pass the limit.
    static let aLongAnswer = #"""
        awk 'BEGIN { printf "{\"findings\":[{\"kind\":\"a\"},{\"kind\":\"b\"}],\"states\":["
            for (i = 0; i < 5000; i++) { if (i) printf ","; printf "{\"tick\":%d,\"pad\":\"xxxxxxxxxx\"}", i }
            print "]}" }'
        """#

    /// The part of an answer's text from its JSON on, as an object.
    func said(_ text: String) throws -> [String: Any] {
        let start = text.hasPrefix("{") ? text.startIndex : try #require(text.range(of: "\n{")).upperBound
        return try #require(try JSONSerialization.jsonObject(with: Data(text[(text.hasPrefix("{") ? start : text.index(before: start))...].utf8)) as? [String: Any])
    }

    @Test func anAnswerOverTheLimitIsAFileAndItsStart() throws {
        let root = try Stub.checkout(named: "root", body: Self.aLongAnswer)
        defer { Stub.remove(root) }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-long-\(UUID().uuidString)")
        defer { Stub.remove(out) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call(
            "measure", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!isError)
        #expect(text.utf8.count <= MCPServer.mostAnswerBytes && text.contains("answer.json"))
        let start = try said(text)
        #expect((start["findings"] as? [Any])?.count == 2)                       // whole
        #expect((start["states"] as? [Any])?.count ?? 0 < 10)                    // cut
        // A call that names its out leaves the whole answer there.
        let named = try result(MCPServer(root: root).respond(to: Stub.call(
            "look", ["scene": "Themes/t", "moment": "noon", "out": out.path])))
        #expect(named.text.contains(out.appendingPathComponent("answer.json").path))
        let whole = try JSONSerialization.jsonObject(with: Data(contentsOf: out.appendingPathComponent("answer.json"))) as? NSDictionary
        #expect((whole?["states"] as? [Any])?.count == 5000 && (whole?["findings"] as? [Any])?.count == 2)
    }

    @Test func anAnswerUnderTheLimitIsSaidWhole() throws {
        let root = try Stub.checkout(named: "root", body: #"echo '{"findings":[{"kind":"a"}],"states":[1,2,3,4,5,6,7]}'"#)
        defer { Stub.remove(root) }
        let (text, _) = try result(MCPServer(root: root).respond(to: Stub.call("measure", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!text.contains("answer.json"))
        #expect((try said(text)["states"] as? [Any])?.count == 7)
    }

    /// `--findings` is a flag of measure's through the tool as it is on the command line.
    @Test func aMeasuresFindingsFlagReachesTheTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        _ = try result(MCPServer(root: root).respond(to: Stub.call("measure", ["scene": "Themes/t", "moment": "noon", "findings": true])))
        #expect(try Stub.arguments(root).contains("--findings"))
    }

    /// `--tick` and `--moments` are flags of diff's and what's through the tool as on the command line; a moments file
    /// is held to the root as a scene is, and reaches the tool as its resolved path.
    @Test func aDiffsTickAndAMomentsFileReachTheTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        _ = try result(MCPServer(root: root).respond(to: Stub.call(
            "diff", ["a": "Themes/t", "b": "Themes/t", "moment": "noon", "tick": 3, "moments": "Themes/t/other.json"])))
        let diff = try Stub.arguments(root)
        let tick = try #require(diff.firstIndex(of: "--tick"))
        #expect(diff[tick + 1] == "3")
        let file = try #require(diff.firstIndex(of: "--moments"))
        #expect(diff[file + 1].hasSuffix("/Themes/t/other.json"))
        _ = try result(MCPServer(root: root).respond(to: Stub.call(
            "what", ["scene": "Themes/t", "moment": "noon", "at": "1,2", "moments": "Themes/t/other.json"])))
        #expect(try Stub.arguments(root).contains("--moments"))
        let (_, refused) = try result(MCPServer(root: root).respond(to: Stub.call(
            "what", ["scene": "Themes/t", "moment": "noon", "at": "1,2", "moments": "/etc/passwd"])))
        #expect(refused)
    }

    /// A glyph theme's form and the window's text edge reach the tool from look, clip and what, so a judge working
    /// through the tools can see the screen form over a whole screen.
    @Test func aFormAndATextEdgeReachTheTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        for tool in ["look", "clip", "what"] {
            var call: [String: Any] = ["scene": "Themes/t", "moment": "noon", "form": "screen", "textRight": "none"]
            if tool == "what" { call["at"] = "10,10" }
            let (text, refused) = try result(MCPServer(root: root).respond(to: Stub.call(tool, call)))
            #expect(!refused, "\(tool): \(text)")
            guard !refused else { continue }
            let line = try Stub.arguments(root)
            let form = line.firstIndex(of: "--form"), edge = line.firstIndex(of: "--text-right")
            #expect(form.map { line[$0 + 1] } == "screen", "\(tool): \(line)")
            #expect(edge.map { line[$0 + 1] } == "none", "\(tool): \(line)")
        }
    }

    /// A glyph theme's look and clip take a moments file through the tool as on the command line, held to the root.
    @Test func aLooksAndAClipsMomentsFileReachTheTool() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        for tool in ["look", "clip"] {
            _ = try result(MCPServer(root: root).respond(to: Stub.call(
                tool, ["scene": "Themes/t", "moment": "noon", "moments": "Themes/t/other.json"])))
            let line = try Stub.arguments(root)
            let file = try #require(line.firstIndex(of: "--moments"), "\(tool): \(line)")
            #expect(line[file + 1].hasSuffix("/Themes/t/other.json"))
            let (_, refused) = try result(MCPServer(root: root).respond(to: Stub.call(
                tool, ["scene": "Themes/t", "moment": "noon", "moments": "/etc/passwd"])))
            #expect(refused, Comment(rawValue: tool))
        }
    }

    /// `jobs` is the theme, then the jobs file (held to the root as a scene is), its moments file and its values.
    @Test func theMCPsJobsLineCarriesTheFileTheMomentsAndTheValues() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        _ = try result(MCPServer(root: root).respond(to: Stub.call(
            "jobs", ["scene": "Themes/t", "jobs": "Themes/t/jobs.json", "moments": "Themes/t/other.json", "values": ["worked": 12]])))
        let line = try Stub.arguments(root)
        #expect(line.first == "jobs" && line[1].hasSuffix("/Themes/t") && line[2].hasSuffix("/Themes/t/jobs.json"), "\(line)")
        let moments = try #require(line.firstIndex(of: "--moments"))
        #expect(line[moments + 1].hasSuffix("/Themes/t/other.json"))
        let value = try #require(line.firstIndex(of: "--value"))
        #expect(line[value + 1] == "worked=12")
        let (_, refused) = try result(MCPServer(root: root).respond(to: Stub.call(
            "jobs", ["scene": "Themes/t", "jobs": "/etc/passwd"])))
        #expect(refused)
    }

    /// What a look is told to write under, and says it wrote under, is the path it was given, though a link on the
    /// way leads elsewhere (a worktree's `.superpowers` is one to the main folder's).
    @Test func aLooksOutIsWrittenAndSaidAsGiven() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let real = root.appendingPathComponent("real-store")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("linked"), withDestinationURL: real)
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call(
            "look", ["scene": "Themes/t", "moment": "noon", "out": "linked/shots"])))
        #expect(!isError)
        let arguments = try Stub.arguments(root)
        let at = try #require(arguments.firstIndex(of: "--out"))
        #expect(try arguments[at + 1] == #require(MCPServer.real(root.path)) + "/linked/shots")
        #expect(!arguments[at + 1].contains("real-store") && !text.contains("real-store"))
    }

    @Test func aLargeAnswerDoesNotStallTheCall() throws {
        // A megabyte on stdout and 200 kB on stderr: either pipe fills long before the child ends.
        let root = try Stub.checkout(named: "root", body: #"""
            head -c 200000 /dev/zero | tr '\0' b >&2
            printf '{"big":"'
            head -c 1000000 /dev/zero | tr '\0' a
            printf '"}\n'
            """#)
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("measure", ["scene": "Themes/t", "moment": "noon"])))
        #expect(!isError)
        // One long string no list cuts: cut at the limit, and the file has all of it.
        #expect(text.utf8.count <= MCPServer.mostAnswerBytes && text.contains("cut at the limit") && text.contains("answer.json"))
    }

    @Test func anArgumentReachesTheToolVerbatim() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let moment = "a b'c$HOME"
        _ = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": moment])))
        let arguments = try Stub.arguments(root)
        #expect(arguments.count > 3 && arguments[3] == moment)
    }

    @Test func theDispatcherPassesValuesAsFlags() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let values: [String: Any] = ["rock.w": 20, "tower.side": "right", "lit": true, "scale": 1.5]
        _ = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon", "values": values])))
        let arguments = try Stub.arguments(root)
        // Each as the raw text its sort has, in the name's order, a flag each.
        let pairs = zip(arguments, arguments.dropFirst()).filter { $0.0 == "--value" }.map(\.1)
        #expect(pairs == ["lit=true", "rock.w=20", "scale=1.5", "tower.side=right"])

        _ = try result(MCPServer(root: root).respond(to: Stub.call(
            "diff", ["a": "Themes/t", "b": "Themes/t", "moment": "noon", "valuesA": ["rock.w": 8], "valuesB": ["rock.w": 20]])))
        let diff = try Stub.arguments(root)
        let a = zip(diff, diff.dropFirst()).filter { $0.0 == "--value-a" }.map(\.1)
        let b = zip(diff, diff.dropFirst()).filter { $0.0 == "--value-b" }.map(\.1)
        #expect(a == ["rock.w=8"] && b == ["rock.w=20"])
    }

    /// A point asked of `what` draws nothing, and nor do format 1's pixels, so the server makes no folder for them; a
    /// row is answered with a picture, and a glyph layer's pixels may be, so they get one, and the command line carries the point and the row as the command reads them.
    @Test func whatGetsAFolderOnlyForARowOrPixels() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let server = MCPServer(root: root)
        _ = try result(server.respond(to: Stub.call("what", ["scene": "Themes/t", "moment": "noon", "at": "12,34"])))
        #expect(try Stub.arguments(root) == ["what", server.root.path + "/Themes/t", "--moment", "noon", "--at", "12,34", "--no-wait", "--json"])
        _ = try result(server.respond(to: Stub.call("what", ["scene": "Themes/t", "moment": "noon", "row": "theme.js:5"])))
        let arguments = try Stub.arguments(root)
        #expect(arguments.contains("--row") && arguments.contains("--out"))
        // A layer's own pixels too large for a grid are drawn as pixels.png, so pixels get a folder as a row does.
        _ = try result(server.respond(to: Stub.call("what", ["scene": "Themes/t", "moment": "noon", "pixels": "layer:lotus", "tick": 30])))
        let pixels = try Stub.arguments(root)
        let out = try #require(pixels.firstIndex(of: "--out"))
        #expect(Array(pixels[..<out]) == [
            "what", server.root.path + "/Themes/t", "--moment", "noon", "--tick", "30", "--pixels", "layer:lotus",
        ])
        // A format 1 thing's own pixels are text alone: no folder.
        _ = try result(server.respond(to: Stub.call("what", ["scene": "Themes/t", "moment": "noon", "pixels": "carried", "tick": 30])))
        #expect(try Stub.arguments(root) == [
            "what", server.root.path + "/Themes/t", "--moment", "noon", "--tick", "30", "--pixels", "carried", "--no-wait", "--json",
        ])
    }

    @Test func aValueThatIsNoNumberStringOrBooleanIsAToolErrorBeforeAnythingRuns() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call(
            "look", ["scene": "Themes/t", "moment": "noon", "values": ["rock.w": [1, 2]]])))
        #expect(isError && text.contains("rock.w"))
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("args.txt").path))
    }

    @Test func aSceneInNoCheckoutIsRefused() throws {
        let root = try Stub.checkout(named: "root")
        defer { Stub.remove(root) }
        try FileManager.default.removeItem(at: root.appendingPathComponent("scripts/theme"))
        let (text, isError) = try result(MCPServer(root: root).respond(to: Stub.call("look", ["scene": "Themes/t", "moment": "noon"])))
        #expect(isError)
        #expect(text.contains("checkout"))
    }
}

/// A stub checkout for the MCP server's tests: a temporary folder with `Package.swift`, an executable
/// `scripts/theme` from a sh body, the run cache's source file, an empty `Themes/t` and a small PNG `stub.png`.
enum Stub {
    /// The default body: the arguments one per line in `args.txt`, the PNG copied into `--out` as the picture of the
    /// kind the command returns, and a JSON object naming the checkout and that picture.
    static func body(_ name: String) -> String {
        #"""
        printf '%s\n' "$@" > "$here/args.txt"
        out=""; previous=""
        for argument in "$@"; do
            if [ "$previous" = "--out" ]; then out="$argument"; fi
            previous="$argument"
        done
        case "$1" in clip) kind=sheet ;; diff) kind=pair ;; *) kind=whole ;; esac
        pictures="[]"
        if [ -n "$out" ]; then
            mkdir -p "$out" && cp "$here/stub.png" "$out/$kind.png"
            pictures="[{\"kind\":\"$kind\",\"path\":\"$out/$kind.png\"}]"
        fi
        printf '{"from":"\#(name)","pictures":%s}\n' "$pictures"
        """#
    }

    static func checkout(named name: String, at folder: URL? = nil, body: String? = nil) throws -> URL {
        let manager = FileManager.default
        let root = folder ?? manager.temporaryDirectory.appendingPathComponent("mcp-stub-\(UUID().uuidString)")
        try manager.createDirectory(at: root.appendingPathComponent("scripts"), withIntermediateDirectories: true)
        try manager.createDirectory(at: root.appendingPathComponent("Themes/t"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("Package.swift"))
        // A checkout of today: its tool takes the run flags (`MCPServer.takesRunFlags`).
        try manager.createDirectory(at: root.appendingPathComponent("Sources/cozydev-theme"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("Sources/cozydev-theme/RunCache.swift"))
        try Raster(width: 4, height: 3, fill: SIMD3(40, 90, 160)).write(root.appendingPathComponent("stub.png"))
        let script = root.appendingPathComponent("scripts/theme")
        let text = "#!/bin/sh\nhere=$(cd \"$(dirname \"$0\")/..\" && pwd)\n" + (body ?? Self.body(name)) + "\n"
        try Data(text.utf8).write(to: script)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return root
    }

    static func remove(_ folder: URL) { try? FileManager.default.removeItem(at: folder) }

    /// The arguments the stub's tool was last run with.
    static func arguments(_ root: URL) throws -> [String] {
        let text = try String(contentsOf: root.appendingPathComponent("args.txt"), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
    }

    /// A tools/call request as one line.
    static func call(_ tool: String, _ arguments: [String: Any]) -> String {
        line(["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": tool, "arguments": arguments]])
    }

    static func line(_ object: [String: Any]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }
}
