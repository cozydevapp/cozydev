import Darwin
import Foundation

/// Learns when a process ends from the kernel, by a process source on the main queue, never by asking on a timer.
/// Each pid is watched once, and told once.
final class ProcessWatch {
    var onExit: ((pid_t) -> Void)?
    private var sources: [pid_t: DispatchSourceProcess] = [:]

    /// Watches the process for its end. One already gone is told at once, on the main queue's next turn.
    func watch(_ pid: pid_t) {
        guard pid > 1, sources[pid] == nil else { return }
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in self?.ended(pid) }
        sources[pid] = source
        source.resume()
        // The kernel refuses a source for a pid that is already gone; whether it then fires is not promised, so a
        // pid that no process has now is told here.
        if kill(pid, 0) != 0, errno == ESRCH {
            DispatchQueue.main.async { [weak self] in self?.ended(pid) }
        }
    }

    func unwatch(_ pid: pid_t) {
        sources.removeValue(forKey: pid)?.cancel()
    }

    private func ended(_ pid: pid_t) {
        guard let source = sources.removeValue(forKey: pid) else { return }
        source.cancel()
        onExit?(pid)
    }
}
