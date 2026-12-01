import AppKit
import CozyCore
import Observation
import SceneEngine
import TerminalKit

/// What the Look pane shows and changes: the part of the day, the eleven wells and their locks, the gate's line, the
/// part's two sliders, and the preview. Every value is read from the store and every change written through it, so
/// the pane, the remote's `setting` and the windows follow the same keys; the windows take the colours through the
/// app's reload and the tune through the scene, each at the app's pace.
///
/// The preview (the mute surface and its child, the still's scene and the sample file) exists only while the pane is
/// the one shown in an open window: the window's controller says `show` and `hide`. In between, only what changes
/// is made again: a picture for the pane being shown, the part, the theme shown and the sky's slider; the rim alone
/// for the shadow's slider; the sample written and printed again for a new dim text or accent, a new grid or a new
/// background. A palette colour needs neither, as the surface takes the app's palette with every tab.
@Observable final class LookModel {
    @ObservationIgnored let store: SettingsStore
    /// Claude Code's switch, which the pane's top line turns on.
    @ObservationIgnored let settings: SettingsModel
    /// Where the child's script is kept: the state folder.
    @ObservationIgnored private let stateFolder: URL

    /// A colour asked for a well, through the gate, as the app takes it. Set by the app delegate.
    @ObservationIgnored var gate: ((LookRole, RGB) -> Verdict?)?
    /// The background in effect and what the person's side decides of the colours, as last worked out. Set by the
    /// app delegate.
    @ObservationIgnored var inEffect: (() -> (ink: RGB, file: FileColors, code: RGB?))?
    /// A preview's terminal running the script over the sample. Set by the app delegate.
    @ObservationIgnored var makeSurface: ((_ script: URL, _ sample: URL) -> TerminalSurfaceView?)?
    /// A still scene of the theme the windows show, or nil when they show ink. Set by the app delegate.
    @ObservationIgnored var stillScene: (() -> StillScene?)?
    /// The day and the place a picture is made for, read when it is made. Set by the app delegate.
    @ObservationIgnored var now: (() -> Date)?
    @ObservationIgnored var place: (() -> Place)?
    /// The title of the theme the windows show, or nil for another doc or ink. Set by the app delegate.
    @ObservationIgnored var themeTitle: (() -> String?)?
    /// Called when the pane gains or loses its line on top, so the window can be fitted to it again. Set by the
    /// window's controller.
    @ObservationIgnored var linesChanged: (() -> Void)?

    /// Bumped whenever something the pane shows changes, so every value read through it is read again.
    private var revision = 0
    /// The gate's line after the last colour a well was given, or nil.
    private(set) var note: String?
    /// The preview while the pane is shown, else nil.
    private(set) var preview: LookPreview?

    @ObservationIgnored private var watch: AnyObject?
    @ObservationIgnored private var scene: StillScene?
    @ObservationIgnored private var picture: SceneStill?
    @ObservationIgnored private var sample: URL?
    /// What the sample and the picture were last made with, so only a change makes them again.
    @ObservationIgnored private var printed: (colors: LookColors, ink: RGB, grid: Grid)?
    @ObservationIgnored private var pictured: (part: DayPart, sky: [DayPart: Double])?
    /// When the surface in the preview was made, so one that ends at once is not made again and again.
    @ObservationIgnored private var surfaceMade = Date.distantPast

    private struct Grid: Equatable {
        var columns: Int
        var rows: Int
    }

    init(store: SettingsStore, settings: SettingsModel, stateFolder: URL) {
        self.store = store
        self.settings = settings
        self.stateFolder = stateFolder
    }

    // MARK: Shown and hidden

    /// The pane is the one shown in an open window: the preview is made, and the keys heard until `hide`.
    func show() {
        guard preview == nil else { return }
        settings.readClaude()
        watch = store.observe(LookValues.colorKeys + LookValues.tuneKeys + [LookValues.partKey]) { [weak self] _ in
            guard Thread.isMainThread else {
                DispatchQueue.main.async { self?.changed() }
                return
            }
            self?.changed()
        }
        let preview = LookPreview()
        preview.onLayout = { [weak self] in self?.gridChanged() }
        self.preview = preview
        scene = stillScene?()
        printed = nil
        pictured = nil
        note = nil
        newSurface()
        makePicture()
        revision += 1
    }

    /// The pane was left or its window closed: the surface and its child, the still's scene, the picture and the
    /// sample are let go. Safe to call twice.
    func hide() {
        watch = nil
        guard let preview else { return }
        preview.letGo()
        self.preview = nil
        scene = nil
        picture = nil
        printed = nil
        pictured = nil
        if let sample { try? FileManager.default.removeItem(at: sample) }
        sample = nil
    }

    /// The windows show another theme: a new still scene and a new picture, while the pane is shown.
    func themeChanged() {
        guard preview != nil else { return }
        scene = stillScene?()
        pictured = nil
        makePicture()
        revision += 1
    }

    /// The app has a new config: the wells may be held against another background, and a new background is a new
    /// sample and a new ground under the picture.
    func configChanged() {
        guard preview != nil else { return }
        revision += 1
        printIfNeeded()
        preview?.ink = ink
    }

    /// The person's side was read again (the window opened or the person reloaded): the locks may differ.
    func fileChanged() {
        revision += 1
    }

    private func changed() {
        guard preview != nil else { return }
        revision += 1
        printIfNeeded()
        let tune = store.look.tune
        if pictured?.part != part || pictured?.sky != tune.skyDim {
            makePicture()
        } else if let picture {
            preview?.surface?.setRim(alpha: picture.rim(with: tune))
        }
    }

    // MARK: The wells

    /// The colour a well shows: the file's for a locked well, else the one drawn.
    func color(of role: LookRole) -> RGB {
        _ = revision
        let (ink, file, code) = effect
        if let decided = role.decidedBy.flatMap(file.decides) { return decided }
        return LookGate.held(store.look.colors, ink: ink, codeInEffect: code)[role]
    }

    func isLocked(_ role: LookRole) -> Bool {
        _ = revision
        return LookPaneRules.lock(role, file: effect.file)
    }

    /// A colour from a well: through the gate, then stored; the well then shows what was taken, and the note says
    /// what the gate did. A locked well takes nothing.
    func choose(_ asked: RGB, for role: LookRole) {
        guard !isLocked(role), let verdict = gate?(role, asked) else { return }
        note = LookPaneRules.note(verdict, title: role.title)
        if verdict.taken != color(of: role) { store.set(verdict.taken.hex, for: role.key) }
        revision += 1
    }

    /// Every colour and both sliders of all four parts back to cozydev's.
    func reset() {
        store.resetLook()
        note = nil
        revision += 1
    }

    // MARK: The part and its sliders

    var part: DayPart {
        get {
            _ = revision
            return store.defaults.string(forKey: LookValues.partKey).flatMap(DayPart.init(rawValue:)) ?? .day
        }
        set {
            guard newValue != part else { return }
            store.set(newValue.rawValue, for: LookValues.partKey)
            revision += 1
        }
    }

    /// The sky's dimming for the part, 0 (as the theme draws it) to 0.5, in steps of 0.05.
    var sky: Double {
        get { _ = revision; return store.look.tune.skyDim[part] ?? 0 }
        set { setTune(LookValues.skyKey(part), newValue, in: LookValues.skyRange, now: sky) }
    }

    /// The shadow added behind the text for the part, 0 to 1, in steps of 0.05.
    var shadow: Double {
        get { _ = revision; return store.look.tune.shadow[part] ?? 0 }
        set { setTune(LookValues.shadowKey(part), newValue, in: LookValues.shadowRange, now: shadow) }
    }

    /// Stored only when the step it lands on differs, so a drag writes a value a step.
    private func setTune(_ key: String, _ value: Double, in range: ClosedRange<Double>, now: Double) {
        let stepped = min(max((value / 0.05).rounded() * 0.05, range.lowerBound), range.upperBound)
        guard abs(stepped - now) > 1e-9 else { return }
        store.set(stepped == 0 ? nil : stepped, for: key)
        revision += 1
    }

    // MARK: Claude Code and the theme

    /// Whether Claude Code takes cozydev's colours through its theme.
    var claudeUsesCozydevs: Bool { settings.claudeColors }

    /// "Use cozydev's": the switch of the Claude Code pane turned on, with its consent and its refusal.
    func useCozydevs() {
        settings.claudeColors = true
    }

    /// The line beside the parts, or nil when the windows show no theme of the catalogue.
    var themeLine: String? {
        _ = revision
        return themeTitle?().map { LookPaneRules.themeLine(title: $0, claudeUsesCozydevs: claudeUsesCozydevs) }
    }

    // MARK: The preview

    private var effect: (ink: RGB, file: FileColors, code: RGB?) {
        inEffect?() ?? (LookPalette.ink, FileColors(), nil)
    }

    private var ink: RGB { effect.ink }

    /// The colours the sample carries: those drawn.
    private var drawn: LookColors { LookGate.held(store.look.colors, ink: ink, codeInEffect: effect.code) }

    /// A surface in the preview, its sample written first for the grid it will have.
    private func newSurface() {
        guard let preview else { return }
        guard let script = Self.writeScript(in: stateFolder) else { return }
        let sample = sample ?? Self.sampleURL(for: stateFolder)
        self.sample = sample
        printed = nil
        write(grid: Grid(columns: 0, rows: 0))
        guard let surface = makeSurface?(script, sample) else { return }
        surfaceMade = Date()
        surface.onGridChange = { [weak self] in self?.gridChanged() }
        surface.onEnded = { [weak self] in self?.surfaceEnded() }
        preview.ink = ink
        preview.surface = surface
        if let picture { surface.setRim(alpha: picture.rim(with: store.look.tune)) }
    }

    /// The child ended or the surface could not start: a new one, unless the last one ended within a second of being
    /// made.
    private func surfaceEnded() {
        guard let preview, Date().timeIntervalSince(surfaceMade) >= 1 else { return }
        preview.surface = nil
        newSurface()
    }

    /// A new grid is a new sample, printed again; the same grid told again (every frame of a live resize) is not.
    private func gridChanged() {
        guard let grid = preview?.surface?.gridSize, grid.columns > 0, grid.rows > 0 else { return }
        let now = Grid(columns: grid.columns, rows: grid.rows)
        guard now != printed?.grid else { return }
        write(grid: now)
        preview?.surface?.printAgain()
    }

    /// A new dim text, accent or background: the sample written and printed again.
    private func printIfNeeded() {
        guard let printed, printed.grid.columns > 0 else { return }
        let colors = drawn, ink = ink
        guard printed.ink != ink || LookPaneRules.needsNewBytes(from: printed.colors, to: colors) else { return }
        write(grid: printed.grid)
        preview?.surface?.printAgain()
    }

    /// The sample for `grid`, only the owner's, in place of the one before.
    private func write(grid: Grid) {
        guard let sample else { return }
        let colors = drawn, ink = ink
        let bytes = LookSample.bytes(columns: grid.columns, rows: grid.rows, colors: colors, ink: ink)
        guard FileManager.default.createFile(
            atPath: sample.path, contents: Data(bytes.utf8), attributes: [.posixPermissions: 0o600])
        else {
            FileHandle.standardError.write(Data("cozydev: the Look pane's sample could not be written\n".utf8))
            return
        }
        printed = (colors, ink, grid)
    }

    /// The still of the part for the theme shown, at a moment that shows the part, the look's tune applied, and the
    /// rim of the text over it.
    private func makePicture() {
        guard let preview else { return }
        let tune = store.look.tune
        pictured = (part, tune.skyDim)
        let size = LookPreview.size
        let at = place?() ?? Astro.stockholm
        let date = DayParts.previewMoment(part, now: now?() ?? Date(), place: at)
        picture = scene?.picture(
            width: Int(size.width), height: Int(size.height), date: date, place: at, tune: tune,
            textRight: Double(LookPreview.textWidth))
        preview.still = picture?.image
        if let picture { preview.surface?.setRim(alpha: picture.rim(with: tune)) }
    }

    /// The sample's place in the temporary folder: one name for each state folder, so an app that was killed while
    /// the pane was shown leaves one file at most, which the next showing writes over.
    private static func sampleURL(for stateFolder: URL) -> URL {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in stateFolder.standardizedFileURL.path.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-look-\(String(hash, radix: 16)).txt")
    }

    /// The child's script, `preview/print` in the state folder, both only the owner's, written when it is missing or
    /// holds another text, and kept: an app that is killed leaves nothing of it in the temporary folder.
    private static func writeScript(in stateFolder: URL) -> URL? {
        let folder = stateFolder.appendingPathComponent("preview", isDirectory: true)
        let script = folder.appendingPathComponent("print")
        let text = Data(LookSample.script.utf8)
        let manager = FileManager.default
        do {
            try manager.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            if manager.contents(atPath: script.path) != text {
                try text.write(to: script, options: .atomic)
            }
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        } catch {
            FileHandle.standardError.write(Data("cozydev: the Look pane's script could not be written in \(folder.path): \(error)\n".utf8))
            return nil
        }
        return script
    }
}

extension LookRole {
    /// The well's name in the pane, and in the gate's line.
    var title: String {
        switch self {
        case .text: String(localized: "Text")
        case .dim: String(localized: "Dim text")
        case .accent: String(localized: "Accent")
        case .blue: String(localized: "Paths, prompts and choices")
        case .done: String(localized: "Done")
        case .warning: String(localized: "Warning")
        case .error: String(localized: "Error")
        case .plan: String(localized: "Plan mode")
        case .accept: String(localized: "Accept edits and shell mode")
        case .added: String(localized: "Added rows")
        case .removed: String(localized: "Removed rows")
        }
    }
}

extension DayPart {
    var title: String {
        switch self {
        case .dawn: String(localized: "Dawn")
        case .day: String(localized: "Day")
        case .dusk: String(localized: "Dusk")
        case .night: String(localized: "Night")
        }
    }
}
