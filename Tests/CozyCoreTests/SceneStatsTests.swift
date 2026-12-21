import Foundation
import Testing
@testable import CozyCore

@Suite struct SceneStatsTests {
    /// The line parsed back, so values can be read by key.
    private func fields(_ line: String) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
        return try #require(object as? [String: Any])
    }

    @Test func lineHasTheKeysInOrder() throws {
        var stats = SceneStats(window: 2)
        for _ in 0..<24 { stats.frame(gpuMs: 0.5) }
        let line = stats.close(at: 7, motion: "moving", level: "full")

        let keys = ["t", "window", "frames", "dropped", "gpu_ms", "gpu_max_ms",
                    "present_p50_ms", "present_p95_ms", "present_max_ms", "motion", "level"]
        let positions = try keys.map { key in
            try #require(line.range(of: "\"\(key)\":")?.lowerBound, "no \(key) in \(line)")
        }
        #expect(positions == positions.sorted())
        #expect(try fields(line).count == keys.count)

        #expect(line.contains("\"t\":7.000"))
        #expect(line.contains("\"gpu_ms\":12.000"))
        #expect(line.contains("\"gpu_max_ms\":0.500"))
        let values = try fields(line)
        #expect(values["window"] as? Int == 2)
        #expect(values["frames"] as? Int == 24)
        #expect(values["dropped"] as? Int == 0)
        #expect(values["motion"] as? String == "moving")
        #expect(values["level"] as? String == "full")
    }

    @Test func presentIntervalsInMilliseconds() throws {
        var stats = SceneStats(window: 1)
        for t in [0.0, 1.0 / 24, 2.0 / 24, 4.0 / 24] { stats.presented(at: 100 + t) }
        let line = stats.close(at: 101, motion: "moving", level: "full")

        // Intervals 41.667, 41.667 and 83.333: the nearest rank of 50 % is
        // the second, of 95 % the third.
        #expect(line.contains("\"present_p50_ms\":41.667"))
        #expect(line.contains("\"present_p95_ms\":83.333"))
        #expect(line.contains("\"present_max_ms\":83.333"))
        #expect(try fields(line)["dropped"] as? Int == 0)
    }

    @Test func zeroPresentedTimeIsDropped() throws {
        var stats = SceneStats(window: 1)
        stats.presented(at: 10)
        stats.presented(at: 0)
        stats.presented(at: 0)
        stats.presented(at: 10.5)
        let line = stats.close(at: 11, motion: "moving", level: "full")

        #expect(try fields(line)["dropped"] as? Int == 2)
        // Only the one interval between the two real presents.
        #expect(line.contains("\"present_p50_ms\":500.000"))
        #expect(line.contains("\"present_max_ms\":500.000"))
    }

    @Test func emptySecondHasNulls() throws {
        var stats = SceneStats(window: 1)
        let line = stats.close(at: 3, motion: "still", level: "full")

        #expect(line.contains("\"frames\":0"))
        #expect(line.contains("\"present_p50_ms\":null"))
        #expect(line.contains("\"present_p95_ms\":null"))
        #expect(line.contains("\"present_max_ms\":null"))
        #expect(try fields(line)["motion"] as? String == "still")
    }

    @Test func closeStartsAFreshSecond() throws {
        var stats = SceneStats(window: 1)
        stats.frame(gpuMs: 1.25)
        stats.presented(at: 0)
        _ = stats.close(at: 1, motion: "moving", level: "coarse")
        let line = stats.close(at: 2, motion: "moving", level: "coarse")

        let values = try fields(line)
        #expect(values["frames"] as? Int == 0)
        #expect(values["dropped"] as? Int == 0)
        #expect(line.contains("\"gpu_ms\":0.000"))
    }

    @Test func intervalCarriesAcrossOneSecondBoundary() {
        var stats = SceneStats(window: 1)
        stats.presented(at: 0.9)
        _ = stats.close(at: 1, motion: "moving", level: "full")
        stats.presented(at: 1.1)
        let line = stats.close(at: 2, motion: "moving", level: "full")

        // A hitch that straddles the second is not lost.
        #expect(line.contains("\"present_max_ms\":200.000"))
    }

    @Test func intervalDoesNotCarryOverAnEmptySecond() {
        var stats = SceneStats(window: 1)
        stats.presented(at: 0.5)
        _ = stats.close(at: 1, motion: "still", level: "full")
        _ = stats.close(at: 2, motion: "still", level: "full")
        stats.presented(at: 2.5)
        let line = stats.close(at: 3, motion: "still", level: "full")

        // A still window's rare frames are not one long hitch.
        #expect(line.contains("\"present_max_ms\":null"))
    }

    @Test func latePresentNeverGivesANegativeInterval() {
        var stats = SceneStats(window: 1)
        stats.presented(at: 0.9)
        _ = stats.close(at: 1, motion: "moving", level: "full")
        // Reaches main after its second closed, but was presented before the carried one.
        stats.presented(at: 0.85)
        stats.presented(at: 1.0)
        let line = stats.close(at: 2, motion: "moving", level: "full")

        #expect(line.contains("\"present_p50_ms\":50.000"))
        #expect(line.contains("\"present_max_ms\":100.000"))
        #expect(!line.contains(":-"))
    }

    @Test func aSecondWithTimedPassesWritesEachOnesMeanAndCountAndOneWithoutWritesNone() throws {
        var stats = SceneStats(window: 1)
        for _ in 0..<24 { stats.frame(gpuMs: 0.5) }
        stats.timed([
            SceneStats.Pass(key: "compose", ms: 0.4, count: 24), SceneStats.Pass(key: "tone", ms: 0.125, count: 24),
            SceneStats.Pass(key: "tone_gather", ms: 0.25, count: 12), SceneStats.Pass(key: "gather", ms: nil, count: 0),
        ])
        let timed = try fields(stats.close(at: 1, motion: "moving", level: "full"))
        #expect((timed["compose_ms"] as? NSNumber)?.doubleValue == 0.4)
        #expect((timed["tone_ms"] as? NSNumber)?.doubleValue == 0.125)
        #expect(timed["tone_n"] as? Int == 24)
        #expect((timed["tone_gather_ms"] as? NSNumber)?.doubleValue == 0.25)
        #expect(timed["tone_gather_n"] as? Int == 12)
        // A pass that did not run is absent.
        #expect(timed["gather_ms"] == nil)

        // The next second, with no passes timed, carries none of them.
        for _ in 0..<24 { stats.frame(gpuMs: 0.5) }
        let plain = try fields(stats.close(at: 2, motion: "moving", level: "full"))
        #expect(!plain.keys.contains { $0.hasSuffix("_ms") && !$0.hasPrefix("gpu") && !$0.hasPrefix("present") }, "\(plain)")
    }

    /// A scene whose every due tick found its revisions as they stood drew nothing because nothing changed: the
    /// second is told as resting, so a gate tells it from a starved one. A second with a frame stays as given.
    @Test func aSecondThatRestedByChoiceIsToldAsResting() throws {
        var stats = SceneStats(window: 1)
        Self.rest(&stats, ticks: 24, endingAt: 1)
        #expect(try fields(stats.close(at: 1, motion: "moving", level: "full"))["motion"] as? String == "resting")
        Self.rest(&stats, ticks: 24, endingAt: 2)
        #expect(try fields(stats.close(at: 2, motion: "moving-light", level: "full"))["motion"] as? String == "resting")

        // Rested ticks are the second's own: the next second, with none, keeps its motion.
        #expect(try fields(stats.close(at: 3, motion: "moving", level: "full"))["motion"] as? String == "moving")

        Self.rest(&stats, ticks: 23, endingAt: 4)
        stats.frame(gpuMs: 0.5)
        #expect(try fields(stats.close(at: 4, motion: "moving", level: "full"))["motion"] as? String == "moving")

        // A scene held still is told as still, whatever its ticks found.
        stats.rested()
        #expect(try fields(stats.close(at: 5, motion: "still", level: "full"))["motion"] as? String == "still")
    }

    /// One rested tick and then a main thread that stood still for the rest of the second is not rest: nothing
    /// looked at the scene, so the second keeps its motion and a starved window is not hidden (code review,
    /// 2026-12-21). The same holds for a stall at the second's start or between two ticks.
    @Test func aStalledSecondIsNeverToldAsResting() throws {
        var stats = SceneStats(window: 1)
        _ = stats.close(at: 1, motion: "moving", level: "full")
        stats.looked(at: 1.05)
        stats.rested()
        #expect(try fields(stats.close(at: 2, motion: "moving", level: "full"))["motion"] as? String == "moving")

        stats.looked(at: 2.9)
        stats.rested()
        #expect(try fields(stats.close(at: 3, motion: "moving", level: "full"))["motion"] as? String == "moving")

        stats.looked(at: 3.05)
        stats.rested()
        stats.looked(at: 3.95)
        stats.rested()
        #expect(try fields(stats.close(at: 4, motion: "moving", level: "full"))["motion"] as? String == "moving")
    }

    /// A scene whose moving layers all keep a slow cadence ticks two a second: each second rested by choice is told
    /// as resting at that pace, while a stall of a whole period and more is not (code review of the fix, 2026-12-21).
    /// A paused link, with no layer to move, has its one look and no more, and that second rests.
    @Test func aSlowLinksRestingSecondIsToldAsResting() throws {
        var stats = SceneStats(window: 1)
        stats.pace(0.5)
        _ = stats.close(at: 1, motion: "moving", level: "full")
        Self.rest(&stats, ticks: 2, endingAt: 2)
        #expect(try fields(stats.close(at: 2, motion: "moving", level: "full"))["motion"] as? String == "resting")
        stats.looked(at: 2.25)
        stats.rested()
        #expect(try fields(stats.close(at: 3.5, motion: "moving", level: "full"))["motion"] as? String == "moving")

        stats.pace(nil)
        stats.looked(at: 3.6)
        stats.rested()
        #expect(try fields(stats.close(at: 4.5, motion: "moving", level: "full"))["motion"] as? String == "resting")
    }

    /// `ticks` moving ticks spread evenly over the second that ends at `end`, each finding its revisions as they stood.
    static func rest(_ stats: inout SceneStats, ticks: Int, endingAt end: Double) {
        for i in 0..<ticks {
            stats.looked(at: end - 1 + (Double(i) + 0.5) / Double(ticks))
            stats.rested()
        }
    }
}
