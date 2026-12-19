import CozyCore
import Foundation
import ThemeKit

// The run cache, which only this tool turns on: the commands that may bake a glyph theme run inside `withRunCache`,
// which binds the cache and a tally of the runs, and say what the runs did.

/// The commands that may bake a glyph theme, run with the cache. `gates` runs with it too, for the forms it judges a
/// glyph file against, and takes neither flag.
let runCacheCommands: Set<String> = ["bake", "check", "app", "jobs", "look", "clip", "what", "shot", "moments", "events", "stage"]

/// The commands that take `--fresh` and `--no-wait`: those, and `measure` and `diff`, which bake no glyph theme and
/// ignore them, so that the MCP server can give every command it runs `--no-wait`.
let runCacheFlagCommands = runCacheCommands.union(["measure", "diff"])

/// `--no-wait`: a run another process holds is not waited for; the command says who holds it and exits 3.
var runCacheNoWait = false
/// `--fresh`: every run is made anew, none fetched, and kept again.
var runCacheFresh = false
/// When the command began, for the runs line.
var runsBegan = Date()

/// `body` run with the run cache and a tally of the runs bound. The cache is `~/Library/Caches/cozydev-theme/runs`,
/// or the folder `COZYDEV_THEME_CACHE` names, or none for `off`; the suite's own runs of the tool name a folder.
func withRunCache<T>(_ body: () -> T) -> T {
    runsBegan = Date()
    return GlyphBake.$tally.withValue(RunTally()) {
        GlyphRunCache.$current.withValue(runCache()) { body() }
    }
}

/// The folder the cache keeps its runs in: `~/Library/Caches/cozydev-theme/runs`, or the one `COZYDEV_THEME_CACHE`
/// names; nil for `off`.
func runCacheFolder() -> URL? {
    let named = ProcessInfo.processInfo.environment["COZYDEV_THEME_CACHE"].flatMap { $0.isEmpty ? nil : $0 }
    if named == "off" { return nil }
    return named.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? GlyphRunCache.defaultFolder
}

/// The cache this process's commands use; none when it is turned off or the tool's own bytes cannot be read (a run
/// is then made anew, never fetched on a guess).
func runCache() -> GlyphRunCache? {
    guard let folder = runCacheFolder() else { return nil }
    guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath(),
        let engine = try? GlyphRunCache.engine(executable: executable)
    else {
        FileHandle.standardError.write(Data("cozydev-theme: the tool's own bytes could not be read; no run is kept\n".utf8))
        return nil
    }
    return GlyphRunCache(
        folder: folder, engine: engine, cap: GlyphRunCache.cap(executable: executable), wait: !runCacheNoWait,
        fresh: runCacheFresh, waiting: { FileHandle.standardError.write(Data(($0.waitingLine + "\n").utf8)) })
}

/// `cozydev-theme cache [clear]`: "cache: <n> entries, <MiB> MiB of <cap> MiB in <folder>", or the cache emptied.
func runCacheCommand(_ arguments: [String]) -> Never {
    guard arguments.isEmpty || arguments == ["clear"] else {
        fail("cache: takes clear or nothing, not \(arguments.joined(separator: " "))", code: 2)
    }
    guard let folder = runCacheFolder() else { fail("cache: the run cache is off (COZYDEV_THEME_CACHE=off)", code: 1) }
    let executable = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    // Size and clear read no entry's key, so the engine is not asked for.
    let cache = GlyphRunCache(folder: folder, engine: "", cap: GlyphRunCache.cap(executable: executable))
    func mib(_ bytes: Int) -> String { String(format: "%.1f", Double(bytes) / 1_048_576) }
    do {
        if arguments == ["clear"] {
            try cache.clear()
            print("cache: emptied \(folder.path)")
        } else {
            let (entries, bytes) = try cache.size()
            print("cache: \(entries) entr\(entries == 1 ? "y" : "ies"), \(mib(bytes)) MiB of \(mib(cache.cap)) MiB in \(folder.path)")
        }
    } catch {
        fail("cache: \(error)", code: 1)
    }
    exit(0)
}

/// The runs the command's glyph bakes made or fetched so far; empty outside `withRunCache`.
var runsSoFar: [RunUse] { GlyphBake.runs }

/// "runs: 7, from the cache 7, run 0 (3 s)" for the runs so far; nil for none.
func runsLine() -> String? {
    let uses = runsSoFar
    return uses.isEmpty ? nil : RunCacheLine.runs(uses, seconds: Date().timeIntervalSince(runsBegan))
}

/// `output` with its origin saying what its glyph runs did: the runs line after the scenes, and a scene a bake wrote
/// now said to be written from the cache when every run came from it.
func withRuns(_ output: StudioOutput) -> StudioOutput {
    guard let line = runsLine() else { return output }
    var output = output
    var origin = output.origin ?? Origin(scenes: [])
    origin.glyph = line
    if runsSoFar.allSatisfy(\.fetched) {
        for i in origin.scenes.indices where origin.scenes[i].bake == .baked { origin.scenes[i].bake = .fetched }
    }
    output.origin = origin
    return output
}

/// A command's error and the exit: a run another process holds, which the command would not wait for, is said as it
/// is and exits 3; any other exits 1.
func failRun(_ error: Error, _ command: String) -> Never {
    fail("\(command): \(error)", code: error is GlyphRunCache.Busy ? 3 : 1)
}

// MARK: Progress in Rex

/// The progress this command tells Rex, and the theme folder and command its run count is remembered by.
var rexProgress: RexProgress?
var progressKey: (folder: URL, command: String)?

/// Where a bake's run count is remembered: `counts` beside the cache's folder (`~/Library/Caches/cozydev-theme/counts`
/// by default); nowhere when the cache is off.
func countsFolder() -> URL? {
    runCacheFolder()?.deletingLastPathComponent().appendingPathComponent("counts", isDirectory: true)
}

/// The key a run count is remembered by: the command and the forms and densities it was given, as "bake --forms
/// screen --densities 1,2"; a flag at its command's default is left out.
func progressCommand(_ name: String, forms: [GlyphForm]?, densities: [Double]?) -> String {
    var words = [name]
    if let forms { words += ["--forms", forms.map(\.rawValue).joined(separator: ",")] }
    if let densities, !densities.isEmpty {
        words += ["--densities", densities.map(GlyphFile.word).joined(separator: ",")]
    }
    return words.joined(separator: " ")
}

/// `body` telling Rex how far it has come, when the command runs in a Rex block and its stderr is a terminal (else
/// nothing is told: in cozydev's own terminal a 7501 reads as an agent working). A glyph theme's `folder` is baked
/// against the runs the last such command made of the same folder.
func withProgress<T>(folder: URL?, command: String, _ body: () -> T) -> T {
    let glyphs = folder.flatMap { GlyphBake.isGlyphs(folder: $0) ? $0 : nil }
    let counts = countsFolder()
    let expected = glyphs.flatMap { folder in
        counts.flatMap { RexProgress.expected(folder: folder, command: command, counts: $0) }
    }
    rexProgress = RexProgress(
        environment: ProcessInfo.processInfo.environment, isTerminal: isatty(STDERR_FILENO) == 1,
        write: { FileHandle.standardError.write(Data($0.utf8)) }, expected: expected)
    progressKey = glyphs.map { ($0, command) }
    return RexProgress.$current.withValue(rexProgress) { body() }
}

/// The command's work ended well: its run count is remembered for the next, and Rex is told it is done. Said before
/// anything is printed of its result.
func progressDone() {
    if let (folder, command) = progressKey, let counts = countsFolder() {
        RexProgress.remember(folder: folder, command: command, runs: runsSoFar.count, counts: counts)
    }
    rexProgress?.done()
    rexProgress = nil
    progressKey = nil
}

/// The command's work failed: Rex is told so, and no count is remembered.
func progressFailed() {
    rexProgress?.failed()
    rexProgress = nil
    progressKey = nil
}
