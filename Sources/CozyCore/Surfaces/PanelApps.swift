import Foundation

/// The apps the panel can stand beside.
public enum PanelApps {
    /// Call 10's: Terminal, Ghostty, iTerm2, Rex, Warp, kitty, WezTerm and Alacritty, by bundle id. Each was read from
    /// the app's own Info.plist (Terminal, Ghostty, iTerm2, Rex), its project's Info.plist or build script
    /// (Alacritty, WezTerm, kitty) or its documentation (Warp).
    public static let terminals = [
        "com.apple.Terminal", "com.mitchellh.ghostty", "com.googlecode.iterm2", "com.superlogical.rex",
        "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "com.github.wez.wezterm", "org.alacritty",
    ]

    /// The processes with a window a panel can stand beside, front to back, each once: an ordinary window (layer 0)
    /// of an app, never one of macOS's own window manager, whose Stage Manager overlays stand at layer 0 too.
    public static func processes(withWindows windows: [ListedWindow]) -> [Int32] {
        var seen = Set<Int32>()
        return windows.filter { $0.layer == 0 && $0.owner != PanelTarget.windowManager }.map(\.pid).filter { seen.insert($0).inserted }
    }

    /// The apps a panel can stand beside: known terminals first, each group by name, cozydev itself left out.
    public static func ordered(_ running: [(id: String, name: String)], own: String) -> [(id: String, name: String)] {
        let others = running.filter { $0.id != own }
        func byName(_ apps: [(id: String, name: String)]) -> [(id: String, name: String)] {
            apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        let known = Set(terminals)
        return byName(others.filter { known.contains($0.id) }) + byName(others.filter { !known.contains($0.id) })
    }
}
