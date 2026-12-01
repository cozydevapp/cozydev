// The runtime callbacks, the clipboard handling, the action dispatch and the
// shell escape are ported from Ghostty's macOS app:
// macos/Sources/Ghostty/Ghostty.App.swift,
// macos/Sources/Helpers/Extensions/NSPasteboard+Extension.swift and
// macos/Sources/Ghostty/Ghostty.Shell.swift, at the tag in ghostty/VERSION. Ghostty is MIT licensed; see THIRD_PARTY_NOTICES.md.
import AppKit
import CozyCore
import GhosttyKit
import UniformTypeIdentifiers

public protocol TerminalAppDelegate: AnyObject {
    func terminal(_ surface: TerminalSurfaceView, emitted event: TerminalEvent)
    func terminalAppRequestedNewWindow()
    func terminalAppRequestedQuit()
    /// Ghostty's reload_config: soft hands it the config the app has, otherwise the file is read again.
    func terminalAppRequestedReloadConfig(soft: Bool)
    /// Ghostty's open_config.
    func terminalAppRequestedOpenConfig()
}

/// The one Ghostty app of the process. It owns the config it was last given,
/// makes the surfaces and turns Ghostty's actions into `TerminalEvent`s.
public final class TerminalApp {
    public weak var delegate: TerminalAppDelegate?

    /// Told after each config this app is given with `update`, for what shows the config's keys.
    public var onConfigChange: (() -> Void)?

    /// The key the config in use binds to a Ghostty action, as a menu shows it.
    public func menuKey(for action: String) -> MenuKey? { config.menuKey(for: action) }

    private var config: GhosttyConfig
    private(set) var app: ghostty_app_t!
    private var observers: [NSObjectProtocol] = []

    /// Every surface made here that is still alive, for app-wide settings.
    private let surfaces = NSHashTable<TerminalSurfaceView>.weakObjects()

    /// The alpha of the dark rim Ghostty draws round every glyph, from 0 (no
    /// rim) to 1, so text stays readable over the scene.
    public private(set) var glyphRimAlpha: Double = 0.9

    public var diagnostics: [String] { config.diagnostics }

    /// A colour key of the config in use, `foreground` or `background`.
    public func color(_ key: String) -> RGB? { config.color(key) }

    /// Colour `index` of the config in use's palette.
    public func paletteColor(_ index: Int) -> RGB? { config.paletteColor(index) }

    /// How many of the surfaces made here would end a running program if
    /// the app quit now. Only this app's own list is walked, not every
    /// surface Ghostty has, so what asks at quit is what cozydev counts.
    public var surfacesAskingAtQuit: Int {
        surfaces.allObjects.filter(\.needsConfirmClose).count
    }

    /// True when quitting would end a running program.
    public var needsConfirmQuit: Bool { surfacesAskingAtQuit > 0 }

    public var quitAfterLastWindowClosed: Bool {
        config.bool("quit-after-last-window-closed") ?? false
    }

    /// `GhosttyRuntime.prepare` must have run with the bundle's resources
    /// before the config was made; the executable does that first thing.
    public init(config: GhosttyConfig) {
        self.config = config

        var runtime = ghostty_runtime_config_s()
        runtime.userdata = Unmanaged.passUnretained(self).toOpaque()
        // Ghostty keeps its selection on a pasteboard of its own, so that
        // selecting text never replaces what the user copied.
        runtime.supports_selection_clipboard = true
        runtime.wakeup_cb = { userdata in TerminalApp.wakeup(userdata) }
        runtime.action_cb = { app, target, action in
            TerminalApp.action(app, target: target, action: action)
        }
        runtime.read_clipboard_cb = { userdata, location, state, mimes, mimesLen, list in
            TerminalApp.readClipboard(
                userdata, location: location, state: state,
                mimes: mimes, mimesLen: mimesLen, list: list)
        }
        runtime.confirm_read_clipboard_cb = { userdata, confirm, state, request in
            TerminalApp.confirmReadClipboard(userdata, confirm: confirm, state: state, request: request)
        }
        runtime.write_clipboard_cb = { userdata, location, content, len, confirm in
            TerminalApp.writeClipboard(userdata, location: location, content: content, len: len, confirm: confirm)
        }
        runtime.close_surface_cb = { userdata, processAlive in
            TerminalApp.closeSurface(userdata, processAlive: processAlive)
        }
        guard let app = ghostty_app_new(&runtime, config.raw) else {
            fatalError("ghostty_app_new failed")
        }
        self.app = app
        ghostty_app_set_focus(app, NSApp.isActive)

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.setFocused(true) })
        observers.append(center.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.setFocused(false) })
        // A new keyboard layout means Ghostty reloads its key mapping.
        observers.append(center.addObserver(
            forName: NSTextInputContext.keyboardSelectionDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            ghostty_app_keyboard_changed(self.app)
        })
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        ghostty_app_free(app)
    }

    /// A new config for the app and every open surface, the ones in tabs not
    /// selected too: Ghostty rebuilds each surface's font grid and colours and
    /// redraws it. Ghostty clones what it is given, so only this one config is
    /// kept, for what the app reads from it. Never call it from inside
    /// Ghostty's action callback, which runs while Ghostty holds the app.
    public func update(_ config: GhosttyConfig) {
        self.config = config
        ghostty_app_update_config(app, config.raw)
        onConfigChange?()
    }

    /// Hands Ghostty the config the app already has again, with nothing read anew.
    public func reapplyConfig() {
        ghostty_app_update_config(app, config.raw)
    }

    /// A new surface, not yet in a window. With a source it inherits what
    /// Ghostty's config lets that context inherit: the directory by
    /// `tab-inherit-working-directory` or `window-inherit-working-directory`,
    /// and the font size by `window-inherit-font-size`, which Ghostty applies
    /// to tabs and windows alike. The `environment` pairs are added to the
    /// child's environment, over Ghostty's own. `firstInput` is typed into the
    /// new terminal once its shell is up, as if the person had typed it.
    /// A `command` runs in place of the shell: Ghostty hands it to
    /// `/bin/bash -c "exec -l <command>"` under `login`, so it is one program
    /// and its arguments, shell-escaped, never a line of shell. Ghostty then
    /// waits after it ends, with its "Process exited" line.
    public func makeSurface(
        workingDirectory: String?,
        inheritingFrom source: TerminalSurfaceView?,
        context: SurfaceContext,
        environment: [String: String] = [:],
        firstInput: String? = nil,
        command: String? = nil
    ) -> TerminalSurfaceView {
        var fontSize: Float = 0
        var directory = workingDirectory
        let ghosttyContext = context == .tab ? GHOSTTY_SURFACE_CONTEXT_TAB : GHOSTTY_SURFACE_CONTEXT_WINDOW
        if let inherited = source?.surface {
            let config = ghostty_surface_inherited_config(inherited, ghosttyContext)
            fontSize = config.font_size
            if directory == nil, let dir = config.working_directory {
                directory = String(cString: dir)
            }
        }
        let view = TerminalSurfaceView(
            terminal: self, workingDirectory: directory, fontSize: fontSize, context: ghosttyContext,
            environment: environment, firstInput: firstInput, command: command)
        surfaces.add(view)
        view.setGlyphRim(alpha: glyphRimAlpha)
        return view
    }

    /// A preview's terminal, not yet in a window: its command is the script at
    /// `script`, run with `COZYDEV_SAMPLE` naming `sample` in its environment
    /// and its folder as the working directory, so its child prints the
    /// sample and waits. It is mute (`TerminalSurfaceView.isMute`) and is not
    /// in this app's list of surfaces, so the scene's rim never reaches it,
    /// it is no tab, and `surfacesAskingAtQuit` does not count it. It starts
    /// with the rim the app has now; `setRim(alpha:)` sets its own. Nothing
    /// rests on Ghostty's `wait-after-command`, which an update of the
    /// config takes from the surface: the child does not end.
    /// `fontSize` in points, or 0 for the config's.
    public func makePreviewSurface(script: URL, sample: URL, fontSize: Float = 0) -> TerminalSurfaceView {
        let view = TerminalSurfaceView(
            terminal: self, workingDirectory: script.deletingLastPathComponent().path, fontSize: fontSize,
            context: GHOSTTY_SURFACE_CONTEXT_WINDOW, environment: ["COZYDEV_SAMPLE": sample.path],
            command: Self.command(running: script.path), mute: true)
        view.setRim(alpha: glyphRimAlpha)
        return view
    }

    /// The line that runs the script at `path` through `/bin/sh`: the path as
    /// one word, and a newline. A script of the bundle may have lost its
    /// executable bit on the way, so it is never run by its own mode.
    public static func line(runningScript path: String) -> String {
        "/bin/sh " + Shell.escape(path) + "\n"
    }

    /// The program at `path` as a surface's `command`: the path as one word.
    public static func command(running path: String) -> String {
        Shell.escape(path)
    }

    /// Sets the glyph rim's alpha on every live surface and every new one.
    /// It reaches Ghostty's renderer alone and leaves the config untouched,
    /// so it is cheap enough to follow the scene. Each change still redraws
    /// every surface in full, so an unchanged value is not sent again.
    public func setGlyphRim(alpha: Double) {
        let clamped = alpha.isNaN ? 0 : min(max(alpha, 0), 1)
        guard clamped != glyphRimAlpha else { return }
        glyphRimAlpha = clamped
        for view in surfaces.allObjects { view.setGlyphRim(alpha: glyphRimAlpha) }
    }

    /// Whether the app is frontmost. The app follows activation by itself.
    public func setFocused(_ focused: Bool) {
        ghostty_app_set_focus(app, focused)
    }

    // MARK: Callbacks

    private static func wakeup(_ userdata: UnsafeMutableRawPointer?) {
        guard let userdata else { return }
        let terminal = Unmanaged<TerminalApp>.fromOpaque(userdata).takeUnretainedValue()
        // Wakeups come from any thread; the app ticks on the main one.
        DispatchQueue.main.async { ghostty_app_tick(terminal.app) }
    }

    private static func surfaceView(fromUserdata userdata: UnsafeMutableRawPointer?) -> TerminalSurfaceView? {
        guard let userdata else { return nil }
        return Unmanaged<TerminalSurfaceView>.fromOpaque(userdata).takeUnretainedValue()
    }

    private static func surfaceView(from surface: ghostty_surface_t?) -> TerminalSurfaceView? {
        guard let surface else { return nil }
        return surfaceView(fromUserdata: ghostty_surface_userdata(surface))
    }

    private static func closeSurface(_ userdata: UnsafeMutableRawPointer?, processAlive: Bool) {
        guard let view = surfaceView(fromUserdata: userdata) else { return }
        view.terminal?.emit(.closeRequested(processAlive: processAlive), from: view)
    }

    /// Hands an event to the delegate on the main queue, never inside the
    /// callback itself: the delegate may close the surface, and Ghostty must
    /// not have that surface freed under it while it is still dispatching.
    /// A mute surface's events are dropped here, all but a change of cell
    /// size, which is told to its `onGridChange`, and its end, which is told
    /// to its `onEnded`.
    func emit(_ event: TerminalEvent, from view: TerminalSurfaceView, before: ((TerminalSurfaceView) -> Void)? = nil) {
        DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view else { return }
            guard !view.isMute else {
                switch event {
                case .cellSizeChanged: view.onGridChange?()
                case .closeRequested, .childExited: view.onEnded?()
                default: break
                }
                return
            }
            before?(view)
            self.delegate?.terminal(view, emitted: event)
        }
    }

    /// Like `emit(_:from:before:)`, but the event is made on the main queue
    /// by `making`, which returns nil to send nothing. Lets a flood of one
    /// kind of event hand over its newest value when the block runs.
    func emit(from view: TerminalSurfaceView, making: @escaping (TerminalSurfaceView) -> TerminalEvent?) {
        DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view else { return }
            guard !view.isMute else { return }
            guard let event = making(view) else { return }
            self.delegate?.terminal(view, emitted: event)
        }
    }

    private func onMain(_ body: @escaping (TerminalApp) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            body(self)
        }
    }

    // MARK: Actions

    /// Every Ghostty action cozydev answers, in one switch. An action
    /// answered with false lets Ghostty fall back to its own behaviour.
    private static func action(
        _ app: ghostty_app_t?,
        target: ghostty_target_s,
        action: ghostty_action_s
    ) -> Bool {
        guard let app, let userdata = ghostty_app_userdata(app) else { return false }
        let terminal = Unmanaged<TerminalApp>.fromOpaque(userdata).takeUnretainedValue()
        let view: TerminalSurfaceView? = target.tag == GHOSTTY_TARGET_SURFACE
            ? surfaceView(from: target.target.surface)
            : nil

        // Actions that need no surface.
        switch action.tag {
        case GHOSTTY_ACTION_QUIT:
            terminal.onMain { $0.delegate?.terminalAppRequestedQuit() }
            return true
        case GHOSTTY_ACTION_NEW_WINDOW where view == nil,
             GHOSTTY_ACTION_NEW_TAB where view == nil:
            terminal.onMain { $0.delegate?.terminalAppRequestedNewWindow() }
            return true
        case GHOSTTY_ACTION_RELOAD_CONFIG:
            let soft = action.action.reload_config.soft
            terminal.onMain { $0.delegate?.terminalAppRequestedReloadConfig(soft: soft) }
            return true
        case GHOSTTY_ACTION_OPEN_CONFIG:
            terminal.onMain { $0.delegate?.terminalAppRequestedOpenConfig() }
            return true
        default:
            break
        }

        guard let view else { return false }
        let emit = { (event: TerminalEvent) in terminal.emit(event, from: view) }

        switch action.tag {
        case GHOSTTY_ACTION_NEW_WINDOW:
            emit(.newWindow)

        case GHOSTTY_ACTION_NEW_TAB:
            emit(.newTab)

        case GHOSTTY_ACTION_CLOSE_TAB:
            guard action.action.close_tab_mode == GHOSTTY_ACTION_CLOSE_TAB_MODE_THIS else { return false }
            emit(.closeTab)

        case GHOSTTY_ACTION_CLOSE_WINDOW:
            emit(.closeWindow)

        case GHOSTTY_ACTION_GOTO_TAB:
            let raw = action.action.goto_tab.rawValue
            let target: TabTarget
            switch raw {
            case GHOSTTY_GOTO_TAB_PREVIOUS.rawValue: target = .previous
            case GHOSTTY_GOTO_TAB_NEXT.rawValue: target = .next
            case GHOSTTY_GOTO_TAB_LAST.rawValue: target = .last
            case 1...: target = .index(Int(raw))
            default: return false
            }
            emit(.gotoTab(target))

        case GHOSTTY_ACTION_MOVE_TAB:
            emit(.moveTab(by: Int(action.action.move_tab.amount)))

        case GHOSTTY_ACTION_PROMPT_TITLE:
            // cozydev names tabs, not single surfaces, so both kinds ask for
            // the tab's name.
            emit(.promptTabTitle)

        case GHOSTTY_ACTION_SET_TITLE:
            guard let title = string(action.action.set_title.title) else { return false }
            if view.pendingTitle.put(title) {
                terminal.emit(from: view) { view in
                    guard let title = view.pendingTitle.take() else { return nil }
                    view.title = title
                    return .titleChanged(title)
                }
            }

        case GHOSTTY_ACTION_PWD:
            guard let pwd = string(action.action.pwd.pwd) else { return false }
            if view.pendingPwd.put(pwd) {
                terminal.emit(from: view) { view in
                    guard let pwd = view.pendingPwd.take() else { return nil }
                    view.pwd = pwd
                    return .pwdChanged(pwd)
                }
            }

        case GHOSTTY_ACTION_OPEN_URL:
            // Always answered: a false here makes Ghostty open the URL with
            // its own unrestricted opener.
            let v = action.action.open_url
            if let url = openURL(v) { emit(.openURL(url)) }

        case GHOSTTY_ACTION_MOUSE_SHAPE:
            let shape = mouseShape(action.action.mouse_shape)
            terminal.emit(.mouseShape(shape), from: view) { $0.setMouseShape(shape) }

        case GHOSTTY_ACTION_MOUSE_VISIBILITY:
            let hidden = action.action.mouse_visibility == GHOSTTY_MOUSE_HIDDEN
            DispatchQueue.main.async { NSCursor.setHiddenUntilMouseMoves(hidden) }

        case GHOSTTY_ACTION_DESKTOP_NOTIFICATION:
            let n = action.action.desktop_notification
            emit(.notification(title: string(n.title) ?? "", body: string(n.body) ?? ""))

        case GHOSTTY_ACTION_PROGRESS_REPORT:
            emit(.progress(progress(action.action.progress_report)))

        case GHOSTTY_ACTION_PROGRAM_STATUS:
            // The strings live only during this callback, so the event is
            // made here and not on the main queue.
            emit(programStatusEvent(action.action.program_status))

        case GHOSTTY_ACTION_START_SEARCH:
            emit(.searchStarted(string(action.action.start_search.needle) ?? ""))

        case GHOSTTY_ACTION_END_SEARCH:
            emit(.searchEnded)

        case GHOSTTY_ACTION_SEARCH_TOTAL:
            let total = action.action.search_total.total
            emit(.searchTotal(total >= 0 ? Int(total) : nil))

        case GHOSTTY_ACTION_SEARCH_SELECTED:
            let selected = action.action.search_selected.selected
            emit(.searchSelected(selected >= 0 ? Int(selected) : nil))

        case GHOSTTY_ACTION_CELL_SIZE:
            emit(.cellSizeChanged)

        case GHOSTTY_ACTION_KEY_SEQUENCE:
            // While a sequence waits for its next key, that key is not
            // offered to the menu first.
            let active = action.action.key_sequence.active
            DispatchQueue.main.async { [weak view] in view?.keySequenceActive = active }

        case GHOSTTY_ACTION_SHOW_CHILD_EXITED:
            // Told, but answered false: cozydev has no exit banner of its
            // own, so Ghostty writes its message into the terminal and then
            // closes the surface unless the exit looked abnormal.
            emit(.childExited(code: action.action.child_exited.exit_code))
            return false

        default:
            return false
        }
        return true
    }

    private static func string(_ pointer: UnsafePointer<CChar>?) -> String? {
        pointer.map { String(cString: $0) }
    }

    private static func openURL(_ v: ghostty_action_open_url_s) -> URL? {
        guard let pointer = v.url else { return nil }
        let bytes = UnsafeRawBufferPointer(start: pointer, count: Int(v.len))
        let text = String(decoding: bytes, as: UTF8.self)
        // A value without a scheme is a file path, as in Ghostty.
        if let url = URL(string: text), url.scheme != nil { return url }
        return URL(fileURLWithPath: NSString(string: text).standardizingPath)
    }

    private static func mouseShape(_ shape: ghostty_action_mouse_shape_e) -> MouseShape {
        switch shape {
        case GHOSTTY_MOUSE_SHAPE_TEXT, GHOSTTY_MOUSE_SHAPE_VERTICAL_TEXT: return .text
        case GHOSTTY_MOUSE_SHAPE_POINTER: return .pointer
        case GHOSTTY_MOUSE_SHAPE_DEFAULT: return .arrow
        default: return .other
        }
    }

    /// An OSC 7501 report or an OSC 133 prompt start. Ghostty's parser has
    /// already read `kind` only with `blocked` and `progress` only with
    /// `working` and `blocked`; the kind is dropped here too, so the rule
    /// holds whatever the C side sends.
    static func programStatusEvent(_ v: ghostty_action_program_status_s) -> TerminalEvent {
        if v.event == GHOSTTY_PROGRAM_STATUS_PROMPT_START { return .promptStarted }
        let state: ProgramState
        switch v.state {
        case GHOSTTY_PROGRAM_STATUS_WORKING: state = .working
        case GHOSTTY_PROGRAM_STATUS_BLOCKED: state = .blocked
        case GHOSTTY_PROGRAM_STATUS_DONE: state = .done
        case GHOSTTY_PROGRAM_STATUS_ERROR: state = .error
        case GHOSTTY_PROGRAM_STATUS_CLEAR: state = .clear
        default: state = .idle
        }
        var kind: BlockKind?
        if state == .blocked {
            switch v.kind {
            case GHOSTTY_PROGRAM_STATUS_KIND_PERMISSION: kind = .permission
            case GHOSTTY_PROGRAM_STATUS_KIND_QUESTION: kind = .question
            case GHOSTTY_PROGRAM_STATUS_KIND_AUTH: kind = .auth
            default: kind = nil
            }
        }
        return .programStatus(ProgramStatusReport(
            state: state,
            kind: kind,
            id: string(v.id),
            app: string(v.app),
            title: string(v.title),
            msg: string(v.msg),
            progress: v.progress >= 0 ? Int(v.progress) : nil))
    }

    private static func progress(_ v: ghostty_action_progress_report_s) -> ProgressState? {
        let percent: Int? = v.progress >= 0 ? Int(v.progress) : nil
        switch v.state {
        case GHOSTTY_PROGRESS_STATE_SET: return .set(percent ?? 0)
        case GHOSTTY_PROGRESS_STATE_INDETERMINATE: return .indeterminate
        case GHOSTTY_PROGRESS_STATE_ERROR: return .error(percent)
        case GHOSTTY_PROGRESS_STATE_PAUSE: return .paused(percent)
        default: return nil
        }
    }

    // MARK: Clipboard

    private static func readClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        location: ghostty_clipboard_e,
        state: UnsafeMutableRawPointer?,
        mimes: UnsafePointer<UnsafePointer<CChar>?>?,
        mimesLen: Int,
        list: Bool
    ) -> ghostty_clipboard_read_result_e {
        // A mute surface's child never reads the clipboard.
        guard let view = surfaceView(fromUserdata: userdata), let surface = view.surface, !view.isMute else {
            return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        }
        guard let pasteboard = NSPasteboard.terminal(location) else {
            return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        }

        // Only the representations asked for are read, so unrelated and
        // possibly large clipboard contents are never loaded.
        var contents: [ClipboardContent] = []
        var seen = Set<String>()
        if let mimes {
            for i in 0..<mimesLen {
                guard let pointer = mimes[i] else { continue }
                let mime = String(cString: pointer)
                guard seen.insert(mime).inserted else { continue }
                guard let data = pasteboard.terminalData(forMime: mime) else { continue }
                contents.append(ClipboardContent(mime: mime, data: data))
            }
        }
        let available = list ? pasteboard.terminalAvailableMimes() : []
        if contents.isEmpty && !list { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }

        completeClipboardRequest(surface, contents: contents, available: available, state: state)
        return GHOSTTY_CLIPBOARD_READ_STARTED
    }

    private static func confirmReadClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        confirm: UnsafePointer<ghostty_clipboard_confirm_s>?,
        state: UnsafeMutableRawPointer?,
        request: ghostty_clipboard_request_e
    ) {
        guard let view = surfaceView(fromUserdata: userdata), let surface = view.surface else { return }
        guard let confirm, !view.isMute else {
            ghostty_surface_deny_clipboard_request(surface, state)
            return
        }
        let c = confirm.pointee

        // The confirmation is asynchronous and completes with exactly what
        // the user saw, so the borrowed C contents are copied now and the
        // clipboard is never read again.
        var contents: [ClipboardContent] = []
        if let list = c.contents {
            for i in 0..<c.contents_len {
                let item = list[i]
                let data = item.len > 0 && item.data != nil ? Data(bytes: item.data, count: item.len) : Data()
                contents.append(ClipboardContent(mime: String(cString: item.mime), data: data))
            }
        }
        var available: [String] = []
        if let list = c.available {
            for i in 0..<c.available_len {
                if let pointer = list[i] { available.append(String(cString: pointer)) }
            }
        }

        guard let kind = ClipboardConfirmation.Kind(request: request) else {
            ghostty_surface_deny_clipboard_request(surface, state)
            return
        }
        let question = ClipboardQuestion.make(kind, contents: contents)

        let pending = ClipboardConfirmation(question: question, state: state) { view, allowed in
            guard let surface = view.surface else { return }
            if allowed {
                completeClipboardRequest(
                    surface, contents: contents, available: available,
                    state: state, confirmed: true)
            } else {
                ghostty_surface_deny_clipboard_request(surface, state)
            }
        }
        DispatchQueue.main.async { view.presentClipboardConfirmation(pending) }
    }

    private static func completeClipboardRequest(
        _ surface: ghostty_surface_t,
        contents: [ClipboardContent],
        available: [String],
        state: UnsafeMutableRawPointer?,
        confirmed: Bool = false
    ) {
        // Everything is copied into C memory for the length of the call.
        var strings: [UnsafeMutablePointer<CChar>] = []
        var buffers: [UnsafeMutableRawPointer] = []
        defer {
            strings.forEach { free($0) }
            buffers.forEach { $0.deallocate() }
        }

        var cContents: [ghostty_clipboard_content_s] = []
        for entry in contents {
            guard let mime = strdup(entry.mime) else { continue }
            strings.append(mime)
            let buffer = UnsafeMutableRawPointer.allocate(byteCount: max(entry.data.count, 1), alignment: 1)
            buffers.append(buffer)
            entry.data.withUnsafeBytes { source in
                if let base = source.baseAddress { buffer.copyMemory(from: base, byteCount: source.count) }
            }
            cContents.append(ghostty_clipboard_content_s(
                mime: mime, data: buffer.assumingMemoryBound(to: CChar.self), len: entry.data.count))
        }

        var cAvailable: [UnsafePointer<CChar>?] = []
        for mime in available {
            guard let copy = strdup(mime) else { continue }
            strings.append(copy)
            cAvailable.append(UnsafePointer(copy))
        }

        cContents.withUnsafeBufferPointer { contentsBuffer in
            cAvailable.withUnsafeBufferPointer { availableBuffer in
                var complete = ghostty_clipboard_complete_s(
                    contents: contentsBuffer.baseAddress,
                    contents_len: contentsBuffer.count,
                    available: availableBuffer.baseAddress,
                    available_len: availableBuffer.count,
                    confirmed: confirmed,
                    remember: false)
                ghostty_surface_complete_clipboard_request(surface, &complete, state)
            }
        }
    }

    private static func writeClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        location: ghostty_clipboard_e,
        content: UnsafePointer<ghostty_clipboard_content_s>?,
        len: Int,
        confirm: Bool
    ) {
        // A mute surface's child never writes the clipboard.
        if let view = surfaceView(fromUserdata: userdata), view.isMute { return }
        guard let pasteboard = NSPasteboard.terminal(location) else { return }
        guard let content, len > 0 else { return }
        let items: [ClipboardContent] = (0..<len).compactMap { i in
            let item = content[i]
            guard let mime = item.mime else { return nil }
            let data = item.len > 0 && item.data != nil ? Data(bytes: item.data, count: item.len) : Data()
            return ClipboardContent(mime: String(cString: mime), data: data)
        }
        guard !items.isEmpty else { return }

        if !confirm {
            pasteboard.declareTypes(items.compactMap { NSPasteboard.PasteboardType(mimeType: $0.mime) }, owner: nil)
            for item in items {
                guard let type = NSPasteboard.PasteboardType(mimeType: item.mime) else { continue }
                pasteboard.setData(item.data, forType: type)
            }
            return
        }

        // A write that needs confirming sets its text alone, and the sheet
        // says so by being given that text alone.
        guard let view = surfaceView(fromUserdata: userdata),
              let text = items.first(where: { $0.mime == "text/plain" })
                .flatMap({ String(data: $0.data, encoding: .utf8) }) else { return }
        let question = ClipboardQuestion.make(.write, contents: [ClipboardContent(mime: "text/plain", data: Data(text.utf8))])
        let pending = ClipboardConfirmation(question: question, state: nil) { _, allowed in
            guard allowed else { return }
            pasteboard.declareTypes([.string], owner: nil)
            pasteboard.setString(text, forType: .string)
        }
        DispatchQueue.main.async { view.presentClipboardConfirmation(pending) }
    }
}

/// One representation of clipboard contents.
struct ClipboardContent {
    let mime: String
    let data: Data
}

/// A clipboard request Ghostty wants the user to allow first.
final class ClipboardConfirmation {
    enum Kind { case paste, read, write }

    let question: ClipboardQuestion
    /// Ghostty's request state, which a closing surface must deny.
    let state: UnsafeMutableRawPointer?
    private var completion: ((TerminalSurfaceView, Bool) -> Void)?

    init(question: ClipboardQuestion, state: UnsafeMutableRawPointer?,
         completion: @escaping (TerminalSurfaceView, Bool) -> Void) {
        self.question = question
        self.state = state
        self.completion = completion
    }

    /// Runs the completion once; later calls do nothing.
    func resolve(_ view: TerminalSurfaceView, allowed: Bool) {
        let completion = self.completion
        self.completion = nil
        completion?(view, allowed)
    }
}

extension ClipboardConfirmation.Kind {
    /// How the app asks about a request; nil for one it does not answer,
    /// which is denied (Ghostty's own app denies the list request too).
    init?(request: ghostty_clipboard_request_e) {
        switch request {
        case GHOSTTY_CLIPBOARD_REQUEST_PASTE: self = .paste
        case GHOSTTY_CLIPBOARD_REQUEST_OSC_52_READ, GHOSTTY_CLIPBOARD_REQUEST_KITTY_READ: self = .read
        case GHOSTTY_CLIPBOARD_REQUEST_OSC_52_WRITE, GHOSTTY_CLIPBOARD_REQUEST_KITTY_WRITE: self = .write
        default: return nil
        }
    }
}

/// What the confirmation sheet says, and which button means yes. The sheet
/// is built from this and from nothing else.
struct ClipboardQuestion: Equatable {
    let message: String
    let detail: String
    let buttons: [String]
    /// The index in `buttons` of the one that says yes.
    let allows: Int
    /// Every representation a yes would give or set.
    let shown: String
    /// The line under the box that says how long the text is; nil for none.
    let summary: String?

    func allowed(_ response: NSApplication.ModalResponse) -> Bool {
        response.rawValue == NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + allows
    }

    static func make(_ kind: ClipboardConfirmation.Kind, contents: [ClipboardContent]) -> ClipboardQuestion {
        // The first text/plain is shown as its text; every other entry a yes
        // would give or set is a line of its own, its name made harmless.
        let textIndex = contents.firstIndex(where: { $0.mime == "text/plain" })
        let text = textIndex.flatMap { String(data: contents[$0].data, encoding: .utf8) }
        let others = contents.enumerated()
            .filter { $0.offset != textIndex || text == nil }
            .map { entry -> String in
                let name = ClipboardPreview.render(entry.element.mime)
                    .replacingOccurrences(of: "\n", with: "\u{240A}")
                return "\(name) (\(entry.element.data.count) bytes)"
            }
        var lines: [String] = []
        // Empty text sets nothing a person can see: the sheet says what it does instead.
        if let text, !text.isEmpty { lines.append(text) }
        lines.append(contentsOf: others)
        if lines.isEmpty && kind == .write {
            lines = [String(localized: "Nothing: a yes empties the clipboard.")]
        }
        let shown = lines.joined(separator: "\n")
        // A paste's and a read's box is the text; a write's box is a list of what it sets, so its line counts the
        // text it would write, which a long text hidden below the box's edge needs, and there is none without text.
        func count(_ text: String) -> (lines: Int, characters: Int) { ClipboardPreview.counts(text) }
        let all = count(shown)
        let whole = String(localized: "\(all.lines) lines, \(all.characters) characters in all")
        let written = text.flatMap { $0.isEmpty ? nil : count($0) }
            .map { String(localized: "The text: \($0.lines) lines, \($0.characters) characters") }
        switch kind {
        case .paste:
            return ClipboardQuestion(
                message: String(localized: "Paste this text?"),
                detail: String(localized: "It looks like it could run commands."),
                buttons: [String(localized: "Paste"), String(localized: "Cancel")],
                allows: 0, shown: shown, summary: whole)
        case .read:
            return ClipboardQuestion(
                message: String(localized: "Let the program read the clipboard?"),
                detail: String(localized: "This is what it would read."),
                buttons: [String(localized: "Cancel"), String(localized: "Allow")],
                allows: 1, shown: shown, summary: whole)
        case .write:
            return ClipboardQuestion(
                message: String(localized: "Let the program set the clipboard?"),
                detail: String(localized: "This is what it would write."),
                buttons: [String(localized: "Cancel"), String(localized: "Allow")],
                allows: 1, shown: shown, summary: written)
        }
    }
}

extension NSPasteboard.PasteboardType {
    init?(mimeType: String) {
        if mimeType == "text/plain" {
            self = .string
            return
        }
        guard let type = UTType(mimeType: mimeType) else {
            self.init(mimeType)
            return
        }
        self.init(type.identifier)
    }
}

extension NSPasteboard {
    /// Ghostty's selection clipboard, kept apart from the general one.
    static let terminalSelection = NSPasteboard(name: .init("io.cozydev.selection"))

    static func terminal(_ clipboard: ghostty_clipboard_e) -> NSPasteboard? {
        switch clipboard {
        case GHOSTTY_CLIPBOARD_STANDARD: return .general
        case GHOSTTY_CLIPBOARD_SELECTION: return .terminalSelection
        default: return nil   // macOS has no primary selection.
        }
    }

    /// The text to paste: copied files become their shell-escaped paths,
    /// anything else its string, separated by spaces.
    func terminalString() -> String? {
        let strings = (pasteboardItems ?? []).compactMap { item -> String? in
            if let plist = item.propertyList(forType: .fileURL),
               let url = NSURL(pasteboardPropertyList: plist, ofType: .fileURL) as URL?,
               url.isFileURL {
                return Shell.escape(url.path)
            }
            return item.string(forType: .string)
        }
        return strings.isEmpty ? nil : strings.joined(separator: " ")
    }

    private var terminalFileURLs: [URL] {
        (pasteboardItems ?? []).compactMap { item in
            guard let plist = item.propertyList(forType: .fileURL),
                  let url = NSURL(pasteboardPropertyList: plist, ofType: .fileURL) as URL?,
                  url.isFileURL else { return nil }
            return url
        }
    }

    func terminalData(forMime mime: String) -> Data? {
        switch mime {
        case "text/plain":
            return terminalString().map { Data($0.utf8) }
        case "text/uri-list":
            let urls = terminalFileURLs
            return urls.isEmpty ? nil : Data(urls.map { $0.absoluteString + "\r\n" }.joined().utf8)
        default:
            guard let type = NSPasteboard.PasteboardType(mimeType: mime) else { return nil }
            return data(forType: type)
        }
    }

    /// The MIME types on the pasteboard, read from the declared types only.
    func terminalAvailableMimes() -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        let types = self.types ?? []
        let mimeType: (NSPasteboard.PasteboardType) -> String? = { type in
            guard let mime = UTType(type.rawValue)?.preferredMIMEType else { return nil }
            return mime == "text/plain;charset=utf-8" ? "text/plain" : mime
        }
        let hasFileURL = types.contains(.fileURL)
        if hasFileURL || types.contains(where: { mimeType($0) == "text/plain" }) {
            result.append("text/plain")
            seen.insert("text/plain")
        }
        if hasFileURL {
            result.append("text/uri-list")
            seen.insert("text/uri-list")
        }
        for type in types {
            guard let mime = mimeType(type), seen.insert(mime).inserted else { continue }
            result.append(mime)
        }
        return result
    }

}

/// Makes text safe to insert at a shell prompt as one word.
enum Shell {
    /// Ghostty's `Shell.escape` for ordinary text: a backslash before each
    /// shell-sensitive character, the form Claude Code recognises for dropped
    /// image paths. Text with a control character could end the command line
    /// it is inserted into, so it is quoted as ANSI-C `$'...'` instead, with
    /// every control character written as an escape. C0, DEL and the C1
    /// controls (U+0080 to U+009F) all count.
    static func escape(_ text: String) -> String {
        if text.unicodeScalars.contains(where: isControl) { return ansiC(text) }
        var result = text
        for char in "\\ ()[]{}<>\"'`!#$&;|*?" {
            result = result.replacingOccurrences(of: String(char), with: "\\\(char)")
        }
        return result
    }

    /// Dropped files as they go on a command line: each path escaped as one
    /// word, separated by spaces.
    static func joinedPaths(_ paths: [String]) -> String {
        paths.map(escape).joined(separator: " ")
    }

    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value)
    }

    private static func ansiC(_ text: String) -> String {
        var result = "$'"
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": result += "\\\\"
            case "'": result += "\\'"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case "\u{1B}": result += "\\e"
            case _ where isControl(scalar):
                // Each UTF-8 byte as \xHH: one byte for C0 and DEL, two for
                // C1. bash 3.2, which macOS ships, has no \u escape.
                for byte in String(scalar).utf8 { result += String(format: "\\x%02X", byte) }
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "'"
    }
}
