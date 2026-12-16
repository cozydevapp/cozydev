import AppKit
import CozyCore

/// cozydev's hooks, its context meter and its colours in Claude Code's settings, and its hooks in Codex's hooks file:
/// the one sheet that asks once, the settings window's switches, and the alerts. The file work is `ClaudeSettingsFile`'s, the sheet's decisions
/// `ClaudeOffer`'s; this only asks and writes. The file is the person's, so it is written only after a yes that
/// names it: the sheet's "Continue", or a switch whose line names the file. Main thread only.
final class HookInstaller {
    /// Whether the one sheet has been answered: "answered", or unset. A switch used in the pane counts too.
    static let answeredKey = "claudeOffer"
    /// The answer to the hooks' old offer, `accepted` or `declined`: whoever gave one is not asked again.
    static let offerKey = "claudeHooksOffer"
    /// The answer to the context meter's old offer, with the same values; now also kept by the context's switch and
    /// the sheet, so that another status line over the wrap shows as taken over to whoever said yes.
    static let meterOfferKey = "contextMeterOffer"
    /// The `theme` that stood before the colours' switch set cozydev's: `=<value>`, or `-` for none (`ClaudeColors`).
    static let themeBeforeKey = "claudeThemeBefore"
    /// When Codex's switch was last turned on, and when a Codex line was first heard after it, as seconds since 1970:
    /// the row waits for a line heard since the switch went on.
    static let codexOnKey = "codexHooksOnAt"
    static let codexHeardKey = "codexHooksHeardAt"

    let file: ClaudeSettingsFile
    /// The copy of the helper that the hooks run (`HelperCopy`).
    let helper: String
    /// The file as the alerts name it, with `~` for the home folder.
    let displayPath: String
    /// cozydev's theme file in Claude Code's themes folder (`ClaudeThemeFile.location`).
    let themeFile: ClaudeThemeFile
    /// The themes folder as the colours' line names it, with `~`.
    let themesDisplayPath: String
    /// Codex's hooks file (`CodexHooksFile.location`), and as its line names it, with `~`.
    let codexFile: CodexHooksFile
    let codexDisplayPath: String
    /// When the store last let in a Codex line, since the app started or the switch went on. Set by the app delegate.
    var codexHeardAt: () -> Date? = { nil }
    /// The colours in use and the ink they are held against, as the config last made has them. Set by the app
    /// delegate; until then cozydev's own.
    var lookInUse: () -> (colors: LookColors, ink: RGB) = { (.cozydev, LookPalette.ink) }
    /// Where the theme file is written again after a config, one write after another, off the main thread.
    private let colorsQueue = DispatchQueue(label: "cozydev.claude-colors", qos: .utility)
    private let helperSource: String
    private let store: SettingsStore
    /// True in a run with its own state (`COZYDEV_STATE_DIR`): its answers are the run's alone, and it asks
    /// only with `COZYDEV_FIRST_START` (`FirstStart`).
    private let runOnly: Bool

    /// The sheet has been made, is waiting for a sheet to end, or is not needed, for the rest of this run.
    private var offerDone = false
    private var waiting: [NSObjectProtocol] = []

    init(
        store: SettingsStore,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        // In a run with its own state, the settings are the state's too
        // (`ClaudeSettingsFile.location`), unless COZYDEV_CLAUDE_SETTINGS names a file.
        let path = ClaudeSettingsFile.location(home: home, environment: environment)
        file = ClaudeSettingsFile(path: path)
        displayPath = (path as NSString).abbreviatingWithTildeInPath
        let themePath = ClaudeThemeFile.location(home: home, environment: environment)
        themeFile = ClaudeThemeFile(path: themePath)
        themesDisplayPath = ((themePath as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath
        let codexPath = CodexHooksFile.location(home: home, environment: environment)
        codexFile = CodexHooksFile(path: codexPath)
        codexDisplayPath = (codexPath as NSString).abbreviatingWithTildeInPath
        helper = HelperCopy.location(home: home, environment: environment)
        helperSource = Self.bundledHelper()
        self.store = store
        runOnly = SettingsStore.runOnly(environment: environment)
    }

    /// `Contents/Helpers/cozydev-hook` in the app; for a run straight from
    /// `swift build`, the helper built beside the binary.
    private static func bundledHelper() -> String {
        let bundled = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers").appendingPathComponent(HelperCopy.name)
        if FileManager.default.isExecutableFile(atPath: bundled.path) { return bundled.path }
        let beside = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(HelperCopy.name)
        return beside?.path ?? bundled.path
    }

    /// A kept answer. A run with its own state reads only what it was given or wrote itself, never the person's
    /// own answers, so that `COZYDEV_FIRST_START` shows a first start without resetting them.
    private func kept(_ key: String) -> String? {
        if runOnly {
            return UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)[key] as? String
        }
        return store.defaults.string(forKey: key)
    }

    private var state: ClaudeSettingsFile.State { file.state(helper: helper) }

    /// Whether cozydev's hooks are in Claude Code's settings: the tools' switch is on.
    var toolsOn: Bool { state == .installed }
    /// The tools' switch or the sheet may have added or taken out the hooks.
    var onToolsMayHaveChanged: (() -> Void)?

    /// The status line as the meter sees it.
    private var meter: ClaudeSettingsFile.MeterState { file.meter(helper: helper) }

    /// The pane's two rows, read from the file each time they are asked for.
    var rows: (tools: ClaudeOffer.Row, context: ClaudeOffer.Row) {
        ClaudeOffer.rows(hooks: state, meter: meter, saidYesToContext: kept(Self.meterOfferKey) == "accepted",
                         complete: file.isComplete(helper: helper))
    }

    /// Whether the context's switch takes a change now: not while the tools are off or the file cannot be read,
    /// except that a wrap that is there can always be taken off (`MeterOffer.menu`).
    var contextSwitchable: Bool {
        let hooks: MeterOffer.Hooks = state == .installed ? .installed : .missing
        return MeterOffer.menu(hooks: hooks, answer: .none, meter: meter) != nil
    }

    /// Puts the helper in place, then adds the hooks that run it.
    private func install() throws {
        try HelperCopy.refresh(from: helperSource, to: helper)
        try file.install(helper: helper)
    }

    /// Puts the helper in place, then wraps the status line with it. An old
    /// copy run with `statusline` would act as the hooks' helper and print
    /// nothing, leaving the status line blank, so a failed refresh writes
    /// nothing.
    private func wrapStatusLine() throws {
        try HelperCopy.refresh(from: helperSource, to: helper)
        try file.wrapStatusLine(helper: helper)
    }

    /// The tools' switch: adds the hooks, or takes them out and the status line's wrap with them in the same write.
    /// The helper's copy stays: it costs nothing and runs only when a hook or the status line calls it. Nil when
    /// written, else why the file was left alone.
    func setTools(_ on: Bool) -> String? {
        store.set("answered", for: Self.answeredKey)
        defer { onToolsMayHaveChanged?() }
        do {
            if on {
                try install()
            } else {
                try file.uninstall()
                // The wrap went with the hooks.
                store.set("declined", for: Self.meterOfferKey)
            }
            return nil
        } catch {
            return Self.reason(error)
        }
    }

    /// The tools' row's "Turn on" beside "New signals are available": the helper's copy refreshed, then every event
    /// cozydev reads written over the hooks an older cozydev wrote. Nil when written, else why the file was left alone.
    func turnOnNewSignals() -> String? {
        defer { onToolsMayHaveChanged?() }
        do {
            try HelperCopy.refresh(from: helperSource, to: helper)
            try file.upgrade(helper: helper)
            return nil
        } catch {
            return Self.reason(error)
        }
    }

    // MARK: Codex

    private var codexState: ClaudeSettingsFile.State { codexFile.state(helper: helper) }

    /// Whether cozydev's hooks are in Codex's hooks file: Codex's switch is on.
    var codexOn: Bool { codexState == .installed }
    /// Codex's switch may have added or taken out the hooks.
    var onCodexMayHaveChanged: (() -> Void)?

    /// A time kept under `key`, nil when none is.
    private func keptDate(_ key: String) -> Date? {
        kept(key).flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }

    /// Codex's row, read from the file each time it is asked for: on only once a Codex line was heard since the switch
    /// went on, in this run or an earlier one.
    var codexRow: AgentRow.Codex {
        let heard = [keptDate(Self.codexHeardKey), codexHeardAt()].compactMap { $0 }.max()
        return AgentRow.codex(file: codexState, turnedOnAt: keptDate(Self.codexOnKey), heardAt: heard)
    }

    /// The store let in its first Codex line since the app started or the switch went on: kept, once, while the
    /// switch is on and none was kept since it went on, so the row is on after a restart too.
    func codexHeard(at date: Date) {
        guard codexOn else { return }
        if let heard = keptDate(Self.codexHeardKey), heard >= (keptDate(Self.codexOnKey) ?? .distantPast) { return }
        store.set(String(date.timeIntervalSince1970), for: Self.codexHeardKey)
    }

    /// Codex's switch: puts the helper in place and adds the hooks that run it, or takes them out. Codex's approvals
    /// of them, kept in its own `config.toml`, are left there. Nil when written, else why the file was left alone.
    func setCodex(_ on: Bool) -> String? {
        defer { onCodexMayHaveChanged?() }
        do {
            if on {
                try HelperCopy.refresh(from: helperSource, to: helper)
                let outcome = try codexFile.install(helper: helper)
                // Hooks that were in already keep the moment they went in, and what was heard since.
                if outcome != .unchanged || keptDate(Self.codexOnKey) == nil {
                    store.set(String(Date().timeIntervalSince1970), for: Self.codexOnKey)
                }
            } else {
                try codexFile.uninstall()
                store.set(nil, for: Self.codexOnKey)
                store.set(nil, for: Self.codexHeardKey)
            }
            return nil
        } catch {
            return Self.reason(error)
        }
    }

    /// The line under Codex's switch, naming the file and the approval Codex asks for.
    var codexCaption: String {
        String(localized: "Adds small hooks to \(codexDisplayPath). They send only the kind of event, never your prompts, commands or files. Codex runs them once you approve them under /hooks, and asks again when cozydev changes them. Turning this off takes them out; when other hooks come after cozydev's, their approvals in Codex's config.toml move with them.")
    }

    /// The context's switch: wraps the status line (adding, or reconnecting whatever status line is there now) or
    /// unwraps it. Nil when written, else why the file was left alone.
    func setContext(_ on: Bool) -> String? {
        store.set("answered", for: Self.answeredKey)
        do {
            if on { try wrapStatusLine() } else { try file.unwrapStatusLine() }
            // The answer follows what the file now holds.
            store.set(on ? "accepted" : "declined", for: Self.meterOfferKey)
            return nil
        } catch {
            return Self.reason(error)
        }
    }

    /// The colours' row, read from the settings and the themes folder each time it is asked for.
    var colorsRow: ClaudeColors.Row { ClaudeColors.row(settings: file, themeFile: themeFile) }

    /// The colours' switch: the theme file written and `theme` set to it, or the theme that stood before put back.
    /// The theme file stays when the switch goes off. Nil when written, else why the files were left alone.
    func setColors(_ on: Bool, look: LookColors, ink: RGB) -> String? {
        store.set("answered", for: Self.answeredKey)
        do {
            if on {
                let before = try ClaudeColors.turnOn(
                    settings: file, themeFile: themeFile, json: ClaudeTheme.json(look, ink: ink), kept: kept(Self.themeBeforeKey))
                store.set(before, for: Self.themeBeforeKey)
            } else {
                try ClaudeColors.turnOff(settings: file, kept: kept(Self.themeBeforeKey))
                store.set(nil, for: Self.themeBeforeKey)
            }
            return nil
        } catch {
            return Self.reason(error)
        }
    }

    /// After every config the app hands on: while the colours' row is on, the theme file is written again with the
    /// colours in use. `ClaudeThemeFile.write` writes only what differs, so a file that is right is left alone and one
    /// gone stale is put right. Off the main thread; a failure is one line on stderr.
    func colorsChanged(look: LookColors, ink: RGB) {
        let (file, themeFile) = (file, themeFile)
        let json = ClaudeTheme.json(look, ink: ink)
        colorsQueue.async {
            guard ClaudeColors.row(settings: file, themeFile: themeFile) == .on else { return }
            do {
                try themeFile.write(json)
            } catch {
                FileHandle.standardError.write(Data("cozydev: Claude Code's theme was not written: \(error)\n".utf8))
            }
        }
    }

    /// The line under the colours' box and switch, naming the themes folder.
    var colorsCaption: String { Self.colorsCaption(themesDisplayPath) }

    static func colorsCaption(_ themesDisplayPath: String) -> String {
        String(localized: "Uses a theme named cozydev in \(themesDisplayPath), in every terminal. New Claude Code sessions pick it up.")
    }

    private static func reason(_ error: Error) -> String {
        (error as? ClaudeSettingsFile.Refusal)?.reason ?? "\(error)"
    }

    /// At launch, while hooks are installed or the status line is our wrap, the helper's copy is made to match
    /// the app's, off the main thread: an old copy run as a status line would print nothing. A failure is one
    /// line on stderr.
    func refreshHelperIfInstalled() {
        let (file, codexFile, helper, source) = (file, codexFile, helper, helperSource)
        DispatchQueue.global(qos: .utility).async {
            guard file.state(helper: helper) == .installed || file.meter(helper: helper) == .ours
                || codexFile.state(helper: helper) == .installed else { return }
            do {
                try HelperCopy.refresh(from: source, to: helper)
            } catch {
                FileHandle.standardError.write(Data("cozydev: the hooks' helper was not refreshed: \(error)\n".utf8))
            }
        }
    }

    // MARK: The sheet

    /// The sheet is due: never answered, no old offer answered, no switch used, the hooks not in, and a launch
    /// that may ask (`FirstStart`).
    private var due: Bool {
        FirstStart.asks(runOnly: runOnly, switchOn: Debug.firstStart)
            && ClaudeOffer.due(
                answered: kept(Self.answeredKey), hooksOffer: kept(Self.offerKey),
                meterOffer: kept(Self.meterOfferKey), hooks: state)
    }

    /// Claude Code finished in a tab in `window`, a natural pause (`HookOfferMoment`). The first time, if the sheet
    /// is due, it asks on that window. While another sheet is up it waits for it to end, as the window's own
    /// questions do. Return and Escape both answer "Not Now".
    func offer(on window: NSWindow) {
        guard !offerDone, window.isVisible else { return }
        offerDone = true
        guard due else { return }
        present(on: window)
    }

    private func present(on window: NSWindow) {
        guard window.attachedSheet == nil else {
            waitForSheet(on: window)
            return
        }
        stopWaiting()
        // A switch in the pane may have answered while the sheet waited.
        guard due else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Let cozydev work with Claude Code?")
        let boxes = OfferBoxes(
            toolsCaption: Self.toolsCaption(displayPath) + " " + String(localized: "Needs Claude Code 2.1.326 or later."),
            contextCaption: meter == .none
                ? String(localized: "You have no status line of your own, so Claude Code will show a short one: the model and the context's percent.")
                : String(localized: "Your own status line looks as before."),
            colorsCaption: colorsCaption)
        alert.accessoryView = boxes
        let notNow = alert.addButton(withTitle: String(localized: "Not Now"))
        alert.addButton(withTitle: String(localized: "Continue"))
        let escape = Self.escape(clicks: notNow, in: alert)
        alert.beginSheetModal(for: window) { [weak self, weak window] response in
            if let escape { NSEvent.removeMonitor(escape) }
            guard let self else { return }
            self.store.set("answered", for: Self.answeredKey)
            let picks = ClaudeOffer.settled(boxes.picks)
            guard response == .alertSecondButtonReturn, !ClaudeOffer.isNotNow(picks) else { return }
            // The refusal, if any, comes once the sheet has gone.
            DispatchQueue.main.async { self.write(picks, on: window) }
        }
    }

    /// The sheet's "Continue": the helper's copy refreshed, then the hooks and the wrap as ticked, then the colours.
    /// The write is not one: hooks written before a refused wrap stay, and the by-hand alert says what was left. The
    /// colours' refusal is said only when nothing before it was.
    private func write(_ picks: ClaudeOffer.Picks, on window: NSWindow?) {
        var said = false
        defer { onToolsMayHaveChanged?() }
        if picks.tools || picks.context {
            do {
                try HelperCopy.refresh(from: helperSource, to: helper)
                try ClaudeOffer.write(picks, to: file, helper: helper)
                if picks.context { store.set("accepted", for: Self.meterOfferKey) }
            } catch {
                said = true
                if picks.tools, state != .installed {
                    showRefusal(Self.reason(error), installing: true, on: window)
                } else {
                    // The hooks went in before the wrap was refused, and stay.
                    showMeterRefusal(Self.reason(error), removing: false, hooksAdded: picks.tools, on: window)
                }
            }
        }
        guard picks.colors else { return }
        let look = lookInUse()
        if let refusal = setColors(true, look: look.colors, ink: look.ink), !said {
            showColorsRefusal(refusal, on: window)
        }
    }

    /// The line under the tools' box and switch, naming the file.
    static func toolsCaption(_ displayPath: String) -> String {
        String(localized: "Adds small hooks to \(displayPath). They send only the kind of event, never your prompts, commands or files.")
    }

    /// Escape in the alert answers with `button`, while Return keeps the
    /// default button it has. A button holds one key equivalent, and giving
    /// "Not Now" Escape's would take Return, and the default look, from it.
    /// The caller removes the monitor when the sheet ends.
    private static func escape(clicks button: NSButton, in alert: NSAlert) -> Any? {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak button, weak sheet = alert.window] event in
            // 53 is the Escape key (kVK_Escape).
            guard event.keyCode == 53, let sheet, event.window === sheet, let button else { return event }
            button.performClick(nil)
            return nil
        }
    }

    private func waitForSheet(on window: NSWindow) {
        guard waiting.isEmpty else { return }
        let center = NotificationCenter.default
        waiting.append(center.addObserver(forName: NSWindow.didEndSheetNotification, object: window, queue: .main) {
            [weak self, weak window] _ in
            // The ending sheet is still attached while the notification runs,
            // and the window may put up a question of its own that was waiting.
            DispatchQueue.main.async {
                guard let self, let window, window.isVisible else { return }
                self.present(on: window)
            }
        })
        waiting.append(center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) {
            [weak self] _ in
            // Another tab's next report may offer on its own window.
            self?.stopWaiting()
            self?.offerDone = false
        })
    }

    private func stopWaiting() {
        for observer in waiting { NotificationCenter.default.removeObserver(observer) }
        waiting.removeAll()
    }

    // MARK: The alerts

    enum Switch { case tools, context, colors, codex }

    /// The by-hand alert for a refused write: why the file was left alone, and what to do instead.
    func showRefusal(_ reason: String, of which: Switch, turningOn on: Bool, on window: NSWindow?) {
        switch which {
        case .tools: showRefusal(reason, installing: on, on: window)
        case .context: showMeterRefusal(reason, removing: !on, on: window)
        case .colors: showColorsRefusal(reason, on: window)
        case .codex: showCodexRefusal(reason, installing: on, on: window)
        }
    }

    /// Why Codex's hooks file was left alone, and what to add or take out by hand instead.
    private func showCodexRefusal(_ reason: String, installing: Bool, on window: NSWindow?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        // A put-back that failed has left the hooks file changed, and the headline says so.
        alert.messageText = reason.contains("could not put it back")
            ? String(localized: "cozydev changed \(codexDisplayPath) and could not put it back")
            : String(localized: "cozydev left \(codexDisplayPath) as it was")
        let why = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        if installing {
            alert.informativeText = why + "\n\n" + String(localized: "To show Codex in the scene, add these hooks to the file by hand, inside its \"hooks\" if it has one:")
            alert.accessoryView = Self.codeView(CodexHooksFile.snippet(helper: helper))
        } else {
            alert.informativeText = why + "\n\n" + String(localized: "To stop, remove by hand every hook in the file whose command is this:")
            alert.accessoryView = Self.codeView(CodexHooks.command(helper: helper))
        }
        alert.addButton(withTitle: String(localized: "OK"))
        show(alert, on: window) { _ in }
    }

    /// Why the settings and the themes folder were left alone.
    private func showColorsRefusal(_ reason: String, on window: NSWindow?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "cozydev left \(displayPath) as it was")
        alert.informativeText = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        alert.addButton(withTitle: String(localized: "OK"))
        show(alert, on: window) { _ in }
    }

    /// Why the file was left alone; for a removal, what to take out by hand.
    private func showMeterRefusal(_ reason: String, removing: Bool, hooksAdded: Bool = false, on window: NSWindow?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = hooksAdded
            ? String(localized: "cozydev added its hooks to \(displayPath) and left the status line as it was")
            : String(localized: "cozydev left \(displayPath) as it was")
        alert.informativeText = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        if removing {
            alert.informativeText += "\n\n" + String(localized: "To stop, set the status line's command back to your own: what follows \"--\" in it, unquoted, or remove the status line if nothing does. Its command runs this:")
            alert.accessoryView = Self.codeView(helper)
        }
        alert.addButton(withTitle: String(localized: "OK"))
        show(alert, on: window) { _ in }
    }

    /// Why the file was left alone, and what to do by hand instead: for an
    /// install, the exact JSON to add.
    private func showRefusal(_ reason: String, installing: Bool, on window: NSWindow?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "cozydev left \(displayPath) as it was")
        let why = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        if installing {
            alert.informativeText = why + "\n\n" + String(localized: "To show Claude Code's tools in tabs, add these hooks to the file by hand, inside its \"hooks\" if it has one:")
            alert.accessoryView = Self.codeView(ClaudeSettingsFile.snippet(helper: helper))
        } else {
            alert.informativeText = why + "\n\n" + String(localized: "To stop, remove by hand every hook in the file whose command runs this:")
            alert.accessoryView = Self.codeView(helper)
        }
        alert.addButton(withTitle: String(localized: "OK"))
        show(alert, on: window) { _ in }
    }

    /// As a sheet on the window when it is free, else on its own.
    private func show(_ alert: NSAlert, on window: NSWindow?, then done: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window, window.isVisible, window.attachedSheet == nil {
            alert.beginSheetModal(for: window, completionHandler: done)
        } else {
            done(alert.runModal())
        }
    }

    /// The text in a selectable, scrolling field, so it can be copied whole.
    private static func codeView(_ text: String) -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 160))
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        let textView = CodeTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        textView.string = text
        scroll.documentView = textView
        return scroll
    }
}

/// Out of the key view loop, so that macOS does not focus it when the alert
/// opens and scroll it to its middle to show it whole. A click still selects
/// in it, and ⌘C copies.
private final class CodeTextView: NSTextView {
    override var canBecomeKeyView: Bool { false }
}

/// The sheet's three boxes, each with its line under it. All start ticked; the context's is greyed and unticked
/// while the tools' is not ticked (`ClaudeOffer.settled`), and ticked again as it was when the tools' is. The colours'
/// stands alone.
private final class OfferBoxes: NSStackView {
    private let tools: NSButton
    private let context: NSButton
    private let colors: NSButton
    /// The context's box as it was before the tools' was unticked.
    private var contextWanted = true

    init(toolsCaption: String, contextCaption: String, colorsCaption: String) {
        tools = NSButton(checkboxWithTitle: String(localized: "Show Claude's tools and subagents in tabs and the scene"), target: nil, action: nil)
        context = NSButton(checkboxWithTitle: String(localized: "Show Claude's context in the scene"), target: nil, action: nil)
        colors = NSButton(checkboxWithTitle: String(localized: "Fit Claude's colors to cozydev"), target: nil, action: nil)
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 4
        for box in [tools, context, colors] { box.state = .on }
        tools.target = self
        tools.action = #selector(toolsChanged)
        context.target = self
        context.action = #selector(contextChanged)
        addArrangedSubview(tools)
        addArrangedSubview(Self.caption(toolsCaption))
        setCustomSpacing(10, after: arrangedSubviews[1])
        addArrangedSubview(context)
        addArrangedSubview(Self.caption(contextCaption))
        setCustomSpacing(10, after: arrangedSubviews[3])
        addArrangedSubview(colors)
        addArrangedSubview(Self.caption(colorsCaption))
        frame = NSRect(origin: .zero, size: fittingSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var picks: ClaudeOffer.Picks {
        ClaudeOffer.Picks(tools: tools.state == .on, context: context.state == .on, colors: colors.state == .on)
    }

    @objc private func toolsChanged() {
        let settled = ClaudeOffer.settled(.init(tools: tools.state == .on, context: contextWanted, colors: colors.state == .on))
        context.isEnabled = settled.tools
        context.state = settled.context ? .on : .off
    }

    @objc private func contextChanged() {
        contextWanted = context.state == .on
    }

    /// A line under a box, indented to its title and wrapped to the alert's width.
    private static func caption(_ text: String) -> NSView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = 280
        let row = NSStackView(views: [label])
        row.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        return row
    }
}
