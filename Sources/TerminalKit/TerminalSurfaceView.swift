// Size, scale, focus, display id, mouse, scroll and drops are ported from Ghostty's
// macOS app: macos/Sources/Ghostty/Surface View/SurfaceView_AppKit.swift and
// macos/Sources/Ghostty/Ghostty.Input.swift, at the tag in ghostty/VERSION.
// Ghostty is MIT licensed; see THIRD_PARTY_NOTICES.md.
import AppKit
import CozyCore
import GhosttyKit

/// One Ghostty terminal in an NSView. Ghostty draws into the view's layer;
/// the cells are glass over whatever lies behind the view.
public final class TerminalSurfaceView: NSView {
    private(set) weak var terminal: TerminalApp?
    private(set) var surface: ghostty_surface_t?

    public internal(set) var title: String = ""
    /// The directory the shell last reported (OSC 7), or nil before it has.
    public internal(set) var pwd: String?
    /// The directory the terminal was started in: the one asked for or
    /// inherited, or nil when Ghostty's `working-directory` decided.
    public let startingDirectory: String?

    /// A preview's terminal, which only shows what its child prints: it is
    /// never first responder and never has Ghostty's focus, the mouse passes
    /// through it, nothing can be dropped on it, and every event it raises
    /// but a change of cell size is dropped before the app's delegate.
    public let isMute: Bool

    /// Told when the grid may have changed: when Ghostty says the cells
    /// changed size, as at a new font size, and after a new frame size.
    public var onGridChange: (() -> Void)?

    /// Told when a mute surface has ended: its child exited, or Ghostty asked
    /// to close it, which a mute surface never reports otherwise.
    public var onEnded: (() -> Void)?

    /// The newest title and directory Ghostty reported that the main queue
    /// has not yet taken; see `TerminalApp.emit(from:making:)`.
    let pendingTitle = Latest<String>()
    let pendingPwd = Latest<String>()

    private var cursor: NSCursor = .iBeam
    private var pendingClipboard: ClipboardConfirmation?
    private var windowObservers: [NSObjectProtocol] = []

    // Keyboard state, used by TerminalSurfaceView+Keyboard.swift.

    /// The input method's preedit text.
    var markedText = NSMutableAttributedString()
    /// Set during keyDown, to gather what the input method commits.
    var keyTextAccumulator: [String]?
    /// A UTF-16 lead surrogate waiting for its trail.
    var leadSurrogate: LeadSurrogate?
    /// True while Ghostty waits for the next key of a key sequence.
    var keySequenceActive = false
    /// The local monitor that brings command keyUps to the surface.
    var keyUpMonitor: Any?

    /// The timestamp of the last command or control key that
    /// performKeyEquivalent let go on to AppKit.
    ///
    /// For command keys AppKit first calls performKeyEquivalent. If that
    /// returns false the key goes through the standard responder chain,
    /// which for an NSTextInputClient may turn it into a command before
    /// keyDown is ever called: Command+Period gives performKeyEquivalent,
    /// then doCommand("cancel:"). doCommand sends the event back through
    /// the event system, and this timestamp tells performKeyEquivalent to
    /// pass it to keyDown this time.
    ///
    /// Why not always send it to keyDown? If the user rebinds the command to
    /// something AppKit handles, the standard responder chain should handle
    /// it, and what a command is bound to at the system level is only known
    /// after it has flowed through the system.
    ///
    /// The timestamp stands for the event's identity because nothing better
    /// holds: Ghostty found that a stored reference to the NSEvent does not
    /// compare. Synthetic events have a zero timestamp, which is guarded
    /// against.
    var lastPerformKeyEvent: TimeInterval?

    /// Called on a key down or a mouse down, at most once a second. An input
    /// inside the second after another is held and reported when the second
    /// runs out, so the last one is never lost (`InputThrottle`).
    public var onUserInput: (() -> Void)?
    /// Asked before an input is counted: an input the owner would ignore, as
    /// with the window behind, neither fires nor uses up the second.
    public var acceptsUserInput: () -> Bool = { true }
    private var inputThrottle = InputThrottle()
    private var inputTimer: Timer?

    func noteUserInput() {
        guard acceptsUserInput() else { return }
        let now = ProcessInfo.processInfo.systemUptime
        switch inputThrottle.input(at: now) {
        case .fire:
            onUserInput?()
        case .wait(let until):
            let timer = Timer(timeInterval: max(0, until - now), repeats: false) { [weak self] _ in
                guard let self else { return }
                inputTimer = nil
                if inputThrottle.expire(at: max(ProcessInfo.processInfo.systemUptime, until)), acceptsUserInput() {
                    onUserInput?()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            inputTimer = timer
        case .covered:
            break
        }
    }

    private func cancelUserInput() {
        inputTimer?.invalidate()
        inputTimer = nil
        inputThrottle.cancel()
    }

    /// Whether this surface's tab is the selected one. A hidden tab is
    /// hidden and occluded, so Ghostty stops drawing it.
    public var isTabVisible: Bool = true {
        didSet {
            guard isTabVisible != oldValue else { return }
            isHidden = !isTabVisible
            syncOcclusion()
        }
    }

    /// Whether the window can be seen at all: not closed, not minimised,
    /// not covered. Ghostty draws only when this and `isTabVisible` both
    /// hold, so a window coming back never wakes its hidden tabs.
    public var isWindowVisible: Bool = true {
        didSet {
            guard isWindowVisible != oldValue else { return }
            syncOcclusion()
        }
    }

    /// What Ghostty was last told; a new surface starts visible.
    private var drawsInGhostty = true

    private func syncOcclusion() {
        let visible = isTabVisible && isWindowVisible
        guard visible != drawsInGhostty, let surface else { return }
        drawsInGhostty = visible
        ghostty_surface_set_occlusion(surface, visible)
    }

    /// True when closing would end a running program.
    public var needsConfirmClose: Bool {
        guard let surface else { return false }
        return ghostty_surface_needs_confirm_quit(surface)
    }

    init(
        terminal: TerminalApp, workingDirectory: String?, fontSize: Float, context: ghostty_surface_context_e,
        environment: [String: String] = [:], firstInput: String? = nil, command: String? = nil, mute: Bool = false
    ) {
        self.terminal = terminal
        self.startingDirectory = workingDirectory
        self.isMute = mute
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))

        var config = ghostty_surface_config_new()
        config.userdata = Unmanaged.passUnretained(self).toOpaque()
        config.platform_tag = GHOSTTY_PLATFORM_MACOS
        config.platform = ghostty_platform_u(macos: ghostty_platform_macos_s(
            nsview: Unmanaged.passUnretained(self).toOpaque()))
        config.scale_factor = Double(NSScreen.main?.backingScaleFactor ?? 2)
        // Zero means the config's font size.
        config.font_size = fontSize
        config.context = context
        // Ghostty copies the directory, the first input, the command and the
        // environment during ghostty_surface_new, so their C strings need only outlive the
        // call. The first input is written to the pty as soon as the shell is
        // started, and the shell reads it once its rc files have run.
        surface = Self.withEnvironment(environment) { vars in
            var vars = vars
            return vars.withUnsafeMutableBufferPointer { buffer in
                config.env_vars = buffer.count > 0 ? buffer.baseAddress : nil
                config.env_var_count = buffer.count
                return Self.withOptionalCString(workingDirectory) { dir in
                    config.working_directory = dir
                    return Self.withOptionalCString(firstInput) { input in
                        config.initial_input = input
                        return Self.withOptionalCString(command) { command in
                            config.command = command
                            return ghostty_surface_new(terminal.app, &config)
                        }
                    }
                }
            }
        }
        if mute {
            // Ghostty starts every surface focused, and its render thread starts
            // the cursor's blink timer as it starts. Told at once that it is not
            // focused, the thread can take the word before that timer is armed,
            // fail to cancel it, and blink (draw) for as long as the surface
            // lives: about 1 ms/s, in two launches of three. So a mute surface is
            // told once, when its thread is surely running, and never otherwise.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let surface = self?.surface else { return }
                ghostty_surface_set_focus(surface, false)
            }
        } else {
            updateTrackingAreas()
            installKeyUpMonitor()
            registerForDraggedTypes([.fileURL, .string])
        }

        // Ghostty can fail to start a terminal (no pty, no file descriptors
        // left, no renderer). That must not end the other terminals, so the
        // view stays, empty and inert, and asks its owner to close it.
        if surface == nil {
            FileHandle.standardError.write(Data("cozydev: ghostty_surface_new failed; closing the new terminal\n".utf8))
            terminal.emit(.closeRequested(processAlive: false), from: self)
        }
    }

    /// Runs `body` with the text as a C string, or with nil when there is none.
    private static func withOptionalCString<R>(_ text: String?, _ body: (UnsafePointer<CChar>?) -> R) -> R {
        guard let text else { return body(nil) }
        return text.withCString { body($0) }
    }

    /// Runs `body` with the pairs as Ghostty's environment variables, sorted
    /// by key, and frees their C strings afterwards.
    static func withEnvironment<R>(_ environment: [String: String], _ body: ([ghostty_env_var_s]) -> R) -> R {
        let strings = environment.sorted { $0.key < $1.key }.map { (strdup($0.key)!, strdup($0.value)!) }
        defer { strings.forEach { free($0.0); free($0.1) } }
        return body(strings.map { ghostty_env_var_s(key: $0.0, value: $0.1) })
    }

    /// The process in the foreground of this terminal's pty, or nil when
    /// Ghostty does not know one.
    public var foregroundPID: pid_t? {
        guard let surface else { return nil }
        let pid = ghostty_surface_foreground_pid(surface)
        return pid == 0 ? nil : pid_t(truncatingIfNeeded: pid)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        inputTimer?.invalidate()
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        removeKeyUpMonitor()
        freeSurface()
    }

    /// The alpha of the rim round every glyph; `TerminalApp.setGlyphRim`
    /// sets it on every surface.
    func setGlyphRim(alpha: Double) {
        guard let surface else { return }
        ghostty_surface_set_glyph_rim_alpha(surface, alpha)
    }

    /// The rim of a surface the app does not keep in its list, such as a
    /// preview's, from 0 (no rim) to 1: the scene's rim never reaches it.
    public func setRim(alpha: Double) {
        setGlyphRim(alpha: alpha.isNaN ? 0 : min(max(alpha, 0), 1))
    }

    /// The child, which prints its sample and then waits for a line, is sent
    /// one, so it prints the sample again.
    public func printAgain() {
        send("\n")
    }

    /// Runs one of Ghostty's binding actions, such as `copy_to_clipboard`.
    @discardableResult
    public func perform(_ bindingAction: String) -> Bool {
        guard let surface else { return false }
        return ghostty_surface_binding_action(surface, bindingAction, UInt(bindingAction.utf8.count))
    }

    /// Ends the terminal now, without asking, and takes the view out of its
    /// window. Safe to call twice.
    public func close() {
        cancelUserInput()
        removeKeyUpMonitor()
        freeSurface()
        removeFromSuperview()
    }

    private func freeSurface() {
        guard let surface else { return }
        // A clipboard request still waiting on the user is answered first.
        if let pending = pendingClipboard {
            pendingClipboard = nil
            if pending.state != nil { ghostty_surface_deny_clipboard_request(surface, pending.state) }
        }
        self.surface = nil
        ghostty_surface_free(surface)
    }

    // MARK: Size, scale and screen

    public override var acceptsFirstResponder: Bool { !isMute }
    public override var isOpaque: Bool { false }

    /// A mute surface is not there for the mouse: a click goes to what lies
    /// behind it, and never makes it first responder.
    public override func hitTest(_ point: NSPoint) -> NSView? {
        isMute ? nil : super.hitTest(point)
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        sendSize()
        onGridChange?()
    }

    /// The grid as Ghostty laid it out at the surface's present size: how
    /// many columns and rows, and how wide a cell is in points. Zero before
    /// the surface exists.
    public var grid: (columns: Int, rows: Int, cellWidth: CGFloat) {
        guard let surface else { return (0, 0, 0) }
        let size = ghostty_surface_size(surface)
        let cell = convertFromBacking(NSSize(width: Double(size.cell_width_px), height: 0)).width
        return (Int(size.columns), Int(size.rows), cell)
    }

    /// How many columns and rows the grid has at the surface's present size.
    public var gridSize: (columns: Int, rows: Int) {
        let grid = grid
        return (grid.columns, grid.rows)
    }

    /// Text sent to the program as if typed, with no paste protection.
    public func send(_ text: String) {
        guard let surface else { return }
        ghostty_surface_text(surface, text, UInt(text.utf8.count))
    }

    private func sendSize() {
        guard let surface else { return }
        let backing = convertToBacking(NSRect(origin: .zero, size: bounds.size)).size
        ghostty_surface_set_size(surface, UInt32(backing.width), UInt32(backing.height))
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        // The layer's scale follows the window's, so the compositor never
        // rescales what Ghostty drew.
        if let window {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.contentsScale = window.backingScaleFactor
            CATransaction.commit()
        }
        guard let surface else { return }
        let backing = convertToBacking(frame)
        if frame.width > 0, frame.height > 0 {
            ghostty_surface_set_content_scale(
                surface, backing.width / frame.width, backing.height / frame.height)
        }
        sendSize()
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
        guard let window else { return }
        let center = NotificationCenter.default
        windowObservers.append(center.addObserver(
            forName: NSWindow.didChangeScreenNotification, object: window, queue: .main
        ) { [weak self] _ in self?.screenDidChange() })
        // With several windows open, only the key window's terminal has
        // focus: its cursor blinks and it alone gets focus reports.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            windowObservers.append(center.addObserver(
                forName: name, object: window, queue: .main
            ) { [weak self] _ in self?.syncFocus() })
        }
        // Ghostty starts a surface focused. A terminal that comes into a
        // window it is not the focus of, such as a background tab or a
        // window that is not key, is told so at once.
        syncFocus()
        screenDidChange()
    }

    /// Ghostty paces its drawing by the screen's display, and the new screen
    /// may have another scale.
    private func screenDidChange() {
        guard let surface, let screen = window?.screen,
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return }
        ghostty_surface_set_display_id(surface, id.uint32Value)
        viewDidChangeBackingProperties()
    }

    // MARK: Focus

    // Every place that tells Ghostty about focus goes through syncFocus, so
    // they all agree: a terminal has focus when it is the first responder
    // of the key window. A window restored behind another, or made before
    // any is key, makes its terminal first responder without giving it
    // focus; the window becoming key does that.

    public override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        // AppKit makes the view the window's first responder only after
        // this returns, so it is said here.
        if result { syncFocus(isFirstResponder: true) }
        return result
    }

    public override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result { syncFocus(isFirstResponder: false) }
        return result
    }

    /// Focus is the first responder of the key window. A mute surface never
    /// has it (it is told once, when it is made): a focused surface draws
    /// about 1 ms/s at rest, one that is not draws nothing.
    private func syncFocus(isFirstResponder: Bool? = nil) {
        guard !isMute, let surface, let window else { return }
        let responder = isFirstResponder ?? (window.firstResponder === self)
        ghostty_surface_set_focus(surface, window.isKeyWindow && responder)
    }

    // MARK: Mouse

    func setMouseShape(_ shape: MouseShape) {
        switch shape {
        case .text: cursor = .iBeam
        case .pointer: cursor = .pointingHand
        case .arrow, .other: cursor = .arrow
        }
        window?.invalidateCursorRects(for: self)
        if let window, bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) {
            cursor.set()
        }
    }

    public override func resetCursorRects() {
        guard !isMute else { return }
        addCursorRect(bounds, cursor: cursor)
    }

    public override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        guard !isMute else {
            super.updateTrackingAreas()
            return
        }
        // Mouse reports keep flowing while cozydev is not key.
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .inVisibleRect, .activeAlways],
            owner: self))
        super.updateTrackingAreas()
    }

    private func sendMousePosition(_ event: NSEvent) {
        guard let surface else { return }
        let point = convert(event.locationInWindow, from: nil)
        ghostty_surface_mouse_pos(surface, point.x, bounds.height - point.y, event.modifierFlags.ghosttyMods)
    }

    private func sendButton(_ state: ghostty_input_mouse_state_e, _ button: ghostty_input_mouse_button_e, _ event: NSEvent) -> Bool {
        guard let surface else { return false }
        return ghostty_surface_mouse_button(surface, state, button, event.modifierFlags.ghosttyMods)
    }

    public override func mouseDown(with event: NSEvent) {
        noteUserInput()
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        sendMousePosition(event)
        _ = sendButton(GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_LEFT, event)
    }

    public override func mouseUp(with event: NSEvent) {
        _ = sendButton(GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_LEFT, event)
        if let surface { ghostty_surface_mouse_pressure(surface, 0, 0) }
    }

    public override func rightMouseDown(with event: NSEvent) {
        if !sendButton(GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_RIGHT, event) { super.rightMouseDown(with: event) }
    }

    public override func rightMouseUp(with event: NSEvent) {
        if !sendButton(GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_RIGHT, event) { super.rightMouseUp(with: event) }
    }

    public override func otherMouseDown(with event: NSEvent) {
        _ = sendButton(GHOSTTY_MOUSE_PRESS, Self.mouseButton(event.buttonNumber), event)
    }

    public override func otherMouseUp(with event: NSEvent) {
        _ = sendButton(GHOSTTY_MOUSE_RELEASE, Self.mouseButton(event.buttonNumber), event)
    }

    public override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        // Ghostty decides on mouse reports by whether the pointer is in the
        // viewport, so entering resets the position.
        sendMousePosition(event)
    }

    public override func mouseExited(with event: NSEvent) {
        // While a button is held, drags keep reporting the position.
        guard NSEvent.pressedMouseButtons == 0, let surface else { return }
        ghostty_surface_mouse_pos(surface, -1, -1, event.modifierFlags.ghosttyMods)
    }

    public override func mouseMoved(with event: NSEvent) { sendMousePosition(event) }
    public override func mouseDragged(with event: NSEvent) { sendMousePosition(event) }
    public override func rightMouseDragged(with event: NSEvent) { sendMousePosition(event) }
    public override func otherMouseDragged(with event: NSEvent) { sendMousePosition(event) }

    public override func scrollWheel(with event: NSEvent) {
        guard let surface else { return }
        var x = event.scrollingDeltaX
        var y = event.scrollingDeltaY
        let precise = event.hasPreciseScrollingDeltas
        if precise {
            // Ghostty's own taste: trackpads scroll at twice the speed.
            x *= 2
            y *= 2
        }
        // Ghostty's packed scroll mods: bit 0 is precision, bits 1 to 3 the
        // momentum phase.
        var mods: Int32 = precise ? 1 : 0
        mods |= Int32(Self.momentum(event.momentumPhase).rawValue) << 1
        ghostty_surface_mouse_scroll(surface, x, y, mods)
    }

    private static func momentum(_ phase: NSEvent.Phase) -> ghostty_input_mouse_momentum_e {
        switch phase {
        case .began: return GHOSTTY_MOUSE_MOMENTUM_BEGAN
        case .stationary: return GHOSTTY_MOUSE_MOMENTUM_STATIONARY
        case .changed: return GHOSTTY_MOUSE_MOMENTUM_CHANGED
        case .ended: return GHOSTTY_MOUSE_MOMENTUM_ENDED
        case .cancelled: return GHOSTTY_MOUSE_MOMENTUM_CANCELLED
        case .mayBegin: return GHOSTTY_MOUSE_MOMENTUM_MAY_BEGIN
        default: return GHOSTTY_MOUSE_MOMENTUM_NONE
        }
    }

    /// AppKit numbers the buttons from 0 (left); Ghostty names them.
    private static func mouseButton(_ number: Int) -> ghostty_input_mouse_button_e {
        switch number {
        case 0: return GHOSTTY_MOUSE_LEFT
        case 1: return GHOSTTY_MOUSE_RIGHT
        case 2: return GHOSTTY_MOUSE_MIDDLE
        case 3: return GHOSTTY_MOUSE_EIGHT   // back
        case 4: return GHOSTTY_MOUSE_NINE    // forward
        case 5: return GHOSTTY_MOUSE_SIX
        case 6: return GHOSTTY_MOUSE_SEVEN
        case 7: return GHOSTTY_MOUSE_FOUR
        case 8: return GHOSTTY_MOUSE_FIVE
        case 9: return GHOSTTY_MOUSE_TEN
        case 10: return GHOSTTY_MOUSE_ELEVEN
        default: return GHOSTTY_MOUSE_UNKNOWN
        }
    }

    // MARK: Dropping files and text

    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard surface != nil, let types = sender.draggingPasteboard.types,
              types.contains(.fileURL) || types.contains(.string) else { return [] }
        // Copy, for the plus badge: the files stay where they are.
        return .copy
    }

    /// Dropped files become their paths, shell-escaped, as if typed: an
    /// escaped path cannot end the command line. Anything else that was
    /// dropped is pasted, so Ghostty's bracketed paste and paste protection
    /// apply to it as to the clipboard.
    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let surface else { return false }
        let pasteboard = sender.draggingPasteboard
        let items = pasteboard.pasteboardItems ?? []
        let paths = items.compactMap { item -> String? in
            guard let plist = item.propertyList(forType: .fileURL),
                  let url = NSURL(pasteboardPropertyList: plist, ofType: .fileURL) as URL?,
                  url.isFileURL else { return nil }
            return url.path
        }
        if !paths.isEmpty, paths.count == items.count {
            let text = Shell.joinedPaths(paths)
            ghostty_surface_text(surface, text, UInt(text.utf8.count))
            return true
        }
        guard let text = pasteboard.terminalString(), !text.isEmpty else { return false }
        ghostty_surface_paste_text(surface, text, UInt(text.utf8.count))
        return true
    }

    // MARK: Clipboard confirmation

    /// Asks in a sheet on the window, showing the first lines of the text.
    /// Without a window there is no one to ask, so the request is refused.
    func presentClipboardConfirmation(_ request: ClipboardConfirmation) {
        guard let window, surface != nil, pendingClipboard == nil else {
            request.resolve(self, allowed: false)
            return
        }
        pendingClipboard = request

        let alert = NSAlert()
        alert.alertStyle = .warning
        let question = request.question
        alert.messageText = question.message
        alert.informativeText = question.detail
        for title in question.buttons { alert.addButton(withTitle: title) }
        alert.accessoryView = Self.preview(of: question.shown, summary: question.summary)

        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, let pending = self.pendingClipboard, pending === request else { return }
            self.pendingClipboard = nil
            pending.resolve(self, allowed: question.allowed(response))
        }
    }

    /// The whole text, control characters made visible, in a fixed-size
    /// scrolling view, with `summary` underneath when there is one.
    private static func preview(of text: String, summary line: String?) -> NSView {
        let width: CGFloat = 420
        let height: CGFloat = 200
        let summaryHeight: CGFloat = line == nil ? 0 : 20
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height + summaryHeight + 6))

        // AppKit's own scrolling text view: long lines wrap, the rest scrolls,
        // and the count underneath says how many lines there really are.
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: summaryHeight + 6, width: width, height: height)
        scroll.borderType = .bezelBorder
        scroll.autohidesScrollers = false
        if let textView = scroll.documentView as? NSTextView {
            textView.isEditable = false
            textView.isSelectable = true
            textView.isRichText = false
            textView.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
            textView.string = ClipboardPreview.render(text)
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
        container.addSubview(scroll)

        guard let line else { return container }
        let summary = NSTextField(labelWithString: line)
        summary.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        summary.textColor = .secondaryLabelColor
        summary.frame = NSRect(x: 0, y: 0, width: width, height: summaryHeight)
        container.addSubview(summary)
        return container
    }
}

/// How the clipboard sheet shows text: nothing hidden and nothing invisible.
enum ClipboardPreview {
    /// The text with every control character drawn as its Unicode Control
    /// Picture (U+2400 + code, U+2421 for DEL). A newline still breaks the
    /// line; a carriage return shows as ␍ before it. C1 controls and format
    /// characters (bidi overrides and isolates, zero-width spaces), which
    /// could make the sheet show one thing while another is pasted, are
    /// named as `<U+XXXX>`.
    static func render(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0A:
                result.append(scalar)
            case 0x00..<0x20:
                result.append(Unicode.Scalar(0x2400 + scalar.value)!)
            case 0x7F:
                result.append(Unicode.Scalar(0x2421)!)
            case 0x80...0x9F:
                result.append(contentsOf: placeholder(scalar).unicodeScalars)
            case _ where scalar.properties.generalCategory == .format:
                result.append(contentsOf: placeholder(scalar).unicodeScalars)
            default:
                result.append(scalar)
            }
        }
        return String(result)
    }

    private static func placeholder(_ scalar: Unicode.Scalar) -> String {
        String(format: "<U+%04X>", scalar.value)
    }

    /// The number of lines (a final newline does not start another) and of
    /// characters as a reader counts them (CR LF is one).
    static func counts(_ text: String) -> (lines: Int, characters: Int) {
        guard !text.isEmpty else { return (0, 0) }
        var lines = text.unicodeScalars.filter { $0 == "\n" }.count
        if text.unicodeScalars.last != "\n" { lines += 1 }
        return (lines, text.count)
    }
}
