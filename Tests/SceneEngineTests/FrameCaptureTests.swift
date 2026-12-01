import CozyCore
import Foundation
import Testing
@testable import SceneEngine

/// The capture the remote's `frames` starts, without a window: the rows and pictures a view hands in, written by a
/// writer that only records where it was asked to write, or one that blocks until released.
@Suite struct FrameCaptureTests {
    /// Writes an empty file where a picture would go, and remembers the urls.
    final class RecordingWriter: FrameWriter, @unchecked Sendable {
        private let lock = NSLock()
        private var written: [URL] = []
        var urls: [URL] { lock.withLock { written } }
        func write(_ picture: RawPicture, to url: URL) throws {
            try Data().write(to: url)
            lock.withLock { written.append(url) }
        }
    }

    /// Holds every write until `release()`.
    final class BlockingWriter: FrameWriter, @unchecked Sendable {
        private let gate = DispatchSemaphore(value: 0)
        func write(_ picture: RawPicture, to url: URL) throws {
            gate.wait()
            gate.signal()
        }
        func release() { gate.signal() }
    }

    let t0 = Date()

    private func tempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func refusal(_ result: Result<URL, CaptureRefusal>) throws -> String {
        switch result {
        case .success(let url): throw CaptureRefusal(message: "not refused: \(url.path)")
        case .failure(let refusal): return refusal.message
        }
    }

    private func row(_ seconds: Double, figures: [CapturedFrame.Figure] = []) -> CapturedFrame {
        CapturedFrame(
            index: -1, seconds: seconds, tick: Int((seconds * 24).rounded()), day: t0, motion: "full", looked: [0, 1],
            redrawn: [1], scene: nil, figures: figures, width: 4, height: 2, presented: nil, note: nil)
    }

    private func picture() -> RawPicture {
        RawPicture(width: 4, height: 2, bgra: [UInt8](repeating: 255, count: 4 * 2 * 4))
    }

    private func readRows(_ folder: URL) throws -> [CapturedFrame] {
        try String(contentsOf: folder.appendingPathComponent("rows.jsonl"), encoding: .utf8)
            .split(separator: "\n").map { try CapturedFrame.read(String($0)) }
    }

    private func folders(in url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).compactMap(Int.init).sorted().map(String.init)
    }

    @Test func aCaptureThatCannotBeTakenIsRefusedWithTheReason() throws {
        let capture = FrameCapture(stateFolder: try tempDir(), writer: RecordingWriter())
        #expect(try refusal(capture.begin(count: 3, motion: "hidden", at: t0)).contains("draws nothing"))
        _ = try capture.begin(count: 3, motion: "full", at: t0).get()
        capture.take(row(0), scene: picture(), figures: [:])
        #expect(try refusal(capture.begin(count: 2, motion: "full", at: t0)).contains("1 of 3"))
    }

    @Test func aCaptureWritesItsRowsInOrderAndSaysWhenItIsDone() throws {
        let writer = RecordingWriter()
        let capture = FrameCapture(stateFolder: try tempDir(), writer: writer)
        let folder = try capture.begin(count: 3, motion: "full", at: t0).get()
        let figure = CapturedFrame.Figure(overlay: 0, picture: nil, rect: [1, 1, 2, 1])
        capture.take(row(1, figures: [figure]), scene: picture(), figures: [:])
        capture.take(row(1.04, figures: [figure]), scene: nil, figures: [0: picture()])
        capture.take(row(1.08, figures: [figure]), scene: picture(), figures: [0: picture()])
        capture.flush()
        let rows = try readRows(folder)
        #expect(rows.map(\.index) == [0, 1, 2] && rows[1].scene == nil && rows[1].figures.first?.picture != nil)
        #expect(rows[0].figures.first?.picture == nil && rows[2].scene != nil)
        #expect(Set(writer.urls.map(\.lastPathComponent)) == Set(rows.flatMap { [$0.scene] + $0.figures.map(\.picture) }.compactMap { $0 }))
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("done").path) && !capture.isRunning)
    }

    @Test func aWriterThatFallsBehindStopsTheCaptureAndSaysWhere() throws {
        let writer = BlockingWriter()
        let capture = FrameCapture(stateFolder: try tempDir(), writer: writer)
        let folder = try capture.begin(count: FrameCapture.backlog + 5, motion: "full", at: t0).get()
        for i in 0...FrameCapture.backlog { capture.take(row(Double(i) / 24), scene: picture(), figures: [:]) }
        #expect(!capture.isRunning)
        writer.release()
        capture.flush()
        #expect(try String(contentsOf: folder.appendingPathComponent("stopped"), encoding: .utf8)
            .contains("fell behind at frame \(FrameCapture.backlog)"))
        #expect(try readRows(folder).count == FrameCapture.backlog)
    }

    @Test func aCaptureThatShowsNothingMoreStopsAndSaysWhy() throws {
        let capture = FrameCapture(stateFolder: try tempDir(), writer: RecordingWriter())
        let folder = try capture.begin(count: 3, motion: "still", at: t0).get()
        capture.take(row(0), scene: picture(), figures: [:])
        capture.tick(at: t0.addingTimeInterval(FrameCapture.quiet / 2))
        #expect(capture.isRunning)
        capture.tick(at: t0.addingTimeInterval(FrameCapture.quiet + 1))
        #expect(!capture.isRunning)
        capture.flush()
        #expect(try String(contentsOf: folder.appendingPathComponent("stopped"), encoding: .utf8).contains("no frame was shown"))
        #expect(try readRows(folder).count == 1)

        let next = try capture.begin(count: 3, motion: "full", at: t0).get()
        capture.end("reset")
        #expect(!capture.isRunning)
        capture.flush()
        #expect(try String(contentsOf: next.appendingPathComponent("stopped"), encoding: .utf8).contains("reset"))
    }

    @Test func onlyTheNewestCaptureFoldersAreKept() throws {
        let stateFolder = try tempDir()
        let capture = FrameCapture(stateFolder: stateFolder, writer: RecordingWriter())
        for _ in 0..<(FrameCapture.keep + 2) {
            _ = try capture.begin(count: 1, motion: "full", at: t0).get()
            capture.take(row(0), scene: picture(), figures: [:])
        }
        capture.flush()
        #expect(try folders(in: stateFolder.appendingPathComponent("frames")) == Array(3...(FrameCapture.keep + 2)).map(String.init))
    }
}
