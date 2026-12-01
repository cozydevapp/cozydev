import CozyCore
import Foundation
import TerminalKit

/// Where the terminal's Ghostty config comes from: cozydev's defaults, the look's colours, the window's size and
/// thickness, the person's file, the launch's `--` arguments, the window's family and the locked keys, in that order.
/// Launch, reload and the developer's `config` word all make it here, so they cannot differ.
final class ConfigSource {
    private let environment: [String: String]
    private let home: URL
    private let cliArgs: [String]
    private let store: SettingsStore
    private let fileManager = FileManager.default

    /// What cozydev could not use at the last config it made: the file's problem, then Ghostty's diagnostics.
    private(set) var trouble: [String] = []

    init(environment: [String: String], home: URL, cliArgs: [String], store: SettingsStore) {
        self.environment = environment
        self.home = home
        self.cliArgs = cliArgs
        self.store = store
    }

    /// The person's config file, which may not be there.
    var fileURL: URL { CozyConfig.userConfigURL(environment: environment, home: home) }

    /// The file's problem, when it is there and cannot be used. Ghostty gives no diagnostic for a folder or a
    /// file it cannot open.
    private func fileProblem() -> String? {
        let path = fileURL.path
        var isFolder: ObjCBool = false
        let there = fileManager.fileExists(atPath: path, isDirectory: &isFolder)
        return ConfigFileCheck.problem(
            isThere: there, isRegularFile: there && !isFolder.boolValue,
            isReadable: fileManager.isReadableFile(atPath: path), path: path)
    }

    /// A fresh config. A file with a problem is left out. `adding` is one more line after the defaults, for the
    /// developer's word; each call starts from the plan, so lines do not add up.
    ///
    /// The look is made from the wells against cozydev's ink. A config whose background comes out as another colour
    /// (the person's file or theme set it) is made once more with that ink, so the colours made from the wells are
    /// held against the ink in use. In the same way, a colour 7 other than the one the wells made means the person's
    /// side decides the code on the rows, and the rows are held against that code; nobody else pays for the second
    /// build.
    func make(adding line: String = "") -> GhosttyConfig {
        let problem = fileProblem()
        func build(ink: RGB, code: RGB?) -> GhosttyConfig {
            var plan = plan(fileUsable: problem == nil, ink: ink, code: code)
            plan.defaults += line
            return GhosttyConfig(plan: plan, cliArgs: cliArgs)
        }
        var config = build(ink: LookPalette.ink, code: nil)
        let background = config.color("background") ?? LookPalette.ink
        // What the first build wrote for colour 7, made against cozydev's ink.
        let made = LookPalette(LookGate.held(store.look.colors, ink: LookPalette.ink)).colors[7]
        let drawn = config.paletteColor(7)
        let code = drawn != made ? drawn : nil
        if background != LookPalette.ink || code != nil {
            config = build(ink: background, code: code)
        }
        codeInEffect = code
        ink = config.color("background") ?? LookPalette.ink
        trouble = (problem.map { [$0] } ?? []) + config.diagnostics
        madeWithFile = problem == nil
        return config
    }

    /// The background of the config last made: cozydev's ink, or the one the person's side set.
    private(set) var ink = LookPalette.ink

    /// Colour 7 of the config last made when the person's side set it, the code the rows are held against; nil when
    /// it is the one the wells made.
    private(set) var codeInEffect: RGB?

    /// What the person's file and launch arguments decide of the window's text rows, as `workOutFileWins` last
    /// found it.
    private(set) var fileWins = FileWins()

    /// What the person's file, its theme and the launch arguments decide of the colours, as `workOutFileWins` last
    /// found it.
    private(set) var fileColors = FileColors()

    /// Works out `fileWins` and `fileColors` again, which builds the config twice for each: only when the settings
    /// window opens, after a reload the person asked for, and for the remote's colour word, never while the window
    /// is closed and never on a reload the window made, since they depend on the person's side alone.
    func workOutFileWins() {
        let plan = plan(fileUsable: fileProblem() == nil, ink: ink, code: codeInEffect)
        fileWins = GhosttyConfig.fileWins(plan: plan, cliArgs: cliArgs)
        fileColors = GhosttyConfig.fileColors(plan: plan, cliArgs: cliArgs)
    }

    private func plan(fileUsable: Bool, ink: RGB, code: RGB?) -> ConfigPlan {
        var plan = CozyConfig.plan(
            environment: environment, home: home,
            fileExists: { [fileManager] url in fileUsable && fileManager.fileExists(atPath: url.path) })
        let values = store.windowValues
        plan.window = values.lines
        plan.windowFamily = values.familyLine
        plan.look = LookPalette(LookGate.held(store.look.colors, ink: ink, codeInEffect: code), ink: ink).themeText
        return plan
    }

    /// Reads everything again and hands it to the terminal. A file that cannot be used now keeps the config that
    /// was, and `trouble` says why.
    func reload(into terminal: TerminalApp) {
        if let problem = fileProblem() {
            trouble = [problem]
            return
        }
        terminal.update(make())
    }

    /// Whether the last config made held the person's file.
    private var madeWithFile = true

    /// The window's own change, handed on at once. A file that broke since the config in use was made keeps that
    /// config, as a reload does, so the person's settings never drop out of the tabs; a file that was already left
    /// out at launch stays out, and the window's values still reach the tabs.
    func applyWindowValues(into terminal: TerminalApp) {
        if let problem = fileProblem(), madeWithFile {
            trouble = [problem]
            return
        }
        terminal.update(make())
    }
}
