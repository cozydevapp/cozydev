// Ported from Ghostty's macOS app, at the tag in ghostty/VERSION:
// macos/Sources/Ghostty/NSEvent+Extension.swift (the key event and its text),
// macos/Sources/Ghostty/Ghostty.Input.swift (the modifier mapping and the
// binding flags) and macos/Sources/Helpers/Extensions/String+Extension.swift
// (the text of a key event).
// Ghostty is MIT licensed; see THIRD_PARTY_NOTICES.md.
import AppKit
import GhosttyKit

extension NSEvent {
    /// A Ghostty key event for a keyboard action.
    ///
    /// This does not set the text or composing fields: the text is a C string
    /// whose lifetime only the caller can keep, so the caller sets it.
    ///
    /// `translationMods` are the modifiers that really took part in
    /// translating the key into text, when they differ from the event's.
    func ghosttyKeyEvent(
        _ action: ghostty_input_action_e,
        translationMods: NSEvent.ModifierFlags? = nil
    ) -> ghostty_input_key_s {
        var key = ghostty_input_key_s()
        key.action = action
        key.keycode = UInt32(keyCode)
        key.text = nil
        key.composing = false

        // macOS has no easy way to tell which modifiers were consumed in
        // producing the text. Ghostty's heuristic, which has held for years:
        // control and command never take part in translating text, so
        // everything else is assumed to have.
        key.mods = modifierFlags.ghosttyMods
        key.consumed_mods = (translationMods ?? modifierFlags)
            .subtracting([.control, .command])
            .ghosttyMods

        // The unshifted codepoint is the codepoint with no modifiers at all;
        // multi-codepoint values are ignored. `characters(byApplyingModifiers:)`
        // rather than `charactersIgnoringModifiers`, because the latter
        // changes its behaviour while control is held.
        key.unshifted_codepoint = 0
        if type == .keyDown || type == .keyUp,
           let codepoint = characters(byApplyingModifiers: [])?.unicodeScalars.first {
            key.unshifted_codepoint = codepoint.value
        }
        return key
    }

    /// The text Ghostty should get with this key event. Ghostty encodes
    /// control characters itself, and AppKit's private-use code points for
    /// function keys are not text.
    var ghosttyCharacters: String? {
        GhosttyKeyText.characters(characters) { [modifierFlags] in
            self.characters(byApplyingModifiers: modifierFlags.subtracting(.control))
        }
    }
}

/// The pure parts of turning AppKit's key text into Ghostty's.
enum GhosttyKeyText {
    /// The text for a key event's characters. A single control character
    /// becomes the text the key makes without control (Ghostty's key encoder
    /// adds control itself); a single function-key code point in AppKit's
    /// private-use range (U+F700 to U+F8FF) becomes no text at all.
    static func characters(_ characters: String?, withoutControl: () -> String?) -> String? {
        guard let characters else { return nil }
        let scalars = characters.unicodeScalars
        if let scalar = scalars.first, scalars.index(after: scalars.startIndex) == scalars.endIndex {
            if scalar.value < 0x20 { return withoutControl() }
            if (0xF700...0xF8FF).contains(scalar.value) { return nil }
        }
        return characters
    }

    /// The string as the text of a terminal key event: nil when it is empty
    /// or begins with an ASCII control character (C0 or DEL). Ghostty
    /// encodes control characters itself, so that the physical key and its
    /// modifiers stay available to protocols such as the Kitty keyboard
    /// protocol.
    static func eventText(_ text: String?) -> String? {
        guard let text, let first = text.unicodeScalars.first else { return nil }
        if first.value < 0x20 || first.value == 0x7F { return nil }
        return text
    }

    /// True when `text` is a single C0 control character arriving while an
    /// input method is composing. Such input belongs to the input method and
    /// must not reach the terminal.
    static func isComposingControlInput(_ text: String?, composing: Bool) -> Bool {
        guard composing, let text else { return false }
        let scalars = text.unicodeScalars
        guard let scalar = scalars.first,
              scalars.index(after: scalars.startIndex) == scalars.endIndex
        else { return false }
        return scalar.value < 0x20
    }
}

extension NSEvent.ModifierFlags {
    /// The modifiers as Ghostty's mods, with the right-hand side of each
    /// modifier marked. Ghostty cannot tell that both sides are held, and
    /// does not need to.
    var ghosttyMods: ghostty_input_mods_e {
        var mods = GHOSTTY_MODS_NONE.rawValue
        if contains(.shift) { mods |= GHOSTTY_MODS_SHIFT.rawValue }
        if contains(.control) { mods |= GHOSTTY_MODS_CTRL.rawValue }
        if contains(.option) { mods |= GHOSTTY_MODS_ALT.rawValue }
        if contains(.command) { mods |= GHOSTTY_MODS_SUPER.rawValue }
        if contains(.capsLock) { mods |= GHOSTTY_MODS_CAPS.rawValue }

        let raw = rawValue
        if raw & UInt(NX_DEVICERSHIFTKEYMASK) != 0 { mods |= GHOSTTY_MODS_SHIFT_RIGHT.rawValue }
        if raw & UInt(NX_DEVICERCTLKEYMASK) != 0 { mods |= GHOSTTY_MODS_CTRL_RIGHT.rawValue }
        if raw & UInt(NX_DEVICERALTKEYMASK) != 0 { mods |= GHOSTTY_MODS_ALT_RIGHT.rawValue }
        if raw & UInt(NX_DEVICERCMDKEYMASK) != 0 { mods |= GHOSTTY_MODS_SUPER_RIGHT.rawValue }
        return ghostty_input_mods_e(mods)
    }

    /// Ghostty's mods as AppKit's four main modifiers. Sides and caps lock
    /// are left out.
    init(ghosttyMods mods: ghostty_input_mods_e) {
        self.init()
        if mods.rawValue & GHOSTTY_MODS_SHIFT.rawValue != 0 { insert(.shift) }
        if mods.rawValue & GHOSTTY_MODS_CTRL.rawValue != 0 { insert(.control) }
        if mods.rawValue & GHOSTTY_MODS_ALT.rawValue != 0 { insert(.option) }
        if mods.rawValue & GHOSTTY_MODS_SUPER.rawValue != 0 { insert(.command) }
    }

    /// The flags to translate a key with: the event's own flags, with shift,
    /// control, option and command set exactly as Ghostty's translation mods
    /// say. The event carries hidden bits that matter for some dead keys, so
    /// the translation mods cannot be used directly.
    func translated(by ghostty: NSEvent.ModifierFlags) -> NSEvent.ModifierFlags {
        var result = self
        for flag in [NSEvent.ModifierFlags.shift, .control, .option, .command] {
            if ghostty.contains(flag) {
                result.insert(flag)
            } else {
                result.remove(flag)
            }
        }
        return result
    }
}

/// What `ghostty_surface_key_is_binding` says about a key.
struct GhosttyBindingFlags: OptionSet {
    let rawValue: UInt32

    static let consumed = GhosttyBindingFlags(rawValue: GHOSTTY_BINDING_FLAGS_CONSUMED.rawValue)
    static let all = GhosttyBindingFlags(rawValue: GHOSTTY_BINDING_FLAGS_ALL.rawValue)
    static let global = GhosttyBindingFlags(rawValue: GHOSTTY_BINDING_FLAGS_GLOBAL.rawValue)
    static let performable = GhosttyBindingFlags(rawValue: GHOSTTY_BINDING_FLAGS_PERFORMABLE.rawValue)

    /// Whether the main menu may be offered the key first: only a consumed
    /// binding that is neither `all` (the menu works through the first
    /// responder, one surface) nor `performable` (the menu would always
    /// consume it). An unconsumed binding passes through to the terminal,
    /// so the menu must not take it.
    var offersToMenu: Bool {
        isDisjoint(with: [.all, .performable]) && contains(.consumed)
    }
}
