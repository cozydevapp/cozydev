import CozyCore
import Foundation
import Testing
@testable import SceneEngine

/// The flash gate as the app asks it: a refusal in cozydev's own words for a file that flashes, none for one that
/// does not or that the gate cannot measure, and a refusal unmeasured for a file too large to check.
@Suite struct FlashGateTests {
    /// A small scene whose sprites layer holds `items`, each showing the book `book` of `drawings`, all of
    /// `side` × `side` at 24 frames a second, played as `play` says, in a palette of `colors` at each of `stops`
    /// elevations (white and black at one by default). Every name in it is one no refusal may repeat.
    static func scene(
        drawings: [[[String: Any]]], side: Int = 1024, items: Int = 1, play: [Int]? = nil,
        colors: [String] = ["#ffffff", "#000000"], stops: Int = 1
    ) throws -> SceneDoc {
        var book: [String: Any] = [
            "palette": "zebraInk", "width": side, "height": side, "fps": 24, "boil": false, "frames": drawings,
        ]
        if let play { book["play"] = play }
        let elevations = (0..<stops).map { ["elevation": -10 + 2 * $0, "colors": colors] as [String: Any] }
        let shown: [[String: Any]] = (0..<items).map { k in
            ["id": "zebraThing\(k)", "sprite": "zebraBook", "anchor": ["x": side, "y": 700, "fromRight": true]]
        }
        let doc: [String: Any] = [
            "format": 1, "name": "zebra-scene", "title": "Zebra Title", "author": "zebra", "version": "1.0.0",
            "license": "MIT", "horizon": 0.4,
            "rim": [["elevation": -6, "alpha": 0], ["elevation": 15, "alpha": 0.9]],
            "palettes": ["zebraInk": ["stops": elevations]],
            "plates": [:], "sprites": ["zebraBook": book],
            "places": ["rocks": ["x": 100, "y": 0, "fromRight": true]],
            "paths": [], "tracks": [:], "schedules": [], "routine": [],
            "alarm": ["place": "rocks", "pose": "lantern", "beamLayer": "beam"], "scripts": [:],
            "layers": [
                ["name": "sky", "kind": "sky", "cadence": 240, "coarsens": true],
                ["name": "beam", "kind": "beam", "cadence": 1, "coarsens": true],
                ["name": "life", "kind": "sprites", "cadence": 1, "coarsens": false, "items": shown],
                ["name": "man", "kind": "man", "cadence": 1, "coarsens": false],
            ],
            "inputs": [],
        ]
        return try SceneDocReader.read(JSONSerialization.data(withJSONObject: doc)).get()
    }

    /// A box over the whole book in `ink`.
    static func box(_ ink: Int, side: Int = 1024) -> [[String: Any]] {
        [["kind": "box", "ink": ink, "x": 0, "y": 0, "w": side, "h": side]]
    }

    /// White, then black, over the whole window.
    static func strobe() throws -> SceneDoc { try scene(drawings: [box(1), box(2)]) }

    static let names = ["zebra-scene", "Zebra Title", "zebraInk", "zebraBook", "zebraThing0", "zebra"]

    @Test func aBookThatFlashesTheWholeWindowIsRefused() throws {
        let refusal = try #require(FlashGate.refusal(for: try Self.strobe()))
        #expect(refusal == "it flashes: a part of it changes 24 times a second over a large part of the window, which "
            + "can harm people with photosensitive epilepsy")
        for name in Self.names { #expect(!refusal.contains(name), "\(name)") }
    }

    @Test func itsSteadyTwinIsNot() throws {
        #expect(FlashGate.refusal(for: try Self.scene(drawings: [Self.box(1), Self.box(1)])) == nil)
    }

    /// A book whose palette is gone, or whose width is nothing, is not measured, and so does not flash.
    @Test func aBookTheGateCannotMeasureDoesNotFlash() throws {
        var noPalette = try Self.strobe()
        noPalette.palettes["zebraInk"] = nil
        #expect(FlashGate.refusal(for: noPalette) == nil)
        var noWidth = try Self.strobe()
        noWidth.sprites["zebraBook"]?.width = 0
        #expect(FlashGate.refusal(for: noWidth) == nil)
    }

    /// Part A's heavy theme: sixteen things showing a book of two drawings of 64 stars of 64 points over the whole
    /// window. The count says no before a pixel is drawn.
    @Test func aFileTooLargeToCheckIsRefusedUnmeasured() throws {
        func star(_ phase: Double) -> [[Double]] {
            (0..<64).map { k in
                let r = k % 2 == 0 ? 510.0 : 472.0, a = 2 * Double.pi * Double(k) / 64 + phase
                return [512 + r * cos(a), 512 + r * sin(a)]
            }
        }
        func drawing(_ ink: Int, _ phase: Double) -> [[String: Any]] {
            Array(repeating: ["kind": "poly", "ink": ink, "points": star(phase)], count: 64)
        }
        let doc = try Self.scene(drawings: [drawing(1, 0), drawing(2, 0.05)], items: 16)
        #expect(FlashGate.work(doc) > FlashGate.mostWork)
        #expect(FlashGate.refusal(for: doc) == "it is too large to check for flashing")
    }

    /// Sixty-four boxes a pixel wide and the drawing's full height, in each of 128 drawings over the whole window:
    /// little area, but the drawing tests every column of every row each box spans. The count of drawing says no.
    @Test func thinBoxesOverTheWholeWindowAreRefusedByTheDrawingsCount() throws {
        let drawings = (0..<128).map { k -> [[String: Any]] in
            (0..<64).map { i in ["kind": "box", "ink": 1 + (i + k) % 2, "x": 16 * i + k % 16, "y": 0, "w": 1, "h": 1024] }
        }
        let doc = try Self.scene(drawings: drawings)
        #expect(FlashGate.work(doc) > FlashGate.mostWork)
        #expect(FlashGate.refusal(for: doc) == "it is too large to check for flashing")
    }

    /// Strips at four offsets one way and four the other make every pixel of 256 × 256 a group of its own, and a
    /// minute's play read around the seam at four palette stops: cheap to draw, dear to measure. The count of
    /// measuring says no before a pixel is followed.
    @Test func aBookOfManyGroupsPlayedLongIsRefusedByTheMeasuringsCount() throws {
        func strips(_ offset: Int, across: Bool) -> [[String: Any]] {
            (0..<64).map { i in
                let at = 4 * i + offset, ink = 1 + (i * 7 + offset) % 31
                return across
                    ? ["kind": "box", "ink": ink, "x": 0, "y": at, "w": 256, "h": min(4, 256 - at)]
                    : ["kind": "box", "ink": ink, "x": at, "y": 0, "w": min(4, 256 - at), "h": 256]
            }
        }
        let drawings = (0..<4).map { strips($0, across: false) } + (0..<4).map { strips($0, across: true) }
        let colors = (0..<31).map { String(format: "#%02x%02x%02x", 8 * $0, 8 * $0, 8 * $0) }
        let play = (0..<1440).map { $0 % 8 }
        let doc = try Self.scene(drawings: drawings, side: 256, play: play, colors: colors, stops: 4)
        #expect(FlashGate.work(doc) <= FlashGate.mostWork)
        #expect(FlashGate.measure(doc) > FlashGate.mostMeasure)
        #expect(FlashGate.refusal(for: doc) == "it is too large to check for flashing")
    }

    // MARK: The measuring's parts

    /// A side whose square is under a tenth of the standard's area.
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

    static func lit(_ mask: FlashGate.Mask) -> Int { mask.bits.filter { $0 }.count }

    /// White and black by turns over a large area, faster than three flashes a second: the pixels flash.
    @Test func aBookThatGoesLightAndDarkTooFastFlashes() {
        let mask = FlashGate.flashing(Self.turns(Self.small, fps: Self.fast), colors: [Self.white, Self.black], once: false)
        #expect(mask.bits.count == Self.small * Self.small && !mask.bits.contains(false))
    }

    /// The same at exactly three flashes a second does not.
    @Test func threeFlashesASecondAreAllowed() {
        let mask = FlashGate.flashing(
            Self.turns(Self.small, fps: Self.allowed), colors: [Self.white, Self.black], once: false)
        #expect(mask.bits.count == Self.small * Self.small && Self.lit(mask) == 0)
    }

    /// A change of colour that is not a change of light is no flash.
    @Test func aChangeOfColourWithoutAChangeOfLightDoesNotFlash() {
        let mask = FlashGate.flashing(Self.turns(Self.small, fps: Self.fast), colors: [Self.grey, Self.green], once: false)
        #expect(mask.bits.count == Self.small * Self.small && Self.lit(mask) == 0)
    }

    /// To and from a saturated red is a flash by its colour, with the light the same.
    @Test func aChangeToSaturatedRedFlashes() {
        let mask = FlashGate.flashing(Self.turns(Self.small, fps: Self.fast), colors: [Self.red, Self.grey], once: false)
        #expect(mask.bits.count == Self.small * Self.small && !mask.bits.contains(false))
    }

    /// A box that is there in one frame and gone in the next flashes, whatever lies behind it.
    @Test func aThingThatComesAndGoesFlashesAgainstNothing() {
        let book = Flipbook(
            palette: "flash", width: Self.small, height: Self.small, frames: [Self.square(Self.small, ink: 1), []],
            fps: Self.fast)
        let mask = FlashGate.flashing(book, colors: [Self.grey], once: false)
        #expect(mask.bits.count == Self.small * Self.small && !mask.bits.contains(false))
    }

    /// A thing that passes over a pixel once does not make it flash.
    @Test func aThingThatMovesAcrossDoesNotFlash() {
        let steps = 16, bar = 10
        let frames = (0..<steps).map { k in
            [Shape(geometry: .box(x: Double(k * bar), y: 0, w: Double(bar), h: Double(bar)), ink: 1)]
        }
        let book = Flipbook(palette: "flash", width: steps * bar, height: bar, frames: frames, fps: Self.fast)
        let mask = FlashGate.flashing(book, colors: [Self.white], once: false)
        #expect(mask.bits.count == steps * bar * bar && Self.lit(mask) == 0)
    }

    /// A book is counted as it plays, not as it is stored. (Review Focus 2)
    @Test func aBookIsCountedByItsPlayedFrames() {
        let colors = [Self.white, Self.black]
        let played = FlashGate.flashing(
            Self.turns(Self.small, fps: Self.fast, play: [0, 0, 0, 0, 1, 1, 1, 1]), colors: colors, once: false)
        #expect(played.bits.count == Self.small * Self.small && Self.lit(played) == 0)
        let stored = FlashGate.flashing(Self.turns(Self.small, fps: Self.fast), colors: colors, once: false)
        #expect(stored.bits.count == Self.small * Self.small && !stored.bits.contains(false))
    }

    /// A book that plays once and holds is not read around its seam. (Review Focus 2)
    @Test func aBookThatHoldsIsNotReadAroundItsSeam() {
        let book = Self.turns(Self.small, fps: Self.fast, play: Self.seven)
        let colors = [Self.white, Self.black]
        let once = FlashGate.flashing(book, colors: colors, once: true)
        #expect(once.bits.count == Self.small * Self.small && Self.lit(once) == 0)
        let around = FlashGate.flashing(book, colors: colors, once: false)
        #expect(around.bits.count == Self.small * Self.small && !around.bits.contains(false))
    }

    /// Patches that fit the fine-pattern square are left out, and larger ones are kept.
    @Test func finePatchesAreNotCounted() throws {
        func patches(side: Int, pitch: Int) -> FlashGate.Mask {
            let width = 8 * pitch
            let bits = (0..<width * width).map { i in i % width % pitch < side && i / width % pitch < side }
            return FlashGate.Mask(width: width, height: width, bits: bits)
        }
        let fine = patches(side: FlashGate.fineSide, pitch: FlashGate.fineSide + 1)
        try #require(Self.lit(fine) > 0)
        let leftOut = FlashGate.withoutFinePatterns(fine)
        #expect(leftOut.width == fine.width && leftOut.height == fine.height && Self.lit(leftOut) == 0)
        let coarse = patches(side: FlashGate.fineSide + 1, pitch: FlashGate.fineSide + 2)
        #expect(FlashGate.withoutFinePatterns(coarse) == coarse)
    }

    /// The fullest block counts what one block of the standard's size holds, not the whole mask.
    @Test func theAreaIsWhatOneBlockHolds() {
        let (width, height) = (2 * FlashGate.block.width, FlashGate.block.height)
        let mask = FlashGate.Mask(width: width, height: height, bits: Array(repeating: true, count: width * height))
        #expect(FlashGate.fullestBlock(mask) == FlashGate.block.width * FlashGate.block.height)
    }
}
