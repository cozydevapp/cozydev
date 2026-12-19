import Foundation
import Testing
@testable import ThemeKit

/// Sources that tripped faults of the vendored engine (QuickJS-ng v0.18.0 and before the fixes on its master): a
/// Map cleared while an iterator holds it, a function with more than 65535 captured variables, a string slice
/// interned as an atom. Each is a stranger's theme's first source.
private let engineFaultSources = ["map-clear.js", "captured-variables.js", "slice-atom.js"]

/// Runs the checkout's built `cozydev-theme bake` on a copy of the `tiny` theme with `source` ahead of its own
/// source, in a child process of its own: a crash is then a failed expectation, not a dead test runner.
private func bakeWithFirstSource(_ source: String) throws -> (reason: Process.TerminationReason, stderr: String) {
    let fixtures = try #require(Bundle.module.resourceURL).appendingPathComponent("Fixtures")
    let folder = try ThemeFolder(
        manifest: #"{"name": "tiny", "sources": ["fault.js", "theme.js"]}"#,
        files: [
            "fault.js": try String(contentsOf: fixtures.appendingPathComponent("engine-faults/\(source)"), encoding: .utf8),
            "theme.js": try String(contentsOf: fixtures.appendingPathComponent("tiny/theme.js"), encoding: .utf8),
        ])
    let errURL = folder.url.appendingPathComponent("stderr.txt")
    FileManager.default.createFile(atPath: errURL.path, contents: nil)
    let errHandle = try FileHandle(forWritingTo: errURL)
    defer { try? errHandle.close() }
    let process = Process()
    process.executableURL = try themeTool()
    // No glyph run of the suite's is kept in the user's cache.
    process.environment = ProcessInfo.processInfo.environment.merging(["COZYDEV_THEME_CACHE": "off"]) { $1 }
    process.arguments = ["bake", folder.url.path, "--out", folder.url.appendingPathComponent("out.scene.json").path]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = errHandle
    try process.run()
    let start = ContinuousClock.now
    while process.isRunning, ContinuousClock.now - start < .seconds(30) { Thread.sleep(forTimeInterval: 0.05) }
    if process.isRunning {
        process.terminate()
        Issue.record("bake with \(source) was still running after 30 s")
    }
    process.waitUntilExit()
    return (process.terminationReason, String(decoding: try Data(contentsOf: errURL), as: UTF8.self))
}

@Test(arguments: engineFaultSources)
func aSourceThatHitsAKnownEngineFaultEndsWithoutASignal(source: String) throws {
    let result = try bakeWithFirstSource(source)
    #expect(result.reason == .exit, "the bake of \(source) died of a signal")
    // slice-atom.js throws only when the engine read past a string: its own throw on stderr means the fault is there.
    #expect(!result.stderr.contains("PROBE slice"), "\(source) read bytes past a string: \(result.stderr)")
}
