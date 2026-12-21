import CozyCore
import Foundation
import ThemeKit

// cozydev-theme: the theme tools. `bake <folder>` turns a theme's JavaScript into its scene file; `shot`
// draws one moment of a scene to a PNG and `sheet` draws the contact sheet into a folder, each from a scene
// file or from a theme folder, which they bake first; `check` runs the rules a theme passes before review,
// one line a finding or "clean"; `reference` judges a theme's reference frames against fresh renders, or records
// them (ruling R42); `cost` runs a scene live and says what each layer costs the GPU and what the guard would do;
// `compare` sets Lighthouse beside solar-clawd's fyr at one moment, in detail (CompareOptions.usage); `man` bakes the man's and
// the klump's shapes into the sheets the app reads (by default Sources/CozyCore/Resources/Man); `watch`
// bakes a theme folder again on every save, and `remote` drives the scene of a cozydev started with COZYDEV_DEV=1
// (watchUsage, remoteUsage). Exits 0 when the command did its work, 1 when it found errors (for check, any fail;
// for reference, a moment that drifted or has no reference) and 2 for a
// usage mistake. For cost, in this order: 2 before any run for a usage mistake or an --against baseline measured at
// another size; then, after the report is printed, 1 when the guard would move (CostReport.guardHolds: at full
// screen, from 2 pt to a still image; otherwise off the run's own grid) or the run is above 1.25 × its baseline,
// and 0 otherwise. The strict budget (every frame ≤ 2 ms) is a printed line only.
//
// `bake <folder> --seconds <s>` sets the bake's wall-clock limit, which is otherwise the budget's 30 s.
// It is left out of the usage on purpose: the tests use it to keep a stuck bake short.
//
// `page <spec.json>` makes a page of variants by moments and opens it in the browser; `review <theme>`
// makes a packet of a theme's moments for a reviewer agent. `stage <theme> <moment>` plays a moment against a cozydev
// started with COZYDEV_DEV=1, through the remote's socket, and judges it on the app's state; `moment save <theme>
// <name>` writes what that app shows into the theme's moments.json, a recipe for the tool only. `mcp` serves look, clip,
// measure, diff, stage and state to an agent over MCP on stdio (MCPServer), as the project's .mcp.json starts it.
//
// `harden <scene file>…` is the long run of the scene driver (HardenRun): each scene's hostile cases run in a chain of
// children of this same tool, `harden --child`, which is left out of the usage as the parent's own protocol. It is the
// project's tool for the reader, not a step of making a theme.
//
// `eyechart <scene file> --out <folder>` writes the planted faults as blind packets of pictures. It is left out of the
// usage on purpose too: it is the build's own tool, for trying fresh eyes on the pictures.
//
// `studio-folder <folder>` prepares <folder> as a work folder from the tool's own bundle (StudioFolder.prepare, the
// same the app's Make Your Own Theme… calls) and prints the outcome: made, renewed or current. From a checkout it is
// refused, since it needs a bundle. It is left out of the usage because a person never needs it: the app makes
// ~/cozydev-themes itself, and smoke and the rehearsal make a folder of their own with it.
//
// A glyph theme folder (a manifest whose kind is "glyphs") is taken by bake, shot, look, clip, check, export, moments,
// stage and app start; given to any other command, it is refused with exit 2 before anything is read
// (`GlyphStudio.refusal`).

let watchUsage = """
    usage: cozydev-theme watch <folder>
      Bakes the theme folder now and again on every save, once the folder has been quiet for 0.3 s. A bake that
      fails prints its errors and writes nothing, so <folder>/<name>.scene.json stays the last good doc. A cozydev
      started with COZYDEV_DEV=1 and COZYDEV_THEME=<folder>/<name>.scene.json reloads its scene in place within
      about a second of each good bake, its terminals untouched; started before the first bake, or on a doc that
      does not read, it shows plain ink until the first good one (start watch first all the same). Runs until
      stopped (Ctrl-C), or until a bake runs past its time limit, when it exits 1 and is started again.
    """

let remoteUsage = """
    usage: cozydev-theme remote [--app <name>] <command>
      With --app, the app started by `app start --app <name>`.
      Drives the scene of every window of a cozydev started with COZYDEV_DEV=1, through the socket remote.sock in its
      state folder (COZYDEV_STATE_DIR, or ~/Library/Application Support/cozydev). Each command overrides what the
      world feed or the signals give until reset, and the app replies with one line: ok and what it did, or error and
      why. Exits 0 for ok, 1 for an error or no cozydev listening, 2 for a command it does not know.
    \(RemoteCommand.usage.split(separator: "\n").map { "  " + $0 }.joined(separator: "\n"))
    """

/// The command the run is for (its first word), and whether it was asked for JSON: set once before the command's own
/// parsing starts, so a refusal of the parsing is JSON too.
var currentCommand: String?
var refusalsAreJSON = false

/// The commands that take --json; a run of one with it writes its refusal as JSON on stdout too.
let commandsWithJSON: Set<String> = [
    "values", "value", "app", "check", "cost", "moments", "events", "measure", "look", "clip", "jobs", "diff", "what", "pixels", "page",
    "review", "stage", "frames", "moment", "eyechart", "harden", "export", "share", "receive",
]

/// A refusal: the message on stderr, first, then for exit 2 the command's own usage (`Usage.of`; the whole when the
/// run has no command; none for a `command` of "", where the message carries its own), and when the run was asked for JSON, `Usage.refusal` alone on
/// stdout, with the error and the same exit.
func fail(_ message: String, code: Int32, command: String? = nil, json: Bool? = nil) -> Never {
    var shown = message
    // `Usage.of` gives the whole usage for a name it has not, as for no command.
    let named = command ?? currentCommand
    if code == 2, named != "" { shown += "\n" + Usage.of(named ?? "") }
    progressFailed()
    FileHandle.standardError.write(Data((shown + "\n").utf8))
    if json ?? refusalsAreJSON { print(Usage.refusal(message, exit: code)) }
    exit(code)
}

/// A first argument that is missing or is a flag where a name belongs.
func failMissing() -> Never {
    fail("\(currentCommand ?? "cozydev-theme"): an argument is missing or misplaced", code: 2)
}

/// A bake that failed, said as the bake says it, and the exit. On a run past its time the run's thread may still
/// be inside a built-in that never polls; exiting ends it.
func failBake(_ error: Error, budget: JSBudget) -> Never {
    if error is GlyphRunCache.Busy { failRun(error, currentCommand ?? "bake") }
    fail(Bake.messages(for: error, budget: budget).joined(separator: "\n"), code: 1)
}

/// The budget a bake of `path` runs under: a glyph theme folder's own, else a scene's.
func bakeBudget(_ path: String) -> JSBudget {
    GlyphBake.isGlyphs(folder: URL(fileURLWithPath: path)) ? .glyphs : JSBudget()
}

/// The checkout a command that needs cozydev's repository works in; the bundle's tool, which has none, refuses the
/// command with exit 1.
func repositoryOrFail(_ command: String) -> URL {
    do { return try ToolHome.current.checkout(for: command) } catch { fail("\(error)", code: 1) }
}

// --fresh and --no-wait, which every command that may bake a glyph theme takes (and measure and diff, which ignore
// them), are read here wherever they stand, and the command's own parsing never sees them.
let given = Array(CommandLine.arguments.dropFirst())
let takesRunFlags = given.first.map(runCacheFlagCommands.contains) ?? false
if takesRunFlags {
    runCacheFresh = given.contains("--fresh")
    runCacheNoWait = given.contains("--no-wait")
}
let arguments = takesRunFlags ? given.filter { $0 != "--fresh" && $0 != "--no-wait" } : given
guard let command = arguments.first else { fail("cozydev-theme: no command given", code: 2) }
currentCommand = command
refusalsAreJSON = commandsWithJSON.contains(command) && arguments.contains("--json")

// The bundle's tool draws with the engine the app was built with; inside cozydev's repository the repository's own
// tool is the one to run, whatever the command.
if let refusal = ToolHome.current.refusalInRepository(workingDirectory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)) {
    fail(refusal, code: 1)
}

// A command with no way for a glyph theme yet says so before it reads anything (`GlyphStudio.refusal`).
if let refusal = GlyphStudio.refusal(command: command, arguments: Array(arguments.dropFirst())) {
    fail(refusal, code: 2, command: "")
}

switch command {
case "help":
    // `help <command>` is that command's lines; `help` alone is every command's.
    switch arguments.count {
    case 1: print(Usage.all)
    case 2 where Usage.commands.contains { $0.name == arguments[1] }: print(Usage.of(arguments[1]))
    default: fail("help: no command called \(Printable.name(arguments.dropFirst().joined(separator: " ")))", code: 2, command: "help")
    }
case "bake":
    withRunCache {
        var rest = Array(arguments.dropFirst())
        guard let folderName = rest.first, !folderName.hasPrefix("--") else { failMissing() }
        rest.removeFirst()
        // A glyph theme bakes under its own budget, which --seconds changes as it changes a scene's.
        var budget = bakeBudget(folderName)
        var values: [String: String] = [:]
        var out: URL?
        var densities: [Double]?
        var forms: [GlyphForm]?, formsGiven = false
        while !rest.isEmpty {
            let flag = rest.removeFirst()
            guard let argument = rest.first else { fail("bake: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            switch flag {
            case "--seconds":
                guard let seconds = Double(argument), seconds.isFinite, seconds > 0 else {
                    fail("bake: --seconds takes a number of seconds above 0", code: 2)
                }
                budget.seconds = seconds
            case "--value":
                do {
                    let (name, raw) = try ThemeValue.parse(argument)
                    guard values[name] == nil else { fail("bake: --value \(name) is given twice", code: 2) }
                    values[name] = raw
                } catch let error as ThemeValueError {
                    fail("bake: --value: \(error)", code: 2)
                } catch {
                    fail("bake: --value: \(error)", code: 2)
                }
            case "--out":
                out = URL(fileURLWithPath: argument)
            case "--densities":
                do {
                    densities = try GlyphBake.densities(argument)
                } catch {
                    fail("bake: --densities is all or a list of densities split by commas, like 1,1.5", code: 2)
                }
            case "--forms":
                do {
                    forms = try GlyphBake.forms(argument)
                    formsGiven = true
                } catch {
                    fail("bake: --forms is strip, screen or all", code: 2)
                }
            default:
                failMissing()
            }
        }
        let folder = URL(fileURLWithPath: folderName)
        if densities != nil, !GlyphBake.isGlyphs(folder: folder) {
            fail("bake: --densities is for a glyph theme", code: 2)
        }
        if formsGiven, !GlyphBake.isGlyphs(folder: folder) {
            fail("bake: --forms is for a glyph theme", code: 2)
        }
        do {
            let command = progressCommand("bake", forms: forms, densities: densities)
            let report = try withProgress(folder: folder, command: command) {
                Result {
                    try Bake.bake(folder: folder, budget: budget, values: values, out: out, densities: densities, forms: forms)
                }
            }.get()
            progressDone()
            print("bake: wrote \(report.outputPath)")
            if report.listed.count > 1 {
                print("bake: densities \(report.densities.map(GlyphFile.word).joined(separator: ", ")) of "
                    + report.listed.map(GlyphFile.word).joined(separator: ", "))
            }
            if let nearest = RunCacheLine.nearest(report.runs) {
                // A glyph bake's runs each have a budget of their own, scaled for their density and form: the run
                // nearest its own is said, then what the runs did.
                print("bake: \(report.bytes) bytes, \(RunCacheLine.budget(nearest)), heap peak \(report.heapPeak) of \(budget.heapBytes) bytes")
                print("bake: " + RunCacheLine.runs(report.runs, seconds: Date().timeIntervalSince(runsBegan)))
            } else {
                print("bake: \(report.bytes) bytes, \(report.ticks) of \(budget.interruptTicks) ticks, heap peak \(report.heapPeak) of \(budget.heapBytes) bytes")
            }
            if let caps = CapUses.line(report.caps) { print("bake: \(caps)") }
        } catch {
            failBake(error, budget: budget)
        }
    }
case "shot", "sheet":
    withRunCache {
        // The scene, then --out and its value anywhere among the shot's own flags.
        var rest = Array(arguments.dropFirst())
        guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
        rest.removeFirst()
        guard let at = rest.firstIndex(of: "--out"), at + 1 < rest.count else {
            fail("\(command): --out is missing", code: 2)
        }
        let out = URL(fileURLWithPath: rest[at + 1])
        rest.removeSubrange(at...(at + 1))
        do {
            if command == "shot" {
                // A glyph theme's shot takes --signals-at, the second its signals arrive, beside the shot's flags.
                // A glyph theme is its folder, or a file it was baked to, told by the file's first bytes; any other
                // .scene.bin is a scene's as before.
                let glyphFile = !GlyphBake.isGlyphs(folder: URL(fileURLWithPath: scene))
                    && GlyphShot.isGlyphFile(URL(fileURLWithPath: scene))
                let glyphs = glyphFile || GlyphBake.isGlyphs(folder: URL(fileURLWithPath: scene))
                var signalsAt = 0.0
                if glyphs, let at = rest.firstIndex(of: "--signals-at") {
                    guard at + 1 < rest.count, let value = Double(rest[at + 1]), value.isFinite, value >= 0 else {
                        fail("shot: --signals-at takes seconds from 0", code: 2)
                    }
                    signalsAt = value
                    rest.removeSubrange(at...(at + 1))
                }
                // A glyph theme's shot takes its values, and a film: one PNG a tick into the folder --out names.
                var values: [String: String] = [:]
                while let at = rest.firstIndex(of: "--value") {
                    guard glyphs else { fail("shot: --value is a glyph theme's; bake a scene's folder with it first", code: 2) }
                    guard !glyphFile else { fail("shot: --value is baked into a file; bake its folder with the value", code: 2) }
                    guard at + 1 < rest.count, !rest[at + 1].hasPrefix("--") else { fail("shot: --value takes a value", code: 2) }
                    addValue(rest[at + 1], to: &values, "--value", "shot")
                    rest.removeSubrange(at...(at + 1))
                }
                let film = try GlyphFilm.take(from: &rest)
                if !glyphs, film != nil { fail("shot: --film is a glyph theme's", code: 2) }
                let options = try ShotOptions.parse(rest)
                // A scene is drawn as a Retina screen shows it: only a glyph theme's shot takes another screen.
                if !glyphs, rest.contains("--pixels") { fail("shot: --pixels is a glyph theme's; a scene is shot at 2", code: 2) }
                if !glyphs, rest.contains("--form") { fail("shot: --form is a glyph theme's; a scene has no forms", code: 2) }
                if !glyphs, rest.contains("--lapse") { fail("shot: --lapse is a glyph theme's; a scene has the remote's speed", code: 2) }
                if let film {
                    // One bake for the whole film, said once with how the window is drawn.
                    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
                    if glyphFile {
                        // A baked file is read, not baked: its frames are drawn from the forms and densities it holds.
                        let filmed = try GlyphShot.film(
                            file: URL(fileURLWithPath: scene), options: options, signalsAt: signalsAt, film: film
                        ) { tick, png in try png.write(to: out.appendingPathComponent("tick-\(tick).png"), options: .atomic) }
                        let frames = "\(filmed.frames) frame\(filmed.frames == 1 ? "" : "s")"
                        print("shot: wrote \(frames) in \(out.path) (\(filmed.said); read from the file)")
                        exit(0)
                    }
                    let filmed = try GlyphShot.film(
                        folder: URL(fileURLWithPath: scene), options: options, signalsAt: signalsAt, film: film, values: values
                    ) { tick, png in try png.write(to: out.appendingPathComponent("tick-\(tick).png"), options: .atomic) }
                    let frames = "\(filmed.frames) frame\(filmed.frames == 1 ? "" : "s")"
                    let bakes = "\(filmed.bakes) bake\(filmed.bakes == 1 ? "" : "s")"
                    print("shot: wrote \(frames) in \(out.path) (\(filmed.said); \(bakes))")
                    if let runs = runsLine() { print("shot: " + runs) }
                    exit(0)
                }
                // A glyph theme's shot says how its window is drawn: its scale, its density and its text's edge.
                let (png, said) = glyphFile
                    ? try GlyphShot.png(file: URL(fileURLWithPath: scene), options: options, signalsAt: signalsAt)
                    : glyphs
                    ? try GlyphShot.png(
                        folder: URL(fileURLWithPath: scene), options: options, signalsAt: signalsAt, values: values)
                    : (try Shot.png(scene: URL(fileURLWithPath: scene), options: options), nil)
                // An atomic write makes no folder, so the one the picture lies in is made first.
                try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
                try png.write(to: out, options: .atomic)
                print("shot: wrote \(out.path)" + (said.map { " (\($0))" } ?? ""))
                if let runs = runsLine() { print("shot: " + runs) }
            } else {
                guard rest.isEmpty else { fail("sheet: takes only --out, not \(rest.joined(separator: " "))", code: 2) }
                let names = try ContactSheet.make(scene: URL(fileURLWithPath: scene), into: out)
                print("sheet: wrote \(names.count) frames and contact.png in \(out.path)")
            }
        } catch let error as ShotOptionsError {
            fail("\(command): \(error.message)", code: 2)
        } catch let error as BakeError {
            failBake(error, budget: bakeBudget(scene))
        } catch {
            failRun(error, command)
        }
    }
case "check":
    withRunCache {
        // The origin's line (whose engine checked, and what the bake did), one line a finding, then "clean" when none is
        // a fail or a warn: the notes are told either way. With --out, the same lines are written to the file too. With
        // --json, one object instead: the origin, and the findings each with its rule, severity and detail.
        var rest = Array(arguments.dropFirst())
        guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
        rest.removeFirst()
        var only: [String]?, rules: [String]?, out: URL?, moments: URL?, json = false
        var values: [String: String] = [:]
        var densities: [Double]?, densitiesGiven = false
        var forms: [GlyphForm]?, formsGiven = false
        var view = GlyphCheck.CheckView.shown, viewGiven = false
        while !rest.isEmpty {
            let flag = rest.removeFirst()
            if flag == "--json" {
                json = true
                continue
            }
            guard let value = rest.first, !value.hasPrefix("--") else { fail("check: \(flag) takes a value", code: 2) }
            rest.removeFirst()
            switch flag {
            case "--rules":
                guard rules == nil else { fail("check: --rules is given twice; name them as a,b", code: 2) }
                // An empty list is schema, budget and layers alone, as the MCP gives an empty list of rules.
                if value.isEmpty {
                    rules = []
                    continue
                }
                let names = value.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
                guard !names.contains(where: \.isEmpty) else { fail("check: --rules takes rules as a,b, not \(value)", code: 2) }
                rules = names
            case "--moment":
                guard only == nil else { fail("check: --moment is given twice; name them as a,b", code: 2) }
                let names = value.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
                guard !names.contains(where: \.isEmpty) else { fail("check: --moment takes names as a,b, not \(value)", code: 2) }
                only = names
            case "--moments": moments = URL(fileURLWithPath: value)
            case "--value": addValue(value, to: &values, flag, "check")
            case "--out": out = URL(fileURLWithPath: value)
            case "--densities":
                do {
                    densities = try GlyphBake.densities(value)
                    densitiesGiven = true
                } catch {
                    fail("check: --densities is all or a list of densities split by commas, like 1,1.5", code: 2)
                }
            case "--forms":
                do {
                    forms = try GlyphBake.forms(value)
                    formsGiven = true
                } catch {
                    fail("check: --forms is strip, screen or all", code: 2)
                }
            case "--view":
                // Where the theme is shown (the panel and the background) unless the terminal is asked for.
                guard value == GlyphCheck.CheckView.terminal.rawValue else {
                    fail("check: --view: \(value) is not terminal; without it check judges the panel and the background", code: 2)
                }
                (view, viewGiven) = (.terminal, true)
            default: fail("check: takes --moment, --moments, --rules, --value, --densities, --forms, --view, --out and --json, not \(flag)", code: 2)
            }
        }
        // A glyph theme's rules are GlyphCheck's: --rules names which run (schema, budget and layers always), and --moment and
        // --moments choose which of its moments the `moments` rule runs.
        let glyphs = GlyphBake.isGlyphs(folder: URL(fileURLWithPath: scene))
        if densitiesGiven, !glyphs { fail("check: --densities is for a glyph theme", code: 2) }
        if formsGiven, !glyphs { fail("check: --forms is for a glyph theme", code: 2) }
        if viewGiven, !glyphs { fail("check: --view is for a glyph theme", code: 2) }
        if rules != nil, !glyphs { fail("check: --rules is for a glyph theme", code: 2) }
        do {
            var origin: Origin?
            let findings = glyphs
                ? try withProgress(
                    // A check of some rules makes other runs than a whole one (pure's ticks are runs of their own), so
                    // its count is remembered apart.
                    folder: URL(fileURLWithPath: scene),
                    command: progressCommand("check", forms: forms, densities: densities)
                        + (rules.map { " --rules " + $0.joined(separator: ",") } ?? "")
                ) {
                    Result {
                        try GlyphCheck.run(
                            folder: URL(fileURLWithPath: scene), only: rules, densities: densities, forms: forms,
                            values: values, moments: moments, momentNames: only, view: view)
                    }
                }.get()
                : try Check.run(scene: URL(fileURLWithPath: scene), only: only, values: values, moments: moments, origin: &origin)
            // The check's bakes ended well, whatever it found.
            progressDone()
            // A glyph theme's check names no scene file; its origin says whose engine checked and what its runs did.
            if glyphs, let runs = runsLine() {
                origin = Origin(scenes: [])
                origin?.glyph = runs
            }
            let printout: String
            if json {
                // The origin always, as every answer an MCP call reads has one: a check that made no glyph run says whose
                // engine checked all the same.
                printout = try Check.json(findings, origin: origin ?? Origin(scenes: [])) + "\n"
            } else {
                var lines = (origin.map { [$0.line] } ?? []) + findings.map { "\($0.severity.rawValue.uppercased()) \($0.rule): \($0.detail)" }
                if !findings.contains(where: { $0.severity != .info }) { lines.append("clean") }
                printout = lines.map { $0 + "\n" }.joined()
            }
            print(printout, terminator: "")
            if let out {
                do {
                    try Data(printout.utf8).write(to: out, options: .atomic)
                } catch {
                    fail("check: --out \(Printable.quoted(out.path)) cannot be written: \(error.localizedDescription)", code: 1)
                }
            }
            if Check.fails(findings) { exit(1) }
        } catch let error as BakeError {
            failBake(error, budget: bakeBudget(scene))
        } catch {
            failRun(error, "check")
        }
    }
case "reference":
    // The theme's reference frames (ruling R42): each moment in <folder>/reference/moments.json drawn again and
    // judged against reference/<name>.png by the perceptual measure, one line a moment; --record draws and writes
    // them instead, on purpose, after a change to the look that is meant. Exits 1 when a moment drifted or has no
    // reference.
    var rest = Array(arguments.dropFirst())
    guard let folder = rest.first, !folder.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var record = false
    var out: URL?
    while let flag = rest.first {
        if flag == "--record" {
            record = true
            rest.removeFirst()
        } else if flag == "--out", rest.count >= 2 {
            out = URL(fileURLWithPath: rest[1])
            rest.removeFirst(2)
        } else {
            fail("reference: takes --record or --out <folder>, not \(flag)", code: 2)
        }
    }
    guard !(record && out != nil) else { fail("reference: --out is for a check, not with --record", code: 2) }
    let theme = URL(fileURLWithPath: folder)
    do {
        if record {
            print(Reference.recordText(try Reference.recordChanges(theme: theme), theme: theme))
        } else {
            let results = try Reference.check(theme: theme, out: out)
            for result in results { print(result.line) }
            if results.allSatisfy(\.passes) {
                print("reference: \(results.count) moments hold")
            } else {
                if let out { print("reference: renders and heat maps of what drifted in \(out.path)") }
                exit(1)
            }
        }
    } catch {
        fail("reference: \(error)", code: 1)
    }
case "cost" where arguments.dropFirst().first == "--sitting":
    let checkout = repositoryOrFail("cost --sitting")
    // `cost --sitting <theme> --moments a,b [--against <theme>] [--runs n] [--anyway] --out <folder>`: the sitting.
    var rest = Array(arguments.dropFirst(2))
    guard let theme = rest.first, !theme.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moments: [String] = []
    var against = "Themes/lighthouse"
    var runs = CostSitting.defaultRuns
    var anyway = false
    var out: URL?
    while let flag = rest.first {
        rest.removeFirst()
        switch flag {
        case "--anyway":
            anyway = true
        case "--moments", "--against", "--runs", "--out":
            guard let value = rest.first else { fail("cost --sitting: \(flag) needs a value", code: 2) }
            rest.removeFirst()
            switch flag {
            case "--moments": moments = value.split(separator: ",").map(String.init)
            case "--against": against = value
            case "--runs":
                guard let n = Int(value) else { fail("cost --sitting: --runs takes a number", code: 2) }
                runs = n
            default: out = URL(fileURLWithPath: value)
            }
        default:
            fail("cost --sitting: takes --moments, --against, --runs, --anyway and --out, not \(flag)", code: 2)
        }
    }
    guard !moments.isEmpty, let out else { fail("cost --sitting: needs --moments <a>,<b> and --out <folder>", code: 2) }
    do {
        let quiet = Quiet.now(checkout: checkout)
        let report = try CostSitting.run(
            theme: URL(fileURLWithPath: theme), against: URL(fileURLWithPath: against), moments: moments, runs: runs,
            anyway: anyway, out: out, quiet: quiet, flags: arguments
        ) { scene, options in try Cost.measure(scene: scene, options: options, seconds: 10) }
        print("sitting: \(report.machine), \(report.power)" + (report.guiding ? ", guiding only (not quiet)" : ""))
        if !report.beside.isEmpty { print("beside: \(report.beside.joined(separator: ", "))") }
        for each in report.cases {
            print("\(each.moment): median \(String(format: "%.3f", each.median)) of "
                + each.ratios.map { String(format: "%.3f", $0) }.joined(separator: ", "))
        }
        print("sitting: wrote \(out.appendingPathComponent("sitting.json").path)")
    } catch let error as CostSittingError {
        fail("cost --sitting: \(error.message)", code: 1)
    } catch let error as ShotOptionsError {
        fail("cost --sitting: \(error.message)", code: 2)
    } catch {
        fail("cost --sitting: \(error)", code: 1)
    }
case "gates":
    // Inside the run cache, so the forms a glyph file is judged against are the bake's own run, fetched.
    withRunCache {
        let this = repositoryOrFail("gates")
        // `gates [--cases a,d0] [--file <cases.json>] [--against <checkout>] [--runs n] [--anyway] [--out <folder>]`.
        var rest = Array(arguments.dropFirst())
        var names: [String]?
        var file: URL?
        var against: URL?
        var runs = CostSitting.defaultRuns
        var anyway = false
        var out: URL?
        while let flag = rest.first {
            rest.removeFirst()
            switch flag {
            case "--anyway":
                anyway = true
            case "--cases", "--file", "--against", "--runs", "--out":
                guard let value = rest.first else { fail("gates: \(flag) needs a value", code: 2) }
                rest.removeFirst()
                switch flag {
                case "--cases": names = value.split(separator: ",").map(String.init)
                case "--file": file = URL(fileURLWithPath: value)
                case "--against": against = URL(fileURLWithPath: value, isDirectory: true).standardizedFileURL
                case "--runs":
                    guard let n = Int(value) else { fail("gates: --runs takes a number", code: 2) }
                    runs = n
                default: out = URL(fileURLWithPath: value, isDirectory: true)
                }
            default:
                fail("gates: takes --cases, --file, --against, --runs, --anyway and --out, not \(Printable.name(flag))", code: 2)
            }
        }
        let known: [GateCase]
        do { known = try AppGates.known(file: file) } catch { fail("gates: \(error)", code: 2) }
        var cases: [GateCase] = []
        for name in names ?? known.map(\.name) {
            guard let found = known.first(where: { $0.name == name }) else {
                fail("gates: no case \(Printable.name(name)); known: " + known.map { Printable.name($0.name) }.joined(separator: ", "), code: 2)
            }
            cases.append(found)
        }
        let problems = AppGates.problems(cases)
        guard problems.isEmpty else { fail("gates: nothing was run:\n" + problems.map { "  " + $0 }.joined(separator: "\n"), code: 2) }
        // A case whose scene file is missing would launch the app on plain ink and measure nothing: refused before any launch.
        let missing = AppGates.missingThemes(cases, checkout: this) + (against.map { AppGates.missingThemes(cases.filter { $0.thisOnly != true }, checkout: $0) } ?? [])
        guard missing.isEmpty else { fail("gates: nothing was run:\n" + missing.map { "  " + $0 }.joined(separator: "\n"), code: 2) }
        // A glyph file that lacks a form its source declares, or was baked from other sources, would measure another
        // theme than the folder's: refused before any launch too. The forms come from the bake's first run, which the run
        // cache holds when the folder was baked.
        func running(_ folder: URL) {
            FileHandle.standardError.write(Data("gates: running \(folder.path)'s first run to learn its forms (not in the cache)\n".utf8))
        }
        var unfit = AppGates.unfitThemes(cases, checkout: this, running: running)
        if let against {
            // The other checkout's source would run on this checkout's engine, where a change to cozy.js could refuse a
            // case for the engine and not the file: its files are judged by their map and sources alone.
            let theirs = cases.filter { $0.thisOnly != true }
            if theirs.contains(where: { $0.theme?.hasSuffix(".scene.bin") == true }) {
                print("gates: \(against.path)'s glyph files are judged by their map and sources alone, not by the forms their sources declare")
            }
            unfit += AppGates.unfitThemes(theirs, checkout: against, judgingForms: false)
        }
        guard unfit.isEmpty else { fail("gates: nothing was run:\n" + unfit.map { "  " + $0 }.joined(separator: "\n"), code: 2) }
        if let against, !FileManager.default.fileExists(atPath: against.appendingPathComponent("scripts/bundle.sh").path) {
            fail("gates: --against \(Printable.quoted(against.path)) is not a checkout of cozydev (no scripts/bundle.sh)", code: 2)
        }
        let folder = out ?? this.appendingPathComponent("build/gates").appendingPathComponent({
            let format = DateFormatter()
            format.dateFormat = "yyyy-MM-dd-HHmmss"
            return format.string(from: Date())
        }())
        let tool = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).standardizedFileURL
        do {
            // Both bundles are built first, so the build is over before the Mac is asked whether it is quiet.
            try AppGates.build([this] + (against.map { [$0] } ?? [])) { print("gates: building the bundle in \($0.path)") }
            var quiet = Quiet.now(checkout: this)
            if let against { quiet.apps += Quiet.now(checkout: against).apps }
            let report = try withProgress(folder: nil, command: "gates") {
                Result {
                    try AppGates.sitting(
                        cases: cases, this: this, against: against, runs: runs, anyway: anyway, quiet: quiet, out: folder,
                        flags: arguments, run: AppGates.runner(this: this, folder: folder, tool: tool) { print($0) })
                }
            }.get()
            progressDone()
            print(AppGates.table(report), terminator: "")
            print("gates: wrote \(folder.appendingPathComponent("gates.json").path)")
            if let stopped = report.stopped { fail("gates: stopped: \(stopped)", code: 1) }
            let lost = AppGates.unmeasured(report)
            if !lost.isEmpty { fail("gates: no undisturbed run, so no median, in " + lost.map(Printable.name).joined(separator: ", "), code: 1) }
            let unread = AppGates.unread(report)
            if !unread.isEmpty {
                fail("gates: no CPU or WindowServer reading in any undisturbed run, so no median of it, in "
                    + unread.map(Printable.name).joined(separator: ", "), code: 1)
            }
        } catch {
            fail("gates: \(error)", code: 1)
        }
    }
case "harden" where arguments.dropFirst().first == "--child":
    // `harden --child <scene file> --seed <n> --from <index> --count <n>`: one child of a long run, which writes its
    // lines on stdout for the parent (HardenChild).
    var rest = Array(arguments.dropFirst(2))
    guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var seed: UInt64 = 1, from = 0, count = 0
    while let flag = rest.first {
        rest.removeFirst()
        guard let value = rest.first else { fail("harden --child: \(flag) needs a value", code: 2) }
        rest.removeFirst()
        switch flag {
        case "--seed": guard let n = UInt64(value) else { fail("harden --child: --seed takes a whole number", code: 2) }; seed = n
        case "--from": guard let n = Int(value), n >= -1 else { fail("harden --child: --from takes an index from -1", code: 2) }; from = n
        case "--count": guard let n = Int(value), n >= 0 else { fail("harden --child: --count takes a number", code: 2) }; count = n
        default: fail("harden --child: takes --seed, --from and --count, not \(Printable.name(flag))", code: 2)
        }
    }
    do {
        try HardenChild.run(scene: URL(fileURLWithPath: scene), seed: seed, from: from, count: count, out: .standardOutput)
    } catch {
        fail("harden --child: \(error)", code: 1)
    }
case "harden":
    // `harden <scene file>… [--seed n] [--count n] [--keep <folder>] [--patience s] [--json]`: the long run of the
    // scene driver, each scene's cases in a chain of children of this tool. Exits 1 when a case was kept.
    var rest = Array(arguments.dropFirst())
    var scenes: [URL] = []
    var seed: UInt64 = 1, count = 1000, patience: TimeInterval = 30
    var keep: URL?
    var json = false
    while let word = rest.first {
        rest.removeFirst()
        guard word.hasPrefix("--") else {
            scenes.append(URL(fileURLWithPath: word))
            continue
        }
        if word == "--json" {
            json = true
            continue
        }
        guard let value = rest.first else { fail("harden: \(word) needs a value", code: 2) }
        rest.removeFirst()
        switch word {
        case "--seed": guard let n = UInt64(value) else { fail("harden: --seed takes a whole number", code: 2) }; seed = n
        case "--count": guard let n = Int(value), n >= 0 else { fail("harden: --count takes a number of cases a scene", code: 2) }; count = n
        case "--patience":
            guard let n = Double(value), n.isFinite, n > 0 else { fail("harden: --patience takes seconds above 0", code: 2) }
            patience = n
        case "--keep": keep = URL(fileURLWithPath: value, isDirectory: true)
        default: fail("harden: takes --seed, --count, --keep, --patience and --json, not \(Printable.name(word))", code: 2)
        }
    }
    guard !scenes.isEmpty else { fail("harden: no scene file given", code: 2) }
    for scene in scenes where !FileManager.default.fileExists(atPath: scene.path) {
        fail("harden: no scene file at \(Printable.quoted(scene.path))", code: 2)
    }
    let folder = keep ?? FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-harden-\(UUID().uuidString)")
    let tool = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).standardizedFileURL
    let run = HardenRun(scenes: scenes, seed: seed, count: count, keep: folder, patience: patience, batch: 200) {
        scene, seed, from, count in
        let process = Process()
        process.executableURL = tool
        process.arguments = ["harden", "--child", scene.path, "--seed", String(seed), "--from", String(from), "--count", String(count)]
        return process
    }
    do {
        let summary = try run.run()
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(summary), as: UTF8.self))
        } else {
            print(String(
                format: "harden: %d cases in %.1f s, %d taken, %d drawn, %d refused; slowest read %.4f s, slowest draw %.4f s, largest footprint after a read %d bytes",
                summary.cases, summary.seconds, summary.accepted, summary.drawn, summary.refused, summary.slowestRead,
                summary.slowestDraw, summary.largestFootprintAfterRead))
            for (name, outcome) in summary.fullest.sorted(by: { $0.key < $1.key }) {
                print(String(
                    format: "harden: %@'s fullest file %@, read in %.4f s", name,
                    outcome.accepted ? (outcome.drawn ? "taken and drawn" : "taken, not drawn") : "refused by the reader",
                    outcome.readSeconds))
            }
            for scene in scenes where summary.fullest[HardenRun.name(of: scene)] == nil {
                print("harden: \(HardenRun.name(of: scene))'s fullest file has no outcome: it felled its child")
            }
        }
        if HardenRun.clean(summary) {
            FileHandle.standardError.write(Data("harden: nothing kept\n".utf8))
        } else {
            FileHandle.standardError.write(Data("harden: kept \(summary.kept.joined(separator: ", ")) in \(folder.path)\n".utf8))
            exit(1)
        }
    } catch {
        fail("harden: \(error)", code: 1)
    }
case "sitting":
    _ = repositoryOrFail("sitting")
    // `sitting <theme> --moments a,b [--against <checkout>] [--file <cases.json>] [--runs n] --out <folder>`.
    var rest = Array(arguments.dropFirst())
    guard let theme = rest.first, !theme.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var moments: [String] = []
    var against: URL?
    var file: URL?
    var runs = CostSitting.defaultRuns
    var out: URL?
    while let flag = rest.first {
        rest.removeFirst()
        guard ["--moments", "--against", "--file", "--runs", "--out"].contains(flag) else {
            fail("sitting: takes --moments, --against, --file, --runs and --out, not \(Printable.name(flag))", code: 2)
        }
        guard let value = rest.first else { fail("sitting: \(flag) needs a value", code: 2) }
        rest.removeFirst()
        switch flag {
        case "--moments": moments = value.split(separator: ",").map(String.init)
        case "--against": against = URL(fileURLWithPath: value, isDirectory: true).standardizedFileURL
        case "--file": file = URL(fileURLWithPath: value)
        case "--runs":
            guard let n = Int(value) else { fail("sitting: --runs takes a number", code: 2) }
            runs = n
        default: out = URL(fileURLWithPath: value, isDirectory: true)
        }
    }
    guard !moments.isEmpty, let out else { fail("sitting: needs --moments <a>,<b> and --out <folder>", code: 2) }
    do {
        // The origin's line and each run's are said as they come; the lines a gate at the end.
        let output = try Sitting.run(
            theme: URL(fileURLWithPath: theme), moments: moments, against: against, file: file, runs: runs, out: out,
            flags: arguments)
        print(output.text)
        if output.exit != 0 { exit(output.exit) }
    } catch {
        fail("sitting: \(error)", code: 1)
    }
case "cost":
    // The scene, then the cost's own flags anywhere among the shot's.
    var rest = Array(arguments.dropFirst())
    guard let scene = rest.first, !scene.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var seconds = 10.0
    var json = false
    var against: URL?
    if let at = rest.firstIndex(of: "--seconds") {
        guard at + 1 < rest.count, let value = Double(rest[at + 1]), value.isFinite, value >= 1, value <= 600 else {
            fail("cost: --seconds takes seconds from 1 to 600", code: 2)
        }
        seconds = value
        rest.removeSubrange(at...(at + 1))
    }
    if let at = rest.firstIndex(of: "--against") {
        guard at + 1 < rest.count else { fail("cost: --against needs a file", code: 2) }
        against = URL(fileURLWithPath: rest[at + 1])
        rest.removeSubrange(at...(at + 1))
    }
    if let at = rest.firstIndex(of: "--json") {
        json = true
        rest.remove(at: at)
    }
    var spansOnly = false
    if let at = rest.firstIndex(of: "--spans-only") {
        spansOnly = true
        rest.remove(at: at)
    }
    do {
        if rest.contains("--pixels") { fail("cost: takes no --pixels; a run is measured as the app draws it", code: 2) }
        var options = try ShotOptions.parse(rest)
        options.spansOnly = spansOnly
        // The baseline is read and its size checked first, so a missing or mismatched one does not wait for the run.
        let baseline = try against.map { try JSONDecoder().decode(CostReport.self, from: Data(contentsOf: $0)) }
        if let baseline, let against, baseline.width != options.width || baseline.height != options.height {
            fail("cost: \(against.path) was measured at \(baseline.width) × \(baseline.height), this run would be "
                + "\(options.width) × \(options.height)", code: 2)
        }
        let report = try Cost.measure(scene: URL(fileURLWithPath: scene), options: options, seconds: seconds) {
            FileHandle.standardError.write(Data(($0 + "\n").utf8))
        }
        var notes: [String] = []
        var within = true
        if let baseline, let against {
            let comparison = Cost.compare(report, against: baseline)
            within = comparison.within
            notes.append(String(
                format: "against %@: %.2f × its %.3f ms/s, %@ %.2f", against.lastPathComponent, comparison.ratio,
                baseline.run.live.msPerSecond, comparison.within ? "within" : "above", Cost.againstLimit))
        }
        if json {
            // The report alone goes to stdout, the comparison to stderr.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
            for note in notes { FileHandle.standardError.write(Data((note + "\n").utf8)) }
        } else {
            print(report.table(notes: notes))
        }
        // The guard's judgement is the gate (ruling R28): at full screen, that 2 pt holds; otherwise, that the run's
        // own grid holds. A run that fails it or the baseline exits 1, after the report is printed.
        if !report.guardHolds {
            let what = report.coarseRun != nil || report.run.coarse ? "go on from 2 pt to a still image" : "leave 1 pt"
            FileHandle.standardError.write(Data("cost: the guard would \(what)\n".utf8))
        }
        if !report.guardHolds || !within { exit(1) }
    } catch let error as ShotOptionsError {
        fail("cost: \(error.message)", code: 2)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("cost: \(error)", code: 1)
    }
case "watch":
    if arguments.count == 2 && (arguments[1] == "--help" || arguments[1] == "-h") {
        print(watchUsage)
        exit(0)
    }
    // `--seconds <s>`, the bake's wall-clock limit, is left out of the usage as for bake: the tests keep a stuck
    // bake short with it.
    var budget = JSBudget()
    switch arguments.count {
    case 2:
        break
    case 4 where arguments[2] == "--seconds":
        guard let seconds = Double(arguments[3]), seconds.isFinite, seconds > 0 else {
            fail("watch: --seconds takes a number of seconds above 0", code: 2)
        }
        budget.seconds = seconds
    default:
        fail(watchUsage, code: 2, command: "")
    }
    guard !arguments[1].hasPrefix("--") else { fail(watchUsage, code: 2, command: "") }
    let watch = ThemeWatch(folder: URL(fileURLWithPath: arguments[1]), budget: budget)
    print("watch: \(watch.folder.path), Ctrl-C to stop")
    watch.run { outcome in
        switch outcome {
        case .baked(let report, let seconds):
            print(String(format: "watch: baked %@ (%d bytes) in %.2f s", report.outputPath, report.bytes, seconds))
            if let caps = CapUses.line(report.caps) { print("watch: \(caps)") }
        case .failed(let error):
            for line in Bake.messages(for: error, budget: budget) { print("watch: \(line)") }
            print("watch: kept the last good doc")
            fflush(stdout)
            // The run's thread may still be inside a built-in that never polls, and every stuck save would add
            // another: watch ends, which ends them, and is started again.
            if case BakeError.script(.time) = error {
                fail("watch: a bake ran past its time and may still be running; stopped. Start watch again.", code: 1)
            }
        }
        fflush(stdout)
    }
case "remote":
    var words = Array(arguments.dropFirst())
    if words.isEmpty || words == ["--help"] || words == ["-h"] {
        print(remoteUsage)
        exit(words.isEmpty ? 2 : 0)
    }
    var app: String?
    if words.first == "--app" {
        guard words.count >= 3, !words[1].hasPrefix("--") else { fail("remote: --app takes a name and then a command\n\(remoteUsage)", code: 2, command: "") }
        app = words[1]
        words.removeFirst(2)
    }
    let line = words.joined(separator: " ")
    do {
        _ = try RemoteCommand.parse(line)
    } catch let error as RemoteCommandError {
        fail("remote: \(error.message)\n\(remoteUsage)", code: 2, command: "")
    }
    let socket: String
    do { socket = try Studio.remoteTarget(app: app).socket } catch { fail("remote: \(error)", code: 2) }
    do {
        let reply = try RemoteClient.send(line, to: socket)
        print(reply)
        if !reply.hasPrefix("ok") { exit(1) }
    } catch {
        fail("remote: \(error)", code: 1)
    }
case "man":
    // The sheets the app reads lie in the checkout the tool belongs to; outside one there is no such place to name.
    let inPlace = (try? ToolHome.current.checkout(for: "man")).map { $0.appendingPathComponent("Sources/CozyCore/Resources/Man") }
        .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    var out: URL
    if let at = arguments.firstIndex(of: "--board") {
        guard arguments.count == 5, at == 1, arguments[3] == "--theme" else { failMissing() }
        do {
            try ManBoard.write(to: URL(fileURLWithPath: arguments[2]), theme: URL(fileURLWithPath: arguments[4]))
            print(URL(fileURLWithPath: arguments[2]).appendingPathComponent("index.html").path)
        } catch {
            fail("man: \(error)", code: 1)
        }
        break
    }
    switch arguments.count {
    case 1:
        // Nothing is written without a folder named: the sheets in the repository are the app's own.
        let here = inPlace.map { "\nTo bake them in place, where the app reads them: cozydev-theme man --out \($0.path)" }
        fail("man: bakes his, the klump's and the things' sheets into a folder: cozydev-theme man --out <folder>"
            + (here ?? ""), code: 2)
    case 3 where arguments[1] == "--out": out = URL(fileURLWithPath: arguments[2])
    default: failMissing()
    }
    do {
        try ManBake.write(to: out)
        for name in ManBake.fileNames { print(out.appendingPathComponent(name).path) }
    } catch {
        fail("man: \(error)", code: 1)
    }
case "compare":
    _ = repositoryOrFail("compare")
    if arguments.count == 2 && (arguments[1] == "--help" || arguments[1] == "-h") {
        print(CompareOptions.usage)
        exit(0)
    }
    let options: CompareOptions
    do {
        options = try CompareOptions.parse(Array(arguments.dropFirst()))
    } catch let error as CompareError {
        fail("compare: \(error.message)", code: 2)
    }
    do {
        try Compare.run(options)
    } catch let error as CompareError {
        fail("compare: \(error.message)", code: 1)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("compare: \(error)", code: 1)
    }
case "export":
    // The theme's .cozytheme file, and with --add the way to My Themes: the app it is opened with asks first.
    var rest = Array(arguments.dropFirst())
    guard let folder = rest.first, !folder.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var out: URL?, add = false, json = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--out":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("export: --out takes a file", code: 2) }
            rest.removeFirst()
            out = URL(fileURLWithPath: value)
        case "--add": add = true
        case "--json": json = true
        default: fail("export: takes --out, --add and --json, not \(flag)", code: 2)
        }
    }
    do {
        finish(try ThemeExport.run(folder: URL(fileURLWithPath: folder, isDirectory: true), out: out, add: add, home: ToolHome.current), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("export: \(error)", code: 1)
    }
case "share":
    // The theme in one file, after the gates, and with --open the form it is dropped into.
    var rest = Array(arguments.dropFirst())
    guard let folder = rest.first, !folder.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var out: URL?, open = false, json = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--out":
            guard let value = rest.first, !value.hasPrefix("--") else { fail("share: --out takes a file", code: 2) }
            rest.removeFirst()
            out = URL(fileURLWithPath: value)
        case "--open": open = true
        case "--json": json = true
        default: fail("share: takes --out, --open and --json, not \(Printable.name(flag))", code: 2)
        }
    }
    do {
        finish(
            try ThemeShare.run(
                folder: URL(fileURLWithPath: folder, isDirectory: true), out: out, open: open,
                home: ToolHome.current, workingDirectory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)),
            json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("share: \(error)", code: 1)
    }
case "receive":
    // A shared theme from an issue or a file, baked again under build/received/<id>/, checked, measured and paged;
    // with --accept, one received before goes into Themes/ and is committed.
    var rest = Array(arguments.dropFirst())
    guard let given = rest.first, !given.hasPrefix("--") else { failMissing() }
    rest.removeFirst()
    var json = false, accept = false
    while !rest.isEmpty {
        let flag = rest.removeFirst()
        switch flag {
        case "--json": json = true
        case "--accept": accept = true
        default: fail("receive: takes --accept and --json, not \(Printable.name(flag))", code: 2)
        }
    }
    let home = ToolHome.current
    let source: ThemeReceive.Source
    if !given.isEmpty, given.allSatisfy(\.isASCII), given.allSatisfy(\.isNumber), let number = Int(given), number > 0 {
        source = .issue(number)
    } else {
        source = .file(URL(fileURLWithPath: given))
    }
    do {
        finish(try ThemeReceive.run(source: source, accept: accept, home: home), json: json)
    } catch let error as BakeError {
        failBake(error, budget: JSBudget())
    } catch {
        fail("receive: \(error)", code: 1)
    }
case "values":
    runValues(Array(arguments.dropFirst()))
case "value":
    runValue(Array(arguments.dropFirst()))
case "what":
    withRunCache { runWhat(Array(arguments.dropFirst())) }
case "moments":
    withRunCache { runMoments(Array(arguments.dropFirst())) }
case "events":
    withRunCache { runEvents(Array(arguments.dropFirst())) }
case "measure":
    runMeasure(Array(arguments.dropFirst()))
case "look":
    withRunCache { runLook(Array(arguments.dropFirst())) }
case "clip":
    withRunCache { runClip(Array(arguments.dropFirst())) }
case "jobs":
    withRunCache { runJobs(Array(arguments.dropFirst())) }
case "diff":
    runDiff(Array(arguments.dropFirst()))
case "eyechart":
    runEyechart(Array(arguments.dropFirst()))
case "studio-folder":
    guard arguments.count == 2, !arguments[1].hasPrefix("--") else { fail("studio-folder: takes the folder to prepare", code: 2, command: "") }
    let home = ToolHome.current
    guard case .bundle(let app) = home, let tool = home.toolProgram else {
        fail("studio-folder: needs the app's bundle, whose studio it writes; this cozydev-theme runs from \(Printable.quoted(home.path))", code: 1)
    }
    let resources = app.appendingPathComponent("Contents/Resources", isDirectory: true)
    let bundled = ThemeCatalog(folder: resources.appendingPathComponent("themes", isDirectory: true)).entries.map(\.id)
    guard let source = StudioFolder.Source(resources: resources, tool: tool, bundled: bundled) else {
        fail("studio-folder: the bundle \(Printable.quoted(home.path)) carries no studio (its studio/stamp is missing or empty)", code: 1)
    }
    var folder = StudioFolder(home: FileManager.default.homeDirectoryForCurrentUser, environment: [:])
    folder.url = URL(fileURLWithPath: arguments[1], isDirectory: true).standardizedFileURL
    do {
        let prepared = try folder.prepare(from: source)
        print("\(prepared.outcome)")
        if !prepared.left.isEmpty { print("left as the person's: \(prepared.left.joined(separator: ", "))") }
    } catch let refusal as StudioFolder.Refusal {
        fail("studio-folder: \(refusal.path): \(refusal.why)", code: 1)
    } catch {
        fail("studio-folder: \(error)", code: 1)
    }
case "pixels":
    runPixels(Array(arguments.dropFirst()))
case "page":
    runPage(Array(arguments.dropFirst()))
case "review":
    runReview(Array(arguments.dropFirst()))
case "app":
    withRunCache { runApp(Array(arguments.dropFirst())) }
case "stage":
    withRunCache { runStage(Array(arguments.dropFirst())) }
case "frames":
    runFrames(Array(arguments.dropFirst()))
case "moment":
    runMoment(Array(arguments.dropFirst()))
case "mcp":
    runMCP(Array(arguments.dropFirst()))
case "cache":
    runCacheCommand(Array(arguments.dropFirst()))
case "player":
    // The program in the tab of an app started by `app start`: it plays an agent's moment that `stage` writes.
    guard arguments.count == 2 else { fail("player: takes the app's folder", code: 2) }
    let folder = URL(fileURLWithPath: arguments[1], isDirectory: true).standardizedFileURL
    do {
        Player.run(folder: folder, helper: try Player.helper(folder: folder))
    } catch {
        print("cozydev-theme player: \(error)")
        // The tab stays open with the reason in it.
        while true { Thread.sleep(forTimeInterval: 3600) }
    }
case "cover":
    // A window over the screen for a gate's measured seconds (`GateCover`), started by `gates` for a case's cover.
    guard arguments.count == 3, GateCover.modes.contains(arguments[1]), let seconds = Double(arguments[2]),
          seconds.isFinite, seconds > 0, seconds <= 700
    else { fail("cover: takes blur and its seconds, up to 700", code: 2) }
    GateCover.run(mode: arguments[1], seconds: seconds)
default:
    // The whole usage follows, as `Usage.of` gives it for a name it has not.
    fail("cozydev-theme: no command called \(Printable.name(command))", code: 2)
}
