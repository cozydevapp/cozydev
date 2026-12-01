import Foundation
import Testing
@testable import CozyCore

@Suite struct ConfigAssemblyTests {
    let h = URL(fileURLWithPath: "/Users/a")
    var plan: ConfigPlan { CozyConfig.plan(environment: [:], home: h, fileExists: { _ in true }) }

    @Test func xdgWins() {
        #expect(CozyConfig.userConfigURL(environment: ["XDG_CONFIG_HOME": "/x"], home: h).path == "/x/cozydev/config")
    }

    @Test func emptyXdgFallsBack() {
        #expect(CozyConfig.userConfigURL(environment: ["XDG_CONFIG_HOME": ""], home: h).path == "/Users/a/.config/cozydev/config")
    }

    @Test func missingUserFileIsNil() {
        #expect(CozyConfig.plan(environment: [:], home: h, fileExists: { _ in false }).userFile == nil)
    }

    @Test func lockedClearsShader() {
        #expect(plan.locked.contains("custom-shader = \n") || plan.locked.hasSuffix("custom-shader = "))
    }

    @Test func lockedSetsRimRadius() throws {
        let radius = try #require(CozyConfig.locked.first { $0.key == "glyph-rim-radius" }?.value)
        #expect(plan.locked.contains("glyph-rim-radius = \(radius)\n"))
    }

    @Test func rimAlphaNotInFiles() {
        #expect(!plan.defaults.contains("glyph-rim-alpha") && !plan.locked.contains("glyph-rim-alpha"))
    }
}
