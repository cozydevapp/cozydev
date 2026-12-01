import CozyCore
import Foundation

/// Something a terminal surface asks the app to do or tells it about. Ghostty
/// raises these as actions; `TerminalApp` translates each one in a single
/// switch and hands it to its delegate on the main queue.
public enum TerminalEvent: Equatable {
    case titleChanged(String), pwdChanged(String)
    case newTab, closeTab, gotoTab(TabTarget), moveTab(by: Int), newWindow, closeWindow, promptTabTitle
    case openURL(URL), mouseShape(MouseShape), notification(title: String, body: String)
    case progress(ProgressState?), searchStarted(String), searchTotal(Int?), searchSelected(Int?), searchEnded
    case closeRequested(processAlive: Bool), childExited(code: UInt32)
    /// The cells changed size, as when the font size changes.
    case cellSizeChanged
    /// An OSC 7501 report, and a shell prompt start (OSC 133 A), which says
    /// the program that reported has given the terminal back to the shell.
    case programStatus(ProgramStatusReport), promptStarted
}

/// What a new surface is for, which decides what it inherits from the
/// surface it was opened from: Ghostty's WINDOW and TAB contexts.
public enum SurfaceContext: Equatable {
    case window, tab
}

/// Which tab Ghostty's `goto_tab` wants. `index` is 1-based, as Ghostty's.
public enum TabTarget: Equatable {
    case previous, next, last, index(Int)
}

/// A progress report (OSC 9;4). Percentages run from 0 to 100; nil means the
/// program did not say.
public enum ProgressState: Equatable {
    case set(Int), indeterminate, error(Int?), paused(Int?)
}

/// The pointer shapes cozydev tells apart. Ghostty has many more; the rest are
/// `other`.
public enum MouseShape: Equatable {
    case text, pointer, arrow, other
}
