import AppKit
import CozyCore
import GhosttyKit

// Ported from Ghostty's macOS app (MIT): `Ghostty.Config.keyboardShortcut(for:)` and `Ghostty.keyboardShortcut(for:)`
// in macos/Sources/Ghostty/Ghostty.Config.swift and Ghostty.Input.swift, at the tag in ghostty/VERSION. They answer
// with SwiftUI's key types; this answers with a `MenuKey`, so the module imports no SwiftUI.
extension GhosttyConfig {
    /// The key the config binds to `action` (the action as the file writes it, `new_tab` or `goto_tab:1`), as a menu
    /// item shows it. Ghostty's reverse map holds the binding added last, and leaves out performable ones. Nil for
    /// no binding, and for one a menu cannot show: a key sequence's trigger, a catch-all, a function key, a physical
    /// key the layout has no character for.
    public func menuKey(for action: String) -> MenuKey? {
        let trigger = ghostty_config_trigger(raw, action, UInt(action.utf8.count))
        let mods = trigger.mods.rawValue
        let key: String
        switch trigger.tag {
        case GHOSTTY_TRIGGER_PHYSICAL:
            let physical = trigger.key.physical
            if let special = Self.functionalKeys[physical] {
                key = special
            } else {
                guard
                    Self.writingSystemKeys.contains(physical.rawValue),
                    let keyCode = Self.keyCodes[physical],
                    // Command can select a distinct layout table; the other modifiers stay in the menu's mask.
                    let character = Self.layoutCharacter(keyCode: keyCode, command: mods & GHOSTTY_MODS_SUPER.rawValue != 0)
                else { return nil }
                key = character
            }
        case GHOSTTY_TRIGGER_UNICODE:
            guard
                trigger.key.unicode != 0,
                let scalar = UnicodeScalar(trigger.key.unicode),
                let lowered = Character(scalar).lowercased().first
            else { return nil }
            key = String(lowered)
        default:
            return nil
        }
        return MenuKey(
            key: key,
            command: mods & GHOSTTY_MODS_SUPER.rawValue != 0,
            shift: mods & GHOSTTY_MODS_SHIFT.rawValue != 0,
            option: mods & GHOSTTY_MODS_ALT.rawValue != 0,
            control: mods & GHOSTTY_MODS_CTRL.rawValue != 0)
    }

    /// The W3C "Writing System Keys" range of Ghostty's key enum.
    private static let writingSystemKeys = GHOSTTY_KEY_BACKQUOTE.rawValue...GHOSTTY_KEY_SLASH.rawValue

    /// What AppKit's menu takes for the keys that are not characters.
    private static let functionalKeys: [ghostty_input_key_e: String] = [
        GHOSTTY_KEY_ARROW_UP: scalar(NSUpArrowFunctionKey),
        GHOSTTY_KEY_ARROW_DOWN: scalar(NSDownArrowFunctionKey),
        GHOSTTY_KEY_ARROW_LEFT: scalar(NSLeftArrowFunctionKey),
        GHOSTTY_KEY_ARROW_RIGHT: scalar(NSRightArrowFunctionKey),
        GHOSTTY_KEY_HOME: scalar(NSHomeFunctionKey),
        GHOSTTY_KEY_END: scalar(NSEndFunctionKey),
        GHOSTTY_KEY_DELETE: scalar(NSDeleteFunctionKey),
        GHOSTTY_KEY_PAGE_UP: scalar(NSPageUpFunctionKey),
        GHOSTTY_KEY_PAGE_DOWN: scalar(NSPageDownFunctionKey),
        GHOSTTY_KEY_ESCAPE: "\u{1b}",
        GHOSTTY_KEY_ENTER: "\r",
        GHOSTTY_KEY_TAB: "\t",
        GHOSTTY_KEY_BACKSPACE: "\u{8}",
        GHOSTTY_KEY_SPACE: " ",
    ]

    private static func scalar(_ code: Int) -> String {
        String(UnicodeScalar(UInt32(code)).map(Character.init) ?? " ")
    }

    /// AppKit retranslates a physical keycode against the current input source without changing its dead key
    /// state; main thread only, as Ghostty's helper says.
    private static func layoutCharacter(keyCode: UInt16, command: Bool) -> String? {
        guard
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: keyCode),
            let result = event.characters(byApplyingModifiers: command ? .command : []),
            result.count == 1
        else { return nil }
        return result.lowercased()
    }

    /// Macintosh virtual keycodes of the writing-system keys, from Ghostty's src/input/keycodes.zig.
    private static let keyCodes: [ghostty_input_key_e: UInt16] = [
        GHOSTTY_KEY_BACKQUOTE: 0x32, GHOSTTY_KEY_BACKSLASH: 0x2a, GHOSTTY_KEY_BRACKET_LEFT: 0x21,
        GHOSTTY_KEY_BRACKET_RIGHT: 0x1e, GHOSTTY_KEY_COMMA: 0x2b, GHOSTTY_KEY_DIGIT_0: 0x1d,
        GHOSTTY_KEY_DIGIT_1: 0x12, GHOSTTY_KEY_DIGIT_2: 0x13, GHOSTTY_KEY_DIGIT_3: 0x14,
        GHOSTTY_KEY_DIGIT_4: 0x15, GHOSTTY_KEY_DIGIT_5: 0x17, GHOSTTY_KEY_DIGIT_6: 0x16,
        GHOSTTY_KEY_DIGIT_7: 0x1a, GHOSTTY_KEY_DIGIT_8: 0x1c, GHOSTTY_KEY_DIGIT_9: 0x19,
        GHOSTTY_KEY_EQUAL: 0x18, GHOSTTY_KEY_INTL_BACKSLASH: 0x0a, GHOSTTY_KEY_INTL_RO: 0x5e,
        GHOSTTY_KEY_INTL_YEN: 0x5d,
        GHOSTTY_KEY_A: 0x00, GHOSTTY_KEY_B: 0x0b, GHOSTTY_KEY_C: 0x08, GHOSTTY_KEY_D: 0x02, GHOSTTY_KEY_E: 0x0e,
        GHOSTTY_KEY_F: 0x03, GHOSTTY_KEY_G: 0x05, GHOSTTY_KEY_H: 0x04, GHOSTTY_KEY_I: 0x22, GHOSTTY_KEY_J: 0x26,
        GHOSTTY_KEY_K: 0x28, GHOSTTY_KEY_L: 0x25, GHOSTTY_KEY_M: 0x2e, GHOSTTY_KEY_N: 0x2d, GHOSTTY_KEY_O: 0x1f,
        GHOSTTY_KEY_P: 0x23, GHOSTTY_KEY_Q: 0x0c, GHOSTTY_KEY_R: 0x0f, GHOSTTY_KEY_S: 0x01, GHOSTTY_KEY_T: 0x11,
        GHOSTTY_KEY_U: 0x20, GHOSTTY_KEY_V: 0x09, GHOSTTY_KEY_W: 0x0d, GHOSTTY_KEY_X: 0x07, GHOSTTY_KEY_Y: 0x10,
        GHOSTTY_KEY_Z: 0x06,
        GHOSTTY_KEY_MINUS: 0x1b, GHOSTTY_KEY_PERIOD: 0x2f, GHOSTTY_KEY_QUOTE: 0x27, GHOSTTY_KEY_SEMICOLON: 0x29,
        GHOSTTY_KEY_SLASH: 0x2c,
    ]
}
