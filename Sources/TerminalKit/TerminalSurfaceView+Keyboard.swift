// The keyboard and the input methods are ported from Ghostty's macOS app, at
// the tag in ghostty/VERSION:
// macos/Sources/Ghostty/Surface View/SurfaceView_AppKit.swift (keyDown, keyUp,
// performKeyEquivalent, flagsChanged, the command keyUp monitor and the
// NSTextInputClient extension), macos/Sources/Helpers/KeyboardLayout.swift
// (the input source id) and macos/Sources/Ghostty/Ghostty.Input.swift (the
// arrow key codes).
// Ghostty is MIT licensed; see THIRD_PARTY_NOTICES.md.
//
// Left out on purpose: secure input, key tables and the inspector.
import AppKit
import Carbon
import GhosttyKit

// MARK: Keys

extension TerminalSurfaceView {
    /// Whether this view takes the keyboard: its window is key and it is the
    /// first responder.
    var isKeyboardFocused: Bool {
        guard let window else { return false }
        return window.isKeyWindow && window.firstResponder === self
    }

    public override func keyDown(with event: NSEvent) {
        noteUserInput()
        guard let surface else {
            interpretKeyEvents([event])
            return
        }

        // The mods may need translating, for settings such as
        // macos-option-as-alt.
        let translationModsGhostty = NSEvent.ModifierFlags(
            ghosttyMods: ghostty_surface_key_translation_mods(surface, event.modifierFlags.ghosttyMods))
        let translationMods = event.modifierFlags.translated(by: translationModsGhostty)

        // When the translation mods equal the event's own, the event itself
        // must be reused, not a copy: that keeps things like Korean input
        // working. There must be some object identity at play in AppKit.
        let translationEvent: NSEvent
        if translationMods == event.modifierFlags {
            translationEvent = event
        } else {
            translationEvent = NSEvent.keyEvent(
                with: event.type,
                location: event.locationInWindow,
                modifierFlags: translationMods,
                timestamp: event.timestamp,
                windowNumber: event.windowNumber,
                context: nil,
                characters: event.characters(byApplyingModifiers: translationMods) ?? "",
                charactersIgnoringModifiers: event.charactersIgnoringModifiers ?? "",
                isARepeat: event.isARepeat,
                keyCode: event.keyCode
            ) ?? event
        }

        let action = event.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS

        // A non-nil accumulator marks that we are inside keyDown: from here
        // `interpretKeyEvents` runs the input method, and whatever it commits
        // through insertText is gathered instead of sent at once.
        keyTextAccumulator = []
        defer { keyTextAccumulator = nil }

        // Whether there was marked text before this event, to know whether
        // the event cleared it.
        let markedTextBefore = markedText.length > 0

        // Some keys change the keyboard layout (an input source shortcut),
        // and those keys must not reach the terminal.
        let keyboardIdBefore: String? = markedTextBefore ? nil : KeyboardLayout.id

        // Inside keyDown a command-modded key never needs to be sent back
        // through the event system (see `lastPerformKeyEvent`), and
        // `interpretKeyEvents` may reach doCommand.
        lastPerformKeyEvent = nil

        interpretKeyEvents([translationEvent])

        // The keyboard changed under this key: an input method took it.
        if !markedTextBefore && keyboardIdBefore != KeyboardLayout.id {
            return
        }

        // Preedit is set only through the preedit API, so it does not matter
        // whether this comes before or after the key callbacks below.
        syncPreedit(clearIfNeeded: markedTextBefore)

        // Composing means there is preedit now, or there was before: then this
        // key probably just reset the preedit and must not be encoded. For
        // example Japanese: start composing, then press backspace or ctrl+h.
        // That should only cancel the composition, not delete what was typed
        // before it.
        let composing = markedText.length > 0 || markedTextBefore

        // The input method may commit all or part of the preedit through
        // insertText while handling a key that should not itself be encoded.
        // The committed text goes on its own; only keys that should still act
        // on the terminal after the commit are replayed.
        if markedTextBefore, let list = keyTextAccumulator, !list.isEmpty {
            for text in list where !GhosttyKeyText.isComposingControlInput(text, composing: composing) {
                _ = committedTextAction(action, text: text)
            }
            if Self.shouldReplayCommittedPreeditKey(
                keyCode: translationEvent.keyCode, flags: translationEvent.modifierFlags) {
                _ = keyAction(action, event: event, translationEvent: translationEvent, composing: false)
            }
            return
        }

        if let list = keyTextAccumulator, !list.isEmpty {
            // Text the input method committed. Bare control characters it
            // gathered while composing are dropped, so they do not leak
            // through to the terminal. The rest is the committed result of a
            // composition, not preedit, so composing stays false.
            for text in list where !GhosttyKeyText.isComposingControlInput(text, composing: composing) {
                _ = keyAction(action, event: event, translationEvent: translationEvent, text: text)
            }
        } else {
            // Raw control characters (such as ctrl+h) that arrive during a
            // composition belong to the input method, not the terminal.
            if GhosttyKeyText.isComposingControlInput(event.characters, composing: composing) {
                return
            }
            // No text was gathered, so this is an ordinary key event.
            _ = keyAction(
                action,
                event: event,
                translationEvent: translationEvent,
                text: translationEvent.ghosttyCharacters,
                composing: composing)
        }
    }

    public override func keyUp(with event: NSEvent) {
        _ = keyAction(GHOSTTY_ACTION_RELEASE, event: event)
    }

    /// AppKit never sends a command key's keyUp through the responder chain,
    /// so a local monitor catches it and hands it to the focused surface.
    func installKeyUpMonitor() {
        keyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyUp]) { [weak self] event in
            guard let self, event.modifierFlags.contains(.command), self.isKeyboardFocused else {
                return event
            }
            self.keyUp(with: event)
            return nil
        }
    }

    func removeKeyUpMonitor() {
        if let keyUpMonitor { NSEvent.removeMonitor(keyUpMonitor) }
        keyUpMonitor = nil
    }

    /// Ghostty's special handling of some control and command keys.
    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Only key-down events matter; others may not even arrive here.
        guard event.type == .keyDown else { return false }

        // Only a focused surface takes key equivalents. AppKit sends some of
        // them, such as C-/, to the first view in the hierarchy rather than
        // the first responder.
        guard isKeyboardFocused else { return false }

        // Ghostty's own bindings run in Ghostty. A consumed binding is first
        // offered to the main menu, outside a key sequence: the menu's item
        // and Ghostty's action end in the same handler, and the menu bar
        // flashes the item's menu as for any shortcut.
        if let flags = bindingFlags(for: event) {
            if !keySequenceActive, flags.offersToMenu,
               NSApp.mainMenu?.performKeyEquivalent(with: event) == true {
                return true
            }
            keyDown(with: event)
            return true
        }

        let equivalent: String
        switch event.charactersIgnoringModifiers {
        case "\r":
            // C-Return passes through as itself, and keeps AppKit's default
            // context-menu equivalent from taking it.
            if !event.modifierFlags.contains(.control) { return false }
            equivalent = "\r"

        case "/":
            // C-/ is treated as C-_, because C-/ makes macOS beep.
            if !event.modifierFlags.contains(.control) ||
                !event.modifierFlags.isDisjoint(with: [.shift, .command, .option]) {
                return false
            }
            equivalent = "_"

        default:
            // Some part of AppKit makes synthetic events with a zero
            // timestamp; they are never handled here. Cmd+period, bound to
            // "cancel:", makes one: a synthetic escape.
            if event.timestamp == 0 { return false }

            // Other keys without command or control continue through
            // AppKit's event handling.
            if !event.modifierFlags.contains(.command) && !event.modifierFlags.contains(.control) {
                lastPerformKeyEvent = nil
                return false
            }

            // A command or control key seen here once before, with the same
            // timestamp, has come back from doCommand: it goes to keyDown to
            // be encoded.
            if let last = lastPerformKeyEvent {
                lastPerformKeyEvent = nil
                if last == event.timestamp {
                    equivalent = event.characters ?? ""
                    break
                }
            }

            lastPerformKeyEvent = event.timestamp
            return false
        }

        guard let finalEvent = NSEvent.keyEvent(
            with: .keyDown,
            location: event.locationInWindow,
            modifierFlags: event.modifierFlags,
            timestamp: event.timestamp,
            windowNumber: event.windowNumber,
            context: nil,
            characters: equivalent,
            charactersIgnoringModifiers: equivalent,
            isARepeat: event.isARepeat,
            keyCode: event.keyCode
        ) else { return false }
        keyDown(with: finalEvent)
        return true
    }

    /// Ghostty's binding flags for a key, or nil when it is not a binding.
    private func bindingFlags(for event: NSEvent) -> GhosttyBindingFlags? {
        guard let surface else { return nil }
        var key = event.ghosttyKeyEvent(GHOSTTY_ACTION_PRESS)
        var flags = ghostty_binding_flags_e(0)
        let isBinding = (event.characters ?? "").withCString { pointer in
            key.text = pointer
            return ghostty_surface_key_is_binding(surface, key, &flags)
        }
        return isBinding ? GhosttyBindingFlags(rawValue: flags.rawValue) : nil
    }

    public override func flagsChanged(with event: NSEvent) {
        let mod: UInt32
        switch event.keyCode {
        case 0x39: mod = GHOSTTY_MODS_CAPS.rawValue
        case 0x38, 0x3C: mod = GHOSTTY_MODS_SHIFT.rawValue
        case 0x3B, 0x3E: mod = GHOSTTY_MODS_CTRL.rawValue
        case 0x3A, 0x3D: mod = GHOSTTY_MODS_ALT.rawValue
        case 0x37, 0x36: mod = GHOSTTY_MODS_SUPER.rawValue
        default: return
        }

        // Modifiers do nothing in the middle of a preedit.
        if hasMarkedText() { return }

        let mods = event.modifierFlags.ghosttyMods

        // The modifier is pressed if its bit is set, and only if the side
        // that changed is the side held. Otherwise this is the release of one
        // side with the other side still held.
        var action = GHOSTTY_ACTION_RELEASE
        if mods.rawValue & mod != 0 {
            let sidePressed: Bool
            switch event.keyCode {
            case 0x3C: sidePressed = event.modifierFlags.rawValue & UInt(NX_DEVICERSHIFTKEYMASK) != 0
            case 0x3E: sidePressed = event.modifierFlags.rawValue & UInt(NX_DEVICERCTLKEYMASK) != 0
            case 0x3D: sidePressed = event.modifierFlags.rawValue & UInt(NX_DEVICERALTKEYMASK) != 0
            case 0x36: sidePressed = event.modifierFlags.rawValue & UInt(NX_DEVICERCMDKEYMASK) != 0
            default: sidePressed = true
            }
            if sidePressed { action = GHOSTTY_ACTION_PRESS }
        }

        _ = keyAction(action, event: event)
    }

    private func keyAction(
        _ action: ghostty_input_action_e,
        event: NSEvent,
        translationEvent: NSEvent? = nil,
        text: String? = nil,
        composing: Bool = false
    ) -> Bool {
        guard let surface else { return false }
        var key = event.ghosttyKeyEvent(action, translationMods: translationEvent?.modifierFlags)
        key.composing = composing
        if let text = GhosttyKeyText.eventText(text) {
            return text.withCString { pointer in
                key.text = pointer
                return ghostty_surface_key(surface, key)
            }
        }
        return ghostty_surface_key(surface, key)
    }

    /// Whether a key that made an input method commit its preedit should
    /// also reach the terminal: the arrows, except a plain left arrow, after
    /// which AppKit already leaves the caret in place for Korean input
    /// methods.
    static func shouldReplayCommittedPreeditKey(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        switch keyCode {
        case 0x7D, 0x7C, 0x7E:  // down, right, up
            return true
        case 0x7B:  // left
            return !flags.isDisjoint(with: [.shift, .control, .option, .command])
        default:
            return false
        }
    }

    /// Committed text as a key event with no key and no modifiers, so the
    /// program takes it as typed, never as a paste.
    private func committedTextAction(_ action: ghostty_input_action_e, text: String) -> Bool {
        guard let surface else { return false }
        var key = ghostty_input_key_s()
        key.action = action
        key.keycode = 0
        key.composing = false
        key.mods = GHOSTTY_MODS_NONE
        key.consumed_mods = GHOSTTY_MODS_NONE
        key.unshifted_codepoint = 0
        return text.withCString { pointer in
            key.text = pointer
            return ghostty_surface_key(surface, key)
        }
    }

    /// Hands the marked text to Ghostty as preedit, or clears the preedit.
    private func syncPreedit(clearIfNeeded: Bool = true) {
        guard let surface else { return }
        if markedText.length > 0 {
            let text = markedText.string
            // The count includes the terminating NUL.
            let length = text.utf8CString.count
            if length > 0 {
                text.withCString { pointer in
                    ghostty_surface_preedit(surface, pointer, UInt(length - 1))
                }
            }
        } else if clearIfNeeded {
            ghostty_surface_preedit(surface, nil, 0)
        }
    }

    /// One cell in points.
    private var cellSize: NSSize {
        guard let surface else { return .zero }
        let size = ghostty_surface_size(surface)
        return convertFromBacking(NSSize(width: Double(size.cell_width_px), height: Double(size.cell_height_px)))
    }
}

// MARK: Input methods

extension TerminalSurfaceView: NSTextInputClient {
    public func hasMarkedText() -> Bool {
        markedText.length > 0
    }

    public func markedRange() -> NSRange {
        guard markedText.length > 0 else { return NSRange() }
        return NSRange(location: 0, length: markedText.length)
    }

    public func selectedRange() -> NSRange {
        guard let surface else { return NSRange() }
        // The selection may change between this answer and its use; AppKit
        // offers no way around that.
        var text = ghostty_text_s()
        guard ghostty_surface_read_selection(surface, &text) else { return NSRange() }
        defer { ghostty_surface_free_text(surface, &text) }
        return NSRange(location: Int(text.offset_start), length: Int(text.offset_len))
    }

    public func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        switch string {
        case let value as NSAttributedString:
            markedText = NSMutableAttributedString(attributedString: value)
        case let value as String:
            markedText = NSMutableAttributedString(string: value)
        default:
            return
        }

        // Outside keyDown the preedit is updated at once. That happens on
        // external events, such as switching keyboard layouts in the middle
        // of a dead key.
        if keyTextAccumulator == nil {
            syncPreedit()
        }
    }

    public func unmarkText() {
        if markedText.length > 0 {
            markedText.mutableString.setString("")
            syncPreedit()
        }
    }

    public func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        []
    }

    public func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        guard let surface, range.length > 0 else { return nil }

        // macOS asks for ranges that do not match the selection in many
        // system behaviours, so this always answers with the selection, in
        // the terminal's font.
        var text = ghostty_text_s()
        guard ghostty_surface_read_selection(surface, &text) else { return nil }
        defer { ghostty_surface_free_text(surface, &text) }

        var attributes: [NSAttributedString.Key: Any] = [:]
        if let fontRaw = ghostty_surface_quicklook_font(surface) {
            // Ghostty hands over a copy of a CTFont; the dictionary retains
            // its own reference, so the copy is released.
            let font = Unmanaged<CTFont>.fromOpaque(fontRaw)
            attributes[.font] = font.takeUnretainedValue()
            font.release()
        }
        return NSAttributedString(string: String(cString: text.text), attributes: attributes)
    }

    public func characterIndex(for point: NSPoint) -> Int {
        0
    }

    public func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let surface else {
            return NSRect(x: frame.origin.x, y: frame.origin.y, width: 0, height: 0)
        }

        // Ghostty says where an input method's window should go.
        let cell = cellSize
        var x: Double = 0
        var y: Double = 0
        var width: Double = cell.width
        var height: Double = cell.height

        // QuickLook never asks for a range that matches the selection, so a
        // request like that gets the selection's top-left corner rather than
        // the cursor.
        if range.length > 0 && range != selectedRange() {
            var text = ghostty_text_s()
            if ghostty_surface_read_selection(surface, &text) {
                // Ghostty's own small offset, to sit where QuickLook expects.
                x = text.tl_px_x - 2
                y = text.tl_px_y + 2
                ghostty_surface_free_text(surface, &text)
            } else {
                ghostty_surface_ime_point(surface, &x, &y, &width, &height)
            }
        } else {
            ghostty_surface_ime_point(surface, &x, &y, &width, &height)
        }

        // With no characters asked for, the width is zero, so the dictation
        // indicator starts in the right place (Ghostty issue 8493).
        if range.length == 0, width > 0 {
            width = 0
            x += cell.width * Double(range.location + range.length)
        }

        // Ghostty counts from the top left; AppKit from the bottom left.
        let viewRect = NSRect(
            x: x,
            y: frame.size.height - y,
            width: width,
            height: max(height, cell.height))
        let windowRect = convert(viewRect, to: nil)
        guard let window else { return windowRect }
        return window.convertToScreen(windowRect)
    }

    public func insertText(_ string: Any, replacementRange: NSRange) {
        // Text must come with an event.
        guard NSApp.currentEvent != nil else { return }

        var chars = ""
        switch string {
        case let value as NSAttributedString:
            chars = value.string
        case let value as NSString:
            if let lead = LeadSurrogate(value) {
                leadSurrogate = lead
                chars = ""
            } else if let trail = TrailSurrogate(value) {
                // A trail without a lead is ignored, as Terminal.app does.
                chars = leadSurrogate?.encode(trail: trail) ?? ""
                leadSurrogate = nil
            } else {
                chars = value as String
                // Any other text clears a waiting lead. Joining a lead and a
                // trail on either side of other text would mean reading back
                // around the cursor, which costs too much.
                leadSurrogate = nil
            }
        default:
            return
        }

        // Inserted text ends the preedit.
        unmarkText()

        // Inside keyDown the text is gathered and sent there.
        if keyTextAccumulator != nil {
            keyTextAccumulator?.append(chars)
            return
        }

        // All committed text (input methods, dictation) is sent as key
        // events, so programs take it as typed input, never as a paste.
        if !chars.isEmpty {
            _ = committedTextAction(GHOSTTY_ACTION_PRESS, text: chars)
        }
    }

    /// Exists for two reasons: it keeps AppKit from beeping on selectors no
    /// one implements, and it lets command keys that nothing else handled be
    /// encoded. A key that came through performKeyEquivalent is sent back
    /// through the event system, and performKeyEquivalent then recognises it
    /// by its timestamp and passes it to keyDown.
    public override func doCommand(by selector: Selector) {
        if let lastPerformKeyEvent,
           let current = NSApp.currentEvent,
           lastPerformKeyEvent == current.timestamp {
            NSApp.sendEvent(current)
        }
    }
}

// MARK: Keyboard layout and surrogates

/// The current keyboard input source.
enum KeyboardLayout {
    /// The id of the current keyboard input source.
    static var id: String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
        else { return nil }
        return unsafeBitCast(pointer, to: CFString.self) as String
    }
}

/// A single UTF-16 lead surrogate, waiting for its trail.
struct LeadSurrogate {
    let char: UTF16Char

    init?(_ text: NSString) {
        guard text.length == 1 else { return nil }
        let char = text.character(at: 0)
        guard UTF16.isLeadSurrogate(char) else { return nil }
        self.char = char
    }

    func encode(trail: TrailSurrogate) -> String {
        String(decoding: [char, trail.char], as: UTF16.self)
    }
}

/// A single UTF-16 trail surrogate.
struct TrailSurrogate {
    let char: UTF16Char

    init?(_ text: NSString) {
        guard text.length == 1 else { return nil }
        let char = text.character(at: 0)
        guard UTF16.isTrailSurrogate(char) else { return nil }
        self.char = char
    }
}
