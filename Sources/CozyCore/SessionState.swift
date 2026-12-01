import CoreGraphics
import Foundation

/// The windows and tabs cozydev had open, as saved in `session.json`.
/// Only directories and names are kept: the programs that ran in the tabs
/// are not started again.
public struct SessionState: Codable, Equatable {
    public static let currentVersion = 1

    public var version: Int
    /// Back to front: the last window was the one in front.
    public var windows: [WindowState]

    public init(version: Int = SessionState.currentVersion, windows: [WindowState]) {
        self.version = version
        self.windows = windows
    }

    /// Nil when the data is not a whole session (a half-written or damaged
    /// file), or when a later cozydev wrote it in a format this one does not
    /// know.
    public static func decode(_ data: Data) -> SessionState? {
        let decoder = JSONDecoder()
        // The version is read on its own first, so that a later format is
        // refused for its version and not for whatever else changed in it.
        struct Header: Decodable { var version: Int }
        guard let header = try? decoder.decode(Header.self, from: data),
              (1...currentVersion).contains(header.version),
              let state = try? decoder.decode(SessionState.self, from: data)
        else { return nil }
        return state
    }

    public func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Encoding plain structs of strings, numbers and rects cannot fail.
        return (try? encoder.encode(self)) ?? Data()
    }
}

public struct WindowState: Codable, Equatable {
    /// In AppKit's screen coordinates. Nil lets the app place the window.
    public var frame: CGRect?
    public var tabs: [TabState]
    public var selectedIndex: Int

    public init(frame: CGRect?, tabs: [TabState], selectedIndex: Int) {
        self.frame = frame
        self.tabs = tabs
        self.selectedIndex = selectedIndex
    }

    /// The window as it stands: its tabs in order and which one is selected.
    public init(strip: TabStrip, frame: CGRect?) {
        self.init(
            frame: frame,
            tabs: strip.tabs.map { TabState(title: $0.title, customName: $0.customName, pwd: $0.pwd) },
            selectedIndex: strip.selectedIndex ?? 0)
    }
}

public struct TabState: Codable, Equatable {
    /// What the terminal last set. It shows until the new shell sets its own.
    public var title: String
    public var customName: String?
    public var pwd: String?

    public init(title: String, customName: String?, pwd: String?) {
        self.title = title
        self.customName = customName
        self.pwd = pwd
    }
}

/// Turning a saved session back into windows and tabs.
public enum Restore {
    /// The directory a restored tab starts in: its saved one while that
    /// still exists, and the home directory when it is gone or was never
    /// known.
    public static func directory(for pwd: String?, home: String, isDirectory: (String) -> Bool) -> String {
        guard let pwd, pwd.hasPrefix("/"), isDirectory(pwd) else { return home }
        return pwd
    }

    /// The window's tabs with fresh ids, in their saved order. A selected
    /// index outside the tabs is clamped to the nearest tab.
    public static func strip(from window: WindowState, makeID: () -> UUID) -> TabStrip {
        let tabs = window.tabs.map { saved in
            Tab(id: makeID(), title: saved.title, customName: saved.customName, pwd: saved.pwd)
        }
        guard !tabs.isEmpty else { return TabStrip() }
        let selected = min(max(window.selectedIndex, 0), tabs.count - 1)
        return TabStrip(tabs: tabs, selectedID: tabs[selected].id)
    }

    /// How much of a window has to lie on one screen for it to count as on
    /// that screen: enough to grab the title bar and drag it. A smaller
    /// window has to lie on it whole.
    public static let minimumVisible = CGSize(width: 100, height: 50)

    /// Where a saved window goes, given the screens' usable frames with the
    /// main screen (the one with the menu bar) first. A window still on a
    /// screen stays where it was. One that is off every screen, because the
    /// monitor it was on is unplugged, is centred on the main screen and
    /// shrunk to fit it. Nil when there is no screen, or the saved frame has
    /// no size, and the app should place the window itself.
    public static func frame(_ saved: CGRect, screens: [CGRect]) -> CGRect? {
        let values = [saved.origin.x, saved.origin.y, saved.width, saved.height]
        guard values.allSatisfy(\.isFinite), saved.width > 0, saved.height > 0,
              let main = screens.first
        else { return nil }

        let needed = CGSize(
            width: min(minimumVisible.width, saved.width),
            height: min(minimumVisible.height, saved.height))
        for screen in screens {
            let overlap = saved.intersection(screen)
            if !overlap.isNull, overlap.width >= needed.width, overlap.height >= needed.height {
                return saved
            }
        }

        let size = CGSize(width: min(saved.width, main.width), height: min(saved.height, main.height))
        return CGRect(x: main.midX - size.width / 2, y: main.midY - size.height / 2, width: size.width, height: size.height)
    }
}

/// Which launches bring the session back and which save it.
///
/// A plain launch, from Finder, the Dock or a shell, does both. Launches
/// made by scripts must never write over the real session:
/// - `--command=…` runs that program in every terminal, for smoke tests and
///   measurements. It never saves. It restores only from a test folder given
///   by `COZYDEV_STATE_DIR`, so that a measurement can open a hand-written
///   session of several tabs that all run the command; without one it opens
///   a single window.
/// - `COZYDEV_OPEN_TABS` builds its own tabs for a shot, in place of the
///   session, and neither restores nor saves.
/// - `COZYDEV_SHOT` restores, so that a restored session can be shot, but
///   never saves.
public struct SessionPolicy: Equatable {
    public var restores: Bool
    public var saves: Bool

    public init(restores: Bool, saves: Bool) {
        self.restores = restores
        self.saves = saves
    }

    public init(arguments: [String], environment: [String: String]) {
        let hasCommand = arguments.dropFirst().contains { $0 == "--command" || $0.hasPrefix("--command=") }
        let opensTabs = !(environment["COZYDEV_OPEN_TABS"] ?? "").isEmpty
        let hasTestFolder = !(environment["COZYDEV_STATE_DIR"] ?? "").isEmpty
        let takesShot = !(environment["COZYDEV_SHOT"] ?? "").isEmpty
        if opensTabs {
            self.init(restores: false, saves: false)
        } else if hasCommand {
            self.init(restores: hasTestFolder, saves: false)
        } else if takesShot {
            self.init(restores: true, saves: false)
        } else {
            self.init(restores: true, saves: true)
        }
    }

    /// The folder `session.json` lives in: `COZYDEV_STATE_DIR` when set,
    /// for tests, and otherwise cozydev's folder in Application Support.
    public static func directory(environment: [String: String], home: URL) -> URL {
        if let folder = environment["COZYDEV_STATE_DIR"], !folder.isEmpty {
            return URL(fileURLWithPath: folder, isDirectory: true)
        }
        return home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("cozydev", isDirectory: true)
    }
}
