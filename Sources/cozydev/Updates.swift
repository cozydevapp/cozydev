import CozyCore
import Foundation
import Sparkle

/// cozydev's updater: Sparkle's standard controller, made only for a bundle whose Info.plist names a feed. Sparkle
/// never opens a window by itself: a version that waits is handed to `onEvent`, which lights the tab row's mark, and
/// its window comes only when the person asks (the mark, the menu row).
final class Updates: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private let feed: UpdateFeed
    private let onEvent: (UpdateMark.Event) -> Void
    private var controller: SPUStandardUpdaterController!

    /// True once `start` has run: an updater that stands where it cannot update is never started, and offers no
    /// setting.
    private(set) var started = false

    /// True from Sparkle's word that it relaunches the app until the person cancels the quit it asks for.
    private(set) var relaunching = false

    /// Nil when the bundle names no feed: a development package has no updater at all. Main thread only.
    init?(bundle: Bundle, onEvent: @escaping (UpdateMark.Event) -> Void) {
        guard let feed = UpdateFeed(info: bundle.infoDictionary ?? [:]) else { return nil }
        self.feed = feed
        self.onEvent = onEvent
        super.init()
        // The app's shared stores keep nothing on disk and take no cookies (set at launch for every build,
        // `AppDelegate.applicationDidFinishLaunching`), so a fetch of the feed leaves no trace.
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    }

    /// Starts the schedule. A feed address someone saved in the defaults is dropped first; the delegate's answer
    /// would win over it anyway.
    func start() {
        _ = controller.updater.clearFeedURLFromUserDefaults()
        controller.startUpdater()
        started = true
    }

    /// The menu row and a click on the mark: Sparkle's window for the version that waits, or a check.
    func show() {
        controller.checkForUpdates(nil)
    }

    /// Whether Sparkle looks once a day by itself; its own setting.
    var checksAutomatically: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// The person said Cancel in cozydev's quit question, so a later quit of their own is not said to be for an update.
    func quitCancelled() {
        relaunching = false
    }

    // MARK: SPUUpdaterDelegate

    func feedURLString(for updater: SPUUpdater) -> String? {
        feed.url
    }

    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        onEvent(.installsOnQuit(version: item.displayVersionString))
        return false
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        relaunching = true
    }

    // MARK: SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        onEvent(.waiting(version: update.displayVersionString, downloaded: state.stage != .notDownloaded))
    }

    func standardUserDriverWillFinishUpdateSession() {
        onEvent(.finished)
    }
}
