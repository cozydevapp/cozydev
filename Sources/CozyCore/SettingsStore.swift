import Foundation

/// Where the settings window keeps its choices. A normal run writes the
/// person's defaults; a run with its own state (smoke, measurements, the
/// studio's app) writes only the process's argument domain, which every
/// `UserDefaults` of the process reads first and which is never saved.
public final class SettingsStore: @unchecked Sendable {
    public let defaults: UserDefaults
    private let runOnly: Bool
    private let launchKeys: Set<String>

    private static let lock = NSRecursiveLock()

    /// The one place the argument domain is read-modify-written, under the
    /// store's lock, so parallel writers never lose each other's keys.
    static func mutateArgumentDomain(_ body: (inout [String: Any]) -> Void) {
        lock.lock(); defer { lock.unlock() }
        var domain = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        body(&domain)
        UserDefaults.standard.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
    }
    /// A run-only choice never reaches a suite's key-value observers (probed
    /// on macOS 27), so the store tells its watchers itself.
    private static let watchers = NSHashTable<AnyObject>.weakObjects()

    public init(defaults: UserDefaults, runOnly: Bool) {
        self.defaults = defaults
        self.runOnly = runOnly
        let domain = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        launchKeys = runOnly ? [] : Set(domain.keys)
    }

    public static func runOnly(environment: [String: String]) -> Bool {
        ClaudeSettingsFile.usesOwnState(environment: environment)
    }

    public func set(_ value: Any?, for key: String) {
        guard runOnly else {
            defaults.set(value, forKey: key)
            return
        }
        // A nil must shadow the person's stored value, not remove the key and let it through: an empty string,
        // which every reader of a key the app clears takes for no value.
        Self.mutateArgumentDomain { $0[key] = value ?? "" }
        Self.lock.lock()
        let heard = Self.watchers.allObjects.compactMap { $0 as? Observation }.filter { $0.keys.contains(key) }
        Self.lock.unlock()
        for watcher in heard { watcher.changed(key) }
    }

    /// True when the key was given on the command line and the choice would
    /// not take effect, so the control shows locked.
    public func setAtLaunch(_ key: String) -> Bool { launchKeys.contains(key) }

    public var windowValues: WindowValues {
        get {
            var out = WindowValues()
            if let family = defaults.string(forKey: "fontFamily"), !family.isEmpty { out.fontFamily = family }
            if let size = number("fontSize"), size.isFinite, (4.0...200.0).contains(size) { out.fontSize = size }
            if let thicken = number("fontThicken"), CFGetTypeID(defaults.object(forKey: "fontThicken") as CFTypeRef) == CFBooleanGetTypeID() {
                out.fontThicken = thicken != 0
            }
            return out
        }
        set {
            set(newValue.fontFamily ?? "", for: "fontFamily")
            // In a run-only store a nil must shadow the person's stored value,
            // not remove the key: 0 is no size and "" is no boolean to the reader.
            set(newValue.fontSize ?? (runOnly ? 0 : nil), for: "fontSize")
            set(newValue.fontThicken ?? (runOnly ? "" : nil), for: "fontThicken")
        }
    }

    /// A stored number, not a boolean, not a string.
    private func number(_ key: String) -> Double? {
        guard let object = defaults.object(forKey: key) as? NSNumber else { return nil }
        if key == "fontSize", CFGetTypeID(object) == CFBooleanGetTypeID() { return nil }
        return object.doubleValue
    }

    /// Calls `changed` with the key when one of `keys` is set, on the
    /// thread that set it. Held until the returned token is let go.
    public func observe(_ keys: [String], _ changed: @escaping (String) -> Void) -> AnyObject {
        let watcher = Observation(defaults: defaults, keys: keys, changed: changed, viaDefaults: !runOnly)
        if runOnly { Self.lock.lock(); Self.watchers.add(watcher); Self.lock.unlock() }
        return watcher
    }

    private final class Observation: NSObject {
        let defaults: UserDefaults
        let keys: [String]
        let changed: (String) -> Void
        let viaDefaults: Bool
        init(defaults: UserDefaults, keys: [String], changed: @escaping (String) -> Void, viaDefaults: Bool) {
            self.defaults = defaults; self.keys = keys; self.changed = changed; self.viaDefaults = viaDefaults
            super.init()
            guard viaDefaults else { return }
            for key in keys { defaults.addObserver(self, forKeyPath: key, options: [], context: nil) }
        }
        deinit { guard viaDefaults else { return }; for key in keys { defaults.removeObserver(self, forKeyPath: key) } }
        override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                   change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
            if let keyPath { changed(keyPath) }
        }
    }
}

extension SettingsStore {
    /// The Look pane's values. A stored value that is not what its key holds (a colour that is not `#rrggbb`, a
    /// tune value that is not a number in its range) is left out; a part at its neutral value has no key.
    public var look: LookValues {
        get {
            var out = LookValues()
            for role in LookRole.allCases {
                if let text = defaults.object(forKey: role.key) as? String, let color = RGB(hex: text) {
                    out.chosen[role] = color
                }
            }
            for part in DayPart.allCases {
                if let v = tuneNumber(LookValues.skyKey(part), in: LookValues.skyRange), v != 0 { out.tune.skyDim[part] = v }
                if let v = tuneNumber(LookValues.shadowKey(part), in: LookValues.shadowRange), v != 0 { out.tune.shadow[part] = v }
            }
            return out
        }
        set {
            for role in LookRole.allCases { set(newValue.chosen[role]?.hex, for: role.key) }
            for part in DayPart.allCases {
                set(newValue.tune.skyDim[part].flatMap { $0 == 0 ? nil : $0 }, for: LookValues.skyKey(part))
                set(newValue.tune.shadow[part].flatMap { $0 == 0 ? nil : $0 }, for: LookValues.shadowKey(part))
            }
        }
    }

    /// Clears every colour and tune key, through `set(nil, for:)`, so a run with its own state shadows the person's.
    public func resetLook() {
        for key in LookValues.colorKeys + LookValues.tuneKeys { set(nil, for: key) }
    }

    /// A stored number in `range`, not a boolean, not a string.
    private func tuneNumber(_ key: String, in range: ClosedRange<Double>) -> Double? {
        guard let object = defaults.object(forKey: key) as? NSNumber,
              CFGetTypeID(object) != CFBooleanGetTypeID() else { return nil }
        let v = object.doubleValue
        return v.isFinite && range.contains(v) ? v : nil
    }
}

/// The settings window's panes, in the order of its toolbar; the selected one is kept under `key`, and the remote's
/// `settings <pane>` names one by its raw value.
public enum SettingsPane: String, CaseIterable, Sendable {
    case scene, text, look, tabs, claude

    public static let key = "settingsPane"
}
