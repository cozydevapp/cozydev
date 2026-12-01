import CozyCore
import Foundation
import Testing
@testable import TerminalKit

@Suite struct GhosttyConfigTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cozydev-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func write(_ name: String, _ text: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func plan(user: URL?) -> ConfigPlan {
        var p = CozyConfig.plan(environment: [:], home: dir, fileExists: { _ in false })
        p.userFile = user
        return p
    }

    @Test func defaultsLoadClean() {
        #expect(GhosttyConfig(plan: plan(user: nil), cliArgs: []).diagnostics.isEmpty)
    }

    @Test func lockedBeatsUserAndInclude() throws {
        let inc = try write("inc", "background-opacity = 1\nbackground-opacity-cells-alpha = 1\nglyph-rim-radius = 3\n")
        let user = try write("user", "font-size = 15\nconfig-file = \(inc.path)\n")
        let c = GhosttyConfig(plan: plan(user: user), cliArgs: [])
        #expect(c.double("background-opacity") == 0)
        #expect(c.double("background-opacity-cells-alpha") == 0.45)
        let lockedRadius = try #require(CozyConfig.locked.first { $0.key == "glyph-rim-radius" }.flatMap { Double($0.value) })
        #expect(lockedRadius != 3)
        #expect(c.double("glyph-rim-radius") == lockedRadius)
        #expect(c.double("font-size") == 15)
    }

    @Test func cliBeatsUser() throws {
        let user = try write("user", "font-size = 15\n")
        let c = GhosttyConfig(plan: plan(user: user), cliArgs: ["--font-size=17"])
        #expect(c.double("font-size") == 17)
    }

    @Test func badKeyIsADiagnosticNotACrash() throws {
        let user = try write("user", "no-such-key = 1\n")
        let c = GhosttyConfig(plan: plan(user: user), cliArgs: [])
        #expect(c.diagnostics.count == 1 && c.diagnostics[0].contains("no-such-key"))
    }

    @Test func theFileWinsOverTheWindowAndTheLockedKeysOverBoth() throws {
        let user = try write("user", "font-size = 17\nbackground-opacity = 1\n")
        var p = plan(user: user)
        p.window = "font-size = 15\nfont-thicken = true\nbackground-opacity = 0.5\n"
        let c = GhosttyConfig(plan: p, cliArgs: [])
        #expect(c.double("font-size") == 17 && c.bool("font-thicken") == true && c.double("background-opacity") == 0)
        p.userFile = nil
        #expect(GhosttyConfig(plan: p, cliArgs: []).double("font-size") == 15)
    }

    @Test func theWindowsOwnLinesAreOnesGhosttyTakes() {
        var p = plan(user: nil)
        let values = WindowValues(fontFamily: "JetBrains Mono", fontSize: 14.5, fontThicken: true)
        p.window = values.lines
        p.windowFamily = values.familyLine
        let c = GhosttyConfig(plan: p, cliArgs: [])
        #expect(c.diagnostics.isEmpty && c.double("font-size") == 14.5 && c.bool("font-thicken") == true)
    }

    @Test func whatThePersonDecidesIsNamedWithItsValue() throws {
        let user = try write("user", "font-size = 17\nfont-family = Menlo\n")
        var p = plan(user: user)
        p.window = "font-size = 15\nfont-thicken = true\n"
        #expect(GhosttyConfig.fileWins(plan: p, cliArgs: []) == FileWins(fontFamily: "Menlo", fontSize: 17, fontThicken: nil))
        // The same value as the window's is still the file's: else the row would lock only once it is dragged.
        let same = try write("same", "font-size = 15\nfont-thicken = false\n")
        p.userFile = same
        #expect(GhosttyConfig.fileWins(plan: p, cliArgs: []) == FileWins(fontFamily: nil, fontSize: 15, fontThicken: false))
        // A launch argument is the person's side too.
        p.userFile = nil
        #expect(GhosttyConfig.fileWins(plan: p, cliArgs: ["--font-size=19"]) == FileWins(fontFamily: nil, fontSize: 19, fontThicken: nil))
        #expect(GhosttyConfig.fileWins(plan: p, cliArgs: []) == FileWins())
    }

    @Test func aFamilyInAnIncludeAddsNothingTheWindowCouldChange() throws {
        // ghostty_config_get answers false for font-family (spar 2), so the
        // list cannot be read back. Ghostty appends each font-family line
        // (Config.zig:164), so the window's line, loaded after the includes,
        // lands behind the person's family. What is checked here: the window's
        // family line changes no font key that can be read, and is no error.
        let inc = try write("inc", "font-family = Menlo\n")
        let user = try write("user", "config-file = \(inc.path)\n")
        var p = plan(user: user)
        let without = GhosttyConfig(plan: p, cliArgs: [])
        p.windowFamily = "font-family = Monaco\n"
        let with = GhosttyConfig(plan: p, cliArgs: [])
        #expect(with.diagnostics.isEmpty)
        for key in ["font-size", "font-thicken-strength"] { #expect(with.double(key) == without.double(key), "\(key)") }
        #expect(with.bool("font-thicken") == without.bool("font-thicken"))
        // And an include's family is not visible to fileWins, only the main file's.
        #expect(GhosttyConfig.fileWins(plan: p, cliArgs: []).fontFamily == nil)
    }

    @Test func aNewConfigFileChangesNothing() throws {
        let user = try write("starter", ConfigFileStarter.text)
        let with = GhosttyConfig(plan: plan(user: user), cliArgs: []), without = GhosttyConfig(plan: plan(user: nil), cliArgs: [])
        #expect(with.diagnostics.isEmpty && with.double("font-size") == without.double("font-size"))
    }

    @Test func aFileWithTwoFamiliesLocksOnTheFirstTheFaceComesFrom() throws {
        // Ghostty appends each font-family line, and the first is the face the text is drawn in; a reset
        // (an empty value) starts the list again.
        let two = try write("two", "font-family = Menlo\nfont-family = Monaco\n")
        #expect(GhosttyConfig.fileWins(plan: plan(user: two), cliArgs: []).fontFamily == "Menlo")
        let reset = try write("reset", "font-family = Menlo\nfont-family = \"\"\nfont-family = Monaco\nfont-family = Courier\n")
        #expect(GhosttyConfig.fileWins(plan: plan(user: reset), cliArgs: []).fontFamily == "Monaco")
    }

    @Test func withNoFileEveryItemInTheTableHasGhosttysKey() {
        // The invariant the first table broke: Copy, Paste and Find… would have lost their keys.
        let c = GhosttyConfig(plan: plan(user: nil), cliArgs: [])
        for (item, action) in MenuKeys.actions { #expect(c.menuKey(for: action) != nil, "\(item) (\(action))") }
        #expect(c.menuKey(for: "open_config") == MenuKey(key: ",", command: true, shift: false, option: false, control: false))
        #expect(c.menuKey(for: "close_surface") == MenuKey(key: "w", command: true, shift: false, option: false, control: false))
    }

    @Test func aMenuItemShowsTheKeyTheFileBindsToItsAction() throws {
        let user = try write("user", "keybind = cmd+shift+y=new_tab\nkeybind = cmd+t=unbind\n")
        let c = GhosttyConfig(plan: plan(user: user), cliArgs: [])
        #expect(c.menuKey(for: "new_tab") == MenuKey(key: "y", command: true, shift: true, option: false, control: false))
    }

    @Test func ofTwoKeysForAnActionTheOneBoundLastShows() throws {
        // Review Focus 5: Ghostty's reverse map holds the binding added last.
        let user = try write("user", "keybind = cmd+shift+y=new_tab\n")
        #expect(GhosttyConfig(plan: plan(user: user), cliArgs: []).menuKey(for: "new_tab")?.key == "y")
    }

    @Test func anActionWithNoKeyOrOneAMenuCannotShowHasNone() throws {
        let user = try write("user", "keybind = cmd+n=unbind\nkeybind = ctrl+a>n=new_window\n")
        let c = GhosttyConfig(plan: plan(user: user), cliArgs: [])
        #expect(c.menuKey(for: "new_window") == nil)
        #expect(c.menuKey(for: "no_such_action") == nil)
        // Performable only: this is why Copy stays out of the table.
        #expect(GhosttyConfig(plan: plan(user: nil), cliArgs: []).menuKey(for: "copy_to_clipboard") == nil)
    }

    @Test func cozydevsColoursLieUnderThePersonsFile() throws {
        var p = plan(user: nil)
        p.look = LookPalette(LookColors([.blue: RGB(hex: "#123456")!])).themeText
        let alone = GhosttyConfig(plan: p, cliArgs: [])
        #expect(alone.diagnostics.isEmpty)
        #expect(alone.paletteColor(12) == RGB(hex: "#123456") && alone.color("background") == LookPalette.ink)
        #expect(alone.color("foreground") == LookColors.cozydev[.text])

        p.userFile = try write("lines", "palette = 12=#111111\n")          // one colour of the person's
        let lines = GhosttyConfig(plan: p, cliArgs: [])
        #expect(lines.paletteColor(12) == RGB(hex: "#111111") && lines.paletteColor(10) == LookColors.cozydev[.done])

        let theirs = try write("their-theme", "palette = 3=#333333\nbackground = #666666\n")
        p.userFile = try write("names", "theme = \(theirs.path)\n")        // a theme of the person's wins whole
        let named = GhosttyConfig(plan: p, cliArgs: [])
        #expect(named.color("background") == RGB(hex: "#666666") && named.paletteColor(3) == RGB(hex: "#333333"))
        #expect(named.paletteColor(12) != RGB(hex: "#123456"))
    }

    @Test func theSixRowNumbersTakeTheirColours() {
        var p = plan(user: nil)
        p.look = LookPalette(.cozydev).themeText
        let c = GhosttyConfig(plan: p, cliArgs: [])
        #expect(c.paletteColor(LookPalette.rows.added) == LookColors.cozydev[.added])
        #expect(c.paletteColor(LookPalette.rows.removedWord) == LookPalette.word(LookColors.cozydev[.removed]))
        #expect(c.paletteColor(21) != LookColors.cozydev[.added])            // a neighbour keeps the table's own
    }

    @Test func whatThePersonsFileDecidesOfTheColoursIsNamed() throws {
        var p = plan(user: try write("user", "palette = 12=#111111\nforeground = #eeeeee\n"))
        p.look = LookPalette(.cozydev).themeText
        let got = GhosttyConfig.fileColors(plan: p, cliArgs: [])
        #expect(got.decides(.palette(12)) == RGB(hex: "#111111") && got.decides(.foreground) == RGB(hex: "#eeeeee"))
        #expect(got.decides(.palette(10)) == nil && got.decides(.palette(22)) == nil && got.background == nil)
        // A colour of the file's that happens to be cozydev's own is still the file's.
        p.userFile = try write("same", "palette = 10=\(LookColors.cozydev[.done].hex)\n")
        #expect(GhosttyConfig.fileColors(plan: p, cliArgs: []).decides(.palette(10)) == LookColors.cozydev[.done])
    }

    @Test func aFolderGhosttyWouldReadAsALightAndDarkPairIsNotUsed() {
        // Review Focus 2.
        #expect(GhosttyConfig.lookThemeFolder(temporary: "/var/folders/ab/T") == "/var/folders/ab/T")
        for odd in ["/Volumes/a,b/T", "/Volumes/c:d/T", "/Volumes/e=f/T"] {
            #expect(GhosttyConfig.lookThemeFolder(temporary: odd) == "/private/tmp", "\(odd)")
        }
    }

    @Test func aPlanNobodyTouchedDrawsInCozydevsColours() {
        let p = CozyConfig.plan(environment: [:], home: URL(fileURLWithPath: "/nonexistent"), fileExists: { _ in false })
        let c = GhosttyConfig(plan: p, cliArgs: [])
        #expect(c.color("background") == LookPalette.ink && c.color("foreground") == LookColors.cozydev[.text])
        #expect(c.paletteColor(12) == LookColors.cozydev[.blue])
    }
}
