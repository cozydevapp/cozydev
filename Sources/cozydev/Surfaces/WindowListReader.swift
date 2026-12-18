import AppKit
import CoreGraphics
import CozyCore

/// The app's one reader of the system's window list, which CoreGraphics gives without any permission. It reads on a
/// serial queue of its own, never on the main thread, and reads nothing while the displays sleep or the screen is
/// locked: it says so to whoever listens through `quietChanged`.
final class WindowListReader {
    /// Posted on the main thread when the reader falls quiet or may read again.
    static let quietChanged = Notification.Name("cozydev.windowList.quietChanged")

    /// The latest answer, as `read` last handed it over: the windows on screen, front to back, and whether the list
    /// gave frames at all. Empty, with frames, before the first.
    private(set) var latest: (windows: [ListedWindow], gaveFrames: Bool) = ([], true)

    /// Whether the displays sleep or the screen is locked: no read is made.
    var isQuiet: Bool { displaysAsleep || locked }

    private let queue = DispatchQueue(label: "cozydev.windowList", qos: .userInteractive)
    private var reading = false
    private var displaysAsleep = false
    private var locked = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init() {
        let workspace = NSWorkspace.shared.notificationCenter
        listen(workspace, NSWorkspace.screensDidSleepNotification) { $0.displaysAsleep = true }
        listen(workspace, NSWorkspace.screensDidWakeNotification) { $0.displaysAsleep = false }
        // The lock as the probe heard it: fast user switching (the session's own notifications) is not enough,
        // since a locked screen keeps the session active.
        let distributed = DistributedNotificationCenter.default()
        listen(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.locked = true }
        listen(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false }
    }

    deinit {
        for (center, observer) in observers { center.removeObserver(observer) }
    }

    private func listen(_ center: NotificationCenter, _ name: Notification.Name, _ change: @escaping (WindowListReader) -> Void) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            let was = self.isQuiet
            change(self)
            if was != self.isQuiet { NotificationCenter.default.post(name: Self.quietChanged, object: self) }
        }
        observers.append((center, observer))
    }

    /// Reads the windows on screen on the reader's queue and hands them to the main thread, front to back. When
    /// `held` is missing from that answer, every window is read too in the same pass and their numbers are handed
    /// over as `open` (nil when that read was not needed). A read asked for while one runs, or while the reader is
    /// quiet, is dropped, and false is returned. Called on the main thread.
    @discardableResult
    func read(held: Int?, done: @escaping @MainActor (_ onScreen: [ListedWindow], _ open: Set<Int>?, _ gaveFrames: Bool) -> Void) -> Bool {
        guard !reading, !isQuiet else { return false }
        reading = true
        // The primary screen's height turns CoreGraphics' top-left frames; screens are AppKit's, read here.
        let primaryHeight = Double(NSScreen.screens.first?.frame.height ?? 0)
        queue.async { [weak self] in
            let answer = Self.copy([.optionOnScreenOnly, .excludeDesktopElements])
            let read = ListedWindow.parse(list: answer, primaryHeight: primaryHeight)
            var open: Set<Int>?
            if let held, !read.windows.contains(where: { $0.number == held }) {
                // Only numbers are needed: a closed window is told from a hidden one by being in no list at all.
                // A read that gave nothing is not "every window closed": it leaves `open` unknown.
                let all = Self.copy([.optionAll])
                open = all.count == 0 ? nil : ListedWindow.numbers(list: all)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                self.latest = (read.windows, read.gaveFrames)
                MainActor.assumeIsolated { done(read.windows, open, read.gaveFrames) }
            }
        }
        return true
    }

    /// The answer as CoreGraphics hands it over, unbridged: `ListedWindow` reads it key by key.
    private static func copy(_ options: CGWindowListOption) -> NSArray {
        CGWindowListCopyWindowInfo(options, kCGNullWindowID) as NSArray? ?? []
    }
}
