import Foundation
import Testing
@testable import CozyCore

@Suite struct WeatherRulesTests {
    // The four values are what paint.ts:56-68's function gives in node 24
    // (run once from a scratch folder, never from inside solar-clawd):
    //
    //   function hash(n){let x=Math.imul(n|0,0x2c1b3c6d);x^=x>>>12;x=Math.imul(x,0x297a2d39);x^=x>>>15;return x>>>0}
    //   [0,1,-1,17+7919*500000].map(hash)  // 0 3979630085 67092056 2899546145
    @Test func hashMatchesJavaScript() {
        #expect(SlotHash.hash(0) == 0)
        #expect(SlotHash.hash(1) == 3_979_630_085)
        #expect(SlotHash.hash(-1) == 67_092_056)
        #expect(SlotHash.hash(17 + 7919 * 500_000) == 2_899_546_145)
    }

    @Test func wmoCodes() {
        for code in [0, 1] { #expect(WeatherRules.sky(code: code) == .clear) }
        #expect(WeatherRules.sky(code: 2) == .partly)
        #expect(WeatherRules.sky(code: 3) == .cloudy)
        for code in [45, 48] { #expect(WeatherRules.sky(code: code) == .fog) }
        for code in 51...57 { #expect(WeatherRules.sky(code: code) == .drizzle) }
        for code in [71, 72, 73, 74, 75, 76, 77, 85, 86] { #expect(WeatherRules.sky(code: code) == .snow) }
        for code in [95, 99] { #expect(WeatherRules.sky(code: code) == .thunder) }
        for code in [61, 80] { #expect(WeatherRules.sky(code: code) == .rain) }
    }

    @Test func snowIsFour() {
        #expect(WeatherRules.precipitation(WeatherRules.sky(code: 71)) == 4)
        #expect(WeatherRules.isWet(.snow))
        #expect(!WeatherRules.isWet(.fog))
    }

    @Test func greynessFollowsSkyAndClouds() {
        #expect(WeatherRules.greyness(nil) == 0)
        let rain = Weather(temperature: 8, code: 61, cloudCover: 100, wind: 4)
        #expect(abs(WeatherRules.greyness(rain) - 0.62) < 1e-12)
    }

    @Test func stormHysteresis() {
        #expect(!WeatherRules.storm(was: false, wind: 8.5))
        #expect(WeatherRules.storm(was: false, wind: 9))
        #expect(WeatherRules.storm(was: true, wind: 8.5))
        #expect(WeatherRules.storm(was: true, wind: 8))
        #expect(!WeatherRules.storm(was: true, wind: 7.5))
    }

    @Test func auroraThresholdStockholm() {
        #expect(WeatherRules.auroraThreshold(latitude: 59.33) == 4)
        #expect(WeatherRules.auroraThreshold(latitude: 78) == 1)
        #expect(WeatherRules.auroraThreshold(latitude: 40) == 9)
    }

    @Test func auroraStrength() {
        #expect(WeatherRules.aurora(kp: nil, latitude: 59.33, greyness: 0) == 0)
        #expect(WeatherRules.aurora(kp: 6, latitude: 59.33, greyness: 0) == 1)
        #expect(abs(WeatherRules.aurora(kp: 4, latitude: 59.33, greyness: 0.5) - 0.5 / 3) < 1e-12)
    }
}
