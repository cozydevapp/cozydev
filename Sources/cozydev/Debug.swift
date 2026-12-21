import AppKit
import CozyCore
import SceneEngine

/// Hooks for looking at cozydev from scripts, read from the environment.
enum Debug {
    private static let environment = ProcessInfo.processInfo.environment

    // `COZYDEV_DEV=1` is the developer switch: the remote's socket, the reload
    // of `COZYDEV_THEME`'s doc and the developer view, with `COZYDEV_HUD=1`
    // showing that view from launch. `DeveloperTools` reads them.

    /// The scene's pinned clock, read from the environment once, when the app starts.
    static let pin = SceneClockPin(environment: environment)

    /// The wall clock's moment the pin was made, from which a pinned date runs at its lapse: the first time the
    /// developer's tools ask, at the app's launch.
    static let pinMade = Date()

    /// `COZYDEV_SCENE_LAPSE=<n>`, with `COZYDEV_DEV=1` and `COZYDEV_SCENE_DATE`, runs the pinned date on at n of the
    /// world's seconds a wall second, from `pinMade`: 4320 is a day in twenty seconds (R18). The developer's tools
    /// ask `pin` for each frame's day; without the switch or the date the lapse is not read.

    /// `COZYDEV_SCENE_DATE=<ISO 8601>` (`2026-12-13T07:30:00+01:00`) fixes
    /// the scene's clock at that moment, to look at a day or a night of the
    /// year. It supersedes `COZYDEV_SCENE_HOUR`, which then means today's
    /// date at that hour. Anything invalid leaves the scene on the clock.
    /// `COZYDEV_SCENE_HOUR=<hour>` alone fixes the clock at that hour of
    /// the day, 0 up to 24 with the minutes as a fraction, to look at the
    /// text by day (`13`) or at night (`23`) whatever the time is.
    /// The date is parsed once, when the app starts.
    static var pinnedDate: Date? {
        if let date = pin.date { return date }
        guard pin.hour != nil else { return nil }
        return pin.moment(now: Date(), calendar: .current)
    }

    /// `COZYDEV_SCENE_SIGNALS=<words>` gives every window's scene these
    /// signals, in `SceneSignals.parse`'s words (`asking`, `fish=6,grill`),
    /// timed from the moment they are first read, at launch. Until plan 4
    /// fills the signals from the hooks, this is how to look at the man's
    /// answers. Unknown words leave the signals empty, with one line on stderr.
    static let sceneSignals: SceneSignals? = {
        guard let text = environment["COZYDEV_SCENE_SIGNALS"], !text.isEmpty else { return nil }
        do {
            return try SceneSignals.parse(text, now: Date())
        } catch let error as SceneSignalsError {
            FileHandle.standardError.write(Data("cozydev: COZYDEV_SCENE_SIGNALS: no signal \"\(error.word)\"\n".utf8))
        } catch {
            FileHandle.standardError.write(Data("cozydev: COZYDEV_SCENE_SIGNALS: \(error)\n".utf8))
        }
        return nil
    }()

    /// `COZYDEV_WORLD=offline` makes the world feed send no request: the
    /// scene shows what is cached, or nothing, plus the overrides below.
    static var worldOffline: Bool {
        environment["COZYDEV_WORLD"] == "offline"
    }

    /// `COZYDEV_WEATHER=<code>,<°C>,<wind m/s>,<cloud cover %>` (`61,8,12,100`)
    /// is the weather in place of what is fetched; `COZYDEV_KP=<n>` is the Kp
    /// index in place of it. Anything unreadable is ignored. The weather is fresh
    /// at `pinnedDate` when one is set, so a pinned evening shows it.
    static var weatherOverride: Weather? {
        environment["COZYDEV_WEATHER"].flatMap(WorldFeedParsing.weatherOverride)
    }

    static var kpOverride: Double? {
        environment["COZYDEV_KP"].flatMap(Double.init)
    }

    /// `COZYDEV_SCENE_LOAD=<n>` adds a layer to the scene that runs n
    /// iterations of busy work per pixel every frame, to push the GPU guard
    /// down its steps (`LoadedScene`); 0 when unset.
    ///
    /// `COZYDEV_THEME=<path>` shows that scene file in place of Lighthouse from the
    /// bundle (`SceneFile`); one that does not read leaves plain ink and one
    /// line on stderr.
    static var sceneLoad: Int {
        environment["COZYDEV_SCENE_LOAD"].flatMap(Int.init) ?? 0
    }

    /// `COZYDEV_FLY_RATE=<n>` sets how many frames a second the fireflies'
    /// link asks for (`FireflyLayer.frameRate`), 1 up to 120, and
    /// `COZYDEV_FLY_ADDITIVE=0|1` whether their glows add up as light
    /// (`FireflyLayer.additive`), and `COZYDEV_ANSWER_RATE=<n>` how many
    /// frames a second the tab's answer animates at
    /// (`TabLightLayer.answerFrameRate`), 1 up to 120, and
    /// `COZYDEV_FAINT_STRENGTH=<0...1>` the strength the faint glow stands at
    /// on the tab (`LightTimeline.faintStrength`), and
    /// `COZYDEV_FAINT_GLOW=<0...1>` the strength of the still glow behind a
    /// faint tab in the scene (`FireflyLayer.faintGlow`), so all can be
    /// measured without a rebuild. They are set once, at launch; anything
    /// else leaves the defaults.
    static func applyFireflySwitches() {
        if let rate = environment["COZYDEV_FLY_RATE"].flatMap(Float.init), (1...120).contains(rate) {
            FireflyLayer.frameRate = rate
        }
        if let rate = environment["COZYDEV_ANSWER_RATE"].flatMap(Float.init), (1...120).contains(rate) {
            TabLightLayer.answerFrameRate = rate
        }
        if let strength = environment["COZYDEV_FAINT_STRENGTH"].flatMap(Double.init), (0...1).contains(strength) {
            LightTimeline.faintStrength = strength
        }
        if let glow = environment["COZYDEV_FAINT_GLOW"].flatMap(Double.init), (0...1).contains(glow) {
            FireflyLayer.faintGlow = glow
        }
        switch environment["COZYDEV_FLY_ADDITIVE"] {
        case "0": FireflyLayer.additive = false
        case "1": FireflyLayer.additive = true
        default: break
        }
    }

    /// `COZYDEV_FIRST_START=1` with `COZYDEV_DEV=1` lets a run with its own state (`COZYDEV_STATE_DIR`) put the
    /// first-start questions, which it otherwise leaves out; anything else leaves them out there.
    static var firstStart: Bool {
        environment["COZYDEV_FIRST_START"] == "1" && DeveloperSwitch.isOn(environment: environment)
    }

    /// `COZYDEV_THEME_FADE=0` turns a theme switch's dip to ink into a cut, so the switch can be looked at on one
    /// frame; anything else keeps the dip.
    static var themeFade: Bool {
        switch environment["COZYDEV_THEME_FADE"] {
        case "0": return false
        default: return true
        }
    }

    /// `COZYDEV_SCENE_STATS=<path>` has every window's scene append one JSON
    /// line a second to that file: frames, GPU time, present intervals,
    /// motion and the guard's level. `scripts/scenestats.py` sums it up.
    static var sceneStatsPath: String? {
        environment["COZYDEV_SCENE_STATS"].flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `COZYDEV_PASS_STATS=1` adds each timed pass's mean and count to the
    /// stats line, as the developer view's lines give them; without it, and
    /// without the developer view, the stats are written with no per-pass
    /// timer, so a cost run measures what it always has.
    static var passStats: Bool { environment["COZYDEV_PASS_STATS"] == "1" }

    /// `COZYDEV_AGENT_STATS=<path>` has the app write every tab's agent there
    /// on each change, as JSON keyed by the tab's place (`AgentStats`), for
    /// smoke and measurements.
    static var agentStatsPath: String? {
        environment["COZYDEV_AGENT_STATS"].flatMap { $0.isEmpty ? nil : $0 }
    }

    // `COZYDEV_CLAUDE_SETTINGS=<file>` points the hooks' install and
    // uninstall at that file in place of `~/.claude/settings.json`, so they
    // can be tried on a scratch copy. Without it, a run with
    // `COZYDEV_STATE_DIR` uses `<state>/claude-settings.json` and keeps the
    // offer's answer for that launch only, so smoke and dev runs never touch
    // the user's settings or defaults. The hooks written run the helper's
    // copy (`HelperCopy`), which `COZYDEV_STATE_DIR` also moves.
    // `HookInstaller` reads them, through `ClaudeSettingsFile.location`.

    /// `COZYDEV_RIM=<alpha>` fixes the glyph rim at that value in place of
    /// the one the scene's day gives, for measuring what the rim costs
    /// (`COZYDEV_RIM=0` turns it off).
    static var rimAlpha: Double? {
        environment["COZYDEV_RIM"].flatMap(Double.init)
    }

    /// `COZYDEV_STATE_DIR=<folder>` keeps `session.json` there in place of
    /// `~/Library/Application Support/cozydev`, for tests and measurements
    /// that write their own session. Scripts never write over the real
    /// session (`SessionPolicy` has the rules): a launch with `--command=`
    /// never saves, and restores only from `COZYDEV_STATE_DIR`; a launch
    /// with `COZYDEV_SHOT` restores but never saves.
    ///
    /// `COZYDEV_OPEN_TABS=<n>` gives the window n tabs at launch, the last
    /// one selected, to look at the tab bar in shots. It takes the place of
    /// the saved session: such a launch neither restores nor saves, with or
    /// without `COZYDEV_STATE_DIR`. With `COZYDEV_RENAME_TAB=1` the selected
    /// tab's name field is open as well.
    static func openTabs(in controller: TerminalWindowController) {
        let count = environment["COZYDEV_OPEN_TABS"].flatMap(Int.init) ?? 1
        for _ in 1..<max(count, 1) { controller.newTab() }
        if environment["COZYDEV_RENAME_TAB"] == "1", let id = controller.strip.selectedID {
            DispatchQueue.main.async { controller.renameTab(id) }
        }
    }

    /// `COZYDEV_FAKE_WAIT=<n>:<asking|done>:<seconds>` selects the first tab
    /// at launch and, that many seconds later, has the nth tab, counted from 1
    /// as ⌘1 counts, report a question (`blocked` with kind `question`) or a
    /// finish, as an agent called `fake-wait` would over OSC 7501. Several
    /// waits go comma-separated, for example `2:asking:3,3:asking:3,4:done:3`.
    /// The seconds count from the same moment as `COZYDEV_SHOT_AFTER`, so
    /// shots of the event that follows land at known times. Anything
    /// unreadable says so on stderr, and then none of the waits start.
    static func scheduleFakeWait(in controller: TerminalWindowController, agents: AgentStore) {
        guard let text = environment["COZYDEV_FAKE_WAIT"], !text.isEmpty else { return }
        let reports: [String: ProgramStatusReport] = [
            "asking": ProgramStatusReport(state: .blocked, kind: .question, app: "fake-wait"),
            "done": ProgramStatusReport(state: .done, app: "fake-wait"),
        ]
        var waits: [(id: Tab.ID, report: ProgramStatusReport, after: Double)] = []
        for item in text.split(separator: ",") {
            let parts = item.split(separator: ":").map(String.init)
            guard parts.count == 3, let n = Int(parts[0]), controller.strip.tabs.indices.contains(n - 1),
                  let report = reports[parts[1]], let after = Double(parts[2]), after >= 0
            else {
                FileHandle.standardError.write(Data("cozydev: COZYDEV_FAKE_WAIT: cannot read \"\(text)\"\n".utf8))
                return
            }
            waits.append((controller.strip.tabs[n - 1].id, report, after))
        }
        controller.goToTab(.index(1))
        for wait in waits {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait.after) {
                agents.report(wait.report, tab: wait.id)
            }
        }
    }

    /// For shots of things that otherwise need a key or a click:
    /// - `COZYDEV_OPEN_URL=<url>` handles the URL as a ⌘-clicked link from
    ///   the selected tab, after 1 s;
    /// - `COZYDEV_SEARCH=<text>` runs Edit > Find… after 1 s, puts the text
    ///   in the bar that Ghostty's answer opens, as if typed, and goes to the
    ///   next match, as Return does;
    /// - `COZYDEV_MENU=<selector>,…` sends each action after 2 s as a menu
    ///   item does, with no target, down the key window's responder chain
    ///   (for example `increaseFontSize:` or `selectAll:`), and says on
    ///   stderr when nothing took it.
    static func scheduleActions(in controller: TerminalWindowController) {
        let main = DispatchQueue.main
        if let link = environment["COZYDEV_OPEN_URL"].flatMap(URL.init(string:)) {
            main.asyncAfter(deadline: .now() + 1) { controller.openLink(link) }
        }
        if let needle = environment["COZYDEV_SEARCH"] {
            main.asyncAfter(deadline: .now() + 1) {
                guard let id = controller.strip.selectedID else { return }
                controller.findInTerminal(nil)
                main.asyncAfter(deadline: .now() + 0.3) { controller.searchBars[id]?.setNeedle(needle) }
                main.asyncAfter(deadline: .now() + 0.8) { controller.searchBars[id]?.nextMatch() }
            }
        }
        if let actions = environment["COZYDEV_MENU"]?.split(separator: ",") {
            main.asyncAfter(deadline: .now() + 2) {
                for action in actions where !NSApp.sendAction(Selector(String(action)), to: nil, from: nil) {
                    FileHandle.standardError.write(Data("cozydev: nothing took \(action)\n".utf8))
                }
            }
        }
    }

    /// `COZYDEV_SHOT=<path>` with `COZYDEV_SHOT_AFTER=<seconds>` (2 when
    /// unset) captures the window in front to a PNG after that long and
    /// quits, having never saved the session: 0 when the shot was taken, 3
    /// when it failed. A sheet on the window, which macOS captures as a
    /// window of its own, goes to `<path>.sheet.png`.
    static func scheduleShot(of window: NSWindow) {
        guard let path = environment["COZYDEV_SHOT"], !path.isEmpty else { return }
        let after = environment["COZYDEV_SHOT_AFTER"].flatMap(Double.init) ?? 2
        Timer.scheduledTimer(withTimeInterval: after, repeats: false) { _ in
            var ok = capture(window, to: path)
            if let sheet = window.attachedSheet {
                ok = capture(sheet, to: path + ".sheet.png") && ok
            }
            exit(ok ? 0 : 3)
        }
    }

    private static func capture(_ window: NSWindow, to path: String) -> Bool {
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
        do {
            try capture.run()
            capture.waitUntilExit()
            return capture.terminationStatus == 0
        } catch {
            FileHandle.standardError.write(Data("cozydev: screencapture failed: \(error)\n".utf8))
            return false
        }
    }
}
