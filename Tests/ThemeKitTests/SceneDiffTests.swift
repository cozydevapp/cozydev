import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// What changed between two scenes: the regions of differing pixels, and two runs of a moment held against each
/// other.
@Suite struct SceneDiffTests {
    let tiny: BakedTiny
    init() throws { tiny = try BakedTiny.shared.get() }

    /// A flat raster of the size with the given blocks set to another colour.
    static func flat(_ width: Int, _ height: Int, blocks: [PixelRect] = []) -> Raster {
        var raster = Raster(width: width, height: height, fill: SIMD3(20, 30, 40))
        for block in blocks {
            for y in block.y..<block.maxY { for x in block.x..<block.maxX { raster[x, y] = SIMD3(200, 180, 60) } }
        }
        return raster
    }

    @Test func theSamePictureHasNoRegions() {
        #expect(SceneDiff.regions(Self.flat(100, 80), Self.flat(100, 80)).isEmpty)
    }

    @Test func aChangedBlockIsOneRegion() {
        let regions = SceneDiff.regions(Self.flat(100, 80), Self.flat(100, 80, blocks: [PixelRect(x: 10, y: 10, w: 3, h: 3)]))
        #expect(regions.map(\.rect) == [PixelRect(x: 10, y: 10, w: 3, h: 3)])
        #expect(regions[0].pixels == 9 && regions[0].meanDeltaE > 0)
    }

    /// A region as wide as a full-screen frame does not fit side by side; the pair is one above the other instead
    /// of no pair at all.
    @Test func aWholeFullScreenRegionPairsOneAboveTheOther() throws {
        let before = Self.flat(1512, 982), after = Self.flat(1512, 982, blocks: [PixelRect(x: 0, y: 0, w: 1512, h: 982)])
        let (pair, scale, across) = try SceneDiff.pair(before, after, rect: PixelRect(x: 0, y: 0, w: 1512, h: 982))
        #expect(!across && scale == 1)
        #expect(pair.width == 1512 && pair.height == 2 * 982 + 2)
        #expect(pair[0, 0] == SIMD3(20, 30, 40) && pair[0, 982 + 2] == SIMD3(200, 180, 60))
        // A small region still pairs side by side.
        #expect(try SceneDiff.pair(before, after, rect: PixelRect(x: 0, y: 0, w: 40, h: 30)).across)
    }

    @Test func nearBlocksJoinAndFarOnesDoNot() {
        let near = Self.flat(100, 80, blocks: [PixelRect(x: 10, y: 10, w: 3, h: 3), PixelRect(x: 18, y: 10, w: 3, h: 3)])
        #expect(SceneDiff.regions(Self.flat(100, 80), near).map(\.rect) == [PixelRect(x: 10, y: 10, w: 11, h: 3)])
        let far = Self.flat(100, 80, blocks: [PixelRect(x: 10, y: 10, w: 3, h: 3), PixelRect(x: 60, y: 10, w: 4, h: 4)])
        #expect(SceneDiff.regions(Self.flat(100, 80), far).map(\.rect) == [PixelRect(x: 60, y: 10, w: 4, h: 4), PixelRect(x: 10, y: 10, w: 3, h: 3)])
    }

    @Test func aMovedPlaceShowsAsAChangeAndASceneIsTheSameAsItself() throws {
        try Shot.withRenderer { renderer in
            let moved = try variant(of: tiny.file) { doc in
                var places = doc["places"] as! [String: Any]
                var rocks = places["rocks"] as! [String: Any]
                rocks["x"] = 105                                            // 100 in tiny: the wave there moves; he stands at lamp
                places["rocks"] = rocks
                doc["places"] = places
            }
            let moment = ResolvedMoment(try recipe(#""at": "2026-10-26T13:00", "watch": {"from": 0, "to": 1}"#))
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("diff-\(UUID().uuidString)")
            let same = try SceneDiff.compare(a: tiny.file, b: tiny.file, moment: moment, inside: nil, renderer: renderer, out: out)
            #expect(same.same && same.regions.isEmpty && same.differences.isEmpty)
            let changed = try SceneDiff.compare(a: tiny.file, b: moved, moment: moment, inside: nil, renderer: renderer, out: out)
            #expect(!changed.same && !changed.regions.isEmpty)
            #expect(changed.pictures.map(\.kind).prefix(3) == ["whole", "whole", "outline"])   // before, after, outline
            #expect(changed.pictures.dropFirst(3).allSatisfy { $0.kind == "pair" })
            #expect(changed.pictures.count == 3 + min(changed.regions.count, 3))
            let meant = try SceneDiff.compare(a: tiny.file, b: moved, moment: moment, inside: .place("lamp", margin: 4), renderer: renderer, out: out)
            #expect(meant.regions.contains { $0.outside })
        }
    }

    /// A fresh temp folder.
    static func folder(_ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The bug that happened: a scene file taken out of HEAD lay where no moments are, and `diff` found none of the
    /// theme's, so the theme folder had to be unpacked. With `--moments` it reads them from the file it is given.
    @Test func diffReadsItsMomentsFromTheFileItIsGiven() throws {
        let loose = try Self.folder("loose")
        let elsewhere = try Self.folder("elsewhere")
        defer {
            try? FileManager.default.removeItem(at: loose)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        let file = loose.appendingPathComponent(tiny.file.lastPathComponent)
        try FileManager.default.copyItem(at: tiny.file, to: file)
        let moments = elsewhere.appendingPathComponent("sketch-moments.json")
        try Data(#"{"moments": [{"name": "kept", "at": "2026-10-26T13:00"}]}"#.utf8).write(to: moments)
        func diff(_ given: URL?) throws -> StudioOutput {
            try Studio.diff(
                a: file, b: tiny.file, moment: "kept", size: nil, time: 0.5, inside: nil,
                out: try Self.folder("diff-out"), moments: given)
        }
        #expect(throws: StudioError.self) { try diff(nil) }
        let output = try diff(moments)
        #expect(output.text.hasPrefix("kept · tick 12 (0.5 s) · the same"))
        #expect(throws: StudioError.self) { try diff(elsewhere.appendingPathComponent("missing.json")) }
    }

    /// A scene file given as the first argument finds its folder's moments: the theme's own, its references' and the
    /// sheet's, as the folder itself would.
    @Test func aSceneFilesDiffFindsItsFoldersMoments() throws {
        let theme = try themed(#"{"moments": [{"name": "own", "at": "2026-10-26T13:00"}]}"#)
        defer { try? FileManager.default.removeItem(at: theme) }
        let reference = theme.appendingPathComponent(Reference.folderName)
        try FileManager.default.createDirectory(at: reference, withIntermediateDirectories: true)
        try Data(#"{"moments": [{"name": "kept-day", "flags": ["--at", "2026-10-26T13:00"]}]}"#.utf8)
            .write(to: reference.appendingPathComponent(Reference.momentsName))
        let file = try Shot.sceneFile(theme)
        for name in ["own", "kept-day", "01-day-20"] {
            let output = try Studio.diff(
                a: file, b: file, moment: name, size: nil, time: 0.5, inside: nil, out: try Self.folder("diff-out"))
            #expect(output.text.hasPrefix("\(name) · tick 12 (0.5 s) · the same"), "\(name)")
        }
    }

    /// `diff` refused a moment whose start the second scene has no place for with the run's words, which named no
    /// scene: it says the start's place is not in the second scene, before either is run.
    @Test func aStartPlaceTheOtherSceneLacksIsSaid() throws {
        try Shot.withRenderer { renderer in
            let moment = ResolvedMoment(try recipe(#""at": "2026-10-26T13:00", "start": {"place": "lamp", "pose": "stand"}"#))
            let error = #expect(throws: StudioError.self) {
                try SceneDiff.compare(
                    a: tiny.file, b: tiny.file, moment: moment, inside: nil, renderer: renderer, out: try Self.folder("diff-out"),
                    changeB: { $0.places["lamp"] = nil })
            }
            #expect(error?.message == "the start's place lamp is not in \(tiny.file.path)")
        }
    }

    /// A copy of the contact fixture's folder whose moments are `moments`, and the scene file beside them.
    static func contactCopy(moments: String) throws -> (folder: URL, file: URL) {
        let contact = try Baked.fixture("contact")
        let copy = try Self.folder("contact-copy")
        try FileManager.default.removeItem(at: copy)
        try Baked.copy(contact.folder, to: copy)
        try Data(moments.utf8).write(to: copy.appendingPathComponent(Moments.fileName))
        return (copy, copy.appendingPathComponent(contact.file.lastPathComponent))
    }

    /// The friction that happened: `diff a b` looked for the moment in a's theme only, so a moment b's theme had
    /// and a's had not was found by no one; it is now found among b's.
    @Test func diffFindsAMomentOnlyTheSecondThemeHas() throws {
        let contact = try Baked.fixture("contact")
        let second = try Self.contactCopy(
            moments: #"{"moments": [{"name": "only-b", "at": "2026-10-26T13:00", "watch": {"from": 0, "to": 1}}]}"#)
        defer { try? FileManager.default.removeItem(at: second.folder) }
        let output = try Studio.diff(
            a: contact.folder, b: second.folder, moment: "only-b", size: nil, time: 0.5, inside: nil,
            out: try Self.folder("diff-out"))
        #expect(output.text.hasPrefix("only-b · tick 12 (0.5 s) · the same"), "\(output.text)")
    }

    /// The refusal named neither place: with the moment in neither theme it says where it looked, and what reads
    /// the moment from elsewhere.
    @Test func diffSaysBothPlacesItLookedWhenNeitherHasTheMoment() throws {
        let contact = try Baked.fixture("contact")
        let second = try Self.contactCopy(moments: #"{"moments": []}"#)
        defer { try? FileManager.default.removeItem(at: second.folder) }
        let error = #expect(throws: StudioError.self) {
            try Studio.diff(
                a: contact.folder, b: second.folder, moment: "noon-ish", size: nil, time: 0.5, inside: nil,
                out: try Self.folder("diff-out"))
        }
        #expect(
            error?.message == "no moment called noon-ish in \(contact.folder.path) or \(second.folder.path); "
                + "--moments <file> reads them from elsewhere")
    }

    /// The friction that happened: `--time` landed on a tick of its own choosing, so a change that begins on tick 3
    /// could not be compared there. Two scenes whose flag differs by one pixel from the tick the flag first shows
    /// (3, since the step comes at 0.1 s): `--tick 3` finds the region and `--tick 2` none; `--tick` and `--time`
    /// together are refused.
    @Test func diffOnAnOddTickComparesThatTick() throws {
        let contact = try Baked.fixture("contact")
        let moved = try variant(of: contact.file) { doc in
            var layers = doc["layers"] as! [[String: Any]]
            let land = layers.firstIndex { $0["name"] as? String == "land" }!
            var items = layers[land]["items"] as! [[String: Any]]
            let flag = items.firstIndex { $0["id"] as? String == "flag" }!
            var anchor = items[flag]["anchor"] as! [String: Any]
            anchor["x"] = (anchor["x"] as! Int) + 1
            items[flag]["anchor"] = anchor
            layers[land]["items"] = items
            doc["layers"] = layers
        }
        let moments = try Self.folder("moments").appendingPathComponent("late.json")
        try Data(
            #"{"moments": [{"name": "late", "at": "2026-10-26T13:00", "steps": [{"at": 0.1, "do": "signal asking"}]}]}"#
                .utf8
        ).write(to: moments)
        func diff(tick: Int?, time: Double? = nil) throws -> StudioOutput {
            try Studio.diff(
                a: contact.file, b: moved, moment: "late", size: nil, time: time, tick: tick, inside: nil,
                out: try Self.folder("diff-out"), moments: moments)
        }
        let at3 = try diff(tick: 3), at2 = try diff(tick: 2)
        #expect(at3.text.contains("tick 3 ") && at3.text.contains("1 region differs"), "\(at3.text)")
        #expect(at2.text.contains("tick 2 ") && at2.text.contains("· the same"), "\(at2.text)")
        #expect(throws: StudioError.self) { try diff(tick: 3, time: 0.1) }
    }
}
