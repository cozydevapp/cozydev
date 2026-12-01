import Darwin
import Foundation

/// Tells when a file has changed: a new size, modification time or inode. A bake writes the file anew and renames
/// it into place, which a watch on the old file's descriptor would never see, so the path is looked at five times
/// a second, one `stat` each. Changes that come close together are told once, `quiet` after the last of them; a
/// file that is gone is not told, and the next one written in its place is.
public final class FileWatch {
    public let url: URL
    static let interval: TimeInterval = 0.2
    private let quiet: TimeInterval
    private let queue: DispatchQueue
    private let changed: () -> Void
    private var timer: DispatchSourceTimer?
    private var last: Signature?
    private var pending: DispatchWorkItem?

    struct Signature: Equatable {
        var size: off_t
        var seconds: Int
        var nanoseconds: Int
        var inode: ino_t
    }

    /// Watches `url`, calling `changed` on `queue` after each change.
    public init(url: URL, quiet: TimeInterval = 0.1, queue: DispatchQueue = .main, changed: @escaping () -> Void) {
        self.url = url
        self.quiet = quiet
        self.queue = queue
        self.changed = changed
        last = Self.signature(url)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.interval, repeating: Self.interval, leeway: .milliseconds(50))
        timer.setEventHandler { [weak self] in self?.look() }
        timer.resume()
        self.timer = timer
    }

    deinit { stop() }

    public func stop() {
        timer?.cancel()
        timer = nil
        pending?.cancel()
        pending = nil
    }

    private func look() {
        let now = Self.signature(url)
        guard now != last else { return }
        last = now
        guard now != nil else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.changed() }
        pending = work
        queue.asyncAfter(deadline: .now() + quiet, execute: work)
    }

    static func signature(_ url: URL) -> Signature? {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        return Signature(
            size: info.st_size, seconds: info.st_mtimespec.tv_sec, nanoseconds: info.st_mtimespec.tv_nsec,
            inode: info.st_ino)
    }
}
