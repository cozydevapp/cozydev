import Foundation
import Testing
@testable import CozyCore

/// The place outside the terminal the person chose, and how it is kept between runs. Each store in a fresh folder.
@Suite struct SurfaceChoiceTests {
    let folder: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("surface-choice-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    @Test func aChosenPlaceComesBackAfterARestart() {
        var choice = SurfaceChoice()
        choice.place = .panel; choice.app = "com.example.term"; choice.sideWidth = 756
        SurfaceStore(directory: folder, saves: true).set(choice)
        #expect(SurfaceStore(directory: folder, saves: true).choice == choice)
    }

    @Test func aFileOfAnotherShapeIsNoPlaceAndAPlaceCanStillBeChosen() throws {
        for text in ["[]", "not json", #"{"place":"moon"}"#, #"{"place":"panel","windowFrame":"wide"}"#] {
            try Data(text.utf8).write(to: folder.appendingPathComponent("surface.json"))
            let store = SurfaceStore(directory: folder, saves: true)
            #expect(store.choice.place == .off)
            var choice = SurfaceChoice(); choice.place = .window
            store.set(choice)
            #expect(SurfaceStore(directory: folder, saves: true).choice.place == .window)
        }
    }

    @Test func aRunThatSavesNothingKeepsItsChoiceToItself() {
        let store = SurfaceStore(directory: folder, saves: false)
        var choice = SurfaceChoice(); choice.place = .background
        store.set(choice)
        #expect(store.choice.place == .background)
        #expect(SurfaceStore(directory: folder, saves: true).choice.place == .off)
    }

    @Test func underAThemeOfTheMansNoSurfaceShowsAndThePlaceIsKept() {
        var choice = SurfaceChoice(); choice.place = .panel
        #expect(choice.shown(glyphs: false) == .off)
        #expect(choice.place == .panel)
        #expect(choice.shown(glyphs: true) == .panel)
    }

    @Test func aCornerBehindAMaximisedTerminalWouldNeverBeSeenSoItIsKeptOnTopUnlessChosenOtherwise() {
        var choice = SurfaceChoice(); choice.place = .window; choice.spot = .corner
        #expect(choice.keepsOnTop)
        choice.spot = .left
        #expect(!choice.keepsOnTop)
        choice.onTop = true
        #expect(choice.keepsOnTop)
        choice.spot = .corner; choice.onTop = false
        #expect(!choice.keepsOnTop)
    }
}
