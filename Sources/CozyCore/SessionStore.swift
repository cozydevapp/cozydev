import Foundation

/// Keeps `session.json` in one folder. A change is written 1 s after the
/// last one, so that a burst of changes is one write, and anything still
/// waiting is written at once when the app quits. Every write replaces the
/// file atomically, so a crash leaves either the old session or the new one.
///
/// A session file is never lost. One that cannot be decoded is moved aside
/// before anything is written. One that cannot be read, or moved aside, or
/// is not a file at all, stays where it is, and saving is off for the rest
/// of the run.
public final class SessionStore {
    public static let delay: TimeInterval = 1

    public let fileURL: URL
    /// False when this launch must not save, or when the file found at
    /// launch could neither be read nor moved aside.
    public private(set) var saves: Bool
    /// Asked for the windows and tabs at the moment of writing.
    public var snapshot: (() -> SessionState)?
    private let now: () -> Date
    private var pending: DispatchWorkItem?
    /// What the file holds now, to skip writing the same bytes again.
    private var written: Data?

    public init(directory: URL, saves: Bool, now: @escaping () -> Date = Date.init) {
        fileURL = directory.appendingPathComponent("session.json", isDirectory: false)
        self.saves = saves
        self.now = now
    }

    /// The saved session, or nil when there is none to restore. Only a
    /// missing file counts as no session. A file that is there but cannot be
    /// decoded is moved aside as `session.json.bad-<unix time>`, so that it
    /// can be looked at and is not written over.
    public func load() -> SessionState? {
        let files = FileManager.default
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: fileURL.path, isDirectory: &isDirectory) else { return nil }
        guard !isDirectory.boolValue else {
            return keep("a folder is where the saved session should be, at \(fileURL.path)")
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            return keep("could not read the saved session at \(fileURL.path) (\(error.localizedDescription))")
        }
        if let state = SessionState.decode(data) {
            written = data
            return state
        }
        do {
            let aside = try moveAside()
            log("could not decode the saved session; moved it to \(aside.path)")
        } catch {
            return keep("could not decode the saved session at \(fileURL.path), nor move it aside (\(error.localizedDescription))")
        }
        return nil
    }

    /// Leaves the file alone and turns saving off for this run.
    private func keep(_ reason: String) -> SessionState? {
        saves = false
        log("\(reason); not saving the session this run")
        return nil
    }

    /// Moves the file to `session.json.bad-<unix time>`, with `-1`, `-2`
    /// and so on after it when that name is taken. A move never replaces
    /// what is at its destination, so a name taken in between only moves on
    /// to the next one.
    private func moveAside() throws -> URL {
        let files = FileManager.default
        let folder = fileURL.deletingLastPathComponent()
        let base = "session.json.bad-\(Int(now().timeIntervalSince1970))"
        var lastError: Error?
        for attempt in 0..<100 {
            let aside = folder.appendingPathComponent(attempt == 0 ? base : "\(base)-\(attempt)")
            if files.fileExists(atPath: aside.path) { continue }
            do {
                try files.moveItem(at: fileURL, to: aside)
                return aside
            } catch {
                lastError = error
                // The file itself could not be moved; another name will not help.
                if !files.fileExists(atPath: aside.path) { break }
            }
        }
        throw lastError ?? CocoaError(.fileWriteFileExists)
    }

    /// Writes the session 1 s from now, unless another change comes first.
    public func setNeedsSave() {
        guard saves else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay, execute: work)
    }

    public func saveNow() {
        pending?.cancel()
        pending = nil
        guard saves, let state = snapshot?() else { return }
        let data = state.encoded()
        guard data != written else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            written = data
        } catch {
            log("could not save the session: \(error.localizedDescription)")
        }
    }

    private func log(_ message: String) {
        FileHandle.standardError.write(Data("cozydev: \(message)\n".utf8))
    }
}
