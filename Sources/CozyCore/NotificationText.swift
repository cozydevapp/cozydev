import Foundation

/// Makes what a program sends with OSC 9 or OSC 777 fit for a notification.
/// The program can send anything, of any length; the notification gets a
/// one-line title and a body of sane length, without control characters.
public enum NotificationText {
    public static let maxTitle = 80
    public static let maxBody = 400

    /// One line: line breaks and every other control become spaces, and the
    /// ends are trimmed.
    public static func title(_ text: String) -> String {
        let flat = String(String.UnicodeScalarView(
            text.unicodeScalars.filter { !isInvisible($0) }.map { isControl($0) ? " " : $0 }))
        return clip(flat.trimmingSpaces(), to: maxTitle)
    }

    /// Line breaks stay; the other controls go.
    public static func body(_ text: String) -> String {
        let kept = text.unicodeScalars.filter { $0 == "\n" || (!isControl($0) && !isInvisible($0)) }
        return clip(String(String.UnicodeScalarView(kept)).trimmingSpaces(), to: maxBody)
    }

    /// At most `limit` characters, as a reader counts them, the last one an
    /// ellipsis when the text was cut.
    private static func clip(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)) + "…"
    }

    /// Zero-width characters, the direction marks and the bidirectional
    /// overrides and isolates: they can make a text read as something else
    /// than it is.
    private static func isInvisible(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x200B...0x200F, 0x202A...0x202E, 0x2066...0x2069: return true
        default: return false
        }
    }

    /// C0, DEL and C1.
    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value)
    }
}

/// When a program's notification is shown: only while cozydev is not the
/// active application. The design ("Larmen") splits the two cases: when cozydev
/// is not the frontmost window, a plain Mac notification comes; inside cozydev
/// the figure in the tab handles it. A banner is not shown for the app in
/// front, so posting then would only play the sound.
public enum NotificationRule {
    public static func shouldPost(appIsActive: Bool) -> Bool {
        !appIsActive
    }

    /// A program's own OSC 9/777 notification is dropped for a tab with an
    /// agent record: cozydev posts its own from the state, so nothing doubles.
    public static func shouldPostProgramNotification(appIsActive: Bool, tabHasAgent: Bool) -> Bool {
        shouldPost(appIsActive: appIsActive) && !tabHasAgent
    }
}

/// When a tab whose agent starts waiting gets a notification.
public enum AgentNotificationRule {
    /// A tab posts at most once in this long. A wait that begins inside it is
    /// dropped, not held back; the dot and the man still show it.
    public static let cooldown: TimeInterval = 10

    /// Whether a tab's new wait is posted: cozydev not in front, which is the
    /// app not active or the tab's window out of sight (minimised, on another
    /// Space, fully covered), the wait new (another state or since than the
    /// last one posted for the tab) and at least `cooldown` after the tab's
    /// last post. `lastPosted` is the last wait seen for the tab (state and
    /// since, posted or dropped) and the time of the last actual post; the
    /// caller marks a dropped wait as seen so it is never posted late.
    public static func shouldPost(
        appIsActive: Bool, windowIsVisible: Bool, wait: AgentWait, since: Date, lastPosted: (AgentWait, Date, Date)?,
        now: Date
    ) -> Bool {
        guard !appIsActive || !windowIsVisible, wait != .none else { return false }
        guard let (lastWait, lastSince, postedAt) = lastPosted else { return true }
        if lastWait == wait && lastSince == since { return false }
        return now.timeIntervalSince(postedAt) >= cooldown
    }

    /// What the notification says: the record's message, else a plain line.
    /// The message is returned as sent; `Notifier.post` cleans it with
    /// `NotificationText`, which drops bidi and zero-width characters (that
    /// splits an emoji ZWJ sequence into its parts, accepted for notifications).
    public static func body(wait: AgentWait, msg: String?) -> String {
        if let msg, !NotificationText.body(msg).isEmpty { return msg }
        switch wait {
        case .done: return String(localized: "Done")
        case .failed: return String(localized: "Failed")
        default: return String(localized: "Waiting for you")
        }
    }
}

private extension String {
    func trimmingSpaces() -> String {
        var scalars = Substring(self)
        while let first = scalars.first, first.isWhitespace { scalars.removeFirst() }
        while let last = scalars.last, last.isWhitespace { scalars.removeLast() }
        return String(scalars)
    }
}

/// Whether cozydev posts its own Mac notifications about agent states. Off
/// unless the `agentNotifications` default is true; plan 7's settings window
/// exposes the switch. The tab dots and the man are the signal by default.
public enum AgentNotificationSetting {
    public static let key = "agentNotifications"

    public static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }
}
