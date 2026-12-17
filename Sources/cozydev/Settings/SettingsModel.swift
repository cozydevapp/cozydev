import AppKit
import CozyCore
import Observation

/// What the settings window's panes show and change: every value is read from the store's defaults and every change
/// written through the store, so the window, the remote's `setting` word and a `defaults write` all land in the same
/// place, and open windows and the scene follow through the store's watchers. While the window is open the model
/// hears the store and the panes redraw; while it is closed it hears nothing and nothing is computed for it.
@Observable final class SettingsModel {
    @ObservationIgnored let store: SettingsStore
    /// The place the scene's sun and weather are seen from now, and where it came from: the world feed's.
    @ObservationIgnored private let placeChoice: () -> PlaceChoice?
    @ObservationIgnored private var watch: AnyObject?
    /// cozydev's hooks and status line in Claude Code's settings, which the Claude Code pane's switches write.
    @ObservationIgnored private let claude: HookInstaller
    /// The settings window, where a refused switch's alert is shown.
    @ObservationIgnored weak var window: NSWindow?
    /// Called when the Claude Code pane gains or loses a line, so the window can be fitted to it again.
    @ObservationIgnored var claudeLinesChanged: (() -> Void)?
    /// Bumped whenever a key the panes show changes, so every value read through it is read again.
    private var revision = 0

    static let keys = ["motion", "saving", TabLook.key, TabRowStyle.glassKey, "latitude", "longitude", "place", "placeSource", "city",
                       AgentNotificationSetting.key, "fontFamily", "fontSize", "fontThicken", TextWidth.columnsKey,
                       TextWidth.gapKey, SceneSourceSetting.key, BackgroundSurface.restsKey]

    /// What the person's config file and launch arguments decide of Text's rows, worked out by the app when the
    /// window opens and after a reload the person asked for. Set by the app delegate.
    @ObservationIgnored var workOutFileWins: (() -> FileWins)?
    /// Text's "Open…". Set by the app delegate.
    @ObservationIgnored var openConfigFile: (() -> Void)?

    init(store: SettingsStore, placeChoice: @escaping () -> PlaceChoice?, claude: HookInstaller) {
        self.store = store
        self.placeChoice = placeChoice
        self.claude = claude
    }

    /// The window has opened: the values are read afresh and changes from elsewhere are heard until `stop`.
    func start() {
        guard watch == nil else { return }
        watch = store.observe(Self.keys) { [weak self] _ in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { self?.revision += 1 }
                return
            }
            self?.revision += 1
        }
        readFileWins()
        cityChosen = nil
        showInField(defaults.string(forKey: "city") ?? "")
        revision += 1
    }

    /// Reads again what the person's side decides: when the window opens, and after the person's own reload.
    func readFileWins() {
        fileWins = workOutFileWins?() ?? FileWins()
    }

    /// The window has closed.
    func stop() {
        watch = nil
        // A name typed and not yet put in is put in as the window closes, as when the field loses focus; a search
        // on its way is dropped with the list.
        if placeIsCity { commitCity(fromReturn: false) }
        dropSuggestions()
    }

    /// A locked row's line: why its control does not take a choice now; nil for a row that takes one.
    func lock(for key: String) -> String? {
        _ = revision
        if store.setAtLaunch(key) { return String(localized: "Set when cozydev was started") }
        let inFile: Bool = switch key {
        case "fontFamily": fileWins.fontFamily != nil
        case "fontSize": fileWins.fontSize != nil
        case "fontThicken": fileWins.fontThicken != nil
        default: false
        }
        return inFile ? String(localized: "Set in your config file") : nil
    }

    private var defaults: UserDefaults { store.defaults }

    private func write(_ value: Any?, _ key: String) {
        store.set(value, for: key)
        revision += 1
    }

    // MARK: Scene

    /// As the scene reads it: a stored choice, else Still when Reduce Motion is on.
    var motion: MotionSetting {
        get {
            _ = revision
            return MotionPolicy.motion(
                stored: defaults.string(forKey: "motion"),
                reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        set { write(newValue.rawValue, "motion") }
    }

    /// What the scenes follow: each window's tabs, or every agent on the Mac.
    var sceneSource: SceneSourceSetting.Source {
        get { _ = revision; return SceneSourceSetting.source(defaults) }
        set { write(newValue.rawValue, SceneSourceSetting.key) }
    }

    var saving: SavingMode {
        get { _ = revision; return MotionPolicy.saving(stored: defaults.string(forKey: "saving")) }
        set { write(newValue.rawValue, "saving") }
    }

    /// Whether the app offers the scene's places outside the terminal: the start at login and the saving mode's line
    /// about them show only then. Set by the app delegate.
    @ObservationIgnored var surfacesOffered = false
    /// Whether the start at login can be changed: never in a run with its own state, which is not the person's app.
    @ObservationIgnored var loginCanChange = true
    /// What the system said when the start at login could not be changed, until the next change.
    private(set) var loginRefusal: String?

    /// Whether the system starts cozydev at login, as it says now.
    var startsAtLogin: Bool {
        get { _ = revision; return LoginItem.isOn }
        set {
            guard loginCanChange else { return }
            loginRefusal = LoginItem.set(newValue)
            revision += 1
        }
    }

    /// Whether the desktop background rests while windows cover its screen: on unless stored off.
    var backgroundRests: Bool {
        get { _ = revision; return defaults.object(forKey: BackgroundSurface.restsKey) as? Bool ?? true }
        set { write(newValue, BackgroundSurface.restsKey) }
    }

    /// The updater's own setting, read and written by the app delegate's closures; nil for a package without an
    /// updater, which has no Updates row.
    @ObservationIgnored var updateChecks: (read: () -> Bool, write: (Bool) -> Void)?

    var hasUpdater: Bool { updateChecks != nil }

    /// Whether the updater looks for a new version once a day.
    var checksForUpdates: Bool {
        get { _ = revision; return updateChecks?.read() ?? false }
        set {
            updateChecks?.write(newValue)
            revision += 1
        }
    }

    /// The line under Place that says which place is in use.
    var placeLine: String {
        _ = revision
        return placeChoice()?.line ?? PlaceChoice(place: Astro.stockholm, source: .fallback).line
    }

    /// The place's controls, set by the app delegate: a city to the feed, Automatic (the city dropped, the location
    /// asked for if it is due), and whether the Mac's location is off for cozydev.
    @ObservationIgnored var setCity: ((String?) -> Void)?
    @ObservationIgnored var chooseCity: ((Place) -> Void)?
    @ObservationIgnored var suggestCities: ((String, @escaping ([CitySuggestion]) -> Void) -> Void)?

    /// The cities offered under the field while a name is typed, nearest first.
    var suggestions: [CitySuggestion] = []
    /// Called when the list under the field comes or goes, so the window can be fitted to it again.
    @ObservationIgnored var placeLinesChanged: (() -> Void)?
    @ObservationIgnored private var suggestWork: DispatchWorkItem?
    /// Counts the searches, so an answer to an older one is dropped.
    @ObservationIgnored private var asked = 0
    /// The name the app put in the field (the stored city, or a pick), which is not searched for until it is edited.
    @ObservationIgnored private var picked: String?

    /// Puts a name in the field that is not the person's typing, so no list comes for it.
    private func showInField(_ name: String) {
        dropSuggestions()
        picked = name
        cityDraft = name
    }

    /// No list, and no search on its way to fill one.
    private func dropSuggestions() {
        suggestWork?.cancel()
        asked += 1
        showSuggestions([])
    }

    /// The field changed: a search a moment after the typing pauses, never one per key.
    func cityTyped() {
        suggestWork?.cancel()
        asked += 1
        let typed = cityDraft
        guard typed != picked else { return }
        // Edited: the same name typed again is searched for, so a namesake can be picked.
        picked = nil
        guard !CitySuggestions.urls(for: typed, country: nil).isEmpty else {
            showSuggestions([])
            return
        }
        let ask = asked
        let work = DispatchWorkItem { [weak self] in
            self?.suggestCities?(typed) { found in
                guard let self, self.asked == ask else { return }
                self.showSuggestions(found)
            }
        }
        suggestWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func showSuggestions(_ found: [CitySuggestion]) {
        let changed = found != suggestions
        suggestions = found
        if changed { placeLinesChanged?() }
    }

    /// A city picked from the list: its place goes to the scene as it is.
    func pick(_ suggestion: CitySuggestion) {
        showInField(suggestion.place.name)
        chooseCity?(suggestion.place)
        revision += 1
    }
    @ObservationIgnored var chooseAutomatic: (() -> Void)?
    @ObservationIgnored var locationDenied: (() -> Bool)?

    /// Chosen in the pane before a city is typed; else a stored city says it.
    private var cityChosen: Bool?
    /// What the city field holds, put in the store on Return or when it loses focus.
    var cityDraft = ""

    var placeIsCity: Bool {
        get { _ = revision; return cityChosen ?? !(defaults.string(forKey: "city") ?? "").isEmpty }
        set {
            cityChosen = newValue
            if newValue {
                showInField(defaults.string(forKey: "city") ?? "")
            } else {
                showInField("")
                chooseAutomatic?()
            }
            revision += 1
        }
    }

    /// The field's text is the city: an empty one drops it, as Automatic does.
    func commitCity(fromReturn: Bool = true) {
        let name = cityDraft.trimmingCharacters(in: .whitespaces)
        // Return with the list showing takes the one of the name typed, else the first; leaving the field takes
        // the name as typed, as before there was a list.
        if fromReturn, let first = suggestions.first {
            pick(suggestions.first { $0.place.name.compare(name, options: .caseInsensitive) == .orderedSame } ?? first)
            return
        }
        dropSuggestions()
        guard name != (defaults.string(forKey: "city") ?? "") else { return }
        if name.isEmpty {
            // No city is Automatic, in the pane as in the scene.
            placeIsCity = false
        } else {
            setCity?(name)
            revision += 1
        }
    }

    /// The line that says the Mac's location is off for cozydev, or nil.
    var locationOffLine: String? {
        _ = revision
        return locationDenied?() == true ? String(localized: "Location is off for cozydev in System Settings") : nil
    }

    // MARK: Text

    private(set) var fileWins = FileWins()

    /// The bounds of the Size row.
    static let sizes: ClosedRange<Double> = 6...36

    /// The family in use: the file's first, else the window's; nil is the built-in face.
    var fontFamily: String? {
        get { _ = revision; return fileWins.fontFamily ?? store.windowValues.fontFamily }
        set { changeText { $0.fontFamily = newValue } }
    }

    /// The size in use: the file's, else the window's, else cozydev's default.
    var fontSize: Double {
        get {
            _ = revision
            if let size = fileWins.fontSize ?? store.windowValues.fontSize { return size }
            return CozyConfig.defaults.first { $0.key == "font-size" }.flatMap { Double($0.value) } ?? 13
        }
        set {
            let size = min(max(newValue.rounded(), Self.sizes.lowerBound), Self.sizes.upperBound)
            guard size != store.windowValues.fontSize else { return }
            changeText { $0.fontSize = size }
        }
    }

    var fontThicken: Bool {
        get { _ = revision; return fileWins.fontThicken ?? store.windowValues.fontThicken ?? false }
        set { changeText { $0.fontThicken = newValue } }
    }

    private func changeText(_ change: (inout WindowValues) -> Void) {
        var values = store.windowValues
        change(&values)
        store.windowValues = values
        revision += 1
    }

    /// The installed families of fixed width, by name, read the first time the Text pane asks.
    @ObservationIgnored private(set) lazy var fixedPitchFamilies: [String] = {
        let manager = NSFontManager.shared
        return manager.availableFontFamilies.filter { family in
            guard let first = manager.availableMembers(ofFontFamily: family)?.first, first.count > 3,
                  let traits = (first[3] as? NSNumber)?.uintValue else { return false }
            return NSFontTraitMask(rawValue: traits).contains(.fixedPitchFontMask)
        }
    }()

    var textColumns: Int {
        get { _ = revision; return TextWidth.current(defaults).maxColumns }
        set { write(newValue, TextWidth.columnsKey) }
    }

    var sceneGap: Double {
        get { _ = revision; return Double(TextWidth.current(defaults).sceneGap) }
        set { write(newValue, TextWidth.gapKey) }
    }

    // MARK: Tabs

    var tabLook: TabLook {
        get { _ = revision; return TabLook.current(defaults) }
        set { write(newValue.rawValue, TabLook.key) }
    }

    var tabRowGlass: Bool {
        get { _ = revision; return TabRowStyle.current(defaults) == .glassRow }
        set { write(newValue, TabRowStyle.glassKey) }
    }

    // MARK: Claude Code

    /// The file as the switches last found it: read when the pane is shown, and while it is the one showing, when
    /// cozydev becomes active (`readClaude`), never on a timer.
    private(set) var claudeRows: (tools: ClaudeOffer.Row, context: ClaudeOffer.Row) = (.off, .off)
    private(set) var contextSwitchable = false
    private(set) var claudeColorsRow: ClaudeColors.Row = .off
    /// Codex's hooks file as its switch last found it, read with Claude Code's settings.
    private(set) var codexRow: AgentRow.Codex = .off

    /// Reads Claude Code's settings and Codex's hooks file again, so a switch shows the file and not an answer once
    /// given.
    func readClaude() {
        let linesBefore = (claudeRows.context == .takenOver, claudeToolsLines, codexLines)
        claudeRows = claude.rows
        contextSwitchable = claude.contextSwitchable
        claudeColorsRow = claude.colorsRow
        codexRow = claude.codexRow
        if linesBefore != (claudeRows.context == .takenOver, claudeToolsLines, codexLines) { claudeLinesChanged?() }
    }

    /// The tools' switch, and the context's below. A refused write leaves the switch as the file is, and the by-hand
    /// alert says why and what to add or take out instead. Hooks an older cozydev wrote show as on.
    var claudeTools: Bool {
        get { claudeRows.tools == .on || claudeRows.tools == .onWithMore }
        set { switchClaude(.tools, newValue) }
    }

    /// The hooks in the file are an older cozydev's: the row offers the new signals.
    var claudeNewSignals: Bool { claudeRows.tools == .onWithMore }

    /// The row's "Turn on" beside "New signals are available".
    func turnOnNewSignals() {
        let refusal = claude.turnOnNewSignals()
        readClaude()
        guard let refusal else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.claude.showRefusal(refusal, of: .tools, turningOn: true, on: self.window)
        }
    }

    /// The lines under the tools' switch: the file it writes, and the new signals when there are some.
    var claudeToolsLines: [String] {
        [HookInstaller.toolsCaption(claude.displayPath)]
            + (claudeNewSignals ? [String(localized: "New signals are available")] : [])
    }

    /// Codex's switch: on while the hooks are in the file, approved or not.
    var codex: Bool {
        get { codexRow == .on || codexRow == .waitingForApproval }
        set { switchClaude(.codex, newValue) }
    }

    /// The lines under Codex's switch: the file and the approval, and the wait for it until Codex runs the hooks.
    var codexLines: [String] {
        [claude.codexCaption]
            + (codexRow == .waitingForApproval ? [String(localized: "Waiting for you to approve the hooks in Codex")] : [])
    }

    var claudeContext: Bool {
        get { claudeRows.context == .on }
        set { switchClaude(.context, newValue) }
    }

    /// The colours' switch: Claude Code's theme set to cozydev's, with the colours in use, or the theme that stood
    /// before put back.
    var claudeColors: Bool {
        get { claudeColorsRow == .on }
        set { switchClaude(.colors, newValue) }
    }

    /// The line under the colours' switch, naming the themes folder.
    var claudeColorsLine: String { claude.colorsCaption }

    /// "Reconnect": the wrap put back over the status line that took over.
    func reconnectClaudeContext() { switchClaude(.context, true) }

    private func switchClaude(_ which: HookInstaller.Switch, _ on: Bool) {
        let refusal: String?
        switch which {
        case .tools: refusal = claude.setTools(on)
        case .context: refusal = claude.setContext(on)
        case .codex: refusal = claude.setCodex(on)
        case .colors:
            let look = claude.lookInUse()
            refusal = claude.setColors(on, look: look.colors, ink: look.ink)
        }
        readClaude()
        guard let refusal else { return }
        // After SwiftUI has finished with the click, so the alert is not begun inside the binding's write.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.claude.showRefusal(refusal, of: which, turningOn: on, on: self.window)
        }
    }

    var agentNotifications: Bool {
        get { _ = revision; return AgentNotificationSetting.isOn(defaults) }
        set { write(newValue, AgentNotificationSetting.key) }
    }
}
