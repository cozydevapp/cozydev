import Testing
@testable import CozyCore

@Suite struct WindowValuesTests {
    @Test func theWindowsLinesNameOnlyWhatWasChosen() {
        #expect(WindowValues().lines == "" && WindowValues().familyLine == "")
        let all = WindowValues(fontFamily: "JetBrains Mono", fontSize: 14.5, fontThicken: true)
        #expect(all.lines == "font-size = 14.5\nfont-thicken = true\n")
        #expect(all.familyLine == "font-family = JetBrains Mono\n")
        #expect(WindowValues(fontSize: 15).lines == "font-size = 15\n")
    }

    @Test func aFamilyThatCouldBreakTheLineIsLeftOut() {
        for odd in ["Menlo\nfont-size = 99", "", "   "] { #expect(WindowValues(fontFamily: odd).familyLine == "", "\(odd)") }
    }

    @Test func aFilesLastWordOnAKeyIsItsValue() {
        let text = "# font-family = Nope\n font-family = \"JetBrains Mono\"\nfont-size=14\nfont-family = Menlo  \n"
        #expect(ConfigFileText.value(of: "font-family", in: text) == "Menlo")
        #expect(ConfigFileText.value(of: "font-size", in: text) == "14")
        #expect(ConfigFileText.value(of: "font-thicken", in: text) == nil)
        #expect(ConfigFileText.value(of: "font", in: text) == nil)
        // An empty value resets the list in Ghostty: the person has then set no family.
        #expect(ConfigFileText.value(of: "font-family", in: "font-family = Menlo\nfont-family = \"\"\n") == nil)
    }

    @Test func aFileThatIsThereButCannotBeReadIsSaid() {
        #expect(ConfigFileCheck.problem(isThere: false, isRegularFile: false, isReadable: false, path: "~/c") == nil)
        #expect(ConfigFileCheck.problem(isThere: true, isRegularFile: true, isReadable: true, path: "~/c") == nil)
        #expect(ConfigFileCheck.problem(isThere: true, isRegularFile: false, isReadable: true, path: "~/c")?.contains("~/c") == true)
        #expect(ConfigFileCheck.problem(isThere: true, isRegularFile: true, isReadable: false, path: "~/c") != nil)
    }
}
