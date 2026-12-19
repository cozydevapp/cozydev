import Foundation
import Testing
@testable import ThemeKit

/// How far a bake or `gates` has come, told to Rex as OSC 7501 and to nothing else: in cozydev's own terminal a 7501
/// `working` reads as an agent working. The counts a bake remembers live in a temporary folder of each test's own.
@Suite struct RexProgressTests {
    /// What a progress wrote, in order, safe to add to from the thread a bake runs on.
    final class Written: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [String] = []
        var lines: [String] { lock.withLock { kept } }
        func add(_ line: String) { lock.withLock { kept.append(line) } }

        /// The progress each write held, in order; nil for a write without one.
        var numbers: [Int?] {
            lines.map { line in
                line.range(of: "progress=").map { at in Int(line[at.upperBound...].prefix { $0.isNumber })! }
            }
        }
    }

    static let rex = ["REX_BLOCK": "block:test"]

    static func progress(expected: Int?) throws -> (RexProgress, Written) {
        let written = Written()
        let progress = try #require(
            RexProgress(environment: rex, isTerminal: true, write: { written.add($0) }, expected: expected))
        return (progress, written)
    }

    @Test func nothingIsWrittenOutsideRex() {
        #expect(RexProgress(environment: [:], isTerminal: true, write: { _ in }, expected: nil) == nil)
        #expect(RexProgress(environment: Self.rex, isTerminal: false, write: { _ in }, expected: nil) == nil)
        #expect(RexProgress(environment: ["REX_BLOCK": ""], isTerminal: true, write: { _ in }, expected: nil) == nil)
    }

    @Test func progressNeverGoesBack() throws {
        let (progress, written) = try Self.progress(expected: 4)
        progress.step()
        progress.step()
        #expect(written.numbers.last == 50)
        progress.found(8)
        progress.step()
        let numbers = written.numbers.compactMap { $0 }
        #expect(numbers == numbers.sorted(), "\(written.lines)")
        progress.done()
        #expect(written.lines.last?.contains("state=done") == true, "\(written.lines)")
        #expect(written.lines.dropLast().allSatisfy { $0.contains("state=working") }, "\(written.lines)")
    }

    @Test func aFailedBakeEndsInError() throws {
        let (progress, written) = try Self.progress(expected: 3)
        progress.step()
        progress.failed()
        #expect(written.lines.last?.contains("state=error") == true, "\(written.lines)")
    }

    @Test func withoutAnEarlierCountItCountsWhatIsKnown() throws {
        let (progress, written) = try Self.progress(expected: nil)
        progress.found(2)
        progress.step()
        #expect(written.numbers.last == 50, "\(written.lines)")
    }

    @Test func progressStaysUnderAHundredUntilDone() throws {
        let (progress, written) = try Self.progress(expected: 2)
        progress.step()
        progress.step()
        progress.step()
        #expect(written.numbers.compactMap { $0 }.allSatisfy { $0 <= 99 }, "\(written.lines)")
        #expect(written.numbers.last == 99, "\(written.lines)")
        progress.done()
        #expect(written.lines.last?.contains("state=done") == true)
    }

    /// Each write is one whole OSC 7501 sequence naming the tool, and nothing Rex drops: Rex keeps state, app and
    /// progress, and a sequence with a `msg` was dropped whole in the trial of 2026-12-19.
    @Test func eachWriteIsOneSequenceRexKeeps() throws {
        let (progress, written) = try Self.progress(expected: 4)
        progress.step()
        progress.done()
        #expect(
            written.lines == [
                "\u{1B}]7501;state=working:app=cozydev-theme:progress=25\u{07}",
                "\u{1B}]7501;state=done:app=cozydev-theme\u{07}",
            ])
    }

    /// The next bake of the same theme folder by the same command expects the runs the last one made, a source edited
    /// in between too (R10); another command, other forms or densities, or another folder expects nothing.
    @Test func theLastBakesCountIsExpectedByTheNext() throws {
        let theme = try GlyphBakeCacheTests.twoForms()
        let counts = theme.url.deletingLastPathComponent().appendingPathComponent("counts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: counts) }
        #expect(RexProgress.expected(folder: theme.url, command: "bake", counts: counts) == nil)
        RexProgress.remember(folder: theme.url, command: "bake", runs: 4, counts: counts)
        #expect(RexProgress.expected(folder: theme.url, command: "bake", counts: counts) == 4)
        #expect(RexProgress.expected(folder: theme.url, command: "check", counts: counts) == nil)
        #expect(RexProgress.expected(folder: theme.url, command: "bake --forms strip", counts: counts) == nil)
        let source = theme.url.appendingPathComponent("t.js")
        try (String(contentsOf: source, encoding: .utf8) + "\n// changed\n").write(to: source, atomically: true, encoding: .utf8)
        #expect(RexProgress.expected(folder: theme.url, command: "bake", counts: counts) == 4)
        let other = try GlyphBakeCacheTests.twoForms()
        #expect(RexProgress.expected(folder: other.url, command: "bake", counts: counts) == nil)
    }

    /// A bake under a progress steps once a run and learns its runs as it goes: two forms at two densities each
    /// are four runs. The screen form is guessed at the strip's two densities until its own run, so the progress
    /// climbs a quarter a run and reaches 99 only at the fourth, not at the screen's first.
    @Test func aBakeStepsOnceARun() throws {
        let theme = try GlyphBakeCacheTests.twoForms()
        let (progress, written) = try Self.progress(expected: nil)
        _ = try RexProgress.$current.withValue(progress) { try GlyphBakeCacheTests.baked(theme.url) }
        #expect(progress.steps == 4, "\(written.lines)")
        let numbers = written.numbers.compactMap { $0 }
        #expect(numbers == numbers.sorted(), "\(written.lines)")
        #expect(written.numbers == [0, 25, 50, 75, 99], "\(written.lines)")
    }

    /// A first bake of a theme of one form at three densities knows its three runs once the first is made, before the
    /// second: a third a run, not 99 after the first (the gorge in Rex, 2026-12-19).
    @Test func aFirstBakeKnowsItsFormsDensitiesBeforeItsSecondRun() throws {
        let theme = try GlyphFormBakeTests.folder(
            forms: #"canvas: {columns: 20, rows: 20, anchor: "top", densities: [1, 1.5, 2]}"#,
            body: #"g.still("dot", (f) => f.put(2, 3, {mark: "dot", ink: white}));"#)
        let (progress, written) = try Self.progress(expected: nil)
        _ = try RexProgress.$current.withValue(progress) { try GlyphBakeCacheTests.baked(theme.url) }
        #expect(written.numbers == [0, 33, 66, 99], "\(written.lines)")
    }

    /// A bake under a progress that expects the last bake's count goes up by a quarter a run, each number once.
    @Test func aBakeThatKnowsItsCountGoesUpEvenly() throws {
        let theme = try GlyphBakeCacheTests.twoForms()
        let (progress, written) = try Self.progress(expected: 4)
        _ = try RexProgress.$current.withValue(progress) { try GlyphBakeCacheTests.baked(theme.url) }
        #expect(written.numbers == [25, 50, 75, 99], "\(written.lines)")
    }

    /// A dev cozydev the studio starts from a shell in a Rex block gets no `REX_` variable, so a shell in it writes no
    /// 7501 to Rex for a block that is not its own (amendment 7).
    @Test func anAppStartedFromRexDoesNotPassItsBlockOn() {
        let base = ["REX_BLOCK": "block:1", "REX_SESSION": "session:1", "PATH": "/usr/bin", "COZYDEV_DEV": "1"]
        let environment = AppLaunch.environment(base: base, set: ["COZYDEV_STATE": "/tmp/x"])
        #expect(!environment.keys.contains { $0.hasPrefix("REX_") }, "\(environment)")
        #expect(environment["PATH"] == "/usr/bin")
        #expect(environment["COZYDEV_STATE"] == "/tmp/x")
    }
}
