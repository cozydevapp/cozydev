import CoreGraphics
import Testing
@testable import CozyCore

/// The apps the panel's menu offers to stand beside.
@Suite struct PanelAppsTests {
    @Test func knownTerminalsComeFirstAmongTheAppsWithAWindowAndCozydevIsNotOne() {
        let running = [(id: "com.apple.Safari", name: "Safari"), (id: "com.mitchellh.ghostty", name: "Ghostty"),
                       (id: "io.cozydev.cozydev", name: "cozydev"), (id: "com.apple.Terminal", name: "Terminal"),
                       (id: "com.apple.finder", name: "Finder")]
        #expect(PanelApps.ordered(running, own: "io.cozydev.cozydev").map(\.name) == ["Ghostty", "Terminal", "Finder", "Safari"])
    }

    @Test func theSystemsWindowManagerIsNeverOfferedAsAnAppToStandBeside() {
        let frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let windows = [
            ListedWindow(number: 1, pid: 400, owner: "WindowManager", layer: 0, frame: frame),
            ListedWindow(number: 2, pid: 7, owner: "Terminal", layer: 0, frame: frame),
            ListedWindow(number: 3, pid: 8, owner: "Ghostty", layer: 101, frame: frame),
            ListedWindow(number: 4, pid: 7, owner: "Terminal", layer: 0, frame: frame),
        ]
        #expect(PanelApps.processes(withWindows: windows) == [7])
    }
}
