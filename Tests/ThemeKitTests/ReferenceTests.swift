import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// A theme's reference frames (ruling R42): Lighthouse's moments as recorded, the measure that judges them, and recording
/// and checking a theme of its own.
@Suite(.serialized) struct ReferenceTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let lighthouse = repo.appendingPathComponent("Themes/lighthouse")

    /// Lighthouse's day as the reference renders it, once for the measure's tests.
    static let day = Result { () throws -> Raster in
        let file = try Reference.sceneFile(in: lighthouse)
        return try Reference.render(file: file, options: try ShotOptions.parse(["--at", "2026-10-26T13:00"]))
    }

    static func image(_ raster: Raster) -> PerceptualImage {
        PerceptualImage(width: raster.width, height: raster.height, srgb: raster.rgb, channels: 3)
    }

    static func compare(_ a: Raster, _ b: Raster) -> PerceptualDifference {
        Perceptual.compare(image(a), image(b))
    }

    /// A small deterministic generator, so the noise is the same on every run.
    struct Noise {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 33
        }
    }

    // MARK: Lighthouse

    @Test func lighthouseLooksAsRecorded() throws {
        let results = try Reference.check(theme: Self.lighthouse)
        #expect(results.map(\.name) == [
            "day", "dusk-asking", "night-done", "storm", "storm-rain", "rain-day", "surf", "gust-a-hang",
            "gust-b-one-hand", "fish-cast", "fish-bite-b", "tea",
        ])
        for result in results {
            #expect(result.passes, "\(result.line)")
        }
    }

    // MARK: The measure

    @Test func theSameImageDiffersByNothing() throws {
        let day = try Self.day.get()
        let difference = Self.compare(day, day)
        #expect(difference.mean == 0)
        #expect(difference.worstTile == 0)
        #expect(difference.within(.standard))
    }

    /// What another GPU's rounding does: every channel off by one level here and there, and one pixel in a hundred
    /// taking a neighbour's value, as a dot's rim or a star falls the other side of a threshold.
    @Test func roundingAndFlippedRimsPass() throws {
        let day = try Self.day.get()
        var noisy = day
        var noise = Noise(state: 42)
        for i in 0..<noisy.rgb.count {
            switch noise.next() % 3 {
            case 0: noisy.rgb[i] = noisy.rgb[i] == 255 ? 254 : noisy.rgb[i] + 1
            case 1: noisy.rgb[i] = noisy.rgb[i] == 0 ? 1 : noisy.rgb[i] - 1
            default: break
            }
        }
        for _ in 0..<(day.width * day.height / 100) {
            let x = Int(noise.next() % UInt64(day.width - 2)) + 1, y = Int(noise.next() % UInt64(day.height - 2)) + 1
            let dx = Int(noise.next() % 3) - 1, dy = Int(noise.next() % 3) - 1
            noisy[x, y] = day[x + dx, y + dy]
        }
        let difference = Self.compare(day, noisy)
        #expect(difference.within(.standard), "\(difference)")
    }

    /// A shift of colour too small to see, a tenth of the tolerance's mean, passes.
    @Test func anUnseenShiftPasses() throws {
        let day = try Self.day.get()
        var shifted = day
        for i in stride(from: 2, to: shifted.rgb.count, by: 3) where shifted.rgb[i] < 255 { shifted.rgb[i] += 1 }
        let difference = Self.compare(day, shifted)
        #expect(difference.within(.standard), "\(difference)")
    }

    /// The whole frame's colour drifting by what the eye just sees fails on the mean.
    @Test func aColourDriftFails() throws {
        let day = try Self.day.get()
        var warmer = day
        for i in stride(from: 0, to: warmer.rgb.count, by: 3) { warmer.rgb[i] = UInt8(min(255, Int(warmer.rgb[i]) + 6)) }
        let difference = Self.compare(day, warmer)
        #expect(!difference.within(.standard), "\(difference)")
        #expect(difference.mean > PerceptualTolerance.standard.mean)
    }

    /// The man two pixels to the left of where he stood fails on the worst tile, though the frame's mean hardly moves.
    @Test func aManMovedFails() throws {
        let file = try Reference.sceneFile(in: Self.lighthouse)
        let options = try ShotOptions.parse(["--at", "2026-10-26T13:00"])
        let day = try Self.day.get()
        let man = try #require(try Shot.layer(.man, of: file))
        let alone = try Reference.render(file: file, options: options, layers: [man])
        // His box: the pixels the man alone changes from the ink.
        let ink = SIMD3(Double(Shot.ink.r), Double(Shot.ink.g), Double(Shot.ink.b))
        var box: (x0: Int, y0: Int, x1: Int, y1: Int)?
        for y in 0..<alone.height {
            for x in 0..<alone.width where alone[x, y] != ink {
                box = box.map { (min($0.x0, x), min($0.y0, y), max($0.x1, x), max($0.y1, y)) } ?? (x, y, x, y)
            }
        }
        let b = try #require(box)
        var moved = day
        for y in b.y0...b.y1 {
            for x in (b.x0 - 2)...(b.x1 + 2) where x >= 0 && x < day.width {
                let from = x + 2
                moved[x, y] = from <= b.x1 + 2 && from < day.width ? day[from, y] : day[x, y]
            }
        }
        let difference = Self.compare(day, moved)
        #expect(!difference.within(.standard), "\(difference)")
        #expect(difference.mean < PerceptualTolerance.standard.mean, "the man is too small to move the mean")
    }

    /// A small part left out, the props layer (his rod and its swing, the fish, the whitecaps), fails.
    @Test func aMissingPartFails() throws {
        let file = try Reference.sceneFile(in: Self.lighthouse)
        let options = try ShotOptions.parse(["--at", "2026-10-26T13:00"])
        let doc = try Shot.doc(file)
        let props = try #require(doc.layers.firstIndex { $0.kind == .sprites })
        let without = try Reference.render(file: file, options: options, layers: doc.layers.indices.filter { $0 != props })
        let difference = Self.compare(try Self.day.get(), without)
        #expect(!difference.within(.standard), "\(difference)")
    }

    @Test func imagesOfDifferentSizesDiffer() throws {
        let a = Raster(width: 20, height: 10), b = Raster(width: 10, height: 20)
        #expect(!Self.compare(a, b).within(.standard))
    }

    /// The storm's rain, which the whole storm frame can hardly tell from rounding, is locked by a moment of the
    /// weather layer alone: without the rain that moment is far outside the tolerance.
    @Test func theStormsRainIsLockedAlone() throws {
        let moments = try Reference.moments(in: Self.lighthouse)
        let rain = try #require(moments.first { $0.name == "storm-rain" })
        #expect(rain.layers == ["weather"])
        let file = try Reference.sceneFile(in: Self.lighthouse)
        let options = try ShotOptions.parse(rain.flags)
        let alone = try Reference.render(file: file, options: options, layers: try Reference.layers(rain, of: file))
        let none = try Reference.render(file: file, options: options, layers: [])
        let difference = Self.compare(alone, none)
        #expect(difference.worstTile > 2 * PerceptualTolerance.standard.tile, "\(difference)")
    }

    // MARK: Recording

    /// A theme folder of its own, the tiny fixture's baked doc with the given moments.
    static func tinyTheme(_ moments: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reference-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("reference"), withIntermediateDirectories: true)
        let tiny = try BakedTiny.shared.get()
        try FileManager.default.copyItem(
            at: tiny.folder.appendingPathComponent("manifest.json"), to: folder.appendingPathComponent("manifest.json"))
        try FileManager.default.copyItem(at: tiny.file, to: folder.appendingPathComponent(tiny.file.lastPathComponent))
        try Data(moments.utf8).write(to: folder.appendingPathComponent("reference/moments.json"))
        return folder
    }

    static let noon = #"{"moments": [{"name": "noon", "flags": ["--at", "2026-10-26T12:00", "--size", "120x80"]}]}"#

    /// A reference that is a named pipe, which a read would wait on for ever, is refused unread; so is one over the
    /// file cap, and a PNG whose header asks for more pixels than a reference holds, before they are allocated.
    @Test func aReferenceIsCheckedBeforeItIsRead() throws {
        let folder = try Self.tinyTheme(Self.noon)
        defer { try? FileManager.default.removeItem(at: folder) }
        let png = folder.appendingPathComponent("reference/noon.png")

        #expect(mkfifo(png.path, 0o600) == 0)
        #expect(throws: CompareError.self) { try Reference.check(theme: folder) }
        try FileManager.default.removeItem(at: png)

        try Data(count: Reference.referenceBytes + 1).write(to: png)
        #expect(throws: CompareError.self) { try Reference.check(theme: folder) }
        try FileManager.default.removeItem(at: png)

        try Raster(width: Reference.largestSide + 1, height: 1).write(png)
        #expect(throws: CompareError.self) { try Reference.check(theme: folder) }

        // At the caps it reads, and is judged as any reference is.
        try Raster(width: Reference.largestSide, height: 1).write(png)
        let judged = try Reference.check(theme: folder)
        #expect(judged.count == 1 && !judged[0].missing && !judged[0].passes, "the sizes differ")
    }

    /// A moment of chosen layers draws only those, by their names in the doc; a name the doc has not is an error.
    @Test func aMomentDrawsItsLayers() throws {
        let folder = try Self.tinyTheme(
            #"{"moments": [{"name": "land", "flags": ["--at", "2026-10-26T12:00", "--size", "120x80"], "layers": ["land"]}]}"#)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try Reference.record(theme: folder) == ["land"])
        let land = try Raster.load(folder.appendingPathComponent("reference/land.png"))
        let file = try Reference.sceneFile(in: folder)
        let options = try ShotOptions.parse(["--at", "2026-10-26T12:00", "--size", "120x80"])
        let index = try #require(try Shot.doc(file).layers.firstIndex { $0.name == "land" })
        #expect(land == (try Reference.render(file: file, options: options, layers: [index])))
        #expect(land != (try Reference.render(file: file, options: options)))
        #expect(try Reference.check(theme: folder).allSatisfy(\.passes))

        try Data(#"{"moments": [{"name": "a", "flags": [], "layers": ["nothing"]}]}"#.utf8)
            .write(to: folder.appendingPathComponent("reference/moments.json"))
        #expect(throws: CompareError.self) { try Reference.check(theme: folder) }
    }

    /// Recording draws every moment before it writes any, so a moment that fails leaves the set as it was.
    @Test func aFailedRecordingWritesNothing() throws {
        let folder = try Self.tinyTheme(
            #"{"moments": [{"name": "noon", "flags": ["--at", "2026-10-26T12:00", "--size", "120x80"]}, {"name": "bad", "flags": [], "layers": ["nothing"]}]}"#)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: CompareError.self) { try Reference.record(theme: folder) }
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("reference/noon.png").path))
    }

    /// A recording says which references it changed: the one whose picture differs from what was there and the one
    /// drawn again the same are told apart, and a new one is a change.
    @Test func recordSaysWhichReferencesChanged() throws {
        let folder = try Self.tinyTheme(
            #"{"moments": [{"name": "noon", "flags": ["--at", "2026-10-26T12:00", "--size", "120x80"]}, {"name": "dusk", "flags": ["--at", "2026-10-26T20:00", "--size", "120x80"]}]}"#)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try Reference.recordChanges(theme: folder)
        #expect(first.map(\.name) == ["noon", "dusk"] && first.allSatisfy(\.changed))
        var other = try Raster.load(folder.appendingPathComponent("reference/dusk.png"))
        for i in 0..<other.rgb.count { other.rgb[i] = other.rgb[i] / 2 }
        try other.write(folder.appendingPathComponent("reference/dusk.png"))
        let again = try Reference.recordChanges(theme: folder)
        #expect(again == [Reference.Recorded(name: "noon", changed: false), Reference.Recorded(name: "dusk", changed: true)])
        let text = Reference.recordText(again, theme: folder)
        #expect(text.contains("noon.png (unchanged)") && text.contains("dusk.png (changed)"))
    }

    /// A theme folder of its own with one moment: nothing recorded is missing, recording writes it, the check then
    /// passes, a darker reference fails, and --out gets the render and the heat map.
    @Test func recordThenCheck() throws {
        let folder = try Self.tinyTheme(Self.noon)
        defer { try? FileManager.default.removeItem(at: folder) }

        let missing = try Reference.check(theme: folder)
        #expect(missing.count == 1 && missing[0].missing && !missing[0].passes)

        #expect(try Reference.record(theme: folder) == ["noon"])
        let png = folder.appendingPathComponent("reference/noon.png")
        let recorded = try Raster.load(png)
        #expect(recorded.width == 120 && recorded.height == 80)
        #expect(try Reference.check(theme: folder).allSatisfy(\.passes))

        var darker = recorded
        for i in 0..<darker.rgb.count { darker.rgb[i] = darker.rgb[i] / 2 }
        try darker.write(png)
        let out = folder.appendingPathComponent("out")
        let drifted = try Reference.check(theme: folder, out: out)
        #expect(drifted.count == 1 && !drifted[0].passes && !drifted[0].missing)
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("noon.now.png").path))
        #expect(FileManager.default.fileExists(atPath: out.appendingPathComponent("noon.diff.png").path))
    }

    /// The rain's splashes on the roofs fell under the tolerance in the whole frame. A moment with a region judges that
    /// part alone: sixteen pixels paled inside a 24 × 24 box, four a tile, hold over the whole frame (no tile is far
    /// enough off) and drift over the box (whose mean is), while a moment without a region is judged as before.
    @Test func aReferenceOverAPartSeesWhatTheWholeFrameMisses() throws {
        let flags = #""flags": ["--at", "2026-10-26T12:00"]"#
        let folder = try Self.tinyTheme(#"""
            {"moments": [{"name": "whole", \#(flags)},
              {"name": "part", \#(flags), "region": {"x": 480, "y": 96, "width": 24, "height": 24}}]}
            """#)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try Reference.record(theme: folder) == ["whole", "part"])
        for name in ["whole", "part"] {
            let png = folder.appendingPathComponent("reference/\(name).png")
            var changed = try Raster.load(png)
            for y in stride(from: 98, to: 120, by: 6) {
                for x in stride(from: 482, to: 504, by: 6) { changed[x, y] = (changed[x, y] + SIMD3(250, 250, 250)) / 2 }
            }
            try changed.write(png)
        }
        let results = try Reference.check(theme: folder)
        let whole = try #require(results.first { $0.name == "whole" })
        let part = try #require(results.first { $0.name == "part" })
        #expect(whole.passes, "\(whole.line)")
        #expect(!part.passes, "\(part.line)")
    }

    /// A reference's region stays where the window puts it: one that follows a thing (him, an item, a place) is
    /// refused, a rectangle and a box are taken, and a box outside the frame is refused with the frame's size.
    @Test func aReferenceRegionThatFollowsAThingIsRefused() throws {
        func moments(_ region: String) -> String {
            #"{"moments": [{"name": "a", "flags": ["--at", "2026-10-26T12:00", "--size", "120x80"], "region": \#(region)}]}"#
        }
        for region in [#""man""#, #"{"item": "hill"}"#, #"{"place": "rocks", "margin": 4}"#] {
            let folder = try Self.tinyTheme(moments(region))
            defer { try? FileManager.default.removeItem(at: folder) }
            #expect(throws: CompareError.self, "\(region)") { try Reference.moments(in: folder) }
        }
        for region in [#"{"fromRight": 60, "up": 10, "width": 20, "height": 20}"#, #"{"x": 10, "y": 10, "width": 20, "height": 20}"#] {
            let folder = try Self.tinyTheme(moments(region))
            defer { try? FileManager.default.removeItem(at: folder) }
            #expect(try Reference.record(theme: folder) == ["a"])
            #expect(try Reference.check(theme: folder).allSatisfy(\.passes), "\(region)")
        }
        let outside = try Self.tinyTheme(moments(#"{"x": 110, "y": 10, "width": 20, "height": 20}"#))
        defer { try? FileManager.default.removeItem(at: outside) }
        try Reference.record(theme: outside)
        let error = #expect(throws: CompareError.self) { try Reference.check(theme: outside) }
        #expect(error?.message.contains("120 × 80") == true)
    }

    @Test func momentsRefuseWhatAReferenceCannotHold() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reference-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("reference"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func refused(_ json: String) -> Bool {
            try? Data(json.utf8).write(to: folder.appendingPathComponent("reference/moments.json"))
            return (try? Reference.moments(in: folder)) == nil
        }
        #expect(refused(#"{"moments": [{"name": "a", "flags": ["--text"]}]}"#), "the prose is drawn at 2 px a point")
        #expect(refused(#"{"moments": [{"name": "a/b", "flags": []}]}"#), "a name is a file name")
        #expect(refused(#"{"moments": [{"name": "a", "flags": []}, {"name": "a", "flags": []}]}"#), "names are unique")
        #expect(refused(#"{"moments": [{"name": "a", "flags": ["--nonsense"]}]}"#))
        #expect(refused(#"{"moments": []}"#))
        #expect(refused(#"{"moments": [{"name": "a", "flags": [], "layers": []}]}"#), "a moment of no layers draws nothing")
        #expect(refused(#"{"moments": [{"name": "a", "flags": [], "layers": ["sky", "sky"]}]}"#))
        #expect(!refused(#"{"moments": [{"name": "a-1_b", "flags": ["--at", "2026-10-26T13:00"]}]}"#))
    }

    /// The moments file is checked before it is read: one a byte over the cap is refused though it would parse, and
    /// a named pipe, which a read would wait on for ever, is refused at once.
    @Test func anOversizeOrOddMomentsFileIsRefusedUnread() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reference-\(UUID().uuidString)")
        let reference = folder.appendingPathComponent("reference")
        try FileManager.default.createDirectory(at: reference, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = reference.appendingPathComponent("moments.json")
        let json = #"{"moments": [{"name": "a", "flags": []}]}"#
        try Data((json + String(repeating: " ", count: Reference.momentsBytes - json.utf8.count)).utf8).write(to: file)
        #expect(try Reference.moments(in: folder).count == 1, "at the cap it reads")
        try Data((json + String(repeating: " ", count: Reference.momentsBytes + 1 - json.utf8.count)).utf8).write(to: file)
        #expect(throws: CompareError.self) { try Reference.moments(in: folder) }

        try FileManager.default.removeItem(at: file)
        #expect(mkfifo(file.path, 0o600) == 0)
        #expect(throws: CompareError.self) { try Reference.moments(in: folder) }
    }
}
