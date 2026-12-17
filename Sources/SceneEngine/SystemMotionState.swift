import AppKit
import CoreGraphics
import IOKit.ps
import CozyCore

/// What the whole Mac says about motion: power, heat, Low Power Mode,
/// Reduce Motion, how long the user has been away, the `motion` and
/// `saving` settings and the pause key. One for the app; every scene view
/// adds its own window's fields.
///
/// It listens where macOS tells: the power source through IOKit's run-loop
/// source, Low Power Mode and the thermal state through `ProcessInfo`'s
/// notifications, Reduce Motion through `NSWorkspace`, and the settings
/// through key-value observing of the two keys. `UserDefaults`'
/// `didChangeNotification` would miss a change made by another process,
/// such as `defaults write io.cozydev.cozydev saving full`; key-value observing
/// sees it. Only idle time has no notification, so it is polled: every
/// 10 s, and every second while the user has been away long enough to stop
/// the scene, so it moves again within a second of their coming back. Each
/// poll's idle time also goes to a `ReturnWatch`, which says when the user is
/// back after twenty minutes away (`onReturn`).
///
/// Everything runs on the main thread.
public final class SystemMotionState {
    /// The `UserDefaults` keys plan 7's settings window writes [mitt].
    static let motionKey = "motion"
    static let savingKey = "saving"

    static let idlePoll: TimeInterval = 10
    static let awayPoll: TimeInterval = 1

    /// MotionInputs without the window's own fields, which SceneView fills in.
    /// `idleSeconds` is as fresh as the last poll.
    public private(set) var inputs: MotionInputs
    /// Called on the main thread whenever `inputs` changes in a way the
    /// policy can see: any field but the idle time, or the idle time
    /// crossing the saving mode's threshold or `MotionPolicy.awayInFull`. The idle time alone changes at
    /// every poll, and telling then would wake every view each 10 s. The app's
    /// `SceneEngine` owns it: it assigns it when it is made, and nothing else
    /// may assign it. Read `inputs` or `paused` when you need them.
    public var onChange: (() -> Void)?
    /// Called on the main thread when an idle poll finds the user back after `MotionPolicy.awayInFull` or more
    /// between two inputs (`ReturnWatch`), after `onChange` has been told of the same poll: a scene that the
    /// return sets moving is moving when this is called. The app's `SceneEngine` owns it, as it owns `onChange`.
    public var onReturn: (() -> Void)?

    /// The pause key (View > Pause Motion). It lasts until set back or
    /// until cozydev quits [mitt].
    public var paused: Bool {
        get { inputs.paused }
        set {
            var next = inputs
            next.paused = newValue
            set(next)
        }
    }

    private let defaults: UserDefaults
    private let readIdleSeconds: () -> TimeInterval
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var settingsObserver: SettingsObserver?
    private var powerSource: CFRunLoopSource?
    private var idleTimer: Timer?
    /// Fed the idle time of every poll, and of the first reading.
    private var returns = ReturnWatch()

    /// `idleSeconds` is the system's idle time unless a test gives its own.
    public init(defaults: UserDefaults = .standard,
                idleSeconds: @escaping () -> TimeInterval = SystemMotionState.systemIdleSeconds) {
        self.defaults = defaults
        readIdleSeconds = idleSeconds
        inputs = MotionInputs()
        inputs = read(paused: false, idleSeconds: idleSeconds())
        _ = returns.sample(inputs.idleSeconds, at: Date())

        let main = OperationQueue.main
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        let watched: [(NotificationCenter, Notification.Name, AnyObject?)] = [
            (center, ProcessInfo.thermalStateDidChangeNotification, nil),
            (center, .NSProcessInfoPowerStateDidChange, nil),
            (workspace, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, nil),
        ]
        for (center, name, object) in watched {
            let token = center.addObserver(forName: name, object: object, queue: main) { [weak self] _ in
                self?.refresh()
            }
            observers.append((center, token))
        }

        settingsObserver = SettingsObserver(defaults: defaults, keys: [Self.motionKey, Self.savingKey]) { [weak self] in
            self?.refresh()
        }

        // The callback runs on the run loop the source is added to, the main one.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<SystemMotionState>.fromOpaque(context).takeUnretainedValue().refresh()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = source
        }

        scheduleIdlePoll()
    }

    deinit {
        for (center, token) in observers { center.removeObserver(token) }
        settingsObserver?.stop()
        if let powerSource { CFRunLoopSourceInvalidate(powerSource) }
        idleTimer?.invalidate()
    }

    /// Reads the settings and everything else again: for a choice made in a run with its own state, which the
    /// key-value observing above never hears (`SettingsStore`). Main thread.
    public func settingsChanged() { refresh() }

    /// Reads everything again and tells `onChange` if anything changed.
    /// Only the idle poll reads the idle time, which changes at every read:
    /// a setting written again with the value it has changes nothing.
    private func refresh(readingIdle: Bool = false) {
        set(read(paused: inputs.paused, idleSeconds: readingIdle ? readIdleSeconds() : inputs.idleSeconds))
        scheduleIdlePoll()
    }

    private func set(_ next: MotionInputs) {
        var before = inputs, after = next
        before.idleSeconds = 0
        after.idleSeconds = 0
        let tell = before != after || Self.awaySteps(inputs) != Self.awaySteps(next)
        inputs = next
        if tell { onChange?() }
    }

    /// How far away the user is, in the steps a scene can stop at: past the saving mode's threshold, and past
    /// `MotionPolicy.awayInFull`, where a surface outside the terminal stops whatever the saving mode.
    private static func awaySteps(_ inputs: MotionInputs) -> Int {
        (isAway(inputs) ? 1 : 0) + (inputs.idleSeconds >= MotionPolicy.awayInFull ? 1 : 0)
    }

    /// The user has been away long enough for the saving mode to stop the scene.
    private static func isAway(_ inputs: MotionInputs) -> Bool {
        let threshold = inputs.saving == .full ? MotionPolicy.awayInFull : MotionPolicy.awayInSaver
        return inputs.idleSeconds >= threshold
    }

    private func read(paused: Bool, idleSeconds: TimeInterval) -> MotionInputs {
        var next = MotionInputs()
        next.motion = MotionPolicy.motion(
            stored: defaults.string(forKey: Self.motionKey),
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        next.saving = MotionPolicy.saving(stored: defaults.string(forKey: Self.savingKey))
        next.paused = paused
        next.onBattery = Self.onBattery()
        next.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        next.thermal = Self.thermal(ProcessInfo.processInfo.thermalState)
        next.idleSeconds = idleSeconds
        return next
    }

    /// One idle poll, as the timer makes it. The return is told last, once `onChange` has let the scenes that
    /// the same input sets moving start again, so the welcome comes to a scene that moves.
    func pollIdle() {
        refresh(readingIdle: true)
        if returns.sample(inputs.idleSeconds, at: Date()) { onReturn?() }
    }

    /// Seconds since the user's last input anywhere on the Mac.
    public static func systemIdleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Polls every second while the idle time is past the saving mode's
    /// threshold, every 10 s otherwise. The timer is made again only when
    /// the interval changes.
    private func scheduleIdlePoll() {
        let interval = Self.isAway(inputs) ? Self.awayPoll : Self.idlePoll
        if let idleTimer, idleTimer.isValid, idleTimer.timeInterval == interval { return }
        idleTimer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.pollIdle() }
        timer.tolerance = interval / 10
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }

    /// Anything but mains power, a UPS too, counts as battery. A Mac that
    /// cannot say counts as plugged in.
    private static func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) != kIOPMACPowerKey
    }

    private static func thermal(_ state: ProcessInfo.ThermalState) -> Thermal {
        switch state {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        // A state macOS adds later is taken as the hottest, which stops the scene.
        @unknown default: return .critical
        }
    }
}

/// Key-value observing of a few `UserDefaults` keys, which also sees writes
/// from other processes. A change made on another thread hops to main; one
/// made on main is handled at once.
private final class SettingsObserver: NSObject {
    private let defaults: UserDefaults
    private let keys: [String]
    private let changed: () -> Void
    private var observing = true

    init(defaults: UserDefaults, keys: [String], changed: @escaping () -> Void) {
        self.defaults = defaults
        self.keys = keys
        self.changed = changed
        super.init()
        for key in keys { defaults.addObserver(self, forKeyPath: key, options: [], context: nil) }
    }

    func stop() {
        guard observing else { return }
        observing = false
        for key in keys { defaults.removeObserver(self, forKeyPath: key) }
    }

    // Only KVO's signature: the context pointer is never read, and no theme data reaches it.
    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        if Thread.isMainThread {
            changed()
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.observing else { return }
                self.changed()
            }
        }
    }
}
