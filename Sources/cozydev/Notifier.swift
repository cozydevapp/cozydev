// Posting follows Ghostty's own app (showDesktopNotification in
// macos/Sources/Ghostty/Ghostty.App.swift and showUserNotification in
// SurfaceView_AppKit.swift), at the tag in ghostty/VERSION. Ghostty is MIT
// licensed; see THIRD_PARTY_NOTICES.md.
import AppKit
import CozyCore
import UserNotifications

/// Passes on the notifications programs send (OSC 9, OSC 777) as macOS
/// notifications, and brings the tab forward when one is clicked.
///
/// Permission is asked the first time a notification is to be shown, not at
/// launch. When macOS says no, or cannot ask at all (an unsigned build may
/// not be allowed to), cozydev says so once on stderr and stops posting; it
/// looks again only when the user comes back to the app, perhaps from System
/// Settings, and then without asking.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    /// Called on the main queue with the tab of a clicked notification.
    var onOpen: ((UUID) -> Void)?

    private enum Permission {
        case unasked, asking, allowed, refused
    }
    private var permission = Permission.unasked
    /// Notifications that came while macOS was being asked; the oldest go
    /// first when there are too many.
    private var waiting: [UNNotificationRequest] = []
    private static let maxWaiting = 8
    private var hasLoggedFailure = false
    private var activeObserver: NSObjectProtocol?

    private static let tabKey = "tab"

    private var center: UNUserNotificationCenter { .current() }

    override init() {
        super.init()
        // The delegate is set at once so a click on an earlier notification
        // still reaches cozydev; setting it asks the user nothing.
        center.delegate = self
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.recheckAfterRefusal() }
    }

    deinit {
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
    }

    /// Posts a program's notification for the tab. The caller decides whether
    /// it is wanted (`NotificationRule`); this only makes it fit and sends it.
    func post(title: String, body: String, tabName: String, tab: UUID) {
        let title = NotificationText.title(title)
        let body = NotificationText.body(body)
        guard !title.isEmpty || !body.isEmpty else { return }

        let content = UNMutableNotificationContent()
        // OSC 9 has no title; the tab's name stands in for it.
        let name = NotificationText.title(tabName)
        content.title = title.isEmpty ? name : title
        content.subtitle = title.isEmpty ? "" : name
        content.body = body
        content.sound = .default
        content.userInfo = [Self.tabKey: tab.uuidString]
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)

        switch permission {
        case .allowed:
            add(request)
        case .refused:
            return
        case .asking:
            wait(request)
        case .unasked:
            wait(request)
            permission = .asking
            center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                DispatchQueue.main.async { self.answered(granted: granted, error: error) }
            }
        }
    }

    private func wait(_ request: UNNotificationRequest) {
        waiting.append(request)
        if waiting.count > Self.maxWaiting { waiting.removeFirst(waiting.count - Self.maxWaiting) }
    }

    private func answered(granted: Bool, error: Error?) {
        let requests = waiting
        waiting = []
        if granted {
            permission = .allowed
            log("notifications allowed")
            requests.forEach(add)
        } else {
            permission = .refused
            logFailure("notifications are not allowed (\(error.map { "\($0)" } ?? "the user said no")); none will be shown")
        }
    }

    private func add(_ request: UNNotificationRequest) {
        center.add(request) { error in
            guard let error else { return }
            DispatchQueue.main.async { self.logFailure("a notification could not be posted: \(error)") }
        }
    }

    /// After a refusal, the user may have allowed cozydev in System Settings
    /// and come back. This reads the setting; it never asks again.
    private func recheckAfterRefusal() {
        guard permission == .refused else { return }
        center.getNotificationSettings { settings in
            let status = settings.authorizationStatus
            guard status == .authorized || status == .provisional else { return }
            DispatchQueue.main.async { self.permission = .allowed }
        }
    }

    private func log(_ message: String) {
        FileHandle.standardError.write(Data("cozydev: \(message)\n".utf8))
    }

    private func logFailure(_ message: String) {
        guard !hasLoggedFailure else { return }
        hasLoggedFailure = true
        log(message)
    }

    // MARK: UNUserNotificationCenterDelegate

    // cozydev already decided the notification is wanted, so it shows as a
    // banner even while cozydev is the active app.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let text = response.notification.request.content.userInfo[Self.tabKey] as? String,
              let tab = UUID(uuidString: text) else { return }
        DispatchQueue.main.async { self.onOpen?(tab) }
    }
}
