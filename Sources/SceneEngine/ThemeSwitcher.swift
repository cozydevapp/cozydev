import Foundation
import QuartzCore
import CozyCore

/// What covers the scene while it changes. The engine is one: it dips every window's scene to ink.
public protocol SceneCover: AnyObject {
    /// Covers the scene over `seconds`, then calls `done` on the main thread.
    func cover(over seconds: Double, then done: @escaping () -> Void)
    /// Uncovers once every window that draws has made a frame of the content now shown, then calls `done` on the
    /// main thread. A window that does not draw is never waited for.
    func uncover(over seconds: Double, then done: @escaping () -> Void)
}

/// Shows a catalogue theme in place of the scene every window shows: the scene is covered, the theme's file is read
/// and decoded on `queue` meanwhile, and on the main thread its content is made and given to the engine, then the
/// scene is uncovered. A file that does not load leaves the scene as it was, uncovered, and says why.
///
/// Everything but the read and the decode runs on the main thread, `show` and the callbacks included.
public final class ThemeSwitcher {
    private let engine: SceneEngine
    private let cover: SceneCover
    private let queue: DispatchQueue
    private let make: (SceneDoc) -> SceneContent

    /// The seconds the scene takes to be covered, and to be uncovered again.
    public var fade: (down: Double, up: Double) = (0.2, 0.3)
    /// The catalogue id of the theme shown; nil for another doc or ink.
    public private(set) var shown: String?
    /// From the cover's start to the uncover's end.
    public private(set) var isSwitching = false
    /// The seconds the last switch held the main thread, from `make` to `replace`'s return.
    public private(set) var lastMainStretch: Double?
    /// The switch held: the entry and its file's bytes.
    public var onShown: ((ThemeEntry, Data) -> Void)?
    /// The scene stays: the entry and why, on one line.
    public var onRefused: ((ThemeEntry, String) -> Void)?

    /// The pick made during the running switch, the latest only; it is started once that switch has uncovered.
    private var pending: (entry: ThemeEntry, again: Bool)?
    /// The running switch's two halves: whether the scene is covered, and what the read and decode gave.
    private var covered = false
    private var loaded: Result<(doc: SceneDoc, data: Data), Error>?

    public init(
        engine: SceneEngine, cover: SceneCover, shown: String?, queue: DispatchQueue = .global(qos: .userInitiated),
        make: @escaping (SceneDoc) -> SceneContent
    ) {
        self.engine = engine
        self.cover = cover
        self.shown = shown
        self.queue = queue
        self.make = make
    }

    /// Main thread. Picking what is shown does nothing; a pick during a switch waits, and only the latest is made.
    /// With `again`, the entry is read and shown even when its id is what shows: a replaced file comes in.
    public func show(_ entry: ThemeEntry, again: Bool = false) {
        if isSwitching {
            pending = (entry, again)
            return
        }
        guard again || entry.id != shown else { return }
        isSwitching = true
        covered = false
        loaded = nil
        cover.cover(over: fade.down) { [weak self] in
            self?.covered = true
            self?.swapIfReady(entry)
        }
        let file = entry.file
        queue.async { [weak self] in
            let result = Result { () throws -> (doc: SceneDoc, data: Data) in
                let data = try SceneFile.read(entry)
                return (try DocScene.decode(data, from: file), data)
            }
            // Back on the main run loop in its common modes, so the swap goes on while a menu tracks, and also
            // from inside a run of the loop that a block on the main queue made, as a test on the main actor does.
            let main = CFRunLoopGetMain()
            CFRunLoopPerformBlock(main, CFRunLoopMode.commonModes.rawValue) {
                self?.loaded = result
                self?.swapIfReady(entry)
            }
            CFRunLoopWakeUp(main)
        }
    }

    /// Once the scene is covered and the file is decoded, the new content goes in, or the old one stays.
    private func swapIfReady(_ entry: ThemeEntry) {
        guard covered, let loaded else { return }
        self.loaded = nil
        covered = false
        switch loaded {
        case .success(let theme):
            let start = CACurrentMediaTime()
            let content = make(theme.doc)
            do {
                try engine.replace(content: content)
                lastMainStretch = CACurrentMediaTime() - start
                shown = entry.id
                onShown?(entry, theme.data)
            } catch {
                lastMainStretch = CACurrentMediaTime() - start
                onRefused?(entry, SceneFile.oneLine("\(error)"))
            }
        case .failure(let error):
            onRefused?(entry, SceneFile.oneLine("\(error)"))
        }
        cover.uncover(over: fade.up) { [weak self] in self?.uncovered() }
    }

    /// The switch is over: the pick made meanwhile is started, unless it is what now shows.
    private func uncovered() {
        isSwitching = false
        guard let next = pending else { return }
        pending = nil
        show(next.entry, again: next.again)
    }
}
