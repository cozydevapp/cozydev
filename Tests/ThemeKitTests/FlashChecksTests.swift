import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// The flash gate (F1) over a doc's things, as `check` finds them: what fails, what is told together, and which books
/// and palettes are read. Every size and speed here comes from the gate's own constants.
@Suite struct FlashChecksTests {
    let tiny: BakedTiny

    init() throws {
        tiny = try BakedTiny.shared.get()
    }

    /// A side whose square is at least the standard's area, and one whose square is under a tenth of it.
    static let big = 160
    static let small = Int((Double(FlashGate.area) / 10).squareRoot())
    /// A speed past three flashes a second, and the fastest one that is three at the most.
    static let fast = Double(2 * FlashGate.flashesASecond) + 2
    static let allowed = Double(2 * FlashGate.flashesASecond)

    static let white = "#ffffff", black = "#000000", grey = "#7f7f7f", green = "#008f00", red = "#f2352a"

    /// A square of `side` in `ink`, filling the book.
    static func square(_ side: Int, ink: Int) -> [Shape] {
        [Shape(geometry: .box(x: 0, y: 0, w: Double(side), h: Double(side)), ink: ink)]
    }

    /// A book of a square of `side` in ink 1, then the same in ink 2, at `fps`.
    static func turns(_ side: Int, fps: Double, play: [Int]? = nil, palette: String = "flash") -> Flipbook {
        Flipbook(
            palette: palette, width: side, height: side, frames: [square(side, ink: 1), square(side, ink: 2)], play: play,
            fps: fps)
    }

    /// The seven played frames, light and dark by turns, that end where they began.
    static let seven = [0, 1, 0, 1, 0, 1, 0]

    static func palette(_ colors: [String]) -> Palette { Palette(stops: [PaletteStop(elevation: 0, colors: colors)]) }

    /// Tiny with the books and palettes added and the items on a sprites layer of their own, drawn every tick.
    func variant(
        of books: [String: Flipbook], _ items: [LayerItem], palettes: [String: Palette] = ["flash": palette([white, black])]
    ) throws -> SceneDoc {
        var doc = try Shot.doc(tiny.file)
        for (name, book) in books { doc.sprites[name] = book }
        for (name, palette) in palettes { doc.palettes[name] = palette }
        let man = try #require(doc.layers.firstIndex { $0.kind == .man })
        doc.layers.insert(LayerDoc(name: "flashes", kind: .sprites, cadence: 1, items: items), at: man)
        return doc
    }

    /// A large flashing thing fails the check, and the finding names its item and its book.
    @Test func aLargeFlashingThingFailsTheCheck() throws {
        try #require(Self.big * Self.big >= FlashGate.area)
        let doc = try variant(
            of: ["flash": Self.turns(Self.big, fps: Self.fast)], [LayerItem(id: "strobe", sprite: "flash", at: "rocks")])
        let file = tiny.folder.appendingPathComponent("f1-\(UUID().uuidString).scene.json")
        try JSONEncoder().encode(doc).write(to: file)
        let found = try Check.run(scene: file).filter { $0.rule == FlashChecks.rule && $0.severity == .fail }
        #expect(found.count == 1 && found.first?.detail.contains("strobe") == true
            && found.first?.detail.contains("flash") == true, "\(found)")
        let judged = FlashGate.judged(doc: doc)
        #expect(judged.count == 1, "\(judged)")
        #expect(judged.first?.item == "strobe" && judged.first?.book == "flash" && judged.first?.fails == true)
    }

    /// The same thing small does not fail.
    @Test func aSmallFlashingThingPasses() throws {
        try #require(Self.small * Self.small * 10 < FlashGate.area)
        let doc = try variant(
            of: ["flash": Self.turns(Self.small, fps: Self.fast)], [LayerItem(id: "strobe", sprite: "flash", at: "rocks")])
        #expect(!FlashChecks.f1(doc: doc).contains { $0.severity == .fail })
        let judged = FlashGate.judged(doc: doc)
        try #require(judged.count == 1, "\(judged)")
        #expect(judged[0].item == "strobe" && !judged[0].fails)
    }

    /// Copies that are each under the area and over it together fail. (Review Focus 3)
    @Test func copiesAreAddedTogether() throws {
        let copies = (FlashGate.area + Self.small * Self.small - 1) / (Self.small * Self.small)
        try #require(CountBinding.stormMax.contains(copies))
        let doc = try variant(
            of: ["flash": Self.turns(Self.small, fps: Self.fast)],
            [LayerItem(id: "hail", sprite: "flash", count: CountBinding(signal: "stormAmount", from: "rocks", to: "lamp", max: copies))])
        let judged = FlashGate.judged(doc: doc)
        try #require(judged.count == 1, "\(judged)")
        #expect(judged[0].fails && judged[0].copies == copies, "\(judged)")
        #expect(FlashChecks.f1(doc: doc).contains { $0.severity == .fail && $0.detail.contains("hail") })
    }

    /// Several small things that never reach the area alone are told together, and do not fail.
    @Test func thingsUnderTheAreaAloneAreToldTogether() throws {
        let things = (FlashGate.area + Self.small * Self.small - 1) / (Self.small * Self.small)
        let ids = (0..<things).map { "spark\($0)" }
        let doc = try variant(
            of: ["flash": Self.turns(Self.small, fps: Self.fast)], ids.map { LayerItem(id: $0, sprite: "flash", at: "rocks") })
        let found = FlashChecks.f1(doc: doc)
        #expect(!found.contains { $0.severity == .fail }, "\(found)")
        let notes = found.filter { $0.rule == FlashChecks.rule && $0.severity == .info }
        try #require(notes.count == 1, "\(found)")
        for id in ids { #expect(notes[0].detail.contains(id), "\(notes[0].detail)") }
    }

    /// A thing in the alarm's light is read in the alarm's palettes too. (Review Focus 4)
    @Test func theAlarmsPalettesAreRead() throws {
        let doc = try variant(
            of: ["lamp": Self.turns(Self.big, fps: Self.fast, palette: "lampOwn")],
            [LayerItem(id: "lamp", sprite: "lamp", at: "rocks", hidden: true,
                alarmLight: AlarmPalettes(done: "lampDone", urgent: "lampUrgent"))],
            palettes: [
                "lampOwn": Self.palette([Self.grey, Self.grey]), "lampDone": Self.palette([Self.grey, Self.grey]),
                "lampUrgent": Self.palette([Self.red, Self.grey]),
            ])
        let judged = FlashGate.judged(doc: doc)
        try #require(judged.count == 1, "\(judged)")
        #expect(judged[0].fails && judged[0].palette == "lampUrgent", "\(judged)")
    }

    /// A door's book follows the man's hand and is not judged by its fps.
    @Test func aDoorIsNotJudged() throws {
        let doc = try variant(
            of: ["flash": Self.turns(Self.big, fps: Self.fast)],
            [LayerItem(id: "door", sprite: "flash", at: "rocks", door: "rocks")])
        #expect(FlashGate.judged(doc: doc) == [])
    }

    /// A thing a schedule shows plays its book once, whatever the book says.
    @Test func aScheduledThingPlaysItsBookOnce() throws {
        let doc = try variant(
            of: ["flash": Self.turns(Self.big, fps: Self.fast, play: Self.seven)],
            [LayerItem(id: "ufo", sprite: "flash", at: "rocks", schedule: "ufo")])
        #expect(FlashGate.judged(doc: doc) == [])
    }
}
