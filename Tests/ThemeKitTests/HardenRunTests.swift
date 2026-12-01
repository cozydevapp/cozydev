import Foundation
import Testing
@testable import ThemeKit

/// The long run's parent, with a shell script standing in for the child: the script says the lines a child would,
/// and traps or hangs where a case would fell one, so no test needs the built tool.
@Suite struct HardenRunTests {
    static let seed: UInt64 = 7

    let folder: URL
    let scene: URL
    let keep: URL
    let mutator: SceneMutator
    let fullestDigest: String

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("harden-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Named so that a kept case is tiny-<seed>-<index>.
        scene = folder.appendingPathComponent("tiny.scene.json")
        try FileManager.default.copyItem(at: try BakedTiny.shared.get().file, to: scene)
        keep = folder.appendingPathComponent("kept")
        mutator = try SceneMutator(base: try Data(contentsOf: scene))
        fullestDigest = SceneMutator.digest(mutator.fullest().data)
    }

    func digest(_ index: Int) -> String { mutator.make(seed: Self.seed, index: index).digest }

    /// A stand-in child: asked for -1 it runs `fullest`'s shell lines; asked for <from> and <count> it runs, for each
    /// index of the range, that index's shell lines from `cases`.
    func child(fullest: String, cases: [Int: String]) throws -> (URL, UInt64, Int, Int) -> Process {
        let arms = cases.keys.sorted().map { "    \($0)) \(cases[$0]!) ;;" }.joined(separator: "\n")
        let text = """
            #!/bin/sh
            from=$3
            count=$4
            if [ "$from" = "-1" ]; then
                \(fullest)
                exit 0
            fi
            i=$from
            end=$((from + count))
            while [ $i -lt $end ]; do
                case $i in
            \(arms)
                esac
                i=$((i + 1))
            done

            """
        let script = folder.appendingPathComponent("child-\(UUID().uuidString).sh")
        try Data(text.utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return { scene, seed, from, count in
            let process = Process()
            process.executableURL = script
            process.arguments = [scene.path, String(seed), String(from), String(count)]
            return process
        }
    }

    /// A case that names its index and digest and ends with `done` and the given tail.
    func finished(_ index: Int, _ tail: String) -> String {
        "echo 'case \(index) \(digest(index))'; echo 'done \(index) \(tail)'"
    }

    var fullestLines: String { "echo 'case -1 \(fullestDigest)'; echo 'done -1 accepted drawn 0.001 0.001 1'" }

    /// A case that fells its child is kept as a file, the run goes on with the next, and the run is not clean.
    @Test func aCaseThatFellsTheChildIsKeptAndTheRunGoesOn() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let child = try child(fullest: fullestLines, cases: [
            0: finished(0, "accepted drawn 0.001 0.002 100"),
            1: "echo 'case 1 \(digest(1))'; kill -TRAP $$",
            2: finished(2, "accepted drawn 0.001 0.002 100"),
            3: finished(3, "refused undrawn 0.001 0 100"),
            4: finished(4, "accepted drawn 0.001 0.002 100"),
        ])
        let summary = try HardenRun(
            scenes: [scene], seed: Self.seed, count: 5, keep: keep, patience: 10, batch: 5, child: child
        ).run()
        #expect(summary.cases == 5)
        #expect(summary.kept == ["tiny-7-1"])
        let kept = try KeptCases.load(keep)
        #expect(kept.map(\.name) == ["tiny-7-1"])
        #expect(kept.first?.data == mutator.make(seed: Self.seed, index: 1).data)
        #expect(!HardenRun.clean(summary))
    }

    /// A child felled while it grows the fullest file, before that file has a digest, keeps the scene it grew from and
    /// the run goes on with the cases. (Branch review: growing reads the doc with the reader under test.)
    @Test func aChildFelledWhileGrowingTheFullestFileKeepsItsBase() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let child = try child(fullest: "echo 'case -1 growing'; kill -TRAP $$", cases: [
            0: finished(0, "accepted drawn 0.001 0.002 100"),
        ])
        let summary = try HardenRun(
            scenes: [scene], seed: Self.seed, count: 1, keep: keep, patience: 10, batch: 1, child: child
        ).run()
        #expect(summary.cases == 1 && summary.accepted == 1)
        #expect(summary.fullest["tiny"] == nil)
        #expect(summary.kept == ["tiny-fullest-growing"])
        #expect(try KeptCases.load(keep).first?.data == Data(contentsOf: scene))
        #expect(!HardenRun.clean(summary))
    }

    /// Two scenes of one name would overwrite each other's kept cases and summary line, so the run refuses them
    /// before any child starts.
    @Test func twoScenesOfOneNameAreRefused() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = folder.appendingPathComponent("other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let twin = other.appendingPathComponent("tiny.scene.json")
        try FileManager.default.copyItem(at: scene, to: twin)
        let child = try child(fullest: "echo 'case -1 \(fullestDigest)'; kill -TRAP $$", cases: [:])
        let run = HardenRun(scenes: [scene, twin], seed: Self.seed, count: 0, keep: keep, patience: 10, batch: 1, child: child)
        #expect(throws: HardenError.self) { try run.run() }
        #expect(!FileManager.default.fileExists(atPath: keep.path))
    }

    /// A case that says nothing for longer than the patience is stopped and kept.
    @Test(.timeLimit(.minutes(1))) func aCaseThatHangsIsStoppedAndKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // The sleep is the shell's child, which outlives the shell's kill and holds the pipe open: the parent must
        // not wait for it. Its stderr goes nowhere, so the orphan does not hold the test run's open.
        let child = try child(fullest: fullestLines, cases: [
            0: "echo 'case 0 \(digest(0))'; sleep 20 2>/dev/null",
            1: finished(1, "accepted drawn 0.001 0.002 100"),
        ])
        let started = Date()
        let summary = try HardenRun(
            scenes: [scene], seed: Self.seed, count: 2, keep: keep, patience: 1, batch: 2, child: child
        ).run()
        #expect(summary.kept == ["tiny-7-0"])
        #expect(summary.cases == 2 && summary.accepted == 1)
        #expect(try KeptCases.load(keep).first?.data == mutator.make(seed: Self.seed, index: 0).data)
        #expect(Date().timeIntervalSince(started) < 20)
    }

    /// The summary adds up what the children said, and a run that kept nothing is clean.
    @Test func theSummaryCountsWhatTheChildrenSaid() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // The fullest file's numbers are above every case's, so a sum that took it among the cases shows. A batch of
        // two makes the cases come from two children.
        let child = try child(
            fullest: "echo 'case -1 \(fullestDigest)'; echo 'done -1 accepted drawn 0.5 0.9 99999'",
            cases: [
                0: finished(0, "accepted drawn 0.003 0.02 300"),
                1: finished(1, "refused undrawn 0.009 0 200"),
                2: finished(2, "accepted drawn 0.001 0.05 500"),
            ])
        let summary = try HardenRun(
            scenes: [scene], seed: Self.seed, count: 3, keep: keep, patience: 10, batch: 2, child: child
        ).run()
        #expect(summary.cases == 3 && summary.accepted == 2 && summary.drawn == 2 && summary.refused == 1)
        #expect(summary.kept.isEmpty)
        #expect(summary.slowestRead == 0.009 && summary.slowestDraw == 0.05 && summary.largestFootprintAfterRead == 500)
        #expect(summary.fullest == ["tiny": SceneTrial.Outcome(
            accepted: true, drawn: true, readSeconds: 0.5, slowestDraw: 0.9, footprintAfterRead: 99999)])
        #expect(HardenRun.clean(summary))
    }

    /// A felled case whose bytes the parent cannot make again stops the run instead of keeping another file.
    /// (Review Focus 5)
    @Test func aCaseTheParentCannotMakeAgainStopsTheRun() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let child = try child(fullest: fullestLines, cases: [
            0: finished(0, "accepted drawn 0.001 0.002 100"),
            1: "echo 'case 1 0000000000000000'; kill -TRAP $$",
            2: finished(2, "accepted drawn 0.001 0.002 100"),
        ])
        let run = HardenRun(scenes: [scene], seed: Self.seed, count: 3, keep: keep, patience: 10, batch: 3, child: child)
        #expect(throws: HardenError.self) { try run.run() }
        let left = (try? FileManager.default.contentsOfDirectory(atPath: keep.path)) ?? []
        #expect(left.isEmpty)
    }
}
