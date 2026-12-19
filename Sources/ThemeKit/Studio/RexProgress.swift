import CryptoKit
import Foundation

/// How far a bake or `gates` has come, told to Rex as OSC 7501: `state=working:app=cozydev-theme:progress=<N>` after
/// each run, and last `state=done` or `state=error`. Only in a Rex block (`REX_BLOCK` set) and only to a terminal: in
/// cozydev's own terminal a 7501 `working` reads as an agent working, and the scene would show a signal no agent
/// gave. Rex keeps state, app and progress; a title is not kept and a sequence with a `msg` was dropped whole (the
/// trial of 2026-12-19), so the form and density are not sent.
///
/// N counts the runs done against the runs expected: the count the last bake of the same theme folder by the same
/// command made (`expected`), or else the runs known so far (`found`). It never goes back: when the known runs grow it
/// stands still until the steps catch up, and it stays at 99 at most until `done`.
public final class RexProgress: @unchecked Sendable {
    /// The progress the bakes in this task tell; none unless the tool binds one.
    @TaskLocal public static var current: RexProgress?

    private let write: (String) -> Void
    private let expected: Int?
    private let lock = NSLock()
    private var known = 0
    private var ran = 0
    private var shown = 0
    private var last: String?

    /// Nil unless `REX_BLOCK` names a block and the stream written to is a terminal.
    public init?(environment: [String: String], isTerminal: Bool, write: @escaping (String) -> Void, expected: Int?) {
        guard let block = environment["REX_BLOCK"], !block.isEmpty, isTerminal else { return nil }
        self.write = write
        self.expected = expected.flatMap { $0 > 0 ? $0 : nil }
    }

    /// The runs done so far.
    public var steps: Int { lock.withLock { ran } }

    /// One more run done, fetched or made.
    public func step() {
        lock.withLock {
            ran += 1
            tell()
        }
    }

    /// The runs known so far in all, steps included; a count lower than one told before changes nothing.
    public func found(_ total: Int) {
        lock.withLock {
            known = max(known, total)
            tell()
        }
    }

    public func done() { lock.withLock { send(Self.sequence("state=done")) } }
    public func failed() { lock.withLock { send(Self.sequence("state=error")) } }

    /// The working line for the steps against the total, never below the last one told, at most 99.
    private func tell() {
        let total = max(expected ?? 0, known)
        let now = total > 0 ? min(99, ran * 100 / total) : 0
        shown = max(shown, now)
        send(Self.sequence("state=working", progress: shown))
    }

    /// Writes `line` unless it is the line written last.
    private func send(_ line: String) {
        guard line != last else { return }
        last = line
        write(line)
    }

    static func sequence(_ state: String, progress: Int? = nil) -> String {
        "\u{1B}]7501;\(state):app=cozydev-theme" + (progress.map { ":progress=\($0)" } ?? "") + "\u{07}"
    }

    // MARK: The counts a bake remembers

    /// Where the counts are kept by default: beside the run cache, `~/Library/Caches/cozydev-theme/counts`.
    public static var defaultCounts: URL {
        GlyphRunCache.defaultFolder.deletingLastPathComponent().appendingPathComponent("counts", isDirectory: true)
    }

    /// The runs the last bake of the theme folder by `command` made (the command with its forms and densities flags,
    /// as `bake --forms screen`), its sources edited since or not; nil for none.
    public static func expected(folder: URL, command: String, counts: URL = defaultCounts) -> Int? {
        let file = file(folder: folder, command: command, counts: counts)
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Keeps `runs` as the count the next bake of the theme folder by `command` expects; a count that cannot be kept
    /// is let go, as the progress is only a guide.
    public static func remember(folder: URL, command: String, runs: Int, counts: URL = defaultCounts) {
        guard runs > 0 else { return }
        let file = file(folder: folder, command: command, counts: counts)
        try? FileManager.default.createDirectory(at: counts, withIntermediateDirectories: true)
        try? Data("\(runs)\n".utf8).write(to: file, options: .atomic)
    }

    /// `<counts>/<sha>`, the SHA-256 of the folder's path and the command, each with its length before it. Keyed by
    /// the folder, not its sources, so an edit between two bakes keeps the count (R10).
    private static func file(folder: URL, command: String, counts: URL) -> URL {
        let path = folder.standardizedFileURL.resolvingSymlinksInPath().path
        var hasher = SHA256()
        for part in [path, command] {
            let bytes = Data(part.utf8)
            withUnsafeBytes(of: UInt64(bytes.count).littleEndian) { hasher.update(bufferPointer: $0) }
            hasher.update(data: bytes)
        }
        let name = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return counts.appendingPathComponent(name)
    }
}
