import Foundation
import Testing
@testable import CozyCore

struct LightsParamsTests {
    @Test func aBreathIsACosineFromItsLowToItsTop() {
        let light = LightSpot(
            at: "a", color: "#6bf2d1", radius: 22, strength: 0.36, breath: Breath(seconds: 18, depth: 0.5, late: nil),
            when: nil)
        #expect(abs(light.level(at: 0) - 0.18) < 1e-9)  // the low: half is let go
        #expect(abs(light.level(at: 4.5) - 0.27) < 1e-9)
        #expect(abs(light.level(at: 9) - 0.36) < 1e-9)  // the top
        #expect(abs(light.level(at: 18) - 0.18) < 1e-9)
        #expect(abs(light.stillLevel - 0.27) < 1e-9)
    }

    @Test func lateShiftsTheBreathByThatShareOfIt() {
        let light = LightSpot(
            at: "a", color: "#ff9938", radius: 20, strength: 0.34, breath: Breath(seconds: 13.5, depth: 0.4, late: 0.75),
            when: nil)
        #expect(abs(light.level(at: 13.5 * 0.75) - 0.34 * 0.6) < 1e-9)  // the low
        #expect(abs(light.level(at: 13.5 * 1.25) - 0.34) < 1e-9)  // the top
    }

    @Test func aLightWithoutABreathIsSteady() {
        let light = LightSpot(at: "a", color: "#ff9938", radius: 20, strength: 0.34, breath: nil, when: nil)
        for seconds in [0, 7.3, 1e6] { #expect(light.level(at: seconds) == 0.34) }
        #expect(light.stillLevel == 0.34)
    }

    @Test func peakLuminanceIsStrengthTimesTheColoursLuma() throws {
        let teal = LightSpot(at: "a", color: "#6bf2d1", radius: 22, strength: 0.36, breath: nil, when: nil)
        #expect(abs(try #require(teal.peakLuminance) - 0.2978) < 1e-3)
        let amber = LightSpot(at: "a", color: "#ff9938", radius: 20, strength: 0.34, breath: nil, when: nil)
        #expect(abs(try #require(amber.peakLuminance) - 0.2236) < 1e-3)
        let named = LightSpot(at: "a", color: "teal", radius: 20, strength: 0.34, breath: nil, when: nil)
        #expect(named.peakLuminance == nil)
        let short = LightSpot(at: "a", color: "#12345", radius: 20, strength: 0.34, breath: nil, when: nil)
        #expect(short.peakLuminance == nil)
    }

    @Test func theRangesAreTheSpecs() {
        #expect(LightsParams.defaultFade == 4 && LightsParams.fades == 0...30)
        #expect(LightSpot.radii == 4...64 && LightSpot.strengths == 0...0.6 && Breath.lengths == 4...600)
        #expect(SceneDocReader.Caps.lights == 16)
    }
}
