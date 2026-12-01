import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A theme folder of the minimal theme with one flipbook, "wash", of `frames` one-shape frames: a flipbook as full as
/// the reader lets it be, when `frames` is its cap.
func themed(framesInWash frames: Int) throws -> ThemeFolder {
    let wash = """
        doc.sprites.wash = {palette: "land", width: 8, height: 8, fps: 4,
          frames: Array.from({length: \(frames)}, () => [{kind: "box", ink: 1, x: 0, y: 0, w: 4, h: 4}])};
        """
    return try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: wash)])
}

/// The same flipbook drawn through cozy.js's builder, each frame's box one wider than the one before's, so the book
/// stores `frames` drawings. The builder's flipbook is what the bake keeps.
private func themed(drawingsInWash frames: Int) throws -> ThemeFolder {
    let wash = """
        const t = cozy.theme({name: "tiny", title: "Tiny", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4});
        t.palette("land", [[0, ["#101820", "#203040"]]]);
        t.flipbook("wash", "land", 256, 8, \(frames), (k, f) => f.box(0, 0, 1 + k, 4, 1), {fps: 4});
        t.rim([[0, 1]]);
        t.place("home", {x: 0, y: 0});
        t.layer({name: "beam", kind: "beam", cadence: 1});
        t.layer({name: "man", kind: "man", cadence: 1});
        t.alarm({place: "home", pose: "lantern", beamLayer: "beam"});
        doc.sprites.wash = t.doc().sprites.wash;
        """
    return try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme(tweak: wash)])
}

/// cozy.js takes as many drawings in a flipbook as the reader does, and refuses one more by the cap's number.
@Test func aFlipbookTakesAsManyDrawingsAsTheReaderDoes() throws {
    let cap = SceneDocReader.Caps.framesPerFlipbook
    let atCap = try themed(drawingsInWash: cap)
    _ = try Bake.bake(folder: atCap.url)
    let over = try themed(drawingsInWash: cap + 1)
    do {
        _ = try Bake.bake(folder: over.url)
        Issue.record("a flipbook of \(cap + 1) drawings baked")
    } catch {
        #expect("\(error)".contains("\(cap)"), "the refusal names the cap: \(error)")
    }
}

@Test func aBakeOfAThemeAtACapSaysWhichAndWhose() throws {
    let folder = try themed(framesInWash: SceneDocReader.Caps.framesPerFlipbook)
    let report = try Bake.bake(folder: folder.url)
    let row = try #require(report.caps.first { $0.name == "frames in a flipbook" })
    #expect(row.used == row.cap && row.holder == "wash")
    #expect(try #require(CapUses.line(report.caps)).contains("frames in a flipbook \(row.cap) of \(row.cap) (wash)"))
}

@Test func aThemeFarFromEveryCapGetsNoLine() throws {
    let folder = try ThemeFolder(manifest: manifest, files: ["theme.js": minimalTheme()])
    let report = try Bake.bake(folder: folder.url)
    #expect(CapUses.line(report.caps) == nil)
}

@Test func theFullestComesFirst() {
    let uses = [
        CapUse(name: "almost", used: 95, cap: 100), CapUse(name: "full", used: 10, cap: 10),
        CapUse(name: "half", used: 5, cap: 10),
    ]
    #expect(CapUses.near(uses).map(\.name) == ["full", "almost"])
}

/// Lagoon's line put six containers at 100 % first and its shapes at 97 %, the cap that stops a theme, in
/// "and 4 more": a full palette or flipbook is one container, and the next thing takes a new one.
@Test func theWholeScenesCapsComeBeforeAFullerContainer() {
    let uses = [
        CapUse(name: "colours in a palette", used: 31, cap: 31, holder: "things"),
        CapUse(name: "atoms in a condition", used: 8, cap: 8),
        CapUse(name: "shapes", used: 97, cap: 100, wholeScene: true),
        CapUse(name: "layers", used: 16, cap: 16, wholeScene: true),
    ]
    #expect(CapUses.near(uses).map(\.name) == ["layers", "shapes", "colours in a palette", "atoms in a condition"])
}

@Test func aThemeAtManyCapsGetsAShortLine() throws {
    let uses = [
        CapUse(name: "a", used: 10, cap: 10, holder: "x"), CapUse(name: "b", used: 19, cap: 20),
        CapUse(name: "c", used: 93, cap: 100),
    ]
    #expect(CapUses.line(uses, most: 2) == "caps: a 10 of 10 (x), b 19 of 20, and 1 more (check lists all)")
}

@Test func theLargestBooksAreNamedWithTheirBytes() {
    let scene = """
        {"format":1,"sprites":{
        "short":{"palette":"p","width":1,"height":1,"frames":[[
        {"kind":"box","ink":1,"x":0,"y":0,"w":1,"h":1}]],"fps":1,"boil":false},
        "long":{"palette":"p","width":1,"height":1,"frames":[[
        {"kind":"box","ink":1,"x":0,"y":0,"w":1,"h":1},
        {"kind":"box","ink":2,"x":0,"y":0,"w":1,"h":1},
        {"kind":"box","ink":3,"x":0,"y":0,"w":1,"h":1}]],"fps":1,"boil":false}},"places":{}}
        """
    let lines = scene.split(separator: "\n").map { Array($0.utf8).count + 1 }
    let books = CapUses.largestBooks(in: Data(scene.utf8))
    #expect(books.map(\.name) == ["long", "short"])
    #expect(books[1].bytes == lines[1] + lines[2])
    // The last book's bytes end at its own closing brace, not at the rest of the file on the same line.
    #expect(books[0].bytes == lines[3] + lines[4] + lines[5] + lines[6] - #"},"places":{}}"#.utf8.count - 1)
}
