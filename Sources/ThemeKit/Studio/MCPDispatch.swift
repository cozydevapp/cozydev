import CozyCore
import Foundation

// The server as a dispatcher: a drawing call is run by the `scripts/theme` of the checkout that holds its scene, as a
// child process, so it draws with the engine in that checkout's sources however old the server is. `scripts/theme`
// builds the tool first when a source is newer than its binary.
extension MCPServer {
    /// What a child run gave: its exit, everything it wrote to stdout, and its stderr as text.
    struct ToolRun {
        var exit: Int32
        var stdout: Data
        var stderr: String
    }

    /// The checkout that holds `path` (resolved, under the root): the innermost worktree `…/.claude/worktrees/<name>`
    /// the path is in (a worktree's own worktrees lie inside it), else the root, provided it has both `Package.swift` and an executable `scripts/theme`. Only those
    /// two places count, so a folder that brings its own `scripts/theme` (a theme from elsewhere) never has it run.
    static func checkout(holding path: URL, root: URL) throws -> URL {
        let manager = FileManager.default
        // Walked down from the root, only while the path goes on as `.claude/worktrees/<name>`: a folder named like a
        // worktree anywhere else (inside a theme) is not one.
        var folder = root.path
        if path.path.hasPrefix(root.path + "/") {
            var rest = path.path.dropFirst(root.path.count + 1).split(separator: "/")
            while rest.count >= 3, rest[0] == ".claude", rest[1] == "worktrees" {
                folder += "/.claude/worktrees/" + rest[2]
                rest.removeFirst(3)
            }
        }
        guard manager.fileExists(atPath: folder + "/Package.swift"), manager.isExecutableFile(atPath: folder + "/scripts/theme")
        else {
            throw StudioError(
                "\(path.path) is in no checkout: \(folder) holds no Package.swift and executable scripts/theme to draw "
                    + "it with (a checkout is the root or a worktree under .claude/worktrees)")
        }
        return URL(fileURLWithPath: folder)
    }

    /// The program that runs a drawing call on `path`: in a checkout, the `scripts/theme` of the checkout that holds it
    /// (`checkout(holding:root:)`); in a bundle, the bundle's own tool, whatever lies in the root, so a `scripts/theme`
    /// in the person's folder is never run.
    static func drawer(holding path: URL, root: URL, home: ToolHome) throws -> URL {
        if let program = home.toolProgram { return program }
        return try checkout(holding: path, root: root).appendingPathComponent("scripts/theme")
    }

    /// Whether the tool that `drawer` gives takes `--fresh` and `--no-wait`: a bundle's own tool does, and a checkout's
    /// does when its sources hold the run cache's command line. An older checkout's tool refuses both as it reads them.
    static func takesRunFlags(holding path: URL, root: URL, home: ToolHome) throws -> Bool {
        if home.toolProgram != nil { return true }
        let sources = try checkout(holding: path, root: root).appendingPathComponent("Sources/cozydev-theme/RunCache.swift")
        return FileManager.default.fileExists(atPath: sources.path)
    }

    /// The tool's command line as `scripts/theme` takes it, without the program: the command, its positional
    /// arguments, its flags, `--out` when it draws, `--fresh` when asked, `--no-wait` and `--json`. A tool that does
    /// not take the run flags (`runFlags` false) is given neither, and a call that asks for `fresh` there is refused.
    static func commandLine(
        _ tool: String, _ arguments: Arguments, scenes: [URL], out: URL?, moments: URL? = nil, jobs: URL? = nil,
        runFlags: Bool = true
    ) throws -> [String] {
        var line = [tool] + scenes.map(\.path)
        func value(_ key: String, _ flag: String? = nil) throws {
            if let text = try arguments.string(key) { line += ["--\(flag ?? key)", text] }
        }
        func number(_ key: String) throws {
            if let number = try arguments.number(key) { line += ["--\(key)", Self.written(number)] }
        }
        func integer(_ key: String) throws {
            if let number = try arguments.integer(key) { line += ["--\(key)", String(number)] }
        }
        func flag(_ key: String) throws {
            if try arguments.flag(key) { line.append("--\(key)") }
        }
        func values(_ key: String, _ flag: String) throws {
            for (name, raw) in try arguments.valueMap(key).sorted(by: { $0.key < $1.key }) { line += ["--\(flag)", "\(name)=\(raw)"] }
        }
        switch tool {
        case "look":
            try value("moment")
            if let moments { line += ["--moments", moments.path] }
            try value("size"); try value("textRight", "text-right"); try value("form")
            try number("time"); try integer("tick"); try value("zoom"); try flag("map"); try number("lapse")
            try values("values", "value")
        case "clip":
            try value("moment")
            if let moments { line += ["--moments", moments.path] }
            try value("size"); try value("textRight", "text-right"); try value("form")
            try number("from"); try number("to"); try integer("every")
            try value("region"); try integer("around"); try integer("sheets"); try number("lapse")
            try values("values", "value")
        case "jobs":
            if let jobs { line.append(jobs.path) }
            if let moments { line += ["--moments", moments.path] }
            try values("values", "value")
        case "measure":
            try value("moment"); try value("size"); try flag("pops"); try flag("findings")
            for layer in try arguments.strings("pixels") { line += ["--pixels", layer] }
            try flag("drift"); try flag("sizes"); try flag("contact"); try number("from"); try number("to")
            try values("values", "value")
        case "what":
            try value("moment"); try value("size"); try value("textRight", "text-right"); try value("form")
            try number("time"); try integer("tick"); try value("at"); try value("row")
            try value("rests"); try value("pixels")
            if let moments { line += ["--moments", moments.path] }
            try values("values", "value")
        case "diff":
            try value("moment"); try value("size"); try number("time"); try integer("tick"); try value("inside")
            if let moments { line += ["--moments", moments.path] }
            try values("valuesA", "value-a"); try values("valuesB", "value-b")
        case "check":
            if arguments.values["rules"] != nil { line += ["--rules", try arguments.strings("rules").joined(separator: ",")] }
            try value("forms"); try value("densities"); try value("view"); try values("values", "value")
        case "events":
            try value("at"); try number("hours"); try value("form"); try values("values", "value")
        case "stage":
            line.append(try arguments.required("moment"))
            // A window by its number or its kind: an integer or a word.
            if let kind = try? arguments.string("window") { line += ["--window", kind] } else { try integer("window") }
            try value("app"); try flag("compare"); try flag("end"); try flag("anyway")
            try values("values", "value")
            let shots = try arguments.numbers("shots")
            if !shots.isEmpty { line += ["--shots", shots.map(Self.written).joined(separator: ",")] }
        default:
            throw StudioError("no tool called \(Printable.quoted(tool)) runs through scripts/theme")
        }
        if let out { line += ["--out", out.path] }
        // A call never waits for a bake another process holds, which could take longer than the client gives it: it
        // is answered at once who bakes. Fresh makes every run anew (a tool without it refused it as it was read).
        guard runFlags else {
            if try arguments.flag("fresh") {
                throw StudioError("fresh: the checkout that holds this scene has a tool without a run cache; leave it out")
            }
            return line + ["--json"]
        }
        try flag("fresh")
        return line + ["--no-wait", "--json"]
    }

    /// A number as `Double("…")` reads it back exactly: a whole number without a decimal point.
    static func written(_ number: Double) -> String {
        if number == number.rounded(), abs(number) < 1e15 { return String(Int64(number)) }
        return "\(number)"
    }

    /// `tool` run with `arguments` in `folder` and the server's environment, its stdin empty (the server's own stdin
    /// is the protocol's). Stdout and stderr are read to their ends side by side before the wait, so a child that
    /// fills one pipe never waits on a server that is reading the other.
    static func run(_ tool: URL, _ arguments: [String], in folder: URL) throws -> ToolRun {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            throw StudioError("\(tool.path) did not start: \(error.localizedDescription)")
        }
        final class Collected: @unchecked Sendable { var data = Data() }
        let stderr = Collected()
        let done = DispatchSemaphore(value: 0)
        let reading = err.fileHandleForReading
        // A thread of its own, not a dispatch queue: a pool whose threads are all blocked reading (the tests run
        // calls side by side) never runs the block, and a child with a full stderr then never ends.
        Thread {
            stderr.data = reading.readDataToEndOfFile()
            done.signal()
        }.start()
        let stdout = out.fileHandleForReading.readDataToEndOfFile()
        done.wait()
        process.waitUntilExit()
        return ToolRun(exit: process.terminationStatus, stdout: stdout, stderr: String(decoding: stderr.data, as: UTF8.self))
    }

    /// The child's run as a result. Stdout that is a JSON object is the command's answer, shaped as `result` shapes
    /// one, with the first picture of `pictureKind` it names and its origin's line first, so that whose engine drew
    /// and whether it baked is read before anything else; anything else means it could not run, and is an error with
    /// its exit and its stderr, cut to the first line and the last 40.
    func answer(_ run: ToolRun, out: URL?, pictureKind: String?, into: URL? = nil, tool: String = "answer") -> [String: Any] {
        // A refusal the tool wrote as JSON (`Usage.refusal`, the object of "error" and "exit" alone) is not an answer: the
        // reason is on stderr, first, as for a refusal in text.
        let refused = (try? JSONSerialization.jsonObject(with: run.stdout) as? [String: Any]).map { Set($0.keys) == ["error", "exit"] } ?? false
        guard !refused, let object = try? JSONSerialization.jsonObject(with: run.stdout) as? [String: Any] else {
            // The first line too: a command that refuses says why on it, before its usage.
            let lines = run.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                .split(separator: "\n", omittingEmptySubsequences: false)
            let tail = (lines.count > 41 ? [lines[0], "…"] + lines.suffix(40) : Array(lines)).joined(separator: "\n")
            let text = "exit: \(run.exit)\n" + (tail.isEmpty ? "(nothing on stderr)" : tail)
            return ["content": [Self.text(text)], "isError": true]
        }
        let json = String(decoding: run.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let picture = pictureKind.flatMap { kind in
            (object["pictures"] as? [[String: Any]])?.first { $0["kind"] as? String == kind }?["path"] as? String
        }
        let origin = (object["origin"] as? [String: Any])?["line"] as? String
        return result(json: json, exit: run.exit, out: out, picture: picture, origin: origin, into: into, tool: tool)
    }
}
