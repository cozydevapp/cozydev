import Foundation
import Testing
@testable import CozyCore

/// The colours' switch: the theme file and `theme` in the settings, turned on and off together, and never half.
@Suite struct ClaudeColorsTests {
    let scratchFolder: URL

    init() throws {
        scratchFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cozydev-claude-colors-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratchFolder, withIntermediateDirectories: true)
    }

    /// A settings file holding `settings` and a themes folder with no theme file yet, both in a folder of their own.
    func scratch(settings: String) throws -> (ClaudeSettingsFile, ClaudeThemeFile) {
        let folder = scratchFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent("settings.json")
        try Data(settings.utf8).write(to: path)
        return (ClaudeSettingsFile(path: path.path), ClaudeThemeFile(path: folder.appendingPathComponent("themes/cozydev.json").path))
    }

    @Test func offPutsBackTheThemeThatStoodAndTheFileStays() throws {
        let (settings, themeFile) = try scratch(settings: #"{"theme": "dark"}"#)
        let kept = try ClaudeColors.turnOn(settings: settings, themeFile: themeFile, json: "{}", kept: nil)
        #expect(ClaudeColors.row(settings: settings, themeFile: themeFile) == .on && themeFile.isThere)
        // On again, as the sheet after the switch: what stood before is not forgotten.
        #expect(try ClaudeColors.turnOn(settings: settings, themeFile: themeFile, json: "{}", kept: kept) == kept)
        try ClaudeColors.turnOff(settings: settings, kept: kept)
        #expect(try settings.theme() == "dark" && themeFile.isThere)
        #expect(ClaudeColors.row(settings: settings, themeFile: themeFile) == .off)
    }

    @Test func whereNoThemeStoodNoneIsLeft() throws {
        let (settings, themeFile) = try scratch(settings: #"{"model": "opus"}"#)
        let kept = try ClaudeColors.turnOn(settings: settings, themeFile: themeFile, json: "{}", kept: nil)
        try ClaudeColors.turnOff(settings: settings, kept: kept)
        #expect(try settings.theme() == nil)
    }

    @Test func aThemePickedInClaudeCodeMeanwhileShowsAsOffAndIsNotReplaced() throws {
        let (settings, themeFile) = try scratch(settings: #"{"theme": "dark"}"#)
        let kept = try ClaudeColors.turnOn(settings: settings, themeFile: themeFile, json: "{}", kept: nil)
        try settings.setTheme("light")                                   // the person, in /theme
        #expect(ClaudeColors.row(settings: settings, themeFile: themeFile) == .off)
        try ClaudeColors.turnOff(settings: settings, kept: kept)
        #expect(try settings.theme() == "light")
    }

    @Test func nothingIsHalfDone() throws {
        // Review Focus 4. A theme file that cannot be written leaves the settings as they were.
        let (settings, _) = try scratch(settings: #"{"theme": "dark"}"#)
        let folder = scratchFolder.appendingPathComponent("blocked/cozydev.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let blocked = ClaudeThemeFile(path: folder.path)
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try ClaudeColors.turnOn(settings: settings, themeFile: blocked, json: "{}", kept: nil) }
        #expect(try settings.theme() == "dark")
        // Settings that refuse leave the switch off; the theme file that was written names nothing and harms nothing.
        let (broken, themeFile) = try scratch(settings: "{ not json")
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try ClaudeColors.turnOn(settings: broken, themeFile: themeFile, json: "{}", kept: nil) }
        #expect(ClaudeColors.row(settings: broken, themeFile: themeFile) != .on)
        // A theme named with its file gone (taken out by hand) shows as off.
        let (named, missing) = try scratch(settings: #"{"theme": "custom:cozydev"}"#)
        #expect(ClaudeColors.row(settings: named, themeFile: missing) == .off)
    }

    @Test func aThemeThatIsNotANameIsNeverReplacedSinceItCouldNotBePutBack() throws {
        // Found by the branch's review: turned on and off, such a theme was taken out.
        let (settings, themeFile) = try scratch(settings: #"{"theme": {"light": "x"}}"#)
        #expect(throws: ClaudeSettingsFile.Refusal.self) { try ClaudeColors.turnOn(settings: settings, themeFile: themeFile, json: "{}", kept: nil) }
        #expect(!themeFile.isThere)
        #expect(try String(contentsOfFile: settings.path, encoding: .utf8).contains(#""light""#))
        if case .refused = ClaudeColors.row(settings: settings, themeFile: themeFile) {} else { Issue.record("the row does not say why") }
        // Turned off with such a theme standing (written by hand meanwhile), nothing is said and nothing is written.
        try ClaudeColors.turnOff(settings: settings, kept: "=dark")
        #expect(try String(contentsOfFile: settings.path, encoding: .utf8).contains(#""light""#))
    }

    @Test func aThemeOfNullIsNoThemeAndTheColoursCanBeTurnedOn() throws {
        // Found by the second review round: null was refused as not a name, though nothing stood to be lost.
        let (settings, themeFile) = try scratch(settings: #"{"theme": null}"#)
        let kept = try ClaudeColors.turnOn(settings: settings, themeFile: themeFile, json: "{}", kept: nil)
        #expect(kept == "-" && ClaudeColors.row(settings: settings, themeFile: themeFile) == .on)
    }
}
