import CozyCore
import Foundation

/// Reads what is new at the end of a Codex session's rollout when one of its hooks says a turn, a request or a tool
/// has ended, and answers with the current turn's readings so far (`CodexRollout.Follower`), on the main queue. The
/// reading itself runs on a utility queue, where all of this reader's state lives.
///
/// A session's file is looked for in the day folders of today and yesterday and kept once found; a look that finds
/// none is made again at the next hook that asks. No hook walks the sessions folder. At most `longestRead` is read
/// at a time, and a file that shrank is read from its start (`CodexRollout.tail`). When a read finds nothing new, as
/// when a hook comes before Codex has written the reading it ended with, the file is watched by a file-system source
/// and read again at its changes, until a reading comes, the session's next turn begins or it ends: never on a
/// pace. Nothing of the file is kept but where the reading stopped and the turn's numbers.
final class CodexRolloutReader {
    /// The most bytes read at a time, from the end of what is new.
    static let longestRead: UInt64 = 1 << 20

    private let queue = DispatchQueue(label: "cozydev.codex-rollout", qos: .utility)
    private let sessions: URL
    /// The file of each session found.
    private var files: [String: URL] = [:]
    private var followers: [String: CodexRollout.Follower] = [:]
    /// When the turn the latest asking hook belongs to began.
    private var turns: [String: Date?] = [:]
    /// The sources watching a file for its next change, and whom to answer: the latest hook that asked.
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

    /// One of the session's hooks, in a turn that began at `turnBegan`, said a turn, a request or a tool ended: what
    /// is new in its rollout is read, and `then` is called on the main queue with the turn's readings so far, when it
    /// has any, and again at each later change of the file that brings one while it is watched.
    func turnOrToolEnded(session: String, turnBegan: Date?, then: @escaping (CodexRollout.Found) -> Void) {
        queue.async { [self] in
            turns[session] = .some(turnBegan)
            answers[session] = then
            readNew(session)
        }
    }

    /// The session's next turn has begun: the last turn's watch and answer are dropped.
    func turnBegan(session: String) {
        queue.async { [self] in
            answers[session] = nil
            stopWatching(session)
        }
    }

    /// The session is over: its file, its place in it and any watch on it are dropped.
    func forget(session: String) {
        queue.async { [self] in
            files[session] = nil
            followers[session] = nil
            turns[session] = nil
            answers[session] = nil
            stopWatching(session)
        }
    }

    // MARK: On the queue

    /// `onlyNew` answers only when the read took new lines: the read that follows a watch's start would otherwise
    /// give the turn's kept readings a second time.
    private func readNew(_ session: String, onlyNew: Bool = false) {
        guard let url = file(of: session), let turnBegan = turns[session] else { return }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return }
        var follower = followers[session] ?? CodexRollout.Follower()
        let read = follower.read(turnBegan: turnBegan, size: size, longest: Self.longestRead) { from, count in
            guard (try? handle.seek(toOffset: from)) != nil else { return nil }
            return try? handle.read(upToCount: count)
        }
        followers[session] = follower
        if let found = read.answer, let answer = answers[session], !(onlyNew && read.watch) {
            DispatchQueue.main.async { answer(found) }
        }
        if read.watch {
            watch(url, session: session)
        } else {
            answers[session] = nil
            stopWatching(session)
        }
    }

    private func file(of session: String) -> URL? {
        if let known = files[session] { return known }
        let found = CodexRollout.file(for: session, in: sessions, at: Date()) { folder in
            (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        }
        files[session] = found
        return found
    }

    /// Reads the file again at its changes, until a read brings something.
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
                self.followers[session] = nil
                return
            }
            self.readNew(session)
        }
        source.setCancelHandler { close(descriptor) }
        watches[session] = source
        source.resume()
        // A line written after the read that found nothing and before the watch began sends no event of its own:
        // the file is read once more now that every later write is seen.
        readNew(session, onlyNew: true)
    }

    private func stopWatching(_ session: String) {
        watches.removeValue(forKey: session)?.cancel()
    }
}
