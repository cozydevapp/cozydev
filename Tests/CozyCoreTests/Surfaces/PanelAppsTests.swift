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
}
