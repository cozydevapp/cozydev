import Foundation

/// What `cozydev-theme` says of how it is used. Each command has its own lines here, in the order the whole usage prints
/// them, and this is the one place a command's flags are written: a command used wrongly prints its own lines (`of`), and
/// only `help` without a command prints them all.
public enum Usage {
    /// Each command's own lines, in the order the whole usage prints them, every line indented by the seven characters
    /// that "usage: " takes in the first. A command of two words ("app start", "cost --sitting", "moment save",
    /// "value keep") is under its first.
    public static let commands: [(name: String, lines: String)] = [
        (name: "bake", lines: """
                   cozydev-theme bake <folder> [--value <name>=<value>]… [--out <file>]   (--value needs --out, outside the folder)
                          [--densities <list>|all]   a glyph theme's densities to bake, like 1,1.5 (1 always); all by default
                          [--forms strip|screen|all]   a glyph theme's forms to bake; all by default
            """),
        (name: "values", lines: """
                   cozydev-theme values <theme folder> [--json]
            """),
        (name: "value", lines: """
                   cozydev-theme value keep <theme folder> <name>=<value> [--json]
            """),
        (name: "watch", lines: """
                   cozydev-theme watch <folder>
            """),
        (name: "cache", lines: """
                   cozydev-theme cache [clear]
                          the glyph runs kept so a bake whose input is unchanged fetches them instead of running again: how
                          many and how large, of the cap; clear empties it
            """),
        (name: "export", lines: """
                   cozydev-theme export <theme folder> [--out <file>] [--add] [--json]
                          <id>.cozytheme, refused for a theme check fails or a name that is no id or is a bundled theme's;
                          --add stops the studio's apps and hands the file to cozydev, which asks before it adds it
            """),
        (name: "share", lines: """
                   cozydev-theme share <theme folder> [--out <file>] [--open] [--json]
                          share/<id>.share.json: the sources, the bake and check's findings, refused for a fail in check, a
                          name that is no id or is one of the five's, the skeleton's author or none, a license not MIT, a
                          source in a subfolder or a file over the caps; sends nothing, and --open opens the form it is
                          dropped into and shows the file
            """),
        (name: "receive", lines: """
                   cozydev-theme receive <issue number | file> [--accept] [--json]
                          in a checkout only: the shared theme its author attached last to that issue (fetched with gh) or the
                          file, baked again in build/received/<id>/theme, held to check, measured against lighthouse and given a page
                          in build/received/<id>/page; refused for a login that is none, no attachment of the author's, a name
                          that is no id or is one of the five's, or a bake named otherwise than its manifest. --accept takes a
                          file received and unchanged since into Themes/<id>/, baked there, with a community row on the list,
                          an entry in Themes/COMMUNITY.md and one commit by the one who shared it; it prints the line that
                          closes the issue and does not run it
            """),
        (name: "remote", lines: """
                   cozydev-theme remote [--app <name>] <command>   (cozydev-theme remote --help lists them)
            """),
        (name: "app", lines: """
                   cozydev-theme app start <theme folder> [--app <name>] [--value <name>=<value>]… [--size 960x600] [--saving full|saver]
                          [--densities <list>|all] [--surface "<the remote's words after surface>"]
                          [--at <2026-10-24T13:00:00Z>] [--lapse <n>] [--satellites] [--json]
                                        the checkout's cozydev.app on the theme, under a short name (default main), built first when stale;
                                        run again, it reloads the scene in the running app; a glyph theme is baked in
                                        density 1 and the one --size shows, and in those --densities names too; with
                                        --surface ("window corner", "panel pid:<n>", "background all") the app is sent
                                        those words once it answers, and the bake is for the density that surface draws;
                                        stage on the surface the app was started for: after remote surface …, run app
                                        start --surface again
                                        --at pins the scene's day, --lapse runs it on at n of the world's seconds a
                                        wall second, --satellites gives it the studio's satellites (orbits of
                                        2026-10-24); each is read when the app starts, kept in its record and said
                   cozydev-theme app start --bundled [--cut] [--app <name>] [--size 960x600] [--saving full|saver] [--json]
                                        the app on the bundle's own themes, its theme menu on and no doc named; --cut
                                        makes a switch a cut; run again, it says the app runs; an app of the other kind
                                        is stopped and started anew
                   cozydev-theme app stop [--app <name>] [--json]
                   cozydev-theme app windows [--app <name>] [--json]
                                        each of the app's views: its kind, window number, frame, layer and place in one
                                        read of the window list, the windows in front of and behind it by number, and
                                        for a panel the window it follows; no window's title is read
                   cozydev-theme app shot [--app <name>] [--window <n>|terminal|window|panel|background] --out <png> [--json]
                                        that view's window captured alone by its number (screencapture -l), never the
                                        screen; refused, with nothing asked, where the terminal may not record the screen
                   cozydev-theme app preview <baked glyph file>|off [--state <folder>] [--json]
                                        keeps a copy of the baked glyph theme as the stored preview of the user's state
                                        folder, or of --state's: cozydev shows it at every start, without the developer's
                                        switch, its theme menu greyed, until off takes it away; a new bake is seen once
                                        it is kept again
            """),
        (name: "shot", lines: """
                   cozydev-theme shot <scene file or folder> --out <file.png> [--at 2026-10-26T13:00] [--tz Europe/Stockholm]
                          [--place 59.33,18.07] [--weather code,°C,wind,cover] [--kp 7] [--signals asking,fish=6]
                          [--event kite[,plane]] [--event-age 0.5] [--rained 20] [--iss] [--time 20] [--size 960x600|full|corner|half|panel]
                          [--still] [--coarse] [--light] [--text] [--text-right 720|none] [--everyday]
                          a glyph theme folder takes --signals-at <s> too: no signal until that second of --time; its window is drawn
                          as the app draws it, the text to the app's edge without --text-right, in the density the window shows,
                          and with --pixels 1 as a screen of one pixel a point shows it (2 when not given); full (the built-in
                          screen), corner, half and panel are the shapes of a scene outside the terminal, a window with no text
                          unless --text-right gives an edge, and --text-right none is a window with no text; without --size it is
                          the background for a theme with a screen form and the panel for one of the strip alone; --size takes
                          at most 3840x2160; --form
                          strip|screen draws that form of the theme, by default the form the window shows (a window with text and the
                          panel the strip's, any other the screen's, each when the theme has it); it takes
                          --value <name>=<value>… too, and --film --from <s> --to <s> [--every <ticks>] with --out <folder>: one PNG a
                          tick shown, tick-<n>.png, written as it is drawn, from one bake and one run; --at is the world at --from;
                          a glyph theme's baked .scene.bin is shot and filmed as its folder is, read from the file in the forms and
                          densities it holds, without --value (its values are baked in)
            """),
        (name: "sheet", lines: """
                   cozydev-theme sheet <scene file or folder> --out <folder>
            """),
        (name: "check", lines: """
                   cozydev-theme check <scene file or folder> [--moment <name>[,<name>…] [--moments <file>]] [--value <name>=<value>]… [--out <file>] [--json]
                          --moment runs only those of the theme's own moments (a scene file's are its folder's, or --moments's), and no other rule;
                          a scene file is judged as it lies, nothing baked and nothing written beside it; --out keeps the printout too;
                          --json gives one object, the origin and the findings, each with its rule, severity and detail;
                          a glyph theme folder is baked whole in memory and held to its own rules, its moments among them, and takes
                          --rules <rule>[,<rule>…] (schema, budget and layers always; the rest passed over and a note says so),
                          --densities all|1,1.5 (every density it lists by default), each density judged in a view that shows it,
                          --forms strip|screen|all (all by default): a form left out is not baked, its moments are passed over and a note says so,
                          and --view terminal: by default the strip is judged in the panel and the screen form as the background, neither
                          with text, R1 and R-strip passed over; --view terminal judges them in a terminal's window with its text instead
            """),
        (name: "man", lines: """
                   cozydev-theme man --out <folder>
                   cozydev-theme man --board <folder> --theme <theme folder>
            """),
        (name: "reference", lines: """
                   cozydev-theme reference <folder> [--record] [--out <folder>]
            """),
        (name: "cost", lines: """
                   cozydev-theme cost <scene file or folder> [--size 960x600|full] [--coarse] [--at 2026-10-26T13:00]
                          [--seconds 10] [--json] [--against lighthouse.cost.json] [--spans-only] [and the shot's other flags]
                   cozydev-theme cost --sitting <theme folder> --moments <a>,<b> [--against Themes/lighthouse] [--runs 3] [--anyway]
                          --out <folder>      the theme and lighthouse in turn, refused on a Mac that is not quiet
            """),
        (name: "gates", lines: """
                   cozydev-theme gates [--cases a,d0] [--file <cases.json>] [--against <checkout>] [--runs 3] [--anyway] [--out <folder>]
                          the app's measuring gates, each case on this checkout's cozydev.app and the other's in turn,
                          refused on a Mac that is not quiet; a pass's own cases come in a file of GateCases; a glyph theme's
                          case measures it where it is shown: the background with "remote": ["2:surface background all",
                          "3:close now"], the panel with "beside": {"resizes": 0} and "remote": ["3:close now"]
            """),
        (name: "sitting", lines: """
                   cozydev-theme sitting <theme folder> --moments <a>,<b> [--against <checkout>] [--file <cases.json>] [--runs 3]
                          --out <folder>      the sitting that counts: gates against the main checkout (or --against), then
                                              the cost against lighthouse; it says its plan first, and asks for a touch before a run that would outlast the screen or the scene
            """),
        (name: "moments", lines: """
                   cozydev-theme moments <theme folder> [--lint] [--value <name>=<value>]… [--json]
                          a glyph theme's moments expect its conditions (in:<number>:<from>:<to> too), shows:<layer> and
                          playing:<clip>, and their steps may pin a number (number waited 30) or fire an event (fire meteor)
            """),
        (name: "events", lines: """
                   cozydev-theme events <theme folder or scene file> --at 2026-10-26T13:00 [--days <1-14>] [--value <name>=<value>]… [--json]
                          each of the theme's schedules' showings, Stockholm time, with what each needs of the sky
                   cozydev-theme events <glyph theme folder> [--at 2026-10-26T13:00] [--hours <1-336>, 24] [--form strip|screen]
                          [--value <name>=<value>]… [--json]
                          each of the theme's own timed events (g.event) in that span, in the form named (its first by default):
                          its Stockholm time and the scene second it comes at when second 0 is --at (shot --at <that> --film --from 0)
            """),
        (name: "measure", lines: """
                   cozydev-theme measure <theme folder or scene file> --moment <name> [--size 960x600|full] [--pops]
                          [--pixels <layer>]… [--drift] [--sizes] [--contact] [--from <s> --to <s>] [--value <name>=<value>]… [--findings] [--json]
                          --findings gives the findings alone (with --json, ok and the findings): the first thing to ask
            """),
        (name: "look", lines: """
                   cozydev-theme look <theme folder or scene file> --moment <name> [--size 960x600|full] [--time <s> | --tick <n>]
                          [--zoom <x>,<y>,<w>,<h>@<scale>] [--map] [--value <name>=<value>]… --out <folder> [--json]
                   cozydev-theme look <glyph theme folder> [--region canvas|strip|core|focus|layer:<name>] [--signals-at <s>]
                          [--out <folder>] [--json] [the shot's flags]      the frame and a ruled zoom of the region (core)
                   cozydev-theme look <glyph theme folder> --moment <name> [--moments <file>] [--size 960x600|full|corner|half|panel]
                          [--text-right 720|none] [--form strip|screen] [--time <s> | --tick <n>]
                          [--zoom <x>,<y>,<w>,<h>@<scale>] [--region …] [--out <folder>] [--json]
                          a glyph theme's look takes --value <name>=<value>… and --map (map.png: each layer's box outlined and
                          named over the frame) either way; without --size its window is the moment's, else the background
                          (full, no text) for a theme with a screen form and the panel for one of the strip alone, and full has
                          no text unless --text-right gives an edge; it draws the form --form names, else the
                          moment's, else the one the window shows, and says it; focus is a screen form's 480 × 320 pt round its
                          focus, and the region without --region (core and strip are not a screen form's without text)
            """),
        (name: "clip", lines: """
                   cozydev-theme clip <theme folder or scene file> --moment <name> [--size 960x600|full] [--from <s>] [--to <s>]
                          [--every <ticks>] [--region <region>] [--around <tick>] [--sheets <n>] [--value <name>=<value>]… --out <folder> [--json]
                          a region is man, item:<id>, place:<name>:<margin>, right:<n>,up:<n>,<w>x<h> or a box <x>,<y>,<w>,<h> of the window's pixels
                   cozydev-theme clip <glyph theme folder> --from <s> --to <s> [--every <ticks>] [--sheets <n>]
                          [--region canvas|strip|core|focus|layer:<name>] [--signals-at <s>] [--out <folder>] [--json] [the shot's flags]
                          the region (core, or focus for a screen form without text) tick by tick as contact sheets; --at is the
                          world's moment at --from
                   cozydev-theme clip <glyph theme folder> <moment> [--moments <file>] [--size 960x600|full|corner|half|panel]
                          [--text-right 720|none] [--form strip|screen] [--from <s>] [--to <s>] [--every <ticks>] [--sheets <n>]
                          [--region …] [--out <folder>] [--json]      the moment's watch, its steps played on the way
                          a glyph theme's clip takes --value <name>=<value>… either way, and its window without --size as look
            """),
        (name: "jobs", lines: """
                   cozydev-theme jobs <glyph theme folder> <jobs.json> [--moments <file>] [--value <name>=<value>]… [--out <folder>] [--json]
                          many pictures of a glyph theme from a list of jobs, on one bake per window's density (a theme with a long
                          bake, the pond, or a file of several bake groups runs here, not through the MCP): stills, a zoom, sheets or a film
                          a job is {"name", "moment" (a name, or a moment written as in moments.json), "draw": still|zoom|sheet|film,
                          "size", "rim", "form": strip|screen, …}; a job with no size, nor its moment, is drawn as the background for
                          a theme with a screen form and in the panel for one of the strip alone; jobs are baked once per form and
                          density their windows show;
                          one line a picture, one a failed job, and "jobs: <n> pictures, <m> failed, <b> bakes"; exit 1 when a job
                          failed or an expectation did not hold, 2 for a refusal (every job is checked before anything is baked)
            """),
        (name: "diff", lines: """
                   cozydev-theme diff <theme folder or scene file> <theme folder or scene file> --moment <name>
                          [--size 960x600|full] [--time <s> | --tick <n>] [--inside <region>] [--moments <file>] [--value-a <name>=<value>]… [--value-b <name>=<value>]…
                          --out <folder> [--json]
            """),
        (name: "what", lines: """
                   cozydev-theme what <theme folder or scene file> --moment <name> [--size 960x600|full] [--time <s> | --tick <n>]
                          (--at <x>,<y> | --row <file>:<line> | --rests man|item:<id> | --pixels man|item:<id>|carried)
                          [--moments <file>] [--value <name>=<value>]… [--out <folder>] [--json]
                          --pixels: the thing's own pixels as a grid, its box, its lightest pixel; for man his hand point
                          a glyph theme folder takes --at (its layers there, front to back, and the form they were drawn from) and
                          --pixels layer:<name>, not --row or --rests, and --size, --text-right 720|none and --form strip|screen as
                          look does
            """),
        (name: "pixels", lines: """
                   cozydev-theme pixels <png> (--at <x>,<y> [--at <x>,<y>]… | --box <x>,<y>,<w>,<h> [--grid | --stats] | --count <#rrggbb>
                          | --stats) [--json]      --grid: a sign a colour and a legend; --stats: colours, lightest, darkest, mean luma
                   cozydev-theme pixels --diff <a.png> <b.png> [--box <x>,<y>,<w>,<h>] [--out <file>] [--json]      exit 1 when a pixel differs
            """),
        (name: "page", lines: """
                   cozydev-theme page <spec.json> --out <folder> [--size 960x600|full] [--no-cost] [--no-open] [--json]
            """),
        (name: "review", lines: """
                   cozydev-theme review <theme folder or scene file> [--moments <name>,…|--set <set>]
                          [--against <theme folder or scene file>] [--size 960x600|full] [--value <name>=<value>]… --out <folder> [--json]
            """),
        (name: "stage", lines: """
                   cozydev-theme stage <theme folder or scene file> <moment> [--window <n>|<kind>] [--app <name>] [--value <name>=<value>] [--compare] [--end] [--anyway]
                          [--shots <s>,<s>…] [--out <folder>] [--json]      with shots, the app's picture beside the tool's at each
                   cozydev-theme stage <glyph theme folder> <moment> [--window <n>|<kind>] [--app <name>] [--end] [--anyway]
                          [--shots <s>,<s>…] [--out <folder>] [--json]      judged on the glyph state the app's state gives; with shots (needs --app),
                          the app's picture beside the tool's drawn at the same tick; --window takes a number or a kind
                          (terminal, window, panel, background): a surface is judged and shot as it stands, neither raised nor sized
            """),
        (name: "frames", lines: """
                   cozydev-theme frames <folder> [--app <name>] --out <folder> [--json]      a capture of the app's (remote frames) as pictures
            """),
        (name: "moment", lines: """
                   cozydev-theme moment save <theme folder or scene file> <name> [--window <n>] [--app <name>] [--json]
            """),
        (name: "harden", lines: """
                   cozydev-theme harden <scene file>… [--seed 1] [--count 1000] [--keep <folder>] [--patience 30] [--json]
                          the project's own tool for the reader, not a step of making a theme: hostile variants of each scene
                          run in child processes; a case that fells or hangs a child is kept in --keep, and the run exits 1
            """),
        (name: "mcp", lines: """
                   cozydev-theme mcp   (the MCP face on stdio, for .mcp.json)
            """),
        (name: "player", lines: """
                   cozydev-theme player <the app's folder>   (the program in the tab of an app started by app start)
            """),
        (name: "cover", lines: """
                   cozydev-theme cover blur <seconds>   (a window over the screen for a gates case's cover)
            """),
        (name: "compare", lines: CompareOptions.usage.split(separator: "\n").map { "       " + $0 }.joined(separator: "\n")),
    ]

    /// The command's own lines as "usage: cozydev-theme clip …" and its continuation lines; the whole usage for a name
    /// it has not.
    public static func of(_ command: String) -> String {
        guard let found = commands.first(where: { $0.name == command }) else { return all }
        return lead(found.lines)
    }

    /// Every command's lines, the first led by "usage: ".
    public static var all: String {
        lead(commands.map(\.lines).joined(separator: "\n"))
    }

    /// A refusal as the one JSON object a --json run prints: {"error": "<message>", "exit": <code>}.
    public static func refusal(_ message: String, exit: Int32) -> String {
        let object: [String: Any] = ["error": message, "exit": Int(exit)]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    private static func lead(_ lines: String) -> String {
        "usage: " + lines.dropFirst(7)
    }
}
