import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// A theme's characters picked by shape (R6, R7) and the flap (R9): `g.chars.nearest`, `shade` and `wheel`, and
/// `g.flap`, a baked clip that flips one picture of letters into another. Every source is baked with images made by
/// hand, so each character's shape and cover is the test's own, and each source says what it picked through cells it
/// puts. The fixture `flap` (Fixtures/glyphs/flap: 4 × 6 pt cells, `chars: "ABCDEFGH"`).
@Suite struct GlyphCharPickTests {
    static let flap = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/glyphs/flap")
    static let cell = GlyphCellSize(width: 4, height: 6)

    /// Images of `set`'s characters in `cell` whose pixels are `fill(character, level, column, row)`, laid as the block
    /// holds them: level 0 of every character in order, then level 1, 2 and 3, each row-major from the top-left.
    /// (This suite's copy of the helper.)
    static func images(_ set: String, cell: GlyphCellSize, fill: (Int, Int, Int, Int) -> UInt8) -> Data {
        let count = set.unicodeScalars.count
        var images = Data()
        for level in 0..<GlyphChars.levels {
            let side = GlyphChars.side(of: cell, level: level)
            for i in 0..<count {
                for row in 0..<side.height {
                    for column in 0..<side.width { images.append(fill(i, level, column, row)) }
                }
            }
        }
        return images
    }

    /// Which third of a level's rows `row` lies in, 0 at the top, split as R6 splits the largest level.
    static func third(_ row: Int, level: Int) -> Int {
        let h = Double(GlyphChars.side(of: cell, level: level).height)
        return row < Int((h / 3 + 0.5).rounded(.down)) ? 0 : row < Int((2 * h / 3 + 0.5).rounded(.down)) ? 1 : 2
    }

    /// "abcd": a blank, one full in its bottom third, one full in its top third, and one full.
    static let thirds = images("abcd", cell: cell) { i, level, _, row in
        switch i {
        case 1: third(row, level: level) == 2 ? 255 : 0
        case 2: third(row, level: level) == 0 ? 255 : 0
        case 3: 255
        default: 0
        }
    }

    /// Images every pixel of which is `values[i]` for character i: the same light in every box.
    static func even(_ values: [UInt8]) -> (String, GlyphCellSize) -> Data {
        { set, cell in images(set, cell: cell) { i, _, _, _ in values[i] } }
    }

    /// A glyph theme of 4 × 6 pt cells whose `cozy.glyphs` gets `chars` (JavaScript, or nothing) and whose `body` runs
    /// after its inks; `white` is an ink.
    static func folder(chars: String?, body: String) throws -> ThemeFolder {
        let source = """
            function generate() {
              const g = cozy.glyphs({
                name: "t", title: "T", author: "cozydev", version: "1.0.0", license: "MIT",
                canvas: {columns: 40, rows: 100, anchor: "bottom", cell: [4, 6]},\(chars.map { " chars: \($0)," } ?? "")
              });
              g.rim([[-6, 0], [15, 0.9]]);
              g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
              g.ink("#000000");
              const white = g.ink("#ffffff");
              \(body)
              g.still("ask", (f) => f.put(0, 0, {mark: "dot", ink: white})).when("asking");
              g.still("hot", (f) => f.put(1, 0, {mark: "dot", ink: white})).when("urgent");
              return g.doc();
            }
            """
        return try ThemeFolder(
            manifest: #"{"name": "t", "kind": "glyphs", "sources": ["t.js"]}"#, files: ["t.js": source])
    }

    /// A layer's cells in frame `k`, by their place.
    static func cells(_ name: String, frame k: Int = 0, in theme: GlyphTheme) throws -> [Place: GlyphCell] {
        let layer = try #require(theme.layers.first { $0.name == name })
        let frame = layer.frames[k]
        var cells: [Place: GlyphCell] = [:]
        for i in frame.first..<(frame.first + frame.cells) {
            let cell = GlyphCell.at(i, in: layer.cells)
            cells[Place(column: cell.column, row: cell.row)] = cell
        }
        return cells
    }

    struct Place: Hashable { var column: Int, row: Int }

    /// What a still "picks" puts in row 50, left to right: the characters of its cells.
    static func picks(_ theme: GlyphTheme, _ set: String) throws -> [Character] {
        let characters = Array(set)
        return try cells("picks", in: theme).sorted { $0.key.column < $1.key.column }.map { characters[$0.value.size] }
    }

    @Test func theNearestCharacterHasItsInkWhereTheLightIs() throws {
        let folder = try Self.folder(chars: #""abcd""#, body: """
            const lit = [[0, 0, 0, 0, 1, 1], [1, 1, 0, 0, 0, 0], [1, 1, 1, 1, 1, 1], [0, 0, 0, 0, 0, 0]];
            g.still("picks", (f) => lit.forEach((s, i) => f.put(i, 50, {mark: "char", char: g.chars.nearest(s), ink: white})));
            """)
        let theme = try GlyphBake.theme(folder: folder.url, draw: { _, _ in Self.thirds })
        #expect(try Self.picks(theme, "abcd") == ["b", "c", "d", "a"])
    }

    @Test func aRisingLightWalksUpARamp() throws {
        // Ten characters evenly from blank to full, the same in every box.
        let values = (0..<10).map { UInt8((255 * Double($0) / 9).rounded()) }
        let folder = try Self.folder(chars: #""0123456789""#, body: """
            g.still("picks", (f) => {
              for (let j = 0; j < 20; j++) f.put(j, 50, {mark: "char", char: g.chars.shade(j / 19), ink: white});
            });
            """)
        let theme = try GlyphBake.theme(folder: folder.url, draw: Self.even(values))
        let picks = try Self.picks(theme, "0123456789").map { Int(String($0))! }
        #expect(picks.count == 20)
        #expect(picks.first == 0 && picks.last == 9)
        #expect(Set(picks) == Set(0..<10))
        // Cover rises with the index here, so a pick never has less cover than the one before when it never falls.
        #expect(zip(picks, picks.dropFirst()).allSatisfy { values[$0] <= values[$1] }, "\(picks)")
    }

    @Test func aCharacterIsKeptUntilAnotherIsClearlyNearer() throws {
        // "c" (top third) and "b" (bottom third) are 2 apart: each box's fullest character, "d", is full there.
        let folder = try Self.folder(chars: #""abcd""#, body: """
            const top = g.chars.shape("c"), bottom = g.chars.shape("b");
            const at = (share) => top.map((v, k) => v + share * (bottom[k] - v));
            const asked = [
              g.chars.nearest(at(0.55), {among: "bc", keep: "c", by: 0.5}),
              g.chars.nearest(at(0.9), {among: "bc", keep: "c", by: 0.5}),
              g.chars.nearest(at(0.55), {among: "bc"}),
            ];
            g.still("picks", (f) => asked.forEach((ch, i) => f.put(i, 50, {mark: "char", char: ch, ink: white})));
            """)
        let theme = try GlyphBake.theme(folder: folder.url, draw: { _, _ in Self.thirds })
        // 1.1 and 0.9 away keep "c"; 1.8 and 0.2 give "b"; without keep the nearer, "b".
        #expect(try Self.picks(theme, "abcd") == ["c", "b", "b"])
    }

    @Test func theWheelRisesByCover() throws {
        // Covers a 170, b 42, c 255, d 0, e 128, f 85, g 42: rising, b and g equal in the set's order.
        let folder = try Self.folder(chars: #""abcdefg""#, body: """
            g.still("picks", (f) => Array.from(g.chars.wheel).forEach((ch, i) => f.put(i, 50, {mark: "char", char: ch, ink: white})));
            """)
        let theme = try GlyphBake.theme(folder: folder.url, draw: Self.even([170, 42, 255, 0, 128, 85, 42]))
        #expect(String(try Self.picks(theme, "abcdefg")) == "dbgfeac")
    }

    // MARK: The flap

    /// The fixture's covers, scrambled so the wheel is not the set's order.
    static let flapCovers: [UInt8] = [200, 40, 120, 0, 255, 80, 160, 20]
    /// Each character's place on the wheel, by its index in the set.
    static let wheelPlace: [Int] = {
        let order = flapCovers.indices.sorted { flapCovers[$0] < flapCovers[$1] }
        var place = [Int](repeating: 0, count: order.count)
        for (k, i) in order.enumerated() { place[i] = k }
        return place
    }()

    /// The fixture baked with `values`: its flap's frames, `from` (the still "before") and `to` (the still "word").
    static func flapped(_ values: [String: String] = [:]) throws
        -> (frames: [[Place: GlyphCell]], from: [Place: GlyphCell], to: [Place: GlyphCell]) {
        let theme = try GlyphBake.theme(folder: flap, values: values, draw: even(flapCovers))
        let layer = try #require(theme.layers.first { $0.name == "flap" })
        let frames = try layer.frames.indices.map { try cells("flap", frame: $0, in: theme) }
        return (frames, try cells("before", in: theme), try cells("word", in: theme))
    }

    /// A cell's place on the wheel: its character's when it is one, the wheel's first otherwise or where there is none.
    static func onWheel(_ cell: GlyphCell?) -> Int {
        guard let cell, cell.mark == .char else { return 0 }
        return wheelPlace[cell.size]
    }

    @Test func aFlapBeginsOnItsSourceAndEndsOnItsTarget() throws {
        let (frames, from, to) = try Self.flapped()
        #expect(from.count == 40 && to.count == 40 && Set(from.keys) != Set(to.keys))
        #expect(frames.first == from)
        #expect(frames.last == to)
    }

    @Test func aFlippingCellGoesForwardRoundTheWheelToItsTarget() throws {
        let (frames, from, to) = try Self.flapped()
        let wheel = Self.flapCovers.count
        for place in Set(from.keys).union(to.keys) {
            let route = frames.map { Self.onWheel($0[place]) }
            let net = (Self.onWheel(to[place]) - route[0] + wheel) % wheel
            let steps = zip(route, route.dropFirst()).map { ($1 - $0 + wheel) % wheel }
            // Forward only: the steps add up to the way from source to target, never once round more.
            #expect(steps.reduce(0, +) == net, "\(place): \(route)")
            #expect(route.last == Self.onWheel(to[place]), "\(place): \(route)")
        }
    }

    /// The frame from which a place shows its target's cell to the end.
    static func landing(_ place: Place, _ frames: [[Place: GlyphCell]], _ to: [Place: GlyphCell]) -> Int {
        var k = frames.count
        while k > 0, frames[k - 1][place] == to[place] { k -= 1 }
        return k
    }

    @Test func cellsLandAtDifferentFramesWithAStaggerAndTogetherWithout() throws {
        for stagger in ["1", "0"] {
            let (frames, from, to) = try Self.flapped(["flips": "8", "stagger": stagger])
            let changing = Set(from.keys).union(to.keys).filter { from[$0] != to[$0] }
            let landings = Set(changing.map { Self.landing($0, frames, to) })
            if stagger == "1" {
                #expect(landings.count >= 3, "stagger 1 lands at \(landings.sorted())")
            } else {
                #expect(landings == [8], "stagger 0 lands at \(landings.sorted())")
            }
        }
    }

    @Test func aCellThatIsTheSameInBothPicturesNeverChanges() throws {
        let (frames, from, to) = try Self.flapped()
        let same = from.keys.filter { from[$0] == to[$0] }
        #expect(!same.isEmpty)
        for place in same {
            #expect(frames.allSatisfy { $0[place] == from[place] }, "\(place)")
        }
    }

    @Test func aPlaceLeavingThePictureFlipsInItsOwnInkAndIsGoneAtTheEnd() throws {
        let (frames, from, to) = try Self.flapped()
        let leaving = from.keys.filter { to[$0] == nil && from[$0]?.mark == .char }
        #expect(!leaving.isEmpty)
        var flipping = 0
        for place in leaving {
            let source = try #require(from[place])
            for frame in frames {
                guard let cell = frame[place], cell != source else { continue }
                flipping += 1
                #expect(cell.mark == .char && cell.ink == source.ink, "\(place): \(cell)")
            }
            #expect(frames.last?[place] == nil, "\(place) is still there at the end")
        }
        #expect(flipping > 0)
    }

    @Test func aPlaceInBothPicturesFlipsInItsTargetsInkThroughAndGround() throws {
        // In the fixture `from` is white on a ground of 2/7 and `to` gold through 3/7, so a flip that took `from`'s
        // colours would show here.
        let (frames, from, to) = try Self.flapped()
        let shared = to.keys.filter { from[$0] != nil && from[$0] != to[$0] && to[$0]?.mark == .char }
        #expect(!shared.isEmpty)
        var flipping = 0
        for place in shared {
            let source = try #require(from[place]), target = try #require(to[place])
            for frame in frames {
                guard let cell = frame[place], cell != source, cell != target else { continue }
                flipping += 1
                #expect(cell.ink == target.ink && cell.through == target.through && cell.ground == target.ground,
                        "\(place): \(cell)")
            }
        }
        #expect(flipping > 0)
    }

    @Test(arguments: [
        (nil, "{}", #"(f) => f.put(0, 50, {mark: "dot", ink: white})"#, "give the theme's characters as chars"),
        (#""ab""#, "{flips: 0}", #"(f) => f.put(0, 50, {mark: "char", char: "b", ink: white})"#, "flips is"),
        (#""ab""#, "{flips: 49}", #"(f) => f.put(0, 50, {mark: "char", char: "b", ink: white})"#, "flips is"),
        (#""ab""#, "{every: 5}", #"(f) => f.put(0, 50, {mark: "char", char: "b", ink: white})"#, "every is"),
        (#""ab""#, "{}", "(f) => f.shade(0, 50, 0.5)", "to draws a shade"),
    ])
    func aFlapOutsideItsBoundsIsRefusedWithALine(chars: String?, timing: String, to: String, says: String) throws {
        let folder = try Self.folder(chars: chars, body: """
            g.flap("f", \(timing), (f) => f.put(0, 50, {mark: "\(chars == nil ? "dot" : "char")", \
            \(chars == nil ? "" : "char: \"a\", ")ink: white}), \(to));
            """)
        do {
            _ = try GlyphBake.theme(folder: folder.url, draw: Self.even([0, 255]))
            Issue.record("a flap \(timing) to \(to) was baked")
        } catch BakeError.script(.exception(let line)) {
            #expect(line.contains(#"g.flap("f")"#) && line.contains(says), "\(line)")
        }
    }
}
