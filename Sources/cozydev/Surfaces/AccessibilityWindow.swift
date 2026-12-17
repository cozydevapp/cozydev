import AppKit
import ApplicationServices
import CozyCore

/// Another app's main window through the Accessibility API: the one file of the app that speaks to it, used by side
/// by side alone. Every frame it gives and takes is AppKit's, turned at this boundary from the API's top-left one.
final class AccessibilityWindow: MovableWindow {
    /// How long one read or write waits for the app: one that hangs fails the write instead of holding the app.
    private static let timeout: Float = 1

    /// The Accessibility API's attribute for a window in a full screen of its own, which has no constant.
    private static let fullScreenAttribute = "AXFullScreen"

    private let element: AXUIElement

    /// The app's main window, else its focused one; nil when the app gives neither.
    init?(pid: Int32) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Self.timeout)
        guard let window = Self.copy(app, kAXMainWindowAttribute) ?? Self.copy(app, kAXFocusedWindowAttribute),
              CFGetTypeID(window) == AXUIElementGetTypeID()
        else { return nil }
        element = window as! AXUIElement
        AXUIElementSetMessagingTimeout(element, Self.timeout)
    }

    /// Whether cozydev has the Accessibility permission, asked without the system's question.
    static var trusted: Bool { AXIsProcessTrusted() }

    /// The system's question for the permission, put once by the caller; true when it is already given.
    static func ask() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// The Accessibility pane of the system's settings, as the probe opened it.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    /// Whether the two are the same window of the same app.
    func isSame(_ other: AccessibilityWindow) -> Bool { CFEqual(element, other.element) }

    var frame: CGRect? {
        guard let position = Self.copy(element, kAXPositionAttribute), let size = Self.copy(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point), AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return ScreenFlip.appKit(fromTopLeft: CGRect(origin: point, size: extent), primaryHeight: Self.primaryHeight)
    }

    /// The window is closed or its app has quit: the element no longer answers as one. A window that is only slow
    /// to answer is not gone.
    var isGone: Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &value) == .invalidUIElement
    }

    var canMove: Bool { settable(kAXPositionAttribute) }
    var canResize: Bool { settable(kAXSizeAttribute) }
    /// A window that does not have the attribute is not in a full screen; one that does not answer for it is taken
    /// to be, so side by side writes nothing to a window it cannot be sure of.
    var isFullScreen: Bool {
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, Self.fullScreenAttribute as CFString, &value) {
        case .success: return (value as? Bool) ?? true
        case .attributeUnsupported, .noValue: return false
        default: return true
        }
    }

    func set(size: CGSize) -> Bool {
        var extent = size
        guard let value = AXValueCreate(.cgSize, &extent) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value) == .success
    }

    /// AppKit's origin is the bottom left; the API's position is the top left, which depends on the height the
    /// window has now.
    func set(origin: CGPoint) -> Bool {
        guard let height = frame?.height else { return false }
        let topLeft = ScreenFlip.topLeft(
            fromAppKit: CGRect(origin: origin, size: CGSize(width: 0, height: height)), primaryHeight: Self.primaryHeight)
        var point = topLeft.origin
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success
    }

    private func settable(_ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success && settable.boolValue
    }

    /// The primary screen's height, which turns the API's top-left frames.
    private static var primaryHeight: Double { Double(NSScreen.screens.first?.frame.height ?? 0) }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
