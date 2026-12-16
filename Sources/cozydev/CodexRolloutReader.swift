import CozyCore
import Foundation

/// Reads the end of a Codex session's rollout when one of its hooks says a turn, a request or a tool has ended,
/// from where it last stopped, and answers with what `CodexRollout` found in it, on the main queue. The reading
/// itself runs on a utility queue, where all of this reader's state lives.
///
/// A session's file is looked for once, in the day folders of today and yesterday, and kept; no hook walks the
/// sessions folder. At most `longestRead` is read at a time, and a file that shrank is read from its start. When a
/// hook comes before Codex has written the reading it ended with, the file is watched by a file-system source and
/// read again at its next change, until a reading comes or the session is forgotten: never on a pace. Nothing of
/// the file is kept but where the reading stopped.
final class CodexRolloutReader {
    /// The most bytes read at a time, from the end of what is new.
    static let longestRead: UInt64 = 1 << 20

    private let queue = DispatchQueue(label: "cozydev.codex-rollout", qos: .utility)
    private let sessions: URL
    /// The file of each session looked for, nil where none was found.
    private var files: [String: URL?] = [:]
    /// Where each session's file was last read to: the end of its last whole line.
    private var offsets: [String: UInt64] = [:]
    /// The sources watching a file for its next change, with what to answer then.
    private var watches: [String: DispatchSourceFileSystemObject] = [:]
    private var answers: [String: (CodexRollout.Found) -> Void] = [:]

    /// Codex's sessions folder: `$CODEX_HOME/sessions`, or `~/.codex/sessions`.
    static func sessionsFolder(home: URL, environment: [String: String]) -> URL {
        let codex = environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(".codex", isDirectory: true)
        return codex.appendingPathComponent("sessions", isDirectory: true)
    }

    init(sessions: URL = sessionsFolder(
        home: FileManager.default.homeDirectoryForCurrentUser, environment: ProcessInfo.processInfo.environment))
    {
        self.sessions = sessions
    }

    /// One of the session's hooks said a turn, a request or a tool ended: what is new in its rollout is read, and
    /// `then` is called on the main queue with what was found, when anything was.
    func turnOrToolEnded(session: String, then: @escaping (CodexRollout.Found) -> Void) {
        queue.async { [self] in
            answers[session] = then
            readNew(session)
        }
    }

    /// The session is gone: its file, its place in it and any watch on it are dropped.
    func forget(session: String) {
        queue.async { [self] in
            files[session] = nil
            offsets[session] = nil
            answers[session] = nil
            stopWatching(session)
        }
    }

    // MARK: On the queue

    private func readNew(_ session: String) {
        guard let url = file(of: session) else { return }
        let found = read(url, session: session)
        if found.isEmpty {
            watch(url, session: session)
            return
        }
        stopWatching(session)
        if let answer = answers.removeValue(forKey: session) {
            DispatchQueue.main.async { answer(found) }
        }
    }

    private func file(of session: String) -> URL? {
        if let known = files[session] { return known }
        let found = CodexRollout.file(for: session, in: sessions, at: Date()) { folder in
            (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        }
        files[session] = .some(found)
        return found
    }

    /// The whole lines written since the last read, at most `longestRead` of the newest of them.
    private func read(_ url: URL, session: String) -> CodexRollout.Found {
        var found = CodexRollout.Found()
        guard let handle = try? FileHandle(forReadingFrom: url) else { return found }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return found }
        var offset = offsets[session] ?? 0
        // A file that shrank was written anew.
        if size < offset { offset = 0 }
        guard size > offset else { return found }
        let start = max(offset, size > Self.longestRead ? size - Self.longestRead : 0)
        guard (try? handle.seek(toOffset: start)) != nil,
            let data = try? handle.read(upToCount: Int(size - start)), !data.isEmpty
        else { return found }
        let newline = UInt8(ascii: "\n")
        guard let last = data.lastIndex(of: newline) else {
            // No line has ended yet; one longer than a whole read is passed over.
            if start > offset { offsets[session] = size }
            return found
        }
        var lines = data[data.startIndex...last]
        // Past what was skipped, the first line is cut at its head.
        if start > offset, start > 0, let first = lines.firstIndex(of: newline) { lines = lines[(first + 1)...] }
        offsets[session] = start + UInt64(last - data.startIndex + 1)
        CodexRollout.read(Data(lines), into: &found)
        return found
    }

    /// Reads the file again at its next change.
    private func watch(_ url: URL, session: String) {
        guard watches[session] == nil else { return }
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .extend, .delete, .rename], queue: queue)
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }
            if !source.data.isDisjoint(with: [.delete, .rename]) {
                // The file has gone or moved: it is looked for again at the next hook.
                self.stopWatching(session)
                self.files[session] = nil
                self.offsets[session] = nil
                return
            }
            self.readNew(session)
        }
        source.setCancelHandler { close(descriptor) }
        watches[session] = source
        source.resume()
    }

    private func stopWatching(_ session: String) {
        watches.removeValue(forKey: session)?.cancel()
    }
}
