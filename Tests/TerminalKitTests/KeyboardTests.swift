import AppKit
import Testing
@testable import TerminalKit

// The tests do not import GhosttyKit, so Ghostty's mods are compared by
// their values in ghostty.h: shift 1, ctrl 2, alt 4, super 8, caps 16, and
// the right-hand sides 64, 128, 256 and 512.
@Suite struct ModifierMappingTests {
    @Test func mainModifiersMapOneToOne() {
        #expect(NSEvent.ModifierFlags().ghosttyMods.rawValue == 0)
        #expect(NSEvent.ModifierFlags.shift.ghosttyMods.rawValue == 1)
        #expect(NSEvent.ModifierFlags.control.ghosttyMods.rawValue == 2)
        #expect(NSEvent.ModifierFlags.option.ghosttyMods.rawValue == 4)
        #expect(NSEvent.ModifierFlags.command.ghosttyMods.rawValue == 8)
        #expect(NSEvent.ModifierFlags.capsLock.ghosttyMods.rawValue == 16)
        #expect(NSEvent.ModifierFlags([.shift, .option, .command]).ghosttyMods.rawValue == 1 | 4 | 8)
    }

    // The device bits for the right-hand keys (NX_DEVICER*KEYMASK) mark the
    // side, which macos-option-as-alt = left or right depends on.
    @Test func rightHandSideIsMarked() {
        let rightOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x40)
        #expect(rightOption.ghosttyMods.rawValue == 4 | 256)
        let rightShift = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.shift.rawValue | 0x04)
        #expect(rightShift.ghosttyMods.rawValue == 1 | 64)
        let rightControl = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.control.rawValue | 0x2000)
        #expect(rightControl.ghosttyMods.rawValue == 2 | 128)
        let rightCommand = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.command.rawValue | 0x10)
        #expect(rightCommand.ghosttyMods.rawValue == 8 | 512)
        // The left-hand device bit is not a side.
        let leftOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x20)
        #expect(leftOption.ghosttyMods.rawValue == 4)
    }

    @Test func ghosttyModsBackToTheFourMainFlags() {
        let all: NSEvent.ModifierFlags = [.shift, .control, .option, .command, .capsLock]
        #expect(NSEvent.ModifierFlags(ghosttyMods: all.ghosttyMods) == [.shift, .control, .option, .command])
        #expect(NSEvent.ModifierFlags(ghosttyMods: NSEvent.ModifierFlags().ghosttyMods) == [])
    }

    // Option-as-alt: Ghostty takes option out of the translation mods, and
    // the event's other bits (here the right-option device bit) survive.
    @Test func translationKeepsHiddenBits() {
        let event = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x40)
        let translated = event.translated(by: [])
        #expect(!translated.contains(.option))
        #expect(translated.rawValue & 0x40 != 0)
        #expect(event.translated(by: [.option]) == event)
        #expect(NSEvent.ModifierFlags.shift.translated(by: [.shift, .control]) == [.shift, .control])
    }
}

@Suite struct KeyTextTests {
    @Test func ordinaryTextPassesThrough() {
        #expect(GhosttyKeyText.characters("a", withoutControl: { "x" }) == "a")
        #expect(GhosttyKeyText.characters("å", withoutControl: { "x" }) == "å")
        #expect(GhosttyKeyText.characters("ab", withoutControl: { "x" }) == "ab")
        #expect(GhosttyKeyText.characters(nil, withoutControl: { "x" }) == nil)
    }

    // Ctrl+C gives "\u{03}"; Ghostty gets "c" and adds control itself.
    @Test func singleControlCharacterBecomesTheKeyWithoutControl() {
        #expect(GhosttyKeyText.characters("\u{03}", withoutControl: { "c" }) == "c")
        #expect(GhosttyKeyText.characters("\u{1B}", withoutControl: { "\u{1B}" }) == "\u{1B}")
    }

    // AppKit's function keys (arrows U+F700 to U+F703, F1 U+F704, ...) are
    // not text; Ghostty encodes them from the key code.
    @Test func functionKeyPrivateUseIsNotText() {
        #expect(GhosttyKeyText.characters("\u{F700}", withoutControl: { "x" }) == nil)
        #expect(GhosttyKeyText.characters("\u{F704}", withoutControl: { "x" }) == nil)
        #expect(GhosttyKeyText.characters("\u{F8FF}", withoutControl: { "x" }) == nil)
        #expect(GhosttyKeyText.characters("\u{F6FF}", withoutControl: { "x" }) == "\u{F6FF}")
        #expect(GhosttyKeyText.characters("\u{F900}", withoutControl: { "x" }) == "\u{F900}")
    }

    @Test func eventTextDropsLeadingControlsAndEmpty() {
        #expect(GhosttyKeyText.eventText(nil) == nil)
        #expect(GhosttyKeyText.eventText("") == nil)
        #expect(GhosttyKeyText.eventText("\u{1B}") == nil)
        #expect(GhosttyKeyText.eventText("\u{7F}") == nil)
        #expect(GhosttyKeyText.eventText("\r") == nil)
        #expect(GhosttyKeyText.eventText("é") == "é")
        #expect(GhosttyKeyText.eventText("日本") == "日本")
        #expect(GhosttyKeyText.eventText(" ") == " ")
    }

    @Test func controlInputDuringCompositionBelongsToTheInputMethod() {
        #expect(GhosttyKeyText.isComposingControlInput("\u{08}", composing: true))
        #expect(GhosttyKeyText.isComposingControlInput("\u{1B}", composing: true))
        #expect(!GhosttyKeyText.isComposingControlInput("\u{08}", composing: false))
        #expect(!GhosttyKeyText.isComposingControlInput("a", composing: true))
        #expect(!GhosttyKeyText.isComposingControlInput("\u{08}\u{08}", composing: true))
        #expect(!GhosttyKeyText.isComposingControlInput(nil, composing: true))
        // DEL is not C0.
        #expect(!GhosttyKeyText.isComposingControlInput("\u{7F}", composing: true))
    }
}

@Suite struct KeyboardRuleTests {
    @Test func arrowsReplayAfterACommitExceptPlainLeft() {
        #expect(TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x7E, flags: []))  // up
        #expect(TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x7D, flags: []))  // down
        #expect(TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x7C, flags: []))  // right
        #expect(!TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x7B, flags: []))  // left
        #expect(TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x7B, flags: .shift))
        #expect(!TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x24, flags: []))  // return
        #expect(!TerminalSurfaceView.shouldReplayCommittedPreeditKey(keyCode: 0x31, flags: []))  // space
    }

    @Test func onlyConsumedPlainBindingsGoToTheMenuFirst() {
        #expect(GhosttyBindingFlags.consumed.offersToMenu)
        #expect(!GhosttyBindingFlags().offersToMenu)
        #expect(!GhosttyBindingFlags([.consumed, .all]).offersToMenu)
        #expect(!GhosttyBindingFlags([.consumed, .performable]).offersToMenu)
        #expect(GhosttyBindingFlags([.consumed, .global]).offersToMenu)
    }

    @Test func surrogatesJoin() {
        let emoji = "😀" as NSString
        let lead = LeadSurrogate(emoji.substring(with: NSRange(location: 0, length: 1)) as NSString)
        let trail = TrailSurrogate(emoji.substring(with: NSRange(location: 1, length: 1)) as NSString)
        #expect(lead != nil && trail != nil)
        if let lead, let trail { #expect(lead.encode(trail: trail) == "😀") }
        #expect(LeadSurrogate("a") == nil)
        #expect(TrailSurrogate("ab") == nil)
        #expect(LeadSurrogate(emoji) == nil)
    }
}
