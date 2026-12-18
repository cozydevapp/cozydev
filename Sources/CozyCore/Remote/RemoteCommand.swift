import Foundation

/// A line `RemoteCommand.parse` did not take, with what it would have taken.
public struct RemoteCommandError: Error, Equatable, CustomStringConvertible {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// What the remote's `surface` chooses: no place outside the terminal, a window in one of its ready places, a
/// panel beside another app's window, that app's window and the scene side by side and the window put back, or the
/// desktop background.
public enum SurfaceWord: Equatable, Sendable {
    case off
    case window(SurfaceChoice.Spot)
    case panel(PanelAim)
    case sideBySide(PanelAim)
    case putBack
    /// The desktop background on every screen (nil), or on one counted from 1 as `NSScreen.screens` lists them.
    case background(screen: Int?)
}

/// Which of the app's views a word is for: the one numbered so (as `state` numbers its windows), or the one that
/// stands as that kind of surface (`SurfaceKind`'s words: terminal, window, panel, background).
public enum ViewPick: Equatable, Sendable {
    case number(Int)
    case kind(SurfaceKind)

    /// `3` or `panel`; nil for any other word.
    public static func parse(_ word: String) -> ViewPick? {
        if let kind = SurfaceKind(rawValue: word) { return .kind(kind) }
        if let number = Int(word), number > 0 { return .number(number) }
        return nil
    }

    /// The word `parse` reads back.
    public var word: String {
        switch self {
        case .number(let number): return String(number)
        case .kind(let kind): return kind.rawValue
        }
    }
}

/// The app a panel stands beside: by its bundle id, or, through the remote alone, another running cozydev by its
/// process, since every cozydev shares one bundle id.
public enum PanelAim: Equatable, Sendable {
    case app(String)
    case process(Int32)
}

/// When `at` puts the scene's clock.
public enum RemoteTime: Equatable, Sendable {
    /// A whole date: `2026-12-13T07:30`, with seconds, or ISO 8601 with its zone (`2026-12-13T07:30:00+01:00`).
    case date(Date)
    /// A time of day on the day the scene shows: `07:30` or `07:30:15`, seconds after midnight.
    case timeOfDay(TimeInterval)
}

/// What `limit` says: a session rests against the usage limit and it lets go that many minutes from now, or at a
/// time nobody knows; or no session rests against it.
public enum RemoteLimit: Equatable, Sendable {
    case resetIn(minutes: Double)
    case unknown
    case off
}

/// One line sent to the app's remote (`cozydev-theme remote <command>`), as the words of the command.
public enum RemoteCommand: Equatable, Sendable {
    case at(RemoteTime)
    case now
    case speed(Double)
    case pause
    case play
    case step
    /// `ago`: the seconds the wait is staged as already old; 0 for a wait that begins now. `failed`: the wait is a
    /// turn that failed, which is done too.
    case signal(SceneSignals.Waiting, urgent: Bool, ago: TimeInterval = 0, failed: Bool = false)
    /// A session rests against the usage limit from now, its reset that many minutes ahead or not known, or none does.
    case limit(RemoteLimit)
    /// A count a glyph theme reads pinned by its name (one of `SceneSignals.pinnedCounts`), or nil for
    /// `count <name> off`: the count the signals give again.
    case count(String, Int?)
    /// A swarm of fireflies leaves his cap for the tab whose middle is `x` points from the window's left edge, as a
    /// tab that finished or asks does in the app: the light is `.asking`, `.urgent` or `.done`.
    case swarm(x: Double, light: AlarmLight)
    /// The swarm is over.
    case swarmOff
    case fish(Int)
    /// The commits the day's garden shows, 0...24.
    case commits(Int)
    /// The minutes the agent has worked without a break, or nil for `work off`: not at work.
    case work(Double?)
    /// A key or a click in cozydev, now.
    case typed
    /// He is asked to welcome you, now.
    case welcome
    /// He is asked to yawn, now, whatever the hour.
    case yawn
    /// His ten minutes between two conjurings are forgotten, now.
    case conjure
    /// The subagents of the selected tab, 0...7.
    case agents(Int)
    /// A compaction begins now (`compact on`), or ends now (`compact off`).
    case compact(Bool)
    case tool(ToolKind)
    case weather(code: Int, wind: Double?, cloudiness: Double?, kp: Double?)
    /// A kind to force, or nil for `event off`: no event at all. With `slot`, the forced event is in that slot instead
    /// of the one its forcings count, so a recipe can stage a given round of the scripts that take turns on a schedule.
    case event(String?, slot: Int? = nil)
    /// A kind forced once: it shows from now for its length, and then no event at all, as after `event off`, until
    /// `reset` or another `event`.
    case eventOnce(String)
    case motion(SceneMotion)
    /// A level to hold the guard at, or nil for `auto`: the guard's own judgement.
    case guardLevel(GPUGuard.Level?)
    /// The most frames a second the scene's link asks for, 1...24, or nil for `rate auto`: its layers' own cadences.
    case rate(Int?)
    case hud(Bool)
    case reset
    case status
    /// The scene's seconds and the forced events begin again from nothing.
    case restart
    /// The place the sun and sky are seen from, or nil for `place off`: the feed's own.
    case place(Place?)
    /// A line of text over the scene, or nil for `caption off`.
    case caption(String?)
    /// The scene's state, as the app answers it.
    case state
    /// The app keeps the next frames a view shows, 1...`CapturedFrame.most`, with a row of data each, in a folder of
    /// its state folder: the view `view` picks, or the one with the lowest number when nil.
    case frames(Int, view: ViewPick?)
    /// The app comes to the front with its window.
    case front
    /// The window's scene made `width` × `height` points, from the window's own minimum to `largestSide` a side: the
    /// window `window` names, or the one with the lowest number.
    case size(width: Int, height: Int, window: Int?)
    /// The window shifted `dx` points right and `dy` down, its size kept, as a drag by its title bar moves it: the
    /// window `window` names, or the one with the lowest number.
    case move(dx: Int, dy: Int, window: Int?)
    /// A word that changes nothing in the scene, named so a recipe's expectation can count from its step (`after`).
    case mark(String)
    /// A number a glyph theme asks pinned by its name (one of `SceneSignals.pinned`), or nil for `number <name> off`:
    /// the number the signals and the world give again.
    case number(String, Double?)
    /// An event fired by its name now (`fire meteor`, `fire newDay`, or a theme's own), as `on=<event>` fires it.
    case fire(String)
    /// The catalogue theme with this id shown in every window, as the menu's Themes shows it.
    case theme(String)
    /// The file at this absolute path taken into the user's themes folder with no question, and shown: a staging's
    /// way to an own theme, with the developer switch only.
    case themeAdd(String)
    /// The work folder set up and a tab opened there that starts the theme studio, as the menu's Make Your Own
    /// Theme… does; with the developer switch only, so a test never makes the person's own folder.
    case themeMake
    /// The same work folder and a tab whose first message goes to the skill's way of sharing a theme, as the menu's
    /// Share Your Theme… does; with the developer switch only.
    case themeShare
    /// One line of Ghostty's config, `key = value`, put after the launch's defaults and given to every open
    /// terminal at once; with the developer switch only, to try what a reload does to text already on screen.
    case config(key: String, value: String)
    /// One of the settings window's choices written through the app's store, as the window's controls write it, so an
    /// open window follows at once; with the developer switch only, since a run with its own state hears no
    /// `defaults write` from outside.
    case setting(key: String, value: String)
    /// The settings window shown on that pane, as cozydev > Settings… shows it; with the developer switch only.
    case settings(SettingsPane)
    /// The tab row's update mark lit as if a version waited (`.none` for `update off`); with the developer switch
    /// only, so the mark can be seen without a feed.
    case update(UpdateMark)
    /// One of the app's alerts, by its name in `dialogs`, put up over the front window and doing nothing else; with
    /// the developer switch only, so each can be seen without the state that leads to it.
    case dialog(String)
    /// The mounted disk images gathered and judged as a counting start from Applications would, with nothing asked
    /// and nothing written: how the search is seen and timed from a build that does not stand there; with the
    /// developer switch only.
    case diskLook
    /// The scene's place outside the terminal chosen as the menu chooses it, or none; with the developer switch only.
    case surface(SurfaceWord)
    /// The terminal window in front closed as its close button closes it; with the developer switch only.
    case close
    /// The terminal window in front closed without asking, its programs ended: a measured case's app with no terminal
    /// window, whose tab still runs the player (`close` would leave the window under its question).
    case closeNow

    /// The alerts `dialog` can put up.
    public static let dialogs = [
        "move-menu",      // Check for Updates… on a disk: move first?
        "move-replace",   // an older cozydev lies in Applications
        "move-running",   // a program runs in a tab, and the move would end it
        "move-open",      // the cozydev in Applications is already open
        "move-failed",    // the alert a move that cannot be made, or failed, ends with
        "disk-trash",     // the first start from Applications: eject the disk and trash its file?
        "disk-eject",     // the same where the file is not trashed: eject the disk?
        "disk-busy",      // the disk was in use, so it was left
        "disk-not-trashed", // the disk was ejected, but its file could not be trashed
        "disk-home",      // the eject question after a move to the Applications folder in the home folder
    ]

    /// The keys `setting` takes: the settings window's own, which keep their names, side by side's switch and the
    /// background's rest when covered.
    public static let settingKeys = [
        "motion", "saving", "tabLook", "tabRowGlass", "textColumns", "sceneGap", "agentNotifications",
        "latitude", "longitude", "place", "city", "claudeHooksOffer", "contextMeterOffer", SceneSourceSetting.key,
        "sideBySide", "backgroundRests",
    ] + LookValues.colorKeys + LookValues.tuneKeys + [LookValues.partKey]

    /// The value as the key's control stores it: text for the keys that hold text, a number for those that hold
    /// numbers, else a boolean for yes/no/true/false/1/0, else the text.
    public static func settingValue(key: String, _ raw: String) -> Any {
        if ["motion", "saving", "tabLook", "place", "city", LookValues.partKey, SceneSourceSetting.key].contains(key)
            || LookValues.colorKeys.contains(key) { return raw }
        if ["textColumns", "sceneGap", "latitude", "longitude"].contains(key) || LookValues.tuneKeys.contains(key) { return Double(raw).map { $0 as Any } ?? raw }
        switch raw.lowercased() {
        case "1", "true", "yes", "on": return true
        case "0", "false", "no", "off": return false
        default: return raw
        }
    }

    /// The smallest scene a window takes, its content's minimum (`TerminalWindowController`), and the largest side.
    public static let smallestSize = (width: 360, height: 200)
    public static let largestSide = 4096

    /// Whether a recipe may hold the word: not those that only make sense by hand or ask the app a question.
    public var isForRecipes: Bool {
        switch self {
        case .pause, .play, .step, .hud, .guardLevel, .rate, .reset, .status, .state, .restart, .caption, .frames, .front, .size,
             .theme, .themeAdd, .themeMake, .themeShare, .config, .setting, .settings, .update, .dialog, .diskLook,
             .surface, .close, .closeNow:
            return false
        default: return true
        }
    }

    /// The fastest day: one a second.
    public static let fastest = 86400.0
    /// The oldest a wait is staged as, seconds.
    public static let oldestWait = 3600.0

    public static let usage = """
        at <2026-12-13T07:30 | 2026-12-13T07:30:00+01:00 | 07:30>   the scene's clock at that moment
        now                                   the scene's clock back at the world's now
        speed <x>                             the day x times as fast as real time, from now (1800: a day in 48 s)
        pause | play | step                   hold the scene still, let it run, or move it one tick (1/24 s)
        signal asking|urgent|done|failed|off  the agent's question, its alarm after 120 s, done, a turn that failed (done too), or nothing
        signal asking|done|failed <seconds>   the same, begun that long ago (0 to \(Int(oldestWait)))
        limit <minutes>|unknown|off           a session rests against the usage limit from now, its reset that far ahead (0 to \(Int(SceneSignals.longestReset))) or not known; or none does
        count <name> <n>|off                  pin a count a glyph theme reads (\(SceneSignals.pinnedCounts.keys.sorted().joined(separator: ", "))), or give it back
        swarm <x> asking|urgent|done          a swarm leaves his cap for the tab whose middle is x points from the window's left edge, as a tab's does when it waits
        swarm off                             no swarm
        fish <0-10>                           the fish on the line, caught now
        commits <0-24>                        the commits in the day's garden; a count that rose waits for him, or sprouts now where he cannot go
        work <minutes>|off                    the agent has worked that long without a break (3: tea now), or not at all
        typed                                 a key in cozydev now: after midnight he yawns while you type
        welcome                               he waves you welcome, as at the day's first window or your return
        yawn                                  he yawns now, whatever the hour
        conjure                               he may conjure again at once: the next commits that rise wait for him
        agents <0-7>                          the selected tab's subagents: small klumps leave his cap, or come home
        compact on|off                        a compaction begins now, or ends now: he grills, or packs
        tool none|command|edit|read|web|other the tool the agent is in
        weather <code> [wind] [cloudiness] [kp]   a WMO code, m/s, percent and the Kp index
        event <kind>|off                      force an event (kite, balloon, plane, comet, rainbow, ...) or none at all
        event <kind> once                     force it once, then no event at all, as after event off, until reset or event
        event <kind> <slot>                   force it in that slot (0 or more), so the scripts that take turns on its schedule play that round
        number <name> <value>|off             pin a number a glyph theme asks (\(SceneSignals.pinned.sorted().joined(separator: ", "))), or give it back
        fire <event>                          fire an event now: meteor, newDay, interrupted, stepDone, resumed or a theme's own (letters, digits, - and _, at most 64)
        mark <name>                           nothing changes: a named step a recipe's after can count from (letters, digits, - and _, at most 32)
        motion full|light|still               the motion every window applies, in place of the policy's
        guard 1pt|2pt|auto                    hold the guard at a grid, or give it back its judgement
        rate <1-24>|auto                      the most frames a second the scene asks for, or its layers' own cadences
        hud on|off                            the developer view over every window's scene
        reset                                 every override off: the world, the clock and the signals as they come
        status                                the overrides, the guard's level and the scene, on one line
        restart                               the scene's seconds begin at 0 and the forced events are forgotten
        place <latitude>,<longitude>|off      the place the sun and sky are seen from, or the feed's own
        caption <text>|off                    a line of text over the scene (200 characters), or none
        state                                 the scene's state as the app answers it
        frames <1-\(CapturedFrame.most)> [<view>]               the next n frames the lowest-numbered view shows, or the view named by its number or kind (terminal, window, panel, background), kept with a row each in the app's state folder
        front                                 the app comes to the front with its window
        size <w>x<h> [<window>]               the window's scene that many points (\(smallestSize.width)x\(smallestSize.height) to \(largestSide) a side); the lowest-numbered window unless named
        move <dx>,<dy> [<window>]             the window shifted that many points right and down, its size kept, as a title-bar drag moves it; the lowest-numbered window unless named
        theme <id>                            every window shows the bundled theme with that id (lighthouse, deepwood, ...), as the menu's Themes does
        theme add <absolute path>             the file taken into the themes folder with no question, and shown
        theme make                            the work folder set up and a tab opened there that starts the studio, as the menu's Make Your Own Theme… does
        theme share                           the same, and the tab's first message goes to the skill's way of sharing a theme, as the menu's Share Your Theme… does
        setting <key> <value>                 one of the settings window's choices, written as its control writes it (motion still, tabLook clear, textColumns 80)
        settings <pane>                       the settings window shown on that pane (scene, text, look, tabs, claude), as cozydev › Settings… shows it, and its window number
        update off|move|available <v>|ready <v>   the tab row's update mark: none, move to Applications, a version waits, or it installs at quit
        dialog <name>                         one of the app's alerts over the front window, and nothing else (\(dialogs.joined(separator: ", ")))
        disk look                             the mounted disk images judged as a first start from Applications would judge them, with nothing asked: how many, how many are cozydev's, and the time
        surface off|window <corner|left|right|full>|panel <bundle id>|panel pid:<n>   the scene's place outside the terminal: none, a window of its own in a corner, a half or the full screen, or a panel beside an app's window (another cozydev of this build by its process)
        surface side <bundle id>|side pid:<n>|back   that app's window laid on the left half of its screen through the Accessibility API and the panel beside it, or the window put back; with the switch on (setting sideBySide true) and the permission already given, which the remote never asks for
        surface background all|<n>            the scene as the desktop background on every screen, or on one counted from 1 as macOS lists them; it rests while windows cover its screen unless setting backgroundRests is false
        close                                 the terminal window in front closed, as its close button closes it
        close now                             the terminal window in front closed without asking, its programs ended
        config <key>=<value>                  the terminal's config again with that line after its defaults, given to every open tab (font-size=16, palette=1=#ff00ff)
        """

    /// A panel's app, or side by side's: `pid:<n>` names a process, a whole number over 0; any other word is a
    /// bundle id. `said` is the word it came after.
    static func panelAim(_ word: String, after said: String) throws -> PanelAim {
        guard word.hasPrefix("pid:") else { return .app(word) }
        guard let pid = Int32(word.dropFirst(4)), pid > 0 else {
            throw RemoteCommandError("surface: \(said) \(Printable.name(word)) is no process: pid: takes a whole number over 0")
        }
        return .process(pid)
    }

    /// The command in `line`, its words split by spaces. `calendar` reads the local dates and times.
    public static func parse(_ line: String, calendar: Calendar = .current) throws -> RemoteCommand {
        let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let name = words.first else { throw RemoteCommandError("no command") }
        let rest = Array(words.dropFirst())

        func none() throws {
            guard rest.isEmpty else { throw RemoteCommandError("\(name) takes nothing after it") }
        }
        func one(_ what: String) throws -> String {
            guard rest.count == 1 else { throw RemoteCommandError("\(name) takes \(what)") }
            return rest[0]
        }

        switch name {
        case "at":
            let text = try one("a date and time like 2026-12-13T07:30, or a time like 07:30")
            guard let time = time(text, calendar: calendar) else {
                throw RemoteCommandError("at: \(text) is not a date and time like 2026-12-13T07:30, or a time like 07:30")
            }
            return .at(time)
        case "now": try none(); return .now
        case "speed":
            let text = try one("a number above 0, at most \(Int(fastest))")
            guard let x = Double(text), x.isFinite, x > 0, x <= fastest else {
                throw RemoteCommandError("speed: \(text) is not a number above 0, at most \(Int(fastest))")
            }
            return .speed(x)
        case "pause": try none(); return .pause
        case "play": try none(); return .play
        case "step": try none(); return .step
        case "signal":
            let kinds = "asking, urgent, done, failed or off"
            guard let word = rest.first, rest.count <= 2 else { throw RemoteCommandError("signal takes \(kinds)") }
            if rest.count == 2 {
                guard ["asking", "done", "failed"].contains(word) else {
                    throw RemoteCommandError("signal: \(word) takes no seconds; only asking, done and failed do")
                }
                let range = "a number of seconds from 0 to \(Int(oldestWait))"
                guard let ago = Double(rest[1]), ago.isFinite, (0...oldestWait).contains(ago) else {
                    throw RemoteCommandError("signal \(word): \(rest[1]) is not \(range)")
                }
                return .signal(word == "asking" ? .asking : .done, urgent: false, ago: ago, failed: word == "failed")
            }
            switch word {
            case "asking": return .signal(.asking, urgent: false)
            case "urgent": return .signal(.asking, urgent: true)
            case "done": return .signal(.done, urgent: false)
            case "failed": return .signal(.done, urgent: false, failed: true)
            case "off": return .signal(.none, urgent: false)
            case let other: throw RemoteCommandError("signal: \(other) is not \(kinds)")
            }
        case "swarm":
            let what = "<x> asking, urgent or done, or off"
            if rest == ["off"] { return .swarmOff }
            guard rest.count == 2 else { throw RemoteCommandError("swarm takes \(what)") }
            guard let x = Double(rest[0]), x.isFinite else {
                throw RemoteCommandError("swarm: \(rest[0]) is not a number of points from the window's left edge")
            }
            switch rest[1] {
            case "asking": return .swarm(x: x, light: .asking)
            case "urgent": return .swarm(x: x, light: .urgent)
            case "done": return .swarm(x: x, light: .done)
            case let other: throw RemoteCommandError("swarm: \(other) is not asking, urgent or done")
            }
        case "fish":
            let text = try one("a number from 0 to 10")
            guard let n = Int(text), (0...10).contains(n) else {
                throw RemoteCommandError("fish: \(text) is not a number from 0 to 10")
            }
            return .fish(n)
        case "commits":
            let text = try one("a number from 0 to \(GardenState.full)")
            guard let n = Int(text), (0...GardenState.full).contains(n) else {
                throw RemoteCommandError("commits: \(text) is not a number from 0 to \(GardenState.full)")
            }
            return .commits(n)
        case "work":
            let what = "a number of minutes from 0 to \(Int(SceneSignals.longestWork)), or off"
            let text = try one(what)
            if text == "off" { return .work(nil) }
            guard let minutes = SceneSignals.workMinutes(text) else {
                throw RemoteCommandError("work: \(text) is not \(what)")
            }
            return .work(minutes)
        case "typed": try none(); return .typed
        case "welcome": try none(); return .welcome
        case "yawn": try none(); return .yawn
        case "conjure": try none(); return .conjure
        case "agents":
            let text = try one("a number from 0 to 7")
            guard let n = Int(text), (0...7).contains(n) else {
                throw RemoteCommandError("agents: \(text) is not a number from 0 to 7")
            }
            return .agents(n)
        case "compact":
            switch try one("on or off") {
            case "on": return .compact(true)
            case "off": return .compact(false)
            case let other: throw RemoteCommandError("compact: \(other) is not on or off")
            }
        case "tool":
            let kinds = ToolKind.allCases.map(\.rawValue).joined(separator: ", ")
            let text = try one(kinds)
            guard let kind = ToolKind(rawValue: text) else { throw RemoteCommandError("tool: \(text) is not \(kinds)") }
            return .tool(kind)
        case "weather":
            guard (1...4).contains(rest.count) else {
                throw RemoteCommandError("weather takes <code> [wind] [cloudiness] [kp]")
            }
            guard let code = Int(rest[0]), (0..<1000).contains(code) else {
                throw RemoteCommandError("weather: \(rest[0]) is not a WMO code from 0 to 999")
            }
            func value(_ i: Int, _ what: String, _ range: ClosedRange<Double>) throws -> Double? {
                guard rest.indices.contains(i) else { return nil }
                guard let v = Double(rest[i]), v.isFinite, range.contains(v) else {
                    throw RemoteCommandError(
                        "weather: the \(what) \(rest[i]) is not from \(Int(range.lowerBound)) to \(Int(range.upperBound))")
                }
                return v
            }
            return .weather(
                code: code, wind: try value(1, "wind (m/s)", 0...60), cloudiness: try value(2, "cloudiness (%)", 0...100),
                kp: try value(3, "Kp", 0...9))
        case "event":
            let what = "a kind like kite, or off; a kind may be followed by once, or by a slot (0 or more)"
            guard rest.count == 1 || rest.count == 2 else { throw RemoteCommandError("event takes \(what)") }
            let text = rest[0]
            let once = rest.count == 2 && rest[1] == "once"
            var slot: Int?
            if rest.count == 2, !once {
                guard rest[1].allSatisfy(\.isASCII), let n = Int(rest[1]), n >= 0 else {
                    throw RemoteCommandError("event: \(rest[1]) is neither once nor a slot (0 or more)")
                }
                slot = n
            }
            if text == "off" {
                guard rest.count == 1 else { throw RemoteCommandError("event: off is no kind to force once or in a slot") }
                return .event(nil)
            }
            let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            guard (1...64).contains(text.count), text.allSatisfy(allowed.contains) else {
                throw RemoteCommandError(
                    "event: \(text) is not a kind like kite or balloon (letters, digits, - and _, at most 64), or off")
            }
            return once ? .eventOnce(text) : .event(text, slot: slot)
        case "mark":
            let what = "a name of 1 to 32 letters, digits, - and _"
            guard rest.count == 1 else { throw RemoteCommandError("mark takes \(what)") }
            let text = rest[0]
            let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            guard (1...32).contains(text.count), text.allSatisfy(allowed.contains) else {
                throw RemoteCommandError("mark: \(text) is not \(what)")
            }
            return .mark(text)
        case "number":
            let names = SceneSignals.pinned.sorted().joined(separator: ", ")
            let what = "<name> <value> or <name> off, a name of \(names)"
            guard rest.count == 2 else { throw RemoteCommandError("number takes \(what)") }
            // Only the numbers the studio may pin: any other name is refused alike, a count's or one nobody knows.
            guard SceneSignals.pinned.contains(rest[0]) else {
                throw RemoteCommandError("number: \(Printable.name(rest[0])) is not a number to pin: \(names)")
            }
            if rest[1] == "off" { return .number(rest[0], nil) }
            guard let value = Double(rest[1]), value.isFinite else {
                throw RemoteCommandError("number \(rest[0]): \(Printable.name(rest[1])) is neither a number nor off")
            }
            return .number(rest[0], value)
        case "limit":
            let what = "a number of minutes to the reset from 0 to \(Int(SceneSignals.longestReset)), unknown or off"
            let text = try one(what)
            switch text {
            case "unknown": return .limit(.unknown)
            case "off": return .limit(.off)
            default:
                guard let minutes = Double(text), minutes.isFinite, (0...SceneSignals.longestReset).contains(minutes) else {
                    throw RemoteCommandError("limit: \(Printable.name(text)) is not \(what)")
                }
                return .limit(.resetIn(minutes: minutes))
            }
        case "count":
            let counts = SceneSignals.pinnedCounts.keys.sorted().map { name in
                "\(name) \(SceneSignals.pinnedCounts[name]!.lowerBound)-\(SceneSignals.pinnedCounts[name]!.upperBound)"
            }.joined(separator: ", ")
            let what = "<name> <n> or <name> off, a count of \(counts)"
            guard rest.count == 2 else { throw RemoteCommandError("count takes \(what)") }
            // Only the counts the studio may pin: any other name is refused alike, one with a word of its own or one
            // nobody knows.
            guard let range = SceneSignals.pinnedCounts[rest[0]] else {
                throw RemoteCommandError("count: \(Printable.name(rest[0])) is not a count to pin: \(counts)")
            }
            if rest[1] == "off" { return .count(rest[0], nil) }
            guard let n = Int(rest[1]), range.contains(n) else {
                throw RemoteCommandError(
                    "count \(rest[0]): \(Printable.name(rest[1])) is neither a whole number from \(range.lowerBound) to "
                        + "\(range.upperBound) nor off; the counts: \(counts)")
            }
            return .count(rest[0], n)
        case "fire":
            let what = "an event's name: meteor, newDay or a theme's own (letters, digits, - and _, at most 64)"
            guard rest.count == 1 else { throw RemoteCommandError("fire takes \(what)") }
            let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
            guard (1...64).contains(rest[0].count), rest[0].allSatisfy(allowed.contains) else {
                throw RemoteCommandError("fire: \(Printable.name(rest[0])) is not \(what)")
            }
            return .fire(rest[0])
        case "front": try none(); return .front
        case "size":
            let small = smallestSize, large = largestSide
            let what = "<width>x<height> in points, from \(small.width)x\(small.height) to \(large) a side"
            guard (1...2).contains(rest.count) else { throw RemoteCommandError("size takes \(what), and a window's number") }
            let sides = rest[0].split(separator: "x", omittingEmptySubsequences: false).map { Int($0) }
            guard sides.count == 2, let width = sides[0], let height = sides[1],
                (small.width...large).contains(width), (small.height...large).contains(height)
            else {
                throw RemoteCommandError("size: \(rest[0]) is not \(what)")
            }
            var window: Int?
            if rest.count == 2 {
                guard let n = Int(rest[1]), n >= 1 else {
                    throw RemoteCommandError("size: \(rest[1]) is not a window's number, 1 or more")
                }
                window = n
            }
            return .size(width: width, height: height, window: window)
        case "move":
            let reach = largestSide
            let what = "<dx>,<dy> in points, right and down, from -\(reach) to \(reach) and not both 0"
            guard (1...2).contains(rest.count) else { throw RemoteCommandError("move takes \(what), and a window's number") }
            let shift = rest[0].split(separator: ",", omittingEmptySubsequences: false).map { Int($0) }
            guard shift.count == 2, let dx = shift[0], let dy = shift[1], (-reach...reach).contains(dx),
                (-reach...reach).contains(dy), dx != 0 || dy != 0
            else {
                throw RemoteCommandError("move: \(rest[0]) is not \(what)")
            }
            var window: Int?
            if rest.count == 2 {
                guard let n = Int(rest[1]), n >= 1 else {
                    throw RemoteCommandError("move: \(rest[1]) is not a window's number, 1 or more")
                }
                window = n
            }
            return .move(dx: dx, dy: dy, window: window)
        case "theme" where rest.count > 1 && rest[0] == "add":
            // The rest of the line after `add` is the path, so it may hold spaces.
            let afterName = line.drop(while: \.isWhitespace).dropFirst(name.count)
            let path = afterName.drop(while: \.isWhitespace).dropFirst("add".count)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard path.hasPrefix("/") else {
                throw RemoteCommandError("theme add: \(Printable.name(path)) is not an absolute path")
            }
            return .themeAdd(path)
        case "theme" where rest.first == "make":
            guard rest.count == 1 else { throw RemoteCommandError("theme make takes nothing after it") }
            return .themeMake
        case "theme" where rest.first == "share":
            guard rest.count == 1 else { throw RemoteCommandError("theme share takes nothing after it") }
            return .themeShare
        case "theme":
            let what = "a theme's id: 1 to \(ThemeCatalog.idLimit) of a-z, 0-9 and -"
            let text = try one(what)
            guard ThemeCatalog.isID(text) else { throw RemoteCommandError("theme: \(Printable.name(text)) is not \(what)") }
            return .theme(text)
        case "restart": try none(); return .restart
        case "state": try none(); return .state
        case "frames":
            let what = "a number from 1 to \(CapturedFrame.most), and a view's number or kind (terminal, window, panel, background)"
            guard (1...2).contains(rest.count) else { throw RemoteCommandError("frames takes \(what)") }
            guard let n = Int(rest[0]), (1...CapturedFrame.most).contains(n) else {
                throw RemoteCommandError("frames: \(rest[0]) is not a number from 1 to \(CapturedFrame.most)")
            }
            guard rest.count == 2 else { return .frames(n, view: nil) }
            guard let view = ViewPick.parse(rest[1]) else {
                throw RemoteCommandError("frames: \(Printable.name(rest[1])) is not a view's number or kind (terminal, window, panel, background)")
            }
            return .frames(n, view: view)
        case "place":
            let what = "<latitude>,<longitude> like 59.33,18.07, or off"
            let text = try one(what)
            if text == "off" { return .place(nil) }
            let parts = text.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) }
            guard parts.count == 2, let latitude = parts[0], let longitude = parts[1], latitude.isFinite, longitude.isFinite,
                (-90.0...90.0).contains(latitude), (-180.0...180.0).contains(longitude)
            else {
                throw RemoteCommandError("place: \(text) is not \(what), latitude -90 to 90, longitude -180 to 180")
            }
            return .place(Place(name: "", latitude: latitude, longitude: longitude))
        case "caption":
            guard !rest.isEmpty else { throw RemoteCommandError("caption takes some text, or off") }
            if rest == ["off"] { return .caption(nil) }
            // The text as it came, between the word and the line's end: what would move, hide or break the line
            // drawn over the scene (an escape, a direction override, a newline or a tab inside it) is refused.
            let given = line.drop(while: \.isWhitespace).dropFirst(name.count).trimmingCharacters(in: .whitespacesAndNewlines)
            if let bad = given.unicodeScalars.first(where: Self.hidesOrMoves) {
                throw RemoteCommandError(
                    "caption: U+\(String(format: "%04X", bad.value)) is a control or format character, which a caption cannot show")
            }
            let text = rest.joined(separator: " ")
            guard text.count <= 200 else {
                throw RemoteCommandError("caption: \(text.count) characters is over the 200 it may have")
            }
            return .caption(text)
        case "config":
            let what = "<key>=<value>, one line of Ghostty's config like font-size=16"
            // The rest of the line as it came, so a value may hold spaces (a font's family); a control character
            // inside it would end the line in Ghostty's file and start another, so it is refused.
            let given = line.drop(while: \.isWhitespace).dropFirst(name.count).trimmingCharacters(in: .whitespacesAndNewlines)
            if let bad = given.unicodeScalars.first(where: Self.hidesOrMoves) {
                throw RemoteCommandError("config: U+\(String(format: "%04X", bad.value)) is a control or format character, not \(what)")
            }
            guard let equals = given.firstIndex(of: "=") else { throw RemoteCommandError("config takes \(what)") }
            let key = String(given[..<equals]).trimmingCharacters(in: .whitespaces)
            let value = String(given[given.index(after: equals)...]).trimmingCharacters(in: .whitespaces)
            let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
            guard !key.isEmpty, key.allSatisfy(allowed.contains) else {
                throw RemoteCommandError("config: \(Printable.name(key)) is not a key like font-size: \(what)")
            }
            return .config(key: key, value: value)
        case "setting":
            let what = "<key> <value>, a key of the settings window and its value"
            let given = line.drop(while: \.isWhitespace).dropFirst(name.count).trimmingCharacters(in: .whitespacesAndNewlines)
            if let bad = given.unicodeScalars.first(where: Self.hidesOrMoves) {
                throw RemoteCommandError("setting: U+\(String(format: "%04X", bad.value)) is a control or format character, not \(what)")
            }
            let key = given.prefix(while: { !$0.isWhitespace })
            let value = given.dropFirst(key.count).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !value.isEmpty else { throw RemoteCommandError("setting takes \(what)") }
            guard Self.settingKeys.contains(String(key)) else {
                throw RemoteCommandError("setting: \(Printable.name(String(key))) is not a key of the settings window (\(Self.settingKeys.joined(separator: ", ")))")
            }
            return .setting(key: String(key), value: value)
        case "settings":
            let panes = SettingsPane.allCases.map(\.rawValue).joined(separator: ", ")
            let given = try one("a pane of the settings window (\(panes))")
            guard let pane = SettingsPane(rawValue: given) else {
                throw RemoteCommandError("settings: \(Printable.name(given)) is not a pane of the settings window (\(panes))")
            }
            return .settings(pane)
        case "update":
            let what = "off, move, available <version> or ready <version>"
            let given = rest.joined(separator: " ")
            if given == "off" { return .update(.none) }
            guard let mark = UpdateMark(word: given) else {
                throw RemoteCommandError("update: \(Printable.name(given)) is not \(what)")
            }
            return .update(mark)
        case "dialog":
            let names = dialogs.joined(separator: ", ")
            let given = try one("the name of an alert (\(names))")
            guard dialogs.contains(given) else {
                throw RemoteCommandError("dialog: \(Printable.name(given)) is not the name of an alert (\(names))")
            }
            return .dialog(given)
        case "disk":
            // The remote only looks: an eject from it would take a disk from under whoever is reading it.
            guard rest == ["look"] else {
                throw RemoteCommandError("disk takes look, and only look: disk look")
            }
            return .diskLook
        case "motion":
            switch try one("full, light or still") {
            case "full": return .motion(.moving(light: false))
            case "light": return .motion(.moving(light: true))
            case "still": return .motion(.still)
            case let other: throw RemoteCommandError("motion: \(other) is not full, light or still")
            }
        case "guard":
            switch try one("1pt, 2pt or auto") {
            case "1pt": return .guardLevel(.full)
            case "2pt": return .guardLevel(.coarse)
            case "auto": return .guardLevel(nil)
            case let other: throw RemoteCommandError("guard: \(other) is not 1pt, 2pt or auto")
            }
        case "rate":
            let given = try one("1 to 24 or auto")
            if given == "auto" { return .rate(nil) }
            guard let n = Int(given), (1...24).contains(n) else {
                throw RemoteCommandError("rate: \(Printable.name(given)) is not 1 to 24 or auto")
            }
            return .rate(n)
        case "hud":
            switch try one("on or off") {
            case "on": return .hud(true)
            case "off": return .hud(false)
            case let other: throw RemoteCommandError("hud: \(other) is not on or off")
            }
        case "surface":
            let spots = "corner, left, right or full"
            let what = "off, window and its place (\(spots)), panel or side and an app's bundle id or pid:<process>, back, or background and all or a screen's number"
            switch rest.first {
            case "off" where rest.count == 1: return .surface(.off)
            case "panel" where rest.count == 2:
                return .surface(.panel(try panelAim(rest[1], after: "panel")))
            case "side" where rest.count == 2:
                return .surface(.sideBySide(try panelAim(rest[1], after: "side")))
            case "back" where rest.count == 1: return .surface(.putBack)
            case "background" where rest.count == 2:
                if rest[1] == "all" { return .surface(.background(screen: nil)) }
                guard let screen = Int(rest[1]), screen > 0 else {
                    throw RemoteCommandError("surface: background \(Printable.name(rest[1])) is not all or a screen's number from 1")
                }
                return .surface(.background(screen: screen))
            case "window" where rest.count == 2:
                guard let spot = SurfaceChoice.Spot(rawValue: rest[1]) else {
                    throw RemoteCommandError("surface: window \(Printable.name(rest[1])) is not a place it knows: \(spots)")
                }
                return .surface(.window(spot))
            default: throw RemoteCommandError("surface takes \(what)")
            }
        case "close":
            if rest == ["now"] { return .closeNow }
            try none()
            return .close
        case "reset": try none(); return .reset
        case "status": try none(); return .status
        default:
            throw RemoteCommandError("no command called \(name)")
        }
    }

    /// A control, format or separator character: one that moves, hides or breaks text rather than showing.
    static func hidesOrMoves(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator: return true
        default: return false
        }
    }

    /// A whole date, local or with its zone, or a time of day.
    static func time(_ text: String, calendar: Calendar) -> RemoteTime? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return .date(date) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = calendar.timeZone
        formatter.isLenient = false
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return .date(date) }
        }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard (2...3).contains(parts.count), parts.allSatisfy({ $0 != nil }) else { return nil }
        let hour = parts[0]!, minute = parts[1]!, second = parts.count == 3 ? parts[2]! : 0
        guard (0...23).contains(hour), (0...59).contains(minute), (0...59).contains(second) else { return nil }
        return .timeOfDay(TimeInterval(hour * 3600 + minute * 60 + second))
    }
}

/// The developer remote's reply to a word that changes the scene, with the scene second the app took the word at and
/// the director tick of the last frame it had made then: `ok signal asking · taken at 14.7400 s · after tick 354`.
/// The frame made next is the first to see the word, and a staging puts the tool's step on its tick. It carries
/// numbers and nothing else.
public enum RemoteReply {
    static let takenMarker = " · taken at ", afterMarker = " · after tick "

    public static func taken(_ reply: String, at seconds: Double, afterTick: Int? = nil) -> String {
        reply + takenMarker + String(format: "%.4f", seconds) + " s" + (afterTick.map { afterMarker + String($0) } ?? "")
    }

    /// The second a reply names, or nil for a reply without one (an older app's).
    public static func seconds(in reply: String) -> Double? {
        guard let range = reply.range(of: takenMarker, options: .backwards) else { return nil }
        let rest = reply[range.upperBound...]
        guard let end = rest.range(of: " s") else { return nil }
        return Double(rest[..<end.lowerBound]).flatMap { $0.isFinite ? $0 : nil }
    }

    /// The tick a reply names, or nil for a reply without one.
    public static func afterTick(in reply: String) -> Int? {
        guard seconds(in: reply) != nil, let range = reply.range(of: afterMarker, options: .backwards) else { return nil }
        return Int(reply[range.upperBound...])
    }
}

/// What keeps the app from doing a word on its window, read when the word arrives.
public enum WindowRefusal {
    /// The session dictionary's key (`CGSessionCopyCurrentDictionary`) that is true while the screen is locked.
    static let lockedKey = "CGSSessionScreenIsLocked"

    /// `front`'s refusal in the session the dictionary describes, or nil when it can act: a locked screen shows no
    /// app in front, so an `ok` there would be untrue.
    public static func front(session: [String: Any]?) -> String? {
        (session?[lockedKey] as? Bool) == true ? "error: front: the screen is locked" : nil
    }
}
