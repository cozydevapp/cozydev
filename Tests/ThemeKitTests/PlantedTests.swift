import CozyCore
import Foundation
import SceneEngine
import Testing
@testable import ThemeKit

/// Each planted fault seen by the measure that must see it, and the clean scene not.
@Suite struct PlantedTests {
    let planted: BakedPlanted
    init() throws { planted = try BakedPlanted.shared.get() }

    /// The positions of a layer's first item over 48 ticks, with or without a plant.
    func positions(_ layer: String, _ change: ((inout SceneDoc) -> Void)?, renderer: SceneRenderer) throws -> [SIMD2<Int>?] {
        let run = try StudioRun(
            file: planted.file, source: .recipe(try recipe(#""at": "2026-10-26T13:00""#)), renderer: renderer, draws: false,
            change: change)
        let index = try #require(run.layerNames.firstIndex(of: layer))
        return try (0..<48).map { _ in
            try run.advance()
            return run.items(layer: index).first.map { SIMD2($0.x, $0.y) }
        }
    }

    /// Two seconds at noon, nothing asked.
    static func noon() throws -> ResolvedMoment {
        ResolvedMoment(try recipe(#""at": "2026-10-26T13:00", "watch": {"from": 0, "to": 2}"#))
    }

    @Test func threeQuarterSpeedIsSeenAsUnevenSteps() throws {
        try Shot.withRenderer { renderer in
            #expect(MotionMeasures.steps(try positions("drift", nil, renderer: renderer)).isEven)
            let faulty = MotionMeasures.steps(try positions("drift", plant("uneven-steps"), renderer: renderer))
            #expect(!faulty.isEven && Set(faulty.intervals.keys) == [1, 2])
        }
    }

    @Test func aMovedKeyIsSeenAsAJump() throws {
        try Shot.withRenderer { renderer in
            let clean = MotionMeasures.steps(try positions("drift", nil, renderer: renderer))
            let faulty = MotionMeasures.steps(try positions("drift", plant("jump"), renderer: renderer))
            #expect(clean.largest == 1)
            #expect(faulty.largest == 12)
        }
    }

    @Test func aLayerAtCadenceFourIsSeenAsHeld() throws {
        try Shot.withRenderer { renderer in
            let clean = try MotionMeasures.report(
                moment: Self.noon(), file: planted.file, options: MeasureOptions(), renderer: renderer)
            let faulty = try MotionMeasures.report(
                moment: Self.noon(), file: planted.file, options: MeasureOptions(), renderer: renderer,
                change: plant("held-layer"))
            let held = { (report: MotionReport) in report.layers.first { $0.name == "held" }?.modalTicks }
            #expect(held(clean) == 1)
            #expect(held(faulty) == 4)
        }
    }

    @Test func aBlinkInThreeFramesIsSeenAsThreeLevels() throws {
        try Shot.withRenderer { renderer in
            let options = MeasureOptions(pixels: ["blink"])
            let clean = try MotionMeasures.report(
                moment: Self.noon(), file: planted.file, options: options, renderer: renderer)
            let faulty = try MotionMeasures.report(
                moment: Self.noon(), file: planted.file, options: options, renderer: renderer, change: plant("stepped-blink"))
            let light = { (report: MotionReport) in
                report.findings.first { $0.kind == "light-steps" && $0.subject == "layer:blink" }?.value
            }
            #expect(light(clean) == 7)
            #expect(light(faulty) == 3)
        }
    }

    @Test func aStrayChangeIsSeenOutsideWhatWasMeant() throws {
        try Shot.withRenderer { renderer in
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("stray-\(UUID().uuidString)")
            let stray = try SceneDiff.compare(
                a: planted.file, b: planted.file, moment: Self.noon(), inside: .item("drifter"), renderer: renderer,
                out: out, changeB: plant("stray-change"))
            #expect(stray.regions.contains { $0.outside })
            let clean = try SceneDiff.compare(
                a: planted.file, b: planted.file, moment: Self.noon(), inside: .item("drifter"), renderer: renderer,
                out: out)
            #expect(clean.same)
        }
    }
}
