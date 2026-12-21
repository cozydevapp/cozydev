import CozyCore
import Foundation

/// The theme tool's MCP face (`cozydev-theme mcp`): JSON-RPC 2.0 over stdio, a message a line, with the tools `look`,
/// `clip`, `measure`, `diff`, `what`, `stage` and `state`. Each takes its command's flags as an object. The server draws
/// nothing itself: `look`, `clip`, `measure`, `diff`, `what` and `stage` are run by the `scripts/theme` of the checkout that
/// holds the scene (the root, or a worktree under it), as a child process (`MCPDispatch.swift`), so a call draws with
/// the engine in that checkout's sources however long the server has run. `state` sends its word to the app's socket
/// itself, since it uses no engine.
///
/// It speaks the protocol of the versions with the `initialize` handshake (the specification's 2025-11-25 and
/// earlier). The 2026-07-28 revision dropped the handshake for a `_meta` on every request and a `server/discover`
/// probe; a client of both eras probes first and, on any error that is not one of the new era's own, falls back to
/// `initialize`, so this server answers `server/discover` as a method it does not know.
///
/// A path in a call is read under `root` and refused when it leaves it, its links and `..` resolved first; an `out`
/// may also lie under the system's temporary folders. A call that names no `out` folder writes under a fresh folder
/// in the system's temporary directory, and its text says where. A result is one text block, the command's origin line
/// and its JSON, and for `look`, `clip`, `diff` and `what` with a row one PNG: the whole
/// frame, the first sheet, the first pair; `what` with pixels its pixels.png when they are too large for a grid. The
/// other pictures are named by their paths in the JSON.
public final class MCPServer {
    /// The newest protocol version with the `initialize` handshake, the one the server answers with.
    public static let version = "2025-11-25"
    /// The versions whose requests the server reads alike; one of them asked for is answered with itself.
    static let versions: Set<String> = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    /// The root with its links resolved, so a resolved path can be held against it.
    let root: URL
    /// The folder the tool's started apps keep their folders in, and the environment the remote is found by, both
    /// read at each `state` call as `cozydev-theme remote` reads them.
    let apps: URL
    let environment: [String: String]
    /// Where the tool runs from: a drawing call is run by a checkout's `scripts/theme`, or in a bundle by the bundle's own tool.
    let home: ToolHome

    /// `root` is the folder a theme's or a scene file's path is read from.
    public init(
        root: URL, home: ToolHome = .current, apps: URL = AppFolder.root,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.home = home
        self.root = URL(fileURLWithPath: Self.real(root.path) ?? root.standardizedFileURL.path)
        self.apps = apps
        self.environment = environment
    }

    /// One line of JSON-RPC in; its response as one line, or nil for a notification.
    public func respond(to line: String) -> String? {
        guard let parsed = try? JSONSerialization.jsonObject(with: Data(line.utf8), options: [.fragmentsAllowed]) else {
            return Self.error(NSNull(), -32700, "Parse error: the line is not JSON")
        }
        guard let message = parsed as? [String: Any] else {
            return Self.error(NSNull(), -32600, "Invalid Request: a message is a JSON object")
        }
        guard let method = message["method"] as? String else {
            // A response to a request the server never sends is left unanswered.
            if message["result"] != nil || message["error"] != nil { return nil }
            return Self.error(message["id"] ?? NSNull(), -32600, "Invalid Request: no method")
        }
        // A notification (no id) is never answered; the server needs none of them.
        guard let id = message["id"] else { return nil }
        guard id is String || (id is NSNumber && !Self.isBool(id)) else {
            return Self.error(NSNull(), -32600, "Invalid Request: an id is a string or a number")
        }
        guard message["params"] == nil || message["params"] is [String: Any] else {
            return Self.error(id, -32602, "Invalid params: params is an object")
        }
        let params = message["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String
            return Self.success(id, [
                "protocolVersion": asked.flatMap { Self.versions.contains($0) ? $0 : nil } ?? Self.version,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "cozydev-theme", "version": "1"],
                "instructions": Self.instructions,
            ])
        case "ping":
            return Self.success(id, [:])
        case "tools/list":
            return Self.success(id, ["tools": Self.tools.map(\.listed)])
        case "tools/call":
            guard let name = params["name"] as? String, Self.tools.contains(where: { $0.name == name }) else {
                let known = Self.tools.map(\.name).joined(separator: ", ")
                return Self.error(id, -32602, "Invalid params: no tool called \(Printable.quoted("\(params["name"] ?? "")")); the tools are \(known)")
            }
            guard params["arguments"] == nil || params["arguments"] is [String: Any] else {
                return Self.error(id, -32602, "Invalid params: arguments is an object")
            }
            do {
                return Self.success(id, try call(name, Arguments(params["arguments"] as? [String: Any] ?? [:], tool: name)))
            } catch {
                return Self.success(id, ["content": [Self.text(Self.message(error))], "isError": true])
            }
        default:
            return Self.error(id, -32601, "Method not found: \(Printable.quoted(method))")
        }
    }

    /// Lines from `input` until it ends, each response written to `output` with a newline.
    public func run(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        var buffer = Data()
        func handle(_ data: Data) {
            var line = String(decoding: data, as: UTF8.self)
            if line.hasSuffix("\r") { line.removeLast() }
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty, let reply = respond(to: line) else { return }
            output.write(Data((reply + "\n").utf8))
        }
        while true {
            let chunk = input.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer.subdata(in: buffer.startIndex..<newline)
                buffer.removeSubrange(buffer.startIndex...newline)
                handle(line)
            }
        }
        if !buffer.isEmpty { handle(buffer) }
    }

    // MARK: The tools

    /// A tool as `tools/list` gives it.
    struct Tool {
        var name: String
        var description: String
        var properties: [String: [String: Any]]
        var required: [String]

        var listed: [String: Any] {
            [
                "name": name, "description": description,
                "inputSchema": [
                    "type": "object", "properties": properties, "required": required, "additionalProperties": false,
                ] as [String: Any],
            ]
        }
    }

    static let instructions = """
        cozydev-theme's studio: look at, clip, measure and diff a moment of a cozydev theme, and stage one in a \
        cozydev started with COZYDEV_DEV=1. The theme skill's eyes.md says the order and what each picture can and \
        cannot show.
        """

    static func string(_ about: String) -> [String: Any] { ["type": "string", "description": about] }
    static func number(_ about: String) -> [String: Any] { ["type": "number", "description": about] }
    static func integer(_ about: String) -> [String: Any] { ["type": "integer", "description": about] }
    static func flag(_ about: String) -> [String: Any] { ["type": "boolean", "description": about] }

    static let scene = string("A theme folder or a .scene.json, relative to the project's root or absolute under it")
    static let momentName = string("The moment's name, as `cozydev-theme moments <theme>` lists them")
    static let momentsFile = string("A moments file, as a theme's moments.json, under the root, to find the moment in instead of the theme's own (a glyph theme's look and clip take one too; diff and what as before)")
    static let size = string("The window in points like 960x600 (at most 3840x2160), full (the built-in screen without text), or a scene outside the terminal without text: corner, half or panel; by default the moment's own, else the background for a theme with a screen form and the panel for one of the strip alone (a format-1 scene: 960x600, and its full keeps the terminal's text)")
    /// The window of the tools that read format 1 alone, measure and diff, whose window is still a terminal's.
    static let formatOneSize = string("The window in points like 960x600 (at most 3840x2160), or full (the built-in screen, with the terminal's text); by default the moment's own or 960x600")
    static let form = string("A glyph theme's form to draw, strip or screen; by default the moment's own, else the form the window shows (a window with text and the panel the strip, any other the screen); one the theme lacks is refused, naming the forms it has")
    static let textRight = string("A glyph theme's window's text edge in points from the left, or none for a window without text; by default the moment's own, else the app's edge for a terminal's size (720 at 960x600) and none for full and the shapes outside the terminal")
    static let lapse = number("A glyph theme's time-lapse: the world's seconds a scene second, above 1 and up to 86400 (a day in twenty seconds is 4320, a month in a minute 43200), the scene's own loops and clips keeping their pace; by default the moment's own lapse, else none")
    static let out = string("The folder the pictures go into, under the root; by default a fresh one in the system's temporary directory")
    static let fresh = flag("A glyph theme's runs made anew, none fetched from the run cache, and kept there again: for a bake whose cost is measured, or one to check the cache against")
    static let valuesObject: [String: Any] = [
        "type": "object", "additionalProperties": ["type": ["number", "string", "boolean"]],
        "description": "Values the theme declares with cozy.value, by name (as `cozydev-theme values <theme>` lists them): the theme is baked with them into a variant, and the run is of that. Needs a theme folder",
    ]
    static let regionText =
        "man, item:<id>, place:<name>:<margin>, a watch's rectangle right:<n>,up:<n>,<w>x<h> (from the right edge and "
            + "the horizon) or a box <x>,<y>,<w>,<h> in the window's pixels, as zoom counts them. A glyph theme takes canvas, "
            + "strip, core, focus (a screen form's 480 × 320 pt round its focus), window, layer:<name> (a layer's own box, a "
            + "tone layer's included) or a box, in the window's pixels, two a point; it refuses man and place: (its man is "
            + "its own layer), focus for a strip form, and core and strip for a screen form drawn without text"

    static let tools: [Tool] = [
        Tool(
            name: "look",
            description: "The moment run to its tick and drawn: the whole frame (the picture returned), a ruled zoom of each of its watch's regions and of zoom, and with map the map (for a glyph theme each layer's box, outlined and named). A glyph theme's look also writes whole-lowpass.png, the frame low-passed over \(GlyphStudio.lowpassPoints) pt: judge tone from it, not from the dither of the whole. The text is the pictures and the tick's state as JSON.",
            properties: [
                "scene": scene, "moment": momentName, "moments": momentsFile, "size": size, "form": form,
                "textRight": textRight,
                "time": number("The scene's seconds to run to; by default the watch's end, else what the expectations need"),
                "tick": integer("The tick to run to, in place of time: 24 a second, as the text's landed line names it"),
                "zoom": string("<x>,<y>,<w>,<h>@<scale> in scene pixels of the frame, magnified by a whole number"),
                "map": flag("Also draw the map: every place, item and the horizon boxed over the frame; for a glyph theme each layer's own box, as layer:<name> counts it, outlined and named"),
                "lapse": lapse, "values": valuesObject, "out": out, "fresh": fresh,
            ],
            required: ["scene", "moment"]),
        Tool(
            name: "clip",
            description: "The moment run over its watch, or from from to to, and its region as sheets of numbered cells (the first sheet is the picture returned), a slice of one row a tick, a moving picture and with around a strip of five cells. The text is the pictures and the cells' states as JSON. A glyph theme's clip is its sheets alone: no slice, moving picture or around.",
            properties: [
                "scene": scene, "moment": momentName, "moments": momentsFile, "size": size, "form": form,
                "textRight": textRight,
                "from": number("The scene's second the clip starts at; needed with to for a moment without a watch"),
                "to": number("The scene's second the clip ends at"),
                "every": integer("Ticks between two cells"),
                "region": string("The region, \(regionText); by default the watch's first, else man (for a glyph theme core, or focus for a screen form drawn without text)"),
                "around": integer("A tick to show as a strip of five cells around it"),
                "sheets": integer("How many sheets of twelve cells a clip has at most, 1 to 16; 4 without it"),
                "lapse": lapse, "values": valuesObject, "out": out, "fresh": fresh,
            ],
            required: ["scene", "moment"]),
        Tool(
            name: "jobs",
            description: "Many pictures of a glyph theme from a list of jobs (a JSON file under the root: [{name, moment (a name, or a moment written in the job), draw: still|zoom|sheet|film, size, rim, form: strip|screen, …}]; a moment's lapse is played in each draw; a job with no size, nor its moment, is drawn as the background for a theme with a screen form and in the panel for one of the strip alone), on one bake per form and window's density: stills, ruled zooms, contact sheets and films, each written under out/<name>/. Every job is checked before anything is baked. The text is the pictures (the first whole frame is returned) and each job's landed line, expectations and error as JSON; a failed job or an expectation that does not hold makes its exit 1. A file with several bake groups, or a theme with a long bake (the pond), runs with `scripts/theme jobs` instead: the tool's call is short.",
            properties: [
                "scene": scene,
                "jobs": string("The jobs file, a JSON list of jobs, under the root"),
                "moments": momentsFile, "values": valuesObject, "out": out, "fresh": fresh,
            ],
            required: ["scene", "jobs"]),
        Tool(
            name: "measure",
            description: "The moment run and measured: his jumps and steps, and with the flags pops, a layer's repeats and light steps, colour drift, size shifts and contact. The text is the report as JSON; a finding that is a fail makes its exit 1. It draws no picture.",
            properties: [
                "scene": scene, "moment": momentName, "size": formatOneSize,
                "pops": flag("Measure the whole frame's pops"),
                "pixels": ["type": "array", "items": ["type": "string"], "description": "Layers whose pixels are measured for repeats and light steps"],
                "drift": flag("Measure each layer's colour drift"),
                "sizes": flag("Measure each layer's size shifts"),
                "findings": flag("Give the findings alone, not the whole report: the first thing to ask"),
                "contact": flag("Measure who covers him, which items appear in the open and what stands on nothing"),
                "from": number("The scene's second the pops, pixels and contact start reading frames at; with to"),
                "to": number("The scene's second they stop at; with from. Without both the whole moment is read"),
                "values": valuesObject,
            ],
            required: ["scene", "moment"]),
        Tool(
            name: "diff",
            description: "The moment, found among a's theme's, run in both scenes to the same tick and compared: the regions that differ, where the measures differ, and pictures of before, after, the outline and a pair a region (the first pair is the picture returned). With inside, a region outside it makes the exit 1.",
            properties: [
                "a": string("The scene before: a theme folder or a .scene.json under the root"),
                "b": string("The scene after: a theme folder or a .scene.json under the root"),
                "moment": momentName, "size": formatOneSize,
                "time": number("The scene's seconds to run to; by default as look runs it"),
                "tick": integer("The tick both scenes run to, in place of time, an odd one too: 24 a second"),
                "moments": momentsFile,
                "inside": string("Where the change was meant, \(regionText)"),
                "valuesA": valuesObject, "valuesB": valuesObject, "out": out,
            ],
            required: ["a", "b", "moment"]),
        Tool(
            name: "what",
            description: "Which thing lies at a point of the moment's frame, front to back, with the source rows that made each; with rests, what lies under each column of a thing's lowest pixels, front to back; with pixels, a thing's own pixels as text, a sign a colour; or with row, what a source row draws: the things the map has pass through it, the items that show them, and row.png (the picture returned) with their boxes outlined. A row is where a thing was made: look at or above it. Says when a source changed since the bake. For a glyph theme: at lists the layers and fields that draw at a point of the window's pixels (two a point), front to back, each with its kind, frame, colour and source row; pixels takes layer:<name> (its own pixels in its box as a grid, or over 64 a side or 66 colours as pixels.png, the picture returned, magnified to fit 2000 px); row, rests, man, item and carried are refused.",
            properties: [
                "scene": scene, "moment": momentName, "size": size, "form": form, "textRight": textRight,
                "time": number("The scene's seconds to run to; by default as look runs it"),
                "tick": integer("The tick to run to, in place of time: 24 a second, as look's landed line names it"),
                "at": string("<x>,<y> in scene pixels of the frame; exactly one of at, row, rests and pixels"),
                "row": string("<file>:<line> of one of the theme's sources; exactly one of at, row, rests and pixels"),
                "rests": string("man or item:<id>: what lies in the row under each column of its lowest pixels; exactly one of at, row, rests and pixels"),
                "pixels": string("man, item:<id> or carried: the thing's own pixels on that tick as a grid of a sign a colour with its legend, its box in the window's pixels and its lightest pixel; for man his hand point, where a carried thing's grip is laid; exactly one of at, row, rests and pixels"),
                "moments": momentsFile,
                "values": valuesObject, "out": out, "fresh": fresh,
            ],
            required: ["scene", "moment"]),
        Tool(
            name: "stage",
            description: "The moment played in a cozydev started with COZYDEV_DEV=1, through the remote: each word sent, each step's second, the expectations as the app held them, and his route. With compare the moment is run in the tool too and where the routes differ is said; with end the remote is reset after the play, whether it held or failed; with shots (a glyph theme too, with an app) the app keeps its frames at those seconds and its picture is set beside the tool's at the same tick, with the mean and worst ΔE and the regions that differ outlined (the picture returned). The text is the record as JSON. Without shots it draws no picture.",
            properties: [
                "theme": scene, "moment": momentName,
                "window": [
                    "type": ["integer", "string"],
                    "description": "The app's window to judge and shoot: its number, or a kind (terminal, window, panel, background) for a scene outside the terminal; by default the one with the lowest number. A glyph theme shows its strip in a terminal and the panel, its screen form in a window and the background, and the tool's picture beside a shot is drawn in that form",
                ] as [String: Any],
                "compare": flag("Run the moment in the tool too and say where his routes differ"),
                "end": flag("Send reset after the play, whether it held or failed"),
                "anyway": flag("Play on a Mac nobody has touched for longer than the app's limit, whose scene stands still; the record is marked guiding"),
                "values": valuesObject,
                "app": string("The app started with `cozydev-theme app start --app <name>`; by default the one the environment names"),
                "shots": ["type": "array", "items": ["type": "number"], "description": "The scene's seconds at which the app keeps its frames; after the play its picture is set beside the tool's at the same tick, with where they differ"],
                "out": out,
            ],
            required: ["theme", "moment"]),
        Tool(
            name: "check",
            description: "A glyph theme held to its rules, baked whole in memory, every form and density it declares unless named: each finding with its rule, severity (fail, warn or info) and detail, as JSON; a fail makes its exit 1. It draws no picture. Claude Code ends a call to this stdio server that answers nothing for 30 minutes (its idle limit, CLAUDE_CODE_MCP_TOOL_IDLE_TIMEOUT; MCP_TOOL_TIMEOUT unset is about 28 hours): every check bakes the theme in each form and density named whatever its rules, so a check of a theme with a long bake whose runs are not in the run cache may take longer and is run from the command line in the background instead (`cozydev-theme check <theme>`); fewer forms or densities make a call shorter, fewer rules hardly.",
            properties: [
                "scene": scene,
                "rules": [
                    "type": "array", "items": ["type": "string"],
                    "description": "The rules to judge by (schema, budget and layers always run): pure, G1, F1, A1 to A5, R1, R-strip, moments; an empty list runs schema, budget and layers alone; by default every one, and a note names those passed over",
                ] as [String: Any],
                "forms": string("strip, screen or all: the forms baked and judged; by default all the theme declares, and a note names those passed over"),
                "densities": string("all, or densities split by commas like 1,1.5: the densities judged, 1 always among them; by default every one the theme lists"),
                "view": string("terminal: the drawn rules judged in a terminal's window with its text, R1 and R-strip among them; by default the strip is judged in the panel and the screen form as the background, neither with text, and R1 and R-strip are passed over"),
                "values": valuesObject, "fresh": fresh,
            ],
            required: ["scene"]),
        Tool(
            name: "events",
            description: "A glyph theme's own timed events (g.event) over hours hours from at, in one form: each with its Stockholm clock time and the scene second it comes at, as JSON. It draws no picture.",
            properties: [
                "scene": scene,
                "at": string("The Stockholm time the span starts at, like 2026-10-26T13:00; by default the studio's day, as `cozydev-theme events` takes it without --at"),
                "hours": number("How many hours the span lasts, more than 0 and at most 336; 24 by default"),
                "form": string("strip or screen: the form whose events are listed; by default the theme's first"),
                "values": valuesObject,
            ],
            required: ["scene"]),
        Tool(
            name: "state",
            description: "The remote's word state sent to a cozydev started with COZYDEV_DEV=1, and its line returned: ok and its state as JSON, or error and why.",
            properties: ["app": string("The app started with `cozydev-theme app start --app <name>`; by default the one the environment names")],
            required: []),
    ]

    /// A tool's arguments, read by their types; a name the tool does not take is refused.
    struct Arguments {
        var values: [String: Any]
        var tool: String

        init(_ values: [String: Any], tool: String) throws {
            self.values = values
            self.tool = tool
            let known = MCPServer.tools.first { $0.name == tool }.map { Set($0.properties.keys) } ?? []
            if let stray = values.keys.sorted().first(where: { !known.contains($0) }) {
                throw StudioError(
                    "\(tool) takes \(known.sorted().joined(separator: ", ")), not \(Printable.quoted(stray))")
            }
        }

        func string(_ key: String) throws -> String? {
            guard let value = values[key], !(value is NSNull) else { return nil }
            guard let text = value as? String else { throw StudioError("\(tool): \(key) is a string") }
            return text
        }

        func required(_ key: String) throws -> String {
            guard let text = try string(key) else { throw StudioError("\(tool): \(key) is missing") }
            return text
        }

        func number(_ key: String) throws -> Double? {
            guard let value = values[key], !(value is NSNull) else { return nil }
            guard let number = value as? NSNumber, !MCPServer.isBool(number), number.doubleValue.isFinite else {
                throw StudioError("\(tool): \(key) is a number")
            }
            return number.doubleValue
        }

        func integer(_ key: String) throws -> Int? {
            guard let value = try number(key) else { return nil }
            guard value == value.rounded(), abs(value) < 1e9 else { throw StudioError("\(tool): \(key) is a whole number") }
            return Int(value)
        }

        func flag(_ key: String) throws -> Bool {
            guard let value = values[key], !(value is NSNull) else { return false }
            guard let number = value as? NSNumber, MCPServer.isBool(number) else {
                throw StudioError("\(tool): \(key) is true or false")
            }
            return number.boolValue
        }

        /// An object of numbers, strings and booleans as the raw text each is (`ThemeValue.raw`), by name.
        func valueMap(_ key: String) throws -> [String: String] {
            guard let value = values[key], !(value is NSNull) else { return [:] }
            guard let object = value as? [String: Any] else { throw StudioError("\(tool): \(key) is an object of values") }
            var raw: [String: String] = [:]
            for (name, member) in object {
                if let text = member as? String {
                    raw[name] = ThemeValue.text(text).raw
                } else if let number = member as? NSNumber, MCPServer.isBool(number) {
                    raw[name] = ThemeValue.flag(number.boolValue).raw
                } else if let number = member as? NSNumber, number.doubleValue.isFinite {
                    raw[name] = ThemeValue.number(number.doubleValue).raw
                } else {
                    throw StudioError("\(tool): \(key) holds \(ThemeValue.printed(name)), which is no number, string or boolean")
                }
            }
            return raw
        }

        func numbers(_ key: String) throws -> [Double] {
            guard let value = values[key], !(value is NSNull) else { return [] }
            let list = value as? [Any] ?? []
            let numbers = list.compactMap { $0 as? NSNumber }.filter { !MCPServer.isBool($0) && $0.doubleValue.isFinite }
            guard value is [Any], numbers.count == list.count
            else { throw StudioError("\(tool): \(key) is a list of numbers") }
            return numbers.map(\.doubleValue)
        }

        func strings(_ key: String) throws -> [String] {
            guard let value = values[key], !(value is NSNull) else { return [] }
            guard let list = value as? [String] else { throw StudioError("\(tool): \(key) is a list of strings") }
            return list
        }
    }

    /// The tool called, its output as a result.
    func call(_ name: String, _ arguments: Arguments) throws -> [String: Any] {
        switch name {
        case "state":
            let reply: String
            do {
                let app = try arguments.string("app")
                reply = try RemoteClient.send("state", to: try Studio.remoteTarget(app: app, environment: environment, root: apps).socket)
            } catch {
                throw StudioError("state: \(error)")
            }
            return ["content": [Self.text(reply)], "isError": !reply.hasPrefix("ok")]
        case "look", "clip", "measure", "diff", "stage", "what", "jobs", "check", "events":
            // The types and every path against the root are checked before anything runs. What a value means (a
            // zoom, a region, a size) is the command's to judge: the checkout's engine may read a form this build
            // does not, and its refusal comes back with its reason.
            var scenes: [URL]
            switch name {
            case "diff": scenes = [try path(arguments.required("a"), "a"), try path(arguments.required("b"), "b")]
            case "stage": scenes = [try path(arguments.required("theme"), "theme")]
            default: scenes = [try path(arguments.required("scene"), "scene")]
            }
            if !["stage", "jobs", "check", "events"].contains(name) { _ = try arguments.required("moment") }
            let jobsFile = name == "jobs" ? try path(arguments.required("jobs"), "jobs") : nil
            // A glyph layer's pixels may be drawn; format 1's man, items and carried are text alone.
            let pixels = try name == "what" && arguments.string("pixels")?.hasPrefix("layer:") == true
            let pictureKind = pixels
                ? "whole" : ["look": "whole", "jobs": "whole", "clip": "sheet", "diff": "pair", "what": "outline", "stage": "outline"][name]
            var out: URL?, made = false
            // what draws only for a row, or for a layer's pixels too large for a grid; stage only with shots.
            let draws = try name == "what"
                ? arguments.string("row") != nil || pixels : name == "stage" ? !arguments.numbers("shots").isEmpty : true
            if pictureKind != nil, draws { (out, made) = try folder(arguments, name) }
            // A moments file is held to the root as a scene is.
            let moments = try ["look", "clip", "diff", "what", "jobs"].contains(name) ? arguments.string("moments").map { try path($0, "moments") } : nil
            // The checkout of the scene after, for a diff: the one whose engine the change is in.
            let program = try Self.drawer(holding: scenes[scenes.count - 1], root: root, home: home)
            let runFlags = try Self.takesRunFlags(holding: scenes[scenes.count - 1], root: root, home: home)
            let line = try Self.commandLine(
                name, arguments, scenes: scenes, out: out, moments: moments, jobs: jobsFile, runFlags: runFlags)
            let run = try Self.run(program, line, in: root)
            return answer(run, out: made ? out : nil, pictureKind: pictureKind, into: out, tool: name)
        default:
            throw StudioError("no tool called \(Printable.quoted(name))")
        }
    }

    /// The most bytes of JSON an answer carries in the conversation.
    static let mostAnswerBytes = 32 * 1024

    /// What the text around the JSON (the origin's line, the folder's, the exit, the digest's own) may take of the
    /// limit, so that a whole answer's text stays within it.
    static let aroundTheAnswer = 1024

    /// The arrays an answer keeps whole however long: what a reader asks the tool for.
    static let whole: Set<String> = ["findings", "notes", "pictures", "expectations"]

    /// An answer over the limit: its whole JSON written to `<folder>/answer.json`, and what is said instead: the
    /// file's path, and the JSON with every array of more than `kept` elements cut to its first `kept` and a count,
    /// but for the arrays under `whole` keys, which stay. A digest still over the limit is cut at the limit with a
    /// last line saying so. An answer within the limit is returned as it is, and nothing is written.
    static func digest(json: String, into folder: URL, kept: Int = 4) throws -> String {
        guard json.utf8.count > mostAnswerBytes else { return json }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("answer.json")
        try Data(json.utf8).write(to: file, options: .atomic)
        let head = "answer: \(json.utf8.count) bytes, over \(mostAnswerBytes): all of it is in \(file.path); "
            + "here every list of more than \(kept) is cut to its first \(kept) and a count, but the findings, notes, "
            + "pictures and expectations"
        guard let value = try? JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed]) else {
            return cut(head + "\n" + json, saying: file.path)
        }
        func shorten(_ value: Any, key: String?) -> Any {
            if let list = value as? [Any] {
                if let key, whole.contains(key) { return list }
                let first = list.prefix(kept).map { shorten($0, key: nil) }
                return list.count > kept ? first + ["… and \(list.count - kept) more"] : first
            }
            if let object = value as? [String: Any] {
                return object.reduce(into: [String: Any]()) { $0[$1.key] = shorten($1.value, key: $1.key) }
            }
            return value
        }
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .fragmentsAllowed]
        let data = (try? JSONSerialization.data(withJSONObject: shorten(value, key: nil), options: options)) ?? Data(json.utf8)
        return cut(head + "\n" + String(decoding: data, as: UTF8.self), saying: file.path)
    }

    /// The text cut at what an answer may take, whole lines and a last one saying so; as it is when it fits.
    static func cut(_ text: String, saying path: String) -> String {
        let room = mostAnswerBytes - aroundTheAnswer
        guard text.utf8.count > room else { return text }
        var kept = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard kept.utf8.count + line.utf8.count + 1 <= room - 200 else { break }
            kept += line + "\n"
        }
        return kept + "… cut at the limit; the whole is in \(path)"
    }

    /// A command's answer as a result: the origin's line, the folder the server made and the exit when not 0 as lines
    /// before the JSON, then the picture at `picture` when it fits. A JSON over `mostAnswerBytes` is a file in `into`
    /// (a fresh folder when none is given) and its start (`digest`).
    func result(
        json: String, exit: Int32, out: URL?, picture: String?, origin: String? = nil, into: URL? = nil, tool: String = "answer"
    ) -> [String: Any] {
        var lines: [String] = origin.map { [$0] } ?? []
        if let out { lines.append("out: \(out.path)") }
        if exit != 0 { lines.append("exit: \(exit)") }
        var said = json
        if json.utf8.count > Self.mostAnswerBytes {
            do {
                said = try Self.digest(json: json, into: try into ?? out ?? Self.freshFolder(tool))
            } catch {
                said = "the answer was over \(Self.mostAnswerBytes) bytes and could not be written to a file: \(error.localizedDescription)"
            }
        }
        var content: [[String: Any]] = [Self.text((lines + [said]).joined(separator: "\n"))]
        if let picture, let data = FileManager.default.contents(atPath: picture), Self.fits(data) {
            content.append(["type": "image", "data": data.base64EncodedString(), "mimeType": "image/png"])
        }
        return ["content": content, "isError": false]
    }

    /// A PNG whose header says its longest side is at most `Pictures.longestSide`.
    static func fits(_ png: Data) -> Bool {
        let bytes = [UInt8](png.prefix(24))
        guard bytes.count == 24, bytes[0..<8] == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] else { return false }
        func be(_ at: Int) -> Int { bytes[at..<(at + 4)].reduce(0) { $0 << 8 | Int($1) } }
        return max(be(16), be(20)) <= Pictures.longestSide
    }

    /// The call's `out` under the root or the temporary folders, as it was given (relative to the root, else
    /// absolute, its links not resolved: what the tool writes and says is the path the caller named), or a fresh
    /// folder in the system's temporary directory (`made`).
    func folder(_ arguments: Arguments, _ tool: String) throws -> (url: URL, made: Bool) {
        if let given = try arguments.string("out") {
            _ = try path(given, "out", temporary: true)
            return (URL(fileURLWithPath: given.hasPrefix("/") ? given : root.path + "/" + given), false)
        }
        return (try Self.freshFolder(tool), true)
    }

    /// A new folder under the system's temporary directory for what a call writes when it names none.
    static func freshFolder(_ tool: String) throws -> URL {
        let fresh = FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-theme-mcp")
            .appendingPathComponent("\(tool)-\(UUID().uuidString.prefix(8).lowercased())")
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        return fresh
    }

    /// The system's temporary folders with their links resolved, where an `out` may also lie.
    static let temporaryFolders: [String] = {
        let folders = [FileManager.default.temporaryDirectory.path, "/tmp", "/private/tmp"].compactMap { real($0) }
        return Array(Set(folders.map { $0.hasSuffix("/") && $0.count > 1 ? String($0.dropLast()) : $0 })).sorted()
    }()

    /// A path from a call, relative to the root or absolute, with its links and `..` resolved: the longest part of
    /// it that exists by `realpath`, and the rest, which may hold no `.` or `..`. Refused when it is not the root or
    /// under it, or with `temporary` under one of the system's temporary folders.
    func path(_ given: String, _ key: String, temporary: Bool = false) throws -> URL {
        let refusal = StudioError(
            "\(key): \(Printable.quoted(given)) is outside \(root.path)"
                + (temporary ? " and the temporary folders" : "") + ", the folders the server reads and writes under")
        guard !given.isEmpty, !given.contains("\0") else { throw refusal }
        var components = (given.hasPrefix("/") ? given : root.path + "/" + given).split(separator: "/").map(String.init)
        var rest: [String] = []
        var existing: String?
        while existing == nil {
            existing = Self.real("/" + components.joined(separator: "/"))
            if existing == nil {
                guard let last = components.popLast() else { break }
                rest.insert(last, at: 0)
            }
        }
        guard let existing, !rest.contains(where: { $0 == "." || $0 == ".." }) else { throw refusal }
        let resolved = ([existing == "/" ? "" : existing] + rest).joined(separator: "/")
        let allowed = [root.path] + (temporary ? Self.temporaryFolders : [])
        guard allowed.contains(where: { resolved == $0 || resolved.hasPrefix($0 + "/") }) else { throw refusal }
        return URL(fileURLWithPath: resolved)
    }

    /// The path with every link and `..` resolved, or nil when it does not exist.
    static func real(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    // MARK: JSON-RPC

    static func isBool(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    static func text(_ text: String) -> [String: Any] { ["type": "text", "text": text] }

    /// An error as its message, a bake's as the bake says it.
    static func message(_ error: Error) -> String {
        if let error = error as? BakeError { return Bake.messages(for: error, budget: JSBudget()).joined(separator: "\n") }
        return "\(error)"
    }

    static func success(_ id: Any, _ result: [String: Any]) -> String {
        line(["jsonrpc": "2.0", "id": id, "result": result])
    }

    static func error(_ id: Any, _ code: Int, _ message: String) -> String {
        line(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
    }

    /// A message on one line: JSON escapes the newlines inside strings, and it is written without layout.
    static func line(_ message: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys, .withoutEscapingSlashes])
        else { return #"{"error":{"code":-32603,"message":"Internal error: the response is not JSON"},"id":null,"jsonrpc":"2.0"}"# }
        return String(decoding: data, as: UTF8.self)
    }
}
