import CoreLocation
import Foundation
import CozyCore

/// Asks for the Mac's location once the scene is up, with the system's own dialog, and hands a fix to the feed. The
/// place is fetched at most once a launch, to about ten kilometres, and gets no name: looking one up would send the
/// location to a second service. A failed fix leaves the place as it was. A run with its own state asks only with
/// `COZYDEV_FIRST_START` (`FirstStart`).
final class PlaceAsker: NSObject, CLLocationManagerDelegate {
    private let feed: WorldFeed
    private let asks: Bool
    private var manager: CLLocationManager?
    private var scheduled = false
    private var asked = false
    private var locating = false
    private var located = false

    init(feed: WorldFeed) {
        self.feed = feed
        asks = FirstStart.asks(
            runOnly: SettingsStore.runOnly(environment: ProcessInfo.processInfo.environment),
            switchOn: Debug.firstStart)
    }

    /// The delay is one, and it does not wait for the man.
    func start(after delay: TimeInterval) {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.run() }
    }

    var permission: PlaceAsk.Permission {
        PlaceAsk.permission(rawStatus: ensureManager().authorizationStatus.rawValue)
    }

    /// Does what `PlaceAsk.step` says now; also the pane's Automatic.
    func run() {
        let now = permission
        let step = PlaceAsk.step(permission: now, city: feed.hasCity, hasLocated: feed.hasLocated, asks: asks)
        if DeveloperSwitch.isOn(environment: ProcessInfo.processInfo.environment) {
            FileHandle.standardError.write(Data("cozydev: place: \(now) -> \(step)\n".utf8))
        }
        switch step {
        case .ask:
            // The system's own dialog, which the person answers; its answer is the Mac's, not the run's.
            guard !asked else { return }
            asked = true
            ensureManager().requestWhenInUseAuthorization()
        case .locate:
            // A fix that failed may be tried again by Automatic or an authorization callback: the once-a-launch
            // rule counts fixes, and this is its only exception.
            guard !located, !locating else { return }
            locating = true
            let manager = ensureManager()
            manager.desiredAccuracy = kCLLocationAccuracyReduced
            manager.requestLocation()
        case .forget:
            feed.forgetLocated()
            // A permission given back later locates again in the same launch.
            located = false
        case .nothing:
            break
        }
    }

    private func ensureManager() -> CLLocationManager {
        if let manager { return manager }
        let made = CLLocationManager()
        made.delegate = self
        manager = made
        return made
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // The first call comes with the manager itself; only an answer is acted on.
        guard asked || scheduled, manager.authorizationStatus != .notDetermined else { return }
        run()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        locating = false
        guard !located, let fix = locations.last else { return }
        located = true
        feed.located(Place(name: "", latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locating = false
    }
}
