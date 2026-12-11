import Foundation
import Testing
@testable import ThemeKit

/// A glyph bake hands its cells out of the sandbox as bytes, beside the JSON, and the sandbox caps how many.
@Suite struct GlyphSandboxTests {
    @Test func bytesLeaveTheSandboxAsTheyWereWritten() throws {
        let source = "function make(){ const a = new Uint8Array([1,2,3,250]); return {head:{n:4}, bytes:[a.buffer]} }"
        let out = try JSSandbox(budget: JSBudget()).run(scripts: [("t.js", source)], call: "make", argument: "{}")
        #expect(out.bytes == [Data([1, 2, 3, 250])])
        #expect(out.json.contains("\"n\":4"))
    }

    @Test func moreBytesThanTheSandboxLetsOutIsAnError() {
        let source = "function make(){ return {bytes:[new ArrayBuffer(25 << 20)]} }"
        #expect(throws: JSSandboxError.self) {
            _ = try JSSandbox(budget: JSBudget(heapBytes: 64 << 20)).run(scripts: [("t.js", source)], call: "make", argument: "{}")
        }
    }
}

/// What a glyph bake spends: the probe's pond drawn whole in the sandbox, three times under a wide budget and once
/// under `JSBudget.glyphs`. It runs for minutes, so only when COZYDEV_GLYPH_MEASURE=1 asks for it.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["COZYDEV_GLYPH_MEASURE"] == "1", "asked for with COZYDEV_GLYPH_MEASURE=1"))
struct GlyphBakeMeasure {
    static func pond() throws -> String {
        let url = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures/glyphs/pond-raster.js")
        return try String(contentsOf: url, encoding: .utf8)
    }

    static func raster(_ budget: JSBudget, label: String) throws {
        let source = try pond()
        let start = DispatchTime.now().uptimeNanoseconds
        let out = try JSSandbox(budget: budget).run(scripts: [("pond-raster.js", source)], call: "rasterAll", argument: "{}")
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        print("glyph-measure \(label): seconds \(String(format: "%.2f", seconds)) ticks \(out.ticks) heapPeak \(out.heapPeak) \(out.json)")
    }

    @Test(.timeLimit(.minutes(40))) func thePondUnderAWideBudget() throws {
        let wide = JSBudget(interruptTicks: 2_000_000, heapBytes: 1 << 30, seconds: 600)
        for run in 1...3 { try Self.raster(wide, label: "wide run \(run)") }
    }

    @Test(.timeLimit(.minutes(20))) func thePondUnderTheGlyphBudget() throws {
        try Self.raster(.glyphs, label: "glyphs")
    }
}
