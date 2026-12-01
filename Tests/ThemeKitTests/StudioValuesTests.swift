import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// The studio's commands run on a variant of a theme: the same moments, with the values a call gives.
@Suite struct StudioValuesTests {
    let valued: (folder: URL, file: URL)
    init() throws { valued = try Baked.fixture("valued") }

    private func scratch() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("studio-values-\(UUID().uuidString)")
    }

    /// The whole frame a look wrote.
    private func whole(_ output: StudioOutput) throws -> Raster {
        try Raster.load(URL(fileURLWithPath: try #require(output.pictures.first { $0.kind == "whole" }).path))
    }

    @Test func aVariantIsLookedAtWithTheThemesOwnMoments() throws {
        let plain = try Studio.look(
            scene: valued.folder, moment: "noon", size: nil, time: nil, zoom: nil, map: false, out: scratch())
        let wide = try Studio.look(
            scene: valued.folder, moment: "noon", size: nil, time: nil, zoom: nil, map: false, out: scratch(),
            values: ["rock.w": "20"])
        #expect(wide.exit == 0)  // the moment was found: the theme is still the folder
        let regions = SceneDiff.regions(try whole(plain), try whole(wide))
        #expect(!regions.isEmpty)
        // Only the rock, which stands at x 120, grew: from 12 to 20 pixels.
        #expect(regions.allSatisfy { $0.rect.x >= 120 && $0.rect.maxX <= 140 })
    }

    /// A moment that forces an event only a variant has is linted and checked against that variant when its values are
    /// given, and refused against the theme as it is.
    @Test func aMomentForcingAVariantsEventLintsWithItsValue() throws {
        let folder = scratch()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["manifest.json", "theme.js"] {
            try FileManager.default.copyItem(
                at: valued.folder.appendingPathComponent(name), to: folder.appendingPathComponent(name))
        }
        try Data(#"{"moments": [{"name": "rings", "at": "2026-10-26T13:00", "steps": [{"at": 0, "do": "event bell"}]}]}"#.utf8)
            .write(to: folder.appendingPathComponent(Moments.fileName))
        let right = ["tower.side": "right"]

        let plain = try Studio.moments(theme: folder, lint: true)
        #expect(plain.exit == 1 && plain.text.contains("no event called bell"), "\(plain.text)")
        let variant = try Studio.moments(theme: folder, lint: true, values: right)
        #expect(variant.exit == 0 && variant.text.contains("hold their form"), "\(variant.text)")

        #expect(try Check.run(scene: folder, only: ["rings"]).contains {
            $0.severity == .fail && $0.detail.contains("no event called bell")
        })
        #expect(!Check.fails(try Check.run(scene: folder, only: ["rings"], values: right)))
    }

    @Test func valuesWithASceneFileAreRefused() throws {
        #expect(throws: StudioError.self) {
            try Studio.look(
                scene: valued.file, moment: "noon", size: nil, time: nil, zoom: nil, map: false, out: scratch(),
                values: ["rock.w": "20"])
        }
    }

    @Test func aDiffSetsAVariantAgainstTheThemeAsItIs() throws {
        let report = try Studio.diff(
            a: valued.folder, b: valued.folder, moment: "noon", size: nil, time: nil, inside: nil, out: scratch(),
            valuesB: ["tower.side": "right"])
        let regions = try JSONDecoder().decode(
            DiffRegions.self, from: Data(report.json.utf8)).regions
        // The tower stands at x 50 on the left and at x 90 on the right, 20 pixels wide: its two boxes.
        #expect(regions.count == 2)
        #expect(regions.allSatisfy { ($0.x == 50 || $0.x == 90) && $0.w == 20 })
    }

    @Test func aVariantIsBakedBeforeItIsRunSoAWrongValueIsRefusedAsTheBakeRefusesIt() throws {
        #expect(throws: BakeError.self) {
            try Studio.measure(
                scene: valued.folder, moment: "noon", size: nil, options: MeasureOptions(), values: ["rock.w": "wide"])
        }
        #expect(throws: BakeError.self) {
            try Studio.measure(
                scene: valued.folder, moment: "noon", size: nil, options: MeasureOptions(), values: ["no.such": "1"])
        }
    }

    @Test func aSecondCallWithTheSameValuesTakesTheSameVariantAndOtherValuesAnother() throws {
        let one = try Studio.theme(valued.folder, values: ["rock.w": "20"])
        let again = try Studio.theme(valued.folder, values: ["rock.w": "20"])
        let other = try Studio.theme(valued.folder, values: ["rock.w": "24"])
        #expect(one.file == again.file && one.file != other.file)
        #expect(one.folder == valued.folder)
        #expect(FileManager.default.fileExists(atPath: SourceMap.url(forScene: one.file).path))
    }

    @Test func twoFirstRunsOfTheSameValuesBothSucceed() throws {
        // Fresh values each round, so that each round's variant is a first run for both threads.
        for round in 0..<20 {
            let values = ["rock.w": "\(Int.random(in: 100..<1000) + round)"]
            let failures = Locked<[String]>([])
            DispatchQueue.concurrentPerform(iterations: 4) { _ in
                do { _ = try Studio.theme(valued.folder, values: values) } catch { failures.update { $0.append("\(error)") } }
            }
            #expect(failures.value.isEmpty, "\(failures.value)")
        }
    }

    private final class Locked<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var held: T
        init(_ value: T) { held = value }
        var value: T { lock.lock(); defer { lock.unlock() }; return held }
        func update(_ change: (inout T) -> Void) { lock.lock(); defer { lock.unlock() }; change(&held) }
    }

    private struct DiffRegions: Decodable {
        struct Region: Decodable { var x: Int, w: Int
            init(from decoder: Decoder) throws {
                let rect = try decoder.container(keyedBy: Keys.self).decode(Rect.self, forKey: .rect)
                x = rect.x; w = rect.w
            }
            struct Rect: Decodable { var x: Int, w: Int }
            enum Keys: String, CodingKey { case rect }
        }
        var regions: [Region]
    }
}
